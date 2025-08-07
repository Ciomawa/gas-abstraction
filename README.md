# STX Gas Abstraction Layer

This smart contract implements a gas abstraction layer on the Stacks blockchain, allowing users to sponsor transactions and relayers to pay network fees on their behalf. It enables relayer-based transaction fees for improved user onboarding.

## Table of Contents

* [Overview](#overview)
* [Features](#features)
* [Data Structures](#data-structures)
* [Constants and Variables](#constants-and-variables)
* [Public Functions](#public-functions)
* [Read-only Functions](#read-only-functions)
* [Deployment](#deployment)
* [Usage Examples](#usage-examples)
* [Security Considerations](#security-considerations)
* [License](#license)

## Overview

The STX Gas Abstraction Layer contract separates the sponsorship of transaction fees from their execution by users. Relayers register and maintain balances to cover transaction costs, while users receive credits from sponsors. When a user initiates a transaction, a relayer executes it and collects fees according to configured rates.

## Features

* Relayer registration with configurable fee rates
* Relayer deposits and withdrawals
* Sponsorship of user transaction credits
* Execution of user transactions by relayers
* Protocol-level fee split between protocol and relayer
* Transaction history recording
* Ability to toggle relayer activity status
* Administrative update of protocol fee rate

## Data Structures

* **relayers** (map from principal to record): stores relayer details

  * `balance: uint` – STX balance held by relayer
  * `fee-rate: uint` – relayer fee in basis points (max 1000 = 10%)
  * `active: bool` – whether relayer is active
  * `total-transactions: uint` – count of transactions processed

* **user-credits** (map from principal to record): stores user sponsorship credits

  * `balance: uint` – available STX credit for fees and transaction value
  * `sponsor: optional principal` – address of sponsoring account

* **transaction-history** (map from uint to record): logs each transaction

  * `user: principal` – user initiating the transaction
  * `relayer: principal` – relayer executing the transaction
  * `amount: uint` – STX transferred to recipient
  * `fee: uint` – total fee charged by relayer
  * `block-height: uint` – block height when transaction executed

* **next-tx-id** (data var): auto-incremented ID for transaction records

* **protocol-fee-rate** (data var): protocol’s share of relayer fee in basis points

## Constants and Variables

* `CONTRACT_OWNER`: deployer of the contract

* Error codes:

  * `ERR_UNAUTHORIZED (u100)`
  * `ERR_INSUFFICIENT_BALANCE (u101)`
  * `ERR_INVALID_RELAYER (u102)`
  * `ERR_INVALID_AMOUNT (u103)`
  * `ERR_RELAYER_NOT_FOUND (u104)`
  * `ERR_USER_NOT_FOUND (u105)`

* `protocol-fee-rate`: initialized to 50 (0.5%), max 500 (5%)

## Public Functions

### `register-relayer(fee-rate: uint)`

Registers the caller as a relayer with a specified fee rate (1–1000 basis points).

### `deposit-to-relayer(amount: uint)`

Deposits STX from caller into their relayer balance.

### `sponsor-user(user: principal, amount: uint)`

Transfers STX from sponsor to contract, crediting a user’s account for future transactions.

### `execute-sponsored-transaction(user: principal, amount: uint, recipient: principal)`

Relayer pays network fees and transfers `amount` STX to `recipient` on behalf of `user`. Deductions include:

* Relayer fee = `amount * fee-rate / 10000`
* Protocol fee = `relayer fee * protocol-fee-rate / 10000`

### `withdraw-relayer-balance(amount: uint)`

Allows relayer to withdraw available balance back to their principal address.

### `toggle-relayer-status()`

Enables or disables relayer activity.

### `update-protocol-fee(new-fee: uint)`

Owner-only function to adjust `protocol-fee-rate` (max 500 basis points).

## Read-only Functions

* `get-relayer-info(relayer: principal)`
* `get-user-credits(user: principal)`
* `get-transaction(tx-id: uint)`
* `get-protocol-fee-rate()`
* `calculate-fee(amount: uint, relayer: principal)`

## Deployment

1. Compile the contract with the Stacks CLI.
2. Deploy to the desired network (testnet or mainnet).
3. Note the contract address for interaction.

## Usage Examples

```bash
# Register a relayer with 1% fee
avastacks call read-only contract register-relayer 100

# Deposit 100 STX to relayer balance
avastacks call read-only contract deposit-to-relayer 100

# Sponsor a user with 50 STX
avastacks call read-only contract sponsor-user 'SP2...' 50

# Execute transaction on behalf of user
avastacks call read-only contract execute-sponsored-transaction 'SP3...' 10 'SP4...'

# Withdraw earnings
avastacks call read-only contract withdraw-relayer-balance 5
```

## Security Considerations

* Ensure relayers maintain sufficient balance prior to executing transactions.
* Sponsors must trust relayers not to misuse credits.
* Protocol fee governance controlled by contract owner.

