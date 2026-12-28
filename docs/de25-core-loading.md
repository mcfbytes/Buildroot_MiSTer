# DE25-Nano: how cores get into the FPGA

**Who this is for.** MiSTer developers and newcomers who want to know how a core reaches the
DE25-Nano's fabric, why earlier DE25 work concluded that cores had to live in the QSPI flash or
needed a reboot, and why this project loads them as files from the SD card instead. It is a guide
first (§1 to §5) and a dated log second (§6). It links to the documents that hold the evidence and
does not repeat their detail.

**Status, 2026-12-28.** The path works and is in routine use on the owner's board. From a plain power-on, U-Boot
loads the Menu core and shows a picture, Main takes it over, and Main loads every other core from the card **[V]**.
The open problem is the *first* flash write, which ends with a manual power cycle (§7). To port a core, start at
[`de25-porting-lessons.md`](de25-porting-lessons.md); this page explains its step 3.

**Tags**, as in the other DE25 documents: **[V]** verified on a board (whose is named) or against a
source line; **[S]** built, or run in simulation or a sandbox; **[I]** inference; **[U]**
unverified, with what is missing. A claim about another port's code or board is tagged **[V
there]** when its sources say so, and is not a claim about ours.

Related: [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) (the kernel path and the bench record,
§12); [`de25-uboot.md`](de25-uboot.md) §14 (the flash write) and §15 (the boot-time load);
[`de25-fabric-interface.md`](de25-fabric-interface.md) (what a host program must do);
[`de25-quartus.md`](de25-quartus.md) §5 (base generations);
[`de25-reference-implementation.md`](de25-reference-implementation.md) (a third-party port);
[ADR 0034](decisions/0034-de25-fpga-service-path.md),
[ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md),
[ADR 0036](decisions/0036-de25-scope-and-base-generations.md),
[ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md).

---

## 1. The short answer

On the DE10-Nano, Main writes a core's `.rbf` into the Cyclone V's FPGA manager and the fabric
changes in a moment. The DE25-Nano's Agilex 5 has no such door. A separate processor in the chip,
the **SDM** (Secure Device Manager), owns configuration. Linux hands it the bitstream through EL3
firmware (TF-A's BL31), and the SDM decides whether to accept it
([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §1, §2).

Three ways of getting a core in have been tried on this board:

| Approach | How a core gets in | Time per switch | Who used it |
|---|---|---|---|
| **QSPI slots (RSU)** | the core's image is written into a slot of the 16 MiB configuration flash, then the SDM is restarted into it | minutes for the write, then a reboot; room for the Menu plus one or two cores | a third-party port, first tier, later retired **[V there]** |
| **Reboot launcher** | the core stays a file on the card; Linux records the choice and warm-reboots, and U-Boot loads it at boot | about 30 to 35 s | the same port, second tier **[V there]** |
| **HPS-first, load from Linux** (ours) | the flash holds only the processor's setup; every core is a file; U-Boot loads the Menu at boot and Linux loads any later core through the kernel's FPGA manager | about 2.1 s per load | this project **[V]** |

The rest of this page says why the first two were reasonable conclusions, what had to be true for
the third to work, and how it was proven.

## 2. Background: five words

| Word | Meaning on this board |
|---|---|
| **SDM** | the configuration processor. At power-on it reads the QSPI flash (never the SD card), configures the chip and starts the ARM cores, the **HPS** |
| **Phase-1** | in an *HPS-first* design, the part of the configuration that sets up the HPS's pins and DDR and carries the first-stage loader (SPL). It lives in the flash. It configures no fabric |
| **Core `.rbf`** (phase-2) | the fabric image of an HPS-first design. It can be loaded any number of times after boot |
| **FPGA-first** | the other boot order: the SDM configures the whole chip, fabric included, before the HPS starts. Quartus emits only *full* images for it, no separate core |
| **HPS IO hash** | a 32-byte hash of the HPS's I/O setup, stored in the phase-1 and in every core. The SDM loads a core only if the two match ([`de25-quartus.md`](de25-quartus.md) §5) |

A consequence that surprises DE10 developers: **an HPS-first board powers on with an empty
fabric**, and nothing shows on HDMI until something loads a core, because the HDMI transmitter's
control bus is wired to FPGA pins only. A warm reboot keeps whatever core was loaded; a power
cycle clears it **[V, #318]** (ADR 0035 §5, "D2 note").

## 3. Why others concluded "QSPI only" or "a reboot per core"

Each of the findings below is real. Under the conditions in which they were made (the factory
flash, stock firmware, a vendor or 6.18-class kernel), concluding that cores must sit in the flash
or be loaded across a reboot was correct.

### 3.1 The factory flash cannot take a core at runtime

Terasic ships the board **FPGA-first** (`quartus_pfg -i` reads `HPS_AFTER_INIT_DONE`), with the
QSPI owned by the SDM after boot.

- A full image sent at runtime is refused: config status `0xf0040000`, "Bitstream element not
  understood" **[V, #318, 2026-11-25]**.
- An HPS-first `core.rbf` is refused with the same status, because making a design HPS-first moves
  its HPS IO hash away from the factory one **[V, #318]**.
- Terasic's System CD produces no `core.rbf`, and the design has no CvP.

So on an untouched board, no file loads a core at all
([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) §1;
[`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §11 row 17). The only way to change the fabric is
to change what the SDM reads at power-on: the flash.

### 3.2 The pairing is strict, and depends on tool versions

- The HPS IO hash moves with the base design **and** with the Quartus version: the same project
  gave a different hash under 26.3 than under 25.1.1 **[V, #318]**.
- Exporting one more bridge in Platform Designer moved it too, with no pin or clock change
  **[V, #318, 2026-12-02]** ([`de25-quartus.md`](de25-quartus.md) §5).
- The SDM also refuses a core built for a different **SDM firmware** version, even with a matching
  hash: `0xf0010056`, "Bitstream Section Compatibility Update Error". The Quartus Programmer writes
  its own SDM firmware, so a board flashed with the 26.3.0 Programmer refused 25.1.1 cores until it
  was reflashed with the 25.1.1 Programmer **[V, #318, 2026-12-01]** (ADR 0035 §5, "SDM firmware").

Anyone who built cores separately from the flash image, with whatever Quartus they had, would see
cores refused for reasons the error codes do not explain.

### 3.3 Stock BL31 breaks the mainline FPGA manager

Read in TF-A v2.15.0 ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §2.5;
[ADR 0034](decisions/0034-de25-fpga-service-path.md) §1):

- BL31 advertises a buffer window (`0x80400000`, length `0x1C00000`) and then rejects every buffer
  in it, because its range check starts at `0x82000000`. The kernel's first data submit is refused
  **[V, source]**.
- BL31 reports completed buffers with `0x80000000` subtracted. The kernel matches completions by
  exact address, finds none, and the FPGA manager spins **[V, source]**.

Vendor kernels work around both by adding `0x80000000` and asking for remapper bypass, paired with
an SMMU mapping. A mainline kernel on stock firmware cannot program this fabric with the SMMU on or
off.

### 3.4 Mainline has no userspace trigger

The FPGA manager's sysfs (`name`, `state`, `status`) and the region's (`compat_id`) are read-only,
and there is no ioctl. The `/sys/kernel/config/device-tree/overlays/` path that vendor recipes use
is `CONFIG_OF_CONFIGFS`, a 2014 series that was never merged
([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §2.6, §3.2). Mainline 6.18 also lacked the
Agilex 5 service node and match-table entries
([`de25-reference-implementation.md`](de25-reference-implementation.md) §3). A port that assumed
the configfs path failed structurally, not intermittently.

### 3.5 The reliability reports

| Report | What was seen | Source |
|---|---|---|
| Community thread (*AXE5*, Altera forum 312795) | a hang when `core.rbf` is configured a second time or after a warm reboot, in U-Boot; the LWH2F bridge implicated; called a silicon issue | [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §6.1 row 4a **[U]**, snippet and Wayback grade |
| Third-party port, HPS-first | a fatal asynchronous SError on the first fabric read about 26 s into every warm-reboot boot; the leading hypothesis (a double `bridge enable`) was tested and refuted; JTAG recovery needed | [`de25-reference-implementation.md`](de25-reference-implementation.md) §4, "Fabric-at-boot posture" **[V there]** |
| Same port, live reload | a raw overlay trigger timed out on the 300 ms `RECONFIG_REQUEST` and wedged the board | same, §3 **[V there]**. The 300 ms ceiling is 6.18-class; 7.3.4 and our 7.4 pin wait 5000 ms |
| Same port, after a load | an LWH2F access too soon after config-complete hung a CPU on the AXI bus (no bus timeout): an RCU stall, and a warm reset from there came back dark | same, §3 **[V there]**. The port settled 3 s before and 5 s after a load |
| U-Boot `fpga load` | wedged the SDM on another port's image; that launcher was retired | [`de25-boot-chain.md`](de25-boot-chain.md) §7b F1 **[V there]** |

### 3.6 What the third-party port built as a result

From [`de25-reference-implementation.md`](de25-reference-implementation.md) §1 and §4:

1. **QSPI slots (RSU tier).** Each core was pushed into a QSPI application slot through the SDM's
   mailbox in 4 KiB writes with a 50 ms settle each and a chip-select re-assert per write, then
   read back and checked, then the SDM was restarted into it. For a 3.35 MB core that is at least
   817 round trips and 41 s of sleeps alone: "the ~minutes-long FCS rewrite". The slot map left
   room for the Menu plus two cores, later one **[V there]**.
2. **Reboot launcher.** Cores stayed files on the card; Main wrote the choice to a file and
   warm-rebooted, and U-Boot `fpga load`ed it. Main's message read "Loading core... (board reboots
   ~30s)"; the port's comments say about 35 s **[V there]**.
3. **Live reload** through a small driver over `of_overlay_fdt_apply()`, about 8 s with settle
   windows. Its own commit said it had "NOT yet been end-to-end tested" **[V there]**.
4. It **retired HPS-first** for a full image in QSPI that configures a Menu fabric at every reset,
   because of the warm-reboot SError in §3.5 **[V there]**.

Given §3.1 to §3.5, each step was a sound response: with no way to load into a running FPGA-first
board, and an HPS-first board that crashed after warm reboots, the flash and the reboot were the
paths that worked.

## 4. What we do: HPS-first, cores as files

### 4.1 The flash holds generation 1, written once

The flash gets **Altera's stock 26.3 DE25-Nano image** (`ghrd.hps.jic`): HPS-first, with Altera's
SDM firmware and SPL, and no fabric logic. We do not build it. `package/de25-qspi-image` downloads
it with pinned hashes and converts it to raw flash bytes (2,502,656 B); no Quartus is involved
([`de25-uboot.md`](de25-uboot.md) §14, "The image").

The card's first boot writes it, from U-Boot, before Linux: `de25-qspi/flash.scr` saves the whole
old flash to the card, tests the write path with a write that changes no bit, erases, writes and
verifies, all through the SDM's own flash mailbox (`sdmflash`, U-Boot patch `0003`, a port of
jclark/de25-nano-debian's command) ([`de25-uboot.md`](de25-uboot.md) §14;
[ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) D4). A PC with the free
Programmer is the recovery, not the install ([`user/de25-recovery.md`](user/de25-recovery.md)).

This answers §3.1: the factory image is replaced, once, by one that takes cores.

### 4.2 One pinned base generation

Every core is built against one named **base generation**: a Quartus build, a base design and the
HPS IO hash they produce ([ADR 0036](decisions/0036-de25-scope-and-base-generations.md) D3;
[`de25-quartus.md`](de25-quartus.md) §5). Generation 1 (still marked *candidate*):

| Part | Value |
|---|---|
| Quartus | Prime Pro 26.3.0 Build 114, no patches |
| Base design | Altera `terasic-de25-nano-devkit/baseline-a55`, tag `QPDS26.3_REL_BASELINE_PR`, commit `8d88fc5` |
| HPS IO hash | `DF9589F2…4B1F`, at `0x6A374` in a core and `0x200348` in the flash |
| SDM firmware | the 26.3 firmware inside the same image, written with it |

Because the flash write carries the SDM firmware too, the firmware and the cores come from one
Quartus version, which answers both halves of §3.2. The base already exports every bridge and all
64 `f2h_irq` lines, so a core cannot move the hash by using one.

### 4.3 A hash check before every boot load

Before U-Boot loads the Menu, `de25-boot/core.scr` reads the core's HPS IO hash and the flash's and
skips the load on a mismatch, so a wrong core leaves the board dark but booting, not hung
([`de25-uboot.md`](de25-uboot.md) §15 step 3). It reads the flash with `sdmflash read`, and, when
the SDM refuses that (generation 1 gives the HPS the flash, §7), with `qspiread`, a read-only
command through the HPS's own QSPI controller (U-Boot patch `0004`, commit `a2f6161`). No write
verb exists in either path at runtime ([`de25-uboot.md`](de25-uboot.md) §4.3).

At runtime the check is the host's: the framework's documentation says the card's loader, Main, checks each core's
hash against the flash first ([DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md)), and the project
said so on #318. A refusal by Main has not been shown on a board. The kernel module
does not check, so a file written to it by hand goes to the SDM as it is (task D2.11). It matters more
there: a load the SDM refuses through Linux hangs the kernel's service layer for good instead of
returning an error ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12.4).

### 4.4 TF-A patches `0002`, `0003` and `0004`

`board/mister/de25nano/patches/arm-trusted-firmware/0002-plat-intel-agilex5-fpga-config-address-contract.patch`
fixes the two BL31 bugs of §3.3 in one file: `FPGA_CONFIG_WRITE` accepts the window BL31 itself
advertises, and completions return the caller's own address unless the caller asked for remapper
bypass, so vendor kernels keep working against the same BL31
([`de25-uboot.md`](de25-uboot.md) §8; [ADR 0034](decisions/0034-de25-fpga-service-path.md)). With it,
mainline's unmodified `stratix10-svc` and `stratix10-soc` drivers program the fabric, the SMMU
stays off, and no DE25-specific kernel patch is on this path. The #318 tester confirmed their BL31
carried it (2026-12-01) **[V]**.

`0003-plat-intel-mailbox-sensor-requests-and-core-loads.patch` (2026-12-23, `155003f`) keeps Linux's sensor
requests and core loads from breaking each other in the SDM's mailbox (§4.8), and asks up to four times, 100 ms
apart, when the SDM refuses to start a configuration.

`0004-plat-intel-fpga-config-keep-the-SDM-supplied.patch` (2026-12-24, `4ad4c00`) ends a fault that hung core loads now
and then. The SDM stops for good if the second block of a core arrives after it has finished the first. BL31 now sends
the first blocks together, and cancels a load that makes no progress for 4 s ([`de25-cpu-clocks.md`](de25-cpu-clocks.md) §4).

### 4.5 `de25-fpga-load` instead of overlays

`package/de25-fpga-load` is a small out-of-tree module that calls `fpga_mgr_load()` directly, with a
30 s completion timeout, and runs no overlay ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md)
§3.2 option (b); [`de25-fabric-interface.md`](de25-fabric-interface.md) §3). A host writes a file
name to `/sys/class/misc/de25-fpga-load/load`; the file is staged in `/run/fpga`. The write returns
when the SDM is done, with the load's error. `generation` and `completed` counters let a host tell
whether someone else has loaded a core. This answers §3.4.

### 4.6 The order of a load

| # | Step | Who | Why |
|---|---|---|---|
| 1 | Stop HPS→fabric traffic and the fabric's own DDR masters (scan-out `CTRL` 0, wait for idle) | the host (Main) | a load turns the F2SDRAM bridge off with no drain |
| 2 | Refuse the load with `-EBUSY` if any other process maps the LW (`0x2000_0000`) or first H2F (`0x4000_0000`) window, and name it in the log | `de25-fpga-load` (commit `8e9db5b`) | an access into a window during a load never completes; a second Main wedged a CPU this way **[V, owner's board, 2026-12-05]** ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §7.5) |
| 3 | `fpga_mgr_load()`, a full configuration | `de25-fpga-load` → service layer → BL31 → SDM | §4.4 |
| 4 | BL31 re-enables the bridges | BL31 | U-Boot's `fpga load` asks for a *partial* configuration, after which BL31 does not, so U-Boot runs `bridge enable` itself |
| 5 | Identify the shell: SHELL_MAGIC `0x41355348`, SHELL_GEN `0x00010002`, SHELL_CAPS bits 0-4 set (`0x1F`; route-A shells `0x19F`), TICKS within 2 % of 50 MHz | the host; U-Boot's `core.scr` at boot | a core that is not the expected one is never driven |
| 6 | Release the shell: `FABRIC_CTRL` (`0x2001_0014`) bit 0, then wait for SHELL_STAT bit 2 | the host; `core.scr` | until released, the LW window reads `0xDEADBEEF` and drops stores |
| 7 | Start the core: `RUN`, the scan-out block, then GPO bit 31 (host present) after 0.5 s | the host; `core.scr` | written earlier, GPO bit 31 left HDMI stuck **[V, owner's board, 2026-12-04]** (commit `2d05348`) |

Steps 5 to 7 are the shell's contract ([`de25-fabric-interface.md`](de25-fabric-interface.md) §5,
§6); `board/mister/de25nano/de25-boot-core.cmd` is the reference implementation.

### 4.7 Who loads what

- **At boot, U-Boot loads the Menu core**, `/media/fat/menu.rbf`, after the hash check, puts the boot
  picture up through its scan-out block and passes `de25.boot_core=loaded` to Linux. A one-way off
  switch (`de25-boot/core-trying`) stops it retrying a load that never reached Linux
  ([`de25-uboot.md`](de25-uboot.md) §15). This is the DE10's "menu.rbf on every boot" with a
  different loader.
- **After boot, Main adopts the running Menu core** and loads every other core through
  `de25-fpga-load`. No reboot, no flash write.
- **On the card a core is two files**, `<name>_<date>.rbf` and `<name>_<date>.json`. The `.json` names the `.rbf` in its
  `rbf` field and carries the base generation's HPS IO hash. Keep both, under their own names.

### 4.8 What has been measured

| Result | Where | Tag |
|---|---|---|
| 30 loads from Linux over an HPS-first flash: 20 in a row, then one after each of 10 warm reboots, each followed by an LW-bridge read; plus one from the U-Boot prompt. No hang, no SError | #318's bench, 2026-11-26, the tester's own Quartus 25.1.1 pair, a bench module | **[V]** |
| Our loader: cold load 2180 ms; first load after a warm reboot 2791 ms; four more 2106 ms each; a missing file returns `-ENOENT` and leaves the fabric untouched | #318, 2026-12-01, a 1,581,056 B core | **[V]** |
| `S2F/LWS2F bridge enable: Timeout hdskack` from BL31 on the first load after a warm reset (it reconfigures a fabric that survived the reset); later loads clean; every such load reached "operating" | #318 | **[V]**, unexplained |
| The Menu core loads from U-Boot with a picture on every boot, and a plain power-on reaches the MiSTer menu | owner's board, 2026-12-04 to 2026-12-08 (commits `ed51419`, `0392ec9`; [`de25-uboot.md`](de25-uboot.md) §15) | **[V]** |
| The SDM's temperature and voltage sensors, read without pause for 25 minutes, with core loads in between: 58 of 58 loads passed | owner's board, 2026-12-23 (`155003f`) | **[V]** |
| Loads while all four CPUs work and change speed: hung at load 2, 16 and 27 in three runs without patch `0004`; with it 245 of 245 in four runs | owner's board, 2026-12-24 ([`de25-cpu-clocks.md`](de25-cpu-clocks.md) §3) | **[V]** |
| Separately compiled cores (Menu, NES, PSX, MemTest) load over Altera's stock phase-1; NES's Castlevania played | owner's board, 2026-12-04 to 2026-12-07 (commits `0392ec9`, `cb79538`, `c36d311`) | **[V]** |
| The later cores (ZX-Spectrum, SNES, N64, Minimig) load the same way | owner's board for SNES, N64 and Minimig, #318's for ZX-Spectrum; 2026-12-15 to 2026-12-21 (commits `6691467`, `653d20a`, `a9b5394`, `618b0e8`, `e28d83a`) | **[V]** |
| The 64 cores of [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports) load the same way. Most were only seen to start | owner's board, to 2026-12-26 (`2a804ee`; that repository's README says what was tried) | **[V]** |
| Our loader's own time for NES and PSX: 2115 to 2125 ms | owner's board, 2026-12-04 | **[V]** |
| A refused load through Linux hangs the service layer (D-state in `kthread_stop`) | #318, 2026-12-01 | **[V]**; cause **[I]** |
| Cores that use the fabric LPDDR4B add 1.19 s of memory calibration after each load | owner's board, 2026-12-06 ([`de25-memory-interfaces.md`](de25-memory-interfaces.md)) | **[V]** |
| N64 and PSX, which use that memory, did not start in 2 of about 100 loads. More than 300 loads of cores without it had no such failure | owner's board, 2026-12-24 ([`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md)) | **[V]**; cause **[I]** |

**The sensor fault, explained.** On 2026-12-08 the SDM sensor driver was turned off, because polling it stopped core
loads until a power cycle. The cause was in BL31, not in the SDM. BL31 answered "not ready yet" with an error, so Linux gave the
request up and BL31 kept it. After 32 of those the queue was full for good, and core loads use the same queue. A sensor
request during a load also left the load hanging. Patch `0003` fixes both and refuses sensor requests while a
core loads. The driver is on again since `155003f`.

Not measured: a whole core switch from Main's menu, timed; the split of the 2.1 s between
the card read, the copy and the SDM ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §6.3).

**Why §3.5 did not repeat here [I].** The AXE5 hang and the port's warm-reboot SError did not
reproduce in 30 loads and 10 warm reboots on #318, and has not been reported on the owner's board,
where U-Boot loads the Menu after every reboot. Which difference
matters is not isolated. Candidates: a matching phase-1 and SDM firmware from one Quartus version;
the patched BL31; the 7.4 kernel's 5000 ms timeouts against 6.18's 300 ms; and the rule of §4.6
that nothing touches a bridge window during a load.

## 5. Side by side

| | QSPI slots | Reboot launcher | HPS-first, load from Linux |
|---|---|---|---|
| Switch time | minutes, then a reboot | about 30 to 35 s | about 2.1 s, plus 1.19 s for an LPDDR4B core |
| Cores available | Menu plus one or two | every file on the card | every file on the card |
| Writes to the flash | at every core switch | none | once, at the first boot |
| Fabric at power-on | the Menu, from the flash | the Menu, from the flash | empty until U-Boot loads the Menu |
| Kernel needs | vendor FCS mailbox driver | none beyond boot | mainline FPGA manager + a small module |
| Firmware needs | the port's BL31 changes | stock | BL31 patches `0002`, `0003` and `0004` |
| Pairing risk | low: images are built with the flash | as ours | managed: one base generation and a hash check before the boot load |

## 6. Log

Dates are commit dates; SHAs are on master.

| Date | What happened | Source |
|---|---|---|
| 2026-08-21/22 | Desk research: no memory-mapped FPGA manager on Agilex 5; no overlay loader in mainline; the third-party port analysed (QSPI slots, reboot launcher, unproven live path) | `f521927`; [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md), [`de25-reference-implementation.md`](de25-reference-implementation.md) |
| 2026-11-17 | Stock BL31's address bugs found in source; TF-A patch `0002`; ADR 0034 (fix the firmware, keep the kernel vanilla) | `73ba69f` |
| 2026-11-25 | #318: no core loads over the factory flash (`0xf0040000`); ADR 0035, our own flash image written once | `d919369` |
| 2026-11-26 | #318: an HPS-first pair loads once from U-Boot and 30 times from Linux, 10 of them after warm reboots, no SError; HPS-first decided (ADR 0035 D2) | `c9ae07b` |
| 2026-11-27 | `de25-fpga-load` packaged; an HPS-first image configures no fabric at power-on | `f367f0f`, `6f48f8e` |
| 2026-11-28 | Base generations (ADR 0036); hash test 1 passes: our compile of Altera's baseline reproduces `DF9589F2…` | `bf7a751` |
| 2026-11-30 | Hash test 2, partly: a separately built framework core keeps the hash | `12644d8` |
| 2026-12-01 | Our loader passes on #318 (2180 / 2791 / 2106 ms); the SDM firmware refusal (`0xf0010056`) and the service-layer hang found; the one-time flash write through the SDM (`sdmflash`) and U-Boot's Menu load with a picture are built | `94aed53`, `bd6b9fa`, `f685402` |
| 2026-12-02 | U-Boot Menu load and splash merged (PR #333); Main v0.7.0 adopts U-Boot's Menu core | `599f2d6`, `1487d75` |
| 2026-12-03 | The flash write ends by asking the SDM to reload the chip (`sdmflash reconfig 0`) | `b691ab1`, `91e3849` |
| 2026-12-04 | Owner's board, first day. The card writes generation 1 over the factory flash through the SDM. The reload is refused (`0xc`), so the board is power-cycled. Generation 1 gives the HPS the flash, so `sdmflash` gets `0x81`; the hash check moves to `qspiread`, the hash matches and the Menu loads. The kernel DT is moved out of the core's memory; GPO bit 31 after the picture; the loader starts before Main. A plain power-on reaches the menu | `a2f6161`, `2d05348`, `ed51419`, `0392ec9`; [`de25-uboot.md`](de25-uboot.md) §14, §15; [ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md) §1 |
| 2026-12-04/05 | ADR 0037 (generation 2: SDM-owned flash, RSU layout) accepted, then on hold: G1 and G2 pass, G3 fails with Altera's SPL; the owner stays on Altera's stock generation 1 | `9083b15`, `b031e94`, `037c3d6` |
| 2026-12-05 | A second Main loading beside a running one wedged CPU1; the loader now refuses a load while another process maps a fabric window | `8e9db5b` |
| 2026-12-07 | NES core on the card; Castlevania played | `c36d311` |
| 2026-12-08 | The SDM hwmon driver turned off: polling it wedged the SDM mailbox that core loads use, until a power cycle (explained and fixed 2026-12-23, §4.8). The flash update reads an HPS-owned flash with `qspiread` and boots on; on the board both reads matched and nothing was written | `094130d`, `15c64cc`, `ba60434`, `35a6038` |
| 2026-12-14 | One package, `package/de25-cores`, holds every core on the card except the Menu | `d581039` |
| 2026-12-15 | Route A: PSX and MemTest rebuilt with their clocks on the fixed 50 MHz pin; Main v0.7.5 sets the pixel clock per video mode; ZX-Spectrum, a third party's core, joins the card | `3b04b52`, `dbf73e8`, `6691467` |
| 2026-12-16 | Menu and NES on route A; U-Boot accepts route-A shells (capabilities `0x19F`); Main v0.7.7 keeps 1080p60 on older shells | `53a9a23`, `09c35ab` |
| 2026-12-17 | The kernel boots from `linux/` on the exFAT partition, beside `menu.rbf` | `921fb16` |
| 2026-12-18 to 12-21 | SNES, N64 and Minimig pinned in `package/de25-cores` | `653d20a`, `a9b5394`, `618b0e8`, `e28d83a` |
| 2026-12-23 | The sensor and core-load fault found and fixed in BL31 (TF-A patch `0003`); sensors on again | `155003f` |
| 2026-12-24 | Core loads that hung now and then: the SDM's deadline for the second block found, TF-A patch `0004`. The CPUs get their rated clocks (TF-A patch `0005`) | `4ad4c00`, `29d4495` |
| 2026-12-26 | 71 cores on the card, 64 of them from MiSTer-de25-ports. The Menu core clears both SDRAM chips at its start, because the SDRAM keeps its contents over a core load | `2a804ee` |

## 7. Current limits

**The boot path works.** Power-on, Menu with a picture, Main, runtime loads: all on the owner's
board (§4.8). What is open:

1. **The first flash write ends with a manual power cycle.** After the write, `flash.scr` asks the
   SDM to reload the chip (`RSU_IMAGE_UPDATE`, `0x5C`). The SDM refuses with `0xc` (not ready), on
   the factory image and on generation 1 alike; Altera documents that command for the RSU layout
   only, and both images are standard layouts **[V, owner's board, 2026-12-04]**. So the user sees
   the steady LED and unplugs the board once ([ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md)
   §1 item 2; [`user/de25-first-boot.md`](user/de25-first-boot.md)).
2. **The card cannot update the flash again.** Generation 1 sets `QSPI_OWNERSHIP HPS`, so after boot
   the SDM refuses `QSPI_OPEN` with `0x81`, and `sdmflash` can neither read nor write. `qspiread`
   can read, by design not write. A later generation would go on by JTAG, or by a write route
   nobody has built (D2.16) **[V, owner's board, 2026-12-04 and 2026-12-08]**.
3. **Generation 2 is on hold.** ADR 0037 would give the flash back to the SDM and lay it out for RSU,
   which fixes both items above. G1 passed (the hash survives SDM ownership) and G2 built the
   layout, but G3 failed: Altera's SPL read a 0 kHz QSPI reference clock and looped, never trying
   the card. Whether the cause is SDM ownership or the RSU layout is not separated. The owner
   prefers shipping vendor firmware over our own build, so the board stays on generation 1
   (2026-12-05).
4. **The first write has a power-cut window.** Between the erase and the end of the write, a cut
   needs a JTAG reflash. The window is not yet measured (ADR 0035 gate B4).
5. **No pairing check in the kernel module** (D2.11): §4.3. A wrong core written to the loader by hand
   can hang the service layer until a reboot (seen 2026-12-01 and 12-02; not tried again since, so not
   with TF-A patches `0003` and `0004`).
6. **Unexplained:** the `hdskack` timeouts after a warm reset (§4.8).

## 8. For core and Main developers

- Build every core with the generation's exact Quartus build against its base design
  ([`de25-quartus.md`](de25-quartus.md) §6). A core from any other build will be refused.
- A core with video carries the shell and the scan-out block at LW `0x1_2000`
  ([`de25-fabric-interface.md`](de25-fabric-interface.md) §6).
- Answer BL31's bridge handshakes from logic that runs from user mode, or every load costs a
  second of timeouts ([`de25-fabric-interface.md`](de25-fabric-interface.md) §3).
- In Main: one writer, no fabric access during a load, the shell checked and released after it
  (§4.6). [`de25-bench-methods.md`](de25-bench-methods.md) §1 has the bench rules.
