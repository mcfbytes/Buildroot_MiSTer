# DE25-Nano U-Boot — mainline `u-boot.itb`, and the config that makes a QSPI write impossible

**Status (2026-11-28):** this `u-boot.itb` **boots a DE25-Nano under the factory SPL** (#318:
10 of 10 cold boots on 2026-11-24, and from the hidden p1 on 2026-11-26), and `fpga load` works
at its prompt over an HPS-first flash image. The body below was written on 2026-09-02, before
any board; its "never run on hardware" and several §12 **[U]** rows are answered, and are dated
where they stand. The title's "impossible" is this build's property today.
[ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) plans two changes to it: U-Boot
loads a boot core (D2), and the first-boot write may need a QSPI handover (gate B3).

**Status as written:** built and shape-verified on 2026-09-02; **never run on hardware**. Every claim below is
tagged **[V]** (read from source, or observed in this build) or **[U]** (unverified — the missing
input is named). Nothing here has touched a DE25-Nano.

This is D2.4's buildable half (`docs/de25-history.md`, "What to do next" item 1). It delivers
`output-de25/images/u-boot.itb` and `output-de25/images/bl31.bin`, and it closes
[`de25-implementation-path.md`](de25-implementation-path.md) §8 **Q6** — in the negative.

Cross-refs: [`de25-implementation-path.md`](de25-implementation-path.md) §6.1–§6.3, §8 Q5/Q6/Q7;
[`de25-boot-chain.md`](de25-boot-chain.md) §2, §3, §5, §7 (brick-risk register), §8.3, §8.5;
[`de25-dts-rationale.md`](de25-dts-rationale.md) ("Console UART", "Memory");
[ADR 0029](decisions/0029-de25-implementation-path.md).

---

## 1. The one rule

The DE25-Nano's QSPI holds the SDM firmware, the phase-1 HPS bitstream (which carries **all** the
DDR and pinmux handoff data), and the factory U-Boot SPL that is this board's FSBL. The SDM cannot
boot from the microSD at all, so that flash is the only thing standing between the board and a
JTAG-and-a-PC recovery, and no power-loss-safe update path for it is demonstrated at this flash size
**[V `de25-boot-chain.md` §8.1, §8.4, §7 rows 1/7/8]**.

> **Nothing this build produces may write the QSPI, by any mechanism, except the one-time update
> of §14.**

*2026-12-01:* ADR 0035 D4 made one write part of the plan: the update that puts our generation's
flash image on the board. §14 is that write: U-Boot's `sdmflash` command (patch `0003`) sends the
SDM's own QSPI mailbox commands, and a preboot script runs it only for a crc-checked request on
p1. Every lock below still holds. The QSPI driver, the SPI-NOR stack and `sf`/`mtd`/`ubi` stay out,
and the build audit pins the preboot line as the only caller.

§7 of this document is the audit that says whether that holds, symbol by symbol. §6.2 of
`de25-implementation-path.md` is why the guard has to be structural rather than procedural: the
danger is not `saveenv`, it is the environment **load** path.

---

## 2. Versions, and where their hashes come from

| Component | Pin | Why not Buildroot's own | Hash provenance |
|---|---|---|---|
| U-Boot | **v2026.07** (released 2026-07-07) | N/A as of **DU1 (2026-09-14)** -- switched to `BR2_TARGET_UBOOT_LATEST_VERSION=y`. Buildroot 2026.08 bundles 2026.07 as its own `LATEST_VERSION` default (`boot/uboot/Config.in:88`), the same version this file already pinned by hand, so the custom pin and `board/mister/de25nano/patches/uboot/uboot.hash` no longer buy anything -- removed in the same commit. (Historical reason, now stale: Buildroot 2026.05.2 shipped 2026.04.) | Buildroot's own `boot/uboot/uboot.hash` (header says "Locally computed") now carries the line `sha256 78e8bfc382fe388f9b55aa1daf8c563522a037779b5d4c349d1415e381f1243e u-boot-2026.07.tar.bz2` -- byte-identical to the value this repo independently GPG-verified against Thomas Rini's release signature on 2026-09-02 (EDDSA key `F3CEA8743D60E0192F9B4C7A2BE2A0F50ABFE40A`; the DE10 leg of the same fact is `docs/uboot-mainline-port.md` §3.6). `BR2_DOWNLOAD_FORCE_CHECK_HASHES=y` still fails closed on any future drift; it just checks against Buildroot's line instead of ours now. **[V, DU1 2026-09-14]** |
| TF-A | **v2.16.0** (since 2026-12-01; v2.15.0 before) | Buildroot 2026.05.2 tops out at v2.12, which has **no Agilex 5 platform** — a custom version is the only route, not a preference | **TOFU, honestly labelled.** trustedfirmware.org publishes no release tarballs and no signed manifest. Anchored on annotated tag `v2.15.0` (object `9ad327a8…`) → commit `da738d5eae93af342fdc4995dd3c05acb4c9d757`, confirmed from a **second, independent clone**. The tag *is* PGP-signed (RSA `5D6F8960…`, Olivier Deprez/Arm) but that key is on **neither** keys.openpgp.org nor keyserver.ubuntu.com (both 404, 2026-09-02), so the signature could **not** be verified **[V that it is unverifiable today]** *v2.16.0: tag signature verified against the tagger's GitHub-published key; details in `arm-trusted-firmware.hash`.* |

Both hash files live under the existing `BR2_GLOBAL_PATCH_DIR`
(`board/mister/de25nano/patches/`), the same mechanism the kernel's `linux.hash` uses —
`pkg-patch-hash-dirs` (`package/pkg-utils.mk:163`) searches `$(BR2_GLOBAL_PATCH_DIR)/<pkg>/` as well
as the package directory. Each file's header carries the full provenance story; read it before
changing a value.

`BR2_DOWNLOAD_FORCE_CHECK_HASHES=y` makes both **fail closed**, and the two failures have different
shapes worth knowing:

- **U-Boot**: ~~historically~~ `boot/uboot/uboot.hash` existed only for 2026.04, causing exit 3 on
  2026.07. As of **DU1 (2026-09-14)**, the repo uses `BR2_TARGET_UBOOT_LATEST_VERSION=y` and
  Buildroot's own hash line validates; the board-local hash file was removed.
- **TF-A**: Buildroot ships no ATF hash file at all and explicitly excuses git-generated tarballs
  via `BR_NO_CHECK_HASH_FOR`. `BR2_DOWNLOAD_FORCE_CHECK_HASHES` **empties** that variable
  (`package/pkg-download.mk:119`), so the excuse does not apply and the same exit 3 results **[V]**.

**Filename gotcha, ATF only.** Buildroot's git backend names its tarball
`arm-trusted-firmware-v2.16.0-**git4**.tar.gz`, where `4` is `BR_FMT_VERSION_git` — the archive
*format* version. A Buildroot bump that changes it changes both the filename and the hash, and the
build fails closed until both are re-derived **[V]**.

**The version pairing (U-Boot 2026.07 + TF-A v2.16.0) is [U]** — this is ADR 0029 D4's "left open"
item, and building green does not close it. Terasic and Altera document only vendor forks
(`u-boot-socfpga socfpga_v2023.10` + `arm-trusted-firmware socfpga_v2.10.0`).

**What the factory actually pairs (2026-09-14, read from the FIT on Terasic's factory SD image):**
U-Boot `2025.01-gd0f8813fd6bf` — the head of Terasic's public `github.com/terasic/u-boot-socfpga`
branch `de25-nano-v2025.01` — with TF-A `v2.12.0(release):de25_nano_revA_v1.0`, Terasic's public
`arm-trusted-firmware` branch `de25-nano-v2.12.0`. That TF-A is Altera's downstream
`socfpga_v2.12.0` plus **exactly one change**: the boot and crash console moved from UART0 to
UART1 (`plat/intel/soc/common/include/platform_def.h`). We make the same change, on v2.16.0 with
the build option `SOCFPGA_UART_CONFIG=1` (on v2.15.0 a carried patch did it), so BL31's banner and
any panic are visible on the header UART at bring-up (§11). Upstream already contains the rest of Altera's Agilex 5 downstream work (the `mailbox_init()` re-init in
`bl31_plat_setup.c`, the handoff offsets), which is why nothing else is carried. The factory
SPL's own config, from the same public branch: `SPL_FIT_SIGNATURE=y` with no keys (hash-only),
`SPL_LOAD_FIT_ADDRESS=0x82000000`, `SPL_ATF_NO_PLATFORM_PARAM=y`, `HANDOFF=y` +
`BLOBLIST_ADDR=0x72000` (the value §4.4 guessed, confirmed), boot order mmc→flash0→nand, and
`plat->dualport = 0` forced in `sdram_agilex5.c`.

**Cortex-A76 errata (2026-11-24).** TF-A's `agilex5` `platform.mk` (v2.15.0 and v2.16.0) turns on one erratum,
`ERRATA_A55_1530923`. The #318 boot log reported four A76 workarounds as "missing" on this
silicon: 1946160, 2356586, 2743102 and 3888013. The defconfig enables those four through
`BR2_TARGET_ARM_TRUSTED_FIRMWARE_ADDITIONAL_VARIABLES`.
- TF-A's `cpu-specific-build-macros.rst` lists each one for every A76 revision up to r4p1.
- Each workaround checks the CPU revision at runtime, so it is inert where it does not apply.
- Changing `ADDITIONAL_VARIABLES` needs `make arm-trusted-firmware-dirclean`. A plain
  `-rebuild` keeps the stamped `bl31.bin` (confirmed by the #318 tester, who then found all four
  `erratum_cortex_a76_*` symbols in `bl31.elf`).
- The report itself prints only from a `DEBUG=1` BL31. Ours is a release build, so after this
  change the tester's debug build should report them as applied.

---

## 3. Files

| File | Role |
|---|---|
| `configs/mister_de25nano_defconfig` | the ATF/U-Boot/host-tools stanza (rationale: `docs/buildroot-config.md` §6.9, §6.10) |
| `board/mister/de25nano/uboot.fragment` | the U-Boot Kconfig delta on `socfpga_agilex5_defconfig` (§4) |
| `board/mister/de25nano/uboot-dts/socfpga_agilex5_de25nano.dts` | U-Boot board device tree (§5) |
| `board/mister/de25nano/uboot-dts/socfpga_agilex5_de25nano-u-boot.dtsi` | U-Boot additions: `stdout-path`, mmc caps, FIT tweaks (§5, §6) |
| `board/mister/de25nano/patches/uboot/0001-configs-socfpga_soc64-guard-mtdids-mtdparts-env.patch` | carried U-Boot patch: env build fix (§8) |
| `board/mister/de25nano/patches/uboot/0002-mmc-sdhci-cadence-pulse-resets-in-probe.patch` | carried U-Boot patch: SD reset pulse (§8) |
| `board/mister/de25nano/patches/arm-trusted-firmware/0002-…fpga-config-address-contract.patch` | the carried TF-A patch (§8) |
| `board/mister/de25nano/patches/arm-trusted-firmware/arm-trusted-firmware.hash` | hashes for the v2.16.0 git tarball and the dtc release its `contrib/dtc` needs (§8) |
| `Makefile` (`de25` recipe) | post-build assertions for `images/bl31.bin` and `images/u-boot.itb` |

**Why `uboot-dts/` is a subdirectory.** The U-Boot board file and the *kernel* board file share a
basename by convention (`socfpga_agilex5_de25nano.dts`) and are entirely different files: U-Boot's
`socfpga_agilex5.dtsi` and the kernel's are separate upstream files, U-Boot's `mmc0` is
`"altr,agilex5-sd6hc","cdns,sd6hc"` while the kernel has no `mmc0` at all and ours declares the
SD4HC form, and only U-Boot has `-u-boot.dtsi` machinery **[V]**. They must not share a directory.

---

## 4. The fragment, and why each block is there

The full file is `board/mister/de25nano/uboot.fragment`, and every line in it carries its own
comment; this section is the summary and the *evidence*, not a duplicate.

### 4.1 Board device tree

```
CONFIG_DEFAULT_DEVICE_TREE="socfpga_agilex5_de25nano"
```

`scripts/Makefile.dts` does `dtb-y += $(CONFIG_DEFAULT_DEVICE_TREE).dtb` **[V]**, so a `.dts` that
appears in no `arch/arm/dts/Makefile` list is still built. That is what makes carrying a board file
possible **without patching U-Boot**. Buildroot's `BR2_TARGET_UBOOT_CUSTOM_DTS_PATH` is a plain
`cp -f <list> arch/$(UBOOT_ARCH)/dts/` **[V `boot/uboot/uboot.mk`]**, so it happily takes both the
`.dts` and the `-u-boot.dtsi`.

### 4.2 The environment block — the reason this task exists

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
via `create_empty_lvol()` → `create_vtbl()` **[V, `de25-implementation-path.md` §6.2, traced there
against v2026.07 sources]**. A missing `uboot.env` plus a blank QSPI `root` partition therefore
writes boot flash on the very first `env_load()`, with no user action.

The last three lines are stated even though nothing sets them today: they are what a future
Buildroot or U-Boot default flip would have to get past, and `ENV_IS_IN_SPI_FLASH` would put the
environment *directly* in the QSPI.

### 4.3 QSPI: three locks on one door

Driver, stack, commands — see the audit table in §7. Summary: `CADENCE_QSPI` is the only route from
U-Boot to this flash and it is compiled out; the SPI-NOR stack above it is compiled out; every
command that could reach either is compiled out; MTD and UBI are compiled out.

### 4.4 DRAM — a coupling no earlier document names

**New finding, and it is load-bearing.** `arch/arm/mach-socfpga/misc.c` `dram_init()` has two
branches **[V, v2026.07]**:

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
SPL never runs — the factory SPL does, and it is a Terasic build of U-Boot 2025.01 whose
`BLOBLIST_ADDR` is a compiled-in constant that appears in no artifact we can read. Mainline's socdk
uses `0x7e000`; the reference DE25 tree uses `0x72000` **[V, both defconfigs read]**. If they
disagree, `dram_init()` returns `-ENOENT`, U-Boot dies in its first initcalls, and the failure looks
exactly like a bad card. `bloblist_init()` does *not* save us: on a bad magic at the fixed address
it logs a warning and creates a **new, empty** bloblist **[V `common/bloblist.c`]**, so the handoff
blob is simply absent.

So the fragment sets `# CONFIG_HANDOFF is not set`, `dram_init()` takes the `fdtdec` branch, and the
size comes from the `/memory` node in our own `u-boot.dtb`. Self-contained; no dependency on a
Terasic constant. The cost is that 1 GiB @ `0x8000_0000` is a *declared* value.

**Fallback if the hardware says otherwise:** `include/handoff.h` is **byte-identical** between the
reference 2025.01-lineage tree and v2026.07 (`diff -q` → identical) **[V]**, so re-enabling
`CONFIG_HANDOFF=y` with `CONFIG_BLOBLIST_ADDR=0x72000` is a viable second attempt. Try the DTS
constant first.

### 4.4b …and the bloblist goes with it, which removes a latent overlap

With `HANDOFF` off nothing in this build reads or writes a bloblist, so
`# CONFIG_BLOBLIST is not set` as well. That is not tidiness. The stock defconfig sets
`BLOBLIST_FIXED` with `ADDR = 0x7e000`, `SIZE = 0x1000`, i.e. the on-chip-RAM region
`0x7E000..0x7EFFF`. TF-A v2.15.0's Agilex 5 platform puts its **secondary-CPU handshake words at the
top of that same page** **[V]**:

```
PLAT_HANDOFF_OFFSET = 0x0007F000                 agilex5/socfpga_plat_def.h:30
BL_DATA_LIMIT       = PLAT_HANDOFF_OFFSET
PLAT_CPUID_RELEASE  = BL_DATA_LIMIT - 16 = 0x7EFF0
PLAT_SEC_ENTRY      = BL_DATA_LIMIT -  8 = 0x7EFF8   common/platform_def.h:125-128
```

and `bl31_plat_setup.c:59` writes `PLAT_SEC_ENTRY`. The declared bloblist region covers both words.

**Today the overlap is benign** — U-Boot writes only the ~32-byte bloblist header at `0x7E000` and
never grows into the last 16 bytes of the page. But "benign because nothing currently fills the
buffer" is a property of today's blob set, not a guarantee, and what it guards against is a
secondary CPU jumping to a clobbered entry point. Deleting a region nothing uses is strictly better
than reasoning about how full it gets.

**Checked, not assumed [V]:** with `BLOBLIST` off the config still resolves to `SPL=y`,
`SPL_ATF=y`, `BINMAN=y`, a full U-Boot build completes, and `u-boot.itb` is still produced.
`BLOBLIST_FIXED`, `BLOBLIST_ADDR`, `BLOBLIST_SIZE`, `SPL_BLOBLIST`, `HANDOFF` and `SPL_HANDOFF` all
disappear from the resolved config. The `# CONFIG_HANDOFF is not set` line is kept anyway: the two
lines record two separate decisions, and if a future bump makes something `select BLOBLIST` again,
the HANDOFF line is still what keeps `dram_init()` off the factory SPL's bloblist.

### 4.5 SPL — §8 Q6, answered

`de25-implementation-path.md` §6.1 reasoned from the Kconfig graph that `# CONFIG_SPL is not set`
would "genuinely eliminate SPL compilation", flagged **[U]**, "the first thing to check at first
build". **It does not work, and Q6 closes in the negative [V]:**

```
config ARCH_SOCFPGA_AGILEX5
        select BINMAN if SPL_ATF        # arch/arm/mach-socfpga/Kconfig
```

`SPL_ATF` sits inside `menu "SPL configuration options" depends on SPL` (`common/spl/Kconfig:19-20`),
so turning `SPL` off takes `SPL_ATF` with it and `BINMAN` is never selected — and `CONFIG_BINMAN` is
a bool **with no prompt** (`dts/Kconfig:15`), so it cannot be turned back on from a defconfig or a
fragment; kconfig drops the line. No binman, no `u-boot.itb`, and the U-Boot build is otherwise
green.

**Verified by resolving the config both ways, not merely reasoned [V]:** the same fragment plus one
extra `# CONFIG_SPL is not set` line, run through `merge_config.sh` + `olddefconfig` against
`socfpga_agilex5_defconfig`, gives

```
# CONFIG_SPL is not set
CONFIG_SPL_ATF   <absent from the resolved config>
CONFIG_BINMAN    <absent from the resolved config>
```

against `CONFIG_SPL=y` / `CONFIG_SPL_ATF=y` / `CONFIG_BINMAN=y` as shipped. That is the worst failure shape available, which is why the Makefile now asserts the FIT
exists (§9) and the fragment carries a "do not re-open this" comment.

**So SPL is compiled and nothing of it is shipped.** That is enforced positively, not by omission:
`BR2_TARGET_UBOOT_SPL` is not set, so `UBOOT_INSTALL_IMAGES_CMDS` copies no `spl/*` file
**[V `boot/uboot/uboot.mk`]**, and `images/` contains no SPL artifact (§9). The factory SPL in QSPI
is untouched, which is the posture-1 contract.

### 4.6 Filesystems and boot

`CONFIG_FS_FAT` / `CONFIG_CMD_FAT` (already implied by `BOOT_DEFAULTS_CMDS`, restated because the
env and the boot path both depend on them); `CONFIG_FS_EXFAT=y` (mainline gained `fs/exfat` in
`b86a651b64`, 2025-03-17 — after the reference board's 2025.01 base, which is exactly why that
project hand-rolled libexfat; §8 Q7's p2-filesystem decision is now free of any U-Boot change);
`CONFIG_DISTRO_DEFAULTS=y` (already y, restated because upstream marks it deprecated and this line
is where a future migration to `BOOTSTD_DEFAULTS` starts); and a sane `CONFIG_BOOTARGS` replacing
the stock ramdisk/`nosmp`/Simics string.

---

## 5. The board device tree — why not reuse `socfpga_agilex5_socdk`

Mainline v2026.07 has **no** DE25-Nano board: `board/terasic/` has de0-nano-soc, de1-soc, de10-nano,
de10-standard and sockit, and there is no `configs/*de25*` anywhere in the tree **[V]**. The choice
was therefore between reusing the SoC Development Kit's device tree and carrying a minimal board
file. **Reuse is not viable, for one line:**

```
socfpga_agilex5_socdk.dts:   serial0 = &uart0;      <- SoCDK console
DE25-Nano:                   serial0 = &uart1;      <- the board's USB-UART header
```

`de25-dts-rationale.md` settles the DE25's console as uart1 **[V]**, and the reference DE25 U-Boot
tree aliases `serial0 = &uart1` **[V]**. A device tree cannot be overridden from Kconfig, so booting
socdk's DTB on this board gives a console on a pin nobody wired — a board that looks dead. That is
the whole justification; everything else in our board file follows from keeping it minimal.

**What we author (both files together are ~1 screen of actual device tree):**

| Node | Value | Why |
|---|---|---|
| `aliases/serial0` | `&uart1` | the reason the file exists |
| `aliases/mmc0` | `&mmc` | `UCLASS_MMC` carries `DM_UC_FLAG_SEQ_ALIAS`; "0" is load-bearing in `ENV_FAT_DEVICE_AND_PART="0:1"`, in `bootcmd_mmc0`, and in every `load mmc 0:1` on the card. With one controller the answer is 0 anyway — writing it down stops a future second device renumbering it |
| `/memory` | `<0 0x80000000 0 0x40000000>` (1 GiB) | §4.4. Node name has **no** unit address because `fdtdec_setup_mem_size_base()` looks it up by the literal path `/memory` **[V `lib/fdtdec.c:1084`]** |
| `osc1` | `clock-frequency = <25000000>` | the SoC dtsi declares the fixed clock with no rate; the whole tree, including the UART divisor, hangs off it |
| `&uart1` | `status = "okay"` + `bootph-all` | the dtsi ships it disabled; `socfpga_agilex5-u-boot.dtsi` marks `&uart0` `bootph-all`, not uart1, and without the marking there is no pre-relocation console — the exact window a bring-up failure would be diagnosed in |
| `&mmc` | `okay`, `no-mmc`, `no-sdio`, `disable-wp`, `bus-width = <4>`, `max-frequency = <25000000>`, `sdhci-caps-mask` hiding capability bit 21, `bootph-all` | see below (this row listed `cap-sd-highspeed` and 50 MHz until 2026-11-17; the file has been at 25 MHz since 2026-09-14) |

### 5.1 The `&mmc` block — board facts vs SoC facts, treated differently

Those are two different categories and the block splits them deliberately.

> **Rewritten 2026-11-23 after the first hardware report** ([#318], PR [#319]). The text this
> replaces reasoned from source alone: DS at 25 MHz, "no UHS without a regulator". A tester's
> DE25-Nano showed SD failing on about 2 of 5 cold boots in that state ("No partition table",
> `-110` on voltage select, "no tuning point found"), and 10 of 10 boots at UHS SDR50 with
> PR #319. We took that PR's device-tree changes and left out its U-Boot driver patches; why is
> below. **The shipped state has not itself been run on hardware yet.**

[#318]: https://github.com/mcfbytes/Buildroot_MiSTer/issues/318
[#319]: https://github.com/mcfbytes/Buildroot_MiSTer/pull/319

**What ships:** `bus-width = <4>; sd-uhs-sdr50; max-frequency = <50000000>;`,
`sdhci-caps-mask = <0x00000006 0x00200000>;` and socdk's `cdns,*` PHY values. The `sd-hs`
values are also copied into the `*-emmc-sdr` slots. U-Boot settles on **UHS SDR50, 4-bit**.

**What Terasic's own board support does (public branch `de25-nano-v2025.01`,
`socfpga_agilex5_de25_nano-u-boot.dtsi`):** `bus-width = <4>; sd-uhs-sdr50; cap-mmc-highspeed;`,
with the dev kit's PHY values unchanged and **no vmmc/vqmmc regulator**. The tester's factory
itb runs SDR50 on 10 of 10 boots like that. So the 1.8 V switch works on this board without a
regulator driver, and `sd-uhs-sdr50` is copied. No regulator phandles are declared, because
socdk's (`<&portb 3>`) are dev-kit wiring.

**`sdhci-caps-mask` is a u64, so the first cell is CAPS1.** U-Boot (`sdhci.c:871-876`) and Linux
(`sdhci.c`, `sdhci_read_caps`) both read the property with `*_read_u64` and apply
`lower_32_bits` to `SDHCI_CAPABILITIES` and `upper_32_bits` to `SDHCI_CAPABILITIES_1`. The
binding is `uint64`, and socdk writes `<0x00002000 0x0000ff00>` in that order. The pre-#318 mask
`<0x00000000 0x00200000>` therefore hid high speed (CAPS0 bit 21) but left CAPS1's UHS bits
(`SDHCI_SUPPORT_SDR50/SDR104/DDR50` = bits 0-2) visible. With `MMC_UHS_SUPPORT=y` from the
defconfig, U-Boot then attempted SDR104 tuning, which failed with "no tuning point found" and
left the link broken. **That is the most likely cause of the flaky boots.** The shipped mask
hides SDR104 and DDR50 and keeps SDR50. PR #319 instead patched `sdhci.c` to read the cells
the other way round. Its `<0x00200000 0x00000006>` under that patch is exactly our value
under mainline's reading. We did not take the patch, because it would make U-Boot disagree
with Linux and with every other board's device tree.

**PHY values.** `drivers/mmc/sdhci-cadence6.c` (selected by `altr,agilex5-sd6hc`) programs the
PHY and HRS09/10/16/07 from the per-mode `cdns,*` properties, at probe and again on every mode
change. Its built-in defaults are a fallback, not a validated configuration
(`sdhci-cadence6.c:75-135`). socdk's values are the only Agilex 5 SD timings anyone has run on
silicon, and they transfer because they are controller delays, not board wiring:
`0x780001`, `0x81a40040`, `0x10000001`, `hrs16 = 0x101`, `hrs07 = 0xA0001`
(`socfpga_agilex5_socdk-u-boot.dtsi:122-134`). SDR50 reads the `emmc_sdr` table
(`sdhci_cdns6_phy_adj`). That table's defaults failed 4-bit reads on the tester's board, and the
`sd-hs` values copied into it passed. socdk also carries its own SDR50 stanza (`0x780004`,
`0x80a40040`, `0x4000004`, `0x38000001`, hrs09 `0xf1c1800c`, hrs10 `0x20000`, hrs16 `0x101`,
hrs07 `0x90005`). That stanza is the next thing to try if SDR50 misbehaves. It has not been run
on a DE25.

**No ComboPHY driver.** PR #319 ports Terasic's `drivers/phy/cadence/phy-cadence-combophy.c`.
Terasic's tree belongs to the vendor's older design: a separate `cdns,combophy` node next to a
`cdns,sd4hc` controller. Mainline replaced that design: `sdhci-cadence6.c` writes the same
registers, and the ComboPHY reset is the `combophy` entry of `&mmc`'s `resets`
(`socfpga_agilex5-u-boot.dtsi:700-703`). The one behaviour mainline lacked is the vendor's
reset *pulse*. Mainline only released the resets, so state left by the factory SPL (which
loads `u-boot.itb` over this controller) survived. Patch `0002` (§8) adds the pulse.

**The reset manager offset `0x24` is correct; leave it.** `reset_manager_soc64.h` puts HDSKREQ
at `0x14`, HDSKACK at `0x18`, PER0MODRST at `0x24` and PER1MODRST at `0x28`. With
`altr,modrst-offset = <0x24>`, bank 0 is PER0MODRST and bank 1 is PER1MODRST, so writes through
the reset framework land on real reset bits. An offset of `0x14` aims them at the handshake
registers instead, which is why the tester's experiment with it stopped the SP timer.

**The timers.** `timer0..3` are enabled with `bootph-all` exactly as mainline's socdk does
(`socfpga_agilex5_socdk.dts:114-129`, `-u-boot.dtsi:167-181`). They are disabled in the SoC
dtsi, and the defconfig selects `DESIGNWARE_APB_TIMER`.

**Linux after an SDR50 U-Boot.** The tester's kernel (7.4-rc3, our unchanged board DTS)
mounted the root filesystem from the card that U-Boot had left in SDR50. Linux 7.4's SD6HC
driver programs the PHY itself, so the old rule that both stages must end in the same mode
(written for 7.3.4, which could not program the PHY) no longer applies.
- **Retest (2026-11-24, #318):** 10/10 cold boots on master, `mmc info` UHS SDR50 at 50 MHz,
  4-bit, and a clean full-card `dd`.
- **Linux now runs SD high speed at 50 MHz** on its own timings (`de25-dts-rationale.md` §2.8).

**If the card misbehaves:**
- "no tuning point found" means the caps mask is not hiding a UHS mode.
- `Retrieving file: /Image` stalling, or CRC errors, points at the `emmc-sdr` PHY values: try
  socdk's SDR50 stanza above.
- `-110` on voltage select, or a card that intermittently goes missing, points at controller
  state. Check that `0002` applied.
- The rollback is the tester's "golden" setting: drop `sd-uhs-sdr50`, set
  `max-frequency = <25000000>`, and use mask `<0x00000007 0x00200000>`, which is 4-bit DS.
- `dd if=/dev/mmcblk0 of=/dev/null bs=1M` under Linux is the independent check of the card.

**Deliberate omissions:** no `&qspi` and no flash node (the node stays at the dtsi's `disabled`
default, so even a hypothetically-present driver would not probe — the second lock on §7's door);
no `&nand`; no `&gmac0`/PHY (U-Boot does not need ethernet to load a kernel, and the DE25's PHY
address in U-Boot terms is unverified); no LEDs, watchdogs, i2c, i3c, usb, spi0/spi1.

**`socfpga_agilex5_de25nano-u-boot.dtsi` must `#include "socfpga_agilex5-u-boot.dtsi"`** — that is
what pulls in `socfpga_soc64_fit-u-boot.dtsi`, the binman description that *is* `u-boot.itb`.
Without it the build produces a working U-Boot binary and **no FIT at all** **[V]**. Every label
that file references (`clkmgr`, `i2c0-3`, `mmc`, `porta`, `portb`, `qspi`, `rst`, `sdr`, `sysmgr`,
`uart0`, `watchdog0`) is defined in the SoC `.dtsi`, so a minimal board file is enough **[V,
checked]**.

It does **not** carry socdk's `u-boot,spl-boot-order`: that property is read by `board_boot_order()`
in SPL, our SPL never runs, and the factory SPL's order is already known and fixed —
`"/soc/mmc0@10808000", "/soc/spi@108d2000/flash@0", "/soc/nand@10b80000", "/memory"`
**[V `de25-boot-chain.md` §2]**. Restating it would describe a decision we do not get to make, and
it references `&flash0`, which this board file deliberately does not declare.

---

## 5b. What the build produced

`make de25`, 2026-09-02, green **[V]**:

| `output-de25/images/` | Size | From |
|---|---|---|
| `u-boot.itb` | 728,168 B (`sha256 49f1c7dd…`, clean build 2026-09-02) | binman, U-Boot v2026.07 |
| `bl31.bin` | 53,304 B (`sha256 863073b2…`) | TF-A v2.15.0, `PLAT=agilex5` |
| `Image` | 20,711,432 B | Linux 7.2.2 (see §12b — the kernel-config switch landed in this pass's defconfig edit) |
| `socfpga_agilex5_de25nano.dtb` | 17,138 B | kernel DTS (D2.3, unchanged here) |
| `rootfs.ext4` → `rootfs.ext2` | 256 MiB | D2.1, unchanged here |

The FIT's `Created:` timestamp is `Sun Aug 23 16:00:00 2026` — `SOURCE_DATE_EPOCH` from
`BR2_REPRODUCIBLE=y`, not wall-clock, so the artifact is reproducible **[V]**. Confirmed in
practice: repeated `make de25` runs, hours apart and with a full kernel reconfigure between them,
produced byte-identical artifacts — `bl31.bin` is
`sha256 863073b2c0a9489ae04cbf077b5496975f7aa7f925a8397fad705bcb3c390bf1` across every run, and
`u-boot.itb` is byte-stable **within a build tree** — verified twice: two runs in the wave-2 tree
(728,176 B) and, after a full `distclean`, two runs in the clean tree including a
`uboot-dirclean` rebuild (728,168 B, `sha256 49f1c7dd…`) **[V]**. It is now also
**byte-stable across clean trees [V, DU3, 2026-09-14]**. At one commit (`933a2d2`), three
from-scratch `make O=<dir> mister_de25nano_defconfig && make O=<dir> BR2_JLEVEL=12 uboot` runs —
two into same-length paths (`…/DU3/a`, `…/DU3/b`, 30 characters) and a third into a path 25
characters deeper (`…/DU3/c-path-length-control-tree`, 55 characters), each rebuilding the aarch64
toolchain, TF-A and U-Boot from scratch — produced one `u-boot.itb`, 725,568 B,
`sha256 d5f487046ac9549349d918756c7bfc7611136d8966f8d047cfc484ca3a52ee97`, and one `bl31.bin`,
53,304 B, `sha256 2052e4c9a62c1a2a947ee20886c6419eb5f802a1338bd12e22a99c916cc0250c`. The build
path does not reach either artifact: `strings` finds no build path in any of the three FITs, and
the deep-path tree is byte-equal to the two shallow ones **[V]**.

The one input that does move the FIT is the **Buildroot version string baked into the cross
compiler**, and it tracks *this repository's* `git describe` — not the tree, the clock or the path.
`output-de25`, whose toolchain was built one commit earlier (`1b24868`), gives the same 725,568 B
at `sha256 f4e5c924dc20b51b2347dfd5786f7de23613ebfd445bd80009fcb19be6b1963e`, differing in exactly
**12 bytes [V, `cmp -l`]**: 8 ASCII bytes of the abbreviated commit hash inside the compiler banner
(`…gcc.br_real (Buildroot v2026.09.11-beta-31-g933a2d2-dirty) 15.3.0` against
`…-beta-30-g1b24868-dirty`), which U-Boot records verbatim as `CC_VERSION_STRING` for its `version`
command, plus the 4-byte crc32 of the `uboot` FIT node that covers them. Nothing else moves:
`dumpimage -l` reports the same `Created:` (`SOURCE_DATE_EPOCH`), the same three data sizes, the
same `atf` (`efc1cf2a`) and `fdt-0` (`64e75874`) crc32s, the same load addresses and config node,
and `U-Boot 2026.07 (Sep 04 2026 - 15:16:40 +0000)` is character-identical in all four builds.
`bl31.bin` is `sha256 2052e4c9…` in all four — TF-A does not record the compiler banner. The chain
is `work/buildroot/support/scripts/setlocalversion`, which — because `work/buildroot` carries no
`.git` of its own — reports *this* repo's describe → `BR2_VERSION_FULL` → gcc's
`--with-pkgversion` (`package/gcc/gcc.mk:78`) → U-Boot's `filechk_version.h` → the payload **[V]**.

(The table above is the 2026-09-02 pass. Both artifacts have moved since, across DU1, DU6 and the
intervening fragment and defconfig edits; the hashes in the two paragraphs here are the current
ones **[V, measured 2026-09-14]**, and what changed between the two passes was not re-derived
**[U]**.)

So the FIT is reproducible **per commit**, and a published `u-boot.itb` hash is only meaningful
beside the commit that produced it. **Method for the D2.8 release lane**, kept local — no DE25 leg
was added to `reproducibility.yml`, the Actions budget says so: two `O=` trees off one commit, then
`sha256sum images/u-boot.itb images/bl31.bin`; on a mismatch, `cmp -l` the two FITs, `dumpimage -l`
both, and `dumpimage -T flat_dt -p 0 -o <out>` the `uboot` payload out of each. If the delta is
confined to the compiler banner and the one crc32 that covers it, the cause is the toolchain's
version stamp and nothing else. The boot contract is unaffected either way — load addresses, config
node, crc32-only signature and DTB are what the checker asserts, not the hash. (History: 731,728 B
before the review fixes, 728,176 B after `CONFIG_BLOBLIST` came out and the mmc node grew.)

**Housekeeping done in the same pass:** `images/socfpga_agilex5_socdk.dtb` was a stale leftover from
before D2.3 (mtime predating this build by hours, from when the defconfig still pointed at
mainline's socdk placeholder). Buildroot never removes a stale artifact from `images/`, the
Makefile's `*.dtb` glob printed it as though it were current, and the card-image step could plausibly
have copied it. Deleted. **Worth a guard**: nothing in the build detects this class of leftover.

### 5b.1 Two build-cost facts worth knowing before someone thinks the build hung

- **`BR2_TARGET_UBOOT_USE_BINMAN=y` drags in a Rust toolchain.** It selects
  `host-python-jsonschema`, which needs `host-python-rpds-py`, which is a Rust extension, which
  needs `host-rust-bin`. On a cold host tree that is the single longest step of the whole DE25
  build and it looks nothing like a bootloader **[V, observed]**.
- **`BR2_PACKAGE_HOST_UBOOT_TOOLS_FIT_SUPPORT` is not `default y`, and without it `dumpimage` is
  silent.** `dumpimage -l u-boot.itb` printed *nothing* and exited **0** — a verification step that
  always passes and never checks anything. That is a worse failure than a crash. Found on the first
  build; the symbol is now in the defconfig with a comment saying why **[V]**.


**Artifacts after the TF-A console patch (2026-09-14, this tree):** `bl31.bin` 53,304 B
`sha256 f270b16f967998020fda69fe2caf3aac84d68d107a9446d19286aa9b827c6d42`, `u-boot.itb` 725,568 B
`sha256 0bbe02da1aec5a3833cee880f54ff2a2d9b9f1268f2d0b695459bcde50f147f0` — same sizes as the
unpatched build; the FIT's `atf` member changed, nothing else. The cross-tree identity measured
above (DU3) predates the patch and holds for the method; it has not been re-measured on three
clean trees since **[U, cheap: rerun DU3's recipe]**.

## 6. The FIT — checked against the factory SPL contract

### 6.1 What `dumpimage` says

```
FIT description: FIT with firmware and bootloader
Created:         Sun Aug 23 16:00:00 2026
 Image 0 (uboot)
  Description:  U-Boot SoC64
  Created:      Sun Aug 23 16:00:00 2026
  Type:         Standalone Program
  Compression:  uncompressed
  Data Size:    654016 Bytes = 638.69 KiB = 0.62 MiB
  Architecture: AArch64
  Load Address: 0x80200000
  Entry Point:  unavailable
  Hash algo:    crc32
  Hash value:   1806e9a2
 Image 1 (atf)
  Description:  ARM Trusted Firmware
  Created:      Sun Aug 23 16:00:00 2026
  Type:         Firmware
  Compression:  uncompressed
  Data Size:    53304 Bytes = 52.05 KiB = 0.05 MiB
  Architecture: AArch64
  OS:           ARM Trusted Firmware
  Load Address: 0x80000000
  Hash algo:    crc32
  Hash value:   690a1fc1
 Image 2 (fdt-0)
  Description:  socfpga_agilex5_de25nano
  Created:      Sun Aug 23 16:00:00 2026
  Type:         Flat Device Tree
  Compression:  uncompressed
  Data Size:    23176 Bytes = 22.63 KiB = 0.02 MiB
  Architecture: Unknown Architecture
  Hash algo:    crc32
  Hash value:   89c5e5a4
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

| §6.1 contract term | Required | Observed | |
|---|---|---|---|
| image `uboot` | `u-boot-nodtb.bin`, `type=standalone`, `arch=arm64`, `load = 0x80200000` (`CONFIG_TEXT_BASE`) | Standalone Program, AArch64, `0x80200000` | **[V]** |
| image `atf` | `bl31.bin`, `type=firmware`, `os=arm-trusted-firmware`, `load = entry = 0x80000000` | Firmware, OS "ARM Trusted Firmware", load `0x80000000`, and `entry = <0x80000000>` — read from the decompiled FIT, not assumed (`dumpimage -l` does not print `entry` for a firmware image) | **[V]** |
| image `fdt-0` | `u-boot.dtb`, description `"socfpga_socdk"` → **rename per board** | Flat Device Tree, description `socfpga_agilex5_de25nano` | **[V]** |
| config `board-0` | `default`; `firmware="atf" loadables="uboot" fdt="fdt-0"` | exactly that | **[V]** |
| signature | `algo = "crc32"`, no keys | `Sign algo: crc32:dev`, `Sign value: unavailable`; **no rsa anywhere in the file** | **[V]** |

**The whole FIT structure, decompiled (`dtc -I dtb -O dts`), contains ZERO occurrences of `rsa`,
`required` or `sha*`** — `grep -icE 'rsa|required|sha[0-9]'` → `0` **[V]**. The only integrity
material in the file is three `hash { algo = "crc32"; value = <...>; }` nodes and one
`signature { algo = "crc32"; key-name-hint = "dev"; sign-images = "atf","uboot","fdt-0"; }`.

The signature term is the one that could strand every board. The factory SPL is built with
`CONFIG_SPL_FIT_SIGNATURE=y` **[V `de25-boot-chain.md` §8.3]**, but the DTB carved from Terasic's
published SPL carries **no `/signature` node and no keys** **[V, same source]**, so
`fit_config_verify_required_sigs()` finds nothing required and an unsigned FIT is accepted. A
key-requiring FIT would fail on every board. Ours has a `crc32` integrity declaration and nothing
else — which is what the contract asks for.

Also settled at the desk and worth restating: `board_fit_config_name_match()` matches each
configuration node's **`description`** (`"board_%u"` from `socfpga_get_board_id()`), and
`fit_find_config_node()` falls back to `/configurations/default` when nothing matches, so a
**single-config FIT boots correctly regardless of board ID** **[V `de25-implementation-path.md`
§6.1]**. We leave `board-0`'s description at upstream's `board_0` for exactly that reason.

### 6.3 Address map — does anything collide?

The SPL stages the whole FIT at `CONFIG_SPL_LOAD_FIT_ADDRESS = 0x82000000` and then copies each
image to its `load` address **[V]**.

| Region | Range | Size |
|---|---|---|
| BL31 (`atf`, load = entry) | `0x8000_0000` → | 53,304 B (0xD038) |
| BL31 limit (TF-A `socfpga_plat_def.h:150`) | `0x8200_0000` | — |
| U-Boot proper (`uboot`, load) | `0x8020_0000` → | 650,048 B (0x9EB40) |
| FIT staging (SPL load address) | `0x8200_0000` → | 728,168 B (0xB1C68) total |
| DRAM (declared) | `0x8000_0000` – `0xBFFF_FFFF` | 1 GiB |

**No collision [V]:** BL31 ends far below `0x8020_0000`; U-Boot proper at `0x8020_0000` plus its
size ends far below `0x8200_0000`; the staged FIT starts at `0x8200_0000`, above both, and U-Boot
relocates itself to the top of DRAM immediately afterwards. `TF-A`'s `BL31_LIMIT` (`0x8200_0000`) is
exactly the FIT staging base, so the two never overlap even in principle.

The runtime kernel addresses are above all of it: `kernel_addr_r=0x82000000`,
`fdt_addr_r=0x86000000`, `scriptaddr=0x81000000` **[V, read from the built default environment]** —
by the time U-Boot proper loads a kernel there, the FIT staging copy is dead.

**Where `booti` moves the kernel's DTB [source-read 2026-12-01; board check owed, §11].**
`boot_relocate_fdt()` copies the DTB from `fdt_addr_r` to an allocation taken from the top
down. The factory 2025.01 U-Boot, booting the reference DE25 tree, put it at `0xBEAD_4000`, which
would be inside our `mister-core@b0000000` reservation, where a core's DMA would overwrite it.
Another DE25 MiSTer port hit the same thing and fixed it with `fdt_high`. Ours needs no
`fdt_high`. In v2026.07 the booti path (`boot/bootm.c:1043`) first calls
`boot_fdt_add_mem_rsv_regions()` on the kernel DTB. That call makes every no-map
`/reserved-memory` node an `LMB_NOMAP` reservation (`boot/image-fdt.c:119-137`). Our kernel DTB
marks no-map everything from `0x9DF0_0000` to the end of DRAM. So the DTB should land just below
`0x9DF0_0000`, inside the kernel's `mem=479M`. If a board shows otherwise, set `fdt_high` (and
`initrd_high`, if an initrd is ever added) below `0x9DF0_0000` in the default environment.

**U-Boot proper itself sits inside the FPGA's reservation.** After relocation, U-Boot runs from
the top of DRAM, which is inside `mister-core@b0000000`. That is harmless while nothing
configures the fabric before Linux. Once U-Boot loads the boot core (D2.9), a core that writes to
its window while U-Boot is still running would overwrite U-Boot. Hold the core in reset until
Linux starts, or keep U-Boot out of that range (`CONFIG_SYS_MEM_TOP_HIDE` or a lower
`ram_top`).

---

## 7. QSPI-write audit

The standard is [`de25-boot-chain.md`](de25-boot-chain.md) §7, rows 1, 5, 10, 11, 12. Values read
from the **resolved** `output-de25/build/uboot-2026.07/.config` — not from the fragment, because the
fragment is a request and kconfig is the answer.

**Read "off" precisely.** For most rows below the symbol is not merely `# ... is not set`: it is
**absent from the resolved config entirely**, because once `CADENCE_QSPI` and the SPI-NOR stack go,
the dependencies of `CMD_SF`, `SPI_FLASH*`, `DM_MTD`, `MTD_UBI`, `CMD_MTD`, `CMD_MTDPARTS`,
`CMD_UBIFS`, `ENV_IS_IN_UBI`, `ENV_IS_IN_SPI_FLASH` and `ENV_IS_IN_NAND` are unmet and kconfig drops
them. That is strictly stronger than "not set" — there is no line to flip **[V, observed]**. The
short form the task's checklist asks for:

```
$ grep -E 'CONFIG_ENV_IS_IN|CONFIG_SPL=|CONFIG_CMD_UBI|CONFIG_MTD|CONFIG_CMD_SF|CONFIG_CADENCE_QSPI' \
      output-de25/build/uboot-2026.07/.config
CONFIG_SPL=y
# CONFIG_CMD_UBI is not set
# CONFIG_ENV_IS_IN_EEPROM is not set
CONFIG_ENV_IS_IN_FAT=y
# CONFIG_ENV_IS_IN_EXT4 is not set
# CONFIG_ENV_IS_IN_FLASH is not set
# CONFIG_ENV_IS_IN_MMC is not set
# CONFIG_ENV_IS_IN_NVRAM is not set
# CONFIG_ENV_IS_IN_REMOTE is not set
# CONFIG_MTD is not set
# CONFIG_CADENCE_QSPI is not set
```

`CONFIG_ENV_IS_IN_UBI`, `CONFIG_CMD_SF` and every `SPI_FLASH*` symbol do not appear in that output
**because they no longer exist in the config at all**.

| Symbol | State | Can it write QSPI? | Verdict |
|---|---|---|---|
| `CONFIG_ENV_IS_IN_UBI` | **off** | **Yes — on LOAD, with no user action.** `env_ubi_load()` → `ubi_part()` → UBI attach on a blank MTD → `create_vtbl()` writes a layout volume | closed. §7 row 12's mandatory guard |
| `CONFIG_ENV_IS_IN_SPI_FLASH` | **off** (absent) | Yes — the environment would live in the QSPI | closed |
| `CONFIG_ENV_IS_IN_NAND` / `_MMC` | **off** | no (wrong media) / no | stated so a default flip cannot re-open them silently |
| `CONFIG_ENV_IS_IN_FAT` | **on**, `"0:1"` | no — SD only | the only env location. §5's fifth contract term |
| `CONFIG_CADENCE_QSPI` | **off** | **Yes — this is the only controller driver that reaches the flash** | closed. Lock 1 |
| `CONFIG_DM_SPI_FLASH` / `CONFIG_SPI_FLASH` | **off** (absent) | yes, via `sf`/MTD | closed. Lock 2 |
| `CONFIG_SPI_FLASH_MTD` | **off** | yes | closed |
| `CONFIG_SPI_FLASH_STMICRO` / `_SPANSION` | **off** | the actual `MT25QU128` chip driver | closed |
| `CONFIG_CMD_SF` | **off** | **Yes — `sf erase` / `sf write`.** Note it is `default y if DM_SPI_FLASH`, so it is **on** in the stock config | closed. Lock 3 |
| `CONFIG_CMD_SF_TEST` | **off** | yes — and its help text says "The test is destructive" | closed |
| `CONFIG_CMD_MTD` | **off** | **Yes — `mtd erase` / `mtd write`.** On in the stock config | closed |
| `CONFIG_CMD_MTDPARTS` | **off** | indirectly | closed |
| `CONFIG_CMD_UBI` | **off** | **Yes — `ubi part` auto-formats a blank MTD.** On in the stock config | closed |
| `CONFIG_CMD_UBIFS` | **off** | yes | closed |
| `CONFIG_MTD` / `CONFIG_DM_MTD` / `CONFIG_MTD_UBI` | **off** | the layers the above sit on | closed. Needed the §8 patch |
| `CONFIG_MTD_RAW_NAND` / `CONFIG_CMD_NAND` | **off** | no (no NAND on this board) | closed anyway |
| `CONFIG_SPL_SPI_LOAD`, `SPL_SPI_FLASH_MTD`, `SPL_DM_SPI_FLASH`, `SPL_MTD` | **off** | our SPL never runs, so these are inert either way | closed for tidiness |
| **`bootcmd_qspi`** (default env) | **absent** | **YES, AND THIS IS THE SHARPEST FINDING.** The stock `BOOTENV_DEV_QSPI` body in `include/configs/socfpga_soc64_common.h` is literally `"ubi detach; sf probe && … env select UBI; saveenv && ubi part root && …"` — a QSPI write *inside the default boot command*, reached by falling through `distro_bootcmd`. It is gated on `IS_ENABLED(CONFIG_CMD_SF)`, so turning `CMD_SF` off deletes the boot target **and** the env string | closed **[V, `boot_targets=mmc0` in the built default env]** |
| **`bootcmd_nand`** (default env) | **absent** | same shape, `env select UBI; saveenv; ubi part root` | closed (gated on `CMD_NAND`) |
| `linux_qspi_enable` (default env) | **present** | **Correction to an earlier draft of this table, which said "nothing invokes it".** Something does: `board_prep_linux()` in `arch/arm/mach-socfpga/board.c:194-197` runs `run_command(env_get("linux_qspi_enable"), 0)` on **every FIT-kernel boot**. The argument is the *gate*, not the caller — that block is `if (use_fit && IS_ENABLED(CONFIG_CADENCE_QSPI))`, and `CADENCE_QSPI` is compiled out, so the call site does not exist in our binary **[V, read]**. Belt-and-braces even if it did: the variable's body starts `if sf probe`, and `sf` is not a command here. (We boot via extlinux, not a FIT kernel, so `use_fit` would also be false — but that is the weakest of the three arguments and is not what this row rests on.) | **inert, and it is the Kconfig gate that makes it so** |
| `CONFIG_QSPI_BOOT` | **on** (inherited) | no. Despite the name it is a `boot/Kconfig` media choice consumed **only** by NXP Layerscape and i.MX code — every reference is under `arch/arm/cpu/armv8/fsl-layerscape`, `arch/arm/cpu/armv7/ls102xa` or `arch/arm/mach-imx` **[V, tree-wide grep]** | **inert, argued** |
| `CONFIG_SPI` / `CONFIG_DESIGNWARE_SPI` | **on** | no. A different controller (spi0/spi1 general-purpose pins), not the Cadence QSPI block behind the SDM | **inert, argued** |
| RSU (`cmd/rsu.c`, `CONFIG_CMD_RSU`) | **does not exist** in mainline v2026.07 | — | not applicable **[V, no such file]** |
| `CONFIG_SOCFPGA_SECURE_VAB_AUTH` | **off** | no | — |
| `CONFIG_BLOBLIST` | **off** | not QSPI — but it declared `0x7E000..0x7EFFF`, which covers TF-A's `PLAT_CPUID_RELEASE` (`0x7EFF0`) and `PLAT_SEC_ENTRY` (`0x7EFF8`) | closed. §4.4b — a latent RAM overlap, not a flash one, removed rather than argued |

**Second lock, outside Kconfig:** our board device tree declares no `&qspi` flash node and leaves
the controller at the SoC dtsi's `status = "disabled"`, so even a driver that somehow returned would
have nothing to bind to (§5).

**Third lock, outside U-Boot:** §7 row 11 — a Linux-side `fw_setenv` with an `fw_env.config` naming
an MTD device bypasses everything above. Nothing in this build ships `fw_setenv`
(`configs/mister_de25nano_defconfig` has no packages at all), but that is an accident of scope, not
a guard. §5's proposed release-blocking CI check ("the DE25 U-Boot config has `ENV_IS_IN_UBI` unset
and ships no QSPI-write command set") is still **unimplemented**; this table is what it should
assert.

---

## 8. The carried patches — three U-Boot, one TF-A

**The third U-Boot patch (2026-12-01):** `0003-arm-socfpga-sdmflash-command.patch` adds `sdmflash`
(`CONFIG_CMD_SOCFPGA_SDMFLASH`): info, read, erase in 64 KiB units, write in 4 KiB chunks, close,
range-checked against the 16 MiB flash, through TF-A's asynchronous calls (§14), plus the HPS
LED and the halts the update script ends on. It is a port of jclark/de25-nano-debian's command (MIT;
the licence is in the patch header) onto mainline v2026.07. Neither mainline U-Boot nor Altera's
fork has an equivalent: the fork's RSU code writes through `spi_flash_*`, which needs the flash
handed to the HPS, and the factory image keeps it with the SDM. §14 has the rest.


*(Heading said "one TF-A" until 2026-11-17 and "one U-Boot" until 2026-11-23.)*

**The second U-Boot patch (2026-11-23):**
`patches/uboot/0002-mmc-sdhci-cadence-pulse-resets-in-probe.patch`. In `sdhci_cdns_probe()`,
the bulk resets are asserted, held for 10 µs and then released; mainline only released them. On
Agilex 5 those resets are `combophy`, `sdmmc-ocp` and `sdhc-reset`, which land on real
PER0MODRST bits at offset `0x24` (§5.1). The factory SPL has already used this controller to load
`u-boot.itb`, and a release of resets that are already released does nothing. Terasic's tree
pulses the SDMMC reset in the same place. This is a precaution against the #318 symptoms that
are not explained by the caps mask (`-110` on voltage select). Drop it if a DE25 boots reliably
without it.

- **Verified by:** a standalone cross build of 2026.07 + `0001` + `0002` for this board (proper and
  SPL, no warnings), and the DTB checked with `fdtget`: three resets, offset `0x24`, caps mask
  CAPS0 `0x00200000` / CAPS1 `0x6`, timers okay. **Not run on hardware.**
- **Upstreamable**, not submitted.

**TF-A v2.16.0 (2026-12-01).** BL31's boot and crash consoles go to UART1, the header UART, which is
the change Terasic's own BL31 makes (§2). On v2.15.0 that took a carried patch,
`0001-plat-intel-agilex5-route-bl31-console-to-uart1` (2026-09-14). v2.16.0 has a build option for
it, `SOCFPGA_UART_CONFIG=1`, set in the defconfig, so the patch is gone. `bl31.bin` and
`u-boot.itb` hashes in §5b are from the v2.15.0 build with that patch alone.

v2.16.0 also brings upstream commit `9578fa2d` ("synchronize mailbox CIN update with doorbell"): a
mailbox command longer than the 32-word FIFO now has its write pointer published before each
doorbell. `sdmflash`'s 1,026-word writes are such commands (§14).

v2.16.0 builds libfdt and zlib from git submodules (`contrib/dtc`, `contrib/zlib`), which
Buildroot's git tarball leaves out (`git archive` packs no submodule content). `external.mk` fills
them:
- dtc from kernel.org's `dtc-1.8.1.tar.xz`, the exact release the submodule pins (tag `b9ba3602`
  → commit `8f48565e`), hashed in `arm-trusted-firmware.hash` from kernel.org's
  `sha256sums.asc`. Buildroot's own dtc is 1.7.2, older than the pin, also in 2026.11-rc3.
- zlib from Buildroot's `libzlib` source (1.4; TF-A pins 1.3.2), via
  `ARM_TRUSTED_FIRMWARE_PATCH_DEPENDENCIES` as qt5webengine does, so Buildroot's own
  `libzlib.hash` checks it. zlib reaches only BL2, which we build and do not ship: `bl31.elf` has
  no zlib symbol, and `bl31.bin` was identical with either version.

Buildroot 2026.11-rc3 still tops out at TF-A v2.12, so this pin and these two stay until a
Buildroot release carries TF-A ≥ v2.16 with its submodules.

**The TF-A patch, `0002` (2026-11-17; the number is kept, since docs cite it):**
`patches/arm-trusted-firmware/0002-plat-intel-agilex5-fpga-config-address-contract.patch`. It is
what lets a vanilla kernel program the fabric. One file, `plat/intel/soc/common/socfpga_sip_svc.c`,
Agilex 5 only:

| Change | Why |
|---|---|
| `FPGA_CONFIG_WRITE` also accepts a buffer inside the window `FPGA_CONFIG_GET_MEM` advertises | Stock BL31 rejects every address below `0x82000000`, which is that whole window. A mainline kernel allocates only from it |
| `FPGA_CONFIG_COMPLETED_WRITE` returns the address the caller submitted | Stock BL31 returns it with `0x80000000` subtracted. A mainline kernel matches completions by exact address |
| …unless a caller has requested SDM-remapper bypass | Vendor kernels and Linux v7.4's `intel,agilex5-svc` path submit `IOVA + 0x80000000` and expect the IOVA back. They always request bypass first, so the value they get back is the stock one. The request is remembered until reset. One thing does change for them: a submission that falls inside the advertised window is now accepted where stock rejected it, which is harmless ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §4.1) |

Nothing about what the SDM is told changes: BL31 still rebases the address and still programs the
remapper exactly as before. The trace is in
[`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §3.2 and the decision in
[ADR 0034](decisions/0034-de25-fpga-service-path.md).

- **Verified by:** a BL31 build for `agilex5` with zero warnings, a build for `agilex` to show the
  shared file still compiles there, and a host-side harness that drives the three patched functions
  through the mainline, vendor and out-of-range cases. **Not run on hardware.**
- **Not rebuilt through Buildroot.** The §5b hashes predate this patch. `bl31.bin` changes, and so
  does the `u-boot.itb` that wraps it; re-record §5b at the next `make de25`.
- **Known and left alone:** `intel_fpga_config_start()` calls the remapper helper with a zero
  argument, which makes BL31 read-modify-write the word at physical address 0. That is stock
  v2.15.0 behaviour, it is outside what this patch needs, and it is reported in
  [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §3.2.
- **Upstreamable**, not submitted. Sending it is the owner's call.

**`fpga load` as a bench diagnostic.** U-Boot's own FPGA load sends the same SMCs with a raw DDR
address, and is not affected by either mismatch as long as the image is loaded at or above
`0x82000000` and below `0xA0000000` (the SDM addresses 29 bits past the DDR base). `CMD_FPGA` is in
our build. It is not a product path ([`de25-boot-chain.md`](de25-boot-chain.md) §7b F1), but one
load at the prompt is test T1 in [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §8.

The U-Boot one:

`board/mister/de25nano/patches/uboot/0001-configs-socfpga_soc64-guard-mtdids-mtdparts-env.patch`.

Turning MTD off breaks the build:

```
include/configs/socfpga_soc64_common.h:133:19: error: expected '}' before 'CONFIG_MTDIDS_DEFAULT'
```

`CFG_EXTRA_ENV_SETTINGS` references `CONFIG_MTDIDS_DEFAULT` and `CONFIG_MTDPARTS_DEFAULT`
unconditionally in **all three** of its variants, and those symbols are
`depends on MTD || SPI_FLASH` (`cmd/Kconfig`) **[V]** — so they simply do not exist once a board
compiles the flash stack out. The patch wraps the two lines in a macro that expands to nothing when
neither symbol is defined. No functional change for any board that has MTD or SPI_FLASH; genuinely
upstreamable (not yet submitted).

**The alternative, if the owner prefers zero patches:** put `CONFIG_MTD=y` back. With no MTD device
driver compiled in (`CADENCE_QSPI`, all `SPI_FLASH_*`, `MTD_RAW_NAND` off) and no command that can
reach it (`CMD_MTD`, `CMD_MTDPARTS`, `CMD_UBI`, `CMD_SF` off), MTD would register zero devices and
be inert. That is a defensible row in §7 — it is just a weaker one than "absent from the binary",
and the consequence class here is brick-with-JTAG-recovery. **This is an owner call**; it is a
one-line change either way.

---

## 9. Boot flow as shipped

```
power-on
  -> SDM (hard microcontroller) reads QSPI  [factory, never ours]
     -> phase-1 HPS bitstream: pinmux + DDR handoff + the FSBL
        -> factory U-Boot SPL (Terasic, U-Boot 2025.01)
           - initialises DDR, prints its "DDR:" lines
           - reads /u-boot.itb from FAT partition 1 of the microSD
             (SPL_FS_LOAD_PAYLOAD_NAME under SPL_LOAD_FIT; boot partition 1)
           - stages the FIT at 0x82000000, copies:
                atf   -> 0x80000000   (and enters it)
                uboot -> 0x80200000
                fdt-0 -> passed to U-Boot as its control DTB
              -> BL31 (TF-A v2.15.0) -> U-Boot proper (v2026.07)   [ours]
                 - console on uart1 @115200 8N1 (serial0)
                 - DRAM from /memory in its own DTB (1 GiB @ 0x80000000)
                 - env from mmc 0:1 /uboot.env  (FAT; absent is fine, see §10)
                 - bootcmd = "run distro_bootcmd", boot_targets = "mmc0"
                   -> scans mmc 0, partition 1
                   -> finds /extlinux/extlinux.conf   (prefix "/" is tried first)
                   -> loads /Image and /socfpga_agilex5_de25nano.dtb
                   -> booti with the extlinux "append" line as bootargs
                      -> Linux, root=/dev/mmcblk0p2 loop=linux/linux.img
                         (the kernel pin is in configs/mister_de25nano_defconfig)
```

### 9.1 The exact environment we ship

Read from `u-boot-initial-env` of this build — not inferred **[V]**:

```
bootcmd=run distro_bootcmd
distro_bootcmd=for target in ${boot_targets}; do run bootcmd_${target}; done
boot_targets=mmc0
bootcmd_mmc0=devnum=0; run mmc_boot
boot_prefixes=/ /boot/
boot_syslinux_conf=extlinux/extlinux.conf
bootdelay=5
bootargs=console=ttyS0,115200 root=/dev/mmcblk0p2 rw rootwait
kernel_addr_r=0x82000000
fdt_addr_r=0x86000000
scriptaddr=0x81000000
mmcroot=/dev/mmcblk0p2
```

(Read with `make u-boot-initial-env` in `output-de25/build/uboot-2026.07` — the shipped build tree,
not a scratch copy. `mtdids` and `mtdparts` are **absent** from the environment, which is the visible
effect of the §8 patch.)

`boot_targets` is **`mmc0` and nothing else** — the `qspi` and `nand` targets are gone with
`CMD_SF`/`CMD_NAND`, which is what deletes `bootcmd_qspi`'s embedded `saveenv`-into-QSPI (§7).

`scan_dev_for_extlinux` tries `${prefix}extlinux/extlinux.conf` with `boot_prefixes = "/ /boot/"`,
so **`/extlinux/extlinux.conf` at the root of partition 1 is found first** **[V]** — which matches
the card layout.

### 9.2 Card contract (D2.4's other half — confirmations for that track)

| Item | Confirmed | Note |
|---|---|---|
| p1 FAT32, MBR (no GPT), label `DE25BOOT` | **yes** | U-Boot reads FAT on an MBR/DOS partition table; `CONFIG_DOS_PARTITION` is on. The label is not used by anything in U-Boot. Since 2026-11-24 p1's type is `0x1c` (hidden), which `part_dos.c` accepts like any non-zero type ([`de25-sdcard.md`](de25-sdcard.md) §1) |
| p1 holds `u-boot.itb`, `Image`, `socfpga_agilex5_de25nano.dtb`, `/extlinux/extlinux.conf` | **yes** | `/extlinux/...`, **not** `/boot/extlinux/...` — and `/` is the first prefix tried, so root-level is also the faster path |
| append `root=/dev/mmcblk0p2 loop=linux/linux.img ro rootwait console=ttyS0,115200 earlycon` (`rw`, no `loop=`, before 2026-11-24) | **yes** | extlinux's `append` **replaces** `bootargs` entirely; the fragment's `CONFIG_BOOTARGS` is only a hand-boot fallback |
| SD enumerates as **`mmc 0`** | **yes**, and now pinned | the board DTS declares `aliases { mmc0 = &mmc; }`; `boot_targets=mmc0`, `bootcmd_mmc0=devnum=0`, `ENV_FAT_DEVICE_AND_PART="0:1"` all agree |
| kernel format | **`Image`**, uncompressed | unchanged from D2.1 (`BR2_LINUX_KERNEL_IMAGE=y`). Nothing here needs `Image.gz`, and switching it would change three files at once |
| **MBR boot flag** | **already correct** | `scan_dev_for_boot_part` runs `part list mmc 0 -bootable devplist` and only falls back to `devplist=1` when **nothing** is bootable **[V, from the built env]**, so the flag is not inert — it *selects* which partition gets scanned. `genimage-sdcard.cfg` sets `bootable = "true"` on **p1 only** **[V, read]**, which is the right answer. The rule to keep: p1 bootable or nothing bootable; never p2 |
| `/extlinux/extlinux.conf` content | **matches** | `post-image.sh` generates `timeout 10` / `default de25` / `kernel /Image` / `fdt /socfpga_agilex5_de25nano.dtb` / `append root=/dev/mmcblk0p2 loop=linux/linux.img ro rootwait console=ttyS0,115200 earlycon` **[V, read]** — the same console and root this fragment's fallback `CONFIG_BOOTARGS` names |
| `uboot.env` on p1 | **not shipped, and should not be** | §10 |

---

## 10. The environment file — no seed, and the trace that says why

The question is whether a missing `uboot.env` on p1 is dangerous. **It is not, once
`ENV_IS_IN_UBI` is off, and the code path is short enough to state in full [V, v2026.07]:**

1. `env_fat_load()` (`env/fat.c`) does exactly two things on a missing file: prints
   `Unable to read "uboot.env" from mmc0:1...` and calls `env_set_default(NULL, 0)`, which loads the
   **built-in** environment into RAM. The only I/O it performs is `file_fat_read`. It returns
   `-EIO`. **No write, anywhere.**
2. `env_load()` (`env/env.c:172`) iterates the linker list. With `ENV_IS_IN_UBI` off there is
   **exactly one** driver compiled in, so there is no second location to fall through to —
   `env/ubi.c` is not in the binary at all.
3. On total failure `env_load()` sets `best_prio = 0` and `gd->env_load_prio = 0`
   (`env/env.c:222-227`), i.e. FAT. A later `saveenv` therefore prints
   `Saving Environment to FAT...` and **creates** the file on p1 — which is §7 row 5's assertion,
   satisfied without shipping anything.

**Recommendation: do not ship a seeded `uboot.env`.** A frozen copy on the card silently *overrides*
the compiled-in default environment forever after, so the next release's `bootcmd`, `bootargs` or
`boot_targets` change would be ignored on every already-written card — a staleness hazard we would
be adding for no safety benefit, since the branch it was meant to guard is not in the binary. If the
owner overrules this, the recipe is
`mkenvimage -s 0x2000 -o uboot.env <text>` (`CONFIG_ENV_SIZE=0x2000`), with
`BR2_TARGET_UBOOT_INITIAL_ENV=y` producing the exact default text to feed it. **Note that
`mkenvimage` is not built today** — it needs `BR2_PACKAGE_HOST_UBOOT_TOOLS_ENVIMAGE=y`, which is
deliberately off; only `FIT_SUPPORT` is on, for `dumpimage`.

---

## 11. First-boot serial expectations

Bring-up is a **read-the-console** exercise; nothing below is automatable yet.

**Capture the `DDR:` lines.** They come from the *factory* SPL's
`drivers/ddr/altera/sdram_agilex5.c`, which derives `hw_size` from `io96b_ctrl->overall_size`, caps
the DT-declared size at it, and prints
`DDR: Warning: DRAM size from device tree (...) exceeds the actual hardware capacity(...)` on a
mismatch **[V `de25-dts-rationale.md`, "Memory"]**. They are the **only** authority on this board's
real DRAM size — every "1 GiB" in this project is a vendor declaration awaiting exactly this
readout. A `DDR: Warning` means the constant in
`board/mister/de25nano/uboot-dts/socfpga_agilex5_de25nano.dts` (and the matching one in the kernel
DTS) is wrong.

Then, in order:

| Expect | Means |
|---|---|
| any output at all on uart1 @115200 8N1 | the alias/`stdout-path` pair is right. **Silence here is the failure this board file exists to prevent** |
| **`NOTICE:  BL31: v2.15.0…` lines on the header UART** | **expected as of 2026-09-14 — their absence is now a finding.** `SOCFPGA_UART_CONFIG=1` (TF-A v2.16.0; on v2.15.0 a carried patch did the same) points TF-A's boot and crash consoles at UART1 (`0x10C02100`, the header), which is exactly the one change Terasic's own BL31 makes against Altera's downstream branch. *Historical text follows — it described the unpatched build:* absence was not failure because TF-A's Agilex 5 platform registers its console at `PLAT_INTEL_UART_BASE`, which is `PLAT_UART0_BASE = 0x10C02000` **[V `plat/intel/soc/common/include/platform_def.h:156`, `plat/intel/soc/agilex5/include/socfpga_plat_def.h:154`, `bl31_plat_setup.c:61`]** — that is **uart0**, not the DE25's header UART at `0x10C02100`. So BL31 runs and says nothing on the cable you are watching. Do not read a missing BL31 banner as "BL31 did not run"; the thing that proves BL31 ran is the U-Boot banner on the next line, because U-Boot is BL33 and only BL31 gets there. (If you need BL31's own output, uart0 is exposed on the HPS header pins, or `PLAT_INTEL_UART_BASE` can be re-pointed in a TF-A rebuild — neither is needed for a normal bring-up.) |
| `U-Boot 2026.07 …` banner | the FIT parsed, BL31 ran, BL33 entered — i.e. the whole §2 pairing works. This is the [U] that only hardware closes |
| `DRAM:  1 GiB` | `dram_init()` took the `fdtdec` branch (§4.4). If instead U-Boot dies before the banner with `Missing SPL hand-off info`, `CONFIG_HANDOFF` came back on |
| `Loading Environment from FAT... ` then either `OK` or `Unable to read "uboot.env" from mmc0:1...` | §10. **`Loading Environment from UBI` must NEVER appear.** If it does, stop and do not boot again until the config is fixed — that message means the QSPI is being attached |
| `MMC:  mmc0@10808000: 0` | the SD controller bound and is device 0 |
| `Scanning mmc 0:1...` / `Found /extlinux/extlinux.conf` | §9's boot path |
| `Retrieving file: /Image` … `Retrieving file: /socfpga_agilex5_de25nano.dtb` | the card layout matches |
| `Loading Device Tree to 00000000XXXXXXXX` | the address must be below `0x9DF0_0000` (§6.3). An address of `0x9DF0_0000` or above means it is in the FPGA reservations: set `fdt_high` |
| `Starting kernel ...` | hand-off to Linux 7.2.2 |

**Do not** run `saveenv`, `sf`, `mtd` or `ubi` on the first session. The first three do not exist in
this build; typing them should produce `Unknown command` — which is itself a useful confirmation of
§7 and is worth capturing in the log.

---

## 12. Status ledger

| Claim | Tag |
|---|---|
| The build produces `images/u-boot.itb` and `images/bl31.bin` from mainline sources | **[V]** — this build |
| The FIT matches the §6.1 factory-SPL contract: images, load addresses, default config, crc32-only signature, no keys | **[V]** — `dumpimage`, §6 |
| No load or save path in this U-Boot can write the QSPI | **[V, config-traced]** — §7 |
| The stock `BLOBLIST_FIXED` region overlapped TF-A's secondary-CPU handshake words, and no longer exists in this build | **[V]** — §4.4b |
| U-Boot's SD access uses socdk's silicon-validated Agilex 5 PHY timings, at default speed only | **[V, config-traced]** — §5.1. Whether those timings suit *this* board is **[U]** until hardware |
| `# CONFIG_SPL is not set` does not work; SPL is compiled and nothing of it is shipped | **[V]** — §4.5, closes §8 Q6 |
| `boot_targets` contains only `mmc0`, and `bootcmd_qspi`'s embedded `saveenv` is gone | **[V]** — built default env |
| U-Boot 2026.07 + TF-A v2.15.0 boot this board under the factory SPL | **[V, #318, 2026-11-24]** — 10 of 10 cold boots on one board. *As written:* **[U]** — needs hardware. ADR 0029 D4. Narrowed 2026-09-14: the factory pairing is U-Boot `2025.01-gd0f8813fd6bf` + TF-A `v2.12.0` (Terasic's build of Altera's downstream branch), read from the FIT in Terasic's factory SD image; the SPL→BL31→BL33 interfaces between those and ours are the generic FIT/`bl_params` ones, so this is a compatibility question, not a contract question |
| The factory SPL accepts our unsigned crc32 FIT | **[V by reference, 2026-09-14]** — the `u-boot.itb` on Terasic's factory SD image (`de25_nano_revA_sdcard_console_v1.1.img`, partition 1) is itself crc32-only with **no signature value**: images `uboot`@`0x80200000` / `atf`@`0x80000000` / `fdt-0`, configuration `board-0`, "Sign algo crc32:dev" — byte-for-byte the shape `dumpimage -l` prints for ours (§6.1). Its U-Boot banner names the build (`2025.01-gd0f8813fd6bf`, the head of Terasic's public `de25-nano-v2025.01` branch), whose defconfig sets `SPL_FIT_SIGNATURE=y` with no keys in the SPL DTB, i.e. hash-only verification. Terasic's card boots on factory flash, so the factory SPL demonstrably accepts this shape. Residual [U]: nobody has booted a *third-party* FIT under an *untouched* factory flash — reports from another DE25-Nano port all involve a reflashed QSPI |
| The SD controller works with our conservative `&mmc` block | **[V, #318]** — after the fixes of 2026-11-24 (the carried patch `0002`, §8). *As written:* **[U]** — needs hardware |
| DRAM is 1 GiB at `0x8000_0000` | **[U, vendor declaration]** — the `DDR:` lines settle it |
| The TF-A v2.15.0 tag signature is authentic | **[V, DU6 2026-09-14]** — verified against the tagger's self-published key; the hash file header records the fingerprint and the trust anchor |
| Nothing else in the release writes QSPI (Linux side, `fw_setenv`, updater) | **[policy, partially enforced]** — `de25-boot-chain.md` §5; `external.mk` hook + `ci-tests.sh` check (DU2, 2026-09-14) |

---

## 12b. One change here that is not about U-Boot

The DE25's Buildroot configuration (`configs/mister_de25nano_defconfig`) is shared by three
tracks working in parallel, and the kernel track deliberately did not touch it — the kernel-config
commit's message says *"The defconfig switch (custom config + fragment, delete
de25nano/linux.fragment) lands with the U-Boot track's defconfig edit."* So this pass also lands
it:

```
# BR2_LINUX_KERNEL_USE_ARCH_DEFAULT_CONFIG is not set
BR2_LINUX_KERNEL_USE_CUSTOM_CONFIG=y
BR2_LINUX_KERNEL_CUSTOM_CONFIG_FILE=".../board/mister/de25nano/linux.config"
BR2_LINUX_KERNEL_CONFIG_FRAGMENT_FILES=".../board/mister/common/linux-mister.fragment"
```

Rationale, measurements and per-subsystem justification are that track's
([`de25-kernel-config.md`](de25-kernel-config.md)), not this one's.
`board/mister/de25nano/linux.fragment` is referenced by nothing once this lands and is `git rm`'d
in the same commit.

---

## 13. Owner decisions this raises

1. **The carried U-Boot patch (§8)** vs putting `CONFIG_MTD=y` back and arguing inertness. One line
   either way.
   Disposition (2026-09-14): keep the carried mtdids/mtdparts guard patch — one line, inert argument not needed.

2. **`CONFIG_HANDOFF` off + a declared 1 GiB (§4.4)** vs `CONFIG_BLOBLIST_ADDR=0x72000` and taking
   the measured size from the factory SPL. Recommendation: as shipped; revisit only if the board
   reports the wrong size.
   Disposition (2026-09-14): HANDOFF off + declared 1 GiB as shipped.

3. **The `&mmc` block (§5.1)** — socdk's silicon-validated PHY timings, but default speed only at
   25 MHz. It is the first knob to turn if the card misbehaves, and §5.1 has both the diagnosis
   order and the two-step lift back to 50 MHz high speed (both stages together, since 2026-11-17). Faster than that needs the DE25's real
   vqmmc GPIO, which is a hardware-session observation.
   Disposition (2026-09-14): &mmc at 25 MHz as shipped.

4. **No seeded `uboot.env` (§10).**
   Disposition (2026-09-14): no seeded uboot.env.

5. **`CONFIG_FS_EXFAT=y`** anticipates §8 Q7 resolving toward exFAT on p2. If p2 stays ext4 forever,
   this line can go.
   Disposition (2026-09-14): keep FS_EXFAT=y (ADR 0029 D11 makes the two-stage exFAT layout the target).

6. **`DISTRO_DEFAULTS` is deprecated upstream.** Migrating to `BOOTSTD_DEFAULTS` is a separate,
   testable change; doing it now would mean bring-up debugs two new things at once.
   Disposition (2026-09-14): stay on DISTRO_DEFAULTS until first boot, naming BOOTSTD_DEFAULTS as the migration target.

7. **The §5 CI check** ("`ENV_IS_IN_UBI` unset and no QSPI-write command set") is still
   unimplemented. §7 is the assertion list it should encode.
   Disposition (2026-09-14): done — external.mk MISTER_UBOOT_DE25_QSPI_AUDIT (DU2, 2026-09-14).

---

## 14. The one-time QSPI update (2026-12-01)

What it does: on a board whose flash does not yet hold this generation's image, the first boot
of a card that carries the image writes it, then asks for a power cycle. The image is the whole
flash from offset 0, SDM firmware included, so a factory board (25.1.1 firmware, FPGA-first
design) ends up on the generation's firmware and HPS-first phase-1 (ADR 0035, "SDM firmware").

| Part | Where | Role |
|---|---|---|
| `sdmflash` | patch `0003`, `CONFIG_CMD_SOCFPGA_SDMFLASH=y` in `uboot.fragment` | the SDM's QSPI mailbox commands through BL31's asynchronous SiP calls (below); also the HPS LED and the final halt |
| BL31 | TF-A **v2.16.0** | needed for writes: upstream `9578fa2d` publishes the mailbox write pointer before each doorbell, which a 1,026-word write command depends on |
| preboot | `CONFIG_PREBOOT` in `uboot.fragment` | sources `de25-qspi/flash.scr` from p1 if it is there, on every boot |
| `flash.scr` | `board/mister/de25nano/de25-qspi-flash.cmd`, wrapped by `post-image.sh` | acts only when `de25-qspi/write-on-boot.rpd` is on p1 |
| the image | `package/de25-qspi-image` (`BR2_PACKAGE_DE25_QSPI_IMAGE`, **on** in the defconfig since 2026-12-01) | downloads Altera's 26.3 DE25-Nano `ghrd.hps.jic` and `ghrd.hps.rbf` from rocketboards (pinned SHA-256s), and `jic2rpd.py` converts the `.jic` into the raw flash bytes, 2,502,656 B (below) |
| the request | `de25-qspi/write-on-boot.rpd` + `write-on-boot.txt` (its crc32), staged by `post-image.sh` | only when that package is on; otherwise the card carries the script and no request |
| the audit | `MISTER_DE25_QSPI_PREBOOT` in `external.mk` | the build fails if `sdmflash` is compiled in and `CONFIG_PREBOOT` is not that exact line |

**The script, in order.** Each step runs only if all before it passed.
1. Load the request and its crc32. The size must be a multiple of 4 and at most 16 MiB, and the
   crc32 must match.
2. **Delete the request** before the flash is touched. Whatever happens next, nothing reruns by
   itself.
3. Read the whole flash twice and compare the two reads, so the backup JTAG recovery depends on
   is not a silent misread. If its start already equals the image, say so and boot on: nothing
   is written.
4. Save the whole old flash to p1 as `de25-qspi/saved-<crc32>.rpd`, unless that file is already
   there, then read it back and check its crc32.
5. A test write that changes no bit: write `0xFF` over the last 4 KiB block. On NOR flash,
   programming only clears bits, so all-ones changes nothing (MT25QU128 has no on-die ECC to
   disturb). It sends the same 1,026-word command the real write uses, before anything is
   erased.
6. Erase all 16 MiB, write the image, read it back and compare. On a failure here, erase and
   write once more.
7. Success: `sdmflash halt ok`, which repeats the power-cycle instruction on serial and holds the
   LED steady. The SDM reads the flash only at power-on.
8. Failure: record the step in `de25-qspi/write-on-boot-failed.txt` (if p1 has room for it).
   After the erase: `sdmflash halt fail`, with the JTAG instructions, the saved file's name and a
   fast-blinking LED. Before the erase, if an SDM command failed: `sdmflash halt cycle`, with a
   slow-blinking LED and a request to power-cycle. Booting Linux then could meet a mailbox BL31
   left mid-command, and a power cycle clears it. The request is already gone, so the next boot
   is normal. Before the erase with every SDM command fine (a FAT or crc problem): boot on.

**What the user sees.** All of this runs in U-Boot, before Linux, so before the exFAT partition is
grown and before anything lights HDMI. **The screen stays blank throughout; that is expected.**
The HPS LED is the only signal without a serial cable:

| HPS LED | Meaning |
|---|---|
| on, then blinking | checking, reading, saving, writing. Do not unplug |
| steady on, nothing else happening | done. Unplug the power, wait five seconds, plug it in again |
| slow blink (1 Hz), forever | stopped before any erase. Power-cycle; the board boots normally |
| fast blink (5 Hz), forever | failed after the erase: the board needs a JTAG reflash |
| off, then Linux boots | nothing written (already up to date, or a FAT/crc problem) |

Once Linux runs, its `hps_led0` (gpio-leds) owns the same LED and blinks it for its own
reasons; that is not the update.

The whole update takes a few minutes, most of it the read and the 16 MiB save. The script turns
Ctrl-C off while it runs, and both halts are C loops, so a stray key on serial cannot cut a step
short.

**How `sdmflash` talks to the SDM.** BL31's synchronous `INTEL_SIP_SMC_MBOX_SEND_CMD` waits about
0.4 s for a reply. After that it returns a timeout and leaves the late reply in the mailbox for
the next command, with the same job ID, so every reply after it is off by one. A 64 KiB erase can
take up to about 1 s. So `sdmflash` uses TF-A's asynchronous calls instead
(`ALTERA_SIP_SMC_ASYNC_QSPI_*`, `0x420000CC`–`D4`, SVC v3, on by default for agilex5). Each job
gets its own ID (client 2, jobs 0–14) and is polled with `ALTERA_SIP_SMC_ASYNC_RESP_POLL` against
its own deadline: 15 s per 64 KiB erase (about 1 s at most for a 64 KiB sector, but 6.4 s if the
SDM erased it as sixteen 4 KiB sub-sectors), 5 s for anything else. A job past its deadline is
still polled for up to 60 s more. Its late reply must be collected: TF-A frees a job's
descriptor only when a poll finds its reply, and a later job reusing the ID would otherwise take
that stale reply as its own. With no reply at all, every later call fails at once and
`sdm_wedged=1` is set. Note that a poll returns
`STATUS_ERROR` (4) both for "not yet" and for a parser error (`smc_ret()` with no arguments), so
`sdmflash` treats 4 as pending until the deadline.

**What it does not guarantee.** Steps 5–6 are the exposed window (gate B4). A power cut there
leaves a flash the SDM cannot start from, and the board needs a JTAG reflash: the saved file or
the factory image (`docs/user/de25-recovery.md`). The LED is `portb` 17 on HPS `gpio1`, enabled in
our U-Boot device tree for this alone; whether the pin is muxed to the LED before our image is
in the flash depends on the phase-1 already there, which is unverified.

**The image (2026-12-01).** The owner chose Altera's stock 26.3 image over merging our own SPL. It
has been run on this board, it can be checked by hash, and recovery is a public file. A `.jic` is
the Programmer's container, not a flash image:
- a header of tagged records: `JIC`, the Programmer version, device `A5EB013BB23BCS`, flash
  `MT25QU128`;
- record `0x1C`: a 12-byte sub-header, then the 16 MiB flash image with **every byte
  bit-reversed**;
- a trailer and a checksum.

Writing the file as it is would put that header at flash offset 0. `jic2rpd.py` instead takes
record `0x1C`, un-reverses the bits and checks the result byte for byte against `ghrd.hps.rbf`:
four identical SDM firmware (CMF) copies at `0x0`/`0x80000`/`0x100000`/`0x180000`, the HPIO and
HPS sections at `0x200000`, and `0xFF` everywhere else. It also checks HPS IO hash `DF9589F2…4B1F`
at `0x200348`, then trims the trailing `0xFF`: the script erases all 16 MiB first, so the flash
ends up identical. No Quartus is involved, so CI builds it like any other package.

**Licence.** The baseline's licence (pinned in `de25-qspi-image.hash`) is MIT-style: Altera
devices only, which this image is, plus export-control terms. The image also carries Altera's
U-Boot SPL, which is GPL-2.0, so a release that ships it names its source: Altera's
`u-boot-socfpga` at the 26.3 GSRD tag.

**Owed** *(the package is on by owner decision, 2026-12-01; these gate telling users it is safe)*:
- Altera's SPL loading our `u-boot.itb` from the hidden `0x1c` p1 (gate B6): JTAG-load
  `ghrd.hps.jic` on the owner's board and boot our card, with no flash write;
- one run on the owner's board with JTAG at hand. That run also measures the window, the read
  time and the slowest sector erase, and checks the LED;
- the asynchronous calls and TF-A v2.16.0 on hardware: both are new since the #318 tester's runs;
- **`reset` in U-Boot and `reboot` in Linux under v2.16.0**, before a tester gets it. v2.16 turns
  the MMU off before sending the SDM its reset command (`socfpga_psci.c`, Altera commit
  `1b4506bc`), which takes a spinlock with exclusive accesses to non-cacheable memory. If the
  interconnect has no global monitor for that, reboots hang (power-cycle recovers; not a
  brick). The fix would be a small patch moving `disable_mmu_icache_el3()` after the send;
- the read of a board whose flash the SDM has handed to the HPS. If `sdmflash` cannot open that
  flash, step 3 fails before any erase and the board boots on, which is safe. But a later
  generation would then need another route (D2.16).


## 15. The Menu core and a picture, on every boot (2026-12-01)

The owner's choice, for parity with the DE10-Nano: U-Boot loads `menu.rbf` on every boot and
puts a picture on HDMI before Linux starts. `CONFIG_PREBOOT` runs `de25-boot/core.scr` (from
`board/mister/de25nano/de25-boot-core.cmd`) after the QSPI update's `flash.scr`. A failure at any
step leaves the board dark and boots on. **Not run on hardware yet**; the other DE25 port reported
that `fpga load` in U-Boot wedged its SDM (`de25-boot-chain.md` §7, F1), so this is the first thing
the owner's board run tests.

Steps, in order:

1. **One-way off switch.** Before its first load the script writes `de25-boot/core-trying` on p1.
   Stage 1 (`/usr/libexec/mister/boot-core`) replaces it with `core-ok` once Linux runs. If
   `core-trying` is still there at the next boot, the last load never reached Linux and the script
   stops loading. Deleting `core-trying` re-enables it. Once `core-ok` exists, U-Boot writes nothing.
   A load that returned (refused, or stopped by a later check) removes `core-trying` at once: it
   did not hang. The switch guards only the first load; after that, see the next point.
2. **The core.** `menu.rbf` from the data partition's root (`/media/fat/menu.rbf`, as on the DE10),
   or, on the install boot only, `mister-payload/menu.rbf` on p1. So deleting `/media/fat/menu.rbf`
   (from any PC) turns the whole step off. Between 64 KiB and 16 MiB, or it is not loaded.
3. **Pairing.** The core's HPS IO hash (pointer at 0x408, hash at +0x374) must equal the one in
   the flash at 0x200348, which `sdmflash read` fetches (read only). A mismatch would make the SDM
   refuse the core (the factory 25.1.1 firmware refuses 26.3 cores), so the script skips the load.
4. **The picture**, decompressed to 0xA100_0000 (inside `mister-fb`'s reservation, past `/dev/fb0`'s
   8 MiB, so fbcon and `MiSTer_fb` never touch it). The install warning (the DE10's, at 1080p)
   when LBA 1024 holds the installer flag, the MiSTer Kun boot screen otherwise.
5. **`fpga load`**, then `bridge enable`, then 1 s of settle. U-Boot's `fpga load` asks BL31 for a
   *partial* configuration (flag bit 0), and BL31 re-enables the bridges only after a full one, so
   without `bridge enable` the first shell read would meet closed bridges (an SError). Found by the
   review of this change, from the sources; Linux's loader requests a full configuration.
6. **The shell**, as its documentation orders: SHELL_MAGIC `0x41355348`, SHELL_GEN `0x00010002`,
   SHELL_CAPS `0x1F`; TICKS over 100 ms within 2 % of 50 MHz; then FABRIC_CTRL 1 and wait for
   SHELL_STAT bit 2.
7. **RUN 1 and the scan-out** (MAGIC `0xDE25FB5A`): 1920×1080, stride 7680, base 0xA100_0000, CTRL 1.
   The fabric drives 1080p60 and sets up the ADV7513 itself. U-Boot leaves GPO alone, so the core
   stays in reset: its DDR sweep (0xA400_0000 up) never runs under U-Boot.
8. **`de25_boot`** becomes `de25.boot_core=loaded`; `extlinux.conf`'s `append` carries
   `${de25_boot}`, which U-Boot expands.

**Linux side.** Stage 1's `boot-core` hook runs only on `de25.boot_core=loaded`. It marks `core-ok`;
then, unless the installer flag is armed, it stores DDR_CTRL 0 and waits for SHELL_STAT bit 1
(ddr_idle), so Main v0.6.9 never loads over a running master. That ends the picture a few seconds
into Linux. The install boot keeps it (no Main runs there); the installer runs `boot-core quiesce`
before its reboot, and `/etc/init.d/S13fabric-quiesce` does the same at every shutdown, because a
warm reset that cuts a burst off mid-flight may hang the HPS (`de25-fabric-interface.md`). A Main that adopts the U-Boot-loaded core (the
next pin) makes the handover unnecessary; drop it then.

**Writing these scripts.** U-Boot's (old) hush has two traps, both found by running this one in
a sandbox U-Boot with the board's registers and flash mocked in RAM: `<` and `>` are taken as
redirections, so an `itest a > b` line is skipped without a word (use `-gt`, `-lt`); and in a bare
`a && b || c`, `c` never runs when `a` fails (`if a && b; then` is fine). Every branch of
`core.scr`, including the off switch, the pairing check, a bad clock and a refused load, was run
that way on 2026-12-01.

**Owed on the owner's board:** `fpga load` from U-Boot (F1); SHELL reads after it (the bridges must
be up); the TICKS window; the picture; boot time added (the flash read and the 1 s settle); a warm
`reboot` reloading cleanly ("Timeout hdskack" from BL31 is expected there, `de25-fabric-interface.md`).
