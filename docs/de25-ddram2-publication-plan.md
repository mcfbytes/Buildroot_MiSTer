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
  a dead audio clock domain. The fix is in the branches below, and it passed on the board the
  same day (builds `r1` and `r1-vbp`).
- The release candidate is PSX build `r3`: SDRAM at CL2, and a PAL video clock. It passed the
  bench checklist on 2026-12-06 with one known problem, the "DDR3 Framebuffer" debug option.
- MemTest is prepared the same way (a clean branch, a build, a package draft), for a fork that
  does not exist yet.
- Main needs no change for PSX. The shell holds the core in reset until the memory is ready, and
  the savestate slots stay where Main already reads them.

## What exists

| Repository | Local branch | On top of | Content |
|---|---|---|---|
| `Template_MiSTer` | `de25-fw-ddram2`, tip `b6963bf` | the published `de25-framework` (`e510d0a`) | five commits: `PLL_REFCLK`/`PLL_REFRST` and `de25/vid_mhz`; `HDMI_TX_CLK` at 5008 ps; `DDRAM2`; a fix to `tb/de25/lp4b.sh`'s verdict under Icarus 12; `de25/vid_alt_mhz`, a second fixed rate and the clock selector |
| `Template_MiSTer` | `de25-fw-ddram2-diag`, tip `c69304c` | `de25-fw-ddram2` | one bench commit: `MISTER_DE25_PROBE`, the PLL frequency and lock words and the scaler's read timing. With the macro off the DE25 text is the same |
| `PSX_MiSTer` | `de25-psx-r2`, tip `f5ce33b` | the published `ocram-trims-psx` (`96b573d`) | seven commits, below: the release candidate (build `r3`) |
| `PSX_MiSTer` | `de25-psx-r3-diag`, tip `a31acd0` | `de25-psx-r2` | two bench commits: the Template diagnostic branch's files, then the core's probe words with the macro on (build `r3-vbp2`; `r3-vbp`, which ran on the board, is the same probes before a tidy-up) |
| `PSX_MiSTer` | `de25-psx-r1`, tip `b452420` | `ocram-trims-psx` | the first six with the SDRAM at CL3, one cycle slower per access, and no PAL: the fallback only |
| `MemTest_MiSTer` | `de25-memtest-r1`, tip `06b4611` | upstream `master` (`86f8956`) | three commits: the Template's `sys/` as the DE25 work was cut from it; the framework at the Template tip above; the DE25 revision at the PSX core's SDRAM setting (CL2, 101.5625 MHz, the same clock phase). Build `r1` |
| `MemTest_MiSTer` | `de25-memtest-vidfix` | upstream `master` | the bench line on an older framework copy. `d436f20` is what is on the bench card as `MemTest_20261206`; its tip adds a host-readable counter. Not for publication |
| all three | `de25-fw-ddram2-casc` (`05b8215`), `de25-psx-r4-casc` (`6dc4262`), `de25-memtest-r2-casc` (`273796b`) | the three release branches above | the closer core clock (decision 7), for use only if the owner takes it: one Template commit (`de25/core_casc`), and in each core the framework files of that commit and then the core's own change. The trial branches before them (`de25-psx-cascade-pix-trial`, `de25-psx-casc-pix-diag`, `de25-memtest-casc-trial`) are bench only |
| this one | uncommitted | `master` | `package/de25-psx-core`, its `Config.in` line and defconfig line, pinned to a tag that will not ship |
| scratch, outside the repositories | `de25-memtest-core` | | a package draft for this repository, with the `r1` build's hashes (`/mnt/source/de25-bench/memtest-builds/package/`) |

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

Each commit builds on the one before, and `tb/de25/de10_same.sh` passes on the tip (353 checks):
every difference in a file the DE10 build reads is inside `MISTER_DE25`. `tb/de25/psx_sdram.sh`
runs the SDRAM controller as the DE10 builds it beside the DE25 build on one random traffic:
over 300,000 requests every SDRAM pin and every output is the same in every cycle.

### Checks run so far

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
| MemTest `r1` (the clean branch, `06b4611`) | builds: no negative slack, HPS IO hash unchanged, the same PLL setting and sites as the build above. sha256 `e5b6b51e…ed95b9`. Not yet on the board |
| The closer core clock, PSX build `r4` (`6dc4262`; the trial build `casc6` is the same file) | builds: no negative slack with the `permit_cal` path untimed, `HDMI_TX_CLK` setup +0.137 ns and hold +0.904 ns, HPS IO hash unchanged, 44,293 ALMs (95%), the same eight PLL sites. sha256 `a2f36071…0a2ee8`. `de10_same.sh` and `lint-a5.sh` pass. Not yet on the board |
| The closer core clock, MemTest build `r2` (`273796b`; the trial build `r2c` is the same file) | builds: no negative slack, `HDMI_TX_CLK` setup +0.344 ns and hold +0.771 ns, HPS IO hash unchanged. sha256 `64a9dc52…c28c31`. Not yet on the board |
| The closer core clock with the bench probes (`casc6p`, `casc6p2`) | two fits miss `HDMI_TX_CLK` setup, by 0.089 and 0.110 ns at the hot corner; everything else meets. Usable on the bench for the PLL words, not a pass |
| Template `de25-fw-ddram2-casc` (`05b8215`) | `de10_same.sh` 327 checks and `lint-a5.sh` pass; the IP generator's new branch checked against the trial's parameters. No bench arm has the macro; `top.sh` not rerun on it (it changes nothing with the macro off) |

The Template tip differs from the built commit only inside the memory's own `ifdef`, in
documents, in `lp4b.sh`, and in the IP generation for a project that has `de25/vid_alt_mhz`
(the Template project has none).

### `r3` on the board, 2026-12-06

| Check | Result |
|---|---|
| The memory after each load | ready after 1.19 s; `STATUS` bit 7 set, both ports open, 60 frames a second |
| A game from the BIOS, CL2 SDRAM | Castlevania: Symphony of the Night (USA) plays, with picture and sound |
| Savestates; the memory card | save and load work; a card save survives a reset and loads |
| The save-room freeze of the earlier builds | gone, on `r3` and on the audit build that carried the fix first |
| A PAL disc, MediEvil (Europe) | video clock 53.205 MHz, 49.9 fields a second, no lock loss; plays |
| Back to the NTSC disc | 53.693 MHz, 59.6 fields a second, no lock loss |
| The HD on-screen menu over the game, redrawn continuously for 30 s | tear not observed with R3 plus the hd-flip Main; HPS-side stalls of ~10 µs remain, absorbed |
| "DDR3 Framebuffer" (Debug page) | wrong picture; see the known gaps |

The stalls, from the probe build over those 30 s: a read's first word took 0.35 to 0.41 µs on
average and 9.7 µs at worst, and the longest fetch of one line took 22 µs. A line of the output
lasts 14.8 µs, and the scaler holds a spare line, so a fetch must pass two line times (29.6 µs)
before it shows. None did. The probe's count of slow lines was 8 bits wide and saturated; the
diagnostic branch now has 32-bit counts beside it (words 20 and 21).

Each PSX build reports one net without a driver that the earlier bench builds did not have,
`o_ler0.r[7]` in `ascal.vhd`. It comes from the published framework's 2048-pixel scaler line
and the Template's own build has it too; the scaler assigns that register only for wider lines.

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
| 0 | bench | the fixed PSX build on the board | done 2026-12-06 on `r3`, but for a cold power-on |
| 1 | `Template_MiSTer` | `de25-framework` moves forward by the five commits; the diagnostic branch beside it, if the owner wants it public | step 0; the owner's approval |
| 2 | `PSX_MiSTer` | the branch is pushed; a release tag `de25-psx-YYYYMMDD` carries `PSX_DE25.core.rbf` and `.json` | step 1, so the commit can cite a public revision |
| 2m | `MemTest_MiSTer` | the fork is made; the branch is pushed; a release tag `de25-memtest-YYYYMMDD` carries `memtest_DE25.core.rbf` and `.json` | step 1; the `r1` build's two minutes on the board |
| 3 | this repository | `package/de25-psx-core` and `package/de25-memtest-core` pin the tags and hashes; `Config.in` and the defconfig select them | steps 2 and 2m |
| 4 | releases | a `de25-test-*` card with PSX in `_Console` and MemTest in `_Utility` | step 3; the card boots on the bench |
| later | `Menu_MiSTer` | sync `sys/` from the Template, rebuild, new `de25-menu-*` tag, new pin here | its next release; see the decisions |

Step 3 goes straight to `master`: it is DE25-only and changes nothing for the DE10-Nano.

**MemTest's fork.** `mcfbytes/MemTest_MiSTer` does not exist. The plan: fork
`MiSTer-devel/MemTest_MiSTer`, push `de25-memtest-r1` under its public name, tag its tip, and
attach the `r1` build's two files with their sums. The branch's first commit replaces `sys/` with
the Template's, as the DE25 work started from it, so the framework commit after it is the same
kind of copy as in the PSX branch and `de10_same.sh` passes against that first commit (321
checks). That first commit changes what the DE10-Nano project compiles; the DE10 project was
compiled once to check it (see the known gaps). The release notes for both cores are drafted in
`/mnt/source/de25-bench/psx-builds/release-notes-draft.md`.

### Step 0 in detail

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

### "DDR3 Framebuffer"

The option (PSX Debug page, off by default) points the scaler at the game's video RAM in place
of the core's video output. On the board it showed a black vertical bar with part of another
frame, the same on a build without the fabric memory, so it is not the memory path. With the
colour setting at 24 it also showed a garbled picture.

Triage, 2026-12-06, in simulation only. The real scaler on the real DDR bridge, with a video RAM
dump of the game and the core's framebuffer settings (256 x 240, stride 2048, 16-bit), shows a
finished frame correctly at either of the game's two buffers, with the read latency the board
has. So the pixel format, the stride, the burst size and the bridge are not the fault. The
garbled picture at 24 is what that setting does to a game in 15-bit colour, on any board; the
simulation reproduces it.

The likely cause of the rest is a race the framework cannot remove. The scaler takes the
buffer's address once per output frame and reads it over the next 16.7 ms. The game swaps its
two buffers every frame, and after a swap the buffer the scaler is reading is the one being
drawn. The DE10 can lock its output to the core; this board's HDMI output is a fixed 60.000 Hz,
so the swap lands at a drifting point of every frame. The dump itself holds one buffer caught
half drawn, with black areas. This is not proven on the board: a moving fault, and a correct
"VRAMViewer" picture, would confirm it.

If confirmed there is nothing to fix in the framework. The choices are a known issue in the
release notes, or hiding the Debug page's three framebuffer options in the DE25 build (three
lines and a rebuild).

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
4. **Names.** The public PSX branch name, and the tag date.
5. **PAL: decided and done.** The owner ruled on 2026-12-06 that PAL goes in before the
   release. A second fixed video PLL (50 MHz x 83 / 2 / 39 = 53.205128 MHz, 32 ppm above PAL's
   53.203425) and a selector driven by the core's region flag are in `r3`, and a PAL disc ran
   on the board at 49.9 fields a second ([`de25-core-clocks.md`](de25-core-clocks.md) §7.3).
   The DE10's third rate, 85 MHz while fast-forward is held, is not built: it would be a third
   PLL and selector input for a convenience. The release notes say so.
6. **Whether the PSX release waits for a cold power-on run.**
7. **The core clocks: 432 ppm slow, or 11 ppm with a second PLL stage.** One PLL from 50 MHz
   gives -432 ppm (`r3`). The owner asked for a trial of a cascade on 2026-12-06. The first
   form (from the video PLL, +1.1 ppm) cannot be placed. The second (from `pll_pix`,
   -11.2 ppm) fits and meets timing with one path declared untimed
   ([`de25-core-clocks.md`](de25-core-clocks.md) §7.2). It needs a framework change (a third
   `pll_pix` output and two `emu` ports, opt-in per core), a board run of a probe build and of
   MemTest at the same reference, and it ties the core clock to a fixed HDMI pixel clock.
   To decide after the board run: release `r3` as it is, or rebuild the release on the cascade.

## Known gaps

- A cold power-on followed by a first load has not been run on `r3`.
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
- MemTest's fork does not exist yet, so its branch, tag and package are local drafts. The `r1`
  build has not run on the board.

## Candidates for upstream, listed only

Nothing here is proposed without the owner's approval.

- PSX commit 2 (the `NATURAL` operands). It is board-independent and changes no behaviour on
  the DE10's Quartus.
