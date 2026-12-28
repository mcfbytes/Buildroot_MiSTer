# DE25-Nano kernel configuration — the diet, and the shared MiSTer driver set

This page says what the DE25-Nano's kernel is built from, what each group of options is for, what is
left out on purpose, and what to re-check when the kernel version moves.

**Status as of 2026-12-23.** Kernel pin 7.4 final, since 2026-12-21. The configuration has booted on
the tester's board (issue #318) since 2026-11-24 and on the owner's board since 2026-12-04, on 7.4
release candidates. The sensor test of 2026-12-23 (§4.1) used options and patches added after the
move to 7.4 final, so 7.4 final has run on the owner's board too **[I: the test record does not
name the version]**. How the configuration came about is in [`de25-history.md`](de25-history.md).

Neighbours: the patch series is [`linux-patches/README.md`](../board/mister/de25nano/linux-patches/README.md),
the device tree is [`de25-dts-rationale.md`](de25-dts-rationale.md), core loading through the kernel is
[`de25-fpga-reconfig.md`](de25-fpga-reconfig.md). Tags: **[V]** verified, **[I]** inference,
**[U]** unverified.

**Files this document describes**

| File | Layer | What it is |
|---|---|---|
| [`board/mister/de25nano/linux.config`](../board/mister/de25nano/linux.config) | kernel `CONFIG_*` | the DE25's **base**: arm64 + Agilex 5 + boot path + FPGA stack + the "not a distro kernel" exclusions. A minimal defconfig, DE10 style. |
| [`board/mister/common/linux-mister.fragment`](../board/mister/common/linux-mister.fragment) | kernel `CONFIG_*` | the **arch-neutral MiSTer personality**, shared: input/HID, Bluetooth, Wi-Fi, USB, sound, filesystems, netfilter, LEDs, RTC. |
| [`configs/mister_de25nano_defconfig`](../configs/mister_de25nano_defconfig) | Buildroot `BR2_*` | names both of the above (§7); rationale in [`docs/buildroot-config.md`](buildroot-config.md) §6.5. |

The script that checked the fragment against the DE10 was removed; §6 keeps its method.

> **Kernel pin: 7.4.** `BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE="7.4"` in
> `configs/mister_de25nano_defconfig`. The DE25 needs v7.4 for its SD6HC (SD card controller) driver and follows
> its Agilex 5 service path ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §6.3).
> The pin is hand-managed: it is **not managed by Renovate** and is not tied to the RT kernel's
> `linux-rt.hash`, although the RT kernel is on 7.4 too since 2026-12-21.
> `board/mister/de25nano/patches/linux/linux.hash` is a DE25-local file holding one sha256. For a
> release (7.4 since 2026-12-21) it is transcribed from kernel.org's signed `sha256sums.asc`; for a
> cgit `-rc` snapshot it was hand-computed TOFU, because no signed manifest exists. `BR2_DOWNLOAD_FORCE_CHECK_HASHES=y` stays, because
> `scripts/check-defconfigs.sh` requires both boards to agree on it.
>
> To move the pin: edit the version, put its sha256 from the `gpg --verify`'d
> `https://cdn.kernel.org/pub/linux/kernel/v7.x/sha256sums.asc` into that file (an `-rc` pin:
> `sha256sum dl/linux/linux-<pin>.tar.gz`), and re-run the patch series
> (`board/mister/de25nano/linux-patches/README.md`, last section). At 7.4 the series applies at
> zero fuzz and every requested config line survives `olddefconfig` (§8).

## 1. Why this is a MiSTer kernel and not a distro kernel

The DE25 kernel is a **minimal defconfig** plus a shared MiSTer fragment, not arm64's in-tree
`defconfig`. A distro-style config builds ~50 unrelated SoC families, PCI, ACPI, DRM/GPU, KVM,
enterprise NICs and media capture, and leaves out what MiSTer needs (`hidraw`, `joydev`, `uinput`,
`hid-nintendo`, `hid-playstation`, `xpad`). None of that is visible in a green build.

The owner's rule: *most module settings should be the same for driver support between the two
kernels.* The result, measured:

| | arm64 in-tree `defconfig` (what this replaced) | DE25 (7.4, 2026-12-23) [V] |
|---|---|---|
| installed `.ko.xz` | 1,640 files, 90 MB | 120 files: 108 in-tree, 12 out-of-tree |
| kernel image | 41.9 MB | `Image` 23.8 MB |

The last file-by-file comparison with the DE10 was at 7.3 (2026-10-19): the module name sets were
identical except for the 7.x-only `rtw89` USB drivers, the DE10-only out-of-tree packages and
`ledtrig-timer`. It has not been repeated at 7.4 **[U]**. The image also carries the DE10's
out-of-tree drivers (xone, rtl8852cu, aic8800), in a 512 MiB rootfs (`BR2_TARGET_ROOTFS_EXT2_SIZE`).

## 2. The split, and the one rule that defines it

```
   board/mister/de25nano/linux.config          board/mister/de10nano/linux.config
   ┌──────────────────────────────┐            ┌──────────────────────────────┐
   │ arm64, Agilex 5 IP, boot     │            │ arm, Cyclone V IP, boot path,│
   │ path, FPGA/SDM stack,        │            │ MiSTer_fb + MiSTer audio,    │
   │ distro-cruft exclusions      │            │ Cyclone V FPGA mgr/bridges,  │
   │      (80 setting lines)      │            │ AND all of the shared set    │
   └──────────────┬───────────────┘            │ inline                       │
                  │ merge_config -m            └──────────────┬───────────────┘
                  ▼                                           ┆ does NOT consume
   ┌────────────────────────────────────────────────┐         ┆ the fragment
   │ board/mister/common/linux-mister.fragment      │ ┄┄┄┄┄┄┄┄┘
   │ input/HID · Bluetooth · Wi-Fi · USB · sound ·  │
   │ filesystems · netfilter · LEDs · RTC · block · │
   │ modules · diagnostics      (435 setting lines) │
   └────────────────────────────────────────────────┘
```

Line counts are `grep` counts of setting lines on 2026-12-23. Base and fragment share **no**
symbol: one home per symbol, so the Buildroot merge emits no warnings by construction.

At the time the fragment was written, 404 of its 409 lines appeared verbatim in the DE10's own
file. The other five were menu-gate sentinels (`USB`, `USB_HID`, `HID`, `INPUT`, `WLAN`) that the
DE10 gets from a Kconfig `default` or a `select`; each was checked against the DE10's resolved
config. That check has not been re-run on the current files [U].

**The rule.** A symbol belongs in the shared fragment if and only if:

1. it is **not** arch- or SoC-specific. Anything naming an on-chip IP block (`8250_DW`,
   `I2C_DESIGNWARE_*`, `GPIO_DWAPB`, `DW_WATCHDOG`, `MMC_SDHCI_CADENCE`, `PL330`, the FPGA manager,
   the SoC clk/reset drivers) stays in the board's own file, even when both boards have the same
   IP; **and**
2. the **DE10's resolved `.config` has exactly that value**; **and**
3. the symbol **exists in both kernel trees** (DE10 on 6.18.y, DE25 on 7.4).

Rule 2 is what makes the fragment a no-op on the DE10 (§6). Rule 3 stops a version-skewed line
from being a silent no-op on one board (§9).

---

## 3. The shared fragment, subsystem by subsystem

Section numbers below match the section banners in the file.

### 3.1 Core kernel personality (§1 of the file)
`SYSVIPC`, `HIGH_RES_TIMERS`, the `TASK*`/`TASKSTATS`/`PROFILING`/`RELAY` accounting set,
`IKCONFIG` + `IKCONFIG_PROC`, `LOG_BUF_SHIFT=14`, `CGROUPS` + `CPUSETS` + `NAMESPACES`,
`BLK_DEV_INITRD`, `SYSFS_SYSCALL`, `EXPERT`.

* `IKCONFIG_PROC` gives `/proc/config.gz`, the only way to answer "what is in the kernel on this
  board" from the board itself.
* `IRQ_TIME_ACCOUNTING` is not stock and not a default; it is shared with the DE10 and the RT
  kernel ([`kernel-config-deltas.md`](kernel-config-deltas.md) D15).
* `HZ_1000` is a MiSTer latency posture. The generic `kernel/Kconfig.hz` choice defaults to
  `HZ_250`.
* `# CONFIG_SUSPEND is not set`. `SUSPEND` is `default y` wherever `ARCH_SUSPEND_POSSIBLE`, so the
  explicit off is required.
* **Sandboxing: `SECCOMP`, `SECURITY` + `SECURITY_LANDLOCK`, `CGROUP_PIDS` and `JUMP_LABEL` on;
  `INTEGRITY` off** (the DE10's delta D13 in [`kernel-config-deltas.md`](kernel-config-deltas.md)).
  With seccomp on, a board that ships openssh keeps Buildroot's default OpenSSH sandbox (openssh
  10.4 and later kills every pre-auth connection when seccomp is missing). On the DE25 `SECCOMP`
  and `JUMP_LABEL` are `default y` or already on from the arm64 base, so only Landlock and the pids
  controller are real changes there. `INTEGRITY` is `default y` under `SECURITY` and is off because
  nothing uses it. Verified on 7.2.9 with `merge_config.sh` + `olddefconfig`: the resolved config
  gains exactly these symbols plus the two LSM hook symbols Landlock selects.
* **nftables: `NF_TABLES`, `NF_TABLES_INET`, `NFT_CT`, `NFT_LIMIT`, `NFT_LOG`, `NFT_REJECT`** (the
  DE10's delta D14). The resolved 7.2.9 config gains these, the `NF_TABLES_IPV4`/`IPV6` and
  `NFT_REJECT_*` helpers they bring, and `NET_CRC32C`, and nothing else.

### 3.2 Modules and the `.ko.xz` layout (§2)
`MODULES`, `MODULE_UNLOAD`, `MODULE_COMPRESS`, `MODULE_COMPRESS_XZ`. The on-disk module layout is
an **ABI contract** ([`abi-contract.md`](abi-contract.md)), not a size tweak.
[`kernel-config-deltas.md`](kernel-config-deltas.md) §3.1 records `MODULE_COMPRESS_XZ` as one of
three symbols `olddefconfig` has silently dropped before.

### 3.3 Block layer, partitions, loop (§3)
`PARTITION_ADVANCED` + `ATARI_PARTITION` (MiSTer mounts Atari/Amiga-era disk images),
`BINFMT_MISC`, `BLK_DEV_LOOP` (how `.img`/`.vhd` media are mounted), `BLK_DEV_RAM` at the DE10's
2 × 8 MiB geometry, `# CONFIG_IOSCHED_BFQ is not set`.

### 3.4 `/dev` and hotplug (§4)
`DEVTMPFS` + `DEVTMPFS_MOUNT` + `UEVENT_HELPER`/`UEVENT_HELPER_PATH`.

These live in the fragment, not in the board base. They are arch-neutral, both boards need exactly
this value, and the rule is one home per symbol. The consequence, stated at the top of the board
file: **`linux.config` alone does not boot.** The two files are a pair and
`configs/mister_de25nano_defconfig` always names both.

### 3.5 Networking core and netfilter (§5)
The DE10's exact set: `NET`/`PACKET`/`UNIX`/`INET`, `NET_KEY`(+`_MIGRATE`), `IP_MULTICAST`,
`IP_PNP{,_DHCP,_BOOTP,_RARP}`, `CONFIG_IPV6=y` (+ `# CONFIG_IPV6_SIT is not set` and the `IP6_NF_*`
legacy filter set, issue #188), `NETWORK_PHY_TIMESTAMPING`, `VLAN_8021Q`(+`_GVRP`), and the
legacy-iptables netfilter block (conntrack + FTP/IRC/SIP helpers + the `xt_*` matches/targets +
`IP_NF_FILTER` + `IP_NF_TARGET_REJECT`). `IP_NF_FILTER`/`IP_NF_TARGET_REJECT` are called out
because [`kernel-config-deltas.md`](kernel-config-deltas.md) §3.3 records `olddefconfig` silently
dropping them and taking the whole legacy filter table with them.

### 3.6 Bluetooth (§6)
`BT`, `BT_RFCOMM`(+`_TTY`), **`BT_HIDP`** (turns a paired DS4/DualSense/Pro Controller into an
input device), `BT_HCIBTUSB=m` with `BT_HCIBTUSB_MTK=y`, `BT_HCIBCM203X=y`, `BT_ATH3K=m`.
`linux-patches/0036` (CSR clone LMP subver) rides on btusb and is carried by both boards. See
[`bluetooth-parity.md`](bluetooth-parity.md).

7.4 moved btusb's newer Qualcomm transport behind `BT_HCIBTUSB_QCOM` (default n). It serves one
device so far, the QCC2072 (`0cf3:ea00`); the Rome/WCN6855 paths stay unconditional. The DE25 turns
it on in `board/mister/de25nano/linux.config` §17 (the symbol does not exist in the DE10's 6.18 or
7.3, so it cannot go in the shared fragment), with its firmware from `package/qcc2072-bt-firmware`
([`firmware-parity.md`](firmware-parity.md), 2026-12-04).

### 3.7 Wireless stack and the dongle set (§7, §9)
`CFG80211=m` / `MAC80211=m` (a Wi-Fi dongle is optional hardware; the stack is ~1 MiB resident
when loaded), `CFG80211_WEXT` for the older tooling MiSTer scripts use, and then **every driver
the DE10 ships, chip for chip**: ath9k_htc / carl9170 / ath6kl, brcmfmac, libertas + mwifiex, the
whole mt76 USB family (7601U, 76x0U, 76x2U, 7663U, 7921U, 7925U), rt2x00, rtlwifi + rtl8xxxu, and
the complete mainline **rtw88** (8822BU, 8821CU, 8822CU, 8814AU, 8723DU, 8821AU, 8812AU) and
**rtw89** (8851BU, 8852BU, and from 7.3 8852AU, 8852CU, 8922AU) USB sets; the in-tree 8852CU
replaces the DE10's out-of-tree `rtl8852cu-morrownr` here ([`wifi-parity.md`](wifi-parity.md) §8). ADR 0016 "mainline-first"; the per-chip table is
[`wifi-parity.md`](wifi-parity.md) §6.

Two structural facts make this set safe to share:

* **Every `*_SDIO` bus driver is explicitly off.** `BRCMFMAC_SDIO` and `RSI_SDIO` are `default m`
  whenever `CONFIG_MMC=y`, which is true on both boards (the SD card). Without the explicit off,
  `olddefconfig` builds SDIO Wi-Fi drivers for a slot neither board has.
* **Every `*_PCIE`/`*E` sibling is unreachable** because neither board sets `CONFIG_PCI`. That
  exclusion lives in each board's base file.

`EEPROM_93CX6` is named explicitly: it is a `select`ed dependency of rt2x00 and rtl8187 that is
otherwise invisible, so its disappearance would be silent.

### 3.8 Network devices (§8)
`NETDEVICES`, `MACVLAN=y` and `TUN=y` (container/Docker networking, and the only way to give an
emulated NIC its own MAC over wireless; `=y` not `=m` because the module directory does not match
`uname -r`, so autoload is unreliable), `MARVELL_PHY` + `MICREL_PHY`, the PPP set,
`# CONFIG_USB_NET_DRIVERS is not set`, and the 32 `# CONFIG_NET_VENDOR_* is not set` gates. Those
gates are `bool ... default y`: leaving them absent turns dozens of drivers back on.

The **PHY drivers are shared, the MAC is not.** Which PHY part is fitted is a DTS/MDIO-ID
question and both boards carry both drivers. `STMMAC_ETH` + `STMMAC_PLATFORM` + the SoC glue
(`DWMAC_SOCFPGA`) are board-file symbols.

### 3.9 Input (§10)
`INPUT`, `INPUT_MOUSEDEV`, **`INPUT_JOYDEV`**, **`INPUT_EVDEV`**, **`INPUT_UINPUT`**: the three
device classes Main and every controller-mapping tool open, plus the node the pairing/remap
helpers write through. `MOUSE_PS2` and `KEYBOARD_ATKBD` are off (no PS/2 controller on either
board; Keyrah adapters arrive over USB HID). The classic serial/USB joystick set (`iforce`,
`warrior`, `magellan`, `spaceorb`, `spaceball`, `stinger`, `twidjoy`, `zhenhua`) and
`JOYSTICK_XPAD=y` (built in, like stock since fork #108) with FF + LEDs. `linux-patches/0026`
(mousedev `EVIOCGRAB`) and `0025` (usbhid jspoll) ride here.

### 3.10 HID (§11): every `hid-*` the DE10 enables
All 60-odd `HID_*` drivers verbatim, plus `HIDRAW`, `UHID`, `HID_BATTERY_STRENGTH`, `HID_PID`,
`USB_HIDDEV`, and the force-feedback sub-options.

**Sentinels.** `HID` and `USB_HID` are `default y` but are the single point of failure for the
whole controller story, so they are named. An upstream demotion then shows up as a merge warning
rather than as a board with no pads.

**Six patch-gated symbols**: `HID_GUNCON2` (0010), `HID_GUNCON3` (0011), `HID_FTEC` (0012),
`HID_VADER4` (0013), `HID_GAMECUBE_ADAPTER` + `_FF` (0014). They do not exist in a stock tree.
Both boards carry 0010–0014 (the DE25's entries are symlinks into the DE10's series,
`board/mister/de25nano/linux-patches/README.md`). **If either board drops one of those patches,
the corresponding line becomes a silent no-op on that board**, because `olddefconfig` discards
unknown symbols without a word.

The *behavioural* HID patches both boards carry (0016–0019, 0022–0024, 0032–0035, 0037–0039, 0042, 0073) add
no Kconfig symbols and need no lines of their own.

### 3.11 USB host (§12)
`USB` itself, `USB_ACM`, `USB_STORAGE`, `USB_UAS`, the `USBIP` trio (the debug rig forwards a
controller from a host PC, [`debug-tooling.md`](debug-tooling.md)), the USB-serial adapters
(CH341/CP210x/FTDI/PL2303 + generic + simple), `USB_ANNOUNCE_NEW_DEVICES`, `USB_DYNAMIC_MINORS`,
and the PHY shims `USB_ULPI_BUS` / `USB_ULPI` / **`NOP_USB_XCEIV`**.

**`CONFIG_USB` has no `default` in Kconfig.** On the DE10 it is on only as a side effect of
`select USB` inside `MOUSE_APPLETOUCH` / `MOUSE_BCM5974` / `MOUSE_SYNAPTICS_USB`, too fragile to
leave implicit for the bus every MiSTer peripheral arrives on. `NOP_USB_XCEIV` is required by
*both* boards' DTs (`usb-nop-xceiv`).

The **host controller driver** is board-specific and is not here: `USB_DWC2` on both boards, but
that is an SoC fact, not a shared one.

### 3.12 SCSI / USB mass storage (§13)
`SCSI` + `BLK_DEV_SD` + `BLK_DEV_SR` as the transport USB storage rides on, with
`# CONFIG_SCSI_LOWLEVEL is not set` keeping every actual HBA driver out.

### 3.13 Sound (§14)
`SOUND`, `SND`, `SND_OSSEMUL`, `SND_HRTIMER`, `SND_SEQUENCER`(+`_OSS`), `SND_DUMMY`,
**`SND_USB_AUDIO`**. USB DACs and headsets are the arch-neutral half of MiSTer's audio. The DE10's
own codec path (`SND_MISTER_AUDIO`, from `linux-patches/0002`) is patch-gated and board-specific
(§5.2).

### 3.14 I2C, GPIO, LEDs, RTC, regulators, watchdog core, hwrng (§15)
Cores and userland ABIs only: `I2C` + `I2C_CHARDEV` + `I2C_SMBUS` + `I2C_GPIO` (with
`# CONFIG_I2C_HELPER_AUTO is not set`), `GPIOLIB` + `GPIO_SYSFS`, `WATCHDOG`, `REGULATOR` +
`REGULATOR_FIXED_VOLTAGE`, `HW_RANDOM`, the LED class set, and the three I2C RTC parts MiSTer
add-on boards fit ([`rtc-parity.md`](rtc-parity.md)).

* `LEDS_CLASS_MULTICOLOR` is what hid-playstation and hid-nintendo register player/lightbar LEDs
  through (patches 0032/0033/0042).
* `LEDS_BRIGHTNESS_HW_CHANGED` is what 0029 teaches leds-gpio to report.
* `LEDS_USER` is `/dev/uleds`.

### 3.15 Filesystems (§16)
`EXT4_FS`, `VFAT_FS` + `FAT_DEFAULT_UTF8`, **`EXFAT_FS`** (ADR 0010; `linux-patches/0031` adds the
Samsung-symlink behaviour on both boards), `NTFS3_FS=m`, `FUSE_FS` + `CUSE`, `FSCACHE`,
`ISO9660`/`JOLIET`/`ZISOFS`/`UDF` for CD images, `AFFS_FS` for Amiga media, `TMPFS`,
`CONFIGFS_FS`, `# CONFIG_DNOTIFY is not set`, the NFS client (ADR 0022) and CIFS/SMB
([`netfs-parity.md`](netfs-parity.md), [`samba-parity.md`](samba-parity.md)), and the full NLS
codepage set. `NFSD` is explicitly off, so a package cannot turn the NFS server on (2026-12-04).

`NLS_UTF8` is **not optional** with exfat: its default `iocharset` is `utf8`, and a missing
codepage fails the **mount at runtime**, not the build.

`ext4`/`vfat`/`exfat` are boot-path filesystems and are `=y` (see §3.4 for why they live in the
fragment).

### 3.16 Keys and crypto (§17)
`ENCRYPTED_KEYS`, `INIT_STACK_NONE`, and the generic-C algorithms CIFS / NFS / PPP-MPPE need
(`NULL`, `DES`, `CTS`, `XTS`, `SEQIV`, `ECHAINIV`, `MD4`, `MD5`, `SHA1`, `CRC32C`). **No arch
accelerators**: those are per-arch symbol names (`CRYPTO_AES_ARM` vs `CRYPTO_AES_ARM64_*`), so
they belong in the board file. The DE25's are in `board/mister/de25nano/linux.config` §16, per
owner decision DP-5 (`de25-nano-plan.md`): the Crypto Extensions AES block modes, CCM and GCM, which
are what SMB3 signing/encryption and Wi-Fi CCMP/GCMP use, plus bit-sliced NEON AES as the fallback
for a core without the extensions. The DE10's NEON equivalents measured +54% on SMB3 encrypted reads
(`de10-kernel-tuning.md` §3.4). SHA-1/256/512 need no line: 7.x's `lib/crypto` arch code is on by
default.

### 3.17 Diagnostics (§18)
`PRINTK_TIME`, `DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT`, `MAGIC_SYSRQ`, `DEBUG_FS`, `FUNCTION_TRACER`,
and the crash/hang triage set `PANIC_ON_OOPS` + `SOFTLOCKUP_DETECTOR` + `WQ_WATCHDOG` +
`DETECT_HUNG_TASK`. On a board with a serial console and no display, a kernel that limps after an
oops is strictly worse than one that panics loudly.

---

## 4. The DE25 base: what is on, and why

Section numbers match the banners in `board/mister/de25nano/linux.config`.

| § | Group | Notes |
|---|---|---|
| 1 | identity | `LOCALVERSION_AUTO` off (the version string must not depend on a git tree being present, [`reproducibility.md`](reproducibility.md)); `DEFAULT_HOSTNAME="de25"`. |
| 2 | platform / topology | `ARCH_INTEL_SOCFPGA`; `NR_CPUS=4` (2×A76 + 2×A55; arm64 defaults to **512**); `HOTPLUG_CPU`. |
| 3 | **exclusions** | see §5.1. |
| 3a | framebuffer | `FB`, `FB_MISTER`, `FRAMEBUFFER_CONSOLE`, `FRAMEBUFFER_CONSOLE_DETECT_PRIMARY` `=y` (§5.1). |
| 4 | SoC clocks | `CLK_INTEL_SOCFPGA` + `CLK_INTEL_SOCFPGA64`. **There is no `CONFIG_CLK_AGILEX5`**: `clk-agilex5.o` is built by the SOCFPGA64 symbol (`drivers/clk/socfpga/Makefile:5-7`), and the driver exists only from v6.19 ([`de25-implementation-path.md`](de25-implementation-path.md) §5.1). |
| 5 | reset | `RESET_SIMPLE`. The board DTS gives `mmc0` `resets = <&rst SDMMC_RESET>` and the rstmgr is `altr,stratix10-rst-mgr`, matched by `drivers/reset/reset-simple.c:137`, **not** `reset-socfpga.c` (`default ARM && ARCH_INTEL_SOCFPGA`, the DE10's 32-bit path). With no reset provider `mmc0` probe-defers forever with nothing in dmesg naming the reason. |
| 6 | sysmgr, SRAM | `MFD_ALTERA_SYSMGR`: dwmac-socfpga reads the PHY interface mode through `altr,sysmgr-syscon`, so gmac0 does not come up without it. `SRAM` for `ocram@0` (`mmio-sram`). |
| 7 | console | the 8250/8250_DW group on **uart1** (uart0 is the SoCDK's). `=y`, never `=m`: a console that is a module does not exist at panic time. |
| 8 | SD boot | `MMC` → `MMC_SDHCI` → `MMC_SDHCI_PLTFM` → `MMC_SDHCI_CADENCE`, all `=y` because the stage-1 initramfs **loads no modules**, so a driver that is a module cannot be loaded before the root filesystem it is needed to reach exists. See §4.2. |
| 9 | IOMMU | `ARM_SMMU_V3=y`, kept even though the board DTS ships `&smmu { status = "disabled"; }`, so the SMMU-on fallback is a DTS change with **no kernel rebuild** ([`de25-dts-rationale.md`](de25-dts-rationale.md) §4). |
| 10 | Ethernet MAC | `STMMAC_ETH` + `STMMAC_PLATFORM` + `DWMAC_SOCFPGA`, all `=y`. `DWMAC_SOCFPGA` is `default ARCH_INTEL_SOCFPGA` but tristate, so it would follow `STMMAC_ETH` to `=m` without these lines. Plus a **temporary** PHY driver set (§4.3). |
| 11 | FPGA stack | `FPGA` + `FPGA_BRIDGE` + `FPGA_REGION` + `OF_FPGA_REGION` + `FPGA_MGR_STRATIX10_SOC` + `INTEL_STRATIX10_SERVICE` + `FW_LOADER` + **`OF_OVERLAY`**; `INTEL_STRATIX10_RSU` off; `SENSORS_ALTERA_SOCFPGA_HWMON` on with `linux-patches/0104`, `0105` and TF-A patch 0003. See §4.1. |
| 12 | low-speed IP | `GPIO_DWAPB`, `I2C_DESIGNWARE_CORE`/`_PLATFORM`, `DW_WATCHDOG`, and the SPI group (`SPI`, `SPI_DESIGNWARE`, `SPI_DW_MMIO`, `SPI_SPIDEV`, `SPI_MEM` off). |
| 13 | USB controller | `USB_DWC2` + `USB_DWC2_HOST`. `usb0@10b00000` is `compatible = "snps,dwc2"` with a `usb-nop-xceiv` phy (`socfpga_agilex5.dtsi:161-163,483-492`): **dwc2, not dwc3, not xhci**. The same section turns on three `rtw89` USB Wi-Fi drivers that exist only in 7.x (8852AU, 8852CU, 8922AU), so they cannot be in the shared fragment. |
| 14 | `/dev/mem` policy | `STRICT_DEVMEM=y`, a sentinel for the arm64 default (§5.1). |
| 15 | `/dev/mister`, HPS key | see §4.x. |
| 16 | crypto | the arm64 Crypto Extensions drivers for AES and GHASH (§3.16). |
| 17 | Bluetooth | `BT_HCIBTUSB_QCOM` (§3.6). |

### 4.1 The traps in the FPGA group

**`OF_OVERLAY` is the single most important line in the base file.** `OF_FPGA_REGION` is
`depends on OF && FPGA_REGION` with **no `select OF_OVERLAY`**, and with `OF_OVERLAY=n`,
`of_overlay_notifier_register()` is a static-inline stub returning 0. The region driver then
*registers successfully at boot, prints nothing wrong, and its notifier can never fire*. A kernel
missing that line is silently non-functional for core loading: no error, no warning, no
reconfiguration ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §4.1, tagged **[V]** there).

**`INTEL_STRATIX10_RSU` is off as a posture choice.** Linux never writes the QSPI. The one-time
first-boot flash is U-Boot's ([`de25-uboot.md`](de25-uboot.md) §14), and an interrupted QSPI write
has no on-board recovery (JTAG is the recovery, [`user/de25-recovery.md`](user/de25-recovery.md)).
RSU is the kernel's interface to the SDM's update commands, so it is not built. Kconfig is the
only gate: no `intel,stratix10-rsu` DT node exists or is needed, because the service driver
creates the `stratix10-rsu` platform device itself at probe (7.3.4
`drivers/firmware/stratix10-svc.c:2099`). With the symbol on, the driver would bind on every boot.

**`SENSORS_ALTERA_SOCFPGA_HWMON` is on again (2026-12-23), with two small patches and a TF-A patch.**
It was off from 2026-12-08: btop and htop polling the sensors had wedged the SDM mailbox that core loads
use, until a power cycle. The causes were in BL31. It answered "not ready yet" with an error, so Linux
gave each such request up; 32 abandoned requests blocked its queue for good. A sensor request during a
core load also left the load hanging with the bridges closed. TF-A patch 0003
(`board/mister/de25nano/patches/arm-trusted-firmware`) fixes both, and refuses sensor requests while a
core loads: a read then returns `EAGAIN` for about two seconds. Bench test: four readers without a pause
for 25 minutes, 58 of 58 core loads, 586,000 readings, none out of range. Mainline has an SDM temperature
and voltage driver, also instantiated by the service driver with no DT node. It chooses its
channel table from the service node's compatible. v7.4 has an Agilex 5 table (SDM plus corner
sensors 0, 1, 3, 4), but keys it on `intel,agilex5-svc`, which we do not use with the SMMU off.
Under our `intel,agilex-svc` it would pick the Agilex 7 table, whose extra page-2 corner sensor
Agilex 5 lacks. `linux-patches/0104` also returns the Agilex 5 table for an `intel,agilex-svc`
node on an `intel,socfpga-agilex5` machine. The voltage tables are identical. The readings
appear under `/sys/class/hwmon`. Nothing polls them, so the SDM is asked only when something
reads them. Drop the patch if the service compatible ever moves back to
`intel,agilex5-svc` ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §6.3).

**`CPU_FREQ` with our own driver (2026-12-24).** `ARM_SOCFPGA_AGILEX5_CPUFREQ` (`linux-patches/0106`) changes the
speed of each CPU pair: 833 or 1250 MHz for the A55s (CPU 0, 1), 933 or 1400 MHz for the A76s (CPU 2, 3). The
default governor is `performance`, the higher speed, since 2026-12-28 (it was `powersave`); another one can be written to
`/sys/devices/system/cpu/cpufreq/policy*/scaling_governor`. Clock tree, tests and traps:
[`de25-cpu-clocks.md`](de25-cpu-clocks.md).

`FPGA_BRIDGE=y` is required even though **no bridge driver is used**: the Cyclone V
`fpga_bridge0..3` shape has no Agilex analogue and must not be transliterated. It is on purely
because `FPGA_REGION depends on FPGA_BRIDGE`. `FPGA_MGR_SOCFPGA` and `SOCFPGA_FPGA_BRIDGE` are
**Cyclone V / Arria 10 only** and must never appear in this file.

A core load that the SDM refused through Linux hung the stratix10 service layer permanently
instead of returning an error (bench, #318, 2026-12-01; not tried again with TF-A patches `0003` and `0004`). The runtime loader (`package/de25-fpga-load`) passed
the #318 bench on 2026-12-01; its pairing check is not done (task D2.11).

### 4.2 The SD controller is an SD6HC

The block at `mmc@10808000` is a Cadence SD6HC. At 7.4 the board DTS binds `altr,agilex5-sd6hc`
(three named resets, `ciu`/`biu` clocks). The driver resets the controller and combo PHY at probe
and programs the PHY per speed mode itself, so Linux does not inherit U-Boot's PHY state.
`MMC_SDHCI_CADENCE=y` builds `sdhci-cadence-core.o` + `sdhci-cadence-phy-v6.o`; there is no
separate symbol. The board DTS runs the card at SD high speed, 50 MHz (`max-frequency`,
`cap-sd-highspeed`), with a caps mask for SDR50 tuning and the base-clock field. Both the PHY reset at
probe and 50 MHz high speed were verified on #318's bench [V]
([`de25-dts-rationale.md`](de25-dts-rationale.md) §2.7, §2.8, U3, U12).

### 4.3 The temporary PHY driver set

The board's Ethernet PHY is a **KSZ9031RNX**, by Terasic's rev B user manual, fig. 3-12
([`de25-clocks-inventory.md`](de25-clocks-inventory.md) §1). Its driver is `MICREL_PHY`, which the
shared fragment already builds. Nobody has recorded the PHY ID a board reports **[U]**, so five more
drivers are still in the DE25 base, **marked temporary in the file**: `REALTEK_PHY`, `AT803X_PHY`,
`DP83867_PHY`, `MICROSEMI_PHY`, `VITESSE_PHY`. They were added on 2026-11-17, when no source we had
named the part. They are the gigabit copper PHY drivers Terasic's own config builds in (`=y`) besides Micrel (`de25-nano.config` in
`terasic/linux-socfpga`, branch `de25-nano-6.12.11-lts`). That config builds Marvell, Broadcom
and a few others as modules; a part from that second group would need its own line. Its other
built-in PHY drivers are left out as a judgement **[I]**: Aquantia and Marvell 10G are
multi-gigabit parts, Marvell 88Q2xxx is automotive, DP83TD510 is single-pair 10 Mbit/s, the
Rockchip driver is for an SoC-internal PHY, and `FIXED_PHY` is not a PHY chip.

- **Why it matters.** With a matching driver, `phy-mode = "rgmii"` is applied to the PHY, which is
  how the vendor kernel runs it. With only the generic driver the PHY keeps its strap defaults,
  which may or may not match the board.
- **How to prune.** On a running board, run `cat /sys/bus/mdio_bus/devices/*/phy_id` and
  `readlink /sys/class/net/eth0/phydev/driver`. If the Micrel driver bound, as the manual says it
  should, delete all five lines.
- **Cost.** The five lines turn on exactly those five drivers plus one helper, `QCOM_NET_PHYLIB`.

### 4.4 Clock gates are whatever U-Boot left

Agilex 5 gate clocks have no enable or disable operation in mainline's driver, so the kernel
neither turns a gate on at `clk_prepare_enable()` nor off at `clk_disable_unused()`
([`de25-dts-rationale.md`](de25-dts-rationale.md) §3, `mmc0` `clocks` row). The gate state the
bootloader leaves is final. `clk_ignore_unused` is therefore unnecessary on this board, and a
peripheral whose gate the bootloader left closed will not work however its node is written.

---

### 4.x `linux.config` §15: `/dev/mister` and the HPS key

`CONFIG_UIO` + `CONFIG_UIO_PDRV_GENIRQ` bind the DTS's `generic-uio` nodes, with the `of_id` on
the extlinux `append` line rather than in `CONFIG_CMDLINE`
([`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7). `CONFIG_KEYBOARD_GPIO` drives
`hps_key0`. `0045-uio-writecombine` rides with them. The prebuilt Main (`package/de25-main`) uses
these nodes (`ddr-aperture` for its three 8 MiB slots) and `/dev/fb0`.

## 5. What is deliberately OFF, and why

### 5.1 In the DE25 base: the exclusions that do the diet

The other ~50 arm64 SoC families (`ARCH_ROCKCHIP`, `ARCH_QCOM`, `ARCH_MEDIATEK`, …) need **no
lines at all**: they are `default n`, and it was arm64's in-tree `defconfig`, not Kconfig, that
switched them on. A minimal defconfig removes them by construction. The five below are
`default y` or reachable by default, so each needs saying.

| Off | Why |
|---|---|
| `EFI` | the DE25 boots via the factory SPL → `u-boot.itb` FIT contract; there is no UEFI in that chain. **This also forecloses ACPI**: on arm64 `ARCH_SUPPORTS_ACPI` is `select`ed only by `EFI` (`arch/arm64/Kconfig:2473`), so with `EFI=n` the whole ACPI menu is structurally unreachable and needs no line of its own. |
| `PCI` | no host bridge is wired and none is in the DTS. Load-bearing for the shared Wi-Fi set: it makes every `RTW88_*E` / `BRCMFMAC_PCIE` / ath10k-PCIe sibling unreachable. |
| `VIRTUALIZATION` | `default y` on arm64; nothing here runs guests. |
| `COMPAT` | 32-bit EL0. Buildroot builds one ABI and it is aarch64. |
| `DRM` | nothing here is a KMS device, and DRM alone is ~40 MB of modules. The display path is fbdev, below. |

`MEDIA_SUPPORT` is **not** off: the shared fragment sets `MEDIA_SUPPORT=m` for the Sinden camera's
UVC stream, and the fragment wins. The base carries no line for it.

**`FB` is on, with the DE10's four lines.** `FB`, `FB_MISTER`, `FRAMEBUFFER_CONSOLE` and
`FRAMEBUFFER_CONSOLE_DETECT_PRIMARY` are `=y` in `linux.config` §3a, exactly the DE10's set.
`FB_MISTER` comes from `linux-patches/0001` + `0070` (shared with the DE10 by symlink) and `0103`,
the arm64 fix. It binds `mister-fb@a0000000`, where Main puts its framebuffer, so Main finds
`/dev/fb0` and `/sys/module/MiSTer_fb/parameters/mode` as it expects. fbcon gives the on-HDMI
console. Resolved on 7.4-rc4 against master, the only changes are those four lines, their
`select`s (`FB_CORE`, `FB_DEVICE`, `FB_NOTIFY`, `FB_SYS_*`, `FB_SYSMEM_FOPS`, `FB_IOMEM_FOPS`),
fbcon's `FONT_SUPPORT`/`FONT_8x8`/`FONT_8x16`, `VIDEO=y`, `VT_HW_CONSOLE_BINDING=y`, and their
`not set` siblings. They live in the board file, not the shared fragment, because the fragment
must stay a no-op on the DE10.

**`STRICT_DEVMEM` is on, by arm64's default.** It is `default y` on arm64 (`lib/Kconfig.debug`);
`IO_STRICT_DEVMEM` has no default and stays off. In practice:

- device registers can be read through `/dev/mem`, including ranges a driver has claimed (the
  bench register reads rely on this);
- System RAM cannot be read or mapped through `/dev/mem`; a `no-map` reserved region can.

On the DE10 the resolved value is `# CONFIG_STRICT_DEVMEM is not set`, and Main depends on that
because it maps shared windows through `/dev/mem` ([`abi-contract.md`](abi-contract.md) C-2). No
DE10 config file asks for it: `STRICT_DEVMEM` is simply not `default y` on 32-bit ARM
(`abi-contract.md` X4). So the boards differ by architecture default, not by a line anyone wrote.
The prebuilt Main on the DE25 reaches the fabric only through `/dev/fb0` and the `/dev/mister`
UIO nodes, never `/dev/mem`, so the secure default stays.

### 5.2 DE10 symbols deliberately **not** put in the shared fragment

Every one of these is a judgement call, listed so the next reader can overturn it with evidence.

| DE10 symbol(s) | Why not shared |
|---|---|
| `FB`, `FB_MISTER`, `FRAMEBUFFER_CONSOLE{,_DETECT_PRIMARY}` | Both boards set them, each in its own board file. Moving them into the fragment would change the fragment's DE10 input for no gain, and `FB_MISTER` needs a different patch set per board (`0103` is DE25-only). |
| `SND_MISTER_AUDIO` | same shape: `linux-patches/0002`, not carried on the DE25 (its exclusion is an open owner decision, tasks item 5). |
| `CMA`, `CMA_AREAS=7` | not driver support. On the DE10 it is a stock-parity carry-over. Nothing on the DE25 allocates from it: `MiSTer_fb` maps a fixed `no-map` region and never calls the DMA allocator, and there is no DRM. `CMA_SIZE_MBYTES` would reserve DRAM for no consumer. |
| `CPU_FREQ` + its six governors, `CPU_IDLE`, `CPU_IDLE_GOV_MENU` | the DE10's cpufreq exists to host the Cyclone V overclock driver (`linux-patches/0003`). The DE25 has `CPU_FREQ` in its own file, on the generic driver (§4.1). It has no idle-states in the DTS, so `CPU_IDLE` would have nothing behind it. |
| `COREDUMP` | the DE10's own file marks this a **temporary** debug divergence from stock, to be reverted as one block ([`debug-tooling.md`](debug-tooling.md)). Carrying a temporary divergence into a shared file entrenches it. (It is `default y` in `fs/Kconfig.binfmt` anyway, so the DE25 gets it regardless.) |
| `FRAME_WARN=1024` | word-size dependent: 1024 is the 32-bit default and would emit `-Wframe-larger-than` noise on arm64, where the default is 2048. |
| `KERNEL_LZ4` | arm64 does not select `HAVE_KERNEL_LZ4`; there is no self-decompressing arm64 kernel. `Image` vs `Image.gz` is a separate open decision (tasks item 3). |
| `LOCALVERSION_AUTO`, `DEFAULT_HOSTNAME` | identity, per board. |
| `SMP`, `NR_CPUS`, `HOTPLUG_CPU` | topology, per board. |
| `SRAM` | binds an `mmio-sram` DT node; that is SoC description, so it sits in each board's own file. |
| `MMC` | boot path **and** SoC: the DE10's host is `MMC_DW`, the DE25's is `MMC_SDHCI_CADENCE`. Splitting the core from the host would put half a boot path in each file. |
| `STMMAC_ETH`, `OF_OVERLAY`, `FPGA*`, `DMADEVICES`/`PL330_DMA`, `MFD_ALTERA_SYSMGR`, all `SERIAL_8250*`, `SPI*`, `I2C_DESIGNWARE_*`, `GPIO_DWAPB`, `DW_WATCHDOG` | on-chip IP or SoC glue; rule 1. (`OF_OVERLAY` is `=y` on both boards, so moving it to the fragment would still be a no-op. It lives in the base because the trap that makes it load-bearing is an FPGA-stack fact.) |
| `ARM_THUMBEE`, `UACCESS_WITH_MEMCPY`, `ARM_MODULE_PLTS`, `VFP`, `NEON`, `ARM_CPUIDLE`, `ARM_SOCFPGA_CPUFREQ`, `CRYPTO_AES_ARM`, `UNWINDER_FRAME_POINTER`, `DEBUG_USER`, `SND_ARM` | ARM32-only symbols. `SND_ARM` is the subtle one: it still exists but is `depends on ARM`, so on arm64 the line is silently discarded. |
| `NET_VENDOR_CIRRUS`, `NET_VENDOR_FARADAY` | same trap: both are `depends on ARM`. Caught by the survival check (§8), not by inspection. |

### 5.3 Not enabled on the DE25 even though the SoC has the hardware

* **`DW_AXI_DMAC`**: `dmac0`/`dmac1` are `altr,agilex5-axi-dma`,`snps,axi-dma-1.01a`
  (`socfpga_agilex5.dtsi:334,353`). The only DT consumers of their `dmas` properties are
  `spi0`/`spi1`, both `status = "disabled"` in the base DTS, so the driver would build and bind
  with nothing to serve. Enable it the day a fabric or SPI DMA consumer is enabled.
* **`I3C`**: `altr,agilex5-dw-i3c-master` nodes exist but the board DTS does not enable them.
* **`PINCTRL`**: Agilex 5 pinmux is done by the factory SPL; mainline has no Agilex 5 pinctrl
  driver and the DTS has no pin nodes.

(§2's rule lists `PL330` among on-chip IP names. That is the DE10's DMA controller; the Agilex 5's
is the DesignWare AXI DMAC above.)

### 5.4 Vendor-only symbols that mainline does not have

These exist only in the vendor trees. None exists in mainline (checked at 7.4-rc5), so none can
be set here, and a line naming one would be a silent no-op. Terasic's `de25-nano.config` turns on
the first three rows:

| Vendor symbol | What it is | Our position |
|---|---|---|
| `OF_CONFIGFS` | configfs overlay loader, the vendor's userspace FPGA trigger | not carried; a small external module instead ([`de25-implementation-path.md`](de25-implementation-path.md) §7) |
| `ALTERA_SOCFPGA_CONFIG`, `ALTERA_SOCFPGA_FCS_HAL` | sysfs front end and crypto service layer over the SDM, including QSPI-write and fuse-counter commands | not carried; Linux never writes the QSPI |
| `SENSORS_SOC64` | the vendor's SDM hwmon driver, bound by a DT child | mainline's equivalent is `SENSORS_ALTERA_SOCFPGA_HWMON` (§4.1) |
| `FPGA_MGR_DEBUG_FS` | debugfs image load; off in Terasic's config too | not carried |

`INTEL_STRATIX10_RSU` is `=m` in the vendor config and off in ours.

---

## 6. The DE10 no-op proof

`scripts/check-kernel-fragment-noop.sh` was the executable form of §2 rule 2. It had no caller and
was removed with ADR 0030. The DE10 still carries its own `linux.config`; the shared fragment is the
DE25's layer. If the DE10 adopts the fragment, re-create the script from git history.

The method, for reference. It runs kconfig **twice**, because resolving a config outside
Buildroot's environment cannot reproduce toolchain-derived string symbols
(`CONFIG_CC_VERSION_TEXT` comes back empty):

```
CONTROL : tree/.config                    -> olddefconfig -> control/.config
TEST    : tree/.config + fragment (merge) -> olddefconfig -> test/.config
```

Same kconfig binary, same `srctree`, same `ARCH`, same compiler, so every environment-derived
difference cancels and control vs test is exact. The check fails on any
`is redefined by fragment` line and on any diff. Last run, against the DE10 tree on 2026-09-02:
zero redefinition lines and an empty diff [V].

### 6.1 The merge_config prose trap

`merge_config.sh` resolves a symbol's "new value" with `grep -w CONFIG_<SYM> <fragment>`, which
matches **prose as well as settings**. A comment in the fragment that names a symbol the fragment
also sets therefore produces a **false** `Value of CONFIG_<SYM> is redefined by fragment` warning
on every build. Rule 5 in the fragment's header: **name symbols in comments without the `CONFIG_`
prefix.**

---

## 7. Buildroot wiring

```
# BR2_LINUX_KERNEL_USE_ARCH_DEFAULT_CONFIG is not set
BR2_LINUX_KERNEL_USE_CUSTOM_CONFIG=y
BR2_LINUX_KERNEL_CUSTOM_CONFIG_FILE="$(BR2_EXTERNAL_MISTER_PATH)/board/mister/de25nano/linux.config"
BR2_LINUX_KERNEL_CONFIG_FRAGMENT_FILES="$(BR2_EXTERNAL_MISTER_PATH)/board/mister/common/linux-mister.fragment"
```

Note the symbol name: `BR2_LINUX_KERNEL_USE_CUSTOM_CONFIG`, **not**
`BR2_LINUX_KERNEL_USE_DEFCONFIG` (that one names an in-tree defconfig and takes a bare name in
`BR2_LINUX_KERNEL_DEFCONFIG`, `linux/linux.mk:360-361`).

### 7.1 Firmware: the DE25 ships the DE10's blob set

The owner decided on 2026-09-03 to mirror the DE10's `linux-firmware` selection, for parity. The
shared fragment builds the whole DE10 Wi-Fi/Bluetooth driver set, so without the blobs those
drivers would bind and then fail at `request_firmware()`.

* The selection lives in `package/mister-firmware/Config.in`, the layer shared by every board's
  image stack and by no kernel-only stack. `DE25NANO_FRAGMENTS` includes it, so the DE25 gets the
  identical symbols with no second copy to keep in step (`docs/buildroot-config.md` §12, per-symbol
  calls in §12.2).
* `xow-firmware` (`depends on BR2_PACKAGE_XONE`) is selected with xone by
  `package/mister-drivers`, which `configs/mister_de25nano_defconfig` enables. The target
  carries `xow_dongle.bin` (2026-12-23).
* `/lib/firmware` in the image is 79 MB (`du`, 2026-12-23). File-for-file
  parity with the DE10's tree has not been re-checked since the 2026-09-03 measurement [U].
* The DE10 is unaffected: its resolved configuration and CI toolchain fingerprint are identical
  (`docs/buildroot-config.md` §11 and §12.3).

See [`firmware-parity.md`](firmware-parity.md) and [`wifi-parity.md`](wifi-parity.md) for what each
sub-option installs.

---

## 8. Verification: what is measured

Method (reproducible; the survival check is the important half):

```sh
# 1. Resolve the pair in a pristine, patched kernel tree (substitute the pin).
tar xf dl/linux/linux-<pin>.tar.gz
cd linux-<pin>
for p in board/mister/de25nano/linux-patches/*.patch; do patch -p1 -F0 -i "$p"; done
cp board/mister/de25nano/linux.config .config
ARCH=arm64 scripts/kconfig/merge_config.sh -m -O . .config \
        board/mister/common/linux-mister.fragment
make ARCH=arm64 olddefconfig

# 2. THE SURVIVAL CHECK. merge_config only WARNS when a symbol is dropped and
#    olddefconfig discards unknown or unsatisfiable symbols in SILENCE, so a
#    typo in either file is a no-op, never an error. Every asked-for line must
#    appear verbatim in the resolved .config.
cat board/mister/de25nano/linux.config board/mister/common/linux-mister.fragment |
  grep -E '^(CONFIG_[A-Za-z0-9_]+=|# CONFIG_[A-Za-z0-9_]+ is not set)' |
  while read -r l; do grep -qxF "$l" .config || echo "DROPPED: $l"; done
```

**Current result, 7.4 final: all 506 lines requested on 2026-12-21 appear verbatim in the Buildroot
build's resolved config, and the patch series applies with no fuzz** [V]. Every earlier pin from
7.2.2 on gave the same result. The lines added to `linux.config` on 2026-12-23 are not in that
count; run the check again when that work settles. `merge_config.sh` prints no "redefined" warning,
because base and fragment share no symbol (§2). At 7.2.2 the resolved config differed between a
scratch tree and the Buildroot build only in toolchain-identity symbols (`CC_VERSION_TEXT`,
`GCC_VERSION`, `AS_VERSION`, `LD_VERSION`, `CC_HAS_*`).

Resolved facts on the DE25, read in the 7.4 build's config on 2026-12-23 [V]:

* The §5.1 exclusions (`EFI`, `PCI`, `VIRTUALIZATION`, `COMPAT`, `DRM`) are `not set`, and there
  is no `CONFIG_ACPI*` line at all. `MEDIA_SUPPORT=m` (from the fragment).
* `RESET_SIMPLE=y`; `SECCOMP=y`; `STRICT_DEVMEM=y`; `OF_OVERLAY=y`; `FB_MISTER=y`;
  `MODULE_COMPRESS_XZ=y`; `INTEL_STRATIX10_RSU` off; `SENSORS_ALTERA_SOCFPGA_HWMON=y` (+ 0104, 0105).
* `REALTEK_PHY`, `AT803X_PHY`, `DP83867_PHY`, `MICROSEMI_PHY`, `VITESSE_PHY` and
  `QCOM_NET_PHYLIB` are `=y`. At 7.3.4 the five temporary PHY lines were shown to change exactly
  these six symbols and nothing else.

Four candidates do **not** survive and must not be added:

| Candidate | Reason |
|---|---|
| `# CONFIG_ACPI is not set` | unreachable once `EFI=n` (§5.1). |
| `# CONFIG_SERIAL_8250_DEPRECATED_OPTIONS is not set` | the symbol was **removed upstream** between 6.18 and 7.2. |
| `# CONFIG_NET_VENDOR_CIRRUS is not set` | `depends on ARM`. |
| `# CONFIG_NET_VENDOR_FARADAY is not set` | `depends on ARM`. |

## 9. Version skew: the two symbols the fragment must not name

The DE10 is on 6.18.y and the DE25 on 7.4, and the fragment must be valid in both. Two symbols in
the DE10's defconfig are 6.18-only and are therefore **absent from the fragment**, though the
DE10's own file keeps them (still a no-op: the fragment does not mention them):

* **`CONFIG_NFS_V4_1`**: removed as a separate symbol after 6.18. NFSv4.1 is unconditional in 7.x,
  where `fs/nfs/Kconfig` offers only `NFS_V4_0` and `NFS_V4_2`. The fragment sets `NFS_V4` and
  `NFS_V4_2`, the same capability on both trees.
* **`CONFIG_NF_CT_PROTO_UDPLITE`**: the UDP-Lite conntrack protocol was removed from
  `net/netfilter/Kconfig` after 6.18. It was `is not set` on the DE10 anyway.

## 10. Per-kernel-bump re-check list

Run **all** of these on any kernel version bump on either board. Each catches a failure mode that
is otherwise silent.

1. **The survival check (§8 step 2)** on the bumped board. It catches a symbol renamed, removed,
   or newly gated behind an unmet dependency. Zero `DROPPED:` lines, or an explanation per line
   in §9.
2. **The DE10 no-op proof (§6)**, if the DE10 adopts the fragment. A DE10 bump can change a
   symbol's resolved value (a `default` flip upstream) and silently break the shared-driver-set
   claim.
3. **Re-read `docs/de25-patch-portability.md`'s six patch-gated HID symbols** (§3.10). If a patch
   stops applying and is dropped, its symbol becomes a silent no-op on that board.
4. **`grep -c '=m' <tree>/.config`** and the installed `/lib/modules` size. A large jump means an
   upstream `default` flipped somewhere the minimal defconfig does not name.
5. **Check the §5.1 exclusions are still `not set`** in the resolved config. `EFI` gates ACPI
   transitively; if upstream changes what selects `ARCH_SUPPORTS_ACPI`, the ACPI menu comes back
   with no warning.
6. **Confirm `RESET_SIMPLE` is still `y`.** Its `default` clause names
   `(ARCH_INTEL_SOCFPGA && ARM64)` explicitly; an upstream refactor of that line turns `mmc0` into
   a permanent probe-defer with no diagnostic.
7. **Confirm the sentinels resolved to the value asked for**, not merely that they are present:
   `OF_OVERLAY`, `USB`, `HID`, `USB_HID`, `INPUT`, `WLAN`, `SECCOMP` (on), `MODULE_COMPRESS_XZ`.
8. **DE25: re-read the service driver's match table** (`drivers/firmware/stratix10-svc.c`). From
   v7.4 each compatible carries driver data: `intel,agilex5-svc` requires the SMMU, and
   `intel,agilex-svc` has a warm-reboot PSCI notifier. Decide the service compatible and the SMMU
   together ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §6.3).
9. **DE25: the SD6HC driver.** Confirm `mmc0` still binds `altr,agilex5-sd6hc` and check whether
   the dtsi has gained an `mmc` node.
10. **DE25: confirm RSU and any FCS symbol are still off** in the resolved config, and check
    whether the service driver has started creating further child devices on its own. It already
    creates RSU and hwmon without a DT node; an upstream FCS client would arrive the same way,
    gated only by Kconfig. **hwmon is on**: check that `0104` and `0105` still apply, that the
    sensors read plausible values, and that core loads still work while something reads them.
11. **DE25: prune the temporary PHY set** (§4.3) once a board's PHY ID has been read.
12. **DE25: `FB_MISTER=y` and the `0001`/`0070`/`0103` stack.** Confirm `FB_MISTER` resolved `=y`
    (a dropped `0001` makes it a silent no-op), the three patches apply at `-F0`, and
    `MiSTer_fb.o` still builds with no `NO_IRQ` (arm32-only) and with `MEMREMAP_WC`, never `_WT`,
    on arm64.
