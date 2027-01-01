# The DE25-Nano's clock chip can be steered: a plain-words overview

> Written on 2026-12-09 on Template_MiSTer's `de25-i2c-probe` branch, where the probe RTL and tools live
> ([`probe/i2c/`](https://github.com/mcfbytes/Template_MiSTer/tree/de25-i2c-probe/probe/i2c)). This copy is the
> maintained one: it has the state after the probe work.

This page is the front door. It explains, without assuming you know the jargon, what we found on the DE25-Nano's
clock chip, why it matters for MiSTer, what is proven and what is not. Every claim here is backed by one of the
detail documents listed at [the end](#11-where-to-read-more); words in **bold** are in the
[glossary](#10-glossary).

**Status, 2026-12-28: found, built and released.** The framework uses the finding. Since 2026-12-15 the released cores
(all on the test card of 2026-12-26 but ZX-Spectrum, a third party's port) and, since 2026-12-16, the Menu give the
HDMI pixel clock an input of its own ("route A"). With `vsync_adjust=2` the FPGA trims that input until the screen
follows the game. PSX did so on the owner's board on 2026-12-15. The current design is in the framework's
[DE25-VIDEO-INTERFACE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md),
which is the authority on it. This page explains how the chip was found and why it matters.

**What it rests on.** One DE25-Nano, at room temperature: the chip is reachable from the FPGA, we
know its settings, and we moved one of the board's 50 MHz clocks up and down by up to 1000 **ppm** while the board
ran, with nothing disturbed (2026-12-09). That board's box label reads "DE25-Nano (0C)"; the owner believes it is
revision C (INFERRED; Terasic's revision document does not cover a C). Two other boards did not answer at
`0x6A` on this bus. On #318's board (box label "(0B)") the chip is fitted, its marking was read, but an address scan
on 2026-12-16 found no device at any address on `CAM_I2C`, while the bus is pulled up. The second is a tester's Rev A
board: no scan is recorded there.

**Only revision C boards seem to have this connection.** That is what testing on boards in the wild has shown so far (the owner,
2027-01-01), and the three boards above fit it. Terasic has not confirmed it. So the framework checks the chip's identity and
trims only where it answers. Elsewhere `vsync_adjust=2` behaves like `=1`.

**Neighbours:** [de25-si5332.md](de25-si5332.md) (the chip in detail),
[de25-clocks-inventory.md](de25-clocks-inventory.md) (every clock on the board),
[de25-core-clocks.md](de25-core-clocks.md) (a core's own clocks).

## 1. The short version

- Old consoles do not run at exactly 60 frames a second. To show them smoothly and with low lag, MiSTer makes the
  HDMI output run at the game's own frame rate. It does that by fine-tuning one clock, the HDMI **pixel clock**.
- On the DE10-Nano the FPGA itself can fine-tune that clock. On the DE25-Nano the FPGA cannot: its clock
  multipliers only do whole-number ratios, and they stop the clock each time they change.
- The DE25-Nano has a separate chip on the board that makes its clocks, a Skyworks **Si5332**. That chip *can* be
  fine-tuned. Until December 2026 everyone, we included, believed nothing on the board could talk to it.
- **It can be reached.** The chip sits on a pair of FPGA pins that the board manual labels for the camera connector
  (`CAM_I2C`). We read it, decoded all of its settings, and then trimmed one board clock live, in steps as small as
  0.005 ppm, with a hardware guard that makes a harmful write impossible.
- That clock can feed the HDMI pixel clock. So the DE10's method, steering the clock a hair at a time while the
  picture runs, has a counterpart on the DE25 after all. The framework now uses it.

## 2. Why MiSTer cares about one clock

**A picture is timed by a clock.** An HDMI screen receives its picture one dot at a time. The pixel clock sets how
fast the dots go out, so it sets the screen's frame rate. At 1080p, a pixel clock of 148.5 MHz gives exactly 60
frames a second.

**The game has its own frame rate.** A MiSTer **core** recreates an old machine, and the machine's frame rate comes
with it. An NTSC NES makes 60.0988 frames a second, not 60. A PlayStation makes about 59.83.

**If the two rates differ, frames slip.** Suppose the screen shows 60.000 frames a second and the NES makes 60.0988.
About every ten seconds the NES has made one frame more than the screen could show, and that frame is dropped. In a
scrolling game you see it as a small stutter. MiSTer's `vsync_adjust` setting chooses what to do about it:

| setting | what MiSTer does | what you get |
|---|---|---|
| `vsync_adjust=0` | nothing: the screen runs at its own rate | a dropped or repeated frame every few seconds; one to two frames of lag |
| `vsync_adjust=1` | sets the pixel clock once, so the screen's frame rate equals the game's | smooth scrolling; still one to two frames of lag |
| `vsync_adjust=2` | the same, and then keeps nudging the pixel clock so the screen stays a few lines behind the game | smooth scrolling and the lowest lag, well under one frame |

Settings 1 and 2 need a pixel clock that can be set very finely. Setting 2 needs more: a clock that can be
*nudged while the picture runs*, without the picture dropping out. If the screen's rate is off by even 0.6 ppm, the
few lines of safety margin that `vsync_adjust=2` works with are used up in under two minutes, so the nudging never
stops. [DE25-PIXEL-CLOCK.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-PIXEL-CLOCK.md) sections 1.3 and 1.4 explain all of this at length, with
diagrams.

## 3. Where clocks come from

A **clock** is a signal that ticks at a steady rate. Every digital chip needs one. On these boards it starts with a
quartz crystal, which ticks very steadily at one fixed frequency.

A **clock generator** is a chip that takes the crystal's one frequency and makes the several different clocks a
board needs. Inside it, and inside the FPGA too, the working part is a **PLL**: a circuit that multiplies and
divides a clock's frequency. A PLL that takes 50 MHz in, multiplies by 297 and divides by 100, gives 148.5 MHz out.

What matters here is whether the multiplier can have a fraction:

- A **fractional** PLL can multiply by 8.91, or 8.9100001. It can make almost any frequency, and it can be moved by
  a tiny amount.
- An **integer** PLL can only multiply and divide by whole numbers. It can make 148.5 MHz from 50 MHz, but not
  148.5 MHz plus 5 ppm.

## 4. The DE10-Nano and the DE25-Nano

**DE10-Nano.** Its FPGA (a Cyclone V) has a fractional PLL for the HDMI clock. MiSTer sets it to almost exactly
the frequency it wants. For `vsync_adjust=2` a small circuit, `pll_hdmi_adj`, changes the fraction a little every
fourth frame. The change is so small that the PLL follows without dropping out, and the picture never blinks.

**DE25-Nano.** Its FPGA (an Agilex 5) has PLLs called **IOPLL**s. They differ in two ways that matter:

1. They are integer-only. There is no fraction to adjust.
2. Any change to their settings needs a reset and a recalibration. The clock stops for a moment and the screen has
   to re-sync.

That is a property of the chip, not a wiring mistake on the board. An integer PLL can still get close: with small
changes to the picture's invisible margins, to within about 2 ppm of the game's rate, which is good enough for
`vsync_adjust=1`. But the DE10's way of doing `vsync_adjust=2` cannot be copied inside this FPGA.

**The way round it.** An integer PLL multiplies its input by a fixed number. So if its *input* moves by 1 ppm, its
output moves by 1 ppm, and the PLL simply follows; nothing inside the FPGA has to change. The DE25-Nano's FPGA
clocks come from the Si5332 clock generator, and the Si5332 is fractional. If we can steer the Si5332, we can steer
the pixel clock.

The catch was that the Si5332 is set up through a two-wire control bus (**I2C**), and the board manual shows that
bus going only to three bare test pads beside the chip. Another public DE25 port, MiSTer-DE25-Nano, built a small
bridge board that wires those pads to two pins of a GPIO header. Everyone else treated the chip as out of reach.

## 5. What we found, and how

Each step was done on the owner's DE25-Nano (box label "(0C)"), with a small test core (a "probe") built for the purpose. Each
step was as cautious as we could make it, and each needed a go-ahead before it ran.

**Step 1: the scan (2026-12-08).** The FPGA has two I2C buses of its own. The manual says one goes to the HDMI
chip and one to the camera connector. The probe asked every address on both buses "is anyone there?", without
writing anything. On the camera bus, with no camera attached, one device answered, at address `0x6A`. That is the
Si5332's default address. Earlier attempts had looked only on the processor's I2C bus, where the chip is not
connected.

**Step 2: who are you?** The probe read the chip's identity registers. They fit what Terasic's documents call the
part: a Si5332B (the grade that can divide by fractions), factory-programmed, running normally. The chip even has
a register that holds its own address, and it read `0x6A`.

**Step 3: the dump (2026-12-08).** A second probe let Linux read any register. We read all 194 registers in the
documented range twice, at two bus speeds, and the readings agreed byte for byte. Then we decoded them. The
arithmetic came out exactly: a 25 MHz crystal, multiplied up to 2500 MHz inside the chip, divided down to every
clock in the manual's clock diagram (50, 50, 25, 125, 12, 24 and two of 166.667 MHz). Getting all eight right also settled two
points that the chip's manual leaves unclear or gets wrong.

The decode gave the key fact. The chip has two fractional dividers, called **MultiSynth**s. One is busy making the
USB clocks. The other drives exactly one output: the 50 MHz clock on FPGA pin **V16**, the clock the whole MiSTer
framework ran on at the time. Nothing else on the board depends on that divider.

**Step 4: a harmless write.** The chip has four "scratch" registers that do nothing: they exist so software can
test that it is able to write. We wrote test patterns to them, read them back, and restored them. We also asked the
probe to write to a dangerous register, to prove that its **guard** refuses: it did, and nothing went out on the
bus.

**Step 5: the trim (2026-12-09).** A MultiSynth has two sets of settings, "bank A" and "bank B". Only one is in
use at a time. The manual says you may fill in the unused bank at leisure and then flip one bit to switch to it,
and that the output changes frequency smoothly, with no glitch. This is the **bank switch**. A third probe did it,
with the whole sequence run by guarded hardware, and measured V16 against a second 50 MHz clock from the same chip
(pin **BF23**) that the trim does not touch:

| asked for | measured | steps taken |
|---|---|---|
| +10 ppm | +9.953 ppm | 1 |
| +100 ppm | +100.016 ppm | 1 |
| +1000 ppm | +1000.046 ppm | 6 |
| back to 0 | 0.000 ppm | 7 |
| −10 ppm | −10.014 ppm | 1 |
| −100 ppm | −99.957 ppm | 1 |
| −1000 ppm | −999.988 ppm | 7 |
| back to 0 | 0.000 ppm | 7 |

Every measurement is within the counter's resolution (0.06 ppm) of the value the registers predict. Across all 31
bank switches the three PLLs the probe watches stayed locked, the bridge between Linux and the FPGA (which runs on
V16) kept working, and Linux never noticed. The detail is in
[de25-si5332.md section 9.2](de25-si5332.md#92-the-v3-run-2026-12-09).

**Step 6: two loose ends (2026-12-09).** The dump shows two chip outputs that toggle but appear nowhere in the
manual. A fourth probe listened on 96 otherwise idle FPGA pins. Neither output reaches any of them.

## 6. What it means

- **One board clock can be trimmed live.** V16 can be moved in steps of 0.005 ppm. That is over a hundred times
  finer than MiSTer can even measure a game's frame rate (its frame timer resolves 0.6 ppm).
- **Nothing else moves.** The other clocks (the processor's, the memory's, USB, Ethernet, the second and third
  50 MHz pins) come from other dividers in the chip. The trim does not touch them.
- **An FPGA PLL fed from V16 follows the trim.** That is the bridge from "a board clock moves" to "the HDMI pixel
  clock moves". We saw PLLs follow steps of up to 150 ppm at a time without losing lock.
- **So `vsync_adjust=2` has a route on the DE25.** A loop like the DE10's can write a new trim every frame instead
  of a new PLL fraction.

In that test, *everything* in the FPGA ran from V16, so the game and the picture sped up and slowed down together. The
trim became useful when the pixel clock was the one thing left on V16. That is route A.

## 7. What was built from it, and what is left

| piece | what it is | state, 2026-12-28 |
|---|---|---|
| **The pin swap** ("route A") | Only the HDMI pixel PLL uses V16. Everything else (the core, the memory port, audio, the bridge) runs on BF23, the fixed 50 MHz pin | **done**: in the framework and in the Menu, NES, PSX, SNES, N64, Minimig and MemTest releases since 2026-12-15, and in the 64 cores of [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports) |
| **The pixel clock per video mode** | The pixel PLL's whole numbers are rewritten when the mode changes, and V16 makes up the small remainder. V16 stays near 50 MHz. (The other proposals, "A1" and moving V16 by tens of percent, were not taken) | **done**: 720p60 and 1080p60 read back locked on the board, 2026-12-16 |
| **The loop** | Hardware in the FPGA that compares the game's frame timing with the screen's and trims V16 | **done**: PSX's output followed the core's frame rate, 2026-12-15 |
| **Main's part** | Main sends the mode's numbers and the `vsync_adjust` request. It never touches the clock chip | **done** in Main v0.7.5 (2026-12-15). The FPGA itself puts V16 back to nominal at every core load |
| **Trim, power-cycle, dump again** | Shows that power-off restores the factory settings, as the data sheet says | not recorded |
| **A long session, other temperatures** | Hours, not minutes | not recorded |
| **More boards** | One board, "(0C)", has shown all this. Two did not answer: #318's "(0B)", where the chip is at no address on `CAM_I2C` (scan, 2026-12-16), and one Rev A board, with no scan recorded. Testing in the wild points to revision C boards only; Terasic has not confirmed it | open; section 9 says how to check yours |

## 8. Safety

The Si5332 makes *every* clock on the board: the processor's, both memories', USB, Ethernet, the JTAG programmer's.
A careless write could stop the processor or corrupt memory in an instant. So the rules are strict, and they are
enforced by hardware in the FPGA (the guard), not by the good behaviour of software:

1. **Software never gets the raw bus.** With the probe, Linux can ask for a register read, a scratch write or a trim, and
   the guard decides what reaches the chip. In a released core Linux cannot start any transaction: only the FPGA's own
   loop trims.
2. **Check the chip first.** Before any write, the guard reads seven identity registers and 38 settings registers
   and compares them with the values we recorded. If anything differs (another chip revision, a camera module that
   happens to use the same address), all writes stay off.
3. **Only three things may be written:** the scratch registers, the *unused* bank of the one MultiSynth that
   drives V16, and the single bit that switches banks.
4. **One byte at a time, read back before the switch.** A half-written bank is never switched in.
5. **Small steps, inside a window.** At most about 156 ppm per switch, at least a millisecond apart, never
   outside ±2000 ppm of 50 MHz.
6. **Some registers are never written:** the chip's run/stop state, its master output enable, its internal PLL
   and crystal settings, any output's on/off switch, and every register the manual does not document.
7. **One refusal ends it.** If software asks for anything outside the rules, the guard refuses before a single bit
   goes out, and turns all writes off until the core is reloaded.
8. **Back to 50.000 MHz at every load.**

**Why this cannot brick a board.** Everything we write goes into the chip's working registers, which are ordinary
volatile memory. The chip's factory settings live in a separate permanent memory inside it. At every power-up the
chip loads its working registers from that permanent memory (the Si5332 data sheet, section 3.10). So switching
the board off and on undoes anything written over I2C. The manuals describe no way to change the permanent memory
over I2C; it is programmed with Skyworks' own tool. And because the guard refuses every undocumented register, we
cannot stumble on such a way by accident.

The worst a wrong write could do is stop a clock and hang the board until it is power-cycled (and, as with any
crash, cut short a file being written to the SD card). The guard exists so that even that does not happen.

One gap: "power-off restores the factory settings" is the data sheet's statement. We have not yet done the
simple check of trimming, power-cycling and dumping again. It is on the list.

## 9. Check your own board

If you have a DE25-Nano that already runs this framework's cores, you can confirm the finding without changing
anything on the chip. Use the second probe ("v2"). Its hardware can write only the four do-nothing scratch
registers, and its `dump` command does not write even those.

1. Build the probe core from branch `de25-i2c-probe` with the trim switched off: comment out the
   `MISTER_DE25_I2C_TRIM` line in `Template_DE25.qsf`, then build as for any DE25 core.

   ```sh
   de25/tools/build.sh Template_DE25
   ```

2. Copy the core and `probe/i2c/si5332.sh` to the card. Load the core as you load any DE25 core.
3. On the board, as root:

   ```sh
   sh si5332.sh status     # expect "identity latch: OK"
   sh si5332.sh dump       # reads registers 0x00-0xC1 twice; writes a text file
   ```

   The file goes to `/media/fat/i2cprobe/`. Its last line must say that 0 data bytes were written during the dump.
4. Compare your file with ours, `probe/i2c/board-v2-20261208/dump-100k.txt`, ignoring the comment lines:

   ```sh
   grep -v '^#' your-dump.txt > a; grep -v '^#' dump-100k.txt > b; diff a b && echo same
   ```

What the result means:

- **The same:** your board has the same chip with the same factory settings as ours. Please tell us; a second
  board is worth a lot.
- **"identity latch" not OK, or a different dump:** your board has a different chip revision or different factory
  settings. That is just as useful to know. Do not run the trim probe (it would refuse anyway).
- **Nothing answers:** on a revision A or B board this is what to expect (see the top of this page). Otherwise check that no
  camera module is plugged in, and send us the `status` output. Two boards
  already did this (every read NACKed, zero bytes written): a Rev A board, and #318's "(0B)" board, where the
  [address scan](https://github.com/mcfbytes/Template_MiSTer/releases/tag/de25-i2c-scan-20261215) then found nothing at any
  address on `CAM_I2C`. That scan only reads, and is the next step for such a board. Please also send the model line
  from your box label (for example "DE25-Nano (0C)" or "(EN30A)").

If your board carries MiSTer-DE25-Nano's bridge board, the chip's control bus is also wired to two GPIO header pins.
Read [de25-clocks-inventory.md](de25-clocks-inventory.md) section 3.4 first: nothing else may drive those two pins
while a probe runs.

[probe/i2c/README.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-i2c-probe/probe/i2c/README.md) has the full instructions for all three probes.

## 10. Glossary

| term | meaning |
|---|---|
| **clock** | A signal that ticks at a steady rate. Digital logic does one step per tick. Rates are in MHz: millions of ticks a second. |
| **crystal** | A piece of quartz that ticks at one fixed, very steady frequency. The DE25-Nano has one, at 25 MHz; every clock on the board is derived from it. |
| **clock generator** | A chip that makes the several clocks a board needs from one crystal. On the DE25-Nano it is the Si5332. |
| **Si5332** | The DE25-Nano's clock generator (part U24, made by Skyworks). It makes the FPGA's three 50 MHz clocks and the clocks for the processor, the memories, USB and Ethernet. |
| **PLL** | Phase-locked loop. A circuit that makes a new clock from an existing one by multiplying and dividing its frequency. "Locked" means its output has settled at the set frequency. |
| **VCO** | The fast oscillator inside a PLL. The PLL holds the VCO at a multiple of the input clock, and the output clocks are the VCO divided down. The Si5332's VCO runs at 2500 MHz. |
| **integer / fractional PLL** | An integer PLL multiplies and divides by whole numbers only. A fractional PLL can also multiply by a number with a fraction, so it can make nearly any frequency. |
| **IOPLL** | The name of the PLLs inside the DE25-Nano's FPGA (an Agilex 5). They are integer-only, and a change of settings stops their clock for a moment. |
| **HVIO** | One of the two kinds of pin bank on the Agilex 5: the "high-voltage" banks for ordinary 1.8 V to 3.3 V signals. The other kind (HSIO, built from blocks called IO96B) is for fast low-voltage signals such as memory. Each kind has its own IOPLLs, with different abilities. |
| **ppm** | Parts per million. 1 ppm is 0.0001 %. 1 ppm of 50 MHz is 50 Hz. At 60 frames a second, a 1 ppm mismatch means one dropped or repeated frame about every 4.6 hours; 1000 ppm means one every 17 seconds. |
| **pixel clock** | The clock that sends picture dots to the HDMI chip, one per tick. It sets the screen's frame rate. |
| **`vsync_adjust`** | The MiSTer setting that makes the HDMI frame rate follow the game's: 0 off, 1 match the rate, 2 match the rate and hold the lowest lag. |
| **I2C** | A simple two-wire control bus (a clock wire, SCL, and a data wire, SDA) that chips use for settings. Each chip on a bus has an address; the Si5332's is `0x6A`. It is slow and is used for control, not for data. |
| **register** | One numbered byte of settings or status inside a chip, read and written over I2C. The Si5332 has about two hundred. |
| **MultiSynth** | Skyworks' name for a fractional divider inside the Si5332. It divides the VCO by a number with a fraction, so its output can be set very finely. The Si5332 has two, called ID0 and ID1. On this board ID1 makes the V16 clock and nothing else. |
| **bank switch** | Each MultiSynth has two complete sets of divider settings, bank A and bank B, and one bit that selects which is in use. To change frequency without a glitch you write the unused bank, then flip the bit. |
| **glitch** | A malformed clock tick: too short, too long or missing. Logic that receives one can end up in a wrong state. "Glitch-free" means every tick stays well-formed while the frequency changes. |
| **trim** | A small deliberate change of a clock's frequency, here a few ppm to 1000 ppm. |
| **V16, BF23, DJ35** | The three FPGA pins that receive 50 MHz from the Si5332 (the manual's `CLOCK1_50`, `CLOCK2_50`, `CLOCK0_50`). V16 is the one that can be trimmed. BF23 and DJ35 are two pins of one fixed output. |
| **core** | A configuration loaded into the FPGA that recreates one old machine. |
| **the host Main** | The MiSTer control program that runs under Linux on the board's ARM processor. It loads cores, shows the menu and sets up video. On the DE25-Nano it also sends the pixel PLL's numbers for each video mode. |
| **HPS** | The ARM processor that shares the chip with the FPGA. It runs Linux and the host Main. |
| **LW bridge** | The "lightweight" bridge: a small memory-mapped window through which the HPS reads and writes registers inside the FPGA design. The probes use it; `si5332.sh` talks to the probe through it. |
| **the guard** | Hardware in the FPGA, between the host and the I2C bus, that lets through only the writes on its list. |
| **route A, A1, B** | Names used in the detail documents. Route A: trim V16, with only the pixel PLL on it; this is what was built. A1 (not built): route A with pixel-PLL counters that leave room to trim downwards. Route B: an alternative that trims the other 50 MHz output; it glitches a clock while it is set up and is not planned. |

## 11. Where to read more

| document | what is in it |
|---|---|
| [de25-si5332.md](de25-si5332.md) | The detail: the part, every register and its decoded value, the trim method, the guard's rules, the test plan and its results |
| [de25-clocks-inventory.md](de25-clocks-inventory.md) | Every clock on the board, every option for each of MiSTer's clock needs, recommendations and a risk register |
| [probe/i2c/README.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-i2c-probe/probe/i2c/README.md) | The three probes: what each does, how to build and run it, the raw results |
| [DE25-VIDEO-INTERFACE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md) | **The current design**: the clocks, the per-mode pixel clock, the `vsync_adjust=2` loop, the registers, the rules for core ports |
| [DE25-PIXEL-CLOCK.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-PIXEL-CLOCK.md) | History: the pixel clock, `vsync_adjust` and VRR explained from the ground up, and the plan that needs no clock chip. It was written before this finding: where it says the clock chip cannot be steered, this page and de25-si5332.md replace it |
| [DE25_PLL.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md) | The FPGA's own PLLs: what the DE25's can and cannot do, compared with the DE10's |
| branch `de25-pin-scan`, `probe/pinscan/README.md` | The search for the two undocumented chip outputs |
