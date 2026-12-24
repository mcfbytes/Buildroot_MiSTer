# DE25-Nano clocks: every source, every path, every option

> Written on 2026-12-09 on Template_MiSTer's `de25-i2c-probe` branch, where the probe RTL and tools live
> ([`probe/i2c/`](https://github.com/mcfbytes/Template_MiSTer/tree/de25-i2c-probe/probe/i2c)). "This branch" below means that one.

An inventory of every clock on the DE25-Nano that matters to MiSTer, every connection that carries or controls
one, and every way to meet MiSTer's clock needs, ranked. It is the companion of [de25-si5332.md](de25-si5332.md),
which decodes the clock chip; that document's sections are cited as "SI §n".

**New to this?** [de25-si5332-overview.md](de25-si5332-overview.md) tells the story in plain words, with a
glossary. The names V16, BF23, DJ35, route A, A1, route B, the pin swap and the host Main are defined in SI's
opening table.

**Status, 2026-12-23.** The tables of pins, outputs, sites and buses (sections 1 to 3) are current reference. The
options, recommendations, risks and open items (sections 4 to 7) are **the design study of 2026-12-09**, kept as
written. What was decided and built since:

| Question in the study | Answer |
|---|---|
| Which route for the pixel clock? | **Route A**, ungated: `pll_pix` alone on V16 at `IOPLL_X106_Y53_N346`, everything else on BF23. In the framework and the project's own cores since 2026-12-15 |
| Which of 4.4's three ways to cover the video modes? | **S+R**: `pll_pix`'s counters are rewritten per mode, and V16 makes small trims around 50 MHz. A1's 49.5 MHz and the large moves (L) were not built |
| The loop for `vsync_adjust=2` | built in the FPGA; followed PSX's frame rate on the board, 2026-12-15 |
| Who puts V16 back to nominal (R3)? | the shell itself, at every core load. The host cannot start a transaction on the chip's bus |
| A core clock closer than one PLL gives | `de25/core_up`, a cascade from BF23 (PSX: +0.05 ppm). `core_casc`, from `pll_pix`, is refused |
| A board without the chip on `CAM_I2C` | the shell sees that and treats `vsync_adjust=2` as `=1` |

"Today" and "owed" in sections 2.3 and 4 to 7 mean 2026-12-09. Still open from them: the power-cycle check, long
sessions, more boards, and where OUT0B goes. The authority on the current design is the framework's
[DE25-VIDEO-INTERFACE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md). For porting a core, start at
[de25-porting-lessons.md](de25-porting-lessons.md).

The chip-side trim was first shown on the board on 2026-12-09: V16 moved live to ±1000 ppm (SI §9.2). Nothing but the
scratch registers and ID1's banks and bank-select bit has been written to the chip.

Claims are tagged as in SI:

- **BOARD**: seen on the owner's DE25-Nano (box label "DE25-Nano (0C)", believed revision C; the date named), or on another project's board where marked
  "theirs".
- **COMPILE**: a Quartus Prime Pro compile reported it (the build named).
- **COMPUTED**: arithmetic from the numbers cited.
- **INFERRED**: follows from the sources; nobody has checked it here.
- **UNMEASURED**: open.

Sources, cited by these short names:

| name | what |
|---|---|
| SI | [de25-si5332.md](de25-si5332.md) on this branch: the Si5332's part, registers, the 2026-12-08 dump (SI §13), the 2026-12-09 live trim (SI §9.2) |
| V3 | the probe v3 board run, 2026-12-09: `probe/i2c/board-v3-20261209/` on this branch; tabulated in SI §9.2 |
| PINSCAN | the pin scan, 2026-12-09: `probe/pinscan/README.md` and `probe/pinscan/board-20261209/` on branch `de25-pin-scan` (`9b2a842`) |
| PLL | [DE25_PLL.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md): the framework's IOPLLs, sites, cascade, SDRAM phase |
| PIX | [DE25-PIXEL-CLOCK.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-PIXEL-CLOCK.md): pixel clock, `vsync_adjust`, VRR, the integer search |
| PROBES | `docs/DE25-PLL-PROBES.md` on branch `de25-pll-probes` (`1d1677a`): arrangements B and C, the site census |
| CLKPROBE | the route-A pin-swap compile of section 2.3 (`probe/clk/`, revision `Probe_CLK_A_DE25`) |
| UM | Terasic *DE25-Nano User Manual* rev B, 2025-11-03 (printed page; the PDF page is one more) |
| GHRD | Terasic's `Demonstration/SoC_FPGA/GHRD/golden_top.{qsf,v}` and `hps_subsys/ip/hps_subsys/agilex_hps.ip`, rev B resource package v1.0.0 |
| DEMO | Terasic's `Demonstration/FPGA/<name>/golden_top.v`, same package; `HDMI_TX/output_files/golden_top.fit.rpt` (Quartus Pro 25.1, Terasic's own compile) |
| DS, RM | Skyworks *Si5332 Data Sheet* 206453A and *Reference Manual* rev 0.6, as in SI |
| AX | MiSTer-DE25-Nano, another public DE25 port (ahmadexp/MiSTer-DE25-Nano): `mister-de25/SI5332B.md` as of `4b2aef2`, 2026-08-27 (theirs) |

## Contents

- [In short](#in-short)
- [1. The Si5332's outputs, one table](#1-the-si5332s-outputs-one-table)
- [2. Every clock input to the FPGA and the HPS](#2-every-clock-input-to-the-fpga-and-the-hps)
- [3. Every I2C bus and device](#3-every-i2c-bus-and-device)
- [3.4 Two FPGA paths to one chip: the bridge another port uses](#34-two-fpga-paths-to-one-chip-the-bridge-another-port-uses)
- [4. Every option for each clock need](#4-every-option-for-each-clock-need)
- [4.4 Small trims or large moves: three ways to use route A](#44-small-trims-or-large-moves-three-ways-to-use-route-a-computed)
- [5. Recommendation matrix](#5-recommendation-matrix)
- [6. Risk register](#6-risk-register)
- [7. Open items](#7-open-items)

## In short

- **One crystal clocks everything.** Every FPGA clock input (V16, BF23, DJ35, both LPDDR4 references), the HPS
  reference and `OSC_CLK_1` come from one 25 MHz crystal through one 2500 MHz VCO (BOARD, SI §13.3). Their ratios
  are exact; their common error is the crystal's. That answers PIX 4.5 and PIX 6.6 question 2 ("do the pixel clock,
  the core clock and the frame counter share one oscillator?"): yes, whichever of the three 50 MHz pins each uses.
- **Two undocumented outputs toggle.** OUT0 and OUT3 run in dual-CMOS mode (BOARD, SI §13.2), so **OUT0B (50 MHz,
  V16's twin) and OUT3B (125 MHz)** drive their pins, and UM fig. 3-12 draws no net on either. A route-A trim moves
  OUT0B with V16. **Neither reaches any of the 96 idle FPGA pins scanned** (BOARD, PINSCAN): they go nowhere, to a
  test pad, or to a pin the scan could not read. Nothing on the board is known to need a 50 MHz or 125 MHz clock
  that the figure leaves out (INFERRED); the load, if any, is still UNMEASURED.
- **Route A's trim works on the chip** (BOARD, V3): V16 moved to ±10, ±100 and ±1000 ppm and back to exactly 0
  through ID1's bank switch, counted against BF23 to 0.06 ppm, with every watched PLL locked. The bank select is
  not owned by a pin.
- **Route A's pin swap fits and meets timing, and so does A1** (CLKPROBE, seven fits, section 2.3). The shell,
  `pll_ddr`, `pll_audio` and the core PLL run on BF23; `pll_pix` runs alone on V16. Two arrangements close timing.
  In the first, V16 goes through a gate to `pll_pix` at `IOPLL_X1_Y3_N346` (fit 4). In the second, V16 feeds
  `pll_pix` at its own HVIO IOPLL `IOPLL_X106_Y53_N346` with no gate, and `pll_ddr` moves (fit 7). With PSX's clocks
  and LPDDR4B, only the ungated one fits (fits 5 and 6): V16's gate takes `CLKGATE_X0_Y51_N104`, which PSX's
  `de25_clkmux` needs. **Use the ungated form.** The one limit is clock gates a pad can reach, not PLL sites.
- **Route A's nominal clashes with `pll_pix`'s counters.** 148.5 MHz from exactly 50 MHz exists only as M 297 /
  N 5, which puts the phase detector at exactly its 10 MHz floor (COMPUTED, 4.2): any downward trim of V16 takes it
  out of spec. (The V3 run went there, to 9.990 MHz, and `pll_pix` held lock: outside the data sheet, not a
  recommendation; SI §5.4.) The fix is a `pll_pix` with a smaller N. **A1** is M 60, N 1, C 20 from V16 = 49.5 MHz,
  which ID1 makes exactly as D = 5000/99. Quartus accepts those counters at both sites (49.5 MHz reference, VCO
  2970 MHz, phase detector 49.5 MHz; COMPILE, fits 4 and 7). Counter sets with N ≤ 4 exist that leave V16 within a
  few hundred ppm of 50 MHz instead (COMPUTED, 4.4; not compiled).
- **A1 on paper covers every pixel clock from 30 to 160 MHz** with one fixed `pll_pix` (×3 of V16; V16
  10-53.3 MHz, the IOPLL's VCO limits), and 10-160 MHz with a second output at ×1 (4.2's mode table), in 0.005 ppm
  steps (COMPUTED). Mode changes, `vsync_adjust=1` and `vsync_adjust=2` would then need no IOPLL reconfiguration at
  all, and the one HVIO IOPLL that may be reconfigured at a time (PIX 5.10) would be free for a core (NES PAL,
  MemTest steps).
- **But that means moving V16 itself by up to 75 %, and that is a separate, unproven step.** The board has shown
  ±0.1 %. The V3 guard cannot make such moves, an IOPLL has never been run here far from its compiled reference,
  and risks R3 and R4 grow from 0.2 % to 75 %. It needs a wider guard and the owner's approval. **It is not needed
  for the video modes:** with `pll_pix` reconfigured per mode (option R), V16 stays within 640 ppm of 50 MHz for
  every standard mode, and a fixed two-output `pll_pix` covers 1080p and 720p with V16 within 600 ppm (COMPUTED,
  4.4). The large moves buy one thing, no IOPLL reconfiguration.
- **The DE25 board does not lack a fine clock; it lacks a second free one.** ID1 is the only MultiSynth that can be
  trimmed live (SI §13.4); ID0 serves USB and JTAG. A build uses it for the pixel clock **or** for one exact core
  reference, not both.
- **DJ35 already feeds a bank-2A IO96B PLL in Terasic's own HDMI demo** (DEMO `HDMI_TX`: `IOPLL_X63_Y0_N0`,
  148.5 MHz from `CLOCK0_50`, COMPILE theirs). DJ35 is also the D-PHY reference in Terasic's MIPI demos.
- **Ranked for the pixel clock:** route A's trim first, on a `pll_pix` whose phase detector is off the floor;
  arrangement B's reconfigurable HVIO `pll_pix` with the porch search as the fallback that needs no chip writes;
  route B last (section 5). How route A covers the video modes (large moves, or small trims with R, or a fixed
  two-output `pll_pix`) is the owner's decision (4.4).
- **Biggest risks** (section 6): a global write to the chip (guarded in RTL), a trimmed V16 surviving into a core
  that expects 50 MHz (the host Main's `TICKS` check is built to tell 50 MHz from 100 MHz, not ppm), the unknown
  OUT0B load, and, on a board fitted with MiSTer-DE25-Nano's bridge, a second path to the chip's bus on two GPIO
  pins (3.4).

## 1. The Si5332's outputs, one table

Register values BOARD (SI §13.2); destinations from UM fig. 3-12 p.18 (rendered and read for this document) and
table 3-6 p.18; groups from RM Table 7.2 p.26. "Live" says whether the frequency can change while the board runs,
and how. All 16 output pins of the 40-pin part are listed (DS Table 6.2 pp.44-46: OUTx and OUTxb for x = 0..7).

| pin | net (UM fig. 3-12) | to | standard at the chip (`OUTx_MODE`) and at the receiver | frequency | source (divider of the 2500 MHz VCO, then R) | group | live change |
|---|---|---|---|---|---|---|---|
| OUT0 | `CLOCK1_50` | FPGA V16, `PLLREFCLK2`, bank 6C | dual CMOS (3); receiver 3.3-V LVCMOS (UM table 3-6) | 50 MHz | ID1 ÷50, R 1 | G0 alone | **yes, glitch-free**: ID1 bank switch, 0.0048 ppm steps (SI §13.5 route A). BOARD to ±1000 ppm (V3); the guard allows ±2000 ppm |
| **OUT0B** | **none drawn** | **unknown; none of the 96 FPGA pins scanned** (BOARD, PINSCAN) | dual CMOS, in phase (`OUT0_CMOS_INV` 0) | 50 MHz | ID1 | G0 | moves with OUT0, always (one driver, SI §3.2) |
| OUT1 | `CLOCK2_50` | FPGA BF23, `PLLREFCLK1`, bank 6E | dual CMOS (3); 3.3-V LVCMOS | 50 MHz | HSDIV1 ÷10, R 5 | G1 | **no**: HSDIV1 also feeds G2 (the HPS); only by route B's two glitching crosspoint writes, then downwards only (SI §13.5) |
| OUT1B | `CLOCK0_50` | FPGA DJ35, `CLK_T_2A_1P`, bank 2A_T | dual CMOS, in phase; receiver 1.1 V (UM table 3-6; GHRD qsf: `1.1-V`) | 50 MHz | HSDIV1 | G1 | as OUT1, always together |
| OUT2 | `HPS CLK 25` | HPS `HPS_IOB_4` = AN67 (HPS IO 27, `HCLK:HPS_OSC_CLK`, GHRD pin mux), 1.8 V | dual CMOS | 25 MHz | HSDIV1 ÷10, R 10 | G2 | **never**: the HPS clock |
| OUT2B | `ENET_CLK 25` | KSZ9031RNX Gigabit PHY | dual CMOS | 25 MHz | HSDIV1 | G2 | never |
| OUT3 | `OSC CLK 1` | FPGA `OSC_CLK_1` = DB72 (SDM bank, 1.8-V; COMPILE: Fitter "Pin ~ALTERA_OSC_CLK_1~ is reserved at location DB72") | dual CMOS | 125 MHz | HSDIV1 ÷10, R 2 | G2 | never: configuration clock (`DEVICE_INITIALIZATION_CLOCK OSC_CLK_1_125MHZ`, GHRD qsf; our fit: "Configuration clock source OSC_CLK_1_125MHZ") and transceiver calibration (UM p.18) |
| **OUT3B** | **none drawn** | **unknown; none of the 96 FPGA pins scanned** (BOARD, PINSCAN) | dual CMOS | 125 MHz | HSDIV1 | G2 | never (G2) |
| OUT4 | `FTDI CLK 12` | USB-Blaster III circuit | dual CMOS | 12 MHz | ID0 ÷104⅙, R 2 | G3 | never: the JTAG cable |
| OUT4B | `CEC CLK 12` | ADV7513 `CEC_CLK` (pin 32: "CEC Clock (Oscillator from 3 MHz to 100 MHz)", ADV7513 datasheet) | dual CMOS | 12 MHz | ID0 | G3 | never |
| OUT5 | `USBPHY_CLK 24` | USB3320 OTG PHY | dual CMOS | 24 MHz | ID0, R 1 | G3 | never |
| OUT5B | `USBHUB CLK_24` | USB hub | dual CMOS | 24 MHz | ID0 | G3 | never |
| OUT6/6B | `LPDDR4A REFCLK_p/n` | FPGA B55 (`CLK_B_3A_0P/N`), bank 3A_B: HPS EMIF | 1.8 V LVDS fast (7); receiver 1.1-V True Differential Signaling | 166.667 MHz (500/3) | HSDIV0 ÷15, R 1 | G4 alone | never: HPS memory |
| OUT7/7B | `LPDDR4B_REFCLK_p/n` | FPGA DK39/DJ39 (`CLK_B_2A_0P/N`), bank 2A_B: fabric LPDDR4B EMIF | LVDS (7); 1.1-V TDS | 166.667 MHz | HSDIV0, R 1 | G5 alone | never while LPDDR4B runs; HSDIV0 is shared with G4 anyway |

The chip's other connections (DS Table 6.2 pp.44-46; values BOARD):

| pin(s) | function | state on this board |
|---|---|---|
| XA, XB | crystal | 25 MHz (INFERRED, tightly bound, SI §13.1); `IMUX_SEL` = 1 |
| CLKIN_2/2b, CLKIN_3/3b | external clock inputs | both buffers off (`0x73`, `0x74` = 0); whether the pins go anywhere is UNMEASURED |
| INPUT1, INPUT2, INPUT3 | universal hardware inputs (OE, FS, SSEN, input select, address) | assignment in the factory NVM, UNMEASURED (SI §2.2, §13.7 item 1) |
| SCLK, SDA | I2C | `CAM_I2C` (FPGA BP2, BP1) and the three test pads beside U24 (section 3) |
| VDDO0..VDDO5 | output supplies | all six above 1.2 V (`VDDO_OK` = `0x3F`, BOARD); the voltages are UNMEASURED |

Remarks:

- **OUT1B into a 1.1 V pin.** OUT1 drives BF23 at 3.3 V LVCMOS, and OUT1B, the same driver's other pin, reaches DJ35,
  a 1.1 V input (UM table 3-6). The board must attenuate it (UNMEASURED: no schematic; SI §12 question 8). It
  works in practice: Terasic's demos clock logic and PLLs from DJ35 (DEMO `HDMI_TX`, `SDRAM_Test_RTL`, `ADC_NiosV`,
  `HDMI_ASx4`, `Board_Info_NiosV`), AX counted 50,000 kHz on it (BOARD theirs), and our pin scan counted it at
  exactly BF23's rate through a `1.1-V` input (BOARD, PINSCAN: 1,048,576 against 1,048,576).
- **OUT0B and OUT3B.** The figure omits them; so do table 3-6, GHRD's qsf and every demo's pin list (none names a
  clock net beyond those in the table above). DS p.45: "Unused outputs should be left unconnected"; Terasic may have
  left them so, or routed them to a test point. CMOS mode 3 drives both pins whatever the board does (RM Table 7.8
  p.32).
- **The pin scan** (BOARD, PINSCAN, 2026-12-09). A probe core set 98 FPGA pins as plain inputs and counted edges on
  each over a gate of 2²⁴ BF23 cycles. The two controls read exact (BF23 by construction; DJ35 equal to it), and V16
  counted 16,777,216: 0 ppm against BF23. The other 96 pins counted 0 in all three gates of both reads: bank 2A's
  16 pins that Terasic does not name, 8 named but unused nets, and the 72 pins of the two GPIO headers, with
  nothing plugged into the headers. Not scanned: the MIPI D-PHY pins, the HPS and SDM pins, and every pin the
  framework uses. So OUT0B and OUT3B reach no pin a core could mistake for a free I/O.
- **Every 50 MHz pin is a different divider.** V16 = VCO/50 (ID1); BF23 and DJ35 = VCO/10/5 (HSDIV1, R 5). They
  are frequency-locked (exact ratio 1: BOARD, 16,777,216 V16 cycles in 16,777,216 of BF23, V3 and PINSCAN) but not
  phase-aligned. A trim of ID1 changes the V16:BF23 ratio by exactly the trim (BOARD, V3: within 0.06 ppm).

## 2. Every clock input to the FPGA and the HPS

### 2.1 The pins

Bank, standard and coordinates: COMPILE (our fit reports, `Template_DE25` on this branch and `Probe_PLL_B_DE25`;
DEMO `HDMI_TX`'s fit report for the X/Y of the three 50 MHz pins); names from UM table 3-6 and fig. 3-12.

| signal | pin | bank | standard | X, Y (DEMO fit) | f | from | dedicated function (UM fig. 3-12) |
|---|---|---|---|---|---|---|---|
| `CLOCK0_50` | DJ35 | 2A_T | 1.1-V | 62, 0 | 50 MHz | OUT1B | `CLK_T_2A_1P` |
| `CLOCK1_50` | V16 | 6C | 3.3-V LVCMOS | 108, 53 | 50 MHz | OUT0 | `PLLREFCLK2` |
| `CLOCK2_50` | BF23 | 6E | 3.3-V LVCMOS | 121, 8 | 50 MHz | OUT1 | `PLLREFCLK1` |
| `LPDDR4A_REFCLK_p/n` | B55 | 3A_B | 1.1-V TDS | | 500/3 MHz | OUT6 | `CLK_B_3A_0P/N`: the HPS EMIF's, from Altera's baseline |
| `LPDDR4B_REFCLK_p/n` | DK39, DJ39 | 2A_B | 1.1-V TDS | 61, 0 (ours) | 500/3 MHz | OUT7 | `CLK_B_2A_0P/N`: the fabric EMIF's |
| `HPS_CLK_25` | AN67 | HPS | 1.8-V | | 25 MHz | OUT2 | `HPS_IOB_4` (`hps_osc_clk`) |
| `OSC_CLK_1` | DB72 | SDM | 1.8-V | | 125 MHz | OUT3 | the SDM's configuration clock |

Other clocks at the FPGA's pins, none of them from the Si5332 (UM tables 3-13, 3-16, 3-18, 3-20, 3-24):

| signal | pin | bank | direction | what |
|---|---|---|---|---|
| `HDMI_TX_CLK` | DJ24 | 2A_T, 1.1-V | out | the pixel clock to the ADV7513, from `pll_pix` outclk1 (PIX 5.7) |
| `HDMI_MCLK`, `HDMI_SCLK`, `HDMI_LRCLK` | CF1, BW1, BR6 | 6F, 3.3 V | out | I2S audio clocks from `pll_audio` |
| `SDRAM_CLK` (`DRAM_CLK`) | R11 | 6G, 1.8 V | out | the SDRAM clock, a PLL output with a phase (PLL 5.4) |
| `CAM_CLK_P/N` | DP33, DN30 | D-PHY | in | a MIPI camera's clock lane; nothing without a module |
| `HPS_USB_CLK` | BC64 | HPS, 1.8 V | in | 60 MHz ULPI clock from the USB3320 (itself on OUT5's 24 MHz) |
| `HPS_ENET_RX_CLK` / `TX_CLK` | BL75 / BP75 | HPS, 1.8 V | in / out | RGMII clocks of the KSZ9031 (itself on OUT2B's 25 MHz) |
| `ADC_SCK` | CH6 | 3.3 V | out | the ADC's serial clock |

There is no clock from the ADV7513 to the FPGA (no input clock pin in UM table 3-13), and no oscillator on the board
besides the Si5332's crystal that the manual names. The SDM's own internal oscillator (`INIT_INTOSC`, the default
the qsf overrides) is the only other clock source in the system.

### 2.2 Which IOPLL sites each pin reaches

The device has 11 IOPLLs (PROBES §3). A reference reaches an IOPLL either on a **dedicated path** from a clock pin
in its own I/O block, or through the **clock network** from any pin promoted to a global. The framework uses only
the second: every reference goes through a clock gate (`de25_clkgate`) first, so the gate's output, not the pin,
feeds the PLL (`sys/de25/sys_top_de25.sv`, the comment above `pll_ddr`; our fits ignore the IP's `NOT_BALANCED`
reference type for every PLL, "Ignored Assignments" in `Probe_PLL_B_DE25.fit.rpt`). So for the framework the
question is "does the gated global reach the site", and a pin's bank matters little.

| pin | dedicated neighbour (INFERRED from coordinates and the shell's comment) | reaches through the clock network | evidence |
|---|---|---|---|
| V16 | `IOPLL_X106_Y53_N346` (HVIO, 6D): "V16's own IOPLL" (`sys_top_de25.sv`, above `pll_ddr`); ungated, it feeds it (CLKPROBE fits 6, 7) | all 9 sites the framework has ever used: `X106_Y53_N346`, `X63_Y0_N0/N84/N91`, `X106_Y2_N346`, `X121_Y6_N846`, `X121_Y31_N846`, `X1_Y3_N346` | BOARD (PLL 1.1: NES, PSX, MemTest; every site but `X1_Y3`), COMPILE (`X1_Y3`: PROBES B and C, PLL 1.1 "a PSX trial fit passed there") |
| BF23 | `IOPLL_X121_Y6_N846` (HVIO, 6F) | gated: `X106_Y53_N346`, `X121_Y31_N846`, `X1_Y3_N346`, `X121_Y6_N846`, `X106_Y2_N346`, `X63_Y0_N0` (cascade upstream), `X63_Y0_N91` (CLKPROBE fits 3-7, timing met) | Terasic GHRD clocks its system PLL from `CLOCK2_50` (`golden_top.v:194-205`; no fit report shipped); DEMO `MIPI_RTL` an IOPLL from it (`golden_top.v:277-283`); CLKPROBE (2.3) |
| DJ35 | the bank-2A IO96B sites `IOPLL_X63_Y0_*` | ungated: IO96B sites only (CLKPROBE run 1, Error 175005); `IOPLL_X63_Y0_N0` (IO96B fabric-feeding), 148.5 MHz; gated: the HVIO `X106_Y2_N346` (CLKPROBE run 2, periphery placement) | COMPILE theirs: DEMO `HDMI_TX` fit report, "IOPLL Location IOPLL_X63_Y0_N0", "IOPLL Type IO96B Fabric-Feeding", reference 50.0 MHz from `CLOCK0_50`, VCO 2970 MHz, M 297 N 5, C 20 and 242; also the D-PHY reference in DEMO `MIPI_RTL:479` and `VVP_MIPI_CSI2_IMX519`; CLKPROBE (2.3) |
| DK39 | the bank-2A IO96B sites; the LPDDR4B EMIF's own reference | not tried as a fabric PLL reference | COMPILE: the EMIF at `X63_Y0_N84` takes it (PROBES §1). Free only in a build without LPDDR4B (INFERRED) |
| B55 | the bank-3A sites | HPS EMIF only | never ours: any PLL of ours in bank 3A changes the HPS IO hash (PLL 1.1) |
| AN67, DB72 | HPS, SDM | none | not fabric clocks |

**`CAN_CASCADE`** is exactly the six IO96B sites (PROBES §3); a reference pin has no bearing on it. An HVIO IOPLL locks
only on a reference that runs from user mode (PLL 2.2, BOARD): V16, BF23 and DJ35 all run from power-up, so any of
them, gated open at user mode, qualifies. BOARD for V16 as a PLL reference. BF23 through a gate opened at user mode
clocks probe v3's counter, and DJ35 counts as a plain input (BOARD, V3 and PINSCAN); neither has fed an IOPLL of
ours on a board (INFERRED).

### 2.3 The route-A pin swap, compiled

**Shown:** the swap fits and meets timing in two arrangements, the ungated one also beside PSX's clocks and LPDDR4B
(COMPILE, seven fits below). None of these seven images was loaded. The ungated arrangement of fits 6 and 7 is the one
the framework took, and it has run on the board since 2026-12-10.

Route A (SI §13.5) trims V16, so V16 must feed the pixel PLL and nothing that sets the core's timebase. CLKPROBE
compiles exactly that, as a Template revision on this branch (macro `PROBE_CLK_SWAP`; `probe/clk/mkrev.sh` writes the
revision from `Template_DE25.qsf`):

- `CLOCK1_50` (the shell's port: `clk_br`, `clk_lw`, `clk50`) moves to **BF23**. So `pll_ddr` (`IOPLL_X106_Y53_N346`),
  `pll_audio` (moved to the HVIO site `IOPLL_X121_Y6_N846`), the core `pll` (`IOPLL_X63_Y0_N91`), the frame
  counter, the LW bridge and the I2C master all run from BF23.
- A new port `CLOCK_PIX` on **V16**, through its own gate (`gate_pix`, open from user mode like `gate_br`), feeds
  `pll_pix` alone, placed at **`IOPLL_X1_Y3_N346`**, arrangement B's HVIO site. Constrained at 19.960 ns, the top of
  a ±2000 ppm window (SI §5.4).
- **DJ35**, ungated, feeds a spare PLL (a second `de25_pll_ddr`, 100 MHz) at the HVIO site `IOPLL_X106_Y2_N346`;
  its divided output toggles `LED[7]` so it is kept.

The first two fits were run (Quartus Prime Pro 26.3.0 build 114, 2026-12-09, `de25/tools/build.sh --to compile`,
the build slot lock held; logs and the second fit report kept with the bench notes, `clk-probe/`). **Neither
completed; both stopped at periphery placement, and both failures are informative** (COMPILE):

| run | change | result |
|---|---|---|
| 1 | as above, DJ35 **ungated** into the spare PLL at `IOPLL_X106_Y2_N346` | Error 175019 "Illegal constraint of IOPLL … to the location IOPLL_X106_Y2_N346", Error 175005 "Could not find a location with: **IO96B_IOPLL**". A PLL whose reference comes straight from the DJ35 pad must sit at an IO96B site: the pad's dedicated path (bank 2A) is the only one taken without a gate. The fitter stopped there, so nothing else was evaluated |
| 2 | DJ35 through its own gate (`gate_dj`, open from user mode) | Error 175001: **`gate_pix` (V16's gate) cannot be placed.** Four gate locations were considered. `CLKGATE_X121_Y51_N151`: the route from V16 is "used by: Source CLOCK0_50~input … to destination gate_dj" (Error 24404). `CLKGATE_X121_Y4_N104`, `CLKGATE_X0_Y4_N104`, `CLKGATE_X60_Y4_N151`: "Could not find usable path between source pin … CLOCK_PIX … placed in location V16" (Error 23276). Error 14986 lists `gate_pix` as the only component left after "placing as many components as possible" |

What that shows:

- **The PLL sites accept the swap.** In run 2 every other periphery component was placed (Error 14986 names only
  `gate_pix`): `pll_ddr` at `X106_Y53_N346`, `pll_audio` at the HVIO `X121_Y6_N846` and the core `pll` at the IO96B
  `X63_Y0_N91`, all on gated BF23, and the spare PLL at the HVIO `X106_Y2_N346` on gated DJ35 (COMPILE, periphery
  placement only: routing and timing were not reached).
- **The scarce resource is clock gates a pad can reach, not PLL sites.** Gates V16 is known to reach: at the right
  edge `CLKGATE_X121_Y51_N104` and `CLKGATE_X121_Y4_N151` (where today's builds put `gate_br` and `gate_fab`:
  `Template_DE25.fit.rpt` and `Probe_PLL_B_DE25.fit.rpt`, "Global & Other Fast Signals") and `CLKGATE_X121_Y51_N151`
  (run 2); and at the left edge `CLKGATE_X0_Y51_N104` (fit 3, below; run 2 never offered it). Gates run 2 found no
  path to from V16: `X121_Y4_N104`, `X0_Y4_N104`, `X60_Y4_N151`. Other gates seen in fits: `X60_Y51_N151`
  (`gate_ddr`), and `X0_Y51_N104` again as PSX's `de25_clkmux` in probe B.
- **So route A must budget the gates.** BF23 needs two (`gate_br`, `gate_fab`), V16 one (`gate_pix`); in run 2 the
  spare DJ35 gate took the third right-edge one. Without that test gate the three fit (COMPILE, fit 3).
- **The way to avoid the question:** give `pll_pix` **V16's own HVIO IOPLL**, `IOPLL_X106_Y53_N346`, fed from the
  pad with no gate, and move `pll_ddr` to another HVIO site on gated BF23 (COMPILE, fits 6 and 7). Run 1 shows an
  ungated pad takes its dedicated site; an HVIO PLL wants a reference that runs from user mode, which an ungated
  pad does from power-up; and `pll_pix`'s reset, held until the release as `rst_pllref` does today, keeps its
  output quiet before then. No V16 gate at all.
- **DJ35 into an HVIO PLL costs a gate.** Ungated it can only feed bank 2A's IO96B sites (run 1); gated it reaches
  HVIO (run 2's placement) but takes a gate that V16 or BF23 may need.
- **Hence fits 3-7, below.**

Fits 3-7 (the same Quartus, 2026-12-09, `--to compile`, the slot lock held; logs, fit reports and timing summaries in
`clk-probe/` with the bench notes). Fits 3, 4 and 7 are Template revisions written by `probe/clk/mkrev.sh` (variants
A3, A1, A1U). Fits 5 and 6 are arrangement B of PROBES with PSX's full clock set, LPDDR4B and the reconfigurable HDMI
PLL, with the swap added (`probe/clk/mkrev_psx.sh` on branch `de25-pll-probes`). "Setup" and "hold" are the worst
slack of any clock, all corners (COMPILE):

| fit | revision | `pll_pix` reference and site; counters M/N/C; `HDMI_TX_CLK` phase | result | worst setup / hold slack (ns) |
|---|---|---|---|---|
| 3 | `Probe_CLK_A3_DE25`: no DJ35 spare | gated V16, `X1_Y3_N346`; 297/5/20, TX 5008 ps; V16 at 50.1 MHz | fits; `gate_pix` at `CLKGATE_X0_Y51_N104` | **−0.044** (`hdmi_tx_clk`, the phase only) / 0.000 |
| 4 | `Probe_CLK_A1_DE25` | gated V16, `X1_Y3_N346`; **A1: 49.5 MHz, M 60, N 1, C 20**, TX 5261 ps | fits | **+0.218** (`hdmi_tx_clk`) / +0.001: **met** |
| 5 | `Probe_PLL_BA_DE25`: PSX + LPDDR4B | gated V16, `X1_Y3_N346` | **no fit**: Error 175001, PSX's `de25_clkmux` has no gate site (below) | – |
| 6 | `Probe_PLL_BAU_DE25`: PSX + LPDDR4B | **ungated** V16, `X106_Y53_N346`; `pll_ddr` at `X1_Y3_N346`; TX 5260 ps | fits, all nine sites, four gates | −0.119 (`hdmi_tx_clk`, the phase only) / 0.000 |
| 7 | `Probe_CLK_A1U_DE25` | **ungated** V16, `X106_Y53_N346`; `pll_ddr` at `X121_Y31_N846`; A1 counters, TX 5500 ps (5513 built) | fits, three gates | **+0.115** (`hdmi_tx_clk`) / 0.000: **met** |

Every other clock met timing in fits 3, 4, 6 and 7. The two failures were HDMI_TX_CLK's output phase, a site
constant: fit 4 closes at 5261 ps at `X1_Y3_N346` (PROBES' figure), fit 7 at 5513 ps at `X106_Y53_N346`. Fit 6
used the first figure at the second site. A hold slack of 0.000 on `clk_v16` and `pll_ddr` is the shell's as
today's Template builds it (met).

Where everything was placed (fit reports' "PLL Usage Summary" and "Global & Other Fast Signals"):

| what | reference | fit 4 (A1, gated) | fit 7 (A1, ungated) | fit 6 (PSX + LPDDR4B, ungated) |
|---|---|---|---|---|
| `pll_pix` (HDMI) | V16 | `IOPLL_X1_Y3_N346` (HVIO) | `IOPLL_X106_Y53_N346` (HVIO) | `IOPLL_X106_Y53_N346` (HVIO, reconfigurable) |
| `pll_ddr` | BF23 (`gate_br`) | `IOPLL_X106_Y53_N346` | `IOPLL_X121_Y31_N846` | `IOPLL_X1_Y3_N346` |
| `pll_audio` | BF23 (`gate_fab`) | `IOPLL_X121_Y6_N846` | `IOPLL_X121_Y6_N846` | `IOPLL_X121_Y6_N846` |
| core `pll` | BF23 (`gate_fab`) or the cascade | `IOPLL_X63_Y0_N91` | `IOPLL_X63_Y0_N91` | `IOPLL_X63_Y0_N91`, cascaded from `pll_up` |
| `pll_up` (cascade upstream) | BF23 (`gate_fab`) | – | – | `IOPLL_X63_Y0_N0` (IO96B, VCO 2962.5 MHz) |
| PSX `pll_vid`, `pll_vid_alt` | BF23 (`gate_fab`) | – | – | `IOPLL_X106_Y2_N346`, `IOPLL_X121_Y31_N846` |
| LPDDR4B EMIF | DK39 | – | – | `IOPLL_X63_Y0_N84` |
| HPS EMIF | B55 | `IOPLL_X63_Y53_N84` | `IOPLL_X63_Y53_N84` | `IOPLL_X63_Y53_N84` |
| `gate_br`, `gate_fab` | BF23 | `CLKGATE_X121_Y51_N104`, `X121_Y4_N151` | `X121_Y51_N104`, `X121_Y51_N151` | `X121_Y51_N104`, `X121_Y4_N151` |
| `gate_pix` | V16 | `CLKGATE_X0_Y51_N104` | none | none |
| `gate_ddr`, PSX `de25_clkmux` | PLL outputs | `X60_Y51_N151`, – | `X60_Y51_N151`, – | `X60_Y51_N151`, `X0_Y51_N104` |

What fits 3-7 show (COMPILE):

- **The swap fits without the DJ35 spare**, and V16's gate goes to the left edge, `CLKGATE_X0_Y51_N104`, a site
  run 2 never offered it (fit 3). So V16 is not limited to right-edge gates, as run 2 alone suggested: it reaches
  that one too, once the right edge is taken by BF23's two gates.
- **A1's counters are accepted.** The IP reports "Able to implement PLL with user settings", and the fitter places
  it with a 49.5 MHz reference, VCO 2970 MHz, M 60, N 1, 148.5 MHz at 0 and 5261/5513 ps. The SDC constrains V16
  at 20.202 ns (49.5 MHz); every `pll_pix` clock derives from it. Neither site reports a PLL error (fits 4, 7).
- **An ungated V16 feeds its own HVIO IOPLL** (fits 6, 7): no Error 175005, unlike DJ35 into an HVIO site (run 1).
  So route A needs no V16 gate at all, and `pll_pix`'s reset (`rst_pllref` or `rst_pllpix`, released at the
  release) is what keeps its output quiet before user mode.
- **PSX + LPDDR4B fit only ungated.** In fit 5 `gate_pix` took `CLKGATE_X0_Y51_N104`. PSX's `de25_clkmux` needs that
  gate (PROBES B placed it there). Of the four locations left, `X121_Y51_N151` lost its enable route to
  `gate_br`/`gate_pix`, and `X121_Y4_N104`, `X0_Y4_N104` and `X60_Y4_N151` had no path from core logic to the
  enable (Errors 24403/24404, 23276). Fit 6, ungated, places everything, at nine of the 11 IOPLLs as PROBES B does.
  The two left are the bank-3A sites, which change the HPS hash.
- **So the PSX + LPDDR4B budget holds under route A.** The cascade upstream is `pll_up` on BF23 (option K), not
  `pll_pix`. The core clock no longer follows V16's trim (PLL caveat 2). The HDMI PLL stays the one reconfigurable
  HVIO PLL (A1 + R). A1's counters in that arrangement are INFERRED from fit 7 (same site, same counters); fit 6
  used 297/5.
- **The site census does not change:** route A uses no more PLLs than today. It moves `pll_pix` off IO96B, which
  PROBES B did already, and costs no gate if V16 goes ungated.

To rebuild fits 3, 4 and 7: apply `probe/clk/probe_clk.patch` to this branch at `fa4c0df` (or `a950e3b`); it adds the
`PROBE_CLK_*` hooks to `de25/de25_top.sv` and `sys/de25/sys_top_de25.sv`, `probe/clk/pix_counters` to make-ip.sh,
and that file's phase to build.sh's stale-IP check. Then run `probe/clk/mkrev.sh A3|A1|A1U` (A for run 2) and
`de25/tools/build.sh --to compile Probe_CLK_<V>_DE25`, one at a time per worktree. For fits 5 and 6: branch
`de25-pll-probes` at `1d1677a`, `probe/clk/probe_clk_psx.patch`, `probe/clk/probe_clk.sdc`, then
`probe/clk/mkrev_psx.sh [U]` and `build.sh --to compile Probe_PLL_BA[U]_DE25`.

## 3. Every I2C bus and device

### 3.1 The buses

| bus | pins | bank, level | master | devices (7-bit address) | evidence |
|---|---|---|---|---|---|
| HPS `i2c1` | SCL N72, SDA L75 (HPS IO 37 and 36: `I2C1:SCL`, `I2C1:SDA` in GHRD's pin-mux string) | HPS, 1.8 V | Linux `i2c-designware` (`&i2c1`, the only HPS I2C enabled in our DTS) | LIS2DW12 accelerometer `0x19` (UM: "0x32H/0x33H", 8-bit); "I2C Slave (1.8V) In 1x4 header, ADDR=?" (UM fig. 3-13) | BOARD 2026-12-08: only `0x19` answers (SI §1) |
| `HDMI_I2C` | SCL BT1, SDA BW2 | 6F, 3.3-V LVCMOS | the shell's ADV7513 table walker (`sys/de25/de25_hdmi_out.sv`), lent to the probe master | ADV7513 main `0x39` (UM fig. 3-13: "0x72/0x73"), packet `0x38`, CEC `0x3C`, EDID `0x3F`, fixed map `0x3E`; AMC6821 fan controller `0x2E` (UM: "FAN_I2C", "0x5CH/0x5DH") | BOARD 2026-12-08 (SI §1, §11) |
| `CAM_I2C` | SCL BP2, SDA BP1 | 6F, 3.3-V LVCMOS | the probe's guarded master (probe v2 and v3) | **Si5332B `0x6A`**; whatever a MIPI module adds | BOARD 2026-12-08 (SI §1, §13); writes BOARD 2026-12-08 and 2026-12-09 (SI §9) |
| U24's test pads `GND`, `SDA`, `SCL` | pads beside U24 | 3.3 V (INFERRED: the bus's pull-ups) | none on a stock board; on a board with MiSTer-DE25-Nano's bridge, an FPGA master on `GPIO_1[0]`/`[1]` (3.4) | the Si5332 | the same bus as `CAM_I2C` (INFERRED: the chip has one I2C port, and one device answered with the expected address and identity; SI §1). Not shown: a continuity check from a pad to the camera connector |

UM fig. 3-13 (p.19, rendered) draws one "FPGA I2C Master (3.3V)" fanning out to `CAM_I2C` (MIPI module) and
`HDMI_I2C` (the HDMI chip, "ADV7531" in the figure, and the fan chip on a `FAN_I2C` branch), and the HPS master to
the accelerometer and the 1x4 header. **It does not draw the Si5332 at all**: that is why the chip was thought
unreachable (PIX 3.4, before SI). The two FPGA buses are on separate pins (UM table 3-7).

### 3.2 The control lines around them

| line | pin | what | evidence |
|---|---|---|---|
| `HPS_GSENSOR_I2C_EN` | P75: HPS IO 34, `GPIO1:IO10` in GHRD's pin-mux string (GHRD `golden_top.v:269`, `.hps_io_gpio34`); Altera's baseline names the same port `hps_gpio1_io5` | most likely the LIS2DW12's `CS` pin: "I²C/SPI mode selection", I2C enabled when high, internally pulled up (LIS2DW12 datasheet, Table 1 and note 1) | INFERRED: the manual leaves it out (UM table 3-25 lists only `INT`); the pull-up explains why `0x19` answers with the line untouched (BOARD). Our DTS does not describe it (Buildroot_MiSTer `docs/de25-dts-rationale.md`) |
| `HPS_GSENSOR_INT` | Y75: HPS IO 28, `GPIO1:IO4` | LIS2DW12 `INT1` | UM table 3-25, GHRD |
| `CAM_GPIO` | BR8, 6F, 3.3 V | the MIPI connector's GPIO (Terasic's demos drive it 1: camera enable) | UM table 3-18; DEMO `HDMI_TX:217`, `MIPI_RTL` |
| `FAN_ALERT_n` | DK32, 2A_T, 1.1 V | AMC6821 alert | GHRD qsf |

### 3.3 Unused controllers and the headers

- **HPS I2C controllers.** Agilex 5's HPS has five DesignWare I2C controllers, `i2c0`-`i2c4`, and two I3C,
  `i3c0`-`i3c1` (`socfpga_agilex5.dtsi`, U-Boot's upstream copy). GHRD's HPS IP sets `I2C1_PinMuxing` = `IO` and
  `I2C0`, `I2CEMAC0`-`I2CEMAC2`, `I3C0`, `I3C1` = `Unused`. No board pins carry them: the HPS IOs GHRD leaves `NONE`
  (32, 33, 35, 42-45) go nowhere the manual names (UNMEASURED: no schematic).
- **An HPS controller routed into the fabric** (the IP's `PinMuxing` choice other than `IO`) could reach `CAM_I2C`
  through FPGA pins and give Linux a native adapter for the Si5332 (INFERRED from the IP's parameters). It changes the
  HPS IO configuration, so the HPS IO hash, so the pairing with the boot image (PLL 1.1, 8), and it bypasses the RTL
  guard (SI §7). Rejected.
- **GPIO headers.** Neither 2x20 header has a dedicated I2C pair; every pin is a plain 3.3 V FPGA I/O (UM table
  3-12). MiSTer-DE25-Nano's bridge wires the U24 pads to `GPIO_1[0]` (BV14, pin 1) and `GPIO_1[1]` (CG26, pin 2),
  both bank 6A, through 1 kΩ each (3.4). On a stock board the same chip is on `CAM_I2C` with no wire (SI §1).
- **The 1x4 header** on the HPS bus (UM fig. 3-13): 1.8 V, "ADDR=?". Its reference designator and pinout are not in
  the manual's text (UNMEASURED).
- **The 2x5 ADC header** carries eight FPGA GPIOs (UM §3.7.6); any two could be an I2C master's pins.

### 3.4 Two FPGA paths to one chip: the bridge another port uses

MiSTer-DE25-Nano, another public DE25 port, reaches the Si5332 a different way (AX, "Programming access boundary";
BOARD theirs for the wiring, read from their notes and not checked by us):

| | this work | MiSTer-DE25-Nano |
|---|---|---|
| how the FPGA reaches the chip | `CAM_I2C`, on the stock board: SCL BP2, SDA BP1 | wires from the three test pads beside U24 (`GND`, `SDA`, `SCL`) through a passive bridge PCB to the GPIO 1 header (JP2): pin 1 = SDA = BV14, pin 2 = SCL = CG26, each through a 1 kΩ series resistor |
| board change | none | the bridge PCB and three wires |
| why | the scan of both FPGA buses found the chip (SI §1) | their notes record read-only probes of the HPS I2C bus only, at `0x6A` and `0x6B`, both answered with an I/O error; they mention no scan of `CAM_I2C` |
| what it does on the bus so far | identity reads, a full dump, scratch writes, the route-A trim (SI §9) | address and identity reads; their notes keep volatile writes off until the part variant and a matching register export are known |

- **The pads and `CAM_I2C` are one bus** (INFERRED). The Si5332 has a single I2C port (SCLK, SDA; section 1), the
  pads sit beside it and carry those names, and `CAM_I2C` reaches the same chip. So on a bridged board the bridge
  is a second, redundant FPGA path to a bus the FPGA already had.
- **Not shown:** a continuity check from an `SDA` or `SCL` pad to the camera connector's I2C pins (or to BP1/BP2)
  would confirm it. Nobody has measured it; our board has no bridge.
- **On our unbridged board BV14 and CG26 are quiet** (BOARD, PINSCAN: channels 62 and 63, `GPIO1_D[0]` and
  `GPIO1_D[1]`, counted 0 in every gate), as expected with nothing on the header.
- **What a bridged board changes for a core** is in the risk register (R6, R14): the two header pins are no longer
  free I/O, and two masters must never run at once.

## 4. Every option for each clock need

### 4.1 The options

| id | option | what it is | shown so far |
|---|---|---|---|
| **I** | integer IOPLLs alone | 50 MHz × M ÷ (N × C), fixed per build (PLL 1, 2) | BOARD (NES, PSX, MemTest; 1080p60) |
| **P** | porch tricks | Htotal ±16 pixel times and Vtotal ±4 lines chosen jointly with the PLL (PIX 4.3) | COMPUTED (≤ 1.6 ppm for 13 rates; Retro25 "rest < 1 ppm", MEASURED theirs) |
| **R** | a reconfigurable HVIO `pll_pix` | `gui_en_hvio_reconf`, `core_avl_*` port, sequencer; arrangement B (`X1_Y3_N346`, a separate fixed upstream for the cascade) or C (a second PLL for HDMI) (PROBES) | COMPILE (E1; PROBES B, C); sequencer not built |
| **K** | cascade with a free upstream | arrangement B's `pll_up` at `IOPLL_X63_Y0_N0`, its own VCO (PROBES §4) | COMPILE (PSX clock set, +0.049 ppm) |
| **A** | Si5332 route A | trim V16 through ID1's inactive bank; `pll_pix` alone on V16, everything else on BF23 (SI §13.5) | chip side BOARD: trims to ±1000 ppm (V3, SI §9.2); FPGA side COMPILE: CLKPROBE (2.3); the two together on a board: owed |
| **A1** | route A, N = 1 `pll_pix` | A with `pll_pix` counters that leave the phase detector off its floor (M 60, N 1, C 20 from V16 = 49.5 MHz). As 4.2 writes it, V16 then also moves tens of percent to select the video mode: a separate step (4.4) | counters COMPILE (fits 4, 7); V16 at 49.5 MHz and every larger move: not shown |
| **B** | Si5332 route B | free ID1 (G0 to an unused HSDIV), move G1 to ID1, trim BF23/DJ35 downwards (SI §13.5) | INFERRED; two glitching writes |
| **H** | integer changes through HSDIV2-4 and `OMUX` | an unused HSDIV set while it drives nothing, then a crosspoint move: V16 to 2500/H MHz (H 8-255), once per power cycle; after that, HSDIV bank switches (glitch-free, RM Table 7.9 p.33) hop V16 among 2500/H values | INFERRED; glitches V16 once |
| **D** | DK39 as a second reference | 500/3 MHz from HSDIV0 into a bank-2A IO96B PLL, in a build without LPDDR4B | COMPUTED (below); reachability UNMEASURED |
| **V** | VRR in the fabric | the scaler ends each output frame when the core does (PIX 5.8) | fabric present; no packet; UNMEASURED on a screen |
| **S** | frame-length servo | `vsync_adjust=2` by stretching one frame now and then (PIX 5.8 route 1) | an idea |
| **X** | external hardware | MiSTer-DE25-Nano's bridge (U24 pads to a header, 3.4), a USB-I2C adapter, a future board revision | the bridge BOARD theirs (identity reads); Terasic's revision document lists only a memory-speed change A→B (PIX 3.4), yet the reference board's box label reads "(0C)", so a Rev C exists that the document does not cover (INFERRED) |

### 4.2 Route A's counter catch, and A1 (COMPUTED; A1's counters COMPILE)

**Read this section in two parts.** The first three bullets are about trimming: they say why `pll_pix` needs new
counters, and A1's counters are compiled. From "A1's range" on, the section is about using V16 to select the video
mode, which moves V16 by up to 75 %. Nothing on a board supports that part, the V3 guard cannot do it, and it needs
the owner's approval. 4.4 weighs it against the alternatives.

- **148.5 MHz from 50 MHz has one form.** VCO = 148.5 × C must be 600-3200 MHz, so C 5..21; 50 × M ÷ N = VCO needs
  M/N = 2.97 C. Only C = 20 gives a VCO (2970 MHz) with M ≤ 320 and N ≤ 5, as M 297, N 5 (297/5 is irreducible).
  That is `pll_pix` today (PLL 3).
- **N 5 puts the phase detector at 50 ÷ 5 = 10.000 MHz**, the floor (fINPFD ≥ 10 MHz, PIX 6.1). A route-A trim of
  −2000 ppm gives 9.98 MHz: out of spec. So with today's counters route A may trim upwards only, and reaching a
  PlayStation's −2900 ppm from a fixed 148.5 MHz `pll_pix` is out of spec. BOARD (V3): at −1000 ppm, 9.990 MHz,
  `pll_pix` stayed locked. That is one board showing margin, not a licence (SI §5.4).
- **A1, the fix.** Give `pll_pix` N = 1 and move V16's nominal instead: V16 = 49.5 MHz, M 60, N 1, C 20: VCO 2970,
  148.5 MHz, phase detector 49.5 MHz. ID1 makes 49.5 MHz exactly: D = 2500/49.5 = 5000/99 = 50 + 50/99, so `INTG`
  6464, `RES` 64, `DEN` 99 (SI §4.1's encoding; with SI §13.6's fixed `DEN` 32767, `RES` 21183 and an error of
  0.002 ppm).
- **A1's range.** With M 60, N 1, C 20 fixed: f_pix = 3 × V16. The VCO (60 × V16) must stay in 600-3200 MHz, so V16
  10.0-53.3 MHz and **f_pix 30-160 MHz**, continuous. The chip allows ID1 5-250 MHz and LVCMOS 5-170 MHz (DS p.1); the
  HVIO clock input ≤ 156.25 MHz (PIX 6.1). A second fixed output from the same VCO covers the rest (the table
  below); the two behind `de25_clkmux` (PLL 2.3) need no IOPLL reconfiguration, if the site gives four outputs to
  the fabric (two rates × data and `HDMI_TX_CLK`; UNMEASURED at `X106_Y53_N346` and `X1_Y3_N346`: PIX 6.1 lists 2
  outputs for HVIO fabric-feeding PLLs in banks 6E-6H). Quartus accepted M 60, N 1, C 20 from 49.5 MHz at both
  sites (fits 4 and 7, 2.3): phase detector 49.5 MHz, VCO 2970 MHz, both in range.
- **Every standard mode, one fixed `pll_pix`** (`probe/clk/a1_modes.py`; Main's `vmodes[]` and `tvmodes[]` in
  `video.cpp`, plus the ÷1.001 rates). One VCO, 60 × V16, with outputs ×3 (C 20, 30-160 MHz), ×1 (C 60, 10-53.3
  MHz) and, only for the two modes above 160 MHz, ×4 (C 15, 40-213 MHz). Each mode takes the output that puts V16
  highest (the highest phase-detector rate). "Trim room" is how far V16 may move from there, to 10 or 53.333 MHz:

| mode (Main's number and timing) | pixel clock (MHz) | `pll_pix` output | V16 (MHz) | V16 against 50 MHz | room for V16 down to 10 / up to 53.333 MHz | ID1 divider D |
|---|---|---|---|---|---|---|
| 0 1280x720@60, 7 @50 | 74.2500 | x3 (C 20) | 24.750000 | -50.50 % | -59.6 / +115.5 % | 101.0101 |
| 0 1280x720@59.94 | 74.1758 | x3 (C 20) | 24.725275 | -50.55 % | -59.6 / +115.7 % | 101.1111 |
| 1 1024x768@60 | 65.0000 | x3 (C 20) | 21.666667 | -56.67 % | -53.8 / +146.2 % | 115.3846 |
| 2 720x480@60, 3 720x576@50 | 27.0000 | x1 (C 60) | 27.000000 | -46.00 % | -63.0 / +97.5 % | 92.5926 |
| 2 720x480@59.94 | 26.9730 | x1 (C 60) | 26.973027 | -46.05 % | -62.9 / +97.7 % | 92.6852 |
| 4 1280x1024@60 | 108.0000 | x3 (C 20) | 36.000000 | -28.00 % | -72.2 / +48.1 % | 69.4444 |
| 5 800x600@60 | 40.0000 | x1 (C 60) | 40.000000 | -20.00 % | -75.0 / +33.3 % | 62.5000 |
| 6 640x480@59.94, tv 31K | 25.1750 | x1 (C 60) | 25.175000 | -49.65 % | -60.3 / +111.9 % | 99.3049 |
| 640x480@60 | 25.2000 | x1 (C 60) | 25.200000 | -49.60 % | -60.3 / +111.6 % | 99.2063 |
| 8 1920x1080@60, 9 @50 | 148.5000 | x3 (C 20) | 49.500000 | -1.00 % | -79.8 / +7.7 % | 50.5051 |
| 8 1920x1080@59.94 | 148.3516 | x3 (C 20) | 49.450549 | -1.10 % | -79.8 / +7.9 % | 50.5556 |
| 10 1366x768@60 | 85.5000 | x3 (C 20) | 28.500000 | -43.00 % | -64.9 / +87.1 % | 87.7193 |
| 11 1024x600@60 | 48.9600 | x1 (C 60) | 48.960000 | -2.08 % | -79.6 / +8.9 % | 51.0621 |
| 12 1920x1440@60 | 185.2030 | x4 (C 15) | 46.300750 | -7.40 % | -78.4 / +15.2 % | 53.9948 |
| 13 2048x1536@60 | 209.3180 | x4 (C 15) | 52.329500 | +4.66 % | -80.9 / +1.9 % | 47.7742 |
| 14 2560x1440@60 (pr) | 120.7500 | x3 (C 20) | 40.250000 | -19.50 % | -75.2 / +32.5 % | 62.1118 |
| tv 15K NTSC/PAL | 12.5870 | x1 (C 60) | 12.587000 | -74.83 % | -20.6 / +323.7 % | 198.6176 |

- **×3 alone covers 10 of the 17 rows** (30-160 MHz; 40 and 48.96 MHz too, listed on ×1 for a higher V16).
  **×1 (C 60) is the second fixed setting**: 480p, 576p, 640×480 and the 15 kHz modes, and 10-53.3 MHz in general.
  ×3 and ×1 together cover 10-160 MHz with no gap, from one VCO, through `de25_clkmux`.
- **1920×1440 and 2048×1536 (185.2, 209.3 MHz) need ×4 (C 15)**, a third output. They are past the ADV7513's
  165 MHz (UM §3.7.3) anyway; 2048×1536 sits 1.9 % under the VCO ceiling.
- **V16 runs at 12.6-52.3 MHz across these modes, up to 75 % below 50 MHz.** R3 (a core expecting 50 MHz) and R4
  (OUT0B's unknown load) weigh far more than at ±2000 ppm. ID1's divider stays in range: D 47.8-198.6 (10-255).
  The board has shown V16 at 49.95-50.05 MHz and nothing wider.
- **What it reaches** at 1080p timing (f_pix = 148.5 × r ÷ 60, V16 = f_pix ÷ 3): 59.94 Hz −999 ppm; a PlayStation's
  59.826 Hz −2900 ppm; Neo Geo's 59.1856 Hz −13573 ppm (V16 48.83 MHz); an NES's 60.0988 Hz +1647 ppm. All inside
  A1's range with standard timings, no porch trick.
- **Its cost.** V16 rests at 49.5 MHz while a route-A core runs, so a core that expects 50 MHz must never run on it
  (section 6, R3). The guard's window (SI §13.6) becomes a frequency range, not ±2000 ppm; it stays harmless to the
  board, because in route A V16 feeds `pll_pix` and nothing else (COMPILE: CLKPROBE fits 4, 7). The fits
  constrain V16 at its 49.5 MHz nominal. A build that trims upwards must constrain it at the top of the range it
  uses (53.333 MHz is 160 MHz on the ×3 output), which no fit has timed yet. Large steps are taken with `pll_pix`
  in reset (a mode change blanks anyway); whether an IOPLL follows a large glitch-free step without losing lock is
  UNMEASURED (SI §5.4).

### 4.3 Per need

Each cell: what it gives, what it costs, and its tag. "–" means the option does not apply. In the "shown" column,
"A: chip BOARD" means the Si5332 trim itself ran on the board to ±1000 ppm (V3) while the pin swap it needs is
COMPILE only (2.3). No option that uses route A has produced a picture yet.

**HDMI pixel clock per video mode** (Main's `video_mode`, PIX 1.3):

| option | gives | costs | shown |
|---|---|---|---|
| I (today) | 148.5 MHz only: 1080p60 and 1080p50 right; other timings run at the wrong rate (720p60 timing gives 120 Hz) | nothing | BOARD (1080p60) |
| R | 52,240 reachable frequencies 10-220 MHz; standard modes exact except ÷1.001 rates (−126 ppm) (PIX 4.1) | sequencer, `0x20` re-decode, Main's integer solver, per-frequency TX phase (PIX 5.3-5.7); the one reconfigurable HVIO PLL | COMPILE |
| A1, large moves | any pixel clock 30-160 MHz (10-160 with a ×1 second output, 4.2) to 0.005 ppm; ÷1.001 rates exact | the pin swap (2.3); a wider guard with large flips; V16 up to 75 % off nominal while it runs (4.4) | COMPUTED; counters and swap COMPILE (CLKPROBE fits 4, 7); the moves not shown, owner's approval needed |
| A (N 5) | 148.5 MHz up to +2000 ppm | pin swap | COMPUTED; A: chip BOARD |
| A + R, small trims | every mode: R picks the counters, A trims the rest with V16 within 640 ppm of 50 MHz (4.4) | both costs; the one reconfigurable HVIO PLL | COMPUTED; A: chip BOARD; R and the swap COMPILE (fit 6) |
| A, fixed two-output `pll_pix` | the 1080p and 720p families only, V16 within 600 ppm (4.4) | pin swap; a `de25_clkmux` | COMPUTED |
| B, H | – (B trims down only, H is 2 % steps) | | |

**`vsync_adjust=1`** (rate match; PIX 1.4):

| option | gives | costs | shown |
|---|---|---|---|
| I + P | nothing: the fixed 148.5 MHz cannot move | | |
| R + P | ≤ 1.6 ppm (worst of 13 rates), typically 0.3 ppm: a slip every 2.3 h at worst (PIX 4.3-4.4) | odd Htotal/Vtotal some screens may refuse (PIX 6.4) | COMPUTED; Retro25 MEASURED theirs |
| A (N 5) + P | 1080p60 and 1080p50 families within +2000 ppm, plus ±16 px/±4 lines | upward only (4.2) | COMPUTED |
| A with N ≤ 4 (A1's counters, or 4.4's) | 0.005 ppm with standard timings; the 0.6 ppm frame-counter floor dominates (PIX 4.4). Within the ±2000 ppm window: cores to about ±0.2 % of the mode's rate; further needs P, R or a wider window (4.4) | the pin swap; the guard and host trim path | COMPUTED; A: chip BOARD |
| V | no slips inside the screen's range, 1 frame of lag, up to 60.16 Hz at 148.5 MHz | VRR screen; the packet window (PLANNED) | fabric present; UNMEASURED |
| B | as A1 but downwards from 50 MHz only, 0.024 ppm steps | two glitching writes; a design centred below 50 MHz | INFERRED |

**`vsync_adjust=2`** (rate match plus continuous phase hold, one buffer; PIX 1.4, 5.8):

| option | gives | costs | shown |
|---|---|---|---|
| R | nothing beyond `=1`: every retune resets and recalibrates the IOPLL (PIX 3.2) | | |
| S (+ R + P) | phase held by ± a line now and then (one line = 889 ppm of a frame; every ~7.4 s at 2 ppm) | screens may lose sync on uneven frames (UNMEASURED); scaler work | an idea |
| A1 (or A) | **the DE10's method**: a loop like `pll_hdmi_adj` writing `TRIM`, 0.0048 ppm steps, one update per frame (SI §5.3) | the pin swap; the I2C trim path; the loop itself | COMPUTED; A: chip BOARD, and IOPLLs followed steps to 150 ppm (SI §5.4); the loop not built |
| A + fixed `pll_pix` + P for the range | `=2` within ±2000 ppm of 1080p60/50 with porches for the rest | upward only with N 5 (4.2); use A1 | COMPUTED |
| B | as A1, downwards only | as B | INFERRED |
| V | not `=2`: whole frames (PIX 5.8) | | |

**VRR** (PIX 1.5-1.6, 5.8):

| option | gives | costs | shown |
|---|---|---|---|
| V at 148.5 MHz | floor the screen's, ceiling 148.5 MHz ÷ (2200 × 1122) = 60.16 Hz | packet window to tell the screen (PLANNED); Main computes the stretch from 148.5 MHz | fabric present |
| V + A1 or R | ceiling raised with the pixel clock: 160 MHz ÷ (2200 × 1122) = 64.8 Hz (A1's VCO limit); 165 MHz (the ADV7513's limit, UM §3.7.3) 66.8 Hz | as A1 or R | COMPUTED |

**Core clocks** (PLL 2-3):

| option | gives | costs | shown |
|---|---|---|---|
| I (`core_mhz`) | exact where 50 × M ÷ (N C) exists (NES); PSX −432 ppm | nothing | BOARD |
| cascade from a fixed `pll_pix` (`core_casc`) | PSX −11.2 ppm | the one cascade; ties the core to `pll_pix` (PLL caveat 2) | BOARD (PSX, MemTest) |
| K (arrangement B) | PSX +0.049 ppm (+0.019 at a 10.1 MHz phase detector) | the upstream site `X63_Y0_N0`; PSX regenerates and re-checks its SDRAM phase (PROBES §5) | COMPILE |
| A' (route A's MultiSynth used for a core pin instead) | exact: the pin is set so that an integer PLL lands on the target (PSX: V16 +432 ppm with today's 195/4/72) | no pixel trim in that build; V16 off nominal (R3) | COMPUTED |
| D (DK39) | PSX +91 ppm from 500/3 MHz (`pll-search.py --ref 166.6666666667`), worse than K; useful only if a target happens to fit | no LPDDR4B; reachability UNMEASURED | COMPUTED |
| H | 2500/H MHz references: coarse, glitch once | | INFERRED |

**PAL/NTSC switching** (a core's second rate; PLL 2.3, 5.1):

| option | gives | costs | shown |
|---|---|---|---|
| `vid` + `vid_alt` + `de25_clkmux` | two fixed rates, glitch-free switch (PSX PAL +32 ppm) | two HVIO sites; a third rate impossible | BOARD (PSX) |
| R for a core PLL | any rate, by IOPLL reconfiguration | only one HVIO IOPLL reconfigurable at a time (UG 813671 §6.2.1; Retro25 lost writes with two, PIX 5.10): free only if `pll_pix` no longer needs it, which route A gives when `pll_pix` is fixed (4.4's L or S2) | INFERRED |
| A' on a core pin | a glitch-free switch of the core's whole reference (NES 85.909 → 85.125 MHz is −0.92 %, inside ID1's range) | the one MultiSynth; no pixel trim | INFERRED |
| run PAL on the NTSC clock | 0.92 % fast NES PAL (PLL 5.1) | wrong speed | built, UNMEASURED |

**Audio 48 kHz** (PLL 5.3):

| option | gives | costs | shown |
|---|---|---|---|
| I (`pll_audio`, 58/1/118) | 24.576271 MHz, +11.0 ppm: 48,000.53 Hz | nothing | BOARD (sound) |
| D | 24.575978 MHz, −0.90 ppm (142/9/107 from 500/3 MHz) | no LPDDR4B; reachability UNMEASURED | COMPUTED |
| A or K | – (no reason to spend the trim or the cascade on 11 ppm) | | |

The ADV7513 derives its N/CTS against the pixel clock (its own concern); a +11 ppm I2S rate is far below any
audible or buffer effect (PLL 5.3). Keep I.

**SDRAM clock phase** (PLL 5.4):

| option | gives | costs | shown |
|---|---|---|---|
| a static `@Pps` per core, found by a board sweep | works: NES 208°, PSX and MemTest 180° | one build per phase | BOARD |
| R on an HVIO core PLL | a phase sweep at run time (C presets, PIX 6.2) | the one reconfigurable HVIO PLL (free with a fixed `pll_pix`, 4.4); the core PLL leaves `X63_Y0_N91`; an HVIO output to the SDRAM pins is UNMEASURED | INFERRED |
| IO96B reconfiguration through the EMIF calibration IP | as above at `N91` | the calibration IP (PIX 3.5) | INFERRED |
| the Si5332's `OUTx_SKEW` | – : READY-only (RM Table 13.1), and the SDRAM clock is a PLL output, not a chip output | | |

**Combinations worth naming:**

- **A + fixed `pll_pix` + P**: with N 5 the trim is upward only, so P must cover the downward side: fine for
  1080p60 cores slower than 60 Hz only through porches (≤ 4 lines = 0.36 %), and `=2`'s loop then runs inside
  +2000 ppm. With a smaller N (A1's counters, or 4.4's) the trim runs both ways, and porches are needed only beyond
  the trim window.
- **A + R** (4.4's "S+R"): R chooses the counters at a mode change, A trims inside a small window. Gives the DE10's
  full behaviour with V16 always near 50 MHz.
- **A1 + K**: the pixel clock on V16 and a free-VCO cascade on BF23: exact pixel and exact core at once, no conflict
  (the core no longer follows `pll_pix`; PLL caveat 2 gone). Sites as arrangement B.
- **I + V**: the best setup with no new hardware path today (PIX 5.8).

### 4.4 Small trims or large moves: three ways to use route A (COMPUTED)

A1 as 4.2 writes it gives V16 two jobs. It **trims** (parts per million, to match and hold a core's frame rate),
and it **selects the video mode** (tens of percent). Only trimming has been on a board. This section separates the
two, and asks whether the large moves are needed at all. The numbers come from `probe/clk/a1_near50.py`, with the
IOPLL limits of PIX 6.1. Nothing here is compiled unless marked.

**What V16 has to do, by size:**

| job | V16 moves by | shown |
|---|---|---|
| hold the phase once the rate matches (the loop of `vsync_adjust=2`) | a few ppm, all the time | steps to 150 ppm BOARD (V3); the loop not built |
| the 59.94 Hz form of a 60 Hz mode | −999 ppm | BOARD (V3: −1000 ppm) |
| match a core near the mode's rate: an NES +1647 ppm, a PlayStation −2900 ppm | up to about ±3000 ppm | BOARD to ±1000 ppm; the guard's window is ±2000 ppm |
| match a core far from it: Neo Geo, −13573 ppm | −1.4 % | not shown |
| select the video mode with a fixed `pll_pix` (4.2's table) | −75 % to +4.7 % | not shown |

**Why the last two rows are a different step, not more of the same:**

- **The guard cannot do it.** V3's guard holds V16 inside ±2000 ppm (`INTG` 6387-6412) and allows one `INTG` count
  (156 ppm) per flip. A1's resting point, 49.5 MHz, is `INTG` 6464: already outside the window. At one count per
  flip and about 11 ms a flip (SI §5.3), 50 → 49.5 MHz is 64 flips, under a second; 50 → 24.75 MHz (720p) is 6,529
  flips, over a minute; 50 → 12.587 MHz is 19,023 flips, about three and a half minutes. So a mode change needs
  single large flips, and a guard that lets `INTG` go anywhere from 6115 to 25423 at once. That guard protects
  much less: a host fault could put V16 anywhere between 12.6 and 52.3 MHz in one write.
- **The chip is said to allow it, and nobody has tried.** DS Table 5.9 note 2 says the step size is limited only by
  the register lengths. That the switch stays glitch-free across a step of tens of percent is the RM's general
  statement (RM §7.5 p.33), not something seen here.
- **The IOPLL is compiled for one reference frequency.** Quartus generates and times `pll_pix` for a 49.5 MHz
  reference and picks its loop settings for that (bandwidth "Auto" in the fit reports). At V16 = 12.6 MHz the same
  PLL would run with its phase detector at a quarter of that rate. 4.2 checks the VCO and phase-detector limits and
  they hold. None of our sources says that an IOPLL may be run with a reference far from its compiled one, or how
  its loop behaves there (UNMEASURED; PLL caveat 9: only the compiled setting is timed).
- **Risks R3 and R4 scale with the move.** A trim that outlives its core leaves the next core 0.2 % off at worst
  inside the window, and up to 75 % off with the large moves. OUT0B, whose load is unknown, moves just as far.
- **Timing.** The fits constrain V16 at 49.5 MHz. Any upward move needs V16 constrained at its top (53.333 MHz for
  160 MHz of pixel clock); no fit has done that.

**Three ways to cover the video modes:**

| | L: large moves (A1 as in 4.2) | S+R: small trims, counters per mode | S2: small trims, a fixed two- or three-output `pll_pix` |
|---|---|---|---|
| how a mode's pixel clock is made | V16 moves; `pll_pix` fixed at M 60, N 1 with outputs ×3, ×1 (and ×4) | `pll_pix` is reconfigured at the mode change (option R); V16 trims the remainder | one VCO with a fixed output per mode family, behind `de25_clkmux` |
| V16's range | 12.6 to 52.3 MHz | 50 MHz ± 637 ppm for the 15 modes up to 165 MHz. For any pixel clock from 25 to 165 MHz: mean 116 ppm, 99 % within 1035 ppm, worst 1986 ppm | for example 50.0211 MHz (+421 ppm) for 60 and 50 Hz modes, −578 ppm for their 59.94 Hz forms |
| modes covered | all 17 rows of 4.2's table | all 17 | two rates: the 1080p and 720p families (4 of the 15 rows up to 165 MHz). Three: also 480p and 576p (6 rows). Seven rates reach at most 8 rows inside ±2000 ppm. Each rate also needs its `HDMI_TX_CLK` copy, so two rates are four outputs (4.2: outputs per site UNMEASURED) |
| a core far from the mode's rate (Neo Geo) | yes | yes: R picks nearer counters | no: only what the trim window and the porches (P) reach |
| IOPLL reconfiguration | none, so the one reconfigurable HVIO PLL stays free for a core | needed: R's sequencer and Main's integer solver (PIX 5.3-5.5); it takes the one reconfigurable PLL | none |
| a mode change | `pll_pix` in reset for the step; the screen re-syncs | IOPLL reset and relock; the screen re-syncs | the selector pauses the clock; the screen re-syncs |
| the guard | a new one: wide window, large flips | V3's, unchanged | V3's, unchanged |
| a trim that outlives its core (R3) | up to 75 % off | 0.2 % off at worst | 0.2 % off at worst |
| OUT0B's unknown load (R4) | moves up to 75 % | moves 0.2 % at worst | moves 0.2 % at worst |
| shown so far | counters COMPILE at 49.5 MHz (fits 4, 7). The moves: nothing | the trim BOARD to ±1000 ppm (V3). A reconfigurable `pll_pix` on ungated V16 beside PSX and LPDDR4B COMPILE (fit 6, its TX phase aside). R's sequencer not built | COMPUTED only |

**Counter sets for 148.5 MHz that leave V16 near 50 MHz** (N ≤ 4, so the phase detector is at 12.5 MHz or more and
a downward trim stays in spec):

| `pll_pix` counters | V16 at rest | phase detector (MHz) | VCO (MHz) | other modes exact from the same VCO |
|---|---|---|---|---|
| M 297, N 5, C 20 (today) | 50.000000 MHz | 10.000: the floor | 2970 | 74.25 (C 40), 27 (C 110) |
| M 60, N 1, C 20 (A1) | 49.500000 MHz (−1.0 %) | 49.5 | 2970 | 74.25 (C 40), 27 (C 110) |
| M 98, N 3, C 11 | 50.005102 MHz (+102 ppm) | 16.67 | 1633.5 | 74.25 (C 22) |
| M 101, N 2, C 17 | 49.990099 MHz (−198 ppm) | 25.00 | 2524.5 | 74.25 (C 34) |
| M 95, N 2, C 16 | 50.021053 MHz (+421 ppm) | 25.01 | 2376 | 74.25 (C 32), 27 (C 88), 108 (C 22) |

**What the analysis says:**

- **Route A does not need the large moves to cover the video modes.** With counters chosen per mode (S+R), every
  standard mode is reached with V16 within 640 ppm of 50 MHz, inside the ±1000 ppm the board has shown. About 1 %
  of arbitrary pixel clocks (a core's own rate on a mode's timing) need between 1000 and 2000 ppm: inside the
  guard's window, beyond what V3 exercised.
- **A fixed two-output `pll_pix` near 50 MHz (S2) covers only 1080p and 720p.** That is the answer to "could a
  two-output `pll_pix` with V16 near 50 MHz cover the modes with small trims": the two most used modes, yes; the
  table, no.
- **The large moves buy exactly one thing: no IOPLL reconfiguration.** That saves R's sequencer and solver and
  leaves the reconfigurable PLL for a core. Against it stand a new guard, an untested regime of the Si5332 and of
  the IOPLL, and risks R3 and R4 at full scale.
- **A1's 49.5 MHz resting point is also a choice, not a need.** It is there to give N = 1 and the widest range for
  the large moves. If V16 only trims, counters such as M 98 / N 3 or M 95 / N 2 put the phase detector well off
  the floor with V16 resting within 500 ppm of 50 MHz. Then a core that expects 50 MHz on V16 and meets an
  un-restored resting point is off by 0.05 % at most, against 1 % for 49.5 MHz, and R3 shrinks accordingly. These
  sets are not compiled: the IP must accept them, and `HDMI_TX_CLK`'s phase must be found again (at VCO
  1633.5 MHz the phase step is 76.5 ps, against 42.1 ps at 2970 MHz).
- **Cores far from the mode's rate** (Neo Geo and slower arcade boards) need R, the porches, or a window wider than
  ±2000 ppm in every arrangement except L. A window of a few percent is a middle course: it is still a guard
  change and an owner's decision, but tens of times smaller than L's.

**Settled since (2026-12-15): S+R was built.** Owed at the time of writing: the owner's choice between L, S+R and S2; a compile of whichever counter
set is chosen; and the board runs of section 5's "still owed" column.

## 5. Recommendation matrix

*As of 2026-12-09. The first, second, third, fourth and sixth rows are settled: see the status at the top.*

Every row says what is recommended, what is shown for it so far, and what is still owed before it can be relied on.

| need | recommended | shown so far | still owed | fallback |
|---|---|---|---|---|
| fine trim of the pixel clock (the basis of `vsync_adjust` 1 and 2) | **route A**: `pll_pix` alone on V16, **ungated at `X106_Y53_N346`** (V16's own HVIO IOPLL), with counters whose phase detector is off the floor (A1's M 60, N 1, C 20 at 49.5 MHz, or a set of 4.4 near 50 MHz) | the chip-side trim BOARD to ±1000 ppm, IOPLLs following steps to 150 ppm (V3); the pin swap and A1's counters COMPILE (fits 6, 7; TX phase 5513 ps there) | the owner's choice of counters (4.4); the swap on a board: lock from an ungated pad, a picture, the trim with only `pll_pix` following; the host Main restoring nominal (R3); a power-cycle-and-dump check (SI §12 item 12) | R + P (arrangement B, no chip writes) |
| pixel clock per video mode | **the owner's decision between 4.4's three ways.** Before 4.4 this row read "A1": large moves of V16 with a ×1 (C 60) second output for the 10-30 MHz modes | L: counters COMPILE, moves not shown. S+R: trim BOARD, R COMPILE. S2: COMPUTED | for L: a wider guard, a board test of large steps and of an IOPLL far from its compiled reference, a fit at V16's range top (160 MHz), the owner's approval. For S+R: R's sequencer and Main's integer solver. For all: `HDMI_TX_CLK` phase across the pixel-clock range (PIX 5.7) | R (arrangement B) with Main's integer solver |
| `vsync_adjust=1` | **route A's trim** | as the first row | as the first row; slips counted over hours (PIX 5.11 item 4) | R + P |
| `vsync_adjust=2` | **route A's trim** with a `pll_hdmi_adj`-style loop | as the first row; one trim takes about 11 ms at 50 kHz (SI §5.3) | the loop; its stability with I2C latency; the single-buffer mode in the shell; the frame-counter floor 0.6 ppm | S as an experiment value; else behave as `=1` and say so (PIX 5.8) |
| VRR | **V** (fabric) with the packet window; a trimmed or retuned pixel clock raises the ceiling | fabric present | `vrr_mode=4` on a screen; the packet window | V at 148.5 MHz |
| core clocks | **I**; **K** where a core needs < 100 ppm (PSX) | I BOARD; K COMPILE | K on a board: cascade lock from a non-`pll_pix` upstream; PSX SDRAM at the new VCO (PROBES §6) | `core_casc` from a fixed `pll_pix` (today, −11.2 ppm) |
| PAL/NTSC switching | **`vid` + `vid_alt` + clkmux** | BOARD (PSX) | nothing; for R on a core PLL: a core PLL retune while `pll_pix` runs | R for a core PLL, if `pll_pix` does not need the reconfiguration (4.4's L or S2) |
| audio 48 kHz | **I** (+11 ppm) | BOARD (sound) | nothing | D where LPDDR4B is absent |
| SDRAM phase | **static `@Pps` per core**, board sweep | BOARD | the window edges (PLL 7) | R on an HVIO core PLL for a bench sweep |

Ranked overall, for the pixel-clock wave:

1. **Route A's trim** with a `pll_pix` off the phase-detector floor: one MultiSynth, the DE10's behaviour. Its chip
   side is the only option here with a board result behind it.
2. **R** (no chip writes; arrangement B). A and R are not exclusive: R is the safe path while the chip-write path
   is proven, and together they are 4.4's S+R.
3. **A** with N 5 (upward only).
4. **B** (glitches, downward only).
5. **H** (coarse, glitches).

A1's large moves (4.4's L) are not ranked: they are a way of doing the mode change inside option 1, and they wait
for the owner.

## 6. Risk register

Likelihoods are judgements. "Shown" in the last column means on the owner's board unless marked.

| id | risk | impact | likelihood | mitigation, and what is shown |
|---|---|---|---|---|
| R1 | a write to `USYS_CTRL`, `UDRV_OE_ENA`, the PLL, input, crystal or an OE/mode/R register | every output stops or moves: HPS hang, LPDDR4 corruption, USB/Ethernet/JTAG loss | low with the guard | the RTL guard and whitelist (SI §7, §13.6): one data byte per write, identity and plan latches, refusal before START, sticky violation; host never gets raw I2C |
| R2 | an undocumented register (class N) holds NVM or test state | unknown, possibly persistent | low | class N blocked outright (SI §6); the RM documents no I2C NVM burn; NVM needs the CBPro field programmer (DS §3.10) |
| R3 | **a trimmed or off-nominal V16 outlives its core** (a crash, a warm reboot, a core load by a host that does not restore) | the next core, built for 50 MHz on V16 (every framework core today, Terasic's demos, other ports), runs off frequency: at most ±0.2 % inside the guard's window; −1 % for A1's 49.5 MHz resting point; **up to −75 % with A1's large moves** (4.4) | medium | registers are volatile only at power-down (DS §3.10), and the host Main's `TICKS` check exists to tell a 50 MHz image from a 100 MHz one (DE25.md, the release steps; de25/README.md §7), so neither catches it. The host Main restores ID1 to 50.000 MHz before every core load and at shutdown (not built); a route-A core's guard writes its own nominal at reset (probe v3 does: BOARD, with 0 steps to make each time; the stepped restore is bench-only); the host's `TICKS` check is tightened to ppm against the HPS clock (PLL 7). Counters that rest V16 within 500 ppm of 50 MHz shrink the resting case (4.4) |
| R4 | **OUT0B drives an undocumented load** | that load moves with every V16 trim: 0.2 % at most inside the window, up to 75 % with A1's large moves | low (no net drawn, no 50 MHz consumer missing from fig. 3-12; BOARD: OUT0B reaches none of the 96 idle FPGA pins scanned, PINSCAN) | keep trims inside ±2000 ppm until a look at the PCB (or a scope on any via near U24 pin 13) shows OUT0B unconnected; A1's 49.5 MHz rest and any larger move wait for that. The scan rules out the FPGA's idle pins, not a test pad, the D-PHY pins or the HPS |
| R5 | a MIPI camera module on `CAM_I2C` | a device at `0x6A` collides; a module's own pull-ups or a stuck SDA block the bus | low: common Raspberry Pi sensors sit at `0x10`, `0x1A`, `0x36`, with EEPROMs at `0x50` (INFERRED, not checked against a module) | the identity latch (seven registers, SI §7.1) refuses writes to anything else at `0x6A`; bus recovery and the clock-stretch timeout (probe README); a core that trims does not also drive a camera |
| R6 | MiSTer-DE25-Nano's bridge (3.4), or a USB-I2C adapter, fitted on the same bus | two masters on one bus: a second FPGA master on `GPIO_1[0]`/`[1]` (BV14, CG26) or an adapter, beside ours on `CAM_I2C`; writes the guard never sees; collisions that corrupt a transfer | low on stock boards; certain on a bridged board that loads a core with a master on each path | a core must never run I2C masters on both paths at once: one image, one master. Detect a second master (arbitration loss, a line low that we released: the probe's SDA-mismatch and bus-stuck flags) and stop. Document that a board with the bridge must not run a trimming core while anything drives the bridge or an adapter. Not exercised: our board has no bridge |
| R7 | an `OMUX` write (route B, H) glitches V16 or BF23 | the shell, the bridges and every PLL on that pin see a runt; possible bridge hang | certain if used | route B/H only with every consumer in reset and the I2C master on the other pin (SI §13.5); prefer A/A1, which never writes `OMUX` |
| R8 | `pll_pix` loses lock on a step | picture drops | low for ppm steps: an HVIO and two IO96B IOPLLs held lock across 31 steps of up to 150 ppm (BOARD, SI §5.4); unknown for larger single steps and for % moves | per-flip step limit (SI §13.6); large steps with `pll_pix` in reset; read `locked` (PLL caveat 6). Not yet shown for `pll_pix` at route A's HVIO site |
| R9 | ~~a universal input pin owns ID1's frequency select (FS)~~ | the bank flip would be inert | **closed** (BOARD, V3): the first flip moved V16 by the amount written | none needed. Other pin assignments in the factory plan are still unknown (SI §12 item 6) |
| R10 | `pll_pix` at 297/5 below 50 MHz | phase detector below its 10 MHz floor: out of spec, maybe lock loss | certain with downward trims. BOARD (V3): locked at 9.990 MHz (−1000 ppm), one board, room temperature; that is margin seen once, not a recommendation | counters with N ≤ 4: A1's (4.2) or a set of 4.4 |
| R11 | the pin swap runs out of clock gates a pad can reach | no fit: shown with a test gate on DJ35 (run 2) and with a gated V16 beside PSX's `de25_clkmux` (fit 5) | settled (COMPILE) | feed `pll_pix` ungated at `IOPLL_X106_Y53_N346` (fits 6, 7: no V16 gate, PSX + LPDDR4B fit); never gate DJ35 in a route-A build; keep the swap behind a macro until a board run |
| R12 | a PLL of ours in bank 3A, or unassigned | HPS IO hash change: the image no longer pairs with the boot image | known | every PLL pinned (PLL 1.1, caveat 8); D (DK39) stays in bank 2A |
| R13 | DJ35 is a 3.3 V CMOS driver into a 1.1 V pin through an unknown network | DJ35's levels or the attenuator out of spec | low (Terasic's demos use it; BOARD: it counts at exactly BF23's rate as a `1.1-V` input, PINSCAN) | do not use DJ35 for anything that needs it beyond Terasic's use; keep BF23 as route A's shell pin |
| R14 | **on a board with MiSTer-DE25-Nano's bridge, a core drives GPIO 1 pins 1-2** (`GPIO_1[0]` BV14, `GPIO_1[1]` CG26) as ordinary I/O | the pins are wired through 1 kΩ to the Si5332's SDA and SCL (3.4; AX): a core that toggles them puts edges on the clock chip's bus. At worst a pattern the chip takes for a write; more likely a stuck or corrupted bus for the real master | low on stock boards (BOARD: BV14 and CG26 are quiet on our unbridged board, PINSCAN); real on a bridged board with any core that uses the GPIO 1 header (user-port or SNAC-style adapters) | on a bridged board treat BV14 and CG26 as reserved: inputs, or open-drain and released. Say so wherever the framework documents the GPIO header. A guarded master cannot protect the chip from a second driver on the same wires |
| R15 | a trim of V16 **while the whole framework is still on it** (the probe's arrangement, not route A) | every PLL on V16 follows. `pll_ddr` and the Template's core `pll` run their VCO at exactly the 3200 MHz ceiling (M 64), so any upward trim takes them over it (3203.2 MHz at +1000 ppm, COMPUTED); `pll_pix` goes under its floor on a downward one (R10) | certain in probe v3; BOARD (V3): all watched PLLs held lock at both ends | probe-only: keep v3's trims short and inside ±1000 ppm, and do not use the probe's arrangement for anything that must be in spec. Route A removes it: `pll_ddr`, `pll_audio` and the core `pll` move to BF23 |
| R16 | **A1's large moves** (4.4's L): the Si5332 across a step of tens of percent, and an IOPLL run far from the reference it was compiled for | a glitch or a long unlocked `pll_pix`; a PLL that locks but with the wrong loop behaviour; and R3 and R4 at full scale | unknown: nothing measured | not to be built without the owner's approval and a guard designed for it; a board test of its own, with `pll_pix` in reset across each step and `locked` read back; or choose 4.4's S+R or S2, which stay inside the window already shown |
| R17 | "a power-down restores the factory plan" and "a trim survives a core load" are taken from the DS, not seen | if the first were wrong, a trim could persist across power cycles | very low (DS §3.10 p.20; the RM documents no NVM write over I2C; class N is blocked) | one check: trim, power-cycle, load probe v2, dump, compare with `dump-100k.txt` (SI §12 item 12) |

## 7. Open items

1. U24's marking: OPN, GM2/GM3 (SI §12).
2. OUT0B and OUT3B: connected or not (R4). Not to any of the 96 idle FPGA pins scanned (BOARD, PINSCAN); a test
   pad, the D-PHY pins and the HPS are not ruled out. A look at the PCB near U24 would settle it.
3. CLKIN_2/3 and INPUT1-3: where they go, what the NVM assigns them.
4. ~~The first ID1 flip and a V16-vs-BF23 counter~~: done (BOARD, V3, SI §9.2). Still open from that plan: the slow
   sweep to ±2000 ppm, a single step over 150 ppm, a scope on the switch, and the power-cycle check (R17).
5. ~~The swap's third fit~~: done (2.3, fits 3-7). Route A fits and meets timing with `pll_pix` ungated at
   `X106_Y53_N346`, PSX + LPDDR4B included (TX phase aside in fit 6). Still open: a fit with V16 constrained at
   53.333 MHz (160 MHz pixel paths), A1's counters in the PSX arrangement (INFERRED from fit 7), then on the board:
   lock from an ungated pad, picture, the 49.5 MHz reference, and large steps.
6. Outputs to the fabric from `pll_pix`'s site (A1's two-rate variant: ×3 and ×1, each with an `HDMI_TX_CLK`, so
   four outputs; ×4 for the two modes past 165 MHz would be a fifth). One fit with those outputs settles it.
7. DK39 as a fabric PLL reference without LPDDR4B (option D).
8. The HPS 1x4 header's location and pinout; what `HPS_GSENSOR_I2C_EN` really drives.
9. The crystal's own ppm, common to every clock (PLL 7, SI §12 item 14).
10. ~~The owner's choice between 4.4's three ways of covering the video modes, and of `pll_pix`'s counters.~~ S+R, built.
11. On a board with MiSTer-DE25-Nano's bridge: a continuity check from U24's `SDA`/`SCL` pads to the camera
    connector (3.4), to turn "one bus" from INFERRED into shown.
12. ~~The pin swap, the loop and the host Main's restore: built and run on a board.~~ Done, 2026-12-10 to 12-16; the shell
    does the restore.

## Sources

- This branch: SI, PLL, PIX (`docs/`); `de25/de25_pins.tcl`, `de25/de25_top.sv`, `sys/de25/sys_top_de25.sv`,
  `probe/i2c/README.md`; CLKPROBE: `probe/clk/` (`mkrev.sh`, which writes `Probe_CLK_<V>_DE25.qsf`,
  `probe_clk_pins.tcl` and `pix_counters`; `probe_clk.sdc`; `probe_clk.patch`, the `PROBE_CLK_*` hooks;
  `mkrev_psx.sh` and `probe_clk_psx.patch` for branch `de25-pll-probes`; `a1_modes.py`, 4.2's mode table;
  `a1_near50.py`, 4.4's numbers). V3: `probe/i2c/board-v3-20261209/`.
- Branch `de25-pin-scan` (`9b2a842`): `probe/pinscan/README.md`, `probe/pinscan/board-20261209/RESULT.md` and
  `raw.txt` (PINSCAN).
- Fit reports: `output_files/Template_DE25.fit.rpt` (this branch, 2026-12-08); `Probe_PLL_B_DE25.fit.rpt` and the
  census log, kept with the bench notes (`pll-probe/`); the `Probe_CLK_*` and `Probe_PLL_BA*` build logs, fit
  reports and timing summaries of runs 1-7, kept with the bench notes (`clk-probe/`).
- Branch `de25-pll-probes`, `docs/DE25-PLL-PROBES.md` (PROBES).
- Terasic DE25-Nano rev B resource package v1.0.0: the user manual (figs. 3-12, 3-13, 3-30; tables 3-6, 3-7, 3-12,
  3-13, 3-18, 3-25), GHRD and the FPGA demonstrations, the data sheets of the LIS2DW12, AMC6821, ADV7513, USB3320,
  KSZ9031 and Si5332.
- Skyworks Si5332 data sheet and reference manual (as SI).
- U-Boot's upstream `socfpga_agilex5.dtsi`; Buildroot_MiSTer `board/mister/de25nano/socfpga_agilex5_de25nano.dts` and
  `docs/de25-dts-rationale.md`.
- AX: MiSTer-DE25-Nano (ahmadexp/MiSTer-DE25-Nano), `mister-de25/SI5332B.md` at `4b2aef2` (2026-08-27): the three
  clock counts, the HPS-bus probes, the U24 pads and the bridge to GPIO 1 pins 1 and 2.
