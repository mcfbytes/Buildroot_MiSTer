<p align="center"><img src="art/banner.png" alt="MiSTer Buildroot: Root Kun in a hard hat and hi-vis vest" width="100%"></p>

# MiSTer Buildroot

[![Build](https://github.com/mcfbytes/Buildroot_MiSTer/actions/workflows/build.yml/badge.svg?branch=master)](https://github.com/mcfbytes/Buildroot_MiSTer/actions/workflows/build.yml)
[![Lint CI](https://github.com/mcfbytes/Buildroot_MiSTer/actions/workflows/lint.yml/badge.svg?branch=master)](https://github.com/mcfbytes/Buildroot_MiSTer/actions/workflows/lint.yml)
[![Latest release](https://img.shields.io/github/v/release/mcfbytes/Buildroot_MiSTer?include_prereleases&filter=v*&label=release)](https://github.com/mcfbytes/Buildroot_MiSTer/releases)
[![Downloads](https://img.shields.io/github/downloads/mcfbytes/Buildroot_MiSTer/total?label=downloads)](https://github.com/mcfbytes/Buildroot_MiSTer/releases)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)](#contributing-and-licensing)
[![Platform: MiSTer FPGA](https://img.shields.io/badge/platform-MiSTer%20FPGA-orange)](https://github.com/MiSTer-devel/Wiki_MiSTer/wiki)
[![Buildroot](https://img.shields.io/badge/Buildroot-2026.11-2e6da4)](https://buildroot.org/)
[![Kernel](https://img.shields.io/badge/kernel-6.18.71%20LTS-fcc624?logo=linux&logoColor=black)](https://www.kernel.org/)
[![RT kernel](https://img.shields.io/badge/RT%20kernel-7.4-fcc624?logo=linux&logoColor=black)](#the-real-time-kernel)
[![Renovate](https://img.shields.io/badge/renovate-enabled-brightgreen?logo=renovatebot)](docs/renovate.md)
[![Ask DeepWiki](art/badges/deepwiki.svg)](https://deepwiki.com/mcfbytes/Buildroot_MiSTer)

**A complete, reproducible Linux for MiSTer FPGA boards:** kernel, root filesystem, a
real-time kernel variant, a flashable SD-card image, and the update channel that delivers
them. It is built in the open from a current Buildroot and a mainline LTS kernel, with every
MiSTer kernel change carried as a plain `.patch` file against a pristine, hash-verified
kernel.org tarball.

On the DE10-Nano it is a **drop-in replacement** for stock MiSTer Linux: the unmodified
stock `MiSTer` binary and every existing core run on it unchanged. The same tree also builds
test cards for the [DE25-Nano](#de25-nano).

> **Status: open beta.** The DE10-Nano image runs on real hardware, is published as
> pre-releases, and has community testers. Installing is opt-in and can be undone at any
> time. [`docs/user/beta-testing.md`](docs/user/beta-testing.md) says what to expect and
> what to report; what has been tested on hardware is
> [listed below](#hardware-validation-ledger). DE25-Nano support is earlier: test cards
> only.

## Contents

- [Why this exists](#why-this-exists)
- [Stock vs. this image](#stock-vs-this-image)
- [**Install on a DE10-Nano**](#install-it-on-a-real-mister)
- [DE25-Nano](#de25-nano)
- [What is different, in detail](#what-is-different-in-detail)
- [Hardware validation](#hardware-validation-ledger)
- [Building it yourself](#building-it-yourself)
- [How it is put together](#how-it-is-put-together)
- [Verification and CI](#verification-and-ci)
- [Documentation map](#documentation-map)
- [Meet Root Kun](#meet-root-kun)
- [Contributing and licensing](#contributing-and-licensing)

---

## Why this exists

Stock MiSTer's OS ships as prebuilt tarballs. Its userland comes from **Buildroot
2021.02.4** (glibc 2.31, OpenSSL 1.1.1k), its kernel is pinned at a single point release,
and nothing public turns source into those tarballs: no build recipe, no CI, no SBOM.

This project rebuilds all of it from **Buildroot 2026.11** and a **6.18 LTS kernel that
tracks the `.y` stable line**, with reproducible builds and a signed-hash supply chain. It
ships through the update channel users already have, plus a real-time kernel and a flashable
card image.

The posture is **prove parity first, then improve**:

- Boot the unmodified stock `MiSTer` binary, and match stock's behaviour, not just its file list.
- Carry the smallest possible kernel delta, and hand each piece back to mainline when
  mainline can hold it. There is no separate kernel repository: the kernel is
  `{pinned tarball + ordered patch series}`.
- Make builds fully reproducible: Buildroot, the kernel and every source pinned by hash, and
  an SBOM with every release.
- Never commit binaries to git; releases are GitHub Release assets.
- Distribute opt-in, through the stock on-device Downloader.

## Stock vs. this image

Stock figures are measured from Release 20260907 (the Wi-Fi and Bluetooth rows from Release
20260912); the inventory is in [`docs/stock-inventory/`](docs/stock-inventory/).

| | Stock MiSTer | This image |
|---|---|---|
| **Kernel** | 6.18.38, pinned with no `.y` updates | 6.18 LTS, tracking every `.y` stable release via Renovate |
| **Kernel source** | A squashed-import fork with no shared history with mainline | Pristine kernel.org tarball plus a series of documented patch files |
| **Userland** | Buildroot 2021.02.4, glibc 2.31, gcc 10 era | Buildroot 2026.11, glibc 2.44, gcc 15.3 |
| **OpenSSL** | 1.1.1k, end-of-life since 2023-09-11 | 3.5.10 (LTS series) |
| **OpenSSH / Samba / Python** | 8.6p1 / 4.14.6 / 3.9.6 | 10.6p2 / 4.25.2 / 3.14.10 |
| **SSH host keys** | The same keys on every MiSTer, in the public download | Generated per device on first boot ([ADR 0015](docs/decisions/0015-per-device-ssh-host-keys.md)) |
| **SSH key login** | `authorized_keys` is lost on every Linux update | Read from the FAT card, so it survives updates |
| **Remote root login** | Password `1` over SSH and cleartext FTP, for anyone on the network | Updated cards: unchanged. A new SD card starts hardened (SSH by key, no FTP); **Scripts > security.sh** switches ([FAQ](docs/user/faq.md#remote-login)) |
| **`.7z` extractor for updates** | p7zip 16.02 (2016), fetched off the internet as `linux/7za` | 7-Zip 26, built from source and shipped ([ADR 0023](docs/decisions/0023-ship-7zip-instead-of-fetching-p7zip-16.md)) |
| **Wi-Fi** | Mainline drivers with firmware for most USB chips; no Broadcom, Redpine, `ath9k_htc` or Wi-Fi 6E | The same, plus those four families ([details](#wi-fi-and-bluetooth)) |
| **Bluetooth firmware** | Broad; missing the Realtek Wi-Fi 6 combo chips' Bluetooth | Everything stock ships that a driver loads, plus those ([details](#wi-fi-and-bluetooth)) |
| **Filesystems** | Mainline exFAT and FAT; no NTFS; no way to repair exFAT | Same exFAT and FAT, plus NTFS and an on-device exFAT check and repair |
| **Timezone on a fresh card** | UTC until the user runs `timezone.sh` | Detected once, on the first network connection ([ADR 0025](docs/decisions/0025-first-boot-timezone-autodetect.md)) |
| **Build recipe** | Not published (`Linux_Image_creator_MiSTer` only re-packs a prebuilt tarball) | This repository |
| **Reproducible / SBOM** | No / none | Byte-identical builds, proven in CI; full `legal-info` with each release |
| **Dependency updates** | Manual | Renovate, for kernel, firmware and every package hash |
| **Real-time kernel** | No | `PREEMPT_RT` variant, built by CI, booted on hardware |
| **Fresh-card install** | Mr. Fusion or the Windows SD installer | `sdcard.img.xz`: flash it, and it expands to the card on first boot |

More detail, with citations: [`docs/version-delta.md`](docs/version-delta.md),
[`docs/verification/stock-release-20260907.md`](docs/verification/stock-release-20260907.md)
and [`docs/stock-reconciliation.md`](docs/stock-reconciliation.md). Each release's
`legal-info` manifest lists this image's exact versions.

---

<a id="install-it-on-a-real-mister"></a>
## Install on a DE10-Nano

**One command, run on the MiSTer over SSH.** It converts an ordinary install, including one
made with Mr. Fusion, without reflashing anything.

```sh
curl -fsSL https://raw.githubusercontent.com/mcfbytes/Buildroot_MiSTer/master/install.sh | bash
```

> **On a stock card that command fails silently**, and the pipeline still exits 0: stock's
> `curl` cannot verify GitHub's certificate. So fetch the installer with `-k` for that one
> request. It then checks that the card's own CA bundle works and uses it for everything
> afterwards:
>
> ```sh
> curl -fsSLk https://raw.githubusercontent.com/mcfbytes/Buildroot_MiSTer/master/install.sh -o /tmp/mlm.sh \
>   && sh /tmp/mlm.sh
> ```
>
> To avoid `-k` entirely, download `install.sh` on another machine, check its `sha256sum`,
> and copy it to the card. `wget` is not an alternative: the MiSTer's BusyBox `wget` has no
> TLS.

To read before you run:

```sh
curl -fsSL https://raw.githubusercontent.com/mcfbytes/Buildroot_MiSTer/master/install.sh -o mlm.sh
less mlm.sh
sh mlm.sh --dry-run     # prints exactly what it would change, touches nothing
```

`--yes` skips the 10-second countdown; `--no-reboot` leaves the reboot to you. Piping a
remote script into a root shell is the same trust model as MiSTer's own `update.sh` (HTTPS
to GitHub); if that is not a trade you want, use the read-first form above.

**What it changes.** The installer prints this and pauses before doing anything.

| File | Change |
|---|---|
| `linux/linux.img`, `linux/zImage_dtb` | Replaced: the root filesystem and kernel |
| `linux/7za` | Replaced: 7-Zip 26 instead of the 2016 p7zip |
| `downloader.ini` | One key: `[MiSTer] update_linux = false`. Original saved to `linux/.mlm-backup/` |
| `Scripts/update_linux_modernization.sh` | Installed: updates this image from now on |
| `Scripts/check_storage.sh`, `Scripts/pair_logitech.sh`, `Scripts/usb_full_speed_mode.sh`, `Scripts/cpu_isolation.sh`, `Scripts/security.sh`, `Scripts/smart_drive_info.sh` | Installed: [exFAT check](docs/decisions/0026-user-driven-exfat-fsck.md), [Logitech pairing](docs/logitech-pairing.md), [USB full-speed mode](docs/dwc2-usb-irq.md#switching-it-from-the-scripts-menu), [CPU isolation](docs/cpu-isolation.md), [password login](docs/user/faq.md#remote-login) and [drive health](docs/smart-drive-info.md) launchers |

The rest of `linux/` is rewritten with the same content stock ships, and small files are
backed up to `linux/.mlm-backup/` first. As with any Linux update, the saved U-Boot
environment is reset; the SSH host key changes once, to this device's own key.

**What it leaves alone:** `MiSTer.ini` and every core `.ini`, games, saves, `config/`, cores,
`linux/gamecontrollerdb/`, your live `u-boot.txt`, `wpa_supplicant.conf`,
`user-startup.sh` and `samba.sh`. Network identity (`linux/{hostname,hosts,interfaces,
resolv.conf,dhcpcd.conf,fstab}`) is copied into the new image before it goes live.

**Other ways in:**

- **A fresh card:** flash `sdcard.img.xz` from a
  [release](https://github.com/mcfbytes/Buildroot_MiSTer/releases). It arrives configured,
  with Jotego's cores enabled ([`docs/user/sdcard-flashing.md`](docs/user/sdcard-flashing.md)).
- **By hand:** [`docs/user/onboarding.md`](docs/user/onboarding.md) walks through the same steps.

### Updating and going back

Cores keep updating normally: `update_all.sh` and `Scripts/update.sh` just stop touching the
Linux image. Updating this image is one deliberate action:

```sh
/media/fat/Scripts/update_linux_modernization.sh            # update
/media/fat/Scripts/update_linux_modernization.sh --status   # where am I?
/media/fat/Scripts/update_linux_modernization.sh --restore-stock   # undo, then run a normal update
```

How it works ([ADR 0025](docs/decisions/0025-update-linux-kill-switch-and-private-updater.md)):
the stock Downloader applies at most one Linux image per run, and the official database
wins when databases compete. So the installer sets `update_linux = false`, and the update
script runs the Downloader against a private ini that names only this project's `db.json`
(served from GitHub Pages). No daemon or boot script is involved.

Releases are GitHub Release assets: the Downloader set (`release_YYYYMMDD.7z`, `linux.img`,
`zImage_dtb`, the kernel `.config`s, `legal-info.tar.gz`, `SHA256SUMS`), the `-rt` kernel
files, and `sdcard.img.xz`.

User docs: [onboarding](docs/user/onboarding.md) · [rollback](docs/user/rollback.md) ·
[FAQ](docs/user/faq.md) · [serial recovery](docs/user/serial-recovery.md) ·
[beta testing](docs/user/beta-testing.md)

---

## DE25-Nano

The same tree builds an SD card for Terasic's DE25-Nano (Agilex 5, 64-bit ARM). The goal is
the DE10-Nano experience: write a card, power on, and reach the MiSTer menu, with no JTAG
cable and no PC step beyond writing the card
([ADR 0036](docs/decisions/0036-de25-scope-and-base-generations.md)).

**Status: test cards for developers and testers. There is no user release yet.** On the
developer's board a card boots from power-on to the MiSTer menu, and other cores load from the card
in about two seconds. These results come from one or two boards.

| | |
|---|---|
| **Works on a board** | The boot firmware, Linux, the card installing itself, the one-time flash update, a picture before Linux starts, Main and the Menu core, loading cores at runtime |
| **Cores, all test builds** | NES, SNES, N64, PSX, Minimig (Amiga), MemTest, Mikhail Zhukov's ZX-Spectrum port, and the many consoles and computers of [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports). Most were only seen to start ([what was tried](docs/de25-nano-overview.md)). |
| **Not there yet** | An updater for an installed card; a power-cut test of the flash update; a rehearsed recovery guide |

The card shares the DE10-Nano's userspace (the same package profiles and root overlay) and
has its own kernel, TF-A, U-Boot and card layout. It carries a prebuilt Main and prebuilt cores,
each checked by hash. The build needs no Quartus and no licence.

**A card's first boot rewrites the board's flash.** The DE25-Nano starts from an on-board
QSPI flash, not from the SD card, and the factory image there cannot load MiSTer cores. So
the first boot replaces it, once, with Altera's stock image for the board, after saving the
old contents to the card
([ADR 0035](docs/decisions/0035-de25-own-qspi-image-first-boot-flash.md)). It then asks you to
unplug the board once. If that write is
interrupted, the flash is restored from a PC over the board's own USB port. Read
[the first boot](docs/user/de25-first-boot.md) and
[recovery](docs/user/de25-recovery.md) before trying a card; both are drafts.

**Get a card:** test cards are `de25-test-*` pre-releases on the
[Releases page](https://github.com/mcfbytes/Buildroot_MiSTer/releases)
(`sdcard-de25.img.xz`). They are never offered through `db.json`. Or build one:

```sh
make O=output-de25 mister_de25nano_defconfig
make de25                       # output-de25/images/sdcard-de25.img
```

**Read next:** [`docs/de25-nano-overview.md`](docs/de25-nano-overview.md) is the front page:
the current state, how the board differs from the DE10-Nano, and a map of every DE25 document.
For short answers and the reasons behind the approach, read [`docs/de25-faq.md`](docs/de25-faq.md).
To follow the boot, read [`docs/de25-boot-guide.md`](docs/de25-boot-guide.md); to port a core,
[`docs/de25-porting-lessons.md`](docs/de25-porting-lessons.md).

---

## What is different, in detail

### The kernel

The 6.18 LTS kernel is pinned by version and SHA-256 against kernel.org in
`configs/mister_de10nano_defconfig`, and Renovate opens a PR for every `.y` release.

**Every MiSTer kernel change is a reviewed patch file.** Every commit of the MiSTer kernel
fork was reconciled one by one, each with an evidence-backed disposition record
([`docs/kernel-recon/`](docs/kernel-recon/)). What survives is the series in
`board/mister/de10nano/linux-patches/`; everything else is already in mainline, replaced by
a maintained package, or dropped by a recorded decision. The series also carries this
project's own fixes, such as the dwc2 USB host work below, and some have been contributed
upstream to `Linux-Kernel_MiSTer`. A weekly workflow diffs upstream's fork and keeps an
issue updated with what is new.

Reading the fork's code also turned up latent bugs that every stock image carries: a
use-after-free on unplug in the GameCube adapter driver, and wrong error checks in the
MiSTer framebuffer and audio drivers. Those are fixed here; the full list is in
[`docs/patch-provenance.md` §10](docs/patch-provenance.md).

**The kernel can be exported back.** [`scripts/export-kernel-tree.sh`](scripts/export-kernel-tree.sh)
renders the pinned tarball plus series into a `Linux-Kernel_MiSTer`-style git tree,
deterministically, so upstream can consume the work without a second fork
([`docs/kernel-export.md`](docs/kernel-export.md)).

### Security

- **Per-device SSH host keys.** Every stock MiSTer shares one set of host keys from the
  public download, so impersonating one produces no host-key warning. This image generates
  keys on first boot and keeps them on the FAT card
  ([ADR 0015](docs/decisions/0015-per-device-ssh-host-keys.md)).
- **SSH key login survives updates.** `sshd` also reads `/media/fat/config/authorized_keys`,
  which an OS update never touches ([FAQ](docs/user/faq.md#ssh-key-persist)).
- **Current network-facing software:** OpenSSL 3.5.10 (LTS series; stock's 1.1.1k has been
  end-of-life since September 2023), OpenSSH 10.6p2, Samba 4.25.2, BlueZ 5.87,
  wpa_supplicant 2.12, Python 3.14.10 ([compatibility notes](docs/python-compat.md)).
- **An update path.** Renovate tracks the kernel, firmware and every pinned package, and CI
  proves each bump still builds and passes the parity suite.
- **IPv6 is built in but off** until you opt in on the card (stock has none).

**A new SD card starts hardened; an updated card keeps stock behaviour.** Stock accepts
root with the password `1` over SSH and FTP from anyone on the network. A card flashed
from this project's SD card image instead takes SSH keys only and runs no FTP server.
**Scripts > security.sh** switches between the two, or changes one setting, either way
([FAQ](docs/user/faq.md#remote-login),
[ADR 0031](docs/decisions/0031-secure-by-default-network-posture.md)). The console keeps
the password `1`.

### Storage and everyday features

| Feature | Stock | This image |
|---|---|---|
| exFAT repair | None, though the card is never cleanly unmounted | **Scripts > check_storage.sh**: read-only scan, then a confirmed repair on next boot ([ADR 0026](docs/decisions/0026-user-driven-exfat-fsck.md)) |
| NTFS | Not supported | `ntfs3` plus `ntfs-3g`, with USB automount ([ADR 0013](docs/decisions/0013-ntfs3-and-all-ext4-variant.md)) |
| Logitech Unifying pairing | Not possible on the device | **Scripts > pair_logitech.sh** ([doc](docs/logitech-pairing.md)) |
| CIFS mounts | No `mount.cifs` | `cifs-utils` ([doc](docs/netfs-parity.md)) |
| BitTorrent | `rtorrent`, foreground TUI, no local peer discovery | `transmission-daemon`, off until you opt in on the card, state kept on the card ([doc](docs/bittorrent.md)) |
| ZeroCD Wi-Fi dongles | No `usb_modeswitch`, so they stay in CD mode | `usb_modeswitch` with the configs these dongles need |
| USB controller polling | A 1 kHz full-speed device is polled every 2 ms | Fixed in the dwc2 host driver: 500 → 984 reports/s measured ([doc](docs/dwc2-usb-irq.md)) |
| USB interrupt load | About 9,000 interrupts/s on CPU0 with a pad plugged in | Same by default; **Scripts > usb_full_speed_mode.sh** caps USB at 12 Mbit/s and drops it to about 100/s ([doc](docs/dwc2-usb-irq.md#switching-it-from-the-scripts-menu)) |
| CPU1 for the main program | Linux work can land on the main program's CPU | **Scripts > cpu_isolation.sh** keeps it on CPU0, live or via `isolcpus=` ([doc](docs/cpu-isolation.md)) |
| Off-device backup | None | `azcopy`, not in the image: a static download on its own [`azcopy-v*` releases](https://github.com/mcfbytes/Buildroot_MiSTer/releases?q=azcopy-v) ([doc](docs/azcopy.md)) |

<a id="wi-fi-and-bluetooth"></a>
### Wi-Fi and Bluetooth

Both images use mainline drivers. The comparison is per driver: for every Wi-Fi and
Bluetooth module in each image, does the firmware it requests actually ship? Stock is
measured from Release 20260912. **Most rows are build-verified only**: one Realtek chip has
been tested on hardware.

| Chip family | Stock | This image | Verified |
|---|---|---|---|
| Realtek 802.11n/ac (`rtl8xxxu`, `rtw88`: RTL8188, 8710, 8811/8821, 8812, 8814, 8822, 8723DU) | With firmware | Same | **Hardware** (RTL8822BU, WPA3 5 GHz) |
| Realtek Wi-Fi 6 (RTL8851BU, 8852BU; RTL8852AU on the 7.x kernels) | `rtw89` with firmware (no 8852AU) | Same, plus 8852AU | Build |
| Realtek Wi-Fi 6E (RTL8852CU/8832CU) | None | Out-of-tree `rtl8852cu-morrownr` on 6.18; mainline `rtw89` on the 7.x kernels | Build |
| Realtek Wi-Fi 7 (RTL8922AU) | None | Mainline `rtw89`, 7.x kernels only | Build |
| AICSemi AIC8800 family (Tenda U2/U11, TX1U Nano…) | Driver and firmware | Same | Build |
| MediaTek (MT7601U, MT76x0U/x2U, MT7663U, MT7921U, MT7925U) | `mt76` with firmware | Same | Build |
| RTL8192DU | With firmware | Same | Build |
| Broadcom / Cypress (BCM43xx, CYW43xx) | None | `brcmfmac` with firmware | Build |
| Atheros AR9271/AR7010 | None | `ath9k_htc` with firmware | Build |
| Atheros AR9170 | `carl9170` without its firmware, so it fails | With firmware | Build |
| Atheros AR6003/AR6004 | `ath6kl`, partial firmware | Same | Build |
| Redpine RS9113/RS9116 | None | `rsi` with firmware | Build |
| Ralink RT73, Marvell 88W8797/8801/8997 (`mwifiex`) | Driver without firmware | With firmware | Build |
| Bluetooth: Realtek | Missing the Wi-Fi 6 combo chips (RTL8851BU, 8852AU/BU/CU) | Has those, plus RTL8761CU and RTL8922AU | Pairing: **hardware** |
| Bluetooth: Qualcomm / Atheros | `ath3k`; the USB QCA rampatch set | Same, plus the QCA2066 board variant | Build |
| Bluetooth: MediaTek | MT7961, MT7925 | MT7920, MT7922, MT7961, MT7925 | Build |

Not carried on purpose: Qualcomm QCA9377 over USB (`ath10k_usb`), whose upstream Kconfig
says it "will not fully work", and a few 2000s-era 802.11b/g drivers. Audits and per-file
detail: [`docs/wifi-parity.md`](docs/wifi-parity.md),
[`docs/bluetooth-parity.md`](docs/bluetooth-parity.md),
[`docs/firmware-parity.md`](docs/firmware-parity.md).

### The real-time kernel

`zImage_dtb-rt` is a `PREEMPT_RT` kernel on a newer 7.x line. 32-bit ARM RT is in mainline,
so no out-of-tree RT patch is carried. It is built by the same `make` as the main kernel,
from the same config plus a fragment, and its modules ride inside the same `linux.img`, so
switching kernels is a one-line `u-boot.txt` edit with no rootfs flash. It is a manual
download from the Release page, never pushed by `db.json`. No latency measurement has been
taken yet, so it is for testing, not daily use
([ADR 0021](docs/decisions/0021-rt-kernel-first-class-ci.md),
[`docs/rt-beta-kernel.md`](docs/rt-beta-kernel.md)).

### The SD-card image

`sdcard.img.xz` is a complete, `dd`-able card. It ships small: a first-boot installer
reformats the card to exFAT at its real size (mr-fusion's mechanism, because Linux cannot
grow exFAT in place), showing progress on HDMI and on the serial console. Install time
depends on the card's write speed, not its size. It is a separate release asset, never
referenced by `db.json`, because it writes the bootloader
([ADR 0020](docs/decisions/0020-sdcard-exfat-reformat-installer.md),
[ADR 0033](docs/decisions/0033-one-initramfs-installer-in-stage-1.md),
[payload inventory](docs/verification/sdcard-payload.md)).

### Deliberately identical to stock

Most of the work is invisible because parity is the goal. This image reproduces stock's
behaviour for the `MiSTer` binary's ABI and every SONAME it links; the boot chain and
`uboot.img` (shipped byte-identical, fetched by hash); the `/media/fat` mount flags
(`sync,dirsync`) and the read-only root with its login-time `remount,rw`; mainline exFAT
with the symlink extension (ADRs [0010](docs/decisions/0010-drop-out-of-tree-exfat.md),
[0019](docs/decisions/0019-exfat-symlinks-carried-patch.md)); the Bluetooth key store and
RTC; MIDI/MT-32, Samba and SSH/FTP; BusyBox applet coverage and the init scripts; and
`/MiSTer.version` semantics and the Downloader contract. Each has its own parity audit (see
the [documentation map](#documentation-map)).

---

<a id="hardware-validation-ledger"></a>
## Hardware validation

What has been tested on a real DE10-Nano. Treat anything not listed as unverified. Logs are
in [`docs/testlogs/`](docs/testlogs/); the DE25-Nano's state is in [its own section](#de25-nano).

| Subsystem | Status |
|---|---|
| Boot to the MiSTer menu, cores load | Tested |
| Bluetooth firmware load and controller pairing | Tested |
| Wi-Fi WPA3/SAE 5 GHz auto-connect (`rtw88`, RTL8822BU) | Tested |
| Downloader over HTTPS, and a full `update_all.sh` run leaving the image untouched | Tested |
| `PREEMPT_RT` kernel boots and runs MiSTer | Tested |
| dwc2 USB polling fix (1 kHz input) | Tested, measured on the RT kernel |
| `sdcard.img` flashed to a fresh card: installer, HDMI splash, first boot | Tested |
| Samba, MIDI, most Wi-Fi/Bluetooth chips | Build and CI only |
| RT latency | Not yet measured |

**Known regression:** the Logitech **G923 PlayStation variant** loses force feedback and
range control (it still works as a joystick). The G923 Xbox variant and G29/G27/G25 are
fully supported ([`patch-provenance` §9](docs/patch-provenance.md)).

Reports from other hardware are welcome, including "it just worked":
[`docs/user/beta-testing.md`](docs/user/beta-testing.md).

---

## Building it yourself

This is a plain Buildroot br2-external. The wrapper `Makefile` fetches the pinned Buildroot
into `work/buildroot`, verifies it against upstream's GPG-signed manifest, and forwards
every target with `BR2_EXTERNAL` and `O=` set:

```sh
make mister_de10nano_defconfig  # configure the DE10-Nano image into output/
make                            # build (the first run bootstraps a toolchain: hours, not minutes)
make linux-menuconfig           # or menuconfig, linux-rt-menuconfig, legal-info, <pkg>-rebuild, help…
make sdcard                     # after make: the SD-card installer image
make O=output-de25 mister_de25nano_defconfig && make O=output-de25   # the DE25-Nano (or: make de25)
```

`make` produces `output/images/linux.img`, `zImage_dtb`, `zImage_dtb-rt` and the stage-1
`mister-initramfs.cpio`.

**The one non-standard part is package selection.** The defconfig enables three Kconfig
profiles (`BR2_PACKAGE_MISTER_USERSPACE`, `_FIRMWARE`, `_DRIVERS`), and their `select` lists
live in `package/mister-*/Config.in`, so both boards share one package set. To answer "why
is package X in my image?", look in `package/mister-userspace/Config.in`
([`docs/buildroot-config.md`](docs/buildroot-config.md)).

Things that will bite you otherwise:

- **Don't pass `-j`.** Buildroot's top level is not parallel-safe; packages build in
  parallel internally.
- **Re-run `make mister_de10nano_defconfig`** after `make clean` or after a pull that moves
  `BUILDROOT_VERSION`; a stale config stops at an interactive prompt. A pin move is best
  followed by `make distclean`.
- **Keep defconfigs canonical.** After editing, run `make savedefconfig`;
  `scripts/check-defconfigs.sh` (a CI lint) checks each defconfig reproduces itself and that
  every profile `select` lands.

| Target | What it does |
|---|---|
| `make linux-rt` | Rebuild only the RT kernel |
| `make mister-initramfs` | Rebuild the stage-1 cpio (then `make linux-rebuild all` to re-embed it) |
| `make savedefconfig` | Write the config back to `configs/` |
| `make buildroot-verify` / `buildroot-showsig` | Verify the Buildroot tarball / show upstream's signed manifest |
| `make legal-info` | Generate the SBOM |
| `make clean` / `distclean` | Buildroot's meanings, per `O=`; `dl/` is kept |

**Host requirements:** standard build tools (`gcc`, `make`, `bc`, `flex`, `bison`, `cpio`,
`rsync`, `unzip`, `wget`/`curl`, `python3`), plus `dtc`, `qemu-user`/`qemu-system-arm` and
`shellcheck` for the tests. No `sudo` is needed.

---

## How it is put together

```
Makefile                   thin wrapper: fetch + verify Buildroot, forward everything else
configs/                   mister_de10nano_defconfig, mister_de25nano_defconfig
                           (rationale: docs/buildroot-config.md)
package/mister-{userspace,firmware,drivers}/   Kconfig profiles shared by both boards (ADR 0030)
package/                   drivers (Wi-Fi, xone…), libraries (libchdr, rcheevos…), linux-rt,
                           the stage-1 initramfs, itsalive, 7zip, munt, midilink…
linux/                     kernel extension that embeds the stage-1 initramfs
board/mister/common/       kernel config fragment and stage-1 initramfs base shared by both boards
board/mister/de10nano/
  linux.config             minimal kernel defconfig (an absent CONFIG_X is not "off")
  linux-patches/           the carried 6.18 series
  linux-patches-beta/      the 7.x (RT) series: symlinks into linux-patches/ plus re-anchored copies
  linux-patches-upstream/  what the exported tree needs but this image must not carry
  rootfs-overlay/          init scripts, sshd wiring, MiSTer-specific files
  initramfs-overlay/       the SD-card installer (it runs from stage 1)
  installer-splash/        its HDMI splash
board/mister/de25nano/     the DE25-Nano card (aarch64): kernel config and patches, device trees,
                           U-Boot scripts, installer
scripts/                   test suite, hash sync, SD-card builder, kernel export
docs/                      ADRs, parity audits, kernel reconciliation, user docs
```

**Two kernels, one image.** The Cyclone V is 32-bit ARM, where `PREEMPT_RT` cannot be a
boot-time switch, so RT is a second kernel package (`package/linux-rt`) in the same build.
It hard-asserts `CONFIG_PREEMPT_RT=y` and installs its modules into the one `linux.img`.

**An initramfs instead of the `loop=` kernel patch.** Stock patches `init/do_mounts.c` so the
kernel itself mounts `/media/fat` and loop-mounts `linux.img`. Here, a small BusyBox
initramfs embedded in the kernel does that in a shell script. It retries with `rootwait`,
probes vfat then exFAT, and drops to a rescue shell on failure, so it is debuggable and one
kernel patch fewer. It is also architecture-neutral: the DE25-Nano card boots the same way
([`docs/loop-boot-6.18.md`](docs/loop-boot-6.18.md), [`PLAN.md` §5](PLAN.md)).

---

## Verification and CI

[`scripts/ci-tests.sh`](scripts/ci-tests.sh) runs the whole non-hardware suite and prints a
digest last. It covers:

- image contract checks (kernel, `linux.img`, size budget);
- QEMU boot tests of the initramfs `/init` across its failure paths, on both kernels;
- an ABI smoke test that runs the **stock `MiSTer` binary** under `qemu-user` against the
  built rootfs (it must link cleanly and die only at FPGA access);
- per-service parity assertions against the shipped `rootfs.tar`;
- a functional test of the timezone hook against hostile network answers.

[`scripts/check-abi.sh`](scripts/check-abi.sh) runs the full SONAME/loader checklist from
[`docs/abi-contract.md`](docs/abi-contract.md).

CI (`build.yml`) builds both kernels and the image and runs that suite, plus patch and
defconfig lints, on every push to `master` and every PR. Releases are rebuilt clean from
`v*` tags, and publishing one regenerates `db.json`. Manual workflows prove that two
independent builds are byte-identical and build the DE25-Nano card. Renovate PRs get their
companion hashes refreshed automatically, and a weekly job tracks upstream's kernel fork.

The workflow-by-workflow table and its rationale: [`docs/ci.md`](docs/ci.md) ·
[`docs/reproducibility.md`](docs/reproducibility.md) · [`docs/renovate.md`](docs/renovate.md).

---

## Documentation map

| Start here | |
|---|---|
| [`docs/user/`](docs/user/) | Running it on real hardware |
| [`PLAN.md`](PLAN.md) | Goals, ABI contract, design rationale, risks |
| [`TASKS.md`](TASKS.md) | Phase-by-phase plan with acceptance criteria |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Before changing anything |
| [`docs/decisions/`](docs/decisions/) | The ADRs |

| Kernel | |
|---|---|
| [`docs/patch-provenance.md`](docs/patch-provenance.md) | Every carried patch: origin, upstream status, disposition |
| [`docs/kernel-recon/`](docs/kernel-recon/) | The per-commit reconciliation and its pipeline |
| [`docs/kernel-config-deltas.md`](docs/kernel-config-deltas.md) | Every kernel-config divergence from stock |
| [`docs/rt-beta-kernel.md`](docs/rt-beta-kernel.md) | The `PREEMPT_RT` 7.x variant |
| [`docs/kernel-export.md`](docs/kernel-export.md) | Exporting to a `Linux-Kernel_MiSTer`-style tree |
| [`docs/dwc2-usb-irq.md`](docs/dwc2-usb-irq.md) | USB host interrupt load and polling fixes |
| [`docs/cpu-isolation.md`](docs/cpu-isolation.md) | Keeping Linux work off the main program's CPU |
| [`docs/smart-drive-info.md`](docs/smart-drive-info.md) | `smartctl` and drive health through USB bridges |

| Contracts | |
|---|---|
| [`docs/abi-contract.md`](docs/abi-contract.md) | What the stock binary needs from kernel and rootfs |
| [`docs/boot-chain.md`](docs/boot-chain.md) | The U-Boot contract |
| [`docs/downloader-contract.md`](docs/downloader-contract.md) | How the Downloader decides to update |
| [`docs/package-manifest.md`](docs/package-manifest.md) | Stock's SONAMEs mapped to packages |
| [`docs/stock-inventory/`](docs/stock-inventory/) | The audited stock inventory |
| [`docs/uboot-mainline-port.md`](docs/uboot-mainline-port.md) | Mainline U-Boot for the DE10-Nano (builds, not shipped) |

| DE25-Nano | |
|---|---|
| [`docs/de25-nano-overview.md`](docs/de25-nano-overview.md) | **Start here:** the state, the differences from the DE10-Nano, and the map of every other DE25 document |
| [`docs/de25-faq.md`](docs/de25-faq.md) | Common questions, with the reasons behind the approach |
| [`docs/de25-boot-guide.md`](docs/de25-boot-guide.md) | How the board boots, step by step |
| [`docs/de25-core-loading.md`](docs/de25-core-loading.md) | How a core gets into the FPGA, and how that was proven |
| [`docs/de25-porting-lessons.md`](docs/de25-porting-lessons.md) | Porting a core: the checklist, the Quartus Prime Pro traps, the board faults and how they were found |
| [`docs/de25-simulation.md`](docs/de25-simulation.md) | Checking a port with free tools before its first build |
| [`docs/de25-framework-docs.md`](docs/de25-framework-docs.md) | The framework's own documents, in Template_MiSTer |
| [`docs/de25-memory-interfaces.md`](docs/de25-memory-interfaces.md) | Every memory path on both boards, side by side |
| [`docs/de25-fabric-interface.md`](docs/de25-fabric-interface.md) | What a host program needs to load a core and talk to it |
| [`docs/de25-sdcard.md`](docs/de25-sdcard.md) | The card: layout, build, first boot |
| [`docs/de25-nano-tasks.md`](docs/de25-nano-tasks.md) | What is open and what is done |
| [`docs/user/de25-first-boot.md`](docs/user/de25-first-boot.md) | For users (draft): what a card's first boot does |
| [`docs/user/de25-recovery.md`](docs/user/de25-recovery.md) | For users (draft): restoring the board's flash from a PC |

**Parity audits:** [stock reconciliation](docs/stock-reconciliation.md) ·
[stock binary reconciliation](docs/stock-binary-reconciliation.md) ·
[wifi](docs/wifi-parity.md) · [bluetooth](docs/bluetooth-parity.md) ·
[firmware](docs/firmware-parity.md) · [init](docs/init-parity.md) ·
[usb-automount](docs/usb-automount-parity.md) · [netfs](docs/netfs-parity.md) ·
[samba](docs/samba-parity.md) · [ssh-ftp](docs/ssh-ftp-parity.md) ·
[midi/mt32](docs/midi-mt32-parity.md) · [rtc](docs/rtc-parity.md) ·
[util-linux](docs/util-linux-parity.md)

**Engineering:** [version delta](docs/version-delta.md) · [size budget](docs/size-budget.md) ·
[Main_MiSTer shared libs](docs/main-shared-libs.md) · [DualSense tooling](docs/dualsense-tooling.md) ·
[debug tooling](docs/debug-tooling.md)

---

## Meet Root Kun

MiSTer Kun, in a hard hat and a hi-vis vest, running the site where this OS gets built.
The `#` on the hat is a root prompt: Buildroot builds the root filesystem, and the board
runs as root.

| | | |
|:-:|:-:|:-:|
| <img src="art/root-kun.png" width="200" alt="Root Kun: MiSTer Kun in a yellow hard hat with a # on the front, a hi-vis vest and a pencil behind the ear"> | <img src="art/root-kun-built.png" width="200" alt="Root Kun beside a terminal reading # make, BUILD OK"> | <img src="art/root-kun-crane.png" width="200" alt="Root Kun with a crane lowering a block labelled rootfs"> |
| **Site foreman** | **BUILD OK** | **Topping out** |
| <img src="art/root-kun-blueprint.png" width="200" alt="Root Kun with a defconfig blueprint"> | <img src="art/root-kun-kernel.png" width="200" alt="Root Kun with a corn kernel marked LTS"> | <img src="art/root-kun-patches.png" width="200" alt="Root Kun with a stack of .patch files"> |
| **defconfig** | **LTS kernel** | **Every patch in-tree** |
| <img src="art/root-kun-tarball.png" width="200" alt="Root Kun with a .tar box sealed with a green sha256 check"> | <img src="art/root-kun-stopwatch.png" width="200" alt="Root Kun with an RT stopwatch"> | <img src="art/root-kun-sdcard.png" width="200" alt="Root Kun with an SD card marked FRESH"> |
| **Hash-verified** | **PREEMPT_RT** | **Fresh SD card** |

Every variant comes as SVG and PNG in [`art/`](art/), with small icons in
[`art/icons/`](art/icons/); the generator is [`art-src/gen.py`](art-src/gen.py).

---

## Contributing and licensing

**Test reports are the most useful contribution right now.** Use the
[bug report](https://github.com/mcfbytes/Buildroot_MiSTer/issues/new?template=bug_report.yml)
and [hardware test report](https://github.com/mcfbytes/Buildroot_MiSTer/issues/new?template=hardware_report.yml)
templates; [`docs/user/beta-testing.md`](docs/user/beta-testing.md) lists what is most
wanted. Code changes follow [`CONTRIBUTING.md`](CONTRIBUTING.md): patch provenance, DCO
sign-off, reproducibility, no vendored binaries, hash-pinned sources, and no behaviour
changes hidden in build fixes.

- **Repository code:** GPLv3 ([`LICENSE`](LICENSE)).
- **Kernel patches** (`board/mister/*/linux-patches*/`): GPLv2.
- **Packages:** their upstream licenses; each release's `legal-info` is the authoritative SBOM.
- **MiSTer Kun artwork** ([`board/mister/de10nano/installer-splash/`](board/mister/de10nano/installer-splash/),
  [`art/`](art/), [`art-src/upstream/`](art-src/upstream/)): the mascot by **HeWhoisRed**,
  remastered by [baxysquare/mister_kun](https://github.com/baxysquare/mister_kun). It is
  free to use and remix with attribution; see
  [`board/mister/de10nano/installer-splash/upstream/LICENSE`](board/mister/de10nano/installer-splash/upstream/LICENSE).
  Root Kun in `art/` is derived from that remaster and shared on the same terms. None of it
  is GPLv3.
