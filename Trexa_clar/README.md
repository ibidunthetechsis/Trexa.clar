# Trexa - Decentralized Bounty Platform

![Trexa Logo](https://img.shields.io/badge/Trexa-Bounty%20Platform-blue)
![Version](https://img.shields.io/badge/version-1.0.0-green)
![License](https://img.shields.io/badge/license-MIT-yellow)
![Stacks](https://img.shields.io/badge/Built%20on-Stacks-orange)

Trexa is a decentralized bounty platform built on the Stacks blockchain, enabling users to create, manage, and claim bounties using real Bitcoin through sBTC (Stacks Bitcoin). The platform provides a trustless environment for task-based payments and incentives.

## 🚀 Features

- **Create Bounties**: Post task-based bounties with sBTC rewards
- **Claim Rewards**: Hunters can claim bounties upon completion
- **Time-Based Expiry**: Built-in deadline management with automatic expiration
- **Withdrawal System**: Issuers can withdraw unclaimed bounties
- **Event Tracking**: Comprehensive event logging for transparency
- **Batch Operations**: Efficient querying of multiple bounties
- **Principal Indexing**: Track bounties by issuer and hunter

## 📋 Table of Contents

- [Installation](#installation)
- [Contract Architecture](#contract-architecture)
- [Function Reference](#function-reference)
- [Usage Examples](#usage-examples)
- [Error Codes](#error-codes)
- [Events](#events)
- [Security Considerations](#security-considerations)
- [Testing](#testing)
- [Contributing](#contributing)
- [License](#license)

## 🔧 Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Stacks smart contract development toolkit
- [Stacks CLI](https://docs.stacks.co/stacks-cli) - Command-line interface for Stacks
- Node.js 16+ (for frontend integration)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/trexa
cd trexa
```

2. Initialize Clarinet project:
```bash
clarinet new trexa-bounty
cd trexa-bounty
```

3. Add the Trexa contract:
```bash
# Copy Trexa.clar to contracts/
cp ../Trexa.clar contracts/
```

4. Update `Clarinet.toml`:
```toml
[contracts.trexa]
path = "contracts/Trexa.clar"
```

5. Test the contract:
```bash
clarinet test
```

## 🏗️ Contract Architecture

### Data Structures

#### Bounty Structure
```clarity
{
  issuer: principal,        // Who posted the bounty
  hunter: principal,        // Who can claim the bounty
  reward: uint,            // Reward amount in sBTC
  posted-at: uint,         // Block height when posted
  deadline: uint,          // Expiration block height
  description: (optional (string-ascii 256)), // Task description
  status: (string-ascii 16), // Current status
  claim-tx: (optional (buff 32)) // Claim transaction hash
}
```

#### Status Values
- `"active"` - Bounty is available for claiming
- `"claimed"` - Bounty has been successfully claimed
- `"expired"` - Bounty has passed its deadline
- `"withdrawn"` - Bounty has been withdrawn by issuer

### Storage Maps

1. **bounty-board**: Main storage for all bounty data
2. **bounties-by-issuer**: Index of bounties created by each user
3. **bounties-by-hunter**: Index of bounties assigned to each hunter

## 📚 Function Reference

### Public Functions

#### `post-bounty`
Creates a new bounty on the platform.

```clarity
(post-bounty (reward uint) (duration uint) (description (optional (string-ascii 256))))
```

**Parameters:**
- `reward`: Amount of sBTC to offer as reward (must be > 0)
- `duration`: Duration in blocks before expiry (max 4320 blocks ≈ 30 days)
- `description`: Optional task description (max 256 characters)

**Returns:** `(response uint uint)` - Bounty ID on success

#### `claim-bounty`
Claims a bounty and transfers the reward to the hunter.

```clarity
(claim-bounty (bounty-id uint))
```

**Parameters:**
- `bounty-id`: ID of the bounty to claim

**Returns:** `(response uint uint)` - Bounty ID on success

#### `withdraw-bounty`
Allows the issuer to withdraw an unclaimed bounty.

```clarity
(withdraw-bounty (bounty-id uint))
```

**Parameters:**
- `bounty-id`: ID of the bounty to withdraw

**Returns:** `(response uint uint)` - Bounty ID on success

#### `mark-bounty-expired`
Marks an expired bounty as expired (can be called by anyone).

```clarity
(mark-bounty-expired (bounty-id uint))
```

**Parameters:**
- `bounty-id`: ID of the expired bounty

**Returns:** `(response uint uint)` - Bounty ID on success

### Read-Only Functions

#### `get-bounty`
Retrieves detailed information about a specific bounty.

```clarity
(get-bounty (bounty-id uint))
```

#### `get-issuer-bounties`
Gets all bounty IDs created by a specific issuer.

```clarity
(get-issuer-bounties (issuer principal))
```

#### `get-hunter-bounties`
Gets all bounty IDs assigned to a specific hunter.

```clarity
(get-hunter-bounties (hunter principal))
```

#### `check-bounty-expired`
Checks if a bounty has expired but hasn't been marked as expired.

```clarity
(check-bounty-expired (bounty-id uint))
```

#### `get-multiple-bounties`
Batch retrieval of multiple bounties (useful for UIs).

```clarity
(get-multiple-bounties (bounty-ids (list 20 uint)))
```

## 💡 Usage Examples

### Creating a Bounty

```clarity
;; Post a bounty for 1000000 sBTC satoshis (0.01 sBTC) lasting 1440 blocks (~10 days)
(contract-call? .trexa post-bounty u1000000 u1440 (some "Build a mobile app"))
```

### Claiming a Bounty

```clarity
;; Claim bounty with ID 1
(contract-call? .trexa claim-bounty u1)
```

### Querying Bounties

```clarity
;; Get details of bounty #1
(contract-call? .trexa get-bounty u1)

;; Get all bounties created by a user
(contract-call? .trexa get-issuer-bounties 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Check if bounty is expired
(contract-call? .trexa check-bounty-expired u1)
```

## ⚠️ Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| 200 | ERR-BOUNTY-EXISTS | Bounty already exists |
| 201 | ERR-NOT-ACTIVE | Bounty is not in active status |
| 202 | ERR-INSUFFICIENT-FUNDS | Insufficient funds for operation |
| 203 | ERR-NOT-FOUND | Bounty not found |
| 204 | ERR-UNAUTHORIZED | Unauthorized access |
| 205 | ERR-EXPIRED | Bounty has expired |
| 206 | ERR-INVALID-REWARD | Invalid reward amount |
| 207 | ERR-EMPTY-DESCRIPTION | Empty description provided |
| 208 | ERR-MAX-DURATION-EXCEEDED | Duration exceeds maximum allowed |

## 📊 Events

The contract emits the following events for tracking:

### bounty-posted
```clarity
{
  event: "bounty-posted",
  bounty-id: uint,
  issuer: principal,
  reward: uint
}
```

### bounty-claimed
```clarity
{
  event: "bounty-claimed",
  bounty-id: uint,
  from: principal,
  to: principal,
  reward: uint,
  description: (optional (string-ascii 256))
}
```

### bounty-withdrawn
```clarity
{
  event: "bounty-withdrawn",
  bounty-id: uint,
  issuer: principal
}
```

### bounty-expired
```clarity
{
  event: "bounty-expired",
  bounty-id: uint
}
```

## 🔒 Security Considerations

1. **sBTC Integration**: The contract integrates with the official sBTC token contract for real Bitcoin payments
2. **Authorization**: Only bounty issuers can withdraw their bounties
3. **Time Validation**: Bounties cannot be claimed after expiration
4. **Input Validation**: All user inputs are validated before processing
5. **Atomic Operations**: All state changes happen atomically to prevent inconsistencies

### Best Practices

- Always check bounty status before attempting operations
- Verify sufficient sBTC balance before creating bounties
- Monitor bounty deadlines to prevent expiration
- Use event logs for transaction tracking
