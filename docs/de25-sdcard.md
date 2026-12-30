# DE25-Nano SD card — layout, build, write, first boot

**What this covers.** The card image: its layout, how it is built, checked and written, what the
first-boot installer does, and what to watch for on serial.

**Status as of 2026-12-28.** The card installs itself and boots to the menu on two boards, the owner's
and #318's. The current layout dates from 2026-12-17 (`921fb16`): p1 is 63 MiB of boot files, the
installer payload ships on p2, and U-Boot boots the kernel from `linux/` on the exFAT, as on the DE10.
It ran on the owner's board that day, and again as the published cards `de25-test-20261218` and
`de25-test-20261226` [V]. The second has the xz-compressed payload with 71 cores. On a
board that still has Terasic's factory flash, the first boot also writes the flash (§2), and that step
ends with a power cycle, because the SDM refuses the reload. The goal
([ADR 0036](decisions/0036-de25-scope-and-base-generations.md)): write the card, power on, reach the
MiSTer menu, with no PC step. JTAG is the recovery ([`user/de25-recovery.md`](user/de25-recovery.md)),
not the install.

Files this document describes:

| File | What it is |
|---|---|
| `board/mister/de25nano/genimage-sdcard.cfg` | the layout, as genimage input |
| `board/mister/de25nano/post-image.sh` | `BR2_ROOTFS_POST_IMAGE_SCRIPT`: generates `extlinux.conf`, stages the payload and builds the shipped p2 around it, runs genimage, runs the checker |
| `board/mister/de25nano/de25-qspi-flash.cmd`, `de25-boot-core.cmd` | the U-Boot scripts on p1 (§2) |
| `board/mister/de25nano/initramfs-overlay/usr/libexec/mister-installer/install` | the DE25 first-boot installer (§3) |
| `scripts/check-sdcard-de25.sh` | fail-closed static verification of the produced image |

Cross-refs: [`de25-boot-guide.md`](de25-boot-guide.md) (the whole boot, step by step),
[`de25-boot-chain.md`](de25-boot-chain.md) §2/§3/§7/§8.3,
[`de25-uboot.md`](de25-uboot.md) §14 (QSPI update) and §15 (boot core),
[`de25-implementation-path.md`](de25-implementation-path.md) §8 (Q2, Q5),
[ADR 0029](decisions/0029-de25-implementation-path.md) D3/D4/D11,
[`de25-history.md`](de25-history.md).

---

## 1. Layout

The DE10's two-stage card ([ADR 0029](decisions/0029-de25-implementation-path.md) D11): the
user-visible partition is exFAT, Linux is `linux/linux.img` on it, loop-mounted by the stage-1
initramfs, and `/media/fat` is that partition. ROMs and settings are copied from a PC exactly as
on a DE10. The one difference is forced by the boot firmware: the factory SPL reads `u-boot.itb`
from FAT on **partition 1**, so the boot partition comes first and the data partition is p2. The
DE10 has data on p1 and its raw `0xA2` boot partition on p2. As on the DE10, an installed card
boots the kernel and DTB from `linux/` on the exFAT; p1 keeps only what the SPL and the first boot
need.

`output-de25/images/sdcard-de25.img`, MBR, as shipped:

| # | Device | Type | Size | Filesystem | Contents |
|---|---|---|---|---|---|
| — | — | MBR at LBA 0 | 1 MiB gap | — | the gap also holds entry 3 |
| 3 | `/dev/mmcblk0p3` | `0xda` | 512 KiB at LBA 1024 | — | the installer flag ([`installer-init.md#the-flag`](installer-init.md#the-flag)); deleted by the first boot |
| 1 | `/dev/mmcblk0p1` | **`0x1c` (hidden FAT32 LBA)**, bootable | 63 MiB, at 1 MiB | FAT32, label **`DE25BOOT`** | `u-boot.itb`, `Image`, `socfpga_agilex5_de25nano.dtb`, `extlinux/extlinux.conf`, `de25-qspi/`, `de25-boot/` (§2) |
| 2 | `/dev/mmcblk0p2` | `0x0c` (FAT32 LBA) | from 64 MiB, sized to the payload (content + 30% + 32 MiB, 330 MiB on 2026-12-30) | FAT32, label **`MISTERSETUP`** | `README.txt` and the installer payload `mister-payload/` (§3): `install.tar.xz`, one archive of every file the install puts on the card, and `menu.rbf`, U-Boot's copy |

The image is about 413 MB (2026-12-30), and grows with the cores on it. RAM no longer limits the
payload (§3); a small card does: `post-image.sh` refuses a payload that would not install on a
"4 GB" card. Everything is in one `.tar.xz` on p2 to keep the download small ("The install archive", §3).
p2 starts at 64 MiB
because that is a multiple of every SD erase-unit size, so the exFAT it becomes is AU-aligned
from its first sector. Users may drop pre-seed files on `MISTERSETUP` before the first boot (§3).

After the installer has run (§3):

| # | Device | Type | Size | Filesystem | Contents |
|---|---|---|---|---|---|
| 1 | `/dev/mmcblk0p1` | `0x1c`, bootable | 63 MiB | unchanged | unchanged (plus `de25-qspi/saved-<crc32>.rpd` if the flash was written, §2) |
| 2 | `/dev/mmcblk0p2` | `0x07` | from 64 MiB to the end of the card | exFAT, label **`MiSTer_Data`** | `linux/linux.img` (= `rootfs.ext4`), `linux/Image` and `linux/socfpga_agilex5_de25nano.dtb` (copied from p1; what U-Boot boots), `linux/u-boot.txt` (only if the FPGA's chip ID gave no MAC address, §3), `MiSTer`, `menu.rbf`, `menu.json`, `_Console/`, `_Computer/` and `_Utility/` with the cores (`.rbf` + `.json` each), `menu.png`, `config/MENU.CFG`, `wallpapers/de25-*.png`, plus the user's pre-seed files; `/media/fat` |

### The ext4 card

Every build also writes `output-de25/images/sdcard-de25-ext4.img`, and the release workflow packages
both cards. The test pre-releases so far carry only the exFAT card. The ext4 card is for people who
want a plain Linux root they can edit and grow, and who do not need to copy files from a PC: Windows
cannot read ext4.

| # | Device | Type | Size | Filesystem | Contents |
|---|---|---|---|---|---|
| 1 | `/dev/mmcblk0p1` | `0x1c`, bootable | 512 MiB | FAT32, label **`DE25BOOT`** | `u-boot.itb`, `Image`, the DTB, `extlinux/extlinux.conf`, `de25-qspi/`; no payload |
| 2 | `/dev/mmcblk0p2` | `0x83` (Linux) | 512 MiB as shipped, then the rest of the card | ext4, label **`rootfs`** | `rootfs.ext4` itself, mounted `rw` |

There is no installer and no flag entry. The kernel arguments name `root=/dev/mmcblk0p2 rw` and
no `loop=`, so stage 1 mounts p2 directly (`board/mister/common/initramfs-overlay/init`, the
"no loop=" branch). `/media/fat` is an ordinary directory on that root. U-Boot finds no
`linux/Image` on that p2, so it always boots through `extlinux.conf` on p1 (§1).

**It grows itself on first boot.** `/etc/init.d/S00growroot` (DE25 rootfs overlay) runs before
anything else. It acts only when the root is a non-`loop=` ext4 partition that is the last one
on the disk and ends more than 1 MiB short of it. It then:

1. rewrites MBR entry 2 to end at the card's end (`sfdisk -N 2`, one sector), and tells the
   running kernel with `resizepart`;
2. grows the mounted ext4 online with `resize2fs`.

A power cut cannot leave the card unbootable. A cut before the sector write changes nothing. A
cut between the two steps leaves a bigger partition with the old filesystem, and the next boot
runs step 2 again, because it compares the filesystem with the partition, not with a stamp.
`resize2fs` online is journalled. On the exFAT card the script exits at once (`loop=`).

`scripts/test-sdcard-ext4-de25.sh` boots the card in QEMU on a 2 GiB disk. It checks that the
first boot grows entry 2 and the filesystem to the end and that p2 is clean after the power cut,
and that the second boot changes nothing.

### No `0xA2` partition

The `0xA2` type byte is the *Cyclone V BootROM's* raw-partition contract
([`boot-chain.md`](boot-chain.md) §2.1) and has no meaning on Agilex 5. Here the SDM boots the
FSBL out of QSPI and the FSBL reads a **filesystem** ("No 0xA2 analogue [V]",
[`de25-boot-chain.md`](de25-boot-chain.md) §2). `check-sdcard-de25.sh` fails the image if a
`0xA2` partition appears, because it is a reliable symptom of DE10 layout lore being transplanted.
[ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) (proposed) would bring one back,
with our own SPL in the flash and a raw `0xA2` boot partition like the DE10's.

### The only QSPI write

The one QSPI write on this board is the first-boot update (§2), done by U-Boot with the `sdmflash`
command. Nothing else on the card touches QSPI: not `extlinux.conf`, not an `fw_env.config`. A QSPI
write is brick-class with JTAG-and-a-PC recovery and no fallback image in the flash (boot-chain §6,
§7 rows 1/5/10/11/12). The checker greps `extlinux.conf` for `sf probe`, `ubi` and `mtd`. That grep
is thin. The wider rule is enforced by the p1 allow-list (below) and by
[`de25-uboot.md`](de25-uboot.md) §7 (QSPI-write audit).

### Why p1 is typed hidden, and why that is safe

On the DE10 a PC never sees the boot partition, because Windows does not mount type `0xA2`. p1
was given type **`0x1c`**, the hidden form of FAT32 LBA, in the expectation that Windows would
likewise give it no drive letter. It does not: Windows 11 (build 26300) gave the `0x1c` p1 a
drive letter on a removable SD card (observed 2026-12-17), and macOS and Linux desktops mount by
probing the filesystem anyway. So a user may see `DE25BOOT` beside `MiSTer_Data`. That is
harmless: p1 holds only the 63 MiB of boot files (§2), and the installer payload is no longer
there. The type byte stays because changing it buys nothing and every written card has it.

An exFAT left dirty by a power cut, which is normal on a MiSTer, shows in Windows as "Full Repair
Needed" and may get no drive letter. `chkdsk` finds no errors; Disk Management's "Change Drive
Letter" or `chkdsk /f` clears it.

The boot chain does not care about the type byte:

- U-Boot's MBR parser accepts any non-zero, non-extended type
  (`disk/part_dos.c` `part_get_info_extended()`: `pt->sys_ind != 0 && !is_extended(...)`, in
  v2026.07 and unchanged for many years, so the factory 2025.01 SPL has the same test). The SPL
  then probes FAT on partition 1 by content.
- The kernel's msdos partition parser creates `mmcblk0p1` for any non-extended type.
- distro boot scans only partitions with the **bootable** flag, which only p1 has. So U-Boot
  never searches the user-writable p2 for an `extlinux.conf` or a `boot.scr`. The checker
  asserts the flag.

The factory SPL loads `u-boot.itb` from the `0x1c` p1 [V, #318, 2026-11-26].

### Why p1 is what it is

The factory U-Boot SPL is resident in QSPI. Until the first-boot update (§2) nothing we ship
rewrites it. It loads a file called exactly `u-boot.itb` from a FAT filesystem on
**partition-table entry 1**, and places it at `CONFIG_SPL_LOAD_FIT_ADDRESS=0x82000000`
(`CONFIG_SPL_FS_FAT=y`, `SYS_MMCSD_FS_BOOT_PARTITION` default 1;
[`de25-boot-chain.md`](de25-boot-chain.md) §2 step 4, §8.3). Those three facts (FAT, entry 1,
that filename) are the **entire interface** between this card and the board's boot firmware.
Everything else on p1 is read later, by U-Boot proper, and is ours to arrange. After the
update the resident SPL is Altera's 26.3 one, and it keeps the same contract: it loads our
`u-boot.itb` from the same p1 on every boot [V, owner's board] (§9).

**Kernel and DTB: exFAT first, p1 as the fallback.** 2026-12-17: an installed card boots the
kernel and DTB from `linux/Image` and `linux/socfpga_agilex5_de25nano.dtb` on the exFAT p2, as
on the DE10 (it was p1 only until then). U-Boot's `CONFIG_BOOTCOMMAND`
(`board/mister/de25nano/uboot.fragment`, `CONFIG_FS_EXFAT=y`) loads both from `mmc 0:2` and
`booti`s them with `CONFIG_BOOTARGS` plus `${de25_boot}` plus `${v}` (`v` may be set in
`/media/fat/linux/u-boot.txt`, as on the DE10). If either load fails it runs `distro_bootcmd`,
which boots `extlinux.conf` on p1 with p1's `Image` and DTB. That fallback is what the install
boot and the ext4 card use, and it is the recovery path when the exFAT kernel is missing or the
exFAT cannot be read: stage 1 can then repair the volume (ADR 0026) or print a rescue banner.
Updating the kernel on an installed card means replacing `/media/fat/linux/Image` and the DTB;
keep them in step with the modules in `linux.img`. Both paths ran on the owner's board on 2026-12-17
[V].

63 MiB puts p2 at 64 MiB. The boot files take ~27 MiB; the rest is room for one 16 MiB saved
flash dump (§2). FAT32 needs at least 32 MiB.
**Room is not permission:** p1 is an *allow-list* in the checker, so a file that is not on it
fails the image. A `uboot.env` in particular is deliberately **not** shipped
([`de25-uboot.md`](de25-uboot.md) §10): a seeded environment file silently overrides the
compiled-in one on every already-written card, so the next release's `bootcmd`/`bootargs` change
would be ignored forever. Adding a file to p1 means editing the genimage `files` list *and* the
checker's allow-list in the same commit.

### `extlinux.conf`

Generated by `post-image.sh`. It is not a checked-in file, and editing it on a card is a
debugging move rather than a fix. On the exFAT card it boots only the install boot and the
fallback (above); an installed card boots from `linux/` with U-Boot's `CONFIG_BOOTARGS`, which is
the same line without `${de25_boot}` (U-Boot appends `${de25_boot} ${v}` itself).
`post-image.sh` fails the build if the two differ. The exFAT card says:

```
timeout 10
default de25

label de25
	menu label MiSTer DE25-Nano developer OS
	kernel /Image
	fdt /socfpga_agilex5_de25nano.dtb
	append root=/dev/mmcblk0p2 loop=linux/linux.img ro rootwait console=ttyS0,115200 earlycon mem=479M uio_pdrv_genirq.of_id=generic-uio vt.global_cursor_default=0 ${de25_boot}
```

`${de25_boot}` is expanded by U-Boot. `de25-boot/core.scr` sets it to `de25.boot_core=loaded`
when it loaded the Menu core (§2) and to `de25.boot_core=skipped` when it did not; it is empty
only if the script is missing. The ext4 card's line is the same
without `${de25_boot}`, with `rw` in place of `loop=… ro`.

`root=`, `loop=` and `ro` are the DE10's own (`board/mister/de10nano/uboot.env` `mmcboot`), with
p2 for p1. The shared `/init` reads them from the command line and has no board-specific line.

`mem=479M` keeps Linux below the FPGA-shared LPDDR at `0x9df0_0000` and the `of_id` binds the
`/dev/mister` UIO nodes ([`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7).
`check-sdcard-de25.sh` asserts both.

`console=ttyS0,115200` is HPS **uart1** (`serial@10c02100`), aliased `serial0` with
`stdout-path = "serial0:115200n8"` in `board/mister/de25nano/socfpga_agilex5_de25nano.dts`. It is
the only enabled 8250 port, so it is `ttyS0` under any 8250 numbering rule. uart0 is the SoC
Development Kit's console and belongs to a different board. A wrong console argument produces a
board that looks **dead**, not one that prints an error, which is why the checker pins it.

---

## 2. Boot files on p1: the QSPI update and the boot core

U-Boot runs two scripts from its `preboot`, before it boots Linux. Neither is a `boot.scr`. The full
description is in [`de25-uboot.md`](de25-uboot.md) §14 and §15.

| Path on p1 | What it is |
|---|---|
| `de25-qspi/flash.scr` | the first-boot QSPI update script (`board/mister/de25nano/de25-qspi-flash.cmd`) |
| `de25-qspi/write-on-boot.rpd` | Altera's stock 26.3 DE25-Nano image `ghrd.hps.jic`, converted to `.rpd` by `package/de25-qspi-image` (HPS IO hash `DF9589F2…`) |
| `de25-qspi/write-on-boot.txt` | its CRC32 (`qf_new_crc=`), read by the script |
| `de25-qspi/saved-<crc32>.rpd` | the board's own flash, saved before the write (created at run time) |
| `de25-qspi/write-on-boot-failed.txt` | the step a failed update stopped at (created at run time, if p1 has room) |
| `de25-boot/core.scr` | the every-boot boot-core script (`board/mister/de25nano/de25-boot-core.cmd`) |
| `de25-boot/boot.raw.gz`, `install.raw.gz` | the pictures: the boot picture, and "DO NOT POWER OFF" for the install boot |
| `de25-boot/install-flag.bin` | the installer flag, as a file U-Boot can read |

The installer payload is not on p1. It ships on p2 (`MISTERSETUP`), and the installer moves it
onto the exFAT (§3):

| Path on the shipped p2 | What it is |
|---|---|
| `README.txt` | what the card is and what the first boot does, for a user who opens it |
| `mister-payload/install.tar.xz` | every file the install puts on `/media/fat` except the kernel and the DTB, which come from p1 (§3) |
| `mister-payload/menu.rbf` | a second copy of the Menu core. On the install boot U-Boot loads it for its picture, and U-Boot reads no archives |

In the archive, with the names they get on `/media/fat`:

| Path in `install.tar.xz` | What it is |
|---|---|
| `MiSTer`, `menu.rbf`, `menu.json`, `_Console/`, `_Computer/`, `_Utility/` (`<name>_<date>.rbf` and `.json`), `menu.png`, `config/MENU.CFG`, `wallpapers/de25-*.png` | the prebuilt Main (`package/de25-main`; the pin is in its `.mk`), the Menu core (`package/de25-menu-core`), and the cores of `package/de25-cores`: `DE25_CORES_LIST` (one line per core: repository, release, card folder, card name; most come from [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports)) and `DE25_CORES_ZIP_LIST` (a release that ships a zip). Each core is checked against the flash image's HPS IO hash at build time; five menu backgrounds (`board/mister/de25nano/wallpapers`, made by its `make.py` and `kun.py`), with `de25-kun.png` also copied to `menu.png` as the default; Main uses `menu.png` when present, otherwise picks one of `wallpapers/` at random at boot; `config/MENU.CFG` turns the Menu background on (byte 0 = `0x02`, background mode 1; with no file Main shows black until F1), and a user pre-seed `config/` replaces it |
| `Filters/`, `Filters_Audio/`, `Gamma/`, `Shadow_Masks/`, `Presets/` | the scaler and audio filters, gamma curves, shadow masks and video presets (`package/mister-video-presets`), byte for byte what MiSTer's updater puts on a card; their repositories name no licence |
| `linux/linux.img.part` | this build's `rootfs.ext4`; the installer drops the `.part` |

### First-boot QSPI update

On the card's first boot, U-Boot writes the image above to QSPI, once. `flash.scr` acts only
when `de25-qspi/write-on-boot.rpd` is on p1. Each step runs only if all before it passed:

1. Load the request and check its size and CRC32 (`write-on-boot.txt`).
2. Delete the request before the flash is touched, so nothing reruns by itself.
3. Read the whole flash twice and compare the reads. If the flash already holds the image,
   nothing is written and the board boots on. An updated flash belongs to the HPS, so the SDM
   refuses the read (`0x81`) and `qspiread` does it. If such a flash holds some other image, the
   script says it cannot be updated from here and boots on.
4. Save the old flash to p1 as `de25-qspi/saved-<crc32>.rpd`, read it back and check its CRC32.
5. Write `0xFF` over the last 4 KiB block (changes no bit on NOR), to prove the write command
   before anything is erased.
6. Erase all 16 MiB, write the image with `sdmflash` (U-Boot patch 0003: the SDM's own flash
   mailbox commands, asynchronous), read it back and compare. On a failure, erase and write once
   more. The write replaces the SDM firmware too.
7. Ask the SDM to reload the chip from the new flash (`sdmflash reconfig 0`). The SDM refuses it
   (`0xc`; ADR 0035 gate B8, 2026-12-04), so the script halts and asks for a power cycle.

The update is on by default (`BR2_PACKAGE_DE25_QSPI_IMAGE=y`). Deleting
`de25-qspi/write-on-boot.rpd` from p1 before the first boot skips it. Altera's SPL ships. There is
no Linux-side QSPI handover. The ext4 card carries `de25-qspi/` too. Full detail, including the
failure paths, is in [`de25-uboot.md`](de25-uboot.md) §14.

The update runs before anything lights HDMI, so **the screen stays dark throughout**. The HPS LED
is the only signal without a serial cable:

| LED | Meaning |
|---|---|
| on, then blinking | working: do not unplug |
| steady, after blinking | done, the normal end: unplug, wait five seconds, plug in again |
| on without blinking, then off, then Linux boots | already up to date: the check does not blink the LED |
| slow blink | stopped before the erase; nothing changed. Power-cycle |
| fast blink | failed after the erase; the board needs a JTAG restore ([`user/de25-recovery.md`](user/de25-recovery.md)) |
| off, then Linux boots | nothing written (already up to date, or a FAT/CRC problem) |

The update takes about 3 minutes on a factory flash. It ran on the owner's board on 2026-12-04, and
Altera's SPL has loaded our `u-boot.itb` from p1 on every boot since [V]. Owed before users are told it
is safe: a deliberate power cut during the write, recovered over JTAG
([`de25-uboot.md`](de25-uboot.md) §14).

`package/de25-qspi-image` and the base generation it carries are in
[`de25-fabric-interface.md`](de25-fabric-interface.md) and [ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md).

### Every boot: the Menu core and a picture

U-Boot's `preboot` runs `de25-boot/core.scr`:

1. Load `/media/fat/menu.rbf` from exFAT p2 (on the install boot, `mister-payload/menu.rbf` on the
   shipped p2). Check its size bounds.
2. Check the core's HPS IO hash against the flash's (`sdmflash read`, or `qspiread` when the SDM
   refuses).
3. Unpack a picture into memory at `0xA100_0000`: `boot.raw.gz`, or `install.raw.gz` on the install
   boot.
4. Run `fpga load` and `bridge enable`.
5. Check the shell (magic `0x41355348`, generation `0x10002`, caps bits 0-4 set, 50 MHz TICKS), and
   release it (`FABRIC_CTRL` at `0x2001_0014`).
6. Set DDR `RUN` to 1 and start the Menu core's scan-out block at `0x2001_2000` on the picture
   ([`de25-fabric-interface.md`](de25-fabric-interface.md) §6).
7. Pass `de25.boot_core=loaded` on the kernel command line.

A refused or failed load still boots Linux, with the screen dark.

**Off switch.** Until a load has reached Linux once, a load that never reaches Linux leaves
`de25-boot/core-trying` on p1, and later boots skip the load until it is deleted. Linux's
stage-1 hook (`boot-core`) writes `core-ok` and removes `core-trying`. Deleting
`/media/fat/menu.rbf` turns the boot load off.

**Main.** The card ships a prebuilt Main as `/media/fat/MiSTer`. It adopts the Menu core U-Boot
loaded: it takes over `RUN` and the scan-out and moves `BASE` to fb0 at `0xA000_1000`. It uses
`/dev/fb0` and the `/dev/mister` UIO nodes (`ddr-aperture` for its three 8 MiB slots), never
`/dev/mem`. Before a reboot or shutdown the fabric DDR master is stopped: the installer runs
`boot-core quiesce`, and `/etc/init.d/S13fabric-quiesce` does it at shutdown.

**Base generation 1.** The Menu core is built against Quartus Prime Pro 26.3.0 Build 114
and Altera's `terasic-de25-nano-devkit/baseline-a55` (tag `QPDS26.3_REL_BASELINE_PR`, commit
`8d88fc5`). Its HPS IO hash is `DF9589F2122209AF6D453BEE8BA0DD18F3192FA556B0B6E245CD3CB1A8FE4B1F` at
offset `0x6A374`. Hash test 1 passed [V, 2026-11-28]. Hash test 2: a framework core keeps the hash
[V, 2026-11-30], and separately built cores load over this phase-1 on both boards [V, since
2026-12-04]. The SDM also refuses a core built for a different SDM firmware version, even with a
matching hash [V, #318, 2026-12-01, error `0xf0010056`].

**Runtime loader.** `package/de25-fpga-load` passed on #318's bench [V, 2026-12-01]: cold, after
a warm reboot, and with a missing file; Main switches cores through it on both boards. Main checks the
pairing before a load, by the framework's documentation and the project's statement on #318; a
refusal by Main has not been shown on a board. The loader itself does not check (task D2.11). A load the
SDM refused through Linux hung the stratix10 service layer permanently instead of returning an
error (#318, 2026-12-01; not tried again with TF-A patches `0003` and `0004`). This repo holds no HDL: the scan-out block's register map is in
[`de25-fabric-interface.md`](de25-fabric-interface.md) §6.

**Pictures.** ItsAlive is not used for the boot or install pictures. The rootfs still carries the
`itsalive` package, for a third-party port's fabric (§7).

---

## 3. The first-boot installer

`board/mister/de25nano/initramfs-overlay/usr/libexec/mister-installer/install` is a separate script
from the DE10's. It shares the flag ([`installer-init.md#the-flag`](installer-init.md#the-flag)),
`install-flag`, the static `mkfs.exfat`, the exFAT AU alignment and the MBR byte encoders. Stage 1's
`/init` is the same file on both boards: it resolves `root=` (p2), sees an armed flag, and execs the
board's installer. The QSPI update (§2) runs earlier, in U-Boot, so on a fresh card the user sees
two boots: the flash update, which ends in a power cycle, then the install.

**How it differs from the DE10's.** The payload is on the shipped p2, the partition that the
installer reformats. The DE10's installer holds its payload in RAM meanwhile; until 2026-12-28 this
one did too, which limited it to 320 MiB and left a window in which a power cut meant writing the
card again. Now it keeps a second copy at the end of the card. The boot partition is p1 and
**is never written**. Steps:

1. Classify the card and act on its state, in this order:
   - **finish:** exFAT `MiSTer_Data`, no in-progress token, with `linux/linux.img`. Remove leftovers
     and the park record, then spend the flag.
   - **parked:** entry 2 already spans the card and there is a valid park record. Whatever p2 holds,
     go to step 4: format again and install from the parked copy.
   - **fresh:** p2 is FAT labelled `MISTERSETUP`. Install.
   - **lost:** the token, or a p2 grown to the full card, without a valid record. No power cut leads
     here; a failing card can. The flag stays armed and every boot stops at a message that says to
     write the card again.
   - **foreign:** anything else. Spend the flag and boot normally, never format.
2. **fresh only:** park the setup volume (below) and verify it: the copy's SHA-256, the archive
   end to end, and that the card has room for what the archive lists. A corrupt download, a small
   card and a counterfeit one stop here, with p2 unchanged.
3. **fresh only:** rewrite MBR entry 2 to type `0x07`, from p2's shipped start (64 MiB) to the end of
   the card (capped at the MBR's 32-bit limit). Every other MBR byte is kept, including entry 1's type
   and bootable flag, and the kernel's new view is checked against the intended start and size.
4. Run `mkfs.exfat -n MiSTer_Data` aligned to the card's erase-block size, then check the parked
   copy's SHA-256 again. Mount the exFAT, write the in-progress token, and put `menu.rbf` in
   `mister-payload/`, where U-Boot looks for it while the flag is armed (§2).
5. Loop-mount the parked copy read-only and unpack `install.tar.xz` from it onto the exFAT. Copy
   `Image` and the DTB from p1 into `linux/`, each through a `.part` name, and rename
   `linux.img.part` to `linux.img`.
6. Apply the user's pre-seed files from the parked volume: `wpa_supplicant.conf`,
   `_wpa_supplicant.conf`, `samba.sh`, `_samba.sh`, `Scripts/`, `config/` (same names and destinations
   as the DE10; README.txt tells the user about them). Write `linux/u-boot.txt` with a per-board MAC,
   only if there is neither one on the card nor one from the chip ID.
7. Remove the token, `mister-payload/` and the park record. A cut before the token goes is **parked**,
   one after it is **finish**.
8. Discard p2's free space with `fstrim`, in 256 MiB steps and at most 60 s. This is the only trim, and
   it comes last because it erases the parked copy. A card without discard skips it, and so does
   a **finish** boot. If the card's first 64 MiB change meanwhile, the installer stops and says so.
9. Spend the flag (the commit point), delete entry 3, and reboot. Before the reboot the installer
    runs `boot-core quiesce` (§2).

Until step 9 the flag is armed, so a power cut re-runs the installer, and from the moment p2 is
touched there is a verified copy of everything to start again from.

**The parked copy.** It is not a partition. The setup volume is copied sector by sector to the end of
the area that p2 will cover, and one 512-byte record after it, in the last whole MiB, names its place,
its size and its SHA-256. After the install the same space is ordinary free space of the exFAT. Three
things keep the format and the install away from it:
- `mkfs.exfat` (1.2.9) in its default quick mode writes the boot region, the FAT, the bitmap, the
  up-case table and the root directory, all at the start of the volume. It contains no discard call.
- The kernel's exFAT driver gives out clusters from the start of the volume after a mount, and discards
  freed ones only with the `discard` mount option, which the installer does not use. The
  installer writes each file once, and refuses a card on which those files plus 256 MiB would reach
  the copy.
- It does not rely on either: the SHA-256 is checked after every format, and `xzcat` checks the
  archive's CRC as it unpacks.

A counterfeit card that wraps writes at its real size would overwrite its own start. The installer
compares the first 64 MiB before and after parking and stops if they changed.

**The install archive.** `install.tar.xz` holds every file, so like cores share one xz dictionary and
1,600 small filter files cost almost nothing. On 2026-12-30 the 71 cores took 131 MB in it, against 181 MB as
one `.xz` each.
- **Verified whole, before p2 changes.** The installer reads the parked archive to its end with
  `tar -t`, which writes nothing. A damaged or shortened archive stops the install there. BusyBox `ash` has no
  `pipefail`, and `tar` alone does not notice a missing xz footer, so `xzcat`'s result leaves the pipe
  through a flag file, both here and in the real unpack.
- **Space.** That listing gives each size. The installer rounds each up to exFAT's cluster (32 KiB up to a
  32 GiB volume, 128 KiB above it) and counts one cluster for each folder, because 1,800 small files on
  128 KiB clusters take over 200 MiB.
- **Streamed.** `xzcat | tar -x` needs the 8 MiB dictionary and little more. Nothing is unpacked to RAM.
- **Failures.** `tar` stops at the first write that fails, for example on a full card, and the
  installer reports it. Owners are not restored (`-o`), and BusyBox `tar` ignores a mode that exFAT cannot hold.
- **`linux.img` is in the archive, not an `.xz` of its own:** there is one file to verify and one way to
  unpack. It makes no difference to the size (237.8 MB, against 237.2 MB as two files), and the same
  bytes go through the same `xzcat`. It is the last entry, and its name there ends in `.part`, so the
  rename is still the last step.
- **`menu.rbf` is also outside it** (2 MB), for U-Boot (§2). `README.txt` is outside for the user.

**Not carried over from the DE10:**
- the LED splash, and ItsAlive (`BR2_PACKAGE_MISTER_INITRAMFS_ITSALIVE` is ARM-only). The HDMI
  picture comes from U-Boot instead: on the install boot it loads the Menu core from
  `mister-payload/menu.rbf` on p2 and shows the "DO NOT POWER OFF" frame (§2).

Progress text goes to the serial console only.

**QEMU test:** `scripts/test-sdcard-install-de25.sh`, after `make de25` and
`scripts/test-initramfs.sh --board de25nano` (which builds the aarch64 test kernel around this
build's cpio). Its cases run in parallel, each on its own virtio card with 512 MiB of RAM:
- **whole:** an uninterrupted install on a 64 GiB card, the trim, and a normal boot to `switch_root`;
- **eight power cuts:** while parking, once parked, after the MBR write, during and after the format,
  in the middle of the cores, in the middle of `linux.img` (on a card without discard), and in the tail. After
  each cut from the second to the seventh the host compares the parked copy with the setup volume,
  byte for byte. Then the next boot must finish;
- **refusals:** a card that is too small, one damaged byte in the archive, an archive cut short (p2 unchanged in all
  three), and a
  parked copy damaged after a cut.

Every finished card is checked from the host (the MBR, the flag, p1 byte-identical to the shipped
image's, `fsck.exfat -n`) and from a shell (`linux.img` against this build's `rootfs.ext4`, the kernel
and the DTB against p1's, the SHA-256 of every other file against the build's and the pre-seed, no
leftovers and no extra files). A counterfeit card is not simulated. On 2026-12-30 all 13 cases passed;
side by side on a busy PC the `whole` install took 223 s, against 252 s with a file per core.

On hardware the earlier installer (payload on p1) ran on a real SD controller and a real card
once [V, #318, 2026-11-26]. The RAM-staged installer (until 2026-12-28) ran on the owner's board on 2026-12-17 and from
the published card on 2026-12-18 [V]. The xz payload with 71 cores ran there on 2026-12-26: 3 to 4 minutes
from a fresh write, and all 144 core and Menu files read back identical [V]. (The smaller payload of 4 cores
took one to two minutes.) A power cut during an
install has been tried in QEMU only. **The parked-copy installer has not run on a board yet, and
neither has the single archive.**

---

## 4. MBR, not GPT — and why that is a fail-closed choice

The only reader that matters for the partition table is the board's U-Boot SPL (Terasic's
factory one, or Altera's after the first-boot update), and the question is which partition
drivers it was compiled with (`SPL_DOS_PARTITION` vs `SPL_EFI_PARTITION`). What the dossier
records:

- [`de25-boot-chain.md`](de25-boot-chain.md) §8.3 enumerates the SPL's compiled-in contract from
  the mainline `socfpga_agilex5_defconfig`: `SPL_LOAD_FIT`, `SPL_LOAD_FIT_ADDRESS=0x82000000`,
  `SPL_FS_FAT`, `SYS_MMCSD_FS_BOOT_PARTITION=1`, `SPL_FIT_SIGNATURE`, `ENV_IS_IN_FAT`. **No
  partition-table symbol appears in it, in either direction.** Nobody has read the factory SPL
  binary for partition support. GPT is therefore **unproven, not disproven**.
- The one positive partition-table datum is **MBR**: a physical DE25-Nano has been observed
  booting from an MBR-partitioned card, "Single active MBR partition, exFAT, spanning the card"
  ([`de25-reference-implementation.md`](de25-reference-implementation.md):572), under an SPL
  built from the **same U-Boot 2025.01 vendor tree** the factory SPL comes from (:212; both
  identify as `2025.01`, vendor=terasic). The tester's boots (#318) also used MBR.

Two partitions need nothing GPT offers, so the choice is the option with evidence behind it. **If
a read of the SPL binary ever proves `SPL_EFI_PARTITION` is compiled in, switching is a
one-line change in `genimage-sdcard.cfg`. It must be re-tested on hardware, never waved through
at a desk.**

---

## 5. Building the card

```sh
make de25
```

`BR2_ROOTFS_POST_IMAGE_SCRIPT` runs `board/mister/de25nano/post-image.sh` at the end of the
image step. It:

1. cross-checks that its own file names still match `genimage-sdcard.cfg` (drift between the two
   is a hard error);
2. asserts `Image`, the DTB, `rootfs.ext4` and `mister-install-flag.bin` exist, reporting **all**
   that are missing;
3. generates `$BINARIES_DIR/extlinux/extlinux.conf` and fails if U-Boot's `CONFIG_BOOTARGS` is
   not the same command line minus `${de25_boot}`; packs `rootfs.ext4`, Main, the
   Menu core, the cores, the filters and the pictures into `mister-payload/install.tar.xz`, writes
   `README.txt`, and builds the shipped p2,
   `setup-de25.vfat` (FAT32 `MISTERSETUP`, sized to its content + 30% + 32 MiB, like the DE10's
   payload FAT);
   The archive is reproducible: names sorted, owner 0/0, fixed modes, every date `SOURCE_DATE_EPOCH`.
   The order is folders and small files, then the cores by name, then `linux.img`. xz runs with
   `--check=crc32`, the check BusyBox knows, and 64 MiB blocks: the default 24 MiB cost 4 MB more;
4. runs Buildroot's own `support/scripts/genimage.sh -c board/mister/de25nano/genimage-sdcard.cfg`;
5. hands `sdcard-de25.img` to `scripts/check-sdcard-de25.sh`, whose nonzero exit fails the build.

**The missing-`u-boot.itb` case.** A card without a `u-boot.itb` cannot boot, so the **default is
to fail the build**. `DE25_ALLOW_NO_UBOOT=1` downgrades that to "skip the card, build succeeds",
with four lines of warning, for kernel/rootfs iteration only:

```sh
DE25_ALLOW_NO_UBOOT=1 make de25
```

It is an opt-in and never a default, because a silently FIT-less image is exactly the artifact
somebody writes to a card and then debugs at a dead serial console for an hour.

To re-check an image without rebuilding:

```sh
scripts/check-sdcard-de25.sh output-de25/images/sdcard-de25.img
```

Exit codes: `0` all assertions pass, `1` a contract violation, `2` usage/IO/tooling error. Host
tools (`sfdisk`, mtools' `mdir`/`mcopy`/`mlabel`, `dumpe2fs`, `e2fsck`) are resolved from
`output-de25/host/{bin,sbin}` first and `PATH` second, so any machine that can build the image
can check it.

---

## 6. Writing the card

**Prebuilt cards.** Instead of building (§5), download the newest `de25-test-YYYYMMDD` pre-release
from the repository's [Releases page](https://github.com/mcfbytes/Buildroot_MiSTer/releases)
(2026-12-28: `de25-test-20261226`, for a card of 2 GB or more). These are test cards for the bench, not user releases, built
locally. They are never offered by `db.json` and never marked "latest". The release notes say what
is on each card and its known issues. A release workflow exists
([`ci.md#de25-manual-lane`](ci.md#de25-manual-lane)) and would tag `de25-YYYYMMDD`; it has not
published one yet. Verify the download, then decompress:

```sh
sha256sum -c --ignore-missing SHA256SUMS
gh attestation verify sdcard-de25.img.xz --owner mcfbytes   # workflow releases only, not the test cards
xz -d sdcard-de25.img.xz                                     # -> sdcard-de25.img
```

A workflow release also has the loose boot files (`u-boot.itb`, `Image`,
`socfpga_agilex5_de25nano.dtb`); the test cards do not, so take them from a local build. On an
installed exFAT card U-Boot boots the kernel from `linux/` on `MiSTer_Data`, so a kernel update
means copying `Image` and the DTB over `/media/fat/linux/Image` and
`/media/fat/linux/socfpga_agilex5_de25nano.dtb`, keeping them in step with the modules in
`linux.img`. `u-boot.itb` goes on `DE25BOOT` (p1); copying `Image` and the DTB there too keeps the
fallback boot (§1) current. Windows may show `DE25BOOT` (§1); otherwise use the board itself
(`mount /dev/mmcblk0p1 /mnt`) or Linux. `bl31.bin` is already inside `u-boot.itb`, so do not copy it on
its own.

> **Writing erases the entire card.** All partitions, not just files. Identify the device with
> `lsblk` (Linux) or `diskutil list` (macOS) before you type it. Getting this wrong overwrites
> the wrong disk.

```sh
sudo dd if=output-de25/images/sdcard-de25.img of=/dev/sdX bs=4M conv=fsync status=progress
sync
```

Replace `/dev/sdX` with your card (on macOS `/dev/rdiskN`, after
`diskutil unmountDisk /dev/diskN`). Wait for the command to return fully before removing the
card. balenaEtcher and Raspberry Pi Imager work too: the image is a plain `dd`-able disk image.

The card finishes itself on first power-on, in two steps:

1. The flash update (§2), only on a board that does not have it yet. The screen stays dark for about
   three minutes; the HPS LED blinks while it works. Do not unplug while it blinks. When the LED goes
   steady, unplug the power, wait five seconds and plug it in again.
2. The install (§3), which shows the "DO NOT POWER OFF" picture, takes 3 to 4 minutes and ends
   in a reboot.

Copy ROMs to `MiSTer_Data` after that, not before: the setup volume is erased, apart from the
pre-seed files.

**Verify before you switch.** Keep a known-good card and do not overwrite it with an unproven
build. On this board that rule is sharper than usual:

- The card is the first thing you can roll back. If a release ships a `u-boot.itb` the resident
  SPL cannot parse, the failure is **strand-class, not brick-class**: re-imaging with the
  *previous* card boots the board again (boot-chain §7 row 2). A failed QSPI write is
  brick-class, and the way back is JTAG ([`user/de25-recovery.md`](user/de25-recovery.md)).
- Without a serial console attached, a stranded-at-SPL board is **indistinguishable from a bad
  card**. Attach serial before you conclude anything (§7).

Use a second card for the new build, boot it, confirm §7's checklist, and only then reuse the
old one.

---

## 7. First-boot serial checklist

115200 8N1 on HPS uart1, which comes out of the board's USB-C USB-Blaster socket
([`de25-boot-guide.md`](de25-boot-guide.md) §6). Watch for these, in order. Each line that does
**not** appear localises the failure to one link of the chain
([`de25-boot-chain.md`](de25-boot-chain.md) §2). The update-boot lines of the QSPI write are in
[`de25-uboot.md`](de25-uboot.md) §11 and §14.

| # | What you should see | If it is missing |
|---|---|---|
| 1 | **SPL banner and DDR init**: the SPL running out of QSPI, before anything on the card is read | Nothing on the card is implicated. Check power, the USB cable, and MSEL/SW5 at its factory default (`001`, AS Fast). A board whose QSPI was modified is a different board (§8). |
| 2 | **SPL loading `u-boot.itb`** from `mmc0` | The FAT/entry-1/filename contract failed. Confirm p1 is entry 1, FAT32, and holds `u-boot.itb` (the checker asserts all three), then suspect FIT signature policy (boot-chain §7 row 6). The factory SPL loads it [V, #318]. |
| 3 | `NOTICE:  BL31:` lines, then the **`U-Boot 2026.10 …` banner**. The TF-A build option `SOCFPGA_UART_CONFIG=1` routes BL31's console to uart1, so the BL31 lines are expected and their absence is a finding ([`de25-uboot.md`](de25-uboot.md) §11) | The FIT loaded but its contents did not run: an ATF/U-Boot pairing problem, not a card-layout one (implementation-path §8 Q5). |
| 4 | `Loading Environment from FAT` | **Stop and read boot-chain §7 rows 5/11/12 before proceeding.** `Loading Environment from UBI` means the U-Boot build has `ENV_IS_IN_UBI` compiled in, and the UBI attach path can **write QSPI on an environment LOAD**, with no `saveenv`. That is the brick-class hazard the whole posture is built around. |
| 5 | Installed card: two `bytes read` lines (`linux/Image` and the DTB from `mmc 0:2`), then `Starting kernel ...`, with no `Scanning mmc 0:1...`. Install boot, or a missing exFAT kernel: **U-Boot picking up `extlinux/extlinux.conf`** on `mmc 0:1` and reporting the `de25` label | On an installed card, extlinux lines mean the exFAT load failed and the fallback ran (§1): check `/media/fat/linux/`. If extlinux is not found either, the bootmeth did not find or parse the file. The checker proves the file is there and parses; it cannot prove U-Boot's **search path** and **mmc device number** (§9). |
| 6 | Kernel `Booting Linux on physical CPU`, then `earlycon` output | Kernel loaded but the console argument is wrong, or `Image`/DTB mismatch. |
| 7 | **First boot only:** `[init] first-boot installer flag found`, then `[installer]` lines ending `installer flag spent` and a reboot (§3) | A `MiSTer INSTALLER: FAILED` banner names the step. p1 is untouched and the flag stays armed, so power-cycling re-runs it; only a cut between `mkfs` and the payload's rename needs a re-flash (§3). |
| 7b | `[init] data partition mounted as exfat`, `[init] /media/fat = /dev/mmcblk0p2 (exfat)`, `[init] switching root` | A `MiSTer initramfs: BOOT FAILED` banner names the cause. "root device … did not appear" points at mmc0 under the SMMU (implementation-path §8 Q2), not at the card. |
| 8 | `Welcome to MiSTer DE25-Nano (developer OS)` and a login prompt on `ttyS0` | getty/console mismatch. |

**Framebuffer and the `/dev/mister` nodes.** The image lays out LPDDR4 as the third-party DE25
port does (the address table is [`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md)
§7, and is not repeated here). At a root shell:

| Check | Expect |
|---|---|
| `dmesg \| grep -i mister_fb` | `fb0: MiSTer_fb frame buffer device at 0xa0001000+0x7ff000`, then `no vsync IRQ in the DT node` |
| `cat /sys/class/graphics/fb0/name` | `MiSTer_fb` |
| `ls /proc/device-tree/reserved-memory/` | the six `mister-*` nodes, from `mister-ddr-low@9df00000` to `mister-core@b0000000` |
| `head -1 /proc/meminfo` | `MemTotal` under 479 MiB (`mem=479M`, less the kernel's own reservations) |
| `ls /dev/mister/` | `ddr-aperture ddr-low fb h2f-bridge irq lw-bridge ocram scaler`; if absent, check `ls /etc/udev/rules.d/` lists `65-mister-uio.rules` and `65-mister-uio-de25.rules` and that `udevd` runs |
| `cat /proc/cmdline` | `de25.boot_core=loaded` when U-Boot loaded the Menu core (§2) |

**Manual scaler setup for a third-party port's fabric.** That port's own boot service writes the
scaler scratch base into its fabric's fbcfg mailbox; this image has no such service, and until
the base is written the port's scaler stays gated. With that fabric configured (and only then: a
read of an unconfigured fabric is an SError), write it with BusyBox `devmem`:

```
devmem 0x2001021c 32              # must print 0x5CA623FB, else stop: wrong or no fabric
devmem 0x20010200 32 0x9e000000   # the scaler scratch base
```

`itsalive hdmi` does the same two steps behind a fabric guard (it refuses, touching nothing, if
`/proc/cmdline` and `fpga0`'s state do not show a configured fabric), and `itsalive up` then
switches the scaler to `/dev/fb0`, a 1280x720 frame buffer on the fabric's 1080p output.
`itsalive probe` reads only. Exit 10 is the guard refusing, 15 a wrong MAGIC. Never run it while
the port's Main or its `mister-fb` service is running: two writers on one mailbox corrupt each
other.

---

## 8. If the board is borrowed — do this first

**Before the first-boot update, the QSPI must hold the factory phase-1 image.** The card relies
on the *factory SPL's* contract (FAT on partition 1, FIT at `0x82000000`, boot order `mmc0`). A
modified QSPI carries a **different SPL with a different contract** (the reference board's, for
example, is exFAT-aware and RSU-shaped), so a boot failure on such a board tells us **nothing**
about our image.

The full procedure, the restore command, the `golden_top_hps.jic` hash to verify first, and the
safety bar that gates any image leaving this machine are in
[`de25-history.md`](de25-history.md) → **"Testing on a borrowed board before we own one"**. The
restore itself, for anyone, is [`user/de25-recovery.md`](user/de25-recovery.md). Read it before
shipping anyone a card. The two rules that matter most:

- **Never run any Terasic demo's `flash_program.bat`**, and never run `flash_erase.bat` as a
  first step. It destroys the only known-good baseline for that board (boot-chain §6's ordering
  rule, §7 rows 13/16).
- **Record the board revision and the Resource Package version** with any result. A rev-A vs
  rev-B mismatch is silent and is §7 row 14.

---

## 9. What the checker proves, and what it cannot

`check-sdcard-de25.sh` asserts, from the image bytes alone:

- **Partition table:** MBR (and no GPT signature at LBA 1), exactly three entries (boot, data,
  flag), no `0xA2`.
- **p1:** `0x1c`, bootable, ≥ 63 MiB (≥ 512 MiB on the ext4 card) and genuinely FAT32 (read from
  the BPB, not trusted from the type byte), labelled `DE25BOOT`. It holds the boot files,
  `de25-qspi/` and `de25-boot/` **and nothing else**.
- **Install archive** (`mister-payload/install.tar.xz` on p2): it unpacks cleanly, and its files are this
  build's, by name and SHA-256, with none missing and none extra. It holds only files and folders, owned by 0/0,
  with relative names inside an allow-list of places. Its `linux.img`, the last entry, is ext4 (`extent`
  present), labelled `rootfs` and `e2fsck -fn`-clean.
- **p2:** `0x0c`, 1 MiB-aligned after p1 and starting on a 64 MiB boundary, labelled
  `MISTERSETUP`, holding `README.txt`, the archive and this build's `menu.rbf` **and nothing else**.
- **Entry 3:** `0xda` at LBA 1024 for 1024 sectors, with this build's flag sector there.
- **`u-boot.itb`:** byte-identical to the build's own; `dumpimage -l` shows the FIT contract
  (`uboot` at `0x80200000`, `atf` at `0x80000000`, `fdt-0`, a default configuration signed
  `crc32`); the decompiled FIT declares no `rsa`/`required`/`sha<n>` verification (the keyless
  SPL would refuse it on every boot).
- **`extlinux.conf`:** parses, names a default that resolves to a real label, names a kernel and
  fdt that exist on p1, carries `root=/dev/mmcblk0p2`, `loop=linux/linux.img`, `ro`,
  `console=ttyS0,115200` and `rootwait`, and mentions no flash machinery.
- **Size:** the whole image is within a budget.

p1 is an allow-list because U-Boot's distro boot runs `scan_dev_for_scripts` right after
`scan_dev_for_extlinux`: a stray `/boot.scr` would execute the moment extlinux fails. The
`preboot` scripts in §2 are on the list and run only from `preboot`.

It **cannot** prove any of the following. They need a board, and the last column says what a board has
shown:

| Assumption | Owned by | State |
|---|---|---|
| The factory SPL reads an **MBR** table | U-Boot track | **[V]** on hardware, #318 (10/10 boots) |
| The factory SPL accepts a **hidden (`0x1c`)** p1 | §1 | **[V]** on hardware, 2026-11-26 (#318) |
| The installer works on the board's real SD controller and a real card | §3 | **[V]**: the first version on #318's board (2026-11-26), the RAM-staged one on the owner's (2026-12-17, 2026-12-18, and with the xz payload 2026-12-26). QEMU covers the logic (virtio disk, no `preferred_erase_size`). |
| U-Boot's extlinux search path | [`de25-uboot.md`](de25-uboot.md) §9.1 | **[V]**: the built environment has `boot_prefixes="/ /boot/"` and `boot_syslinux_conf="extlinux/extlinux.conf"`, so `/extlinux/extlinux.conf` at the root of p1 is tried first |
| A `uboot.env` on p1 is needed | [`de25-uboot.md`](de25-uboot.md) §10 | **No.** With `ENV_IS_IN_UBI` off, a missing file makes `env_fat_load()` load the built-in environment with no write anywhere. The checker's allow-list rejects `uboot.env`. |
| Windows shows only `MiSTer_Data` | §1 | **No**: Windows 11 (build 26300) gives the `0x1c` p1 a drive letter on a removable card (2026-12-17). Harmless: p1 holds boot files only |
| U-Boot boots `linux/Image` and the DTB from the exFAT, and falls back to extlinux on p1 when they are missing | §1 | **[V]** owner's board, 2026-12-17. The fallback is what every install boot uses |
| The card is **`mmc 0`** in U-Boot and **`mmcblk0`** in Linux | U-Boot track / DTS | **[V]**: every boot on both boards uses those names. |
| `u-boot.itb` is the **only** file the SPL wants | boot-chain §8.3 | **[V]**: both SPLs boot a p1 that holds no other file of theirs |
| Altera's 26.3 SPL (in the flash after the update) loads our `u-boot.itb` from the hidden p1 | §2, [`de25-uboot.md`](de25-uboot.md) §14 | `[V]` owner's board, 2026-12-04 |
| The first-boot flash write, the Menu-core load, the picture, Main and TF-A v2.16 | §2 | `[V]` owner's board, 2026-12-04; the write ends with a power cycle |
