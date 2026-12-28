# Renovate onboarding (`renovate.json`)

TASKS.md P4.6. This document explains what `renovate.json` (and its
companion `.github/workflows/renovate-hash-sync.yml`) manages, what is
deliberately excluded, the automerge policy, and the hash-provenance rules
a human must follow for the pins Renovate cannot safely finish on its own.

## Status: live

Renovate is **installed on this repository** and this config is active.

`renovate.json` validates clean against the official tool — run this before
pushing any change to it:

```sh
npx --package renovate@<pin> -- renovate-config-validator renovate.json
```

**Use the pinned version, not `renovate@latest`.** `<pin>` is the version in
`.github/workflows/renovate-validate.yml`. Both of its steps use that version. The hosted
Mend app runs Renovate behind npm, and the validator's `--strict` mode fails on any pending
migration. On 2026-11-11, 44.232.0 moved `dependencyDashboard` from a boolean to
`{"enabled": true}`. Mend's app, still on an older release, then rejected the
object form and opened issue #295 to say so.

Renovate bumps the pin itself (a custom regex manager), held back 14 days by
`minimumReleaseAge` so Mend has probably caught up. If a bump PR fails with "Config
migration necessary", apply the migration in that PR only once Mend's app accepts the new
form. Otherwise close the PR and wait.

That check is not optional busywork: an **invalid Renovate config makes Renovate
skip the repository silently**. It does not fail loudly on Renovate's side — the
only symptom is that dependency PRs quietly stop appearing, which is exactly the failure
you would not notice for months. `.github/workflows/renovate-validate.yml` runs this same
validator (with `--strict`) in CI on every change to `renovate.json`, plus a
`--platform=local --dry-run=full` extraction smoke test, so the gate is automated too —
run it locally first to avoid a red PR.

What is still unproven is the *behavior* of the custom managers below, as opposed
to their syntax. Renovate reads its config from the **default branch**, so the
managers only start producing PRs once this file is on `master`. TASKS.md P4.6's
"Done when" —

> a real or synthetic Renovate PR for a Buildroot point release opens with
> passing CI; the pin file's regex manager is covered by a Renovate config test

— is **met for several managers.** The `kernel-longterm-6.18` manager produced PRs #41
(6.18.38 → 6.18.39) and #66 (→ 6.18.41, merged as `68a8b93`); the RT/mainline kernel
manager produced #69; and the `git-refs` driver/sdcard-payload managers have opened their
own digest PRs (`renovate/theypsilon-update_all_mister-digest`,
`renovate/mister-devel-scripts_mister-digest`,
`renovate/mister-devel-distribution_mister-digest`,
`renovate/winterheart-broadcom-bt-firmware-digest`). The remaining managers have not yet
produced a real PR; treat those as reviewed-and-schema-valid, not battle-tested, and see
["Unverified / what to check on first run"](#unverified--what-to-check-on-first-run)
for the specific pieces most likely to need a fix on the first live run.

## What is managed

| Pin | File(s) | Mechanism | Hash companion |
|---|---|---|---|
| Buildroot release | `Makefile` (`BUILDROOT_VERSION`) | `customManagers` regex, `github-tags` datasource, `allowedVersions` locked to `2026.11.x` | `BUILDROOT_SHA256` — **auto-refreshed since 2026-08-24** by `renovate-hash-sync.yml` (`hash-sync-buildroot.sh`, case 6) from buildroot.org's GPG-signed `.sign` manifest; **manual** before that date (this row used to say so), and the `make buildroot-showsig` transcription remains the fallback — see below. **Since 2026-09-02 a second companion:** `scripts/check-defconfigs.sh` — the resolved-config hashes `scripts/check-defconfigs.sh` asserts per Buildroot version — is recorded for the new version by case 8 (`hash-sync-golden.sh`) in the same PR; if that case skips, `lint-config` only *warns* on the missing lines and the manual step is `scripts/check-defconfigs.sh --update-golden` + commit |
| Kernel (6.18.y longterm) | `configs/mister_de10nano_defconfig` (`BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE`) — the one committed DE10 defconfig (ADR 0030) | one `customManagers` regex on that file + a `customDatasources` entry over `kernel.org/releases.json`, filtered to `moniker=longterm` and the `6.18.` prefix; `allowedVersions` locked to `6.18.y` as defense in depth. Same `depName` for both files, so Renovate emits **one PR touching both** | `board/mister/de10nano/patches/linux/linux.hash` — auto-refreshed by `renovate-hash-sync.yml` from kernel.org's signed `sha256sums.asc` |
| Kernel (RT/beta, the **7.4 line** since 2026-12-21; 7.3 from 2026-10-19, 7.2 before. The DE25 pin rides along again since 2026-12-28 — `docs/de25-kernel-config.md`) | `configs/mister_de25nano_defconfig` (`BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE`) and `configs/mister_de10nano_defconfig` (`BR2_PACKAGE_LINUX_RT_VERSION` — the `package/linux-rt` pin, a different symbol in the same file; its hash is `package/linux-rt/linux-rt.hash`) | a **separate** `customManagers` regex + its own `kernelStable74` datasource (depName `kernel-rt-7.4`; `kernelStable73`/`kernel-rt-7.3` until the 2026-12-21 line move, `kernelStable72`/`kernel-rt-7.2` until 2026-10-19); `allowedVersions` locked to `/^7\.4(\.\d+)?$/`. Labeled `rt-kernel-pin` + `needs-manual-version-check`. **Rewritten 2026-08-17** when 7.2 released: the datasource was `kernelMainline` (`moniker=mainline`) and the depName `kernel-mainline-rt`. Both were right while 7.2 was in `-rc` and wrong the moment it shipped — mainline moves to 7.3-rc1 about two weeks later, so the old filter would have dragged the variant straight back off the line it had just reached. The filter is now **moniker-agnostic and version-scoped**, because the 7.2 line changes moniker underneath us: today 7.2 is the `mainline` entry and no 7.2.y stable release exists yet, and once 7.2.1 ships it becomes the `stable` entry instead. The matchString accepts two- *and* three-component values for the same reason | `board/mister/de10nano/patches/linux/linux.hash` — **auto-refreshed since 2026-08-17** by `renovate-hash-sync.yml` (`hash-sync-kernel.sh --pin=rt`) from kernel.org's signed `sha256sums.asc`, same as the 6.18 pin. This row says the opposite of what it said before that date, and the reason is that the pin changed sides, not that the rule loosened: an `-rc` is fetched as a cgit `.tar.gz` snapshot upstream signs in no way, so its hash could only be hand-written TOFU; a 7.2.y release is an ordinary `.tar.xz` covered by the signed manifest. The script still **refuses** any `-rc` for either pin, leaving the build to fail closed |
| TF-A release (DE25-Nano; labeled `de25-boot-pin`) | `configs/mister_de25nano_defconfig` (`BR2_TARGET_ARM_TRUSTED_FIRMWARE_CUSTOM_VERSION_VALUE`) | `github-tags` over the `ARM-software/arm-trusted-firmware` mirror, `vMAJOR.MINOR.PATCH` only; held 7 days | `board/mister/de25nano/patches/arm-trusted-firmware/arm-trusted-firmware.hash` — **manual**: signed-tag check, then the patches re-applied. The PR is a reminder |
| U-Boot release, **notice only** | the comment in `configs/mister_de25nano_defconfig` that names Buildroot's U-Boot version; update it with each Buildroot bump | `github-tags` over `u-boot/u-boot`, no `-rc`; `dependencyDashboardApproval`, so it is listed on the dashboard and opens no PR | none: Buildroot ships it |
| Altera's DE25-Nano flash image, **notice only** | `package/de25-qspi-image/de25-qspi-image.mk` | a `customDatasources` entry (`rocketboards`) over the folder list of `releases.rocketboards.org`; `dependencyDashboardApproval` | **manual**. A new image means a new base generation: every DE25 core is rebuilt |
| ZX-Spectrum for the DE25-Nano (third party), **notice only** | `package/de25-cores/de25-cores.mk` | `github-tags` over `MikhailZhukov/ZX-Spectrum_MISTer`, `de25-vX.Y.Z` only; `dependencyDashboardApproval` | **manual**: the zip's name and hash change with each release |
| 5 driver commit-SHA pins | `package/{rtl8852cu-morrownr,aic8800,xone,zaparoo-scanout,midilink}/*.mk` | `customManagers` regex per package, `git-refs` datasource tracking the upstream default branch's HEAD via `currentDigest` | matching `.hash` file — auto-refreshed by `renovate-hash-sync.yml` |
| munt tag pin | `package/munt/munt.mk` | `github-tags` datasource, custom `regex:` versioning for the `munt_MAJOR_MINOR_PATCH` tag scheme | `package/munt/munt.hash` — auto-refreshed |
| bcm20702-firmware **commit** pin | `package/bcm20702-firmware/bcm20702-firmware.mk` | `git-refs` datasource tracking `master` HEAD via `currentDigest`. **Was** a `github-tags`/`loose` tag pin until 2026-07-19 — see "Why this one is a commit pin" below | `package/bcm20702-firmware/bcm20702-firmware.hash` — auto-refreshed |
| libchdr commit-SHA pin (Main_MiSTer shared-lib refactor; labeled `lib-pin`) | `package/libchdr/libchdr.mk` | `customManagers` regex, `git-refs` datasource tracking `rtissera/libchdr`'s `master` HEAD via `currentDigest` (a commit pin, not the stale `v0.3.0` tag — see the .mk's header) | `package/libchdr/libchdr.hash` — auto-refreshed by `renovate-hash-sync.yml`'s generic loop (standard `$(call github,...)` archive tarball) |
| rcheevos tag pin (RetroAchievements client library; labeled `lib-pin`) | `package/rcheevos/rcheevos.mk` | `customManagers` regex, `github-tags` datasource over `RetroAchievements/rcheevos` with `loose` versioning. A **tag**, unlike the libchdr row above — upstream tags every release and its README says to integrate against `master`, which *is* the newest tag. The captured `currentValue` **includes the leading `v`**, same trick and same reason as the dualsensectl row below | `package/rcheevos/rcheevos.hash` — auto-refreshed by `renovate-hash-sync.yml`'s generic loop (standard `$(call github,...)` archive tarball; **verified against the real package on 2026-09-16**, not just assumed to fit — the loop derived the same URL and hash and reported `already-current`). **Read every bump diff for public struct changes**: upstream has changed caller-allocated layouts in *patch* releases, which is survivable only because the SONAME is the full version — see `docs/main-shared-libs.md` |
| 2 ip7z/7zip tag pins (`lzma-sdk` for the Main_MiSTer shared-lib refactor, `7zip` for the `7zz` archiver + the `/media/fat/linux/7za` updater binary — ADR 0023; both labeled `lib-pin`) | `package/lzma-sdk/lzma-sdk.mk`, `package/7zip/7zip.mk` | one `customManagers` regex **per file**, both `github-tags` over `ip7z/7zip` with `loose` versioning. **Same `depName` for both, so Renovate emits one PR touching both** — the two packages compile different halves of the identical release asset and must not drift apart. Only the `*_VERSION` line is managed in each — `*_SOURCE` derives from it via `$(subst)` in the .mk | `package/lzma-sdk/lzma-sdk.hash` and `package/7zip/7zip.hash` — both auto-refreshed by `renovate-hash-sync.yml`'s **bespoke ip7z/7zip step** (`scripts/hash-sync-ip7z-src.sh`, table-driven over both; release-*asset* URL, dots-stripped filename `7z2603-src.tar.xz`; does not fit the generic loop; also refreshes each package's `*_LICENSE_FILES` hashes and diffs any that changed — see case 3 below) |
| dualsensectl tag pin (DualSense operator CLI; labeled `tool-pin`) | `package/dualsensectl/dualsensectl.mk` | `customManagers` regex, `github-tags` datasource over `nowrep/dualsensectl` with plain `loose` versioning — upstream tags ordinary `vMAJOR.MINOR` releases, so no bespoke scheme is needed (unlike munt). The captured `currentValue` **includes the leading `v`** on purpose: `scripts/hash-sync-github-packages.sh` reuses the literal `*_VERSION` string as both the archive ref and the `<pkgdir>-<version>.tar.gz` filename, so splitting the prefix off would desync the two | `package/dualsensectl/dualsensectl.hash` — auto-refreshed by `renovate-hash-sync.yml`'s generic loop (standard `$(call github,...)` archive tarball) |
| itsalive commit-SHA pin (SD-card installer HDMI splash tool, ADR 0020 §9; labeled `tool-pin`) | `package/itsalive/itsalive.mk` | `customManagers` regex, `git-refs` datasource tracking `mcfbytes/ItsAlive_MiSTer`'s `master` HEAD via `currentDigest` (the project cuts no releases) | `package/itsalive/itsalive.hash` — auto-refreshed by `renovate-hash-sync.yml` **case 9** (`scripts/hash-sync-cargo.sh`, 2026-10-04; named `hash-sync-itsalive.sh` until slint joined it on 2026-10-06), which rebuilds the post-`cargo vendor` `itsalive-<sha>-cargoN.tar.gz` with Buildroot's own `cargo-post-process`. Like azcopy it is in the `paths:` filter and **never** in `HASH_SYNC_PACKAGES` (the generic loop would hash the pre-vendoring archive). If case 9 skips, `lint.yml`'s `cargo-vendored package version/hash pin consistency` step keeps the PR red |
| minijail tag pin (process sandbox for `S92transmission` and mistarr; labeled `tool-pin`) | `package/minijail/minijail.mk` | `customManagers` regex, `github-tags` datasource over `google/minijail` with `regex:^linux-v(?<major>\d{4})\.(?<minor>\d{2})\.(?<patch>\d{2})$` versioning, which skips the older `linux-vN` tags. The captured `currentValue` includes the `linux-v` prefix, for the same reason as the dualsensectl row | `package/minijail/minijail.hash` — auto-refreshed by `renovate-hash-sync.yml`'s generic loop (verified with a fixture run on 2026-10-04: `already-current`) |
| azcopy release pin (Azure Storage CLI, off-device backup; labeled `tool-pin`) | `package/azcopy/azcopy.mk` | `customManagers` regex, `github-releases` datasource over `Azure/azure-storage-azcopy` with `semver` versioning and `extractVersionTemplate: ^v(?<version>.*)$`. Upstream tags are `v`-prefixed but `AZCOPY_VERSION` holds the **bare** version — the opposite of the dualsensectl row above, and deliberate: that row's `v`-inside-the-version trick exists only to keep `scripts/hash-sync-github-packages.sh`'s generic loop working, and azcopy is **not in that loop** (next column), so the constraint does not apply and the bare number that `azcopy --version` prints is the more useful thing to have in the variable | `package/azcopy/azcopy.hash` — **auto-refreshed since 2026-08-28, by a case of its own (7), never by the generic loop.** azcopy is a `golang-package`: Buildroot sets `DOWNLOAD_POST_PROCESS = go`, runs `go mod vendor`, and hashes the repacked `-go2` tarball, so the generic loop's `curl \| sha256sum` would write the hash of the *pre-vendoring* archive — a wrong value that looks right. azcopy is therefore permanently absent from `HASH_SYNC_PACKAGES`, but it **is** in the workflow's `paths:` filter (it has to be, or nothing fires on a bump): `scripts/hash-sync-azcopy.sh` **rebuilds** the `-go2` tarball with Buildroot's own `support/download/go-post-process` and Buildroot's own pinned Go, then hashes it — and re-derives the `LICENSE`/`NOTICE.txt` lines too. Before that date this row read "**NOT auto-refreshed, and cannot be**", and older commits still show it; the curl-and-hash *method* was what could not work. If case 7 skips, the stale pin is still caught: the image build cannot help (azcopy is off by default, so `build.yml` never compiles it), but the **`azcopy version/hash pin consistency` step in `lint.yml`** rejects any change where `AZCOPY_VERSION` and the filename on the `sha256` line disagree, and the manual recipe in `azcopy.hash` remains the fallback. See `docs/azcopy.md` §5 and `docs/ci.md#renovate-hash-sync-safety-model` |
| slint release pin (Slint C++ GUI library + host `slint-compiler`; labeled `gui-pin`) | `package/slint/slint.mk` | `customManagers` regex, `github-releases` datasource over `slint-ui/slint` with `semver` versioning and `extractVersionTemplate: ^v(?<version>.*)$`; `SLINT_VERSION` holds the **bare** version, as azcopy's does, because slint is not in the generic loop | `package/slint/slint.hash` — auto-refreshed by **case 9** (`scripts/hash-sync-cargo.sh`), the same rebuild-with-`cargo-post-process` path as itsalive (slint is a `cmake-package` vendored like a `cargo-package`; the `-cargoN` tarball is ~180 MB). Also re-hashes the four licence files. In `paths:`, **never** in `HASH_SYNC_PACKAGES`; `lint.yml`'s `cargo-vendored package version/hash pin consistency` step keeps the PR red if case 9 skips. See `docs/slint.md` |
| corrosion tag pin (host-only CMake glue slint's build needs; labeled `gui-pin`) | `package/corrosion/corrosion.mk` | `customManagers` regex, `github-tags` over `corrosion-rs/corrosion` with `loose` versioning; the captured `currentValue` **includes the leading `v`**, same reason as the dualsensectl row | `package/corrosion/corrosion.hash` — auto-refreshed by the generic loop (verified with a fixture run on 2026-10-06: `already-current`, and the same value Buildroot's own download produced) |
| Noto Sans release pin (`package/font-noto-sans`; labeled `gui-pin`) | `package/font-noto-sans/font-noto-sans.mk` | `customManagers` regex, `github-releases` over `notofonts/latin-greek-cyrillic` with `loose` versioning and `extractVersionTemplate: ^NotoSans-v(?<version>[0-9]+\.[0-9]+)$` (the same `MAJOR.MINOR` shape the matchString, case 10 and lint accept), which also discards the repository's other families (`NotoSerif-v*`, `NotoSansMono-v*`) | `package/font-noto-sans/font-noto-sans.hash` — auto-refreshed by **case 10** (`scripts/hash-sync-noto-fonts.sh`): a release **asset**, so the generic loop cannot build its URL. Re-hashes `OFL.txt` from the same zip |
| Noto Sans JP release pin (`package/font-noto-sans-jp`; labeled `gui-pin`) | `package/font-noto-sans-jp/font-noto-sans-jp.mk` | `customManagers` regex, `github-releases` over `notofonts/noto-cjk` with `loose` versioning and `extractVersionTemplate: ^Sans(?<version>[0-9]+\.[0-9]+)$`, which drops the repository's `Serif<ver>` releases | `package/font-noto-sans-jp/font-noto-sans-jp.hash` — auto-refreshed by **case 10**. The asset (`16_NotoSansJP.zip`) has the same name in every release, so the `.hash` records the version on a `# hashed version:` line that case 10 rewrites and `lint.yml` checks against the `.mk`. A bump also changes the cached file's contents under the same name; Buildroot's download wrapper re-downloads a cached file whose hash no longer matches |
| 3 sdcard payload pins (`update_all.sh`, `wifi.sh`, `_Console` cores snapshot; labeled `sdcard-payload-pin`) | `scripts/fetch-sdcard-payload.sh` (`PINNED_UPDATE_ALL_COMMIT`, `PINNED_WIFI_SH_COMMIT`, `PINNED_CORES_COMMIT`) | `customManagers` regex per pin, `git-refs` datasource tracking the upstream default branch HEAD via `currentDigest` (`theypsilon/Update_All_MiSTer`, `MiSTer-devel/Scripts_MiSTer`, `MiSTer-devel/Distribution_MiSTer`) | `PINNED_{UPDATE_ALL,WIFI_SH}_SHA256`/`_SIZE` in the same script — auto-refreshed by `renovate-hash-sync.yml`'s **bespoke sdcard-payload step** (case 4). The cores commit has no companion hash (cores are fetched by content — see the script's header), so it instead gets `renovate-hash-sync.yml`'s **validate-only cores-pin step** (case 5): one Contents API call at the new commit, failing the PR closed if it does not resolve, lists no `*.rbf`, or busts the ~600 MiB cap — because no PR build ever resolves this pin, only `release.yml`'s opt-in `SDCARD_CORES=1` leg |
| CI container digests | **none today** — no workflow uses a `container:` block (see `docs/ci.md#no-container-disk-reclaim`; every build job runs bare on `ubuntu-26.04` so disk reclaim can reach the runner host). The `docker`/`pinDigests` rule is retained as a no-op in case one is ever reintroduced | Renovate's built-in `github-actions` manager, `docker` datasource, `pinDigests: true` | n/a — digest updates carry their own content-hash |
| GitHub Actions | every SHA-pinned `uses:` line (with a `# vX.Y.Z` comment) across `build.yml`, `release.yml`, `reproducibility.yml`, `publish-db.yml` | Renovate's built-in `github-actions` manager (no custom config needed — it already understands "SHA-pinned + trailing semver comment" and updates both together) | n/a |

That is **31 customManagers entries** (Buildroot, the 6.18 kernel, the RT/beta
kernel, the DE25's TF-A, U-Boot, flash image and ZX-Spectrum, 4 driver commits, munt, bcm20702-firmware — 5 commit pins in total
once bcm20702 is counted — libchdr, rcheevos, lzma-sdk, 7zip, dualsensectl,
itsalive, ltunify, minijail, azcopy, slint, corrosion, Noto Sans, Noto Sans JP,
and the 3 sdcard payload pins; note lzma-sdk and 7zip are 2 entries but only **1** upstream dependency,
so they raise a single PR).
This figure was **counted from `renovate.json`, not incremented**, on
2026-09-16 when the rcheevos row above was added, again on 2026-10-04 for minijail, and
again on 2026-10-06 for slint, corrosion, Noto Sans and Noto Sans JP (the list had also been missing itsalive). It had read "23 ... 10
driver commits" since before 2026-09-10, when the seven deselected Realtek
fork packages were deleted and aic8800 added — a net −6 nobody applied here.
So the number went *down* while a manager was being added; do not read the
drop as a removal. Re-count rather than adjust:
`python3 -c "import json;print(len(json.load(open('renovate.json'))['customManagers']))"`
plus the two built-in managers
(`docker` digests, `github-actions`), covering every version/commit/digest pin
this repository maintains by hand except the four listed below.

### Every driver pin is now live — there are no spares left

**Changed 2026-09-10.** This section used to read "`rtl8852cu-morrownr` is the
one driver pin that is not a spare", because the driver row carried seven
Realtek forks that were **sourced but deselected** — kept in `package/` as a
one-line revert after ADR 0016 moved each chip to a mainline driver. Those seven
(`rtl8812au`, `rtl8814au-morrownr`, `rtl8821au-morrownr`, `rtl8821cu-morrownr`,
`rtl8188fu`, `rtl8188eu-aircrack-ng`, `rtl88x2bu`) were **deleted**: a Renovate PR
stream for a driver the image does not build is a standing cost, and the revert
they existed for was never used. Version-control history is the fallback now.
See `docs/wifi-parity.md` §11.

So the driver row is down from ten pins to four, and **all four are live** —
every one is built and shipped, so a rotting pin is a real problem rather than a
dormant one:

- `rtl8852cu-morrownr` — `rtw89` carries the RTL8852C chip HAL but no
  `rtw8852cu.c` USB bus file, so mainline cannot drive the chip at all;
- `aic8800` — mainline has no AIC8800 driver over any bus. **This pin is
  doubly live**: the same tarball supplies the kernel modules *and* the ~6.6 MiB
  of firmware, deliberately, so that a firmware-only bump cannot drift away from
  the driver version it has to match. There is no separate firmware package and
  no second manager to keep in step. It carries one extra hazard no other pin
  here has: the package applies upstream's own `debian/patches/series` with a
  four-entry skip list, so a bump that reshuffles that series can change what is
  applied without Renovate seeing anything. The build fails closed on the part
  that matters (`AIC8800_CHECK_FW_PATH`), but read the
  `aic8800: vendor series applied=N skipped=4` line on any bump — N was 23 at
  pin time;
- `xone`, `midilink` — unchanged.

Three places move together for it, and **two of them fail silently**:

1. the `customManagers` entry in `renovate.json` — without it Renovate never
   proposes a bump at all;
2. `rtl8852cu-morrownr` in `renovate-hash-sync.yml`'s `HASH_SYNC_PACKAGES` —
   without it the companion `.hash` is never refreshed on a bump PR, and the
   build fails on a hash mismatch that reads like a tampered upstream commit;
3. `package/rtl8852cu-morrownr/rtl8852cu-morrownr.mk` in that same workflow's
   `paths:` trigger — without it the workflow does not even run on the bump PR.
   No skipped job, no red X, no outcome row.

The same three-way rule applies to any new github-sourced package pin.

### Why the two kernel pins are separate managers

`package/linux-rt/Config.in` carries the **identical Kconfig symbol** as the two
defconfigs, but pins a different upstream line (the **7.2 line**, since
2026-08-17; before that, mainline `-rc` on its way to 7.2 final) with different
cadence, provenance, and review bar. A single manager covering all three files
would hand the 6.18 datasource a `7.2.x` `currentValue` and the 7.2 datasource
a `6.18.x` one. So there are two managers with two datasources and two
`depName`s, and each file pattern names its files explicitly — no globbing over
`configs/`, which would silently re-couple them.

The separation survives the `-rc` boundary crossing unchanged, and is in fact
what made the crossing cheap: only the RT manager's datasource, `allowedVersions`,
`depName` and matchString moved, and the 6.18 pin could not have been affected
by any of it. What the two pins now share is one `linux.hash` file and one
hash-sync script — kept apart there by major-series line scoping rather than by
being different managers; see
[`docs/ci.md#renovate-hash-sync-rt-line-clobber`](ci.md#renovate-hash-sync-rt-line-clobber).

Conversely, both kernel pins live in exactly **one** file,
`configs/mister_de10nano_defconfig` (ADR 0030: one committed defconfig per
board, no fragment stacks) — one manager per pin, one file, one branch. The
two pins are different symbols (`BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE` for
6.18.y, `BR2_PACKAGE_LINUX_RT_VERSION` for the 7.2 line), which is what lets
two managers share the file without proposing each other's version. Before
2026-09 the 6.18 pin was mirrored in a hand-copied `mister_kernel_defconfig`,
deliberately in the same manager so the two moved together; a real Renovate
run with both held back gave

### Why `bcm20702-firmware` is a commit pin, not a tag pin

Changed 2026-07-19, for two independent reasons.

**The tag ordering was wrong, and it fired.** The `_pN` suffix is a patch level
*on top of* the base version, so `v12.0.1.1105_p4` is **newer** than
`v12.0.1.1105`. Renovate's `loose` versioning sorted the bare tag higher and
proposed `v12.0.1.1105` as an upgrade — a **2.5-year downgrade**
(`v12.0.1.1105` is from 2020-05-02; the pinned `_p4` is from 2022-10-10). The
`needs-manual-version-check` label was doing its job: a human caught it, and
automerge is off everywhere, so nothing bad merged.

**Upstream stopped tagging anyway.** The newest tag is from 2022-10-10, but
`master` is still active — three firmware commits on 2026-07-08 ("Add support
for multiple INF files", "Add build version of firmware", "Add 6.5.1.6820
retrospective version"). A tag pin could no longer see real updates at all.

Teaching `loose` a bespoke scheme (as `munt` does with a `regex:` versioning)
was the other option. A commit pin was chosen instead because it removes the
ordering question entirely rather than encoding a fragile rule about someone
else's tag conventions, and because it matches how the 10 other untagged
upstreams here are already pinned. (That count is the "driver commit-SHA pins"
row above — 9 when this was written on 2026-07-19, 10 since `rtl8852cu-morrownr`
joined it in v10.2. It is deliberately *not* "every `currentDigest` pin", which
was already 13 others at the time.)

**Why this is safe despite tracking a branch:** the package installs exactly
**one** file, and the `.mk` carries an inline `sha256sum -c` of that `.hcd`
which fails the build **closed** if it ever changes. The switch itself was a
verified no-op — `brcm/BCM20702A1-0b05-17cb.hcd` is byte-identical at
`v12.0.1.1105_p4` and at `master` HEAD (`02204ae0…`, 35000 bytes, matching
stock). So this only unblocks *future* firmware updates; it changed nothing in
the image.

<a id="readme-version-badges"></a>
### README version badges ride along with their pins

The Buildroot, 6.18 kernel and RT kernel badges at the top of `README.md` show
their versions as plain shields.io text. To keep them current, `README.md` is a
second `managerFilePatterns` entry of the same three managers (`buildroot/buildroot`,
`kernel-longterm-6.18`, `kernel-rt-7.4`), with one more `matchStrings` entry each
that matches the badge URL. Each badge therefore extracts as the same dependency
as its pin, and Renovate rewrites it in the same branch and PR. Verified by a
local `--dry-run=extract` report: `README.md` yields one dependency per manager,
with the same `currentValue` as the `Makefile` and defconfig pins.

If you change a badge's label or move the 6.18 line to a new LTS, change that
manager's README `matchStrings` entry in the same commit. If the pattern stops
matching, the badge silently stops bumping. Version strings must contain no
`-`, which shields.io would read as a field separator. `allowedVersions` already
rules out `-rc` tags on the RT line.

## What is deliberately NOT managed, and why

- **`package/xow-firmware`** — pins two Microsoft Windows Update driver
  `.cab` files by opaque GUID+commit-style identifiers
  (`1cd6a87c-...-e19f60808b...cab`). These are not a version or a git ref
  of any kind; there is no datasource that could meaningfully propose an
  "update" here. Left fully manual.

- **`package/cabextract`** (pinned at `1.11`) — released by
  `cabextract.org.uk`, a static project page with no machine-readable
  release feed (no JSON/Atom/tags API). Renovate's `customDatasources` can
  scrape `html`, but this is a stable, extremely low-churn C library used
  for exactly one firmware-extraction step; not worth the scraper
  maintenance burden right now. Left manual — revisit if this project's
  Renovate usage expands to `html`-format custom datasources for other
  reasons.

  Note for whoever bumps it by hand: the tarball is downloaded from Fedora's
  lookaside cache (the upstream site is unreliable from CI — see
  `package/cabextract/cabextract.mk`), and that URL embeds the tarball's
  **SHA512**. A bump must therefore move `CABEXTRACT_VERSION`,
  `CABEXTRACT_SHA512` and both hashes in `cabextract.hash` together. It fails
  closed if you miss one, but the 404 is easier to read with this in mind.

- **`package/linux-firmware-extra`** (pinned at `20251011`) — this is a
  **hard, deliberate coupling**, not just a missing datasource: its `.hash`
  file is copied verbatim from `work/buildroot/package/linux-firmware`'s own
  hash (see that package's `.mk`/`.hash` comments), because it deliberately
  re-downloads the *identical* upstream tarball Buildroot's own bundled
  `linux-firmware` package already pins, just keeping a different file
  subset. Bumping `LINUX_FIRMWARE_EXTRA_VERSION` independently of whatever
  version Buildroot's own vendored copy uses would fetch a **mismatched**
  tarball. This has to move in lockstep with a Buildroot-internal package
  version, which isn't something Renovate can see from outside the
  unpacked Buildroot tree. Left manual.

- **`release.yml`'s pinned stock reference archive**
  (`cd80db9c0ab64ba38be95071a090a80c367d63cf` /
  `release_20260912.7z.001` + `.002` since 2026-09-12; before that `76fd6f4c…` /
  `release_20260907`, referenced via `raw.githubusercontent.com`
  URLs in the `STOCK_RELEASE_URL` env var) — this is **not a dependency
  Renovate bumps**. It is a compatibility pin that moves only by a deliberate,
  reviewed change: `uboot.img`/`updateboot` must stay byte-identical to what
  stock flashes (see `release.yml`'s own header and
  `docs/downloader-contract.md` §8/§12), and the auxiliary `files/linux/`
  payload moves only when stock's does (the 2026-09 bump from
  `release_20250402` changed exactly one shipped file, `MidiLink.INI`, and left
  `uboot.img`/`updateboot` unchanged; the 2026-09-12 bump to `release_20260912`
  changed only `files/MiSTer` among what we ship, again leaving both boot files
  unchanged —
  `docs/verification/stock-release-20260907.md` §6.2 is the template for the
  next such bump: re-verify both boot files, re-derive the joined-archive
  hashes, re-run `verify-stock-payload.sh` end to end). No manager in
  `renovate.json` matches a `raw.githubusercontent.com` URL, so this is
  excluded by construction, not by an explicit ignore rule — documented here
  so nobody "helpfully" wires one up later.

## The hash-sync mechanism (`.github/workflows/renovate-hash-sync.yml`)

Renovate can bump a version string or a commit SHA; it cannot recompute a
tarball's sha256 itself. Every pin above has a companion hash that must move
with it, or the build fails **closed** — safe, but the PR is red and useless
without a human intervening. `renovate-hash-sync.yml` closes that gap for
the cases where it can be done correctly and cheaply, and is explicit about
the one case where it deliberately does nothing.

**Triggers on**: `pull_request` (opened/synchronize), only when
`github.actor == 'renovate[bot]'` and the PR's head repo is this repo (never
a fork — a fork PR's default token cannot push back to it anyway). It always
recomputes from the branch's current file content and only commits if the
result actually differs, so re-runs on an already-correct PR are harmless
no-ops.

**...and manually**, via `workflow_dispatch` with a required `branch` input.

This escape hatch is not a convenience — without it there is **no way at all**
to re-drive this workflow after fixing a bug in it. Three things block every
other route, and all three held at once on
[run 29669946883](https://github.com/mcfbytes/Buildroot_MiSTer/actions/runs/29669946883),
which executed the same broken kernel-URL code three times across two separate
fixes:

| route | why it fails |
|---|---|
| push the fix to the branch | the `paths:` filter doesn't list the workflow file, so nothing triggers |
| a maintainer merges the fix in | the `renovate[bot]` actor gate skips the job |
| re-run the failed run | a re-run replays the workflow definition from the commit the *original* run was created against — so it re-executes the old code |

Only Renovate itself moving the branch head, or this manual trigger, gets new
code to run.

> **The ref you dispatch *from* and the branch you dispatch *at* are different
> things, deliberately.** GitHub runs the workflow definition from the ref you
> dispatch on, while this workflow checks out and pushes to `inputs.branch`.
> So dispatch **from the default branch** (which has the fixed workflow) and
> put the branch you want *repaired* — e.g.
> `renovate/kernel-longterm-6.18-6.x` — in the input. Dispatching *on* the
> stale branch would just run its stale copy again, which is the whole trap.

Manual runs refuse to target the default branch: this workflow commits and
pushes, and an auto-generated hash commit must go through a PR. `workflow_dispatch`
is already restricted to collaborators with write access, so this does not
widen who can drive the workflow.

The input must be a **plain branch name**, not a ref. git resolves several
spellings to the same branch — `master`, `refs/heads/master` and `heads/master`
all push to `master` (verified with `git push --dry-run`) — so a naive string
comparison against the default branch is only sound once the ref forms are
excluded. They are rejected outright rather than normalised, because the same
value is consumed by both `actions/checkout` and the final `git push`: what gets
validated has to be exactly what those steps use. The name is also run through
`git check-ref-format --branch`, which rejects embedded spaces, `..`, a leading
`-`, and the rest.

**Implementation: two checkouts, five scripts.** The job checks out the
target branch first (`env.TARGET_BRANCH` — the PR head, or the dispatch
input), then does a **second** `actions/checkout` at
`ref: ${{ github.workflow_sha }}` (this workflow definition's own commit)
into `path: .hash-sync-tools`, alongside the target-branch tree rather than
on top of it. The cases below are each one step that runs
`.hash-sync-tools/scripts/hash-sync-<case>.sh "$GITHUB_WORKSPACE"` — CODE
from the workflow's own ref, operating on FILES in the target-branch
checkout. This split is what makes the `workflow_dispatch` escape hatch
above actually work: a branch old enough to predate this extraction (a
stale kernel-bump PR, say) has no `scripts/hash-sync-*.sh` at all, so
running the scripts out of *that* checkout would exit 127 on exactly the
branch the escape hatch exists to repair. Sourcing them from the workflow's
own ref instead means a fix landed on the default branch is what runs,
regardless of how stale `inputs.branch` is. The six scripts
(`scripts/hash-sync-{github-packages,kernel,ip7z-src,sdcard-payload,cores-pin,buildroot}.sh`,
sharing `scripts/lib/hash-sync-common.sh`) share the job-level
`HASH_SYNC_PACKAGES` and `HASH_SYNC_OUTCOMES_FILE` env vars and record their
per-pin outcomes to the same TSV file that the "Check for a recorded
workflow bug before pushing anything" and job-summary steps (still inline in
the workflow, not part of this extraction) read — see
docs/ci.md#renovate-hash-sync-outcomes-gate.

**What it fixes automatically, and why each case is safe:**

1. **The github-archive `.hash` files** named in `HASH_SYNC_PACKAGES` (the
   driver commit pins + munt + bcm20702-firmware + libchdr + rcheevos +
   dualsensectl + ltunify + minijail + corrosion — the last six userspace or build glue, from the Main_MiSTer
   shared-lib refactor, the RetroAchievements library, the DualSense operator
   tooling, the Logitech pairing CLI, the process sandbox and slint's CMake glue respectively, but all the exact same
   `$(call github,...)` tarball shape as the driver pins). `HASH_SYNC_PACKAGES`
   in the workflow is the single source of truth for that list — count it
   there rather than trusting a number here, which is why this line no longer
   carries one. Every one of
   these `.hash` files' own header comment
   already documents that GitHub publishes no signed manifest for a
   commit/tag archive tarball, and that a **locally-computed** `sha256sum`
   of a freshly-fetched tarball from the real pinned owner/repo/ref is
   standard, accepted practice here (see e.g. `package/xone/xone.hash`).
   Automating exactly what a human already does by hand is safe. The
   workflow parses `<PKG>_VERSION` and the `$(call github,owner,repo,...)`
   line out of each `.mk`, downloads
   `https://github.com/<owner>/<repo>/archive/<version>.tar.gz`, and rewrites
   only the tarball's own hash line (never touching a `LICENSE`/other-member
   line beneath it).

2. **The kernel tarball hash**
   (`board/mister/de10nano/patches/linux/linux.hash`) — refreshed from
   `https://cdn.kernel.org/pub/linux/kernel/v6.x/sha256sums.asc`, the exact
   URL and trust model this project's own manual process already uses (see
   that file's header comment). The workflow fetches the manifest over TLS
   and greps the matching `linux-<version>.tar.xz` line — it does **not**
   verify the PGP clearsign signature (no keyring management implemented
   here), which is the same trust level as today's manual transcription,
   not a regression. Verifying the signature is a worthwhile future
   hardening step, not implemented in this pass.

3. **The ip7z/7zip tarball hashes** (`package/lzma-sdk/lzma-sdk.hash` **and**
   `package/7zip/7zip.hash` — one step, table-driven over both since ADR 0023)
   — a **bespoke step**, because neither can ride the generic loop of
   case 1: the tarball is a GitHub release **asset**
   (`https://github.com/ip7z/7zip/releases/download/<ver>/...`), not a
   commit/tag archive, and the filename derives from the version with the
   dots stripped (`LZMA_SDK_SOURCE = 7z$(subst .,,$(LZMA_SDK_VERSION))-src.tar.xz`,
   so `26.03` → `7z2603-src.tar.xz`). The trust model is the same as
   case 1's — upstream publishes **no checksums anywhere** (no checksum
   assets, none in the release body, none on 7-zip.org; checked at pin
   time, per the `.hash` file's own header), so a locally-computed
   `sha256sum` of the freshly-fetched asset is the legitimate source. The
   step derives the asset URL from the PR's new `LZMA_SDK_VERSION` /
   `7ZIP_VERSION` and downloads it **once per package** (deliberate — each
   package's hash comes from its own fetch, and a transiently divergent pin
   pair needs no special case). It sets `LZMA_SDK_HASH_CHANGED` and
   `SEVENZIP_HASH_CHANGED` (spelled out because an env var cannot begin with a
   digit).

   **It refreshes license-file hashes too**, since 2026-09-04 — the only
   other case that does is case 7 (azcopy). It used to rewrite *only* the
   first `sha256` line and never touch the `DOC/License.txt` /
   `DOC/readme.txt` lines beneath it, on the reasoning that a changed
   license file should fail the build closed for a human. It does fail
   closed — but in `make legal-info`, at the **end of an ~80-minute image
   build**, so on the 26.03 bump (PR #149) the first anyone heard of it was
   a red master, on a bump whose tarball hashes were both perfect. Now each
   package's `*_LICENSE_FILES` is read from its `.mk` (single source of
   truth — adding a license file needs no script edit) and those files are
   hashed out of the same tarball. Note the two packages list **different**
   sets on purpose: `7zip` pins only `DOC/License.txt`, `lzma-sdk` also pins
   `DOC/readme.txt` because the public-domain grant for the `C/` code lives
   there and nowhere else. That asymmetry is exactly why 26.03 broke one and
   not the other.

   Because auto-refreshing a license hash would otherwise let a silent
   relicense ride in on a green PR, **any license-file change prints a
   diff**: the step re-fetches the previous release (recovered from the old
   filename in the line it is about to overwrite), emits a unified diff of
   the license text into the step log, raises a `::warning::` and marks the
   outcome row loudly. Reviewing that diff is the job — "version banner plus
   three typo fixes" (what 26.03 actually was) versus a changed grant. The
   diff is best-effort and can never fail the refresh. A license file named
   in a `.mk` but **missing from the tarball** is a `failed` outcome that
   leaves the `.hash` untouched: upstream renaming or dropping one needs a
   human before the pin can move.

4. **The sdcard payload script pins** (`scripts/fetch-sdcard-payload.sh`) — a
   second **bespoke step**: `update_all.sh` (theypsilon/Update_All_MiSTer)
   and `wifi.sh` (MiSTer-devel/Scripts_MiSTer) are pinned by commit **and**
   by sha256+size in the same script. Renovate's `git-refs` managers bump
   the `PINNED_*_COMMIT` values; the step then fetches the raw file at the
   new commit and rewrites the `PINNED_*_SHA256`/`_SIZE` lines in place —
   the same fetch-and-hash practice as case 1. The `_Console` cores snapshot
   commit (`PINNED_CORES_COMMIT`) has no companion hash and is deliberately
   not handled *here* — it gets case 5 instead (individual cores are fetched
   by content — see the script's own header).

5. **The `_Console` cores snapshot pin** (`PINNED_CORES_COMMIT`, also in
   `scripts/fetch-sdcard-payload.sh`) — the one **validate-only** case. It
   rewrites nothing, because a commit-only pin has no companion value to keep
   in lockstep. It exists because that pin is the only one in this table that
   **nothing else fails closed on**: it is read in exactly one place
   (`fetch_cores()` under `SDCARD_CORES=1`), which runs only in
   `release.yml`'s opt-in `sdcard-full.img.xz` leg — never in PR CI. So a
   Renovate bump to a commit that no longer resolves would stay green through
   merge and first break when someone cuts a release with cores enabled.
   `scripts/hash-sync-cores-pin.sh` resolves the `_Console` Contents API at
   the newly-pinned commit (one call, no downloads) and records `failed` — 
   which suppresses the push and fails the job — if the commit/path does not
   resolve (404/422), the listing holds zero `*.rbf`, or those `*.rbf` total
   more than `$EXPECT_CORES_MAX_BYTES` (~600 MiB, the same variable and
   default `scripts/check-sdcard.sh` enforces on the staged tree). Transport
   failures, 403 rate-limiting and 5xx record `skipped` instead — an upstream
   condition is not a verdict on the pin. Needs `GITHUB_TOKEN` (the step
   passes `github.token`): unauthenticated, the 60/hr-per-runner-IP limit
   would turn this into a permanent `skipped` that validates nothing.

6. **The Buildroot tarball hash** (`BUILDROOT_SHA256`, root `Makefile`) —
   **added 2026-08-24**; it was the headline entry of the "does NOT fix"
   list below until then, so older commits of this doc say the opposite.
   `scripts/hash-sync-buildroot.sh` fetches Buildroot's GPG-clearsigned
   release manifest
   (`https://buildroot.org/downloads/buildroot-<version>.tar.gz.sign`) —
   the exact signed file `make buildroot-showsig` prints — and transcribes
   its `SHA256:` line for the pinned version's own filename into the
   Makefile, preserving the stanza's alignment byte-for-byte. Same trust
   model as case 2: the signed manifest is the source, the PGP signature is
   not yet verified (same keyring gap, same manual-parity argument, same
   future-hardening note), and **no code path downloads the tarball or
   computes a hash of one** — the Makefile's prohibition on locally-computed
   hashes stands untouched. On a `skipped` (network blip, manifest not
   published yet) the PR simply stays red at `make buildroot-verify`, the
   posture every Buildroot bump had before this case existed, and the
   manual recipe is the fallback:

   ```
   make buildroot-showsig BUILDROOT_VERSION=<new-version>
   ```

   Take the `SHA256:` line from that signed manifest and paste it into
   `BUILDROOT_SHA256` in the `Makefile`, on the same PR branch, then push.
   **A red PR here is the safe failure mode, not a bug**: it is strictly
   better than a green PR that quietly ships a wrong/unverified hash.

7. **azcopy's vendored tarball hash** — see the table above.

8. **The golden config hashes** — **retired 2026-09-11** with the fragment
   stacks (ADR 0030 Phase D). The committed defconfigs are checked by
   `scripts/check-defconfigs.sh`, which needs no per-Buildroot-version record:
   it loads each defconfig, asserts every line survived into the resolved
   `.config` (upstream's `check-dotconfig.py`), that `savedefconfig`
   reproduces the file, and that every profile `select` landed. A Buildroot
   bump that retires a symbol therefore **fails** lint on the bump PR instead
   of silently moving a hash — which is the behaviour the 2026.08 headers
   regression called for.

9. **The cargo-vendored tarball hashes** (itsalive, slint) — see the table
   above and `docs/ci.md#renovate-hash-sync-itsalive`.

10. **The Noto font release-asset zips** (Noto Sans, Noto Sans JP) — see the table above and
    `docs/ci.md#renovate-hash-sync-font-noto-sans`.

**What it deliberately does NOT fix:** any `-rc` kernel hash (kernel.org
signs no manifest for a cgit snapshot — hand-written TOFU only, and
`hash-sync-kernel.sh` refuses one at runtime), and the generic loop never handles
`itsalive` or `slint` (cargo-vendored; case 9 does) or `azcopy` (a golang-package:
Buildroot hashes the post-`go mod vendor` tarball, so a fetched-archive hash
would be a plausible-looking WRONG value — see the azcopy manager's
description in `renovate.json` and `docs/azcopy.md`). Until 2026-08-24
`BUILDROOT_SHA256` headed this list; it is case 6 above now. See
`docs/ci.md#renovate-hash-sync-not-automated` for the full statement,
including the pins Renovate does not track at all.

## Automerge: OFF, everywhere

`automerge: false` and `platformAutomerge: false` are set at the top level
of `renovate.json` and nothing in `packageRules` overrides them. Every green
PR — Buildroot, kernel, driver pins, container digests, GitHub Actions —
requires a human to click merge. This is a hard project requirement, not a
default left in place by accident.

## Confirmed: every Renovate PR triggers the full build+test CI

`build.yml` (P4.1) triggers on `pull_request` with no branch filter (`push` is scoped to
`master` — see `docs/ci.md#push-trigger-scope`) — so a Renovate PR (like any other PR)
automatically runs the full (draft PRs excepted: [ci.md#draft-skip](ci.md#draft-skip))
two-stage Buildroot build, `scripts/ci-tests.sh` (the P3.12 parity suite),
and the ABI/SONAME checker. For the kernel specifically, this is the whole
mechanized point (PLAN.md §13): a patch-apply break in any of the carried
Linux patches turns the PR **red** the moment `make all` tries to build the
bumped kernel source, before a human ever needs to notice by hand.

**One gap, carried over from a previous phase's own deliberate decision, not
introduced here:** `reproducibility.yml` (P4.3) is `workflow_dispatch`-only —
its own header explains why (a double build is 2x the cost of build.yml,
and wiring it to every `pull_request` would burn three cold Buildroot builds
in parallel on every commit). It does **not** auto-run on a Renovate PR. For
a Buildroot or kernel bump specifically — the two pins most likely to affect
reproducibility — a maintainer should manually dispatch it before merging:

```
gh workflow run reproducibility.yml --ref <renovate-branch>
```

This is flagged, not silently worked around, because reproducibility.yml's
manual-only trigger was a considered cost trade-off from P4.3, and
overriding it here would be a scope-creep decision this task shouldn't make
unilaterally.

<a id="azcopy-rebase-hold"></a>
## Lifted: the azcopy bump hold (PR #273)

From 2026-11-16 to 2026-12-15 a second azcopy `packageRules` entry set `rebaseWhen: never`:
azcopy 10.34.1 and later require go >= 1.27.3, the Buildroot pin then shipped Go 1.27.2, so
hash-sync case 7 could not vendor the bump and every Renovate rebase restarted CI for nothing.
Buildroot 2026.11 ships Go 1.27.4; the rule is deleted and 10.34.2 landed with the
`azcopy-release.yml` lane (ADR 0038), which supersedes #273. A future bump that needs a newer
Go than the pin can use the same rule again.

## Unverified / what to check on first run

Renovate is live and several managers have produced real PRs (see "Status" above). The
items below are the ones that still have **not** been exercised end to end. Check these
in roughly this priority order:

1. **The `customDatasources.kernelLongterm618` JSONata transform.** Written
   by hand against kernel.org's documented `releases.json` shape
   (`{"releases": [{"version": "...", "moniker": "longterm", ...}, ...]}`);
   **Resolved** — evaluated by a real Renovate run; it produced PRs #41 (6.18.38 → 6.18.39)
   and #66 (→ 6.18.41). If the kernel PR ever *stops* appearing, still check this first — the Renovate Dependency Dashboard issue will
   show a lookup error if the transform is malformed. **Since 2026-09-21 the
   transform (and the RT line's, now `kernelStable74`) also emits `releaseTimestamp`** from
   `releases.json`'s `released.timestamp`, and both kernel `packageRules` carry
   `minimumReleaseAge: "6 hours"`: a fresh release sits as *pending* on the
   dashboard for six hours before a PR opens, which is how long kernel.org's
   signed `sha256sums.asc` is given to catch up with `releases.json` (it lagged
   by more than an hour on 6.18.53, PR #197, and the hash-sync came up empty).
   A kernel update that shows on the dashboard but opens no PR for a few hours
   is therefore expected; one that never opens is the tripwire above. If the
   `$fromMillis(...)` clause is ever dropped, the age rule silently stops
   working — Renovate cannot age a release with no timestamp.
2. **`fileMatch` vs `managerFilePatterns`.** This config follows the
   `/mnt/source/sb-enema/renovate.json` reference template's use of
   `fileMatch` for `customManagers`. Renovate has been migrating this key to
   `managerFilePatterns`; if Renovate auto-opens a `renovate/config-migration`
   PR renaming these keys, that is expected and safe to accept.
3. **The `git-refs` `currentValueTemplate` branch names** (`main` vs
   `master`, verified with a `ls-remote --symref` at authoring time,
   2026-07-13; re-verified for `shenmintao/aic8800d80` on 2026-10-04, whose
   `default_branch` is `main`). The odd one out used to be
   `aircrack-ng/rtl8188eus`, whose default branch was the tag-shaped `v5.3.9`;
   that package was deleted on 2026-09-10 (see §11 of
   `docs/wifi-parity.md`), so no pin here tracks a non-`main`/`master` branch
   any more. If any of these upstreams ever renames its default branch, that one
   manager will silently stop finding new commits (not fail loudly) until
   this file is updated.
4. ~~**`winterheart/broadcom-bt-firmware`'s tag ordering.**~~ **Resolved
   2026-07-19 by switching to a commit pin** — the concern was real and it
   fired. See "Why `bcm20702-firmware` is a commit pin, not a tag pin" above.
5. **`renovate-hash-sync.yml`'s push permissions.** Assumes Renovate opens
   PRs from branches in this repo (not a fork), which is standard for the
   GitHub App/Mend-hosted integration once installed directly on this repo.
   If that assumption is ever wrong, the workflow's own repo-equality guard
   makes it a no-op rather than a confusing permission-denied failure.

## `git-submodules` is enabled but currently inert

`renovate.json` turns on Renovate's built-in `git-submodules` manager (as
the `/mnt/source/sb-enema/renovate.json` reference does for its
`secureboot_objects` submodule). As of this writing, **this repository has
no git submodules** — the setting is a harmless no-op today. It is left on
as a harmless default. Note that the original reason for leaving it on is **gone**:
[ADR 0024](decisions/0024-mainline-uboot-capability-artifact.md) §Decision 2 explicitly
drops the planned `u-boot/` submodule (mainline U-Boot is pinned as an ordinary Buildroot
package instead), so no submodule pin is expected to land.

## Kernel/Buildroot bump scope, restated

Both the Buildroot and kernel `customManagers` entries are intentionally
narrow: `allowedVersions` locks Buildroot to the `2026.11.x` line and the
kernel to `6.18.y`. Neither is meant to propose a Buildroot major/minor
bump or a kernel LTS-line change — those are larger undertakings (new
toolchain defaults, a fresh patch-carry audit) that deserve a deliberate,
human-initiated upgrade, not a routine Renovate PR.

**THIS IS WHY A LINE BUMP NEVER SHOWS UP AS A RENOVATE PR**, and it is worth
stating plainly because the absence looks like a broken manager. It is not one.
The manager extracts fine, `github-tags` sees the new tag, and `loose`
versioning orders the versions correctly — `2026.08` parses to `[2026, 8]` and
`2026.05.2` to `[2026, 5, 2]`, so the element-wise compare puts `2026.08`
ahead; the differing component *count* is not what stops it, and neither is the
absence of a patch component. `allowedVersions` is what filters the candidate
out, deliberately, so that moving the line stays a human decision.

**This has now happened three times, the same way each time.** The Buildroot line
moved `2026.02.x` → `2026.05.x` by hand in PR #54, and `2026.05.x` →
`2026.08.x` on 2026-09-05, and `2026.08.x` → `2026.11.x` on 2026-12-04; the `allowedVersions` regex moved with it each time.
Note what the line number does *not* tell you: **none of 2026.02, 2026.08 or 2026.11 is
an LTS.** Buildroot's LTS releases are the February ones on a two-year cadence
— **2025.02** was the last, **2027.02** is expected to be the next — so
`2026.08` is an interim non-LTS line, chosen for currency, not longevity. When
the next line bump comes, update **five** things together:

1. `BUILDROOT_VERSION` and `BUILDROOT_SHA256` in the `Makefile` — the hash from
   `make buildroot-showsig`, never from a tarball you just downloaded.
2. This `allowedVersions` regex. Bump it *with* the Makefile pin, never
   separately: left behind it silently freezes the pin, moved ahead it invites
   a line jump nobody reviewed.
3. The row in the table above.
4. `scripts/check-defconfigs.sh` must pass on the bumped tree (case 8 above:
   a retired symbol fails it, by design).
5. **The resolved-config diff — actually read it.** A line bump is exactly when
   defaults move, and a passing checker only tells you the committed lines survived.
   The 2026.08 bump is the cautionary tale: Buildroot retired the 7.0
   kernel-headers series into `Config.in.legacy`, and because a retired symbol
   still *sets* cleanly, the fragment-survival check passed with 0 dropped
   while the DE25 toolchain silently fell from glibc to uClibc. Diffing the
   normalised configs against the previous line caught it; nothing else would
   have. Resolve the old line's configs with
   `CHECK_CONFIG_BR_DIR=<old-tree> scripts/check-defconfigs.sh --keep`
   and diff `output-config-check/<stack>/normalised.config` against the new
   run's.
