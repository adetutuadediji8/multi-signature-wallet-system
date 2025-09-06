# Multi-Signature Wallet System

A comprehensive multi-signature wallet system built on the Stacks blockchain using Clarity smart contracts. This system provides secure, decentralized wallet management with configurable signature requirements and robust transaction validation.

## 🌟 Overview

The Multi-Signature Wallet System consists of two core smart contracts that work together to provide enhanced security through distributed transaction approval:

- **Multi-Sig Wallet Contract**: Manages wallet creation, ownership, and multi-signature transaction execution
- **Transaction Validator Contract**: Handles transaction validation, signature verification, and approval workflows

## 🏗️ Architecture

### Core Components

1. **Multi-Signature Wallet (`multisig-wallet.clar`)**
   - Wallet creation and management
   - Owner management (add/remove)
   - Signature threshold configuration
   - Transaction execution with required approvals
   - Emergency functions

2. **Transaction Validator (`transaction-validator.clar`)**
   - Transaction proposal and tracking
   - Signature collection and verification
   - Approval status management
   - Transaction state management

## 🔧 Features

### Multi-Signature Wallet Features
- **Configurable Signature Threshold**: Set required number of signatures (1-10 owners)
- **Dynamic Owner Management**: Add/remove wallet owners with consensus
- **Secure Transaction Execution**: Execute transactions only with sufficient approvals
- **Emergency Recovery**: Built-in mechanisms for emergency access
- **Balance Management**: Track and manage wallet balances
- **Event Logging**: Comprehensive transaction and approval logging

### Transaction Validator Features
- **Transaction Proposals**: Create and manage transaction proposals
- **Signature Verification**: Validate owner signatures against proposals
- **Approval Workflows**: Track approval status and signature collection
- **Transaction States**: Manage pending, approved, and executed transaction states
- **Timeout Management**: Handle transaction proposal timeouts
- **Duplicate Prevention**: Prevent duplicate transaction proposals

## 🚀 Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js (for testing)
- Git

### Installation

1. Clone the repository:
```bash
git clone https://github.com/adetutuadediji8/multi-signature-wallet-system.git
cd multi-signature-wallet-system
```

2. Install dependencies:
```bash
npm install
```

3. Check contract syntax:
```bash
clarinet check
```

4. Run tests:
```bash
npm test
```

## 📝 Usage

### Creating a Multi-Signature Wallet

```clarity
;; Create a new multi-sig wallet with 3 owners requiring 2 signatures
(contract-call? .multisig-wallet create-wallet 
    (list 'SP1... 'SP2... 'SP3...) 
    u2)
```

### Proposing a Transaction

```clarity
;; Propose a new transaction
(contract-call? .transaction-validator propose-transaction
    wallet-id
    recipient-address
    amount
    memo)
```

### Approving a Transaction

```clarity
;; Approve a pending transaction
(contract-call? .transaction-validator approve-transaction
    transaction-id
    signature)
```

### Executing a Transaction

```clarity
;; Execute an approved transaction
(contract-call? .multisig-wallet execute-transaction
    transaction-id)
```

## 🔒 Security Features

- **Signature Verification**: All transactions require valid signatures from wallet owners
- **Threshold Management**: Configurable signature requirements (minimum 1, maximum based on owner count)
- **Owner Validation**: Strict validation of wallet ownership
- **Transaction Integrity**: Immutable transaction proposals with hash verification
- **Access Control**: Role-based access control for all wallet operations
- **Emergency Safeguards**: Built-in emergency recovery mechanisms

## 🧪 Testing

The system includes comprehensive tests covering:

- Wallet creation and management
- Owner addition/removal
- Transaction proposal and approval
- Signature verification
- Edge cases and error conditions
- Security vulnerabilities

Run tests with:
```bash
clarinet test
npm test
```

## 📊 Contract Specifications

### Data Structures

#### Wallet Structure
```clarity
{
  owners: (list principal),
  signature-threshold: uint,
  transaction-count: uint,
  created-at: uint,
  is-active: bool
}
```

#### Transaction Structure
```clarity
{
  wallet-id: uint,
  to: principal,
  amount: uint,
  memo: (string-ascii 256),
  approvals: uint,
  executed: bool,
  created-at: uint,
  expires-at: uint
}
```

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🔗 Resources

- [Stacks Documentation](https://docs.stacks.co/)
- [Clarity Language Reference](https://docs.stacks.co/clarity/)
- [Clarinet Documentation](https://docs.hiro.so/clarinet/)

## ⚠️ Disclaimer

This smart contract system is provided for educational and development purposes. Always conduct thorough testing and security audits before deploying to mainnet. The authors are not responsible for any loss of funds or security breaches.

## 📞 Support

For support, questions, or contributions, please open an issue on GitHub or contact the development team.

---

Built with ❤️ using Clarity and Stacks blockchain technology.
