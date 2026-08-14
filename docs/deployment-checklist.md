# Deployment checklist

Run through this list before any mainnet deploy.

1. Build with the pinned compiler and confirm the bytecode hash matches
   the audited artifact.
2. Pass the base and quote token addresses to the constructor. Both must
   be non-zero; the contract rejects the zero address.
3. Confirm token decimals. Prices are integer quote units per base unit,
   so a six-decimal quote token needs prices scaled by 1e6.
4. Decide the pause policy. setPaused only blocks placement; cancels stay
   open so makers can always exit.
5. Transfer ownership to the multisig, then verify the OwnershipTransferred
   event on the explorer.
6. Place one small bid, cancel it, and check that the escrow came back to
   the maker wallet before opening the book.
