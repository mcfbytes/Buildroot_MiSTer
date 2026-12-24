# DE25-Nano history

**What this is.** The DE25-Nano history record. Most of it is text moved out of
[`de25-nano-tasks.md`](de25-nano-tasks.md) on 2026-11-28 so that file holds only live work.
Nothing here was edited in the move: statuses, file names and "what to do next" lists are as of
their own dates, and several are superseded. For the current
state read [`de25-nano-overview.md`](de25-nano-overview.md); for live tasks,
[`de25-nano-tasks.md`](de25-nano-tasks.md).

Other documents cite these sections by name ("Wave 4", "DU7", "Testing on a borrowed board",
"What to do next"), so the headings are unchanged.

**Contents:** the 2026-08-22 execution status; Phases D0 and D1 (done); Phase D2 as first
written, and its finished rows; Waves 1 to 6 (2026-09-02 to 2026-11-17), with the DU7 boot-path
record inside Wave 4; "What to do next — 2026-08-22"; the overview's state table and open
questions as they stood before its rewrite.

"How the plan evolved" holds the history moved out of the subject documents when they were
rewritten on 2026-12-02 to state only current facts and the plan.

The last sections were added in the cleanup of 2026-12-23: the overview and task list as they
stood on 2026-12-09; the plan for publishing `DDRAM2` and the PSX core; the status lines, SDRAM and
clock history of the core documents; and what the boot and Linux documents said before.

---

> ## Execution status — 2026-08-22
>
> **Phase D0 and Phase D1 are COMPLETE.** Everything below them is either done, hardware-gated,
> or framework-gated. Nine owner decisions were taken across 2026-08-19 → 2026-08-22 and are
> recorded in [`de25-implementation-path.md`](de25-implementation-path.md) §1 — read those before
> planning any D2 work; several of them foreclose options this task list still describes as open.
>
> | Task | State | Deliverable |
> |---|---|---|
> | D0.1 | **done** 2026-08-21 | [`de25-boot-chain.md`](de25-boot-chain.md) — §8 Q1–Q6 closed or parked; §9 refutation record |
> | D0.2 | **done** 2026-08-21 | [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) — DP-9 **confirmed** |
> | D0.3 | **done** 2026-08-21 | [`de25-patch-portability.md`](de25-patch-portability.md) — all 40 patches |
> | D0.4 | **open** | not started; a `/schedule` routine, not a workflow |
> | D1.1 | **done** 2026-08-21 | [`de25-readiness-ledger.md`](de25-readiness-ledger.md) — 54 files, 65 rows |
> | D1.2 | **designed, NOT implemented** | design lives in the ledger §5; the code change is still owed |
> | D1.3 | **done** 2026-08-21 | forward-pointer sections in `downloader-contract.md` §13, `db-json-versioning.md` |
>
> **Two documents exist that this task list never anticipated**, both created 2026-08-22 from a
> third-party DE25-Nano that boots Linux to the MiSTer MENU (repos supplied by the owner as
> reference; nothing adopted):
> [`de25-reference-implementation.md`](de25-reference-implementation.md) — analysis of that board,
> partly salvaged from a spend-limited run and **partly unrefuted**, read its status header — and
> [`de25-implementation-path.md`](de25-implementation-path.md) — the settled implementation path:
> kernel 7.2, the minimal DTS node set, prior art, U-Boot shape, and the answer to how the fabric
> is reached from userspace.
>
> **The single biggest open risk is not in this task list:** binding the mainline FPGA-manager
> driver is proven, but *programming* the fabric through mainline `svc` is not, and one attempt on
> real silicon wedged a board. See `de25-implementation-path.md` §2.6 for the four-step hardware
> test that settles it. Run it before building anything that assumes it works.

---

> **Layout note (2026-09-11, ADR 0030):** file and target names in this document predate the
> refactor that replaced the fragment stacks with committed `configs/mister_*_defconfig` files and
> Kconfig profiles, moved the RT kernel into `package/linux-rt` (`output/build/linux-rt-*`, no
> `output-rt/`), the stage-1 initramfs into `package/mister-initramfs`, and retired the
> kernel-variant CI matrix, `scripts/list-kernel-variants.sh`, `check-kernel-defconfig-sync.sh`
> and `scripts/lib/board-expectations.sh`. Read the paths here as of their date; the current
> layout is README "Building it yourself" and `docs/ci.md` "The pipeline today".

## Phase D0 — Recon (no gate; run any time; pure research)

### D0.1 Boot-chain contract dossier → `docs/de25-boot-chain.md`
The Agilex-5 analogue of `docs/boot-chain.md`, same rigor: SDM boot stages; exactly
which artifacts live in QSPI vs SD for an HPS-first boot; SD layout the SDM/FSBL
expects; U-Boot env location; warm-reboot story; what a power-loss-safe boot-firmware
field update looks like (the `updateboot` analogue — including whether QSPI is ever
written and the recovery path if it's interrupted). Primary sources: DE25-Nano User
Manual (DigiKey PDF P0804), Terasic System CD, Altera GSRD boot-example docs
(rel-24.x/25.x), RocketBoards Agilex-5 bootloader doc, mainline U-Boot + ATF source.
- **DONE 2026-08-21.** The doc is now 690 lines. Q1 resolved **[V]**: the SDM *cannot* boot from
  the microSD on this board, so the QSPI seam is permanent. Q6 **[V]**: all DDR/pinmux handoff
  lives inside the QSPI bitstream. Q5 **[V]**: `saveenv` writes back to wherever the env loaded
  from, so a FAT miss lands in QSPI. The factory QSPI image is public and was downloaded and
  hashed (`golden_top_hps.jic`, 16,777,447 B, sha256 `e3d20c2d…b38a4`, independently re-verified).
  Q2/Q3/Q4 partial, parked with named blockers → D2.2. §7 survived a 3-lens refutation pass that
  amended 8 of 22 claims and added 7 new brick vectors; §9 records it.
  **Standing risk:** "no release writes QSPI" is enforced by prose only — `git grep` finds zero
  board-identity assertion outside `docs/`. ADR 0027 Decision 4 is unimplemented.
- ~~**Status 2026-08-19:** a desk-research first pass exists —
  [`de25-boot-chain.md`](de25-boot-chain.md) (boot chain, QSPI/SD split, MSEL table,
  postures, brick inventory §7). **The task narrows to that doc's §8 Q1–Q6** (SDM-from-SD
  on this board incl. a Terasic inquiry, factory QSPI contents, FSBL→`u-boot.itb`
  contract, RSU sizing, env location, DDR-handoff coupling) plus the adversarial-verify
  pass over §7's brick-risk claims, which have not yet survived refutation.~~
- **Orchestration (narrowed):** 1 `sonnet` leg per open Q (≤6, medium) → 1 `opus`
  synthesis into the doc → `fable` adversarial verify (3 refuters, high) on §7.
  ~10 agents.
- **Accept:** every §8 Q resolved to [V] or explicitly parked with a named blocker
  (hardware-gated items hand off to D2.2); §7 survived refutation.

### D0.2 FPGA reconfig + shared-memory dossier → `docs/de25-fpga-reconfig.md`
- **DONE 2026-08-21.** **DP-9 CONFIRMED** — fpga-region/DT-overlay is the Agilex-native idiom and
  the UIO doorbell patches 0043–0045 are not ported. Core-switching judged UX-viable at
  low-to-moderate confidence (desk only). Later corrected by the 2026-08-22 pass: *binding is not
  programming* — see the status block at the top of this file.
How core loading would actually work: `stratix10-soc` FPGA manager + SDM mailbox path
(read the in-tree driver), RBF formats, DT-overlay region flow, authentication/VAB
requirements if any, and — the highest-value unknown — expected **full-reconfiguration
latency** (docs + community reports; final numbers are hardware-gated → D2.5). Plus the
HPS↔FPGA memory semantics behind "jointly accessible": bridges, coherency, what a
MiSTer-style HPS-visible framebuffer would require. Feeds DP-9/DP-10 and the L0 watch.
- **Orchestration:** 4 `sonnet` legs (kernel driver read; Altera docs; community
  latency evidence; memory-architecture docs, medium) → 1 `opus` synthesis → `fable`
  verify (2 refuters) on the "core switching is/isn't UX-viable" conclusion. ~7 agents.
- **Accept:** the reconfig path is described end-to-end with driver file:line cites; a
  latency estimate exists with explicit confidence bounds and a hw-measurement plan;
  DP-9's decided direction ("Agilex-native DTS/fpga-region idioms instead of carrying
  the UIO doorbell patches") is explicitly confirmed or refuted.

### D0.3 Kernel patch portability audit → `docs/de25-patch-portability.md`  **⚠ size**
Classify every patch in `board/mister/de10nano/linux-patches/` (37) and
`linux-patches-beta/` (40; audit the union once, note series membership) as
**portable-as-is / portable-with-rework / board-specific / superseded-upstream-by-6.18+**
for an arm64 Agilex target. Must consult `docs/patch-provenance.md` and
`docs/kernel-recon/`; provenance dispositions carry (e.g. 0037/BTN_Z is functional, not
cosmetic — dropping it breaks gamecontrollerdb indexing; any "drop" verdict needs the
provenance record cited).
- **Orchestration:** pipeline over ~45 unique patches — per patch 1 `sonnet` (low
  effort: read patch + provenance record, emit verdict via schema) → `opus` dedup +
  series-level synthesis → `fable` spot-verify every *portable* verdict that touches
  `arch/`, DTS, or Kconfig (expect ~6–10). ~55 agents total — run with the size
  guideline raised, or in two batches (main series, then beta delta).
- **Accept:** a table with one row per patch, verdict + one-line rationale + provenance
  cite; totals reconciled against the plan's "~28 portable / ~8 board" estimate, with
  deltas explained.
- **DONE 2026-08-21**, but **not in the shape specified above.** On owner direction the flat
  ~55-agent per-patch sweep was replaced with **triage-first**: 5 batched legs risk-rated all 40
  unique patches, only the RED (DE10/Cyclone-V-specific) set got a per-patch deep dive, plus one
  cross-cutting leg tracing vsync / framebuffer / f2h_irq / audio / doorbells as *mechanisms*
  rather than per-file. ~20 agents instead of ~55, and it fit the default size guideline.
  The doc adds a second verdict per patch the original task never asked for — **target series**
  (shared / de10-only / de25-only / drop) — serving the owner's standing goal of one repo building
  both boards off a shared base. Inventory established: **40 unique basenames**; 4 beta-only
  (0043–0046); 4 present in both series but **differing in content** (0001, 0015, 0030, 0037).
  **Prefer this shape for any future large audit.**

### D0.4 Upstream watch (recurring; NOT an ultracode task) — **STILL OPEN**
- Worth doing sooner than it looks: Altera took the DE25-Nano board file in-house on its default
  branch **11 days before we went looking**. This is exactly the signal class D0.4 exists to catch.
Monthly brief: MiSTer framework/aarch64 port signals, Terasic BSP/System-CD releases,
mainline `agilex5` movement, MiSTeX direction. Too small for a workflow — a scheduled
routine (`/schedule`, monthly) with 2–3 web-search legs appending dated entries to
`docs/de25-watch.md`. Trigger review: any entry that flips a D2/D3 gate gets surfaced,
not silently logged.

## Phase D1 — Readiness guards (no gate; opportunistic, cheap)

### D1.1 Coupling ledger → `docs/de25-readiness-ledger.md` — **DONE 2026-08-21**
- 54 files / 457 matching lines / 65 rows; 14 semantic blockers. Coverage reconciled against the
  canonical grep. **Use `git grep` for the reconciliation**, not `grep -r`: the wrapper `grep` in
  this environment honours `.gitignore` and returns 457 lines where GNU grep returns 15,796.
- **Three couplings ADR 0027's "four" did not anticipate:** `.github/workflows/lint.yml` hard-codes
  ~20 board paths and **fails silently** (a DE25 tree goes unlinted behind a green check — this is
  a live hole for the DE10 too); the `renovate.json` + `renovate-hash-sync.yml` bump axis (a new
  defconfig added without them lands a stale kernel pin); `release.yml`'s 13 coupled lines.
Inventory every hard-coded `de10nano` / `BR2_arm` / zImage-semantics site (survey found
~14 scripts, 4 CI files, 4 defconfig path lines, `external.mk`'s initramfs default) and
write the per-file "when you touch this, do this instead" instruction. Code changes are
**not** required — the ledger is the deliverable; zero-risk `BOARD=` variable
introductions may be proposed as a follow-up diff for separate review.
- **Orchestration:** 3 `haiku` inventory sweeps (scripts / CI / configs+mk, low) →
  per-hit 1 `sonnet` ledger entry (batched, ~4 agents) → 1 `opus` review pass. ~8 agents.
- **Accept:** ledger covers 100% of a fresh grep for `de10nano|BR2_arm|zImage` outside
  `board/mister/de10nano/` and `docs/`; each entry is actionable in one sentence.

### D1.2 Arch-assert generalization design (design only) — **DESIGNED, NOT IMPLEMENTED**
- The design has no separate deliverable file; it lives as a section of
  [`de25-readiness-ledger.md`](de25-readiness-ledger.md). It holds fail-closed for the DE10.
- **The code change is still owed, and D2.1 cannot land without it**: both guards hard-assert
  `^BR2_arm`, so an aarch64 defconfig cannot pass them as they stand.
Spec (not implement) the per-board expected-symbol tables for
`scripts/check-kernel-defconfig-sync.sh` and the buildroot-build action's toolchain
fingerprint, so DE25's defconfig lands against ready guards rather than weakened ones.
- **Orchestration:** 1 `sonnet` (high) draft → 1 `opus` review. 2 agents (barely
  ultracode; fine to run inline).
- **Accept:** the design keeps both checks fail-closed for DE10 exactly as today.

### D1.3 Channel namespace reservation (docs only) — **DONE 2026-08-21**
- `downloader-contract.md` §13 and a DE25 section in `db-json-versioning.md`.
Cross-reference ADR 0027 §Decision-4's reserved names (tags `de25-YYYYMMDD`,
`db-de25nano.json`, db_id, updater script name, board-identity assertion) into
`docs/downloader-contract.md` (a short forward-pointer section) and
`docs/db-json-versioning.md`. 1 `sonnet` agent, inline; no workflow.

## Phase D2 — Bring-up (gate: hardware in hand **per task, not per phase**) — produces L1

Hardware-in-the-loop work does not fan out; ultracode's role in D2 is the *design and
review* passes around each step, not the step itself. Every flash/QSPI-touching script
gets a `fable` adversarial review before it ever runs on the board (rule 2).

> **Correction 2026-08-22 — the gate was drawn at the wrong level.** Reading it as
> "all of D2 waits for hardware" is wrong and was costing real progress. Several D2 tasks
> never touch a board; only their *validation* does:
>
> | Task | Needs hardware? |
> |---|---|
> | **D2.1** defconfig builds green | **No.** Its own accept criterion is `make` green *locally*. Blocked only on D1.2's implementation. |
> | **D2.3** DTS authoring | **Partly.** Authoring + `dtc` + `dtbs_check` now; only *booting* it needs the board. The node set is specified in `de25-implementation-path.md` §3.1 and prior art exists upstream. |
> | **D2.4** genimage cfg + check script | **Partly.** Both are writable now, plus `u-boot.itb` can be built and its shape verified with `dumpimage` against the SPL contract. Cold-flash boot needs the board. |
> | **D2.6** manual CI lane | **No.** |
> | **D2.7** DP-1 ADR | **No.** |
> | **D2.2 / D2.5 / D2.8** | **Yes** — UART bring-up, measured reconfig latency, published attested artifacts. |
>
> Also doable now and not listed as a task anywhere: compile-testing the D0.3 *shared*-series
> patches against aarch64/7.2 (turns desk verdicts into compile-verified ones — the cheapest
> de-risk available for D3.1), writing the two kernel patches decisions 8 and 9 imply, writing and
> compile-testing the ~100-line overlay-trigger driver, and extending
> `scripts/test-initramfs.sh` to an aarch64 `qemu-system-aarch64 -M virt` path so the
> initramfs / loop-root / overlay-services userland is exercised with no board at all.

The finished rows of that phase's task table, as they stood on 2026-11-27 (the live rows are in
[`de25-nano-tasks.md`](de25-nano-tasks.md)):

| Task | Deliverable | Accept | Orchestration |
|---|---|---|---|
| D2.1 | `configs/mister_de25nano_defconfig` (aarch64, minimal rootfs) builds green locally | `make` green; defconfig-sync guards extended per D1.2, still green for DE10 | 1 `opus` implementer + `sonnet` helpers; `/code-review` after |
| D2.2 | ATF+U-Boot from source; UART prompt on the board | prompt reached; env location documented; ADR 0024 machinery reused where possible | design: `opus`; review: judge panel (3 `opus`, one per boot-layout alternative from D0.1) if D0.1 left options open |
| D2.3 | kernel 6.18+ arm64 + authored DE25 DTS; boots to userland | serial login; eth0 up; DTS diffed against GHRD with rationale doc (house `dts-comparison.md` style) | DTS design: judge panel — 3 `sonnet` drafts (GHRD-faithful / mainline-socdk-based / minimal) → `opus` score+merge → `fable` verify |
| D2.4 | `genimage-sdcard-de25.cfg` + `check-sdcard-de25.sh` + flash procedure | image boots from cold flash; check script fail-closed | `sonnet` implement → `fable` adversarial review (flash path) |
| D2.6 | manual `workflow_dispatch` CI lane, cold-build, no cache slice | lane green once; documented cost per run; zero effect on PR path | 1 `sonnet` + `/code-review`; obey rule 4 |
| D2.7 | **DP-1 ADR** — formalize the accepted bare-developer-OS release scope (ADR 0027 Decision 6); the residual question is only when/whether MiSTer binaries join | ADR merged Proposed→Accepted by owner | 1 `opus` draft + 1 `fable` review — judge panel dropped; direction was decided on ADR 0027 acceptance |
| D2.8 | Developer-preview release lane: manual publish under `de25-YYYYMMDD` tags (sdcard image, kernel, rootfs, SHA256SUMS, provenance; **no db.json/updater** — that stays F-gated) | one draft release published with attested assets; zero PR-path impact | 1 `sonnet` + `/code-review`; obey rule 4 |
| D2.12 | **Package-patch parity** *(done 2026-11-27, `e0895dd`)*. The DE25's `BR2_GLOBAL_PATCH_DIR` names only `de25nano/patches`, so five shared packages built stock: `gpm` (the jail FAIL #318 found), `exfatprogs` and its initramfs copy (#285's cluster bug in the first-boot `mkfs`), `transmission`, `wpa_supplicant`. Fixed by symlinking each patch dir; rule in [`buildroot-config.md`](buildroot-config.md) §3.3 | all five patches apply in `output-de25`; both cards pass the checker | — |

---

## Wave 1 — 2026-09-02 (pre-hardware)

Executed on branch `feature/de25-wave1` on top of the D0/D1 recon (PR #132). Agent sizing per
track: routine shell/CI edits on Sonnet, build/DTS/patch/ADR authoring on Opus, adversarial
verification on Fable, environment prep on Haiku.

| Track | Task | Deliverable | Status |
|---|---|---|---|
| 1 | D1.2 implement | `scripts/lib/board-expectations.sh`; `check-kernel-defconfig-sync.sh` + `buildroot-build/action.yml` table-driven, DE10 default byte-identical | **DONE** `1f9374c` — §5.6 checks 1/2/3/5 run; no-arg and BOARD=de10nano byte-identical; `bogus` exits 2 |
| 2 | D2.1 | `configs/mister_de25nano_defconfig`, `board/mister/de25nano/linux.fragment`, `make de25` family, external.mk initramfs-hook guard | **DONE** `6dd5604` — toolchain 8 min; **full build green**: `Image` 41.9 MB, ext4 rootfs, 34/34 patches applied at -F0, both carried patches compiled. Kernel is arm64 `defconfig` + fragment (1,481 modules, 90 MB) — a diet is wave-2 work |
| 3 | D2.3 desk half | `board/mister/de25nano/socfpga_agilex5_de25nano.dts` + `docs/de25-dts-rationale.md`; dtc + dtbs_check | **DONE** `d8ad032`+`ae86dbe` — dtc 0 warnings; dtbs_check 5 (all the fpga-mgr binding gap); **SMMU shipped disabled** after the Fable review (see below); `socfpga_agilex5_de25nano.dtb` (17,138 B) built through Buildroot via `BR2_LINUX_KERNEL_CUSTOM_DTS_PATH` — note the `arm64/intel/…` include-prefix form, because Buildroot copies a custom DTS into the `dts/` root, not `dts/intel/` |
| 4 | patch series | `board/mister/de25nano/linux-patches/` (shared symlinks + 0101 sdhci-cadence 40-bit mask + 0102 svc match; **0102 dropped 2026-11-17**, wave 6) | **DONE** `e47cb3e`+`6f50981` — 32 symlinks (3 to the 7.x-anchored beta copies, load-bearing) + 0101/0102; 0002 audio and 0047 excluded (README maps every row) |
| 5 | D4 ADR | `docs/decisions/0029-de25-implementation-path.md` (Proposed) | **DONE** `f156140` — Proposed; four source inconsistencies resolved explicitly; open decisions listed |
| 6 | ledger §6.5 | `lint.yml` board-agnostic, fails loudly on an empty set | **DONE** `6f55523` — discovery + empty-set guard; de10nano file set unchanged, verified by running both steps |

### What the Fable review changed (2026-09-02)

The adversarial pass on the DTS and the two patches produced one design-level finding that
inverts §3.1's default: **with the SMMU enabled, mainline `stratix10-svc` cannot program the
fabric** — it takes the SDM buffer from the `GET_MEM` SMC, keeps *physical* addresses in its
gen_pool and hands them to the SDM raw (no `iommu_map`/`dma_map` anywhere in the file), while
the dtsi's `iommus = <&smmu 10>` attaches the svc device to a translated default domain. Binding
and programming are different claims; SMMU-on satisfies only the first. Wave 1 therefore ships
`&smmu { status = "disabled"; }` with every `iommus` left in place (inert via `of_iommu`'s
`-ENODEV`), and the §2.6 fabric test runs in that shape first. SMMU-off is **unproven, not
disproven** (`de25-dts-rationale.md` U10). Other actions taken: `max-frequency = 25 MHz` on
mmc0 for first boot, the 1 GiB memory node downgraded from "measured" to "Terasic's U-Boot DTS
constant" (U-Boot rewrites `/memory` from IO96B anyway), a BL31 `GET_MEM`-vs-`service_reserved`
check added as U9 to run *before* the first reconfiguration attempt, and the uart1 console
promoted to [V].

### Testing on a borrowed board before we own one

A borrowed DE25-Nano can run our SD images, with one condition that follows directly from
[`de25-boot-chain.md`](de25-boot-chain.md) §2: **the QSPI must hold the factory phase-1
image.** Our card ships `u-boot.itb` only and relies on the *factory SPL's* contract (FAT on
partition 1, FIT at `0x82000000`, boot order `mmc0`). A modified QSPI carries a different SPL
with a different contract — the reference board's, for instance, is exFAT-aware and RSU-shaped —
so a boot failure there would tell us nothing about our image.

- **Restore is the same tool he already used to modify it**: Quartus Programmer over the on-board
  USB-Blaster III, `quartus_pgm -m jtag -c 1 -o "pvi;golden_top_hps.jic"`, from the Resource
  Package (`…/GHRD/output_files/program_qspi_flash/`). Verify the file first:
  `golden_top_hps.jic` is 16,777,447 B, sha256 `e3d20c2d…38a4` (full hash in boot-chain §8).
- **Doing this on a borrowed board also closes an open [U] of ours**: that the *published* JIC boots a
  physical board at all (boot-chain §8, "an archived copy"). Record the board revision.
- **Safety bar before any image reaches him** (rule 2 of this plan): a `fable` adversarial pass on
  the U-Boot env fragment proving `CONFIG_ENV_IS_IN_UBI` is off (implementation-path §6.2 —
  a *load-path* QSPI write, not a save-path one) and that nothing in the image can write QSPI.
- What he can answer for us, in order: factory SPL boots our FIT (D0.1 Q3) → kernel reaches a
  serial login on our DTS (D2.3) → mmc0 under SMMU (§8 Q2) → the §2.6 fabric-programming test.

## Wave 2 — 2026-09-02 (pre-hardware) — DONE, on `feature/de25-wave2`

Goal: a card that can go into a borrowed board. Same agent sizing as wave 1; two `fable`
adversarial passes (config refactor; boot path) before anything is called done.

| Track | Deliverable | Result |
|---|---|---|
| U-Boot + TF-A (D2.4 desk half) | mainline U-Boot v2026.07 + TF-A v2.15.0 as Buildroot packages; `board/mister/de25nano/uboot.fragment`, `uboot-dts/`; `docs/de25-uboot.md` | `u-boot.itb` built by binman and `dumpimage`-verified against the factory SPL contract (crc32 only, no keys; addresses disjoint). QSPI write paths compiled OUT (`CMD_SF`/`MTD`/`UBI`/`ENV_IS_IN_UBI` absent from the resolved config; verified again in the binary's strings). Stock's default boot command contains a `saveenv && ubi part root` leg — gone with `CMD_SF`. `HANDOFF` and `BLOBLIST` off (factory SPL, not ours, runs first). §8 Q6 closed negative: `# CONFIG_SPL is not set` removes the FIT. SD PHY: SoCDK-validated delays, default-speed 25 MHz for first contact. |
| SD card image (D2.4 other half) | `genimage-sdcard.cfg`, `post-image.sh`, `scripts/check-sdcard-de25.sh`, `docs/de25-sdcard.md` | MBR, p1 hidden FAT32 `DE25BOOT` (`u-boot.itb`, `Image`, dtb, `extlinux/extlinux.conf`, installer payload), p2 = exFAT `MiSTer_Data` with `linux/linux.img`, made by the DE25 first-boot installer (two-stage layout since 2026-11-24, ADR 0029 D11; the interim p2-ext4 card before that). Checker opens the FIT, allow-lists p1, rejects the DE10 card and every mutated card. `make de25` asserts the card exists and passed. |
| Kernel diet + shared fragment | `board/mister/common/linux-mister.fragment`, `board/mister/de25nano/linux.config`, `scripts/check-kernel-fragment-noop.sh`, `docs/de25-kernel-config.md` | 1,481 → 92 modules, 90 MB → 2.4 MiB, `Image` 41.9 → 20.7 MB; installed module name set identical to the DE10's. Fragment proven a **no-op on the DE10 6.18 tree** (mechanical check; wire it after the DE10 kernel build step). The wave-1 arm64-defconfig kernel had joydev/uinput/hidraw and the pad drivers OFF — invisible in a green build. |
| Config refactor (owner option 2) | `configs/fragments/*` stacks, monoliths deleted, comments → `docs/buildroot-config.md`, `scripts/check-defconfigs.sh` + golden hashes, `lint-config` CI job | PR #137. DE10 resolved config identical old vs new (two independent proofs); fingerprint residue byte-identical; 30+ mutations exercised; kernel-pin bumps don't move the golden, Buildroot bumps warn and are auto-refreshed by hash-sync case 8. |

### What the boot-path `fable` pass established (for the borrowed-board owner)

No brick-class or boot-blocking finding. Verified in the built artefacts, not the config: no QSPI
command or driver in U-Boot proper; BL31 issues no QSPI/RSU command at boot; the kernel has no
MTD/spi-nor/RSU driver and its DTB has no flash node; the FIT is unsigned-crc32 at the addresses
the factory SPL expects; nothing writes anything a power cycle does not clear. First-boot
expectations worth knowing: ~~BL31 prints on UART0, so **no `NOTICE: BL31` lines on the header
UART** is normal~~ (superseded 2026-09-14: the carried TF-A console patch routes BL31 to the
header UART, so its banner is now expected — `de25-uboot.md` §11); capture the SPL's `DDR:` lines (the only real DRAM-size measurement); if
`Retrieving file: /Image` stalls, the SD PHY timing in `uboot-dts/` is the first knob
(`de25-uboot.md` §5.1).

### Still open after wave 2

- ~~p2 filesystem / DE10-style two-stage layout~~ **Decided 2026-09-03 (ADR 0029 D11):** the
  two-stage layout is the target; the plain ext4 card stays until hardware. ~~Owed before the
  switch: an aarch64 stage-1 initramfs stack + its QEMU test path.~~ **Delivered 2026-09-06
  (wave 3 below).** Still owed before the switch: the 7.x re-anchor of patch 0031.
- **Superseded 2026-11-17:** the DE25 pin is a local-only 7.4 -rc pin with its own hash file
  ([`de25-kernel-config.md`](de25-kernel-config.md), 2026-11-17 note). Earlier record:
- The DE25 kernel pin has no Renovate manager and shares `linux.hash` by symlink with the DE10
  registry, so an rt bump replaces the 7.2.y hash line rather than adding one. **This happened on
  2026-09-02** (rt 7.2.2 -> 7.2.3): the DE25 pin was moved to 7.2.3 in the same series of commits
  and the series/config were re-verified there (34/34 patches at `-F0`, 460 symbols 0 dropped,
  `docs/de25-kernel-config.md` §8). ~~Still needs its own Renovate manager, or a hash-sync rule that
  keeps every line a fragment still pins, so the next bump is not manual.~~ **Done 2026-09-14:**
  the DE25 pin (`BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE`, now **7.2.5**) is matched by the same
  Renovate manager as the DE10's RT pin (`renovate.json`, depName `kernel-rt-7.2`, `kernel-rt-7.3` since the 2026-10-19 move to 7.3), and
  `board/mister/de25nano/patches/linux/linux.hash` is a symlink to `package/linux-rt/linux-rt.hash`,
  so one PR moves both and the `rt` hash-sync case covers both. Found because `make de25` had been
  failing closed since the RT bump to 7.2.5 (no 7.2.3 hash line) and, separately, since ADR 0030
  (`package/linux-rt` registered a rule on the shared `linux.config` even when disabled — fixed in
  `linux-rt.mk`). At 7.2.5 all 34 DE25 kernel patches apply with offsets and no fuzz; the full
  `make de25` is green and `check-sdcard-de25.sh` passes.
- ~~DE25 selects no `linux-firmware`~~ **Decided 2026-09-03 (ADR 0029 D12):** mirror the DE10
  set via a shared `image-common` fragment (PR in flight); seccomp stays off as on the DE10.
- Patch 0002 (MiSTer audio) still excluded; `openssh` will need `_SANDBOX` off when added.

## Wave 3 — 2026-09-06 (pre-hardware) — the aarch64 stage 1 and its QEMU leg

Goal: ADR 0029 D11's owed pre-hardware work — the stage-1 initramfs built for aarch64 and a
QEMU path that boots it — done sequentially in the main tree (owner request: single file).

| Track | Deliverable | Result |
|---|---|---|
| Stage 1 as a fragment stack | `package/mister-initramfs` + `initramfs-de10nano` / `initramfs-de25nano`; `configs/mister_initramfs_defconfig` deleted; `/init`, `initramfs-busybox.config`, `initramfs-post-build.sh` moved to `board/mister/common/`; `INITRAMFS_*_FRAGMENTS` in `stacks.mk`; golden lines for both; checker (f) arch lockstep | DE10 stage-1 resolved config identical old vs new on Buildroot 2026.08 bar `BR2_DEFCONFIG`, the `-dirty` suffix and the three moved paths (5,240 lines). Existing four golden lines unchanged. `BR_INITRAMFS_HOST_KEY` now hashes the stack via `config_stack_files` (one cold CI cache, once). |
| `make de25` with `BR2_LINUX_KERNEL_EXT_MISTER_INITRAMFS=y` in the DE25 defconfig family | `de25-initramfs`, `-verify` (the DE10 `initramfs-verify` recipe with three variables re-pointed, parse under `qemu-aarch64`), `-clean`, `-defconfig`, `-menuconfig`, `-busybox-menuconfig`; `output-initramfs-de25/` in clean/distclean/help | aarch64 musl toolchain + cpio in 6 min from nothing; 466,944-byte cpio, static aarch64 BusyBox; verify OK (19 applets + fsck.exfat + 5 trimmed + /init + /dev/console + ash parses /init). Embedded in the DE25 kernel since 2026-11-24 (D11 switched; `docs/de25-sdcard.md` §3). |
| `scripts/test-initramfs.sh --board de25nano` | board switch (`--board` / `TEST_INITRAMFS_BOARD`); per-board cpio, QEMU binary/machine (`-M virt -cpu cortex-a76`), cross compiler (the stage-1 build's own musl toolchain — no `make de25` needed), kernel version pin, 0031 source, caches (`work/test-initramfs-de25*`); test kernel = `board/mister/de25nano/linux.config` + `linux-mister.fragment` + the unchanged harness fragment; kernel tarball default now prefers `dl/linux/` | Whole run incl. the 7.2.3 kernel build: 4 m 16 s; one case re-run 5.5 s. **7/8 PASS**; `symlink` FAIL = a real kernel Oops (below). DE10 leg byte-for-byte unchanged in behaviour. `ci-tests.sh` gained the DE25 leg (skips when no DE25 cpio was built). |

**Finding (the point of the exercise).** Patch 0031's `exfat_symlink` → `page_symlink()` →
`a_ops->write_begin` = NULL → `Oops: pc 0x0`, kernel panic, on the first symlink created. 7.x
exFAT is iomap-based and has no `write_begin`/`write_end` (6.18.49 has both). Not an aarch64 bug;
not an `/init` bug; a 7.x carry bug in 0031 that the RT kernel shares and nothing had ever
run. Recorded in ADR 0002 §8b, `docs/rt-beta-kernel.md` §6, the DE25 patch README.

| Track | Deliverable | Result |
|---|---|---|
| 0031 re-anchor for 7.x | `linux-patches-beta/0031-exfat-samsung-symlinks.patch` is a real file again (the fifth re-anchor; the shared 6.18 patch untouched); `de25nano/linux-patches/0031` symlink → the beta copy; `series` note updated | `exfat_symlink_write_target()`: clusters via `exfat_map_cluster()` (7.x signature) under `s_lock`, sectors via buffer heads, `sync_blockdev_range()`, then `valid_size`/`zeroed_size`/`i_size`. Applies at `-F0` to pristine 7.2.3 (12/12); arm compile clean with `output-rt`'s `.config`; **aarch64 leg 8/8** from a fresh source tree (4 m 04 s). |

## Wave 4 — 2026-09-14 (pre-hardware) — U-Boot desk work

The DE25's remaining U-Boot desk work runs as the DU-series of
[`docs/uboot-tasks.md`](uboot-tasks.md) (wave A landed as `933a2d2`). This section logs the DE25
half of wave A (DU1, DU2, DU6, verbatim returns in the wave-A results file, outside the repo) and
the **DU7 boot-path re-review** — the wave-2 `fable` checklist above, re-run against the
`BR2_TARGET_UBOOT_LATEST_VERSION`-pinned artifact. No board, no rebuild: every claim is
**[V]** (observed, where) or **[U]** (not observed, missing input named). The DU2 hook's
wording of "verified" is a build-time assertion, not a boot.

### Wave A — DE25 results (DU1, DU2, DU6)

| Task | Deliverable | Result |
|---|---|---|
| DU1 — drop the redundant U-Boot pin | `configs/mister_de25nano_defconfig` → `BR2_TARGET_UBOOT_LATEST_VERSION=y`; `board/mister/de25nano/patches/uboot/uboot.hash` removed; `de25-uboot.md` §2 row rewritten | `u-boot.itb` byte-identical before and after the switch (`uboot-dirclean uboot` each side): 725,568 B, `sha256 f4e5c924dc20b51b2347dfd5786f7de23613ebfd445bd80009fcb19be6b1963e` **[V, DU1 + its verifier's independent clean-tree rebuild]**; after the board-local hash file went, Buildroot's own `boot/uboot/uboot.hash` line (`78e8bfc3…`) satisfied `BR2_DOWNLOAD_FORCE_CHECK_HASHES` **[V, build log]**; defconfig canonical by `savedefconfig` diff (LATEST_VERSION and `BUILD_SYSTEM_KCONFIG` are now defaults and drop out) **[V]**. `scripts/check-defconfigs.sh` itself was **not** run (shared-dir rule during the fan-out); its five assertions were replicated in scratch by the verifier **[U as the literal Done-when]**. Verifier also found the FIT timestamp moved with the Buildroot bump (`SOURCE_DATE_EPOCH` is `BR2_VERSION_EPOCH`), so `de25-uboot.md` §6.1's listing is stale — confirmed below. Doc drift still owed: `docs/buildroot-config.md` §6.9's "the pin has not moved yet" paragraph, `docs/uboot-mainline-port.md` §3.6's reference to the deleted hash file, `de25-uboot.md` §3's file-table row. |
| DU2 — §7 as a build assertion | `external.mk` `MISTER_UBOOT_DE25_QSPI_AUDIT` (`UBOOT_POST_BUILD_HOOKS`, guarded on `BR2_TARGET_UBOOT_BOARD_DEFCONFIG=socfpga_agilex5`); `scripts/ci-tests.sh` "DE25-Nano — QSPI-write audit, Linux side" section | Three checks per build: the **fragment text**, the **resolved `.config`** (every §7 symbol absent or unset, `ENV_IS_IN_FAT=y`), and `strings u-boot.itb` (eleven erase/write/probe verbs, one pinned exemption). Round 1 failed verification on three counts, all fixed: the literal Done-when (`CONFIG_ENV_IS_IN_UBI=y` in the fragment) was vacuous because kconfig drops the request (`depends on MTD_UBI`/`CMD_UBI`) — hence the fragment-text check, which now fails it; the `linux_qspi_enable` carve-out was widened to "any line starting `linux_qspi_enable=`" and is now pinned to **one line, one verb, exact head**; and the `de25-boot-chain.md` §5 bullet was *not* flipped to [V] but to "partially enforced" (the board-identity assertion in the updater still has no code). Positive and negative builds are in the DU2 logs (`build-restore.log:170` PASS; `negative-test-run.log:623-630` FAILED naming both docs, `Error 1`/`Error 2`) **[V]**. |
| DU6 — TF-A tag signature | `board/mister/de25nano/patches/arm-trusted-firmware/arm-trusted-firmware.hash` header (sha256 line byte-identical) | Round 1 concluded "no reachable channel, TOFU" and cited a WKD URL whose hu-part was **wrong** (fabricated); the verifier found the key itself. Fix round: key fetched from `https://github.com/odeprez.gpg`, `git tag -v v2.15.0` → *Good signature from "Olivier Deprez <olivier.deprez@arm.com>"*, RSA-4096 `5D6F 8960 43AD EFDF 7B76 BFAA 89C0 8CFD B867 3E0C`, in both the Buildroot download cache checkout and a fresh mirror clone **[V]**; GitHub reports the tag `verified: true`. Trust anchor stated honestly: the tagger's self-published GitHub key — **not** a project keyring, keyserver or WKD hit (both keyservers re-confirmed 404; the corrected WKD URLs redirect and return nothing) — so "the `odeprez` account is the real Olivier Deprez" is **[U]**. Bonus: the hashed `-git4` tarball is the signed tag's tree bar four uninitialised `contrib/` submodule gitlinks **[V, `diff -r`]**. Doc drift owed: `de25-uboot.md` §2's TF-A row and §12's "signature is authentic **[U]**" row still say unverifiable. |

(DU3, wave B, has since landed in `de25-uboot.md` §5b: the FIT is byte-stable across clean trees
and moves only with the toolchain's `git describe` banner. Not part of this pass.)

### DU7 — the wave-2 boot-path checklist, re-run against `f4e5c924…`

**Artifact identity.** `output-de25/images/u-boot.itb` 725,568 B
`sha256 f4e5c924dc20b51b2347dfd5786f7de23613ebfd445bd80009fcb19be6b1963e`, byte-identical to
`build/uboot-2026.07/u-boot.itb`; produced by the build in the DU2 restore log (`>>> uboot 2026.07
Building` → hook PASS at `:170` → `Installing to images directory`; `.stamp_built` 13:05:44.75,
the file 13:05:44.69) **[V]**. `images/bl31.bin` 53,304 B
`sha256 2052e4c9a62c1a2a947ee20886c6419eb5f802a1338bd12e22a99c916cc0250c`, identical to the TF-A
tree's `build/agilex5/release/bl31.bin` **[V]**. Resolved config
`build/uboot-2026.07/.config` `sha256 ce84f68e…`.

| Wave-2 claim | This pass | |
|---|---|---|
| No QSPI command or driver in U-Boot proper | **Resolved `.config`:** the hook's §7 regex (`^CONFIG_(ENV_IS_IN_UBI\|…\|BLOBLIST)=`) has zero hits; `# CONFIG_CADENCE_QSPI is not set`, `# CONFIG_MTD is not set`, `# CONFIG_CMD_UBI is not set`, `# CONFIG_BLOBLIST is not set`; `ENV_IS_IN_UBI`, `CMD_SF`, `SPI_FLASH*`, `DM_SPI_FLASH`, `MTD_UBI` have no line at all; `CONFIG_ENV_IS_IN_FAT=y`, `mmc` `0:1` `uboot.env`. **Linked binary** (`nm` on the ELF's linker lists): 104 commands, none named `sf`/`ubi`/`ubifs`/`mtd`/`mtdparts`/`nand`/`rsu`; 43 DM drivers, none matching `qspi`/`spi_flash`/`mtd`/`nand`; **the only env driver is `fat`**; the only symbol containing `qspi` is `cm_get_qspi_controller_clk_hz` — a clock-manager register read that `arch_misc_init()` (`misc_soc64.c:106`) folds into the `qspi_clock` env string. `strings` of the FIT has **0** lines equal to any of those command names. `sspi` (`CMD_SPI`) is present, but the only SPI bus driver is `dw_spi` (`spi_generic_drv` on top): the Cadence controller behind the SDM has no driver in the binary to be reached through. | **[V]** |
| FIT is unsigned crc32 at the factory SPL's addresses | `dumpimage -l` (the build's own `tools/dumpimage`, 2026.07 — `host/bin/dumpimage` does not exist because the tree was rebuilt through `uboot` only): `uboot` Standalone Program, AArch64, **load `0x80200000`**, 647,448 B, crc32 `0559fc8a`; `atf` Firmware, OS ARM Trusted Firmware, **load `0x80000000`**, 53,304 B, crc32 `efc1cf2a` (`entry = <0x80000000>` in the decompiled FIT); `fdt-0` Flat Device Tree, description **`socfpga_agilex5_de25nano`**, 23,584 B, crc32 `64e75874`; default configuration **`board-0`**, `firmware = "atf"`, `loadables = "uboot"`, `fdt = "fdt-0"`, **`Sign algo: crc32:dev`, `Sign value: unavailable`**; `dtc -I dtb -O dts` → `grep -icE 'rsa\|required\|sha[0-9]'` = **0**. Every §6.2 contract term holds. **Drift from §6.1's listing:** `Created:` is now `Fri Sep  4 10:16:40 2026` (Buildroot 2026.08's epoch, not 2026.05.2's `Aug 23`) and the `uboot`/`fdt-0` payloads are 647,448/23,584 B (were 654,016/23,176) — a stale listing, not a changed contract. Address map recomputed: BL31 `0x8000_0000`–`0x8000_D038`; U-Boot `0x8020_0000`–`0x8029_E118`; FIT staging `0x8200_0000`+`0xB1240`; no overlap, `BL31_LIMIT` = staging base as before. | **[V]** |
| BL31 issues no QSPI/RSU command at boot | `bl31_platform_setup()` (`plat/intel/soc/agilex5/bl31_plat_setup.c:166-191`) is the delay timer, the GICv3 init, `mailbox_init()` (`SIP_SVC_V3`) and `mailbox_hps_stage_notify(SSBL)`. The one QSPI string in `bl31.bin` (`MBOX: 0x%x: QSPI address not 4K aligned`) is `socfpga_sip_svc.c:1242`, inside an SMC handler. `mailbox_rsu_status` is linked, but its only callers are the SMC RSU-status/DCMF handlers; `mailbox_rsu_update` runs from the PSCI reset path **only** if `intel_rsu_update_address` was set by an `RSU_UPDATE` SMC first; `ros_qspi_get_ssbl_offset` is BL2-only and no `ros_` symbol is in `bl31.elf`. | **[V]** |
| Kernel has no MTD/spi-nor/RSU driver; DTB has no flash node | **Not re-run.** `output-de25/` currently holds no `Image`, no `.dtb` and no `linux-7.x` build directory (DU1/DU2 rebuilt it through `uboot` only; `images/` is `u-boot.itb` + `bl31.bin`). Wave 2's [V] stands for the 2026-09-02 kernel; the next `make de25` should repeat the check (`board/mister/de25nano/linux.config` has not changed since wave 3, but that is a config, not a binary). | **[U]** — no kernel in the tree |
| Nothing writes anything a power cycle does not clear | The only env driver is `fat` on our SD card (`mmc 0:1`, `uboot.env`) — not flash. `objdump`: `env_save` has exactly **one** caller, `do_env_save` (the interactive `saveenv`); `env_fat_save` is reached from nowhere else. The built default env is `bootcmd=run distro_bootcmd`, `boot_targets=mmc0 `, `bootcmd_mmc0=devnum=0; run mmc_boot`; `bootcmd_qspi`/`bootcmd_nand` absent; the string `saveenv` occurs once, as the command name beside its help text. `# CONFIG_EFI_LOADER is not set` (no `ubootefi.var` on the card), `# CONFIG_BOOTCOUNT_LIMIT is not set`, `# CONFIG_ENV_OVERWRITE is not set`. Precisely: nothing writes *unless a person types `saveenv`*, and then to the card's FAT, which a re-`dd` clears. | **[V]** |

### The three additions DU7 asked for

**1. Does the DU2 hook fire on the DE25 tree and not the DE10's?** Yes, by `make` evaluation
with an **absolute** `O=` (see the finding below for why that matters), nothing built:

```
$ make O=/mnt/source/Buildroot_MiSTer/output-de25 printvars VARS='UBOOT_%_HOOKS MISTER_UBOOT_% UBOOT_KCONFIG_FRAGMENT_FILES BR2_TARGET_UBOOT_BOARD_DEFCONFIG'
BR2_TARGET_UBOOT_BOARD_DEFCONFIG="socfpga_agilex5"
MISTER_UBOOT_DE25_QSPI_AUDIT=	@set -eu; cfg='./.config'; itb='./u-boot.itb'; frags='…/board/mister/de25nano/uboot.fragment'; …
UBOOT_KCONFIG_FRAGMENT_FILES=/mnt/source/Buildroot_MiSTer/board/mister/de25nano/uboot.fragment
UBOOT_POST_BUILD_HOOKS=MISTER_UBOOT_DE25_QSPI_AUDIT
$ make O=/mnt/source/Buildroot_MiSTer/output printvars VARS='…same…'
BR2_TARGET_UBOOT_BOARD_DEFCONFIG="socfpga_de10_nano"
MISTER_UBOOT_DE10_CONFIG_AUDIT=	@set -eu; …            ← U3's hook, working tree, not the DE25 one
UBOOT_KCONFIG_FRAGMENT_FILES=/mnt/source/Buildroot_MiSTer/board/mister/de10nano/uboot.fragment
UBOOT_POST_BUILD_HOOKS=MISTER_UBOOT_DE10_CONFIG_AUDIT
```

No `MISTER_UBOOT_DE25_*` variable exists on the DE10 tree and no `MISTER_UBOOT_DE10_*` on the DE25
tree **[V]**. That the hook *executes* inside the stamp recipe, not merely that it is wired, is
the DU2 restore log (PASS line between `Building` and `Installing`), and the current `external.mk`
body is the one that ran there (`git diff HEAD -- external.mk` is a single appended hunk — the
DE10 block; the DE25 block is as committed) **[V]**.

**Finding (method, not product) — a relative `O=` evaluates an empty tree.** The wrapper
`Makefile`'s `%:` rule forwards `O=$(O)` verbatim into `make -C work/buildroot`, and Buildroot
canonicalises `O` against *its own* directory, so the documented form `make O=output-de25 …`
(`Makefile:9`, `:82`) resolves to `work/buildroot/output-de25` — which exists, is empty, and has
no `.config` (`make O=output-de25 printvars VARS=O` → `O=/mnt/source/Buildroot_MiSTer/work/buildroot/output-de25`;
`BR2_DEFCONFIG` prints nothing). Every `printvars` claim gathered with a relative `O` — the
"[V, evaluated 2026-09-14]" in `external.mk`'s DE25 comment, the DU2 verifier's DE10-inertness
line, and by the timestamps (14:18) the U3 agent's own check — was therefore **vacuous: it prints
nothing for *any* variable on either tree.** With an absolute `O` the real answer agrees on the
point that matters (no DE25 hook on the DE10), but the comment's literal text ("prints neither
`UBOOT_POST_BUILD_HOOKS` nor any `MISTER_UBOOT_*`") is now false on two counts. `make de25` and
`make all` pass an absolute `O` and are unaffected. Owed: fix the wrapper (`$(abspath $(O))`) or
the docs, and re-word that comment — outside DU7's file scope. The empty
`work/buildroot/output{,-de25}/` directories are the footprint; left in place.

**2. Is the `linux_qspi_enable` carve-out exactly one line with one verb?** Yes:
`strings images/u-boot.itb | grep -E '<the 11 verbs>'` returns **one** line (4624,
`linux_qspi_enable=if sf probe; then echo Enabling QSPI at Linux DTB...;fdt addr ${fdt_addr}; …`)
and that line contains **one** verb (`sf probe`) **[V]**. The make-expanded hook body (lifted
from `printvars`, run with `sh -c` in the real build directory — a verbatim execution, not a
replica, and not a rebuild) prints `PASS -- fragment, resolved .config and u-boot.itb all clean`;
four mutated scratch copies of the inputs each fail on the intended check: the fragment plus
`CONFIG_ENV_IS_IN_UBI=y` (the literal DU2 Done-when) fails at check 1 naming the fragment and
both docs; `.config` plus `CONFIG_CMD_SF=y` fails at check 2; the FIT plus an appended
`bootcmd_qspi=… ubi part root` fails at check 3; the FIT plus a *second* line with the exempt
head fails at check 3 (`nallowed > 1`) **[V]**. Two honest limits: the strings check is a tripwire,
not the lock — `sf` is not a command in this binary, so any such string is inert, and the lock is
check 2's proof that `CADENCE_QSPI`/`CMD_SF` are absent; and on the SPL side
`CONFIG_SPL_SPI=y`, `CONFIG_SPL_SPI_FLASH_SUPPORT=y`, `CONFIG_SPL_SPI_FLASH_TINY=y` resolve **on**
(outside the hook's `^CONFIG_` anchor by design, and contrary to the fragment's comment at
lines 127-133 that the SPL block removes the stack), but `spl/u-boot-spl` links no
`cadence_qspi`/`spi_flash` symbol and `images/` holds only `u-boot.itb` and `bl31.bin` — our SPL
ships nowhere, as §4.5 already says **[V]**. Cosmetic; noted for DU4's fragment pass.

**3. Does `scripts/ci-tests.sh`'s DE25 section behave on the real `output-de25/target`?** The
section (helpers `:141-169` + the section `:480-520`, extracted verbatim) against the real target —
a 7.7 MB skeleton from a `uboot`-only build, zero `fw_env.config`, no `fw_setenv`/`libubootenv` —
prints `PASS  DE25 rootfs: no fw_env.config shipped -- nothing to audit`. Synthetic trees: a
`/dev/mtd0` line → `FAIL … de25-boot-chain.md section 7 row 11 …` with the offending line
echoed; a FAT-path file whose only `ubi` is in a `#` comment → PASS (the comment filter works);
no tree → SKIP. `shellcheck` and `bash -n` clean **[V]**. Limit: the real target exercised only the
trivial branch; the check has not yet seen a fully populated DE25 rootfs **[U until the next
`make de25`]**.

### Verdict and drift list

No brick-class or boot-blocking finding. Every wave-2 U-Boot and BL31 claim re-verifies against
`f4e5c924…` / `2052e4c9…`; the two kernel-side legs are **[U]** for want of a kernel in the tree,
not for any contrary evidence; the DU2 hook fires where it should, executes where it should, and
its carve-out is as narrow as its comment says. One method finding (relative `O=`) invalidates the
*evidence* behind an `external.mk` comment without changing its conclusion. Documentation now
behind the artifacts, for whoever next edits each file: `de25-uboot.md` §6.1 (timestamp, two
payload sizes), §2 TF-A row and §12 TF-A row (DU6 verified the signature), §3 file table
(`uboot.hash` gone); `external.mk` DE25 comment (relative-`O` evidence; the DE10 tree now has a
hook); `docs/buildroot-config.md` §6.9; `docs/uboot-mainline-port.md` §3.6.

## Wave 5 — 2026-09-23 (pre-hardware): re-verify at 7.2.7, identity check, manual CI lane

Branch `feat/de25-prehw-verify`. Evidence is from a from-scratch `make de25` on the workstation
(24 min; logs outside the repo).

| Item | Result |
|---|---|
| `make de25` at the current pin (kernel **7.2.7**, after #203's IPv6 change) | Green. **34/34** patches in `.applied_patches_list`, no fuzz or failed hunks; 92 modules **[V]** |
| DU7's two kernel legs, [U] above for want of a kernel | Resolved `.config`: `MTD`, `SPI_CADENCE_QUADSPI`, `INTEL_STRATIX10_RSU` not set; `MTD_SPI_NOR`, `MTD_UBI` absent; no mtd/spi-nor/quadspi/rsu module. DTB: `spi@108d2000` `status = "disabled"` with no child, zero `jedec,spi-nor`/`partition` nodes; `svc` → `fpga-mgr` ← `fpga-region` wired. **[V]** — both legs closed |
| `check-sdcard-de25.sh` | All assertions pass on `sdcard-de25.img` (537,919,488 B) **[V]** |
| `ci-tests.sh` DE25 section on a *populated* rootfs | `PASS DE25 rootfs: no fw_env.config shipped` against the real 71 MB target (DU7 addition 3's [U] closed); whole suite 211/0/6 **[V]** |
| `test-initramfs.sh --board de25nano` | **8/8** on 7.2.7, with the stage-1 package built alone (the card still does not embed it, D11) **[V]** |
| FIT | `u-boot.itb` 725,560 B: uboot@`0x80200000`, atf@`0x80000000`, `fdt-0`, `board-0`, `crc32:dev`, unsigned — contract unchanged; hashes move with the toolchain banner as §5b says |
| ADR 0027 Decision 4 | **Code now exists, on the DE10 side:** `assert_board` in `install.sh` and the updater (see `downloader-contract.md` §13). It was run on the DE10 rig (7.2.6), where it reads `terasic,de10-nano`/`altr,socfpga-cyclone5`/`altr,socfpga` and accepts. The DE25 updater must carry the same block keyed on `intel,socfpga-agilex5` |
| DU7's relative-`O=` finding | Fixed in the wrapper (`override O := $(abspath $(O))`); `make O=output-de25 printvars` now evaluates the real tree |
| CI | `de25-build.yml`, `workflow_dispatch` only ([`ci.md#de25-manual-lane`](ci.md#de25-manual-lane)). D1.2 (a board parameter for `buildroot-build`) is deliberately **not** done: the manual lane does not use the action |

## Wave 6 — 2026-11-17 (pre-hardware): vendor-kernel comparison, FPGA path fixed in firmware

Working tree on `master`. A source comparison of Terasic's and Altera's kernels with mainline
7.3.4 and v7.4-rc1, TF-A v2.15.0 and U-Boot 2026.07. Record:
[`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md); decision:
[ADR 0034](decisions/0034-de25-fpga-service-path.md) (Proposed). No kernel was built and
nothing ran on hardware.

| Item | Result |
|---|---|
| Why mainline could not program the fabric | Two address-handling mismatches in BL31, independent of the SMMU **[V]** |
| TF-A patch `0002` | Added. BL31 builds for `agilex5` and `agilex`; host harness passes **[V]**; not run on hardware |
| Service node | Now `intel,agilex-svc`; kernel patch `0102` dropped. Series is 39 patches, applies with no fuzz **[V]** |
| SD | Default speed at 25 MHz in **both** U-Boot and Linux; U-Boot was reaching high-speed timing before this **[V from source]**. *2026-11-23: U-Boot now runs UHS SDR50 from #318's hardware report, Linux unchanged ([`de25-uboot.md`](de25-uboot.md) §5.1). 2026-11-24: retest 10/10 on hardware; Linux now runs SD high speed at 50 MHz ([`de25-dts-rationale.md`](de25-dts-rationale.md) §2.8).* |
| DMA coherency | `dma-coherent` removed from `mmc0` and `gmac0` for first boot |
| Kernel config | Five temporary PHY drivers added; `MEDIA_SUPPORT` contradiction removed; `STRICT_DEVMEM`, RSU and hwmon stated explicitly. 494 asked-for symbols, 0 dropped **[V]** |
| FPGA load trigger | Drafted as an external module, compile-checked, **not landed** |

**First bench session, in this order** (details and the outcome table are in
[`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §8):

| # | Where | What | Settles |
|---|---|---|---|
| T0 | U-Boot prompt | Register reads (JTAG ID, revision-A bit, SDM remap, SMMU reset state) and the SD reset-survival check | Which FPGA shape is primary; whether 7.3.4 can use the SD slot |
| T1 | U-Boot prompt | `fpga load` of a phase-2 RBF at `0x82000000` or above | Whether the SDM reaches DDR with the SMMU untouched |
| T2 | Linux | First boot: SD, Ethernet, PHY ID, `dd` round trip | The first-boot shape; which PHY driver to keep |
| T3 | Linux | A load through the patched BL31 | TF-A patch `0002` and ADR 0034 |
| T4 | Linux | Repeat loads, timing, warm reboot | Reliability |
| T5 | Linux | SMMU-on leg | Only if T0, T1 or T3 says so |

**Needed before the session:** a phase-2 RBF that matches the phase-1 image in QSPI. None is
archived, and the documents disagree on whether the factory image is HPS-first
([`de25-boot-chain.md`](de25-boot-chain.md) §7b notes).

## What to do next — 2026-08-22

D0 and D1 are done; the opening move this section used to describe has been executed. The live
work now, in the order that unblocks the most:

Waves 1 and 2 executed items 1–5 of the original list and the first three of the wave-1 list.
Remaining, in unblock order:

1. **Hardware session** on a borrowed board (QSPI at factory): factory SPL boots our FIT → serial
   login → SD under the 25 MHz cap → `dd` the card clean → lift to 50 MHz → the §2.6 fabric
   test, SMMU-off first.
   **2026-11-17:** the order is now T0–T5 (wave 6 above); the §2.6 test is superseded.
2. ~~**`scripts/test-initramfs.sh` aarch64 path** (`qemu-system-aarch64 -M virt`) and the aarch64
   initramfs itself, which the two-stage layout will need.~~ **DONE 2026-09-06** (wave 3).
   What it surfaced, and what the same PR fixed: **patch 0031 (exFAT Samsung symlinks) Oopsed
   on symlink creation on every 7.x kernel** — `page_symlink()` calls
   `a_ops->write_begin`, which 7.x exFAT (iomap) no longer has (ADR 0002 §8b). Affected the DE25
   AND the DE10's RT 7.2.3 kernel (same patch file by symlink). ~~Re-anchor 0031 for 7.x (write
   the link target without `page_symlink`), in `linux-patches-beta/` as a beta-local copy and
   pointed to from the DE25 series; the aarch64 leg's `symlink` case is the acceptance test —
   it is the ONLY place 0031-on-7.x is executed rather than compiled.~~ **DONE 2026-09-06:**
   beta-local copy, DE25 series relinked, aarch64 leg 8/8, arm compile clean on the RT config.
   ~~Remaining: the first `ln -s` on an RT-booted DE10 (32-bit 7.x is still compile-only).~~
   **2026-09-11:** executed as 32-bit ARM by `scripts/test-initramfs.sh --kernel rt` (7.2.4,
   `symlink`/`exfat`/`fsck-request` pass; the 6.18-form patch on 7.2.4 reproduces the Oops),
   after the rig, still on a pre-rewrite RT 7.2.3, panicked on the Arcade Organizer's first
   symlink (ADR 0002 §8b). Hardware boot of the fixed RT kernel still owed.
3. **Owner decisions still open**: a Renovate manager for the DE25 kernel pin; upstream
   submission of 0101/0102 *(2026-11-17: moot — `0102` is dropped and v7.4 supersedes `0101`;
   the open upstream question is now TF-A patch `0002`)*; patch 0002 (audio). Hardware is expected after the owner's vacation
   (ordered on return).
   **2026-09-14:** the DE25 U-Boot's remaining *desk* work (the §7 QSPI-audit CI check, the
   redundant custom version pin now that Buildroot 2026.08 bundles 2026.07, FIT cross-tree
   reproducibility, the TF-A signature, `docs/de25-uboot.md` §13's seven decisions) is planned
   as the DU-series in [`docs/uboot-tasks.md`](uboot-tasks.md), alongside the DE10's.
4. **Stand up D0.4** as a `/schedule` routine.

Sequencing note learned the hard way on 2026-08-21: when a research phase feeds a claim set that a
later phase must refute, run them **sequentially**, not in parallel. D0.1 was first launched with
its Q-legs and refuters concurrent; 17 of the 22 brick-risk claims turned out to be *generated by*
the Q findings, so the refuters would have attacked a claim set that no longer existed. Resequenced
and re-run, the refuters killed or amended 8. Parallelising a verify stage against the stage that
produces what it verifies is a false economy.

---

## The overview's state and open questions, as they stood before 2026-11-28

Sections 4 to 6 of [`de25-nano-overview.md`](de25-nano-overview.md) as last committed before its
rewrite, unedited. Other documents cite "overview §5.3" (programming the fabric from Linux, with
its dated answers of 2026-11-25 to 11-27): that text is here.

### Overview §4. Where things stand

| Piece | State |
|---|---|
| Toolchain, kernel, DTS, root filesystem, card image | build green from one defconfig; the DTS is documented node by node against Terasic's, Altera's, and mainline's trees ([`de25-dts-rationale.md`](de25-dts-rationale.md)) |
| U-Boot + TF-A | built from mainline, pinned by Buildroot; FIT layout matches the factory loader's contract; every flash-writing path compiled out and asserted at build time ([`de25-uboot.md`](de25-uboot.md)) |
| BL31 console | moved to the header UART (a one-line carried patch, matching what Terasic ships), so secure-firmware messages and crashes are visible at bring-up instead of going to an unwired port |
| FPGA loading from Linux | fixed in BL31 by a second carried patch so the kernel needs no DE25-specific change; built and harness-checked, not run on hardware ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md)) |
| Reproducibility | the FIT and BL31 are byte-identical across three clean builds on this machine [V]; the only difference against the incremental tree was the toolchain's git-describe banner |
| Stage-1 initramfs (two-stage card) | built for aarch64, QEMU-tested [V] |
| Hardware | none yet; first-boot serial checklist written ([`de25-sdcard.md`](de25-sdcard.md) §6, [`de25-uboot.md`](de25-uboot.md) §11) |

The pre-hardware task list and its history are [`de25-nano-tasks.md`](de25-nano-tasks.md); the
bootloader desk plan is [`uboot-tasks.md`](uboot-tasks.md) (DU-series).

---

### Overview §5. Blockers and unknowns, ranked

#### 5.1 Closed at the desk

- **"Will the factory loader reject our unsigned FIT?"** — No. Its config verifies hashes only,
  its device tree carries no signing key, and Terasic's own shipped `u-boot.itb` (extracted from
  the factory SD image) is crc32-only with no signature and the same three-image layout and load
  addresses as ours **[V, `de25-uboot.md` §12]**. This was the sharpest brick-adjacent risk on the
  list ([`de25-boot-chain.md`](de25-boot-chain.md) §7 row 6) and it is now a structural match.
- **Where the environment lives.** On the FAT partition only; the flash-resident fallback that
  mainline compiles in by default is removed and asserted absent **[V]**.
- **Console UART, memory node, SD controller node, SMMU posture** — all resolved by
  cross-checking three vendor trees ([`de25-dts-rationale.md`](de25-dts-rationale.md)).

#### 5.2 Open, needs the board (in the order the first boot will hit them)

1. **The version pairing.** Terasic ships U-Boot 2025.01 + TF-A 2.12; we ship 2026.07 + v2.15.0
   under Terasic's 2025.01 SPL. Nobody has run that combination. The SPL→BL31→U-Boot interfaces
   are stable and generic, but this is the one thing only a serial log can confirm **[U]**.
2. **SD controller timing.** We run the controller at default speed with Intel dev-kit PHY
   values; Terasic's own board support uses the same PHY values (and enables faster modes). If
   `Retrieving file: /Image` stalls, this is the first knob ([`de25-uboot.md`](de25-uboot.md) §5.1) **[U]**.
3. **DRAM size.** Declared as 1 GiB in our device tree rather than read from the loader's
   handoff, on purpose; the loader's `DDR:` lines on the console settle it **[U]**.
4. **The MAC address.** The HPS MAC is not fused and is random on every boot; first-boot
   provisioning (as the DE10 does through `u-boot.txt`) is needed before networking is
   deterministic. Learned from another DE25-Nano port **[V there, U here]**.

#### 5.3 Open, and project-shaping: programming the fabric from Linux

**Yes, the fabric can be programmed from the HPS — but not the way the DE10 does it, and the
MiSTer framework will need a new back end for it.** On the DE10, Main_MiSTer writes a
memory-mapped FPGA manager directly. On Agilex 5 there is no such device: Linux hands the
bitstream to BL31 with an SMC call, the SDM rewrites the fabric, and the only userspace entry
point is applying a device-tree overlay against an FPGA region **[V, `de25-fpga-reconfig.md`]**.
The mainline kernel has the drivers but no Agilex 5 device-tree nodes for them; ours adds them
**[V]**.

**Updated 2026-11-17.** A source comparison of Terasic's kernel with mainline found why the
mainline path could not have worked as shipped: the fault is in the firmware (BL31), which
rejects the buffer addresses a mainline kernel sends. The vendor kernel works around that in
its driver. We fix it in BL31 instead, so the kernel stays vanilla 7.3.4 with no
DE25-specific patch that anything depends on. Built and checked off the board; **not yet run
on hardware**. The full comparison is
[`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md), and the decision is
[ADR 0034](decisions/0034-de25-fpga-service-path.md).

What is known from another DE25-Nano port that runs this path on real hardware:

- **Unsigned, locally compiled bitstreams are accepted** by the factory SDM: bitstream
  authentication is not enforced on shipped boards **[V there]**. This removes the scenario where
  community cores would need a signing infrastructure.
- **A full reconfiguration takes about 3 s of SDM time, roughly 8 s end to end**, and repeated
  switching works only with settle windows before and after — discovered the hard way
  **[V there, U for us]**. MiSTer switches cores dozens of times a session, so this is the number
  to beat and the behaviour to harden ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §6).
- **Do not load cores from U-Boot.** `fpga load` from the bootloader wedged the SDM on that
  port and was retired; load from Linux **[V there]**. That stays the product rule. As a bench
  diagnostic, though, one `fpga load` at the U-Boot prompt is the first test we will run: it
  shows whether the configuration manager can read DDR without the SMMU, before Linux is
  involved ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §8).
- **A fabric-unconfigured ("HPS-first") flash image is fragile**: it produced a fatal bus error
  on warm reboots there. A flash image that configures a full design at every reset was stable.
  Our posture keeps Terasic's factory (fully configured) image in flash, which is the stable
  shape **[V there]**. *2026-11-26:* it did not reproduce on #318's HPS-first image (10 warm reboots, no
  SError), and HPS-first is now our image shape ([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) D2).

**Answered 2026-11-25 (T1 on #318): it cannot.** A full-image RBF is rejected at runtime, and an
HPS-first `core.rbf` is rejected because its HPS IO hash differs from the factory phase-1's. The
hash also changes with the Quartus version. The plan is now our own QSPI image, written once by the
first boot ([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md)). The bullet below
is kept as the question was posed.

**Answered 2026-11-26/27 (#318) for our own image:** with an HPS-first phase-1 and a `core.rbf` of
matching hash, cores load from U-Boot and from Linux: 30 loads (20, then one after each of 10 warm reboots),
none fatal. An HPS-first image configures no fabric at power-on, so U-Boot must load the boot
core. A warm reboot keeps the fabric. The factory image uses about 3.3 MiB of the flash, so a
factory fallback slot fits. Results: [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12.

What is still unknown for *our* model specifically:

- **Whether a core compiled by us can be loaded against Terasic's factory phase-1 bitstream.**
  Altera's doctrine for split configuration is that both halves come from the same compilation.
  If that holds, MiSTer-style core switching on an untouched factory flash is not possible, and
  the realistic model becomes what that other port converged on: a **one-time, bench flash of a
  MiSTer "golden" image** (menu core plus HPS handoff) over JTAG at install time — a PC step users
  do once, never an update-channel operation — after which cores switch from Linux
  ([`de25-boot-chain.md`](de25-boot-chain.md) §7 row 15, §4 posture 2) **[U]**.
- **HPS↔FPGA memory sharing.** The DE10's shared framebuffer rides bridges Linux can see and
  control; Agilex 5 exposes no bridge devices to Linux at all, and the aperture semantics for a
  MiSTer-style frame buffer are documented weakly ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §7) **[U]**.
- **Everything above the OS.** Main_MiSTer on aarch64 (or 32-bit under compat), its core-loading
  back end, the fabric-side `sys/` framework, the HDMI and SDRAM IP — none of that exists for
  this board, none of it is this repo's to build, and it gates "MiSTer parity" entirely
  ([`de25-nano-plan.md`](de25-nano-plan.md) §2, layers L0–L2). What this repo delivers first is
  the **bare developer OS** ([ADR 0027](decisions/0027-de25-nano-multi-board-readiness.md)):
  the card, the boot chain, a kernel with the reconfiguration path wired, serial, network — the
  platform someone would port the framework onto.

---

### Overview §6. What the first board session looks like

1. Write today's card, attach the serial cable, watch for the SPL's `DDR:` lines (link 2), then
   the `U-Boot 2026.07` banner (link 4 is proven the moment it prints), then extlinux loading
   `Image` (link 5), then a login prompt (link 6). Checklist: [`de25-sdcard.md`](de25-sdcard.md) §6.
2. If the kernel load stalls, lift the SD controller from default to high speed
   ([`de25-uboot.md`](de25-uboot.md) §5.1).
3. Switch the card to the two-stage exFAT layout (§3).
4. Apply a device-tree overlay carrying a bitstream and time it — the first fabric
   reconfiguration from our Linux, and the measurement the core-switching question needs
   ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §11).
5. Only then decide the golden-image question (§5.3), with numbers.

---

## How the plan evolved (moved from the subject documents, 2026-12-02)

On 2026-12-02 the subject documents were rewritten to state only current facts and the plan. The
history they carried is collected here by subject, oldest first within each subject. Section
numbers (§) refer to those documents as they stood before the rewrite. Evidence tags ([V], [U],
[S]) are as originally written. Kernel configuration and the board device tree have their own
subsections after Tasks.

### Flash image and QSPI

- **2026-08 (D0.1, [`de25-boot-chain.md`](de25-boot-chain.md)).** Policy: nothing we ship writes
  QSPI, fail-closed, and RSU does not fit. Three postures were weighed:
  1. Pin to the factory QSPI and never write it. Recommended for v1, first as "close to forced",
     amended by the refutation pass to "chosen fail-closed", with a revisit trigger if a sub-16 MB
     RSU layout is ever proven. The kernel config's RSU rationale rested on it: the seam is
     permanent, and an interrupted write is a brick with no recovery.
  2. Our own QSPI image, bench-only at first; no power-loss-safe update shown to fit.
  3. Hybrid: fall back to 2 only if the factory SPL proved incompatible.

  The DP-1 ADR at D2.7 was to record the choice.
- **2026-08, other facts of that pass.**
  - Factory image shape: the body said HPS-first (§2 step 2, §7 row 13); the other port's F2 said
    "fully configured".
  - MSEL 111: the first pass asserted it.
  - Device name: UM p.8 and the demo `flash.cdf` print A5EB013BB23BE4SR1, the BSP says
    A5EB013BB23BE4SCS (the "OPN discrepancy").
  - RSU on the kernel side: mainline `socfpga_agilex5.dtsi` (826 lines) had no `firmware { svc }`
    node, only `service_reserved: svcbuffer@0` at line 23, while `socfpga_agilex.dtsi:63-72` had
    one.
  - Q4 residual: Intel 852610 minima and the JIC non-0xFF extent proxy.
- **2026-08 plan details later dropped.**
  - The origin of the D2.2 ordering rule: vendor scripts make erase-first the path of least
    resistance (`flash_erase.bat` is `quartus_pgm -o "ri;..."`).
  - Verifying the board against the published JIC with `quartus_pgm` verify-only (`pvi` action
    letters) or an HPS-side MTD read (qspi node `socfpga_agilex5.dtsi:476-488`,
    `spi-cadence-quadspi.c:2213`, SoCDK DTS `:68-97`).
  - The demo-batch row-13 `flash.cdf` contents
    (`ActionCode(Cfg) Device PartName(A5EB013BB23BE4SR1) ... SEC_Device(MT25QU128)`).
  - "Do not write hash-pinned in DE25 release docs until a verify or readback succeeds on
    hardware."
  - An optional question for Terasic about microSD routing and MSEL values beyond 001/111.
  - The "Revisit trigger for the DP-1 ADR".
- **2026-09-14 (DU2).** Half of the "no release writes QSPI" rule became code: `external.mk`
  `MISTER_UBOOT_DE25_QSPI_AUDIT` and the ci-tests `fw_env.config` check.
- **2026-09-23.** The board-identity assertion was implemented for the DE10 installer and updater
  (`lint.yml` runs its test on every PR). ADR 0027 Decision 4 had no implementation before that.
- **2026-11-17.** The RSU caveat was out of date: mainline's dtsi has shipped the service node
  since 7.x, our board DTS makes it bind, and the service driver creates the `stratix10-rsu`
  device at probe (7.3.4 `stratix10-svc.c:2099`). Only `# CONFIG_INTEL_STRATIX10_RSU is not set`
  keeps RSU out. The kernel-config doc had said that not shipping the driver was stronger than
  relying on there being no `intel,stratix10-rsu` node; there is no such node and none is needed,
  so Kconfig is the only gate. The same day the reconfiguration doc added row 17: run
  `quartus_pfg -i` on the factory JIC (nobody had yet).
- **2026-11-25 (ADR 0035).** T1 on #318 found that no core loads against the factory flash, which
  invalidated posture 1. Posture 2 became the plan: exactly one thing writes QSPI, the first-boot
  installer, once, with a read-back verify. Row 17 was answered: `quartus_pfg -i` on the factory
  JIC prints a hash for an HPS-first image, and no matching RBF exists. Bench gates were set
  (see Tasks, D2.10).
- **2026-11-26 (#318).** `quartus_pfg -i` reads `HPS_AFTER_INIT_DONE` and `-o hps=1` refuses it,
  so the factory image is FPGA-first; the 2026-11-17 "nobody has run it" note closed. The OPN
  question was answered for one board. B0 (a)-(c) and B2 passed; D2 = HPS-first (ADR 0035 §5).
- **2026-11-27.** "RSU does not fit" was superseded: the factory image occupies about 3.3 MiB, so
  a fallback slot fits by size (gate B5).
- **2026-11-28.** The factory layout is standard, not RSU, so RSU cannot protect the converting
  write (ADR 0035 D6). The card doc still said "nothing on this card references QSPI", with the
  checker's grep of `extlinux.conf` as the only automated enforcement, and a dated note that the
  one planned write (ADR 0035 D4) was not implemented yet. Tasks rule 5 (2026-11-28): QSPI writes
  run first on the owner's board after the recovery drill.
- **2026-12-01.** The first-boot write became the rule (ADR 0035 D4). The flash path is
  `sdmflash` through the SDM, not a Linux-side handover, which superseded gate B3 and its three
  disagreeing accounts of the `QSPI_OPEN` handover. The owner chose Altera's stock 26.3
  `ghrd.hps.jic` over merging our own SPL; `package/de25-qspi-image`
  (`BR2_PACKAGE_DE25_QSPI_IMAGE`) is on in the defconfig by owner decision. The card ships
  `de25-qspi/flash.scr`. Also found on #318 that day:
  - Programmer version matters: a flash with 26.3.0 left 25.1.1 cores refused (0xf0010056);
    flashing with 25.1.1 fixed it. The factory 25.1.1 firmware refuses 26.3 cores.
  - MSEL: #318's two JTAG flashes used 001 and did not record it at first; both worked at 001 on
    one board; 111 was not tried. The GSG restore names no MSEL change.
- **2026-12-02.** B6 (our own SPL) deferred, since Altera's SPL ships. The kernel-config RSU text
  now follows the ADR 0035 path: U-Boot writes QSPI once on first boot, and Linux never does.

### Boot chain and boot core

- **Sources, retrieved 2026-08-19 and 2026-08-21.** UM rev. 2025-09-05 (51 pp.), GHRD rel-25.1,
  RB-boot, T-res (Terasic's build record of the BSP), T-guide (community, not Terasic; its FSBL
  claim superseded by inspecting RP-A), RSU-ex, mainline U-Boot, the local kernel tree
  linux-6.18.44, Intel 813773 (TOC only). RP-A is 183,940,156 B; the copy in the session
  scratchpad was then the project's only one. Terasic's fork tags: `de25_nano_revA_v1.0`.
  terasic.com.tw was TLS-unreachable on the refutation pass, so the download list was
  re-verified via the dl2.terasic.com index. Dead ends: Intel 813762/813763, 814346/786901 and
  852610, all 403. First-pass Intel-boot (813762) and Intel-cfg (667140, 704696) citations were
  kept only where a second source carried the claim. The SDM-internal boot sequence stayed [U]
  because 813762 is unobtainable.
- **2026-08-21 (D0.1).** Desk research of the boot chain: a synthesis pass, then an adversarial
  refutation pass with three lenses (mechanism, guards, severity/completeness). No hardware
  touched. The six §8 questions were each resolved to [V] or parked with a named blocker and an
  inheriting task; the accept-criterion table (§8.7) listed each Q's outcome, blocker and
  inheriting task (D2.1, D2.2). The Q4 and Q6 research legs returned placeholder content and
  were discarded; those answers were sourced independently.
- **Refutation record (2026-08-21, §9).** 21 claims, three lenses. AMEND = majority refuted; OPEN
  CONCERN = exactly one refuter; STANDS otherwise.
  - Amended:
    - no-System-CD: the name survives in GSG/UM and denotes the Resource Package.
    - no-QSPI-hash: the factory JIC is published (`golden_top_hps.jic` sha256 `e3d20c2d...`,
      16,777,447 B; non-0xFF content 3,007,196 B = 2.87 MiB; `golden_top_hps.sof` 1,474,367 B).
    - four-term contract: term 1 cited the wrong Kconfig symbol. `ENV_FAT_DEVICE_AND_PART` is the
      env file's location; the SPL partition is `SYS_MMCSD_FS_BOOT_PARTITION`. The env location
      was split out as a fifth term.
    - RSU kernel side exists: line range corrected to `stratix10-svc-client.h:153-159`, not
      152-156; not "geometry only".
    - unbrickable-conditional: Terasic publishes the image and the GSG documents the restore.
    - row 3: the `dd` leg is SD-only; mmcblk and the QSPI controller are separate (strand-class).
    - row 7: premise false.
    - row 8: "none demonstrated or documented", not "none fits".
    - posture-1-forced: became "chosen fail-closed".
  - Citation defects fixed: `stratix10-svc.c:172-191` for COMMAND_RECONFIG (actually
    `svc_pa_to_va()`); `stratix10-svc-client.h:152-156` for COMMAND_RSU_* (actually 153-159);
    `stratix10-soc.c:186-196` (the COMMAND_RECONFIG send is `:195`). One Q5 source, an Intel PDF
    cited as sections 14.3.3.3-14.3.3.5 under a mismatched document number, could not be
    re-retrieved; its numbers were dropped and its claim carried as [U].
  - Open concerns (one refuter each): §5 no-release-writes-QSPI (Guards; partly resolved
    2026-09-14, identity half 2026-09-23 on the DE10 side); row 2 (Guards; overstated,
    strand-class; no test matrix exists); row 4 (Guards; "switches stay at default" appeared in no
    user doc); row 6 (Severity; tests negative).
  - Stood: §5 seam-exists; DDR-not-ours; RSU-does-not-fit at reference sizing; RSU-residual;
    rows 1, 5, 5-residual, 9; FSBL-is-SPL.
  - Not challenged: §1-§3 and §8 prose; rows 10-16 (the refuters' own missing-vector findings);
    row 12's UBI auto-format mechanism [U] and row 15's same-compilation doctrine [U]; everything
    sourced from terasic.com.tw; every Intel-document claim; everything on hardware (no board was
    touched in August).
  - Corrections owed to sibling docs (§10): [`de25-nano-plan.md`](de25-nano-plan.md) §1 listed
    ATF BL2 as the FSBL (it is U-Boot SPL; corrected 2026-11-28); the DP-3 caveat hardens; the
    DP-1 ADR must record posture 1 as chosen fail-closed with a sub-16 MB RSU layout as the
    revisit trigger; ADR 0027 Decision 4's identity assertion needed an implementation task (done
    for the DE10 2026-09-23).
- **Rows 5 and 12 (2026-08).** Which of fat/ubi is priority 0 is set by linker-list ordering;
  RB-boot's log shows FAT first in practice ([V] empirically, [U] as a read-the-linker-script
  claim). The SoCDK DTS defines a partition labelled `root` (`socfpga_agilex5_socdk.dts:91-93`),
  matching `ENV_UBI_PART="root"`.
- **Q3 residual blockers (2026-08).** Whether Terasic's SPL came from mainline or their fork
  (closed for the published build: no signature node); the baked `spl-boot-order` (closed);
  `board_fit_config_name_match()` (`board/socfpga/socfpga.c` 404'd over the web; still unread).
- **2026-09-14.** FIT acceptance closed by reference ([`de25-uboot.md`](de25-uboot.md) §12).
- **2026-11-17.** The public DE25 port (Terasic 6.12.11 vendor kernel) agrees with F5 and adds an
  SMMU command-queue stop after a full fabric load. BL31 then carried two local patches (UART1
  console, FPGA-config address handling); the 2026-12-02 text names TF-A patch 0002 (FPGA service
  path).
- **2026-11-24 (D2.9, operator spec).** U-Boot was to load a boot core:
  1. the DE25 U-Boot default env gains a `core=`/`fpgaload` pair like
     `board/mister/de10nano/uboot.env:89-92` (load mmc plus `fpga load` of a phase-2 Menu
     `*.core.rbf` from FAT; no bridge enable and no Cyclone V pokes, since TF-A owns the bridges);
  2. a phase-1/phase-2 hash or version check before `fpga load`;
  3. a failed load still boots Linux, with the fabric empty;
  4. a release artifact ships the matched pair (Menu `core.rbf` plus the phase-1 `.jic`/`.rpd`
     from the same Quartus compile), written once by the first-boot installer (ADR 0035 D4; JTAG
     fallback);
  5. ItsAlive runs after U-Boot's load, as on the DE10;
  6. (added 2026-11-30) after a successful `fpga load`, append `de25.boot_core=<sha256 of
     core.rbf>` to bootargs, never on failure (ADR 0036 §7).
- **2026-11-24 to 2026-11-27 (#318).** The bench produced the boot-chain §0 answers: the factory
  SPL loads our `u-boot.itb` 10/10, the factory flash layout, and warm reset keeps the fabric.
  Q5 (warm reboot), PARKED since August, was answered 2026-11-27.
- **2026-11-26 (#318).** U-Boot's `fpga load` (F1) and the HPS-first warm-reboot SError (F2) did
  not reproduce on #318's HPS-first image. F6 was not tested.
- **2026-11-27.** D2.9 item 1 became mandatory: an HPS-first image configures no fabric at
  power-on, and U-Boot `fpga load` is proven (#318 T1). A warm reboot keeps the loaded fabric, so
  the guard must cover a running core.
- **2026-11-28.** A "§0 measured" table was added on top of the unchanged 2026-08 body, with the
  rule "where §0 and the body disagree, §0 is right". ADR 0035 planned U-Boot loading a boot core
  (D2).
- **2026-12-02.** The boot-chain rewrite folded §0 into the body and says F6 "not seen". D2.9 as
  built: the kernel argument is `loaded`, not the SHA-256, and Main checks against `menu.json`.
  Item 5 was dropped: ItsAlive is not used for DE25 boot or install pictures.

### Base design and generations

- **First base recipe (de25-quartus).** The first base recipe was built on Terasic's GHRD with
  `alterafpga/quartus-pro:25.3.1-patch1.02-agilex5` (Pro 25.3.1 Build 100, patch 1.02, from
  Altera on Docker Hub, 17.5 GB). That recipe and container were later retired.
- **2026-11-28 (ADR 0036 D2).** D2.13 was added: build the base pair (phase-1 `.jic`, boot
  `core.rbf`) from `fpga/de25-base/` and Altera's baseline. The second review of
  `fpga/de25-base/` (2026-11-28, fixes in `c1d4e84`) left a table of open items; it is kept as
  open items on the scan-out contract. The bench order noted that in that design the bridge
  clock's PLL is held in reset by nINIT_DONE (`src/clocks_and_resets.sv`); with the HDL retired
  this stays [U] for Altera's baseline. #318's clean reads at 0x2000_0000 were on Terasic's GHRD,
  whose reset structure we have not seen.
- **2026-12-02.** `fpga/de25-base/` was retired (see
  [`de25-base-image.md`](de25-base-image.md)). Phase-1 is Altera's stock `.jic`; the boot core is
  the Menu core, built in its own repo. `quartus-image.sh`, `quartus-run.sh` and the SHA-1 list
  left with it and can be recovered from commit `1487d75`. ADR 0035 had already retired the base
  image's own splash.

### Fabric interface and video

- **2026-08-21 (D0.2, [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md)).** Desk research with no
  hardware, passed by two refuters; the DP-9 verdict and the UX conclusion survived, amended.
  - Headline: mechanism sound, latency unmeasured, authentication open and possibly fatal,
    repeated configuration suspect. UX: "low-to-moderate confidence, parity with the DE10, not
    imperceptibility".
  - Four risks, in order: VAB authentication; repeated reconfiguration (*AXE5*); Agilex 5 absent
    from 6.18.44 but in the upstream *A5-series*; no overlay loader in mainline.
  - Estimate for the reconfiguration transaction: ~10 ms to ~1 s with a multi-second tail, "low
    confidence"; never measured, later replaced by the 2.1 s bench figure. Old §6.1 rows: (1)
    config time = bitstream ÷ (config clock × bus width), ~250 MHz clock [U, doc 683673 returned
    403]; (2) the Agilex 5 datasheet "Configuration Bit Stream Sizes" A5EB013 row unread [U];
    (6) *RB-A7* and the *A5-overlay* recipe set `config-complete-timeout-us = 30000000`. §6.2
    table: storage read of 1-4 MB 50-500 ms; `request_firmware` plus copy under 50 ms; SDM fabric
    write 2-300 ms, or at least 1 s in 1 s steps; overlay apply/remove unmeasured. Raw
    arithmetic: 2.5 MB at 250 MHz × 4-8 lanes gives 2-5 ms. Row 4a was added by the refutation
    pass because the draft cited *AXE5* only for its favourable timing; the sentence "nothing in
    the evidence puts it above one second" was refuted on its own citations and deleted. The
    "real risk" was overlay apply/remove cost, with no mainline precedent at MiSTer's cycle
    frequency; the bench has not tested the overlay path, and the module path is unaffected.
  - §3: the 6.18.44 analysis. Leg 2 read the shared 6.18.44 binding enum as intent to cover
    Agilex 5; that was unsupported and demoted to [U], and the *A5-series* later supported the
    same conclusion from a source that says it. *A5-series* consequence 2, the
    `iommus = <&smmu 10>` question for 6.18.44 (no smmu node), was resolved on 7.2: the node
    exists and the board file disables it. §3.2: legs 1 and 2 conflicted over the configfs
    workflow; for the bare developer OS (ADR 0027 D6) option (c) alone sufficed, and core
    switching needed (a) or (b).
  - §4: the 6.18-era DTS listing authored the whole `svc` node, with [U] on the gen-1 string and a
    two-string `compatible` commented "upstream will prefer". §4.1 recommended adding the
    `OF_OVERLAY` check to `scripts/check-kernel-defconfig-sync.sh` when D1.2 parameterised it.
    §4.2 said the svc node needs `compatible = "intel,agilex-svc"` authored; that is true only on
    a 6.18 base where the whole subtree is authored, since on 7.x it is inherited. §4.3: the
    benign race was corrected from "will fail" to "will almost always fail"; a one-line experiment
    for D2.5, to run more than once.
  - §5.2 authentication: the evidence was "very likely permissive out of the box", to be settled
    before hardware money was spent or in the first hour of D2.5.
  - §7.3 framed a port of `MiSTer_fb` as needing four things "not this repo's to decide", with the
    framebuffer window address pending a GHRD; LPDDR4B would force the HPS to read through H2F,
    which is structurally worse. §7.4 closed DP-10: the transmitter is fabric-owned and not a
    2.0-class part, so "if HDMI 2.0 is HPS-reachable" was a wrong premise. DP-10 stays tabled
    with its question closed, and plan §6's "[U, D0.1]" tag can be retired. "HDMI 2.0" came from
    the *UM*'s marketing line.
  - §8, DP-9 verdict: confirmed on the decision, refuted on the rationale, scope narrowed. Claim A
    (fpga-region is the proper reconfiguration architecture) CONFIRMED. Claim B (fpga-region
    stands "in place of" `0043`-`0045`) REFUTED: the overlay notifier fires only on PRE_APPLY and
    POST_REMOVE. All four legs agreed and both refuters upheld it. "Confirming DP-9 because it
    was written down would have been the failure mode here." Not done by D0.2: the DP-9 wording
    in [`de25-nano-plan.md`](de25-nano-plan.md) §6, plus a new DP for the runtime signalling,
    aperture and coherency contract (called a blocking follow-up, gated on an L0 aarch64 HAL and
    a GHRD; candidates: (a) a doorbell-style UIO binding again, (b) per-core DT fragments shipped
    with each `.rbf`, (c) a native Intel binding). Patch `0045`'s throughput floor is about
    100 MB/s write and 54 MB/s read on Cyclone V; it was not ported then for lack of a GHRD and
    is now in `board/mister/de25nano/linux-patches/`.
  - §9, where the legs disagreed: userspace overlay loading (leg 2: configfs is the practical
    flow; leg 1: `of_overlay_fdt_apply` has no generic caller; both right about their object);
    `intel,agilex-soc-fpga-mgr` on Agilex 5 (leg 2 demoted to [U], later supported by the
    *A5-series*); Agilex 5 H2F/LWH2F windows (leg 4's [V] from search snippets demoted to [U]: the
    TRM was never read); DP-9's proviso (legs 1 and 4 "met only for loading", legs 2 and 3 "met,
    doorbell purpose unaddressed"; resolved as the split verdict).
  - §10, refutation lenses: (1) evidence chain, re-opening every cited file at every line; (2) UX
    viability, adversarial. Neither conclusion was overturned. Line fixes: `fpga_bridges_disable`
    at `fpga-bridge.c:190` (was 181); `fpga_image_info_alloc`'s `devm_kzalloc` at
    `fpga-mgr.c:115`; the svc compatible table at `:1133-1136`; the manager match table to
    `:452`; `CONFIG_FPGA` as a `menuconfig` at `Kconfig:6`. No fabricated citation. Eleven
    corrections: (1) *AXE5* is adverse evidence; (2) delete "nothing puts it above one second";
    (3) scope "only mainline path" to this manager, citing `dfl-fme-pr.c:146`; (4) drop "HDMI
    2.0" for the ADV7513; (5) "will fail" became "will almost always fail"; (6) the `MiSTer_fb`
    port-cost [V] restated as inference; (7) "very unlikely to be perceived" replaced by parity
    with the DE10, with the DE10 baseline flagged unmeasured; (8) the two *UM*-verified
    peripheral facts (USB OTG is HPS-side, HDMI is fabric-side); (9) both
    `of_overlay_fdt_apply()` callers apply and remove once per device lifetime (refining the
    refuter's "never remove"); (10) scope *AXE5* to the SDM-write phase; (11) "no parsing or
    validation work", not "no per-core kernel work". Not applied: the plan §6 edit (out of
    scope, carried as an action item). Weakest links afterwards: *AXE5* not re-fetchable;
    *A5-overlay* at snippet grade yet doing real work in §3.2 and §4.2; every Intel-document claim
    unread.
  - §11 row 6: the configfs patch was to be classified against
    [`patch-provenance.md`](patch-provenance.md); its origin is the 2014 Antoniou series, and the
    shipping form was never located. Row 7: the A5EB013 `core.rbf` size and SDM config clock were
    to come from building a GHRD core.
- **2026-11-17.** BL31 (TF-A v2.15.0) was read; "What BL31 does with those addresses" went into
  §2.5. §3.1 gained a 7.3.4 vs v7.4-rc1 table, keeping the 6.18.44 analysis as written (7.3.4
  lacked `intel,agilex5-svc` in the service match table); §4.1 and §4.2 gained "as shipped"
  notes. The §4 [U] on the gen-1 string was answered in part on 7.3.4: the string changes
  nothing in the driver and is correct for our BL31's physical-address contract. §5.2 gained
  "authentication does not depend on the path"; port reports said unsigned cores load on shipped
  boards (boot-chain §7b F5). Tests T0 and T1 of
  [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §8 (register state, a U-Boot
  prompt load) were to run first, because they decide whether the Linux steps work with the SMMU
  off. The plan had assumed an overlay loader: apply and remove 20 times with an LWH2F read after
  each, check that an overlay with no timeout fails, a truncated RBF is diagnosable and a second
  overlay is refused, run the unsigned-core test "FIRST, it is binary" (step 5), and a DE10
  control run. The preferred trigger became a direct `fpga_mgr_load()` module
  ([`de25-implementation-path.md`](de25-implementation-path.md) §7). §11 row annotations: row 2,
  the binding settled from source, BL31's address handling blocking function on stock firmware,
  hardware run = T3; row 6, a board module calling `fpga_mgr_load()` drafted but not landed;
  row 14, the binding requires `iommus` only for `intel,agilex5-svc`, which we inherit, inert
  with the SMMU disabled; row 16 (new), silicon revision, the revision-A scratch bit, the SDM
  remap registers and the SMMU reset state, read by T0 as the first bench session.
- **2026-11-24 (card and DTS).** The image laid out LPDDR4 as the third-party DE25 port does, so
  its MENU fabric and its Main build could be tried on this card. That port's own boot service
  (`mister-fb`) waited for its MENU fabric and wrote `0x9E00_0000`, the scaler scratch base, into
  the fbcfg mailbox; until then ascal is gated and its Main falls back to the Cyclone V scaler
  constant. This image had no such service, so it was done by hand with `devmem` (lines in
  [`de25-sdcard.md`](de25-sdcard.md)), and a boot service would have needed a DE25-only overlay.
  The port also loads `stratix10_rsu` for core switching. Every window its Main maps through
  `/dev/mem` is above `mem=` and `no-map`, which `CONFIG_STRICT_DEVMEM=y` needs. The kernel-config
  doc had left `STRICT_DEVMEM` to "the Main_MiSTer port", since the image then shipped no MiSTer
  binaries.
- **2026-11-26/27 (#318).** The bench answered §1's four risks (§12 added). 30 loads on the
  HPS-first image; the stale §6.1 row 4a hang did not reproduce. Option (b) of §3.2 was proven by
  #318's bench module (32 cores). The authentication question (§5.2) was answered. Row 7:
  `core.rbf` is 1,581,056 B. T1 and T3 passed.
- **2026-11-27.** `package/de25-fpga-load` was packaged: no build warnings, `checkpatch --strict`
  clean. Its source was Appendix A of de25-vendor-kernel-delta.md.
- **2026-11-28 ([`de25-fabric-interface.md`](de25-fabric-interface.md)).** Hash test 1 passed at
  the desk; hash test 2 "not run". The owner set the video contract (ADR 0036 §5 item 1): one
  scan-out block at LW 0x1_2000 in every core with video; the public DE25 port's fbcfg word (LW
  0x1_0200) not adopted. The LW map for a host program's shell was "agreed ... from its design,
  not yet compiled". The scan-out register map came from our first RTL of the block, simulated
  only. The loader was tagged "[S: built, not yet run on a board]", cited at
  `package/de25-fpga-load/src/de25-fpga-load.c` (§3); §4's quiesce rule referred to "the base
  design's framebuffer"; §7 described the first-boot installer as "the one planned writer"
  running on a factory board. The reconfiguration doc's status banner was updated.
- **2026-11-30.** Hash test 2 partly passed: a framework core keeps the hash.
- **Before 2026-12-01.** The refused-load hang was seen after a 26.3.0 Programmer reflash.
- **2026-12-01.** `de25-fpga-load` passed #318's bench (closing "the loader" as item 1 of "What
  this leaves for core switching"), and the SDM firmware refusal was recorded (row 13). Refined:
  the `hdskack` message appears only on the first load after a warm reset.
- **2026-12-02.** The `fpga/de25-base` RTL was retired, and the scan-out register map moved to
  [`de25-fabric-interface.md`](de25-fabric-interface.md) §6 (it had been described in
  de25-uboot.md §15 against that HDL). §4's quiesce rule now names the scan-out block; §7 now
  says the flash write is U-Boot's `sdmflash` on the card's first boot.

### Card and installer

- **2026-09-03 (ADR 0029 D11).** The DE10's two-stage layout was chosen as the target; the interim
  card was to stay "until a board has booted it".
- **Until 2026-11-24, the two-partition developer card.** p1 FAT32 (`0x0c`, 256 MiB) plus p2 =
  `rootfs.ext4` written verbatim and mounted directly (`root=/dev/mmcblk0p2 rw`, no `loop=`), with
  no initramfs and no installer. It kept the first hardware contact small, and it was the card
  the tester booted 10/10 (#318). Section 2 of [`de25-sdcard.md`](de25-sdcard.md) was "History:
  the interim developer card"; ADR 0029:332 still points at "§2" for the switch. The "missing
  `u-boot.itb`" section said that until D2.2 landed `BR2_TARGET_UBOOT` +
  `BR2_TARGET_ARM_TRUSTED_FIRMWARE` there was no FIT in `output-de25/images/`.
- **Checker history.** A review found the checker passing cards that could not boot. It treated
  extra p1 files as informational, so a `/boot.scr` carrying a flash-erase rode along. It never
  opened `u-boot.itb`, so 4 KiB of `/dev/urandom` under that name passed, as did a FIT re-signed
  `sha256,rsa2048` with `required = "conf"` that the keyless factory SPL would refuse on every
  boot. Two checks were added. The p1 sizing note said the slack was for "a `core.rbf`, a
  `uboot.env` and any future boot-time fabric bitstream". §9 rows struck: "U-Boot's extlinux
  search path" (settled from `u-boot-initial-env` of the shipped build) and "a `uboot.env` on p1
  is needed" (settled "no", [`de25-uboot.md`](de25-uboot.md) §10; the checker's allow-list now
  rejects it).
- **2026-11-24.** The two-stage layout was written and replaced the developer card before the
  first `de25-*` pre-release, so no published card uses a layout users would have to discard.
  p1's type became `0x1c` (hidden). The kernel append line later gained `loop=`, `mem=479M`, the
  UIO of_id and `${de25_boot}`. A note said that if the factory SPL rejected `0x1c`, the fix was
  one byte (`partition-type = 0xc` in `genimage-sdcard.cfg` and `BOOT_PART_TYPE` in the
  checker). Until 2026-11-26 checklist row 2 and the §9 table called the MBR and `0x1c`
  acceptance "never tested on hardware by anyone" (D0.1 Q3).
- **2026-11-26.** The two-stage card booted on the tester's board on the untouched factory flash:
  the factory SPL accepts the hidden `0x1c` p1, the installer runs once, and the board reboots
  from exFAT (ADR 0035 §5, gate B0 a-c). Old status paragraph: "D2.4's card half. The
  two-partition developer card (p1 FAT32, p2 ext4) booted on a tester's board 10/10 on 2026-11-24
  (issue #318). The layout below replaced it on 2026-11-24 and booted on that board on
  2026-11-26."
- **2026-11-28, checklist row 3.** The row first said no `NOTICE: BL31:` lines were expected,
  because TF-A's Agilex 5 platform prints on UART0. Corrected: TF-A patch 0001 routes BL31's
  console to uart1, so the lines are expected and their absence is a finding.
- **2026-11-28 ([`user/de25-recovery.md`](user/de25-recovery.md)).** First written as "Draft,
  2026-11-28". The MiSTer image was described only as "the version on its release page".
- **2026-12-01 ([`user/de25-first-boot.md`](user/de25-first-boot.md)).** Banner "Draft, updated
  2026-12-01": cards built from master since then write the flash on first boot, and that step
  had not yet run on a board. Earlier text claimed the flash would hold "MiSTer's start-up image"
  (it is Altera's stock 26.3 DE25-Nano image), and that the screen is dark because "the factory
  image cannot drive HDMI" (the flash step simply runs before Linux). The LED row said "on, then
  blinking" during the flash step, and the "every later start" row named a "MiSTer Kun 'starting
  up' picture". Its README.txt section was a "Proposed for the release that writes the flash"
  text, with a longer warning, placeholders for recovery and release URLs, and a statement that
  Terasic demo cards may not boot, noting that "today's cards carry a shorter text".
- **2026-12-02.** The README.txt shipped by `board/mister/de25nano/post-image.sh` carries the LED
  patterns and skip instructions, so that proposal was dropped. The recovery guide's status line
  became "Status as of 2026-12-02" and names Altera's 26.3 `ghrd.hps.jic` (ADR 0035,
  `package/de25-qspi-image`).

### U-Boot

From [`de25-uboot.md`](de25-uboot.md).

- **2026-09-02, "Status as written".** Built and shape-verified; "never run on hardware"; every
  claim tagged [V]/[U]; "Nothing here has touched a DE25-Nano". This was D2.4's buildable half
  ("What to do next" item 1 above) and closed implementation-path §8 Q6 in the negative. The
  title said "the config that makes a QSPI write impossible", which stayed this build's property
  until 2026-12-01.
- **2026-09-02 build record (§5b, §6).**
  - Artifacts: `u-boot.itb` 728,168 B sha256 `49f1c7dd…`; `bl31.bin` 53,304 B sha256
    `863073b2…`; `Image` 20,711,432 B, Linux 7.2.2; DTB 17,138 B; `rootfs.ext4` → `rootfs.ext2`
    256 MiB. FIT `Created: Sun Aug 23 16:00:00 2026`. §6.1 listing: uboot 654,016 B crc
    `1806e9a2`, atf 53,304 B crc `690a1fc1`, fdt-0 23,176 B crc `89c5e5a4`. §6.3: atf 53,304 B
    (0xD038), uboot 650,048 B (0x9EB40), FIT 728,168 B (0xB1C68).
  - Earlier sizes: 731,728 B before the review fixes, 728,176 B after `CONFIG_BLOBLIST` came out
    and the mmc node grew. What changed between the two passes was not re-derived [U].
  - Byte stability: repeated `make de25` runs hours apart gave identical artifacts, twice in the
    wave-2 tree (728,176 B) and twice in a clean tree after `distclean` including
    `uboot-dirclean` (728,168 B).
  - Housekeeping: `images/socfpga_agilex5_socdk.dtb` was a stale leftover from before D2.3 (when
    the defconfig still pointed at mainline's socdk placeholder), and the Makefile's `*.dtb` glob
    printed it as current. Deleted.
  - §12b: the same pass landed the DE25 kernel-config switch in
    `configs/mister_de25nano_defconfig` (`BR2_LINUX_KERNEL_USE_CUSTOM_CONFIG=y`,
    `board/mister/de25nano/linux.config`, `board/mister/common/linux-mister.fragment`), because
    the kernel track had left the shared defconfig alone; `board/mister/de25nano/linux.fragment`
    was `git rm`'d in the same commit.
- **2026-09-02 document text.**
  - §3: the defconfig stanza row listed only ATF/U-Boot/host-tools; the file table did not list
    patch 0003, the scripts, the QSPI image package or the audit ("Doc drift still owed").
  - §4.4 was headed "a coupling no earlier document names" ("New finding, and it is
    load-bearing"); §4.4b "…which removes a latent overlap" ("Checked, not assumed [V]"). The
    `BLOBLIST_ADDR=0x72000` that §4.4 guessed was later confirmed from the factory SPL's public
    branch config. §4.5, "§8 Q6, answered", quoted implementation-path §6.1's reasoning that
    `# CONFIG_SPL is not set` would "genuinely eliminate SPL compilation" ([U]) before showing it
    does not work. §4.6: "§8 Q7's p2-filesystem decision is now free of any U-Boot change"; the
    reference board hand-rolled libexfat because its 2025.01 base predates `fs/exfat`.
  - §7: measured against boot-chain §7 rows 1, 5, 10, 11, 12 ("the task's checklist"). The
    `linux_qspi_enable` row carried "Correction to an earlier draft of this table, which said
    'nothing invokes it'"; the `MTD` row said "Needed the §8 patch". Third lock: "Nothing in this
    build ships `fw_setenv` (the defconfig has no packages at all), but that is an accident of
    scope, not a guard"; §5's release-blocking CI check was unimplemented.
  - §9 flow: "factory U-Boot SPL (Terasic, U-Boot 2025.01)", "BL31 (TF-A v2.15.0)", Linux with
    `root=/dev/mmcblk0p2 loop=…` and no preboot. §9.2 was headed "D2.4's other half —
    confirmations for that track". §10: "which is §7 row 5's assertion, satisfied without
    shipping anything".
  - §11: rows said "hand-off to Linux 7.2.2". The BL31-banner row said absence was not failure:
    TF-A's Agilex 5 platform registered its console at `PLAT_INTEL_UART_BASE` =
    `PLAT_UART0_BASE = 0x10C02000` (`platform_def.h:156`, `socfpga_plat_def.h:154`,
    `bl31_plat_setup.c:61`), uart0, not the header UART at `0x10C02100`; the U-Boot banner was
    the proof BL31 ran, and for BL31's own output use uart0 on the HPS header pins or re-point
    `PLAT_INTEL_UART_BASE`.
  - §12 ledger: "U-Boot 2026.07 + TF-A v2.15.0 boot this board under the factory SPL" was [U],
    needing hardware; narrowed 2026-09-14: the SPL→BL31→BL33 interfaces are the generic
    FIT/`bl_params` ones, so it is a compatibility question, not a contract question. "The SD
    controller works with our conservative `&mmc` block" and "U-Boot's SD access uses socdk's
    silicon-validated Agilex 5 PHY timings, at default speed only" were [U].
  - §13 raised owner decisions 1-7 with "Recommendation" text.
- **Before 2026-09-14.** U-Boot was pinned by hand to 2026.07 because Buildroot 2026.05.2 shipped
  2026.04; `boot/uboot/uboot.hash` covered only 2026.04, so 2026.07 failed
  `BR2_DOWNLOAD_FORCE_CHECK_HASHES` with exit 3. TF-A was pinned to v2.15.0 because Buildroot
  2026.05.2 topped out at v2.12. Its hash provenance was "TOFU, honestly labelled": annotated tag
  `v2.15.0` (object `9ad327a8…`) → commit `da738d5eae93af342fdc4995dd3c05acb4c9d757`, confirmed
  from a second independent clone; the tag was PGP-signed (RSA `5D6F8960…`, Olivier Deprez/Arm)
  but the key was on neither keys.openpgp.org nor keyserver.ubuntu.com (both 404, 2026-09-02),
  so it was unverifiable [V that it was unverifiable].
- **2026-09-14.**
  - DU1: switched to `BR2_TARGET_UBOOT_LATEST_VERSION=y`. Buildroot 2026.08 bundles 2026.07 as its
    default (`boot/uboot/Config.in:88`), so the custom pin and
    `board/mister/de25nano/patches/uboot/uboot.hash` were removed. Buildroot's own hash line
    (header "Locally computed") validates [V, DU1]. `u-boot.itb` was byte-identical across the
    switch (725,568 B, sha256 `f4e5c924…`); the FIT timestamp moved with the Buildroot bump
    (`SOURCE_DATE_EPOCH` is `BR2_VERSION_EPOCH`).
  - DU2: §13 item 7, the §5 CI check, was done as `external.mk` `MISTER_UBOOT_DE25_QSPI_AUDIT`.
  - DU3: at commit `933a2d2`, three from-scratch `make O=<dir> mister_de25nano_defconfig && make
    O=<dir> BR2_JLEVEL=12 uboot` runs (two into 30-character paths `…/DU3/a` and `…/DU3/b`, one
    into a 55-character path `…/DU3/c-path-length-control-tree`) produced one `u-boot.itb`,
    725,568 B, sha256 `d5f487046ac9549349d918756c7bfc7611136d8966f8d047cfc484ca3a52ee97`, and one
    `bl31.bin`, 53,304 B, sha256
    `2052e4c9a62c1a2a947ee20886c6419eb5f802a1338bd12e22a99c916cc0250c`; `strings` found no build
    path in any FIT. The one moving input: `output-de25` with a toolchain built one commit
    earlier (`1b24868`) gave 725,568 B, sha256
    `f4e5c924dc20b51b2347dfd5786f7de23613ebfd445bd80009fcb19be6b1963e`, differing in exactly 12
    bytes (`beta-31-g933a2d2-dirty` vs `beta-30-g1b24868-dirty`, plus the 4-byte crc32 of the
    `uboot` node); `atf` crc32 `efc1cf2a`, `fdt-0` crc32 `64e75874`;
    `U-Boot 2026.07 (Sep 04 2026 - 15:16:40 +0000)` and `bl31.bin` `2052e4c9…` identical in all
    four builds.
  - DU6: the v2.15.0 tag was verified with the tagger's GitHub-published key
    (https://github.com/odeprez.gpg; `git tag -v v2.15.0` Good signature, RSA-4096
    `5D6F 8960 43AD EFDF 7B76 BFAA 89C0 8CFD B867 3E0C`). The first DU6 round had cited a
    fabricated WKD URL, and the verifier corrected it.
  - The factory pairing was first read from the FIT on Terasic's factory SD image. TF-A patch
    `0001-plat-intel-agilex5-route-bl31-console-to-uart1` was added; afterwards `bl31.bin`
    53,304 B sha256 `f270b16f967998020fda69fe2caf3aac84d68d107a9446d19286aa9b827c6d42` and
    `u-boot.itb` 725,568 B sha256
    `0bbe02da1aec5a3833cee880f54ff2a2d9b9f1268f2d0b695459bcde50f147f0`. DU3's cross-tree identity
    predates that patch. The §11 BL31 row became "expected as of 2026-09-14 — their absence is now
    a finding".
  - The §12 row "the factory SPL accepts our unsigned crc32 FIT" became [V by reference], with a
    residual [U]: nobody had booted a third-party FIT under an untouched factory flash (reports
    from another DE25-Nano port all involve a reflashed QSPI). "The TF-A v2.15.0 tag signature is
    authentic" became [V, DU6].
  - §13 dispositions: keep patch 0001 (against `CONFIG_MTD=y`, "one-line change either way", now
    §13 item 1); HANDOFF off and 1 GiB declared; `&mmc` at 25 MHz as shipped, faster needing the
    DE25's real vqmmc GPIO ("a hardware-session observation"); no seeded `uboot.env`; keep
    `FS_EXFAT=y` (ADR 0029 D11); stay on DISTRO_DEFAULTS until first boot.
- **2026-11-17.** TF-A patch 0002 added. Its text said "Not rebuilt through Buildroot. The §5b
  hashes predate this patch… re-record §5b at the next `make de25`" and "Not run on hardware";
  the §5b hashes were "from the v2.15.0 build with that patch alone". The §8 heading said "one
  TF-A" until then. The §5.1 node table row noted it had listed `cap-sd-highspeed` and 50 MHz
  until 2026-11-17, while the file had been at 25 MHz since 2026-09-14; the §13 `&mmc` lift to
  50 MHz high speed was to be done in two steps, "both stages together, since 2026-11-17".
- **2026-11-23 (#318, PR #319).** §5.1 `&mmc` was rewritten after the first hardware report. The
  replaced text reasoned from source alone (DS at 25 MHz, "no UHS without a regulator"), with the
  pre-#318 caps mask `<0x00000000 0x00200000>` and the rule that both stages must end in the same
  SD mode (written for 7.3.4, which could not program the PHY). A tester's board failed SD on
  about 2 of 5 cold boots in that state and booted 10 of 10 at UHS SDR50 with PR #319. We took
  that PR's device-tree changes and left out its U-Boot driver patches (the `sdhci.c` cell-order
  patch and the Terasic ComboPHY driver port). The tester's 7.4-rc3 kernel mounted its root after
  an SDR50 U-Boot; the Linux row of de25-dts-rationale U3 stays open there. The tester's
  experiment with reset-manager offset 0x14 stopped the SP timer, and the rollback "golden"
  setting was the tester's. U-Boot patch 0002 was added ("Verified by … Not run on hardware";
  "Drop it if a DE25 boots reliably without it"); the §8 heading had said "one U-Boot" until
  then.
- **2026-11-24 (#318).** 10/10 cold boots under the factory SPL; the shipped `&mmc` state, not
  itself run before, passed the retest. The boot log reported four A76 errata workarounds
  missing; the defconfig was changed to enable them. §12 rows became [V, #318].
- **2026-11-26.** Booted from the hidden p1; `fpga load` works at the prompt over an HPS-first
  flash image. The bench-diagnostic paragraph had said it is "not a product path (boot-chain §7b
  F1), but one load at the prompt is test T1 in de25-vendor-kernel-delta.md §8".
- **2026-11-28 banner.** The build boots a DE25-Nano under the factory SPL; the body's "never run
  on hardware" and several §12 [U] rows were answered and dated in place. ADR 0035 planned two
  changes: U-Boot loads a boot core (D2), and the first-boot write might need a QSPI handover
  (gate B3). §6's reservation paragraph said that once U-Boot loads the boot core (D2.9), a core
  writing its window while U-Boot runs would overwrite U-Boot, so hold the core in reset until
  Linux starts.
- **2026-12-01.**
  - TF-A moved from v2.15.0 to v2.16.0, signature verified against Manish V Badarkhe's
    GitHub-published key (details in `arm-trusted-firmware.hash`). `SOCFPGA_UART_CONFIG=1`
    replaced TF-A patch 0001. Note at the time: Buildroot's own dtc is 1.7.2, older than the pin,
    also in 2026.11-rc3. The tester confirmed TF-A patch 0002 on hardware.
  - U-Boot patch 0003 (`sdmflash`) added. ADR 0035 D4 made one write part of the plan; §1 said
    "Every lock below still holds". §14 and §15 headings carried "(2026-12-01)". §14: "the
    package is on by owner decision". §15 intro: "The owner's choice, for parity with the
    DE10-Nano"; the install picture was "the MiSTer Kun boot screen otherwise"; step 5 was "Found
    by the review of this change, from the sources"; step 6 read "as its documentation orders";
    "Main (v0.7.0 on) adopts the running core"; the hush-traps paragraph said "U-Boot's (old)
    hush", with the sandbox run on this date. The old owed item named gate B6 for the
    "Altera SPL loads our itb" check.
- **2026-12-02.** §6 now states that the §15 script leaves the core's DDR master stopped. The
  `fpga load` paragraph now describes the §15 path. Gate B3 superseded (the SDM does the flash
  I/O), B6 deferred.

### Quartus

From [`de25-quartus.md`](de25-quartus.md).

- **#318's bench Quartus** was Pro 25.1.1 Build 125, which is why the same project gave a
  different hash under 26.3 than under 25.1.1.
- **The first container**, `alterafpga/quartus-pro:25.3.1-patch1.02-agilex5`, is under Base
  design above.
- **2026-11-28.** The doc carried "Status 2026-11-28" and was Proposed under ADR 0036. Hash test 1
  passed; the section 5 and 6 results were recorded. Section 3 said of the Nios V licence "today
  both [licences] are needed"; it now says only that our own base may drop that processor later.
  Section 8 said "Still owed: ... a load over Altera's `ghrd.hps.jic` on a board"; it now reads
  "a load over one phase-1 on a board".
- **2026-12-02.** `quartus-image.sh`, `quartus-run.sh` and the SHA-1 list left the repo with
  `fpga/de25-base/` (recoverable from commit `1487d75`).

### Tasks

From [`de25-nano-tasks.md`](de25-nano-tasks.md).

- **2026-08-19.** The later phases were written with the gate "an upstream framework exists"; the
  D3 heading carried "(gate: upstream framework exists)". The header named the "Parent plan
  (2026-08)". ADR 0036 changed the gate for the work toward a booting card (2026-11-28).
- **D2.7.** Was "superseded: ADR 0029 D4, then ADR 0035 and ADR 0036"; now listed as decided.
- **D2.10 (2026-11-25).** Bench gates in order: B0 two-stage card on factory flash; B1 fuse
  status; B2 #318's posture-2 plan plus warm reboots; B3 Linux writes QSPI via the SDM mailbox;
  B4 write time; B5 RSU fit; B6 our mainline SPL; B7 SDM firmware licence. Results and changes
  through 2026-12-02 are under Flash image and QSPI. Added or changed 2026-11-28: B2b (hash
  across compiles; test 1 passed 2026-11-28), B3 (three accounts of the handover to reconcile),
  B4 (write order, exposed window), B6 (our SPL before the first public `.jic`), B8 (reset after
  the write). 2026-12-01: U-Boot `sdmflash` (patch 0003, ported from jclark/de25-nano-debian,
  MIT) plus preboot script `de25-qspi/flash.scr` (ADR 0035 D4 amendment) landed. 2026-12-02: LED
  progress signal and the #318 notice done.
- **D2.5 (2026-11-26 / 2026-12-01).** Proof done on #318's bench through a bench module: ~2.1 s
  per 1.58 MB load, 30 loads (20 + 10). On 2026-12-01 our `de25-fpga-load` passed there too.
- **D2.11 (2026-11-27).** Module packaged as `package/de25-fpga-load`; the pairing check and bench
  run remained.
- **2026-11-28.** Status block: "The OS layer is done and runs on a tester's board (#318). Nothing
  of ours on the fabric or flash side has run on hardware yet: the base image, de25-fpga-load,
  the HDMI block, any QSPI write. The owner's own board is on order." Rule 5 was dated then. The
  header pointed here for "Everything before 2026-11-28 (Phases D0 and D1, Waves 1 to 6, the DU7
  record)". D2.13 added (see Base design). D2.14, D2.15 and D2.16 added; D2.14 originally also
  settled "the video contract (ADR 0036 §5 item 1) with the base design", and D2.15 originally
  "does not wait for D2.14". D0.4 note: "still not started; it would have caught the 26.3
  baseline sooner".
- **Critical path and bench order before the rewrite.**
  - Old item 4: "Altera's public 26.3 pair over JTAG; T1 at the U-Boot prompt; T3 through
    de25-fpga-load; the cold and warm matrix". Old items 6 and 7 were separate (scan-out block;
    U-Boot boot core). Old item 12: "D2.10 on the factory flash: B3, B4 on scratch space, B8, the
    ordered write, B6, the known-image gate, the LED pattern". These were merged and rewritten for
    the first-boot-write path.
  - Old bench step 3: "Boot the current card on the factory flash (B0); B0 (d); B1". Step 4:
    "Altera's public pair over JTAG... T1, then T3 with de25-fpga-load" (with the bridge-clock
    note under Base design). Step 7: "read the flash from the HPS (B3); write scratch data in the
    blank region above the image (B4); B8; the ordered real write; the power-cut campaign".
- **2026-12-02, "State on 2026-12-02".** D2.9 built and sandbox-run; D2.10 write built and on by
  default; D2.13 shrinks to the core side; D2.14 has its Menu core; D2.15 partly covered by the
  prebuilt Main v0.7.0. The status block was replaced; rule 5 kept as a plain rule without its
  date.

### Kernel configuration

From [`de25-kernel-config.md`](de25-kernel-config.md).

- **Wave 1.** arm64's in-tree `defconfig` plus a 38-symbol delta fragment
  (`board/mister/de25nano/linux.fragment`, commit `6dd5604`): the config mainline CI-tests, so
  unnamed symbols tracked upstream, and it built green. It was a generic distro kernel: 1,481
  modules, 1,640 `.ko.xz` files (90 MB), `Image` 41.9 MB; about 50 unrelated SoC families, PCI,
  ACPI, DRM/GPU, KVM, enterprise NICs, media capture. Resolved config
  (`output-de25/build/linux-7.2.2/.config`): `HIDRAW`, `INPUT_JOYDEV`, `UHID`, `INPUT_UINPUT`,
  `HID_NINTENDO`, `JOYSTICK_XPAD`, `HID_PLAYSTATION`, `HID_GUNCON2/3`, `HID_FTEC`,
  `HID_GAMECUBE_ADAPTER`, `LEDS_USER`, `NLS_KOI8_R`, `MODULE_COMPRESS_XZ`, `AFFS_FS`,
  `ATARI_PARTITION`, `USBIP_CORE` all off; `HZ_1000` off (250 Hz); `SECCOMP=y` (a divergence from
  the DE10, not a fault). Five of the six patch-gated pad drivers were compiled in by the carried
  patches and left off; only `HID_VADER4` happened to default on.
- **2026-09-02, wave 2 (`feature/de25-wave2`).** The kernel config was implemented and the wave-1
  fragment deleted, its load-bearing comments folded into the doc. Result at 7.2.2: 92 modules,
  91 `.ko.xz` at 2.44 MiB, `Image` 20.7 MB (DE10: 91 files at 2.23 MiB); `comm` over the two
  `/lib/modules` trees gave 91 common, 0 on either side alone. Split: 51 base lines plus 409
  fragment lines (460), 404 of the 409 verbatim in the DE10's file. All 475 DE10 `linux.config`
  setting lines resolved to their stated value in `output/build/linux-6.18.48/.config`. 460
  asked-for, 0 dropped, verified in a pristine scratch tree and in the Buildroot build
  (`output-de25k/build/linux-7.2.2/.config`, after `LINUX_KCONFIG_FIXUP_CMDS`); the two differed
  by 35 toolchain-identity lines because the scratch run used the host gcc. The fragment no-op
  check's first run (live DE10 tree) had zero redefinition lines and an empty diff; the only
  difference from the tree's own `.config` was `CONFIG_CC_VERSION_TEXT`, hence its two-run
  design. A prose-in-comment false "redefined" warning during authoring became fragment header
  rule 5. Four candidates (`ACPI`, `SERIAL_8250_DEPRECATED_OPTIONS`, `NET_VENDOR_CIRRUS`,
  `NET_VENDOR_FARADAY`) failed the check and became the "do not add" table. §4 then had 51 setting
  lines.
- **2026-09-02, 7.2.3.** Renovate's RT bump moved the shared `linux.hash` and the DE25 pin
  followed (`linux-dirclean`, fresh hash-verified download): 460/0 again; 34/34 patches at `-F0`,
  0 fuzz, 0 rejects (79 hunks moved by offset only); 92 `=m`, 91 `.ko.xz`, 2,565,868 B of
  modules; `Image` 20,711,432 B (same length as 7.2.2, not byte-identical); module name set
  identical to the DE10's 6.18.48 tree (91 vs 91). The board DTB was byte-identical, so
  `socfpga_agilex5.dtsi` did not move in the point release.
- **2026-09-03, firmware.** The DE25 config named no `BR2_PACKAGE_LINUX_FIRMWARE_*` while the
  shared fragment built the whole Wi-Fi/Bluetooth set, so drivers would bind and fail at
  `request_firmware()`. The DE10's 29 selections were the menu; it was an owner decision because
  the DE25 is a bare developer OS (ADR 0027) and the set is tens of MB. The owner chose to mirror
  the DE10: the block moved out of `de10nano-image.fragment` into the new
  `package/mister-firmware/Config.in`, which `DE25NANO_FRAGMENTS` gained (31 symbols).
  `xow-firmware` did not come along, since it depends on `BR2_PACKAGE_XONE`, not then built for
  the DE25. 85.6 MiB used of the 256 MiB ext4 rootfs (33%), so
  `BR2_TARGET_ROOTFS_EXT2_SIZE="256M"` stood. The DE10 golden hash did not move.
- **2026-09-11.** `scripts/check-kernel-fragment-noop.sh` had no caller and was removed with ADR
  0030. The DE10 kept its own `linux.config`; the shared fragment stayed the DE25's layer.
- **2026-10-19, 7.3** (fresh `output-de25/`; the pin had followed Renovate's RT bumps 7.2.2,
  7.2.3, 7.3). 481 asked-for, 0 dropped, no `merge_config.sh` warnings ("`MEDIA_SUPPORT` not
  set"). 100 `=m`, 98 `.ko.xz` at 3.4 MiB, `Image` 22,046,728 B. The module set matched the DE10
  except the 7.x-only `rtw89` USB drivers, the DE10-only out-of-tree packages, and `ledtrig-timer`
  (via 7.3's new `RTW89_LEDS`, `imply LEDS_TRIGGER_TIMER`). Two changes seen in the 32-bit RT
  config were not DE25 concerns: `PROC_SYSCTL` folded into `SYSCTL`, and ARM `ATAGS` went behind
  `EXPERT`. Not run on hardware.
- **Before 2026-11-17, SD.** Mainline 7.3.4's `sdhci-cadence` was an SD4HC driver with no SD6HC
  code. `MMC_SDHCI_CADENCE` bound the block through a local compatible and never programmed its
  PHY, so Linux ran on U-Boot's PHY state. That is why both device trees held the card at default
  speed and no `cdns,phy-*` property could go on the Linux node. §5.3 listed `UIO` off "as on
  every DE25 config so far", waiting for a fabric design (DP-9). §4 row 4 said the board was
  pinned to 7.2 for the Agilex 5 clock driver.
- **2026-11-17.** At 7.3.4 (scratch tree, host tools, no kernel compiled): asked-for 488 (54 +
  434) became 494 (60 + 434), 0 dropped; "redefined" warnings 1 (`MEDIA_SUPPORT`) → 0; the
  resolved difference was five PHY symbols plus `QCOM_NET_PHYLIB` becoming `=y`.
  `# CONFIG_MEDIA_SUPPORT is not set` was deleted from the base, since the shared fragment sets
  `MEDIA_SUPPORT=m` for the Sinden camera's UVC stream. `UIO` turned on for `/dev/mister`. The pin
  moved from the RT 7.3.y line to 7.4-rc3, local-only; `linux.hash` became a DE25-local
  hand-computed sha256 for the cgit `-rc` tarball, no longer tied to `linux-rt.hash`; 492
  requested lines survived `olddefconfig` and `make de25` built from scratch. The board DTS began
  to bind `altr,agilex5-sd6hc`. §10 items 8 and 9 were added for the 7.4 move; item 9 said patch
  `0101` and the SD4HC shim go and `mmc0` is rewritten (done).
- **2026-11-23, 7.4-rc4.** Nothing DE25-specific changed except stmmac fixes for the XGMAC2
  (ECC/parity setup for `asp == 0x2`, a DMA-error interrupt path, RX checksum/drain fixes) and new
  xpad IDs, which forced a DE25-local copy of patch 0017. The FB lines were "Resolved on 7.4-rc4
  against master".
- **2026-11-24.** The four framebuffer lines of §3a, the latest addition (66 setting lines). CMA
  "Re-checked 2026-11-24 when the framebuffer landed". §10 item 12 added.
- **2026-11-30, 7.4-rc5.** rc4 to rc5 touched no Agilex 5/socfpga DTS, `sdhci-cadence`, Stratix
  10 or FPGA path; it brought three dwc2 fixes, arm64 errata and CPU-feature updates, and
  reset-core fixes. All 42 patches applied unchanged; 498 requested lines survived.
- **2026-12-02.** `STRICT_DEVMEM` amended: the card ships a prebuilt Main that uses only
  `/dev/fb0` and `/dev/mister`, so the secure default stays. §7's notes that
  `xow-firmware`/xone were absent and the rootfs was 256 MiB are history: the image carries
  xone, rtl8852cu and aic8800, ships 121 modules, and has a 512 MiB rootfs.
- **2026-12-21, 7.4.** rc7 to final touched nothing DE25-specific. The resolved config gained
  only a toolchain probe, and all 506 requested lines survived. The hash came from kernel.org's
  signed manifest again, not TOFU. The seven DE25-local 7.4 patch copies moved to
  `linux-patches-beta/`, because the DE10's RT kernel moved to 7.4 the same day.

### Board device tree

From [`de25-dts-rationale.md`](de25-dts-rationale.md).

- **2026-09-02 (D2.3 desk half), 7.2.2.** Written against `linux-7.2.2` unpacked from
  `dl/linux/linux-7.2.2.tar.xz`: "Nothing below was written from memory", every result pasted
  from section 1's commands. The method applied `0101-mmc-sdhci-cadence-agilex5-40-bit-dma-mask`
  and `0102-firmware-stratix10-svc-match-agilex5-svc` with `patch -p1` and ran `dtbs_check`
  twice (stock 7.2.2, then patched).
  - dtc: 0 / 0 / 6 for baseline and ours, as now. A verbatim transcription of the references
    (`ethernet-phy@0 { reg = <1>; }` in TERASIC, ALTERA and PORT) would have added a
    `unit_address_vs_reg` warning; fixed before commit (D3).
  - dtbs_check, stock 7.2.2: 9 warnings, the five `fpga-mgr` ones plus four on
    `mmc@10808000` (`intel,agilex5-sd4hc` not in the enum; failed to match any schema for
    `['intel,agilex5-sd4hc', 'cdns,sd4hc']`; `clocks: [[7, 40], [7, 78]] is too long`;
    `Unevaluated properties are not allowed ('clock-names', 'dma-coherent', 'iommus' were
    unexpected)`). With `0101` + `0102`: 5. Class counts (a) 9 / (b) 0 / (c) 0 stock, (a) 5 /
    (b) 0 / (c) 0 shipped. An earlier revision classed the four `mmc0` warnings "(c')" (ours,
    deliberate, fixable only in a binding we carry a patch to); the class emptied when `0101`'s
    binding hunk added the properties.
  - Four class (c) findings fixed before the file was first written: the
    `ethernet-phy@0`/`reg = <1>` mismatch (D3), the `hps0` LED child name (D2), the `mmc0@` node
    name (D1), and `reset-names`/`fifo-depth`, which `cdns,sdhci.yaml` does not declare.
  - `0101`'s binding hunk: `cdns,sdhci.yaml` declared `clocks: maxItems: 1` and no
    `clock-names`/`iommus`/`dma-coherent` under `unevaluatedProperties: false`. The hunk (which
    already added `intel,agilex5-sd4hc` to the vendor enum) added `clocks` `minItems: 1 /
    maxItems: 2`, `clock-names` (`biu`, `ciu`), `iommus: maxItems: 1`, `dma-coherent: true`.
    Precedent: two clocks are really wired on Agilex 5; `iommus: maxItems: 1` as in
    `dwc2.yaml:93` on the same SoC; `dma-coherent: true` as in nine `mmc/*.yaml` bindings
    (`arasan,sdhci.yaml:127`, `fsl,esdhc.yaml:78`, `sdhci-am654.yaml:53`, ...). With it,
    `mmc@10808000` had zero warnings.
  - The five `fpga-mgr` warnings were shown clearable by applying Khairul's v6 `oneOf`/`items`
    shape to a scratch tree and reverting; that patch had not landed at 7.2 or `master`.
  - The 7.2.2 blob: `svc` `compatible = "intel,agilex5-svc"`, phandles `0x17` (fpga-mgr), `0x04`
    (smmu), `0x03` (service_reserved), `0x06` (rstmgr), `0x07` (clkmgr), `0x16` (portb);
    `s10_init()` at `stratix10-soc.c:471`, `stratix10_svc_init()` at `stratix10-svc.c:2086`;
    `mmc@10808000` `max-frequency = <0x17d7840>` (25 MHz).
  - SMMU: owner decision ADR 0029 D10 (2026-09-02). The section argued SMMU-on cannot work on
    mainline and SMMU-off is the only shape that can.
  - Memory: 1 GiB was first quoted from the "factory SPL DTB", and boot-chain §3's
    `[V SPL-dtb]` overstated it; downgrade to `[V, vendor DTS constant] / [U, hardware]`.
    [`de25-reference-implementation.md`](de25-reference-implementation.md) (~line 664) asked
    "Does the DE25-Nano HPS actually have 2 GiB of DRAM?": every DE25 bootloader source says 1
    GiB, and the port's `x86ram@b0000000 + 0x10000000` ends at `0xC000_0000`, the top of 1 GiB,
    which our `mister-core@b0000000` reserves too; the port's Linux node over-claims 2x.
    First-boot action: capture U-Boot's `DDR:` lines.
  - Console: the task brief said "uart0 status okay (console)"; the file enables uart1 (a
    documented deviation). U1 went [U] → [V] when the DE25 U-Boot tree settled it.
- **SD4HC-era rows (to 2026-11-17).**
  - `compatible`: kept exactly `"intel,agilex5-sd4hc", "cdns,sd4hc"`, vendor string first, so
    `0101`'s `items: [enum, const]` form installed the 40-bit DMA mask. The block is really an
    SD6HC; mainline 7.3.4 had no SD6HC code, so this was a deliberate shim onto the SD4HC
    driver, working only because it never touched the PHY. A lone `cdns,sd4hc` would still bind
    (`sdhci_cdns_probe()` falls back to `&sdhci_cdns_drv_data`) but without the mask and with four
    dtbs_check warnings.
  - `resets` kept `<&rst SDMMC_RESET>` as inert (`sdhci-cadence` takes it only under
    `MMC_CAP_HW_RESET`); `reset-names = "reset"` dropped (undeclared; the driver looked it up by
    index); `fifo-depth`: zero hits in `sdhci-cadence.c`.
  - `clocks`: mainline used only index 0 (`devm_clk_get_enabled(dev, NULL)`,
    `sdhci-cadence.c:557`); gate clock `agilex_gateclk_ops` at `clk-gate-s10.c:279`, defined
    `:117`.
  - 40 × `cdns,phy-*`: the SD4HC driver knew only eleven `cdns,phy-input-delay-*` /
    `cdns,phy-dll-delay-*` names (`sdhci-cadence.c:108-119`), none among the forty; adding them
    would have run its PHY write handshake against an SD6HC block.
  - `max-frequency = 25000000` as first-boot risk control: 7.3.4 programmed none of the SD6HC
    PHY, so Linux inherited U-Boot's PHY state at default speed, 25 MHz. PORT reached a working
    SD only at this cap; ALTERA's `200000000` was a no-op ceiling. Divergence D8 read "Lift once
    [U3] clears, in both stages together". U3's procedure: after a clean sustained `dd`, climb one
    step at a time in both stages: (1) high-speed timing at 25 MHz, drop the bit-21 mask in both
    device trees and re-add `cap-sd-highspeed`; (2) 50 MHz in both; watch for `unrecognised SCR
    structure version` / `-EINVAL` at init, the port's symptom.
  - U7: if the capability register already reported a different non-zero base, the override would
    make every derived clock wrong (25 MHz would really be 12.5 MHz at a 100 MHz base). Check
    `cat /sys/kernel/debug/mmc0/ios` against a raw `SDHCI_CAPABILITIES` read on first boot.
  - U9: `memory-region = <&service_reserved>` is dead on mainline (`stratix10-svc.c:865-876`,
    `:952-960`); check the debug print before the first reconfiguration.
  - `&qspi`: "Not in the 3.1 node set; TERASIC and PORT both leave QSPI disabled ... Nothing in
    wave 1 needs it." `linux,default-trigger`: "Out of wave-1 scope (bare developer OS, no MiSTer
    binaries)".
  - The svc node kept `intel,agilex5-svc` and carried `0102`, a one-line match-table addition,
    because that string was in the binding's enum but in no driver's match table at 7.3.4 or
    earlier. The override had been the documented fallback. `0102`'s message claimed Agilex 5
    speaks the Agilex SMC protocol unchanged, which was wrong. The vendor treats the agilex5
    string as semantic, which had been the argument for keeping it.
- **2026-11-17, after the vendor-kernel comparison
  ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md)).** Five board-file changes:
  1. `/firmware/svc` became `compatible = "intel,agilex-svc"` and patch `0102` was dropped (ADR
     0034). Implementation-path 3.1 had gone "override" → "keep `intel,agilex5-svc` and carry
     `0102`" → override again.
  2. The SMMU claim was wrong as written: with stock TF-A v2.15.0, mainline cannot program the
     fabric in any SMMU mode (two address-handling mismatches in BL31), and by the same reading
     `iommu.passthrough=1` would not help either; the fix is in BL31. Read from source, not run.
     ADR 0034 kept D10; D10's re-open condition (upstream `svc` growing IOMMU-aware buffer
     handling) is met from v7.4, so it was re-examined at the pin move. Implementation-path 2.6
     and 8 Q1 and ADR 0029 D9/D10 had said SMMU-off is the only configuration and
     `iommu.passthrough=1` the runtime equivalent; the four-step test was replaced by T0-T5.
     Implementation-path 3.1 and 2.6 step 4 had `&smmu okay` and called the two legs
     "symmetric".
  3. `dma-coherent` removed from `mmc0` and deleted on `gmac0` for first boot (both had been
     kept with [U2] open).
  4. `mmc0` default speed only: `cap-sd-highspeed` removed and the caps mask widened to
     `0x0020ff00` (TERASIC's `0xff00` plus bit 21), divergence D11 ("Default speed only, matching
     U-Boot, because Linux cannot reprogram the PHY for another mode"). `__sdhci_read_caps()` at
     `sdhci.c:4161-4174`; `sdhci_cdns_ops` had no `.get_max_clock`, so a zero base-clock field
     would fail probe with "Hardware doesn't specify base clock frequency". The earlier text named
     only bit 21 as the enable and kept the property as harmless, but with the bit masked the
     property alone would still enable high speed (`mmc_of_parse()` at
     `drivers/mmc/core/host.c:350`; `sdhci.c:4572`). In U-Boot, "leaving `cap-sd-highspeed` out
     keeps U-Boot at default speed" was wrong too: its SDHCI core enables high speed from bit 21
     regardless of DT (`drivers/mmc/sdhci.c:977-978`), so the U-Boot DTS masks that bit.
  5. The long comment blocks moved from the DTS into the rationale doc.

  Also that day: the hwmon row was corrected (mainline has `socfpga-hwmon`, 7.3.4
  `drivers/hwmon/socfpga-hwmon.c:444-447`); the `&smmu` row noted the 7.2 dtsi disabled the node
  and the 7.3.4 dtsi enables it (`socfpga_agilex5.dtsi:379-388`), where earlier revisions had
  called the disabled SMMU "mainline 7.2's own default"; U9 closed from source (inherited
  properties at 7.3.4 `stratix10-svc.c:919-923,1010`). Section 4.1 citations at 7.3.4:
  `stratix10-svc.c:919-923,1010`, `:626-629`, `:833-851`, `:321-332`;
  `stratix10-soc.c:256,296-297`; `stratix10-svc-client.h:71`. Section 4.3: `arm-smmu-v3.c`
  `:1925-1934`, called from `:1955` (two-level tables) and `:4489` (linear); `of_iommu.c:28-29`.
  Section 4.2: "An earlier port recorded successful U-Boot loads on this board; a later note from
  the same source says a U-Boot load wedged the SDM (boot-chain §7b F1)"; vendor-kernel-delta §8
  replaced the SMMU-off/SMMU-on test order with register reads and `fpga load` at the U-Boot
  prompt first, then Linux. Implementation-path 8 Q2: the `mmc0` DMA-width risk is real but
  unreachable with the SMMU off; the real first-boot SD risk was PHY timing, hence the 25 MHz
  cap. Implementation-path 2.5: five warning lines from two schemas plus the summary; Khairul's
  v6 shape clears all five.
- **2026-11-17, re-run at 7.3.4 (old 2.6).** Pristine `linux-7.3.4` with the DE25 series (39
  patches, no `0102`) applied with `patch -F0`, dtschema 2026.9, before and after the change.
  Line citations into `linux-7.2.2` in sections 1-3 were not re-anchored. `dtc` W=1: 0 warnings;
  `dtbs_check`: the same 5 `fpga-mgr` warnings, two now naming the parent
  `svc (intel,agilex-svc)`. The `/mister` group (`gpio-keys`, extended-tree checks): dtc 0
  warnings, dt-validate only generic-uio noise beside the five. Blob diff: `svc` compatible
  `intel,agilex5-svc` → `intel,agilex-svc`; `ethernet@10810000` lost `dma-coherent`;
  `mmc@10808000` lost `cap-sd-highspeed` and `dma-coherent`; `sdhci-caps-mask`
  `<0x2000 0xff00>` → `<0x2000 0x20ff00>`.
- **2026-11-17, SD4HC to SD6HC at 7.4-rc3 (old 2.7).** `compatible` →
  `"altr,agilex5-sd6hc", "cdns,sd6hc"`; `resets` one entry → three; `reset-names` added; `clocks`
  `biu, ciu` → `ciu, biu`. Unchanged then: no `dma-coherent`, default speed at 25 MHz,
  `no-1-8-v`, caps mask clearing bit 21. The probe-time reset retired the "inherited PHY" risk.
  `W=1` 0 warnings; `dtbs_check` the same five; not run on hardware. Kernel patch `0101` was
  dropped: `altr,agilex5-sd6hc` carries the same 40-bit mask. Section 4.4 ("What this does to
  8 Q2") had called `0101` "still correct and still wanted" for the SMMU-on leg and a schema-clean
  two-string compatible, not load-bearing as shipped. Section 6 still listed as unproven: that
  the board boots ("a desk validation ... Every runtime claim is a citation into driver source"),
  that the fabric can be programmed (patch verified by build and host harness only; T1 and T3 the
  experiment), that `mmc0` works on 7.3.4 ([U12]), and that SMMU-off works ([U10], [U11]). U10
  was to be settled by T1 and T3; U11 by T0 (`md.l` of `0x10D12210`, `0x10D1225C`,
  `0x10D12280`/`284`, `0x16000020`, `0x16000044` at the U-Boot prompt); U12 by T0 (dump
  `HRS`/PHY, write `0x01` to `0x1080822f`, dump again).
- **2026-11-23.** U-Boot alone ended in UHS SDR50 (#318); the tester's 7.4-rc3 kernel with the
  DTS unchanged mounted its root after it.
- **2026-11-24 (old 2.8).** `mmc0` moved to SD high speed at 50 MHz: `max-frequency`
  `<25000000>` → `<50000000>`, `cap-sd-highspeed` restored, `sdhci-caps-mask`
  `<0x00002000 0x0020ff00>` → `<0x00002000 0x0000ff00>`. Throughput: 12.0 MB/s at default speed
  25 MHz against 23.5 / 23.6 MB/s after. The HPS on-chip RAM became a `mister_ocram` UIO node.
  U3, U11 and U12 closed (U11 and U12 by the #318 T0 capture); the board boots, and T1 and T3
  passed 2026-11-26. Reserved regions: "same addresses, our names". Video layout: the scaler
  scratch covered the old `ddr-low`/handoff addresses, so those moved down 32 MiB to
  `0x9DF0_0000` and `0x9DFF_F000`, and `mem=` went from `511M` to `479M`.

## The overview and task list as they stood on 2026-12-09 (moved 2026-12-23)

The parts of [`de25-nano-overview.md`](de25-nano-overview.md) and
[`de25-nano-tasks.md`](de25-nano-tasks.md) that were finished or replaced by 2026-12-23. The text is
unedited: statuses, "owed" lists and step numbers are of their own dates (2026-11-28 to 2026-12-16).

### Overview, 2026-12-09: the state table

**Tester's board** = one remote DE25-Nano, issue #318. **Owner's board** = on the bench since
2026-12-04.

| Piece | Desk / QEMU | Tester's board | Owner's board |
|---|---|---|---|
| TF-A and U-Boot under the factory SPL | built, FIT checked | **boots, 10/10 cold boots** (TF-A v2.15.0) | — |
| TF-A v2.16.0 | built | not run | **boots; carried the flash write** |
| Kernel, DTS, SD at high speed, OCRAM node | built | **boots to a login; full-card read clean** | — |
| Two-stage card and first-boot installer | QEMU, with a power cut | **installs and reboots once (ADR 0035 B0 a–c)** | Windows view (d) owed |
| Core load over an HPS-first flash | — | **once from U-Boot; from Linux 20 in a row, and one after each of 10 warm reboots** — with the tester's own Quartus 25.1.1 pair and a bench module | — |
| TF-A patch `0002` (the FPGA service path, [ADR 0034](decisions/0034-de25-fpga-service-path.md)) | host harness | **confirmed 2026-12-01** (the BL31 in those runs was ours, with `0002`) | — |
| `de25-fpga-load` (our loader) | builds | **passed 2026-12-01**: cold, after a warm reboot, a missing file | — |
| Base generation 1 (candidate): Altera's stock 26.3 image | **hash test 1 passes [V 2026-11-28]**; test 2 partly (a framework core keeps the hash, 2026-11-30) | — | **separately built cores load over it** (Menu, NES, PSX, MemTest) |
| First-boot flash write (U-Boot through the SDM) | built and reviewed | not run | **wrote generation 1 over the factory flash (2026-12-04)**; the reload at its end is refused, so it ends with a power cycle |
| U-Boot loads the Menu core, with the pairing check and the picture | every branch run in a sandbox U-Boot | not run | **every boot**; the hash is read with `qspiread` on generation 1 |
| Main (prebuilt), adopting the Menu core | packaged | not run | **reaches the menu from a plain power-on; loads other cores** |
| Menu core with the scan-out block | built against generation 1, in its own repository | not run | **1080p picture** |
| User documentation | drafted, times unmeasured | — | — |

**What the hardware results do not yet show.** A first boot that ends without the user touching
the power: the SDM refuses the reload on a standard layout, and generation 1 hands the flash to the
HPS, so the card cannot write it again. Generation 2 would fix both and is on hold
([ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md)). Also unmeasured: the write's
exposed window (B4), and a timed core switch on the owner's board.

### Overview, 2026-12-09: the gates and open work

The bench gates for the flash image, in [ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) §4–§5:

| Gate | Question | State |
|---|---|---|
| B0 | the two-stage card boots on the factory flash | **pass** (a–c); (d) owed |
| B1 | fuse status | not read |
| B2 | cores load over an HPS-first image; warm reboots | **pass** |
| B2b | the hash holds across separate compiles | test 1 **pass**; test 2 partly; the load over one phase-1 is owed |
| B3 | the first-boot write while the SDM owns the flash | **superseded 2026-12-01:** U-Boot writes through the SDM's own flash commands, so no handover; ran on the owner's board 2026-12-04 |
| B4 | write time, write order, the exposed window | not measured |
| B5 | an RSU layout fits and builds | fits by size; not built |
| B6 | our own SPL in the image | deferred: Altera's SPL ships (owner 2026-12-01) |
| B7 | redistribution terms | Altera's stock image ships under its baseline licence (MIT-style, Altera devices only) |
| B8 | what a reboot does after the flash is rewritten; whether the SDM reloads the chip on request | **answered 2026-12-04:** the SDM refuses the reload (`0xc`) on the factory image and on generation 1, so the card asks for a power cycle |
| B9 | a second write on a board already updated | **no:** generation 1 hands the flash to the HPS, and the SDM refuses `QSPI_OPEN` (`0x81`) |

Not on that list, and on the path to the goal: a basic UI and core loading from userspace
(D2.15, which the prebuilt Main now covers in part), the loader's pairing check and the quiesce
contract (D2.11), the core template (D2.14). The video contract is decided: one scan-out block at
LW `0x1_2000` in every core with video (ADR 0036 §5 item 1;
[`de25-fabric-interface.md`](de25-fabric-interface.md) §6). Tasks, the critical path and the
bench order: [`de25-nano-tasks.md`](de25-nano-tasks.md).

**HDMI frame rate.** The board's Si5332 clock chip is reachable from the fabric and was trimmed
live on 2026-12-09; the framework change that puts it to use awaits the owner's decision (D2.18,
[`de25-si5332-overview.md`](de25-si5332-overview.md)).

**Known anomalies, recorded, not explained:** after a warm reset, the first core load prints
`S2F/LWS2F bridge enable: Timeout hdskack`, and still succeeds. A load the SDM refuses through
Linux hangs the service layer instead of failing (ADR 0035 §5).

### Tasks, 2026-12-09: how the work was run

The list was written for multi-agent workflow runs. Each task named the orchestration and the smallest
model tier that could do it.

**Agent tier legend**

| Tier | Use for | Never for |
|---|---|---|
| `haiku` | mechanical inventory, single-file greps, format checks | anything requiring judgment |
| `sonnet` | standard research legs, per-patch/per-package analysis, drafting | final verdicts on load-bearing claims |
| `opus` | synthesis, design, cross-source reconciliation, code review | bulk fan-out legs (cost) |
| `fable` (session model) | adversarial verification of brick-risk / flash-path / boot-contract claims; DP judge synthesis | routine legs |

**Standing rules for every workflow in this plan**

1. Every produced doc tags claims **[V]**/**[U]** with source (file:line, URL+date, or
   "measured on hw <date>"). An agent that can't source a claim returns it as [U]: fail closed,
   never fabricate.
2. Any claim that will later justify a flash-path design, a hardware purchase, or a QSPI write
   gets an **adversarial verify leg** (2–3 refuters, majority kills).
3. The default workflow size guideline is ≤15 agents; tasks marked **⚠ size** exceed it
   deliberately. Say so when launching.
4. CI-costly steps stay out of workflows (Actions minutes are watched). Agents produce
   scripts and configs; humans or manual dispatch run the expensive builds.
5. Anything that writes QSPI runs first on the **owner's** board, after the recovery drill (bench
   order, step 2), and never on the tester's board without asking.

### Tasks, 2026-12-09: the live table and its open points

Every flash- or QSPI-touching script gets a `fable` adversarial review before it runs on a
board (rule 2). **O** = the owner's board, **T** = the tester's board (#318), **D** = desk.

| Task | Deliverable and state | Accept | Orchestration |
|---|---|---|---|
| D0.4 | **Upstream watch** (recurring; a `/schedule` routine, not a workflow). Monthly: Altera's baseline and Quartus releases and knowledge-base entries for Agilex 5 HPS-first, Terasic's Resource Package, mainline `agilex5` movement, framework signals. Not started | dated entries in `docs/de25-watch.md`; an entry that moves a gate is raised, not only logged | 2–3 web-search legs |
| D2.5 | **FPGA reconfig proof and measured full-reconfig latency.** The proof is done on #318's bench: a bench module loaded cores at about 2.1 s per 1.58 MB load, 30 loads (20 + 10), and our `de25-fpga-load` passed there on 2026-12-01 ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12). The latency table on our image remains (D2.11) | RBF loads via overlay from Linux; latency table (feeds DP-9) | inline + 1 `opus` analysis of results |
| D2.9 | **Menu at boot.** Built. Every boot, U-Boot's `de25-boot/core.scr` loads `/media/fat/menu.rbf` (`mister-payload/menu.rbf` on the shipped p2 on the install boot), checks size bounds and the core's HPS IO hash against the flash's, shows a picture through the Menu core's scan-out block, loads the core, enables the bridges, checks and releases the shell, and sets `de25.boot_core=loaded`. A refused or failed load still boots Linux, dark. Every branch ran in a sandbox U-Boot ([`de25-uboot.md`](de25-uboot.md) §15). The kernel argument is `loaded`; Main checks the core against `menu.json`, which ships beside it. Runs on the owner's board on every boot since 2026-12-04; the hash is read with `qspiread` on generation 1 (`a2f6161`) | cold boot with the pair: Menu configured before the kernel, picture shown, Main adopts it; a mismatched pair refuses at the guard | design: `opus`; the U-Boot script and guard got a `fable` review |
| D2.10 | **Our own QSPI image** ([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md)). Built and on by default: the first boot writes Altera's stock 26.3 `ghrd.hps.jic` once (`package/de25-qspi-image`; [`de25-uboot.md`](de25-uboot.md) §14), with the HPS LED progress pattern. Gates passed: B0 (a)–(c), B2, B5 by size. Owed: the first run on the owner's board with JTAG at hand (B4 the write time and order, B8 the reset after the write); B0 (d) on Windows; B1 fuse status; B7 licence. B3 (Linux-side write) is not needed and B6 (our own SPL) is deferred: Altera's SPL ships | B0–B2, B4, B5, B7, B8 recorded (B3 not needed, B6 deferred); `flash.scr` ends in `sdmflash reconfig 0` (2026-12-03); if B8.5 passes, the user's power-cycle step is removed from the user page; the installer step passes a power-cut campaign; the user told beforehand ([`user/de25-first-boot.md`](user/de25-first-boot.md)) and the recovery guide rehearsed | design: `opus`; the writer gets a `fable` adversarial review |
| D2.11 | **Runtime core loader.** `package/de25-fpga-load` (out-of-tree kmod; [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12) passed on #318's bench on 2026-12-01: cold, after a warm reboot, missing file. Owed: the HPS-IO-hash pairing check before a load, the quiesce contract Main needs around a switch, and the 20-load loop and 10 warm reboots on our image | the loader loads a matching core from `/lib/firmware`, refuses a mismatched one with a readable error, and survives the 20-load loop and 10 warm reboots | design: `opus`; the loader gets a `fable` review |
| D2.13 | **Core artifact pipeline.** The phase-1 is Altera's stock image and this repo holds no HDL ([`de25-base-image.md`](de25-base-image.md)), so the pipeline only builds cores against generation 1. A self-hosted runner with its owner's licences builds them and publishes them with a manifest (generation, HPS IO hash, Quartus build, SHA-256, `quartus_pfg -i` output). A Buildroot package fetches them by hash. Never runs a pull request from a fork | `make de25` builds a card with the pinned core and no Quartus; a second machine with its own licences reproduces the hash | design: `opus`; the runner's trigger rules get a `fable` review |
| D2.14 | **Core template and Menu core** against generation 1, in their own repositories. The Menu core is done: release `de25-menu-20261204` (MENU_CORE bursts, the 1080p shimmer fix; tested on a board), pinned in `package/de25-menu-core`. The core template is not done. It carries the hash rules of [`de25-quartus.md`](de25-quartus.md) §6 and fails a build with the wrong hash | a Menu core with generation 1's hash loads from U-Boot and from Linux and shows a picture | tracked here; built elsewhere |
| D2.15 | **A basic UI and core loading from userspace.** A prebuilt Main (`package/de25-main`) adopts the Menu core U-Boot loaded and draws through `/dev/fb0` and `/dev/mister/ddr-aperture`. To show: loading other cores from it and the wrong-generation refusal. A load the SDM refuses through Linux hangs the service layer, so the check must run before the loader (D2.11) | on the owner's board: pick a core, it loads, pick another, it loads; a wrong-generation core is refused with a readable message | design: `opus` |
| D2.16 | **The update path for the flash.** How a later release changes the phase-1 or adds a generation: an RSU layout (ADR 0035 B5) or a guarded rewrite. *Owner direction 2026-12-03:* delivered with the kernel, Main and core updates and applied at the next boot (ADR 0035 D6a lists the six things missing). A possible future state, generations in RSU slots with U-Boot choosing the slot the card needs, is a goal pending testing and review (D6b). Not needed for the first test cards; if D6b is adopted, it belongs in the first public release | a design note, then B5 and B9 on the owner's board | design: `opus`; `fable` review |
| D2.17 | **Faster SD under Linux (UHS-I).** Linux and U-Boot run SD high speed at 3.3 V, 50 MHz (24.6 MB/s measured on the owner's board, 2026-12-04). UHS SDR50/SDR104 needs the 1.8 V switch: Altera's DE25 tree drives the SD level shifter through a `regulator-gpio` `vqmmc` on `<&portb 3>`, which our DTS leaves out, and `no-1-8-v` comes off. There is no `vmmc`, so a failed switch wedges the card until a power cycle ([`de25-uboot.md`](de25-uboot.md) §5.1) | a test DTB on the owner's board: both bench cards (SanDisk Ultra A1, ASTC) reach UHS under Linux on 20 cold boots, a full-card `dd` is clean and faster, and U-Boot (no UHS) still boots after each warm reboot | inline; `opus` review of the regulator wiring |
| D2.18 | **A steerable HDMI pixel clock from the Si5332.** The board's clock chip answers on the FPGA's `CAM_I2C` and V16 was trimmed live by ±10 to ±1000 ppm and back on the owner's board on 2026-12-09, behind a write guard ([`de25-si5332-overview.md`](de25-si5332-overview.md), [`de25-si5332.md`](de25-si5332.md) §9.2). Pending the owner's decision: the pin swap (`pll_pix` alone on V16, the rest on BF23) and the per-mode plan (reconfigure `pll_pix` per video mode, trim V16 for the rest). Both compile, neither has run on a board; the reconfiguration sequencer is not built ([`de25-clocks-inventory.md`](de25-clocks-inventory.md) §4.4, §5). A second-board check is requested on #318. Not built: the loop for `vsync_adjust=2` and the host Main restoring V16 before a core load | the read-only dump matches on a second board; after the owner's decision, the pin swap runs on a board and a trim moves only the HDMI frame rate | tracked here; built in the Template fork |

**Rules and open points for the rows above.**

- **D2.9 guard.**
  - It finds the core's hash offset by parsing the file (pointer at `0x408`) and compares it with
    the manifest's `hps_io_hash_offset` ([`de25-quartus.md`](de25-quartus.md) §6).
  - It must compare against the phase-1 that is running, which after a flash write may not be the
    one in the flash (ADR 0035 B8).
  - It must also cover a core already running, because a warm reboot keeps the loaded fabric.
  - The SDM refuses a core built for a different SDM firmware version even with a matching hash
    (error `0xf0010056`, [V] #318 2026-12-01), and through Linux the refusal hangs the service layer for good
    ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12). So the check needs the firmware
    version too (a `generation` key, ADR 0036 §7). The shipped guard compares the hash only
    (`board/mister/de25nano/de25-boot-core.cmd`); the version check is owed, in D2.11's loader too. The running version
    is readable through BL31's `INTEL_SIP_SMC_FIRMWARE_VERSION` (the service layer's
    `COMMAND_FIRMWARE_VERSION`); its encoding needs one readout per version. The kernel hang is a
    candidate upstream fix.
  - Whether a refused load leaves the SDM healthy decides how strong the check must be: bench
    order, step 6.
  - Relocated U-Boot runs from inside `mister-core@b0000000`, so the boot core must not write to
    that window before Linux starts. Alternatively U-Boot moves below it
    ([`de25-uboot.md`](de25-uboot.md) §6.3).
  - First board: record the address in U-Boot's `Loading Device Tree to` line. It must be below
    `0x9DF0_0000` ([`de25-uboot.md`](de25-uboot.md) §11); the #318 notice about it is done.
- **D2.10 write.** The known-image gate is in `de25-qspi/flash.scr`: it reads the flash twice,
  compares, and saves the old image to p1 as `de25-qspi/saved-<crc32>.rpd` before it erases.
  B4's order must cover the four SDM firmware sections (`0x0`–`0x1E8FFF` on the factory image),
  not only the phase-1; after a power cycle the running firmware version confirms the write took
  (ADR 0035 B4). Self-flash is the user path (ADR 0036 D4).
- **D2.11 interface.** The loader takes only a bare file name under `/lib/firmware`
  (`package/de25-fpga-load/src/de25-fpga-load.c`), and cores live in folders on the exFAT
  volume. Decide the interface a host needs (the bitstream as written data, or a path) before a
  host is written against it.

### Tasks, 2026-12-09: the critical path

In order. Items 6 to 8 and 12 can run side by side on the owner's board once 5 is done; 9, 10
and 14 are desk work beside them.

| # | Where | What | Needs |
|---|---|---|---|
| 1 | D | Accept or amend ADR 0036; read the 26.3 release notes' device-support table and the Quartus licence's output-file clause | — |
| 2 | O | Recovery drill and factory archive (bench order, steps 1–2) | the board |
| 3 | O | ADR 0035 B0 (d) on Windows; B1, the fuse status | 2 |
| 4 | O | B4 timed on scratch data at the U-Boot prompt; B8.1 and B8.2 (`sdmflash reconfig 0` on the factory flash, nothing written); then the first boot of the card on the factory flash: the write (B8.3 reset; B8.4 to B8.6 on a second write), the LED pattern, Altera's SPL loading our `u-boot.itb` afterwards, then the cold and warm matrix | 2 |
| 5 | D, O | Hash test 2 (B2b); declare base generation 1 | 1, 4 |
| 6 | O | D2.9: U-Boot loads the Menu core, the guard, a failed load still boots, the picture (scan-out block at LW `0x1_2000`, framebuffer at `0xA100_0000`, pixel phase) | 5 |
| 7 | O | Main on the DE25: adopts the Menu core, draws on `/dev/fb0`, the fabric DDR master stops before reboot and shutdown | 6 |
| 8 | O | D2.11: the loader's interface, a 20-load loop, a truncated file, settle times, the quiesce contract | 5 |
| 9 | D | D2.13: the core pipeline | 1, 5 |
| 10 | D | D2.14: the core template. The longest item; it sets the date | 5, 6 |
| 11 | D, O | D2.15: core loading from Main | 7, 8 |
| 12 | O | D2.10 write robustness: the write order and its window (B4), the known-image gate, a restore from the saved copy | 4, 5 |
| 13 | O | The power-cut campaign on the real installer step: at least 20 cuts at random points, each recovered by the documented procedure | 12 |
| 14 | D | The user docs filled with measured times | 2, 12, 13 |
| 15 | T | Acceptance: the board restored to factory, a release-candidate card, the user doc only, no serial. Then again with a deliberate power cut and the recovery guide | 13, 14 |
| 16 | D | ADR 0035 B7 closed; the first pre-release that writes the flash | 15 |
| 17 | later | D2.16 | 16 |

### Tasks, 2026-12-09: the bench order for the owner's first sessions

1. **Before any write:** read the device and JTAG ID over JTAG; verify-only against
   `golden_top_hps.jic`; read the flash back and archive it; record the board revision, the
   device name and the SW5 positions ([`de25-boot-chain.md`](de25-boot-chain.md) §6's rule).
2. **Recovery drill:** flash the factory `.jic` back with the stand-alone Programmer, timed,
   with MSEL at `001` and at `111`. MSEL `001` is known to work for JTAG flashing. This becomes
   [`user/de25-recovery.md`](user/de25-recovery.md).
3. **B4 on scratch data, before the real write** (owner, 2026-12-02). Delete
   `de25-qspi/write-on-boot.rpd` from p1, boot the card on the factory flash and stop at the
   U-Boot prompt (serial). Read the whole flash and keep it. Check that `0xC00000`–`0xFFFFFF` is
   all `0xFF`, then time `sdmflash` on that range with `timer start`/`timer get`: erase 4 MiB,
   write a pattern, read it back and `cmp.l`, erase it again. This exercises `sdmflash` and TF-A
   v2.16.0's asynchronous calls on hardware while no boot data is touched. Scale the times to
   the full 16 MiB erase and the image write, then put `write-on-boot.rpd` back.
4. Boot the card again. The first boot now writes the flash: watch the HPS
   LED (blinking = working, steady = done, slow blink = stopped before erase, fast blink = failed
   after erase), power-cycle when asked, and keep the saved copy. Deleting
   `de25-qspi/write-on-boot.rpd` from p1 before that boot skips the write. Also B0 (d) on a Windows PC;
   B1.
5. After the write, every boot: does Altera's SPL load our `u-boot.itb` from the hidden p1, does
   `core.scr` load the Menu core, does the picture show, does Main adopt it? Cold boots and warm
   reboots. After each load from Linux, read sysid at `0x2001_0000`, not `0x2000_0000`: Altera's
   LW peripherals start at `+0x1_0000`, and an undecoded LW address may answer with a decode
   error (an SError). Three facts host programs need:
   - **`V16`'s real frequency.** Terasic's manual (Table 3-6) says `CLOCK1_50`, 50 MHz, from a
     clock generator; Altera's baseline calls it `pll_refclk_100` and its IOPLL assumes a 100 MHz
     reference with a 1:1 output. Count the heartbeat LED (LED 7, bit 22 of a counter on that
     clock) over ten seconds of video: about 119 blinks means 100 MHz, about 60 means 50 MHz.
     The Si5332's register plan sets that output to 50 MHz ([`de25-si5332.md`](de25-si5332.md) §13.3).
     The bridge-side system clock follows from it. The shell's 50 MHz `TICKS` check
     ([`de25-uboot.md`](de25-uboot.md) §15) is the U-Boot-side view [U].
   - **`h2f_reset` on a warm reboot, and on a watchdog reboot.** With a core whose counter is
     reset by `h2f_reset`, read it, reboot, read it again; repeat with a reboot forced by the
     watchdog (open `/dev/watchdog`, stop feeding it). A small second value proves the fabric
     reset happened; the fabric itself survives a warm reboot.
   - **`nINIT_DONE` around a load from Linux.** A core that counts `nINIT_DONE` (user-mode entry)
     transitions into a register read after the load shows whether it asserts after every load,
     including over a running core after a warm reboot, and whether it does so before the FPGA
     manager reports `operating`. A fabric reset gated on it depends on the answer. In Altera's
     baseline the bridge clock's PLL is held in reset by `nINIT_DONE` [U].
6. Hash test 2, then the HDMI checks ([`de25-uboot.md`](de25-uboot.md) §15, what is owed on hardware).
7. **Fan and thermals.** First on the current card, before the fan-curve Menu core: the fan's
   sound and speed from power-on (the AMC6821's own default, one fixed duty with no temperature
   loop), and `sensors` (the SDM die temperatures and voltages, kernel patch 0104) idle and under
   a core load. Then with a Menu core built from the framework's `de25-fan-curve` commit
   (`e510d0a`), which starts the AMC6821's auto temperature-fan mode from the first HDMI walk:
   - STATUS bit 9 (`0x1_2024`) reads 0: the fan controller ACKed all ten writes.
   - The fan follows temperature: quieter than before at idle, faster under load. If it does
     the reverse, CONF1's PWMINV is wrong for this board (bit 3, `0x79` → `0x71`).
   - The lowest duty (30%) does not stall the fan, and it spins up from cold.
   - The remote reading against the SDM die temperature: the table assumes the AMC6821's raw
     remote reads about 21 °C above the die, per Terasic's demo; the curve's start (68 °C raw)
     moves with the real offset.
   - The ARMv8 Crypto Extensions: `aes pmull sha1 sha2` in `/proc/cpuinfo` on all four cores.
8. A deliberately mismatched core, several times, then a matching one.
9. The rest of B4 (the write order and the exposed window; erasing only what the image needs,
   not all 16 MiB, would shrink it), the reset after a write (B8: steps B8.1 and B8.2 belong
   before the first write, the rest after it), the
   loader's 20-load loop, and the power-cut campaign.

**The tester's board** stays the second unit and the Quartus 25.1.1 reference, and becomes the
factory-state acceptance board (critical path, item 15). Two cheap questions for it: which MSEL
position its two JTAG flashes used, and `printenv qspi_clock` at the U-Boot prompt on the factory
flash (non-zero means the factory SPL already took the flash from the SDM).

### Tasks, 2026-12-09: open items on the scan-out contract

The Menu core's scan-out block must meet the contract in
[`de25-fabric-interface.md`](de25-fabric-interface.md) §6. Open on a board:

| ID | Open | Where it is written |
|---|---|---|
| H1 | **A core load and a warm reboot with the reader running** (`CTRL` 1). The rule "write `CTRL` 0, wait for idle" is in place; what happens without it has never been tried, and an abandoned burst may hang the HPS | [`de25-fabric-interface.md`](de25-fabric-interface.md) §4, §6 |
| M4 | **1080p throughput.** Check `STATUS` bit 0 (underrun) after ten seconds at 1920×1080 | [`de25-fabric-interface.md`](de25-fabric-interface.md) §6 |
| L5 | The bridge state after a truncated core; the bench result is unreported | [`de25-fabric-interface.md`](de25-fabric-interface.md) §4 |
| L6 | The ADV7513 init has no I2C bus clear. Not damaging; for the shell's owner | — |
| — | Needs a board: the ADV7513 ACK (`STATUS` bits 7, 8), F2SDRAM reads (`STATUS` bit 1), a rehearsed JTAG restore before any `.jic` of ours | bench order, steps 2, 5 and 6 |

### Tasks, 2026-12-08: core ports in design

*Both ports have shipped pre-releases since: SNES 2026-12-18, N64 2026-12-19.*

Each spec lives on its fork's branch; no RTL, builds or board runs yet. Each lists the owner decisions it waits for.

| Core | Branch (fork) | Base | Spec | Main point |
|---|---|---|---|---|
| N64 | `mcfbytes/N64_MiSTer` `de25-n64` | `a3139ec` (release N64_20260726) | [`de25/SPEC.md`](https://github.com/mcfbytes/N64_MiSTer/blob/de25-n64/de25/SPEC.md) | RDRAM on `DDRAM2`; a DDRAM2 latency bench gates the first game run; the DE25 Main must copy cart ROM, IPL and 64DD images to the DE25 DDR layout |
| SNES | `mcfbytes/SNES_MiSTer` `de25-snes` | `c61bfd4` (release SNES_20260823) | [`de25/SPEC.md`](https://github.com/mcfbytes/SNES_MiSTer/blob/de25-snes/de25/SPEC.md) | the SNES SDRAM controller on the 1.8 V parts, swept with a MemTest variant first; all coprocessors in one image (M20K tight) |

Saturn waits for SDRAM add-on boards: each 3.3 V 40-pin GPIO header fits one MiSTer SDRAM board (36 pins), so three buses
are possible, but the framework refuses `MISTER_DUAL_SDRAM` on the DE25 today and Saturn's fit is the larger risk.

### Tasks: Phases D3 and D4 as planned in 2026-08

**Phase D3, parity (produces L2).**

Scoped properly when the upstream framework defines fb/audio/core-loading. Standing shapes,
sized now so the plan is costable:

- **D3.1 Patch-series port** — pipeline per D0.3-portable patch: `sonnet` rebase leg →
  compile-check leg → `opus` review of the handful with conflicts. ~30–40 agents ⚠ size.
- **D3.2 Package audit on aarch64** — pipeline over the packages targeted at DE25:
  `haiku` build-config leg → `sonnet` verdict. azcopy is **excluded from the DE25 set**
  (owner disposition 2026-08-19: Microsoft publishes linux-arm64 binaries, so we do not
  package or publish it there; the DE10 armv7 pipeline is untouched). ~25 agents ⚠ size.
- **D3.3 Services/overlay parity** — one `sonnet` leg per existing `docs/*-parity.md`
  (~10), each re-deriving its subsystem for DE25 → `opus` synthesis. ~12 agents.
- **D3.4 Update channel implementation** — per plan §4.2. Small code, maximal care:
  `opus` implement → `fable` adversarial verify ×3 on the board-identity assertion and
  every flash step (this is the board-fatal path) → hardware dry-run with
  `--run-only` + a deliberately mismatched db to prove the assertion fires.
- **D3.5 Installer / full-SD analogue** — re-derive ADR 0020 for the D0.1 layout.
- **D3.6 RT evaluation on big.LITTLE** — measurement-first (cyclictest matrix across
  CPU/IRQ placements) before any variant fragment exists; feeds DP-6 ADR.

**Phase D4, decision points to ADRs.**

Owner dispositions are in plan §6: DP-4/DP-5 decided, DP-1/DP-9 decided in direction, the rest
tabled. Only tabled DPs graduate here: DP-2/3/8 with D3.4, DP-6 with D3.6, DP-10 with L0/community
adoption. DP-9's direction is validated by D0.2, and DP-1's residual (MiSTer-binary inclusion)
waits on adoption (D2.7). Uniform shape: **judge panel** — 3 `opus` independent position drafts
(different priors: conservative / mainline-first / robustness-first) → `fable` synthesis into a
Proposed ADR → owner decides. ~4–5 agents per DP. Never batch multiple DPs into one workflow;
each is a separate decision with its own evidence base.

## Publishing DDRAM2 and the PSX core: the plan and its checks (2026-12-06, done 2026-12-07)

Moved on 2026-12-23 from [`de25-ddram2-publication-plan.md`](de25-ddram2-publication-plan.md), which keeps the measured results. The plan was carried
out on 2026-12-07: Template `de25-framework` (`01f868c`) and `de25-framework-diag` (`03f9b08`), PSX
`de25-psx-20261206` (`4f02cfd`), MemTest `de25-memtest-20261206` (`fe359be`). The text below is as written before
that. Branch names, "local" and "does not exist yet" describe 2026-12-06. The two per-core packages it names were
merged into `package/de25-cores` on 2026-12-14 (`d581039`), and `de25/core_casc` was replaced by `de25/core_up` when
route A came (2026-12-15).

### What exists

| Repository | Local branch | On top of | Content |
|---|---|---|---|
| `Template_MiSTer` | `de25-fw-ddram2-casc`, tip `3c22673`, to publish as `de25-framework` | the published `de25-framework` (`e510d0a`) | seven commits, the last two `de25/core_casc` and the board results in the README. The first five (to `b6963bf`, local `de25-fw-ddram2`): `PLL_REFCLK`/`PLL_REFRST` and `de25/vid_mhz`; `HDMI_TX_CLK` at 5008 ps; `DDRAM2`; a fix to `tb/de25/lp4b.sh`'s verdict under Icarus 12; `de25/vid_alt_mhz`, a second fixed rate and the clock selector |
| `Template_MiSTer` | `de25-framework-diag`, tip `4d1e44e` | the tip above | one bench commit (`c69304c` on the older tip is the same before the move): `MISTER_DE25_PROBE`, the PLL frequency and lock words and the scaler's read timing. With the macro off the DE25 text is the same |
| `PSX_MiSTer` | `de25-psx-r4-casc`, tip `6dc4262`, to publish as `de25-psx` | the published `ocram-trims-psx` (`96b573d`) | nine commits, below: the release (build `r4`). The first seven are `de25-psx-r2` (`f5ce33b`, build `r3`), the fallback |
| `PSX_MiSTer` | `de25-psx-r3-diag`, tip `a31acd0` | `de25-psx-r2` | two bench commits: the Template diagnostic branch's files, then the core's probe words with the macro on (build `r3-vbp2`; `r3-vbp`, which ran on the board, is the same probes before a tidy-up) |
| `PSX_MiSTer` | `de25-psx-r1`, tip `b452420` | `ocram-trims-psx` | the first six with the SDRAM at CL3, one cycle slower per access, and no PAL: the fallback only |
| `MemTest_MiSTer` | `de25-memtest-r1`, tip `06b4611` | upstream `master` (`86f8956`) | three commits: the Template's `sys/` as the DE25 work was cut from it; the framework at the Template tip above; the DE25 revision at the PSX core's SDRAM setting (CL2, 101.5625 MHz, the same clock phase). Build `r1` |
| `MemTest_MiSTer` | `de25-memtest-vidfix` | upstream `master` | the bench line on an older framework copy. `d436f20` is what is on the bench card as `MemTest_20261206`; its tip adds a host-readable counter. Not for publication |
| `MemTest_MiSTer` | `de25-memtest-r2-casc`, tip `273796b`, to publish as `de25-memtest` | upstream `master` (`86f8956`) | five commits: the three of `de25-memtest-r1` below, then the framework's `de25/core_casc` files and the tester on the cascaded clock (build `r2`) |
| `PSX_MiSTer`, `MemTest_MiSTer` | `de25-psx-cascade-pix-trial`, `de25-psx-casc-pix-diag`, `de25-memtest-casc-trial`, `de25-psx-cascade-trial` | | the cascade's trial branches, bench only |
| this one | uncommitted | `master` | `package/de25-psx-core`, its `Config.in` line and defconfig line, pinned to a tag that will not ship; the draft above replaces it |

The PSX branch, oldest first:

1. `sys, de25:` the framework, copied from the Template revision the message names.
2. `rtl:` integers that can be negative no longer reach `numeric_std` `NATURAL` operands. Shared
   with the DE10 build; a correctness fix under Quartus Prime Pro's stricter reading.
3. `de25:` Agilex 5 forms of the core's RAMs.
4. `rtl/sdram.sv:` the board's SDRAM at CL2 and the DE10's access cost; CL3 is a bench macro.
5. `PSX_DE25:` the project, without the fabric memory.
6. `de25:` the video RAM in `DDRAM2`; the savestate slots stay in `DDRAM`.
7. `de25:` the video clock at the PAL rate for a PAL disc, from a second fixed PLL and a
   selector ([`de25-core-clocks.md`](de25-core-clocks.md) §7.3).
8. `sys, de25:` the framework's `de25/core_casc`, the seven files of the Template commit that
   adds it.
9. `de25:` the core clocks from a reference `pll_pix` makes, 11.2 ppm below the DE10's
   ([`de25-core-clocks.md`](de25-core-clocks.md) §7.2). The tip, `6dc4262`, build `r4`.

Each commit builds on the one before, and `tb/de25/de10_same.sh` passes on the tip (355 checks):
every difference in a file the DE10 build reads is inside `MISTER_DE25`. `tb/de25/psx_sdram.sh`
runs the SDRAM controller as the DE10 builds it beside the DE25 build on one random traffic:
over 300,000 requests every SDRAM pin and every output is the same in every cycle.

#### Checks run so far

| Check | Result |
|---|---|
| Template `tb/de25/run.sh`, shell arms C, P, Q and S | pass, including the new status words |
| Template `tb/de25/lp4b.sh` (shell path and splitter) | pass; its three mutants each turn it red |
| Template `tb/de25/de10_same.sh` | pass, 325 checks |
| Template `tb/de25/top.sh` | pass (15 arms) on the branch tip `b6963bf`, and before it on the `DDRAM2` commit with the audio fix. It has no arm with the memory built |
| Template `lint-a5.sh` before the fit | pass |
| Template build, memory off, one commit before the tip | pass: no negative slack, `HDMI_TX_CLK` setup +0.310 ns and hold +0.797 ns at the usual site and 5008 ps, HPS IO hash unchanged |
| PSX `tb/de25/de10_same.sh`, `lint-a5.sh` before the fit | pass |
| PSX builds `r1` (CL3), `r1-vbp` (CL3 with the probes) and `r2` (CL2) | pass: no negative slack, `HDMI_TX_CLK` setup +0.083 ns and hold +0.942 ns in `r1` and `r2`, HPS IO hash unchanged, about 44,240 ALMs (95%) |
| `r1` and `r1-vbp` on the board | the audio fix passes: `STATUS` bit 7 set, both ports open, the audio PLL locked at 24.576 MHz. No picture or sound checked by eye yet |
| `r2` on the board | the same checks pass (`STATUS` bit 7 set, both ports open, no error bits), and it ran 75 s at the BIOS |
| The SDRAM at CL2 on the board, with MemTest's bench build at `r2`'s setting | pass: 112 passes over 128 MB, 0 errors (243 with the day before). This covers the chips, the pins and the clock phase, not the PSX core's controller |
| MemTest at CL2 (`de25-memtest-vidfix`, `d436f20`) on the board | pass: 2 minutes on the screen, no errors |
| PSX build `r3` (CL2 and PAL, `f5ce33b`) | pass: no negative slack, `HDMI_TX_CLK` setup +0.130 ns and hold +0.907 ns, HPS IO hash unchanged, 44,131 ALMs (94%), 8 of 11 PLLs. sha256 `1562e756…f1644a` |
| `r3` on the board, the bench checklist | pass, below, but for the "DDR3 Framebuffer" option |
| MemTest `r1` (the clean branch, `06b4611`) | builds: no negative slack, HPS IO hash unchanged, the same PLL setting and sites as the build above. sha256 `e5b6b51e…ed95b9`. On the board: 2 minutes on the screen, no errors |
| The closer core clock, PSX build `r4` (`6dc4262`; the trial build `casc6` is the same file) | builds: no negative slack with the `permit_cal` path untimed, `HDMI_TX_CLK` setup +0.137 ns and hold +0.904 ns, HPS IO hash unchanged, 44,293 ALMs (95%), the same eight PLL sites. sha256 `a2f36071…0a2ee8`. `de10_same.sh` and `lint-a5.sh` pass. On the board: below |
| The closer core clock, MemTest build `r2` (`273796b`; the trial build `r2c` is the same file) | builds: no negative slack, `HDMI_TX_CLK` setup +0.344 ns and hold +0.771 ns, HPS IO hash unchanged. sha256 `64a9dc52…c28c31`. On the board: 2 minutes on the screen, no errors |
| The closer core clock with the bench probes (`casc6p`, `casc6p2`) | two fits miss `HDMI_TX_CLK` setup, by 0.089 and 0.110 ns at the hot corner; everything else meets. Usable on the bench for the PLL words, not a pass |
| Template tip `3c22673` and the diagnostic tip `4d1e44e` | `de10_same.sh` (327 and 329 checks) and `lint-a5.sh` pass; the IP generator's new branch checked against the trial's parameters; with the probe macro off the diagnostic branch preprocesses to the clean tip's tokens. No bench arm has the cascade macro. `tb/de25/top.sh` passes on `3c22673` (15 arms) |

The Template tip differs from the built commit only inside the memory's own `ifdef`, in
documents, in `lp4b.sh`, and in the IP generation for a project that has `de25/vid_alt_mhz`
(the Template project has none).

### The order

| Step | Where | What | Before it |
|---|---|---|---|
| 0 | bench | the release build on the board | `r4` boots a game; a PAL disc and the memory card are owed on it, and a cold power-on on any build |
| 1 | `Template_MiSTer` | `de25-framework` moves forward by seven commits, a fast-forward from `e510d0a` to `3c22673`; the diagnostic branch `de25-framework-diag` (`4d1e44e`) beside it | step 0; the owner's approval |
| 2 | `PSX_MiSTer` | the branch `de25-psx` (`6dc4262`) is pushed; a release tag `de25-psx-YYYYMMDD` carries `PSX_DE25.core.rbf` and `.json` | step 1, so the commits can cite a public revision |
| 2m | `MemTest_MiSTer` | the fork is made; the branch (`273796b`) is pushed; a release tag `de25-memtest-YYYYMMDD` carries `memtest_DE25.core.rbf` and `.json` | step 1 |
| 3 | this repository | `package/de25-psx-core` and `package/de25-memtest-core` pin the tags and hashes; `Config.in` and the defconfig select them | steps 2 and 2m |
| 4 | releases | a `de25-test-YYYYMMDD` card with PSX in `_Console` and MemTest in `_Utility` | step 3; the card boots on the bench |
| later | `Menu_MiSTer` | sync `sys/` from the Template, rebuild, new `de25-menu-*` tag, new pin here | its next release; see the decisions |

Step 3 goes straight to `master`: it is DE25-only and changes nothing for the DE10-Nano.

The names are the owner's, approved on 2026-12-06. Three of them are already taken locally by
older work, so each push names its commit, not a local branch: the local `de25-framework` is
another worktree's and behind the published branch, the local `de25-psx` (`5a69451`) and
`de25-memtest` (`a4aa6da`) are earlier unpublished lines. 
The PSX and MemTest commit messages name the Template revision by its commit and by the local
branch name it had (`de25-fw-ddram2`, `de25-fw-ddram2-casc`). The commits are the same ones
that become `de25-framework`; only those two names will not exist in public.

**MemTest's fork.** `mcfbytes/MemTest_MiSTer` does not exist. The plan: fork
`MiSTer-devel/MemTest_MiSTer`, push the branch (five commits on upstream `master`), tag its
tip, and attach the `r2` build's two files with their sums. The branch's first commit replaces `sys/` with
the Template's, as the DE25 work started from it, so the framework commit after it is the same
kind of copy as in the PSX branch and `de10_same.sh` passes against that first commit (323
checks). That first commit changes what the DE10-Nano project compiles; the DE10 project was
compiled once to check it (see the known gaps).

#### Step 0 in detail

On the fixed build, in this order. Done on `r3` on 2026-12-06 unless a line says otherwise:

1. `STATUS` bit 7 is set and `DDR_STAT` shows both ports open. This proves the fix.
2. `SHELL_STAT` shows ready, and `CRAM_STAT` shows the core's port open with no error bits.
3. A game boots from the BIOS, with picture and sound.
4. Savestates: save, reset, load. Main's side is unchanged, so this checks the address steer.
5. "DDR3 Framebuffer" on and off: the scaler reads the core's frames from the fabric memory.
   The picture is broken; see below.
6. A warm reboot of the HPS with the core loaded, then the same game. Run on the earlier
   builds, not repeated on `r3`.
7. A cold power-on, then one load: calibration time. Not yet measured with the shorter
   calibration. Still owed.
8. The probe variant: the audio PLL's lock and frequency words, and the scaler's tear figures.

### Decisions for the owner

1. **The SDRAM: decided, and the gate passed.** The owner ruled on 2026-12-05 that the release
   matches the DE10's SDRAM access cost. So the release is the CL2 form (`de25-psx-r2`), which
   takes a request in the cycle the DE10 does. The clock's cycle is 9.85 ns and the chip is
   rated for CL2 down to 10 ns, so the gate was a pass on the board. MemTest at the same setting
   passed on 2026-12-06 and a game plays on `r3`. CL3 stays as a bench macro.
2. **One `HDMI_TX_CLK` phase for every core.** The phase is a property of a generated IP that all
   projects share, so it moved from 4840 ps to 5008 ps for both video PLL sites. The Menu picks
   it up at its next sync. The alternative is a per-project phase, which the build tools do not
   have today.
3. **The Menu's own framework changes.** The released Menu (`de25-menu-20261204`) changed
   framework files in ways the Template does not have: the scaler's output is on from reset, and
   there is a bench probe for the scaler's reads. Either they go into the Template before the
   Menu's next sync, or the sync would drop them. (Its 2 KiB scaler bursts are a setting of the
   Menu's own project and are not affected.)
4. **Names: decided.** Approved on 2026-12-06: Template branches `de25-framework` (the clean
   one, a fast-forward) and `de25-framework-diag`; PSX branch `de25-psx` and tag
   `de25-psx-YYYYMMDD`; MemTest tag `de25-memtest-YYYYMMDD`; the card `de25-test-YYYYMMDD`. The
   date is still to fix. MemTest's branch name was not given; `de25-memtest` is assumed.
5. **PAL: decided and done.** The owner ruled on 2026-12-06 that PAL goes in before the
   release. A second fixed video PLL (50 MHz x 83 / 2 / 39 = 53.205128 MHz, 32 ppm above PAL's
   53.203425) and a selector driven by the core's region flag are in `r3`, and a PAL disc ran
   on the board at 49.9 fields a second ([`de25-core-clocks.md`](de25-core-clocks.md) §7.3).
   The DE10's third rate, 85 MHz while fast-forward is held, is not built: it would be a third
   PLL and selector input for a convenience. The release notes say so.
6. **Whether the PSX release waits for a cold power-on run.**
7. **The core clocks: decided.** One PLL from 50 MHz gives -432 ppm (`r3`). The owner asked for
   a trial of a second PLL stage on 2026-12-06 and, after it ran on the board, chose it for
   the release: PSX `r4` and MemTest `r2`, -11.2 ppm
   ([`de25-core-clocks.md`](de25-core-clocks.md) §7.2). It adds one opt-in piece to the
   framework (`de25/core_casc`). With it the core clock is right only while the HDMI pixel
   clock stays at 148.5 MHz, and one path between the two PLLs is declared untimed.
8. **"DDR3 Framebuffer": decided.** It ships as a known problem (above).
9. **Publishing.** Approved and done 2026-12-07 (status line at the top).

### Known gaps

- A cold power-on followed by a first load has not been run on `r3` or `r4`.
- On `r4`: a PAL disc and the memory card have not been run, the PLL lock words have not been
  read, and no session longer than a few minutes has been played.
- `HDMI_TX_CLK`'s setup margin is thin, +0.13 ns in `r3`, and it moves between fits. Two fits of
  the bench probe variant on the closer-clock trial missed it by 0.09 and 0.11 ns at the hot
  corner (the pixel clock's network came out 0.25 ns different); the clean variant of the same
  trial met it by +0.14 ns. `build.sh` reports it each time, so a release build cannot miss it
  unseen, but a core this full can need a second fit.
- "DDR3 Framebuffer" shows a broken picture (above). Fast-forward does not speed up
  ([`de25-core-clocks.md`](de25-core-clocks.md) §6). Video filters, gamma and shadow masks
  are not loaded by Main for this board yet.
- The DE10-Nano project of the MemTest branch compiles (Quartus 17.0.2), but one path inside
  the tester's own SDRAM data register misses its 167 MHz constraint by 0.8 ns in that fit;
  upstream's tree met it by 0.08 ns. The path is not in `sys/`. A DE10 release from that
  branch would need a different fitter seed; none is planned from it.
- `tb/de25/top.sh` has no arm with the memory built. The shell path is covered by `lp4b.sh` on a
  stand-in for the controller.
- The Template's `docs/DE25-PIXEL-CLOCK.md` still gives 4840 ps and the old lint window in three
  places. Another line of work owns that file.
- A Template branch for the pixel-clock work touches the same lint lines as the phase commit; the
  second to merge resolves it by hand.
- The Template's "not yet shown on a board" lists predate the December bench runs.
- No PLL's lock is reported to the host. The fault above would have been one register read.
- `CRAM_STAT` bit 0 has not been seen set on hardware.
- MemTest's fork does not exist yet, so its branch, tag and package are local drafts.
- The Template has no bench arm with `MISTER_DE25_CASC`: the cascade is checked by the two
  cores' builds and on the board, not by a simulation.

## Status lines and plans dropped from the fabric documents, 2026-12-23

What each document said before the cleanup, where it no longer held:

- **`de25-quartus.md`, 2026-12-02:** "None of this has run on a board yet", and "no core has been ported here". The first
  separately compiled core ran on the owner's board on 2026-12-04. The Quartus helper scripts were in this repo's
  `fpga/de25-base/tools` until they moved to the framework (`git show 1487d75:fpga/de25-base/tools/<name>`).
- **`de25-fabric-interface.md`, 2026-12-09:** the fabric memory was "planned, not shipped" (PSX had shipped with it on
  2026-12-07); the output was "a fixed 1080p60" (until route A, 2026-12-15); the pair page and the shell map were
  "not yet run on a board". An open item asked how a host should hand over cores that live outside `/lib/firmware`: Main copies
  them to `/run/fpga`.
- **`de25-fabric-lpddr4.md`, 2026-12-06:** "the shell is written, the bench is in progress; nothing here is in a released
  image". PLL sites then, for a core with the memory: video PLL `IOPLL_X63_Y0_N0` (moved from `N84`), audio PLL
  `IOPLL_X121_Y6_N846`, DDR-clock PLL `IOPLL_X106_Y53_N346`, with `IOPLL_X121_Y31_N846` and `IOPLL_X1_Y3_N346` free.
- **`de25-memory-interfaces.md`, 2026-12-05 to 12-07:** "a DE10 bench run has not been approved", so no DE10 figure was
  measured; the DE10's `DDRAM` latency was measured on 2026-12-22. "Whether a release uses CL2 or CL3 is not decided":
  CL2, decided 2026-12-05 and released 2026-12-07.
- **`de25-core-loading.md`, 2026-12-09:** the wedge of the SDM mailbox by sensor polling was "cause not isolated".
  Found and fixed in BL31 on 2026-12-23 (`155003f`).

## PSX SDRAM: why MemTest was first planned at CL3 (2026-12-05)

The first plan for the card's MemTest core was the PSX core's then setting, 101.5625 MHz at CAS latency 3. The
reasoning: a test at CL2 is outside the chip's rating, so a board that failed it would not be faulty and might run the PSX core
without error, while a pass at CL3 means the setting in use works. The owner then ruled that PSX must have the DE10's access
cost, which needs CL2. MemTest followed, so that it still tests the setting in use. Both were released at CL2 on
2026-12-07. The CL3 form of the PSX controller was selected by:

```verilog
`ifdef MISTER_DE25
localparam CAS_LATENCY = 3'd3;
`else
localparam CAS_LATENCY = 3'd2;     // 2 for < 100MHz, 3 for >100MHz
`endif
```

A bench build of MemTest (`de25-memtest-diag`) put its result in scan-out word 11, `{0xE7, passes 7:0, errors 15:0}`, for
runs nobody watched.

## The clocks before route A (until 2026-12-15)

Every framework PLL ran from V16 through a clock gate. BF23 and DJ35 were unused.

| Clock | Source then |
|---|---|
| `clk_br` | V16 through a gate |
| `CLK_50M` | V16 through a second gate |
| `clk_ddr` 100 MHz | `pll_ddr`, reference `clk_br` |
| `clk_hdmi` 148.5 MHz, fixed | `pll_pix`, reference `CLK_50M`, at `IOPLL_X63_Y0_N84` (IO96B) |
| `clk_audio` 24.576 MHz | `pll_audio`, reference `CLK_50M` |

The HDMI output was a fixed 60.000 Hz, so a core's 59.9 fields a second repeated a frame now and then. The PSX and
MemTest releases of 2026-12-07 took their core clock from a third output of `pll_pix` (`de25/core_casc`, 11.2 ppm low).
Route A refuses that, because `pll_pix` now changes with the video mode; `de25/core_up` replaced it.

Bench branches of the route-A work that were never published: the first PSX image (0f40329, -11.189 ppm) and the
MemTest bench build (64847bd). The PSX image published as `de25-psx-20261215` was built from ce03a4e.

## The clock chip: what was owed on 2026-12-09

From `de25-si5332-overview.md` section 7, before anything was built:

| Piece | State then |
|---|---|
| The pin swap ("route A") | compiled and met timing; never run on a board |
| New pixel-PLL counters ("A1": M 60, N 1, C 20 from 49.5 MHz) | compiled; never run. Not adopted |
| The loop that trims V16 each frame | not built |
| The host Main's part: put V16 back to nominal before each core load and at shutdown | not built. The shell does the restore instead |
| Changing video mode by moving V16 by tens of percent | an idea on paper. Not adopted |
| More boards | owed |

## Boot documents, cleaned up on 2026-12-23

The boot guide, the boot chain, the U-Boot document, the card document and the two user pages were
brought up to the state of 2026-12-23. What they said before, where it is still worth knowing, is here.
Section numbers refer to those documents.

### Flash update and boot chain

- **2026-12-02 to 2026-12-04: written before the first run.** `de25-test-20261202` was published before
  anything in it had run on a board: the flash write, the Menu load from U-Boot, the picture, Main and
  TF-A v2.16.0. The owner's board ran all of it on 2026-12-04. Until 2026-12-23 some pages still said
  "not yet run on a board" for these steps.
- **The plan was a first boot that restarts itself.** `flash.scr` ends in `sdmflash reconfig 0`
  (2026-12-03), and the pages described the restart as the normal end, with the steady LED as the
  exception. The board answered on 2026-12-04: the SDM refuses the request (`0xc`). The pages now
  describe the power cycle as the normal end.
- **2026-12-04 to 2026-12-08: the slow blink on an updated board.** A card booted on a board that already
  held generation 1 could not open the flash (`0x81`), stopped with the slow blink and cost a power cycle.
  Commit `15c64cc` reads such a flash with `qspiread` and boots on.
- **The HPS LED under the factory flash was an open question** (is the pin muxed to the LED before our
  image is in the flash?). Checked from Linux on the owner's board, on the factory flash, 2026-12-04: it is.
- **RSU, from "does not fit" to "boots".** `de25-boot-chain.md` §8.4 first said that RSU does not fit in
  16 MB, then (2026-11-27) that it fits by size, with two open questions. ADR 0037 G2 built an image on
  2026-12-04, and ADR 0039 R1 booted one on 2026-12-17. No card ships it.
- **The JTAG recovery drill** was planned with MSEL at both `001` and `111`. It ran at `001` only
  (2026-12-04, 31 s, with the 26.3 Programmer and a readback of the board's own flash).

### U-Boot

- **2026-12-04: U-Boot 2026.07 became 2026.10** with Buildroot 2026.11 (commit `6575a96`). The first #318
  boots (2026-11-24) were on 2026.07.
- **Until 2026-12-04 the QSPI driver, the SPI-NOR stack and MTD were compiled out,** and our U-Boot device
  tree left the QSPI node disabled. The document called these the first two of three locks, and the device
  tree a further one. `qspiread` opened them for reading (commit `a2f6161`). Patch `0001` exists because
  the environment header did not compile without MTD.
- **`uboot.env` and `bootcmd` before 2026-12-17:** the default was `bootcmd=run distro_bootcmd` with
  `bootargs=console=ttyS0,115200 root=/dev/mmcblk0p2 rw rootwait`, and every boot went through
  `extlinux.conf` on p1.
- **`fdt_high`:** the source reading of 2026-12-01 said it was not needed, because `booti` reserves every
  no-map region of the kernel's device tree first. The board put the device tree inside the FPGA's
  reservation anyway (2026-12-04, on 2026.07 and 2026.10).

### The card

- **Until 2026-12-17 p1 was 512 MiB and held the installer payload,** and the image was about 555 MB. The
  installer copied from p1 to p2. Commit `921fb16` moved the payload to the shipped p2, cut p1 to 63 MiB
  and made U-Boot boot the kernel from the exFAT.
- **The `0x1c` partition type was chosen to hide p1 from Windows.** Windows 11 shows it anyway
  (2026-12-17). The user page said "Windows does not show that partition" until 2026-12-23.

## Linux side: moved out of the live documents, 2026-12-23

### Kernel configuration

From [`de25-kernel-config.md`](de25-kernel-config.md).

- **2026-10-19, 7.3 sizes.** 100 `=m` symbols, 98 `.ko.xz` files (3.4 MiB), `Image` 22.0 MB. The DE10 on
  6.18 at that time: 92, 91 files (2.23 MiB), `zImage` 9.0 MB (lz4).
- **2026-12-02, 7.4-rc5.** 109 `=m` symbols; 122 `.ko.xz` files, 109 in-tree plus 13 out-of-tree under
  `updates/`; `Image` 24,162,312 B; `/lib/firmware` 71 MB. All 500 setting lines (66 base, 434
  fragment) appeared in the resolved config, and all 42 patches applied unchanged (2026-11-30).
- **2026-11-17 to 2026-12-23, the Ethernet PHY.** The document said no source named the part, which is
  why five temporary PHY drivers were added. Terasic's rev B user manual names it: KSZ9031RNX.
- **CI wiring section, removed 2026-12-23.** The page had a §11 on the CI use of the removed no-op
  check script.

### The SDM sensors, 2026-12-04 to 2026-12-23

From [`de25-dts-rationale.md`](de25-dts-rationale.md), [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md)
and [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md).

- **2026-11-17.** The driver was kept off, because under `intel,agilex-svc` it would read the Agilex 7
  sensor list.
- **2026-12-04.** Kernel patch `0104` gave it the Agilex 5 list.
- **2026-12-08.** Turned off again (`094130d`): polling it wedged the SDM mailbox that core loads use.
- **2026-12-23.** On again (`155003f`), with TF-A patch `0003` and kernel patch `0105`. The cause was in
  BL31. It answered "not ready yet" with an error, so Linux abandoned requests, and 32 of them blocked
  the mailbox. A sensor request during a core load hung the load with the bridges closed. Bench test: 25
  minutes of readings without a pause, 58 of 58 core loads.

### Statements hardware overtook

- **Core loading.** Until 2026-12-23 [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §11 listed the silicon
  revision and the SMMU's reset state as open. Test T0 had answered both on 2026-11-24.
- **Device tree.** Until 2026-12-23 [`de25-dts-rationale.md`](de25-dts-rationale.md) said the TF-A v2.16.0
  build had not run on a board. It had, on the owner's board, since 2026-12-04.
- **Vendor comparison.** [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) carried two status
  paragraphs that disagreed: "since tested" (2026-11-28) and "Nothing in this document has run on a
  DE25-Nano" (2026-11-17).
- **Three August desk studies** ([`de25-implementation-path.md`](de25-implementation-path.md),
  [`de25-reference-implementation.md`](de25-reference-implementation.md),
  [`de25-readiness-ledger.md`](de25-readiness-ledger.md)) and the patch audit
  ([`de25-patch-portability.md`](de25-patch-portability.md)) now open with what became of them.
