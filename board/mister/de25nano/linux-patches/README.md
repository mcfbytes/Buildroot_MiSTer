# DE25-Nano kernel patch series — what is here and why

**Base:** mainline Linux **7.4**, aarch64 (Agilex 5), since 2026-12-21 (7.4-rc7 from 2026-12-14, 7.4-rc6 from 2026-12-07, 7.4-rc5 from 2026-11-30, 7.4-rc4 from 2026-11-23, 7.4-rc3 from 2026-11-17): a local-only pin with no
CI artifact ([`docs/de25-kernel-config.md`](../../../../docs/de25-kernel-config.md), 2026-11-17 note). See
[`docs/de25-implementation-path.md`](../../../../docs/de25-implementation-path.md) §5 for the
version pin's history.

**Shape.** This directory follows the same house pattern as
[`board/mister/de10nano/linux-patches-beta/`](../../de10nano/linux-patches-beta/): every patch
shared with the DE10 is a **relative symlink** into the DE10 series, so there is exactly one copy
of each shared patch in the tree and a fix to it lands on both boards at once. Only genuinely
DE25-specific patches are real files here. The **seven 7.4-rebased copies** (`0014`, `0015`, `0017`,
`0031`, `0033`, `0036`, `0061`) were real files here from the 7.4-rc3 move until 2026-12-21, when the
DE10's RT kernel also moved to 7.4. They now live in `linux-patches-beta/` and this directory
links to them (see "RE-ANCHORED AT 7.4-rc3" through "MOVED TO 7.4" at the end).

**Numbering.** The shared series keeps its DE10 4-digit prefixes (`0010`–`0042`) so
`support/scripts/apply-patches.sh` applies it in the same order on both boards. DE25-local
patches start at **`0101`**, leaving `0043`–`0099` free for anything the DE10 series adds later
without renumbering.

**Where each symlink points.** Most shared patches are byte-identical between
`linux-patches/` (the shipped 6.18 series) and `linux-patches-beta/` (the 7.x series), so they
link to the canonical file in `linux-patches/`. **Eleven** — `0001`, `0013`, `0014`, `0015`, `0017`,
`0030`, `0031`, `0033`, `0036`, `0037`, `0061` — have a **7.x-re-anchored** copy in
`linux-patches-beta/`, and those link to the beta copy, because this board is on 7.x (six until
2026-12-21; the five added then are the former DE25-local 7.4 copies). (`0013` joined on 2026-10-19: 7.3 moved its Makefile context.) (`0031` rejoined that list on 2026-09-06 for a real 7.x API delta, not a
re-anchor — see its row below; this intro said "three" until the Wave-4 audit of 2026-09-11
caught the omission. `0001` joined on 2026-11-24, when the DE25 started carrying the framebuffer driver: its beta copy is the one that builds on 7.x.)

That choice is not cosmetic — the shipped 6.18-anchored copies **hard-fail** on 7.2.x at
Buildroot's `patch -F0`: `0015` 3/5 hunks FAILED, `0030` 1/1 FAILED, `0037` 4/6 FAILED. If you
ever "simplify" these three to point at `linux-patches/`, the build breaks immediately. `0031` is
worse than a build break and is why it is on this list at all: its shared 6.18 form **applies and
compiles** on 7.x and then Oopses on the first `ln -s` (row 25 below).

---

## Audit mapping — all 40 rows of `docs/de25-patch-portability.md` §2, plus two later additions

Source of the verdicts: [`docs/de25-patch-portability.md`](../../../../docs/de25-patch-portability.md)
(D0.3, desk audit 2026-08-21). "Series" is that document's second verdict.

| Audit # | Patch | Audit verdict / series | Here? | Reason |
|---|---|---|---|---|
| 1 | `0001-fbdev-add-MiSTer_fb-driver` | board-specific / de10-only | **included 2026-11-24 (beta copy) + `0103`** | The driver is board-neutral; what was DE10-only is the DT node, which lives in the DE25 DTS (`mister-fb@a0000000`). The two arm64 blockers the audit found (§4.1: arm-only `NO_IRQ`, and `MEMREMAP_WT` being Device memory on arm64) are fixed by the DE25-local `0103`, so `0001`'s text keeps its parity with stock. Links to the 7.x beta copy (`core/fbcon.h`). |
| 2 | `0002-sound-add-MiSTer-audio-spi-and-snd-dummy-MiSTer-model` | portable-**with-rework** / shared (gated) | **excluded** | The only non-`portable-as-is` row in the shared set. It does **not compile on aarch64** (`&MrBufferInfo.addr`, an `unsigned int *`, passed where `dma_alloc_coherent()` wants `dma_addr_t *`), and the audit shows the C fix alone is wrong — the field is a 32-bit FPGA **wire** descriptor and Agilex 5 DRAM starts at `0x80000000` (§4.4). Audit §7 Q8 makes "widen the descriptor or constrain the ring below 4 GiB" an **open owner decision**, and ADR 0027 scopes the first DE25 image to a bare developer OS with no MiSTer binaries, so nothing here consumes `/dev/MrAudio`. **Re-add once Q8 is decided and the type/descriptor fix exists** — at that point it is a shared patch behind a defconfig gate, per audit §3.2(a) Option 1. |
| 3 | `0003-cpufreq-cyclone5-de10nano-overclock` | board-specific / de10-only | **excluded** | Cyclone V gen5 clock-manager MMIO at fixed offsets; Agilex 5 has a different clkmgr. |
| 4 | `0004-dts-de10nano-MiSTer` | board-specific / de10-only | **excluded** | The DE10 board DTS. The DE25 gets its own arm64 DTS (separate work item). |
| 5 | `0010-hid-guncon2` | portable-as-is / shared | **included** | Raw `usb_driver` on generic USB/input APIs. |
| 6 | `0011-hid-guncon3` | portable-as-is / shared | **included** | Standalone USB interrupt-URB HID driver; USB-generic. |
| 7 | `0012-hid-fanatec` | portable-as-is / shared | **included** | USB HID force-feedback; no MMIO/DMA/endianness/pointer-size exposure. |
| 8 | `0013-hid-flydigi-vader` | portable-as-is / shared | **included** | Bluetooth HID remap driver; `BTN_GRIP*` are arch-independent UAPI. Links to the 7.x-re-anchored beta copy since 7.3 (Makefile context only). |
| 9 | `0014-hid-gamecube-adapter` | portable-as-is / shared | **included** | Generic USB-HID driver over `u8` buffers. |
| 10 | `0015-hid-nintendo-nso-famicom` | portable-as-is / shared | **included (beta copy)** | Two enums, two helpers, two dispatch arms, one button table. The beta copy is re-anchored for 7.x; functional hunks are byte-identical. |
| 11 | `0016-hid-microsoft-elite2-paddles` | portable-as-is / shared | **included** | HID usage mapping of an 8-bit paddle bitmask. |
| 12 | `0017-xpad-mister-deltas` | portable-as-is / shared | **included** | Endianness already handled via `le16_to_cpup()`. |
| 13 | `0018-hid-controllable-quirk` | portable-as-is / shared | **included** | Two device-ID table rows. |
| 14 | `0019-hidpp-k400-fn-inversion` | portable-as-is / shared | **included** | HID++ feature logic; single-byte payloads. |
| 15 | `0020-mmc-no-led-on-send-status` | portable-as-is / shared | **included** | One conditional in core `mmc_start_request()`; host-driver-agnostic. |
| 16 | `0022-hid-playstation-ds4-mac-fix` | portable-as-is / shared | **included** | Probe error-handling policy only. |
| 17 | `0023-hid-wiimote-fixes` | portable-as-is / shared | **included** | Bluetooth HID input mapping only. |
| 18 | `0024-hid-input-keyrah-europe1` | portable-as-is / shared | **included** | One byte in the `hid_keyboard[256]` scancode table. |
| 19 | `0025-usbhid-jspoll-gamepad` | portable-as-is / shared | **included** | One `case` in `usbhid_start()`'s polling switch. |
| 20 | `0026-input-mousedev-eviocgrab` | portable-as-is / shared | **included** | `EVIOCGRAB`'s argument is a bool, not a pointer — no `compat_ptr()` 32-vs-64 hazard. |
| 21 | `0027-mt76x2u-release-xbox-adapter-ids` | portable-as-is / shared | **included** | Deletes two `USB_DEVICE()` rows; a USB ID table has no architecture. |
| 22 | `0028-dwc2-fix-unaligned-in-split` | portable-as-is / shared | **included** | Real generic dwc2 bug; Agilex 5 also declares `snps,dwc2`. |
| 23 | `0029-leds-gpio-brightness-hw-changed` | portable-as-is / shared | **included** | Generic `leds-gpio`/LED-class change; inert until a DTS wires an activity LED. |
| 24 | `0030-i2c-designware-quiet-timeout` | portable-as-is / shared | **included (beta copy)** | Generic Synopsys DW I2C, which Agilex 5's HPS I2C also uses. Beta copy is re-anchored on 7.x's renamed `i2c_dw_init()`; the changed line is byte-identical. |
| 25 | `0031-exfat-samsung-symlinks` | portable-as-is / shared | **included (beta copy)** | Filesystem-format code; `inode_nohighmem()` is a no-op without HIGHMEM (normal on arm64). **Links to the 7.x re-anchored beta copy since 2026-09-06**, the day `scripts/test-initramfs.sh --board de25nano` (the first thing ever to run this patch on a 7.x kernel) found the shared 6.18 form Oopses on symlink CREATION: `page_symlink()` calls `a_ops->write_begin`, and 7.x exFAT is iomap-based with neither `write_begin` nor `write_end`. It applied at `-F0` and compiled, which is why the triage above missed it. The beta copy replaces `page_symlink()` with a buffer-head target writer (see its bracketed note); the aarch64 `symlink` case passes on it — hot+cold, `DT_LNK`, the cluster-leak tripwire, fsck-clean (ADR 0002 §8b). |
| 26 | `0032-hid-nintendo-joycon-combo-led` | portable-as-is / shared | **included** | Virtual `led_classdev` as a userspace mailbox. |
| 27 | `0033-hid-playstation-dualsense-player-id-led` | portable-as-is / shared | **included** | LED-class/HID only. |
| 28 | `0034-hid-nintendo-nes-famicom-stock-ab-mapping` | portable-as-is / shared | **included** | Userspace ABI (stock A/B order), not cosmetic — audit §5.2. |
| 29 | `0035-hid-nintendo-home-led-nonfatal` | portable-as-is / shared | **included** | Only *partially* fixed upstream; the registration path is still fatal. Carry. |
| 30 | `0036-btusb-csr-clone-lmp-subver-2512` | portable-as-is / shared | **included** | One `else if` on `le16_to_cpu(rp->lmp_subver)`. |
| 31 | `0037-hid-playstation-dualsense-mute-btn-z` | portable-as-is / shared | **included (beta copy)** | **Functional, not cosmetic**: `BTN_Z` (0x135, between `BTN_WEST` and `BTN_TL`) shifts every higher `EV_KEY` ordinal, so the shipped `gamecontrollerdb` `platform:MiSTer` rows depend on it — and on DualShock 4 *not* having it. Beta copy's added/removed lines are byte-identical to the 6.18 one; only context differs (7.x's DualSense Edge paddle blocks). **Realigned 2026-09-21** to the shape upstream merged in `0b2ffdd1d` (PR #107): the capability is now declared by a `bool has_mute_button` parameter inside `ps_gamepad_create()`, i.e. *before* `input_register_device()`, which the previous form missed — `joydev_connect()` snapshots `dev->keybit` at handler attach, so `/dev/input/jsN` on a DualSense was 13 buttons instead of stock's 14. No `bN` index moves on any pad. |
| 32 | `0038-hid-nintendo-nso-genesis-bt-pid` | portable-as-is / shared | **included** | `hdev->product` rewrite before `devm_input_allocate_device()`. |
| 33 | `0039-hid-nintendo-nso-n64-genesis-stock-button-mapping` | portable-as-is / shared | **included** | Static mapping-table reassignment (userspace ABI). |
| 34 | `0040-hid-nintendo-imu-name-suffix` | portable-as-is / shared | **retired 2026-09-12** | Was: one format-string token Main_MiSTer filters on. Upstream closed our kernel PR (Linux-Kernel_MiSTer #96) in favour of the userspace fix, Main_MiSTer #1307 (Release 20260912 onward), so the patch was deleted from the shared series and this link with it. |
| 35 | `0041-hid-nintendo-stock-led-classdev-names` | portable-as-is / shared | **retired 2026-09-12** | Was: `devm_kasprintf()` format restoring stock LED names. Same outcome as `0040`: Linux-Kernel_MiSTer #97 closed, Main_MiSTer #1308 falls back to the mainline `:green:player-N`/`:blue:player-5` names. |
| 36 | `0042-hid-playstation-stock-lightbar-led-names` | portable-as-is / shared | **included** | LED-class/HID only. |
| 37 | `0043-dts-uio-doorbells` *(retired 2026-11-13: folded into the shared DE10 `0072`)* | board-specific / de10-only *(beta)* | **excluded** | Eight `generic-uio` nodes on Cyclone V GIC SPI 48–55; DP-9 adopts Agilex-native idioms instead. `CONFIG_CMDLINE_EXTEND` does not exist on arm64. |
| 38 | `0044-dts-uio-fpga-regions` *(retired 2026-11-13: folded into the shared DE10 `0072`)* | board-specific / de10-only *(beta)* | **excluded** | Cyclone V lwhps2fpga/f2sdram apertures; depends on the `mem=511M` bootarg. |
| 39 | `0045-uio-writecombine` *(shared DE10 6.18 + RT since 2026-11-13)* | **portable-as-is** / de10-only | **included 2026-11-17** | Generic and arch-independent. Symlinked in when the DE25 DTS gained the MiSTer `/mister` group (`docs/dts-mister-fpga-interface.md` §7): `ddr-aperture` needs the write-combined map, and a plain UIO map on arm64 is Device memory. Applies at `-F0` on 7.4-rc3 (offsets only). |
| 40 | `0046-dts-ramoops` | board-specific / de10-only *(beta)* | **excluded** | Every number derives from `mem=511M`, MiSTer's `0x1FFFF000` mailbox and ARM32's HIGHMEM model. The *capability* is worth more on DE25, but the arithmetic must be re-derived (DRAM at `0x80000000`, `svcbuffer@0` already reserved, no HIGHMEM on arm64). |
| — | `0047-btusb-mercusys-ma530-2c4e-0115` | *post-audit (added 2026-09-02)* | **excluded**, then **retired 2026-09-21** (deleted from the DE10 series once `linux-6.18.53` took the same commit as stable backport `0f7f58ea6299`) | Not in the audit; it is a **backport of a mainline commit that is already in v7.2**. Its own header says "DELETE THIS PATCH the moment the kernel pin leaves 6.18.y for 7.2 or newer — at that point the ID is in-tree and re-adding it would collide." This board is on 7.2.3 (7.2.2 when this row was written), so the ID is already present. (It is likewise absent from `linux-patches-beta/series`.) |
| — | `0021` | — | n/a | No such patch; the DE10 series has never had one. |
| — | `0048-hid-google-stadiaff-classic2usb-retrozord` | *post-audit (added 2026-09-11)* | **included** | Not in the audit; two `hid_device_id` rows (Classic2USB `16d0:1460`, RetroZord `1209:595a`) in `drivers/hid/hid-google-stadiaff.c`, matched with `HID_GROUP_GENERIC` — a USB ID table has no architecture. Main_MiSTer-coupled (`input.cpp:52-53`, `:4176-4177`, `:5102`, `:5349`, `:5496`), so it must not drop silently. Applies clean at `-F0` on 7.2.3 (offset 0). |
| — | `0049-hid-nintendo-8bitdo-adapter-skip-baudrate` | *post-audit (added 2026-09-11)* | **included** | Not in the audit; carried from open PR #92 ahead of merge (owner decision D3) — reorders `joycon_init()`'s USB handshake/baudrate block after `joycon_read_info()` and skips it for 8BitDo-adapter MACs (`E4:17:D8` OUI). USB-generic HID probe-path logic, no architecture exposure. Applies clean at `-F0` on 7.2.3 (offsets only, zero fuzz) after this board's own `0015`/`0032`/`0034`/`0035`/`0038`/`0039` hid-nintendo stack (`0040`/`0041` were in that stack until their 2026-09-12 retirement; the remaining seven re-verified at `-F0` on v7.2.5, zero fuzz). |
| — | `0050-exfat-dir-readahead-plug` | *post-audit (added 2026-09-11)* | **excluded** — 7.2.3 already carries mainline's plugged read-ahead (`fs/exfat/fatent.c` `exfat_blk_readahead`); the 6.18 hunk fails at `-F0` there | A 4-line `blk_start_plug`/`blk_finish_plug` wrap of `exfat_dir_readahead()`'s `sb_breadahead()` loop — but that function does not exist on 7.x at all. `git show v7.2.3:fs/exfat/dir.c` has no `exfat_dir_readahead` and no `blk_start_plug`; the equivalent batching already lives in `exfat_get_dentry()` + `exfat_blk_readahead()` (`fs/exfat/fatent.c:159-183`). Measured: `patch -p1 -F0 --dry-run` against pristine v7.2.3 `fs/exfat/dir.c` reports "Hunk #1 FAILED at 6. Hunk #2 FAILED at 682. 2 out of 2 hunks FAILED". 6.18-series-only per this board's own `linux-patches-beta/series` exclusion (same reasoning, mirror image of `0047`); retires from `linux-patches/` outright when the 6.18.y pin leaves 6.18.y. |
| — | `0051-perf-revert-no-slang-al-addr-stub-mismatch` | *post-audit (added 2026-09-14)* | **excluded** — 7.2.x was never broken; applying the revert there would break it. **Retired 2026-09-26** from the DE10 series too (6.18.54 reverted the same commit) | Reverts stable commit `e97bd4417010` ("perf annotate: Fix build with NO_SLANG=1"), which 6.18.52 cherry-picked without the commit it repairs, `ad83f3b7155db28e` ("perf c2c annotate: Start from the contention line"; the `cd3466cd2639783d` in its `Fixes:` line is a different commit that never touches `hist.h`), leaving `tools/perf/util/hist.h`'s two no-slang inline stubs with a `u64 al_addr` parameter no caller, definition or other declaration in the 6.18.52 tree has. 7.2.x took the prerequisite, so both sides of its `#ifdef HAVE_SLANG_SUPPORT` agree at the `al_addr` arity (v7.2.6 `hist.h:722`/`:725` and `:754`/`:762`) and the revert would strip a parameter its callers pass. Measured: `patch -p1 -F0 --dry-run` against pristine v7.2.6 `tools/perf/util/hist.h` reports "Hunk #1 FAILED at 700. Hunk #2 succeeded at 741 (offset 2 lines). 1 out of 2 hunks FAILED", exit 1 — `patch` stops the build at patch time, which is the desired fail-closed shape. Moot for this board twice over: `configs/mister_de25nano_defconfig` does not select `BR2_PACKAGE_MISTER_USERSPACE`, so nothing here builds `perf` at all. Retires when 6.18.y repairs itself or the DE10 pin leaves 6.18.y. |
| — | `0052-mmc-dw-mmc-socfpga-max-data-timeout` | *post-audit (added 2026-09-21)* | **excluded** — wrong SD controller for this board | Installs a `set_data_timeout` hook on `socfpga_drv_data`, which is reached only through `{ .compatible = "altr,socfpga-dw-mshc", .data = &socfpga_drv_data, }` (`drivers/mmc/host/dw_mmc-pltfm.c:105` on 6.18.52, `:95` on 7.2.6). The Agilex 5 SD controller is a **Cadence SDHCI** part, not a DesignWare one — see `0101` in the table below and `docs/de25-dts-rationale.md` §2.4 — so that compatible never matches here. Moot twice over: `board/mister/de25nano/linux.config` has **no `CONFIG_MMC_DW` at all** (its MMC block is `CONFIG_MMC_SDHCI`/`_PLTFM`/`_CADENCE=y`, lines 178-180), so `dw_mmc-pltfm.c` is not compiled for this board. It is in `linux-patches-beta/series` because the DE10 runs the same Cyclone V controller on 7.x. |
| — | `0053-exfat-dir-count-readahead-one-page` | *post-audit (added 2026-09-21)* | **excluded** — 7.x has no `exfat_dir_readahead()` to bound, same as `0050` | Gives the internal exFAT dentry reader a `max_ra_bytes` argument and uses `PAGE_SIZE` in `exfat_count_dir_entries()` (fork commit `ae4cafc03`, PR #106). 7.2.6 replaced that whole path with `exfat_blk_readahead()` in `fs/exfat/fatent.c:159-185`, called inline from `exfat_get_dentry()` (`dir.c:645-658`). Measured: `patch -p1 -F0 --dry-run` against pristine v7.2.6 reports "Hunk #1 FAILED at 656. Hunk #2 FAILED at 690. Hunk #3 FAILED at 707. Hunk #4 succeeded at 664 (offset -52 lines). Hunk #5 succeeded at 1196 (offset -67 lines). 3 out of 5 hunks FAILED", exit 1. **This one partially applies** — unlike `0047`/`0050`/`0051` a forced apply would leave `exfat_get_dentry()` recursing into itself and calling a nonexistent `exfat_get_dentry_ra()`; `-F0` stops the build first. Note that 7.x is **not already fixed** here, merely differently shaped: 7.2.6 still reads ahead `min(sect_per_clus, EXFAT_BLK_RA_SIZE(sb))` on the same count path, so the amplification exists on this board too. A 7.x fix would be original code with no fork commit behind it; recorded as open in `docs/kernel-recon/fork-sync-2026-09-21.md` §5 rather than invented. Retires with `0050`. |
| — | `0054-dwc2-ddma-keep-frame-list-while-periodic-qhs-remain` | *post-audit (added 2026-09-26, #205)* | **excluded** — descriptor DMA is off on this board: dwc2 only enables it through `0059`, which is held for hardware qualification, so this code never runs | Descriptor-DMA frame-list fix. Symlink it together with `0059` if `fs_ddma` is qualified on this board. |
| — | `0055-dwc2-ddma-frame-list-unmap-direction` | *post-audit (added 2026-09-26, #205)* | **excluded** — descriptor DMA is off on this board: dwc2 only enables it through `0059`, which is held for hardware qualification, so this code never runs | Same as `0054`. |
| — | `0056-dwc2-read-hfnum-for-current-frame` | *post-audit (added 2026-09-26, #205)* | **included** | `dwc2_schedule_periodic()` compares against a cached frame number that can be stale in process context; reachable in buffer DMA, which is this board's mode. Generic dwc2 logic. |
| — | `0057-dwc2-ddma-no-sof-unmask-for-periodic-qhs` | *post-audit (added 2026-09-26, #205)* | **excluded** — descriptor DMA is off on this board: dwc2 only enables it through `0059`, which is held for hardware qualification, so this code never runs | Same as `0054`. |
| — | `0058-dwc2-host-single-irq-action` | *post-audit (added 2026-09-26, #205)* | **excluded** — held for hardware qualification | Changes how the IRQ is requested (one action instead of two). The win is on PREEMPT_RT (one IRQ-thread wake per interrupt); this board's kernel is `PREEMPT_LAZY`. Revisit with the DE25 RT kernel and on hardware. |
| — | `0059-dwc2-fs-ddma-param` | *post-audit (added 2026-09-26, #205)* | **excluded** — held for hardware qualification | The `fs_ddma` opt-in. Needs this board's dwc2 core revision and USB topology (is there an on-board hub?) before it means anything. Bring `0054`/`0055`/`0057`/`0063`–`0066` with it. |
| — | `0060-dwc2-host-keep-periodic-qh-cadence` | *post-audit (added 2026-09-26, #205)* | **included** | A 1 kHz full-speed interrupt endpoint was polled every 2 ms in buffer DMA; generic scheduler fix. |
| — | `0061-dwc2-host-debugfs-hcd-stats` | *post-audit (added 2026-09-26, #205)* | **included** | Debugfs counters only, no behaviour change. Included so hardware qualification can measure this board's SOF and split load with the same counters as the DE10. |
| — | `0062-dwc2-host-sof-holdoff-in-hardirq` | *post-audit (added 2026-09-26, #205)* | **excluded** — held for hardware qualification | Needs `0058`, and like it mainly helps PREEMPT_RT. |
| — | `0063-dwc2-ddma-desc-list-bidirectional` | *post-audit (added 2026-09-26, #205)* | **excluded** — descriptor DMA is off on this board: dwc2 only enables it through `0059`, which is held for hardware qualification, so this code never runs | Same as `0054`. |
| — | `0064-dwc2-ddma-giveback-on-dequeue-halt` | *post-audit (added 2026-09-26, #205)* | **excluded** — descriptor DMA is off on this board: dwc2 only enables it through `0059`, which is held for hardware qualification, so this code never runs | Same as `0054`. |
| — | `0065-dwc2-ddma-halt-before-freeing-desc-list` | *post-audit (added 2026-09-26, #205)* | **excluded** — descriptor DMA is off on this board: dwc2 only enables it through `0059`, which is held for hardware qualification, so this code never runs | Same as `0054`. |
| — | `0066-dwc2-ddma-keep-xfercompl-unmasked` | *post-audit (added 2026-09-26, #205)* | **excluded** — descriptor DMA is off on this board: dwc2 only enables it through `0059`, which is held for hardware qualification, so this code never runs | Same as `0054`. |
| — | `0067-wifi-rtw88-8821c-support-rfe-type-7` | *post-audit (added 2026-09-30)* | **included** | Adds the missing RFE type 7 definition to rtw88's RTL8821C driver; USB-generic, no architecture exposure. |
| — | `0068-dwc2-host-ack-all-hcint-bits` | *post-audit (added 2026-10-19, fork 3726e2eba)* | **included** | Writes the raw HCINT value back in `dwc2_hc_n_intr()`, as before v6.7; fixes lost low-speed HID packets behind a hub under bulk load on the DE10. Buffer-DMA path, which is this board's mode; generic dwc2 logic. |
| — | `0069-dwc2-host-drop-partial-int-in-on-cs-timeout` | *post-audit (added 2026-11-10, fork 9fcb1cb21)* | **included** | When a complete split runs past its microframes, drops the partial interrupt IN data instead of joining it to the next packet (phantom pad input under bulk load on the DE10). Buffer-DMA path, which is this board's mode; generic dwc2 logic. |
| — | `0070-fbdev-MiSTer_fb-mmap-whole-region-and-flush-ioctl` | *post-audit (added 2026-11-24)* | **included** | Rides with `0001`, as on the DE10: `smem_len` covers the DT region, `FBIO_MISTER_FLUSH` (`wmb()`, `dsb st` on arm64), a `mode` write clears only the header page and the visible frame, and the vsync wait drops the fb lock. Applies at `-F0` on 7.4-rc4 after `0001`. `0071`/`0072` are DE10 DTS hunks (the 24 MiB DE10 node and the DE10 `/mister` group) and are not carried; the DE25 DTS has its own node. |
| — | `0073-hid-quirks-usb-supersnac-multi-input` | *post-audit (added 2026-12-16, fork 7b4cc76d6)* | **included** | `HID_QUIRK_MULTI_INPUT` for the USB SuperSNAC controller adapters (303a:83f7, fork #125). Generic HID quirk table entry; applies at `-F0` on 7.4-rc7. |

### DE25-local patches (not in the audit — new work)

| # | Patch | Why |
|---|---|---|
| ~~101~~ | `0101-mmc-sdhci-cadence-agilex5-40-bit-dma-mask` — **DROPPED 2026-11-17 at the 7.4 move**: v7.4's `altr,agilex5-sd6hc` carries the same 40-bit mask, and the DTS now uses it. Original rationale: | **Optional: not needed to boot.** Gives `intel,agilex5-sd4hc` its own `of_device_id` entry whose driver data installs a 40-bit DMA mask via the existing `sdhci_ops->set_dma_mask` hook. With the SMMU disabled, as the board DTS ships, the mask changes nothing (all DRAM is below 4 GiB); it matters only on an SMMU-on leg (`docs/de25-implementation-path.md` §8 Q2). Kept for that leg and for its binding hunk, which completes `Documentation/devicetree/bindings/mmc/cdns,sdhci.yaml` for this integration — the new compatible string, `clocks` widened to 2 with `clock-names` (`biu`, `ciu`), and `iommus`/`dma-coherent` declared — and is what keeps the DE25 `mmc0` node dtbs_check-clean (`docs/de25-dts-rationale.md` §2.4). **Not an upstream candidate:** Linux v7.4 adds `altr,agilex5-sd6hc` with the same 40-bit mask, and that entry replaces this patch when the pin moves ([`docs/de25-vendor-kernel-delta.md`](../../../../docs/de25-vendor-kernel-delta.md) §6). |
| 103 | `0103-fbdev-MiSTer_fb-arm64-portability` (2026-11-24) | Makes `0001` + `0070` build and map correctly on arm64: `!irq` for no IRQ (`NO_IRQ` is arm32-only), `free_irq()` with the `dev_id` `request_irq()` got, `MEMREMAP_WC` instead of `_WT` (arm64's WT is Device memory, where `memset()`'s `DC ZVA` faults), and `%lx` for the 64-bit `smem_start`. Numbered past the dropped `0101`/`0102` so no number means two things. Without it 7.4-rc4 stops at `'NO_IRQ' undeclared`. |
| 104 | `0104-hwmon-socfpga-agilex5-table-under-agilex-svc` (2026-12-04) | `socfpga-hwmon` keys its channel table on the svc compatible; our DTS binds the svc node as `intel,agilex-svc` (SMMU off), which would pick the Agilex 7 table and its absent page-2 corner sensor. Also returns the Agilex 5 table for that compatible on an `intel,socfpga-agilex5` machine. Carry while the svc override stands; drop if the node returns to `intel,agilex5-svc` ([`docs/de25-kernel-config.md`](../../../../docs/de25-kernel-config.md) §5.1). The driver was off from 2026-12-08 to 2026-12-23. |
| 105 | `0105-hwmon-socfpga-quiet-while-fpga-loads` (2026-12-23) | BL31 answers BUSY to a sensor request while a core loads (TF-A patch 0003). `stratix10-svc` and `socfpga-hwmon` logged five lines for each such read; now the read returns `-EAGAIN` and nothing is logged. Carry with that TF-A patch. |
| 106 | `0106-cpufreq-socfpga-agilex5` (2026-12-24) | Our cpufreq driver: changes the speed of each CPU pair through the clock manager's bypass and divider. It knows two PLL setups and refuses any other. Default governor `performance` (top speed) since 2026-12-28. Why not `cpufreq-dt`, and the register trap in `clk-agilex5.c`: [`docs/de25-cpu-clocks.md`](../../../../docs/de25-cpu-clocks.md). |
| 107 | `0107-fpga-stratix10-soc-clear-stale-status` (2026-12-24) | A failed core load left its error bit in the driver, and the next load gave up on it. Cleared at the start of each load. |

`0102-firmware-stratix10-svc-match-agilex5-svc` was **dropped on 2026-11-17**. The board DTS
now sets `/firmware/svc`'s compatible to `intel,agilex-svc`, which the stock driver matches, so
the match-table line is not needed. Three reasons, all in
[`docs/de25-vendor-kernel-delta.md`](../../../../docs/de25-vendor-kernel-delta.md) §3–§4: its
commit message claimed Agilex 5 speaks the same SMC protocol as Agilex, which BL31's source
contradicts; Linux v7.4 gives `intel,agilex5-svc` SMMU-required semantics, so a bare match entry
runs against upstream; and it would not apply at v7.4 anyway.

### Counts

| | |
|---|---|
| Audit rows | 40 |
| Included from the audit | **32** (`0045` since 2026-11-17, `0001` since 2026-11-24, plus 32 `portable-as-is` + `shared` rows, minus the two retired on 2026-09-12 — `0040`, `0041`) |
| Excluded from the audit | **6** — 5 `de10-only` (`0003` `0004` `0043` `0044` `0046`) + `0002` (`portable-with-rework`, deferred); `0045` moved to included 2026-11-17, `0001` on 2026-11-24 |
| Post-audit patches considered | 6 (`0047` excluded — already upstream at 7.2, and retired 2026-09-21 when 6.18.53 took it too; `0048`, `0049` included — 2026-09-11; `0050` excluded — 7.2.3 already carries mainline's own plugged read-ahead, 2026-09-11; `0051` excluded — a revert of a 6.18.y-only backport defect 7.x never had, 2026-09-14; `0052` excluded — DesignWare MMC hook, this board is Cadence SDHCI, 2026-09-21; `0053` excluded — 7.x has no `exfat_dir_readahead()` to bound, 2026-09-21) |
| dwc2 series `0054`–`0066` (#205) | 13 considered, **3** included (`0056`, `0060`, `0061`); 10 held: the descriptor-DMA set and `0058`/`0059`/`0062` wait for hardware qualification (`docs/dwc2-usb-irq.md`) |
| rtw88 `0067` (2026-09-30) | 1 considered, **1** included |
| dwc2 `0068` (2026-10-19, fork #114) | 1 considered, **1** included |
| dwc2 `0069` (2026-11-10, fork #115) | 1 considered, **1** included |
| `0070` (2026-11-24) | 1 considered, **1** included, with `0001` |
| hid `0073` (2026-12-16, fork #125) | 1 considered, **1** included |
| DE25-local patches | **5**, `0103` to `0107` (`0101` and `0102` both dropped 2026-11-17) |
| **Total applied here** | **47** (`0103` to `0107` are DE25-local; the seven 7.4 copies are shared with the RT series since 2026-12-21) |

## Note for the DE25 DTS

`0101` adds `intel,agilex5-sd4hc` to the **vendor `enum` inside the `items:` list** in
`cdns,sdhci.yaml`, which is the two-element form:

```dts
compatible = "intel,agilex5-sd4hc", "cdns,sd4hc";
```

**The order is load-bearing for `dtbs_check`** — the vendor string first, `cdns,sd4hc` second, and
both present. A single-string `compatible = "intel,agilex5-sd4hc"` would bind the driver but fail
the schema; `compatible = "cdns,sd4hc"` alone stays schema-clean but binds the generic entry and
therefore **does not get the 40-bit mask**.

The same binding hunk also declares the four properties the Agilex 5 `mmc0` node needs and the
schema previously lacked, so the node may carry all of them and stay clean:

- `clocks` — now `minItems: 1, maxItems: 2`, and `clock-names` accepts `biu`, `ciu` in that order;
- `iommus` — `maxItems: 1` (same form as `usb/dwc2.yaml` for another Agilex 5 peripheral);
- `dma-coherent` — `true` (as nine other `mmc/*.yaml` bindings already declare).

Nothing here is made mandatory, so the in-tree `cdns,sd4hc` boards are unaffected — verified:
`uniphier-ld20-ref.dtb` and `elba-asic.dtb` both build `CHECK_DTBS=y`-clean with the patch applied.

With `0102` gone, the DTS **does** override `/firmware/svc`'s compatible to
`"intel,agilex-svc"`. That string is in the stock match table and in the binding's enum; the
binding requires `iommus` only for `intel,agilex5-svc`, and the inherited `iommus` stays valid.

## Verification

Both DE25-local patches were generated with `git format-patch` against a pristine
`linux-7.2.2` tree and re-checked with `git apply --check`. The whole directory applies with
Buildroot's own applier at its `patch -F0` (zero-fuzz) setting:

```
work/buildroot/support/scripts/apply-patches.sh <fresh linux-7.2.x> \
    board/mister/de25nano/linux-patches
```

34/34 applied, zero hunks taking fuzz, zero rejects, exit 0. `scripts/lint-kernel-patches.sh`
accepts this directory as an argument and passes.

RE-VERIFIED AT 7.2.3 (2026-09-02), when Renovate's rt bump moved the shared `linux.hash` and the
DE25 pin followed (`docs/buildroot-config.md` §6.4). `make de25` after a `linux-dirclean` on a
freshly downloaded, hash-verified `linux-7.2.3.tar.xz`: **34/34 applied, 0 hunks with fuzz, 0
rejects**, 79 hunks relocated by line OFFSET only — which `patch -F0` permits (`-F` caps *fuzz*,
i.e. context mismatch, not displacement). Note what this does and does not prove: the series still
applies and the kernel still builds; nothing here has been run on hardware at 7.2.3.

`dtbs_check` on `socfpga_agilex5_de25nano.dtb` at 7.2.2 + `0101` + `0102` (the measurement was
taken at 7.2.2 and has not been re-run at 7.2.3) leaves **5** warnings,
all of them the expected `fpga-mgr` two-string ones from `docs/de25-dts-rationale.md` §2.2 rows
1–5; both `mmc@10808000` warnings are gone. `make dt_binding_check
DT_SCHEMA_FILES=Documentation/devicetree/bindings/mmc/cdns,sdhci.yaml` is clean
(CHKDT / LINT / STYLE / example DTC all pass).

RE-VERIFIED AT 7.2.3 (2026-09-11), fork-sync increment 2026-09 Wave 3, after adding `0048` and
`0049` (both post-audit, symlinks into `../../de10nano/linux-patches/`) and considering and
excluding `0050` (see its row above). `patch -p1 -F0` replay of the full 36-entry directory
against a pristine `linux-7.2.3` extract: **36/36 applied, 0 hunks with fuzz, 0 rejects** — `0048`
at offset 0, `0049` at offsets only (20/21/21 lines across its three hunks, matching the offsets
measured for the beta series' own hid-nintendo stack) — plus a separate dry-run confirming `0050`
FAILS both hunks against the same pristine tree, exactly as its excluded row states.
`scripts/lint-kernel-patches.sh` accepts the directory and passes with `0048`/`0049` included.

RE-VERIFIED AT 7.2.7 (2026-09-26), after adding the dwc2 patches `0056`, `0060` and `0061`
(symlinks into `../../de10nano/linux-patches/`). `apply-patches.sh` on a pristine `linux-7.2.7`
extract: **37/37 applied, 0 hunks with fuzz, 0 rejects**. `drivers/usb/dwc2/` builds with W=1 for
arm64 against this board's `linux.config` plus `common/linux-mister.fragment`; the only warning is
the pre-existing `remotewakeup` kerneldoc one in `core_intr.c`. `scripts/lint-kernel-patches.sh`
passes. Not run on hardware.

RE-VERIFIED AT 7.3 (2026-10-19), on the move from the 7.2.y line to 7.3. `apply-patches.sh` and a
strict per-patch `patch -F0 -N` pass on a pristine `linux-7.3` extract: **38/38 applied, 0 hunks
with fuzz, 0 rejects** (the DE10 RT series likewise 55/55). One patch needed attention: `0013`'s
`drivers/hid/Makefile` hunk missed because 7.3 added `hid-msi.o` inside its trailing context; it
now links to a re-anchored copy in `linux-patches-beta/` whose added lines are byte-identical to
the 6.18 original. `-N` found no patch already present in 7.3. `make de25` builds a bootable card
image (98 modules, `modules.dep` populated); all 481 symbols asked for by `linux.config` plus
`common/linux-mister.fragment` survive `olddefconfig`; `test-initramfs.sh --board de25nano` passes
8/8. Not run on hardware.

RE-VERIFIED AT 7.3.4 (2026-11-17), after dropping `0102`. `apply-patches.sh` on a pristine
`linux-7.3.4` extract: **39/39 applied, 0 hunks with fuzz, 0 rejects**;
`scripts/lint-kernel-patches.sh` passes. `0101`'s diff is unchanged (commit message only).
`dtbs_check` on the board DTB at 7.3.4 + this series (dtschema 2026.9) leaves the same **5**
`fpga-mgr` two-string warnings before and after the `intel,agilex-svc` change, and none about
the `svc` node's own properties or `mmc@10808000`. No kernel was built for this change, and nothing was run on hardware.

RE-ANCHORED AT 7.4-rc3 (2026-11-17), when the DE25 pin moved to the 7.4 -rc line. On a pristine
`linux-7.4-rc3`, 29 of the 39 then-current patches applied at zero fuzz. `0101` was dropped
(superseded by v7.4's SD6HC driver). The other nine were context drift, none upstream: `0034`,
`0037`, `0042` and `0069` apply again once their predecessors are rebased; five needed new copies —
`0014`, `0015`, `0033`, `0061` (offsets/fuzz only) and `0036` (`btusb.c` became `btusb_main.c`).
A sixth copy, `0031`, applied but failed to compile: 7.4's `.symlink` op takes a
`const struct mnt_idmap *`. Each copy carries a `Forward-port:` line. `lint-kernel-patches.sh`
passes for all 38; `make de25` builds from scratch with 109 modules and a passing
`check-sdcard-de25.sh`. The rebased HID/btusb/dwc2 copies are compile-verified only. Not run on
hardware.

MOVED TO 7.4-rc4 (2026-11-23). On a pristine `linux-7.4-rc4`, every patch but one applied at zero
fuzz (offsets only). `0017` failed one hunk because rc4 added the 8BitDo M30 row (`2dc8:200a`) next
to the Qanba row the patch inserts, so `0017` became a DE25-local copy with that one context line
updated and a `Forward-port:` line. The DE10 copy is unchanged. None of rc4's new xpad IDs
duplicates a row the patch adds. `lint-kernel-patches.sh` passes, every requested config line
survives `olddefconfig`, and a host-gcc cross build of `Image`, modules (109) and the board DTB
is clean. Not run on hardware.

MOVED TO 7.4-rc5 (2026-11-30). All 42 patches apply to a pristine `linux-7.4-rc5` with
`apply-patches.sh`: zero fuzz, exit 0, no copy changed. rc5 brings three dwc2 fixes (the host
waits for the hub's TT-buffer clear before freeing an endpoint; a gadget endpoint-index bound;
an ISOC-IN periodic-frame workaround for cores from 2.70a). None overlaps a carried patch. Every
requested config line survives `olddefconfig`, and `make de25` builds with 109 in-tree modules
and a passing `check-sdcard-de25.sh`. Not run on hardware.

MOVED TO 7.4-rc6 (2026-12-07). All 42 patches apply to a pristine `linux-7.4-rc6` with
`apply-patches.sh`: zero fuzz, exit 0, no copy changed. rc6 sets `STMMAC_FLAG_SPH_DISABLE` in
`dwmac-socfpga` (split header off on the board's Ethernet) and carries MMC core fixes (erase
timeout overflow, `GFP_NOIO` in the SD switch path, request-flag reset on PDU reuse). None
overlaps a carried patch. All 504 requested config lines survive `olddefconfig`, and `make de25`
builds with 109 in-tree modules and a passing `check-sdcard-de25.sh`. Not run on hardware.

MOVED TO 7.4-rc7 (2026-12-14). All 43 patches apply to a pristine `linux-7.4-rc7` with
`apply-patches.sh`: zero fuzz, exit 0, no copy changed (`0017`'s offsets shift by one line: rc7
adds the 8BitDo `2dc8:201b` row, which the patch does not duplicate). rc7 fixes `dwxgmac2` flexible-PPS
disable and drops `STMMAC_DOWN` (an IRQ storm during the reset subtask) in the board's Ethernet
driver, and makes a `stratix10-svc` async-channel refcount atomic (possible double free). It
reverts `HAVE_SHARED_GPIOS` for all arm64, so `gpio-shared-proxy` is no longer built. None of
this overlaps a carried patch. All 506 requested config lines survive `olddefconfig`, and
`make de25` builds with 108 in-tree modules and a passing `check-sdcard-de25.sh`. Not run on
hardware.

MOVED TO 7.4 (2026-12-21). All 44 patches apply to a pristine `linux-7.4` with `apply-patches.sh`:
zero fuzz, exit 0, no patch text changed. The DE10's RT kernel moved to 7.4 the same day, so the
seven DE25-local 7.4 copies moved to `linux-patches-beta/` (one header line added to each) and are
symlinks here. rc7 to 7.4 touched no Agilex 5/socfpga DTS, stmmac, `sdhci-cadence`, Stratix 10,
FPGA or dwc2 code. The DE25-relevant changes are an rtw89 masked-write fix (the value is now shifted
into the mask) and `merge_config.sh` dropping its unused override/redundancy flags. The hash is now
transcribed from kernel.org's signed `sha256sums.asc`, not TOFU. The resolved config is unchanged
apart from one toolchain probe (`CC_OPT_WNO_UNSEQUENCED_VOLATILE`), all 506 requested lines survive,
and `make de25` builds with 108 in-tree modules plus 12 out-of-tree ones and a passing
`check-sdcard-de25.sh`. Not run on hardware.
