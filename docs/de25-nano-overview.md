# DE25-Nano — where it stands and how it works

**Who this is for:** someone technical who has not followed the DE25 work and wants its shape in
ten minutes. Every section links to the document that holds the evidence.
**Status as of 2026-12-09.** This page is the one place that carries the current state; the
other DE25 documents describe one subject each, and several are history (§7).

Tags: **[V]** verified (the column or the text says where); **[U]** unverified, with what would
settle it.

---

## 1. The goal

The owner's words: "for a user to be able to flash an SD-card and boot MiSTer as they currently
do with DE10-Nano without having to mess with JTAG or anything else." Near term: a basic UI, and
loading cores from userspace. The decision record is
[ADR 0036](decisions/0036-de25-scope-and-base-generations.md) (Proposed).

**Today** the tree builds a card that sets the board up and boots to MiSTer's menu: boot firmware,
kernel, the DE10's userspace, a prebuilt Main, the Menu core, and a card that installs itself.
**That path runs on the owner's board since 2026-12-04 [V].** On its first boot the card writes
Altera's stock 26.3 image to the board's flash, once, after saving the old contents
([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md)); that write ends with a power
cycle, because the SDM refuses the reload request ([ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md) §1).
From then on U-Boot loads the Menu core and shows a picture on every boot, Main takes over
the running core, and Linux loads other cores; NES has been played
([`de25-uboot.md`](de25-uboot.md) §15). How cores load, and why this way:
[`de25-core-loading.md`](de25-core-loading.md). Test cards are published as
`de25-test-*` pre-releases for #318; no user release exists.

## 2. The model in six facts

1. **The chip boots from its QSPI flash, never from the SD card.** A small processor in the
   chip, the SDM, starts first and can read only the flash or a JTAG cable **[V, board wiring]**.
2. **The flash holds the SDM firmware and a phase-1; cores are files.** The phase-1 sets up the
   processor, its pins and its DDR, and carries the first-stage loader (SPL). Every fabric design
   is a separate `core.rbf`.
3. **A core loads only over a matching phase-1 and SDM firmware.** The SDM compares an HPS IO
   hash, which depends on the base design and the Quartus version **[V, #318]**, and refuses a
   core built for another SDM firmware version even with a matching hash **[V, #318
   2026-12-01]**. So every core is built against one named *base generation*
   ([`de25-quartus.md`](de25-quartus.md) §5). Candidate generation 1 is Altera's stock 26.3
   image, HPS IO hash `DF9589F2…`.
4. **Terasic's factory flash cannot take cores at all.** It is "FPGA-first": a full image is
   refused at runtime, and no core of ours matches its hash **[V, #318 T1]**. HDMI is dark under
   it, because the HDMI chip is wired to FPGA pins only.
5. **So the flash is rewritten once, by the card's first boot.** U-Boot writes Altera's image
   through the SDM's own flash commands, with an LED pattern, and keeps the old contents on the
   card. With an HPS-first phase-1 in the flash, cores load from U-Boot and from Linux,
   repeatedly and across warm reboots **[V, #318, with the tester's own pair]**. A PC with a USB
   cable is the recovery, not the install ([`user/de25-recovery.md`](user/de25-recovery.md)).
6. **An HPS-first board powers on with an empty fabric.** U-Boot loads the Menu core on every
   boot for there to be a picture. A warm reboot keeps whatever core was loaded; a power cycle
   clears it **[V, #318]**.

What a host program needs to load and talk to a core is one page:
[`de25-fabric-interface.md`](de25-fabric-interface.md).

## 3. The boot chain

| # | Link | Lives in | In the tree | Run on a board |
|---|---|---|---|---|
| 1 | SDM firmware | flash | Altera's 26.3, written by the first boot (before that: Terasic's factory firmware) | Altera's 26.3 **[V, owner's board]** |
| 2 | Phase-1 and SPL | flash | Altera's stock 26.3 `ghrd.hps.jic`: HPS-first, Altera's SPL (owner 2026-12-01; our own SPL is deferred, gate B6) | the tester's own 25.1.1 HPS-first pair **[V]**; Altera's **[V, owner's board]** |
| 3 | `u-boot.itb` (TF-A BL31 + U-Boot + DTB) | card, hidden FAT p1 | ours; TF-A v2.16.0 | ours under the factory SPL **[V, #318]**, with TF-A v2.15.0; with v2.16.0 under both SPLs **[V, owner's board]** |
| 4 | Boot core | card: `/media/fat/menu.rbf` | the Menu core, loaded by U-Boot after a hash check against the flash; a failed or refused load still boots Linux | **[V, owner's board]**, every boot |
| 5 | Linux | card | `Image` + DTB on p1; the root is `linux/linux.img` on the exFAT p2, as on the DE10 | **[V, #318]** |
| 6 | Main and cores at runtime | card, exFAT | a prebuilt Main (`package/de25-main`) adopts the Menu core U-Boot loaded; `de25-fpga-load` loads other cores | the loader **[V, #318 2026-12-01]**; Main and the loader **[V, owner's board]** |

The chain explained step by step, with what can be changed at each step:
[`de25-boot-guide.md`](de25-boot-guide.md). Detail: [`de25-boot-chain.md`](de25-boot-chain.md) §0,
[`de25-uboot.md`](de25-uboot.md) §14–§15, [`de25-sdcard.md`](de25-sdcard.md).

## 4. Where things stand

**Tester's board** = one remote DE25-Nano, issue #318. **Owner's board** = on the bench since
2026-12-04.

| Piece | Desk / QEMU | Tester's board | Owner's board |
|---|---|---|---|
| TF-A and U-Boot under the factory SPL | built, FIT checked | **boots, 10/10 cold boots** (TF-A v2.15.0) | — |
| TF-A v2.16.0 | built | not run | **boots; carried the flash write** |
| Kernel, DTS, SD at high speed, OCRAM node | built | **boots to a login; full-card read clean** | — |
| Two-stage card and first-boot installer | QEMU, with a power cut | **installs and reboots once (ADR 0035 B0 a–c)** | Windows view (d) owed |
| Core load over an HPS-first flash | — | **once from U-Boot; from Linux 20 in a row, and one after each of 10 warm reboots** — with the tester's own Quartus 25.1.1 pair and a bench module | — |
| TF-A patch `0002` (the FPGA service path, [ADR 0034](decisions/0034-de25-fpga-service-path.md)) | host harness | **confirmed 2026-12-01** (the BL31 in those runs was ours, with `0002`) | — |
| `de25-fpga-load` (our loader) | builds | **passed 2026-12-01**: cold, after a warm reboot, a missing file | — |
| Base generation 1 (candidate): Altera's stock 26.3 image | **hash test 1 passes [V 2026-11-28]**; test 2 partly (a framework core keeps the hash, 2026-11-30) | — | **separately built cores load over it** (Menu, NES, PSX, MemTest) |
| First-boot flash write (U-Boot through the SDM) | built and reviewed | not run | **wrote generation 1 over the factory flash (2026-12-04)**; the reload at its end is refused, so it ends with a power cycle |
| U-Boot loads the Menu core, with the pairing check and the picture | every branch run in a sandbox U-Boot | not run | **every boot**; the hash is read with `qspiread` on generation 1 |
| Main (prebuilt), adopting the Menu core | packaged | not run | **reaches the menu from a plain power-on; loads other cores** |
| Menu core with the scan-out block | built against generation 1, in its own repository | not run | **1080p picture** |
| User documentation | drafted, times unmeasured | — | — |

**What the hardware results do not yet show.** A first boot that ends without the user touching
the power: the SDM refuses the reload on a standard layout, and generation 1 hands the flash to the
HPS, so the card cannot write it again. Generation 2 would fix both and is on hold
([ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md)). Also unmeasured: the write's
exposed window (B4), and a timed core switch on the owner's board.

## 5. Gates and open work

The bench gates for the flash image, in [ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) §4–§5:

| Gate | Question | State |
|---|---|---|
| B0 | the two-stage card boots on the factory flash | **pass** (a–c); (d) owed |
| B1 | fuse status | not read |
| B2 | cores load over an HPS-first image; warm reboots | **pass** |
| B2b | the hash holds across separate compiles | test 1 **pass**; test 2 partly; the load over one phase-1 is owed |
| B3 | the first-boot write while the SDM owns the flash | **superseded 2026-12-01:** U-Boot writes through the SDM's own flash commands, so no handover; ran on the owner's board 2026-12-04 |
| B4 | write time, write order, the exposed window | not measured |
| B5 | an RSU layout fits and builds | fits by size; not built |
| B6 | our own SPL in the image | deferred: Altera's SPL ships (owner 2026-12-01) |
| B7 | redistribution terms | Altera's stock image ships under its baseline licence (MIT-style, Altera devices only) |
| B8 | what a reboot does after the flash is rewritten; whether the SDM reloads the chip on request | **answered 2026-12-04:** the SDM refuses the reload (`0xc`) on the factory image and on generation 1, so the card asks for a power cycle |
| B9 | a second write on a board already updated | **no:** generation 1 hands the flash to the HPS, and the SDM refuses `QSPI_OPEN` (`0x81`) |

Not on that list, and on the path to the goal: a basic UI and core loading from userspace
(D2.15, which the prebuilt Main now covers in part), the loader's pairing check and the quiesce
contract (D2.11), the core template (D2.14). The video contract is decided: one scan-out block at
LW `0x1_2000` in every core with video (ADR 0036 §5 item 1;
[`de25-fabric-interface.md`](de25-fabric-interface.md) §6). Tasks, the critical path and the
bench order: [`de25-nano-tasks.md`](de25-nano-tasks.md).

**HDMI frame rate.** The board's Si5332 clock chip is reachable from the fabric and was trimmed
live on 2026-12-09; the framework change that puts it to use awaits the owner's decision (D2.18,
[`de25-si5332-overview.md`](de25-si5332-overview.md)).

**Known anomalies, recorded, not explained:** after a warm reset, the first core load prints
`S2F/LWS2F bridge enable: Timeout hdskack`, and still succeeds. A load the SDM refuses through
Linux hangs the service layer instead of failing (ADR 0035 §5).

## 6. Two boards

| Board | Role |
|---|---|
| The owner's | everything destructive or visual: recovery drills first, then the first-boot flash write, the boot core, HDMI, the power-cut campaign |
| The tester's (#318) | the second unit and the Quartus 25.1.1 reference; offered to test generation 1 (2026-12-02); optionally runs `de25-test-*` cards knowing a JTAG recovery may be needed |

## 7. Map of the documents

**Read in this order.**

| # | Document | Read it for |
|---|---|---|
| 1 | this page | the state and the shape |
| 2 | [`de25-boot-guide.md`](de25-boot-guide.md) | how the board boots, step by step: what runs, where it is stored, what can be changed, what we do |
| 3 | [`de25-quartus.md`](de25-quartus.md) | which Quartus, the two licences, the version freeze, what a core build must do |
| 4 | [`de25-fabric-interface.md`](de25-fabric-interface.md) | what a host program needs: loading, rules around a load, the address map |
| 5 | [`de25-core-loading.md`](de25-core-loading.md) | how cores reach the fabric, why other ports used the flash or a reboot, and the log of how our path was proven |
| 6 | [ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md), [ADR 0036](decisions/0036-de25-scope-and-base-generations.md), [ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md) | the flash image and its gates; the scope and the base generations; generation 2 (SDM-owned flash, RSU layout) |
| 7 | [`de25-base-image.md`](de25-base-image.md) | why the base design and its HDL were retired, and where the pieces went |
| 8 | [`de25-boot-chain.md`](de25-boot-chain.md) | the chain as an evidence ledger, and what would brick or strand a board |
| 9 | [`de25-sdcard.md`](de25-sdcard.md), [`de25-uboot.md`](de25-uboot.md) | the card and its installer; the bootloader build |
| 10 | [`de25-nano-tasks.md`](de25-nano-tasks.md) | live tasks, the critical path, the bench order |

**For users:** [`user/de25-first-boot.md`](user/de25-first-boot.md),
[`user/de25-recovery.md`](user/de25-recovery.md).

**Reference, as needed.**

| Document | Read it for |
|---|---|
| [`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7 | the `/dev/mister` nodes and the full memory map |
| [`de25-dts-rationale.md`](de25-dts-rationale.md) | every device-tree node and why |
| [`de25-kernel-config.md`](de25-kernel-config.md) | the kernel configuration |
| [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) | the reconfiguration path through the kernel; §12 is what was measured |
| [`de25-porting-lessons.md`](de25-porting-lessons.md) | porting a core: the checklist, the Quartus Prime Pro traps, the board faults the NES, PSX, SNES, N64 and MemTest ports hit, and how each was found |
| [`de25-framework-docs.md`](de25-framework-docs.md) | the framework's own documents (porting guide, PLLs, route A, LW bridge, OCRAM mailbox), in Template_MiSTer |
| [`de25-psx-sdram-port.md`](de25-psx-sdram-port.md) | porting a core's SDRAM controller to the board's 1.8 V SDRAM: the PSX core's case, CL limits, the bench method |
| [`de25-core-clocks.md`](de25-core-clocks.md) | a core's clocks and PLL sites; the PSX video PLL that never locked, why, and the rule for a port |
| [`de25-si5332-overview.md`](de25-si5332-overview.md), [`de25-si5332.md`](de25-si5332.md), [`de25-clocks-inventory.md`](de25-clocks-inventory.md) | the board's Si5332 clock chip, reachable and trimmable from the fabric: the plain-words story, the register detail and board results, every clock and option |
| [`de25-synthesis-differences.md`](de25-synthesis-differences.md) | constructs Quartus Prime Pro builds differently from the DE10's Quartus 17, the PSX core's sites, and how to check a core |
| [`de25-memory-interfaces.md`](de25-memory-interfaces.md) | every memory path a core or Main uses, DE10-Nano beside DE25-Nano: speed, latency, what is shared, and what goes on which port |
| [`de25-ddr-latency.md`](de25-ddr-latency.md) | DDR latency measured on both boards, its effect on the N64, every fix considered and the plan |
| [`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md) | the fabric-side LPDDR4 as a core's RAM: the IP, PLL sites, bench figures, the shell design and its quirks |
| [`de25-ddram2-publication-plan.md`](de25-ddram2-publication-plan.md) | the order in which the fabric-memory framework and the PSX core reach a test card, the gates, and the owner's decisions |
| [`de25-bench-methods.md`](de25-bench-methods.md) | measuring a core on the bench: loading a test core, the clock probe, the scaler's frame buffers |
| [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) | vendor kernels against mainline; the test order T0–T5 and its results |
| [`de25-memory-layout-proposal.md`](de25-memory-layout-proposal.md) | a proposal for the HPS-DDR layout |
| [ADR 0027](decisions/0027-de25-nano-multi-board-readiness.md), [ADR 0029](decisions/0029-de25-implementation-path.md), [ADR 0034](decisions/0034-de25-fpga-service-path.md) | the earlier decisions, each with its amendments |

**History.** Correct for their dates, superseded in places, kept because other documents cite
them.

| Document | What it was |
|---|---|
| [`de25-history.md`](de25-history.md) | Phases D0 and D1, Waves 1 to 6, the DU7 boot-path record |
| [`de25-nano-plan.md`](de25-nano-plan.md) | the 2026-08 readiness plan: the board, the layer model, the decision points |
| [`de25-implementation-path.md`](de25-implementation-path.md) | the desk analysis behind ADR 0029 |
| [`de25-reference-implementation.md`](de25-reference-implementation.md) | what a third-party port's sources showed |
| [`de25-patch-portability.md`](de25-patch-portability.md) | the audit of the DE10 patch series |
| [`de25-readiness-ledger.md`](de25-readiness-ledger.md) | where the DE10's assumptions were baked into scripts and CI |
