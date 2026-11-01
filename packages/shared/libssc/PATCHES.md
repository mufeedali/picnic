# libssc patches

What this package carries and why, one entry per patch. How each patch works is in its header.

## Base

0.4.4 tag (Arch's build)

It shadows the base like iio-sensor-proxy.

Last rebased: 2026-10-26.

## Carried

- **0001** The accelerometer no longer aborts suspends: libssc requests NO_WAKEUP delivery. WAKEUP
  made the RP6 ADSP raise two SMP2P interrupts per sample (~5/s), and one during suspend entry
  aborted it. Source: ours; upstream: not filed.

## Not taken

None.

## Retired numbers

None.
