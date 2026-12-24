# Memory paths on the DE10-Nano and the DE25-Nano, side by side

A MiSTer core has the same memory ports on both boards (`SDRAM_*`, `DDRAM_*`), and Main reaches
core memory the same way. What is behind each port is different, and so is its speed. This page
puts the two boards next to each other for every memory path a core or Main uses.

**Status, 2026-12-23.** The DE25 column describes the released framework and cores. The latency figures at a core's
port, on both boards, are of 2026-12-22 and come from [`de25-ddr-latency.md`](de25-ddr-latency.md), which is the
current word on latency. The other bench figures are of 2026-12-04 to 2026-12-07, with their dates.

**Neighbours:** [`de25-porting-lessons.md`](de25-porting-lessons.md) (start there to port a core),
[`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md) (the fabric memory in detail),
[`de25-psx-sdram-port.md`](de25-psx-sdram-port.md) (SDRAM), [`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7
(the address map).

Every figure carries one of these marks:

| Mark | Meaning |
|---|---|
| **[M]** | measured on a board on the bench, with date and method |
| **[S]** | simulated, or counted from the source |
| **[D]** | from a datasheet or the vendor's documentation |
| **[K]** | design knowledge: how the board or the framework is built, not a measurement |
| **[E]** | estimate |

Few DE10 figures here are measured: the core's `DDRAM` latency (2026-12-22) and the NES controller's tRCD. The rest of
the DE10 column is [D] and [K]. "Not measured" at the end lists what a true side-by-side still needs.

## Short version

- **SDRAM**: a module on the DE10, soldered on the DE25. Same port, about the same clock. The
  DE25's chips are a slower grade at CAS latency 2, which the PSX core's clock just exceeds.
- **DDRAM**: the HPS's memory on both. The DE10 gives a core a port of its own into the memory
  controller. The DE25 has one port for the core, the scaler and the audio service together.
- **One short read takes more than twice as long** on the DE25: 457 ns on `DDRAM` and 409 ns on `DDRAM2` for 32 bytes,
  against 172 ns on the DE10 [M: 2026-12-22]. Bandwidth is higher. That is the largest change for a core that waits
  for its reads.
- **DDRAM2**: new on the DE25. A second 1 GiB memory that belongs to the fabric alone, for a
  core's heavy traffic. Nothing like it exists on the DE10.
- **The scaler** reads frames from the HPS's memory on both boards. On the DE10 through its own
  port, on the DE25 through the shared one.
- **Main** reads and writes core memory in the HPS's RAM at RAM speed on both boards. The DE25's
  fabric memory is reachable from the CPU too, but only at 17 to 33 MB/s.

## The paths at a glance

| Path | DE10-Nano | DE25-Nano | What changes for a core |
|---|---|---|---|
| `SDRAM_*` | add-on module, 3.3 V, 32 to 128 MB [K] | two IS42VM16320G-6 on the board, 1.8 V, 128 MB [K] | I/O cells and clock phase; CL2 only up to 100 MHz by the datasheet |
| second SDRAM (`SDRAM2_*`) | optional second module [K] | none [K] | a core that used it needs another home for that data |
| `DDRAM_*` | HPS DDR3, 1 GiB, a port of the core's own [K] | HPS LPDDR4, 1 GiB, one port shared with the scaler and audio [K] | slower answers, and waits behind the scaler; addresses unchanged |
| `DDRAM2_*` | none | fabric LPDDR4, 1 GiB, the core's alone [M] | opt-in; calibrates 1.2 s at each core load; used by PSX, N64 and Minimig |
| scaler frame reads | its own 128-bit port [K] | the shared port [K] | a busy core port and the scaler now affect each other |
| Main to core memory in HPS RAM | `/dev/mem`, core address [K] | a device node, core address + `0x8000_0000` [K] | none in the core |
| Main to the fabric memory | none | the HPS-to-FPGA bridge window, slow [M] | only for cores that ask for it |

## 1. Core SDRAM (`SDRAM_*`)

| | DE10-Nano | DE25-Nano |
|---|---|---|
| Device | plug-in module, usually 32M x 16 parts, 3.3 V LVTTL [K] | two IS42VM16320G-6 mobile SDRAM, 1.8 V, on the board [K: grade read off the owner's board] |
| Size | 32, 64 or 128 MB by module [K] | 128 MB [M: MemTest covers it] |
| PSX core's SDRAM clock | 101.6064 MHz [K] | 101.6064 MHz, +0.05 ppm, since `de25-psx-20261215` [M: counted 2026-12-15]; 101.5625 MHz in the first builds |
| CAS latency 2, minimum cycle | 10 ns or better on the usual parts [D, not checked per module] | **10 ns** [D]. The PSX clock is 9.846 ns: 1.5% outside the rating |
| CAS latency 3, minimum cycle | | 6 ns [D] |
| Pins | header pins, bidirectional from fabric registers [K] | I/O-cell registers, separate output-enable registers, a clock-forwarding cell [K] |
| SDRAM clock phase | per core [K] | per core and per controller: PSX 180 degrees (4921 ps), NES and SNES 208 degrees (6747 ps), N64 11500 ps at 62.5 MHz [M: chosen on the board] |
| ACTIVE to READ/WRITE (tRCD) | NES's 1 clock works, tested at 90 MHz (11.1 ns) [M: about 8 min, no error] | NES's 1 clock corrupts data at every phase; 2 clocks are clean [M] |
| WRITE into a bank with auto precharge pending | N64's controller does it, and the modules take it [K] | the chip drops the write; N64 has a DE25 form [M: 2026-12-19] |

**PSX request latency**, in cycles of the core's 33.9 MHz clock from a request to "done":

| Controller | 32-bit read | Cache-line read | Write | Status |
|---|---|---|---|---|
| DE10, CL2 | 4 | 5 | 2 | [S: counted from the source] |
| DE25, CL3, first working port | 7 | 7 | 4 | [S]; ran on the board 2026-12-04 |
| DE25, CL3, one sampling flop | 5 | 6 | 3 | [S]; ran on the board |
| DE25, CL2, request taken in the idle state | 4 | 5 | 2 | [S: identical to the DE10 controller in every cycle over 300,000 random requests]; **released**, and played on the board since 2026-12-06 |

**MemTest on the DE25** [M: 2026-12-05, one board, room temperature]: 131 full passes over 128 MB
at 101.5625 MHz, CL2, clock at 180 degrees, no error. One pass takes about 3 s. So CL2 works on
that board at the PSX clock, outside the datasheet. The releases use CL2 for that reason, and because CL3 would cost the
PSX accuracy. The MemTest release (`de25-memtest-20261215`) runs the same setting at 101.606 MHz: 263 passes in 28 minutes
without an error [M: 2026-12-15]. Details: [`de25-psx-sdram-port.md`](de25-psx-sdram-port.md).

**NES on the DE25** [M: 2026-12-07, one board]. NES_MiSTer's controller runs at 85.909 MHz, CL2, and
issues READ one clock after ACTIVE. The early DE25 NES builds froze in Castlevania and played
wrong tones. A tester that drives NES's own controller with NES-shaped traffic (MemTest_MiSTer
branch `de25-memtest-nesctl`) found the cause:

| Board, tRCD | SDRAM clock phases tried | Result |
|---|---|---|
| DE25, 1 clock | 90, 135, 180, 208, 225 degrees | tens of thousands of bad bytes per minute at every phase |
| DE25, 2 clocks | 180, 208, 225 degrees | no error in 10 minutes |
| DE10-Nano, 1 clock (90 MHz) | 180 degrees (its usual inverted clock) | no error in about 8 minutes |

- The DE10's 3.3 V modules tolerate the 1-clock tRCD; the DE25's 1.8 V parts do not. The phase
  alone could not fix it.
- Release `de25-nes-20261207` uses 2 clocks at 208 degrees. A simulation of NES's real request
  timing showed that 2 clocks let a save access push a PPU or CPU read past its deadline, so
  saves now start only clear of those slots.
- Release `de25-nes-20261208` also holds each request one controller clock before acting on it: the
  slow timing model puts the request's address paths at up to 12.9 ns, past one 11.6 ns clock.
- Every DE25 port should check its controller's ACTIVE-to-READ gap before sweeping the phase.
  The framework's `docs/DE25.md` (Template_MiSTer `de25-framework`) has the rule.

## 2. Core DDRAM (`DDRAM_*`) on the HPS's memory

| | DE10-Nano | DE25-Nano |
|---|---|---|
| Memory | DDR3, 1 GiB, 32 data lines, 400 MHz clock: 3.2 GB/s at the pins [D] | LPDDR4, 1 GiB, 32 data lines, 1333 MHz clock: 10.7 GB/s at the pins [D: the IP's setting] |
| Fabric ports into the controller | several, one per client: core 64-bit, audio 64-bit, scaler 128-bit [K] | **one**, 256-bit AXI4 at 100 MHz [K] |
| Who shares the core's port | nobody. The hard controller arbitrates between ports [K] | the scaler and the audio service, through the framework's `ddr_axi4`; the scaler is served first [K] |
| Ceiling for all fabric clients together | set by the controller and the DDR3 [K] | 3.2 GB/s: 256 bits at 100 MHz [K]; 3,175 to 3,200 MB/s reached on the identical port of the other memory [M] |
| Clock crossing | in the hard port [K] | a FIFO pair per client in `ddr_axi4` [K] |
| Linux's share | 511 MiB; the fabric uses the rest [K] | the same split [K] |
| Core address to CPU address | equal [K] | core address + `0x8000_0000` [K] |

**What the shared port costs, measured on the scaler's side** [M: 2026-12-05, the scaler's
bench timer, PSX core running a game, a 960x540 host framebuffer shown; times in 10 ns cycles]:

| Scaler burst | Wait for the first word: average, longest | Longest burst | Longest line fetch | Lines over 12.8 µs |
|---|---|---|---|---|
| 256 B | 0.36 µs, 3.4 µs | 3.5 µs | 15.6 µs | about 30 a second |
| 2048 B | 0.29 µs, 28.5 µs (one event) | 29.9 µs | 19.2 µs | 4 in the run |

- One output line at 1080p60 is 14.8 µs. A 960x540 framebuffer has two output lines per source
  line, so these fetches are in budget; a 1920x1080 framebuffer would not be.
- With the port to itself (Menu core, 2026-12-04) the scaler's first word came after at most
  1.8 µs.
- **The core's own wait** on this port, for a random 32-byte read with the scaler showing 640x480: 457 ns, against
  172 ns on the DE10 [M: 2026-12-22]. The scaler's figures above show the contention; they are not the core's latency.

## 3. The fabric memory (`DDRAM2_*`), DE25 only

A second 1 GiB LPDDR4 that only the fabric is wired to. A core opts in with
`MISTER_DE25_DDRAM2` and gets a second port of `DDRAM`'s shape that it shares with nobody.

| Figure | Value | Mark |
|---|---|---|
| Sequential write, read | 3,175 and 3,200 MB/s | [M: 2026-12-06, the probe's test at the controller's port] |
| Random 32-byte read | 24 cycles shortest, 27.7 average, 221 longest, of 100 MHz | [M: same] |
| Random 32-byte write | 16.0 cycles average | [M: same] |
| First data of a long read | 26 cycles after the address | [M: same] |
| Calibration at every core load | **1.19 s** (3 loads, 3 ms apart) | [M: 2026-12-06, our IP settings] |
| The same with Terasic's settings | 5.73 to 5.77 s (21 loads) | [M: 2026-12-06] |
| Errors, Terasic's settings | 0 in 886 passes over 1 GiB, 10 minutes, Linux under memory load | [M] |
| Errors, our settings | 0 in 5,166 passes over 1 GiB, one hour, Linux under memory load (2026-12-06) | [M] |
| Latency at the core's port, 32-byte read | 409 ns with `ddr_axi4`, the released port; 232 ns with the optional `ddr_ll` at its fastest setting | [M: 2026-12-22, [`de25-ddr-latency.md`](de25-ddr-latency.md)] |

- The random figures are at the memory controller's own port. A core sees them plus its
  crossing FIFOs.
- The content after calibration is undefined, not zero.
- Details: [`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md).

## 4. Scaler and framebuffer reads

| | DE10-Nano | DE25-Nano |
|---|---|---|
| Scaler's memory port | its own, 128-bit [K] | the shared port, through `ddr_axi4` [K] |
| Scaler's own buffers | HPS memory [K] | HPS memory [K] |
| A framebuffer Main draws | HPS memory [K] | HPS memory [K] |
| A framebuffer the core draws | in `DDRAM`, HPS memory [K] | in `DDRAM`, or in `DDRAM2` with `MISTER_DE25_DDRAM2_FB` [M: ran under PSX's "DDR3 Framebuffer", 2026-12-06; that picture is garbled] |
| Burst length | 256 B [K] | 256 B; the Menu core is built with 2048 B [K] |

Rate of a framebuffer read on the DE25 [M: 2026-12-04, the Menu core, port otherwise idle]:

| Burst | Rate | 1920x1080 at 60 Hz needs 498 MB/s |
|---|---|---|
| 256 B | about 290 MB/s (two bursts in flight, first word after about 1.5 µs) | too slow: the right end of each line arrives late |
| 2048 B | bursts 128 clocks long, first word after at most 1.8 µs | clean |

The DE10's scaler reads 1080p framebuffers with 256 B bursts in everyday use [K]; its rate has
not been measured here.

## 5. CPU paths

| Path | DE10-Nano | DE25-Nano |
|---|---|---|
| Main to core memory in HPS RAM (ROMs, savestates, shared windows) | `/dev/mem` at the core's address; it is RAM [K] | `/dev/mister/ddr-aperture`, core address + `0x8000_0000`; it is RAM, mapped write-combining [K] |
| Its rate | RAM speed; not measured | RAM speed; not measured |
| Main to the fabric memory | none | the HPS-to-FPGA bridge window at `0x4000_0000`, in a core built with `MISTER_DE25_DDRAM2_CPU`; a node `/dev/mister/core-ram` is planned, not in the DTS |
| Its rate, 16-byte accesses | | **33 MB/s write, 17 MB/s read** [M: 2026-12-06, `/dev/mem`, 16 and 64 MiB, 0 errors] |
| Its rate, 8-byte accesses | | 16.6 MB/s write, 8.7 MB/s read: about 480 ns per write, 920 ns per read [M: same] |
| With the write-combining node | | writes 75 to 110 MB/s [E]; reads stay about 17 MB/s [E]. **Not measured**: the node does not exist yet |

- The bridge figures are the same in all three probe builds, so the bridge sets them, not the
  memory.
- `/dev/mem` maps the window as device memory: one bridge transaction per access. Those figures
  are the floor for writes.
- At 17 MB/s a 4 MiB savestate takes 0.25 s to read. That is fine outside gameplay and too slow
  for bulk loads, which is one reason ROMs and savestates stay in HPS RAM.

## 6. What goes where on the DE25

The rule, by the owner's ruling of 2026-12-06:

- **`DDRAM` stays on the HPS's memory**, for every core, at the same addresses as on the DE10.
  Everything Main loads or reads lives there: ROMs, savestate slots, shared windows.
- **`DDRAM2` is the core's workspace**: traffic during gameplay that only the core touches.
- **Main may read and write the fabric memory directly** for things outside gameplay, where
  that saves adding copy logic to a core. A core asks for that path with
  `MISTER_DE25_DDRAM2_CPU`.

| Data | Port | Why |
|---|---|---|
| ROM or disk data Main loads | `DDRAM` or `SDRAM` | Main writes it at RAM speed |
| Savestate slots Main reads | `DDRAM` | the same |
| The core's working RAM, video RAM, caches | `DDRAM2`, or `SDRAM` where a late answer breaks the machine | no waiting behind the scaler; SDRAM answers soonest |
| A framebuffer the core draws | where the core's video RAM is | the scaler follows it |
| Low-rate streams (sound buffers, palettes, small tables) | `DDRAM` | they do not need the fast port |

**Worked example: PSX.** On the DE10 the core has one DDR port for five things. On the DE25 a
small steer by address (`de25_ddram_split`) sits between the core and the two ports. The core's
own logic is unchanged.

| PSX data | DE10 | DE25 |
|---|---|---|
| Main RAM, BIOS, CD cache | SDRAM | SDRAM |
| GPU video RAM | `DDRAM` | `DDRAM2` |
| Output frames the scaler reads | `DDRAM` | `DDRAM2`, read by the scaler there |
| SPU RAM | `DDRAM` or the second SDRAM | `DDRAM2` |
| Memory-card mirrors | `DDRAM` | `DDRAM2` |
| Savestate slots (`0x3E00_0000`, 4 x 4 MiB) | `DDRAM` | `DDRAM` |

Main's PSX code is the same on both boards: it reads savestates from HPS RAM. The core's
savestate logic already copies video RAM into the slot through its one port; on the DE25 the
steer sends the read to one memory and the write to the other. It has run on the board since 2026-12-06 (a game
played, savestates written and read back) and is in every PSX release since `de25-psx-20261206`.

**N64 and Minimig** use the same steer. N64 keeps its RDRAM in `DDRAM2`, and the cartridge, boot ROMs and savestate
slots in `DDRAM`; the running cartridge is served from SDRAM. Minimig keeps chip RAM and the Kickstart in SDRAM and
its fast RAM in `DDRAM2`.

## Not measured

On the DE10:

1. The scaler's first-word wait and line fetch time, with the same timer as on the DE25.
2. The sequential rate of the core's 64-bit port and of the scaler's 128-bit port.
3. MemTest on the usual 128 MB module at 101.6 MHz, CL2, for the same pass count.
4. Main's copy rate to and from core memory through `/dev/mem`.

On the DE25:

- A recorded calibration time after a cold power-on with our IP settings.
- The host framebuffer tear over the PSX core, measured again now that the core's video RAM is on `DDRAM2`.
- The write-combining node's real rate (the node does not exist).
- `DDRAM` latency under a 1080p scaler load.
