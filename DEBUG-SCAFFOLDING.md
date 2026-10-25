# Debug scaffolding on rp6-wake

Instrumentation added while chasing RP6 suspend/resume, display and Wi-Fi problems. None of it is a
fix: each entry is here so it can be removed once the thing it watches is stable. Add an entry
whenever something is switched on for debugging (shipped or only on the device), and delete the
entry with the thing.

## Shipped in packages

| What | Where | Cost | Remove when |
|---|---|---|---|
| `005-resume-timing` sleep hooks + `pocknix-resume-wifi`: turn on `pm_print_times` and `pm_debug_messages` for each sleep, then log wake-to-thaw time, the PM phase totals, the slowest device callbacks and the Wi-Fi reconnect time to kmsg and `/var/log/pocknix-resume.log` | bsp-common (`resume-timing-pre`/`-post`, `pocknix-resume-wifi`), 3c8806a | Two kmsg lines per device per PM phase on every sleep; a background job per wake | Wake time and Wi-Fi reconnect are settled |
| `LOG_BUF_SHIFT 19` (512 KiB printk buffer) | `kernel/sm8550/config-delta`, af7c058 | 384 KiB of RAM | With `005-resume-timing`, which is the only reason for it |
| `003-sdam-debug` "quiet" variant: PMIC SDAM breadcrumb (0x01 entering suspend, 0xFF after resume) at offset 0x50 of `spmi_sdam0` | bsp-common (`sdam-debug-pre`/`-post`), the hooks are upstream's, cb3021f quietened them | Two PMIC register writes per sleep | Upstream's call; it told us the 2026-10-25 12:56 hang was in the kernel PM path |
| Crash-log kernel: ramoops region (RP6 DT `ramoops_region`, 2 MiB, kernel-placed) + patch 1102, `PSTORE_RAM`/`PSTORE_CONSOLE` built in, `DPM_WATCHDOG` (warn 10 s, panic 30 s), `PANIC_TIMEOUT=10`, `EXPERT` (only to reach `DPM_WATCHDOG`), `config-assert` | kernel: `kernel/sm8550/config-delta`, `config-assert`, `kernel/common/patches/1102-*`, `qcs8550-retroidpocket-rp6.dts`; f67abda | 2 MiB of RAM; console writes to ramoops; a stuck suspend callback now panics and reboots instead of hanging | No unexplained suspend hang for a long stretch. Tested 2026-10-25: a normal (cold) reboot clears the region; **never use `/sys/kernel/reboot/mode` warm**, it halts the device ("Reboot failed -- System halted", black screen until a forced power-off); the console log did survive that forced power-off, with bit errors (no ecc-size set). A panic's automatic reboot likely loses it |

`004-drain-log` (charge used per sleep) is upstream's and not ours to remove.

## On the device only (gone at reboot unless noted)

| What | Started | Notes |
|---|---|---|
| ~~`bt-power-watch`: `dbus-monitor --system` for `org.bluez.Adapter1` `Powered` changes, to `/run/bt-power-watch.log`~~ | 2026-10-25 | Ended by the 17:18 reboot before Bluetooth re-enabled itself. Re-arm if it recurs |
| `/var/log/pocknix-resume.log` | with `005-resume-timing` | Persistent, capped by the hook; delete with the hook |
| kprobes `usbdbg/*` (combo PHY switch/mux/com_init/com_exit/usb_power_on/off, `pmic_glink_altmode_worker`, UCSI connector change and resume work, `typec_set_orientation`, `dwc3_core_soft_reset` + return value) and `power/suspend_resume`, 4 MiB trace buffer | 2026-10-25 | To see whether Type-C events reconfigure the combo PHY during a resume (dwc3 soft reset failures on the charger); re-armed with orientation arguments and `dwc3_core_soft_reset.part.0` + return. Off: `echo 0 > /sys/kernel/tracing/events/usbdbg/enable`, `echo > /sys/kernel/tracing/kprobe_events`, or reboot |
| `/home/deck/usbdbg-arm.sh` (persistent file): re-arms the usbdbg kprobes (now 33: also dwc3 resume chain, generic `phy_init`/`phy_exit`/`phy_power_on`/`phy_power_off` with PHY name and counts via BTF, eUSB2 PHY and repeater) and the dynamic debug below after a reboot | 2026-10-25 | Delete the file when the dwc3 investigation is over |
| SSC sensors test: `~/sensors-test/` (RP6 file tree, verbose hexagonrpcd builds, logs), `/etc/systemd/system/hexagonrpcd-adsp-sensorspd.service.d/sensors-test.conf` (runs the test build at boot, logging to `~/sensors-test/rpcd-boot.log`) and its enable symlink, `/run/udev/rules.d/81-ssc-accel-test.rules` (gone at reboot) | 2026-10-26 | Persistent until removed: `systemctl disable hexagonrpcd-adsp-sensorspd`, delete the drop-in and `~/sensors-test` once the packaged sensor support is installed |
| Dynamic debug on `ucsi.c`, `ucsi_glink.c`, `phy-qcom-qmp-combo.c` (`/sys/kernel/debug/dynamic_debug/control`) | 2026-10-25 | Logs what UCSI reports changed on each connector event and the combo PHY's mode switches. Off: the same lines with `-p`, or reboot |
| ~~kprobes `leddbg/*` (`htr3212_resume`, `htr3212_init_regs`, `regulator_enable`) and `power/suspend_resume`~~ | 2026-10-25 | Removed after the A/B: the stick LED chips cost ~62 ms of the resume phase; patch 1107 |
| ~~GPIO tracepoints (`events/gpio/gpio_value`, `gpio_direction`), 64 KiB trace buffer~~ | 2026-10-25 | Turned off after one sleep: WLAN-enable (gpio80) drops in suspend; PERST# (gpio94) is released 160 ms after it rises |

## Not scaffolding, listed so nobody hunts for it

- `pm8941-pwrkey` `suspend_guard` sysfs attribute (patch 1100) and `pocknix-pwrkey-guard.service`: the double-press cancel, a feature.
- `panel_visionox_vtdr6130_cog.dimming` module parameter (patch 1103): the runtime off switch for panel dimming, a feature.
