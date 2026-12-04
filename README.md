<h1 align="center">Picnic</h1>

<h3 align="center">An RP6-focused fork of pocknix-os with a mobile-shell desktop mode</h3>

<p align="center">SteamOS gaming mode when you want Steam; a touch-first mobile shell—built to become gamepad-native—when you don't.</p>

<p align="center">
  <a href="LICENSE.md"><img alt="license: GPL-2.0-or-later" src="https://img.shields.io/badge/license-GPL--2.0--or--later-blue"></a>
  <a href="https://github.com/shuuri-labs/pocknix-os"><img alt="upstream: pocknix-os" src="https://img.shields.io/badge/upstream-pocknix--os-2ea44f"></a>
</p>

<p align="center">
  <a href="docs/install.md"><b>Install guide</b></a> ·
  <a href="docs/README.md"><b>Documentation</b></a> ·
  <a href="docs/known-issues.md"><b>Known issues</b></a>
</p>

> [!WARNING]
> Picnic is experimental software developed with heavy LLM assistance. Install it at your own risk.

Picnic is our fork of [pocknix-os](https://github.com/shuuri-labs/pocknix-os). Where upstream targets the broader SM8250 and SM8550 handheld fleet with KDE Plasma Mobile in desktop mode, Picnic focuses specifically on the **Retroid Pocket 6**—pairing a mobile-shell non-gaming mode ([Mechanix](https://github.com/mecha-org)) with aggressive attention to small hardware details like suspend and wake latency.

## LLM disclosure

Picnic is built with a high amount of LLM and coding-agent usage across kernel debugging, patch authoring, packaging, build scripts, and documentation. Changes are directed, reviewed, and tested on a real Retroid Pocket 6 before landing, rather than shipped blind, though you should expect AI-written code throughout this fork.

## What Picnic changes

### Mobile-shell "desktop" mode (Mechanix)

- **Mechanix as the default desktop session**: `picnic-desktop-mechanix` replaces KDE Plasma Mobile as the default non-gaming session (`mechanix-comp`, `mechanix-launcher`, `mechanix-session`, `mxbrightnessd`), pinned to reproducible upstream commits and pre-seeded with the RP6's panel rotation and scale.
- **Gamepad support on the roadmap**: Mechanix acts as a clean, touch-first mobile shell today and will gain native gamepad input in the shell—unlike Plasma.
- **Plasma kept optional and polished**: Plasma Mobile and Plasma Desktop remain installable via Pocknix Store and selectable in Pocknix Tools, carrying Picnic patches for a landscape action drawer, AC battery status icon, manual Rotate and Stick LEDs quick settings (replacing the floating rotate button), KDE Connect, and a 5-column portrait homescreen.

### Suspend and wake on the RP6

- **Deferred Wi-Fi resume (~550 ms faster wake)**: powers `iwd` down before sleep so `ath12k` boots Wi-Fi firmware after the display wakes instead of blocking system resume.
- **Faster post-wake Wi-Fi reconnect**: skips firmware `11d` scan offload on the RP6 and retries an empty quick scan once in `iwd` before falling back to a full scan.
- **Shorter PCIe bring-up (~230 ms faster wake)**: waits the RP6 board's 10 ms `PERST#` latency instead of 100 ms (~140 ms saved) and polls DWC PCIe link-up every 1 ms instead of every 90 ms (~90 ms saved).
- **Off-path input and LED resume**: moves `rsinput` gamepad MCU re-init and `edt-ft5x06` touchscreen post-reset delays onto background workqueues, and powers `htr3212` stick LEDs lazily on first non-zero brightness (~60 ms saved).
- **No post-wake GPU stall**: skips the 1 s `a6xx` GMU IFPC idle wait when shutting down an uninitialised GPU on wake.
- **Cancelable suspends**: pressing the power button while a suspend is starting aborts the sleep immediately instead of queuing an input event that puts the device straight back to sleep on wake (`pm8941-pwrkey` and `picnic-pwrkey-guard`).
- **USB recovery across sleep and aborts**: moves `UCSI` and `pmic_glink` connector work onto freezable workqueues and leaves runtime-suspended `dwc3-qcom` alone on aborted sleeps, preventing dead USB ports after sleep-time charger events.
- **Deeper s2idle audio release**: runtime-suspends the SM8550 LPASS LPI pin controller and releases the board I2S clock across sleep while audio is open.

### RP6 hardware and UX details

- **Internal and headset microphones**: wires up Retroid's `SM8550-RetroidPocket-I2S` sound card, SoundWire TX port 4 allocation, `lpass-tx-macro` DMIC routes, and ALSA UCM2 profiles.
- **Motion sensors over ADSP**: enables the RP6 accelerometer, gyroscope, and magnetometer via `hexagonrpcd` and RP6 sensor configs, closes `iio-sensor-proxy` startup races, and requests non-wakeup `libssc` delivery so sensor polling never aborts sleep.
- **Smooth brightness fades**: turns on hardware DCS backlight dimming on the RP6 panel so coarse brightness steps fade smoothly instead of jumping.
- **Held power-key menus**: holding the power button opens Steam's power menu in game mode (`picnic-steam-powerkey`), or opens a pre-loaded Plasma logout prompt at 500 ms with haptic buzz (`picnic-powermenu`).
- **Per-stick and side LEDs**: adds independent left and right stick colours, side LED toggles, and a touch + D-pad hue/saturation picker in Pocknix Tools (`picnic-leds`).
- **Controller navigation in system apps**: adds gamepad navigation to `pocknix-ui` (used by Pocknix Tools and Store).
- **Wayland-sharp emulators and RP6 button labels**: builds ES-DE from source to render at native resolution on scaled Wayland outputs, matches ES-DE prompts to the RP6's printed face buttons, suppresses background pad events under Mechanix, and fixes RetroArch automatic fullscreen sizing on scaled rotated outputs.
- **ARM64 Decky guard and crash logs**: keeps Decky Loader on a 3.x major compatible with the ARM64 Steam client, marks the SD image root partition with the ARM64 root GPT type, and enables dynamic `ramoops` `pstore` crash logs across reboots.

## Upstream foundation

Picnic tracks `upstream/main` closely and keeps the core [pocknix-os](https://github.com/shuuri-labs/pocknix-os) stack intact:

- **SteamOS gaming mode** on the native ARM64 Steam client, with Proton and Turnip configured out of the box and per-game tuning in Pocknix Control.
- **Performance tuning that just works**: a custom ROCKNIX-derived kernel, CPU scheduler profiles, and SoC-tuned graphics stack.
- **A mutable Arch Linux ARM base** with automatic pre-update snapshots ([docs/snapshots.md](docs/snapshots.md)), locked to a tested snapshot by default or switchable to rolling.

Packages that diverge from upstream carry `pkgrel=<upstream>.<n>` versions so Picnic's changes layer cleanly as a `[picnic]` pacman repo above `[pocknix]`.

## Building and layering Picnic

To build Picnic's modified packages and install them onto an RP6 already running pocknix, use [`scripts/picnic.sh`](scripts/picnic.sh):

```bash
scripts/picnic.sh list                           # changed packages vs upstream/main
scripts/picnic.sh mechanix                       # cross-build pinned Mechanix crates
sudo scripts/picnic.sh build                     # build changed packages into build/localrepo
scripts/picnic.sh repo build/picnic-repo         # assemble the [picnic] pacman repo
scripts/picnic.sh install deck@<rp6-ip> build/picnic-repo
```

For full image builds, architecture rules, and package conventions, see [CONTRIBUTING.md](CONTRIBUTING.md). For flashing a base pocknix image first, follow the [install guide](docs/install.md).

## Docs

Upstream user guides apply to the shared base and tools:

- [Install guide](docs/install.md): flashing, the bootloader, first boot
- [Install to internal storage](docs/install-to-internal.md): faster loads, uninstalling, restoring the stock bootloader
- [Pocknix Control](docs/pocknix-control.md): per-game settings, fan curve, adding non-Steam games, updates
- [Pocknix Tools](docs/pocknix-tools.md): updates, desktop session picker, stick LEDs, calibration, SSH
- [Emulation](docs/emulation-setup.md): ES-DE, supported systems, ROMs and BIOS
- [Android apps](docs/android-apps.md): Lepton in Gaming mode, Waydroid on the desktop
- [Snapshots and rollback](docs/snapshots.md): recovering from a bad update
- [Known issues](docs/known-issues.md)
- [Contributing and building from source](CONTRIBUTING.md)

## Thanks

Forked from [pocknix-os](https://github.com/shuuri-labs/pocknix-os), with desktop shell components from [Mechanix](https://github.com/mecha-org). Built on [ROCKNIX](https://github.com/ROCKNIX/distribution), [Arch Linux ARM](https://archlinuxarm.org/), Valve's SteamOS stack, [FEX-Emu](https://github.com/FEX-Emu/FEX), [Mesa](https://www.mesa3d.org/) and [KDE Plasma Mobile](https://plasma-mobile.org/), with reference from [armada](https://github.com/armada-os/armada) and [thorch-os](https://github.com/thorch-os/thorch).

## License

[GPL-2.0-or-later](LICENSE.md). Third-party components keep their own licenses: see [docs/licensing.md](docs/licensing.md).
