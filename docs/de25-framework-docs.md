# DE25-Nano framework documents

The DE25 framework, the `sys/` and `de25/` files a core builds against, lives in
[mcfbytes/Template_MiSTer](https://github.com/mcfbytes/Template_MiSTer/tree/de25-framework), branch `de25-framework`.
Its documents are there, beside the code they describe. This page lists them so the DE25 documentation can be found
from one place.

| Document | What it covers |
|---|---|
| [docs/DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md) | The porting and host guide: what a core must do, the link, DDR and `DDRAM2`, the OCRAM mailbox, what is shown on a board |
| [docs/DE25-PORTING-LESSONS.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-PORTING-LESSONS.md) | What the NES, PSX, SNES, N64 and MemTest ports hit and how each fault was found; a copy is [de25-porting-lessons.md](de25-porting-lessons.md) here |
| [de25/README.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/de25/README.md) | The builder's document: files, tools, porting steps, traps, the build and its reports |
| [docs/DE25_PLL.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md) | The board's PLLs against the DE10's: sites, cascades, how close a core's clocks get, a porter's steps |
| [docs/DE25-VIDEO-INTERFACE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md) | Route A, the current clock design: the HDMI pixel clock per mode, `vsync_adjust=2` through the Si5332, the rules for core ports |
| [docs/DE25-PIXEL-CLOCK.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-PIXEL-CLOCK.md) | History: the pixel-clock design study written before route A was built |
| [docs/LW_BRIDGE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/LW_BRIDGE.md) | The LW bridge: register maps, tiers, host rules and clock contracts |
| [docs/OCRAM_MAILBOX.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/OCRAM_MAILBOX.md) | The OCRAM mailbox: the bulk path for OSD rows, disk blocks and downloads |
