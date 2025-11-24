# CrossBorderSettlement + Mock Off-Chain Oracle (XWeave-style Demo)

This is a minimal Foundry project that implements:

- `CrossBorderSettlement.sol`: escrow-based settlement contract for stablecoin-backed cross-border payments.
- Foundry tests demonstrating:
  - Happy path (initiate → complete).
  - Refund before expiry.
  - Refund after expiry by anyone.
  - Pause behavior.
- A simple **off-chain mock oracle service** (Node.js + ethers) that:
  - Listens to `PaymentInitiated` events.
  - Simulates an off-chain fiat payout.
  - Calls `markCompleted` on-chain automatically.

## Prerequisites

- Node.js (>= 18)
- Foundry (`forge`, `anvil`): https://book.getfoundry.sh/
- Git (to install OpenZeppelin contracts)

## Setup

```bash
# In project root
forge install OpenZeppelin/openzeppelin-contracts

# Run tests
forge test
```

## Contract: CrossBorderSettlement

Source: `src/CrossBorderSettlement.sol`  
Key features:

- Escrows ERC20 stablecoins for a payment.
- `initiatePayment` locks funds with TTL (time-to-live).
- `markCompleted` (oracle only) releases funds to payout agent after fiat payout.
- `refund` returns funds to sender if:
  - Sender/Oracle calls it, or
  - TTL expires and anyone calls it.
- Roles:
  - `DEFAULT_ADMIN_ROLE`: admin/governance.
  - `ORACLE_ROLE`: off-chain service / backend.
  - `PAUSER_ROLE`: can pause new payments.

## Off-chain mock oracle

Source: `offchain/mock_oracle.js`

This script:

- Connects to an RPC endpoint (Anvil, local node, or testnet).
- Connects as an `ORACLE_ROLE` signer.
- Subscribes to `PaymentInitiated` events.
- For each new payment:
  - Logs the event.
  - Simulates an off-chain payout (mock).
  - Calls `markCompleted(paymentId, offchainRef)` on the contract.

### Off-chain setup

```bash
cd offchain
npm install
```

Create `.env`:

```bash
RPC_URL=http://127.0.0.1:8545
PRIVATE_KEY=0x... # oracle signer private key
CONTRACT_ADDRESS=0x... # deployed CrossBorderSettlement
```

Then:

```bash
node mock_oracle.js
```

Whenever you call `initiatePayment` on the contract, the mock oracle will:

1. See the event on-chain.
2. "Simulate" an off-chain fiat payout.
3. Call `markCompleted` automatically.

You can drive it by:

- Using `forge script` to deploy and initiate payments, or
- Using any wallet / script to call `initiatePayment` directly.
