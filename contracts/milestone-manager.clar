;; EduPay - Milestone Manager Contract
;; Manages educational milestones, definitions and tracking for school fee escrow system

(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-ALREADY-EXISTS (err u202))
(define-constant ERR-INVALID-PARAMS (err u203))
(define-constant ERR-INVALID-STATE (err u204))
(define-constant ERR-ZERO (err u205))
(define-constant ERR-BOUNDS (err u206))

(define-constant MILESTONE-PENDING u1)
(define-constant MILESTONE-IN-PROGRESS u2)
(define-constant MILESTONE-COMPLETED u3)
(define-constant MILESTONE-FAILED u4)

(define-data-var admin principal tx-sender)
(define-data-var next-template-id uint u1)
(define-data-var next-plan-id uint u1)

;; Milestone templates define reusable milestone structures
(define-map milestone-templates
  { template-id: uint }
  { name: (string-ascii 64),
    description: (string-ascii 256),
    creator: principal,
    created-at: uint,
    milestone-count: uint })

;; Individual milestones within a template
(define-map template-milestones
  { template-id: uint, milestone-index: uint }
  { title: (string-ascii 128),
    description: (string-ascii 512),
    weight: uint,  ;; percentage weight (1-100)
    due-days: uint })

;; Student-specific milestone plans based on templates
(define-map milestone-plans
  { plan-id: uint }
  { template-id: uint,
    student-id: uint,
    school: principal,
    parent: principal,
    term: (string-ascii 32),
    start-date: uint,
    total-milestones: uint,
    completed-count: uint,
    status: uint })

;; Individual milestone progress for each plan
(define-map milestone-progress
  { plan-id: uint, milestone-index: uint }
  { status: uint,
    started-at: (optional uint),
    completed-at: (optional uint),
    notes: (optional (string-ascii 256)),
    verified-by: (optional principal) })

;; School verification requirements
(define-map school-verifiers
  { school: principal, verifier: principal }
  { approved: bool, added-at: uint })

(define-read-only (get-admin)
  (ok (var-get admin)))

(define-public (set-admin (new-admin principal))
  (begin
    (if (is-eq tx-sender (var-get admin))
        (begin
          (var-set admin new-admin)
          (ok true))
        ERR-NOT-AUTHORIZED)))

(define-read-only (get-template (template-id uint))
  (match (map-get? milestone-templates { template-id: template-id })
    template (ok template)
    ERR-NOT-FOUND))

(define-read-only (get-template-milestone (template-id uint) (milestone-index uint))
  (match (map-get? template-milestones { template-id: template-id, milestone-index: milestone-index })
    milestone (ok milestone)
    ERR-NOT-FOUND))

(define-public (create-milestone-template
  (name (string-ascii 64))
  (description (string-ascii 256))
  (milestones (list 20 { title: (string-ascii 128), description: (string-ascii 512), weight: uint, due-days: uint })))
  (let
    (
      (template-id (var-get next-template-id))
      (milestone-count (len milestones))
    )
    (begin
      (if (is-eq milestone-count u0)
          ERR-ZERO
          (begin
            ;; Create template
            (map-set milestone-templates { template-id: template-id }
              { name: name,
                description: description,
                creator: tx-sender,
                created-at: stacks-block-height,
                milestone-count: milestone-count })
            ;; Add individual milestones
            (let
              (
                (result (fold add-template-milestone-helper milestones 
                  { template-id: template-id, index: u0, success: true }))
              )
              (if (get success result)
                  (begin
                    (var-set next-template-id (+ template-id u1))
                    (ok template-id))
                  ERR-INVALID-PARAMS)))))))

(define-private (add-template-milestone-helper
  (milestone { title: (string-ascii 128), description: (string-ascii 512), weight: uint, due-days: uint })
  (state { template-id: uint, index: uint, success: bool }))
  (if (not (get success state))
      state
      (if (or (is-eq (get weight milestone) u0) (> (get weight milestone) u100))
          { template-id: (get template-id state), index: (get index state), success: false }
          (begin
            (map-set template-milestones 
              { template-id: (get template-id state), milestone-index: (get index state) }
              milestone)
            { template-id: (get template-id state), 
              index: (+ (get index state) u1), 
              success: true }))))

(define-public (create-milestone-plan
  (template-id uint)
  (student-id uint)
  (school principal)
  (parent principal)
  (term (string-ascii 32)))
  (let
    (
      (template-opt (map-get? milestone-templates { template-id: template-id }))
      (plan-id (var-get next-plan-id))
    )
    (match template-opt
      template
        (if (not (is-eq tx-sender school))
            ERR-NOT-AUTHORIZED
            (begin
              (map-set milestone-plans { plan-id: plan-id }
                { template-id: template-id,
                  student-id: student-id,
                  school: school,
                  parent: parent,
                  term: term,
                  start-date: stacks-block-height,
                  total-milestones: (get milestone-count template),
                  completed-count: u0,
                  status: MILESTONE-PENDING })
              (var-set next-plan-id (+ plan-id u1))
              (ok plan-id)))
      ERR-NOT-FOUND)))

(define-public (initialize-milestone (plan-id uint) (milestone-index uint))
  (let
    (
      (plan-opt (map-get? milestone-plans { plan-id: plan-id }))
    )
    (match plan-opt
      plan
        (if (not (is-eq tx-sender (get school plan)))
            ERR-NOT-AUTHORIZED
            (if (>= milestone-index (get total-milestones plan))
                ERR-BOUNDS
                (begin
                  (map-set milestone-progress 
                    { plan-id: plan-id, milestone-index: milestone-index }
                    { status: MILESTONE-PENDING,
                      started-at: none,
                      completed-at: none,
                      notes: none,
                      verified-by: none })
                  (ok true))))
      ERR-NOT-FOUND)))

(define-read-only (get-milestone-plan (plan-id uint))
  (match (map-get? milestone-plans { plan-id: plan-id })
    plan (ok plan)
    ERR-NOT-FOUND))

(define-read-only (get-milestone-progress (plan-id uint) (milestone-index uint))
  (match (map-get? milestone-progress { plan-id: plan-id, milestone-index: milestone-index })
    progress (ok progress)
    ERR-NOT-FOUND))

(define-public (start-milestone (plan-id uint) (milestone-index uint))
  (let
    (
      (plan-opt (map-get? milestone-plans { plan-id: plan-id }))
      (progress-opt (map-get? milestone-progress { plan-id: plan-id, milestone-index: milestone-index }))
    )
    (match plan-opt
      plan
        (if (not (is-eq tx-sender (get school plan)))
            ERR-NOT-AUTHORIZED
            (match progress-opt
              progress
                (if (not (is-eq (get status progress) MILESTONE-PENDING))
                    ERR-INVALID-STATE
                    (if (>= milestone-index (get total-milestones plan))
                        ERR-BOUNDS
                        (begin
                          (map-set milestone-progress { plan-id: plan-id, milestone-index: milestone-index }
                            (merge progress { status: MILESTONE-IN-PROGRESS, started-at: (some stacks-block-height) }))
                          (ok true))))
              ERR-NOT-FOUND))
      ERR-NOT-FOUND)))

(define-public (complete-milestone
  (plan-id uint)
  (milestone-index uint)
  (notes (optional (string-ascii 256))))
  (let
    (
      (plan-opt (map-get? milestone-plans { plan-id: plan-id }))
      (progress-opt (map-get? milestone-progress { plan-id: plan-id, milestone-index: milestone-index }))
    )
    (match plan-opt
      plan
        (if (not (is-eq tx-sender (get school plan)))
            ERR-NOT-AUTHORIZED
            (match progress-opt
              progress
                (if (not (is-eq (get status progress) MILESTONE-IN-PROGRESS))
                    ERR-INVALID-STATE
                    (begin
                      (map-set milestone-progress { plan-id: plan-id, milestone-index: milestone-index }
                        (merge progress 
                          { status: MILESTONE-COMPLETED, 
                            completed-at: (some stacks-block-height),
                            notes: notes,
                            verified-by: (some tx-sender) }))
                      (map-set milestone-plans { plan-id: plan-id }
                        (merge plan { completed-count: (+ (get completed-count plan) u1) }))
                      (ok true)))
              ERR-NOT-FOUND))
      ERR-NOT-FOUND)))

(define-public (verify-milestone
  (plan-id uint)
  (milestone-index uint)
  (approved bool)
  (notes (optional (string-ascii 256))))
  (let
    (
      (plan-opt (map-get? milestone-plans { plan-id: plan-id }))
      (progress-opt (map-get? milestone-progress { plan-id: plan-id, milestone-index: milestone-index }))
    )
    (match plan-opt
      plan
        (if (not (or (is-eq tx-sender (get parent plan)) (is-authorized-verifier (get school plan) tx-sender)))
            ERR-NOT-AUTHORIZED
            (match progress-opt
              progress
                (if (not (is-eq (get status progress) MILESTONE-COMPLETED))
                    ERR-INVALID-STATE
                    (begin
                      (if approved
                          (map-set milestone-progress { plan-id: plan-id, milestone-index: milestone-index }
                            (merge progress { notes: notes, verified-by: (some tx-sender) }))
                          (begin
                            (map-set milestone-progress { plan-id: plan-id, milestone-index: milestone-index }
                              (merge progress 
                                { status: MILESTONE-FAILED,
                                  notes: notes,
                                  verified-by: (some tx-sender) }))
                            (map-set milestone-plans { plan-id: plan-id }
                              (merge plan { completed-count: (- (get completed-count plan) u1) }))))
                      (ok approved)))
              ERR-NOT-FOUND))
      ERR-NOT-FOUND)))

(define-public (add-school-verifier (school principal) (verifier principal))
  (begin
    (if (not (is-eq tx-sender school))
        ERR-NOT-AUTHORIZED
        (begin
          (map-set school-verifiers { school: school, verifier: verifier }
            { approved: true, added-at: stacks-block-height })
          (ok true)))))

(define-read-only (is-authorized-verifier (school principal) (verifier principal))
  (match (map-get? school-verifiers { school: school, verifier: verifier })
    auth (get approved auth)
    false))

(define-read-only (get-plan-completion-rate (plan-id uint))
  (match (map-get? milestone-plans { plan-id: plan-id })
    plan
      (if (is-eq (get total-milestones plan) u0)
          (ok u0)
          (ok (/ (* (get completed-count plan) u100) (get total-milestones plan))))
    ERR-NOT-FOUND))

(define-read-only (get-plan-summary (plan-id uint))
  (match (map-get? milestone-plans { plan-id: plan-id })
    plan
      (ok {
        template-id: (get template-id plan),
        student-id: (get student-id plan),
        school: (get school plan),
        parent: (get parent plan),
        term: (get term plan),
        total-milestones: (get total-milestones plan),
        completed-count: (get completed-count plan),
        completion-rate: (if (is-eq (get total-milestones plan) u0)
                           u0
                           (/ (* (get completed-count plan) u100) (get total-milestones plan)))
      })
    ERR-NOT-FOUND))
