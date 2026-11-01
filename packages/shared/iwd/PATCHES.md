# iwd patches

What this package carries and why, one entry per patch. How each patch works is in its header.

## Base

3.12 tarball (Arch's build)

It shadows the base by repo order and conflicts with any pocknix-base-lock but the one it was
built against (a base move stops -Syu until it is rebuilt).

Last rebased: 2026-10-25 (3.12).

## Carried

- **0001, 0002, 0003, 0004** Arch's iwd 3.12 security and parser fixes (rrm beacon report
  overflow, HE capabilities off-by-one, FT MDE comparison, FTE sub-element underflow).
  Source: Arch's build, verbatim. Drop: with Arch's.
- **0005** Wifi reconnects after resume without a ~10 s wait: an empty quick scan is retried once
  (~200 ms) before the passive full scan. After resume the WCN7850, left on world rules, sometimes
  ends the quick scan's dwell early and misses the AP. Source: ours; upstream: not filed.
  Drop: the condition is in the patch header.

## Not taken

None.

## Retired numbers

None.
