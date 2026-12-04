# Firmware parity: `/lib/firmware` vs. stock (P3.3)

> ⚠ **Stock moved to Release 20260907, checked 2026-09-10 (kernel-side, not a
> re-build).** Every table below still measures against the **66-file 20250402
> inventory** (`docs/stock-inventory/20250402/firmware.md`) — this document's
> "present in the built image" numbers were not recomputed, since that requires a real
> build this pass did not run. What **was** checked: every "stock ships / does not ship"
> **claim** below, against `docs/kernel-recon/fork-sync-2026-09/evidence/
> stock-20260907-firmware.txt` (**89** paths — that file lists `firmware.tar.gz`'s contents;
> the 91-regular-file figure in `docs/stock-inventory/20260907/firmware.md` is the *installed*
> `/usr/lib/firmware` tree, i.e. those 89 plus `regulatory.db` and `regulatory.db.p7s`, which
> come from `rootfs.tar.bz2` itself. Both numbers are right for their own method; this document
> checks names against the 89-path list. Corrected by the Wave-4 audit, 2026-09-11 — it read
> "91 files" here. See `docs/stock-reconciliation.md` §0.1 for the full recount against our
> shipped list). One claim changes:
> **`brcm/BCM20702A1-0b05-17cb.hcd`** — flagged below as a file with no confirmed upstream
> source that P3.14 resolved with a maintainer-approved vendor fetch, framed throughout as
> "stock never had this file at all" — **is now in stock's own firmware set as of Release
> 20260907** (new; the 20250402 set never had it). Every other specific claim in this
> document (`ath3k-1.fw`/`ar3k/*.dfu` absent from stock; `mt7663*` absent; `brcm/brcmfmac*`
> and `cypress/*` absent — the "v10 additions" section's "stock ships none of them" list)
> was re-checked against the 89-path 20260907 list and **still holds** — none of those
> names appear in it either.
>
> ⚠ **Version staleness (noted 2026-08-01).** Every in-kernel-consumer check below was
> run against kernel **6.18.33**; the tree is now pinned to **6.18.41**. The
> `linux-6.18.33` paths and greps are left exactly as measured — they are the evidence.
> (The `linux-firmware` pin, `20260410`, is genuinely unchanged; verified.)
>
> **The specific unchecked questions** are (a) whether `drivers/bluetooth/btrtl.c` still
> has no RTL8192EE/EU chip-ID entry and `rtlwifi/` still has no `rtl8723de` driver —
> those are the only "no in-tree consumer" verdicts a kernel bump could invalidate — and
> (b) whether the 57-of-66 present count still holds against a current build's
> `rootfs.tar`. A `.y` bump on the same stable line does not normally add a driver, so
> none of this is expected to have moved; nobody has re-derived it.

## 2026-09 re-baseline: stock `release_20260907` (91 files)

Stock moved. `release_20260907` (kernel 6.18.38, mainline-first Wi-Fi — see
[`docs/verification/stock-release-20260907.md`](verification/stock-release-20260907.md))
ships **91** regular files under `/usr/lib/firmware`, up from the 66 every section below
was measured against. `docs/stock-inventory/20260907/firmware.md` has been **regenerated from the
20260907 image** (it is the list `scripts/ci-tests.sh` reads), so the *Missing* block
right here is the one CI enforces; the original P3.3 block further down is kept as the
historical record and is no longer parsed.

Of the 25 files stock added, **17** were already on this image (the four `rtw88/` and
three `rtw89/` blobs, `mediatek/mt7925/*` (2), the MT7961 Wi-Fi pair, `ath6k/AR6004/hw1.3/*`
(2), `rtlwifi/rtl8188fufw.bin`, `rtlwifi/rtl8192dufw.bin`, `xone_dongle_{02e6,02fe}.bin`) —
this project had shipped them since ADR 0016 / P3.3 / v10.x, stock caught up. Of the other
eight, four are deliberate absences listed below (`ath10k/QCA9377/*`, the two
laptop-internal xone PIDs), three were genuine gaps in **our** image — all in the
`rtl8xxxu` family this project relies on for the chips whose vendor forks it dropped, and
all closed by `package/linux-firmware-extra` in the same change as this section — and the
last looked like a gap and is not:

| Stock file | In-tree consumer (6.18) | Source here |
|---|---|---|
| `rtlwifi/rtl8710bufw_SMIC.bin`, `rtlwifi/rtl8710bufw_UMC.bin` | `drivers/net/wireless/realtek/rtl8xxxu/8710b.c: rtl8710bu_load_firmware()` — picks SMIC or UMC from the chip's vendor bits | pinned linux-firmware tree (WHENCE `File:` entries at 20260810), via `linux-firmware-extra` |
| `rtlwifi/rtl8192fufw.bin` | `rtl8xxxu/8192f.c: rtl8192fu_load_firmware()` | same |
| `rtlwifi/rtl8723bu_bt.bin` | `rtl8xxxu/8723b.c:489` names it as the alternative to `rtl8723bu_nic.bin` when `priv->enable_bluetooth` is set — but that flag is declared (`rtl8xxxu.h:1839`), **read** (`8723a.c:247`, `8723b.c:489`) and **never written** anywhere in the driver, in v6.18.38 and in stock's own `MiSTer-v6.18` alike. The branch is unreachable: the driver always requests `rtl8723bu_nic.bin`, which `RTL_87XX` installs | **deliberately not reproduced.** Upstream linux-firmware has never carried the `_bt` name (no `File:`/`Link:` in WHENCE); stock's copy is a byte-identical duplicate (sha256 `774f6628…6aea`, 9120 B) of `rtlwifi/rtl8723bs_bt.bin`, which we already ship. A file no code path can request is dead weight, not parity. If a future kernel ever sets the flag, `request_firmware()` has no alias fallback (it tries exact `fw_path` entries plus `.zst`/`.xz` only), so this row is the reminder to revisit |

Before this change an RTL8710BU or RTL8192FU dongle bound to `rtl8xxxu` and then died at
`request_firmware()` — the README's "RTL8710BU: in-kernel `rtl8xxxu`" row was hollow.

**Deliberately still not reproduced (14 of 91).** The nine P3.3 justifications below
stand unchanged, plus five new ones:

- `ath10k/QCA9377/hw1.0/board-2.bin`, `ath10k/QCA9377/hw1.0/firmware-6.bin` — stock now
  builds `ath10k_usb`; we do not, on upstream's own word ("EXPERIMENTAL … will not fully
  work", [`wifi-parity.md` §7](wifi-parity.md)). Shipping the firmware without the driver
  would be dead weight.
- `xone_dongle_02f9.bin`, `xone_dongle_091e.bin` — dongles soldered into laptop
  mainboards, physically unattachable to a DE10-Nano ([ADR 0003](decisions/0003-xone-firmware.md)).
  The two external adapters, `02e6` and `02fe`, ship via `package/xow-firmware`.
- `rtlwifi/rtl8723bu_bt.bin` — unreachable consumer, see the table above.

**Missing (14):**

```
RTL8192E/boot.img
RTL8192E/data.img
RTL8192E/main.img
ath10k/QCA9377/hw1.0/board-2.bin
ath10k/QCA9377/hw1.0/firmware-6.bin
mediatek/mt7662u.bin
mediatek/mt7662u_rom_patch.bin
rt2870_sw_ch_offload.bin
rtl_bt/rtl8192ee_fw.bin
rtl_bt/rtl8192eu_fw.bin
rtlwifi/rtl8723bu_bt.bin
rtlwifi/rtl8723defw.bin
xone_dongle_02f9.bin
xone_dongle_091e.bin
```

So the current position is **77 of 91** stock files reproduced, every absence a
documented decision. `scripts/ci-tests.sh` asserts the 77 against `rootfs.tar` on every
build.

> Everything from here down is the original P3.3 record against the **66-file**
> `release_20250402` inventory. Its "57 / 66" figures, its `linux-6.18.33` greps and its
> own "Missing (10)" block are left exactly as measured — they are the evidence for the
> nine justifications the table above inherits — but that block is **no longer the one CI
> parses** (the parser takes the first `Missing (N):` block in this file, which is now the
> one above).

This is the P3.3 deliverable for the **firmware population** half of
"Module loading & firmware infra" (TASKS.md). The **module-autoload** half
(kmod/depmod/eudev/xz-compression) was already done — see the P3.3 (core)
commit and `configs/mister_de10nano_defconfig`'s `BR2_PACKAGE_HOST_KMOD_XZ` /
`BR2_PACKAGE_KMOD_TOOLS` lines. This document covers only `/lib/firmware`.

**Target:** `docs/stock-inventory/20250402/firmware.md` — the authoritative 66-file
stock inventory (a 67th stock file, `xow_dongle.bin`, is P3.2's
`xow-firmware` package and is not repeated here).

**Method:** every file was checked two ways, not assumed from either source
alone, and the result below is **build-verified** — cross-checked against
the actual built `output/images/rootfs.tar`, not just `output/target/` or
Config.in reasoning:

1. Which Buildroot `linux-firmware` (or `wireless-regdb`) Config.in
   sub-option, if any, installs that literal path — read directly from
   `work/buildroot/package/linux-firmware/linux-firmware.mk` (1054 lines,
   read in full) and `work/buildroot/package/linux-firmware/Config.in`.
   This step alone **undersells** actual coverage: linux-firmware's own
   install step runs a WHENCE-driven pass that adds symlinks for files not
   explicitly selected but aliased (in upstream's own WHENCE) to a file
   that *was* installed — several stock files turned out to be reproduced
   this way despite no sub-option naming them (see below).
2. For every file **not otherwise reproduced**, whether *this project's
   pinned 6.18.33 kernel source* (`output/build/linux-6.18.33/`, not
   upstream HEAD, not stock's kernel) has an in-tree driver that requests
   that exact firmware path via `request_firmware()`/`MODULE_FIRMWARE()` —
   checked by grepping the actual built kernel source tree, cited per-file
   below — and whether the file exists at all in the linux-firmware tree
   (checked directly against the extracted, hash-verified tree, not assumed;
   originally audited against `20251011`, re-confirmed against the current
   `20260410` pin the package now reads from — the four kept files present,
   the three dropped ones still absent).
3. `tar -tvf output/images/rootfs.tar | grep lib/firmware` against the
   full 66-file stock list, diffed with `comm`.

## Summary (build-verified)

| Outcome | Count |
|---|---|
| **Present in the built image** (`output/images/rootfs.tar`) | **57 / 66** |
| Justified omission — driver (or the firmware itself) removed from/absent in the current kernel/upstream (obsolete) | 7 |
| Justified omission — no in-tree consumer at all, would need a new out-of-tree driver package (out of P3.3 scope) | 1 |
| Flagged — no confirmed upstream source, not fabricated | 1 |
| **Total not reproduced** | **9 / 66** |

> The original P3.3 run measured 56 present / 10 missing. `brcm/BCM20702A1-0b05-17cb.hcd`
> was subsequently sourced by `package/bcm20702-firmware` (P3.14,
> `BR2_PACKAGE_BCM20702_FIRMWARE=y` at `package/mister-firmware/Config.in`
> (it was in `de10nano-image.fragment` until 2026-09-03, `docs/buildroot-config.md` §12.2);
> `scripts/ci-tests.sh` fails the build if it is absent from the image), which is what
> moves present 56→57 and flagged 2→1. The obsolete count was independently a miscount:
> that section lists **seven** files, not six.

A **superset** beyond the 66 files is expected and fine (Buildroot's
`linux-firmware` sub-options are coarse per-chip-family groupings) — the
built image has **92 total `/lib/firmware` paths** (68 regular files + 23
symlinks + directory entries) vs. the 66-file stock target; 36 of those are
non-inventory siblings that rode along with an enabled sub-option (e.g.
`RTL_87XX_BT` also installs `rtl_bt/rtl8723cs_cg_fw.bin`, which stock never
shipped).

## Build-verified diff (the authoritative result)

Generated by extracting the stock 66-path list from
`docs/stock-inventory/20250402/firmware.md` and diffing it against
`tar -tf output/images/rootfs.tar | grep lib/firmware` with `comm`:

> ⚠ **This is the P3.3 run, before P3.14.** `brcm/BCM20702A1-0b05-17cb.hcd` still appears
> in the "Missing" block below; it now ships via `package/bcm20702-firmware` and
> `scripts/ci-tests.sh` asserts it. Read the counts as **57 present / 9 missing** today.
> The recorded `comm` output itself is left as it was produced.

**Present (56):** every top-level file except `rt2870_sw_ch_offload.bin`;
every `mediatek/` file except `mt7662u.bin` / `mt7662u_rom_patch.bin`; every
`rtl_bt/` file except `rtl8192ee_fw.bin` / `rtl8192eu_fw.bin`; every
`rtlwifi/` file except `rtl8723defw.bin`; `regulatory.db` +
`regulatory.db.p7s`; none of `RTL8192E/`; none of `brcm/`.

**Missing (10):**

```
RTL8192E/boot.img
RTL8192E/data.img
RTL8192E/main.img
brcm/BCM20702A1-0b05-17cb.hcd
mediatek/mt7662u.bin
mediatek/mt7662u_rom_patch.bin
rt2870_sw_ch_offload.bin
rtl_bt/rtl8192ee_fw.bin
rtl_bt/rtl8192eu_fw.bin
rtlwifi/rtl8723defw.bin
```

**A note on symlinks vs. regular files:** stock's inventory counts 66
*regular* files (`find -type f`). Several of our reproduced files land as
**symlinks**, not regular files — e.g. top-level `mt7601u.bin` →
`mediatek/mt7601u.bin`, `mt7650.bin` → `mediatek/mt7650.bin`,
`mt7662.bin`/`mt7662_rom_patch.bin` likewise, and (see below)
`rtl_bt/rtl8723d_config.bin` → `rtl8821c_config.bin`,
`rtlwifi/rtl8192eefw.bin` → `rtl8192eu_nic.bin`,
`rtlwifi/rtl8723bs_{ap_wowlan,nic,wowlan}.bin` → the corresponding
`rtl8723bu_*.bin`. This is **upstream linux-firmware's own WHENCE-driven
install behavior** (`copy-firmware.sh`'s logic, reproduced by
`work/buildroot/package/linux-firmware/linux-firmware.mk`'s
`LINUX_FIRMWARE_INSTALL_FW`), not something this project introduced, and it
is functionally identical to a regular file — `request_firmware()` resolves
symlinks transparently at the VFS level. Confirmed via
`tar -tvf output/images/rootfs.tar`, e.g.:

```
lrwxrwxrwx  ./usr/lib/firmware/rtl_bt/rtl8723d_config.bin -> rtl8821c_config.bin
lrwxrwxrwx  ./usr/lib/firmware/rtlwifi/rtl8192eefw.bin -> rtl8192eu_nic.bin
lrwxrwxrwx  ./usr/lib/firmware/rtlwifi/rtl8723bs_ap_wowlan.bin -> rtl8723bu_ap_wowlan.bin
```

**This corrected two Config.in-only conclusions reached before the build**:
`rtl_bt/rtl8723d_config.bin` and `rtlwifi/rtl8192eefw.bin` initially looked
like gaps (no sub-option's `LINUX_FIRMWARE_FILES` list names them
literally), but upstream's own WHENCE aliases both to a sibling file that
*is* installed by an enabled sub-option, so they show up in the image
without needing `linux-firmware-extra` at all. Same for the three
`rtlwifi/rtl8723bs_*.bin` files (aliased to their `rtl8723bu_*` USB
siblings) — present in the image even though no in-tree `rtl8723bs` (SDIO)
driver exists to use them (harmless unused bytes, not a gap).

## defconfig changes

These lines were added to `configs/mister_de10nano_defconfig` after
the P3.2 block. **Since 2026-09-03 they live in
`package/mister-firmware/Config.in`** — the layer shared by every board's
image stack — because the DE25-Nano image adopted the same set for parity
(owner decision; `docs/buildroot-config.md` §12, and §12.1 for the full
sub-option table this document feeds). The symbols and their rationale are
unchanged by that move; only the file holding them changed.

```
BR2_PACKAGE_LINUX_FIRMWARE=y
BR2_PACKAGE_LINUX_FIRMWARE_MEDIATEK_MT7601U=y
BR2_PACKAGE_LINUX_FIRMWARE_MEDIATEK_MT7610E=y
BR2_PACKAGE_LINUX_FIRMWARE_MEDIATEK_MT7650=y
BR2_PACKAGE_LINUX_FIRMWARE_MEDIATEK_MT76X2E=y
BR2_PACKAGE_LINUX_FIRMWARE_RALINK_RT2XX=y
BR2_PACKAGE_LINUX_FIRMWARE_RTL_81XX=y
BR2_PACKAGE_LINUX_FIRMWARE_RTL_87XX=y
BR2_PACKAGE_LINUX_FIRMWARE_RTL_87XX_BT=y
BR2_PACKAGE_LINUX_FIRMWARE_RTL_88XX_BT=y
BR2_PACKAGE_WIRELESS_REGDB=y
BR2_PACKAGE_LINUX_FIRMWARE_EXTRA=y
```

Each sub-option was picked as the smallest upstream grouping containing at
least one inventory file (see "Inventory → sub-option mapping" below for
the per-file citation). `wireless-regdb` is a separate Buildroot package
(not a `linux-firmware` sub-option) — upstream split `regulatory.db` out of
`linux-firmware` once the kernel gained direct `.db`-loading support in
4.15.

## `package/linux-firmware-extra` (the gap-fill package)

Four files land in no Buildroot `linux-firmware` Config.in sub-option
despite being genuinely present in upstream linux-firmware **and** having a
confirmed in-tree 6.18.33 kernel consumer (three more stock-parity files
joined them in 2026-09 — see the re-baseline section at the top; the
package's `.mk` carries the per-file citations for every member):

| File | In-tree consumer |
|---|---|
| `mediatek/mt7610u.bin` | `drivers/net/wireless/mediatek/mt76/mt76x0/mt76x0.h: MT7610U_FIRMWARE "mediatek/mt7610u.bin"` |
| `mediatek/mt7622pr2h.bin` | `drivers/bluetooth/btmtk.h: FIRMWARE_MT7622 "mediatek/mt7622pr2h.bin"` |
| `mediatek/mt7668pr2h.bin` | `drivers/bluetooth/btmtk.h: FIRMWARE_MT7668 "mediatek/mt7668pr2h.bin"` |
| `rtlwifi/rtl8723befw_36.bin` | `drivers/net/wireless/realtek/rtlwifi/rtl8723be/sw.c: fw_name = "rtlwifi/rtl8723befw_36.bin"` |
| `rtlwifi/rtl8710bufw_SMIC.bin`, `rtlwifi/rtl8710bufw_UMC.bin` (2026-09) | `drivers/net/wireless/realtek/rtl8xxxu/8710b.c: rtl8710bu_load_firmware()` |
| `rtlwifi/rtl8192fufw.bin` (2026-09) | `drivers/net/wireless/realtek/rtl8xxxu/8192f.c: rtl8192fu_load_firmware()` |

Rather than patching `work/buildroot/package/linux-firmware/linux-firmware.mk`
directly (that tree is gitignored/untracked — `work/` — so a hand-edit there
would not survive a `work/` re-extraction and is not part of this project's
source of truth), `package/linux-firmware-extra` is a small satellite
Buildroot package that:

- `depends on BR2_PACKAGE_LINUX_FIRMWARE` and takes the four files straight
  out of that package's OWN already-extracted tree (`$(LINUX_FIRMWARE_DIR)`) —
  no download or unpack of its own. It has no `_SOURCE`; its `EXTRACT_CMDS`
  simply copies the four members out of `$(LINUX_FIRMWARE_DIR)`, ordered after
  linux-firmware is built via `_EXTRACT_DEPENDENCIES`. This is the identical
  upstream snapshot, fetched and hash-verified exactly once by linux-firmware,
  so the four files always match the rest of the firmware on the image.
  (It used to fetch its OWN copy of the linux-firmware tarball at a separately
  pinned version — which DRIFTED to `20251011` while linux-firmware moved to
  `20260410`, and doubled the ~600 MiB download + `dl/` footprint; reading from
  the extracted tree removes both. See the `.mk` header for the full history.)
- installs them under their stock-matching paths in
  `$(TARGET_DIR)/lib/firmware/`;
- carries no `legal-info` entry of its own: with no `_SOURCE`, Buildroot skips
  it (it is treated as "part of Buildroot"), and the four files' licenses
  (`WHENCE`, `LICENCE.mediatek`, `LICENCE.ralink_a_mediatek_company_firmware`,
  `LICENCE.rtlwifi_firmware.txt`) are already recorded under the
  `linux-firmware` package, whose `LICENSE_FILES` lists all four.

**Three further candidates were tried and dropped** from this package:
`brcm/BCM20702A1-0b05-17cb.hcd`, `rtl_bt/rtl8723d_config.bin`,
`rtlwifi/rtl8192eefw.bin`. The latter two turned out not to need a satellite
package at all (present via WHENCE symlink, see above). The first —
`brcm/BCM20702A1-0b05-17cb.hcd` — is a genuine gap with **no available
source**: see "Flagged" below.

## Flagged: no confirmed source (1 file, not fabricated; a 2nd since resolved)

Per the task's explicit rule — do not fabricate a source — these are
documented, not sourced from an unpinned/unverified mirror:

- **`brcm/BCM20702A1-0b05-17cb.hcd`** — **RESOLVED in P3.14**, no longer a gap.
  (Broadcom BT patch for an ASUS-branded BCM20702A1 adapter, VID:PID
  `0b05:17cb`; `drivers/bluetooth/btbcm.c` constructs `brcm/BCM%s%s.hcd` from
  the chip's VID:PID and uploads it at power-up. `CONFIG_BT_HCIBTUSB_BCM=y`.)
  It is genuinely absent from the pinned `linux-firmware` snapshot (checked:
  the whole tarball has exactly one `.hcd`, `brcm/BCM-0bb4-0306.hcd`, an
  unrelated HTC device; no Broadcom-*Bluetooth* Config.in menu exists in
  Buildroot's linux-firmware — only Broadcom *WiFi* has toggles). Because
  BCM20702 dongles (the common ASUS USB-BT400 and generics) are real MiSTer
  hardware, this is now sourced by **`package/bcm20702-firmware`** — a
  hash-pinned build-time fetch from `winterheart/broadcom-bt-firmware`,
  installing the byte-size-identical (35000 B) stock file to
  `/lib/firmware/brcm/`, never a committed blob. Same maintainer-approved
  vendor-firmware posture as xow (ADR 0003). So the current firmware parity is
  **57 of 66** stock files reproduced; only the one below remains flagged.
  **Update, 2026-09-10:** this file is no longer purely "beyond-stock, ours alone" —
  `evidence/stock-20260907-firmware.txt` shows Release 20260907's stock firmware set now
  ships `brcm/BCM20702A1-0b05-17cb.hcd` too (absent from the 20250402/66-file set this
  document audits against). The P3.14 package's provenance and reasoning (no Buildroot
  Config.in menu, hash-pinned vendor fetch) are unaffected — recorded here because the
  "genuine gap, no stock counterpart" framing above no longer describes the current
  release, only the 20250402 one this document's numbers are still built on.

- **`rt2870_sw_ch_offload.bin`** — not in upstream linux-firmware's
  `WHENCE` (fetched and searched; only the ordinary `rt2870.bin` entry
  exists, which *is* shipped), and no in-tree 6.18.33 driver requests it by
  that literal name (`rt2800usb.h`'s only firmware macro is
  `FIRMWARE_RT2870 "rt2870.bin"`). Public information describes it as an
  alternate/optional firmware variant from third-party vendor tooling, not
  part of the kernel.org linux-firmware project.

**Recommendation for review:** both are candidates for "genuinely
vestigial in stock, no driver ever loaded them by that literal name" —
omitting them costs nothing functionally. If a known-good source exists for
either, provide it and it can be hash-pinned into
`package/linux-firmware-extra` the same way the other four gap files are.

- **`RTL8192E/{boot.img,data.img,main.img}`** is listed separately below
  (obsolete, not "no source" — the driver was deleted from Linux) but is
  worth noting it is *also* absent from the pinned upstream tarball
  (`tar tf ... | grep -i 'rtl8192e/'` → zero hits) — upstream pruned the
  firmware alongside the driver, so there is no path to reproducing it even
  if desired.

## Justified omissions — obsolete (7 files)

Driver removed from the kernel, or firmware removed from upstream
linux-firmware, or both — confirmed against this project's actual pinned
6.18.33 kernel source and the actual pinned linux-firmware tarball, not
assumed:

- **`RTL8192E/boot.img`, `RTL8192E/data.img`, `RTL8192E/main.img`** —
  consumed only by `drivers/staging/rtl8192e` (the PCIe RTL8192E driver),
  which was **deleted from the kernel in Linux 6.13** ("staging: rtl8192e:
  delete the driver"). Confirmed directly: `output/build/linux-6.18.33/
  drivers/staging/` has no `rtl8192e*` entry, and
  `grep -rl "RTL8192E/" output/build/linux-6.18.33/drivers` returns zero
  hits. Also absent from the pinned linux-firmware tarball itself (see
  above) — upstream removed the firmware too.
- **`mediatek/mt7662u.bin`, `mediatek/mt7662u_rom_patch.bin`** — superseded/
  renamed, not missing: the in-tree `mt76x2u` USB driver (present, built)
  requests the **top-level** `mt7662.bin`/`mt7662_rom_patch.bin` (already
  shipped, confirmed via `usb_mcu.c: request_firmware(&fw, MT7662_FIRMWARE
  /MT7662_ROM_PATCH, ...)`), not `mediatek/mt7662u*.bin`. That stock
  filename is the old out-of-tree driver's naming convention.
- **`rtl_bt/rtl8192ee_fw.bin`, `rtl_bt/rtl8192eu_fw.bin`** — these DO exist
  in the pinned linux-firmware tarball (confirmed via `tar tf`), but have
  **zero in-tree consumer**: `grep -n "8192" drivers/bluetooth/btrtl.c`
  returns nothing — the in-tree Realtek BT chip-ID table has no
  RTL8192EE/EU entry in 6.18.33 at all (unlike `rtlwifi/rtl8192eefw.bin`
  below, where the *WiFi* driver source still exists, just Kconfig-gated
  off, this is a case where no code path in the kernel could ever request
  this filename). Not added to `linux-firmware-extra`: shipping firmware
  with no possible consumer anywhere in the kernel tree isn't parity, it's
  dead weight.

## Justified omission — no in-tree consumer, would need a new driver package (1 file)

- **`rtlwifi/rtl8723defw.bin`** — exists in the pinned linux-firmware
  tarball (confirmed via `tar tf`), but there is no `rtl8723de` directory
  anywhere under `drivers/net/wireless/realtek/rtlwifi/` in this kernel
  (only `rtl8192d`, `rtl8192de`, `rtl8192du`, `rtl8723ae`, `rtl8723be`,
  `rtl8723com` exist) — mainline never carried an in-tree RTL8723DE driver.
  Reproducing this file's *usability* would need a new out-of-tree driver
  package (P3.1-scope, not P3.3). `rtlwifi/rtl8723bs_{ap_wowlan,nic,
  wowlan}.bin` have the identical "no in-tree SDIO driver" situation but
  are present in the image anyway (WHENCE-aliased to their `rtl8723bu_*`
  USB siblings which a real sub-option installs) — harmless unused bytes,
  not something this package needed to add deliberately.

## A note on `rtlwifi/rtl8192eefw.bin` and `CONFIG_RTL8192EE`

`rtlwifi/rtl8192eefw.bin` **is present** in the built image (WHENCE symlink
to `rtl8192eu_nic.bin`, see above) — but its actual in-tree driver source
(`drivers/net/wireless/realtek/rtlwifi/rtl8192ee/`) is not currently built:
`board/mister/de10nano/linux.config` has no `CONFIG_RTL8192EE` line at all
(only `CONFIG_RTL8192CU=m` among the rtlwifi family, per P3.1). This is a
**P3.1/kernel-config gap, not a P3.3 firmware gap** — flagging it for the
orchestrator rather than fixing it here, since kernel-config changes are a
full-rebuild-risk decision (per the project's build lessons) out of this
task's remit. The firmware being present already means no follow-up would
be needed if that config gap is ever closed.

## Full inventory → source mapping

### Top-level (9 files)

| File | Source |
|---|---|
| `mt7601u.bin` | `MEDIATEK_MT7601U` → `mediatek/mt7601u.bin` + WHENCE symlink |
| `mt7650.bin` | `MEDIATEK_MT7650` (filed under Buildroot's "Bluetooth firmware" Config.in menu — MT7650 is a WiFi+BT combo chip — but is the only toggle installing this WiFi file) → `mediatek/mt7650.bin` + WHENCE symlink |
| `mt7662.bin`, `mt7662_rom_patch.bin` | `MEDIATEK_MT76X2E` → `mediatek/mt7662*.bin` + WHENCE symlink; also what the in-tree `mt76x2u` USB driver requests directly |
| `regulatory.db`, `regulatory.db.p7s` | `BR2_PACKAGE_WIRELESS_REGDB` (separate package) |
| `rt2870.bin` | `RALINK_RT2XX` (`rt2800usb.h: FIRMWARE_RT2870`) |
| `rt2870_sw_ch_offload.bin` | **Flagged, not reproduced** |
| `xow_dongle.bin` | P3.2 (`package/xow-firmware`) |

### `RTL8192E/` (3 files) — obsolete, see above

### `brcm/` (1 file) — `BCM20702A1-0b05-17cb.hcd` via `package/bcm20702-firmware` (P3.14), see above

### `mediatek/` (6 files)

| File | Source |
|---|---|
| `mt7610e.bin` | `MEDIATEK_MT7610E` |
| `mt7610u.bin` | `linux-firmware-extra` |
| `mt7622pr2h.bin` | `linux-firmware-extra` |
| `mt7662u.bin`, `mt7662u_rom_patch.bin` | obsolete/renamed, see above |
| `mt7668pr2h.bin` | `linux-firmware-extra` |

### `rtl_bt/` (16 files)

| File | Source |
|---|---|
| `rtl8192ee_fw.bin`, `rtl8192eu_fw.bin` | obsolete, see above |
| `rtl8723a_fw.bin`, `rtl8723b_fw.bin`, `rtl8723d_fw.bin`, `rtl8761a_fw.bin`, `rtl8761bu_config.bin`, `rtl8761bu_fw.bin` | `RTL_87XX_BT` |
| `rtl8723d_config.bin` | `RTL_88XX_BT` glob install of `rtl8821c_config.bin` + WHENCE symlink |
| `rtl8812ae_fw.bin`, `rtl8821a_fw.bin`, `rtl8821c_config.bin`, `rtl8821c_fw.bin`, `rtl8822b_config.bin`, `rtl8822b_fw.bin`, `rtl8822cu_fw.bin` | `RTL_88XX_BT` (glob `rtl_bt/rtl88*.bin`) |

### `rtlwifi/` (31 files)

| File | Source |
|---|---|
| `rtl8188efw.bin`, `rtl8188eufw.bin`, `rtl8192cfw.bin`, `rtl8192cfwU.bin`, `rtl8192cfwU_B.bin`, `rtl8192cufw.bin`, `rtl8192cufw_A.bin`, `rtl8192cufw_B.bin`, `rtl8192cufw_TMSC.bin`, `rtl8192defw.bin`, `rtl8192eu_ap_wowlan.bin`, `rtl8192eu_nic.bin`, `rtl8192eu_wowlan.bin`, `rtl8192sefw.bin` | `RTL_81XX` |
| `rtl8192eefw.bin` | `RTL_81XX`'s `rtl8192eu_nic.bin` + WHENCE symlink (see "A note on rtl8192eefw.bin" above re: `CONFIG_RTL8192EE`) |
| `rtl8712u.bin`, `rtl8723aufw_A.bin`, `rtl8723aufw_B.bin`, `rtl8723aufw_B_NoBT.bin`, `rtl8723befw.bin`, `rtl8723bs_bt.bin`, `rtl8723bu_ap_wowlan.bin`, `rtl8723bu_nic.bin`, `rtl8723bu_wowlan.bin`, `rtl8723fw.bin`, `rtl8723fw_B.bin` | `RTL_87XX` |
| `rtl8723befw_36.bin` | `linux-firmware-extra` |
| `rtl8723bs_ap_wowlan.bin`, `rtl8723bs_nic.bin`, `rtl8723bs_wowlan.bin` | `RTL_87XX`'s `rtl8723bu_*.bin` + WHENCE symlink (no in-tree `rtl8723bs` SDIO driver exists to use them — present but functionally inert) |
| `rtl8723defw.bin` | justified omission, see above |

## Build issues hit and fixed

1. **First `make all` attempt failed** (`tar: ... Not found in archive` for
   all seven originally-planned `linux-firmware-extra` members). Root
   cause: the upstream tarball has a `linux-firmware-20251011/` wrapper
   directory around every member (confirmed via `tar tf`), same as why the
   sibling `linux-firmware` package's own `EXTRACT_CMDS` pipes through
   `tar --strip-components=1`. The custom `EXTRACT_CMDS` here didn't
   account for it. Fixed: member names now given wrapper-prefixed
   (`$(addprefix linux-firmware-$(LINUX_FIRMWARE_EXTRA_VERSION)/, ...)`)
   with `--strip-components=1` on the extraction. **(Historical: the package
   was later rewritten to copy the members out of linux-firmware's already-
   extracted tree instead of unpacking a tarball of its own, so there is no
   longer any tarball wrapper or `--strip-components` here — see the mechanism
   bullets above and the `.mk` header.)**
2. **After that fix, 3 of the original 7 members still failed** (`brcm/
   BCM20702A1-0b05-17cb.hcd`, `rtl_bt/rtl8723d_config.bin`,
   `rtlwifi/rtl8192eefw.bin`) — genuinely absent from the pinned tarball
   (verified via its own file listing), not an extraction bug. Two of the
   three turned out not to be needed anyway (WHENCE symlinks from an
   already-enabled sub-option supply them); the third
   (`brcm/BCM20702A1-0b05-17cb.hcd`) is flagged above. Dropped all three
   from `linux-firmware-extra`'s member list; second rebuild succeeded
   (`make linux-firmware-extra-dirclean && make all`, exit 0).

## Regression checks (build-verified)

Full `make all` run, both required:

- `scripts/check-zimage-dtb.sh output/images/zImage_dtb` — **all
  assertions passed** (8,771,373 bytes).
- `scripts/check-linux-img.sh output/images/linux.img` — **all assertions
  passed** (536,870,912 bytes), including the SSH-host-key ADR-0015 checks.
- Module-autoload machinery (P3.3 core, already done — not this task's
  work, but re-verified for no regression): `output/images/rootfs.tar`'s
  `usr/lib/modules/6.18.33/modules.dep` has **57 lines**,
  `modules.alias` has **977 lines** — both grew vs. the pre-P3.3 baseline
  (42+/826+), consistent with more modules building successfully across
  P3.1–P3.3, not a regression.

## Size impact

See `docs/size-budget.md` — `/lib/firmware` totals **3.1 MiB** in the built
image (68 regular files + 23 symlinks); P3.3's own addition (beyond P3.2's
already-committed xow-firmware) is **≈ 2.9 MiB**. The image remains at
**60.6% free** (310.7 MiB / 512 MiB), well above the 15% floor.

> ⚠️ **P3.3-era figures — superseded.** These predate v9/v10. See the v10 size section
> below: `/lib/firmware` is now ~49 MiB and the image measures 287 MiB used / 225 MiB
> free (44.0% free, still PASS).

---

## v10 additions — firmware beyond the stock inventory

Everything above audits the image against stock's 66-file inventory. The
files below are **not** stock-parity items: stock ships none of them. They
exist because this project builds drivers stock never had, and a built driver
with no firmware is worse than an absent one — it probes, binds, and *then*
fails at `request_firmware()`, which reads as broken hardware rather than as
an unsupported dongle. Rationale and the per-file driver citation are in
`docs/wifi-parity.md` §6.

| Added | Option | Backs | Notes |
|---|---|---|---|
| `ath3k-1.fw` | `BR2_PACKAGE_LINUX_FIRMWARE_AR3011` | `ath3k` (`CONFIG_BT_ATH3K=m`) | driver was **already built with no firmware at all** |
| `ar3k/*.dfu` | `BR2_PACKAGE_LINUX_FIRMWARE_AR3012_USB` | `ath3k` AR3012 patch/config RAM | same |
| `brcm/brcmfmac43143.bin`, `43236b.bin`, `43242a.bin`, `43569.bin`, `4373.bin` (+ SDIO/PCIe siblings) | `BR2_PACKAGE_LINUX_FIRMWARE_BRCM_BCM43XX`, `_BCM43XXX` | `brcmfmac` (`CONFIG_BRCMFMAC=m`, new) | the four USB parts are the target; siblings ride along |
| `cypress/cyfmac*` | `_CYPRESS_CYW43XX`, `_CYW43XXX` (auto-`select`ed) | same driver, post-acquisition chip names | selects fire automatically, confirmed in `output/.config` |
| `mediatek/mt7663pr2h.bin`, `mt7663_n9_v3.bin`, `mt7663pr2h_rebb.bin`, `mt7663_n9_rebb.bin` | `linux-firmware-extra` | `mt7663u` (`CONFIG_MT7663U=m`) | **no Buildroot sub-option covers any mt7663 file**; driver was already built with no firmware |

Two structural points worth carrying forward:

1. **`CONFIG_MT7663U` and `CONFIG_BT_ATH3K` were both already enabled with
   zero firmware on the image.** That is the failure mode this doc's
   inventory-vs-built diff is designed to catch, but the diff is scoped to
   *stock's* 66 files — a beyond-stock driver has nothing to diff against, so
   it fell through. The durable fix is to check firmware coverage from the
   **driver** side (every `MODULE_FIRMWARE()` in every module we build) rather
   than only from the stock-inventory side. Not done here; recorded as the
   next useful audit.

2. **`linux-firmware-extra`'s recipes are now generated from its
   `_MEMBERS` list** via `$(foreach ... $(sep))` instead of three
   hand-maintained copies of the same file list. The three used to agree, but
   nothing enforced it; a file listed but not copied fails silently.

### Size impact of the v10 additions

Measured with `du` on `output/target/usr/lib/firmware` after a completed
`make all`, not estimated:

| Added | Size |
|---|---|
| `brcm/` (minus the pre-existing 34 KiB BCM20702 `.hcd`) | 9.5 MiB |
| `cypress/` | 5.5 MiB |
| `mediatek/mt7663*` ×4 | 1.2 MiB |
| `ar3k/` (18 `.dfu`) | 343 KiB |
| `ath3k-1.fw` | 241 KiB |
| **Total v10 addition** | **≈16 MiB** |

Nearly all of it is Broadcom/Cypress. Buildroot's `BRCM_*`/`CYPRESS_*`
sub-options are coarse per-family groupings, so SDIO and PCIe firmware rides
along with the USB files actually wanted — and on this board neither bus can
reach a WiFi chip (`CONFIG_PCI` is unset; the sole MMC host drives the boot SD
card). The USB-only subset is ≈2.2 MiB, so a curated `linux-firmware-extra`
member list could reclaim ≈13 MiB if the budget ever tightens.

It does not need to now — `scripts/check-size-budget.sh output/images/linux.img`
on this build: **287 MiB used, 225 MiB free, 44.0% free, PASS** (floor 15%).

> ⚠️ **`docs/size-budget.md` is stale and should be regenerated.** It records
> `/lib/firmware` as "3.1 MiB, 68 regular files + 23 symlinks" and the image as
> "201.3 MiB used / 60.6% free". Both predate v9: `rtw89/` alone is now 25 MiB
> — bigger than every v10 addition combined — and the directory holds **49 MiB
> across 188 regular files + 67 symlinks**. Flagged rather than hand-edited
> here, since that file is a generated report.

### v10.1 — firmware for the USB-driver round-out

`docs/wifi-parity.md` §7 audited every USB WiFi driver 6.18.40 offers against
what this image builds and added the three non-ancient ones that were missing.
Their firmware:

| Added | Option | Backs | Size |
|---|---|---|---|
| `rtlwifi/rtl8192dufw.bin` | `linux-firmware-extra` | `rtl8192du` (`CONFIG_RTL8192DU=m`) | 31 KB |
| `ath6k/AR6004/hw1.2`, `hw1.3` | `BR2_PACKAGE_LINUX_FIRMWARE_ATHEROS_6004` | `ath6kl_usb` | 132 KB |
| `rsi/rs9113_*.rps`, `rsi/rs9116_wlan.rps` | `_REDPINE_RS9113` + `_REDPINE_RS9116` | `rsi_usb` | 1.3 MB |

`rtl8192dufw.bin` is the fourth instance of this file's recurring pattern:
Buildroot's sub-option ships the **PCIe** member of a chip pair and not the
**USB** one. `_RTL_81XX` installs `rtlwifi/rtl8192defw.bin` but not
`rtl8192dufw.bin`, exactly as `_MEDIATEK_MT7610E` installs `mt7610e.bin` but
not `mt7610u.bin`. Worth checking `…e.bin`/`…u.bin` pairs first whenever a USB
driver reports a missing firmware file.

Both `_REDPINE_*` toggles are required, not just `_RS9113`: the driver's
firmware table (`rsi_91x_hal.c:35`) requests `rsi/rs9116_wlan.rps`.

Total v10.1 addition ≈1.5 MB, so the combined v10+v10.1 firmware growth is
≈17.5 MB. The size-budget caveat recorded under the v10 section still applies
unchanged.

### 2026-09-10 — AIC8800, and a firmware layout that breaks the rules

`package/aic8800` (see `docs/wifi-parity.md` §10.1) adds **6.6 MiB over 84 files** —
the largest single firmware addition this image has ever taken, about 38% of the
combined v10+v10.1 growth on its own.

| Added | Option | Backs | Size |
|---|---|---|---|
| `aic8800/*` (16 files) | `BR2_PACKAGE_AIC8800` | AIC8800 / 8801 (11ac) | 2.9 MB |
| `aic8800D80/*` (15 files) | same | 8800D80 — Tenda U2/U11/U11 Pro | 2.1 MB |
| `aic8800D80X2/*` (13 files) | same | 8800D80X2 | 828 KB |
| `aic8800DC/*` (20 files) | same | 8800DC/DW — TX1U Nano class | 424 KB |
| `aic8800D80N/*` (14 files) | same | 8800D80N | 400 KB |
| `aic8800DLN/*` (2 files) | same | 8800DLN | 20 KB |

**These blobs do NOT follow this document's normal rules, and that is deliberate.**
Everything else catalogued here is installed flat under `/lib/firmware/` (or a
vendor subdirectory like `rtlwifi/` that the kernel's firmware loader searches) and
is requested through `request_firmware()`. AIC8800 does neither:

- `CONFIG_USE_FW_REQUEST` is `n` in both vendor module Makefiles, so the driver
  **never calls `request_firmware()`**. None of `/lib/firmware`'s normal search
  behaviour applies — no fallback paths, no `firmware_class` at all.
- It `filp_open()`s a path it concatenates itself, appending a **per-chip
  subdirectory** chosen at runtime from the USB `chipid`
  (`aic_load_fw/aicbluetooth.c:320-337`, plus per-variant `strcat`s in
  `aic8800_fdrv`). So the file it actually opens is
  `/lib/firmware/aic8800D80/fmacfw_8800d80_u02.bin`.

**Installing these flat into `/lib/firmware/` — which is what every other entry in
this document does — produces a driver that probes, fails, and brings up no
interface**, with nothing in `dmesg` but a `firmware path = …` line. That is the
exact failure mode §6 of `docs/wifi-parity.md` exists to prevent, reached by a route
no previous firmware here could take. `scripts/ci-tests.sh` asserts one file per
variant *at its subdirectory path* so a layout regression fails loudly.

All six variants ship rather than only the two or three today's retail dongles use.
Trimming would save ~4 MB, but the chip is selected at runtime from the USB ID and
the point of the package is that an unidentified cheap AX stick works.

**Size budget.** This takes the running firmware total to ≈24 MB of additions since
v9. `docs/size-budget.md`'s caveat is unchanged and still unresolved: the recorded
runs (287 MiB used / 225 MiB free, and 290/222) both predate this, and nobody has
re-run `scripts/check-size-budget.sh` since. 6.6 MiB against ~222 MiB free is ~3%
of headroom, so the budget is not in danger — but that is arithmetic on a stale
measurement, not a measurement.

### 2026-10-01 — parity re-measured against stock Release 20260912

Stock 20260912 was compared per driver: for every Wi-Fi/Bluetooth module in each image,
`modinfo -F firmware` against the files that ship (stock: `modules.tar.gz`,
`firmware.tar.gz`, the zImage's IKCONFIG, and the base rootfs, which is where its
`regulatory.db` lives). Stock had closed most of its gaps. These are the files it shipped
and we did not, plus gaps on both sides, and what this change does with each. The cut-off
is chips under ~15 years old, or anything free when its driver is already built.

| Added | Driver | Chip, year | Size |
|---|---|---|---|
| `qca/rampatch_usb_*`, `qca/nvm_usb_*` (all upstream USB names) + `qca/QCA2066/` | btusb (no `CONFIG_BT_QCA` needed) | Rome 2.0–3.2 (2014–16), WCN6855/QCA2066 (2020–21), WCN785x (2023) | ~1.3 MB |
| `rtl_bt/rtl8761cu_{fw,config}.bin` | btrtl | RTL8761CU USB dongle (2023) | 10 KB |
| `rtl_bt/rtl8922au_{fw,config}.bin` | btrtl | RTL8922AU Wi-Fi 7 combo, BT half (2024) | 71 KB |
| `mediatek/BT_RAM_CODE_MT7961_1a_2_hdr.bin` (`_MEDIATEK_MT7920_BT`) | btmtk | MT7920 BT half (2023) | 483 KB |
| `mrvl/usb8797_uapsta.bin`, `usb8801_uapsta.bin` (`_MWIFIEX_USB8797/8801`), `mrvl/usbusb8997_combo_v4.bin` | mwifiex_usb | 88W8797 (2012), 88W8801 (2014), 88W8997 (2016) | 1.4 MB |
| `rt73.bin` (`_RALINK_RT73`) | rt73usb | RT73 (2005): over the cut-off, but 2 KB and the driver is already built | 2 KB |

Checked and **not** added:

- `ar3k/<id>/{PS_ASIC.pst,RamPatch.txt,ar3kbdaddr.pst}` (stock ships them): only the UART
  `hci_ath` path reads these; USB `ath3k.c` loads `ar3k/AthrBT_*.dfu` and `ramps_*.dfu`,
  which already ship.
- `rtlwifi/rtl8723bu_bt.bin` (stock ships it): stock's copy is byte-identical to
  linux-firmware's `rtlwifi/rtl8723bs_bt.bin` (the SDIO part, renamed), and 6.18's
  `rtl8xxxu` never requests it: `enable_bluetooth` is read but never set, so RTL8723BU
  always loads `rtl8723bu_nic.bin`.
- `mrvl/usb8766_uapsta.bin` (2011), `libertas/usb8388*`, `lbtf_usb.bin` (2006–07): ancient.
  Their drivers still build without firmware, as on stock.
- `xone_dongle_02f9.bin`, `xone_dongle_091e.bin` (stock ships them): xone's own table marks
  both PIDs as adapters built into laptops (ASUS/Lenovo, Surface Book 2).

Stock-side findings for upstream (not changes here): stock lacks BT firmware for the Realtek
Wi-Fi 6 combos (`rtl8851bu`, `rtl8852au/bu/btu/cu`) and `carl9170-1.fw`, and builds no
`brcmfmac`, `ath9k_htc` or `rsi`. Several of its blobs are older than linux-firmware:
`rtl_bt/rtl8761bu_fw.bin` (2021; upstream 2023), `rtl_bt/rtl8822cu_fw.bin` and
`rtl8723d_fw.bin` (2018), `rtlwifi/rtl8188eufw.bin` and `rtl8192cu/eu*` (2018), and
`regulatory.db` (2022). It does not need `rtl_bt/rtl8761b_fw.bin`, which is the UART variant.

### 2026-12-04 — QCC2072 Bluetooth, one linux-firmware release ahead

Linux 7.4 adds btusb's Qualcomm multi-subsystem transport (`CONFIG_BT_HCIBTUSB_QCOM`, on in the
DE25's `linux.config` §17) for the QCC2072 (`0cf3:ea00`). It loads `qca/QCC2072/rampatch_usb_*`,
`nvm_usb_*`, `peripatch_usb_*` and `perinvm_usb_*`, which upstream linux-firmware first carries in
**20261124**; Buildroot 2026.11 (and Buildroot master on this date) pins 20261019.

`linux-firmware-extra` cannot supply them: it copies from Buildroot's own extracted tarball, by design
(a separately pinned tarball drifted once and doubled a ~650 MB download). So
`package/qcc2072-bt-firmware` fetches the six files and `LICENSES/LICENSE.qcom` + `NOTICE.qca` one by
one from gitlab's raw URLs at the `20261124` tag (each fetched twice, byte-identical; `LICENSE.qcom`
also matches 20261019's), installs them under `/lib/firmware/qca/QCC2072/` with WHENCE's 30
board-ID links, and is selected by the DE25 defconfig only: no DE10 kernel has the transport.

**Retire it** when Buildroot's linux-firmware reaches 20261124 or later: move the six files and the
links into `linux-firmware-extra` (whose install would then need the links), and drop the package.
Untested on hardware: no QCC2072 dongle is at hand.
