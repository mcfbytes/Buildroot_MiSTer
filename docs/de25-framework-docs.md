# DE25-Nano framework documents

The DE25 framework, the `sys/` and `de25/` files a core builds against, lives in
[mcfbytes/Template_MiSTer](https://github.com/mcfbytes/Template_MiSTer/tree/de25-framework), branch `de25-framework`.
Its documents are there, beside the code they describe. This page lists them so the DE25 documentation can be found
from one place.

**Status, 2026-12-28:** checked against the branch at `424dffe` (2026-12-26). The lists of documents and
branches were extended on 2027-01-01. To port a core, start at
[de25-porting-lessons.md](de25-porting-lessons.md), which says in which order to read these.

**A caution on their status lines.** Some board results in those documents are older than the results recorded here.
In particular several still say that route A has not run on a board (it has, since 2026-12-10), and
DE25-DDR-LATENCY.md says its options have not been built (they ran on 2026-12-22, and six cores have shipped with them
since 2026-12-25, [de25-ddr-latency.md](de25-ddr-latency.md)). DE25-UART.md and DE25-ADC.md say "not built": cores are
built with both now, but neither has been tried on a board.

## Documents

| Document | What it covers |
|---|---|
| [docs/DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md) | The porting and host guide: what a core must do, the link, DDR and `DDRAM2`, the OCRAM mailbox, what is shown on a board |
| [docs/DE25-PORTING-LESSONS.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-PORTING-LESSONS.md) | A pointer to [de25-porting-lessons.md](de25-porting-lessons.md) |
| [de25/README.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/de25/README.md) | The builder's document: files, tools, porting steps, traps, the build and its reports |
| [docs/DE25_PLL.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md) | The board's PLLs against the DE10's: sites, cascades, how close a core's clocks get, a porter's steps |
| [docs/DE25-VIDEO-INTERFACE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md) | Route A, the current clock design: the HDMI pixel clock per mode, `vsync_adjust=2` through the Si5332, the rules for core ports |
| [docs/DE25-DDR-LATENCY.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-DDR-LATENCY.md) | The optional low-latency memory port `ddr_ll`, its macros and clock files. Off by default. What it gains is in [de25-ddr-latency.md](de25-ddr-latency.md) |
| [docs/DE25-RATES.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-RATES.md) | `de25_rates`: several clock rates in one core, with a PLL that is rewritten while nobody uses it. Simulated, never built |
| [docs/DE25-UART.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-UART.md) | The core's serial port, `/dev/ttyS1` (`MISTER_DE25_UART`). It needs a kernel part that is not in this repository |
| [docs/DE25-ADC.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-ADC.md) | Cassette input through the board's ADC: wiring, limits, the cores that use it |
| [docs/DE25-DISK.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-DISK.md) | The disk lane: block requests over the OCRAM mailbox (`MISTER_OCRAM_DISK`). Simulated, never built; it needs a part in Main |
| [docs/DE25-PIXEL-CLOCK.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-PIXEL-CLOCK.md) | History: the pixel-clock design study written before route A was built |
| [docs/CORE-MAIN-PATHS.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/CORE-MAIN-PATHS.md) | For newcomers: how a core and Main choose between the link, the LW bridge and OCRAM, and when a core cannot fall back |
| [docs/LW_BRIDGE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/LW_BRIDGE.md) | The LW bridge: register maps, tiers, host rules and clock contracts |
| [docs/OCRAM_MAILBOX.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/OCRAM_MAILBOX.md) | The OCRAM mailbox: the bulk path for OSD rows, disk blocks and downloads |

| [docs/ASCAL_LINE_CHANGE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/ASCAL_LINE_CHANGE.md) | Why the scaler could put a line's last pixels into the next line's buffer, and the framework's repair in `sys/ascal.vhd` |
| [docs/DE25-GENLOCK.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-genlock-trial/docs/DE25-GENLOCK.md) (branch `de25-genlock-trial`) | **Genlock**: `vsync_adjust=2` without the Si5332, at a fixed pixel clock. A trial, off unless a core is built with `MISTER_DE25_GENLOCK` |

## Other public branches of Template_MiSTer

| Branch | What it is |
|---|---|
| `de25-framework` | the framework. Build against this one |
| `de25-framework-diag` | the same with the bench probe macro `MISTER_DE25_PROBE` ([de25-bench-methods.md](de25-bench-methods.md) §3) |
| `de25-i2c-probe`, `de25-pin-scan` | the clock-chip probes ([de25-si5332.md](de25-si5332.md)) |
| `de25-pll-probes` | PLL site and reconfiguration trials, 2026-12 ([DE25-PLL-PROBES.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-pll-probes/docs/DE25-PLL-PROBES.md)) |
| `de25-probes` | the other bench probes ([DE25-PROBES.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-probes/docs/DE25-PROBES.md)) |
| `de25-genlock-trial` | the Genlock trial, on top of the framework |

## The ports

Most cores are in [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports): no copy of a core, only the patches
and new files against one commit of the original, and one pre-release for each core. Its README lists them.

Its documents:

| Document | What it covers |
|---|---|
| [README.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/README.md) | Installing and updating the cores, and the list of cores with what was tried on the board |
| [How exact is a clock?](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/README.md#how-exact-is-a-clock) | From the crystal to the core, why two boards or two consoles differ, and the clocks of one DE10-Nano and one DE25-Nano, measured |
| [clock-math.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/clock-math.md) | How close an integer PLL gets to the DE10-Nano's fractional one: the worst cases, two PLLs in a row, the released cores |
| [clock-fitting.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/clock-fitting.md) | For a porter: from a machine's clocks to PLL settings, step by step, with a search command and examples |
| [de25-clocks.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/de25-clocks.md) | Every core's clock on the DE25-Nano against the DE10-Nano, in ppm, calculated from the PLL settings |
| [CONTRIBUTING.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/CONTRIBUTING.md) | Bringing a port there: what it must have passed, how to make it, what must not be in it |
| [db/README.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/db/README.md) | The update database that the stock Downloader reads, and how a new version gets into it |

Each core's own notes are in `cores/<Core>/files/de25/NOTES.md`.

The other cores have a fork each, with the DE25 port on a public branch and releases tagged `de25-<core>-YYYYMMDD`.
What each needed and what has been tested is in [de25-porting-lessons.md](de25-porting-lessons.md#6-the-cores).

| Core | Repository | Branch |
|---|---|---|
| Menu | [mcfbytes/Menu_MiSTer](https://github.com/mcfbytes/Menu_MiSTer) | `de25-framework` |
| MemTest | [mcfbytes/MemTest_MiSTer](https://github.com/mcfbytes/MemTest_MiSTer) | `de25-memtest`; `-nesctl`, `-snesctl` and `-n64ctl` are the controller testers |
| NES | [mcfbytes/NES_MiSTer](https://github.com/mcfbytes/NES_MiSTer) | `de25-nes-r20260823` |
| PSX | [mcfbytes/PSX_MiSTer](https://github.com/mcfbytes/PSX_MiSTer) | `de25-psx` |
| SNES | [mcfbytes/SNES_MiSTer](https://github.com/mcfbytes/SNES_MiSTer) | `de25-snes` |
| N64 | [mcfbytes/N64_MiSTer](https://github.com/mcfbytes/N64_MiSTer) | `de25-n64` |
| Minimig (Amiga) | [mcfbytes/Minimig-AGA_MiSTer](https://github.com/mcfbytes/Minimig-AGA_MiSTer) | `de25-minimig` |
| ZX-Spectrum | [MikhailZhukov/ZX-Spectrum_MISTer](https://github.com/MikhailZhukov/ZX-Spectrum_MISTer) | his own port; releases tagged `de25-v*` |
