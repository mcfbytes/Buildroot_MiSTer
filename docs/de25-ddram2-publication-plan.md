# DE25-Nano: publishing DDRAM2 and the PSX core

**Status as of 2026-12-07: published.** The owner approved publishing on 2026-12-07 without the
PAL and memory-card reruns on `r4` (both passed on `r3`). Published: Template `de25-framework`
(`01f868c`) and `de25-framework-diag` (`03f9b08`); PSX branch `de25-psx`, tag and pre-release
`de25-psx-20261206` (`4f02cfd`); MemTest fork, branch `de25-memtest`, tag and pre-release
`de25-memtest-20261206` (`fe359be`). Each tagged commit is the built one plus a wording change
to `docs/OCRAM_MAILBOX.md`; no RTL differs. The packages `de25-psx-core` and `de25-memtest-core`
put both cores on the card. The rest of this document is the plan as written before publishing.

It lists the order in which the fabric-side LPDDR4 work and the PSX core would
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
- What ships is PSX build `r4`: SDRAM at CL2, a PAL video clock, and the core clock 11 ppm from
  the DE10's by a second PLL stage. On the board it boots a game with picture and sound and
  takes a savestate; a PAL disc and the memory card are still to run on it. The build before
  it, `r3` (the same without the second stage, 432 ppm slow), passed the whole bench checklist
  and is the fallback.
- One known problem ships with it: the "DDR3 Framebuffer" debug option shows a broken picture.
- MemTest is prepared the same way (a branch, build `r2` at `r4`'s SDRAM setting, a package
  draft), for a fork that does not exist yet. It ran 2 minutes on the board without an error.
- The files to attach, their checksum lists, the two package drafts and the ordered list of
  commands are in `/mnt/source/de25-bench/publish/`.
- Main needs no change for PSX. The shell holds the core in reset until the memory is ready, and
  the savestate slots stay where Main already reads them.

## What exists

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
| scratch, outside the repositories | `/mnt/source/de25-bench/publish/` | | the release files and their checksum lists, the two package drafts for this repository (`de25-psx-core` retargeted, `de25-memtest-core` new) and the ordered commands |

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
| MemTest `r1` (the clean branch, `06b4611`) | builds: no negative slack, HPS IO hash unchanged, the same PLL setting and sites as the build above. sha256 `e5b6b51e…ed95b9`. On the board: 2 minutes on the screen, no errors |
| The closer core clock, PSX build `r4` (`6dc4262`; the trial build `casc6` is the same file) | builds: no negative slack with the `permit_cal` path untimed, `HDMI_TX_CLK` setup +0.137 ns and hold +0.904 ns, HPS IO hash unchanged, 44,293 ALMs (95%), the same eight PLL sites. sha256 `a2f36071…0a2ee8`. `de10_same.sh` and `lint-a5.sh` pass. On the board: below |
| The closer core clock, MemTest build `r2` (`273796b`; the trial build `r2c` is the same file) | builds: no negative slack, `HDMI_TX_CLK` setup +0.344 ns and hold +0.771 ns, HPS IO hash unchanged. sha256 `64a9dc52…c28c31`. On the board: 2 minutes on the screen, no errors |
| The closer core clock with the bench probes (`casc6p`, `casc6p2`) | two fits miss `HDMI_TX_CLK` setup, by 0.089 and 0.110 ns at the hot corner; everything else meets. Usable on the bench for the PLL words, not a pass |
| Template tip `3c22673` and the diagnostic tip `4d1e44e` | `de10_same.sh` (327 and 329 checks) and `lint-a5.sh` pass; the IP generator's new branch checked against the trial's parameters; with the probe macro off the diagnostic branch preprocesses to the clean tip's tokens. No bench arm has the cascade macro. `tb/de25/top.sh` passes on `3c22673` (15 arms) |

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
| "DDR3 Framebuffer" (Debug page) | wrong picture; see below |

The stalls, from the probe build over those 30 s: a read's first word took 0.35 to 0.41 µs on
average and 9.7 µs at worst, and the longest fetch of one line took 22 µs. A line of the output
lasts 14.8 µs, and the scaler holds a spare line, so a fetch must pass two line times (29.6 µs)
before it shows. None did. The probe's count of slow lines was 8 bits wide and saturated; the
diagnostic branch now has 32-bit counts beside it (words 20 and 21).

Each PSX build reports one net without a driver that the earlier bench builds did not have,
`o_ler0.r[7]` in `ascal.vhd`. It comes from the published framework's 2048-pixel scaler line
and the Template's own build has it too; the scaler assigns that register only for wider lines.

### `r4` on the board, 2026-12-06

`r4` is `r3` with the core clock from the second PLL stage. The files that ran are the trial
builds, which are byte for byte `r4` and MemTest `r2`.

| Check | Result |
|---|---|
| MemTest `r2`: the SDRAM at 101.605 MHz on the cascaded clock, CL2 | 2 minutes on the screen, no errors |
| A game from the BIOS | Castlevania: Symphony of the Night (USA) boots, with picture and sound |
| Savestates | save and load work |
| A PAL disc and back | owed |
| The memory card | owed |
| The lock and frequency words | not read: the probe variant of this build missed `HDMI_TX_CLK` setup in two fits |

`r3`'s other results (the memory's ready time, the on-screen menu, the save-room freeze) were
not repeated. The change between the two builds is the core PLL's reference and nothing else.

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
`de25-memtest` (`a4aa6da`) are earlier unpublished lines. The commands, in order, are in
`/mnt/source/de25-bench/publish/publish-steps.sh`, which is a list to read and does not run.

The PSX and MemTest commit messages name the Template revision by its commit and by the local
branch name it had (`de25-fw-ddram2`, `de25-fw-ddram2-casc`). The commits are the same ones
that become `de25-framework`; only those two names will not exist in public.

**MemTest's fork.** `mcfbytes/MemTest_MiSTer` does not exist. The plan: fork
`MiSTer-devel/MemTest_MiSTer`, push the branch (five commits on upstream `master`), tag its
tip, and attach the `r2` build's two files with their sums. The branch's first commit replaces `sys/` with
the Template's, as the DE25 work started from it, so the framework commit after it is the same
kind of copy as in the PSX branch and `de10_same.sh` passes against that first commit (323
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
of the core's video output. On the board the picture is broken. The owner decided on 2026-12-06
that it ships as a known problem.

What the screen shows (photographs, Symphony of the Night, the `r4` files):

- **16-bit:** the colours are right, the picture is stretched wide, and sprites are missing or
  half drawn: the player's figure was a few fragments, the familiar part of its wings.
- **"DDR3 FB Color" at 24:** a garbled double image.
- **"VRAMViewer" with the framebuffer off:** the ordinary picture at a 2:1 shape.

What that means:

- The 16-bit picture is a frame under construction. The scaler takes the buffer's address once
  per output frame and reads it over the next 16.7 ms. The game swaps its two buffers every
  frame, and after a swap the buffer being read is the one being drawn. The DE10 can lock its
  output to the core; this board's HDMI output is a fixed 60.000 Hz, so the swap lands at a
  drifting point of every frame.
- It is not the memory path. The same fault showed on a build without the fabric memory. In
  simulation the real scaler on the real DDR bridge, with a video RAM dump of the game and the
  core's settings (256 x 240, stride 2048, 16-bit), shows a finished frame correctly at either
  buffer.
- The 24-bit picture is what that setting does to a game in 15-bit colour, on any board. The
  simulation reproduces it.
- "VRAMViewer" shows the video RAM only together with "DDR3 Framebuffer". By itself it only
  sets the aspect ratio to 2:1, so a stretched ordinary picture is what the code does. The two
  options together have not been photographed.

Not explained: why the 16-bit picture is stretched wide and not 4:3. The core computes the
aspect from its own video output, which the option turns off.

There is nothing to fix in the framework. A fix needs the output locked to the core, which is
the separate fixed-60 Hz item. Hiding the Debug page's three framebuffer options in the DE25
build (three lines and a rebuild) was the alternative, not taken.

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

## Known gaps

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

## Candidates for upstream, listed only

Nothing here is proposed without the owner's approval.

- PSX commit 2 (the `NATURAL` operands). It is board-independent and changes no behaviour on
  the DE10's Quartus.
