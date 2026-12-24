# DE25-Nano framework documents

The DE25 framework, the `sys/` and `de25/` files a core builds against, lives in
[mcfbytes/Template_MiSTer](https://github.com/mcfbytes/Template_MiSTer/tree/de25-framework), branch `de25-framework`.
Its documents are there, beside the code they describe. This page lists them so the DE25 documentation can be found
from one place.

**Status, 2026-12-23:** checked against the branch at `152b982`. To port a core, start at
[de25-porting-lessons.md](de25-porting-lessons.md), which says in which order to read these.

**A caution on their status lines.** Some board results in those documents are older than the results recorded here. In
particular several still say that route A has not run on a board (it has, since 2026-12-10), and
DE25-DDR-LATENCY.md says its options have not been built (they ran on 2026-12-22,
[de25-ddr-latency.md](de25-ddr-latency.md)). DE25.md says the board has no ADC (it has one), and the porting lessons there
give the shell's size as 10K ALMs (it is 11.7K to 13.2K): [de25-porting-lessons.md](de25-porting-lessons.md), sections 3.4
and 3.5.

## Documents

| Document | What it covers |
|---|---|
| [docs/DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md) | The porting and host guide: what a core must do, the link, DDR and `DDRAM2`, the OCRAM mailbox, what is shown on a board |
| [docs/DE25-PORTING-LESSONS.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-PORTING-LESSONS.md) | An earlier copy of [de25-porting-lessons.md](de25-porting-lessons.md), which is the maintained one |
| [de25/README.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/de25/README.md) | The builder's document: files, tools, porting steps, traps, the build and its reports |
| [docs/DE25_PLL.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md) | The board's PLLs against the DE10's: sites, cascades, how close a core's clocks get, a porter's steps |
| [docs/DE25-VIDEO-INTERFACE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md) | Route A, the current clock design: the HDMI pixel clock per mode, `vsync_adjust=2` through the Si5332, the rules for core ports |
| [docs/DE25-DDR-LATENCY.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-DDR-LATENCY.md) | The optional low-latency memory port `ddr_ll`, its macros and clock files. Off by default. What it gains is in [de25-ddr-latency.md](de25-ddr-latency.md) |
| [docs/DE25-PIXEL-CLOCK.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-PIXEL-CLOCK.md) | History: the pixel-clock design study written before route A was built |
| [docs/LW_BRIDGE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/LW_BRIDGE.md) | The LW bridge: register maps, tiers, host rules and clock contracts |
| [docs/OCRAM_MAILBOX.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/OCRAM_MAILBOX.md) | The OCRAM mailbox: the bulk path for OSD rows, disk blocks and downloads |

## Other public branches of Template_MiSTer

| Branch | What it is |
|---|---|
| `de25-framework` | the framework. Build against this one |
| `de25-framework-diag` | the same with the bench probe macro `MISTER_DE25_PROBE` ([de25-bench-methods.md](de25-bench-methods.md) §3) |
| `de25-i2c-probe`, `de25-pin-scan` | the clock-chip probes ([de25-si5332.md](de25-si5332.md)) |
| `de25-pll-probes` | PLL site and reconfiguration trials, 2026-12 |

## The ports

Each fork has its DE25 port on a public branch, with releases tagged `de25-<core>-YYYYMMDD`. What each needed and what
has been tested is in [de25-porting-lessons.md](de25-porting-lessons.md#6-the-cores).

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
