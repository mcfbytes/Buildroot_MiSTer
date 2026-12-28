# DE25-Nano boot chain — QSPI, SD, and what can brick or strand a board

**What this covers.** The evidence for each link of the DE25-Nano's boot, and the register of
everything that could leave a board unable to start. **New to this board?** Read
[`de25-boot-guide.md`](de25-boot-guide.md) first: it explains the same chain in plain language, step by
step, with the options at each step.

**Status as of 2026-12-28.** The chain runs on two boards, the owner's and #318's. The first-boot flash
write has run once over a factory flash (the owner's board, 2026-12-04). It ends with a power cycle,
because the SDM refuses the reload (§0, ADR 0037 §1). Bench evidence below is from #318's tester
unless noted. How cores load, as a guide: [`de25-core-loading.md`](de25-core-loading.md). The boot
loader in detail: [`de25-uboot.md`](de25-uboot.md). The card: [`de25-sdcard.md`](de25-sdcard.md). How
the plan evolved: [`de25-history.md`](de25-history.md).

Tags: **[V]** verified against a named source or a bench result, **[U]** unverified (what is missing
is named), **[P]** plan, **[S]** a source says so, **[I]** inference. Decisions: [ADR
0027](decisions/0027-de25-nano-multi-board-readiness.md), [ADR
0034](decisions/0034-de25-fpga-service-path.md), [ADR
0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md), [ADR
0036](decisions/0036-de25-scope-and-base-generations.md), [ADR
0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md) (on hold), [ADR
0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) (proposed). The DE10 baseline this
is contrasted against: [`boot-chain.md`](boot-chain.md). The chain as a table:
[`de25-nano-overview.md`](de25-nano-overview.md) §3.

The goal (ADR 0036): a user writes an SD card, powers on and reaches the MiSTer menu, with no PC
step. JTAG is the recovery ([`user/de25-recovery.md`](user/de25-recovery.md)), not the install.

## 0. The chain as it stands (2026-12-28)

| Link | State |
|---|---|
| Kernel | 7.4 (since 2026-12-21; on the test card `de25-test-20261226` **[V, owner's board]**). The cards to 2026-12-18 carry 7.4-rc7 or older |
| TF-A | v2.16.0 with four patches ([`de25-uboot.md`](de25-uboot.md) §8): 0002 (FPGA service path, ADR 0034), 0003 (SDM mailbox: sensor requests and core loads, 2026-12-23), 0004 (keeps the SDM supplied during a core load, 2026-12-24) and 0005 (rated CPU and cache clocks, 2026-12-24). 0003 to 0005 were bench-tested on the owner's board **[V]** and are on `de25-test-20261226`. The tester confirmed on 2026-12-01 that the BL31 in their loads carried 0002 **[V]** |
| U-Boot | 2026.10 since 2026-12-04 (Buildroot 2026.11), with five patches. Our `u-boot.itb` is on the card's hidden FAT p1 (type `0x1c`). The root is `linux/linux.img` on the exFAT p2 |
| SPL | Before the first-boot write: Terasic's factory SPL (`2025.01-gd0f8813fd6bf`), which loads our `u-boot.itb` by name: 10 of 10 cold boots **[V]**. After it: the SPL inside Altera's 26.3 image, which loads our `u-boot.itb` on every boot **[V, owner's board, 2026-12-04]**; the tester's own 25.1.1 GHRD SPL did too **[V]**. Our own SPL is not built into any flash image; ADR 0039 proposes it |
| QSPI | Written once, by U-Boot on the card's first boot (§6). Ran on the owner's board over the factory flash, 2026-12-04 **[V]**. Generation 1 then hands the flash to the HPS, so the SDM refuses `QSPI_OPEN` (`0x81`) and the card cannot write it again (ADR 0037 §1) |
| Base generation 1 (candidate) | Quartus Prime Pro 26.3.0 Build 114. Altera baseline `terasic-de25-nano-devkit/baseline-a55`, tag `QPDS26.3_REL_BASELINE_PR`, commit `8d88fc5`. HPS IO hash `DF9589F2122209AF6D453BEE8BA0DD18F3192FA556B0B6E245CD3CB1A8FE4B1F` at offset `0x6A374` in a core `.rbf` (at `0x200348` in the flash) |
| Every boot | U-Boot's preboot runs `de25-boot/core.scr`, which loads the Menu core (§2 step 5) **[V, owner's board]** |
| Main | A prebuilt Main (`package/de25-main`, static aarch64) ships as `/media/fat/MiSTer`. It adopts the Menu core U-Boot loaded **[V, owner's board]** |
| Menu core | `package/de25-menu-core`, a release of the Menu_MiSTer fork; the pin is in `de25-menu-core.mk`. Since `de25-menu-20261226` it clears both SDRAM chips at its start, because the SDRAM keeps its contents over a core load. `menu.rbf` and `menu.json` are on the card, built against generation 1 |
| Runtime loader | `package/de25-fpga-load` passed on #318's bench 2026-12-01 (cold, after a warm reboot, missing file) **[V]**; Main loads cores through it on both boards **[V]**. Main checks the pairing before a load, by the framework's documentation and the project's statement on #318; a refusal by Main has not been shown on a board. The loader itself does not check (task D2.11). It refuses a load while another process maps a fabric window (`8e9db5b`) **[V, owner's board]** |
| HDL in this repo | None. The scan-out block's register map and rules are in [`de25-fabric-interface.md`](de25-fabric-interface.md) §6 |

Hash tests ([`de25-quartus.md`](de25-quartus.md) §5): test 1 passed 2026-11-28. Test 2 passed
partly (a framework core keeps the hash, 2026-11-30). Separately built cores (Menu, NES, PSX,
MemTest, ZX-Spectrum) load over Altera's stock phase-1 on a board, which is the leg test 2 still
owed **[V]**. All 71 cores of `de25-test-20261226` carry the hash; the card's build checks each one.

**Bench facts that still hold [V].**

| Question | Answer |
|---|---|
| Is the factory image HPS-first? | No, FPGA-first. `quartus_pfg -i` reads `HPS_AFTER_INIT_DONE`; QSPI ownership stays with the SDM |
| Can a core load over the factory flash? | No. A full image is refused, and no separately built core matches its HPS IO hash (`0xf0040000`) |
| Does a core load over an HPS-first flash? | Yes: once from U-Boot; 20 in a row from Linux, plus one after each of 10 warm reboots (30 loads) with the tester's own 25.1.1 pair. Each core came from the same compile as its phase-1 |
| Does a warm reset keep the fabric image? | Yes. A power cycle clears it. With an HPS-first image nothing configures the fabric at power-on, so a boot-time core needs an explicit load |
| Does the Programmer version matter? | Yes. After a flash with the 26.3.0 Programmer, 25.1.1 cores were refused (`0xf0010056`). The same `.jic` flashed with the 25.1.1 Programmer fixed it. The SDM refuses a core built for a different SDM firmware version even with a matching hash. Flash with the generation's Programmer version |
| Must MSEL move to `111` to flash over JTAG? | No: the tester's two `.jic` flashes and the owner's recovery drill (2026-12-04) all ran at the factory `001`. `111` was not tried |
| Device name | `A5EB013BB23BE4SCS` (#318's board); JTAG ID `0x4362C0DD` on both boards |
| Which JTAG device is the FPGA? | Device 1 with the SPL stopped or looping; device 2 when an HPS-first image's SPL is running, because the HPS debug port is then device 1 (ADR 0037 §5). Run `jtagconfig --enum` first **[V, owner's board]** |
| Does the 26.3 Programmer accept Terasic's `golden_top_hps.jic`? | Not on the owner's board (2026-12-04): it refused before writing, because it expected JTAG ID `0xC362C0DD` for the device that file names. A readback of the same flash, made with 26.3, programmed fine. The 25.1.1 Programmer was not tried there **[V, owner's board]** |
| Does a load work through Linux when the SDM refuses it? | No error came back: the stratix10 service layer hung permanently (#318, 2026-12-01). TF-A patches 0003 and 0004 retry a refusal and end a stopped load; a mismatched core has not been tried with them. Check the pairing before loading |
| Bridge enable | `S2F/LWS2F bridge enable: Timeout hdskack` appears only on the first load after a warm reset |
| Reboots after a flash | The SDM refuses the reload request (`sdmflash reconfig 0`) with `0xc` on the factory image and on generation 1 **[V, owner's board, 2026-12-04]** (ADR 0037 §1), so the script ends by asking the user to power-cycle. On an RSU-layout image the reset path works: TF-A sends the slot offset at `reset` and the board restarts from it (one run, ADR 0039 §6 R2) **[V, owner's board, 2026-12-17]** |

Test pre-releases (not user releases): `de25-test-20261128`, `-20261202`, `-20261208`, `-20261215`,
`-20261218` and `-20261226`, all built locally. The DE25 release workflow (`de25-build.yml`) ran twice on
2026-12-02. The first run failed in the build. In the second the build, the card check and the
packaging passed and the QEMU leg failed. Nothing was published.

**Sources.** Terasic DE25-Nano User Manual rev. 2025-09-05 (*UM*); Altera Agilex 5 E-series GHRD
Linux boot examples, rel-25.1 (*GHRD*); RocketBoards "Building Bootloader for Agilex 5"
(*RB-boot*); Terasic Resource Package `DE25-Nano_revA_v.1.0.0_ResourcePackage.zip` (*RP-A*) with
its Getting Started Guide (*GSG*); Terasic's DE25-Nano resource page and BSP build record (*T-res*);
Altera's HPS Remote System Update example for Agilex 5 E-series, rel-25.1 (*RSU-ex*); the factory
SPL's DTB carved from `RP-A` (*SPL-dtb*); mainline
U-Boot (`configs/socfpga_agilex5_defconfig`, `common/spl/Kconfig`,
`arch/arm/mach-socfpga/spl_soc64.c`, `env/env.c`); the local kernel tree. Intel documents 813762,
813763, 814346, 786901 and 852610 were not retrievable (HTTP 403); nothing here quotes them.

## 1. The headline answer

**The seam is real [V].** The SDM firmware and the FSBL live in the board's 16 MB QSPI. Everything
after them lives on the SD card and changes per release. The SDM cannot boot this board from the
microSD socket: the socket is wired to the HPS SD/MMC controller, not to SDM_IO, and *UM* Table
3-2 documents no SD/MMC MSEL scheme (§8.1).

**Exactly one thing writes QSPI [V, owner's board, 2026-12-04].** U-Boot on the card's first boot
writes Altera's stock 26.3 DE25-Nano image once, through the SDM, after saving the old contents
(§6, ADR 0035 D4). Routine use never writes QSPI. Nothing else we ship may: not U-Boot's
environment, not Linux, not an updater (§5, §7). The DIP switches stay at the factory default.

**RSU is not used.** RSU (Remote System Update) is Altera's flash layout with a fallback image and
update slots. An RSU image with two slots builds for this 16 MiB flash and boots on the owner's
board (§8.4), but no card writes one. The factory layout is not an RSU layout, and RSU cannot
protect the write that converts it (ADR 0035 D6). The one write is therefore protected by the gates
in §6 and the JTAG recovery, not by RSU.

**Recovery needs a PC [V].** The owner's drill on 2026-12-04 took 31 s. The route is JTAG through
the on-board USB-Blaster III with Quartus Programmer, the correct board revision's package and an
archived copy of the image (vendor URLs rot). The published `golden_top_hps.jic` restores the
factory image (*GSG*); the current flow restores the generation's `.jic` instead
([`user/de25-recovery.md`](user/de25-recovery.md)).

## 2. Boot chain, link by link

1. **Power-on, SDM.** The Secure Device Manager boots first. MSEL[2:0] selects the configuration
   source (§4) **[V UM Table 3-2; the SDM-internal sequence is U, doc 813762 unobtainable]**.
2. **SDM loads from QSPI** (AS Fast, the board default): its firmware plus the *phase-1*
   "HPS-first" bitstream, which holds only the HPS pin/DDR configuration with the **FSBL
   embedded** **[V GHRD, RB-boot]**. The factory image is FPGA-first instead: the SDM configures
   the whole chip, fabric included, then releases the HPS (§0). On the DE25-Nano the FSBL is
   **U-Boot SPL**, not ATF BL2: `RP-A` ships `…/GHRD/software/u-boot/spl/u-boot-spl-dtb.hex`
   (721,613 B), and its DTB carries `model = "SoCFPGA Agilex5 Terasic DE25-Nano"` **[V RP-A,
   SPL-dtb]**. BL31 is folded into `u-boot.itb`.
3. **All DDR/pinmux handoff rides inside the QSPI bitstream [V RB-boot]:** *"For Agilex 5, all the
   handoff information created by the Quartus compilation is part of the configuration bitstream.
   The bsp-editor is not used, and the bootloader build flow does not depend on the Quartus
   outputs."* There is no DE10-style handoff header. DDR is QSPI-owned; our U-Boot build cannot
   change it (§8.6).
4. **FSBL initialises DDR, reads the SD card** and loads `u-boot.itb`, a FIT carrying BL31, U-Boot
   proper and the DTB, from FAT p1 **[V GHRD]**. This is mainline behaviour: `SPL_LOAD_FIT=y`
   makes `SPL_FS_LOAD_PAYLOAD_NAME` default to `"u-boot.itb"`, the FS-boot partition is
   `SYS_MMCSD_FS_BOOT_PARTITION` (default 1), and `board_boot_order()` honours `/chosen`'s
   `u-boot,spl-boot-order` **[V]**. The factory SPL's order is `"/soc/mmc0@10808000",
   "/soc/spi@108d2000/flash@0", "/soc/nand@10b80000", "/memory"` (SD, then QSPI, then NAND), but
   its DTB leaves the QSPI node `status = "disabled"` **[V SPL-dtb]**. From here the chain is
   card-resident.
5. **U-Boot loads the Menu core on every boot.** Preboot runs `de25-boot/core.scr`
   ([`de25-uboot.md`](de25-uboot.md) §15). Runs on the owner's board on every boot **[V]**:
   1. Write `de25-boot/core-trying` on p1 before the first load (the off switch, below).
   2. Load `/media/fat/menu.rbf` (exFAT p2; on the install boot, `mister-payload/menu.rbf` on the
      shipped p2, the FAT `MISTERSETUP`).
      It must be between 64 KiB and 16 MiB.
   3. Check the core's HPS IO hash against the flash's (read at `0x200348` with `sdmflash read`,
      or, when the SDM refuses that on generation 1, with the read-only `qspiread`). On a mismatch
      the load is skipped.
   4. Decompress the picture to the framebuffer at `0xA100_0000`: `de25-boot/boot.raw.gz`, or
      `install.raw.gz` ("DO NOT POWER OFF") on the install boot.
   5. `fpga load`, then `bridge enable`, then 1 s of settle.
   6. Check the shell: magic `0x41355348`, generation `0x10002`, caps bits 0-4 set (`0x1F`, or `0x19F` on a route-A shell), TICKS within 2 % of
      50 MHz. Release it (`FABRIC_CTRL` at `0x2001_0014`).
   7. Set DDR `RUN` to 1 and start the Menu core's scan-out block at `0x2001_2000` on the
      picture (1920×1080).
   8. Pass `de25.boot_core=loaded` on the kernel command line.

   A refused or failed load still boots Linux, with a dark screen. Off switch: a load that never
   reaches Linux leaves `de25-boot/core-trying`, and later boots skip the load until it is
   deleted; Linux's stage-1 hook (`boot-core`) writes `core-ok`. Deleting `/media/fat/menu.rbf`
   turns the boot load off. ItsAlive is not used for these pictures.
6. **Linux** boots: U-Boot's `bootcmd` loads `linux/Image` and `linux/socfpga_agilex5_de25nano.dtb`
   from the exFAT p2 (as on the DE10) and boots them with `CONFIG_BOOTARGS ${de25_boot} ${v}`; if
   either is missing (the install boot, the ext4 card, recovery) it runs distro boot, where
   `extlinux.conf` on p1 names p1's `Image` and DTB. Both branches ran on the owner's board
   (2026-12-17, `921fb16`) **[V]**. The root is `linux/linux.img` on the exFAT p2, loop-mounted by
   stage 1. Main adopts the Menu core: it takes over `RUN` and the scan-out and moves `BASE` to fb0
   at `0xA000_1000`. It uses `/dev/fb0` and the `/dev/mister` UIO nodes (`ddr-aperture` for its
   three 8 MiB slots), never `/dev/mem`. Before reboot or shutdown the fabric DDR master is stopped
   (the installer runs `boot-core quiesce`; `/etc/init.d/S13fabric-quiesce` at shutdown).
7. **Linux reconfigures the fabric at runtime** through the SDM mailbox: `stratix10-soc` FPGA
   manager, `COMMAND_RECONFIG`, full or partial
   (`include/linux/firmware/intel/stratix10-svc-client.h`, `drivers/fpga/stratix10-soc.c`)
   **[V driver exists]**. The path end to end, the DT and the HPS-fabric memory contract:
   [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md). The runtime loader is `package/de25-fpga-load`
   (§0).

**No 0xA2 analogue [V].** The FSBL finds `u-boot.itb` by name on a FAT filesystem. The DE10's
raw-partition lore in [`boot-chain.md`](boot-chain.md) §2 does not transfer.

## 3. What lives where

| Artifact | Location | Owner / cadence |
|---|---|---|
| SDM firmware | QSPI | Altera 26.3 image, written once on the first boot (§6) |
| Phase-1 HPS bitstream, including all DDR/pinmux handoff | QSPI | same image; not overridable from our build **[V RB-boot]** |
| FSBL = Altera's U-Boot SPL | QSPI, embedded in the phase-1 image | same image |
| `u-boot.itb` (BL31 + U-Boot + DTB) | SD, FAT p1 (type `0x1c`, 63 MiB) | ours, per release |
| U-Boot environment | FAT (`mmc0:1`) is the only location compiled in; mainline's UBI fallback in QSPI is turned off in our build (§7 row 5). No `uboot.env` is shipped, so the compiled-in environment applies ([`de25-uboot.md`](de25-uboot.md) §10) | ours **[V defconfig, RB-boot log, `uboot.fragment`]** |
| `de25-qspi/` (`flash.scr`, request, saved flash) and `de25-boot/` (`core.scr`, pictures) | SD, p1 | ours |
| Kernel `Image`, DTB | `linux/` on exFAT p2 (what U-Boot boots on an installed card, copied there by the installer); also on p1, with `extlinux/extlinux.conf`, for the install boot and the fallback | ours, per release |
| Installer payload (`mister-payload/`) | SD, the shipped FAT p2 `MISTERSETUP`; removed by the install | ours, per release |
| Menu core `menu.rbf`, `menu.json` | `/media/fat` on exFAT p2; on the install boot, `mister-payload/` on the shipped p2 | ours, per release |
| Rootfs | `linux/linux.img` on exFAT p2 | ours, per release |
| Main and the cores | `/media/fat/MiSTer`, and `_Console/`, `_Computer/`, `_Utility/` | prebuilt (`package/de25-main`, `package/de25-cores`), per release |

Board facts (*UM* p.9, §3.2, §3.8.4): 128 Mbit (16 MB) QSPI, ASx4, named `SEC_Device(MT25QU128)` in
Terasic's `flash.cdf` **[V RP-A]**; USB-Blaster III on board (USB-C); 1 GB LPDDR4 on the HPS (the
factory SPL DTB's memory node is a vendor constant, `reg = <0x0 0x80000000 0x0 0x40000000>`; the
size is confirmed at runtime by U-Boot's `DDR:` lines, [`de25-dts-rationale.md`](de25-dts-rationale.md));
the microSD socket is wired to the HPS. *UM* §3.8.4's "alternative boot option" means the FSBL
reading `u-boot.itb` (step 4), not a second SDM path (§8.1).

The device name the board carries: *UM* p.8 and the demo `flash.cdf` print `A5EB013BB23BE4SR1`;
the Terasic BSP record and #318's board read `A5EB013BB23BE4SCS`, which Altera's baseline also
targets. The owner's board has the same JTAG ID as #318's. It matters when choosing which
`.jic` to program (§7 row 14).

## 4. MSEL and the QSPI plan

*UM* Table 3-2 documents two schemes. SW5 has four pins; only MSEL0–2 are wired **[V]**:

| MSEL[2:0] | Scheme | Meaning |
|---|---|---|
| `001` | AS Fast | FPGA configured from QSPI (factory default) |
| `111` | JTAG | configure via the on-board USB-Blaster III |

There is no SD/MMC scheme on this board. Whether Agilex 5 silicon has one is **[U]** (813773's
body is 403-blocked) and does not change the answer.

**What ships [V, ADR 0035].** The card brings the QSPI content: Altera's stock 26.3 image (HPS-first
phase-1, SDM firmware, SPL), with our `u-boot.itb` on the card. It is written by the card's first
boot, once. What that costs us: DDR, pinmux and the SPL are Altera's, and any change to them is a
new base generation (ADR 0036), not a card release.

**Pinned to Altera [V].** We do not control DDR timings, pin assignments or the SPL's FIT policy.
The one interface we control is a FIT named `u-boot.itb` on the FAT boot partition. The factory
SD BSP's build record, for reference: Quartus Pro 25.1.1, ATF 2.12.0, U-Boot 2025.01, kernel
6.12.11-lts, device `A5EB013BB23BE4SCS` **[V]**.

## 5. Contracts and release rules

**The SPL to `u-boot.itb` interface has four terms.** Changing any of them is a release-blocking
finding **[V, defconfig and Kconfig]**:

1. The FS-boot partition: `CONFIG_SYS_MMCSD_FS_BOOT_PARTITION` (default 1) on the SPL boot device
   (`BOOT_DEVICE_MMC1`). It is not `ENV_FAT_DEVICE_AND_PART`, which places U-Boot proper's
   environment file.
2. The filename `u-boot.itb` (`SPL_FS_LOAD_PAYLOAD_NAME`).
3. FIT format and config-node selection.
4. Signature policy (`SPL_FIT_SIGNATURE`). Terasic's published SPL DTB has no `/signature` node and
   no keys, and the `u-boot.itb` on Terasic's factory SD image is unsigned, crc32-only, in our
   layout ([`de25-uboot.md`](de25-uboot.md) §12) **[V]**.

The environment file's location (`ENV_FAT_DEVICE_AND_PART="0:1"`) is a separate fifth term, owned
by §7 row 5.

**Release rules.**

- **Record what each release is tested against:** board revision (rev A / rev B), Resource Package
  version, Linux Console BSP version (v1.1), the silicon name read over JTAG (§3), the base
  generation, and the Quartus Programmer version used for flashing.
- **DDR is not ours.** Our U-Boot must not re-init or re-tune DDR; the handoff is inside the QSPI
  bitstream **[V RB-boot]**.
- **Only the first-boot write touches QSPI, by any mechanism.** Enforced by code, in part:
  `external.mk`'s `MISTER_UBOOT_DE25_QSPI_AUDIT` hook fails the U-Boot build if a fragment asks for
  a QSPI-write symbol ([`de25-uboot.md`](de25-uboot.md) §7's list), if the resolved `.config`
  carries one, if `CONFIG_ENV_IS_IN_FAT` is not `y`, or if `strings u-boot.itb` contains an
  erase/write/probe verb (`sf probe`, `ubi part`, `mtdparts` and eight more). One pinned exception
  is allowed: the `linux_qspi_enable=` line, inert because `sf` is compiled out and the preboot line
  deletes the variable. The QSPI driver itself has been in the build since 2026-12-04, for the
  read-only `qspiread` ([`de25-uboot.md`](de25-uboot.md) §4.3). If `sdmflash` is compiled in,
  `CONFIG_PREBOOT` must be the one pinned line ([`de25-uboot.md`](de25-uboot.md) §14).
  `scripts/ci-tests.sh` fails if the rootfs ships an `fw_env.config` naming an MTD device (§7 row
  11).
- **Board identity.** `install.sh` and the DE10 updater refuse any device tree without
  `altr,socfpga-cyclone5` (`scripts/test-board-identity.sh`;
  [`downloader-contract.md`](downloader-contract.md) §13). The reverse direction needs a DE25
  updater keyed on `intel,socfpga-agilex5`, which does not exist (2026-12-28). Until it does, "only
  the first-boot write touches QSPI" is policy on the Linux side, partly enforced.
- **No raw `dd` updater.** The DE10 habit (whole-disk `dd` plus env wipe,
  [`downloader-contract.md`](downloader-contract.md) §8) must not be ported: it cannot reach QSPI
  (§7 row 3) but is release-fatal for the card.

## 6. QSPI update and the unbrick path

**The write.** Full detail: [`de25-uboot.md`](de25-uboot.md) §14.

- On the card's first boot, preboot runs `de25-qspi/flash.scr`. It acts only if
  `de25-qspi/write-on-boot.rpd` is on p1. It deletes that request before touching the flash.
- The image is Altera's stock 26.3 DE25-Nano `ghrd.hps.jic`, converted to an `.rpd` by
  `package/de25-qspi-image` (HPS IO hash `DF9589F2…`). The write replaces the SDM firmware too.
- The U-Boot command is `sdmflash` (U-Boot patch 0003): the SDM's own flash mailbox commands,
  asynchronous, through BL31 v2.16.
- Order: read the flash twice and compare (if it already holds the image, nothing is written);
  save it to p1 as `de25-qspi/saved-<crc32>.rpd` and check the copy; a test write that changes no
  bit; erase all 16 MiB; write; read back and compare. On a failure after the erase it erases and
  writes once more.
- The write is on by default. Deleting `de25-qspi/write-on-boot.rpd` before the first boot skips
  it.
- If the SDM refuses to open the flash because the image in it gives the flash to the HPS, as
  generation 1 does, the script reads it with `qspiread` instead. Equal to the image: boot on.
  Different: say it cannot be updated from here and boot on. Nothing is written either way **[V for
  the equal case, both boards; the other case is U]**.
- HPS LED: blinking = working, steady after blinking = done, power-cycle now (on an already updated
  board it is on without blinking during the check, then off), slow blink = stopped before erase,
  fast blink = failed after erase (JTAG restore).
- There is no Linux-side QSPI handover (gate B3 is not needed). After the verify the script asks
  the SDM to reload the chip (`sdmflash reconfig 0`); if the SDM does not act, the user is asked
  to power-cycle. On the owner's board the SDM refuses that reload (`0xc`), so the power cycle is
  the normal end (gate B8, 2026-12-04).
- The guards are a full backup read twice, a test write, verify before any reset, and a rehearsed
  JTAG recovery (ADR 0035 D4 as amended). The whole update takes about 3 minutes on a factory flash
  **[V, owner's board]**. The window is from the erase to the end of the verify, about half a minute by
  calculation ([`de25-uboot.md`](de25-uboot.md) §14). The power-cut campaign is owed.

**Recovery is at a bench [V].** The USB-Blaster III is on board (*UM* §3.2). Terasic's *GSG* restore
is `flash_program.bat`, which is `quartus_pgm -m jtag -c 1 -o "pvi;..\golden_top_hps.jic"`. Our
recovery flashes the generation's `.jic` with the generation's Programmer version
([`user/de25-recovery.md`](user/de25-recovery.md)). MSEL `001` worked on both boards. On the owner's
board, JTAG with the 26.3.0 Programmer restored the factory contents from a readback of that board's
own flash (2026-12-04, 31 s) and later generation 1 (ADR 0037 G3) **[V]**. Terasic's published
`golden_top_hps.jic` with the 25.1.1 Programmer has not been tried there (§0).

**Ordering rule for any bench write (fail-closed).** (1) Verify-only against the intended `.jic`;
(2) read back and archive the flash; (3) only then write. Never run Terasic's `flash_erase.bat` as
the first act: it destroys the only copy of the board's current contents. The first-boot script's
own save to p1 is the same rule.

**No pull-the-card recovery.** The boot-firmware layer is recoverable only at a bench with a PC
([`de25-nano-plan.md`](de25-nano-plan.md) §6, DP-3).

## 7. What would brick or strand the board

**Brick-class** needs JTAG and a PC. **Strand-class** is fixed by re-imaging the SD card.

| # | Action | Consequence | Guard |
|---|---|---|---|
| 1 | Raw or partial QSPI overwrite, interrupted | **Brick-class.** No SDM configuration, so no boot from AS; recovery by JTAG only. This is the risk the first-boot write takes on | §5 and §6: one write, behind the ADR 0035 D4 guards and a rehearsed JTAG recovery. RSU is not available |
| 2 | Shipping a `u-boot.itb` the resident SPL cannot parse | **Strand-class.** QSPI is untouched; re-imaging with a previous release boots, but the same release fails identically and, without serial, looks like a bad card | The four-term contract (§5) and a boot test on a board for each published card. Test cards have been run on the owner's board before publishing since 2026-12-08; there is no written test matrix |
| 3 | Porting DE10 `updateboot` (raw `dd`, env wipe at fixed sectors) | **Strand-class.** `/dev/mmcblk*` is the HPS SD controller; QSPI is a separate Cadence controller behind the SDM (`spi@108d2000`). Sector arithmetic on `mmcblk0` cannot reach boot flash. The env-wipe leg can, via row 5 or 11 | Board-identity assertion before any flash step (§5, unimplemented for the DE25), plus rows 5 and 11 |
| 4 | MSEL switched away from `001` by a user following DE10-era lore | No boot until switched back; no damage | [`user/de25-first-boot.md`](user/de25-first-boot.md) tells the user to leave SW5 alone; [`user/de25-recovery.md`](user/de25-recovery.md) covers the recovery case |
| 5 | `saveenv` or any env write with `ENV_IS_IN_UBI` compiled in and no `uboot.env` on FAT | **Brick-class.** `env_save()` writes where the env loaded from; on a FAT miss that is the UBI volume in QSPI | Build with `CONFIG_ENV_IS_IN_UBI` unset, so FAT is the only env driver and a save can only go to FAT; the build audit enforces it (§5). The log must say `Saving Environment to FAT` (§8.5) |
| 6 | Factory SPL built with FIT signature required, and we ship an unsigned `u-boot.itb` | Every release strands at SPL, indistinguishable from a bad card | Tests negative for the factory SPL: its published DTB has no signature node or keys, the factory SD image's `u-boot.itb` is unsigned, and the factory SPL loads our unsigned `u-boot.itb` (10 of 10 cold boots) **[V]**. The 26.3 image's SPL loads it too, on every boot **[V, owner's board]** |
| 7 | Any QSPI write with no archived known-good image | The JTAG path has nothing to restore from if the vendor URL rots | Archive both revisions' Resource Packages and the generation's `.jic` with hashes, locally and durably; the first-boot script saves the old flash to p1 |
| 8 | A QSPI write as an OTA or field step | **Brick-class.** The flash we write has no power-loss-safe layout (an RSU one is only a bench experiment, §8.4) | The only write is the one first-boot write (§6). It is not an update channel yet: the owner wants later flash updates delivered like other updates (ADR 0035 D6a), and until D6a's six items and gate B9 are settled nothing may publish a flash request. Gate B9 answered no: generation 1's flash cannot be written from the card (ADR 0037 §1) |
| 9 | Assuming our `u-boot.itb` can set or repair DDR or pinmux | It cannot: the handoff is inside the QSPI bitstream **[V RB-boot]** | DDR and pinmux are QSPI-owned; any change is a new base generation (§5) |
| 10 | A DTB that exposes QSPI as a writable MTD, then `flash_erase /dev/mtdX` | **Brick-class**, bypassing every `dd` and env guard: one userspace command erases SDM firmware and phase-1 | Our kernel DTS never mentions the QSPI node. The SoC `.dtsi` ships `spi@108d2000` disabled; the board DTS would have to enable it (the SoCDK one does, writable) **[V]**. This guard matters more since generation 1: the HPS owns that flash and can reach it (U-Boot's `qspiread` does) **[V]** |
| 11 | `fw_setenv` or libubootenv with an `fw_env.config` naming an MTD device | **Brick-class and silent.** Linux-side env writes reach QSPI without U-Boot | `fw_env.config`, if shipped, names only the FAT `uboot.env`; `scripts/ci-tests.sh` greps the rootfs for MTD-pointing configs |
| 12 | Booting a U-Boot with `ENV_IS_IN_UBI` against a QSPI whose `root` MTD partition is blank: the env load runs `ubi part root`, and a UBI attach on an empty MTD may auto-format it | QSPI written on an env load miss, with no user action. Mechanism traced in the U-Boot source ([`de25-uboot.md`](de25-uboot.md) §4.2) **[V]** | Same guard as row 5, mandatory: `CONFIG_ENV_IS_IN_UBI=n` |
| 13 | A user runs a Terasic demo's `flash_program.bat` from the Resource Package | **Strand-class with a bench recovery.** Demos ship full-flash fabric-only JICs (for example `…/HDMI_ASx4/demo_batch/golden_top.jic`, 16,777,447 B). Programming one erases the SPL and phase-1, so SD Linux boot is dead until the restore is run. The factory `golden_top_hps.jic` is itself FPGA-first (§0); the distinction is fabric-only versus an image that also carries the SPL | User docs: never run any demo `flash_program.bat`; the recovery page carries the restore recipe and the image hash |
| 14 | Recovery or bench flash with the wrong board revision's or wrong name's `.jic` | Programming succeeds, but the DDR/pinmux handoff is wrong for the board: no boot or subtly wrong DDR, and the previous image is gone. Terasic ships revA and revB separately | Archive both revisions with hashes, keyed to device and board revision; read the device name over JTAG and the revision off the PCB before any write; never substitute "any Agilex 5 JIC" |
| 15 | Shipping a phase-2 `core.rbf` that does not match the phase-1 in QSPI | The SDM refuses it. The pairing is by HPS IO hash, which also moves with the Quartus version ([`de25-quartus.md`](de25-quartus.md) §5), and by SDM firmware version. At U-Boot the load fails (the board still boots, dark); through Linux a refused load hangs the service layer | The boot script checks the hash against the flash before loading (§2 step 5), and Main checks it before a load (documented, but a refusal by Main has not been shown on a board, §0). The loader itself does not (task D2.11). Cores are built against the base generation |
| 16 | `flash_erase.bat` (or `flash_program.bat`, which erases) as the first act of a bench session | The board's current contents are destroyed unsaved | The §6 ordering rule |

### 7b. Field notes from other DE25-Nano ports

Reported on real hardware by a separate non-public port ("the PORT", 2026-09-14) and by the
public DE25 port, which runs Terasic's 6.12.11 vendor kernel ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md)).
Vendor-kernel evidence unless a bench result is named: **[V there, U here]**.

| # | Observation | Bears on |
|---|---|---|
| F1 | Loading a fabric bitstream from U-Boot (`fpga load`) wedged the SDM on the PORT's image; that launcher was retired for loading from Linux. Not reproduced on #318's HPS-first image: one U-Boot `fpga load` succeeded with a matching IO hash. Nor on the owner's board, which loads the Menu core this way on every boot (since 2026-12-04). Expect a failed attempt to need a power cycle | §2 step 5, `de25-fpga-reconfig.md` §3 |
| F2 | An HPS-first flash image that leaves the fabric unconfigured gave a fatal asynchronous bus error on the first fabric access after warm reboots; an image that configures a full design at every reset was stable. Not reproduced on #318's HPS-first image: 10 warm reboots, each with an LW-bridge read, gave no SError | §4; HPS-first is our shape (ADR 0035 D2) |
| F3 | After a JTAG load of a full `.sof`, boot needs `sdhci.debug_quirks=0x60` and must not use `iommu.passthrough=1`, or SD host ADMA corrupts early SD init. QSPI cold boots are unaffected | Our SMMU-off DTS and default-speed SD; bench sessions that use JTAG |
| F4 | The HPS MAC is unfused and random on every boot (`NET_RANDOM_ETHADDR`); the OS must provision a persistent one | Seen on the owner's board too. Fixed 2026-12-04 (`81b662d`): the installer wrote one random MAC to `linux/u-boot.txt`, and U-Boot imported it. Since 2026-12-24 (`7068637`) U-Boot makes the address from the FPGA's chip ID, and `u-boot.txt` only overrides it ([`de25-uboot.md`](de25-uboot.md) §16) **[V, owner's board]** |
| F5 | Unsigned, locally compiled bitstreams are accepted by the SDM (no VAB). Full reconfiguration takes about 3 s of SDM time, about 8 s end to end with settle windows; repeated switching works only with those windows | §7 row 15, `de25-fpga-reconfig.md` §5–§6 |
| F6 | An "HPS-first launcher" image that holds the fabric in reset gives a dark board with no serial; recovery is reflashing the correct image over JTAG. Not tested; #318's HPS-first image booted normally | §6 |

The public port also found that with peripherals translated by the SMMU, the SMMU command queue
stops after a full fabric load, so it translates only the SDM's stream and runs everything else
untranslated and non-coherent. Our image ships with the SMMU disabled and SD DMA treated as
non-coherent, the conservative side of F3. BL31 carries four local patches, 0002 to 0005 (§0;
[`de25-uboot.md`](de25-uboot.md) §8). Its console is
moved to UART1 by a build option, not a patch. None of them writes QSPI.

## 8. Settled questions

### 8.1 Can the SDM boot from SD/MMC on this board? No [V]

Three facts close it, and it is board-gated:

- *UM* Table 3-23 names the microSD signals `HPS_SD_CLK`, `HPS_SD_CMD`, `HPS_SD_DATA[0..3]`: HPS
  peripheral pins, not SDM_IO configuration pins.
- *UM* Table 3-2 lists exactly two MSEL schemes; no strap selects SD/MMC.
- *UM* §3.8.4's "alternative boot option" is the FSBL reading the card (§2 step 4). *RB-boot*'s own
  SD example sets MSEL to JTAG. The factory SPL's boot order starts at the HPS MMC controller,
  which is reachable only after the SDM has configured the device from QSPI.

Residual **[U]**, non-blocking: whether Agilex 5 silicon has an SD/MMC configuration scheme, and
whether the `HPS_SD_*` pins can mux to SDM_IO.

### 8.2 What is in the factory QSPI? [V]

- Terasic publishes the factory image: `golden_top_hps.jic`, 16,777,447 B, sha256
  `e3d20c2d066761fd02897422ba361aa19faafcd0240dd2782965754cc61b38a4`, in
  `RP-A` `Demonstration/SoC_FPGA/GHRD/output_files/`, with `golden_top_hps.sof` (1,474,367 B) and
  `program_qspi_flash/{flash_program,flash_erase}.bat`.
- The revB v1.0.0 package's `golden_top_hps.jic` is a different file of the same size: sha256
  `f0326cb10f2b1c6109dff2b124f7875e3dc719a6682201dc9753a54422c7c9b9`, made with Programmer
  25.1.1 Build 125 **[V, read 2026-12-03]**. Its GHRD project names device `A5EB013BB23BE4SCS`.
- The "System CD" is now the Resource Package (*GSG* restore paths still say `System CD\`).
  Downloads: User Manual and Resource Packages revA and revB v1.0.0, and a Linux Console microSD
  BSP v1.1 (`dl2.terasic.com/resources/de25-nano/`).
- #318 measured the certified factory flash on 2026-11-27: blank (`0xFF`) above `0x3450a1`
  (about 3.3 MiB). It holds four 420 KiB Altera-signed firmware sections (CMF 1–4) at `0x0`,
  `0x80000`, `0x100000` and `0x180000`, and a 1.3 MiB configuration payload at `0x200000`,
  leaving about 12.7 MiB.
- A board's flash can be read back over JTAG with the Programmer (*Examine*), although Terasic does
  not document it. On the owner's board the 16 MiB read that way equalled Terasic's published
  `golden_top_hps.jic`, and `sdmflash read` returned the same bytes (2026-12-04) **[V]**. The
  first-boot script's save (§6) gives one such copy per board.

### 8.3 Will the factory SPL boot a mainline-built `u-boot.itb`? Yes [V]

Bench: factory SPL `2025.01-gd0f8813fd6bf` loads ours by name from a hidden type-`0x1c` FAT p1;
10 of 10 cold boots. Structure, from mainline `configs/socfpga_agilex5_defconfig`:
`SPL_LOAD_FIT=y`, `SPL_LOAD_FIT_ADDRESS=0x82000000`, `SPL_FS_FAT=y`, `SPL_ATF=y`,
`SPL_ATF_NO_PLATFORM_PARAM=y`, `ENV_IS_IN_FAT=y`, `ENV_FAT_DEVICE_AND_PART="0:1"`,
`SPL_FIT_SIGNATURE=y` (no keys in Terasic's DTB, so unsigned FITs load), and
`CMD_MTD=y` / `CMD_UBI=y` (§7 row 11; off in our build, §5). `board_fit_config_name_match()` for socfpga/agilex5 was
never read **[U]**.

### 8.4 Does RSU fit in 16 MB? Yes, but not at reference sizing [V]

Altera's rel-25.1 RSU example for Agilex 5 E-series uses a 2 Gbit (`QSPI02G`) flash, a ~7 MB
factory image and three 16 MB application slots plus BOOT_INFO, SPT0-1 and CPB0-1 overhead
**[V RSU-ex]**. Those are the example's choices, not documented minima; Intel 852610, where
minima would live, is 403-blocked. The measured factory layout (§8.2) is a standard one, not an
RSU one, so RSU cannot protect the write that converts it (ADR 0035 D6). Two questions were open
(ADR 0035 B5), and both are answered on the owner's board:

- `quartus_pfg` builds an RSU image for this flash, with a factory image and two 4 MiB slots
  (ADR 0037 G2).
- With the HPS owning the flash, Altera's SPL boots that image to Linux from slot P1 (ADR 0039 R1,
  2026-12-17). With the SDM owning it, the same SPL fails and loops (ADR 0037 G3); why is not known.

No card writes an RSU image today. ADR 0039 proposes one. The kernel RSU driver
exists; it is off by choice, `# CONFIG_INTEL_STRATIX10_RSU is not set`
([`de25-kernel-config.md`](de25-kernel-config.md) §4.1).

### 8.5 U-Boot environment location and warm reboot

**Environment [V].** Mainline `socfpga_agilex5_defconfig` compiles in two env locations: FAT
(`0:1`) and UBI (`ENV_UBI_PART="root"`, `ENV_UBI_VOLUME="env"`); `ENV_SIZE=0x2000`. *RB-boot*'s log
shows FAT tried first, then UBI, and on a QSPI boot that UBI volume lives in QSPI. The hazard is
`env_save()`: it writes back to wherever the env was read from (`env/env.c`). FAT env present means
a safe save to FAT; FAT absent and a UBI `env` volume reachable means `saveenv` writes QSPI. The
defence does not depend on what the flash holds: our build leaves `CONFIG_ENV_IS_IN_UBI` unset,
so FAT is the only env location. Rows 10 and 11 are the Linux-side paths this does not close.

**Warm reboot [V, #318].** An HPS warm reset keeps the fabric image; a power cycle clears it. No
SDM-mailbox or DDR-flag mechanism like the DE10's mailbox at `0x1FFFF000`
([`boot-chain.md`](boot-chain.md) §6) is documented in any source we opened **[U]**. U-Boot loads
the Menu core on every boot instead (§2 step 5).

### 8.6 How tightly are we pinned to Altera's DDR handoff? Fully [V]

All handoff data is in the QSPI bitstream (§2 step 3). Good: our bootloader build needs no Quartus
handoff artefacts. Binding: DDR, pinmux and the HPS-first handoff are exactly as compiled into
the image we write; any change is a new base generation (§5, §7 row 9). The size of what rev A
and rev B differ in is **[U]**: a diff of the two revisions' GHRD projects is desk-obtainable and
not done. It is a reason to record the board revision in every release's test matrix (§5) and in
the recovery kit (§7 row 14).

## 9. Open items

| Item | Needed to close | Owner |
|---|---|---|
| A first boot that ends without a power cycle; later flash updates from the card | The SDM refuses the reload on a standard layout, and generation 1 hands the flash to the HPS. [ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md) is on hold; [ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) is proposed, gates R3 to R7 open | owner |
| Own SPL | ADR 0035 B6, ADR 0039 R3 | owner |
| `reset` at the U-Boot prompt under TF-A v2.16.0, recorded | `reboot` from Linux is proven by every install; `reset` is not recorded on its own ([`de25-uboot.md`](de25-uboot.md) §14) | bench |
| Power-cut campaign for the first-boot write | ADR 0035 gate B4 and its D4 | bench |
| Pairing check in the loader itself | Task D2.11 | [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) |
| DE25 updater with the board-identity assertion (`intel,socfpga-agilex5`) | Write the updater (§5) | open |
| Written boot test matrix per release | Create before the first user release (§7 row 2) | open |
| MSEL `111` for JTAG flashing | Not needed so far; never tried | [`user/de25-recovery.md`](user/de25-recovery.md) |
| Terasic's factory `.jic` with the 25.1.1 Programmer on the owner's board | §0's row on the 26.3 Programmer | bench |
| Durable archive of both Resource Packages with hashes | §7 row 7 | open |
| Rev A vs rev B GHRD diff | Desk task (§8.6) | open |
