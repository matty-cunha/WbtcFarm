# WbtcFarm

A high-liquidity Automated Market Maker (AMM) pool for trading tokenized Wrapped BTC (WBTC) on the Stacks blockchain, optimized for yield generation.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

WbtcFarm is a decentralized exchange (DEX) pool built on Stacks using the Clarity smart contract language. It implements the constant product market maker formula (x * y = k) to enable trustless token swaps between STX and WBTC while generating yield for liquidity providers through trading fees.

## Features

### Core Trading Features
- **Bidirectional Token Swaps**: Swap STX for WBTC and WBTC for STX with automated price discovery
- **Constant Product AMM**: Uses the proven x * y = k formula for price calculation
- **Slippage Protection**: Built-in minimum output parameters to protect against unfavorable price movements

### Liquidity Management
- **LP Token System**: Fungible LP tokens (`wbtc-farm-lp`) represent proportional pool ownership
- **Flexible Liquidity**: Add or remove liquidity with automatic ratio calculation
- **Position Tracking**: Individual LP positions tracked with entry points for accurate yield calculation

### Yield Generation
- **Trading Fee Distribution**: 0.30% swap fee distributed to liquidity providers
- **Cumulative Yield Index**: Efficient yield tracking mechanism for fair reward distribution
- **Claimable Rewards**: Separate reward claiming system for accumulated fees

### Administrative Controls
- **Emergency Pause**: Contract owner can pause trading operations
- **Protocol Fee Collection**: 0.05% protocol fee for sustainable development
- **Fee Withdrawal**: Owner can withdraw accumulated protocol fees

## Technical Specifications

| Specification | Value |
|--------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Swap Fee | 0.30% (30 basis points) |
| Protocol Fee | 0.05% (5 basis points) |
| Precision | 1,000,000 |
| LP Token | wbtc-farm-lp (fungible) |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Caller is not contract owner |
| u101 | err-insufficient-balance | Insufficient token balance |
| u102 | err-insufficient-liquidity | Pool has insufficient liquidity |
| u103 | err-slippage-exceeded | Output below minimum threshold |
| u104 | err-zero-amount | Input amount is zero |
| u105 | err-pool-empty | Pool has no liquidity |
| u106 | err-invalid-token | Invalid token specified |
| u107 | err-same-token | Cannot swap same token |
| u108 | err-paused | Contract is paused |
| u109 | err-already-initialized | Pool already initialized |
| u110 | err-not-initialized | Pool not yet initialized |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v1.0.0 or higher)
- [Node.js](https://nodejs.org/) (v16 or higher)
- [npm](https://www.npmjs.com/) or [yarn](https://yarnpkg.com/)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-username/WbtcFarm.git
cd WbtcFarm
```

2. Install dependencies:
```bash
cd WbtcFarm_contract
npm install
```

3. Verify the installation:
```bash
clarinet check
```

### Running Tests

Execute the test suite using Vitest:
```bash
npm test
```

Or run tests with Clarinet:
```bash
clarinet test
```

## Usage

### Initializing the Pool

The pool must be initialized with initial liquidity before any trading can occur:

```clarity
(contract-call? .WbtcFarm initialize-pool u1000000 u100)
```

This creates the initial liquidity with 1,000,000 STX and 100 WBTC (adjust amounts based on decimals).

### Adding Liquidity

Add liquidity to earn trading fees:

```clarity
;; Add 500,000 STX worth of liquidity, expect at least 450,000 LP tokens
(contract-call? .WbtcFarm add-liquidity u500000 u450000)
```

### Removing Liquidity

Withdraw your position from the pool:

```clarity
;; Remove 100,000 LP tokens, expect minimum outputs
(contract-call? .WbtcFarm remove-liquidity u100000 u90000 u9)
```

### Swapping Tokens

**Swap STX for WBTC:**
```clarity
;; Swap 10,000 STX for at least 1 WBTC
(contract-call? .WbtcFarm swap-stx-for-wbtc u10000 u1)
```

**Swap WBTC for STX:**
```clarity
;; Swap 5 WBTC for at least 45,000 STX
(contract-call? .WbtcFarm swap-wbtc-for-stx u5 u45000)
```

### Getting Quotes

Check expected swap outputs before executing:

```clarity
;; Get quote for swapping 10,000 STX
(contract-call? .WbtcFarm get-stx-to-wbtc-quote u10000)

;; Get quote for swapping 5 WBTC
(contract-call? .WbtcFarm get-wbtc-to-stx-quote u5)
```

### Claiming Rewards

Claim accumulated yield rewards:

```clarity
(contract-call? .WbtcFarm claim-rewards)
```

## Contract Functions

### Public Functions

#### `initialize-pool`
```clarity
(define-public (initialize-pool (stx-amount uint) (wbtc-amount uint))
```
Initializes the pool with initial liquidity. Can only be called once.

**Parameters:**
- `stx-amount`: Initial STX amount to deposit
- `wbtc-amount`: Initial WBTC amount to deposit

**Returns:** Number of LP tokens minted

---

#### `add-liquidity`
```clarity
(define-public (add-liquidity (stx-amount uint) (min-lp-tokens uint))
```
Adds liquidity to the pool and mints LP tokens.

**Parameters:**
- `stx-amount`: Amount of STX to deposit
- `min-lp-tokens`: Minimum LP tokens expected (slippage protection)

**Returns:** `{ lp-tokens: uint, wbtc-required: uint }`

---

#### `remove-liquidity`
```clarity
(define-public (remove-liquidity (lp-amount uint) (min-stx uint) (min-wbtc uint))
```
Burns LP tokens and returns underlying assets.

**Parameters:**
- `lp-amount`: Number of LP tokens to burn
- `min-stx`: Minimum STX expected
- `min-wbtc`: Minimum WBTC expected

**Returns:** `{ stx-returned: uint, wbtc-returned: uint }`

---

#### `swap-stx-for-wbtc`
```clarity
(define-public (swap-stx-for-wbtc (stx-amount uint) (min-wbtc-out uint))
```
Swaps STX for WBTC using the constant product formula.

**Parameters:**
- `stx-amount`: Amount of STX to swap
- `min-wbtc-out`: Minimum WBTC expected (slippage protection)

**Returns:** `{ wbtc-out: uint, fee-paid: uint }`

---

#### `swap-wbtc-for-stx`
```clarity
(define-public (swap-wbtc-for-stx (wbtc-amount uint) (min-stx-out uint))
```
Swaps WBTC for STX using the constant product formula.

**Parameters:**
- `wbtc-amount`: Amount of WBTC to swap
- `min-stx-out`: Minimum STX expected (slippage protection)

**Returns:** `{ stx-out: uint, fee-paid: uint }`

---

#### `claim-rewards`
```clarity
(define-public (claim-rewards)
```
Claims accumulated yield rewards for the caller.

**Returns:** `{ stx-claimed: uint, wbtc-claimed: uint }`

---

#### `set-paused` (Admin)
```clarity
(define-public (set-paused (paused bool))
```
Pauses or unpauses the contract. Owner only.

**Parameters:**
- `paused`: True to pause, false to unpause

---

#### `withdraw-protocol-fees` (Admin)
```clarity
(define-public (withdraw-protocol-fees)
```
Withdraws accumulated protocol fees to owner. Owner only.

**Returns:** `{ stx-withdrawn: uint, wbtc-withdrawn: uint }`

### Read-Only Functions

#### `get-pool-info`
```clarity
(define-read-only (get-pool-info))
```
Returns current pool state including reserves, LP supply, and status.

**Returns:**
```clarity
{
  stx-balance: uint,
  wbtc-balance: uint,
  lp-supply: uint,
  is-paused: bool,
  initialized: bool
}
```

---

#### `get-lp-position`
```clarity
(define-read-only (get-lp-position (user principal)))
```
Returns LP position details for a specific user.

---

#### `get-pending-rewards`
```clarity
(define-read-only (get-pending-rewards (user principal)))
```
Returns pending yield rewards for a user.

---

#### `get-stx-to-wbtc-quote`
```clarity
(define-read-only (get-stx-to-wbtc-quote (stx-amount uint)))
```
Calculates expected WBTC output for a given STX input.

---

#### `get-wbtc-to-stx-quote`
```clarity
(define-read-only (get-wbtc-to-stx-quote (wbtc-amount uint)))
```
Calculates expected STX output for a given WBTC input.

---

#### `get-exchange-rate`
```clarity
(define-read-only (get-exchange-rate))
```
Returns current STX/WBTC exchange rate with precision scaling.

---

#### `get-protocol-fees`
```clarity
(define-read-only (get-protocol-fees))
```
Returns accumulated protocol fees.

---

#### `calculate-lp-tokens`
```clarity
(define-read-only (calculate-lp-tokens (stx-amount uint)))
```
Calculates LP tokens that would be minted for a given STX deposit.

## Deployment Guide

### Local Development (Devnet)

1. Start the Clarinet console:
```bash
cd WbtcFarm_contract
clarinet console
```

2. Deploy and test interactively in the REPL environment.

### Testnet Deployment

1. Configure your testnet settings in `settings/Testnet.toml`

2. Generate deployment plan:
```bash
clarinet deployments generate --testnet
```

3. Apply deployment:
```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Ensure thorough testing on testnet

2. Configure mainnet settings in `settings/Mainnet.toml`

3. Generate and review deployment plan:
```bash
clarinet deployments generate --mainnet
```

4. Apply deployment (requires STX for transaction fees):
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment

After deployment, initialize the pool:

1. Call `initialize-pool` with desired initial liquidity
2. Verify pool state using `get-pool-info`
3. Monitor initial trades and liquidity additions

## Security Notes

### Important Considerations

1. **Immutable Owner**: The contract owner is set at deployment (`tx-sender`) and cannot be changed. Ensure deployment from the correct wallet.

2. **Slippage Protection**: Always use appropriate `min-*` parameters to protect against sandwich attacks and price manipulation.

3. **Impermanent Loss**: Liquidity providers are subject to impermanent loss when token prices diverge. Understand this risk before providing liquidity.

4. **Reentrancy**: The contract uses Clarity's native protections against reentrancy attacks.

5. **Integer Overflow**: Clarity's native uint type prevents overflow, but be aware of precision loss in calculations.

6. **Oracle-Free Design**: Prices are determined solely by pool reserves, making the contract vulnerable to price manipulation in low-liquidity scenarios.

### Best Practices

- Always check quotes before executing swaps
- Use conservative slippage tolerances (1-3%) for better protection
- Monitor pool reserves before large operations
- Consider gas costs when claiming small reward amounts
- Verify contract address before interacting on mainnet

### Audit Status

This contract has not been audited. Use at your own risk. A professional security audit is recommended before mainnet deployment with significant value.

### Emergency Procedures

The contract owner can pause operations using `set-paused` in case of:
- Discovered vulnerabilities
- Abnormal trading patterns
- Required upgrades or maintenance

Users can still withdraw liquidity when paused, but new swaps and deposits are blocked.

## Contributing

Contributions are welcome! Please submit pull requests with:
- Clear description of changes
- Test coverage for new features
- Documentation updates as needed

## License

This project is licensed under the MIT License - see the LICENSE file for details.

---

Built on the Stacks blockchain using Clarity smart contracts.
