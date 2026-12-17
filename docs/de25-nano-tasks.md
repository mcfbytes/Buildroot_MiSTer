# DE25-Nano tasks

**Goal and scope:** [ADR 0036](decisions/0036-de25-scope-and-base-generations.md) (Proposed). A user
writes an SD card, powers on and reaches the MiSTer menu, with no PC step. JTAG is the recovery
([`user/de25-recovery.md`](user/de25-recovery.md)), not the install.
**The flash image and its bench gates:** [ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md).
**Current state:** [`de25-nano-overview.md`](de25-nano-overview.md). **Parent plan:**
[`de25-nano-plan.md`](de25-nano-plan.md), [ADR 0027](decisions/0027-de25-nano-multi-board-readiness.md).
**How the plan got here:** [`de25-history.md`](de25-history.md).

> ## Status as of 2026-12-09
>
> The OS layer runs on a tester's board (#318). Cores load over an HPS-first flash image, from
> U-Boot and from Linux. Since 2026-12-04 the new path runs on the owner's board: the first-boot
> flash write, U-Boot's Menu load and picture, Main on the DE25, TF-A v2.16, and runtime core loads
> (NES played). The first write ends with a power cycle and cannot be repeated from the card
> ([ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md), on hold). The guide to how
> cores load: [`de25-core-loading.md`](de25-core-loading.md). Live work is the table in "Phase D2 — live tasks"; the order is in
> "Critical path".

This list is written to be executed under **ultracode** (multi-agent Workflow orchestration).
Each task names the orchestration shape and the smallest agent tier that can do the work
honestly.

**Agent tier legend**

| Tier | Use for | Never for |
|---|---|---|
| `haiku` | mechanical inventory, single-file greps, format checks | anything requiring judgment |
| `sonnet` | standard research legs, per-patch/per-package analysis, drafting | final verdicts on load-bearing claims |
| `opus` | synthesis, design, cross-source reconciliation, code review | bulk fan-out legs (cost) |
| `fable` (session model) | adversarial verification of brick-risk / flash-path / boot-contract claims; DP judge synthesis | routine legs |

**Standing rules for every workflow in this plan**

1. Every produced doc tags claims **[V]**/**[U]** with source (file:line, URL+date, or
   "measured on hw <date>"). An agent that can't source a claim returns it as [U]: fail closed,
   never fabricate.
2. Any claim that will later justify a flash-path design, a hardware purchase, or a QSPI write
   gets an **adversarial verify leg** (2–3 refuters, majority kills).
3. The default workflow size guideline is ≤15 agents; tasks marked **⚠ size** exceed it
   deliberately. Say so when launching.
4. CI-costly steps stay out of workflows (Actions minutes are watched). Agents produce
   scripts and configs; humans or manual dispatch run the expensive builds.
5. Anything that writes QSPI runs first on the **owner's** board, after the recovery drill (bench
   order, step 2), and never on the tester's board without asking.

---

## Done

One line each.

| Task | Done | Deliverable |
|---|---|---|
| D0.1 Boot-chain dossier | 2026-08-21 | [`de25-boot-chain.md`](de25-boot-chain.md) |
| D0.2 FPGA reconfiguration dossier | 2026-08-21 | [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) |
| D0.3 Kernel patch portability | 2026-08-21 | [`de25-patch-portability.md`](de25-patch-portability.md) |
| D1.1 Coupling ledger | 2026-08-21 | [`de25-readiness-ledger.md`](de25-readiness-ledger.md) |
| D1.2 Arch-assert generalisation | 2026-09-02 (Wave 1, `1f9374c`) | `scripts/lib/board-expectations.sh` |
| D1.3 Channel namespace | 2026-08-21 | `downloader-contract.md` §13, `db-json-versioning.md` |
| D2.1 Defconfig builds | 2026-09-02 (Wave 1) | `configs/mister_de25nano_defconfig` |
| D2.2 TF-A and U-Boot; a prompt on the board | 2026-11-24 (#318, 10 of 10 cold boots) | [`de25-uboot.md`](de25-uboot.md) |
| D2.3 Kernel and DTS; boots to a login | 2026-11-24 (#318) | [`de25-dts-rationale.md`](de25-dts-rationale.md) |
| D2.4 SD card; the two-stage card boots on the factory flash | 2026-11-26 (#318, ADR 0035 B0) | [`de25-sdcard.md`](de25-sdcard.md) |
| D2.6 Manual CI lane | 2026-09-23 (Wave 5) | `de25-build.yml`, [`ci.md#de25-manual-lane`](ci.md#de25-manual-lane) |
| D2.7 DP-1 ADR | decided | ADR 0035 and ADR 0036 |
| D2.8 Developer-preview release lane | lane landed 2026-11-24; first run, unpublished, 2026-12-02. The `de25-test-20261128` and `de25-test-20261202` pre-releases for #318 were built locally | [`ci.md#de25-manual-lane`](ci.md#de25-manual-lane) |
| D2.12 Package-patch parity | 2026-11-27 (`e0895dd`) | [`buildroot-config.md`](buildroot-config.md) §3.3 |

## Phase D2 — live tasks

Every flash- or QSPI-touching script gets a `fable` adversarial review before it runs on a
board (rule 2). **O** = the owner's board, **T** = the tester's board (#318), **D** = desk.

| Task | Deliverable and state | Accept | Orchestration |
|---|---|---|---|
| D0.4 | **Upstream watch** (recurring; a `/schedule` routine, not a workflow). Monthly: Altera's baseline and Quartus releases and knowledge-base entries for Agilex 5 HPS-first, Terasic's Resource Package, mainline `agilex5` movement, framework signals. Not started | dated entries in `docs/de25-watch.md`; an entry that moves a gate is raised, not only logged | 2–3 web-search legs |
| D2.5 | **FPGA reconfig proof and measured full-reconfig latency.** The proof is done on #318's bench: a bench module loaded cores at about 2.1 s per 1.58 MB load, 30 loads (20 + 10), and our `de25-fpga-load` passed there on 2026-12-01 ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12). The latency table on our image remains (D2.11) | RBF loads via overlay from Linux; latency table (feeds DP-9) | inline + 1 `opus` analysis of results |
| D2.9 | **Menu at boot.** Built. Every boot, U-Boot's `de25-boot/core.scr` loads `/media/fat/menu.rbf` (`mister-payload/menu.rbf` on the shipped p2 on the install boot), checks size bounds and the core's HPS IO hash against the flash's, shows a picture through the Menu core's scan-out block, loads the core, enables the bridges, checks and releases the shell, and sets `de25.boot_core=loaded`. A refused or failed load still boots Linux, dark. Every branch ran in a sandbox U-Boot ([`de25-uboot.md`](de25-uboot.md) §15). The kernel argument is `loaded`; Main checks the core against `menu.json`, which ships beside it. Runs on the owner's board on every boot since 2026-12-04; the hash is read with `qspiread` on generation 1 (`a2f6161`) | cold boot with the pair: Menu configured before the kernel, picture shown, Main adopts it; a mismatched pair refuses at the guard | design: `opus`; the U-Boot script and guard got a `fable` review |
| D2.10 | **Our own QSPI image** ([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md)). Built and on by default: the first boot writes Altera's stock 26.3 `ghrd.hps.jic` once (`package/de25-qspi-image`; [`de25-uboot.md`](de25-uboot.md) §14), with the HPS LED progress pattern. Gates passed: B0 (a)–(c), B2, B5 by size. Owed: the first run on the owner's board with JTAG at hand (B4 the write time and order, B8 the reset after the write); B0 (d) on Windows; B1 fuse status; B7 licence. B3 (Linux-side write) is not needed and B6 (our own SPL) is deferred: Altera's SPL ships | B0–B2, B4, B5, B7, B8 recorded (B3 not needed, B6 deferred); `flash.scr` ends in `sdmflash reconfig 0` (2026-12-03); if B8.5 passes, the user's power-cycle step is removed from the user page; the installer step passes a power-cut campaign; the user told beforehand ([`user/de25-first-boot.md`](user/de25-first-boot.md)) and the recovery guide rehearsed | design: `opus`; the writer gets a `fable` adversarial review |
| D2.11 | **Runtime core loader.** `package/de25-fpga-load` (out-of-tree kmod; [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12) passed on #318's bench on 2026-12-01: cold, after a warm reboot, missing file. Owed: the HPS-IO-hash pairing check before a load, the quiesce contract Main needs around a switch, and the 20-load loop and 10 warm reboots on our image | the loader loads a matching core from `/lib/firmware`, refuses a mismatched one with a readable error, and survives the 20-load loop and 10 warm reboots | design: `opus`; the loader gets a `fable` review |
| D2.13 | **Core artifact pipeline.** The phase-1 is Altera's stock image and this repo holds no HDL ([`de25-base-image.md`](de25-base-image.md)), so the pipeline only builds cores against generation 1. A self-hosted runner with its owner's licences builds them and publishes them with a manifest (generation, HPS IO hash, Quartus build, SHA-256, `quartus_pfg -i` output). A Buildroot package fetches them by hash. Never runs a pull request from a fork | `make de25` builds a card with the pinned core and no Quartus; a second machine with its own licences reproduces the hash | design: `opus`; the runner's trigger rules get a `fable` review |
| D2.14 | **Core template and Menu core** against generation 1, in their own repositories. The Menu core is done: release `de25-menu-20261204` (MENU_CORE bursts, the 1080p shimmer fix; tested on a board), pinned in `package/de25-menu-core`. The core template is not done. It carries the hash rules of [`de25-quartus.md`](de25-quartus.md) §6 and fails a build with the wrong hash | a Menu core with generation 1's hash loads from U-Boot and from Linux and shows a picture | tracked here; built elsewhere |
| D2.15 | **A basic UI and core loading from userspace.** A prebuilt Main (`package/de25-main`) adopts the Menu core U-Boot loaded and draws through `/dev/fb0` and `/dev/mister/ddr-aperture`. To show: loading other cores from it and the wrong-generation refusal. A load the SDM refuses through Linux hangs the service layer, so the check must run before the loader (D2.11) | on the owner's board: pick a core, it loads, pick another, it loads; a wrong-generation core is refused with a readable message | design: `opus` |
| D2.16 | **The update path for the flash.** How a later release changes the phase-1 or adds a generation: an RSU layout (ADR 0035 B5) or a guarded rewrite. *Owner direction 2026-12-03:* delivered with the kernel, Main and core updates and applied at the next boot (ADR 0035 D6a lists the six things missing). A possible future state, generations in RSU slots with U-Boot choosing the slot the card needs, is a goal pending testing and review (D6b). Not needed for the first test cards; if D6b is adopted, it belongs in the first public release | a design note, then B5 and B9 on the owner's board | design: `opus`; `fable` review |
| D2.17 | **Faster SD under Linux (UHS-I).** Linux and U-Boot run SD high speed at 3.3 V, 50 MHz (24.6 MB/s measured on the owner's board, 2026-12-04). UHS SDR50/SDR104 needs the 1.8 V switch: Altera's DE25 tree drives the SD level shifter through a `regulator-gpio` `vqmmc` on `<&portb 3>`, which our DTS leaves out, and `no-1-8-v` comes off. There is no `vmmc`, so a failed switch wedges the card until a power cycle ([`de25-uboot.md`](de25-uboot.md) §5.1) | a test DTB on the owner's board: both bench cards (SanDisk Ultra A1, ASTC) reach UHS under Linux on 20 cold boots, a full-card `dd` is clean and faster, and U-Boot (no UHS) still boots after each warm reboot | inline; `opus` review of the regulator wiring |
| D2.18 | **A steerable HDMI pixel clock from the Si5332.** The board's clock chip answers on the FPGA's `CAM_I2C` and V16 was trimmed live by ±10 to ±1000 ppm and back on the owner's board on 2026-12-09, behind a write guard ([`de25-si5332-overview.md`](de25-si5332-overview.md), [`de25-si5332.md`](de25-si5332.md) §9.2). Pending the owner's decision: the pin swap (`pll_pix` alone on V16, the rest on BF23) and the per-mode plan (reconfigure `pll_pix` per video mode, trim V16 for the rest). Both compile, neither has run on a board; the reconfiguration sequencer is not built ([`de25-clocks-inventory.md`](de25-clocks-inventory.md) §4.4, §5). A second-board check is requested on #318. Not built: the loop for `vsync_adjust=2` and the host Main restoring V16 before a core load | the read-only dump matches on a second board; after the owner's decision, the pin swap runs on a board and a trim moves only the HDMI frame rate | tracked here; built in the Template fork |

**Rules and open points for the rows above.**

- **D2.9 guard.**
  - It finds the core's hash offset by parsing the file (pointer at `0x408`) and compares it with
    the manifest's `hps_io_hash_offset` ([`de25-quartus.md`](de25-quartus.md) §6).
  - It must compare against the phase-1 that is running, which after a flash write may not be the
    one in the flash (ADR 0035 B8).
  - It must also cover a core already running, because a warm reboot keeps the loaded fabric.
  - The SDM refuses a core built for a different SDM firmware version even with a matching hash
    (error `0xf0010056`, [V] #318 2026-12-01), and through Linux the refusal hangs the service layer for good
    ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12). So the check needs the firmware
    version too (a `generation` key, ADR 0036 §7). The shipped guard compares the hash only
    (`board/mister/de25nano/de25-boot-core.cmd`); the version check is owed, in D2.11's loader too. The running version
    is readable through BL31's `INTEL_SIP_SMC_FIRMWARE_VERSION` (the service layer's
    `COMMAND_FIRMWARE_VERSION`); its encoding needs one readout per version. The kernel hang is a
    candidate upstream fix.
  - Whether a refused load leaves the SDM healthy decides how strong the check must be: bench
    order, step 6.
  - Relocated U-Boot runs from inside `mister-core@b0000000`, so the boot core must not write to
    that window before Linux starts. Alternatively U-Boot moves below it
    ([`de25-uboot.md`](de25-uboot.md) §6.3).
  - First board: record the address in U-Boot's `Loading Device Tree to` line. It must be below
    `0x9DF0_0000` ([`de25-uboot.md`](de25-uboot.md) §11); the #318 notice about it is done.
- **D2.10 write.** The known-image gate is in `de25-qspi/flash.scr`: it reads the flash twice,
  compares, and saves the old image to p1 as `de25-qspi/saved-<crc32>.rpd` before it erases.
  B4's order must cover the four SDM firmware sections (`0x0`–`0x1E8FFF` on the factory image),
  not only the phase-1; after a power cycle the running firmware version confirms the write took
  (ADR 0035 B4). Self-flash is the user path (ADR 0036 D4).
- **D2.11 interface.** The loader takes only a bare file name under `/lib/firmware`
  (`package/de25-fpga-load/src/de25-fpga-load.c`), and cores live in folders on the exFAT
  volume. Decide the interface a host needs (the bitstream as written data, or a path) before a
  host is written against it.

## Critical path

In order. Items 6 to 8 and 12 can run side by side on the owner's board once 5 is done; 9, 10
and 14 are desk work beside them.

| # | Where | What | Needs |
|---|---|---|---|
| 1 | D | Accept or amend ADR 0036; read the 26.3 release notes' device-support table and the Quartus licence's output-file clause | — |
| 2 | O | Recovery drill and factory archive (bench order, steps 1–2) | the board |
| 3 | O | ADR 0035 B0 (d) on Windows; B1, the fuse status | 2 |
| 4 | O | B4 timed on scratch data at the U-Boot prompt; B8.1 and B8.2 (`sdmflash reconfig 0` on the factory flash, nothing written); then the first boot of the card on the factory flash: the write (B8.3 reset; B8.4 to B8.6 on a second write), the LED pattern, Altera's SPL loading our `u-boot.itb` afterwards, then the cold and warm matrix | 2 |
| 5 | D, O | Hash test 2 (B2b); declare base generation 1 | 1, 4 |
| 6 | O | D2.9: U-Boot loads the Menu core, the guard, a failed load still boots, the picture (scan-out block at LW `0x1_2000`, framebuffer at `0xA100_0000`, pixel phase) | 5 |
| 7 | O | Main on the DE25: adopts the Menu core, draws on `/dev/fb0`, the fabric DDR master stops before reboot and shutdown | 6 |
| 8 | O | D2.11: the loader's interface, a 20-load loop, a truncated file, settle times, the quiesce contract | 5 |
| 9 | D | D2.13: the core pipeline | 1, 5 |
| 10 | D | D2.14: the core template. The longest item; it sets the date | 5, 6 |
| 11 | D, O | D2.15: core loading from Main | 7, 8 |
| 12 | O | D2.10 write robustness: the write order and its window (B4), the known-image gate, a restore from the saved copy | 4, 5 |
| 13 | O | The power-cut campaign on the real installer step: at least 20 cuts at random points, each recovered by the documented procedure | 12 |
| 14 | D | The user docs filled with measured times | 2, 12, 13 |
| 15 | T | Acceptance: the board restored to factory, a release-candidate card, the user doc only, no serial. Then again with a deliberate power cut and the recovery guide | 13, 14 |
| 16 | D | ADR 0035 B7 closed; the first pre-release that writes the flash | 15 |
| 17 | later | D2.16 | 16 |

## Bench order — the owner's board, first sessions

1. **Before any write:** read the device and JTAG ID over JTAG; verify-only against
   `golden_top_hps.jic`; read the flash back and archive it; record the board revision, the
   device name and the SW5 positions ([`de25-boot-chain.md`](de25-boot-chain.md) §6's rule).
2. **Recovery drill:** flash the factory `.jic` back with the stand-alone Programmer, timed,
   with MSEL at `001` and at `111`. MSEL `001` is known to work for JTAG flashing. This becomes
   [`user/de25-recovery.md`](user/de25-recovery.md).
3. **B4 on scratch data, before the real write** (owner, 2026-12-02). Delete
   `de25-qspi/write-on-boot.rpd` from p1, boot the card on the factory flash and stop at the
   U-Boot prompt (serial). Read the whole flash and keep it. Check that `0xC00000`–`0xFFFFFF` is
   all `0xFF`, then time `sdmflash` on that range with `timer start`/`timer get`: erase 4 MiB,
   write a pattern, read it back and `cmp.l`, erase it again. This exercises `sdmflash` and TF-A
   v2.16.0's asynchronous calls on hardware while no boot data is touched. Scale the times to
   the full 16 MiB erase and the image write, then put `write-on-boot.rpd` back.
4. Boot the card again. The first boot now writes the flash: watch the HPS
   LED (blinking = working, steady = done, slow blink = stopped before erase, fast blink = failed
   after erase), power-cycle when asked, and keep the saved copy. Deleting
   `de25-qspi/write-on-boot.rpd` from p1 before that boot skips the write. Also B0 (d) on a Windows PC;
   B1.
5. After the write, every boot: does Altera's SPL load our `u-boot.itb` from the hidden p1, does
   `core.scr` load the Menu core, does the picture show, does Main adopt it? Cold boots and warm
   reboots. After each load from Linux, read sysid at `0x2001_0000`, not `0x2000_0000`: Altera's
   LW peripherals start at `+0x1_0000`, and an undecoded LW address may answer with a decode
   error (an SError). Three facts host programs need:
   - **`V16`'s real frequency.** Terasic's manual (Table 3-6) says `CLOCK1_50`, 50 MHz, from a
     clock generator; Altera's baseline calls it `pll_refclk_100` and its IOPLL assumes a 100 MHz
     reference with a 1:1 output. Count the heartbeat LED (LED 7, bit 22 of a counter on that
     clock) over ten seconds of video: about 119 blinks means 100 MHz, about 60 means 50 MHz.
     The Si5332's register plan sets that output to 50 MHz ([`de25-si5332.md`](de25-si5332.md) §13.3).
     The bridge-side system clock follows from it. The shell's 50 MHz `TICKS` check
     ([`de25-uboot.md`](de25-uboot.md) §15) is the U-Boot-side view [U].
   - **`h2f_reset` on a warm reboot, and on a watchdog reboot.** With a core whose counter is
     reset by `h2f_reset`, read it, reboot, read it again; repeat with a reboot forced by the
     watchdog (open `/dev/watchdog`, stop feeding it). A small second value proves the fabric
     reset happened; the fabric itself survives a warm reboot.
   - **`nINIT_DONE` around a load from Linux.** A core that counts `nINIT_DONE` (user-mode entry)
     transitions into a register read after the load shows whether it asserts after every load,
     including over a running core after a warm reboot, and whether it does so before the FPGA
     manager reports `operating`. A fabric reset gated on it depends on the answer. In Altera's
     baseline the bridge clock's PLL is held in reset by `nINIT_DONE` [U].
6. Hash test 2, then the HDMI checks ([`de25-uboot.md`](de25-uboot.md) §15, what is owed on hardware).
7. **Fan and thermals.** First on the current card, before the fan-curve Menu core: the fan's
   sound and speed from power-on (the AMC6821's own default, one fixed duty with no temperature
   loop), and `sensors` (the SDM die temperatures and voltages, kernel patch 0104) idle and under
   a core load (skip while the hwmon driver is off, since 2026-12-08). Then with a Menu core built from the framework's `de25-fan-curve` commit
   (`e510d0a`), which starts the AMC6821's auto temperature-fan mode from the first HDMI walk:
   - STATUS bit 9 (`0x1_2024`) reads 0: the fan controller ACKed all ten writes.
   - The fan follows temperature: quieter than before at idle, faster under load. If it does
     the reverse, CONF1's PWMINV is wrong for this board (bit 3, `0x79` → `0x71`).
   - The lowest duty (30%) does not stall the fan, and it spins up from cold.
   - The remote reading against the SDM die temperature: the table assumes the AMC6821's raw
     remote reads about 21 °C above the die, per Terasic's demo; the curve's start (68 °C raw)
     moves with the real offset.
   - The ARMv8 Crypto Extensions: `aes pmull sha1 sha2` in `/proc/cpuinfo` on all four cores.
8. A deliberately mismatched core, several times, then a matching one.
9. The rest of B4 (the write order and the exposed window; erasing only what the image needs,
   not all 16 MiB, would shrink it), the reset after a write (B8: steps B8.1 and B8.2 belong
   before the first write, the rest after it), the
   loader's 20-load loop, and the power-cut campaign.

**The tester's board** stays the second unit and the Quartus 25.1.1 reference, and becomes the
factory-state acceptance board (critical path, item 15). Two cheap questions for it: which MSEL
position its two JTAG flashes used, and `printenv qspi_clock` at the U-Boot prompt on the factory
flash (non-zero means the factory SPL already took the flash from the SDM).

## Open items on the scan-out contract

The Menu core's scan-out block must meet the contract in
[`de25-fabric-interface.md`](de25-fabric-interface.md) §6. Open on a board:

| ID | Open | Where it is written |
|---|---|---|
| H1 | **A core load and a warm reboot with the reader running** (`CTRL` 1). The rule "write `CTRL` 0, wait for idle" is in place; what happens without it has never been tried, and an abandoned burst may hang the HPS | [`de25-fabric-interface.md`](de25-fabric-interface.md) §4, §6 |
| M4 | **1080p throughput.** Check `STATUS` bit 0 (underrun) after ten seconds at 1920×1080 | [`de25-fabric-interface.md`](de25-fabric-interface.md) §6 |
| L5 | The bridge state after a truncated core; the bench result is unreported | [`de25-fabric-interface.md`](de25-fabric-interface.md) §4 |
| L6 | The ADV7513 init has no I2C bus clear. Not damaging; for the shell's owner | — |
| — | Needs a board: the ADV7513 ACK (`STATUS` bits 7, 8), F2SDRAM reads (`STATUS` bit 1), a rehearsed JTAG restore before any `.jic` of ours | bench order, steps 2, 5 and 6 |

---

## Core ports in design (2026-12-08)

Each spec lives on its fork's branch; no RTL, builds or board runs yet. Each lists the owner decisions it waits for.

| Core | Branch (fork) | Base | Spec | Main point |
|---|---|---|---|---|
| N64 | `mcfbytes/N64_MiSTer` `de25-n64` | `a3139ec` (release N64_20260726) | [`de25/SPEC.md`](https://github.com/mcfbytes/N64_MiSTer/blob/de25-n64/de25/SPEC.md) | RDRAM on `DDRAM2`; a DDRAM2 latency bench gates the first game run; the DE25 Main must copy cart ROM, IPL and 64DD images to the DE25 DDR layout |
| SNES | `mcfbytes/SNES_MiSTer` `de25-snes` | `c61bfd4` (release SNES_20260823) | [`de25/SPEC.md`](https://github.com/mcfbytes/SNES_MiSTer/blob/de25-snes/de25/SPEC.md) | the SNES SDRAM controller on the 1.8 V parts, swept with a MemTest variant first; all coprocessors in one image (M20K tight) |

Saturn waits for SDRAM add-on boards: each 3.3 V 40-pin GPIO header fits one MiSTer SDRAM board (36 pins), so three buses
are possible, but the framework refuses `MISTER_DUAL_SDRAM` on the DE25 today and Saturn's fit is the larger risk.

## Later phases

These shapes stand for the parity work that follows a booting card.

## Phase D3 — Parity — produces L2

Scoped properly when the upstream framework defines fb/audio/core-loading. Standing shapes,
sized now so the plan is costable:

- **D3.1 Patch-series port** — pipeline per D0.3-portable patch: `sonnet` rebase leg →
  compile-check leg → `opus` review of the handful with conflicts. ~30–40 agents ⚠ size.
- **D3.2 Package audit on aarch64** — pipeline over the packages targeted at DE25:
  `haiku` build-config leg → `sonnet` verdict. azcopy is **excluded from the DE25 set**
  (owner disposition 2026-08-19: Microsoft publishes linux-arm64 binaries, so we do not
  package or publish it there; the DE10 armv7 pipeline is untouched). ~25 agents ⚠ size.
- **D3.3 Services/overlay parity** — one `sonnet` leg per existing `docs/*-parity.md`
  (~10), each re-deriving its subsystem for DE25 → `opus` synthesis. ~12 agents.
- **D3.4 Update channel implementation** — per plan §4.2. Small code, maximal care:
  `opus` implement → `fable` adversarial verify ×3 on the board-identity assertion and
  every flash step (this is the board-fatal path) → hardware dry-run with
  `--run-only` + a deliberately mismatched db to prove the assertion fires.
- **D3.5 Installer / full-SD analogue** — re-derive ADR 0020 for the D0.1 layout.
- **D3.6 RT evaluation on big.LITTLE** — measurement-first (cyclictest matrix across
  CPU/IRQ placements) before any variant fragment exists; feeds DP-6 ADR.

## Phase D4 — Decision points → ADRs

Owner dispositions are in plan §6: DP-4/DP-5 decided, DP-1/DP-9 decided in direction, the rest
tabled. Only tabled DPs graduate here: DP-2/3/8 with D3.4, DP-6 with D3.6, DP-10 with L0/community
adoption. DP-9's direction is validated by D0.2, and DP-1's residual (MiSTer-binary inclusion)
waits on adoption (D2.7). Uniform shape: **judge panel** — 3 `opus` independent position drafts
(different priors: conservative / mainline-first / robustness-first) → `fable` synthesis into a
Proposed ADR → owner decides. ~4–5 agents per DP. Never batch multiple DPs into one workflow;
each is a separate decision with its own evidence base.
