# plasma-mobile patches

What this package carries and why, one entry per patch. How each patch works is in its header.

## Base

6.8.1 tarball (Arch's build)

It shadows the base by repo order and conflicts with any pocknix-base-lock but the one it was
built against (a base move stops -Syu until it is rebuilt).

Last rebased: 2026-10-26 (0004).

## Carried

- **0001** Landscape screens get the landscape action drawer instead of the portrait layout with a
  blank minimized quick-settings row: ActionDrawer.mode uses the Mode enum's values instead of
  MobileShell.ActionDrawer, undefined inside ActionDrawer.qml. Source: ours; upstream: not filed.
- **0002** The action drawer's brightness slider no longer stays hidden all session when
  plasmashell starts before powerdevil: the plugin watches powerdevil's bus name instead of the
  BrightnessControl interface name, which nothing registers. Source: ours; upstream: not filed.
- **0003** A full battery on the charger no longer looks unplugged: the status bar icon is drawn
  plugged in whenever BatteryInfo's AC state is. Source: ours; upstream: not filed.
- **0004** No floating rotate button with auto-rotate off (it came up on every turn in sideways
  fullscreen games); picnic-plasma-mobile's Rotate quick setting rotates on demand. Source: ours;
  upstream: not filed.

## Not taken

None.

## Retired numbers

None.
