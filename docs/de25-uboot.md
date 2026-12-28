# DE25-Nano U-Boot and TF-A — mainline `u-boot.itb`, and the config that confines QSPI writes to one audited path

**What this covers.** The bootloader build (U-Boot and TF-A, the ARM firmware that stays resident), the
audit that keeps flash writes to one path, the boot flow, the first-boot flash update (§14) and the
boot-core load (§15). The build delivers `output-de25/images/u-boot.itb` and
`output-de25/images/bl31.bin`. For the whole boot in plain language, read
[`de25-boot-guide.md`](de25-boot-guide.md) first.

**Status as of 2026-12-28.** U-Boot 2026.10 with TF-A v2.16.0 boots both boards. On the owner's board
since 2026-12-04 it wrote generation 1 over the factory flash (§14), Altera's 26.3 SPL loads this
`u-boot.itb`, and the boot-core load and picture (§15) run on every boot. The kernel boots from the
exFAT partition since 2026-12-17 (§9). Open: the SDM refuses the reload that was to end the update, so
the flash write ends with a power cycle, and the card cannot write the flash again (§14;
[ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md), on hold;
[ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md), proposed).

Every claim is tagged **[V]** (read from source, observed in this build, or measured on hardware),
**[S]** (simulation or sandbox run), **[P]** (planned) or **[U]** (unverified; the missing input is named).

Source lines cited as `file:line` were read in v2026.07 unless a version is named; 2026.10 moves some
of them. History of how these choices were reached is in [`de25-history.md`](de25-history.md).

Cross-refs: [`de25-sdcard.md`](de25-sdcard.md) (the card);
[`de25-core-loading.md`](de25-core-loading.md) (how cores load, as a guide);
[`de25-implementation-path.md`](de25-implementation-path.md) §6.1–§6.3, §8 Q5/Q6/Q7;
[`de25-boot-chain.md`](de25-boot-chain.md) §2, §3, §5, §7 (brick-risk register), §8.3, §8.5;
[`de25-dts-rationale.md`](de25-dts-rationale.md) ("Console UART", "Memory");
[`de25-fabric-interface.md`](de25-fabric-interface.md); [ADR
0029](decisions/0029-de25-implementation-path.md), [ADR
0034](decisions/0034-de25-fpga-service-path.md), [ADR
0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md).

---

## 1. The one rule

The DE25-Nano's QSPI holds the SDM firmware, the phase-1 HPS bitstream (which carries **all** the
DDR and pinmux handoff data), and the SPL that is this board's FSBL. The SDM cannot boot from the
microSD at all, so that flash is the only thing standing between the board and a JTAG-and-a-PC
recovery. The flash as shipped has no power-loss-safe update path
**[V `de25-boot-chain.md` §8.1, §8.4, §7 rows 1/7/8]**.

> **Nothing this build produces may write the QSPI, by any mechanism, except the one-time update
> of §14.**

The exception is U-Boot's `sdmflash` command (patch `0003`). It sends the SDM's own QSPI mailbox
commands, and a preboot script runs it only for a crc-checked request on p1. `sf`/`sspi`/`mtd`/`ubi`
stay compiled out. Since 2026-12-04 the QSPI driver and SPI-NOR stack are in, for the read-only
`qspiread` only (§4.3). The build audit (§7) pins the preboot line as the only caller of `sdmflash`.
That line also sets `fdt_high` (§6.3), deletes `linux_qspi_enable`, and finally imports p2's
`linux/u-boot.txt`, whose `ethaddr` replaces the MAC address made from the chip ID (§16).

§7 is the audit, symbol by symbol. The guard has to be structural rather than procedural
([`de25-implementation-path.md`](de25-implementation-path.md) §6.2): the danger is not `saveenv`, it
is the environment **load** path.

---

## 2. Versions, and where their hashes come from

| Component | Pin | Why this pin | Hash provenance |
|---|---|---|---|
| U-Boot | **v2026.10** (since 2026-12-04, with Buildroot 2026.11; 2026.07 before) | Buildroot's own `BR2_TARGET_UBOOT_LATEST_VERSION=y` default (`boot/uboot/Config.in:88`), so there is no custom pin and no board-local hash file | Buildroot's `boot/uboot/uboot.hash` line `sha256 3f856da3cbbc93af51ff95fde18588a348b4a26723b01d9841e999d988481015 u-boot-2026.10.tar.bz2` ("Locally computed" by Buildroot). The 2026.07 tarball was also checked against Thomas Rini's release signature here; no such check is recorded for 2026.10 **[U]**. `BR2_DOWNLOAD_FORCE_CHECK_HASHES=y` fails closed on drift **[V]** |
| TF-A | **v2.16.0** | Buildroot 2026.11 tops out at v2.12, which has **no Agilex 5 platform**; a custom version is the only route | Annotated, PGP-signed tag `v2.16.0` (object `0e638a19…`, commit `87cc2300…`). The signature verifies against the tagger's GitHub-published key (fingerprint and trust anchor in `arm-trusted-firmware.hash`; the anchor is that account, not a project keyring or keyserver) **[V]** |

Both hash files live under `BR2_GLOBAL_PATCH_DIR` (`board/mister/de25nano/patches/`), found by
`pkg-patch-hash-dirs` (`package/pkg-utils.mk:163`). Each file's header carries the full provenance;
read it before changing a value. `BR2_DOWNLOAD_FORCE_CHECK_HASHES=y` makes both fail closed:

- **TF-A**: Buildroot ships no ATF hash file and excuses git-generated tarballs via
  `BR_NO_CHECK_HASH_FOR`. `BR2_DOWNLOAD_FORCE_CHECK_HASHES` **empties** that variable
  (`package/pkg-download.mk:120`), so the hash file is required **[V]**.
- **Filename gotcha.** Buildroot's git backend names the tarball
  `arm-trusted-firmware-v2.16.0-git4.tar.gz`; `4` is `BR_FMT_VERSION_git`, the archive format
  version. A Buildroot bump that changes it changes both the filename and the hash, and the build
  fails closed until both are re-derived **[V]**.

**The pairings run on hardware** (ADR 0029 D4). U-Boot 2026.10 + TF-A v2.16.0 runs on both boards, and
under the factory SPL and Altera's 26.3 SPL on the owner's **[V]**. U-Boot 2026.07 + TF-A v2.15.0
booted under the factory SPL on #318's board **[V]**. Terasic and
Altera document only vendor forks (`u-boot-socfpga socfpga_v2023.10` + `arm-trusted-firmware
socfpga_v2.10.0`).

**What the factory pairs** (read from the FIT on Terasic's factory SD image **[V]**): U-Boot
`2025.01-gd0f8813fd6bf`, the head of Terasic's public `de25-nano-v2025.01` branch, with TF-A
`v2.12.0(release):de25_nano_revA_v1.0`, Terasic's `de25-nano-v2.12.0` branch. That TF-A is Altera's
downstream `socfpga_v2.12.0` plus **one change**: the boot and crash console moved from UART0 to
UART1 (`plat/intel/soc/common/include/platform_def.h`). We make the same change with the v2.16.0
build option `SOCFPGA_UART_CONFIG=1`, so BL31's banner and any panic show on the header UART (§11).
Upstream already carries the rest of Altera's Agilex 5 downstream work (the `mailbox_init()` re-init
in `bl31_plat_setup.c`, the handoff offsets), so nothing else of it is carried. Our own TF-A patches are `0002` to `0005` (§8).

The factory SPL's config, from the same public branch: `SPL_FIT_SIGNATURE=y` with no keys
(hash-only), `SPL_LOAD_FIT_ADDRESS=0x82000000`, `SPL_ATF_NO_PLATFORM_PARAM=y`, `HANDOFF=y` +
`BLOBLIST_ADDR=0x72000`, boot order mmc→flash0→nand, and `plat->dualport = 0` forced in
`sdram_agilex5.c`.

**Cortex-A76 errata.** TF-A's `agilex5` `platform.mk` turns on one erratum, `ERRATA_A55_1530923`.
The #318 boot log reported four A76 workarounds as "missing" on this silicon: 1946160, 2356586,
2743102 and 3888013. The defconfig enables those four through
`BR2_TARGET_ARM_TRUSTED_FIRMWARE_ADDITIONAL_VARIABLES`.
- TF-A's `cpu-specific-build-macros.rst` lists each one for every A76 revision up to r4p1.
- Each workaround checks the CPU revision at runtime, so it is inert where it does not apply.
- Changing `ADDITIONAL_VARIABLES` needs `make arm-trusted-firmware-dirclean`. A plain `-rebuild`
  keeps the stamped `bl31.bin` (confirmed by the #318 tester, who found all four
  `erratum_cortex_a76_*` symbols in `bl31.elf` after the clean rebuild).
- The "missing" report prints only from a `DEBUG=1` BL31. Ours is a release build; whether a
  debug build reports the four as applied is **[U]**.

---

## 3. Files

| File | Role |
|---|---|
| `configs/mister_de25nano_defconfig` | the ATF/U-Boot/host-tools stanza (rationale: `docs/buildroot-config.md` §6.9, §6.10) |
| `board/mister/de25nano/uboot.fragment` | the U-Boot Kconfig delta on `socfpga_agilex5_defconfig` (§4), including `CONFIG_PREBOOT`, `CONFIG_CMD_SOCFPGA_SDMFLASH` and `CONFIG_CMD_SOCFPGA_QSPIREAD` |
| `board/mister/de25nano/uboot-dts/socfpga_agilex5_de25nano.dts` | U-Boot board device tree (§5) |
| `board/mister/de25nano/uboot-dts/socfpga_agilex5_de25nano-u-boot.dtsi` | U-Boot additions: `stdout-path`, mmc caps, FIT tweaks (§5, §6) |
| `board/mister/de25nano/patches/uboot/0001-configs-socfpga_soc64-guard-mtdids-mtdparts-env.patch` | env build fix (§8) |
| `board/mister/de25nano/patches/uboot/0002-mmc-sdhci-cadence-pulse-resets-in-probe.patch` | SD reset pulse (§8) |
| `board/mister/de25nano/patches/uboot/0003-arm-socfpga-sdmflash-command.patch` | the `sdmflash` command (§8, §14) |
| `board/mister/de25nano/patches/uboot/0004-arm-socfpga-qspiread-command.patch` | the read-only `qspiread` command (§4.3) |
| `board/mister/de25nano/patches/uboot/0005-arm-socfpga-chip-id-mac-address.patch` | a MAC address from the FPGA's chip ID (§16) |
| `board/mister/de25nano/patches/arm-trusted-firmware/0002-…fpga-config-address-contract.patch` | the carried TF-A patch (§8) |
| `board/mister/de25nano/patches/arm-trusted-firmware/0003-…sensor-requests-and-core-loads.patch` | SDM mailbox: sensor requests that end, and that do not break a core load (§8) |
| `board/mister/de25nano/patches/arm-trusted-firmware/0004-…keep-the-SDM-supplied.patch` | core loads that no longer hang when Linux is late with a block (§8) |
| `board/mister/de25nano/patches/arm-trusted-firmware/0005-…rated-clocks.patch` | the rated CPU and cache clocks (§8) |
| `board/mister/de25nano/patches/arm-trusted-firmware/arm-trusted-firmware.hash` | hashes for the v2.16.0 git tarball and the dtc release its `contrib/dtc` needs (§8) |
| `board/mister/de25nano/de25-qspi-flash.cmd`, `de25-boot-core.cmd` | the preboot scripts, wrapped to `de25-qspi/flash.scr` and `de25-boot/core.scr` by `post-image.sh` (§14, §15) |
| `package/de25-qspi-image` | Altera's stock flash image, converted to an `.rpd` (§14) |
| `external.mk` (`MISTER_UBOOT_DE25_QSPI_AUDIT`, `MISTER_DE25_QSPI_PREBOOT`) | the build audit (§7) |
| `Makefile` (`de25` recipe) | post-build assertions for `images/bl31.bin` and `images/u-boot.itb` |

**Why `uboot-dts/` is a subdirectory.** The U-Boot board file and the *kernel* board file share a
basename (`socfpga_agilex5_de25nano.dts`) and are different files. U-Boot's
`socfpga_agilex5.dtsi` and the kernel's are separate upstream files; U-Boot's `mmc0` is
`"altr,agilex5-sd6hc","cdns,sd6hc"` while the kernel has no `mmc0` at all and ours declares the
SD4HC form; only U-Boot has `-u-boot.dtsi` machinery **[V]**. They must not share a directory.

---

## 4. The fragment, and why each block is there

The full file is `board/mister/de25nano/uboot.fragment`; every line carries its own comment. This
section is the summary and the evidence.

### 4.1 Board device tree

```
CONFIG_DEFAULT_DEVICE_TREE="socfpga_agilex5_de25nano"
```

`scripts/Makefile.dts` does `dtb-y += $(CONFIG_DEFAULT_DEVICE_TREE).dtb` **[V]**, so a `.dts` that
appears in no `arch/arm/dts/Makefile` list is still built: a board file can be carried **without
patching U-Boot**. Buildroot's `BR2_TARGET_UBOOT_CUSTOM_DTS_PATH` is a plain
`cp -f <list> arch/$(UBOOT_ARCH)/dts/` **[V `boot/uboot/uboot.mk`]**, so it takes both the `.dts`
and the `-u-boot.dtsi`.

### 4.2 The environment block

```
CONFIG_ENV_IS_IN_FAT=y
CONFIG_ENV_FAT_DEVICE_AND_PART="0:1"
# CONFIG_ENV_IS_IN_UBI is not set
# CONFIG_ENV_IS_IN_SPI_FLASH is not set
# CONFIG_ENV_IS_IN_NAND is not set
# CONFIG_ENV_IS_IN_MMC is not set
```

The stock `socfpga_agilex5_defconfig` compiles in **both** FAT and UBI. The hazard is not `saveenv`:
`env_ubi_load()` calls `ubi_part()` **unconditionally** at `env/ubi.c:128` whenever the FAT load
fails, and a UBI attach against a **blank** MTD partition succeeds and then *writes a layout volume*
via `create_empty_lvol()` → `create_vtbl()` **[V, traced against v2026.07 in
`de25-implementation-path.md` §6.2; 2026.10 still calls `ubi_part()` unconditionally there]**. A
missing `uboot.env` plus a blank QSPI `root` partition would write boot flash on the very first
`env_load()`, with no user action.

The last three lines are stated although nothing sets them: they are what a future Buildroot or
U-Boot default flip would have to get past. `ENV_IS_IN_SPI_FLASH` would put the environment
*directly* in the QSPI.

### 4.3 QSPI: three locks on one door

Driver, stack, commands (audit table in §7). `CADENCE_QSPI` is the only route from U-Boot to this
flash. **Since 2026-12-04 locks 1 and 2 are open for reading only.** Generation 1 sets
`QSPI_OWNERSHIP HPS`, so the SDM refuses sdmflash's QSPI_OPEN (error 0x81). §15's hash check reads the
flash through the HPS's controller instead. Its only caller is `qspiread` (U-Boot patch `0004`),
which has no erase or write verb. Lock 3 holds: every command that could write is compiled out
(`sf`, `sspi`, `mtd`, `ubi`), and so are UBI and MTD environments. The board reports the chip as
`n25q128a11`, 16 MiB **[V, owner's board, 2026-12-04]**.

### 4.4 DRAM

`arch/arm/mach-socfpga/misc.c` `dram_init()` has two branches **[V, v2026.07; the same choice in
2026.10]**:

```c
#if CONFIG_IS_ENABLED(HANDOFF) && IS_ENABLED(CONFIG_ARCH_SOCFPGA_AGILEX5)
	ho = bloblist_find(BLOBLISTT_U_BOOT_SPL_HANDOFF, sizeof(*ho));
	if (!ho)
		return log_msg_ret("Missing SPL hand-off info", -ENOENT);
	gd->ram_size = ho->ram_bank[0].size;
#else
	if (fdtdec_setup_mem_size_base() != 0)
		return -EINVAL;
#endif
```

The bloblist that branch looks for is written by **our** SPL at **our** `CONFIG_BLOBLIST_ADDR`. Our
SPL never runs: the SPL in the flash does, and its `BLOBLIST_ADDR` is a compiled-in constant that
appears in no artifact we can read. Mainline's socdk uses `0x7e000`; the reference DE25 tree uses
`0x72000` **[V, both defconfigs read]**. If they disagree, `dram_init()` returns `-ENOENT`, U-Boot
dies in its first initcalls, and the failure looks exactly like a bad card. `bloblist_init()` does
not help: on a bad magic it logs a warning and creates a **new, empty** bloblist
**[V `common/bloblist.c`]**.

So the fragment sets `# CONFIG_HANDOFF is not set`, `dram_init()` takes the `fdtdec` branch, and the
size comes from the `/memory` node in our own `u-boot.dtb`. This is self-contained; the cost is that
1 GiB @ `0x8000_0000` is a *declared* value. Altera's SPL measures the same: it reports 1024 MiB on the
owner's board (2026-12-04) **[V]**.

**Fallback if the hardware says otherwise:** `include/handoff.h` is byte-identical between the
reference 2025.01-lineage tree and v2026.07 **[V, `diff -q`]**, so `CONFIG_HANDOFF=y` with
`CONFIG_BLOBLIST_ADDR=0x72000` is a viable second attempt. Try the DTS constant first.

### 4.4b The bloblist is off too

With `HANDOFF` off nothing reads or writes a bloblist, so `# CONFIG_BLOBLIST is not set` as well.
The stock defconfig sets `BLOBLIST_FIXED` with `ADDR = 0x7e000`, `SIZE = 0x1000`, i.e. the on-chip-RAM
region `0x7E000..0x7EFFF`. TF-A's Agilex 5 platform puts its **secondary-CPU handshake words at the
top of that same page** **[V, read on v2.15.0; not re-read on v2.16.0]**:

```
PLAT_HANDOFF_OFFSET = 0x0007F000                 agilex5/socfpga_plat_def.h:30
BL_DATA_LIMIT       = PLAT_HANDOFF_OFFSET
PLAT_CPUID_RELEASE  = BL_DATA_LIMIT - 16 = 0x7EFF0
PLAT_SEC_ENTRY      = BL_DATA_LIMIT -  8 = 0x7EFF8   common/platform_def.h:125-128
```

`bl31_plat_setup.c:59` writes `PLAT_SEC_ENTRY`, and the declared bloblist region covers both words.
U-Boot would write only the ~32-byte header at `0x7E000`, so the overlap would be benign, but that
depends on the blob set, and the failure it guards against is a secondary CPU jumping to a clobbered
entry point. Removing a region nothing uses is better than reasoning about how full it gets.

With `BLOBLIST` off the config still resolves to `SPL=y`, `SPL_ATF=y`, `BINMAN=y`, and `u-boot.itb`
is produced. `BLOBLIST_FIXED`, `BLOBLIST_ADDR`, `BLOBLIST_SIZE`, `SPL_BLOBLIST`, `HANDOFF` and
`SPL_HANDOFF` all disappear from the resolved config **[V]**. The `# CONFIG_HANDOFF is not set` line
stays: it is what keeps `dram_init()` off the SPL's bloblist if a future bump makes something
`select BLOBLIST`.

### 4.5 SPL: `# CONFIG_SPL is not set` does not work

```
config ARCH_SOCFPGA_AGILEX5
        select BINMAN if SPL_ATF        # arch/arm/mach-socfpga/Kconfig
```

`SPL_ATF` sits inside `menu "SPL configuration options" depends on SPL` (`common/spl/Kconfig:19-20`),
so turning `SPL` off takes `SPL_ATF` with it and `BINMAN` is never selected. `CONFIG_BINMAN` is a
bool **with no prompt** (`dts/Kconfig:15`), so it cannot be turned back on from a defconfig or
fragment. No binman, no `u-boot.itb`, and the U-Boot build is otherwise green **[V]**. Resolving the
config both ways (`merge_config.sh` + `olddefconfig` against `socfpga_agilex5_defconfig`) gives
`# CONFIG_SPL is not set` with `SPL_ATF` and `BINMAN` absent, against `SPL=y` / `SPL_ATF=y` /
`BINMAN=y` as shipped. The Makefile asserts the FIT exists (§5b), and the fragment carries a "do not
re-open this" comment (closes [`de25-implementation-path.md`](de25-implementation-path.md) §8 Q6, in
the negative).

**SPL is compiled and nothing of it is shipped.** `BR2_TARGET_UBOOT_SPL` is not set, so
`UBOOT_INSTALL_IMAGES_CMDS` copies no `spl/*` file **[V `boot/uboot/uboot.mk`]**, and `images/`
contains no SPL artifact. The SPL on the board is Altera's, from the flash image of §14. ADR 0039
proposes a flash image with our own.

### 4.6 Filesystems and boot

- `CONFIG_FS_FAT` / `CONFIG_CMD_FAT` (implied by `BOOT_DEFAULTS_CMDS`, restated because the env and
  the boot path depend on them).
- `CONFIG_FS_EXFAT=y` (mainline gained `fs/exfat` in `b86a651b64`, 2025-03-17): U-Boot reads the
  exFAT p2, where `menu.rbf` (§15) and, on an installed card, the kernel and DTB in `linux/` live
  (§9).
- `CONFIG_DISTRO_DEFAULTS=y` (restated because upstream marks it deprecated; a migration to
  `BOOTSTD_DEFAULTS` starts at this line).
- `CONFIG_CMD_FPGA` (on in the resolved config from the stock defconfig's defaults; the fragment does
  not set it) and the `bridge` command (`arch/arm/mach-socfpga/misc.c`), for the boot-core load (§15).
- `CONFIG_BOOTCOMMAND` and `CONFIG_BOOTARGS` (2026-12-17): boot `linux/Image` and the DTB from
  the exFAT p2 with `CONFIG_BOOTARGS` plus `${de25_boot}` and `${v}`, as on the DE10, else run
  `distro_bootcmd` (extlinux on p1). `CONFIG_BOOTARGS` is the full exFAT-card command line,
  replacing the stock ramdisk/`nosmp`/Simics string; `post-image.sh` fails the build if it differs
  from extlinux's `append` minus `${de25_boot}` (§9).
- `CONFIG_CMD_GPT` and `CONFIG_PARTITION_TYPE_GUID`: partition tooling at the console only (`gpt`,
  type GUIDs in `part` output). The card stays MBR ([`de25-sdcard.md`](de25-sdcard.md) §4).

---

## 5. The board device tree — why not reuse `socfpga_agilex5_socdk`

Mainline has **no** DE25-Nano board (checked in v2026.07 and v2026.10): `board/terasic/` has
de0-nano-soc, de1-soc, de10-nano, de10-standard and sockit, and there is no `configs/*de25*`
**[V]**. Reuse of the SoC Development Kit's device tree is not viable, for one line:

```
socfpga_agilex5_socdk.dts:   serial0 = &uart0;      <- SoCDK console
DE25-Nano:                   serial0 = &uart1;      <- the board's USB-UART header
```

`de25-dts-rationale.md` settles the DE25's console as uart1 **[V]**, and the reference DE25 U-Boot
tree aliases `serial0 = &uart1` **[V]**. A device tree cannot be overridden from Kconfig, so socdk's
DTB gives a console on a pin nobody wired, and a board that looks dead.

**What we author** (both files together are about one screen of device tree):

| Node | Value | Why |
|---|---|---|
| `aliases/serial0` | `&uart1` | the reason the file exists |
| `aliases/mmc0` | `&mmc` | `UCLASS_MMC` carries `DM_UC_FLAG_SEQ_ALIAS`; "0" is load-bearing in `ENV_FAT_DEVICE_AND_PART="0:1"`, in `bootcmd_mmc0`, and in every `load mmc 0:1` on the card |
| `/memory` | `<0 0x80000000 0 0x40000000>` (1 GiB) | §4.4. The node name has **no** unit address because `fdtdec_setup_mem_size_base()` looks it up by the literal path `/memory` **[V `lib/fdtdec.c:1084`]** |
| `osc1` | `clock-frequency = <25000000>` | the SoC dtsi declares the fixed clock with no rate; the whole tree, including the UART divisor, hangs off it |
| `&uart1` | `status = "okay"` + `bootph-all` | the dtsi ships it disabled; `socfpga_agilex5-u-boot.dtsi` marks `&uart0` `bootph-all`, not uart1, and without the marking there is no pre-relocation console |
| `&mmc` | see §5.1 | |
| `&gpio1` / `&portb` | `okay`, `bank-name = "portb"` | the HPS LED (portb 17), for `sdmflash`'s progress; named so U-Boot can find `portb17` |
| `&qspi_clk`, `&qspi` + `flash@0` | 500 MHz reference; `okay`, single-bit, 10 MHz | since 2026-12-04, for the read-only `qspiread` (§4.3). The SPL reports the reference at 500 MHz; the dtsi says 200 |

### 5.1 The `&mmc` block

**What ships (since 2026-12-04):** `bus-width = <4>; cap-sd-highspeed; max-frequency = <50000000>;`,
`sdhci-caps-mask = <0x00000007 0x00200000>;` and socdk's `cdns,*` PHY values. U-Boot settles on **SD
high speed at 3.3 V, 50 MHz, 4-bit**, the mode Linux runs. No UHS mode is offered, so U-Boot never asks a
card to switch to 1.8 V.

**Why UHS went.** On the owner's board a SanDisk Ultra 64 GB A1 failed every U-Boot init with
`Card did not respond to voltage select! : -110`, under 2026.07 and 2026.10, cold and after a reinsert
**[V, owner's board, 2026-12-04]**. In `drivers/mmc/mmc.c`, `sd_send_op_cond()` sets `OCR_S18R`, the card
accepts, and `mmc_switch_voltage()` fails, because no `vqmmc` regulator moves the board's SD level
shifter. The fallback `mmc_power_cycle()` does nothing without a `vmmc`, so the card stays in the
half-done CMD11 state with DAT[3:0] held low (SRS09 `0x010700f0`), and the 3.3 V retry times out. The
factory SPL never asks for UHS and reads the card. Another card (ASTC 32 GB) tolerated the failed
switch and ran "UHS SDR50"; #318's 10/10 boots (UHS SDR50, 2026-11-24) were on such a card. With the
mask above, the SanDisk runs SD High Speed at 50 MHz: the Menu core reads at 17.7 MiB/s.

**Earlier evidence.** Before the caps mask and PHY changes, SD failed on about 2 of 5 cold boots on
#318's board ("No partition table", `-110` on voltage select, "no tuning point found").

**What Terasic's own board support does** (public branch `de25-nano-v2025.01`,
`socfpga_agilex5_de25_nano-u-boot.dtsi`): `bus-width = <4>; sd-uhs-sdr50; cap-mmc-highspeed;`, the
dev kit's PHY values unchanged and **no vmmc/vqmmc regulator**. The tester's factory itb runs SDR50
on 10 of 10 boots like that, on a card that tolerates a failed 1.8 V switch. We copied
`sd-uhs-sdr50` until 2026-12-04, when it wedged a SanDisk card (above). No regulator phandles are
declared. Altera's DE25 tree puts `vqmmc` on `<&portb 3>`; it has not been run on our board.

**`sdhci-caps-mask` is a u64, so the first cell is CAPS1.** U-Boot (`sdhci.c:871-876`) and Linux
(`sdhci_read_caps`) both read the property with `*_read_u64` and apply `lower_32_bits` to
`SDHCI_CAPABILITIES` and `upper_32_bits` to `SDHCI_CAPABILITIES_1`. The binding is `uint64`, and
socdk writes `<0x00002000 0x0000ff00>` in that order. A mask `<0x00000000 0x00200000>` hides high
speed (CAPS0 bit 21) but leaves CAPS1's UHS bits (`SDHCI_SUPPORT_SDR50/SDR104/DDR50` = bits 0-2)
visible. With `MMC_UHS_SUPPORT=y`, U-Boot then attempts SDR104 tuning, which fails with "no tuning
point found" and leaves the link broken; that was the most likely cause of the flaky boots. The
shipped mask hides all three UHS bits. PR #319's alternative (patching `sdhci.c` to
read the cells the other way round) is not taken: it would make U-Boot disagree with Linux and with
every other board's device tree.

**PHY values.** `drivers/mmc/sdhci-cadence6.c` (selected by `altr,agilex5-sd6hc`) programs the PHY
and HRS09/10/16/07 from the per-mode `cdns,*` properties, at probe and on every mode change. Its
built-in defaults are a fallback, not a validated configuration (`sdhci-cadence6.c:75-135`). socdk's
values are the only Agilex 5 SD timings anyone has run on silicon, and they transfer because they
are controller delays, not board wiring: `0x780001`, `0x81a40040`, `0x10000001`, `hrs16 = 0x101`,
`hrs07 = 0xA0001` (`socfpga_agilex5_socdk-u-boot.dtsi:122-134`). SDR50 reads the `emmc_sdr` table
(`sdhci_cdns6_phy_adj`). That table's defaults failed 4-bit reads on the tester's board, and the
`sd-hs` values copied into it passed. socdk also carries its own SDR50 stanza (`0x780004`,
`0x80a40040`, `0x4000004`, `0x38000001`, hrs09 `0xf1c1800c`, hrs10 `0x20000`, hrs16 `0x101`, hrs07
`0x90005`). It has not been run on a DE25. None of the SDR50 values are read today: the shipped caps
mask offers no UHS mode, so the card runs on the `sd-hs` table.

**No ComboPHY driver.** Terasic's tree has a separate `cdns,combophy` node next to a `cdns,sd4hc`
controller (`drivers/phy/cadence/phy-cadence-combophy.c`). Mainline's `sdhci-cadence6.c` writes the
same registers, and the ComboPHY reset is the `combophy` entry of `&mmc`'s `resets`
(`socfpga_agilex5-u-boot.dtsi:700-703`). The one behaviour mainline lacks is the vendor's reset
*pulse*; patch `0002` (§8) adds it.

**The reset manager offset `0x24` is correct.** `reset_manager_soc64.h` puts HDSKREQ at `0x14`,
HDSKACK at `0x18`, PER0MODRST at `0x24` and PER1MODRST at `0x28`. With `altr,modrst-offset = <0x24>`,
bank 0 is PER0MODRST and bank 1 is PER1MODRST. An offset of `0x14` aims writes at the handshake
registers, which stopped the SP timer in the tester's experiment.

**The timers.** `timer0..3` are enabled with `bootph-all` as mainline's socdk does
(`socfpga_agilex5_socdk.dts:114-129`, `-u-boot.dtsi:167-181`). They are disabled in the SoC dtsi,
and the defconfig selects `DESIGNWARE_APB_TIMER`.

**Linux after an SDR50 U-Boot.** The tester's kernel (7.4-rc3, our unchanged board DTS) mounted the
root filesystem from the card U-Boot had left in SDR50. Linux 7.4's SD6HC driver programs the PHY
itself, so the two stages do not have to end in the same mode. Linux runs SD high speed at 50 MHz
on its own timings (`de25-dts-rationale.md` §2.8).

**If the card misbehaves:**
- "no tuning point found": the caps mask is not hiding a UHS mode.
- `Retrieving file: /Image` or a `load` stalling, or CRC errors: the `sd-hs` PHY values.
- `-110` on voltage select on every boot: a UHS mode is offered and the card took the 1.8 V switch
  (above). Only a power cycle frees the card. Otherwise, controller state: check that patch `0002` applied.
- Rollback below high speed: drop `cap-sd-highspeed` and set `max-frequency = <25000000>`, which is
  4-bit default speed.
- `dd if=/dev/mmcblk0 of=/dev/null bs=1M` under Linux is the independent check of the card.

**Deliberate omissions:** no `&nand`; no `&gmac0`/PHY (U-Boot does not need ethernet, and the DE25's
PHY address in U-Boot terms is unverified); no watchdogs, i2c, i3c, usb, spi0/spi1.

**`socfpga_agilex5_de25nano-u-boot.dtsi` must `#include "socfpga_agilex5-u-boot.dtsi"`.** That pulls
in `socfpga_soc64_fit-u-boot.dtsi`, the binman description that *is* `u-boot.itb`; without it the
build produces a working U-Boot binary and **no FIT at all** **[V]**. Every label that file
references (`clkmgr`, `i2c0-3`, `mmc`, `porta`, `portb`, `qspi`, `rst`, `sdr`, `sysmgr`, `uart0`,
`watchdog0`) is defined in the SoC `.dtsi`, so a minimal board file is enough **[V]**.

It does **not** carry socdk's `u-boot,spl-boot-order`: that property is read by `board_boot_order()`
in SPL, our SPL never runs, and the boot order is fixed by the SPL in the flash. The factory one's is
`"/soc/mmc0@10808000", "/soc/spi@108d2000/flash@0", "/soc/nand@10b80000", "/memory"`
**[V `de25-boot-chain.md` §2]**.

---

## 5b. What the build produces

`make de25` delivers, in `output-de25/images/`: `u-boot.itb` (about 0.7 MB, binman), `bl31.bin`
(about 53 KB, TF-A `PLAT=agilex5`), the kernel `Image`, `socfpga_agilex5_de25nano.dtb` and the
rootfs. Exact sizes and hashes move with every commit and are not recorded here.

**Reproducibility.** The FIT's `Created:` timestamp is `SOURCE_DATE_EPOCH` from `BR2_REPRODUCIBLE=y`,
not wall-clock. Repeated builds in one tree give byte-identical artifacts, and three from-scratch
`make O=<dir> mister_de25nano_defconfig && make O=<dir> uboot` builds at one commit, one into a path
25 characters deeper, gave one `u-boot.itb` and one `bl31.bin`: the build path does not reach either
artifact **[V at U-Boot 2026.07 and TF-A v2.15.0 (DU3)]**. On 2026.10 and v2.16.0 it has not been
re-measured **[U: rerun the recipe]**.

The one input that moves the FIT is the **Buildroot version string baked into the cross compiler**.
It tracks this repository's `git describe`, not the tree, the clock or the path. Two commits apart,
the FITs differed in exactly 12 bytes **[V, `cmp -l`]**: 8 ASCII bytes of the abbreviated commit hash
inside the compiler banner (`…gcc.br_real (Buildroot v2026.09.11-beta-31-g933a2d2-dirty) 15.3.0`),
which U-Boot records verbatim as `CC_VERSION_STRING`, plus the 4-byte crc32 of the `uboot` FIT node
that covers them. `bl31.bin` was identical across those commits: TF-A does not record the compiler
banner. The chain is `work/buildroot/support/scripts/setlocalversion` (which, because
`work/buildroot` has no `.git` of its own, reports this repo's describe) → `BR2_VERSION_FULL` → gcc's
`--with-pkgversion` (`package/gcc/gcc.mk:78`) → U-Boot's `filechk_version.h` **[V]**.

So the FIT is reproducible **per commit**, and a published `u-boot.itb` hash is only meaningful
beside the commit that produced it. Method for the release lane (kept local; no DE25 leg is in
`reproducibility.yml`, to save Actions minutes): build two `O=` trees off one commit, then
`sha256sum images/u-boot.itb images/bl31.bin`. On a mismatch, `cmp -l` the two FITs, `dumpimage -l`
both, and `dumpimage -T flat_dt -p 0 -o <out>` the `uboot` payload out of each. A delta confined to
the compiler banner and the one crc32 that covers it is the toolchain's version stamp and nothing
else. The boot contract is unaffected: load addresses, config node, crc32-only signature and DTB are
what the checker asserts, not the hash.

Buildroot never removes a stale artifact from `images/`, and nothing in the build detects one: a
stale `*.dtb` there looks current to the Makefile's glob and could be copied onto a card. A guard is
**[P]**.

### 5b.1 Two build-cost facts

- **`BR2_TARGET_UBOOT_USE_BINMAN=y` drags in a Rust toolchain.** It selects `host-python-jsonschema`,
  which needs `host-python-rpds-py`, a Rust extension, which needs `host-rust-bin`. On a cold host
  tree that is the longest step of the DE25 build and it looks nothing like a bootloader **[V]**.
- **`BR2_PACKAGE_HOST_UBOOT_TOOLS_FIT_SUPPORT` is not `default y`, and without it `dumpimage` is
  silent.** `dumpimage -l u-boot.itb` then prints nothing and exits **0**, a verification step that
  never checks anything. The symbol is set in the defconfig with a comment saying why **[V]**.

---

## 6. The FIT — checked against the factory SPL contract

### 6.1 What `dumpimage` says

The shape (`dumpimage -l`; data sizes and crc32 values vary per build **[V]**):

```
FIT description: FIT with firmware and bootloader
Created:         <SOURCE_DATE_EPOCH>
 Image 0 (uboot)
  Description:  U-Boot SoC64
  Type:         Standalone Program
  Compression:  uncompressed
  Architecture: AArch64
  Load Address: 0x80200000
  Entry Point:  unavailable
  Hash algo:    crc32
 Image 1 (atf)
  Description:  ARM Trusted Firmware
  Type:         Firmware
  Compression:  uncompressed
  Architecture: AArch64
  OS:           ARM Trusted Firmware
  Load Address: 0x80000000
  Hash algo:    crc32
 Image 2 (fdt-0)
  Description:  socfpga_agilex5_de25nano
  Type:         Flat Device Tree
  Compression:  uncompressed
  Architecture: Unknown Architecture
  Hash algo:    crc32
 Default Configuration: 'board-0'
 Configuration 0 (board-0)
  Description:  board_0
  Kernel:       unavailable
  Firmware:     atf
  FDT:          fdt-0
  Loadables:    uboot
  Sign algo:    crc32:dev
  Sign value:   unavailable
  Timestamp:    unavailable
```

### 6.2 Contract check, term by term

| Contract term | Required | Observed | |
|---|---|---|---|
| image `uboot` | `u-boot-nodtb.bin`, `type=standalone`, `arch=arm64`, `load = 0x80200000` (`CONFIG_TEXT_BASE`) | Standalone Program, AArch64, `0x80200000` | **[V]** |
| image `atf` | `bl31.bin`, `type=firmware`, `os=arm-trusted-firmware`, `load = entry = 0x80000000` | Firmware, OS "ARM Trusted Firmware", load `0x80000000`, `entry = <0x80000000>` read from the decompiled FIT (`dumpimage -l` does not print `entry` for a firmware image) | **[V]** |
| image `fdt-0` | `u-boot.dtb`, description renamed per board | Flat Device Tree, description `socfpga_agilex5_de25nano` | **[V]** |
| config `board-0` | `default`; `firmware="atf" loadables="uboot" fdt="fdt-0"` | exactly that | **[V]** |
| signature | `algo = "crc32"`, no keys | `Sign algo: crc32:dev`, `Sign value: unavailable`; no rsa anywhere in the file | **[V]** |

The decompiled FIT (`dtc -I dtb -O dts`) contains **zero** occurrences of `rsa`, `required` or
`sha*` (`grep -icE 'rsa|required|sha[0-9]'` → `0`) **[V]**. The only integrity material is three
`hash { algo = "crc32"; ... }` nodes and one
`signature { algo = "crc32"; key-name-hint = "dev"; sign-images = "atf","uboot","fdt-0"; }`.

The signature term is the one that could strand every board. The factory SPL is built with
`CONFIG_SPL_FIT_SIGNATURE=y` **[V `de25-boot-chain.md` §8.3]**, but the DTB carved from Terasic's
published SPL carries **no `/signature` node and no keys** **[V]**, so
`fit_config_verify_required_sigs()` finds nothing required and an unsigned FIT is accepted. A
key-requiring FIT would fail on every board.

`board_fit_config_name_match()` matches each configuration node's **`description`** (`"board_%u"`
from `socfpga_get_board_id()`), and `fit_find_config_node()` falls back to `/configurations/default`
when nothing matches, so a **single-config FIT boots correctly regardless of board ID** **[V
`de25-implementation-path.md` §6.1]**. We leave `board-0`'s description at upstream's `board_0`.

### 6.3 Address map — does anything collide?

The SPL stages the whole FIT at `CONFIG_SPL_LOAD_FIT_ADDRESS = 0x82000000` and then copies each
image to its `load` address **[V]**.

| Region | Range | Size |
|---|---|---|
| BL31 (`atf`, load = entry) | `0x8000_0000` → | about 53 KB (`0xD038` at v2.15.0) |
| BL31 limit (TF-A `socfpga_plat_def.h:150`) | `0x8200_0000` | — |
| U-Boot proper (`uboot`, load) | `0x8020_0000` → | about 650 KB |
| FIT staging (SPL load address) | `0x8200_0000` → | about 0.7 MB total |
| DRAM (declared) | `0x8000_0000` – `0xBFFF_FFFF` | 1 GiB |

**No collision [V]:** BL31 ends far below `0x8020_0000`; U-Boot proper ends far below `0x8200_0000`;
the staged FIT starts at `0x8200_0000`, above both; U-Boot relocates itself to the top of DRAM
immediately afterwards. TF-A's `BL31_LIMIT` is exactly the FIT staging base, so the two never overlap
even in principle.

The runtime kernel addresses are above all of it: `kernel_addr_r=0x82000000`,
`fdt_addr_r=0x86000000`, `scriptaddr=0x81000000` **[V, built default environment]**. By the time
U-Boot proper loads a kernel there, the FIT staging copy is dead.

**Where `booti` moves the kernel's DTB, and why `fdt_high` is set.** `boot_relocate_fdt()` copies
the DTB from `fdt_addr_r` to an allocation taken from the top down. The factory 2025.01 U-Boot,
booting the reference DE25 tree, put it at `0xBEAD_4000`, which would be inside our
`mister-core@b0000000` reservation, where a core's DMA would overwrite it. Another DE25 MiSTer port
hit the same thing and fixed it with `fdt_high`. From the source we expected to need no `fdt_high`:
in v2026.07 the booti path (`boot/bootm.c:1043`) first calls `boot_fdt_add_mem_rsv_regions()` on the
kernel DTB, which makes every no-map `/reserved-memory` node an `LMB_NOMAP` reservation
(`boot/image-fdt.c:119-137`). **The board says otherwise [V, owner's board, 2026-12-04]:** 2026.07
and 2026.10 both put it at `0xBEB2_E000`, inside `mister-core@b0000000`. The Menu core's DDR clear
then zeroed part of it while Linux still read property values from it, and `de25-fpga-load` found no
FPGA manager (its `compatible` read as zeros). So `CONFIG_PREBOOT` now starts with `setenv fdt_high
0x9d000000`, and the DTB lands at `0x9CFF_6000`. Add `initrd_high` the same way if an initrd is ever
added.

**U-Boot proper itself sits inside the FPGA's reservation.** After relocation, U-Boot runs from the
top of DRAM, which is inside `mister-core@b0000000`. That is harmless as long as nothing in the
fabric writes DRAM while U-Boot runs. **The Menu core does write [V, owner's board, 2026-12-04]:** the
DTB corruption above shows it writing `mister-core` after its release (§15 step 6). A board left at the
U-Boot prompt after a core load froze about 2 to 4 minutes later, consistent with that write reaching
U-Boot. A normal boot reaches Linux within seconds and is not affected. **So at the prompt, boot soon
after a core load.** Moving U-Boot out of the range (`CONFIG_SYS_MEM_TOP_HIDE` or a lower `ram_top`) is
open.

---

## 7. QSPI-write audit

The standard is [`de25-boot-chain.md`](de25-boot-chain.md) §7, rows 1, 5, 10, 11, 12. Values are
read from the **resolved** `output-de25/build/uboot-2026.10/.config` (2026-12-23), not from the
fragment: the fragment is a request and kconfig is the answer.

**Read "off" precisely.** The driver and the SPI-NOR stack are in the build for `qspiread` (§4.3), so
most of the writers below are real choices that the fragment turns off, not symbols kconfig dropped.
A few are absent because what they depend on is off (`ENV_IS_IN_UBI`, `CMD_UBIFS`,
`ENV_IS_IN_NAND`). Either way the build audit refuses the symbol if it ever comes back.

```
$ grep -E 'CONFIG_ENV_IS_IN|CONFIG_SPL=|CONFIG_CMD_(UBI|SF|SPI|SOCFPGA)|CONFIG_MTD=|CONFIG_DM_MTD|CONFIG_CADENCE_QSPI' \
      output-de25/build/uboot-2026.10/.config
CONFIG_CMD_SOCFPGA_SDMFLASH=y
CONFIG_CMD_SOCFPGA_QSPIREAD=y
CONFIG_SPL=y
# CONFIG_CMD_SF is not set
# CONFIG_CMD_SPI is not set
# CONFIG_CMD_UBI is not set
# CONFIG_ENV_IS_IN_EEPROM is not set
CONFIG_ENV_IS_IN_FAT=y
# CONFIG_ENV_IS_IN_EXT4 is not set
# CONFIG_ENV_IS_IN_FLASH is not set
# CONFIG_ENV_IS_IN_MMC is not set
# CONFIG_ENV_IS_IN_NVRAM is not set
# CONFIG_ENV_IS_IN_REMOTE is not set
# CONFIG_ENV_IS_IN_SPI_FLASH is not set
# CONFIG_ENV_IS_IN_MTD is not set
CONFIG_MTD=y
# CONFIG_DM_MTD is not set
CONFIG_CADENCE_QSPI=y
```

`CONFIG_ENV_IS_IN_UBI` does not appear because it no longer exists in the config.

| Symbol | State | Can it write QSPI? | Verdict |
|---|---|---|---|
| `CONFIG_ENV_IS_IN_UBI` | **off** | **Yes, on LOAD, with no user action.** `env_ubi_load()` → `ubi_part()` → UBI attach on a blank MTD → `create_vtbl()` writes a layout volume | closed. Mandatory guard |
| `CONFIG_ENV_IS_IN_SPI_FLASH` | **off** | Yes: the environment would live in the QSPI | closed |
| `CONFIG_ENV_IS_IN_NAND` / `_MMC` | **off** | no (wrong media) | stated so a default flip cannot re-open them silently |
| `CONFIG_ENV_IS_IN_FAT` | **on**, `"0:1"` | no, SD only | the only env location |
| `CONFIG_CADENCE_QSPI` | **on** (since 2026-12-04) | **Yes: the only controller driver that reaches the flash** | read-only: its one caller is `qspiread` (patch `0004`). Lock 1, opened |
| `CONFIG_DM_SPI_FLASH` / `CONFIG_SPI_FLASH` / `CONFIG_MTD` | **on** | yes, via `sf`/`mtd`, both off | read-only. Lock 2, opened; the SPI flash menu sits inside `if MTD` |
| `CONFIG_SPI_FLASH_UNLOCK_ALL` / `_LOCK` | **off** | **Yes: `UNLOCK_ALL` (default y) writes status register 0 at probe on this Micron part** | closed; the audit refuses it |
| `CONFIG_CMD_SPI` (`sspi`) | **off** | **Yes: raw SPI bytes on any bus, the QSPI included** (write-enable plus page program) | closed; the audit refuses it |
| `CONFIG_CMD_SOCFPGA_QSPIREAD` | **on** | no: one verb, read | the §15 hash check's fallback |
| `CONFIG_SPI_FLASH_MTD` | **off** | yes | closed |
| `CONFIG_SPI_FLASH_STMICRO` / `_SPANSION` | STMICRO **on**, SPANSION off | the actual `MT25QU128` chip driver | needed by the read |
| `CONFIG_CMD_SF` | **off** | **Yes: `sf erase` / `sf write`.** It is `default y if DM_SPI_FLASH`, so **on** in the stock config | closed. Lock 3 |
| `CONFIG_CMD_SF_TEST` | **off** | yes; its help says "The test is destructive" | closed |
| `CONFIG_CMD_MTD` | **off** | **Yes: `mtd erase` / `mtd write`.** On in the stock config | closed |
| `CONFIG_CMD_MTDPARTS` | **off** | indirectly | closed |
| `CONFIG_CMD_UBI` | **off** | **Yes: `ubi part` auto-formats a blank MTD.** On in the stock config | closed |
| `CONFIG_CMD_UBIFS` | **off** | yes | closed |
| `CONFIG_DM_MTD` / `CONFIG_MTD_UBI` | **off** | the layers the above sit on | closed |
| `CONFIG_MTD_RAW_NAND` / `CONFIG_CMD_NAND` | **off** | no (no NAND on this board) | closed anyway |
| `CONFIG_SPL_SPI_LOAD`, `SPL_SPI_FLASH_MTD`, `SPL_DM_SPI_FLASH`, `SPL_MTD` | **off** | our SPL never runs, so inert either way | closed for tidiness |
| **`bootcmd_qspi`** (default env) | **absent** | **Yes, and this is the sharpest finding.** The stock `BOOTENV_DEV_QSPI` body in `include/configs/socfpga_soc64_common.h` is `"ubi detach; sf probe && … env select UBI; saveenv && ubi part root && …"`: a QSPI write *inside the default boot command*, reached by falling through `distro_bootcmd`. It is gated on `IS_ENABLED(CONFIG_CMD_SF)`, so turning `CMD_SF` off deletes the boot target **and** the env string | closed **[V, `boot_targets=mmc0` in the built default env]** |
| **`bootcmd_nand`** (default env) | **absent** | same shape, `env select UBI; saveenv; ubi part root` | closed (gated on `CMD_NAND`) |
| `linux_qspi_enable` (default env) | **present** | `board_prep_linux()` in `arch/arm/mach-socfpga/board.c:194-197` runs `run_command(env_get("linux_qspi_enable"), 0)` on every FIT-kernel boot, under `if (use_fit && IS_ENABLED(CONFIG_CADENCE_QSPI))`. `CADENCE_QSPI` is on since 2026-12-04, so that gate is open. PREBOOT deletes the variable (`setenv linux_qspi_enable`), and its body starts `if sf probe`, which is not a command here. We also boot via extlinux, not a FIT kernel (the weakest of the three arguments) | **inert: deleted by PREBOOT, and `sf` is absent** |
| `CONFIG_QSPI_BOOT` | **on** (inherited) | no. A `boot/Kconfig` media choice consumed only by NXP Layerscape and i.MX code **[V, tree-wide grep]** | **inert, argued** |
| `CONFIG_SPI` / `CONFIG_DESIGNWARE_SPI` | **on** | no. A different controller (spi0/spi1 general-purpose pins), not the Cadence QSPI block behind the SDM | **inert, argued** |
| RSU (`cmd/rsu.c`, `CONFIG_CMD_RSU`) | **does not exist** in mainline v2026.07 | — | not applicable **[V]** |
| `CONFIG_SOCFPGA_SECURE_VAB_AUTH` | **off** | no | — |
| `CONFIG_BLOBLIST` | **off** | not QSPI, but it declared `0x7E000..0x7EFFF`, which covers TF-A's `PLAT_CPUID_RELEASE` and `PLAT_SEC_ENTRY` | closed. §4.4b |
| **`CONFIG_CMD_SOCFPGA_SDMFLASH`** (`sdmflash`) | **on** | **Yes, by design.** It writes through the SDM's mailbox (BL31 SiP calls), not through a QSPI driver. The only caller is the preboot line | **the one exception.** Pinned by the `MISTER_DE25_QSPI_PREBOOT` audit; §14 |
| `CONFIG_CMD_SMC` (`smc`) | **on** *(2026-12-03)* | By hand only: a raw SiP call from the prompt can relay any SDM command, the flash commands included. No script calls it | bench tool for ADR 0035 gate B8; `post-image.sh` refuses a shipped script that calls `smc`; §8 |

**The device tree is no longer a lock.** Until 2026-12-04 our U-Boot device tree left the QSPI node
disabled. It is enabled now, for `qspiread` (§5). What keeps writes out is that no command, environment
backend or script in the build calls the driver's erase or write.

**The lock outside U-Boot:** a Linux-side `fw_setenv` with an `fw_env.config` naming an MTD device
bypasses everything above. `external.mk` and `ci-tests.sh` check that no such tool ships
(`de25-boot-chain.md` §5).

**The build audit** is `MISTER_UBOOT_DE25_QSPI_AUDIT` in `external.mk`, a U-Boot post-build hook that
is inert on the DE10 tree. It checks three things, and the build fails on any:
1. The **fragment** asks for none of the audited symbols. A request is a defect even when kconfig
   drops it for unmet dependencies, because the resolved config would then look clean while the file
   still asks to re-open the hazard.
2. The **resolved `.config`** has none of them (the DFU, fastboot and EFI-capsule symbols are on
   the list too), and has `CONFIG_ENV_IS_IN_FAT=y`.
3. The built **`u-boot.itb`**, by `strings`, carries no QSPI command string except the one documented
   `linux_qspi_enable` line, and a bare `mtdparts=` (the MTD core's prefix parser). When `sdmflash`
   is compiled in, `CONFIG_PREBOOT` must be exactly the pinned line `MISTER_DE25_QSPI_PREBOOT`.

---

## 8. The carried patches — five U-Boot, four TF-A

### U-Boot `0001`: guard `mtdids`/`mtdparts` in the env

*(2026-12-23: `CONFIG_MTD` is on again since 2026-12-04, for `0004`'s read path. Whether this patch
is still needed has not been tried.)*

`board/mister/de25nano/patches/uboot/0001-configs-socfpga_soc64-guard-mtdids-mtdparts-env.patch`.
Turning MTD off breaks the build:

```
include/configs/socfpga_soc64_common.h:133:19: error: expected '}' before 'CONFIG_MTDIDS_DEFAULT'
```

`CFG_EXTRA_ENV_SETTINGS` references `CONFIG_MTDIDS_DEFAULT` and `CONFIG_MTDPARTS_DEFAULT`
unconditionally in **all three** of its variants, and those symbols are
`depends on MTD || SPI_FLASH` (`cmd/Kconfig`) **[V]**, so they do not exist once a board compiles the
flash stack out. The patch wraps the two lines in a macro that expands to nothing when neither symbol
is defined. No functional change for any board that has MTD or SPI_FLASH; upstreamable, not
submitted. `mtdids` and `mtdparts` are absent from our environment because of it.

The alternative, zero patches, is `CONFIG_MTD=y` with no MTD device driver and no command that can
reach one: MTD would register zero devices and be inert. That is a weaker row in §7 than "absent from
the binary", and the consequence class here is brick-with-JTAG-recovery, so the patch is kept
(§13 item 1).

### U-Boot `0002`: pulse the SD resets in probe

`patches/uboot/0002-mmc-sdhci-cadence-pulse-resets-in-probe.patch`. In `sdhci_cdns_probe()`, the bulk
resets are asserted, held for 10 µs and then released; mainline only released them. On Agilex 5 those
resets are `combophy`, `sdmmc-ocp` and `sdhc-reset`, which land on real PER0MODRST bits at offset
`0x24` (§5.1). The SPL has already used this controller to load `u-boot.itb`, and a release of resets
that are already released does nothing. Terasic's tree pulses the SDMMC reset in the same place. This
is a precaution against the #318 symptoms not explained by the caps mask (`-110` on voltage select).
Drop it if a DE25 boots reliably without it.

- **Verified by:** a standalone cross build of 2026.07 + `0001` + `0002` (proper and SPL, no
  warnings), and the DTB checked with `fdtget`: three resets, offset `0x24`, caps mask CAPS0
  `0x00200000` / CAPS1 `0x6`, timers okay **[S]**. The #318 retest (10/10 boots) ran with it
  **[V]**.
- **Upstreamable**, not submitted.

### U-Boot `0003`: `sdmflash`

`0003-arm-socfpga-sdmflash-command.patch` adds `sdmflash` (`CONFIG_CMD_SOCFPGA_SDMFLASH`): info, read,
erase in 64 KiB units, write in 4 KiB chunks, close, range-checked against the 16 MiB flash, through
TF-A's asynchronous calls (§14), plus the HPS LED and the halts the update script ends on. It is a
port of jclark/de25-nano-debian's command (MIT; the licence is in the patch header) onto mainline
v2026.07. Neither mainline U-Boot nor Altera's fork has an equivalent: the fork's RSU code writes
through `spi_flash_*`, which needs the flash handed to the HPS, and the factory image keeps it with
the SDM. The same command reads the flash for the pairing check in §15 (`sdmflash read`, read only).

`sdmflash reconfig <flash offset>` *(2026-12-03)* asks the SDM to load the whole chip again from
the flash, as at power-on: mailbox command `RSU_IMAGE_UPDATE` (0x5C) through TF-A's synchronous
`INTEL_SIP_SMC_MBOX_SEND_CMD`. It writes nothing. It returns only if the SDM did not act. `flash.scr`
ends in it, after the verify (§14 step 7); ADR 0035 gate B8 is where it gets proven. `CONFIG_CMD_SMC` is on for the same bench work: a raw SiP call from the
prompt, to read the firmware version and the RSU status. With it a person at the prompt can send
the SDM any command BL31 relays, the flash commands included, so it is a second by-hand route to
the flash. It adds no exposure, because whoever can type at this prompt, or write the card, already
controls U-Boot itself. `post-image.sh` refuses a shipped script that calls `smc`.

### U-Boot `0004`: `qspiread`

`0004-arm-socfpga-qspiread-command.patch` adds a read of the flash through the HPS's own QSPI
controller (`CONFIG_CMD_SOCFPGA_QSPIREAD`). When the image in the flash gives the flash to the HPS,
the SDM refuses `sdmflash`'s reads. The stock command for that path, `sf`, also erases and writes;
`qspiread` has no other verb.

### U-Boot `0005`: the MAC address

`0005-arm-socfpga-chip-id-mac-address.patch` (`CONFIG_SOCFPGA_CHIPID_ETHADDR`) sets `ethaddr` from a hash of the FPGA's
chip ID, unless one is set already. §16 has the detail and the test.

### TF-A: v2.16.0 and its fill-ins

BL31's boot and crash consoles go to UART1, the header UART (§2), through the build option
`SOCFPGA_UART_CONFIG=1`, set in the defconfig; no patch is needed.

v2.16.0 includes upstream commit `9578fa2d` ("synchronize mailbox CIN update with doorbell"): a
mailbox command longer than the 32-word FIFO has its write pointer published before each doorbell.
`sdmflash`'s 1,026-word writes are such commands (§14).

v2.16.0 builds libfdt and zlib from git submodules (`contrib/dtc`, `contrib/zlib`), which Buildroot's
git tarball leaves out (`git archive` packs no submodule content). `external.mk` fills them:
- dtc from kernel.org's `dtc-1.8.1.tar.xz`, the exact release the submodule pins (tag `b9ba3602` →
  commit `8f48565e`), hashed in `arm-trusted-firmware.hash` from kernel.org's `sha256sums.asc`.
  Buildroot 2026.11-rc3's own dtc is 1.7.2, older than the pin.
- zlib from Buildroot's `libzlib` source (1.4; TF-A pins 1.3.2), via
  `ARM_TRUSTED_FIRMWARE_PATCH_DEPENDENCIES` as qt5webengine does, so Buildroot's own `libzlib.hash`
  checks it. zlib reaches only BL2, which we build and do not ship: `bl31.elf` has no zlib symbol,
  and `bl31.bin` was identical with either version.

Buildroot 2026.11-rc3 still tops out at TF-A v2.12, so this pin and these two stay until a Buildroot
release carries TF-A ≥ v2.16 with its submodules.

### TF-A `0002`: the FPGA config address contract

`patches/arm-trusted-firmware/0002-plat-intel-agilex5-fpga-config-address-contract.patch` (the number
is kept because docs cite it). It lets a vanilla kernel program the fabric (ADR 0034). One file,
`plat/intel/soc/common/socfpga_sip_svc.c`, Agilex 5 only:

| Change | Why |
|---|---|
| `FPGA_CONFIG_WRITE` also accepts a buffer inside the window `FPGA_CONFIG_GET_MEM` advertises | Stock BL31 rejects every address below `0x82000000`, which is that whole window. A mainline kernel allocates only from it |
| `FPGA_CONFIG_COMPLETED_WRITE` returns the address the caller submitted | Stock BL31 returns it with `0x80000000` subtracted. A mainline kernel matches completions by exact address |
| …unless a caller has requested SDM-remapper bypass | Vendor kernels and Linux v7.4's `intel,agilex5-svc` path submit `IOVA + 0x80000000` and expect the IOVA back. They always request bypass first, so the value they get back is the stock one. The request is remembered until reset. One thing changes for them: a submission inside the advertised window is now accepted where stock rejected it, which is harmless ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §4.1) |

What the SDM is told does not change: BL31 still rebases the address and programs the remapper as
before. The trace is in [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §3.2 and the
decision in [ADR 0034](decisions/0034-de25-fpga-service-path.md).

- **Verified by:** a BL31 build for `agilex5` with zero warnings, a build for `agilex` to show the
  shared file still compiles there, and a host-side harness driving the three patched functions
  through the mainline, vendor and out-of-range cases **[S]**. The tester confirmed on 2026-12-01
  that the BL31 in their loads carried it **[V]**.
- **Known and left alone:** `intel_fpga_config_start()` calls the remapper helper with a zero
  argument, which makes BL31 read-modify-write the word at physical address 0. That is stock
  behaviour, outside what this patch needs, and reported in
  [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §3.2.
- **Upstreamable**, not submitted. Sending it is the owner's call.

### TF-A `0003`: sensor requests and core loads

`patches/arm-trusted-firmware/0003-plat-intel-mailbox-sensor-requests-and-core-loads.patch`. The SDM mailbox
serves the sensors, the QSPI commands and core loads. The patch's header lists the six faults it fixes; the effect
is in [`de25-kernel-config.md`](de25-kernel-config.md) §4.1. The out-of-bounds fix and the idea of asking
again when the SDM refuses a load come from Ruben Aparicio (@raparici).

- **For `sdmflash`:** a job still running now reads 3 (`NO_RESPONSE`), not 4. The command polls on any value but 0.
- **Verified by:** the patched functions against a simulated SDM, and the bench test in §4.1 there.

### TF-A `0004`: keep the SDM supplied with data

`patches/arm-trusted-firmware/0004-plat-intel-fpga-config-keep-the-SDM-supplied.patch`. The SDM stops for good if the
second block of a core arrives after it has finished the first. BL31 now sends the first blocks together, cancels a
load that makes no progress for 4 s, and refuses blocks for a load that has failed. The cause, the measurements and
the tests are in [`de25-cpu-clocks.md`](de25-cpu-clocks.md) §4. Upstreamable, not submitted.

### TF-A `0005`: the rated clocks

`patches/arm-trusted-firmware/0005-plat-intel-agilex5-rated-clocks.patch`, by Ruben Aparicio (@raparici). BL31 reprograms
both HPS PLLs once, before U-Boot runs, so that Linux can use the rated CPU speeds
([`de25-cpu-clocks.md`](de25-cpu-clocks.md) §1, setup 2).

**`fpga load` at the prompt.** U-Boot's own FPGA load sends the same SMCs with a raw DDR address and
is unaffected by either mismatch as long as the image is loaded at or above `0x82000000` and below
`0xA0000000` (the SDM addresses 29 bits past the DDR base). `CMD_FPGA` is in our build and is the
path of §15. A load the SDM refuses through U-Boot returns an error; the same refusal through
Linux's service layer hangs it (`de25-fpga-reconfig.md`).

---

## 9. Boot flow

```
power-on
  -> SDM (hard microcontroller) reads QSPI
     -> phase-1 HPS bitstream: pinmux + DDR handoff + the FSBL
        -> SPL (factory Terasic U-Boot 2025.01; Altera's 26.3 SPL once §14 has run)
           - initialises DDR, prints its "DDR:" lines
           - reads /u-boot.itb from FAT partition 1 of the microSD
             (SPL_FS_LOAD_PAYLOAD_NAME under SPL_LOAD_FIT; boot partition 1)
           - stages the FIT at 0x82000000, copies:
                atf   -> 0x80000000   (and enters it)
                uboot -> 0x80200000
                fdt-0 -> passed to U-Boot as its control DTB
              -> BL31 (TF-A v2.16.0) -> U-Boot proper (v2026.10)   [ours]
                 - console on uart1 @115200 8N1 (serial0)
                 - DRAM from /memory in its own DTB (1 GiB @ 0x80000000)
                 - env from mmc 0:1 /uboot.env  (FAT; absent is fine, see §10)
                 - preboot: de25-qspi/flash.scr (§14), then de25-boot/core.scr (§15)
                 - preboot, last: env import of mmc 0:2 linux/u-boot.txt (ethaddr, v)
                 - bootcmd: load mmc 0:2 linux/Image and linux/socfpga_agilex5_de25nano.dtb
                   -> both loaded (an installed exFAT card):
                      booti with CONFIG_BOOTARGS ${de25_boot} ${v}
                      -> Linux, root=/dev/mmcblk0p2 loop=linux/linux.img
                   -> either missing (install boot, ext4 card, recovery):
                      run distro_bootcmd, boot_targets = "mmc0"
                      -> scans mmc 0, partition 1
                      -> finds /extlinux/extlinux.conf   (prefix "/" is tried first)
                      -> loads /Image and /socfpga_agilex5_de25nano.dtb
                      -> booti with the extlinux "append" line as bootargs
                         -> Linux, root=/dev/mmcblk0p2 loop=linux/linux.img
                 (the kernel pin is in configs/mister_de25nano_defconfig)
```

The exFAT branch dates from 2026-12-17 and mirrors the DE10, whose U-Boot loads `linux/zImage_dtb`
from the data partition. The installer copies `Image` and the DTB from p1 into `linux/`
([`de25-sdcard.md`](de25-sdcard.md) §3), so after the install the exFAT copy boots; updating the
kernel means replacing `/media/fat/linux/Image` and the DTB, in step with `linux.img`'s modules.
p1's copies and `extlinux.conf` remain the install-boot path and the recovery path. Both branches ran on
the owner's board on 2026-12-17 (commit `921fb16`) **[V]**.

### 9.1 The exact environment we ship

Read from the strings of a locally built `u-boot.itb` (U-Boot 2026.10, 2026-12-23) **[V]**, shortened.
`bootcmd`, `bootargs` and `preboot` are the fragment's `CONFIG_BOOTCOMMAND`, `CONFIG_BOOTARGS` and
`CONFIG_PREBOOT`, character for character:

```
preboot=setenv fdt_high 0x9d000000; setenv linux_qspi_enable; ... flash.scr ... core.scr ... linux/u-boot.txt ...
bootcmd=if load mmc 0:2 ${kernel_addr_r} linux/Image && load mmc 0:2 ${fdt_addr_r} linux/socfpga_agilex5_de25nano.dtb; then setenv bootargs ${bootargs} ${de25_boot} ${v}; booti ${kernel_addr_r} - ${fdt_addr_r}; fi; run distro_bootcmd
bootargs=root=/dev/mmcblk0p2 loop=linux/linux.img ro rootwait console=ttyS0,115200 earlycon mem=479M uio_pdrv_genirq.of_id=generic-uio vt.global_cursor_default=0
distro_bootcmd=for target in ${boot_targets}; do run bootcmd_${target}; done
boot_targets=mmc0
bootcmd_mmc0=devnum=0; run mmc_boot
boot_prefixes=/ /boot/
boot_syslinux_conf=extlinux/extlinux.conf
bootdelay=5
kernel_addr_r=0x82000000
fdt_addr_r=0x86000000
scriptaddr=0x81000000
mmcroot=/dev/mmcblk0p2
```

`mtdids` and `mtdparts` are present and empty. `boot_targets` is **`mmc0` and nothing else**: the
`qspi` and `nand` targets are gone with `CMD_SF`/`CMD_NAND`, which deletes `bootcmd_qspi`'s embedded
`saveenv`-into-QSPI (§7). `scan_dev_for_extlinux` tries `${prefix}extlinux/extlinux.conf` with
`boot_prefixes = "/ /boot/"`, so **`/extlinux/extlinux.conf` at the root of partition 1 is found
first** **[V]**.

### 9.2 Card contract

| Item | State | Note |
|---|---|---|
| p1 FAT32, MBR (no GPT), label `DE25BOOT`, type `0x1c` (hidden) | yes | U-Boot reads FAT on an MBR/DOS partition table (`CONFIG_DOS_PARTITION`). The label is not used by U-Boot. `part_dos.c` accepts type `0x1c` like any non-zero type ([`de25-sdcard.md`](de25-sdcard.md) §1) |
| p1 holds `u-boot.itb`, `Image`, `socfpga_agilex5_de25nano.dtb`, `/extlinux/extlinux.conf`, `de25-qspi/`, `de25-boot/` | yes | `/extlinux/...`, **not** `/boot/extlinux/...`; `/` is the first prefix tried. p1 is 63 MiB; the installer payload is on the shipped p2 ([`de25-sdcard.md`](de25-sdcard.md) §1) |
| installed exFAT p2 holds `linux/Image` and `linux/socfpga_agilex5_de25nano.dtb` | yes, written by the installer | what `bootcmd` boots; if either is missing, extlinux on p1 boots instead |
| append `root=/dev/mmcblk0p2 loop=linux/linux.img ro rootwait console=ttyS0,115200 earlycon mem=479M uio_pdrv_genirq.of_id=generic-uio vt.global_cursor_default=0 ${de25_boot}` | yes | extlinux's `append` **replaces** `bootargs` entirely. The exFAT branch of `bootcmd` uses the fragment's `CONFIG_BOOTARGS`, the same line without `${de25_boot}`, and appends `${de25_boot} ${v}`; `post-image.sh` fails the build if the two differ. `${de25_boot}` is expanded by U-Boot (§15). `mem=479M` keeps Linux below the MiSTer windows at `0x9DF0_0000` **[V `post-image.sh`]**. The port keeps the name `eth0` through a udev rule file, as on the DE10 (`docs/wifi-parity.md` §16); until 2026-12-24 `net.ifnames=0` stood here for that. `vt.global_cursor_default=0` hides fbcon's cursor, which otherwise blinks top left in Main's picture (same memory as `fb0`) **[V, owner's board]** |
| SD enumerates as **`mmc 0`** | yes | the board DTS declares `aliases { mmc0 = &mmc; }`; `boot_targets=mmc0`, `bootcmd_mmc0=devnum=0`, `ENV_FAT_DEVICE_AND_PART="0:1"` all agree |
| kernel format | **`Image`**, uncompressed | `BR2_LINUX_KERNEL_IMAGE=y`. Switching to `Image.gz` would change three files at once |
| **MBR boot flag** | on p1 only | `scan_dev_for_boot_part` runs `part list mmc 0 -bootable devplist` and falls back to `devplist=1` only when **nothing** is bootable **[V, built env]**, so the flag *selects* which partition is scanned. `genimage-sdcard.cfg` sets `bootable = "true"` on **p1 only** **[V]**. Rule: p1 bootable or nothing bootable; never p2 |
| `/extlinux/extlinux.conf` content | generated by `post-image.sh` | `timeout 10` / `default de25` / `kernel /Image` / `fdt /socfpga_agilex5_de25nano.dtb` / `append …` as above **[V, read]** |
| `uboot.env` on p1 | **not shipped, and should not be** | §10 |

---

## 10. The environment file — no seed, and the trace that says why

A missing `uboot.env` on p1 is not dangerous once `ENV_IS_IN_UBI` is off **[V, v2026.07]**:

1. `env_fat_load()` (`env/fat.c`) does exactly two things on a missing file: prints
   `Unable to read "uboot.env" from mmc0:1...` and calls `env_set_default(NULL, 0)`, which loads the
   **built-in** environment into RAM. Its only I/O is `file_fat_read`. It returns `-EIO`. **No
   write, anywhere.**
2. `env_load()` (`env/env.c:172`) iterates the linker list. With `ENV_IS_IN_UBI` off there is
   **exactly one** driver compiled in, so there is no second location to fall through to;
   `env/ubi.c` is not in the binary.
3. On total failure `env_load()` sets `best_prio = 0` and `gd->env_load_prio = 0`
   (`env/env.c:222-227`), i.e. FAT. A later `saveenv` prints `Saving Environment to FAT...` and
   **creates** the file on p1.

**Do not ship a seeded `uboot.env`.** A frozen copy on the card silently *overrides* the compiled-in
default environment forever, so a later release's `bootcmd`, `bootargs`, `preboot` or `boot_targets`
change would be ignored on every already-written card. The branch it was meant to guard is not in the
binary. The recipe, if the owner ever overrules this, is `mkenvimage -s 0x2000 -o uboot.env <text>`
(`CONFIG_ENV_SIZE=0x2000`), with `BR2_TARGET_UBOOT_INITIAL_ENV=y` producing the default text.
`mkenvimage` is not built: it needs `BR2_PACKAGE_HOST_UBOOT_TOOLS_ENVIMAGE=y`, deliberately off; only
`FIT_SUPPORT` is on, for `dumpimage`. `scripts/check-sdcard-de25.sh` rejects a `uboot.env` on p1.

---

## 11. First-boot serial expectations

The console is HPS uart1 at 115200 8N1. It comes out of the board's USB-C USB-Blaster socket
([`de25-boot-guide.md`](de25-boot-guide.md) §6).

**Capture the `DDR:` lines.** They come from the SPL's `drivers/ddr/altera/sdram_agilex5.c`, which
derives `hw_size` from `io96b_ctrl->overall_size`, caps the DT-declared size at it, and prints
`DDR: Warning: DRAM size from device tree (...) exceeds the actual hardware capacity(...)` on a
mismatch **[V `de25-dts-rationale.md`, "Memory"]**. They are the authority on a
board's real DRAM size. The owner's board reports 1024 MiB (2026-12-04) **[V]**, as declared. A
`DDR: Warning` means the constant in `board/mister/de25nano/uboot-dts/socfpga_agilex5_de25nano.dts`
(and the matching one in the kernel DTS) is wrong.

Then, in order:

| Expect | Means |
|---|---|
| any output at all | the alias/`stdout-path` pair is right. **Silence here is the failure this board file exists to prevent** |
| **`NOTICE:  BL31: v2.16.0…` lines on the same console** | expected: `SOCFPGA_UART_CONFIG=1` points TF-A's boot and crash consoles at UART1 (`0x10C02100`). **Their absence is a finding** |
| `U-Boot 2026.10 …` banner | the FIT parsed, BL31 ran, BL33 entered: the whole §2 pairing works |
| `DRAM:  1 GiB` | `dram_init()` took the `fdtdec` branch (§4.4). If U-Boot dies before the banner with `Missing SPL hand-off info`, `CONFIG_HANDOFF` came back on |
| `Loading Environment from FAT... ` then `OK` or `Unable to read "uboot.env" from mmc0:1...` | §10. **`Loading Environment from UBI` must NEVER appear.** If it does, stop and do not boot again until the config is fixed: it means the QSPI is being attached |
| `MMC:  mmc0@10808000: 0` | the SD controller bound and is device 0 |
| `DE25 QSPI update: …` lines | §14 ran (first boot only) |
| one `sdmflash` line with `SDM error 0x81` | expected on every boot of an updated board: the SDM refuses the read, and `qspiread` does it (§15 step 3) |
| `DE25: Menu loaded and released; picture on` (or a `*** DE25: … ***` line saying why not) | §15 ran |
| installed card: two `bytes read` lines (`linux/Image`, then the DTB, from `mmc 0:2`), then straight to the DTB lines below | §9's exFAT branch |
| `Scanning mmc 0:1...` / `Found /extlinux/extlinux.conf` | §9's extlinux path: the install boot, the ext4 card, or an installed card whose exFAT kernel is missing |
| `Retrieving file: /Image` … `Retrieving file: /socfpga_agilex5_de25nano.dtb` | the extlinux path found p1's files |
| `Loading Device Tree to 00000000XXXXXXXX` | the address must be below `0x9DF0_0000` (§6.3); PREBOOT sets `fdt_high` for it. At or above it, the DTB is in the FPGA reservations and a core's DDR writes corrupt it |
| `Starting kernel ...` | hand-off to Linux |

**Do not** run `saveenv` (§10). `sf`, `mtd` and `ubi` do not exist in this build; typing one should
produce `Unknown command`, which confirms §7.

---

## 12. Status ledger

| Claim | Tag |
|---|---|
| The build produces `images/u-boot.itb` and `images/bl31.bin` from mainline sources | **[V]** |
| The FIT matches the factory-SPL contract: images, load addresses, default config, crc32-only signature, no keys | **[V]** §6 |
| No load, save or script path in this U-Boot can write the QSPI except `sdmflash` from the one pinned preboot line. A person at the prompt can also use `sdmflash` or `smc` | **[V, config-traced and audited at build time]** §7 |
| The stock `BLOBLIST_FIXED` region overlaps TF-A's secondary-CPU handshake words; this build does not declare it | **[V]** §4.4b |
| `# CONFIG_SPL is not set` does not work; SPL is compiled and nothing of it is shipped | **[V]** §4.5 |
| `boot_targets` contains only `mmc0`, and `bootcmd_qspi`'s embedded `saveenv` is gone | **[V]** built default env |
| U-Boot 2026.07 + TF-A v2.15.0 boot this board under the factory SPL | **[V, #318, 2026-11-24]** 10 of 10 cold boots on one board; from the hidden p1 on 2026-11-26 |
| U-Boot 2026.10 + TF-A v2.16.0 boot this board | **[V, owner's board, since 2026-12-04]** under the factory SPL and under Altera's 26.3 SPL; **[V, #318]** with `de25-test-20261208` and later. `reboot` from Linux comes back on both |
| The factory SPL accepts our unsigned crc32 FIT | **[V]** by the boot results above, and by reference: the `u-boot.itb` on Terasic's factory SD image (`de25_nano_revA_sdcard_console_v1.1.img`, partition 1) has the same shape (crc32 only, no signature value; U-Boot `2025.01-gd0f8813fd6bf`, whose defconfig sets `SPL_FIT_SIGNATURE=y` with no keys in the SPL DTB, i.e. hash-only) |
| Altera's 26.3 SPL accepts the same FIT and loads it from the hidden `0x1c` p1 | **[V, owner's board, 2026-12-04]** every boot on generation 1 |
| The SD controller works with our `&mmc` block (SD high speed, 3.3 V) | **[V, owner's board, 2026-12-04]** SanDisk and ASTC cards; UHS SDR50 had 10/10 on #318 but wedges some cards (§5.1) |
| DRAM is 1 GiB at `0x8000_0000` | **[V, owner's board, 2026-12-04]** the SPL reports 1024 MiB |
| The TF-A v2.16.0 tag signature is authentic | **[V]** against the tagger's self-published key (`arm-trusted-firmware.hash`) |
| BL31 carries TF-A patch `0002` (FPGA service path) | **[V]** the tester confirmed it in their loads, 2026-12-01 |
| Cores load over an HPS-first flash: once from U-Boot, 20 in a row from Linux, and 1 after each of 10 warm reboots (30 loads), with the tester's own 25.1.1 pair | **[V, #318]** |
| `S2F/LWS2F bridge enable: Timeout hdskack` appears only on the first load after a warm reset | **[V, #318]** |
| The QSPI update (§14) works on a board | **[V, owner's board, 2026-12-04]** wrote generation 1 over the factory flash; the reload at its end is refused (`0xc`), so it ends with a power cycle. On a generation-1 flash it reads with `qspiread` and writes nothing (2026-12-08; #318's board too). About 3 minutes on a factory flash. No power cut was tried |
| The kernel and DTB boot from the exFAT p2, with extlinux on p1 as the fallback (§9) | **[V, owner's board, 2026-12-17]** |
| TF-A patches `0003` to `0005` | **[V, owner's board, 2026-12-23 and 12-24]** core loads with sensor reads and with changing CPU speeds; on the card of 2026-12-26 |
| The MAC address comes from the chip ID and stays the same with a fresh card (§16) | **[V, owner's board]** 2026-12-24, and 2026-12-26 with `de25-test-20261226` |
| The boot-core load and picture (§15) | **[S]** every branch of `core.scr` ran in a sandbox U-Boot with mocked registers and flash (2026-12-01); **[V, owner's board]** loads and shows the picture on every boot since 2026-12-04; the refusal on a hash mismatch ran there too (2026-12-04 over the factory flash, 2026-12-17 in ADR 0039's R1) |
| Nothing else in the release writes QSPI (Linux side, `fw_setenv`, updater) | **[policy, partly enforced]** `de25-boot-chain.md` §5; `external.mk` hook + `ci-tests.sh` check |

---

## 13. Decisions in force

1. **The carried `0001` patch** (§8). It was needed while MTD was compiled out. Since 2026-12-04
   `CONFIG_MTD=y` is on for `qspiread`, so the build may no longer need it; not tried **[U]**.
2. **`CONFIG_HANDOFF` off with a declared 1 GiB** (§4.4), not `CONFIG_BLOBLIST_ADDR=0x72000`.
   The board reports the declared size.
3. **`&mmc`** as in §5.1: socdk's silicon-validated PHY timings, SD high speed at 3.3 V (no UHS).
4. **No seeded `uboot.env`** (§10).
5. **`CONFIG_FS_EXFAT=y`**: the two-stage exFAT layout is the target (ADR 0029 D11), and §15 reads
   p2.
6. **`DISTRO_DEFAULTS`** stays while mainline has it; `BOOTSTD_DEFAULTS` is the migration target.
7. **The QSPI-write audit** is in the build: `MISTER_UBOOT_DE25_QSPI_AUDIT` (§7).

---

## 14. The one-time QSPI update

On a board whose flash does not yet hold this generation's image, the first boot of a card that
carries the image writes it, then asks for a power cycle. The image is the whole flash from offset
0, SDM firmware included, so a factory board (25.1.1 firmware, FPGA-first design) ends up on the
generation's firmware and HPS-first phase-1 (ADR 0035, "SDM firmware"). It is on by default. Deleting
`de25-qspi/write-on-boot.rpd` from p1 before the first boot skips it.

The image is Altera's stock 26.3 DE25-Nano `ghrd.hps.jic`, converted to an `.rpd` by
`package/de25-qspi-image`. It carries **base generation 1** (candidate): Quartus Prime Pro 26.3.0
Build 114, Altera's `terasic-de25-nano-devkit/baseline-a55` tag `QPDS26.3_REL_BASELINE_PR`, commit
`8d88fc5`, HPS IO hash `DF9589F2122209AF6D453BEE8BA0DD18F3192FA556B0B6E245CD3CB1A8FE4B1F` at
offset `0x6A374` of the core. Altera's SPL ships. It is U-Boot 2026.07 under GPL-2.0-or-later, and its source is
[altera-fpga/u-boot-socfpga](https://github.com/altera-fpga/u-boot-socfpga/tree/5ba74aeda63ed07e98670f8c2f0135de06543ba0),
tag `QPDS26.3_REL_BASELINE_PR`, commit `5ba74ae`. How that was found (2026-12-28): the SPL inside our image is byte for
byte the `u-boot-spl-dtb.bin` Altera publishes beside the `.jic`, and its build stamp, Oct 13 2026 06:39:50 UTC, is that
commit's time. The SPL was not rebuilt from it. There is no
Linux-side QSPI handover: the SDM does the flash I/O (ADR 0035 D4).

| Part | Where | Role |
|---|---|---|
| `sdmflash` | patch `0003`, `CONFIG_CMD_SOCFPGA_SDMFLASH=y` in `uboot.fragment` | the SDM's QSPI mailbox commands through BL31's asynchronous SiP calls (below); also the HPS LED and the final halt |
| BL31 | TF-A **v2.16.0** | needed for writes: upstream `9578fa2d` publishes the mailbox write pointer before each doorbell, which a 1,026-word write command depends on |
| preboot | `CONFIG_PREBOOT` in `uboot.fragment` | sources `de25-qspi/flash.scr` from p1 if it is there, then `de25-boot/core.scr`, on every boot |
| `flash.scr` | `board/mister/de25nano/de25-qspi-flash.cmd`, wrapped by `post-image.sh` | acts only when `de25-qspi/write-on-boot.rpd` is on p1 |
| the image | `package/de25-qspi-image` (`BR2_PACKAGE_DE25_QSPI_IMAGE`, **on** in the defconfig) | downloads Altera's 26.3 `ghrd.hps.jic` and `ghrd.hps.rbf` from rocketboards (pinned SHA-256s); `jic2rpd.py` converts the `.jic` into the raw flash bytes, 2,502,656 B (below) |
| the request | `de25-qspi/write-on-boot.rpd` + `write-on-boot.txt` (its crc32), staged by `post-image.sh` | only when that package is on; otherwise the card carries the script and no request |
| the audit | `MISTER_DE25_QSPI_PREBOOT` in `external.mk` | the build fails if `sdmflash` is compiled in and `CONFIG_PREBOOT` is not that exact line |

**The script, in order.** Each step runs only if all before it passed.
1. Load the request and its crc32. The size must be a multiple of 4 and at most 16 MiB, and the crc32
   must match.
2. **Delete the request** before the flash is touched. Whatever happens next, nothing reruns by
   itself.
3. Read the whole flash twice and compare the two reads, so the backup JTAG recovery depends on is
   not a silent misread. If its start already equals the image, say so and boot on: nothing is
   written. If the SDM refuses to open the flash (error `0x81`: the design in it gives the HPS the
   QSPI, as Altera's 26.3 `ghrd.hps.jic` does; Terasic's factory image leaves it with the SDM), read it twice with `qspiread`
   instead (§4.3). Equal to the image: boot on, as above. Different: only the SDM could write it, so
   say that it cannot be updated from here and boot on, with nothing written *(2026-12-08)*.
4. Save the whole old flash to p1 as `de25-qspi/saved-<crc32>.rpd`, unless that file is already
   there, then read it back and check its crc32.
5. A test write that changes no bit: write `0xFF` over the last 4 KiB block. On NOR flash,
   programming only clears bits, so all-ones changes nothing (MT25QU128 has no on-die ECC to
   disturb). It sends the same 1,026-word command the real write uses, before anything is erased.
6. Erase all 16 MiB, write the image, read it back and compare. On a failure here, erase and write
   once more.
7. Success: `sdmflash reconfig 0` *(2026-12-03, owner decision)*, which asks the SDM to load the
   whole chip again from the flash, so the board restarts on the new image by itself (§8; ADR 0035
   gate B8). On the owner's board the SDM refuses it with `0xc` (not ready), on the factory image
   and on generation 1 alike (2026-12-04, ADR 0037 §1), so this step always falls through. The command returns only if the SDM did not act. Then
   `sdmflash halt ok` repeats the power-cycle instruction on serial and holds the LED steady, as
   before.
8. Failure: record the step in `de25-qspi/write-on-boot-failed.txt` (if p1 has room for it).
   - After the erase: `sdmflash halt fail`, with the JTAG instructions, the saved file's name and a
     fast-blinking LED.
   - Before the erase, if an SDM command failed: `sdmflash halt cycle`, with a slow-blinking LED and
     a request to power-cycle. Booting Linux then could meet a mailbox BL31 left mid-command, and a
     power cycle clears it. The request is already gone, so the next boot is normal.
   - Before the erase with every SDM command fine (a FAT or crc problem): boot on.

**What the user sees.** All of this runs in U-Boot, before Linux, so before the exFAT partition is
grown and before anything lights HDMI. **The screen stays blank throughout; that is expected.** The
HPS LED is the only signal without a serial cable:

| HPS LED | Meaning |
|---|---|
| on, then blinking | checking, reading, saving, writing. Do not unplug |
| steady on after blinking, nothing else happening | done; this is the normal end. Unplug the power, wait five seconds, plug it in again |
| on without blinking, then off, then Linux boots | already up to date: the flash was read with `qspiread`, which does not blink the LED |
| slow blink (1 Hz), forever | stopped before any erase. Power-cycle; the board boots normally |
| fast blink (5 Hz), forever | failed after the erase: the board needs a JTAG reflash |
| off, then Linux boots | nothing written (already up to date, or a FAT/crc problem) |

Once Linux runs, its `hps_led0` (gpio-leds) owns the same LED and blinks it for its own reasons; that
is not the update. The whole update takes about 3 minutes on a factory flash, most of it reading. The
script turns Ctrl-C off while it runs, and both halts are C loops, so a stray key on serial cannot cut
a step short.

**How `sdmflash` talks to the SDM.** BL31's synchronous `INTEL_SIP_SMC_MBOX_SEND_CMD` waits about
0.4 s for a reply. After that it returns a timeout and leaves the late reply in the mailbox for the
next command, with the same job ID, so every reply after it is off by one. A 64 KiB erase can take up
to about 1 s. So `sdmflash` uses TF-A's asynchronous calls (`ALTERA_SIP_SMC_ASYNC_QSPI_*`,
`0x420000CC`–`D4`, SVC v3, on by default for agilex5). Each job gets its own ID (client 2, jobs 0–14)
and is polled with `ALTERA_SIP_SMC_ASYNC_RESP_POLL` against its own deadline: 15 s per 64 KiB erase
(about 1 s at most for a 64 KiB sector, but 6.4 s if the SDM erased it as sixteen 4 KiB sub-sectors),
5 s for anything else. A job past its deadline is still polled for up to 60 s more. Its late reply
must be collected: TF-A frees a job's descriptor only when a poll finds its reply, and a later job
reusing the ID would otherwise take that stale reply as its own. With no reply at all, every later
call fails at once and `sdm_wedged=1` is set. Stock v2.16.0 returns `STATUS_ERROR` (4) from a poll both
for "not yet" and for a parser error (`smc_ret()` with no arguments), so `sdmflash` treats every value
but 0 as pending until the deadline. With TF-A patch `0003` "not yet" reads 3 (§8), which that covers.

**Timing [V, owner's board, 2026-12-04, at the U-Boot prompt on a factory flash].** Reading all 16 MiB
took 34.7 s. On a blank 4 MiB range, writing took 9.4 s, and erasing it again 5.6 s.

**What it does not guarantee.** Step 6 is the exposed window (gate B4): from the erase to the end of the
verify. Scaled from the times above it is about 22 s of erase, 6 s of write and 5 s of read-back
**[I]**. A power cut there leaves a flash the SDM cannot start from, and the board needs a JTAG reflash
([`user/de25-recovery.md`](user/de25-recovery.md)). The LED is `portb` 17 on HPS `gpio1`, enabled in our
U-Boot device tree for this alone. The pin reaches the LED under Terasic's factory phase-1 (checked
from Linux on the owner's board, 2026-12-04) **[V]**. The write replaces the SDM firmware too.

**The image.** The owner chose Altera's stock 26.3 image over merging our own SPL: it has been run on
this board, it can be checked by hash, and recovery is a public file. A `.jic` is the Programmer's
container, not a flash image:
- a header of tagged records: `JIC`, the Programmer version, device `A5EB013BB23BCS`, flash
  `MT25QU128`;
- record `0x1C`: a 12-byte sub-header, then the 16 MiB flash image with **every byte bit-reversed**;
- a trailer and a checksum.

Writing the file as it is would put that header at flash offset 0. `jic2rpd.py` instead takes record
`0x1C`, un-reverses the bits and checks the result byte for byte against `ghrd.hps.rbf`: four
identical SDM firmware (CMF) copies at `0x0`/`0x80000`/`0x100000`/`0x180000`, the HPIO and HPS
sections at `0x200000`, and `0xFF` everywhere else. It also checks HPS IO hash `DF9589F2…4B1F` at
`0x200348`, then trims the trailing `0xFF`: the script erases all 16 MiB first, so the flash ends up
identical. No Quartus is involved, so CI builds it like any other package.

**Base generation status.** Hash test 1 passed 2026-11-28. Hash test 2: a framework core keeps the hash
(2026-11-30), and separately built cores load over this phase-1 on both boards (since 2026-12-04)
**[V]**. The SDM also refuses a core built for a different SDM firmware version even with a matching
hash ([V] #318, 2026-12-01, error `0xf0010056`). So a flash image and the cores must come from the same
Quartus version.

**Licence.** The baseline's licence (pinned in `de25-qspi-image.hash`) is MIT-style: Altera devices
only, which this image is, plus export-control terms. The image also carries Altera's U-Boot SPL,
which is GPL-2.0, so a release that ships it names its source: Altera's `u-boot-socfpga` at the 26.3
GSRD tag.

**Settled on the owner's board, 2026-12-04 to 2026-12-18 [V]:**
- Altera's SPL loads our `u-boot.itb` from the `0x1c` p1, on every boot of generation 1.
- The asynchronous calls and TF-A v2.16.0 carried the write over the factory flash.
- **The reload through the SDM is refused** (ADR 0035 gate B8): `sdmflash reconfig 0` gets `0xc` on a
  standard image, the factory one and generation 1 alike (ADR 0037 §1). So the steady LED and the
  power cycle remain.
- A flash the SDM has handed to the HPS (generation 1) makes `sdmflash` fail with `0x81`. Until
  2026-12-08 the script then stopped with the slow blink. It now reads such a flash with `qspiread`,
  found both reads equal and the image already there, wrote nothing and booted on. #318's board does the
  same with the published cards.
- `reboot` from Linux works under v2.16.0: every install ends in one. The worry was that v2.16 turns the
  MMU off before it sends the SDM its reset command (`socfpga_psci.c`, Altera commit `1b4506bc`), and
  that send takes a spinlock with exclusive accesses, which could hang on non-cacheable memory.

**Owed:**
- a deliberate power cut in the window, recovered over JTAG (gate B4, ADR 0035 D4);
- `reset` at the U-Boot prompt under v2.16.0, recorded on its own;
- a run on a flash that the HPS owns and that holds some *other* image: the script should say so and
  boot on **[U]**;
- a way to write an HPS-owned flash from the card at all (D2.16; ADR 0039 proposes one).

---

## 15. The Menu core and a picture, on every boot

The goal is parity with the DE10-Nano: U-Boot loads `menu.rbf` on every boot and puts a picture on
HDMI before Linux starts. `CONFIG_PREBOOT` runs `de25-boot/core.scr` (from
`board/mister/de25nano/de25-boot-core.cmd`) after the QSPI update's `flash.scr`. A failure at any
step leaves the board dark and boots on Linux. On the owner's board it loads the Menu core and shows
a picture on every boot since 2026-12-04 **[V]**. The other DE25 port reported that `fpga load` in
U-Boot wedged its SDM (`de25-boot-chain.md` §7, F1); that has not happened on the owner's board.

The core is `package/de25-menu-core` (a release of the Menu_MiSTer fork, pinned in `de25-menu-core.mk`:
`menu.rbf` + `menu.json` manifest on the card), built against base generation 1. The scan-out block
is the Menu core's; its register map and rules are in
[`de25-fabric-interface.md`](de25-fabric-interface.md) §6. This repo holds no HDL.

Steps, in order:

1. **One-way off switch.** Before its first load the script writes `de25-boot/core-trying` on p1.
   Stage 1 (`/usr/libexec/mister/boot-core`) replaces it with `core-ok` once Linux runs. If
   `core-trying` is still there at the next boot, the last load never reached Linux and the script
   stops loading. Deleting `core-trying` re-enables it. Once `core-ok` exists, U-Boot writes nothing.
   A load that returned (refused, or stopped by a later check) removes `core-trying` at once: it did
   not hang. The switch guards only the first load.
2. **The core.** `menu.rbf` from the data partition's root (`/media/fat/menu.rbf`, exFAT p2, as on the
   DE10), or, on the install boot only, `mister-payload/menu.rbf` on the shipped p2 (`MISTERSETUP`). Deleting
   `/media/fat/menu.rbf` (from any PC) turns the whole step off. The size must be between 64 KiB and
   16 MiB, or it is not loaded.
3. **Pairing.** The core's HPS IO hash (pointer at `0x408`, hash at +`0x374`) must equal the one in
   the flash at `0x200348`. `sdmflash read` fetches it. When the image gives the HPS the flash, the SDM refuses that read, and `qspiread` fetches it through the HPS controller instead (§4.3). A mismatch would make the SDM
   refuse the core (the factory 25.1.1 firmware refuses 26.3 cores), so the script skips the load. A refused or failed load still boots Linux, dark.
4. **The picture**, decompressed to `0xA100_0000` (inside `mister-fb`'s reservation, past
   `/dev/fb0`'s 8 MiB, so fbcon and `MiSTer_fb` never touch it): `de25-boot/install.raw.gz` ("DO NOT
   POWER OFF", the DE10's warning at 1080p) when LBA 1024 holds the installer flag, `de25-boot/boot.raw.gz`
   (the MiSTer Kun boot screen) otherwise. ItsAlive is not used for these pictures.
5. **`fpga load`**, then `bridge enable`, then 1 s of settle. U-Boot's `fpga load` asks BL31 for a
   *partial* configuration (flag bit 0), and BL31 re-enables the bridges only after a full one, so
   without `bridge enable` the first shell read would meet closed bridges (an SError) **[I: read
   from the sources; with it, the reads work on the board]**. Linux's loader requests a full
   configuration.
6. **The shell**, as its documentation orders: SHELL_MAGIC `0x41355348`, SHELL_GEN `0x00010002`,
   SHELL_CAPS with bits 0-4 set (`0x1F`; route-A shells `0x19F`; newer shells may set more,
   which the script ignores); TICKS (`0x2001_0018`) over 100 ms within 2 % of 50 MHz; then FABRIC_CTRL
   (`0x2001_0014`) 1 and wait for SHELL_STAT bit 2 (released).
7. **RUN 1 and the scan-out** (block at `0x2001_2000`, MAGIC `0xDE25FB5A`): 1920×1080, stride 7680,
   base `0xA100_0000`, CTRL 1. The fabric drives 1080p60 and sets up the ADV7513 itself. After
   0.5 s U-Boot writes GPO (`0x2001_0100`) bit 31, the host-present bit: the scan-out sends no frames
   until it is set **[V, owner's board, 2026-12-04]**. Written before the 0.5 s, it left the HDMI
   status stuck at `0x0800_0000` with no picture, and neither a re-walk nor a toggle recovered it.
   The Menu core writes DDR after its release, whatever GPO holds (§6.3's DTB corruption).
8. **`de25_boot`** becomes `de25.boot_core=loaded` (`skipped` otherwise); `bootcmd`'s exFAT branch
   appends it to `bootargs`, and `extlinux.conf`'s `append` carries `${de25_boot}`, which U-Boot
   expands.

**Linux side.** Stage 1's `boot-core` hook runs only on `de25.boot_core=loaded`, and only marks
`core-ok`. The card ships a prebuilt Main (`package/de25-main`, static aarch64) as
`/media/fat/MiSTer`. It adopts the running Menu core: it takes over RUN and the scan-out and moves
BASE to its own framebuffer (`fb0` at `0xA000_1000`), so the picture stays up until Main draws. Main
uses `/dev/fb0` and the `/dev/mister` UIO nodes (`ddr-aperture` for its three 8 MiB slots), never
`/dev/mem`. Before a reboot or shutdown the fabric's DDR master is stopped (DDR_CTRL 0, then
SHELL_STAT bit 1, ddr_idle): the installer runs `boot-core quiesce`, and `/etc/init.d/S13fabric-quiesce`
does it at every shutdown, because a warm reset that cuts a burst off mid-flight may hang the HPS
(`de25-fabric-interface.md`).

**Runtime loader.** `package/de25-fpga-load` (Linux) loads cores after boot; it passed #318's bench
on 2026-12-01 (cold, after a warm reboot, missing file), and Main loads cores through it on the
owner's board. Main checks a core's HPS IO hash against the flash's before a load, by the framework's
documentation and the project's statement on #318; a refusal by Main has not been shown on a board.
The loader itself does not check (task D2.11). A load the SDM refused through Linux hung the stratix10 service layer
permanently instead of returning an error (#318, 2026-12-01; not tried again with TF-A patches `0003` and `0004`),
which is why U-Boot's pairing check (step 3) matters.

**Writing these scripts.** U-Boot's (old) hush has two traps, both found by running the scripts in a
sandbox U-Boot with the board's registers and flash mocked in RAM: `<` and `>` are taken as
redirections, so an `itest a > b` line is skipped without a word (use `-gt`, `-lt`); and in a bare
`a && b || c`, `c` never runs when `a` fails (`if a && b; then` is fine). Also: no apostrophes and no
`&` in a script. Every branch of `core.scr`, including the off switch, the pairing check, a bad clock
and a refused load, was run that way on 2026-12-01 **[S]**.

**On the owner's board (2026-12-04 to 2026-12-08):** `fpga load` from U-Boot (F1), the SHELL reads
and the TICKS window after it, the picture, a plain reboot that loads the Menu again, and Main on the
DE25 all ran (commits `a2f6161`, `2d05348`, `ed51419`, `0392ec9`), and they still do on the cards of
2026-12-15, 2026-12-18 and 2026-12-26. **Still owed:** the boot time the flash read and the 1 s settle add,
measured; whether `Timeout hdskack` appears on the reload after a warm reboot here, as on #318; and a
pairing check in the loader itself (D2.11).

## 16. The MAC address

The DE25-Nano has no MAC address of its own. Since 2026-12-24 U-Boot makes one from the FPGA's chip ID, so a board
keeps the same address on every boot and with every card (patch `0005`, `CONFIG_SOCFPGA_CHIPID_ETHADDR`):

1. The SDM's `GET_CHIPID` command returns a 64-bit ID, unique to the device. BL31 passes it on as the SiP call
   `INTEL_SIP_SMC_FCS_CHIP_ID` (`0xC2000065`).
2. The address is `02:DE:25` and the first three bytes of SHA-256 over the text `mister-de25-mac` and the 8 ID bytes, low
   byte first. `02` marks it as locally administered. The network sees the hash, not the ID.
3. It is set before U-Boot starts its network, and only if `ethaddr` is not set yet. U-Boot writes it to the device tree.

An `ethaddr=` line in `linux/u-boot.txt` replaces it. That needs `CONFIG_ENV_OVERWRITE`: without it U-Boot's `ethaddr` may be
written only once. If the ID cannot be read, U-Boot says so and picks a random address, and the card installer writes a
random one to `linux/u-boot.txt`, as before.

Three hashed bytes leave about 1 chance in 16.8 million that two given boards get the same address.

**[V, owner's board, 2026-12-24]** Two reads gave the same ID; the board came up with the address computed beforehand,
without `u-boot.txt`, and with the file's address when the file was there. On 2026-12-26 a freshly written card gave the
board the same address again.
