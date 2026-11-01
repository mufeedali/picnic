# kernel/sm8550 patches

What this SoC carries on top of ROCKNIX's sync and why, one entry per patch. How each patch
works is in its header.

## Base

Stock 7.2.10 + ROCKNIX `next` 6103571f67 (2026-10-11)

Pins are in `kernel/sm8550/kernel.conf`. Stack: `patches/10-mainline`, `20-version`, `30-sm8550`
(ROCKNIX's set plus our 1000+ numbers and Picnic's 2000+), then `kernel/common`.

ROCKNIX 1000+ (synced, not ours): 1000, 1002, 1003, 1005, 1020.

Last rebased: 2026-10-27 (RP6 LRA haptics); Picnic's 2000+ entries 2026-11-01.

## Carried

### Gamepad and stick LEDs

- **1004** The gamepad works after resume: rsinput quiesces the MCU across suspend.
  Source: jaewun.
- **1009** The gamepad no longer dies on an unlucky resume: rsinput handshakes the MCU version
  before sending its report mode. Source: jaewun.
- **1063** Small stick movements are no longer dropped: rsinput reports at 250 Hz (MCU SET_PAR
  threshold 40 -> 6 counts, period 9 -> 4 ms). Source: values from armada PR #470 by diogotr7,
  carried as a separate patch so make sync cannot drop it.
- **1064** The rsinput trigger release reference is decoupled from the calibrated
  trigger_*_max, so calibration no longer costs trigger travel. Source: armada 1301, verbatim.
- **1065** rsinput reassembles UART frames instead of dropping them, so input after resume is
  not thrown away. Source: armada 0515, verbatim.
- **1068** The sn3112 stick LED driver powers down across system suspend. Applies: inert while
  our Odin 2 dts keeps both sn3112 nodes disabled. Source: armada 0054c.

### Suspend (s2idle stack 2)

- **1055** The gamepad MCU supply is cut across suspend. Source: armada PR #545.
- **1056** The htr3212 stick LEDs get PM ops, so they release the rail they share with the MCU.
  Source: armada PR #545.
- **1057, 1058, 1059** The ADSP graphs are released across suspend, so an open sound no longer
  keeps the ADSP awake. Trap: 1059 is rebased onto ROCKNIX 0612 and needs 1058, so 1057-1059
  stay together. Source: armada PR #545.

### Suspend (s2idle stack 3)

- **2001** The inline crypto engine unwinds its clocks when its resume fails. Source: armada 0510.
- **2002-2009** An open sound no longer keeps LPASS and CX up through s2idle: the WSA/VA/TX/RX
  macros move to the PM clock framework, check clk_set_rate, and are forced into runtime suspend
  across system sleep along with the clock-stop SoundWire masters. Source: armada 0557-0564,
  verbatim.
- **2010** The SM8550 LPASS LPI pin controller gets the same forced suspend. Source: port of
  armada 0565, which covers sm8650 only.
- **2011** The PCIe GDSCs collapse in suspend. Needs: kernel/common 1045/1048/1054 turning the link
  off. Source: armada 0566, verbatim.
- **2012** The board I2S clock is released across suspend while a PCM is open. Applies: our
  sc8280xp enables it for PRIMARY_MI2S_RX only, so only that port is counted. Source: port of
  armada 0531.

### Audio

- **2013, 2014** The RP6 internal mics work: the qcom SoundWire master can allocate its highest
  port (DMIC4-7 sit on TX port 4) and lpass-tx-macro routes SWR_MIC10/11 to their own inputs.
  Source: RetroidPocket/linux retroidpocket/v7.3, verbatim.

### Resume time

- **2015, 2016** The two slow input resumes leave the system resume path: rsinput re-inits the MCU
  from a work item (suspend and remove cancel it first), and edt-ft5x06 finishes a power-off
  resume (300 ms post-reset wait, register restore, irq enable) from delayed work. Source: ours.
- **2017** The first frame after resume (the power menu's) no longer stalls up to 1 s: a6xx GMU
  shutdown forces an IFPC GPU that was powered up but never initialised off at once, since the
  A740's IFPC idle wait can never succeed there (prepare-slumber gets GMU error 1002).
  Source: ours.
- **2018** Every RP6 resume is ~90 ms faster: dwc PCIe polls for link-up every ms over the same
  budget instead of sleeping 90 ms between checks. Source: ours.
- **2019** The wifi firmware boots after the display is back instead of costing ~0.55 s of every
  resume: ath12k defers its resume power-up to the next mac80211 hw start when no interface ran
  at suspend (the BSP's 001-wifi-power hook powers iwd's devices off for the sleep). Such a
  suspend powers MHI down fully, so QRTR is re-probed at power up. Source: ours.
- **2027** Resume is ~60 ms faster: the htr3212 stick LED controllers power up on the first
  non-zero brightness instead of at every resume (the LED core restores lit LEDs itself).
  Source: ours.

### Display, touch, GPU

- **1021** The RP6 panel exposes only its 120Hz mode. Source: ours.
- **1050** edt-ft5x06 power is retained in suspend (Thor's lower touchscreen). Needs: ROCKNIX
  0053. Source: jaewun.
- **1051** sm8550.dtsi gains the lowest GPU OPP. Source: Thorch contributors.
- **2023** Steam's coarse brightness steps fade smoothly: the RP6 panel sets the DCS dimming bit
  (WRCTRLD 0x28 instead of 0x20), on by default under the `dimming` module parameter.
  Source: ours.

### Haptics

- **1081** The RP6 LRA rumbles at its own resonance: qcom-hv-haptics checks the calibrated LRA
  period against the board's `qcom,lra-period-us` (10%) and falls back to it, instead of
  ROCKNIX's fixed 185-215 Hz window and forced 205 Hz (the RP6 LRA calibrates at ~173 Hz).
  Source: ours.

## Edits to synced files

The local delta `kernel/sm8550/sync-keep` restores after each make sync.

- `kernel/sm8550/dts/qcom/qcs8550-ayn-common.dtsi`: sdhc_2 without `sdhci-caps-mask` (UHS-I
  SDR104 on stock sdhci-msm, as armada carries it); rail and WAKE# constraints, bob1 LPM, and the
  gamepad MCU on vdd_mcu_3v3 without always-on (armada PR #545).
- `kernel/sm8550/dts/qcom/qcs8550-ayn-odin2.dts`: `&vreg_l12b_1p8` always-on (armada 8675d40:
  the panel draws over a watt in sleep with its IO supply cut).
- `kernel/sm8550/dts/qcom/qcs8550-ayn-thor.dts`: touchscreens without `touchscreen-swapped-x-y`
  / `touchscreen-inverted-x` (armada's Thor dts patch: gamescope and kwin rotate touch by the
  panel orientation, so a kernel-side rotation landed touch 90 degrees off).
- `kernel/sm8550/dts/qcom/qcs8550-retroidpocket-rp6.dts`: haptics driven as an LRA (no
  `use-erm`, 1300 mV node and effect drive, effect auto-res off, stock effect_0 pattern; armada
  PR #694, values from the stock Android board-id 0x1001f overlay). Nova and top-dpad include
  rp6.dts and inherit it. Picnic's: the sound card is SM8550-RetroidPocket-I2S with Retroid's
  DMIC3/DMIC7 routes; the panel gets the vdd/vddio/vci/vdd18 rails its driver switches; the
  touchscreen uses the gpio14/15 states; the second DSI PHY is off; the wifi PCIe port is capped
  at Gen 2 with `qcom,ep-latency = <10>` (2024); wifi skips the firmware 11d scan offload (0507's
  `qcom,skip-11d-scan-offload`); a kernel-placed 2 MiB ramoops region (2022).
- Deleted: 20-version/0011 adc-tm5 (already in 7.2.x stable), 20-version/9999 (perf rust
  target, perf not built).

## Not taken

- armada 0504: masks IPCC for s2ram only and keeps it live in s2idle; our 0502 masks it for every
  suspend and is what keeps the RP6 asleep.
- armada 1005: our 1004/1055 already drop the MCU enable, reset and supply.
- armada 0048/0048a (DSI clock reparenting): need armada's other dsi_host changes.
- armada 0532 (fan while charging in s2idle): needs a DT opt-in.

## Retired numbers

- 1049 (Picnic): the PCIe suspend-OPP floor. Its sleep-set DDR/LLCC vote and CX min_svs request
  held the SoC out of CX collapse and DDR self-refresh in every s2idle (44 mA asleep); the PCIe
  GDSC collapse in s2idle stack 3 makes it unnecessary, as armada found when it dropped its copy.
