# MiSTer's add-on SDRAM module on the DE25-Nano

**Status as of 2026-12-16.** Bench notes from one DE25-Nano rev B and one XS-DS v2.9 module, measured
with a diagnostic MemTest image (MemTest_MiSTer fork, local branch `de25-addon-diag`). Run 4, which
checks the second chip with the repaired initialisation and a 6 mA build, is running; the sections
that depend on it say so. The framework side is in the Template fork's
`docs/DE25-ADDON-SDRAM.md` (branch `de25-addon-sdram`).

## Short version

- The module works on the DE25-Nano's GPIO 1 header (JP2). Chip 1 has a clean phase window at every
  clock from 167 MHz down to 45 MHz, as on the DE10-Nano; chip 2 matches it down to 130 MHz, and its
  lower clocks are re-measured in run 4.
- The DE10-Nano's fixed phase, 180 degrees (an inverted clock), is inside the working range from
  about 70 to 167 MHz. Measured: 80 to 167 MHz clean at 180 degrees, 70 MHz at the edge, 60 MHz and below
  outside. Every DE10 core that runs the module at 85 to 167 MHz has that phase.
- The DE25's pad delays are close to the DE10-Nano's, not longer. Timing analysis of the same
  controller on both boards: command pads 8.05 ns (DE25) vs 8.34 ns (DE10), SDRAM clock pad 7.54 vs
  7.93 ns. The DE25 samples read data 0.6 to 1.7 ns later relative to the SDRAM clock; the DE10's
  timing at 180 degrees is about 180 degrees plus 0.27 ns here.
- **The earlier finding was wrong.** An earlier run (2026-12-14) concluded that every phase fails at 120 MHz and below,
  because of a one-clock read offset. That was not timing. During the phase sweep, the module's second chip
  received a corrupted command at the late edge of the window and loaded a wrong mode register:
  one CAS latency less, and a burst of one. The bench controller never repaired it, because every
  re-initialisation after the first one sent LOAD MODE with bank address 3, which the chip
  does not take as a mode-register write. That controller is the DE10 MemTest's, unchanged. The
  first chip, swept the same way, follows the pad-timing window at every clock.
- What a core needs: the SDRAM pins on JP2, I/O-cell registers (already the default), and the
  SDRAM clock at the DE10's 180 degrees. No change to the controller's read latency, and no
  per-clock tables.

## The module

XS-DS v2.9 ("dual SDRAM", 128 MB), the module most DE10-Nano owners have.

| Part | What it does |
|---|---|
| 2x AS4C32M16SB-6 (Alliance, 512 Mbit, 3.3 V) | chip 1 and chip 2, 64 MB each, sharing every line but the select |
| 74LVC1G04 | chip 2's CS# is the inverse of header pin 33 (chip 1's CS#): one chip is always selected |
| LM1117-3.3 | the module's own 3.3 V, from the header's 5 V on pin 11 |

- A11 and A12 double as DQML and DQMH. CKE is tied high, so the chips never enter power-down.
- A controller that holds CS# low sees chip 1 alone (32 or 64 MB cores). A 128 MB controller
  selects chip 2 with CS# high.
- The module's schematic and MiSTer's pin file (`sys/sys.tcl`) disagree on four DQ pairs (header
  pins 3/4, 5/6, 7/8, 9/10). The pin file is what every core uses; swapped data lines do not matter to an
  SDRAM.

## Fitting it

- **Header: GPIO 1 (JP2).** The module goes on JP2, pin 1 to pin 1. The pin map below is for JP2.
  A JP1 (GPIO 0) build needs its own pin file and timing check: JP1's pins are in other banks, far
  from the PLL that clocks the SDRAM.
- **Clearance.** Check the board around JP1: a power inductor marked `WE 1R5` stands near that
  header. The bench module is on JP2. (Confirm the geometry on your own board revision before
  seating a module on JP1.)
- **Orientation.** Turned round, the module's ground pins land on the header's 5 V (pin 11) and
  3.3 V (pin 29). Check with the power off.
- **Power.** The module takes 5 V from pin 11 for its own regulator. The DE25-Nano allows 1 A on 5 V
  and 1.5 A on 3.3 V per header (user manual, Table 3-11).
- A core built for the module drives 36 of JP2's pins at 3.3 V. Nothing else may be on JP2 then.
- With the wrong header, no 5 V, or the module turned round, the module does not answer.
  MemTest then counts errors at every setting.

## Pin map (JP2)

The module's signals are on JP2 in the same header positions as on the DE10-Nano's GPIO 0. All of them
are 3.3-V LVCMOS. 18 pins are in HVIO bank 6A and 18 in bank 6B.

| Header pin | GPIO_1 | Signal (MiSTer `sys.tcl`) | FPGA pin |
|---|---|---|---|
| 1 | 0 | SDRAM_DQ[0] | BV14 |
| 2 | 1 | SDRAM_DQ[1] | CG26 |
| 3 | 2 | SDRAM_DQ[3] | DM2 |
| 4 | 3 | SDRAM_DQ[2] | CD23 |
| 5 | 4 | SDRAM_DQ[5] | CG23 |
| 6 | 5 | SDRAM_DQ[4] | CE14 |
| 7 | 6 | SDRAM_DQ[7] | CA23 |
| 8 | 7 | SDRAM_DQ[6] | CH16 |
| 9 | 8 | SDRAM_DQ[14] | CV16 |
| 10 | 9 | SDRAM_DQ[15] | CH14 |
| 11 | - | 5 V (module supply) | - |
| 12 | - | GND | - |
| 13 | 10 | SDRAM_DQ[13] | CR6 |
| 14 | 11 | SDRAM_DQ[12] | CH11 |
| 15 | 12 | SDRAM_DQ[11] | CV6 |
| 16 | 13 | SDRAM_DQ[10] | CR14 |
| 17 | 14 | SDRAM_DQ[9] | CR19 |
| 18 | 15 | SDRAM_DQ[8] | CR11 |
| 19 | 16 | SDRAM_A[12] (also DQMH) | CV19 |
| 20 | 17 | SDRAM_CLK | CV11 |
| 21 | 18 | SDRAM_A[9] | CV14 |
| 22 | 19 | SDRAM_A[11] (also DQML) | DJ3 |
| 23 | 20 | SDRAM_A[7] | DF3 |
| 24 | 21 | SDRAM_A[8] | DN2 |
| 25 | 22 | SDRAM_A[5] | CV4 |
| 26 | 23 | SDRAM_A[6] | DD3 |
| 27 | 24 | SDRAM_nWE | CE11 |
| 28 | 25 | SDRAM_A[4] | CE8 |
| 29 | - | 3.3 V | - |
| 30 | - | GND | - |
| 31 | 26 | SDRAM_nCAS | DE1 |
| 32 | 27 | SDRAM_nRAS | DH1 |
| 33 | 28 | SDRAM_nCS | DH2 |
| 34 | 29 | SDRAM_BA[0] | CH4 |
| 35 | 30 | SDRAM_BA[1] | DC2 |
| 36 | 31 | SDRAM_A[10] | DC1 |
| 37 | 32 | SDRAM_A[0] | BV19 |
| 38 | 33 | SDRAM_A[1] | CE6 |
| 39 | 34 | SDRAM_A[2] | BV11 |
| 40 | 35 | SDRAM_A[3] | BV16 |

BV14 and CG26 are also the pads that route A's notes give for a bridge board's Si5332 lines. A
board with that bridge cannot also carry the module on JP2.

## What the bench measured

The bench image is the DE10-Nano MemTest's controller, cycle for cycle (CAS latency 3, burst 4,
read data sampled on the controller's clock four clocks after READ). It has the DE10 MemTest's 64 clock steps from 167 to
45 MHz, plus a run-time SDRAM clock phase in 32 steps a period (step 0x10 = 180 degrees) and a
status page the HPS reads. Each clock and phase was run for two passes over one chip (64 MB).

Clean phase steps (hex) at the DE10's capture point, run 3 (2026-12-15), with the window that the
model below predicts:

| MHz | chip 1 | chip 2 | model | 180 deg (0x10) |
|---|---|---|---|---|
| 167 | 0B-12 | 0A-12 | 0B-14 | in |
| 150 | 09-19 | 09-19 | 0A-19 | in |
| 140 | 08-19 | 07-1B | 09-1B | in |
| 130 | 07-1D | 07-1E | 09-1E | in |
| 120 | 06-1D | 12-1D, then none (see below) | 08-1E | in |
| 110 | 07-1E | none | 08-1E | in |
| 100 | 09-1F | none | 0A-1F | in |
| 90 | 0B-1F | none | 0C-1F | in |
| 80 | 0F-1F | none | 0F-1F | in |
| 70 | 0F-1F | none | 11-1F | edge |
| 60 | 12-1E | none | 13-1F | out |
| 50 | 15-1F | none | 15-1F | out |
| 45 | 15-1F | none | 16-1F | out |

**Chip 1** follows the model at every clock. Below the window, every burst reads back
one word ahead (the second, third and fourth words, then the fourth again). That is the
read-hold side, explained under "Why".

**Chip 2** matches chip 1 down to 130 MHz. At 120 MHz it failed at phase 0x1E, the late edge of the window. After that
it failed at every phase and every clock, including 167 MHz at 0x0F, which had passed an hour
earlier. Chip 1, tested in between, stayed clean. Run 2 (both chips) shows the same thing at
130 MHz, phase 0x1E. Taking each read one clock earlier made exactly one word in four right for chip 2.
The other three words were a constant bus value. That is what a chip with one CAS latency less and a
burst length of one returns. Such a mode is what a WRITE command produces if it is misread as LOAD MODE:
its column address becomes the mode word.

The corrupted mode stayed because of the bench controller, not the chip. MemTest resets its
controller only at the end of a pass, when the last ACTIVE has left bank address 3 on BA. Its
initialisation never sets BA. So after the first initialisation (BA 0 from power-up), every LOAD
MODE went out with BA = 3, and the chip did not take it as a mode-register write. The DE10
MemTest has the same code. It never sweeps the phase, so it never sits at a window edge.
Cores' controllers (SNES, MegaDrive, PSX) set BA to 0 for LOAD MODE.

*Pending (run 4):* the image with BA 0 in the initialisation (`diag3a`) maps both chips again. A
switch restores the old behaviour, to show the corruption and the repair on the same board. A second
build drives the SDRAM outputs at 6 mA instead of 12 mA (`diag3b`). The analyser puts 6 mA command pads 0.55 ns
later (slow corner) and 0.34 ns later (fast corner) than 12 mA, with the clock pad unchanged.

## Why: the timing

The timing analyser on the bench image, slow corner, nanoseconds after the PLL output's edge
(DE10-Nano: the same controller in MemTest's Quartus 17 build):

| Path | DE25 (JP2) | DE10-Nano |
|---|---|---|
| command and address pad | 8.05 (3.70 clock network, 1.60 clock-to-out, 0.40, 2.35 output buffer) | 8.34 |
| SDRAM_CLK pad | 7.54 (PLL dedicated output 0.71, routing 1.96, output buffer 4.87) | 7.93 (DDIO) |
| read data valid at the pad, slow | 2.87 .. 5.16 | 1.68 .. 3.08 |
| read data valid at the pad, fast | 1.29 .. 3.25 | 0.46 .. 1.76 |

- The I/O-cell registers are used: every DQ input, DQ output, output enable, command and address
  pin is packed into its pad's register (fit report, "Input Register / Output Register: yes"). That
  is MiSTer's `FAST_INPUT_REGISTER`/`FAST_OUTPUT_REGISTER` from `sys.tcl`, carried over in the
  framework's `de25/de25_pins.tcl`. HVIO honours them.
- The ~7 to 8 ns is mostly the 3.3 V output buffer and the clock network to the bank, on both boards.
  The two boards differ by well under a nanosecond.
- Fitted to the measurements: with phi the SDRAM clock's delay after the controller's clock, a read
  at CAS latency 3, sampled four clocks after READ, works when

  max(2.0, T - 7.0) <= phi <= min(T - 0.3, 2T - 8.1)   (ns, T = clock period)

  - 2.0: the command's set-up at the SDRAM. The command pads are 0.5 ns slower than the clock pad,
    plus tIS.
  - T - 0.3: the command's hold. A later clock samples the next command.
  - 2T - 8.1: the read's set-up at the FPGA, the round trip from SDRAM_CLK to data back at the
    input register.
  - T - 7.0: the read's hold. With the clock too early, the data comes back a clock early and the
    controller samples the next word. This is what limits low clocks.
- The window grows in nanoseconds from 167 MHz down to about 111 MHz, then stays at 6.7 ns.
  Counted in phase steps, which shrink in nanoseconds as the clock rises, it is widest near 110-130 MHz. Run 2's narrower windows at 130 and 120 MHz
  were chip 2's corrupted mode, not timing.
- 180 degrees (phi = T/2) is inside from T = 5.4 to 14 ns: about 71 to 185 MHz. Below 71 MHz the
  DE10's fixed phase reads one word ahead on this board. The same model, with the DE10's numbers,
  puts the DE10's limit near 60 MHz. That is not measured.

## What fixes what

Ranked, with what each does to a core's accuracy (none of them changes a core's cycle timing):

1. **Clock at 180 degrees, I/O registers on, nothing else.** This is what a DE10 core already does. On the
   DE25 the SDRAM clock is a PLL output at the core's phase (`de25_sdram_clk`, a wire). 180 degrees
   reproduces the DE10's inverted DDIO clock to within 0.3 ns. Cycle-identical to the DE10.
2. **A DDIO clock output.** HVIO has DDR output registers (GPIO user guide 813934, section 3.1.2), so an
   `altddio_out`-style inverted clock is possible. Its pad would then share the data pins' path and
   track them over temperature. This is optional: option 1 already matches the DE10.
3. **6 mA drive** (pending run 4). The device's errata (825514, section 2.7.4, Table 5) allows
   9 outputs per bank at 200 Mbps and 12 at 150 Mbps when 3.3 V outputs switch at 12 mA with a series resistor. JP2 has 18
   per bank. 6 mA allows 15 to 20. That is a pin setting, with no effect on timing in cycles.
4. **Input delay chain.** Up to 4.48 ns on HVIO inputs (data sheet 813918, Table 118), not
   compensated for voltage and temperature (section 7.7.2). It could move the read window. Not
   needed.
5. **PLL compensation mode.** Not a lever. The controller's clock and the SDRAM clock come from one
   VCO, so compensation moves both. Zero-delay-buffer and external-feedback modes exist only on
   HSIO I/O-bank PLLs (PLL user guide 813671, Table 2, section 2.2.6).
6. **Per-clock read latency.** Not needed. It would be a controller change, and with it a change
   in cycle timing.

## How cores use it

- **Which memory.** The DE25-Nano has its own SDRAM: two IS42VM16320G, 1.8 V, wired as MiSTer's 128 MB
  module and driven through the same `SDRAM_*` ports. A core uses either the on-board SDRAM or the
  module, chosen at build time. The 1.8 V parts are slower: their tRCD needs two clocks at
  85.9 MHz, where the DE10 module takes one (NES). A core whose controller depends on the
  DE10's 3.3 V timing (one-clock ACTIVE to READ, CL2 above 100 MHz) belongs on the module.
- **What the framework gives.** A build option that puts `SDRAM_*` on JP2 with the pin file above. It
  parks the on-board SDRAM (CKE low, DQM high) and keeps the core's SDRAM clock phase at 180 degrees
  unless the core sets another. The core's `sdram.sv` stays the DE10's.
- **Cores worth a port test.** SNES (85.909 MHz, CL2, inverted clock, read sampled at CL+1) and
  MegaDrive (107.386 MHz, same pattern). By the model, 180 degrees leaves about 1.2 ns (SNES) and
  2.3 ns (MegaDrive) before the read-hold edge.
- A core whose controller sweeps or trims its phase (none of MiSTer's do) should avoid the window
  edges, and its initialisation should set BA to 0 for LOAD MODE.

## Bench files

- MemTest_MiSTer fork, local branch `de25-addon-diag`: the diagnostic image (`rtl/sdram.v` read
  capture point, `rtl/tester.v` read-only passes, `memtest.sv` control actions), README for the
  probe page.
- Board scripts: `mtd.sh` (status, phase and clock control through the probe page) and `run4.sh`.
  They load each image with Main's `load_core` and log to `/media/fat`.

## References

- Altera, *Agilex 5 General-Purpose I/O User Guide* (813934), section 3.1.2 (HVIO registers, SDR and DDR),
  section 3.2 and Tables 29 and 31 (HVIO drive strengths).
- Altera, *Agilex 5 PLL and Clocking User Guide* (813671), Table 2 and section 2.2.6 (compensation modes
  by PLL type).
- Altera, *Agilex 5 Device Data Sheet* (813918), Table 118 and section 7.7.2 (I/O delay chains).
- Altera, *Agilex 5 Errata* (825514), section 2.7.4, Table 5 (simultaneous switching, HVIO 3.3 V).
- Terasic, *DE25-Nano User Manual* rev B, section 3.7.2 and Tables 3-11 and 3-12.
- Alliance Memory, AS4C32M16SB data sheet (mode register, CAS latency 2/3).
