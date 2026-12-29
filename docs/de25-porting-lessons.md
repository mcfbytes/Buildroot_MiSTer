# Porting a core to the DE25-Nano: what bit us, and how we found it

**Start here to port a core.** This page covers the order to read and do things in, the porting checklist, the traps
of Quartus Prime Pro, what differs on the board, and the debugging method. It was written from six ports made
between 2026-12-02 and 2026-12-21: NES, PSX, SNES, N64, Minimig (Amiga) and MemTest, moved from the DE10-Nano
(Cyclone V, Quartus 17.0.2) to the DE25-Nano (Agilex 5, Quartus Prime Pro 26.3).

**Status, 2026-12-28.** Every core below is an early test build. Section 6 lists the releases and what each has been
tested for. Since these six, 64 more cores were ported. They live in
[MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports) and are on the test card of 2026-12-26. All were
built with Quartus and met timing, and most were only seen to start (BOARD). The rows marked READ and most rows marked
SIM come from them. The Template repository only points here.

**Neighbours:** [the DE25 overview](de25-nano-overview.md) (the board and its boot chain),
[the framework's own documents](de25-framework-docs.md), and the documents in the table below.

## Start here: what to read, and in what order to work

A **core** is the FPGA image of one machine. The **framework** (`sys/` and `de25/` in Template_MiSTer, branch
`de25-framework`) is the part every core shares: the shell around the core, the link to the ARM side (the HPS), the
scaler, HDMI, sound and the memory ports. **Main** is the host program that draws the menu and loads cores. A port
copies the framework into the core's repository and adapts the core to it. Nothing in this Buildroot repository has
to change until the core is released.

| Step | Do | Read first |
|---|---|---|
| 1 | Learn what a core must provide, and what the shell gives it | [DE25.md, "What a core must do"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#what-a-core-must-do); [de25/README.md, "Porting a core"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/de25/README.md#4-porting-a-core) and ["Traps"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/de25/README.md#5-traps) |
| 2 | Set up Quartus Prime Pro 26.3 and build the unmodified Template once | [de25-quartus.md](de25-quartus.md); [de25/README.md, "Build"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/de25/README.md#64-build) |
| 3 | Load that image on the board, so the board, the flash and the loader are known to be good | [de25-core-loading.md](de25-core-loading.md); [de25-bench-methods.md, section 1](de25-bench-methods.md#1-rules-first) before any register read |
| 4 | Choose the clocks | [DE25_PLL.md, "For a porter"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md#6-for-a-porter); [DE25-VIDEO-INTERFACE.md, "Rules for core ports"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md#9-rules-for-core-ports); the reasons are in [de25-core-clocks.md](de25-core-clocks.md) |
| 5 | Choose where each memory goes: SDRAM, `DDRAM` or `DDRAM2` | [de25-memory-interfaces.md](de25-memory-interfaces.md) for the three paths; [de25-ddr-latency.md](de25-ddr-latency.md) before moving anything that waits for single reads; [de25-fabric-lpddr4.md](de25-fabric-lpddr4.md) for `DDRAM2` |
| 6 | Port the SDRAM controller and prove it with a tester, before the core | the [checklist](de25-psx-sdram-port.md#checklist-for-porting-a-mister-cores-sdram-controller-to-this-board) in de25-psx-sdram-port.md; section 3.1 here |
| 7 | Check the port with free tools before the first Quartus run | [de25-simulation.md](de25-simulation.md): which simulators work, benches that prove something, the checklist |
| 8 | Make the core compile, then read the reports before you trust the image | sections 1 and 2 here; [de25-synthesis-differences.md](de25-synthesis-differences.md) if the core has VHDL |
| 9 | Run it on the board. If the picture is black, follow section 4 | section 4 here; [de25-bench-methods.md](de25-bench-methods.md) |
| 10 | Release: image and manifest, a dated list of what was tested, the port in its repository, then a line in `package/de25-cores` | step 13 of the checklist; [de25-sdcard.md](de25-sdcard.md) |

Read when needed: [de25-fabric-interface.md](de25-fabric-interface.md) (the shell's registers and the ARM side's
rules), [de25-si5332-overview.md](de25-si5332-overview.md) (the clock chip behind `vsync_adjust=2`),
[de25-addon-sdram.md](de25-addon-sdram.md) (the DE10 SDRAM module on the GPIO header; no released core uses it).

Three decisions are cheap before the first line of RTL changes and expensive after it:

- **The clocks.** Four outputs per core PLL, one cascade per project, no run-time retune of a core clock.
- **The memories.** The board has two DDR memories: the HPS DDR (`DDRAM`), shared with Linux and the scaler, and the
  fabric LPDDR4 (`DDRAM2`), the core's own. With the plain port a single read costs more than twice what it costs on
  the DE10, on either. Work out the core's deadline for one read ([de25-ddr-latency.md](de25-ddr-latency.md)). N64 was
  first ported without this check, and the CPU of its first releases waited longer than the DE10's as a result.
- **The fit.** The device has 46,800 ALMs, and the shell and the link take 11.7K to 13.2K of them (section 3.4). SNES
  and PSX ship at 96 %.

Evidence marks: **BOARD** (seen on one DE25-Nano at room temperature), **COMPILE** (a Quartus report), **SIM** (a
bench), **READ** (found by reading source; nothing was run), **CALCULATED** (worked out from the figures named),
**NOT SHOWN** (none of these). Commits are short SHAs in the named repository: Template (Template_MiSTer), and the
mcfbytes forks NES_MiSTer, PSX_MiSTer, SNES_MiSTer, N64_MiSTer, Minimig-AGA_MiSTer and MemTest_MiSTer. A core named with
"its notes" is in MiSTer-de25-ports, `cores/<Core>/files/de25/NOTES.md`.

## Contents

1. [The porting checklist](#1-the-porting-checklist)
2. [Quartus Prime Pro against Quartus 17](#2-quartus-prime-pro-against-quartus-17)
3. [What differs on the board](#3-what-differs-on-the-board)
4. [The debugging method that worked](#4-the-debugging-method-that-worked)
5. [What the host must do](#5-what-the-host-must-do)
6. [The cores](#6-the-cores)

## In short

- **Most faults were silent.** Quartus Prime Pro built SNES without its coprocessors (undriven nets) and without the
  DSP-1 (a `std_logic` generic read as `'X'`), with no error. The build's own reports showed both. Read
  `<rev>.fwdref.txt`, the synthesis report's parameter tables and the ALM count of every first fit.
- **The board's SDRAM is stricter than the DE10's.** The 1.8 V IS42VM16320G refused two command sequences the
  DE10's 3.3 V modules accept: NES's one-clock tRCD and N64's write into a precharging bank. No clock phase fixes
  either. Check the controller's command timing against the datasheet before any phase sweep.
- **Prove the DE10 build unchanged at every edit.** Guard DE25 text under `MISTER_DE25`, keep the DE10 text under
  `ifndef`, and run the core's `de10_same` check. Where a rewrite must be unconditional, show that Quartus 17
  builds the same logic from it.
- **Assume nothing about memory at the start.** The SDRAM keeps the last core's data over a load, and a register that
  Quartus moved into a block RAM has no known start value (sections 2.12, 3.1).
- **On the board, read before guessing.** Shell status words, a debug word on the core's own overlay, one A/B
  build that moves one memory path, and `devmem` inside the DDR aperture found the N64 fault in one night.

## 1. The porting checklist

In order. Each step names where its rule is written and what went wrong when a port skipped it.

1. **Branch and ignore the build output.** Branch from the core's latest upstream release. Before the first build,
   add Quartus Prime Pro's directories to `.gitignore` (`/gen/ /dni/ /qdb/ /tmp-clearbox/ /.quartus-run/`). The NES
   port committed 191 generated files by accident (NES 1e995b4, removed in NES ae771a7).
2. **Import the framework.** Copy `sys/`, `de25/`, `docs/` and `tb/` from Template `de25-framework`. Keep the
   core's own files out of every later sync: `de25/core_mhz` (or `core_up`), `de25/files_de25.qip`,
   `de25/rtl/pll.sv` and `de25/sdc_disposition`. Run `de25/tools/fetch-baseline.sh` once per tree. The baseline is
   gitignored, so a fresh worktree needs it again. First check what the core itself had changed in `sys/`: the import
   removes it (section 2.14). Write the DE10 project's name in `de25/de10_revision`: `port-check.py` needs it. An
   import overwrites `de25/tools/fwdref16788.allow`, so put the core's own lines back.
3. **Write the revision.** Copy `Template_DE25.qpf` and `.qsf` as `<core>_DE25.*`
   ([DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#what-a-core-must-do), "The project"). Then:
   - Keep `VERILOG_INPUT_VERSION SYSTEMVERILOG_2005` (section 2.11).
   - Copy `VHDL_INPUT_VERSION` from the DE10 qsf. N64 and PSX set `VHDL_2008`; SNES and NES set none (section 2.10).
   - Leave `ALLOW_POWER_UP_DONT_CARE` off, as `Template_DE25.qsf` has it, even where the DE10 qsf turns it on (N64).
   - Carry every DE10 macro that changes behaviour. The Menu's DE25 qsf lacked `MENU_CORE=1`, so the scaler fetched
     1080p in 256-byte bursts: about 290 MB/s against the 498 MB/s it needs. The result was a bar at the right edge
     and shimmer (BOARD, Menu c993028).
   - A core that zeroes a RAM in a loop needs `VERILOG_CONSTANT_LOOP_LIMIT` (section 2.2).
   - Write `de25/files_de25.qip` flat. Quartus Prime Pro does not name a VHDL library after a qip, so give each
     file its `-library`, as N64's `mem` files have.
4. **Keep the `emu` port list the framework's.** Include `sys/emu_ports.vh`; `port-check.py` (b) compares a core
   that does not.
5. **Plan the clocks.** Follow route A ([DE25-VIDEO-INTERFACE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md#9-rules-for-core-ports)).
   Core clocks come from `CLK_50M` (pin BF23), which nothing trims. No core clock may come from `pll_pix`, V16 or
   anything the shell retunes.
   - List the DE10 PLL's outputs and every `pll_cfg` retune, then search counters with `de25/tools/pll-search.py`
     ([DE25_PLL.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md#6-for-a-porter)).
   - Up to four outputs that divide one VCO go in `de25/core_mhz`. A fifth output at the core's site fails the fit
     (Error 175006).
   - A clock that one PLL cannot reach within tens of ppm takes the project's one cascade: `de25/core_up` for core
     clocks (PSX) or `de25/vid_casc` for a video clock (N64).
   - A second fixed rate (PAL) is `de25/vid_alt_mhz` behind `de25_clkmux`; a third is `de25/vid_alt2_mhz` behind
     `de25_clkmux4`. A run-time retune that is a convenience (fast-forward, MemTest's frequency steps) is dropped
     and the core's notes say so.
   - Pass every `locked` through two flops into the domain that uses it. MemTest's first fit failed setup by
     2.973 ns on the raw path (MemTest a4aa6da); PSX does the same before its SDRAM init.
   - A core that switches between two complete clock sets (Minimig, PAL and NTSC) builds one PLL per set and selects
     between them, with memory traffic stopped during the switch.
   - State each clock as wanted, made and ppm in the commit (section 3.3 lists ours).
6. **Place every PLL** ([DE25_PLL.md, "The sites"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md#11-the-sites)):
   - Give each IOPLL a `set_location_assignment`. Never use bank 3A: PSX's unassigned PAL PLL landed there and
     changed the HPS IO hash (COMPILE).
   - A PLL at an HVIO site takes `PLL_REFCLK` and `PLL_REFRST`, never `CLK_50M`. On `CLK_50M`, PSX's video PLL never
     locked and ran free near 20 MHz, and the core ran at 37 % speed (BOARD, Template 01aaf07).
   - Both ends of a cascade sit at IO96B sites.
   - Clock gates are scarce: `IOPLL_X121_Y6_N846` and `IOPLL_X106_Y2_N346` share one (Error 175001).
   - A PLL beside the SDRAM pads moved their timing. NES and SNES keep `pll_ddr` at `IOPLL_X121_Y6_N846`, because
     at the Template's `IOPLL_X121_Y31_N846` the SDRAM output pads came out 0.08 to 0.28 ns later (COMPILE, NES
     b3526aa).
7. **Replace the RAMs.** Cyclone V megafunctions have no Agilex 5 model, and the family has no true dual-port RAM on
   two clocks. Each port wrote a `*_ram_a5` form per instance shape. Each form is benched against Intel's
   `altera_mf` models and checked by a script that maps every instance to a form (PSX 731c320, SNES 5137246,
   N64 b9226d8). Shapes that needed a design of their own:
   - **N64's CPU data cache** writes on `clk_2x` and reads and writes on `clk_93`. A phase-indexed write relay
     carries the fill writes into a single-clock RAM (N64 6d6c780). That relay was the one new cross-clock path,
     and fit 3's timing failure (section 3.4).
   - **Old data on a true dual-port M20K** is refused (messages 16338, 23309, 23865). SNES builds it as late writes
     with forwarding (`snes_a5_tdp`, `OLD=1`).
   - **A byte-enabled true dual-port, or one with a live clock enable**, is not inferred (Info 276007). PSX's first
     synthesis built 8 RAMs as about 37K ALUTs of registers (PSX 731c320).
   - More shapes, and what each becomes, are in section 2.15.
8. **Port the SDRAM controller** ([DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#what-stays-the-same),
   "SDRAM"; Buildroot's [checklist](de25-psx-sdram-port.md#checklist-for-porting-a-mister-cores-sdram-controller-to-this-board)).
   - `altddio_out` becomes the `de25_sdram_clk` forwarder, with the phase as `F@Pps` in `core_mhz`.
   - `SDRAM_DQ` becomes a wire driven by an output register and an enable register: Quartus Prime Pro refuses the
     `inout reg` (PSX 1abe287).
   - Never leave the SDRAM ports floating (`'Z`). `~'Z` resolves to 0, so `SDRAM_nCS2` is stuck low (Template
     fa8967e).
   - Then section 3.1: count tRCD, check the precharge rules, check how a request crosses into the controller's
     clock, recalculate the refresh interval, check the start-up sequence, and sweep the phase with the core's own
     controller.
9. **Place the DDR traffic.** `DDRAM` is the HPS DDR, behind the one F2SDRAM port, which the scaler shares and has
   priority on ([DE25.md, "DDR and the framebuffer"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#ddr-and-the-framebuffer)).
   - A core with heavy DDR traffic moves it to `DDRAM2`, the fabric-side LPDDR4
     ([DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#a-second-ddr-port-ddram2-the-fabric-side-lpddr4)).
   - Both are slow for single reads: 457 ns for 32 bytes on the HPS DDR and 409 ns on the fabric LPDDR4 with the plain
     port, against 172 ns on the DE10 (BOARD). The framework has an optional faster port, `ddr_ll`, off by default.
     N64, PSX, Minimig, 3DO, CDi and X68000 use it on `DDRAM2` since their releases of 2026-12-25
     ([de25-ddr-latency.md](de25-ddr-latency.md)).
   - `de25_ddram_split` keeps every region the host writes or reads in `DDRAM`: savestate slots, ROM fastload, IPL.
     PSX moved its video RAM and N64 its RDRAM.
   - A core whose host upload must land while `DDRAM2` still calibrates sets `MISTER_DE25_DDRAM2_SELF_HOLD` and
     holds its own memory users until calibration ends. Minimig does, or its Kickstart upload is lost (SIM, Minimig
     `de25/NOTES.md`).
   - Read every DDR client for the faults in [de25-memory-interfaces.md](de25-memory-interfaces.md#7-rules-for-a-ddr-client):
     savestate units and picture rotation were written for a port that is seldom busy.
   - N64 also queues port-A writes in a 1024-entry FIFO, so a held write never holds `DDRAM2` (N64 8d112c0).
10. **Edit the shared text under guards.** Move initial values out of `always` blocks (Warning 16754) and declare
    nets before their first use (section 2.5). Put the DE25 text under `` `ifdef MISTER_DE25 `` and keep the DE10
    text under `` `ifndef ``, then run the core's `de10_same` check (section 2.13).
11. **Run the gates** ([de25/README.md, "Build"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/de25/README.md#64-build)). `de25/tools/build.sh` stops on most
    of these:
    - Before the compile: `port-check.py --pre` (SDC disposition, DE10 macros, `emu` ports, PLL paths) and
      `lint-a5.sh --strict`.
    - After ipgen: every PLL reads "Able to implement PLL with user settings".
    - Reports step:
      - any Warning 16788 not listed in `de25/tools/fwdref16788.allow` fails the build;
      - `<rev>.powerup.txt` lists the initial values synthesis ignored;
      - `<rev>.addrreg.txt` lists block RAMs that took in their read pointer. It stops nothing: read it (section 2.12);
      - `port-check.py --post` checks the SDC patterns and placed PLLs;
      - `lint-a5.sh` checks (P) sites, (T) the `HDMI_TX_CLK` phase and (U) the video PLL inputs.
    - The HPS IO hash is parsed from the image and must be `DF9589F2…` at `0x6A374`; any other value means a pin or
      PLL moved, and the build stops. (Before the framework of 2026-12-24 it stopped only when `DE25_EXPECT_HPS_IO_HASH`
      was set.)
    - Failed timing does not stop the build: it exits 3, from every `--from` step. Read the timing summary yourself.
    - Run at most two DE25 builds on one machine (`DE25_BUILD_SLOTS`, default 2). More than that once exhausted
      the build host's memory.
12. **Read the first fit before the board.** Compare the ALM count with the estimate. SNES fit 1 used 26,263 ALMs
    (56 %) against an estimate near 40,300: every coprocessor had been swept (section 2.5). Read the parameter
    table of each VHDL entity instantiated from Verilog (section 2.6). Then look for what Quartus only warns about:
    - the RAM summary: no RAM built from registers, and every ROM with contents;
    - the PLL table: the frequency that was made, not the one asked for;
    - the SDC messages: no pattern that matched nothing, no clock without a constraint (section 2.9);
    - the pin table: input, output and output-enable registers in the I/O cell for all 16 `SDRAM_DQ` pins.
13. **Ship.** The image and its manifest go to `_Console/<CORE>_YYYYMMDD.rbf` and `.json` on the card (`_Computer` or
    `_Utility` where that fits), with one base name. The manifest's `rbf` field names the image. Publish them as a
    GitHub pre-release, in the core's own fork or in
    [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports). That repository keeps a port as patches and
    new files against one upstream commit, and `./port check` rebuilds and compares every tree. Then add one line to
    `DE25_CORES_LIST` in `package/de25-cores/de25-cores.mk` and the files' hashes to `de25-cores.hash`
    ([de25-sdcard.md](de25-sdcard.md)). The package checks the HPS IO hash of every image. The core's README, or its
    `de25/NOTES.md`, gets a DE25 section: clocks with ppm, memory, what is missing against the DE10, and board runs
    with dates.

## 2. Quartus Prime Pro against Quartus 17

Each trap below built on Quartus 17 and failed, or built different logic, on Quartus Prime Pro 26.3.

| # | Trap | ID | Seen in |
|---|---|---|---|
| 2.1 | `output reg` driven by a port; procedural assignment to a net | Error 13458; 13386 | SNES, Template, NES |
| 2.2 | loop over 5,000 iterations | Error 13356 | SNES, PSX |
| 2.3 | `case` without `others` | Error 13630 | SNES, NES |
| 2.4 | unequal widths in VHDL `and`/`or` | Error 13825 | SNES (twice) |
| 2.5 | a net used before its declaration | Warnings 16746, 16788, 16749 | SNES, PSX, NES, Template |
| 2.6 | a Verilog value for a VHDL `std_logic` generic | none (parameter table shows `X`) | SNES, N64 |
| 2.7 | sliced or converted formals in a port map | Error 17821 | N64 |
| 2.8 | an IOPLL whose outputs are all unused | Error 19252 | N64 |
| 2.9 | SDC and PLL-path patterns | `port-check.py` | N64 |
| 2.10 | VHDL input version | none | (rule) |
| 2.11 | Verilog input version | Error 16959 | Template |
| 2.12 | the rest, in one table | various | all |
| 2.12 | a negative decimal constant; a RAM that takes in its read pointer | none; Warning 20223 | Mega Drive, CDi (BOARD) |
| 2.14 | a framework import that removes a core's own change in `sys/` | none | several new ports (READ) |
| 2.15 | RAM shapes Agilex 5 does not have | Info 276007 and others | PSX, SNES, N64, new ports |
| 2.16 | an index that runs past the end of an array of structures | none | 32X (BOARD) |

### 2.1 `output reg` driven by a port (13458)

```verilog
module main(output reg [63:0] SNI_JOY, ...);   // SNES rtl/main.v
  sni sni(.sni_joy(SNI_JOY), ...);             // only a port drives it
```

Quartus Prime Pro refuses a `reg` that only a submodule port drives. The fix makes it a plain `output` under
`MISTER_DE25` (SNES 467041f; guarded in SNES bd61e96 after `snes_de10_same` caught the unguarded first form). The
mirror case, a net assigned in an `always` block, is Error 13386. It was found in Template `sys/ddr_svc.sv`
(`ram_bcnt`, Template 57cea17) and in NES's `ppu.sv`, `video.sv` and mappers (NES 1e995b4). The fix is
`output reg`, or `logic` in SystemVerilog. **DE10 proof:** guarded, and `de10_same` passes.

### 2.2 Loops over 5,000 iterations (13356)

SNES's `snes_ram_a5` zeroes its array in an `initial` loop of `2**AW` iterations. Quartus Prime Pro stops at 5,000.
The fix is `set_global_assignment -name VERILOG_CONSTANT_LOOP_LIMIT 2000000` in the DE25 qsf (SNES 467041f), as PSX
already had. **DE10 proof:** a DE25 qsf line; the DE10 never reads it.

### 2.3 `case` without `others` (13630)

```vhdl
case HVIRQ_EN is              -- 2 bits; SNES rtl/CPU.vhd:568
  when "00" => ...; when "01" => ...; when "10" => ...;
  when "11" => ...;           -- Pro: 'Others' clause is needed
end case;
```

std_logic has nine values, so `"00"` to `"11"` do not cover the type. The fix turns the last arm into
`when others =>` (SNES 074a442, `rtl/CPU.vhd:572`). NES's VM2413 needed `when others => null;` in five places
(NES 1e995b4). **DE10 proof:** the edit is unconditional. `"11"` is the only synthesisable value left, so the logic
is the same. No Quartus 17 build of the edited SNES has run (section 2.13).

### 2.4 Unequal widths in VHDL `and` and `or` (13825)

```vhdl
ROM_ADDR <= CART_ADDR and ROM_MASK(22 downto 0);       -- 22 bits and 23: SNES CX4Map.vhd:137
DATA_RAM_ADDR_A or x"40"                               -- 11 bits or 8: SNES DSPn.vhd:513
```

Quartus 17 accepts both. What it builds was read from a test entity synthesised by Quartus 17.0.2:

- For the `and`, it pairs the bits from the right, leaves the mask's bit 22 unused and ties the result's bit 22
  to 0 (Warning 13410).
- For the `or`, it zero-extends the literal.

Each fix writes exactly that: `'0' & (CART_ADDR and ROM_MASK(21 downto 0))` (SNES 074a442) and
`DATA_RAM_ADDR_A or ("000" & x"40")` (SNES 7ed91c4). The DSPn line was only reached once the DSP-1 was built
(section 2.6), so the trap surfaced one fit later than its neighbours. N64 had none: a Verilator `-Wall` pass and a
width scan of its VHDL found nothing (N64 `de25/ROUTEA-NOTES.md`, "Fit 1"). **DE10 proof:** a Quartus 17
synthesis of the original expression in a test entity, compared with the rewrite.

### 2.5 Forward references (16746, 16788)

```verilog
hps_io hps_io(.status_in(cart_download ? ... : ...), ...);    // used here
...
wire cart_download = ioctl_download & (...);                  // declared later: SNES.sv
```

Quartus Prime Pro made an implicit net at the first use and dropped the later declaration's assignment. The net
was constant 0 ("undriven net set to default value 0", 75,054 objects swept). ROM loads then never reset the core
or set the cart type, and every coprocessor was optimised away: SNES fit 1 used 26,263 ALMs, 56 %. Inside
`generate` blocks the effect differs: each block got a net of its own. SNES's six GSU and CX4 savestate nets were
never written back, and a CX4 save would have waited for ever. The fix declares each net above its first use under
`MISTER_DE25`, with the DE10 text under `ifndef` (SNES 5a30229).

Not every forward reference breaks. N64 has 15 at module scope that Pro resolved with Warning 16749. The one that
matters is **16788, a net with no driver**. Since Template c389bd2, `build.sh` fails on any 16788 not listed in
`de25/tools/fwdref16788.allow`. The list is keyed by file basename and net name, and each line carries the reason it
is harmless; N64 lists three nets upstream never drives (N64 8c592fe). **DE10 proof:** guarded, and `de10_same`
passes.

**16788 does not name every such net.** In a core where one declaration held two debug indexes that nobody drives, the report named
only the first. The next build, with that one repaired, named the second (COMPILE, 2026-12-29). Look at the neighbours before building again.

**A register with only an initial value** also gives 16788. Upstream may leave one on purpose, for a feature that one variant of
the core lacks: `generate if (MODEL==0) initial zoom = 0;`, with the only write in a state that this variant never reaches
(JTFRAME's `s16`). The message names a single bit of the net (`zoom[14]`). Check each use against the constant 0, and check the
synthesis report's "Registers Removed" table: what the net feeds should be "Stuck at GND". Then give it a driver under
`MISTER_DE25` (`if (MODEL==0) zoom <= 0;`) rather than an entry in `fwdref16788.allow`, so a real missing driver is still caught.

### 2.6 `std_logic` generics set from Verilog (no error)

```verilog
DSP_LHRomMap #(.USE_DSPn(1'b1)) ...      // VHDL: generic (USE_DSPn : std_logic := '1')
```

Quartus Prime Pro converts a Verilog value given to a VHDL `std_logic` generic by enumeration position: `'U'` 0,
`'X'` 1, `'0'` 2, `'1'` 3. So `1'b1` arrives as `'X'`. The synthesis report's parameter table says
`USE_DSPn ; X`. `DSPn_BLOCK` was not generated, and Super Mario Kart hung on its first screen (BOARD, SNES fit 3).
A three-instance Pro test design confirmed the mapping: `1'b1` gives `'X'`, `P ? 3 : 2` gives `'1'` or `'0'`, and
the default gives `'1'`. The fix passes `USE_DSPn ? 3 : 2` under `MISTER_DE25` (SNES 85c3afd, `rtl/main.v:391`).

N64 had two such generics, `use2Xclock` and `DE25_ERRBITS`, both set to `1'b1`. Both became `3` before any build
used them (N64 79a99f4, `N64.sv:776`). A VHDL `boolean` generic is safe: `1'b0` and `1'b1` are its positions
for false and true. A Verilog *string* for a boolean is Error 13832 (Template 2d2fdfe, ascal's generics). **Find
them** by grepping each VHDL entity instantiated from Verilog for `std_logic` generics, then reading the parameter
table after the first synthesis. **DE10 proof:** guarded. The upstream form (an integer generic) has not been built
on Quartus 17.

### 2.7 Sliced or converted formals (17821)

```vhdl
port map (..., unsigned(data_out(35 downto 27)) => corrected_color_TEXSELECT(3), ...);   -- N64 RDP_pipeline.vhd
```

The message reads "port 'data_out' of width 36 cannot connect to actual of width 9". The fix gives each
`Shiftreg` output a whole `std_logic_vector` signal, then slices and converts it in concurrent assignments
(N64 4f0e4e9, `rtl/RDP_pipeline.vhd:443-455`). **DE10 proof:** the edit is unconditional and builds the same
hardware. The Quartus 17 compile of the N64 port is still owed.

### 2.8 An IOPLL with no outputs (19252)

N64's video selector took `{0, status[79]}` until the T20 merge widened it. Synthesis removed the selector's MPAL
input as constant, which left the MPAL PLL's only output unused, and the fitter refused the PLL: "None of the output
clocks of IOPLL ... are connected". The fix builds the PLL only under `N64_DE25_MPAL`, which the qsf sets once the
select can reach it (N64 1c9d8da, then 3861e03). Any PLL fed by a select that is constant in one build variant needs
the same guard.

### 2.9 SDC and PLL-path patterns (`port-check.py`)

`port-check.py --post` fails a literal `get_clocks` pattern in a core SDC that matches no clock in the timing
report. IOPLL clocks are named differently from Cyclone V PLL clocks, so most DE10 patterns fail. A clock that
exists only in one variant is named through a variable, as N64 did for MPAL's clock until T20 (N64 a234c16).
Brackets in SDC patterns are literal: `out_clk[0]` names a bus index, not a set (Template a85833f). Every DE10
`SDC_FILE` needs a line in `de25/sdc_disposition` (`ported as` or `dropped` with a reason). Every PLL location
target must resolve through the source hierarchy to an IOPLL instance and appear in the fit's PLL usage table
(Template 18b197e).

Four more ways to lose a constraint without an error:

- **Entity prefixes.** Patterns such as `*fx68k:*|Ir[*]` name nothing in Quartus Prime Pro, which has no `entity:` part in
  a name. Minimig and two new ports rewrote them by instance name. An unmatched multicycle makes the path stricter; an
  unmatched false path or clock group leaves two unrelated clocks timed against each other. An unmatched `set_max_delay`
  bounds nothing.
- **An SDC file or a macro named only in the DE10 `.qsf`.** It is not in `files.qip`, so a port that copies the qip
  misses it (READ).
- **A clock made by a register.** Without `create_generated_clock` its paths are not analysed. Look for clocks without a
  constraint in the timing report.
- **Clock groups made too early.** The framework's SDC makes its groups before the core's SDC runs, so a clock the core's
  SDC creates is in none of them (READ). Put it in a group in the core's own SDC.

### 2.10 `VHDL_2008` against `VHDL_1993`

No port failed on this, so it is a rule rather than an incident. Keep the DE10 qsf's `VHDL_INPUT_VERSION`.
N64 and PSX set it (N64 uses VHDL-2008 literals such as `32x"0"` in `RDP_pipeline.vhd`); SNES and NES set none,
and both built and ran without it. Changing it changes what some constructs mean, so the DE10 setting is the one
the core was tested with. In VHDL-2008 `release` is a reserved word, so a VHDL-93 core that uses it as a name does not
even compile in that version.

### 2.11 `SYSTEMVERILOG_2005` (16959)

Quartus Prime Pro reads `.v` files strictly as Verilog-2001, which has no `[N]` array ranges (Error 16959). The
shared `sys/` text uses them, so `Template_DE25.qsf` sets `VERILOG_INPUT_VERSION SYSTEMVERILOG_2005` (Template
57cea17), and every DE25 qsf keeps it. A related NES fix: Pro does not carry a package `import` from an earlier
file, so every file that uses `SSREG_*` names imports `regs_savestates` itself (NES 1e995b4).

### 2.12 The rest

| Trap | ID | Fix | Where |
|---|---|---|---|
| initial value inside an `always` block, re-applied every clock | Warning 16754 | declare at module scope under `MISTER_DE25` | [DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#what-a-core-must-do), "Initial values"; every port |
| `ramstyle "M10K"` | Error 272006 | `"M20K"` under `MISTER_DE25` | Template d48f890; N64 `RSP_divtable` |
| the clock gate's `IP_FILE` in a qip; every later line dropped | Error 125091 | `IP_FILE` in the qsf | Template ac8af4a |
| a generate-scoped net read outside its block | Error 13406 | a module-scope net | Template a35c7fa (`video_mixer`) |
| a Verilog string for a VHDL boolean generic | Error 13832 | `1'b0`/`1'b1` | Template 2d2fdfe |
| a fifth output at the core PLL's site | Error 175006 | a second PLL | [DE25_PLL.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md#1-the-hardware-difference) |
| no clock-gate site left | Error 175001 | move a PLL or drop a gate | [DE25_PLL.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md#11-the-sites) |
| byte-enabled TDP RAM, TDP with a clock enable | Info 276007 | lane or split forms | PSX 731c320 |
| old-data mixed-port read on a TDP M20K | 16338, 23309, 23865 | late writes with forwarding | SNES 5137246 |
| a clock enable on the `SDRAM_DQ` output register, packed into the I/O cell | periphery placement error | load the register every clock | Minimig 628e1c6 |
| an I/O cell whose data register has a clock enable and whose output-enable register has none: one cell has **one** clock enable for both | Error 14996, with 24403 and 24404 naming the two registers on `ENA[0]` | a data register for the pin alone, loaded every clock with the same next value (`preserve`, `dont_merge`), and `AUTO_CLOCK_ENABLE_RECOGNITION OFF` as an attribute on each register of the cell. The setting as an instance line in the `.qsf` did not reach the duplicated registers, and on the output enable alone it was not enough | Steel Force 929555c |
| `` `default_nettype none`` in a file whose ports name no net type (`input clk`) | Error 17440 on each port | leave the line out under `MISTER_DE25`. Look through all files first: `hiscore.sv` has it in several cores | ThunderJaws b204f5e, Daikaiju 349bd81 |
| fast output or output-enable registers on `SDRAM_DQ` in a small tester | fitter Internal Error, `u2b2_re_network_tracer.cpp` | drop those two assignments in the tester | Minimig 06ac3cf |
| a synchronous clear on a register that goes into an SDRAM I/O cell (`dq_oe <= 0` in a reset branch, for example) | the same fitter Internal Error | `ALLOW_SYNCH_CTRL_USAGE OFF` for the controller's instance: the clear stays in logic, the cycle is the same | FM-7, Acorn Electron, Suna 8-bit (COMPILE, 2026-12-29: the only change to the netlist between a crash and a full fit) |
| `inout reg` on `SDRAM_DQ` | refused | output and enable registers | PSX 1abe287 |
| `~'Z` on a floating SDRAM port | Warning 13410 | drive the ports | Template fa8967e |
| an initial value inside an `always` block on a variable of a **typedef'd** type (`state_t state = IDLE;`), or on a static variable of a task or function | the framework's lint does not see it; Warning 16754 after synthesis | move it to module scope, and search by hand | two new ports, READ |
| a name used early that reaches an instance through `.*` | the lint does not see it | slang ([de25-simulation.md](de25-simulation.md)) | READ |
| two drivers on a net: `assign ADC_BUS = 'Z;` beside the module that drives it, SDRAM pins assigned in two places | not shown in Pro | one driver under `MISTER_DE25`. **Which driver Quartus 17 keeps is open** where the two differ: build that line alone in Quartus 17 first | several new ports, READ |
| `always begin` with no event | not shown | `always @(*)` | READ |
| `u1 : work.x` without `entity` | not shown that Pro refuses it; the language does not allow it | `u1 : entity work.x` | several new ports, READ |
| `$readmem` with a bare file name | Info 25395 names each file it reads | none needed if the file lies beside the source file: Pro finds it there, and also from the project directory. For any other place add a `SEARCH_PATH`. Then look for the file in the RAM summary | Minimig's `fx68k` (COMPILE) |
| a frequency the PLL cannot make | none that stops the build: it makes the nearest | read the PLL table | the framework's PLL guide |
| `array (ENUM'range)` over an enumeration | refused | `array (ENUM)` | NES 1e995b4 |
| an integer that can be negative given to a `NATURAL` operand | none: Pro drops the sign bit | vector arithmetic | PSX 6fa3daa; [de25-synthesis-differences.md](de25-synthesis-differences.md) |
| a negative decimal number in a parameter or constant (`-1.98 * 24'h200000`) | none, or an internal error: Pro loses low bits | make the number positive before the conversion, as `sys/iir_filter.v` does. `lint-a5.sh` (R) refuses such a number | a loud hiss in the Mega Drive (BOARD); [de25-synthesis-differences.md](de25-synthesis-differences.md#negative-decimal-numbers) |
| a register that only addresses a block RAM: Pro moves it into the RAM, and its value at the start is then unknown | Warnings 20223, 276020 | a reset, or `(* ramstyle = "logic" *)` on the array. The simulation of the text cannot show it; `<rev>.addrreg.txt` marks such a RAM as HELD | CDi: no picture from a disc in its first build (its notes) |
| an array read without a clock, declared inside a `generate` loop | Warnings 24257, 24136: built from registers | put the array in a module of its own | SuperCassetteVision, 3DO, Apple IIgs (their notes) |
| one variable assigned with `=` and `<=` in one `always` block | Error 13361 | a second variable for the new value; do not only change the `=` | the framework's lint (E), measured on small modules |
| an assignment above an asynchronous reset's test; a net named `NULL` | Errors 13224, 25542 | move it; rename it | the same |

The row about `NATURAL` operands is silent, like 2.5 and 2.6: Pro builds *different logic* from text both tools accept.
On PSX it skipped
polygon scanlines that start left of x = 0 (Symphony of the Night's save room) and halved the lightgun's range
(BOARD).

### 2.13 How the DE10 build was shown unchanged

Four methods, strongest first:

1. **Guard and compare tokens.** DE25 text goes under `` `ifdef MISTER_DE25 ``, with the DE10 text under
   `` `ifndef ``. The core's `de10_same` script (from Template `tb/de25/de10_same.sh`) preprocesses every file the
   DE10 build reads under every macro set, and compares the token stream with the upstream base.
   - Last runs: SNES 39 checks with 0 deltas, N64 223 checks with 69 allowlisted deltas, PSX 357 checks.
   - It caught SNES's unguarded `SNI_JOY` edit (SNES bd61e96).
   - Run it on a clean tree. The build's prep step rewrites the gitignored `build_id.v`, which then fails the
     comparison (Template d48f890, d9e3de8).
2. **Synthesise the one expression on both tools.** For an unconditional rewrite, synthesise the old line on
   Quartus 17 and the new line on both tools, then compare the netlists over every input (PSX 6fa3daa's `fixchk.py`;
   SNES 074a442 and 7ed91c4 with a test entity).
3. **Bench the DE25 form against the DE10 form** in lockstep. Examples: each SDRAM controller's every pin over
   300,000 to 1,000,000 requests (PSX 1abe287, SNES d22e43c), and each RAM form against Intel's models.
   **Section 3.1 shows the limit:** lockstep with the DE10 text reproduces the DE10's own datasheet violations.
4. **Argue same hardware.** This is the weakest method, used for `RDP_pipeline`'s formals and SNES's
   `when others`. N64 at T20 (83ab517) compiles on Quartus 17 (theypsilon/quartus-lite-c5:17.0.2, 2026-12-19; a
   compile, not a board run). Minimig went further: its Quartus 17 image is byte-identical to one built from the
   upstream base (Minimig `de25/NOTES.md`, 2026-12-21). NOT SHOWN: a Quartus 17 compile of the SNES port as it ships; NES's legality edits are
   unguarded and not built on Quartus 17 either.

### 2.14 What a framework import can replace

Some cores carry a changed file in `sys/`. The import puts the framework's file in its place, without a message. Seen by
comparing the cores' `sys/` with the Template's history (READ, nothing was built):

| Core | What its own `sys/` had | What is lost without it |
|---|---|---|
| Apple-IIgs | `hps_io.sv` reports more than 7 disk slots | the mount of an eighth image arrives as the first slot's, so a write could go to the wrong image. In the framework since 2026-12-24 |
| C128 | an extra clock port in `emu_ports.vh` and `sys_top.v` | the DE10 build |
| Vectrex | a clock pattern in `sys_top.sdc` | a constraint |
| MSX | a register for timing in the scaler | timing margin |

How to check: for each file in the core's `sys/`, look for the same text in the history of the Template's `sys/`, line ends
ignored. A file that is in no version of the Template is the core's own. Read its difference before the import, and carry
it over under a guard. The DE10 build of the port also gets the newer `sys/`, so it needs a Quartus 17 build and a board
check of its own.

### 2.15 RAM shapes

| On the DE10 | On Agilex 5 | Do |
|---|---|---|
| two write ports on two clocks | does not exist | two one-way RAMs, or bring both ports onto one clock |
| byte enables on a true dual-port | built from registers (276007) | one RAM per byte lane |
| a live clock enable on a true dual-port | built from registers (276007) | let the RAM run, and hold its output in a register outside |
| a true dual-port whose one port never writes | built as two copies, so twice the M20K (COMPILE, SNES object RAM) | count it in the estimate |
| a two-port RAM where one port's address has a bit that is always 0, or both ports share address nets | can become registers (276012, "too many ports") | `preserve_syn_only` on the delayed write address; see below |
| read without a clock | not an M20K | give it the next address one clock early, with a bypass for a write to that address |
| old data on a read during a write | refused on a true dual-port | late writes with forwarding |
| a depth that is not a power of two | `a5_dpram_difclk` rounds it up | check reads past the end |

**A RAM can turn into registers and the build still passes.** `Info (276012): RAM logic "..." is uninferred due to too
many ports` is only an Info. In JTFRAME's shared two-port RAM it hit 5 of 72 builds (COMPILE, 2026-12-29): `outrun`, `shanon`
(Super Hang-On), `dd2` and `ddrbl` passed with 3,600 to 7,500 ALMs too many, and `twin16` needed 130,000 LUTs and did not fit.
The other cores inferred the same module.

The cause is the instance, not the module: one port had an address such as `{1'b0, cpu_addr}`. With late writes and
forwarding, the write address is a register that starts at 0. A bit that is always 0 makes it a constant. The write and the
read address then probably share a net, and Quartus no longer finds the four separate addresses of a quad-port block (this
step is inferred from which cases fail). A bit that is always 1 did no harm, and neither did a write enable tied to 0.

- Do: `(* preserve_syn_only *)` on the delayed write address registers. It cost no logic in RAMs that inferred before.
- If both ports have the same bit at 0, or share address nets, that is not enough: put `(* keep *)` on one port's read address
  (one LUT for each bit), or make the RAM smaller if half of it is never used.
- Look: search every synthesis report for 276007, 276009 and 276012, also when the build passes. One RAM instance with
  thousands of ALUTs or registers in "Resource Utilization by Entity" is the same sign.
- Better, let the build stop: a `POST_MODULE_SCRIPT_FILE` that reads `<rev>.syn.rpt` after `quartus_syn` and ends with
  `qexit -error` stops the flow before the fit.
- To find such a cause: one small design with an instance for each suspected case, synthesis only. It takes one to four minutes.

`de25/rtl/ram_a5.vhd` and `ram_a5.sv` replace MiSTer's `rtl/dpram.vhd` wrappers by name. A core whose RAMs are written
another way needs forms of its own.

### 2.16 An index past the end: `ITEMS[pos + 1]` (no message)

```verilog
wire [16:0] next = FIFO.ITEMS[FIFO.RD_POS + 1].ADDR;   // ITEMS has 4 entries, RD_POS 2 bits: 32X, the Mega Drive VDP
```

An unsized `1` makes the index 32 bits wide, so after entry 3 it is 4, not 0. The DE10's picture is right, as if the index
wrapped. Quartus Prime Pro 26.3 gave zeros for entry 4, with no message: every fourth word of a full queue was lost, and Doom's
menu had gaps. Doom is clean on the board with the fix. Read in the netlist of a small test design (2026-12-28):

| The array | What Pro builds for the index after the last |
|---|---|
| elements are structures, packed or not | **zeros**: a synchronous clear on `RD_POS == 3` |
| elements are plain vectors | wraps to entry 0 |

Do not rely on either. Give the index its width: `wire [1:0] np = FIFO.RD_POS + 2'd1;`, under `MISTER_DE25`. Search a core for
`[x + 1]` and `[x - 1]` where `x` is a signal, not a loop variable. The released cores' Verilog was searched on 2026-12-28:
none has the fault, and Pokémon Mini's port already had the fix.

**Start values, for comparison:** a VHDL signal's bit that nothing drives keeps the value in its declaration, also in Pro (netlist, same
day). Warning 16788 still names it. Only a Verilog net without a driver reads 0 (2.5).

## 3. What differs on the board

### 3.1 SDRAM

The board's SDRAM is two IS42VM16320G (1.8 V, 64 MB each) wired as MiSTer's 128 MB module
([DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#what-stays-the-same), "SDRAM").

| Core | What failed or was changed | Fix | Evidence |
|---|---|---|---|
| NES | READ one clock after ACTIVE (11.6 ns at 85.9 MHz; the part wants about 18 ns). Corrupt at every phase from 90 to 225 degrees | tRCD 2 clocks; `SDRAM_CLK` 208 degrees (6747 ps); save channel gated clear of the PPU/CPU slots; requests registered one clock (NES 9e1a5cd, a7eee75, 70de53a) | BOARD, NES-controller tester 2026-12-07; DE10 builds keep 1 clock |
| PSX | a request that met a busy controller was kept only when a one-cycle pulse met `clk3xIndex`; on the DE25's PLL they never met, so the first BIOS fetch was lost (black screen) | the request taken by its edge in the DE10's cycle and latched; CL2 at the DE10's 4/5/2-cycle cost (PSX 1abe287) | BOARD; 9.84 ns at CL2 is under the part's 10 ns rating, and MemTest at that setting ran 131 passes |
| SNES | nothing: the DE10's controller already has tRCD 2 and CL2 | 6747 ps | BOARD, SNES-controller tester clean at 180, 208 and 225 degrees, 2026-12-18 |
| N64 | each 32-bit write is two WRITEs to one bank, the first with A10 (auto precharge), so the second lands in a precharging bank. The DE10's modules take it; this chip drops it, and every high half stayed stale | under `MISTER_DE25` no A10 on the first beat, one idle clock more after the second (N64 23a8759, `rtl/sdram.sv:297-316`) | BOARD, 2026-12-19: SM64 and MK64 play |

The limits to check a controller against, for the IS42VM16320G-6 (from its data sheet):

| Limit | ns | | Limit | ns |
|---|---|---|---|---|
| tRCD, ACTIVE to READ or WRITE | 18 | | tRRD, ACTIVE to ACTIVE, other bank | 12 |
| tRP, precharge | 18 | | tWR, last write data to precharge | 15 |
| tRAS, ACTIVE to PRECHARGE | 42 | | tDAL, last write data to the next ACTIVE | 30 |
| tRC, ACTIVE to ACTIVE, same bank | 60 | | tCK at CL2 / CL3 | 10 / 6 |
| tRFC, refresh to the next command | 80 | | tAC at CL2 / CL3 (tOH 2.5) | 8 / 5.5 |

What generalises:

- **Count the command timing before sweeping a phase.** Check ACTIVE to READ/WRITE (tRCD), and READ or WRITE to a
  bank with auto precharge pending. A lost command shows as a whole wrong word or half-word. A phase at a window
  edge corrupts bits or a byte lane.
- **Bench against the datasheet, not the DE10 text.** N64's DE10 controller writes into its own precharge about
  54,000 times in a 200,000-request run. A lockstep bench passed it. `tb/de25/n64_sdram.sh` now checks a chip model's
  tRCD and precharge rules, with planted faults for each half of the fix.
- **Sweep with the core's own controller under the core's traffic.** A MemTest tester wraps the controller verbatim
  (MemTest branches `de25-memtest-nesctl`, `-snesctl`, `-n64ctl`). One build per phase, three minutes or more each.
  MemTest's own controller passing proves nothing about another controller's command timing.
- **Measured clean windows** (BOARD, CL2):

  | Controller | Clock | Clean | Failed |
  |---|---|---|---|
  | MemTest | 85.909 MHz | 135, 180, 208, 225 degrees | 90 degrees at once |
  | NES, tRCD 2 | 85.909 MHz | 180, 208, 225 degrees | tRCD 1: all of 90 to 225 |
  | SNES | 85.909 MHz | 180, 208, 225 degrees (20 min at 208) | none tried |
  | PSX, MemTest | 101.6 MHz | 180 degrees (4921 ps) | not swept |

  The edges past 135 and 225 degrees were not searched.
- **A first phase to try** (CALCULATED). For a controller that takes the data CL + 1 clocks after READ, with T the clock
  period and P the delay of `SDRAM_CLK`, both in ns, and about 5 ns for the way to the chip and back (assumed, not
  measured): P is above T − 7.5, below 2T − 5 − tAC, and below about T − 1. It agrees with the measured windows of N64 at
  62.5 MHz and MemTest at 85.9 MHz. It gives a value to start the sweep with, not a value to ship.
- **Sweep again** for each controller, each region's PLL, and a fit that changes how the clock reaches the pin.
- **Refresh.** The chip needs 8192 refreshes in 64 ms, 7.8 µs apart on average, and that includes downloads, pauses and
  savestates. Several controllers have an interval written as a clock count for another clock rate, or refresh only while
  the core runs (READ). Recalculate it from the clock the port really has.
- **tRFC is 80 ns here.** Several controllers were written for parts with 60 to 66 ns (READ).
- **Start-up.** The data sheet wants 200 µs without commands, PRECHARGE ALL, 8 refreshes 80 ns apart, then LOAD MODE. Many
  DE10 controllers wait a few µs and send fewer refreshes, NES and SNES among them, and both run (BOARD). It is a departure
  from the sheet, not a known failure.
- **LOAD MODE needs the bank address at 0.** Another value selects another register. A controller that starts again later
  can still have an old bank address on the pins. MemTest did ([de25-addon-sdram.md](de25-addon-sdram.md)); fixed in
  `de25-memtest-20261225`.
- **The SDRAM keeps its contents over a core load** and over a reboot. A core that reads a word before it writes it
  finds the last core's data. On 2026-12-25 the TI-99/4A showed a plain cyan screen after a Mega Drive game: one word
  of old data started its screen saver at once (BOARD for the screen, SIM for the cause; its notes). The Menu core
  clears both chips since 2026-12-26, but a core loaded straight after another still finds old data. A core that needs
  a value has to write it.
- **Most phases of the 64 new ports are computed, not swept.** Their notes name the values to try. A core that starts has
  shown that its phase works on one board at room temperature, not that it is in the middle of the window.
- **Auto-precharge before tRAS.** SNES asks for it 2 clocks after ACTIVE, 23 ns against 42. It works only if the chip holds
  the precharge back by itself, and the data sheet does not say that it does. SNES runs clean this way (BOARD). An explicit
  PRECHARGE after tRAS avoids the question.
- **SNES's two channels** can open two banks one clock apart, 11.64 ns against tRRD's 12. Its tester ran clean (BOARD),
  outside the rating.
- **I/O-cell registers.** Load the `SDRAM_DQ` output register every clock, without an enable, and keep the output enable in
  a register of its own. The framework's pin file protects registers only on ports named `SDRAM_*`. Read the fit report's
  pin table.
- **Release the data bus with the WRITE,** not a clock early. Let the command registers power up as NOP.
- **N64's phase** (BOARD 2026-12-19): a tester running N64's fixed controller (MemTest 131f182) with N64-shaped traffic
  was clean at 9500, 11500, 13000 and 14500 ps (214-326 degrees of 62.5 MHz) and failed at once at 8000 ps (180
  degrees), as simulation predicted. N64 keeps 11500 ps, inside a window at least 5 ns wide. 180 degrees, right for
  NES and PSX, is wrong here: a phase is a board measurement per controller and clock.
- **SNES retention and refresh** (BOARD): data held through 1 s without refresh and was lost after 4 s. SNES
  traffic gave 5035 refreshes per 64 ms.
- **The add-on SDRAM module on GPIO** is a different part on 3.3 V pins. Its windows, and the chip-2 fault that
  only a power cycle cleared, are in
  [de25-addon-sdram.md](de25-addon-sdram.md). Don't
  carry its windows over to the on-board chips.

### 3.2 Memory paths and the host's view

The two DDR memories are kept apart in
[de25-memory-interfaces.md](de25-memory-interfaces.md#which-memory-for-what-de25-nano).

- **The HPS DDR's aperture.** A core address maps to the CPU address + `0x8000_0000`. `ddr_axi4` reaches only core
  `[0x1E00_0000, 0x4000_0000)`, CPU `[0x9E00_0000, 0xC000_0000)`. Outside it a write is dropped and a read returns
  zeros ([DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#ddr-and-the-framebuffer)). Main writes every load address through that translation. N64's
  cart fastload at core `0x3200_0000` is CPU `0xB200_0000`.
- **`DDRAM2` is not in the aperture.** The host reaches it only through the slow bridge window (33 MB/s writing,
  17 MB/s reading), and only in a build with `MISTER_DE25_DDRAM2_CPU`. Keep the host's regions in `DDRAM`.
- **Calibration.** `DDRAM2` calibrates at every core load, in 1.19 s. The shell holds the core in reset until then,
  and the host waits for `SHELL_STAT` bit 3 (ready) or bit 4 (failed) before a cart load. About 2 loads in 100 of the
  cores with `DDRAM2` gave neither (BOARD, 2026-12-24, before the framework got a guard that starts `pll_ddr` again):
  [de25-fabric-lpddr4.md](de25-fabric-lpddr4.md#a-start-that-never-ends).
- **The scaler shares `DDRAM`'s port** and has priority. A core with a framebuffer of its own, or the Menu at 1080p,
  needs the scaler's burst size right (the Menu's `MENU_CORE`, section 1).
- **Reads are slow, writes and bandwidth are not.** One 32-byte read, asked for and answered, takes 172 ns on the
  DE10, 457 ns from the HPS DDR and 409 ns from the fabric LPDDR4 here (BOARD 2026-12-22, plain ports). A core with
  prefetch and long
  bursts does not notice; a CPU that waits for each cache line does ([de25-ddr-latency.md](de25-ddr-latency.md)).
- **The host's link is slower than the DE10's, and some cores notice.** A 512-byte block takes about 1.4 ms on the serial
  link with 8-bit words, against 0.27 ms on the DE10 (CALCULATED, never measured). Two faults came from it:
  - `sys/sd_card.sv` took the end of an old read-ahead for the next command's data. TS-Conf failed with an SD error
    (BOARD). Fixed in the framework on 2026-12-25; a private copy of the file still has the fault.
  - A floppy or tape with a deadline can come too late. Several ports hold the virtual disk until the block is there.
- **A mount or a file must not arrive during the start-up reset.** A mount is one pulse, and a core that clears its
  "there is a card" bit in reset forgets it. ZXNext lost its boot card this way (BOARD). Since 2026-12-25 the shell
  sets `SHELL_STAT.released` only after the 40 ms start-up hold, and a host waits for that bit.
- More: [de25-memory-interfaces.md](de25-memory-interfaces.md).

### 3.3 Clocks

The IOPLLs are Integer-N: 50 MHz × M ÷ (N × C), fixed at compile time
([DE25_PLL.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md#1-the-hardware-difference)). What each port made, computed from the counters:

| Core | Core clocks | Video clock | Not built |
|---|---|---|---|
| NES | 85.909091 MHz, the DE10's rate; PAL 79.807692 MHz, +32 ppm (second PLL, four selectors), in `de25-nes-20261226` | from the core clock | — |
| SNES | 85.909091 / 21.477273 MHz, +0.13 ppm | from the core clock | PAL retune |
| PSX | 33.868802 MHz ×1, ×2, ×3, +0.05 ppm (`core_up`; BOARD: within 0.01 ppm of the counters) | NTSC +0.13 ppm; PAL +32 ppm (second PLL, selector) | fast-forward |
| N64 | 62.5, 93.75, 125 MHz, exact | NTSC 48.681973 MHz, +3.18 ppm (`vid_casc` from `clk_1x`); PAL 49.655172 MHz, −27.34 ppm; MPAL 48.627451 MHz, −17.91 ppm (built after T20) | — |
| Minimig | PAL 113.500656 / 28.375164 MHz, +0.15 ppm; NTSC 114.545455 / 28.636364 MHz, +0.13 ppm (two PLLs, selector) | from the core clock | — |
| MemTest | 101.606405 MHz (`core_up`, the PSX setting) in the release; one fixed clock per build | 27 MHz | frequency steps |

- **A cascade costs uncertainty.** N64's first video cascade took the core PLL's `clk_93` as its reference. Fit 3
  then gave every `clk_93` transfer 0.740 ns of clock uncertainty, against 0.060 ns for the other core pairs. The
  data-cache relay's 2.667 ns `clk_93` to `clk_2x` window failed by 0.626 ns. "No seed closes that." Moving the
  cascade's reference to `clk_1x` gave the same +3.18 ppm, and fit 4 met timing (N64 dff4d38).
- **The selector stops the clock** for a moment at a switch, as the DE10's PLL lost lock at a retune. A region change
  in the middle of a game is NOT SHOWN. How to build one, and the order of a switch, are in
  [de25-core-clocks.md](de25-core-clocks.md#8-switching-a-cores-clocks).
- **An unlocked IOPLL still makes a clock.** It runs free, so the core runs slowly and reports nothing. Route every
  `locked` to something readable (N64's error bit 31 covers four locks).

### 3.4 Fit and timing

The device has 46,800 ALMs, 358 M20K, 188 DSP blocks and 11 IOPLLs (the DE10 has 41,910 ALMs). In the builds before
2026-12-24 the shell and the link took what the fit gives outside `emu` (COMPILE): Menu 11,833 ALMs, MemTest 11,684,
SNES 12,906, NES 13,151, and N64 14,467 with `DDRAM2`. Plan with 12K to 13K, and up to 2K more for `DDRAM2`. (Earlier
versions of this page said 10K.)

| Core | ALMs | M20K | DSP | PLLs | Worst setup slack, core clock | `hdmi_tx_clk` setup slack |
|---|---|---|---|---|---|---|
| SNES | 44,997 (96 %) | 290 | 49 | 5 | +0.692 ns | +0.019 ns |
| PSX | 44,841 (96 %) | 319 | 86 | 9 | +2.178 ns | +0.173 ns |
| N64 | 44,256 (95 %) | 206 | 82 | 9 | +0.535 ns | +0.284 ns |
| Minimig | 40,425 (86 %) | 256 | 57 | 8 | +1.267 ns | +0.169 ns |
| NES | 37,175 (79 %) | 122 | 79 | 6 | +4.786 ns | +0.284 ns |
| MemTest | 11,805 (25 %) | 46 | 35 | 7 | +3.641 ns | +0.488 ns |
| Menu | 11,896 (25 %) | 58 | 38 | 5 | +3.965 ns | +0.230 ns |

(COMPILE: the fit and timing summaries of the images released on 2026-12-25 and 26, on the framework of 2026-12-26.)

The other ports go from 13,660 ALMs (Apple I) to 42,269 (Apple IIgs, 90 %), by the figures in their notes.

- **The HDMI output path is the tightest** in every big core. It is the shell's, and the framework constrains its
  phase window (lint (T)). A core that pushes the fit can push it negative.
- **Levers**, in the order N64's spec pulls them:
  1. `CONF_STR_BRAM(1)` on `hps_io`;
  2. `MISTER_DISABLE_ADAPTIVE`, `_VGA_SCALER`, `_DOWNSCALE`;
  3. fewer OCRAM and LW tiers;
  4. core overlays behind generics;
  5. the `MISTER_DISABLE_SPI_*` arms the tiers replace;
  6. last, the core's own memory layout.
  
  PSX ships some of these.
- **Seeds.** One of the released cores' project files sets `SEED`, the C128's, and its notes say it did not need it.
  The timing failures came from a real path or a wrong constraint, and each was fixed at its cause:
  - SNES fit 2 failed by −1.110 ns from `rbuf`, the DQ input register, into the 65C816s. A multicycle on `rbuf`
    alone matches the DE10's `set_max_delay` (SNES 1e6815a, `SNES_DE25.sdc:33-38`).
  - N64 fit 3 was the cascade reference above.
  - C128 missed four skew bounds. The analyser compared bits launched by two clocks that never run together. Declaring
    them exclusive gave the same fit 0.83 ns of skew against a bound of 5 (its notes).
  
  One PSX probe variant tried seed 2. Read the 20 worst paths per clock before trying a seed.
- **Debug variants may miss timing.** N64's first debug build missed hold by 0.09 ns and was still a usable bench
  image. Never ship one.

### 3.5 What the board lacks, and what it has after all

| DE10 feature | Here | In a port |
|---|---|---|
| Analog video, S/PDIF, ALSA from Linux | none in the framework | leave the options out |
| User port (SNAC, MT32-pi, an external IEC drive) | none | hide the option **and** force its saved setting off: a config file from a DE10 can still switch it on |
| Second SD card | none | the image path through Main stays |
| Serial port to Linux | not usable yet. The framework has one in the fabric, `MISTER_DE25_UART`, and 11 ports are built with it. The kernel's part is not in this repository | without the macro `UART_CTS` and `UART_DSR` read 1, no modem. The framework before 2026-12-24 gave 0, "ready" |
| ADC, for cassette input | **there is one**, a TI TLA2518 on the FPGA's pins, at the 2x5 header J5 | see below |
| LEDs | eight, lit by a 0 | the framework drives them the DE10's way, so they are inverted (READ in the board manual and the framework's source) |

**The ADC.** `sys/ltc2308.sv` has a DE25 body with the DE10's ports, in the published framework since 2026-12-24. It
passes its bench (SIM), and ports with tape input are built with it. No tape has been read on a board. The wiring is
in [DE25-ADC.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-ADC.md): J5 pin 2 is the
tape signal, through about 1 kΩ; pin 10 is ground; **pin 1 is 5 V and must stay open**; the input must never go above
3.4 V, where the DE10's takes 4.1 V.

## 4. The debugging method that worked

The N64 run of 2026-12-18 and 19 shows the method end to end. Fit 4 loaded and gave a black picture, FPS 00 and
no error bits. Six steps found the cause:

1. **Read the shell's status first.** Read-only words, safe on a running core: `SHELL_STAT` (released,
   calibrated, `ddr_idle`), `DDR_STAT`, `CRAM_STAT`, the lock bits. N64 read calibrated, released, RUN set. So the
   stall was inside the core, not in the shell or the memory.
2. **Put a debug word on the core's own overlay.** `N64_DE25_DBGSTAT` (N64 56fa8e9, 89027d5, fb70170) forces the
   error overlay on and shows one 32-bit word. The OSD's two overlay options pick the view:
   - a status word with the reset, copy, DDR mux and savestate state machines;
   - the CPU PC, live;
   - the first error exception's EPC;
   - a rotation of tagged words: the first PI reads of cart bytes 0 and 0x40 from SDRAM, the ROM copy's first word
     written, read counts and an XOR.
   
   First-event latches are never cleared, so the word holds the first fault since load. Take two screenshots a few
   seconds apart: a field that holds still is the wait that never ends. The macro stays commented out in the qsf;
   the release path keeps the original logic, and the new generics default off. The words are listed in
   N64 `de25/ROUTEA-NOTES.md`, "Debug status word".
3. **Move one memory path in an A/B build.** With `MISTER_DE25_DDRAM2` off, RDRAM sits in HPS DDR (port A). The
   first-crash EPC was the same, `0x7C43C76A`. Because RDRAM was now inside the aperture, `devmem` could read it,
   and it was all zeros, even where the boot code always writes. So the CPU crashed before IPL3 copied anything,
   whichever memory held RDRAM. That pointed at the cart path through SDRAM.
4. **Compare the core's reads with the source.** The rotation showed PI's first read of cart byte 0 as
   `0x0DFF3780`, where `devmem 0xB2000000` (the fastload copy in DDR) read `0x40123780`. The low half was right and
   the high half wrong. The ROM copy had written `0x4012` correctly, and the copy's DDR side was complete. A whole
   half-word lost on write: a command fault, not a phase fault (section 3.1).
5. **Fix, bench, release.** The fix went in under `MISTER_DE25`. The bench gained the datasheet checks, with planted
   faults. Then the release build ran without the debug macro.
6. **Check the host.** One remaining black screen was Main's: it dropped `boot.rom` when `boot1.rom` was present
   (section 5).

The tools behind those steps:

- **`devmem` only inside the DDR aperture**, CPU `0x9E00_0000` to `0xBFFF_FFFF`, written as full 8-digit literals.
  A fabric window read during a core load, or a mistyped address, raises an asynchronous SError and panics the
  kernel ([de25-bench-methods.md](de25-bench-methods.md#1-rules-first)).
  Bulk reads of the scaler's buffers go through `/dev/mister/scaler` with a program that maps once.
- **Controller testers.** Run the core's real controller, at the core's clock and phase, under traffic shaped like
  the core's (section 3.1). The N64 tester's fill now copies the cart ROM copy's write pattern (MemTest 131f182).
  Run the tester before the first core image goes on the board.
- **Clock meters** (`MISTER_DE25_PROBE`): count each clock against BF23. Trust a reading only when a second,
  independent number agrees. The first PSX meter reported 96 MHz for a clock that ran at 19.85 MHz.
- **Main's own records.** `strace` on Main shows which files a load opened. Main's log holds refusal records with a
  source line. The N64 start-file fault was found from one.

Pitfalls that cost time:

- **Screenshots can be stale or differ from the HDMI picture.** A screenshot that seemed to show Main loading the
  wrong core for an MGL was most likely an old frame. Confirm with the person watching the HDMI output, or with
  `strace`.
- **`load_core` resets the OSD status** unless it was saved. Overlay settings for a debug view have to be saved,
  or set again after every load.
- **Main re-executes `/media/fat/MiSTer` at every core switch.** A test binary started beside it lasts until the
  first core load. Install it as `/media/fat/MiSTer`, keep the old one under another name, and check
  `sha256sum /proc/<pid>/exe`.
- **A core image needs its manifest beside it**, with the same base name. Without it Main leaves the core dark and
  reloads the Menu.
- **Count the loads.** Main can load again on its own, and a reading taken across two loads describes neither.
- **The `build_id.v` leftover** from a build breaks the `de10_same` and off-state checks. Run them on a clean tree.

## 5. What the host must do

- **Send a core's start files in order, one at a time.** N64 loads `boot.rom` (the PIF ROM, index 0) and then
  `boot1.rom` (index 0x40). Main up to v0.7.7 sent them together and dropped `boot.rom` on this board, which left a
  black screen. The fix is in Main v0.7.8, and the N64 release needs it.
- **Support files on the card**, as on the DE10; the repository never carries them:
  - N64: `games/N64/boot.rom`, `boot1.rom` and `N64-database.txt`; after T20, MPAL's PIF ROM `boot2.rom` (index 0x80).
  - PSX: its BIOS in `games/PSX`.
- **Translate every DDR address** as section 3.2 says. Never run a DE10 host path that writes raw physical
  addresses (N64 `de25/HOST.md`, H0 and H1).
- **Wait for `DDRAM2` calibration** before a cart load, and report bit 4 (failed) to the user.
- **Pair the image and the flash.** The manifest carries the image's sha256 and HPS IO hash, and Main checks the
  hash before a load, by the framework's documentation and the project's statement on #318; a refusal by Main has
  not been shown on a board. The kernel's loader does not check it
  ([de25-core-loading.md](de25-core-loading.md)).
- **Route A's pixel clock** follows the `0x20` frames of a Main that sends route A's PLL words: v0.7.5 and later. With
  an older Main the picture stays at 148.5 MHz ([DE25-VIDEO-INTERFACE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md#2-what-the-host-sends-the-0x20-frame)).

- **Wait for `SHELL_STAT.released`** before the first mount or file (section 3.2).

## 6. The cores

`package/de25-cores/de25-cores.mk` pins 71 cores, and the test card `de25-test-20261226` has them all: the six below,
ZX-Spectrum, and 64 from MiSTer-de25-ports (6.2). Not on the card: Saturn, ao486, Atari 800 and 5200. Some core files
allow non-commercial use only; each repository's licence text says which.

### 6.1 The cores with a repository of their own

The current releases are of 2026-12-25 (NES: 2026-12-26), on the framework of 2026-12-26. What their release notes say was
tried on the board:

| Core | Current release | New in it | Tried on the board |
|---|---|---|---|
| NES | `de25-nes-20261226` | upstream ea77728; saves without opening the menu; PAL clocks; right filter coefficients for the Famicom Disk System | starts, sound, controls, saves |
| SNES | `de25-snes-20261225` | upstream 03fd652; saves without opening the menu; a read-ahead and a write queue for savestates and MSU-1 | starts, sound, controls |
| PSX | `de25-psx-20261225` | video RAM through the low-latency port | starts, sound |
| N64 | `de25-n64-20261225` | low-latency port; Drawing Speed is Console by default | starts, sound, controls |
| Minimig | `de25-minimig-20261225` | fast RAM through the low-latency port; a warm reboot during a memory access no longer blocks the core | starts |
| MemTest | `de25-memtest-20261225` | bank address 0 for LOAD MODE | runs, without errors |

The next table is the record of the first releases: what each port needed, and what was tested on **those** images. It is
not recorded that the deeper tests were repeated on the current ones.

| Core | Earlier releases | What it needed beyond the framework | Fit then | Board status then |
|---|---|---|---|---|
| NES | `de25-nes-20261216` (route A); first `de25-nes-20261208` | tRCD 2 at 208 degrees, ch2 gate, registered requests (3.1); Pro legality edits, unguarded (2.3, 2.5, 2.11, 2.12); `pll_ddr` kept off the SDRAM pads (section 1, step 6) | 38,284 ALMs (82 %) | BOARD: SMB1 and SMB3 2026-12-04; Castlevania past the first boss on the tRCD build; fresh-card test 2026-12-08; the route-A release plays at 720p60 and 1080p60, 2026-12-16. On that release NOT SHOWN: battery saves, PAL |
| PSX | `de25-psx-20261215` (f96aaae, route A); first `de25-psx-20261206` | NATURAL sign-loss rewrites (2.12); RAM forms incl. lane and split forms (section 1, step 7); SDRAM request edge, CL2 (3.1); video RAM in `DDRAM2`; PAL second PLL; `core_up` cascade | 44,236 ALMs (95 %), r2 | BOARD: Symphony of the Night with savestates and memory card 2026-12-06; FMV and save on a fresh card 2026-12-08. Route-A release: loads, every PLL locks, clocks counted, `vsync_adjust=2` follows the core's frame rate (2026-12-15). On that release NOT SHOWN when it was published: a game played, savestates, PAL |
| SNES | `de25-snes-20261218` (7ed91c4) | 13458, 13356, 13630, two 13825s, eight undriven nets, the DSP-1's `std_logic` generic (2.1-2.6); `rbuf` multicycle (3.4); SDRAM unchanged | 45,540 ALMs (97 %) | BOARD 2026-12-18: Super Mario World, Super Mario RPG (SA-1), Star Fox (GSU), Mega Man X2 (CX4), Super Mario Kart (DSP-1). PAL NOT SHOWN |
| N64 | `de25-n64-20261220` (83ab517); first `de25-n64-20261219` | RAM forms with the data-cache relay; RDRAM in `DDRAM2` with split and posted writes; VCLK cascade, PAL and MPAL PLLs; 17821, 19252, two `std_logic` generics (2.6-2.8); the SDRAM precharge fix (3.1); the Main start-file fix (5) | 44,060 ALMs (94 %) | BOARD 2026-12-19: Super Mario 64 and Mario Kart 64 played; SDRAM phase clean 9500-14500 ps. `de25-n64-20261220`: NTSC and PAL (Super Mario 64, Mario Kart 64 Europe) and MPAL (Shadow Man, South Park, Brazil) boot. NOT SHOWN: 64DD, savestates, Clean HDMI |
| Minimig (Amiga) | `de25-minimig-20261221` (d592a03) | two clock sets on two PLLs; SDRAM on one full-rate clock per set; `DDRAM2` with `SELF_HOLD`; a select mask for the on-chip-RAM file path; the A2065 network card left out | 40,791 ALMs (87 %) | BOARD 2026-12-21, Main v0.8.1: AmigaVision from both disk images, a 4 MB disk write read back, floppy reads, CD32 Guardian and Super Stardust start. NOT SHOWN: sound quality, CD32 music, floppy writes, long play |
| MemTest | `de25-memtest-20261215` (CL2 at 101.606 MHz, the PSX setting) | a fixed clock per build (no `pll_cfg`); `MEMTEST_CL`; `locked` synchronised; testers wrapping NES, SNES and N64 controllers | 9,739 ALMs (21 %) | BOARD: 243 passes over 128 MB; 131 passes at 101.6 MHz CL2; the release, 263 passes in 28 minutes without an error, 2026-12-15 |

ZX-Spectrum (`de25-v0.2.0`, pinned as `ZX-Spectrum_20261216`) is Mikhail Zhukov's own port, in
[his repository](https://github.com/MikhailZhukov/ZX-Spectrum_MISTer). It is on route A since
`de25-v0.2.0`; the card of 2026-12-26 still has `de25-v0.1.0`, with a fixed 148.5 MHz output. Its lessons are not in this page.

### 6.2 The cores in MiSTer-de25-ports

The [README](https://github.com/mcfbytes/MiSTer-de25-ports#cores) lists the 64 cores, 22 consoles and handhelds and 42
computers, with one pre-release each and what was tried. That list is the current one; this page does not repeat it.
In short (2026-12-26, one board):

- All 64 start. "Starts" means the right picture, or a game or program that runs.
- Sound was heard on five: Atari 7800, Game Boy, Mega Drive, Neo Geo and TurboGrafx-16. Controls were tried on these
  but Neo Geo, and on Game & Watch and Super Cassette Vision. Saves, long play and SDRAM phase sweeps are not on the list.
- A core's notes are in `cores/<Core>/files/de25/NOTES.md`. Many were written before the first build: a size called an
  estimate, or a line "not run on a board", can be older than the README's table.
- `./port compose <Core> <folder>` writes the complete source of a core.

The port notes of the six carry the detail: Minimig `de25/SPEC.md`, `de25/NOTES.md` and `de25/TESTER.md`; N64 and SNES
`de25/SPEC.md`, `de25/WAVE1-NOTES.md` and `de25/ROUTEA-NOTES.md`; PSX's and NES's commit messages and README DE25
sections.
