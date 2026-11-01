# iio-sensor-proxy patches

What this package carries and why, one entry per patch. How each patch works is in its header.

## Base

3.9 tag (Arch's build)

It shadows the base by repo order and conflicts with any pocknix-base-lock but the one it was
built against (a base move stops -Syu until it is rebuilt).

Last rebased: 2026-10-26.

## Carried

- **0001** An early accelerometer client is no longer stranded (no readings, or a NULL-device
  assertion; HasAccelerometer stuck false): sensors are found and opened before the D-Bus name is
  taken. Source: ours; upstream: not filed.

## Not taken

None.

## Retired numbers

None.
