# DE25-Nano: a core's clocks, and the PLL that never locked

**Status as of 2026-12-05.** Bench notes from the PSX port. One fault is explained, fixed and
confirmed on the bench (the PSX core's video clock). One observation is not explained (§6).
§7 (clock accuracy and a PAL clock) was added on 2026-12-06 and is desk work plus trial fits.
Sources: the
core framework's `de25/README.md` ("Clocks and resets") in the fork `mcfbytes/PSX_MiSTer`, and
the bench readings quoted here.

## 1. Short version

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

| Clock | Source | Runs from |
|---|---|---|
| `clk_br` | the board's 50 MHz pin through a gate | user-mode entry, and through a warm reboot |
| `CLK_50M` (the core's port) | the same pin through a second gate | the release |
| `clk_ddr` 100 MHz | `pll_ddr`, reference `clk_br` | user-mode entry (its gated copy from the release) |
| `clk_hdmi` 148.5 MHz | `pll_pix`, reference `CLK_50M` | the release |
| `clk_audio` 24.576 MHz | `pll_audio`, reference `CLK_50M` | the release |
| the core's clocks | the core's `pll`, reference `CLK_50M` | the release |
| `PLL_REFCLK`, `PLL_REFRST` (the core's ports, new) | `clk_br` and `pll_ddr`'s reset | user-mode entry |

Every PLL is an integer-N IOPLL generated for the 50 MHz reference. None has a reconfiguration
port.

## 3. Where the PLLs sit

From the PSX build's fit report. The device has eleven IOPLLs; six are in use, one of them the
HPS memory interface's.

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
- **The HVIO sites in banks 6E to 6H have two output counters**, no compensation modes and no
  cascading.
- **Integer-N from 50 MHz.** The PSX clocks are 33.854167 / 67.708333 / 101.5625 MHz, the
  DE10's 1:2:3 ratios exactly and 432 ppm slow. The video clock is 50 × 189 / 4 / 44 =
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
now fails a fit with `pll_pix`, or `pll_audio` without that memory, at an HVIO site.

## 6. Open

- **One load with no PLL locked.** On 2026-12-05 one load of a test build showed all four PLLs
  on `CLK_50M` unlocked, `pll_pix`, `pll_audio` and the core `pll` included, each with its VCO
  near 1.0 GHz, while `pll_ddr` was locked. The core ran with its CPU at 43% speed. Main had
  loaded twice that time, 25 ms apart, and the same boot later ended in a kernel panic. After a
  power cycle, twelve loads in a row had those three PLLs locked, three of them of the same
  bitstream, and a deliberate double load request produced one load. Not reproduced and not
  explained. Altera's rule (§4.4) covers these three PLLs as well: they work on a late reference
  without being promised to. Moving them to `PLL_REFCLK` with gated outputs would put every PLL
  inside the rule; the SDRAM clock's phase against a gated core clock must then be measured again.
- **No PAL clock and no fast-forward.** The DE10 retunes the video PLL at run time (53.693 MHz
  NTSC, 53.203 MHz PAL, 85 MHz fast-forward). The DE25 clock is fixed at NTSC, so a PAL game's
  video timing runs about 0.9% fast and fast-forward does not speed up. Candidates: a
  reconfigurable HVIO IOPLL (it needs an explicit recalibration after each change), or a PLL per
  rate behind a glitch-free clock multiplexer. The second form fits (§7.3); it has not run on a
  board, and it waits for the owner's decision.
- **The core clocks are 432 ppm slow.** §7 lists what a closer clock would cost.
- **The HDMI output is a fixed 60.000 Hz.** The core's 59.9 fields a second do not divide into
  it, so a frame repeats now and then. The DE10 hides this by tuning its pixel clock to the
  core.
- **MemTest's video PLL** sits at the same bank 6F site on `CLK_50M` (27 MHz, counters 297 / 5)
  and failed the same way: the scaler got 22.8 frames a second from it. The memory test does not
  use that clock, so its results stand. With the same fix the scaler gets 59.8 frames a second
  **[V: one load, 2026-12-05]**.
- **Lock is not reported to the host.** Only a probe build shows it. A status bit per PLL in the
  shell would have shortened this hunt by a day.

## 7. How close the clocks can get

Worked out on 2026-12-06 for two questions: the core clocks' 432 ppm, and a PAL video clock.
Nothing in this section has run on a board, and only §7.3 has been through a fit.

### 7.1 The limits

From the IP generator's own checker for this device, with its advanced parameters on: the phase
detector takes 10 to 325 MHz, the VCO runs from 600 to 3200 MHz, and M is 4 to 320. The search
below tried every legal M, N and output counter. For the core clocks the first output counter
must divide by 6, so that 1x, 2x and 3x are exact. The search script is not in a repository.

### 7.2 The core clocks, target 33.8688 MHz

| Reference | Counters M / N / C | Error | Cost |
|---|---|---|---|
| 50 MHz (today) | 195 / 4 / 72 | -432 ppm | none; the next best single PLL is +593 ppm |
| the fabric memory's 166.6667 MHz pin | 239 / 14 / 84 | +91 ppm | not tried; only a core that builds the memory has it |
| the NTSC video PLL's spare output, 2362.5 / 71 = 33.2746 MHz | 171 / 2 / 84 | +1.1 ppm | no new PLL, no framework change |
| `pll_ddr`'s spare output, 3200 / 137 = 23.3577 MHz | 87 / 1 / 60 | -5.5 ppm | a new reference port in the framework |
| `pll_audio`'s spare output, 2900 / 41 = 70.7317 MHz | 181 / 7 / 54 | +2.5 ppm | the same, and `pll_audio` has two sites |
| a first-stage PLL of its own | for example 237 / 4 / 10, then 83 / 11 / 66 | 0.02 to 0.05 ppm | one more PLL site |

A cascade here means the first PLL's output through the clock network into the second PLL's
reference, not the dedicated cascade path, which the HVIO sites do not have. The generator
accepts the counter sets. No fit has been run, so two things are open: whether a bank-6 PLL's
second output counter can drive a global clock to the core PLL in bank 2A, and whether one more
clock gate has a site.

What a cascade changes besides the frequency:

- The first PLL's jitter reaches the SDRAM clock. The SDRAM margin has to be checked again.
- MemTest tests at the core's clock, so it needs the same cascade to stay the same setting.
- `make-ip.sh` generates every PLL for one reference frequency. It needs one per PLL.
- The core PLL's reference starts when the first PLL locks. Today it starts at the release (§6).

For scale: 432 ppm is 0.043%, about 1.6 seconds an hour, or about 245 CPU cycles in each frame
of about 565,000. An oscillator's own tolerance is usually tens of ppm.

### 7.3 A PAL video clock, target 53.203425 MHz

| Reference | Counters M / N / C | Error |
|---|---|---|
| 50 MHz | 83 / 2 / 39 (generated as 166 / 3 / 52) | +32.0 ppm; the next best single PLL is -64 ppm |
| the NTSC video PLL's spare output, 2362.5 / 199 | 121 / 1 / 27 | +1.7 ppm |
| `pll_ddr`'s spare output, 3200 / 137 | 41 / 1 / 18 | +2.7 ppm |
| `pll_audio`'s spare output, 2900 / 263 | 193 / 1 / 40 | -0.06 ppm |

`pll_ddr` / 137 is the one output that serves both the core clocks (-5.5 ppm) and PAL
(+2.7 ppm). The NTSC video PLL has one spare output, so it can serve one of the two.

**Trial fit, 2026-12-06.** The PSX release candidate plus a second fixed video PLL from 50 MHz
(+32 ppm) and Altera's clock-control IP as a glitch-free two-input selector, switched by the
core's region flag. A trial branch, not for release.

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

Open: the PAL PLL's lock, the field rate with a PAL disc, and a region change, all on the board.
