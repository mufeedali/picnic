# kwin patches

What this package carries and why, one entry per patch. How each patch works is in its header.

## Base

6.8.1 tarball (Arch's build, no kdoctools)

It shadows the base by repo order and conflicts with any pocknix-base-lock but the one it was
built against (a base move stops -Syu until it is rebuilt).

Last rebased: 2026-10-24 (6.8.1).

## Carried

- **0001** The power-key long press triggers after kwinrc `[Input] PowerKeyLongPressDelay` ms on a
  precise timer instead of a fixed 1 s (pocknix-desktop-kde ships 500). Source: ours; upstream:
  not filed. Drop: the condition is in the patch header.

## Not taken

None.

## Retired numbers

None.
