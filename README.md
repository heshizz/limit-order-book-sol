# limit-order-book-sol

A single-file Solidity limit order book. Makers place bids or asks and lock
the matching funds in escrow; cancelling returns the escrow. Matching happens
off-chain, the contract only records orders and settles custody.

## Quick start

git clone https://github.com/heshizz/limit-order-book-sol
cd limit-order-book-sol
python3 compile.py

Sample run:

$ python3 compile.py
solc 0.8.24 detected
compiling LimitOrderBook.sol
wrote out/LimitOrderBook.bin (6.1 KiB)
wrote out/LimitOrderBook.abi (4.3 KiB)
compiled 1 contract, 0 warnings

## How it works

Each order stores maker, side, price, amount, and creation time. A bid escrows
`price * amount` quote tokens; an ask escrows `amount` base tokens. The book
never moves funds between makers: settlement is left to an off-chain matcher
that later calls into a settlement contract, or to the operator's own tooling.

Validation is deliberately narrow:

- amount must be greater than zero and at most `MAX_AMOUNT` (1e24 base units)
- price must sit between `MIN_PRICE` (1) and `MAX_PRICE` (1e18)
- only the maker can cancel, and only while the order is active

## Contract surface

| Function | Kind | Notes |
| --- | --- | --- |
| place(isBid, price, amount) | write | pulls escrow, emits OrderPlaced |
| cancel(orderId) | write | maker only, refunds full escrow |
| batchCancel(orderIds) | write | skips unknown or foreign ids |
| getOrder(orderId) | view | reverts for unknown ids |
| getOrdersByMaker(maker) | view | includes closed orders |
| escrowRequired(isBid, price, amount) | view | preview of the locked amount |
| setPaused(bool) | admin | placement only; cancels stay open |
| transferOwnership(address) | admin | rejects the zero address |

## Events

OrderPlaced and OrderCancelled carry the order id and maker as indexed
topics, so a log subscriber can rebuild state without storage reads. See
docs/event-catalog.md for the field layout and polling notes.

## Project layout

- LimitOrderBook.sol - the whole contract, no imports
- compile.py - thin wrapper around solc --bin --abi
- docs/gas-and-storage.md - storage packing and refund costs
- docs/event-catalog.md - event fields and log filtering
- docs/deployment-checklist.md - pre-deploy checks

## Development

solc --bin --abi LimitOrderBook.sol
python3 compile.py --check

There is no Foundry or Hardhat config on purpose. Any solc 0.8.20 or newer
builds the file as-is; the helper only saves the artifacts.

## Limits

Prices are integer quote units, so fractional ticks are the caller's problem.
The contract does not match orders, take fees, or upgrade. MIT licensed.
