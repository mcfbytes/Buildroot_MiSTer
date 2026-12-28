# DE25-Nano: where Quartus Prime Pro builds a DE10 core's RTL differently

A MiSTer core is written for the DE10-Nano and built there with Quartus 17 (Standard or Lite). The
DE25-Nano build uses Quartus Prime Pro 26.3. Most RTL means the same thing to both. Some constructs
have no meaning the language defines for synthesis, and there each tool does what it likes. The
core was only ever tested against what Quartus 17 does.

This page records which constructs the two tools build differently, how that was measured, the
sites found in the PSX core, and how to check another core. The rule for a port is: **where the
RTL leaves the result to the tool, the DE25 build must produce what Quartus 17 produces.** Not
what the original console does, and not what looks right.

**Status, 2026-12-23.** Measured on Quartus 17.0.2 and Quartus Prime Pro 26.3 during the PSX port (2026-12-05 and 12-06).
The PSX rewrites are in every PSX release (PSX 6fa3daa), and the two visible faults are gone on the board. This page is about
one silent class only. The constructs Pro refuses, or drops with a warning, are in
[`de25-porting-lessons.md`](de25-porting-lessons.md) section 2: read that first. SNES showed another silent one:
a Verilog value given to a VHDL `std_logic` generic arrives as `'X'` (section 2.6 there).

## Short version

- One class matters: **an integer that can be negative, handed to a `numeric_std` operand declared
  `NATURAL`**. Quartus 17 keeps the sign information; Pro 26.3 drops the integer's sign bit.
- In the PSX core that class has six sites. Two were visible on the DE25: polygon scanlines
  starting left of x = 0 were not drawn, and lightgun coordinates were limited to half their range.
- A second difference exists but had no site in the PSX core or in `sys/`: Pro folds a comparison
  between a ranged integer and a literal outside the declared range to a constant; 17 evaluates the
  bits.
- **A negative decimal (`real`) constant turned into bits loses its low bits in Pro** ("Negative decimal numbers" below).
  It made the Mega Drive hiss loudly.
- Every other construct in these tests is built the same by both tools.

## Negative decimal numbers

Found 2026-12-26 in the Mega Drive port, Quartus Prime Pro 26.3.0 Build 114. When a **negative** Verilog `real`
is multiplied and assigned to a vector, Pro drops low bits of the result, without a warning. In another form of
the same expression `quartus_syn` stops with an internal error. Positive numbers are right. Quartus 17
was not measured with this expression; the DE10-Nano's build of the same filter has no such fault.

| Expression | Right | Pro 26.3 |
|---|---|---|
| `-1.98992552008492529225 * 24'h200000`, as 24 bits | `C05288` | `C05000` |

**What it did.** `sys/iir_filter.v` takes its coefficients as such numbers. The small error made the Mega Drive's
PSG filter unstable: its output stuck at full scale, heard as a loud hiss over the music. The picture, the timing
report and the RTL simulation were all fine.

**The repair.** The framework's filter adds 4.0 before the conversion, so the number is positive, and takes it off
again in the bits. The DE10 text is unchanged. `de25/tools/lint-a5.sh` refuses a negative decimal number anywhere
else. A scan of all ported cores found four that used one: Mega Drive, TurboGrafx-16, Apple IIgs and the
NES's disk-system sound; all four were rebuilt, and the coefficients read back from their netlists.

**How to find such a fault.** Synthesize the suspect module alone, write its netlist, and simulate it beside the RTL
with the same input. That takes seconds, and the first difference names the register.

## How a construct is measured

`qcmp.py` (bench tool, kept with the bench files, not in this repository) takes a one-line VHDL
expression over a 4-bit signed input `a` and a 2-bit unsigned input `b`. It:

1. writes a tiny design around the expression;
2. synthesizes it with Quartus 17.0.2 for Cyclone V (`quartus_map`, then `quartus_cdb --vqm`) and
   with Quartus Pro 26.3 for Agilex 5 (`quartus_syn`, then `quartus_eda --simulation`);
3. reads the logic cells back from both netlists, including arithmetic-mode cells, using the cell
   functions from each vendor simulation model;
4. evaluates both netlists over all 64 inputs and prints the two truth tables.

The width is small on purpose: the whole function is visible, and there is nothing to infer.
`fixchk.py` uses the same machinery to check a rewrite: the old line under 17, the new line under
17 and the new line under 26.3 must be the same function.

## What differs

The integer `E` below comes from a signed value of `W` bits (for example `to_integer(s)` with `s`
signed, or an integer signal with a range that includes negative values).

| Construct | Quartus 17 | Quartus Pro 26.3 |
|---|---|---|
| `E > u`, `<`, `>=`, `<=`, `=` with `u` unsigned | a signed compare: the mathematically right answer | drops `E`'s sign bit and compares the low `W-1` bits as unsigned |
| `to_unsigned(E, N)` | two's complement of `E`, sign-extended to `N` bits | the low `W-1` bits, zero-extended. Equal to 17 only when `N <= W-1` |
| `u + E`, `u - E`, `u * E` | `E`'s `W` bits, zero-extended | `E`'s low `W-1` bits, zero-extended |
| `shift_left(u, E)` and the other shifts | `E`'s `W` bits as an unsigned count | the low `W-1` bits |
| a ranged integer compared with a literal outside its declared range (`r > 5` with `r : integer range 0 to 5`) | evaluated on the bits `r` is stored in | folded to a constant |

Note that Quartus 17 is not consistent across the rows: it sign-extends for `to_unsigned` and
zero-extends for arithmetic. So a fix has to copy the row, not a general idea of "signed".

## What is the same in both tools

Integer division, `mod`, `rem` and `abs` of negative integers; `to_signed`; a signed vector
against an integer; `case` over an integer, with and without `others`; an array indexed out of
range; a don't-care (`'-'`) assignment; a negative value assigned to a natural-range signal and
then used; a ranged integer that exceeds its range and is compared with another signal, used as an
index or in arithmetic; a signal with no driver (its initial value, or 0).

Inferred RAM: for the PSX core's FIFOs (a registered read of a memory written in the same clock)
both tools build an old-data RAM. The mixed-port mode was read from both netlists.

## The PSX core's sites

Found by a GHDL pass: a copy of `numeric_std`'s declarations in which the `NATURAL` operand of the
functions under test is a distinct integer type. Literals still fit; every other integer
expression fails to compile, so GHDL's error list is the list of sites. Passes: comparisons,
arithmetic, `to_unsigned`, shifts. Each site was then read to see whether its integer can be
negative.

| Site | What Quartus 17 builds | What Pro 26.3 built | Rewrite |
|---|---|---|---|
| `gpu_poly.vhd`, `to_integer(xStart(43 downto 32)) > drawingAreaRight` | signed compare | x = -1 compared as 2047: the scanline is skipped | `xStart(43 downto 32) > signed("00" & drawingAreaRight)` |
| `psx_top.vhd`, `to_unsigned(to_integer(joypadN.Analog1X + 128), 8)` (gun X and Y) | the 8 bits | bit 7 lost: 0..127 | `unsigned(joypadN.Analog1X + 128)` |
| `joypad.vhd`, `to_unsigned((to_integer(unsigned(JOY_BAUD)) / 2) - 1, 21)` (SNAC) | 0x1FFFFF for `JOY_BAUD` < 2 | 0x007FFF | `resize(unsigned(JOY_BAUD(15 downto 1)), 21) - 1` |
| `cd_top.vhd`, `to_unsigned(positionInIndex, 20)` (savestate) | the 20 bits | bit 19 lost | `to_signed(positionInIndex, 20)` |
| `joypad_pad.vhd`, `to_unsigned(to_integer(joypad.AnalogNY), 8)` | the 8 bits | bit 7 lost, then shifted out | `unsigned(joypad.AnalogNY)` |
| `gpu_poly.vhd`, `dyN * yCoord` and `dxN * to_integer(xStart(43 downto 32))` | times the 12 bits | times the low 11 bits | `* unsigned(to_signed(yCoord, 12))`, `* unsigned(xStart(43 downto 32))` |

The first two were visible. Symphony of the Night's save room draws a pillar base as a quad whose
left edge is at x = -1 in one of its two frame buffers (the buffer at VRAM x = 0) and at x = 255
in the other (drawing offset 256). On the DE25 the triangle with that edge was missing in every
other frame. The last two rows change nothing visible: the lost bit is shifted out, and the
products are not used when the factor is negative.

Sites of the same shape whose result is equal in both tools (so left alone): the video timing's
`to_unsigned(vdispNew - vDisplayStart, 9)` and `to_unsigned(lineMax - 1, 9)` (the result is
narrower than the integer), the dithering and blending clamps in `gpu_pixelpipeline.vhd` (the
conversion is only selected after a range check), and the SPU's envelope shift counts (assigned
under a guard).

No site of the ranged-integer class: a script listed the core's 96 ranged integers whose storage
can hold a value outside the declared range and every comparison of one with a literal or
constant. None is decided by the range.

`sys/`: `ascal.vhd`'s integers are all `natural` by type. The Verilog has no x-assignment and no
`full_case`, `parallel_case` or `casez`; `hps_io.sv`'s `casex` has constant patterns.

## Power-up values and RAM contents

- The DE10 project sets power-up-don't-care on, which lets Quartus 17 choose a register's power-up
  level. The post-synthesis netlist of the DE10 build (Quartus 17.0.2, from the core's own project)
  has 42,664 registers and every one powers up low.
- The DE25 project sets `ALLOW_POWER_UP_DONT_CARE OFF`, so a register without an initial value is 0.
- RAM contents are zero at configuration on both.

## RAM read-during-write the tools cannot make equal

The core's `dpram` and `dpram_dif` are `altsyncram` with mixed-port read-during-write left at
`DONT_CARE`: when one port reads the word the other port writes in the same clock, the DE10's
result is whatever the M10K block returns. The DE25 replacements (inferred RAM with
`no_rw_check`) leave it open as well. No setting makes the two equal, because the DE10's value is
not defined by a tool.

What can be checked is whether the core uses such a value. In a simulation of the GPU drawing the
save room, a RAM model that returns garbage for every such read (11,809 of them, in the texture
cache and the line buffers) gives the same VRAM and the same video output as the plain model. So
the GPU does not use those values. The CPU, SPU, CD-ROM and MDEC RAMs are not covered by that
simulation.

## Unequal widths: measure, do not guess

Quartus Prime Pro refuses a VHDL `and`, `or` or `xor` of two unequal widths (Error 13825). Quartus 17 accepts it, and what
it builds is not written down anywhere: it extended the literal for one `or`, and tied a result bit to 0 for one `and`
([`de25-porting-lessons.md`](de25-porting-lessons.md#24-unequal-widths-in-vhdl-and-and-or-13825)). A rewrite that compiles
can therefore change the core. New ports found the same class in two families of the T80 CPU and in several sound chips. Put
the one line in a test entity, synthesise it with Quartus 17, and read its truth table. **Open:** that is still owed for
those lines, so their rewrites are assumptions.

The same holds for a net with two drivers, where Quartus 17 picks one.

## Checking another core

1. Run the GHDL pass over the core's VHDL and read every site: can the integer be negative?
2. For each one that can, find the row in the table above, write the line in vector arithmetic so
   that it is the Quartus 17 result, and check the rewrite with `fixchk.py` (or by the same comparison: that
   script is not published).
3. List the ranged integers whose range is not a power of two and look for comparisons with
   literals outside the range.
4. Keep the rewrite in the shared file: it builds the same logic under Quartus 17, so it needs no board macro.
5. If a core fails only on the DE25 in a deterministic way (the same wrong picture every time),
   suspect this class before timing, memory or the framework.
