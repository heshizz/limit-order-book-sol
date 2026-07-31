# Event catalog

Three events matter for indexing. All order identifiers are monotonically
increasing and never reused.

## OrderPlaced

| Field | Type | Indexed |
| --- | --- | --- |
| orderId | uint256 | yes |
| maker | address | yes |
| isBid | bool | no |
| price | uint128 | no |
| amount | uint128 | no |

Subscribe by maker to follow one trader, or by orderId for a single order.

## OrderCancelled

Carries orderId, maker, and the refunded amount. The refunded value is the
same number that was escrowed at placement time, so an indexer can close
the position without re-reading storage.

## PausedSet and OwnershipTransferred

Administrative events. They are emitted rarely, so a slow poller is fine.

## Polling notes

Logs are cheap to re-scan from the deployment block. Keep the block range
under 10k per request for public RPC endpoints and deduplicate by
transaction hash plus log index.
