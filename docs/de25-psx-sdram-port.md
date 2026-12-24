# DE25-Nano PSX core: porting its SDRAM controller, and why it is not a "memory swap"

**Status, 2026-12-23: done, and released.** This is a worked example. It covers how a controller that takes requests from a
slower clock was moved to the DE25-Nano's SDRAM, what failed, and how it was found. The released PSX core
(`de25-psx-20261215`) uses the last form below: the DE10's timing at CAS latency 2 (CL2). It has played on the board
since 2026-12-06. The sections before "Back to the DE10's timing" describe the earlier forms, as of 2026-12-05.

**Neighbours:** [`de25-porting-lessons.md`](de25-porting-lessons.md) (start there; section 3.1 has the SDRAM faults of the
other cores), [`de25-memory-interfaces.md`](de25-memory-interfaces.md) (every memory path),
[`de25-core-clocks.md`](de25-core-clocks.md) (the clocks). **For a new port, go to the
[checklist](#checklist-for-porting-a-mister-cores-sdram-controller-to-this-board).** Line numbers refer to the fork's
`rtl/sdram.sv` at commit 02be685 unless another file is named.

## Short version

- The NES core's SDRAM controller runs on one clock. Porting it was a matter of pins, I/O
  registers and the SDRAM clock phase.
- The PSX core's controller runs on the 3x clock (101.6 MHz) and takes one-cycle request pulses
  from logic on the 1x clock (33.9 MHz). It relies on the two clocks being edge-aligned, and it is
  tuned so that the CPU almost never finds the controller busy. It also runs the SDRAM at CAS
  latency 2 at a 9.85 ns cycle.
- The DE25-Nano's SDRAM (two IS42VM16320G-6, 1.8 V mobile SDRAM; grade read off the owner's
  board) is rated for a 10 ns cycle at CL2. At 9.85 ns the datasheet asks for CL3. That is one extra 3x cycle per read, and because of where it
  falls it costs a whole 1x cycle. The release runs CL2 all the same: the DE10's access cost was the requirement, and CL2
  tested clean on the board.
- On the board, requests that arrived while the controller was busy were lost. The core hung with
  a black screen. Replacing the request latch with one that does not depend on the 1x/3x phase
  marker fixed the hang.
- The core's PLL is not the cause of the lost requests. The DE25 PLL produces the same integer-related, zero-phase clocks as
  the DE10 PLL, and the timing analyzer treats the crossing as synchronous on both. Why the
  original latch missed on this board is not yet established.

- NES later turned out not to be a plain swap: its one-clock ACTIVE-to-READ gap corrupts data on these chips
  (2026-12-07, next section).

## Why NES was a memory swap

The NES controller has one clock input and is driven at 85.9 MHz. Requests from the core are
levels. The controller finds their edges itself, in its own clock domain:

```verilog
// NES rtl/sdram.sv
if((~old_rd[0] & rd[0]) | (~old_wr[0] & wr[0])) begin
	old_rd[0] <= rd[0];
	old_wr[0] <= wr[0];
	...
	state <= STATE_START;
```

The core's slower clock enables are derived from the same 85.9 MHz clock, so nothing crosses a
clock boundary. A request cannot be missed, because a level stays up until it is served.

The cycle is 11.64 ns, which is inside the IS42VM16320G-6's CL2 limit (10 ns minimum). The
controller stays at CL2. What had to change was the board side: 1.8 V pins, registers in the I/O
cells, a tristate built from separate out/enable registers, and the phase of the SDRAM clock,
which was found by measurement.

**Corrected 2026-12-07.** That build played, but it was not clean. The controller issues READ one clock after ACTIVE
(11.6 ns). The DE10's modules take it; these chips want about 18 ns, and data was corrupt at every phase, the +90
degrees first chosen included. The release waits two clocks, at 208 degrees
([`de25-memory-interfaces.md`](de25-memory-interfaces.md) section 1).

## What the PSX controller assumes

### Three related clocks

`sdram.sv` is clocked by `clk_3x`. The CPU, the memory mux and the DMA engine are clocked by
`clk_1x`. A request (`ch1_req` for reads, `ch2_req` for writes) is a pulse one `clk_1x` cycle
long, so the controller sees it on three consecutive `clk_3x` edges.

To act on it once, the controller builds a marker that is high on one 3x edge in three:

```verilog
// clk_1x domain (line 179)
clk1xToggle <= !clk1xToggle;

// clk_3x domain (lines 263-265)
clk1xToggle3X   <= clk1xToggle;
clk1xToggle3X_1 <= clk1xToggle3X;
clk3xIndex      <= clk1xToggle3X_1 == clk1xToggle;
```

With aligned clocks, `clk3xIndex` is 1 on the first 3x edge after each 1x edge. `psx_top.vhd` has
its own copy of the same generator, and `dma.vhd` uses it to write a 1x pulse into a 3x FIFO
exactly once (`fifoOut_Wr_3x <= clk3xIndex and fifoOut_Wr`).

There is no synchronizer anywhere in this. The design depends on `clk_1x`, `clk_2x` and `clk_3x`
coming from one PLL with zero phase offset, and on the timing analyzer treating paths between
them as ordinary synchronous paths. Rising edges of `clk_1x` coincide with rising edges of
`clk_3x`, and signals are passed across at those coincident edges.

### Two ways to take a request

In the idle state the controller takes a request directly, without the marker:

```verilog
end else if(ch1_req | ch1_rq) begin      // upstream, STATE_IDLE
	...
	ch1_rq <= 0;
```

If the controller is busy, the request is kept in a latch, and this is where the marker is used:

```verilog
ch1_rq <= ch1_rq | (ch1_req & clk3xIndex);
```

The latch is the uncommon path. Counting states in the source, a read or a write at CL2 returns
the controller to idle just in time to meet the CPU's earliest possible next request. In normal
running the CPU meets a busy controller only when a refresh, a DMA FIFO write or a download
(channel 3) is in the way. One place makes that collision likely: `psx_top.vhd` forces a refresh
on every reset (`ram_refresh <= reset_intern`), so the controller is busy for six 3x cycles just
as the core restarts.

### No recovery if a request is lost

The memory mux raises `readram` when it issues a read and clears it when `ram_done` arrives.
Reset does not clear it. If one request is dropped, `readram` stays set, the mux never reports
idle, and the core can never enter the paused state that the reset sequence waits for. The
savestate module then re-pulses reset every 1023 `clk_2x` cycles, forever.

### Latency is part of the design's speed

The core does not need an answer within a fixed number of cycles. It waits for `ram_done`. Only
the CPU pipeline stalls during a memory access; the global clock enable `ce` keeps running, so
timers, video timing and the sound chip's sample counter are not held.

Speed is a different matter. The read data and the ready flag come back into the 1x domain at the
next 1x edge after the 3x controller has them. On the DE10 that happens two 3x cycles after a 1x
edge, with a 3x cycle to spare. Any extra 3x cycle in the path can push the result past a 1x edge
and cost a full 33.9 MHz cycle.

## What is different on the DE25-Nano

### The core's PLL: nothing that matters here

This is the PLL of the 1x, 2x and 3x clocks. The video clock's PLL did have a fault of its own, which
has nothing to do with the SDRAM ([`de25-core-clocks.md`](de25-core-clocks.md)).

| | DE10-Nano (Cyclone V) | DE25-Nano (Agilex 5) |
|---|---|---|
| PLL | fractional PLL, direct mode | IOPLL, integer-N, direct mode |
| 1x / 2x / 3x | 33.8688 / 67.7376 / 101.6064 MHz | 33.8688 / 67.7376 / 101.6064 MHz (+0.05 ppm) in the release, from two PLLs in cascade; 33.8542 / 67.7083 / 101.5625 MHz in the builds described here |
| Output dividers from one VCO | 1x : 2x : 3x | 66 : 33 : 22 in the release; 72 : 36 : 24 from 2437.5 MHz in these builds |
| Phase of 1x, 2x, 3x | 0 ps each | 0 ps each |
| SDRAM clock | separate output | fourth output, 3x shifted |

The timing report for the DE25 build lists the 1x-to-3x and 3x-to-1x transfers as timed
inter-clock paths, with positive setup and hold slack. There is no PLL setting to correct. A
port that sees trouble at this crossing should not expect a phase parameter to cure it.

One detail worth knowing: the same-edge paths have almost no hold margin by construction. The
fitter fixes hold to zero slack, and the report shows about 0.005 ns on the toggle's own path.
That is legal, and it is equally true on the DE10.

### The SDRAM: CL2 is out of specification at this clock

From the IS42VM16320G datasheet, -6 grade:

| | CL2 | CL3 |
|---|---|---|
| Minimum clock cycle | 10 ns | 6 ns |
| Access time from clock | 8 ns | 5.5 ns |

`clk_3x` is 9.846 ns. The upstream controller is fixed at CL2 (its comment says "2 for < 100MHz,
3 for >100MHz", and it uses 2). The fork's first working builds selected CL3 on the DE25. The release is back at 2, and
the macro `MISTER_DE25_SDRAM_CL3` selects 3 for a bench build.

**Measured margin.** A MemTest port to this board (fixed clock, build-time CAS latency) ran 131 full
passes over all 128 MB at 101.5625 MHz, CL2, SDRAM clock at 180 degrees, with no error, on one
board at room temperature. A PSX build at CL2 boots and renders the BIOS menu without corruption.
So CL2 at this clock works on that board, 1.5% outside the rating; it rests on the bench, not on the
datasheet. The current MemTest release ran 263 passes in 28 minutes at 101.606 MHz without an error (2026-12-15).

### Checking a board: MemTest

The card carries a MemTest core (`_Utility/MemTest`) so that a user can check this on their own
board. It tests the board's SDRAM at exactly the PSX core's setting: 101.606 MHz, CL2, the SDRAM
clock at 180 degrees, through the same pins and I/O registers (`de25-memtest-20261215`).

- **CL2 at this clock is just outside the chip's rating.** So a board that fails is not necessarily faulty, but the
  PSX core cannot be trusted on it.
- **What it cannot show.** MemTest has its own SDRAM controller. It proves the chips, the solder
  joints, the 1.8 V bank, the clock and its phase. It does not exercise the PSX core's controller.
- **Running it.** Open the menu, choose Utility, then MemTest. The test starts by itself. The
  clock is fixed, so Up, Down and auto mode do nothing; Enter, A or Start restarts the test.
- **Reading it.** The screen shows minutes run, the clock (about 101 MHz), the memory size (3),
  passes and failures. It is a pass while the passes counter climbs and failures stays at 0. One
  pass covers all 128 MB and takes about 3 s (22 passes a minute).
  Run it 10 minutes for a quick check, or 1-2 hours to be sure, with the board as warm as it
  gets in use.
- **A failure** means this board's SDRAM cannot hold that timing, so the PSX core cannot be
  trusted on it.

Source: fork `mcfbytes/MemTest_MiSTer`, branch `de25-memtest`; `MEMTEST_CL` in `memtest_DE25.qsf`
selects the CAS latency. Testers that drive another core's own controller are on the branches `de25-memtest-nesctl`,
`-snesctl` and `-n64ctl`.

The read-capture shift registers are sized from `CAS_LATENCY`, so the capture point moves by one
cycle without further edits. The SDRAM clock is the 3x clock shifted by 4923 ps (180 degrees).
(4921 ps in the release.) That value is a board measurement for this core, as the NES value was for that one. The two are
not the same, and neither is derived from constraints: the SDRAM pins are registered in the I/O
cells and are not constrained in the SDC.

The 1.8 V parts also need the board-side changes already made for NES: no `inout` assigned from
fabric registers, separate output and output-enable registers, and a clock-forwarding cell.

### DDR3 behind a bridge

Video RAM and sound RAM live in DDR3 on the DE10. In the builds described here they went through the shared port to
the HPS's memory, behind the scaler. The release keeps them in the fabric's own memory, `DDRAM2`. Single reads take more
than twice as long as on the DE10 on either path ([`de25-ddr-latency.md`](de25-ddr-latency.md)). This does not affect the
hang described below.

## How the failure presented

- Black screen. The core produced no vertical sync.
- The HPS side saw the core alternate between paused and running at a steady, fast rate.
- A file download through channel 3 worked, so the SDRAM itself and its pins were functional.

## How it was diagnosed: sticky bits in a debug word

No logic analyzer was used. The method is cheap and works on any core:

1. Pick a few internal conditions. Make each one a sticky bit: a register that is set when the
   condition is true and never cleared.
2. Route the bits to a word the HPS can already read, or to spare status outputs. Add a few
   constant bits so a stale or wrong bitstream is obvious when the word is read.
3. Load the core, wait, and read the word. Change the conditions and rebuild.

Each build answers a few yes/no questions. The useful sequence here was:

- Is the pause loop the savestate module's reset retry? Yes: the period matched its 1023-cycle
  counter.
- Why can the core not pause? The memory mux was idle with `readram` set and a further request
  parked behind it. A read had been issued and never answered.
- Did the request reach the controller? `ch1_req` was seen in the 3x domain, including while the
  controller was not idle. `clk3xIndex` was seen at both values. `ch1_rq` was never set.

Two cautions about reading sticky bits, both learned here:

- "Request seen while not idle" is true for every normally served request, because the pulse
  outlasts the idle state by two 3x cycles. It does not show a collision.
- "`ch1_rq` was never set" is also what a healthy run shows as long as every request is taken
  directly. It shows that the one request that was lost was not latched. It does not show that
  the marker and the pulse never line up.

A better probe for this kind of marker is to test the property itself: keep the last three
values of `clk3xIndex` and set a sticky bit if they are ever not one-hot, and set another on
`ch1_req & clk3xIndex`.

## The fix

The request no longer depends on the marker. On the 1x side each request flips a toggle. On the
3x side the toggle goes through flops, and a change sets the latch:

```verilog
`ifdef MISTER_DE25
reg       ch1_tg = 0, ch2_tg = 0;
reg [2:0] ch1_tg_s = 0, ch2_tg_s = 0;
always @(posedge clk_base) begin
	if (ch1_req) ch1_tg <= ~ch1_tg;
	if (ch2_req) ch2_tg <= ~ch2_tg;
end
`endif
...
	ch1_tg_s <= {ch1_tg_s[1:0], ch1_tg};
	ch1_rq   <= ch1_rq | (ch1_tg_s[2] ^ ch1_tg_s[1]);
```

The idle state serves only the latch (`else if(ch1_rq)`), not the raw pulse, so a request cannot
be taken twice. The DE10 build is unchanged.

Conditions this relies on, all true in the core today:

- A request is exactly one `clk_1x` cycle long. A request held for N cycles would flip the toggle
  N times and could be served more than once.
- A requester waits for `ram_done` (CPU) or `dma_reqprocessed` (DMA) before the next request.
- Address, data and flags stay valid until the access is done. The controller now samples them
  several 3x cycles after the request. Upstream already depends on this for latched requests.

Channel 3 still uses the marker. It is a level held until served, so it only needs the marker to
be high at some point.

### What the fix costs

Counted from the source, in `clk_1x` cycles from the request to the cycle in which the CPU side
sees `ram_done`. These are not simulated or measured.

| Request path | 32-bit read | Cache line read | Write |
|---|---|---|---|
| DE10, CL2, direct accept | 4 | 5 | 2 |
| CL3, direct accept | 5 | 5 | 2 |
| CL3, toggle and three flops (the fix as committed) | 7 | 7 | 4 |
| CL3, one sampling flop and an edge detect | 5 | 6 | 3 |

Two things add up in the committed fix. The toggle is registered on `clk_1x`, which delays the
request by a whole 1x cycle before the 3x side can see it. The flops add three more 3x cycles.
With CL3 the ready flag is then raised exactly on a 1x edge, so it is seen a full cycle later.

The last row was built and run on the board next: it boots to the BIOS menu.
It drops the 1x toggle and samples the pulse itself with a single flop:

```verilog
reg [1:0] ch1_req_s = 0;
always @(posedge clk) begin
	ch1_req_s <= {ch1_req_s[0], ch1_req};
	ch1_rq    <= ch1_rq | (ch1_req_s[0] & ~ch1_req_s[1]);
```

Only one flop samples the 1x signal, so the logic does not depend on two flops agreeing about a
signal that changes at a coincident edge. It needs consecutive requests to be at least one 1x
cycle apart, which the wait for `ram_done` guarantees. It also moves the ready flag off the 1x
edge, back to where the DE10 design has it.

### Back to the DE10's timing: take the edge in the idle state, at CL2

The one-flop path is still one 3x cycle later than the DE10, and CL3 is one more. A third form
removes both, and is the one that was released (PSX 1abe287). It keeps the DE10's idle-state test (serve a request in the very cycle the 3x clock
sees it) but tests the pulse's rising edge instead of the pulse and the marker:

```verilog
reg  ch1_req_d = 0;
wire ch1_rise = ch1_req & ~ch1_req_d;
always @(posedge clk) begin
	ch1_req_d <= ch1_req;
	ch1_rq    <= ch1_rq | ch1_rise;
	...
	end else if(ch1_rise | ch1_rq) begin   // in the idle state
```

The latch still keeps a request that finds the controller busy. The CAS latency is the DE10's 2
again, and `MISTER_DE25_SDRAM_CL3` selects 3 for a bench build.

This was simulated against the DE10 controller text, both driven by the same 300,000 random
requests over 10 million 3x cycles: every SDRAM pin and every output is the same in every cycle.
The counts are the DE10's (4, 5 and 2). The board run followed on 2026-12-06: a game plays with picture and sound,
savestates work, and the save-room freeze that remained turned out to be a synthesis difference, not the SDRAM
([`de25-synthesis-differences.md`](de25-synthesis-differences.md)).

## What is still open

**Why the original latch missed.** By arithmetic, a pulse three 3x cycles long and a marker that
is high every third 3x cycle must meet exactly once, whatever the phase between the clocks. A
phase offset in the PLL cannot make them miss. The PLL is in any case configured like the DE10's.
The DMA FIFO uses the same marker scheme and games load, which suggests that copy of the marker
is regular on this board.

What remains is a marker that was not regular in the SDRAM controller in that build (for example
a same-edge 1x-to-3x path with no real hold margin, where two flops sample the same toggle), or a
cause not yet identified. The fix works for either. The probe described above would settle it in
one build.

**Speed: not the SDRAM, and now explained.** With any of the request paths the whole core ran in
slow motion, sound included. Two measurements on the board, both read from the scaler's frame
buffers over the HPS (no rebuild):

- Time from loading the core to the BIOS main menu appearing: 25.7 s (toggle, three flops),
  25.3 s (toggle, one flop), 24.9 s (edge detect, CL3), 25.2 s (one flop, CL2). The request path
  and the CAS latency change it by about 3%.
- The scaler's frame header carries a frame counter. It advanced once per 45.3 ms: 22.07 fields
  per second, against NTSC's 59.94. The core ran at about 37% of its intended rate, steadily.

A probe build then showed the core's clock enable never withheld and `clk_1x` at 33.856 MHz: the
CPU was at full speed. The slow clock was `clk_vid`, the GPU's video-out clock, whose PLL had not
locked and ran free near 20 MHz. The core takes its vblank and hblank timing from that clock, and
the BIOS and games pace themselves by vblank. The whole account, the fix and the measurement
trap on the way are in [`de25-core-clocks.md`](de25-core-clocks.md).

## Checklist for porting a MiSTer core's SDRAM controller to this board

1. Count the clocks in the controller. One clock with level requests is a memory swap. A
   controller on a multiple of the core clock that takes pulses is not.
2. **Check the command timing against the datasheet, before any phase sweep.** ACTIVE to READ or WRITE (tRCD) needs
   about 18 ns: two clocks at 85.9 MHz. No READ or WRITE may go to a bank with an auto precharge pending. The DE10's
   modules forgive both, these chips do not, and no clock phase fixes either: NES failed on the first, N64 on the
   second ([`de25-porting-lessons.md`](de25-porting-lessons.md) section 3.1, which has the full table of limits). Refresh
   needs 80 ns before the next command.
3. Look for a phase marker (`clk1xToggle`, `clkNxIndex`, a divider that is compared across
   domains). Each use is a place where a pulse must be seen exactly once.
4. Check the CAS latency against the datasheet at the controller's clock. For the IS42VM16320G-6:
   CL2 down to 10 ns, CL3 down to 6 ns (a -5 part: CL2 down to 8 ns). Then check where the extra cycle lands relative to the
   slower clock.
5. Check whether the read-capture delay follows the CAS latency parameter or is written as
   constants.
6. Find the SDRAM clock phase by measurement, per core, with a tester that wraps the core's own controller. Do not carry it over from another core or
   from the DE10's value.
7. Check what happens if one request is lost. If nothing times out, a single miss looks like a
   dead core.
8. Check which RAMs are in DDR3 and how much the core depends on DDR3 latency
   ([`de25-ddr-latency.md`](de25-ddr-latency.md)).
9. Keep generated-clock relationships in the SDC. Do not cut the paths between the related core
   clocks; the design needs them timed.
10. Measure the core's real speed early, not by feel: time a fixed event (the BIOS menu) and count
   frames from the scaler's frame header. Memory latency changes are easy to over-credit.
11. **Recalculate the refresh interval** for the clock the port has: 8192 in 64 ms. Count refreshes during a download and a
   pause too.
12. Compare the start-up sequence with the data sheet: 200 µs, PRECHARGE ALL, 8 refreshes, LOAD MODE with the bank address
   at 0.
13. After the fit, check that all 16 `SDRAM_DQ` pins have their input, output and output-enable registers in the I/O cell.
