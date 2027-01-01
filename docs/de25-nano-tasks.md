# DE25-Nano tasks

**What this covers.** What is open and what is done on the DE25-Nano side of this repository. For
the state and the shape of the project read [`de25-nano-overview.md`](de25-nano-overview.md) first.

**Status as of 2026-12-28.** The path from power-on to a running core works on the owner's board, and test cards are
published; the newest, `de25-test-20261226`, carries 71 cores. What is left is mostly safety, updates and proof on
more than one board. States below were checked against the tree and the published releases on that date.

- **Goal and scope:** [ADR 0036](decisions/0036-de25-scope-and-base-generations.md). A
  user writes an SD card, powers on and reaches the MiSTer menu, with no PC step. JTAG is the
  recovery ([`user/de25-recovery.md`](user/de25-recovery.md)), not the install.
- **The flash image and its bench gates (B0 to B9):**
  [ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md); their state is in the
  overview's [§5](de25-nano-overview.md#5-gates-and-open-work).
- **How the plan got here:** [`de25-history.md`](de25-history.md) and the original
  [`de25-nano-plan.md`](de25-nano-plan.md).

Task numbers (D2.11 and so on) are cited from other documents and do not change.

## Rules

1. A claim in a DE25 document is tagged **[V]** (verified, with its source) or **[U]** (unverified).
   What cannot be sourced is [U].
2. A claim that will justify a flash write or a change to the flash path gets an independent
   attempt to refute it first.
3. Expensive CI stays manual. The DE25 lane is `workflow_dispatch` only.
4. Anything that writes the QSPI flash runs first on the **owner's** board, and never on the
   tester's board without asking.

## Open

**O** = the owner's board, **T** = the tester's board (#318), **D** = desk.

| Task | What is open | Done when |
|---|---|---|
| D0.4 | **Upstream watch.** Monthly look at Altera's baseline and Quartus releases, Terasic's Resource Package, and mainline Agilex 5 work. Not started | dated entries exist, and one that moves a gate is raised |
| D2.10 (O, D) | **Safety of the first flash write.** The write itself works (2026-12-04). Open: B4, the window in which a power cut needs JTAG; a narrower write than erasing all 16 MiB; B1, the fuse status; the power-cut campaign; the Quartus licence's clause on output files (B7) | the window is measured, and at least 20 cuts at random points were each recovered by the documented procedure |
| D2.11 (O, D) | **Runtime loader: the pairing check and the rest of the contract.** See [below](#d211-what-is-left-in-the-loader) | the loader refuses a mismatched core with a readable error, and survives 10 warm reboots and a truncated file on our image |
| D2.13 (D) | **Core build pipeline.** Not built. Cores are compiled by hand and published as pre-releases, on their forks or in [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports); this repository fetches them by hash. The plan is a self-hosted runner with its owner's Quartus licences, which never runs a pull request from a fork | a second machine with its own licences reproduces a release's hash |
| D2.16 (O, D) | **Changing the flash after the first write.** Not possible from the card on generation 1. [ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) (Proposed) has the plan: an RSU layout (a fallback image plus update slots), our own SPL, and the image built in CI without a Quartus compile. Gates R1 and R2 ran on 2026-12-17. Next: R3 to R7. Two pieces of code are known to be missing: the boot script must read the hash of the *running* slot, and the kernel needs `CONFIG_INTEL_STRATIX10_RSU` | ADR 0039's gates pass, or the owner chooses another route |
| D2.17 (O) | **Faster SD (UHS-I).** Linux and U-Boot run the card at 50 MHz, 3.3 V: 24.6 MB/s measured on 2026-12-04. The faster modes need a 1.8 V switch that our device tree leaves out. A failed switch leaves the card dead until a power cycle ([`de25-uboot.md`](de25-uboot.md) §5.1) | two different cards reach UHS on 20 cold boots, a full-card read is clean and faster, and U-Boot still starts after each warm reboot |
| D2.18 (O, T) | **Smooth HDMI from the clock chip.** The framework half is built (route A, below). Open: results on a second board, and why the Si5332 clock chip does not answer on some boards: on #318's (0B) board it is at no address on `CAM_I2C` (scan, 2026-12-16). Testing in the wild points to revision C boards only, not confirmed by Terasic ([`de25-si5332-overview.md`](de25-si5332-overview.md)) | the wiring difference is known, and `vsync_adjust` is confirmed on a board with the chip and on one without |
| D2.8 (D) | **Release lane.** `de25-build.yml` was dispatched twice, both on 2026-12-02, and failed both times: the first in the build, the second after it, in the QEMU test of the first-stage initramfs. It has not run since. Published test cards were built outside it | a dispatched run passes and publishes `de25-YYYYMMDD` |
| D3.4 (D, O) | **Updater for an installed card.** Not built. The design is in [`de25-nano-plan.md`](de25-nano-plan.md) §4.2: its own tag and database, and a check of the board's identity before anything is written | a dry run on hardware, and a deliberately wrong database that is refused |
| D3.6 (O) | **CPU layout and real-time.** The DE10's CPU pinning scripts are not shipped here, because CPU 0 and 1 are the small cores (`ae31331`). The layout for this chip is undecided, and there is no real-time kernel for the DE25 | measured, then an ADR (decision point DP-6) |
| D3.7 (D, O) | **What the 64 new cores still need.** Most were only seen to start. Open: sound, controls, saves, long play, a sweep of the SDRAM phase, a second board. What was tried is in the [ports' README](https://github.com/mcfbytes/MiSTer-de25-ports#cores) | each core's row says what was tried |
| D3.8 (D, O) | **The cores' serial port.** The framework has it (`MISTER_DE25_UART`), and 11 released ports are built with it. The kernel's part (device tree, `de25-fpga-load`) is written in the framework's repository and is not in this one | `/dev/ttyS1` passes data with one core on the board |
| D3.3 (O) | **Service parity on hardware.** The DE25 has the DE10's packages and root overlay. Wi-Fi, Bluetooth, Samba, MIDI and the rest have not been audited one by one on this board | each `docs/*-parity.md` has a DE25 line with a date |

**Tracked here, built in other repositories:** the low-latency DDR port, in six released cores since 2026-12-25 but
not measured again on them ([`de25-ddr-latency.md`](de25-ddr-latency.md) §7, §8); MiSTer's add-on SDRAM module on the
GPIO header ([`de25-addon-sdram.md`](de25-addon-sdram.md)); a fatter scaler burst for cores that show a 1080p host
framebuffer ([`de25-fabric-interface.md`](de25-fabric-interface.md) §6).

### D2.11: what is left in the loader

`package/de25-fpga-load` takes a bare file name. `/etc/init.d/S12fpga-stage` points the kernel's
firmware path at `/run/fpga`, so a host copies a core there and writes its name; Main uses it this
way. The loader refuses a load while another process has a fabric window mapped (`8e9db5b`). Open:

- **The pairing check.** The loader compares neither the core's HPS IO hash nor its SDM firmware
  version with the board's. A host must do it: the project said on #318
  (2026-12-14) that the card's Main checks the hash before it asks the loader, which this repository
  cannot show, since Main's source is elsewhere. The framework's documentation says the same. A
  refusal by Main has not been shown on a board. The running firmware version can be read through
  BL31's `INTEL_SIP_SMC_FIRMWARE_VERSION`; how it encodes a release needs one readout per version
  ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12.5). U-Boot's check compares the hash only.
- **A refused load.** On the tester's board it hung the kernel's service layer until a reboot (2026-12-01). TF-A patch
  `0003` (2026-12-23) now asks the SDM again up to four times, and patch `0004` (2026-12-24) cancels a load that makes
  no progress. What Linux sees when the SDM still refuses has not been tested. The hang is a candidate upstream fix.
- **The quiesce rule.** Main and the shutdown script stop the FPGA's DDR traffic before a load or a
  reboot. What happens without that has never been tried on purpose.
- **Not run on our image:** a counted series of loads after warm reboots; a truncated file; a load
  time table. A long series without reboots did run: 58 of 58 on 2026-12-23
  ([`de25-kernel-config.md`](de25-kernel-config.md) §4.1).

## Critical path

What must happen before a release that tells users to write their flash. The numbers are those of
the first version of this list, because other pages cite them. Items 2 (in part), 4, 6 to 8, 10 and
11 are done.

| # | Where | What | Needs |
|---|---|---|---|
| 1 | D | Read the Quartus licence's clause on output files. *(ADR 0036 was accepted on 2026-12-28.)* | — |
| 2 | O | Rehearse the user's recovery guide as written, from the factory file, with times. The board has been reflashed over JTAG several times on the bench, but not by that guide | — |
| 3 | O | B1, the fuse status | — |
| 5 | D | Close hash test 2 and declare base generation 1. Separately built cores already load over the stock image | 1 |
| 9 | D | D2.13, the core pipeline | 1, 5 |
| 12 | O | D2.10: the write order and its window | — |
| 13 | O | The power-cut campaign on the real first boot | 12 |
| 14 | D | The user pages filled with measured times | 2, 12, 13 |
| 15 | T | Acceptance: a board restored to factory, a release-candidate card, the user page only, no serial cable. Then again with a deliberate power cut and the recovery guide | 13, 14 |
| 16 | D | The first user release that writes the flash. The `de25-test-*` cards already do, for testers who were told | 15 |
| 17 | later | D2.16 | the owner's decision on ADR 0039 |

## Bench order

For a board that still has its factory flash. The owner's first sessions followed the longer list
now in [`de25-history.md`](de25-history.md).

1. **Before any write:** read the device and JTAG ID over JTAG; read the flash back and archive it;
   record the board revision, the device name and the SW5 switch positions
   ([`de25-boot-chain.md`](de25-boot-chain.md) §6). The card saves the old flash by itself, but on
   the card only.
2. **Rehearse the recovery** ([`user/de25-recovery.md`](user/de25-recovery.md)): flash the factory
   `.jic` with the stand-alone Programmer, timed. SW5 at `001` is known to work; try `111` too.
3. **Time the write on scratch data** at the U-Boot prompt before the real one: delete
   `de25-qspi/write-on-boot.rpd` from p1, check that `0xC00000` to `0xFFFFFF` reads `0xFF`, then time
   `sdmflash` erasing, writing and reading 4 MiB there. Scale the times to the full image. Erase the
   range again and put the request file back.
4. **First boot:** watch the HPS LED (blinking = working, steady = done, slow blink = stopped before
   the erase, fast blink = failed after it), power-cycle when asked, keep the saved copy.

**Still to measure on any board:**

- the exposed window of the write, by erase and write times per region;
- whether `h2f_reset` resets the fabric on a watchdog reboot as well as on a plain one;
- whether `nINIT_DONE` asserts on every load from Linux, and before the FPGA manager reports
  `operating`;
- a deliberately mismatched core through Linux, then a matching one (see D2.11);
- whether the crypto extensions show in `/proc/cpuinfo` on all four cores.

Answered since that list was written: both 50 MHz clock pins really are 50 MHz
([`de25-si5332.md`](de25-si5332.md)); the Menu's 1080p picture is clean, while a 1080p framebuffer
over most other cores is too slow to fetch ([`de25-fabric-interface.md`](de25-fabric-interface.md)
§6); the fan follows the temperature with the framework's fan curve; the SDM's sensors read
correctly while cores load.

## Done

| Task | Done | Where |
|---|---|---|
| D0.1 Boot-chain dossier | 2026-08-21 | [`de25-boot-chain.md`](de25-boot-chain.md) |
| D0.2 FPGA reconfiguration dossier | 2026-08-21 | [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) |
| D0.3 Kernel patch portability | 2026-08-21 | [`de25-patch-portability.md`](de25-patch-portability.md) |
| D1.1 Coupling ledger | 2026-08-21 | [`de25-readiness-ledger.md`](de25-readiness-ledger.md) |
| D1.2 Per-board architecture checks | 2026-09-02 (`9d47643`) | the script has since been retired (ADR 0030) |
| D1.3 Channel namespace | 2026-08-21 | [`downloader-contract.md`](downloader-contract.md) §13, [`db-json-versioning.md`](db-json-versioning.md) |
| D2.1 Defconfig builds | 2026-09-02 | `configs/mister_de25nano_defconfig` |
| D2.2 TF-A and U-Boot; a prompt on the board | 2026-11-24 (#318, 10 of 10 cold boots) | [`de25-uboot.md`](de25-uboot.md) |
| D2.3 Kernel and device tree; boots to a login | 2026-11-24 (#318) | [`de25-dts-rationale.md`](de25-dts-rationale.md) |
| D2.4 SD card, installed by its own first boot | 2026-11-26 (#318); today's layout 2026-12-17 (`921fb16`) | [`de25-sdcard.md`](de25-sdcard.md) |
| D2.5 Cores load from Linux | 2026-11-26 (#318, 30 loads) | [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12 |
| D2.6 Manual CI lane exists | 2026-09-23 (its state: D2.8 above) | [`ci.md`](ci.md#de25-manual-lane) |
| D2.7 The reference-image decision (DP-1) | 2026-11-28 | ADR 0035, ADR 0036 |
| D2.9 Menu core and a picture on every boot | 2026-12-04 | [`de25-uboot.md`](de25-uboot.md) §15 |
| D2.10 The first boot writes the flash (its safety work is open, above) | 2026-12-04 | [`de25-uboot.md`](de25-uboot.md) §14 |
| D2.11 Runtime loader, first part | 2026-12-01 (#318), 2026-12-05 | `package/de25-fpga-load` |
| D2.12 Package-patch parity | 2026-11-27 (`e0895dd`) | [`buildroot-config.md`](buildroot-config.md) §3.3 |
| D2.14 Framework ("core template") and Menu core | 2026-12-04 (Menu on a board); ports of NES, PSX, SNES, N64, Minimig, MemTest since; 64 more cores 2026-12-25 and 26 | [`de25-framework-docs.md`](de25-framework-docs.md), [`de25-porting-lessons.md`](de25-porting-lessons.md) |
| D2.14 The framework's build stops on a wrong HPS IO hash by default | 2026-12-24 (Template 35f0fe1) | the framework's [de25/README.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/de25/README.md#64-build) |
| D2.15 A UI, and loading cores from it. Except its refusal test: Main refusing a mismatched core with a readable message has not been shown on a board (above) | 2026-12-04 to 12-07 | [`de25-core-loading.md`](de25-core-loading.md) §4.8 |
| D2.18 Route A: HDMI pixel clock set per video mode, core clocks on the untouched pin | 2026-12-15 to 12-17 (PSX, MemTest, Menu, NES) | the framework's video-clock document, listed in [`de25-framework-docs.md`](de25-framework-docs.md) |
| D3.1 The DE10's kernel patches, ported where they apply | from 2026-09-02 (`cf32b7e`) | [`linux-patches/README.md`](../board/mister/de25nano/linux-patches/README.md) |
| D3.2 The DE10's packages on 64-bit | 2026-11-17 (`85ae2be`) | `configs/mister_de25nano_defconfig`; azcopy stays off, since Microsoft publishes a 64-bit build |
| D3.5 First-boot installer | 2026-11-24 (`1f3028b`) | [`de25-sdcard.md`](de25-sdcard.md) §3 |
