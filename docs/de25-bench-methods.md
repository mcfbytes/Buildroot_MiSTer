# DE25-Nano: bench methods for a core under test

How a core is loaded, measured and photographed on the bench board without a logic analyser.
Everything here runs from a shell on the board next to Main.

**Status, 2026-12-28.** The rules (§1) and the methods are in use. They were worked out on the PSX port
(2026-12-04 and 12-05), and its readings are the examples; nothing in them is specific to that core. The probe macro of
§3 is not in the framework's main branch: take it from the public Template_MiSTer branch `de25-framework-diag`.

**Neighbours:** [`de25-porting-lessons.md`](de25-porting-lessons.md) section 4 (the debugging method, step by step, on the
N64 port), [`de25-core-loading.md`](de25-core-loading.md) (what a load is),
[`de25-fabric-interface.md`](de25-fabric-interface.md) (the registers read here).

The tools named below are small C programs kept with the bench notes, not in this repository.
Each is described closely enough to rewrite, and the one that guards a fatal mistake is listed
in full (§6).

## 1. Rules first

| Rule | What happens otherwise |
|---|---|
| **Never read or write a fabric window while a core is being loaded.** | The access never completes. The kernel reports an asynchronous SError and panics; the board needs a power cycle. Seen on 2026-12-05: a second load started 1.3 s before a `devmem` read. See [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §7.5. |
| **Count the loads.** After asking for a core, check that the kernel log has exactly one new `loaded in N ms` line, and wait about 10 s before the first register read. | Main can load again on its own (it did twice on 2026-12-05, 25 ms and 36 s after the load that was asked for). A reading taken across two loads describes neither. |
| **Use `devmem` only inside the DDR aperture**, CPU `0x9E00_0000` to `0xBFFF_FFFF`, with the full 8-digit address. | That range is memory, so it is safe even during a load. A mistyped address, or a fabric window at the wrong moment, panics the kernel. |
| **A reading is not trusted until a second, independent number agrees.** | The first clock probe of the PSX port reported 96 MHz for a clock that ran at 19.85 MHz (§3.3). |
| **Say what was loaded before.** The SDRAM keeps its contents over a core load and a reboot. | A fault can come and go with the core that ran before. TI-99/4A gave a cyan screen after a Mega Drive game and its title at the next start (2026-12-25). The Menu clears the SDRAM at its start since `de25-menu-20261226`; loading core after core does not. |
| **Do not dump the whole LW window.** Leave out `0x2001_8000` to `0x2001_87FF`. | In a core with the serial port (`SHELL_CAPS` bit 10) a read there takes a byte from the port. |
| **Bench logic sits under one macro, `MISTER_DE25_PROBE`.** | The clean build is then the same source with the macro off, and nothing has to be removed by hand. |

`de25-fpga-load` refuses a load while another process has a fabric window mapped, but it can
only see a mapping that exists when the load starts. `devmem` maps for one access and unmaps, so
it is never seen. Read registers with a program that maps once and stays mapped (§6).

## 2. Loading a test core through Main

```
cp PSX_TEST.rbf PSX_TEST.json /media/fat/_Console/
echo "load_core /media/fat/_Console/PSX_TEST.rbf" > /dev/MiSTer_cmd
dmesg | grep 'de25-fpga-load' | tail -2
```

- **The manifest must be beside the bitstream, with the same base name.** Its `rbf` field names the bitstream. Without
  it Main loads the core, logs `the core stays dark: no manifest`, does not release the fabric, and loads the Menu
  again.
- **Check the pair on the build host before copying:** `package/de25-menu-core/check-core.py
  <rbf> <json> <HPS IO hash of the flash image>` must exit 0. A core built against another HPS
  IO hash is refused by the SDM, and a refusal can hang the kernel's service layer
  ([`de25-fabric-interface.md`](de25-fabric-interface.md) §3).
- **A core that does not start** says why in two shell words, in shells since 2026-12-24: `DDR_STAT` (`0x2001001C`,
  PLL locks) and `CRAM_STAT` (`0x20010020`, the fabric memory). The bits are in the framework's
  [DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#when-a-core-does-not-start).
  Read them only after the load has ended (§1).
- **A dark core is safe to read.** Its shell answers every address outside its own page with
  `0xDEADBEEF`. A core in the middle of a load is not (§1).
- **Keep Main's stderr on the card** during a bench session. A file in `/tmp` is lost with the
  panic it would have explained.

## 3. The clock probe (`MISTER_DE25_PROBE`)

### 3.1 What it is

Five frequency meters, each with the lock history of the PLL that makes its clock. They appear
as words 11 to 15 of the scan-out page, which read 0 in a build without the macro.

| Address | Word | Clock | Healthy value (PSX) |
|---|---|---|---|
| `0x2001202C` | 11 | the core's video clock | 53.70 MHz |
| `0x20012030` | 12 | `clk_ddr`, 100 MHz | `0x80000` in the low 20 bits |
| `0x20012034` | 13 | `clk_hdmi`, 148.5 MHz at 1080p60 | `0xBE148`; on route A it follows the video mode, and a trim moves it by a few ppm |
| `0x20012038` | 14 | `clk_audio`, 24.576 MHz | `0x1F752` |
| `0x2001203C` | 15 | the core's main clock | 33.8688 MHz, `0x2B5A2`, since `de25-psx-20261215`; 33.854 MHz, `0x2B555`, in the builds of §5 |

| Bits | Meaning |
|---|---|
| 31 | the PLL is locked now |
| 30 | it has been locked at some time since the release |
| 29:28 | how many times it lost lock (stops at 3) |
| 27:20 | words 12 to 15: a window count, which must keep moving. Word 11: rises of the core's vertical sync in 2^26 cycles of `CLK_50M` (1.342 s), so 80 means 59.6 Hz |
| 19:0 | rises of the measured clock divided by 16, counted over 2^22 cycles of `CLK_50M` |

Frequency in MHz = count × 16 × 50 / 2^22 = count × 0.00019073. One window is 84 ms, and the
resolution is 191 Hz.

A store to word 11 is a control byte: bit 0 holds the core's second PLL in reset, bit 1 holds
`pll_audio` in reset. Write the bit, then 0, to pulse a reset and see whether the PLL locks
again (the loss count becomes 1).

### 3.2 Reading it

`probeget [N] [interval] [ctl]` prints N samples of the five words with the decode beside them.
It takes the place of `devmem` for these words (§6).

A locked PLL reads the same count in every sample, within one. A count that moves by a tenth of
a percent between samples is a PLL that is not locked, whatever the lock bit of some other tool
says. An unlocked IOPLL on this board runs free with its VCO between 1.0 and 1.13 GHz, so the
output reads about a third of what was asked for.

### 3.3 Why the meter is built this way

The first probe measured a period: how many `CLK_50M` cycles 2^21 cycles of the video clock
took, in a 22-bit counter. The clock was slower than expected, the counter wrapped once, and the
reading decoded to 96 MHz. The truth, 19.85 MHz, came out only when the frame rate from the
scaler header (§4) was multiplied back through the core's line and field lengths.

The meter now in use cannot do that:

- it counts edges in a fixed window, so a slow clock gives a small number, not a wrapped one;
- the count saturates;
- every word carries a window counter or a second quantity, so a stuck reading is visible;
- the lock bits come from the PLL itself and are kept as history.

### 3.4 The scaler's read timing (words 16 to 19)

The same macro adds a timer on the scaler's DDR port. It answers one question: does the scaler
get each line of a host framebuffer in time? No release build reports that
([`de25-fabric-interface.md`](de25-fabric-interface.md), `STATUS` bit 0).

All times are cycles of `clk_ddr`, 10 ns each. A store to word 16 clears the four words.

| Address | Word | High half | Low half |
|---|---|---|---|
| `0x20012040` | 16 | longest burst, accept to last word | longest wait for the first word |
| `0x20012044` | 17 | shortest burst | shortest wait |
| `0x20012048` | 18 | longest gap between two bursts (gaps over 4096 are not counted) | average wait over the last 256 bursts |
| `0x2001204C` | 19 | bits 31:24 lines of 2560 or more, bits 23:16 lines of 1280 or more (both stop at 255) | the longest line fetch |

A line fetch is timed from the accept of a line's first burst to the accept of its last. The
last burst's own time comes on top: add the longest burst from word 16. A line is the number of
bursts the `WIDTH` word asks for, so word 19 is right only while a host framebuffer is shown.

How to judge word 19, for a 1080p60 output (one output line is 1481 cycles):

| Framebuffer | Budget per line | Meaning of the counts |
|---|---|---|
| 1920×1080 | one output line, 1481 | any line of 1280 or more is at the limit |
| 960×540, scaled 2× | two output lines, 2962 | lines of 1280 or more are normal under load; a line of 2560 or more is a visible fault |

The burst timer assumes one burst in flight and the scaler can have two, so words 16 to 18 are
a little low when it does. Word 19 does not have that limit.

## 4. Reading the scaler's frame buffers

A core with video writes its picture, before scaling, into three 8 MiB buffers at the start of
`/dev/mister/scaler` (32 MiB, read-only for the HPS). Each buffer starts with the scaler's
16-byte header. The bytes used here:

| Bytes | Content |
|---|---|
| 0 | 1 when the header is valid |
| 2-3 | offset of the first pixel (low 12 bits) |
| 5 | bit 0 interlaced, bit 1 field, bits 7:5 a frame counter |
| 6-7, 8-9 | width and height |
| 10-11 | bytes per line |

The header is written when the scaler starts a frame in a buffer, so a change of the counter
dates the start of an input frame. These reads go through HPS memory, not the fabric windows:
they are safe at any time and they keep working when the HDMI clock is wrong, which also means
that they say nothing about the picture on the monitor.

| Tool | What it does | Answers |
|---|---|---|
| `sdump N` | copies buffer N to stdout; a host script turns it into a PNG | what the core draws, pixel for pixel |
| `hdrlog` | logs every change of header byte 5 in the three buffers for 1 s, with times | field period, field order, which buffer is written |
| `hdrrate` | counts those changes for 5 s | fields per second, per buffer and in total |
| `menutime2 [timeout]` | waits for a known picture (the PSX BIOS menu's label) and prints the seconds | time from load to a fixed event |
| `seqcap N` | copies N consecutive input frames as the scaler completes them, flagging any out of order; `seq2png.py` splits them on the host | tearing and dropped or repeated frames at the scaler's input |

Two traps:

- **A buffer keeps the last core's picture until the new core writes it.** The first `menutime`
  reported 0.00 s because the previous core's menu was still there. `menutime2` looks at a
  buffer only after its header has changed three times.
- **An interlaced source writes two fields into one buffer.** The PSX BIOS menu is 480i: the
  header changes 59.9 times a second and the buffer in use changes 30 times a second. Both are
  correct.

## 5. Reading the results together

The PSX port's slow motion (2026-12-05) is the worked example. Details: [`de25-core-clocks.md`](de25-core-clocks.md).

| Measurement | Slow build | Fixed build | NTSC |
|---|---|---|---|
| header changes per second (`hdrlog`, `hdrrate`) | 22.07 | 60 | 59.94 |
| core vertical sync (word 11) | 22 to 23 Hz | 59.6 to 60.3 Hz (one count is 0.75 Hz) | 59.94 |
| video clock (word 11) | 19.85 MHz, moving | 53.6932 MHz, steady | 53.693 |
| main clock (word 15) | 33.85 MHz | 33.85 MHz | 33.8688 |
| load to BIOS menu (`menutime`) | 25 s | 15.6 s | |
| the same with `menutime2` | | 18 s | |

Three independent numbers gave the same ratio, 0.37, and the main clock was right. That placed
the fault in the video clock alone, before any change was built.

## 6. `probeget`

It maps the scan-out page once and keeps the mapping until it exits, so the loader refuses a
load for as long as it runs. It reads nothing if a load is already in flight, and it stops if
the load count moves.

```c
#define SYS "/sys/class/misc/de25-fpga-load/"
static int rd(const char *p, char *b, int n) {
	int fd = open(p, O_RDONLY), r;
	if (fd < 0) return -1;
	r = read(fd, b, n - 1); close(fd);
	if (r < 0) return -1;
	b[r] = 0; return 0;
}
/* 1: no load in flight (generation equals completed); gen is returned for later comparison */
static int idle(char *gen) {
	char c[64];
	if (rd(SYS "generation", gen, 64) || rd(SYS "completed", c, 64)) return -1;
	return !strcmp(gen, c);
}
int main(int argc, char **argv) {
	int n = argc > 1 ? atoi(argv[1]) : 5;
	double iv = argc > 2 ? atof(argv[2]) : 1.0;
	char g0[64], g[64];
	int fd = open("/dev/mem", O_RDWR | O_SYNC);
	volatile uint32_t *m = mmap(0, 0x1000, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0x20012000);
	if (fd < 0 || m == MAP_FAILED) return 1;
	if (idle(g0) != 1) return 3;                       /* mapped first, then checked: no read yet */
	if (argc > 3) m[11] = strtoul(argv[3], 0, 16);     /* the control byte */
	for (int i = 0; i < n; i++) {
		if (idle(g) != 1 || strcmp(g, g0)) return 3;
		uint32_t w[5];
		for (int k = 0; k < 5; k++) w[k] = m[11 + k];
		for (int k = 0; k < 5; k++) printf("0x%08X%c", w[k], k < 4 ? ' ' : '\n');
		if (i + 1 < n) usleep((useconds_t)(iv * 1e6));
	}
	return 0;
}
```

The order matters: map, then compare `generation` with `completed`, then read. A load that
began before the mapping existed shows as a difference, and one that is asked for afterwards is
refused. A window of a few microseconds remains between the loader's own check and its count,
which this cannot close.

`/dev/mem` is a bench tool's door. A host program uses the `/dev/mister` nodes
([`de25-fabric-interface.md`](de25-fabric-interface.md) §5).

## 7. `scanstat`

`scanstat` reads the scan-out block and the shell's DDR status on any core that has the block,
release builds included. It keeps its mapping and checks for a load in the same way as
`probeget`. It is kept beside `probeget`.

| Call | Prints |
|---|---|
| `scanstat [N] [interval]` | `STATUS` decoded, frames per second from its counter, `DDR_STAT` (`0x2001001C`: out-of-window count, AXI error, the two port-open bits) and the framebuffer words. In a probe build also words 16 to 19, decoded |
| `scanstat -c ...` | first clears the two sticky bits of `STATUS` and the read-timing words |
| `scanstat -f seconds` | a flip log: every change of `BASE` with the time and the frames since the change before it. Two changes inside one frame are flagged, because the first of them is never shown |

A healthy block counts the output mode's frame rate (60 at 1080p60), keeps the low 19 bits of `DDR_STAT` at `0x60000`
on a core that uses both DDR ports (the bits above are the PLL report, 0 in shells before 2026-12-24), and never sets
`STATUS` bit 1.
