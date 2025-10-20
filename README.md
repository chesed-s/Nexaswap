# Nexaswap – Automated Market Maker (AMM) Smart Contract

## Overview

**Nexaswap** is a **Clarity-based Automated Market Maker (AMM)** smart contract that enables **token swapping, liquidity provision, and fee collection** without intermediaries. It implements a constant-product formula similar to Uniswap (x * y = k), allowing users to create liquidity pools, trade between SIP-010 tokens, and earn proportional rewards from swap fees.

The system supports **multiple token pairs**, **liquidity tracking**, **fee aggregation**, and **automated pricing**, providing a decentralized and efficient exchange mechanism on the Stacks blockchain.

---

## Key Features

* **Create Liquidity Pools:** Any user can initialize a pool between two SIP-010 tokens.
* **Add & Remove Liquidity:** Liquidity providers deposit and withdraw tokens while earning shares in the pool.
* **Token Swapping:** Traders can swap between supported token pairs using an automated pricing curve.
* **Dynamic Pricing:** Maintains token reserves following the invariant formula *x·y = k*.
* **Fee Collection:** Each trade deducts a 0.3% fee added to the protocol’s global fee balance.
* **Pool and Position Tracking:** Tracks liquidity pools, token pairs, user shares, and reserve updates.

---

## Core Components

### Constants

| Constant            | Description                                    |
| ------------------- | ---------------------------------------------- |
| `MINIMUM-LIQUIDITY` | Minimum liquidity threshold for pools (u1000). |
| `FEE-RATE`          | Trading fee rate (0.3%).                       |

---

### Error Codes

| Code    | Description                          |
| ------- | ------------------------------------ |
| `u1200` | Insufficient liquidity in pool.      |
| `u1201` | Slippage exceeded.                   |
| `u1202` | Invalid amount provided.             |
| `u1203` | Liquidity pool not found.            |
| `u1204` | Insufficient balance.                |
| `u1205` | Zero liquidity error.                |
| `u1206` | Below minimum liquidity requirement. |

---

### Data Variables

| Variable              | Description                                           |
| --------------------- | ----------------------------------------------------- |
| `pool-counter`        | Total number of created pools.                        |
| `total-fee-collected` | Aggregate of trading fees collected across all pools. |

---

### Data Maps

| Map                   | Description                                               |
| --------------------- | --------------------------------------------------------- |
| `liquidity-pools`     | Stores metadata and reserve data for each liquidity pool. |
| `liquidity-positions` | Tracks liquidity provider shares and timestamps.          |
| `token-pairs`         | Maps token pairs to pool IDs for quick lookup.            |

---

## Core Functions

### 1. Pool Management

#### `create-pool`

**Purpose:** Initializes a new liquidity pool between two SIP-010 tokens.
**Parameters:**

* `token-a`, `token-b` – SIP-010 token contracts
* `amount-a`, `amount-b` – Initial liquidity amounts
  **Returns:** Pool ID

**Logic:**

* Verifies that token pairs are unique and valid.
* Transfers initial liquidity from the creator to the contract.
* Sets initial reserves and assigns liquidity shares to the creator.
* Registers the pool in `liquidity-pools` and `token-pairs`.

---

### 2. Liquidity Operations

#### `add-liquidity`

**Purpose:** Adds liquidity to an existing pool.
**Parameters:**

* `pool-id`, token references, token amounts, and `min-shares` (slippage protection).
  **Returns:** Minted share quantity and actual contributed token amounts.

**Logic:**

* Calculates optimal contribution ratios.
* Mints proportional pool shares to provider.
* Updates reserves and user liquidity position.

---

#### `remove-liquidity`

**Purpose:** Removes liquidity and returns proportional tokens to provider.
**Parameters:**

* `pool-id`, token references, number of shares, and minimum output thresholds.
  **Returns:** Token amounts withdrawn.

**Logic:**

* Calculates withdrawable token amounts using share ratio.
* Transfers assets to user.
* Updates pool reserves and removes liquidity entry if shares drop to zero.

---

### 3. Token Swapping

#### `swap-tokens`

**Purpose:** Executes swaps between two tokens in a pool.
**Parameters:**

* `pool-id`, input/output tokens, input amount, minimum acceptable output.
  **Returns:** Actual output amount.

**Logic:**

* Calculates output via AMM formula with applied fee.
* Ensures sufficient reserves and slippage limits.
* Transfers input from user and output to user.
* Updates reserves and accumulates fees.

**Formula:**

```
amount-out = (amount-in * (1 - fee)) * reserve-out / (reserve-in + amount-in * (1 - fee))
```

---

### 4. Fee Collection

Fees are automatically deducted from every swap (0.3%) and aggregated into `total-fee-collected` for protocol maintenance or governance use.

---

## Read-Only Functions

| Function                   | Description                                             |
| -------------------------- | ------------------------------------------------------- |
| `get-pool`                 | Returns data for a specific liquidity pool.             |
| `get-liquidity-position`   | Fetches a provider’s liquidity shares and history.      |
| `get-pool-by-tokens`       | Finds a pool using two token contract addresses.        |
| `get-pool-count`           | Returns the total number of created pools.              |
| `get-total-fees-collected` | Displays total protocol fees collected.                 |
| `get-amount-out`           | Estimates swap output for given input before execution. |
| `calculate-share-value`    | Calculates token value corresponding to given shares.   |

---

## Workflow

1. **Create Pool:** A user initializes a token pair pool with deposits.
2. **Add Liquidity:** Others can add matching token ratios to receive shares.
3. **Swap Tokens:** Traders swap between tokens via AMM logic.
4. **Remove Liquidity:** Providers withdraw proportional reserves anytime.
5. **Fee Distribution:** Protocol tracks cumulative trading fees.

---

## Security and Integrity

* **Invariant Enforcement:** Maintains constant product *x·y=k* during swaps.
* **Slippage Control:** User-defined minimum outputs prevent unfavorable trades.
* **Reserve Safety:** Withdrawals restricted to share ownership and liquidity ratio.
* **Transparent Accounting:** All operations stored on-chain via maps.

---

## Contract Summary

| Parameter             | Value                                               |
| --------------------- | --------------------------------------------------- |
| **Contract Name**     | Nexaswap                                            |
| **Language**          | Clarity                                             |
| **Version**           | 1.0.0                                               |
| **Purpose**           | Decentralized token exchange and liquidity protocol |
| **Fee Rate**          | 0.3% per trade                                      |
| **Liquidity Formula** | Constant product (x * y = k)                        |

---

## Example Usage

1. **Create Pool:**

   * Deposit 1000 Token A and 2000 Token B to form a pool.
2. **Add Liquidity:**

   * Another provider adds tokens in same ratio, earning shares.
3. **Swap Tokens:**

   * A user swaps Token A for Token B, paying a 0.3% fee.
4. **Remove Liquidity:**

   * Provider withdraws funds based on current reserve ratio.
