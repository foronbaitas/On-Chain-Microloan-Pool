# 🏦 On-Chain Microloan Pool

A decentralized microloan platform built on Stacks blockchain where community members fund a shared liquidity pool and borrowers can access small loans with competitive interest rates.

## 🌟 Features

- 💰 **Community-Funded Pool**: Users contribute STX to create shared liquidity
- 🔄 **Quick Loans**: Borrow small amounts with collateral-backed security
- 📈 **Reputation System**: Build credit history through successful repayments
- 💎 **Dynamic Interest Rates**: Lower rates for users with higher reputation
- ⚡ **Auto-Liquidation**: Overdue loans are automatically liquidated
- 🎯 **Simple & Transparent**: Minimal fees and clear terms

## 📋 Contract Functions

### 🏗️ Pool Management
- `contribute-to-pool(amount)` - Add STX to the lending pool
- `withdraw-contribution(amount)` - Remove your contribution from the pool
- `get-pool-balance()` - Check total pool liquidity

### 💳 Borrowing
- `request-loan(amount, duration-blocks, collateral)` - Request a new loan
- `repay-loan(loan-id, amount)` - Make loan repayments
- `get-loan-details(loan-id)` - View loan information

### 👥 User Management  
- `get-user-contribution(user)` - Check user's pool contribution
- `get-reputation(user)` - View user's reputation score
- `get-borrower-loans(borrower)` - List all loans for a borrower

### 🔧 Admin
- `liquidate-loan(loan-id)` - Liquidate overdue loans
- `set-platform-fee(new-fee)` - Update platform fee (owner only)

## 🚀 Usage Examples

### Contributing to the Pool
```clarity
(contract-call? .On-Chain-Microloan-Pool contribute-to-pool u1000000)
```

### Requesting a Loan
```clarity
;; Request 100 STX for 1000 blocks with 50 STX collateral
(contract-call? .On-Chain-Microloan-Pool request-loan u100000000 u1000 u50000000)
```

### Repaying a Loan
```clarity
;; Repay 110 STX for loan ID 1 (principal + interest)
(contract-call? .On-Chain-Microloan-Pool repay-loan u1 u110000000)
```

## 💡 Interest Rate System

Interest rates are determined by borrower reputation:
- 🥇 **High Reputation** (5+ successful loans): 5% APR
- 🥈 **Medium Reputation** (3+ successful loans): 7.5% APR  
- 🥉 **New Borrowers** (< 3 successful loans): 10% APR

## 🔒 Security Features

- **Collateral Requirements**: Minimum 50% collateral for all loans
- **Reputation Tracking**: Build credit through successful repayments
- **Auto-Liquidation**: Overdue loans are liquidated to protect the pool
- **Owner Controls**: Platform fee management for sustainability

## 🏃‍♂️ Getting Started

1. **Setup Clarinet**: Make sure you have Clarinet installed
2. **Deploy Contract**: Deploy to local testnet or mainnet
3. **Fund Pool**: Contributors add STX to create liquidity
4. **Start Borrowing**: Users can request loans with appropriate collateral

## 📊 Contract State

The contract maintains:
- Total pool balance across all contributors
- Individual user contributions and reputation scores
- Active loan details with repayment tracking
- Platform fee settings (default: 0.5%)

## 🛡️ Risk Management

- Collateral must be at least 50% of loan amount
- Reputation system encourages timely repayments
- Overdue loans can be liquidated by anyone
- Pool contributors share both risks and returns

---

*Built with ❤️ on Stacks blockchain for financial inclusion and community-driven lending*
