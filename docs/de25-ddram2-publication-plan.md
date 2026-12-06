# DE25-Nano: publishing DDRAM2 and the PSX core

**Status as of 2026-12-06.** A plan, not a record. Nothing named here is pushed or released: every
branch is local. It lists the order in which the fabric-side LPDDR4 work and the PSX core would
reach a test card, what must be true before each step, and the decisions that are the owner's.
The design is in [`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md); the memory paths side by side
are in [`de25-memory-interfaces.md`](de25-memory-interfaces.md).

## Short version

- The work is three things in three repositories: the framework change (Template), the PSX core
  that uses it, and this repository's package that puts the core on the card.
- They publish in that order. A core cites the Template revision its framework came from, so the
  Template branch goes first.
- The Menu core does not have to be rebuilt for PSX to ship. Each core is its own bitstream, and
  the memory is off in the Menu.
- One fault was found while preparing this (2026-12-06): every build with the fabric memory had
  a dead audio clock domain. The fix is in the branches below and has not yet run on a board.
  That run is the first gate.
- Main needs no change for PSX. The shell holds the core in reset until the memory is ready, and
  the savestate slots stay where Main already reads them.

## What exists

| Repository | Local branch | On top of | Content |
|---|---|---|---|
| `Template_MiSTer` | `de25-fw-ddram2`, tip `8bf7d25` | the published `de25-framework` (`e510d0a`) | three commits: `PLL_REFCLK`/`PLL_REFRST` and `de25/vid_mhz`; `HDMI_TX_CLK` at 5008 ps; `DDRAM2` |
| `PSX_MiSTer` | `de25-psx-r1`, tip `b452420` | the published `ocram-trims-psx` (`96b573d`) | six commits, below |
| `PSX_MiSTer` | `de25-psx-r1-diag` | `de25-psx-r1` | two bench commits (`MISTER_DE25_PROBE`); never published |
| this one | uncommitted | `master` | `package/de25-psx-core`, its `Config.in` line and defconfig line, pinned to a tag that will not ship |

The PSX branch, oldest first:

1. `sys, de25:` the framework, copied from the Template revision the message names.
2. `rtl:` integers that can be negative no longer reach `numeric_std` `NATURAL` operands. Shared
   with the DE10 build; a correctness fix under Quartus Prime Pro's stricter reading.
3. `de25:` Agilex 5 forms of the core's RAMs.
4. `rtl/sdram.sv:` the board's SDRAM at CL3.
5. `PSX_DE25:` the project, without the fabric memory.
6. `de25:` the video RAM in `DDRAM2`; the savestate slots stay in `DDRAM`.

Each commit builds on the one before, and `tb/de25/de10_same.sh` passes on the tip (351 checks):
every difference in a file the DE10 build reads is inside `MISTER_DE25`.

### Checks run so far

| Check | Result |
|---|---|
| Template `tb/de25/run.sh`, shell arms C, P, Q and S | pass, including the new status words |
| Template `tb/de25/lp4b.sh` (shell path and splitter) | pass; its three mutants each turn it red |
| Template `tb/de25/de10_same.sh` | pass, 325 checks |
| Template `tb/de25/top.sh` | pass (15 arms) on the port before the audio fix; a run on the tip is under way. It has no arm with the memory built |
| Template `lint-a5.sh` before the fit | pass |
| Template build, memory off, one commit before the tip | pass: no negative slack, `HDMI_TX_CLK` setup +0.310 ns and hold +0.797 ns at the usual site and 5008 ps, HPS IO hash unchanged |
| PSX `tb/de25/de10_same.sh`, `lint-a5.sh` before the fit | pass |
| PSX builds (`r1`, and `r1-vbp` with the probes) | running at the time of writing |

The Template tip differs from the built commit only inside the memory's own `ifdef` and in
documents.

The bench results for the memory itself (calibration time, the one-hour soak, the CPU path, a warm
reboot) are in [`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md). They were taken on builds that
had the audio fault, and they stand: none of those tests uses the audio clock.

## The audio clock fault

The memory's controller fits one PLL site only, the one the video PLL had. So a project with the
memory moves the video PLL to the audio PLL's site, and the audio PLL to a site in bank 6. That
bank-6 site is the same type as the one where the PSX video-clock PLL never locked on 2026-12-05
([`de25-core-clocks.md`](de25-core-clocks.md)): a PLL there needs a reference that already runs
when the fabric enters user mode. The audio PLL still took `CLK_50M`, which starts later.

What it broke: the audio clock domain never left reset. So the HDMI transmitter's set-up never
ran, there was no I2S audio, and the framework's palette port never opened. The picture still
appeared, because the transmitter keeps the set-up of the core loaded before. The Menu has no
sound, so nothing looked wrong.

| Reading | Builds at the old sites | Builds with the memory |
|---|---|---|
| scan-out `STATUS` bit 7 (transmitter set-up done) | 1 | 0, in every sample |
| `DDR_STAT` ports open | both | the core's only |
| frames per second | 60.0 | 60.0 |

**The fix.** With the memory built, the audio PLL takes the reference the 100 MHz DDR-clock PLL
uses, which runs from user mode, and a reset of its own holds it until the release. (A first
form with a clock gate after the PLL did not fit beside the PSX core's own gated video clock.)
A project without the memory keeps its published sites and reference. The framework's lint now fails a fit that has
the video PLL, or the audio PLL without the memory, at a site of that type; run against the old
fit report it flags the audio PLL.

**Affected builds, all superseded:** the Menu probe and shell builds, and PSX `lp4b1`,
`ddram2-1` and `ddram2-1-vbp`.

## The order

| Step | Where | What | Before it |
|---|---|---|---|
| 0 | bench | the fixed PSX build on the board | the builds pass their checks |
| 1 | `Template_MiSTer` | `de25-framework` moves forward by the three commits | step 0; the Template build passes; `top.sh` passes |
| 2 | `PSX_MiSTer` | the branch is pushed; a release tag `de25-psx-YYYYMMDD` carries `PSX_DE25.core.rbf` and `.json` | step 1, so the commit can cite a public revision; the CL2 or CL3 decision |
| 3 | this repository | `package/de25-psx-core` pins the tag and both hashes; `Config.in` and the defconfig select it | step 2 |
| 4 | releases | a `de25-test-*` card with the core in `_Console` | step 3; the card boots on the bench |
| later | `Menu_MiSTer` | sync `sys/` from the Template, rebuild, new `de25-menu-*` tag, new pin here | its next release; see the decisions |

Step 3 goes straight to `master`: it is DE25-only and changes nothing for the DE10-Nano.

### Step 0 in detail

On the fixed build, in this order:

1. `STATUS` bit 7 is set and `DDR_STAT` shows both ports open. This proves the fix.
2. `SHELL_STAT` shows ready, and `CRAM_STAT` shows the core's port open with no error bits.
3. A game boots from the BIOS, with picture and sound.
4. Savestates: save, reset, load. Main's side is unchanged, so this checks the address steer.
5. "DDR3 Framebuffer" on and off: the scaler reads the core's frames from the fabric memory.
6. A warm reboot of the HPS with the core loaded, then the same game.
7. A cold power-on, then one load: calibration time. Not yet measured with the shorter calibration.
8. The probe variant: the audio PLL's lock and frequency words, and the scaler's tear figures.

The cleaned branch is not the bench build with a new name. It also picks up the fan controller's
automatic mode from the published framework, which the earlier PSX bench builds did not have.

## What Main sees

Nothing new is required for PSX. For a later core that wants the CPU window, the shell offers:

| Word | Bits | Meaning |
|---|---|---|
| `SHELL_CAPS` | 5 | the shell has the fabric memory |
| `SHELL_CAPS` | 6 | the CPU window onto it exists |
| `SHELL_STAT` | 3, 4 | ready, failed; one of them is set within 10.7 s of the load (1.19 s measured) |
| `CRAM_STAT` (shell page `0x020`) | 0, 1, 2, 31:16 | an access answered without the memory (write 1 to clear), bus error, core's port open, calibration time |

A shell without the memory reads 0 in all of them. Main's own wait on ready and failed is written
up but waits for the owner's approval in that project, and it is not a gate here.

## Decisions for the owner

1. **CL2 or CL3 for the SDRAM.** The branch is CL3 (one 1x cycle slower per access than the
   DE10). A second design returns to the DE10's access cost at CL2, outside the chip's rated
   cycle by 0.15 ns; it is built and waits for a bench run. The release can go at CL3 and change
   later.
2. **One `HDMI_TX_CLK` phase for every core.** The phase is a property of a generated IP that all
   projects share, so it moved from 4840 ps to 5008 ps for both video PLL sites. The Menu picks
   it up at its next sync. The alternative is a per-project phase, which the build tools do not
   have today.
3. **The Menu's own framework changes.** The released Menu (`de25-menu-20261204`) changed
   framework files in ways the Template does not have: the scaler's output is on from reset, and
   there is a bench probe for the scaler's reads. Either they go into the Template before the
   Menu's next sync, or the sync would drop them. (Its 2 KiB scaler bursts are a setting of the
   Menu's own project and are not affected.)
4. **Names.** The public PSX branch name, and the tag date.
5. **Whether the PSX release waits for a cold power-on run and for PAL.** The video clock is fixed
   at NTSC, so a PAL game's video runs about 0.9% fast.

## Known gaps

- The audio fix has not run on a board.
- `tb/de25/top.sh` has no arm with the memory built. The shell path is covered by `lp4b.sh` on a
  stand-in for the controller.
- The Template's `docs/DE25-PIXEL-CLOCK.md` still gives 4840 ps and the old lint window in three
  places. Another line of work owns that file.
- A Template branch for the pixel-clock work touches the same lint lines as the phase commit; the
  second to merge resolves it by hand.
- The Template's "not yet shown on a board" lists predate the December bench runs.
- No PLL's lock is reported to the host. The fault above would have been one register read.
- `CRAM_STAT` bit 0 has not been seen set on hardware.

## Candidates for upstream, listed only

Nothing here is proposed without the owner's approval.

- PSX commit 2 (the `NATURAL` operands). It is board-independent and changes no behaviour on
  the DE10's Quartus.
