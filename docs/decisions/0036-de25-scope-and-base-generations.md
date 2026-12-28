# ADR 0036 — DE25-Nano: from a bare developer OS to a card that boots MiSTer; base generations

**Status:** Accepted (2026-12-28, by the owner; proposed 2026-11-28). **Generation 1 is declared** (D3): the
framework and all 71 cores of `de25-test-20261226` are built against it. *What accepting it does not claim:* D4's
conditions for a **user release** are not all met. Open are the power-cut campaign, the measured window, the rehearsed
recovery, and whose SPL ships. The RTL pipeline of D2 and D6 is planned; today the cores are built by hand, outside
this repo, with the same pinned tools.
**Amended 2026-12-02:** D2's base-design HDL row is retired. The phase-1 image is Altera's
stock `ghrd.hps.jic`, unmodified; the boot core is the Menu core, from its own repository; the
picture comes from U-Boot loading it. So this repo holds no HDL, and the RTL pipeline (D2.13)
builds no phase-1. [`de25-base-image.md`](../de25-base-image.md) records the retirement.
**Amends:** [ADR 0027](0027-de25-nano-multi-board-readiness.md) Decision 6 and
[`de25-nano-plan.md`](../de25-nano-plan.md) §2 (the layer model's "out of scope, permanently");
[ADR 0029](0029-de25-implementation-path.md) **D1** and **D2**. **Extends**
[ADR 0035](0035-de25-own-qspi-image-first-boot-flash.md), which stays the record for the flash
image and its bench gates.
**Source of record:** issue #318 (bench results to 2026-11-27); the independent review of
2026-11-28; hash test 1 (2026-11-28, §4); [`de25-quartus.md`](../de25-quartus.md).

Evidence tags as in [`de25-quartus.md`](../de25-quartus.md): **[V]** verified here or on #318's
bench, **[P]** vendor page or file, **[S]** search-snippet grade, **[U]** unknown.

## 1. Context

**The goal moved; the governing documents did not.** The owner's goal, in their words: "for a user
to be able to flash an SD-card and boot MiSTer as they currently do with DE10-Nano without having
to mess with JTAG or anything else." Near term: a basic UI, and loading cores from userspace. A
separate self-hosted pipeline builds the RTL artifacts, so the Buildroot build of the DE25 image
stays in the open.

The documents still say otherwise:

| Document | Says | The tree does |
|---|---|---|
| [`de25-nano-plan.md`](../de25-nano-plan.md) §2 | the framework port is "out of scope for this repo, permanently" | `fpga/de25-base/` holds base-design HDL |
| ADR 0027 Decision 6 | early releases are a bare developer OS with no MiSTer binaries | no longer the end state. *2026-12-02:* the `de25-test-20261202` card carries a prebuilt Main and the Menu core |
| ADR 0029 D1 | cores load through a DT overlay; U-Boot loading and RSU are out | U-Boot must load the boot core (ADR 0035 D2); the loader calls `fpga_mgr_load()` directly; RSU is back as an option (ADR 0035 D6) |
| ADR 0029 D2 | "no core loader" | `package/de25-fpga-load` |

**The fabric side has a binary interface the DE10 never had.** A core loads only over a phase-1
with the same HPS IO hash, and the hash moves with the base design and the Quartus version
(#318 T1). So "which Quartus" is an interface decision, to be made once, before anyone
publishes a core ([`de25-quartus.md`](../de25-quartus.md) §5).

**A board is coming to the owner's bench.** Until now every hardware result came from one remote
tester (#318).

## 2. Decision

**D1 — The goal is a card that boots MiSTer.** A user writes an SD card, powers on, and reaches a
MiSTer menu, with no PC step in the normal path. The bare developer OS of ADR 0027 Decision 6
stays what `de25-*` pre-releases ship until the pieces below exist; it is the first stage, not
the deliverable.

**D2 — What lives here, and what the image build may need.**

| Piece | Where | Built by |
|---|---|---|
| Linux image, U-Boot, TF-A, installer, loader module, user docs | this repo | the Buildroot build, in the open, **without Quartus** |
| ~~Our base-design HDL (`fpga/de25-base/`)~~ *(retired 2026-12-02: none; the phase-1 is Altera's)* | — | — |
| Base pair (phase-1 `.jic`, boot `core.rbf`) and their manifest | release artifacts | the phase-1 `.jic`: Altera's, stock. The boot core: the Menu core, from its own repository. *Planned:* **a separate self-hosted RTL pipeline**, with its owner's licences |
| Core template, Menu core, cores | their own repositories | their own builds, against a named base generation |
| A host program (a Main) | its own repository | its own build |

The Buildroot build consumes RTL artifacts as hash-pinned downloads, the way the DE10 build
takes the stock payload. It never runs Quartus and never needs a licence.

**D3 — Base generations.** A generation is the triple (exact Quartus build with patch level;
base design commit; HPS IO hash). The rules:

1. Publish the triple; never a version number alone.
2. **Generation 1** *(declared 2026-12-28)*: Quartus Prime Pro **26.3.0 Build 114**, no patches; Altera's
   `terasic-de25-nano-devkit/baseline-a55` at tag **`QPDS26.3_REL_BASELINE_PR`** (commit
   `8d88fc5`); HPS IO hash
   `DF9589F2122209AF6D453BEE8BA0DD18F3192FA556B0B6E245CD3CB1A8FE4B1F`. Why that is
   enough: hash test 2 (§4).
3. A core build fails if its `core.rbf` does not carry the generation's hash. The template fixes
   what Altera documents as hash inputs ([`de25-quartus.md`](../de25-quartus.md) §6).
4. Each published core carries a manifest: generation, hash, Quartus build, SHA-256. U-Boot
   refuses a mismatch with a readable message. The kernel's loader does not read the hash: there the SDM refuses the
   core, and the message is its status code. Its format is §7.
5. A generation is frozen for years. No Quartus update or patch is taken for convenience, and
   Altera's own later releases of the baseline are not followed.
6. A forced change is a new generation. Preferred bridge: two phase-1 images in the flash
   (RSU slots), so old cores keep loading while cores are rebuilt; otherwise a flag day
   ([`de25-quartus.md`](../de25-quartus.md) §7).
7. Nothing built against a generation is published before the generation is declared.

Why this base: it is Altera's own design for this board, already HPS-first with
`QSPI_OWNERSHIP HPS`; its licence is MIT-style with an Altera-devices-only condition, which
removes the Terasic-HDL question from ADR 0035 gate B7; and Altera publishes a prebuilt pair
with the same hash, so the generation has a public anchor **[P]**.

**D4 — Self-flash first** *(owner, 2026-11-28)*. "Self-flash first; anything else is pointless
for a broader userbase." The user path is the SD card plus the first-boot flash of ADR 0035 D4.
A JTAG flash is a bench and tester tool, and the documented recovery. Users are not asked to
flash over JTAG unless it is the only path, and they are told before the first boot what the
card does and what the JTAG fallback is. The release that first writes the flash needs all of:

- the write order and its measured exposed window (ADR 0035 gate B4);
- the first write done under the factory image, where the SDM owns the flash (gate B3);
- the reset after the write understood, and a power cycle asked for if one is needed (gate B8);
- a known-image gate: the installer writes only a board and a flash content it recognises. *Replaced 2026-12-01:* the
  whole old flash is saved to the card and checked first (ADR 0035 D4), so unknown contents are kept, not refused;
- the user told beforehand ([`user/de25-first-boot.md`](../user/de25-first-boot.md)), and a
  signal on the board during the window;
- a power-cut campaign on the owner's board, and the recovery guide rehearsed end to end
  ([`user/de25-recovery.md`](../user/de25-recovery.md));
- our own SPL in the image (gate B6), so the published `.jic` has complete source. *2026-12-28, owner:* test cards keep
  Altera's SPL, whose source is named in [`de25-uboot.md`](../de25-uboot.md) §14. Which SPL a user release carries is
  decided before that release.

**D5 — Two boards.** The owner's board takes everything destructive or visual: recovery drills,
every QSPI write experiment, the power-cut campaign, HDMI, the boot core, the first loader runs.
The tester's board is the second unit and, restored to factory, the "fresh user" for a
release-candidate card and the user docs. Order: [`de25-nano-tasks.md`](../de25-nano-tasks.md).

**D6 — Licences and the pipeline.** *(The pipeline is planned, not built. The licence rules apply now.)*

- Building for the DE25 needs two free licences, each FIXED to one NIC and valid a year
  ([`de25-quartus.md`](../de25-quartus.md) §3). No shared NIC ID is suggested anywhere; each
  user and each runner has its own, and no `.dat` is shared or committed.
- The pipeline is open in its inputs (HDL, scripts, the pin, the installers' hashes) and its
  outputs (artifacts with `quartus_pfg -i` output, SHA-256s, compile reports). Anyone can
  rebuild with their own licences and compare the hash.
- The Quartus container we build is not published: Quartus is not ours to redistribute.
- On a public repository the licensed runner never runs a pull request from a fork: protected
  branches or manual dispatch only.
- Our own HDL stays GPL-3.0-or-later. Nothing we ship signs bitstreams or programs fuses
  (ADR 0035 §3).

## 3. Consequences

- **New tasks.** D2.13 (RTL pipeline and artifact contract), D2.14 (core template and a Menu
  core), D2.15 (a basic UI and core loading from userspace), D2.16 (the update path for the
  flash) join D2.9–D2.11 in [`de25-nano-tasks.md`](../de25-nano-tasks.md).
- **The first `.jic` anyone flashes defines an interface.** After generation 1 is declared,
  changing the Quartus build, the HPS IP or the HPS-bank pins is a new generation.
- **`de25-base-image.md` §1–§5's recipe** (Terasic's GHRD on 25.3.1) is no longer the base. It
  stays as a recipe for a factory-design image; the base is §7's. *(2026-12-02: both retired with
  `fpga/de25-base/`; see the amendment above.)*
- **A yearly chore:** the pipeline's licences expire.
- **ADR 0027's gate "an upstream framework exists"** no longer gates D2 work here. MiSTer-facing
  conventions still belong to the upstream project; this repo produces work upstream may adopt.

## 4. Evidence, and what would reverse D3

| Test | Result |
|---|---|
| **Hash test 1.** The unmodified baseline, compiled in `de25/quartus-pro:26.3.0.114-agilex5`, reproduces Altera's published hashes | **Pass [V 2026-11-28].** HPS IO hash `DF9589F2…`, IO hash `9E82C9A1…`, both identical to Altera's `ghrd.core.rbf`; timing met. Steps: [`de25-quartus.md`](../de25-quartus.md) §5 |
| **Hash test 2.** The baseline plus `de25_hdmi`, and a third design with clearly different fabric, keep the HPS IO hash and load over one phase-1 | **Pass, by use [V 2026-12-28].** 71 separately compiled cores and the Menu core all carry the hash. Those loaded so far run over Altera's stock phase-1 on the owner's board ([`de25-core-loading.md`](../de25-core-loading.md) §4.8) |

If test 2 fails and the template rules of rule 3 cannot fix it, D3's model changes: cores could
not be built independently, and the fallback is a base whose HPS bank is locked by a reused
partition, or a different loading model. That would re-open this ADR.

Device support: Quartus 26.3's fitter reports `Device Status : Final` and `Timing Models : Final` for the board's
`A5EB013BB23BE4SCS` **[V 2026-12-28, 70 cores' fit reports]**.

## 5. Deliberately left open

1. ~~**The video contract.**~~ **Decided by the owner, 2026-11-28: one scan-out contract, the
   `de25_hdmi` register block** (`MAGIC` `0xDE25FB5A`, 16 words at LW `0x1_2000`,
   [`de25-fabric-interface.md`](../de25-fabric-interface.md) §6). The base image and every core with video
   present it at that offset, so one host description and one installer-splash path serve both.
   The third-party port's `fbcfg` word (LW `0x1_0200`) is not adopted by the base image or by
   cores built on generation 1; the port's own bitstreams keep theirs and still run on this
   image. Follow-up: ItsAlive's DE25 path drives the block (check `MAGIC` at `0x2001_2000`,
   write the mode, set `CTRL`) instead of `fbcfg`. *(2026-12-02: U-Boot's splash does exactly
   that; the DE25's boot and install pictures do not use ItsAlive.)*
2. **The loader's interface** (a bare name under `/lib/firmware` today), the **pairing guard**
   and the **quiesce contract**: D2.11.
3. **Where a minimal UI lives**: D2.15.
4. **RSU** for later updates and for a second generation: ADR 0035 gate B5, D2.16.
5. **Whether our base drops the Nios V/m**, and the second licence with it.
6. **Redistribution terms** for a built `.jic`: ADR 0035 gate B7.

## 6. Alternatives rejected

- **A JTAG flash as the first public install path, self-flash later.** Rejected by the owner
  (D4): a PC step excludes most users. JTAG stays the bench tool and the recovery.
- **Freeze on 25.3.1.** It is what `build-base-image.sh` pins, but Altera's baseline needs 26.3,
  Altera lists a phase-2 failure in HPS-first mode for 25.3.1 **[S: [KB 350657](https://community.altera.com/kb/knowledge-base/why-does-fpga-configuration-phase-2-fail-in-hps-first-boot-mode-on-agilex%e2%84%a2-5-and/350657)]**,
  and nothing of ours was ever compiled into an image with it.
- **Freeze on 25.1.1,** the only version with loads on hardware. No container, and the factory
  design it matches cannot take cores anyway.
- **Follow Altera's releases.** Every release is a new hash, so every release would be a flag
  day for every core.

## 7. The manifest *(rewritten 2026-12-28 to what ships)*

The JSON file beside a core has the core's file name with `.json`: `C64_20261225.rbf` and `C64_20261225.json`. The boot
core's is `/media/fat/menu.json`, beside `menu.rbf`. The framework's build script writes it.

```json
{"manifest": 1, "core": "C64", "rbf": "C64_20261225.rbf", "rbf_sha256": "<64 hex, lower case>",
 "base_generation": {"quartus_build": "Quartus Pro 26.3.0 Build 114",
                     "baseline_commit": "8d88fc5aaa426942f63684d2a7cbc8acab82bb73",
                     "hps_io_hash": "DF9589F2…4B1F", "hps_io_hash_offset": 435060, "hps_io_hash_count": 1,
                     "hps_io_hash_source": ["asm", "pfg", "info"]},
 "refclk_hz": 50000000, "lw_map_generation": 1, "shell_version": 2,
 "lw_map": {"shell": 65536, "pair": 65792, "window": {"base": 262144, "size": 524288}}}
```

| Key | Meaning |
|---|---|
| `manifest` | the format's number, `1` |
| `core`, `rbf`, `rbf_sha256` | the core's name; the file this describes, which must be the name on the card; its SHA-256 |
| `base_generation` | D3's triple. `hps_io_hash_offset` is where the hash sits in the `.rbf` (435060 = `0x6A374`); `_count` and `_source` say how often and by which tools the build found it |
| `refclk_hz` | the board clock the core was built for |
| `shell_version`, `lw_map_generation`, `lw_map` | the framework's: its version and where its registers are |

A `.rbf` and its `.json` are always replaced together. U-Boot checks the hash in the `.rbf` itself before it loads the
boot core, and passes `de25.boot_core=loaded` or `skipped` to Linux ([`de25-uboot.md`](../de25-uboot.md) §15). The kernel
loader stays a byte mover and parses no JSON.

The format agreed on 2026-11-30 (`kind`, `blocks`, `ddr`, a file in `/etc/de25`) was not built. It is in this file's
git history.
