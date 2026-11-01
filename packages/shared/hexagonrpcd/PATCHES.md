# hexagonrpcd patches

What this package carries and why, one entry per patch. How each patch works is in its header.

## Base

upstream `da7a374` (v0.5.0+20, 2026-09-15), packaged here (not in the base)

Picnic's own package.

Last rebased: 2026-10-26.

## Carried

- **0001-0005** The RP6's SSC sensors (accelerometer, auto-rotate) start: HexagonFS serves
  fopen/fwrite/fsync/fremove/ftrunc/frename, and `DIR/sensors/persist` backs the whole of
  `/persist/sensors/registry`; the ADSP's sensors process rewrites its registry on start and
  stalls when writes are refused. Source: upstream PR #27 by Fady Ackad (closed unmerged).
  Drop: when write support lands upstream (#19, #21).

## Not taken

None.

## Retired numbers

None.
