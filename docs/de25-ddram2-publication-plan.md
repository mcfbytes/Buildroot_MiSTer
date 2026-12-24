# DE25-Nano: how DDRAM2 and the PSX core were published (2026-12-07)

**Status, 2026-12-23: a finished plan.** The plan was carried out on 2026-12-07. This page keeps what was measured on
the way, one fault worth remembering and one problem that is still open. The plan itself, its checks and the
decisions are in [`de25-history.md`](de25-history.md).

**For the current state read:** [`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md) (the memory and its options),
[`de25-memory-interfaces.md`](de25-memory-interfaces.md) (what goes where),
[`de25-core-clocks.md`](de25-core-clocks.md) (the clocks) and
[`de25-porting-lessons.md`](de25-porting-lessons.md) (the releases, in its section 6).

## What was published, and what replaced it

| Published 2026-12-07 | Replaced by |
|---|---|
| Template `de25-framework` at `01f868c`, `de25-framework-diag` at `03f9b08` | the same branches, on route A since 2026-12-15 |
| PSX `de25-psx-20261206` (`4f02cfd`, build `r4`): SDRAM at CL2, a PAL video clock, core clock 11.2 ppm low from a cascade off `pll_pix` (`de25/core_casc`) | `de25-psx-20261215` (`f96aaae`): the cascade starts from BF23 (`de25/core_up`), core clock +0.05 ppm |
| MemTest `de25-memtest-20261206` (`fe359be`), at PSX's SDRAM setting | `de25-memtest-20261215` (`d1fec66`) |
| the packages `de25-psx-core` and `de25-memtest-core` | one package, `package/de25-cores`, since 2026-12-14 (`d581039`) |

`r3` is `r4` without the cascade: one PLL, core clock 432 ppm slow. The full bench checklist ran on `r3`.

## Results on the board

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
diagnostic branch has 32-bit counts beside it (words 20 and 21).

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
| A PAL disc and back | not run on `r4` before the release |
| The memory card | not run before the release; a save was made and loaded on a fresh card on 2026-12-08 |
| The lock and frequency words | not read: the probe variant of this build missed `HDMI_TX_CLK` setup in two fits |

`r3`'s other results (the memory's ready time, the on-screen menu, the save-room freeze) were
not repeated. The change between the two builds is the core PLL's reference and nothing else.

The bench results for the memory itself (calibration time, the one-hour soak, the CPU path, a warm
reboot) are in [`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md). They were taken on builds that
had the audio fault, and they stand: none of those tests uses the audio clock.

## The audio clock fault

Every build with the fabric memory made before 2026-12-06 had a dead audio clock domain: no sound, no HDMI
transmitter set-up, no palette port. The picture hid it. The audio PLL had moved to a bank-6 site and still took a
reference that starts only at the release. The readings, the cause and the fix are in
[`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md), "PLL sites". The lesson: read scan-out `STATUS` bit 7 after the
first load of any build whose PLLs moved.

## Still open: PSX's "DDR3 Framebuffer"

The option (PSX Debug page, off by default) points the scaler at the game's video RAM in place
of the core's video output. On the board the picture is broken. The owner decided on 2026-12-06
that it ships as a known problem, and the release of 2026-12-15 still lists it.

What the screen shows (photographs, Symphony of the Night, the `r4` files):

- **16-bit:** the colours are right, the picture is stretched wide, and sprites are missing or
  half drawn: the player's figure was a few fragments, the familiar part of its wings.
- **"DDR3 FB Color" at 24:** a garbled double image.
- **"VRAMViewer" with the framebuffer off:** the ordinary picture at a 2:1 shape.

What that means:

- The 16-bit picture is a frame under construction. The scaler takes the buffer's address once
  per output frame and reads it over the next 16.7 ms. The game swaps its two buffers every
  frame, and after a swap the buffer being read is the one being drawn. The DE10 can lock its
  output to the core; this board's HDMI output was then a fixed 60.000 Hz, so the swap landed at a
  drifting point of every frame. Since route A, `vsync_adjust=2` can lock the output to the core. Whether that
  changes this picture has not been tried.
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

Hiding the Debug page's three framebuffer options in the DE25
build (three lines and a rebuild) was the alternative, not taken.

## Gaps recorded at publication and not closed since

- No calibration time after a cold power-on is recorded.
- The Template's `tb/de25/top.sh` had no arm with the memory built; the shell path is covered by `lp4b.sh` on a
  stand-in for the controller.
- `CRAM_STAT` bit 0 (an access answered without the memory) has not been seen set on hardware.
