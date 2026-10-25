# Debug scaffolding on rp6-wake

Instrumentation added while chasing RP6 suspend/resume, display and Wi-Fi problems. None of it is a
fix: each entry is here so it can be removed once the thing it watches is stable. Add an entry
whenever something is switched on for debugging (shipped or only on the device), and delete the
entry with the thing.

## Shipped in packages

| What | Where | Cost | Remove when |
|---|---|---|---|
| `003-sdam-debug` "quiet" variant: PMIC SDAM breadcrumb (0x01 entering suspend, 0xFF after resume) at offset 0x50 of `spmi_sdam0` | bsp-common (`sdam-debug-pre`/`-post`), the hooks are upstream's, cb3021f quietened them | Two PMIC register writes per sleep | Upstream's call; it told us the 2026-10-25 12:56 hang was in the kernel PM path |
| Crash-log kernel: ramoops region (RP6 DT `ramoops_region`, 2 MiB, kernel-placed) + patch 1102, `PSTORE_RAM`/`PSTORE_CONSOLE` built in, `DPM_WATCHDOG` (warn 10 s, panic 30 s), `PANIC_TIMEOUT=10`, `EXPERT` (only to reach `DPM_WATCHDOG`), `config-assert` | kernel: `kernel/sm8550/config-delta`, `config-assert`, `kernel/common/patches/1102-*`, `qcs8550-retroidpocket-rp6.dts`; f67abda | 2 MiB of RAM; console writes to ramoops; a stuck suspend callback now panics and reboots instead of hanging | No unexplained suspend hang for a long stretch. Tested 2026-10-25: a normal (cold) reboot clears the region; **never use `/sys/kernel/reboot/mode` warm**, it halts the device ("Reboot failed -- System halted", black screen until a forced power-off); the console log did survive that forced power-off, with bit errors (no ecc-size set). A panic's automatic reboot likely loses it |

`004-drain-log` (charge used per sleep) is upstream's and not ours to remove.

## On the device only (gone at reboot unless noted)

| What | Started | Notes |
|---|---|---|

## Not scaffolding, listed so nobody hunts for it

- `pm8941-pwrkey` `suspend_guard` sysfs attribute (patch 1100) and `pocknix-pwrkey-guard.service`: the double-press cancel, a feature.
- `panel_visionox_vtdr6130_cog.dimming` module parameter (patch 1103): the runtime off switch for panel dimming, a feature.
