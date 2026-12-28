# DE25-Nano: the fabric-side LPDDR4 as the cores' RAM

The DE25-Nano has two LPDDR4 devices of 1 GiB each. One belongs to the HPS: Linux runs in it, and
the fabric reaches it through the one FPGA-to-SDRAM port. The other is wired to the FPGA only
(the board manual's "LPDDR4B"). This page is about using the second one as a memory a core has
to itself, behind a second port `DDRAM2`, so that its gameplay traffic does not share a port with
the scaler and Linux.

**Status, 2026-12-28: in use.** Six released cores keep working memory there: PSX (since 2026-12-07), N64
(2026-12-19), Minimig (2026-12-21), and 3DO, CDi and X68000 (2026-12-25). The framework builds it with
`MISTER_DE25_DDRAM2`. The sections say which facts are measured on a board and which come from a build only. The bench figures are from one board, 2026-12-06.

**Neighbours:** [`de25-memory-interfaces.md`](de25-memory-interfaces.md) (which data goes on which port),
[`de25-ddr-latency.md`](de25-ddr-latency.md) (what one read costs a core, and the faster port),
[`de25-porting-lessons.md`](de25-porting-lessons.md) (porting a core), and the framework's
[DE25.md, "A second DDR port"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#a-second-ddr-port-ddram2-the-fabric-side-lpddr4).

## Short version

- The device is a 32-bit, 1 GiB LPDDR4 in I/O bank 2A. Altera's LPDDR4 EMIF IP for Agilex 5 drives
  it and offers a 256-bit AXI4 port on a clock the design chooses. No licence beyond Quartus Pro's.
- It does not touch the HPS: no HPS I/O pin, no change to the HPS IO hash that ties a core image to
  the boot flash. [build: see "What the build shows"]
- Its controller needs one particular PLL site in bank 2A, so a core with the memory places its other PLLs
  differently ("PLL sites" below).
- It has bandwidth to spare, but one short read is slow: 409 ns at the core's port for 32 bytes, against 172 ns for the
  DE10's DDR3 ([`de25-ddr-latency.md`](de25-ddr-latency.md)).
- The memory starts over at every core load: the bank calibrates each time the FPGA is
  configured, and its contents do not survive. That takes 1.2 s with our IP settings (5.8 s with
  Terasic's).
- Neither Linux nor the scaler uses it, with one option as the exception: `MISTER_DE25_DDRAM2_FB` lets the scaler read a
  framebuffer that the core draws there.
- About 2 in 100 loads on one board did not get it started, before the framework got a guard against it ("A start that
  never ends", below).
- The CPU reaches it only through the fabric: the HPS-to-FPGA bridge window at `0x4000_0000`.

## The hardware

| Item | Value | Source |
|---|---|---|
| Device | ISSI 43/46LQ32256B, 32 data lines, one rank, 1 GiB | Terasic's demonstration project `RTL_LPDDR4_AXI4_Test` |
| Bank | 2A, both halves; address/command in the bottom lanes | the fit's pin report |
| Speed | 1066.667 MHz memory clock (2133 Mbit/s per line) | Terasic's IP variant |
| Reference clock | 166.667 MHz differential on pin DK39 | Terasic's project |
| Calibration resistor | pin DP58 | Terasic's project |
| Other signals in bank 2A | `HDMI_TX_CLK`, the switches, the LEDs, `CLOCK0_50` | the framework's pin table |

The SDR SDRAM (bank 6), the HDMI data pins (bank 6) and the HPS memory (bank 3A) are elsewhere.

## The IP

`de25/ip/make-ip.sh` writes the variant `de25_emif_b` with `ip-deploy`, component
`emif_io96b_lpddr4`, when the project lists it. The parameters are those of Terasic's bank-B
variant (in their project the file is named `EMIF_Qsys_emif_ddr4a_0`, instantiated as
`emif_lpddr4b`). The ones that matter:

- the pin swizzle map (which data line of the device is on which pin of each byte lane). It is
  different for the board's two devices. **Using bank A's map on bank B fails in the fitter** with
  byte-lane placement errors, which a third-party port of this board first read as "the HPS
  reserves the bank";
- `INSTANCE_ID = 1`, reference clock 166.6667 MHz, address/command placement "bottom";
- Terasic's timing overrides (tCCD 16 ns, tRFCab 180 ns, tRFCpb 90 ns and five more);
- mainband access "asynchronous": the AXI4 port runs on a clock we supply;
- **one deliberate difference from Terasic's**: the read and write equalisation stages of
  calibration are off ("Calibration variants" below).

Ports: `s0_axi4` (AXI4, 30-bit byte address, 256-bit data, 7-bit ID), `s0_axi4_clock_in`,
`s0_axi4_reset_n` (an output: high once the port may be used), `core_init_n` (in: the fabric is in
user mode), and `s0_axi4lite` (the controller's status and command registers; word `0x0500_0400`
bit 0 = calibration succeeded, bit 1 = failed).

The pins are assigned by location only (`de25/de25_lp4b_pins.tcl`); the IP sets the I/O standards
itself, as the HPS memory's IP does.

## PLL sites

The device has eleven I/O PLL sites. With the memory built, a core on **route A** (every PSX, N64 and Minimig release since
2026-12-15) uses them so, with PSX as the example. The rules for choosing are in the framework's
[DE25_PLL.md, "The sites"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md#11-the-sites).

| Site | Where | Use |
|---|---|---|
| `IOPLL_X63_Y53_N84` | bank 3A | the HPS memory's controller |
| the other two of bank 3A | bank 3A | **never ours**: a fabric PLL in the HPS bank changes the HPS IO hash |
| `IOPLL_X63_Y0_N84` | bank 2A | **the bank-2A memory controller's.** The fitter accepts no other site for it |
| `IOPLL_X63_Y0_N0` | bank 2A | `pll_up`, the upstream half of a cascaded core clock (N64: its video clock) |
| `IOPLL_X63_Y0_N91` | bank 2A | the core's PLL |
| `IOPLL_X106_Y53_N346` | bank 6, V16's own | `pll_pix`, the HDMI pixel clock |
| `IOPLL_X106_Y2_N346` | bank 6 | a core's second PLL (PSX's video clock) |
| `IOPLL_X121_Y6_N846` | bank 6 | audio PLL, on a reference that runs from user mode; see below |
| `IOPLL_X121_Y31_N846` | bank 6 | a core's third PLL (PSX's PAL video clock) |
| `IOPLL_X1_Y3_N346` | bank 6 | the 100 MHz DDR-clock PLL |

The bank-6 site names come from a small fit that asked for more PLLs than could be routed from
V16 directly; its error message lists the sites it considered.

A project without the memory keeps the audio PLL at `IOPLL_X63_Y0_N0` and has `IOPLL_X63_Y0_N84` free for a
cascade.

Before route A (the builds of 2026-12-06 to 2026-12-14, and the probe below) the video PLL was in bank 2A: at
`IOPLL_X63_Y0_N84` without the memory, at `IOPLL_X63_Y0_N0` with it. The DDR-clock PLL had V16's own site.

**The audio PLL needs a different reference at its new site.** A bank-6 PLL locks only on a
reference that already runs when the fabric enters user mode
([`de25-core-clocks.md`](de25-core-clocks.md)). `CLK_50M` starts later, at the release. Every
build up to 2026-12-06 left the audio PLL on `CLK_50M` there, and its clock domain never left
reset:

| Reading | Builds at the old sites | Builds with the memory |
|---|---|---|
| scan-out `STATUS` bit 7 (HDMI transmitter set-up done) | 1 | 0, in every sample |
| `DDR_STAT` ports open | both | the core's only |
| frames per second | 60.0 | 60.0 |

So there was no HDMI audio, the transmitter's set-up never ran, and the palette port never
opened. The picture hid it: the transmitter keeps the set-up of the core loaded before, and the
Menu has no sound. The memory results in this document stand, because none of those tests uses
the audio clock.

The fix: with the memory built, the audio PLL takes the reference of the 100 MHz DDR-clock PLL,
which runs from user mode, and a reset of its own holds it until the release. The framework's
lint checks every PLL's site and reference after a fit.
It passed on the board on 2026-12-06, in two PSX builds: `STATUS` bit 7 is set, both ports are
open, and the probe build reads the audio PLL locked at 24.576 MHz. PSX was played with sound on `DDRAM2` the same
day.

A clock gate after the audio PLL, which is what a core's PLL at such a site uses, does not fit
beside the PSX core's own: the fitter found no site for the PSX video clock's gate (error
175001). The PLLs at `IOPLL_X121_Y6_N846` and `IOPLL_X106_Y2_N346` reach the same clock-gate
input, at `CLKGATE_X121_Y51`. So only one gated PLL output fits in that corner of bank 6.

## The probe

This section and the next two are the record of the bench work of 2026-12-06. A Menu core built with
`MISTER_DE25_LP4B_PROBE` (bench branch, not released) answered the feasibility questions on a board. `de25_lp4b_probe` holds:

- the EMIF, its AXI4 port on the framework's 100 MHz DDR clock;
- a timer in cycles of V16 from user mode to "port ready" and to "calibration succeeded";
- a memory test that repeats: write the whole 1 GiB in 4 KiB bursts, read it back and compare,
  65,536 single-beat reads at random addresses, 65,536 single-beat writes. It records pass count,
  differing beats, the first difference, the cycles of each sequential pass, and the latency of the
  random operations (minimum, maximum, sum);
- the CPU's path: `de25_h2f_ram` turns each 16-byte beat of the HPS-to-FPGA bridge into one
  two-word command on a memory port of a second `ddr_axi4`. A control bit hands the EMIF's port
  from the test to that `ddr_axi4`. Until then the bridge answers every access itself (zeros), as
  the framework's `axi4_answer_all` does.

The results are on lightweight-bridge page `0x1_4000` (physical `0x2001_4000`):

| Word | Content |
|---|---|
| 0, 1 | magic `LP4B`, version |
| 2 | bit 0 port ready, bit 1 calibrated, bit 2 a status word was read, bits 4:3 its response |
| 3, 4 | cycles of V16 from user mode to ready, to calibrated |
| 5 | the controller's status word as last read |
| 6 | bit 0 test running, 1 failed, 2 bus error, 3 CPU path owns the port, 6:4 phase, 8 CPU path idle, 9 its AXI error, 10 its memory port open, 31:16 first-data latency of the sequential read |
| 7, 8 | passes, differing beats |
| 9, 10 | first difference (phase, beat), differing bits of all (folded to 32) |
| 11, 12 | cycles of the sequential write, of the sequential read (100 MHz) |
| 13, 14 | random read latency: maximum and minimum, sum of 65,536 |
| 15, 16 | random write latency: the same |
| 17 | control: bit 0 stop the test at the end of its pass, bit 1 the CPU's path |

Both parts were simulated before the build (Icarus Verilog, with a behavioural AXI4 memory in
place of the EMIF): the test finds a flipped bit in either read phase and reports its beat; the
CPU's path passes 3,000 random transactions of mixed size, length and alignment against a model,
and the port goes to the CPU's path and back without a false error.

## What the build shows

Probe build of the Menu core, Quartus Prime Pro 26.3 (2026-12-06):

| Item | Result |
|---|---|
| Fit | 13,402 of 46,800 ALMs (29%), 82 M20K, 6 of 11 PLLs |
| HPS IO hash | unchanged (`DF9589F2...4B1F`): a core with the memory loads on today's boot flash |
| Pins | all LPDDR4B pins in bank 2A, by location assignment only |
| Timing | met in all corners; worst is `HDMI_TX_CLK` setup +0.150 ns, hold +0.895 ns |
| EMIF soft logic | 261 ALMs, 7 M20K (the controller itself is hard) |
| Second `ddr_axi4` with two clients | 1,481 ALMs, 16 M20K |
| Bridge adapter `de25_h2f_ram` | 172 ALMs |

**The video PLL's site moves `HDMI_TX_CLK`** (before route A, which has another site and one constant phase). From `IOPLL_X63_Y0_N0` the forwarded clock
reaches the pin 0.16 ns earlier against the pixel bus than from N84. The first two probe builds
missed setup at the HDMI transmitter by 0.018 ns. The clock's phase is now four steps later
(`PIX_TX_PS` 5008 ps instead of 4840). Swapping the video and core PLL sites instead was worse
(-0.035 ns).

## What the board shows

One board, 2026-12-06, probe build with Terasic's IP settings.

| Question | Result |
|---|---|
| Does it calibrate on a live core load? | Yes: 21 of 21 loads, status word `0x0000_0001` each time |
| Time from user mode to ready | **5.73 to 5.77 s**, mean 5.76 s. "Port ready" and "calibrated" arrive together |
| Does it disturb the HPS memory? | No: 10 minutes of the test with Linux under memory load (47 MiB free), 886 passes over 1 GiB, 0 differing beats, nothing in the kernel log |
| Sequential write, read | 3,175 and 3,200 MB/s: the port's ceiling at 100 MHz and 256 bits |
| Random 32-byte read | 24 cycles minimum, 27.6 mean, 195 maximum (of 100 MHz) |
| Random 32-byte write | 16.0 cycles mean |
| First read data after the address | 26 cycles |
| CPU path, 8-byte accesses | write 16.6 MB/s (483 ns each), read 8.7 MB/s (924 ns each) |
| CPU path, 16-byte accesses | write 33 MB/s, read 17 MB/s |
| CPU path, correctness | 0 differing over 16 MiB and 64 MiB, and for 32-, 16- and 8-bit stores |

Notes on these figures:

- **The timer starts at user mode**, the end of the configuration. The 2.1 s a load takes comes
  before it. So a core on this memory starts about 5.8 s later than one without.
- Altera's table gives about 1.2 s for this memory type. Terasic's settings turn on the read and
  write equalisation stages of calibration, which the HPS's own controller on this board runs
  without. They are what takes the time: see the variants below.
- **The CPU path is transaction-bound, not data-bound.** A bridge transaction costs about 480 ns
  (write) or 920 ns (read) whatever its width, and about 360 ns of that is on the HPS side. The
  rates above are through `/dev/mem`, which maps the window as device memory: one transaction per
  8 or 16 bytes. A write-combining mapping should send 64 bytes per write transaction. Reads
  cannot be merged by the CPU, so about 17 MB/s is the read rate to plan with: 0.25 s for a 4 MiB
  savestate.
- These are figures at the controller's own port. A core also waits for its request path and clock crossings: a mean
  of 409 ns for a random 32-byte read, measured 2026-12-22 ([`de25-ddr-latency.md`](de25-ddr-latency.md)).

### Calibration variants

Three probe builds that differ only in the EMIF's parameters, three loads each (the first: 21):

| Variant | User mode to ready | Random 32-byte read, mean | Test |
|---|---|---|---|
| Terasic's settings: 1066.667 MHz, equalisation on | 5.73 to 5.77 s | 27.6 cycles | 886 passes, 0 errors |
| **1066.667 MHz, equalisation off (ours)** | **1.186 to 1.190 s** | 27.7 cycles | 181 passes, 0 errors |
| 800 MHz, equalisation off | 1.480 to 1.481 s | 30.9 cycles | 179 passes, 0 errors |

The sequential rates (3,175 and 3,200 MB/s) and the CPU path's rates are the same in all three.

- **We build with equalisation off**: `ADV_CAL_ENABLE_REQ` and `ADV_CAL_ENABLE_WEQ` false. It is
  4.8 times faster to calibrate, and the HPS's controller on the same board runs that way at a
  higher memory clock.
- Equalisation is there to add margin. Without it, a one-hour soak under Linux memory load gave
  5,166 passes over 1 GiB with 0 differing beats (2026-12-06). No calibration time after a cold power-on is recorded.
- 800 MHz gains nothing: slower to calibrate and three cycles slower per random read.

## The design

**`DDRAM` does not move.** It stays on the HPS's memory for every core, at the DE10's addresses,
with everything Main loads or reads: ROMs, savestate slots, shared windows. The fabric memory is
an extra port, `DDRAM2`, that a core uses for its own traffic during gameplay. (An earlier design
put `DDRAM` itself on the fabric memory; the owner's ruling of 2026-12-06 replaced it, because
Main would have reached ROMs and savestates only at the bridge's 17 to 33 MB/s.)

| Memory | Who uses it | Path |
|---|---|---|
| HPS LPDDR4, the fabric aperture | the core's `DDRAM`; the scaler's buffers; the surfaces Main draws; the audio and palette pages | FPGA-to-SDRAM port, `ddr_axi4` (as before) |
| Fabric LPDDR4 | the core's `DDRAM2`: working RAM, video RAM, a framebuffer the core draws | the EMIF, a second `ddr_axi4` (`de25_lp4b`) |

Which data belongs on which port, with PSX as the example, is in
[`de25-memory-interfaces.md`](de25-memory-interfaces.md) section 6.

### Build options

| Macro | Effect |
|---|---|
| none | No fabric memory: no EMIF, no second `ddr_axi4`, no calibration wait |
| `MISTER_DE25_DDRAM2` | The core gets the `DDRAM2_*` port (`sys/emu_ports.vh`), and is held in reset until the memory is ready |
| `MISTER_DE25_DDRAM2_CPU` | The HPS-to-FPGA bridge window is the fabric memory, for Main. Alone, it builds the memory with no core port (the Menu bench build) |
| `MISTER_DE25_DDRAM2_SELF_HOLD` | With `DDRAM2`: the core is released before the memory is ready and must hold its own memory users until then. For a core whose host upload has to land during calibration (Minimig) |
| `MISTER_DE25_DDRAM2_LL`, `_FAST`, `_AP` | With `DDRAM2`: the low-latency port `ddr_ll`, its faster port clock, and early row close. Off by default; which released cores use them is in [`de25-ddr-latency.md`](de25-ddr-latency.md) section 7. `_FAST` cannot be combined with `_CPU` or `_FB`. Read the [rules for a client](de25-memory-interfaces.md#7-rules-for-a-ddr-client) first. See [DE25-DDR-LATENCY.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-DDR-LATENCY.md) |
| the file `de25/ddr_fast_mhz` | The port clock `_FAST` uses: 200, 266.666667 or 320 MHz |
| the file `de25/emif_b_mhz` | The memory's own clock: 1066.667 MHz (default) or 1333.333, the FPGA's rated maximum |
| `MISTER_DE25_DDRAM_LL` | The low-latency port on the *other* memory, the HPS DDR. No released core uses it |
| `MISTER_DE25_DDRAM2_FB` | With `DDRAM2`: the core's `FB_BASE` is a `DDRAM2` address, so the scaler reads that framebuffer from the fabric memory |

Each option is a `generate` choice: a core carries only what it selected. A core also needs the
EMIF's IP file, its pin file and the PLL sites above in its project file.

`DDRAM2_*` has `DDRAM_*`'s signals and rules. Its address counts 8-byte words from the start of
the fabric memory, with no base. `DDRAM2_BUSY` stays high until the memory has calibrated.

### What each side sees

1. **The core** has two DDR ports. A core that kept everything in one `DDRAM` on the DE10 puts
   `de25_ddram_split` between its logic and the two ports: commands in one address range go to
   `DDRAM`, the rest to `DDRAM2`, and read data comes back in order.
2. **The scaler** keeps its buffers and Main's surfaces in HPS memory. With
   `MISTER_DE25_DDRAM2_FB`, `de25_vbuf_route` sends its reads of a core-drawn framebuffer to the
   fabric memory and keeps the answers in order.
3. **The CPU**, with `MISTER_DE25_DDRAM2_CPU`, reaches the fabric memory at
   `0x4000_0000 + DDRAM2 byte address`. `de25_h2f_ram` answers every access. While the memory is
   not ready a read returns zeros and a write is dropped, and a sticky bit records it.
4. **A warm reboot does not reset the EMIF**, so the shell stops its master, lets the open bursts
   finish, and only then resets it. Resetting at once leaves the EMIF with half a write burst;
   the simulation shows it.

### Shell page words

| Word | Bit | Meaning |
|---|---|---|
| `SHELL_CAPS` (`0x008`) | 5 | this core has the fabric memory. Main waits for ready or failed after the load |
| | 6 | the CPU window to it exists. Only then may Main map it |
| `SHELL_STAT` (`0x00C`) | 3 | memory ready |
| | 4 | memory failed. Sticky until the next configuration |
| `CRAM_STAT` (`0x020`) | 0 | an access through the window was answered without the memory. A store of 1 clears it |
| | 1 | a bus error of the memory's master |
| | 2 | the core's `DDRAM2` port is open |
| | 31:16 | time from user mode to calibrated, in units of 1.31 ms |

Neither CAPS bit changes any `DDRAM` address.

"Failed" is set by the controller's own failure bit, by no "ready" 2^29 cycles of V16 (10.7 s)
after user mode, by a port that was usable and stopped being so, and by a drain that does not
end. Main waits for bit 3 or bit 4 and treats bit 4 as a refused load. Its own backstop is 12 s.
The timeout is long on purpose: it costs time only when the memory has failed, and it also covers
Terasic's settings.

### A start that never ends

**Seen on one board, 2026-12-24.** N64 and PSX, both with this memory, failed in 2 of about 100 loads. More than 300 loads of
cores without it had no such failure.

- **How to recognise it:** 8 s after the load, `SHELL_STAT` shows neither ready (bit 3) nor failed (bit 4), and `ddr_idle`
  stays 0. The core stays in reset. Loading it again helps.
- **The likely cause, not measured:** `pll_ddr` did not lock. With this memory it sits at `IOPLL_X1_Y3_N346`, and the
  memory's port and the timeout both need its clock. So the timeout cannot report the fault either.
- **The guard** is in the published framework since 2026-12-24, and in the N64, PSX and Minimig releases of 2026-12-25: the
  shell waits about 10 ms for the lock, recalibrates the PLL up to three times, and reports a failure with a reason. On
  one board it started an N64 test build in 9 of 9 loads in which the PLL had been held back on purpose. That it cures a
  failure that comes by itself is not shown; no count of loads with it is recorded. Detail: the framework's
  [DE25_PLL.md, section 2.6](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md#26-pll_ddrs-start-de25_pll_guard).
- **For a host program:** put a time limit on "ready or failed", then offer to load again.

### What Main does

- For a core without CAPS bit 5: nothing.
- With bit 5: after the load, wait for ready or failed before the first download.
- With bit 6, and only where a core's support code wants it (a savestate or a debug dump taken
  from the workspace): map the window through its device node after ready, release it before a
  core load, and after a copy read `CRAM_STAT`. Bit 0 or 1 set, or ready gone, means the copy is
  not to be trusted.
- PSX needs none of the bit-6 work: its savestate slots stay in `DDRAM`.

### Area

PSX fits with it, and met timing in these two builds of 2026-12-06. The fits of the current releases are in [`de25-porting-lessons.md`](de25-porting-lessons.md) section 3.4.

| PSX build | ALMs of 46,800 | M20K of 358 |
|---|---|---|
| without the fabric memory | 42,076 (90%) | 292 |
| `DDRAM2` and the framebuffer route, no CPU path (the design for PSX) | 44,188 (94%) | 321 |
| everything on the fabric memory with the CPU path (the superseded first design) | 44,937 (96%) | 321 |

By block in the PSX build, in ALMs: the second `ddr_axi4` 1,627 (its core port 614, its scaler
port 392), the EMIF's soft logic 245, the scaler route 52, the address steer 45. The CPU path,
where built, adds about 690 for its arbiter port and 190 for the bridge adapter.

## Quirks worth knowing

- **The fabric memory's content after calibration is undefined, not zero.** Nothing clears it. A
  core that expects zeroed RAM must clear it itself.
- **`IOPLL_X63_Y0_N84` is the EMIF's.** A core PLL placed there by an older project file fails
  the fit once the memory is enabled.
- **A picture does not prove the HDMI set-up ran.** The transmitter keeps the previous core's
  set-up. Read scan-out `STATUS` bit 7 after the load (PLL sites, above).
- **A bench tool that maps the window with `/dev/mem` gets device memory.** Unaligned accesses
  fault there. Python's `struct` reads a 32-bit word as four byte accesses; `memoryview.cast("I")`
  makes one.
- **The IP's list of reference clocks depends on the memory clock.** At 1066.667 MHz it has
  166.6667 MHz; at 800 MHz it has 166.6666 MHz instead.

- **A core's reset does not reset this port.** Never cut a write burst, and count read words that are still owed
  ([rules](de25-memory-interfaces.md#72-a-reset-in-the-middle-of-a-transfer)).
- **A framebuffer the core draws here** must stay out of core bytes `0x1E00_0000` to `0x1F80_0000` when
  `MISTER_DE25_DDRAM2_FB` is set. The scaler's reads of that range go to its buffers in the HPS DDR.

## Open

- The start fault above: loads with the guard have to be counted, and `DDR_STAT` read if one still fails.
- A recorded calibration time after a cold power-on, with equalisation off.
- The write-combining device node (`/dev/mister/core-ram`): not in the device tree, so its real write rate is unknown.
- PSX's own framebuffer option ("DDR3 Framebuffer") shows a garbled picture on `DDRAM2`. The option is off by default;
  the analysis is in [`de25-ddram2-publication-plan.md`](de25-ddram2-publication-plan.md).
