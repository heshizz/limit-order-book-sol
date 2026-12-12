# Gas and storage notes

Numbers below come from solc 0.8.24 with the optimizer disabled, so they
are upper bounds rather than targets.

## Struct layout

An Order uses three storage slots:

| Slot | Fields | Bytes used |
| --- | --- | --- |
| 0 | maker, isBid, active | 22 |
| 1 | price, amount | 32 |
| 2 | createdAt | 8 |

The ten spare bytes in slot 0 are not enough for a uint128, so price starts
a fresh slot. Packing a smaller tick type would recover that space but
would also cap the price range.

## Write costs

- place: one cold SSTORE pair for the order, one mapping insert for the
  maker index, plus the escrow transfer. Budget roughly 90k to 120k gas.
- cancel: one warm SSTORE to clear active, one token transfer, one event.
  Expect roughly 45k to 60k gas depending on the token implementation.
- batchCancel: saves the 21k transaction base cost per order but repeats
  the transfer and event cost, so it pays off above three orders.

## Refunds

Cancel refunds the full escrow. The contract keeps no fee and no dust, so
the token balance should return to the pre-place value after every cancel.
If a token takes a transfer fee the invariant breaks; deploy only with
plain ERC-20 tokens.

A reverting transfer undoes the whole cancel, so the order stays active and
a retried cancel is safe. That ordering matters for tokens that revert on
insufficient balance instead of returning false.
