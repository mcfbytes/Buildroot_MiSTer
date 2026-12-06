# DE25-Nano: the fabric-side LPDDR4 as the cores' RAM

The DE25-Nano has two LPDDR4 devices of 1 GiB each. One belongs to the HPS: Linux runs in it, and
the fabric reaches it through the one FPGA-to-SDRAM port. The other is wired to the FPGA only
(the board manual's "LPDDR4B"). This page is about using the second one as the memory behind a
core's `DDRAM` port, so that a core does not share a port with the scaler and Linux.

Status: **feasible; the shell is written, the bench is in progress.** The sections say which facts
are measured, which come from a build only, and which are still a plan. Nothing here is in a
released image.

## Short version

- The device is a 32-bit, 1 GiB LPDDR4 in I/O bank 2A. Altera's LPDDR4 EMIF IP for Agilex 5 drives
  it and offers a 256-bit AXI4 port on a clock the design chooses. No licence beyond Quartus Pro's.
- It does not touch the HPS: no HPS I/O pin, no change to the HPS IO hash that ties a core image to
  the boot flash. [build: see "What the build shows"]
- Its controller needs one particular PLL site in bank 2A, which the framework's video PLL was
  using. The video PLL moves to the site beside it and the audio PLL to a bank-6 site.
- The memory starts over at every core load: the bank calibrates each time the FPGA is
  configured, and its contents do not survive. With Terasic's IP settings that takes 5.8 s.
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
- mainband access "asynchronous": the AXI4 port runs on a clock we supply.

Ports: `s0_axi4` (AXI4, 30-bit byte address, 256-bit data, 7-bit ID), `s0_axi4_clock_in`,
`s0_axi4_reset_n` (an output: high once the port may be used), `core_init_n` (in: the fabric is in
user mode), and `s0_axi4lite` (the controller's status and command registers; word `0x0500_0400`
bit 0 = calibration succeeded, bit 1 = failed).

The pins are assigned by location only (`de25/de25_lp4b_pins.tcl`); the IP sets the I/O standards
itself, as the HPS memory's IP does.

## PLL sites

The device has eleven I/O PLL sites. What we know of them:

| Site | Where | Use |
|---|---|---|
| `IOPLL_X63_Y53_N84` | bank 3A | the HPS memory's controller |
| the other two of bank 3A | bank 3A | **never ours**: a fabric PLL in the HPS bank changes the HPS IO hash |
| `IOPLL_X63_Y0_N84` | bank 2A | **the bank-2A memory controller's.** The fitter accepts no other site for it |
| `IOPLL_X63_Y0_N0` | bank 2A | video PLL (moved here from N84) |
| `IOPLL_X63_Y0_N91` | bank 2A | the core's PLL |
| `IOPLL_X106_Y53_N346` | bank 6, V16's own | the 100 MHz DDR-clock PLL |
| `IOPLL_X106_Y2_N346` | bank 6 | a core's second PLL (PSX's video clock) |
| `IOPLL_X121_Y6_N846` | bank 6 | audio PLL (moved here from `IOPLL_X63_Y0_N0`) |
| `IOPLL_X121_Y31_N846`, `IOPLL_X1_Y3_N346` | bank 6 | free |

The bank-6 site names come from a small fit that asked for more PLLs than could be routed from
V16 directly; its error message lists the sites it considered.

## The probe

A Menu core built with `MISTER_DE25_LP4B_PROBE` (bench branch, not released) answers the
feasibility questions on a board. `de25_lp4b_probe` holds:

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

**The video PLL's new site moves `HDMI_TX_CLK`.** From `IOPLL_X63_Y0_N0` the forwarded clock
reaches the pin 0.16 ns earlier against the pixel bus than from N84. The first two probe builds
missed setup at the HDMI transmitter by 0.018 ns. The clock's phase is now four steps later
(`PIX_TX_PS` 5008 ps instead of 4840). Swapping the video and core PLL sites instead was worse
(-0.035 ns).

## What the board shows

One board, 2026-12-06, probe build with Terasic's IP settings. Logs: `lp4b-r1-*.txt` on the bench
host.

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
  without. [variants without them, and at 800 MHz: to measure]
- **The CPU path is transaction-bound, not data-bound.** A bridge transaction costs about 480 ns
  (write) or 920 ns (read) whatever its width, and about 360 ns of that is on the HPS side. The
  rates above are through `/dev/mem`, which maps the window as device memory: one transaction per
  8 or 16 bytes. A write-combining mapping should send 64 bytes per write transaction. Reads
  cannot be merged by the CPU, so about 17 MB/s is the read rate to plan with: 0.25 s for a 4 MiB
  savestate.
- Not yet measured: a cold power-on, and the picture judged by eye.

## The design

One rule decides where a byte lives: **who writes it.**

| Memory | Who uses it | Path |
|---|---|---|
| HPS LPDDR4, the fabric aperture | the scaler's scratch buffers; the surfaces Main draws; the audio and palette pages the CPU writes for `ddr_svc`; a core port routed here | FPGA-to-SDRAM port, `ddr_axi4` (as before) |
| Fabric LPDDR4 | what the core reads or writes through `DDRAM_*`: its RAM, a ROM the CPU loaded for it, savestates, a framebuffer the core draws | the EMIF, a second `ddr_axi4` (`de25_lp4b`) |

### Build options

| Macro | Effect |
|---|---|
| none | No fabric memory: no EMIF, no second `ddr_axi4`, no calibration wait. `DDRAM` is HPS memory |
| `MISTER_DE25_LP4B` | The fabric memory is built and `DDRAM` goes to it |
| `MISTER_DE25_LP4B` + `MISTER_DE25_DDRAM_HPS` | The fabric memory is built (CPU path only); `DDRAM` stays on HPS memory |
| `MISTER_DE25_DDRAM2` | Planned, not built: a second core port, on the HPS memory by default. For cores with a heavy and a light stream (N64, Saturn) |

Routing is decided at build time by `generate`, so a core carries only what it selected. Both
`ddr_axi4` instances have three client slots; an unused slot has its clock tied to 0 and
synthesises away.

### What each side sees

1. **The core sees no difference.** `DDRAM_*` is the same port with the same order rule. Its byte
   address is used as it is, masked to 30 bits: the device is as large as the DE10's whole DDR3.
2. **The scaler reads from two places.** Its scratch buffers and Main's surfaces stay in HPS
   memory. A framebuffer the core supplies (`FB_EN` with the core's `FB_BASE`, as PSX does) is in
   the fabric memory. `de25_vbuf_route` sends each read burst to one side or the other and keeps
   the answers in order.
3. **The CPU reaches core RAM through the bridge**, at `0x4000_0000 + (address & 0x3FFF_FFFF)`.
   `de25_h2f_ram` answers every access. While the memory is not ready a read returns zeros and a
   write is dropped, and a sticky bit records it.
4. **The core stays in reset until the memory is ready.**
5. **A warm reboot does not reset the EMIF**, so the shell stops its master, lets the open bursts
   finish, and only then resets it. Resetting at once leaves the EMIF with half a write burst;
   the simulation shows it.

### Shell page words

| Word | Bit | Meaning |
|---|---|---|
| `SHELL_CAPS` (`0x008`) | 5 | `DDRAM` is the fabric memory. Constant for the whole life of a loaded core |
| | 6 | reserved: `DDRAM2` is the fabric memory |
| `SHELL_STAT` (`0x00C`) | 3 | memory ready |
| | 4 | memory failed. Sticky until the next configuration |
| `CRAM_STAT` (`0x020`) | 0 | an access was answered without the memory. A store of 1 clears it |
| | 1 | a bus error of the memory's master |
| | 31:16 | time from user mode to calibrated, in units of 1.31 ms |

"Failed" is set by the controller's own failure bit, by no "ready" 2^29 cycles of V16 (10.7 s)
after user mode, by a port that was usable and stopped being so, and by a drain that does not
end. Main waits for bit 3 or bit 4 and treats bit 4 as a refused load.

### What changes in Main

- Without CAPS bit 5: nothing. One aperture, core address + `0x8000_0000`.
- With it: the same aperture for the scaler scratch, Main's surfaces and the `0x1FFF_F000` audio
  page. Core RAM (ROM loads into DDR, savestates, shared-memory mailboxes) is at core address
  (30 bits) + `0x4000_0000`, through a device node of its own.
- That mapping is released before a core load and made again after ready, like every fabric
  window.
- After a savestate copy Main reads `CRAM_STAT`. Bit 0 or 1 set, or ready gone, means the copy
  is not to be trusted.

## Quirks worth knowing

- **The fabric memory's content after calibration is undefined, not zero.** Nothing clears it. A
  core that expects zeroed RAM must clear it itself.
- **The Menu core cannot have `DDRAM` on the fabric memory.** Its console reads a framebuffer the
  CPU wrote into HPS memory, through `DDRAM`. It needs `MISTER_DE25_DDRAM_HPS`.
- **`IOPLL_X63_Y0_N84` is the EMIF's.** A core PLL placed there by an older project file fails
  the fit once the memory is enabled.
- **A bench tool that maps the window with `/dev/mem` gets device memory.** Unaligned accesses
  fault there. Python's `struct` reads a 32-bit word as four byte accesses; `memoryview.cast("I")`
  makes one.
- **The IP's list of reference clocks depends on the memory clock.** At 1066.667 MHz it has
  166.6667 MHz; at 800 MHz it has 166.6666 MHz instead.

## Open

- Calibration variants (no equalisation stages; 800 MHz) and the final timeout figure.
- A cold power-on calibration.
- PSX on the memory: area (PSX is at 91% of the device's logic), the core-drawn framebuffer route
  on the board, and the HD OSD tear measured again.
- The write-combining device node's real write rate.
