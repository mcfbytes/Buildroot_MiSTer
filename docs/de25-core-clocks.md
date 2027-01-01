# DE25-Nano: a core's clocks, and the PLL that never locked

**Status, 2026-12-28.** Three things are here. §2 is **the clocks a core gets now**, on route A. §8 is how to switch
between two clock sets. The rest is the bench record behind them: the PSX video PLL that never locked (found and fixed
2026-12-05, §4 and §5), one observation that is still not explained (§6), and how close the clocks can get (§7). §3 to
§7 use the PLL layout of 2026-12-06, before route A, and say so where it matters.

**Neighbours:** [`de25-porting-lessons.md`](de25-porting-lessons.md) (start there to port a core); the framework's
[DE25_PLL.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md) (how to choose counters
and sites) and [DE25-VIDEO-INTERFACE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md)
(route A, the authority on it); [`de25-si5332-overview.md`](de25-si5332-overview.md) (the clock chip).

**Choosing PLL settings for a new port:** [clock-fitting.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/clock-fitting.md), with the mathematics in
[clock-math.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/clock-math.md), both in MiSTer-de25-ports.

## 1. Short version

- **Rule for a port:** core clocks come from the fixed 50 MHz pin, BF23. A PLL at a bank-6 (HVIO) site takes
  `PLL_REFCLK`, never `CLK_50M`. Read every PLL's `locked`.
- The PSX core ran at 37% speed on the DE25-Nano: slow BIOS, slow games, stretched sound.
- The cause was one PLL. The core's video clock comes from a second IOPLL, and that IOPLL never
  locked. It ran free near 20 MHz in place of 53.7 MHz.
- The PSX core takes its vertical and horizontal blanking, and with them the vblank interrupt
  that games pace themselves by, from the video clock. The CPU clock was right all along.
- The IOPLL sits at an HVIO site and took its reference from `CLK_50M`, which on this board
  starts only when the host releases the fabric. With a reference that runs from user-mode
  entry it locks.
- The first measurement said 96 MHz. It was a counter that had wrapped. The frame rate read
  from the scaler was the number that exposed it.
- The SDRAM path, which had been suspected, changes the speed by about 3%
  ([`de25-psx-sdram-port.md`](de25-psx-sdram-port.md)).

## 2. The clocks a core gets

A core on this board is two stages ([`de25-fabric-interface.md`](de25-fabric-interface.md) §1).
The shell runs from user-mode entry. Everything else, the core included, has no clock edge until
the host has measured the board clock and written the release.

**Route A** is the framework's clock plan since 2026-12-10, in every release of the project's own cores since
2026-12-15 and in the 64 cores of [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports) (and in
the third-party ZX-Spectrum since its `de25-v0.2.0`). The board's clock chip gives the FPGA
two 50 MHz pins. **BF23** is fixed and feeds everything whose rate matters. **V16** can be trimmed while it runs, and
feeds only the HDMI pixel-clock PLL. So a video mode change or a trim never moves a core's clock.

| Clock | Source | Runs from |
|---|---|---|
| `clk_br` | BF23 through a gate | user-mode entry, and through a warm reboot |
| `CLK_50M` (the core's port) | BF23 through a second gate | the release |
| `clk_ddr` 100 MHz | `pll_ddr`, reference `clk_br` | user-mode entry (its gated copy from the release) |
| `clk_hdmi`, up to 148.5 MHz | `pll_pix`, reference V16, ungated | power-up of the fabric; the host sets its rate per video mode |
| `clk_audio` 24.576 MHz | `pll_audio`, reference `CLK_50M`; with the fabric memory, `clk_br` | the release |
| the core's clocks | the core's `pll`, reference `CLK_50M`, or `pll_up` for a cascade | the release |
| `PLL_REFCLK`, `PLL_REFRST` (the core's ports) | `clk_br` and `pll_ddr`'s reset | user-mode entry |

Every PLL is an integer-N IOPLL. Only `pll_pix` has a reconfiguration port. Before route A every PLL ran from V16,
and `pll_pix` was fixed at 148.5 MHz.

## 3. Where the PLLs sit

From the fit report of the PSX build of 2026-12-05, before the fabric memory and before route A. The device has
eleven IOPLLs; six were in use, one of them the HPS memory interface's. **The sites in use today** are in the
framework's [DE25_PLL.md, "The sites"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md#11-the-sites).

| PLL | Site | Type | M / N | VCO |
|---|---|---|---|---|
| `pll_pix` | `IOPLL_X63_Y0_N84` | IO96B, I/O bank | 297 / 5 | 2970 MHz |
| core `pll` | `IOPLL_X63_Y0_N91` | IO96B, I/O bank | 195 / 4 | 2437.5 MHz |
| `pll_audio` | `IOPLL_X63_Y0_N0` | IO96B, fabric-feeding | 58 / 1 | 2900 MHz |
| `pll_ddr` | `IOPLL_X106_Y53_N346` | HVIO, fabric-feeding (bank 6C/6D) | 64 / 1 | 3200 MHz |
| PSX `pll2` (video) | `IOPLL_X106_Y2_N346` | HVIO, fabric-feeding (bank 6F) | 189 / 4 | 2362.5 MHz |

Limits that shape a port:

- **The core `pll`'s site reaches the fabric with four outputs.** A fifth is refused by the
  fitter (error 175006). The PSX core needs five clocks (1x, 2x, 3x, the SDRAM clock, video), so
  the video clock cannot share the core PLL even where one VCO could make it.
- **The HVIO sites in banks 6E to 6H** have no compensation modes and no cascading. Plan with two outputs. Minimig's
  release uses three at `IOPLL_X106_Y2_N346` (COMPILE); at `IOPLL_X121_Y31_N846` a third output found no way to the clock
  network (errors 175001, 175006). Earlier versions of this page said such a site has two counters.
- **Integer-N from 50 MHz.** One PLL gives the PSX clocks as 33.854167 / 67.708333 /
  101.5625 MHz, the DE10's 1:2:3 ratios exactly and 432 ppm slow. The release takes a second
  PLL stage and is 0.05 ppm fast (§7.2). The video clock is 50 × 189 / 4 / 44 =
  53.693182 MHz, the DE10's NTSC clock to 0.2 ppm.

## 4. The fault

### 4.1 What was seen

| Reading | Value | Expected |
|---|---|---|
| scaler header changes | one per 45.3 ms: 22.07 fields a second | 59.94 |
| load to BIOS menu | 25 s, the same for every SDRAM variant | |
| core main clock | 33.856 MHz | 33.854 |
| core clock enable withheld | never | |
| core video clock, first probe | "96 MHz", moving ±0.8% | 53.68 |

The first four lines say that the CPU runs at full speed and the video timing does not. The
fifth looked like a different fault and cost a build.

### 4.2 The 96 MHz that was 19.85

The probe counted `CLK_50M` cycles during 2^21 cycles of the video clock, in 22 bits, and
reported the count divided by 4. A reading of `0x42BBF` was decoded as 273343 × 4 = 1.09 million
cycles: 96 MHz. The counter had wrapped once. The real count was 1.09 million + 2^22 = 5.29
million cycles, which is 19.83 MHz. Four readings gave 19.83 to 19.86 MHz.

The check that settled it used nothing from the probe: 22.07 fields a second × 3413 clocks a
line × 263 lines = 19.81 MHz. And 19.85 / 53.68 = 0.370, the slow-motion factor itself.

The readings also moved by 0.16% from one 100 ms window to the next. A locked PLL repeats to a
few parts per million. The PLL's `locked` output was not connected to anything, so nothing had
reported it.

The meter that replaced this probe is in [`de25-bench-methods.md`](de25-bench-methods.md) §3.

### 4.3 Why a slow video clock slows the whole machine

This is the core's design, on the DE10 as well. With `syncVideoOut` 0, which `PSX.sv` ties it
to, `gpu_videoout_async.vhd` counts lines and fields on the video clock and passes the vblank
interrupt, the hblank timer input and the vsync reports to the CPU's clock domain. The BIOS and
nearly every game wait for vblank. The sound runs on the CPU clock, so its pitch was right while
every note lasted 2.7 times too long.

The DE10 uses the same coupling on purpose: its fast-forward retunes the video PLL to 85 MHz.

Nothing else ties the CPU's pace to video timing.

### 4.4 Why the PLL did not lock

An unlocked IOPLL on this board runs free with its VCO near its floor. The video PLL read 19.85
MHz with counters 306 / 5 / 57 and 20.9 to 21.0 MHz with 58 / 1 / 54: a VCO of 1.13 GHz both times,
whatever was asked for.

The PLL that failed and the one of the same type that works differ in one thing:

| | `pll_ddr` (locks) | PSX `pll2` as first built (never locked) |
|---|---|---|
| Site type | HVIO, fabric-feeding | HVIO, fabric-feeding |
| Reference | `clk_br`: runs from user-mode entry | `CLK_50M`: starts at the release, seconds later |
| Reset | released on the reference's third edge | released 15 reference cycles after the release |

Altera's rule is that every reference clock of an IOPLL is stable and free-running when
configuration starts, because the I/O manager calibrates the PLL then and the PLL locks once
calibration is done (Agilex 5 Clocking and PLL User Guide, "PLL Calibration"). A reference that
appears seconds after user-mode entry is outside that rule. The guide treats recalibration of an
HVIO IOPLL as a request the design makes, and on the bench a later reset pulse did not make the
unlocked PLL lock (one run).

**Bench result, 2026-12-05.** Each line is one build, the video PLL at the same site every time.

| Counters M / N / C | Reference | Loads | Video PLL | Other PLLs |
|---|---|---|---|---|
| 306 / 5 / 57 | `CLK_50M` | 1 with the probe, many before it | unlocked, 19.86 MHz | locked |
| 58 / 1 / 54 | `CLK_50M` | 3 | unlocked, 20.99 MHz, every load | locked |
| 58 / 1 / 54 | `clk_br` | 6 | locked, 53.7037 MHz | locked |
| 189 / 4 / 44 | `clk_br` | 1 | locked, 53.6932 MHz | locked |
| 189 / 4 / 44, the release build (no probe) | `clk_br` | 2 | not readable; 20 fields a second per buffer and 18.0 s to the BIOS menu, as on the locked builds | not readable |

So the counters are not the cause and the reference timing is. With the early reference the count
is steady to one part in 280,000, the core gives 59.6 to 59.9 fields a second, a reset pulse
drops the lock and it returns (the loss counter reads 1), and the time from load to the BIOS menu
falls from 25 s to 15.6 s.

## 5. The fix, and the rule for a port

In the framework (`sys/emu_ports.vh`, `sys/de25/sys_top_de25.sv`), under `MISTER_DE25`:

- emu has two more inputs, `PLL_REFCLK` and `PLL_REFRST`: `clk_br` and the reset `pll_ddr` uses.
- A core PLL at an HVIO site takes that pair, not `CLK_50M`.
- Such a PLL runs before the release. So that the core's logic still has no clock edge before
  the release, the core passes the PLL's output through the framework's clock gate, with an
  enable that is a register on `CLK_50M` (it sets on `CLK_50M`'s second edge).

The PSX core's `de25/rtl/pll2.sv` is the pattern. The DE10 build reads the same source text as
before; the framework's `tb/de25/de10_same.sh` checks that.

**For a port:**

1. List the core's clocks. Four from one VCO fit the core `pll`. A fifth, or one that needs
   another VCO, is a second IOPLL, and the fitter will put it at an HVIO site.
2. Give that second IOPLL `PLL_REFCLK` and `PLL_REFRST`, and gate its outputs.
3. Connect `locked` to something that can be read. An unlocked PLL still produces a clock.
4. Measure every clock on the board with the probe before believing a symptom.

**The same fault a second time (2026-12-06).** The rule applies to the framework's own PLLs as
well. A project with the fabric-side LPDDR4 moves `pll_audio` to an HVIO site, and the first such
builds left it on `CLK_50M`: no HDMI audio and no transmitter set-up, behind a picture that
looked right ([`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md), PLL sites). The framework's lint
checks every PLL's site and reference after a fit.

## 6. Open

- **One load with no PLL locked.** On 2026-12-05 one load of a test build showed all four PLLs
  on `CLK_50M` unlocked, `pll_pix`, `pll_audio` and the core `pll` included, each with its VCO
  near 1.0 GHz, while `pll_ddr` was locked. The core ran with its CPU at 43% speed. Main had
  loaded twice that time, 25 ms apart, and the same boot later ended in a kernel panic. After a
  power cycle, twelve loads in a row had those three PLLs locked, three of them of the same
  bitstream, and a deliberate double load request produced one load. Not reproduced and not
  explained. Altera's rule (§4.4) covers these three PLLs as well: they work on a late reference
  without being promised to. Moving them to `PLL_REFCLK` with gated outputs would put every PLL
  inside the rule; the SDRAM clock's phase against a gated core clock must then be measured again. Route A put `pll_pix` on V16,
  which runs from power-on; the core `pll` and `pll_audio` still start late in a core without the fabric memory.
- **No fast-forward.** The DE10 retunes the video PLL at run time (53.693 MHz NTSC, 53.203 MHz
  PAL, 85 MHz while fast-forward is held). The DE25's PLLs are fixed, so each rate of a core's clock is a PLL of
  its own behind a glitch-free selector. NTSC and PAL are built (§7.3, on the board
  2026-12-06). The 85 MHz rate is not: it would take a third PLL (one bank-6 site is left) and
  a third selector input, for a convenience that is not part of running a game correctly. The
  owner asked for PAL before the release, not for this. A reconfigurable HVIO IOPLL was the
  other candidate; it needs an explicit recalibration after each change and was not tried.
- **Closed 2026-12-15: the core clocks.** They were 432 ppm slow from one PLL. The release is 0.05 ppm fast, by a
  second PLL stage. §7.2 has what that costs.
- **Closed 2026-12-15: the fixed 60.000 Hz HDMI output.** A core's 59.9 fields a second do not divide into it, so a
  frame repeated now and then. On route A Main sets the pixel clock per mode, and with `vsync_adjust=2` the fabric trims V16
  until the output follows the core. PSX followed its own frame rate on the board on 2026-12-15
  ([`de25-si5332-overview.md`](de25-si5332-overview.md)). Not recorded yet: a long session, and more than one board.
- **MemTest's video PLL** sits at the same bank 6F site on `CLK_50M` (27 MHz, counters 297 / 5)
  and failed the same way: the scaler got 22.8 frames a second from it. The memory test does not
  use that clock, so its results stand. With the same fix the scaler gets 59.8 frames a second
  **[V: one load, 2026-12-05]**.
- **A core PLL's lock is not reported to the host.** Since the framework of 2026-12-24 `DDR_STAT` reports the locks of
  the shell's PLLs: `pll_ddr`, `pll_pix` and `pll_audio` (["When a core does not
  start"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#when-a-core-does-not-start)).
  For the core's own PLLs only a probe build, or a word of the core's own, shows it. A status bit per PLL would have
  shortened this hunt by a day.

## 7. How close the clocks can get

Worked out on 2026-12-06 for two questions: the core clocks' 432 ppm, and a PAL video clock.
The PAL clock (§7.3) and the closer core clock (§7.2) are both in the PSX releases and ran
on the board. For a new core use `de25/tools/pll-search.py` in the framework, which does this search. **In use today:** §7.2's last form
(`pll_up` on BF23, +0.049 ppm) and §7.3's PAL PLL. Everything before "Route A" in §7.2 is the way there.

### 7.1 The limits

From the IP generator's own checker for this device, with its advanced parameters on: the phase
detector takes 10 to 325 MHz, the VCO runs from 600 to 3200 MHz, and M is 4 to 320. The search
below tried every legal M, N and output counter. For the core clocks the first output counter
must divide by 6, so that 1x, 2x and 3x are exact. The framework's `pll-search.py` came later.

### 7.2 The core clocks, target 33.8688 MHz

| Reference | Counters M / N / C | Error | Cost |
|---|---|---|---|
| 50 MHz, one PLL | 195 / 4 / 72 | -432 ppm | none; the next best single PLL is +593 ppm |
| the fabric memory's 166.6667 MHz pin | 239 / 14 / 84 | +91 ppm | not tried; only a core that builds the memory has it |
| the NTSC video PLL's spare output, 2362.5 / 71 = 33.2746 MHz | 171 / 2 / 84 | +1.1 ppm | no new PLL, no framework change |
| `pll_ddr`'s spare output, 3200 / 137 = 23.3577 MHz | 87 / 1 / 60 | -5.5 ppm | a new reference port in the framework |
| `pll_audio`'s spare output, 2900 / 41 = 70.7317 MHz | 181 / 7 / 54 | +2.5 ppm | the same, and `pll_audio` has two sites |
| a first-stage PLL of its own | for example 237 / 4 / 10, then 83 / 11 / 66 | 0.02 to 0.05 ppm | one more PLL site |

A cascade here means the first PLL's output through the clock network into the second PLL's
reference, not the dedicated cascade path, which the HVIO sites do not have. The generator
accepts the counter sets. The trial fits below found the tool's rules for it.

What a cascade changes besides the frequency:

- The first PLL's jitter reaches the SDRAM clock. The SDRAM margin has to be checked again.
- MemTest tests at the core's clock, so it needs the same cascade to stay the same setting.
- `make-ip.sh` generates every PLL for one reference frequency. It needs one per PLL.
- The core PLL's reference starts when the first PLL locks. With one PLL it starts at the release (§6).

For scale: 432 ppm is 0.043%, about 1.6 seconds an hour, or about 245 CPU cycles in each frame
of about 565,000. An oscillator's own tolerance is usually tens of ppm.

**Trial fits, 2026-12-06.** The owner asked for a trial of the third row (+1.1 ppm) on top of
the PAL commit: the core PLL's reference from the NTSC video PLL's second output counter. A
trial branch, not for release. Quartus calls this "core clock network cascading" and has rules
for it that the generator's counter check does not show:

| Trial | Stops at | What the tool says |
|---|---|---|
| the core PLL's reference wired to the video PLL's output | synthesis, error 20181 | the downstream PLL needs a `permit_cal` input, tied to the upstream PLL's `locked` |
| the same with `permit_cal` | fitter, error 22851 | the upstream PLL must be generated as an upstream |
| the same with the upstream option | fitter, error 175005 | the video PLL's site, `IOPLL_X106_Y2_N346`, has no `CAN_CASCADE` |
| the two PLLs' sites exchanged | fitter, error 175005 | the same site, now for the core PLL |

So both ends of a cascade need a site that can cascade, and the bank-6 HVIO sites cannot be
either end. That rules out the rows of the table that start from the video PLL, `pll_ddr` or
`pll_audio` where those sit in bank 6, and it rules out a first-stage PLL of its own there.

What is left for a project with the fabric memory: the bottom I/O bank has three IOPLLs, the
memory's controller holds one (`IOPLL_X63_Y0_N84`), and the other two are `pll_pix` (`N0`) and
the core PLL (`N91`). The top bank's three are the HPS memory's bank, where a fabric PLL
changes the HPS IO hash. Leaving out PAL frees nothing: the PAL PLL is at an HVIO site.

| Option | Error | Cost |
|---|---|---|
| A: `pll_pix` as the upstream, its VCO 2970 MHz / 57 = 52.105263 MHz, then 39 / 1 / 60 | -11.2 ppm | a third output on `pll_pix` and a reference port to the core, both in the framework; the core PLL's reference starts when `pll_pix` locks |
| B: move `pll_pix` to the last free HVIO site, so the video PLL can take `N0` | +1.1 ppm | `HDMI_TX_CLK`'s timing (+0.13 ns setup today) and `pll_pix`'s reference have to be redone |
| C: stay at one PLL | -432 ppm | none |

The owner chose a trial of A on 2026-12-06. It fits. The trial branch is
`de25-psx-cascade-pix-trial`; the same change written for release is `de25-psx-r4-casc`, and
its build `r4` is byte for byte the trial's second build:

| | `r3` (one PLL) | the trial |
|---|---|---|
| Core clock | 33.854167 MHz, -432 ppm | 33.868421 MHz, -11.2 ppm |
| Core PLL | 50 MHz x 195 / 4 / 72 | 52.105263 MHz x 39 / 1 / 60 |
| PLL sites, all eight | | the same |
| HPS IO hash | | the same |
| `HDMI_TX_CLK` setup / hold | +0.130 / +0.907 ns | +0.137 / +0.904 ns |
| Core 3x clock, worst setup | +2.843 ns | +2.772 ns |
| `SDRAM_CLK`, PLL output to pin | 6.776 ns | 6.820 ns |
| SDRAM clock phase | 4923 ps | 4921 ps |
| Uncertainty the analyser applies to the 3x clock | 0.070 ns | 0.100 ns |

Three things about it:

- **One path is declared untimed.** `pll_pix`'s lock output goes to the core PLL's `permit_cal`.
  The analyser times it from the 50 MHz reference to the 52.1 MHz cascade clock, 0.2 ns apart,
  across 4.5 ns of routing, so it fails by 4.7 ns in any placement. The signal is a level that
  only orders the two calibrations, so `de25_lw.sdc` cuts it. No vendor note was found that
  says to; it is a judgement.
- **Start-up.** The release opens `CLK_50M`; `pll_pix` leaves reset on its third edge and
  locks; the core PLL leaves reset 15 cycles after the release and calibrates when `pll_pix`
  reports lock. A warm reboot resets neither.
- **It ties the core clock to the HDMI pixel clock.** `pll_pix` must stay at 148.5 MHz. A later
  change that retunes `pll_pix` to lock the HDMI frame rate to the core would move the core
  clock with it, and this cascade would have to go or change. The Si5332 route's pin swap
  moves every PLL but `pll_pix` to another clock pin
  ([`de25-clocks-inventory.md`](de25-clocks-inventory.md) §2.3).

For the framework it is one more output on `pll_pix`, two `emu` ports under a macro, and a
per-project file with the numbers. A project without the file and the macro gets the same IP
and ports as before, so the Menu and other cores do not change.

**On the board, 2026-12-06, and the decision.** MemTest with the same reference (build `r2`,
101.605263 MHz at 4921 ps, CL2) ran 2 minutes without an error. The PSX build boots Symphony of
the Night with picture and sound, and a savestate round trip works. The owner then chose this
form for the release: PSX `r4` and MemTest `r2`.

The lock words were not read on `r4`: its probe variant missed `HDMI_TX_CLK` setup by about 0.1 ns in two fits. They
were read on the route-A build below.

**Route A, 2026-12-10: the upstream moves off `pll_pix`.** On route A the framework retunes
`pll_pix` per video mode and trims V16, so option A's cascade is refused there. The first
table's last row replaces it: a first-stage PLL of the framework's own, `pll_up`, on BF23, which
nothing moves. The file is `de25/core_up`; the reference is the framework's
[DE25_PLL.md §2.4](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md#24-a-closer-core-clock-de25core_up).

- The first PSX line was `297 5 57 39 1 60 30 20 20@4921ps`: 50 MHz x 297 / 5 / 57 = 52.105263 MHz from
  `pll_up`, then `r4`'s core PLL unchanged. The fit report gives the same 33,868,420, 67,736,841
  and 101,605,262 Hz and the same 4921 ps as `r4`'s.
- Sites, with the fabric memory: `pll_up` at `IOPLL_X63_Y0_N0` (where `pll_pix` was), the core
  PLL at `N91`, the memory's at `N84`. `pll_pix` goes to V16's own HVIO site, `pll_ddr` to
  `IOPLL_X1_Y3_N346`. Nine of eleven PLLs. One cascade per project is the limit.
- The video, audio and `pll_ddr` PLLs keep their counters and take BF23 in place of V16. Both
  pins are outputs of one chip on one crystal, so no clock changes against `r4`.
- Fit of that line (a bench build, 0f40329, not published), with the Si5332 block:

| | `r4` | route A |
|---|---|---|
| ALMs needed, of 46,800 | 44,293 | 46,004 |
| `HDMI_TX_CLK` setup / hold | +0.137 / +0.904 ns | +0.366 / +0.488 ns |
| Core 3x clock, worst setup | +2.767 ns | +2.851 ns |
| `SDRAM_CLK`, PLL output to pin | 6.820 ns | 6.776 ns |
| HPS IO hash | | the same |

- **The released image** (`de25-psx-20261215`, built from ce03a4e) was the second one built, for comparison. The
  upstream's VCO is free now, so closer counter sets exist. The one built is
  `249 4 110 79 1 66 33 22 22@4921ps`: 28.295455 MHz from `pll_up`, then 33.868802, 67.737603
  and 101.606405 MHz, +0.049 ppm against the DE10. Nothing else differs from the route A image.

| | `r4` and the first route-A image | the released image |
|---|---|---|
| Core clocks against the DE10 | -11.189 ppm | +0.049 ppm |
| Upstream PLL: PFD, VCO | 10 MHz, 2970 MHz | 12.5 MHz, 3112.5 MHz |
| Core PLL: PFD, M, VCO | 52.105 MHz, 39, 2032.1 MHz | 28.295 MHz, 79, 2235.3 MHz |
| `SDRAM_CLK` phase | 4921.00 ps | 4920.95 ps |
| Clock uncertainty the timing analyser applies | 0.100 ns | 0.090 ns |
| ALMs needed (route A: 46,004) | | 46,136 |
| `HDMI_TX_CLK` setup / hold | | +0.366 / +0.488 ns |
| Core 3x clock, worst setup | | +2.976 ns |

- A set at +0.019 ppm exists (`281 5 241 122 1 42 21 14 14@4921ps`). It was not built: its core
  PLL compares at 11.66 MHz with M 122, against 28.3 MHz and 79 here. Every closer set has an
  odd counter on the 2x clock (33 here); the timing analyser gives that clock a 50 % duty cycle
  and the same minimum pulse width slack as before.
- The uncertainty row is the tool's model, not a measurement.
- **MemTest** takes the same step. Its bench build (64847bd) used the first line's counters; the release
  (`de25-memtest-20261215`, d1fec66) uses the released PSX image's, 101.606405 MHz with CAS latency 2. The figures
  that follow are the bench build's. It has no fabric memory, so `pll_up` sits at `IOPLL_X63_Y0_N84` and `pll_ddr`
  keeps the site the Template ran on a board. 12,488 ALMs, 7 of 11 PLLs, timing met (SDRAM
  clock domain +3.764 ns setup), `SDRAM_CLK` 6.795 ns from PLL output to pin.

**On the board.** The first route-A image ran on 2026-12-10 at a fixed 1080p output: every PLL locked, none lost, and
the core's NTSC frame counted against BF23 at 59.8173 Hz, the rate its `clk_vid` gives (within about 2 ppm). The
released image ran on 2026-12-15: every PLL locked, and `clk_1x` counted against BF23 at 33.868802 MHz, within 0.01 ppm
of the counters. MemTest's release ran 28 minutes, 263 passes, without an error. Not recorded: the cascade's lock over
a long session, and the jitter of the cascaded clock.

### 7.3 A PAL video clock, target 53.203425 MHz

| Reference | Counters M / N / C | Error |
|---|---|---|
| 50 MHz | 83 / 2 / 39 (generated as 166 / 3 / 52) | +32.0 ppm; the next best single PLL is -64 ppm |
| the NTSC video PLL's spare output, 2362.5 / 199 | 121 / 1 / 27 | +1.7 ppm |
| `pll_ddr`'s spare output, 3200 / 137 | 41 / 1 / 18 | +2.7 ppm |
| `pll_audio`'s spare output, 2900 / 263 | 193 / 1 / 40 | -0.06 ppm |

`pll_ddr` / 137 is the one output that serves both the core clocks (-5.5 ppm) and PAL
(+2.7 ppm). The NTSC video PLL has one spare output, so it can serve one of the two.

**Trial fit, 2026-12-06** (one bank-6 site was then still free; on route A `pll_ddr` has it). The PSX release candidate plus a second fixed video PLL from 50 MHz
(+32 ppm) and Altera's clock-control IP as a glitch-free two-input selector, switched by the
core's region flag.

| PAL PLL site | Result |
|---|---|
| none given; the fitter chose `IOPLL_X63_Y53_N0` (bank 3A) | fits, but the HPS IO hash changes, so the core would not load. The framework's lint fails it |
| `IOPLL_X121_Y31_N846` (bank 6H) | pass: no negative slack, HPS IO hash unchanged, lint passes |
| `IOPLL_X1_Y3_N346` | pass, the same |

At the bank 6H site: 8 of 11 PLLs, 44,137 ALMs, `HDMI_TX_CLK` setup +0.088 ns and hold
+0.945 ns, both video clocks setup +8.4 ns and hold +0.058 ns. The selector takes the place of
the video clock's gate, so the design still has four clock gates and no more global clocks than
before. The selector is 6 registers and about 4 ALMs of logic ahead of its clock gate: both video
clocks pass through logic cells before the clock network. One bank-6 PLL site stays free.

**In the release candidate, and on the board (2026-12-06).** The owner ruled that PAL goes in
before the release. The clean form uses the bank 6H site. In the framework it is one more file,
`de25/vid_alt_mhz`: a project that has it gets a second video PLL at that rate and the selector
IP generated. Both PLLs run all the time on `PLL_REFCLK`; the core's region flag picks one, the
same flag that retunes the DE10's PLL. The build (`r3`): no negative slack, HPS IO hash
unchanged, 44,131 ALMs, `HDMI_TX_CLK` setup +0.130 ns and hold +0.907 ns, both video clocks
setup +8.59 ns and hold +0.092 ns.

| Reading on the board | NTSC disc | PAL disc (MediEvil, Europe) | NTSC disc again |
|---|---|---|---|
| video clock | 53.693 MHz | 53.205 MHz | 53.693 MHz |
| fields a second | 59.6 | 49.9 | 59.6 |
| lock losses, any PLL | 0 | 0 | 0 |

The other clocks read the same through both switches (audio 24.576, DDR 100, HDMI 148.5, core
33.854 MHz), the scaler's read-error count stayed 0, and the game played. The probe build can
also flip the selector by hand, so each PLL can be read without the other region's disc.

Open: the two PLLs after a cold power-on, and a region change in the middle of a game (the
check above changed discs).

## 8. Switching a core's clocks

A PLL here has fixed counters, so each rate is a PLL of its own, and a glitch-free selector picks one. PSX does it for
the video clock. Minimig does it for its whole clock set, and so do NES, C64, VIC-20, Mega Drive and other ports with
two regions. Marks as in [`de25-porting-lessons.md`](de25-porting-lessons.md).

**Build the selector without an `ENABLE` port.** Minimig's trial fits (COMPILE, 2026-12-20):

| Trial | Result |
|---|---|
| selectors with an enable, five variants | no placement: errors 175001, 175006, 24403, 23276. The clock gate's enable has no way in from the core's logic |
| two selectors, no enable | fits, timing met |
| three selectors, no enable (the release) | fits, timing met |
| four selectors, no enable: NES with a PAL PLL at `IOPLL_X63_Y0_N84`, and C128 (releases of 2026-12-26 and 25) | fits, timing met |

C128 needed one more line in its timing file: two clocks that reach the same net through a selector, and never run
together, must be declared exclusive there. Without it the analyser compared them and reported four missed skew bounds
(its notes).

**The order of a switch** (SIM; Minimig's release has it):

1. Both PLLs run all the time. Wait until the new one is locked.
2. Stop the memory controllers' new work, hold the core in reset, and wait until every open transfer has ended.
3. Wait some clocks (Minimig: 31), move the select, wait again (127) until the new clock runs.
4. Release the reset, then the memory controllers.

SDRAM contents survived such a switch in simulation. The timing file needs the two clock sets as logically exclusive
groups, or the tool times one against the other.

**Not settled:**

- NES's region switch has passed its bench (SIM). A PAL game is not on the release's list of what was tried.
- SNES has no PAL PLL.
- One reconfigurable PLL beside a fixed one, for cores with many rates, is in the framework
  ([DE25-RATES.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-RATES.md)). It has passed
  its bench. It has never been in a Quartus build.
- **1080p with `vsync_adjust=2` cannot follow a core faster than 60.000 Hz** (CALCULATED): NTSC NES and SNES need
  148.745 MHz,
  and the output stops at 148.5. The result is one dropped frame about every 10 s. The same holds for PAL cores just above
  50 Hz at 1080p50. 720p has room.
- With `vsync_adjust=2` the scaler goes to one frame buffer before the output has caught up with the core, so the picture
  may tear for the first seconds (READ).
