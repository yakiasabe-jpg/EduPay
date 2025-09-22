# EduPay - School Fee Escrow System

## Overview

EduPay is a decentralized school fee escrow system built on Stacks blockchain using Clarity smart contracts. The system enables parents to pay school fees with milestone-based releases, ensuring transparency and accountability in educational fee management.

## Features

- **Secure Fee Deposits**: Parents can securely deposit school fees into escrow
- **Milestone-Based Releases**: Funds are released based on educational milestones
- **Multi-Party Verification**: School administrators and parents can verify milestone completion
- **Transparent Operations**: All transactions and milestones are recorded on-chain
- **Refund Mechanism**: Support for partial or full refunds when needed

## System Components

### 1. Fee Escrow Contract
- Manages fee deposits and releases
- Handles milestone verification
- Processes refunds and withdrawals
- Maintains student fee records

### 2. Milestone Manager Contract  
- Defines educational milestones
- Tracks milestone completion
- Validates milestone requirements
- Manages approval workflows

## How It Works

1. **Fee Deposit**: Parents deposit school fees for specific students and terms
2. **Milestone Setup**: School defines educational milestones for the term
3. **Progress Tracking**: Educational progress is tracked against milestones
4. **Fund Release**: Funds are automatically released upon milestone completion
5. **Dispute Resolution**: Built-in mechanisms for handling disputes

## Smart Contract Architecture

The system consists of two main smart contracts:

- `fee-escrow.clar`: Core escrow functionality for fee management
- `milestone-manager.clar`: Milestone definition and tracking system

## Usage

### For Parents
- Deposit fees for students
- Monitor milestone progress
- Request refunds if necessary
- Track fee payment history

### For Schools
- Set up educational milestones
- Mark milestones as completed
- Withdraw released funds
- Generate fee reports

## Benefits

- **Trust**: Automated milestone-based releases build trust between parents and schools
- **Transparency**: All operations are visible on the blockchain
- **Security**: Smart contracts eliminate the need for intermediaries
- **Efficiency**: Automated processes reduce administrative overhead
- **Accountability**: Clear tracking of educational progress and fee usage

## Technology Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest

## Getting Started

1. Clone this repository
2. Install Clarinet: `npm install -g @hirosystems/clarinet`
3. Run tests: `clarinet test`
4. Deploy to testnet: `clarinet integrate`

## Security Considerations

- All fee deposits are held in secure smart contract escrows
- Milestone completion requires proper verification
- Refund mechanisms protect parent investments
- Access controls ensure only authorized parties can perform operations

## License

This project is licensed under the MIT License.

## Contributing

Contributions are welcome! Please read our contributing guidelines and submit pull requests for any improvements.
