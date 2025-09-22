;; EduPay - School Fee Escrow Contract
;; No cross-contract calls, no trait usage. Pure STX escrow with milestone releases.

(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-STATE (err u103))
(define-constant ERR-INSUFFICIENT (err u104))
(define-constant ERR-BOUNDS (err u105))
(define-constant ERR-ZERO (err u106))

(define-constant ESCROW-OPEN u1)
(define-constant ESCROW-LOCKED u2)
(define-constant ESCROW-CLOSED u3)
(define-constant ESCROW-CANCELLED u4)

(define-data-var admin principal tx-sender)

(define-map students
  { student-id: uint }
  { parent: principal, school: principal })

(define-map escrows
  { escrow-id: uint }
  { student-id: uint,
    term: (string-ascii 32),
    parent: principal,
    school: principal,
    amount-required: uint,
    amount-funded: uint,
    amount-released: uint,
    milestones-total: uint,
    milestones-completed: uint,
    status: uint })

;; milestones-progress stores completion flags by index (0..n-1)
(define-map milestones-progress
  { escrow-id: uint, index: uint }
  { done: bool })

(define-data-var next-escrow-id uint u1)

(define-read-only (get-admin) (ok (var-get admin)))

(define-public (set-admin (new principal))
  (begin
    (if (is-eq tx-sender (var-get admin))
        (begin (var-set admin new) (ok true))
        ERR-NOT-AUTHORIZED)))

(define-read-only (get-student (student-id uint))
  (match (map-get? students { student-id: student-id })
    entry (ok entry)
    (err u404)))

(define-public (register-student (student-id uint) (parent principal) (school principal))
  (begin
    (if (is-some (map-get? students { student-id: student-id }))
        ERR-ALREADY-EXISTS
        (begin
          (map-set students { student-id: student-id } { parent: parent, school: school })
          (ok true)))))

(define-read-only (get-escrow (escrow-id uint))
  (match (map-get? escrows { escrow-id: escrow-id })
    e (ok e)
    (err u404)))

(define-read-only (get-milestone (escrow-id uint) (index uint))
  (match (map-get? milestones-progress { escrow-id: escrow-id, index: index })
    rec (ok rec)
    (ok { done: false })))

(define-public (open-escrow
  (student-id uint)
  (term (string-ascii 32))
  (school principal)
  (amount-required uint)
  (milestones-total uint))
  (begin
    (if (or (is-eq amount-required u0) (is-eq milestones-total u0))
        ERR-ZERO
        (let
          (
            (student (map-get? students { student-id: student-id }))
          )
          (if (is-none student)
              ERR-NOT-FOUND
              (let
                (
                  (s (unwrap! student ERR-NOT-FOUND))
                )
                (if (and (is-eq (get parent s) tx-sender)
                         (is-eq (get school s) school))
                    (let
                      (
                        (eid (var-get next-escrow-id))
                      )
                      (begin
                        (map-set escrows { escrow-id: eid }
                          { student-id: student-id,
                            term: term,
                            parent: tx-sender,
                            school: school,
                            amount-required: amount-required,
                            amount-funded: u0,
                            amount-released: u0,
                            milestones-total: milestones-total,
                            milestones-completed: u0,
                            status: ESCROW-OPEN })
                        (var-set next-escrow-id (+ eid u1))
                        (ok eid)))
                    ERR-NOT-AUTHORIZED)))))))

(define-private (assert-escrow-open (e { student-id: uint, term: (string-ascii 32), parent: principal, school: principal, amount-required: uint, amount-funded: uint, amount-released: uint, milestones-total: uint, milestones-completed: uint, status: uint }))
  (if (is-eq (get status e) ESCROW-CLOSED)
      ERR-INVALID-STATE
      (ok true)))

(define-read-only (escrow-status (escrow-id uint))
  (match (map-get? escrows { escrow-id: escrow-id })
    e (ok (get status e))
    (err u404)))

;; Fund escrow with explicit amount parameter
(define-public (fund-escrow-amount (escrow-id uint) (amount uint))
  (let
    (
      (e (map-get? escrows { escrow-id: escrow-id }))
    )
    (if (is-none e)
        ERR-NOT-FOUND
        (let
          (
            (rec (unwrap! e ERR-NOT-FOUND))
            (remaining (- (get amount-required (unwrap! e ERR-NOT-FOUND)) (get amount-funded (unwrap! e ERR-NOT-FOUND))))
          )
          (begin
            (unwrap! (assert-escrow-open rec) (err u400))
            (if (or (is-eq amount u0) (> amount remaining))
                ERR-BOUNDS
                (let
                  (
                    (rcpt (as-contract tx-sender))
                  )
                  (match (stx-transfer? amount tx-sender rcpt)
                    transfer-ok
                      (begin
                        (map-set escrows { escrow-id: escrow-id }
                          (merge rec { amount-funded: (+ (get amount-funded rec) amount) }))
                        (ok amount))
                    transfer-err
                      ERR-INSUFFICIENT))))))))

(define-public (lock-escrow (escrow-id uint))
  (let ((e (map-get? escrows { escrow-id: escrow-id })))
    (if (is-none e)
        ERR-NOT-FOUND
        (let ((rec (unwrap! e ERR-NOT-FOUND)))
          (if (not (is-eq tx-sender (get parent rec)))
              ERR-NOT-AUTHORIZED
              (if (< (get amount-funded rec) (get amount-required rec))
                  ERR-INSUFFICIENT
                  (begin
                    (map-set escrows { escrow-id: escrow-id } (merge rec { status: ESCROW-LOCKED }))
                    (ok true))))))))

(define-read-only (milestones-left (escrow-id uint))
  (match (map-get? escrows { escrow-id: escrow-id })
    e (ok (- (get milestones-total e) (get milestones-completed e)))
    (err u404)))

(define-public (mark-milestone (escrow-id uint) (index uint))
  (let ((e (map-get? escrows { escrow-id: escrow-id })))
    (if (is-none e)
        ERR-NOT-FOUND
        (let ((rec (unwrap! e ERR-NOT-FOUND)))
          (if (not (is-eq tx-sender (get school rec)))
              ERR-NOT-AUTHORIZED
              (if (or (>= index (get milestones-total rec)) (is-some (map-get? milestones-progress { escrow-id: escrow-id, index: index })))
                  ERR-BOUNDS
                  (begin
                    (map-set milestones-progress { escrow-id: escrow-id, index: index } { done: true })
                    (map-set escrows { escrow-id: escrow-id } (merge rec { milestones-completed: (+ (get milestones-completed rec) u1) }))
                    (ok true))))))))

(define-public (release-for-milestone (escrow-id uint) (index uint) (amount uint))
  (let ((e (map-get? escrows { escrow-id: escrow-id })))
    (if (is-none e)
        ERR-NOT-FOUND
        (let ((rec (unwrap! e ERR-NOT-FOUND)))
          (if (not (or (is-eq tx-sender (get parent rec)) (is-eq tx-sender (get school rec))))
              ERR-NOT-AUTHORIZED
              (let ((flag (map-get? milestones-progress { escrow-id: escrow-id, index: index })))
                (if (is-none flag)
                    ERR-INVALID-STATE
                    (let
                      (
                        (available (- (get amount-funded rec) (get amount-released rec)))
                      )
                      (if (or (is-eq amount u0) (> amount available))
                          ERR-BOUNDS
                          (match (stx-transfer? amount (as-contract tx-sender) (get school rec))
                            ok-tx (begin
                                    (map-set escrows { escrow-id: escrow-id } (merge rec { amount-released: (+ (get amount-released rec) amount) }))
                                    (ok amount))
                            err-tx ERR-INSUFFICIENT))))))))))

(define-public (refund (escrow-id uint) (amount uint))
  (let ((e (map-get? escrows { escrow-id: escrow-id })))
    (if (is-none e)
        ERR-NOT-FOUND
        (let ((rec (unwrap! e ERR-NOT-FOUND)))
          (if (not (is-eq tx-sender (get school rec)))
              ERR-NOT-AUTHORIZED
              (let ((available (- (get amount-funded rec) (get amount-released rec))))
                (if (or (is-eq amount u0) (> amount available))
                    ERR-BOUNDS
                    (match (stx-transfer? amount (as-contract tx-sender) (get parent rec))
                      ok-tx (begin
                              (map-set escrows { escrow-id: escrow-id } (merge rec { amount-funded: (- (get amount-funded rec) amount) }))
                              (ok amount))
                      err-tx ERR-INSUFFICIENT))))))))

(define-public (close-escrow (escrow-id uint))
  (let ((e (map-get? escrows { escrow-id: escrow-id })))
    (if (is-none e)
        ERR-NOT-FOUND
        (let ((rec (unwrap! e ERR-NOT-FOUND)))
          (if (not (or (is-eq tx-sender (get parent rec)) (is-eq tx-sender (get school rec))))
              ERR-NOT-AUTHORIZED
              (if (> (- (get amount-funded rec) (get amount-released rec)) u0)
                  ERR-INVALID-STATE
                  (begin
                    (map-set escrows { escrow-id: escrow-id } (merge rec { status: ESCROW-CLOSED }))
                    (ok true))))))))

(define-public (cancel-escrow (escrow-id uint))
  (let ((e (map-get? escrows { escrow-id: escrow-id })))
    (if (is-none e)
        ERR-NOT-FOUND
        (let ((rec (unwrap! e ERR-NOT-FOUND)))
          (if (not (is-eq tx-sender (get parent rec)))
              ERR-NOT-AUTHORIZED
              (begin
                (map-set escrows { escrow-id: escrow-id } (merge rec { status: ESCROW-CANCELLED }))
                (ok true)))))))

(define-read-only (summary (escrow-id uint))
  (match (map-get? escrows { escrow-id: escrow-id })
    e
    (ok {
      student-id: (get student-id e),
      term: (get term e),
      parent: (get parent e),
      school: (get school e),
      required: (get amount-required e),
      funded: (get amount-funded e),
      released: (get amount-released e),
      milestones-total: (get milestones-total e),
      milestones-completed: (get milestones-completed e),
      status: (get status e)
    })
    (err u404)))
