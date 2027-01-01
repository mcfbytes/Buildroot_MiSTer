# DE25-Nano: why is it like this?

**What this is.** Short answers to the questions people ask most about the DE25-Nano support: what the reason is,
what was rejected, and which page has the detail. It is not a guide. To understand the whole, read
[`de25-nano-overview.md`](de25-nano-overview.md) first.

**Status, 2026-12-28.** The newest card is the pre-release `de25-test-20261226`. Everything published for this board
is a test build. "The owner's board" and "the tester's board" ([#318][318]) are one DE25-Nano each: a result on one
board is one board.

Tags: **[V]** seen on a board (the text says whose); **[U]** not verified. A statement without a tag comes from the
linked pages.

## Which repository answers what

| Question about | Repository | Start at |
|---|---|---|
| The system: card, boot, flash, Linux, installer, which cores are on the card | [Buildroot_MiSTer](https://github.com/mcfbytes/Buildroot_MiSTer) (this one) | [`de25-nano-overview.md`](de25-nano-overview.md) |
| The framework every core builds on: link to the ARM side, scaler, HDMI, sound, memory ports, PLLs | [Template_MiSTer, branch `de25-framework`](https://github.com/mcfbytes/Template_MiSTer/tree/de25-framework) | [docs/DE25.md][fw-de25]; the list is in [`de25-framework-docs.md`](de25-framework-docs.md) |
| 64 ported consoles and computers: what was tried, the patches, the releases | [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports) | its README; each core has `files/de25/NOTES.md` |
| NES, SNES, N64, PSX, Minimig (Amiga), MemTest and the Menu | one repository each, `mcfbytes/<core>_MiSTer` (the Amiga's is `Minimig-AGA_MiSTer`) | [`de25-framework-docs.md`, "The ports"](de25-framework-docs.md#the-ports) |
| ZX-Spectrum, a third party's port | [MikhailZhukov/ZX-Spectrum_MISTer](https://github.com/MikhailZhukov/ZX-Spectrum_MISTer) | its releases |

## The questions

**For users**

1. [Why does the first boot rewrite the board's flash?](#1-why-does-the-first-boot-rewrite-the-boards-flash)
2. [Is that safe?](#2-is-that-safe)
3. [Why must I unplug the board after it?](#3-why-must-i-unplug-the-board-after-it)
4. [Why can I not use my DE10-Nano's card or cores?](#4-why-can-i-not-use-my-de10-nanos-card-or-cores)
5. [Why is a core two files?](#5-why-is-a-core-two-files)
6. [Why does Main have to be a DE25 build?](#6-why-does-main-have-to-be-a-de25-build)
7. [Why does the card install itself, and where do the files wait?](#7-why-does-the-card-install-itself-and-where-do-the-files-wait)
8. [Why only 71 cores, and which are missing?](#8-why-only-71-cores-and-which-are-missing)
9. [Why do some games run slower than on a DE10-Nano?](#9-why-do-some-games-run-slower-than-on-a-de10-nano)
10. [How do I update an installed card?](#10-how-do-i-update-an-installed-card)
11. [How do I report a fault, and where?](#11-how-do-i-report-a-fault-and-where)
12. [Which DE10-Nano add-ons work?](#12-which-de10-nano-add-ons-work)

**For people porting a core**

13. [Why exactly one Quartus version?](#13-why-exactly-one-quartus-version)
14. [What does Quartus Prime Pro build differently?](#14-what-does-quartus-prime-pro-build-differently)
15. [Why whole-number PLLs from one fixed 50 MHz pin?](#15-why-whole-number-plls-from-one-fixed-50-mhz-pin)
16. [Why is the Si5332 clock chip optional?](#16-why-is-the-si5332-clock-chip-optional)
17. [Why does a core start in two stages?](#17-why-does-a-core-start-in-two-stages)

**For people working on the system**

18. [Why does the flash hold no core?](#18-why-does-the-flash-hold-no-core)
19. [Why can the card write the flash only once?](#19-why-can-the-card-write-the-flash-only-once)
20. [Why prebuilt cores, from other repositories, and no Quartus here?](#20-why-prebuilt-cores-from-other-repositories-and-no-quartus-here)
21. [Why is the kernel newer than the DE10-Nano's, and why is there no real-time one?](#21-why-is-the-kernel-newer-than-the-de10-nanos-and-why-is-there-no-real-time-one)
22. [Why is core loading repaired in the firmware, and why is the SMMU off?](#22-why-is-core-loading-repaired-in-the-firmware-and-why-is-the-smmu-off)

---

## For users

### 1. Why does the first boot rewrite the board's flash?

The chip starts from a small flash on the board, never from the SD card. Terasic's factory image in that flash
refuses every core sent to it later **[V, tester's board]**. So the card replaces it, once, with Altera's own 26.3
image for this board, which accepts cores as files. A board that already has that image is left alone **[V, owner's
board]**. Asking every user to do this from a PC over USB was rejected: it would shut most people out. The PC is the
recovery, not the install.

More: [`user/de25-first-boot.md`](user/de25-first-boot.md);
[ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md);
[ADR 0036, "Alternatives rejected"](decisions/0036-de25-scope-and-base-generations.md#6-alternatives-rejected).

### 2. Is that safe?

Not completely: **if power fails between the erase and the end of the write, the board does not start until you
restore the flash from a PC over USB.** That window is about half a minute by calculation, not measured; the whole
step takes about three minutes. The card first reads the old flash twice, saves it on the card, tests the write
command, and checks the result afterwards. The way back is known: the owner's board was put back to its factory
contents and to the new image over USB **[V]**. Still owed: nobody has yet recovered a board from a write that was
really cut short **[U]**. To skip the step, delete `de25-qspi/write-on-boot.rpd` from the card's first partition
before the first boot; with the factory flash you then get no picture and no cores.

More: [`user/de25-recovery.md`](user/de25-recovery.md);
[`de25-boot-chain.md` §6](de25-boot-chain.md#6-qspi-update-and-the-unbrick-path).

### 3. Why must I unplug the board after it?

The chip reads its flash only when it starts, and a reset or a warm reboot does not make it start again. The card
does ask the chip to reload itself, but the chip refuses **[V, owner's board]**: Altera documents that command only
for a flash layout with update slots, which neither the factory image nor the new one has. So the HPS LED goes
steady after blinking, and you unplug, wait five seconds and plug in again. You do this once per board, not once per
card. With a slot layout a board restarted itself once on the bench **[V, owner's board, 2026-12-17]**; that layout is
proposed, and no card carries it.

More: [`de25-core-loading.md` §7](de25-core-loading.md#7-current-limits);
[ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md).

### 4. Why can I not use my DE10-Nano's card or cores?

A core file is the wiring of one particular FPGA. The DE10-Nano has a Cyclone V, the DE25-Nano an Agilex 5, so a
core has to be built again with another tool. A rebuild alone is not enough: the PLLs, some RAM blocks, the SDRAM
timing and the link to the ARM side differ, and every core so far needed changes.

The card has another layout too. The loader in this board's flash looks for a file `u-boot.itb` on a FAT first
partition, and a DE10-Nano card has none (read from the layouts; no such card was tried). So write a DE25-Nano card,
and copy games, system ROMs and BIOS files to its `MiSTer_Data` volume, in the folders the original cores use. Whether
saves from a DE10-Nano work here is not recorded **[U]**. Leave the old `config` folder behind: a setting in it can
switch on hardware this board does not have.

More: [`de25-nano-overview.md` §2](de25-nano-overview.md#2-the-board-beside-the-de10-nano);
[`de25-sdcard.md` §1](de25-sdcard.md#1-layout); [`de25-porting-lessons.md`](de25-porting-lessons.md).

### 5. Why is a core two files?

The `.rbf` is the core. The `.json` beside it says which `.rbf` it belongs to, its checksum, and which flash image
it was built for (the "HPS IO hash"). This chip refuses a core that does not match its flash, and a core refused
while Linux runs blocked all later loads until a reboot **[V, tester's board, 2026-12-01; not tried again since the
firmware changed]**. So the match has to be known before the load. Copy both files and do not rename them: the
`.json` names the `.rbf`. Without the `.json` Main leaves the core dark and goes back to the Menu. The DE10-Nano needs
no such file, because any core built for it loads.

More: [ADR 0036 D3 and §7](decisions/0036-de25-scope-and-base-generations.md#7-the-manifest-rewritten-2026-12-28-to-what-ships)
(the shipped files differ from that format in details);
[`de25-fabric-interface.md` §4](de25-fabric-interface.md#4-rules-around-a-load).

### 6. Why does Main have to be a DE25 build?

Main is the program that draws the menu and loads cores. The stock one is a 32-bit program, and this system is
64-bit only; a 32-bit compatibility layer was rejected. It would not help either: the DE10's Main loads a core by
writing the FPGA manager's registers, and this chip has none. Here Linux hands the file to the chip's own
configuration processor, and the core's memory sits at other addresses. The card carries a matching prebuilt Main,
so do not copy a DE10-Nano `MiSTer` file over it.

More: [`de25-core-loading.md` §1](de25-core-loading.md#1-the-short-answer);
[`de25-nano-plan.md` §6, DP-4](de25-nano-plan.md#6-decision-points-future-adrs-deliberately-undecided); `package/de25-main`.

### 7. Why does the card install itself, and where do the files wait?

The image has to fit a small card and then use all of a large one, and Linux cannot grow an exFAT partition. So the
first boot formats the second partition again at the card's real size. The installer's files are on that same
partition, so they are first copied to the very end of the card. That is not a partition of its own: the new exFAT
covers it, the format does not touch it, and once the files are installed it is free space like the rest. Until
2026-12-28 the files waited in RAM, which limited them to 320 MiB, and a power cut at the wrong moment meant writing
the card again. Now a verified copy is on the card the whole time, and the next power-on starts the install again.
A fresh install took 3 to 4 minutes with the RAM version **[V, owner's board, 2026-12-26]**; the new one has run in
QEMU only, power cuts included.

More: [`de25-sdcard.md` §3](de25-sdcard.md#3-the-first-boot-installer).

### 8. Why only 71 cores, and which are missing?

Each core is a port of its own (question 4), and 71 are done. Most were only seen to start: sound, controls and
saves may have faults. There are no arcade cores on the card. Some known gaps:

| Missing | What the pages say |
|---|---|
| ao486 | it waits on DDR memory, which answers slowly here (question 9); its study has to be redone with the measured figures |
| Saturn | the same, and its work RAM should be in an add-on SDRAM module, which no released core uses yet; whether it fits the FPGA is open |
| Atari 800 and 5200 | the reason is not written down |

The largest ports already fill 95 to 96 % of the FPGA, so not everything can be expected to fit. A core that is not on
the card can be added by hand: it is only two files in a folder.

More: [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports) (what was tried, core by core);
[`de25-cores.mk`](../package/de25-cores/de25-cores.mk) (the exact list);
[`de25-ddr-latency.md` §7](de25-ddr-latency.md#7-what-ships-and-the-way-forward).

### 9. Why do some games run slower than on a DE10-Nano?

The DE25-Nano's DDR memory moves more data per second but takes longer to answer. A random 32-byte read takes 457 ns
against 172 ns on the DE10-Nano **[V, one board of each]**. A core that keeps game memory in SDRAM, such as NES or
SNES, does not notice. The N64 does: some scenes lost 7 to 30 % of their frame rate, and slowing the DE10-Nano's
reads by the same amount gave the same loss. A faster port to the FPGA's own memory brings a read to 232 ns. The
N64, PSX and Minimig releases of 2026-12-25 are built with that port or part of it, but the card's notes still list
slower N64 scenes, and no frame rates of those releases are recorded **[U]**. Part of that may be on purpose: the N64
release makes the CPU wait for memory as long as a real console does, and the DE10-Nano's core waits less. In Super
Mario 64's opening scene with Mario's face, a test build without those waits ran at 25 frames a second, one with them
at 21, and the DE10-Nano at 28. What a console shows there is not known.

More: [`de25-ddr-latency.md`](de25-ddr-latency.md) §4 and §7.

### 10. How do I update an installed card?

There is no updater for this board yet, and the test cards are never offered through the DE10-Nano's update database.

Do not use the DE10-Nano's update scripts here: they are made for DE10-Nano files.

- **A core:** copy its new `.rbf` and `.json` into the same folder and delete the old pair.
- **The system:** write the newest `de25-test-*` card. That erases the whole card, so copy your games and saves off
  first. The flash is not written again.
- **By hand, for people who build the image:** `linux/Image`, its `.dtb` and `linux/linux.img` belong together.
  Replace all three from one build.

An updater needs its own database and a check of the board before it writes anything, so that a DE10-Nano file never
reaches this board. It is designed, not built.

More: [`de25-sdcard.md` §6](de25-sdcard.md#6-writing-the-card);
[`de25-nano-tasks.md`, task D3.4](de25-nano-tasks.md#open).

### 11. How do I report a fault, and where?

| Fault | Where |
|---|---|
| A core from MiSTer-de25-ports | [its issues](https://github.com/mcfbytes/MiSTer-de25-ports/issues) |
| Install, start-up, flash, Wi-Fi, controllers, the menu | [this repository's issues](https://github.com/mcfbytes/Buildroot_MiSTer/issues) |
| NES, SNES, N64, PSX, Minimig, MemTest | also here: those repositories have no issue page |

**Do not report to the original core's authors.** They did not make this port. Say that the board is a DE25-Nano,
and give its revision, the card's name (`de25-test-…`), the core's file name with its date, the game, the video
mode, and whether the same thing happens on a DE10-Nano if you have one. For a board that does not start, describe
the HPS LED; a serial log helps most.

More: [`user/de25-first-boot.md`, "If something goes wrong"](user/de25-first-boot.md#if-something-goes-wrong).

### 12. Which DE10-Nano add-ons work?

| Add-on | On the DE25-Nano |
|---|---|
| A CRT or another analog screen, through an IO board or "direct video" | not supported: a core gets HDMI only. No test with an HDMI-to-analog converter is recorded |
| Original controllers on the user port (SNAC), and other user-port devices | not supported: the framework has no user port, and ports hide those menu lines. USB controllers work **[V, owner's board]** |
| The SDRAM module | not needed: 128 MB is soldered on the board, and the cores use that. A module worked in bench tests on the GPIO 1 header, on one board, but no released core uses it. Turned round, its ground pins meet the header's 5 V and 3.3 V |
| A tape on the audio input (ADC) | the board has an input, and some cores are built with it. No tape has been read on a board |

More: [`de25-porting-lessons.md` §3.5](de25-porting-lessons.md#35-what-the-board-lacks-and-what-it-has-after-all);
[`de25-addon-sdram.md`](de25-addon-sdram.md).

## For people porting a core

### 13. Why exactly one Quartus version?

On the DE10-Nano the version is a habit. Here the chip enforces it: it refuses a core whose HPS IO hash differs from
the flash's, and that hash changes with the base design and with the Quartus version. It also refuses a core made
for another version of its own firmware **[V, tester's board]**. So the project froze one set, "base generation 1":
Quartus Prime Pro 26.3.0 Build 114 with Altera's baseline design. Every released core
uses it. Following Altera's releases was rejected, because each one
would mean a new flash image and a rebuild of every core. Lite and Standard cannot build for this chip at all.

More: [`de25-quartus.md` §5](de25-quartus.md#5-the-version-freeze-base-generations).

### 14. What does Quartus Prime Pro build differently?

Some code it refuses, some it drops with a warning, and some it builds differently in silence. If a core comes out
much smaller than expected, look first for a net that is used above its declaration: Pro ties it to 0 with only a
warning (16788) and removes what hangs on it. The SNES core lost all its cartridge chips that way.

The silent cases cost the most:

- a VHDL integer that can be negative, used where a `NATURAL` is expected, loses its sign bit: missing polygon lines
  in the PSX core;
- a negative decimal constant turned into bits loses its low bits: a loud hiss in the Mega Drive core;
- a Verilog value given to a VHDL `std_logic` generic arrives as `'X'`: the SNES core was built without its DSP-1.

The rule for a port is to produce what Quartus 17 produces, not what looks right, because that is what the core was
tested with. Read the build's reports before you trust an image; the RTL simulation can be fine.

More: [`de25-synthesis-differences.md`](de25-synthesis-differences.md);
[`de25-porting-lessons.md` §2](de25-porting-lessons.md#2-quartus-prime-pro-against-quartus-17).

### 15. Why whole-number PLLs from one fixed 50 MHz pin?

The first half is the chip: its PLLs multiply and divide by whole numbers only, and changing one stops its clock.
The framework therefore fixes a core's clocks when the core is built; two PLLs in a row get closer to an odd
frequency (the PSX core is 0.05 ppm off). The second half is a choice. The board gives the FPGA two useful 50 MHz
pins, and one of them, V16, can be trimmed while it runs. Only the HDMI pixel clock uses V16. Core, memory and sound
clocks come from the other, BF23, which nothing trims, so matching the screen to a game never changes the game's
speed. Before December 2026 everything ran from V16.

What this costs: no fast-forward in the PSX core, no frequency steps in MemTest. A second fixed rate, such as PAL, is a
second PLL behind a switch; NES has one since 2026-12-26.

More: [`de25-core-clocks.md` §2](de25-core-clocks.md#2-the-clocks-a-core-gets) and
[§8](de25-core-clocks.md#8-switching-a-cores-clocks) (switching);
[DE25_PLL.md][fw-pll].

### 16. Why is the Si5332 clock chip optional?

The Si5332 makes the board's clocks, and it is what trims V16 for `vsync_adjust=2`. It answers the FPGA on the
owner's board, but not on two others: on the tester's board the chip is fitted, yet a scan of the same bus found
nothing **[V]**. Testing on boards in the wild points to the bus being connected on revision C boards only; Terasic has
not confirmed that. So the framework checks the chip's identity first and trims only if it answers.
Otherwise `vsync_adjust=2` behaves like `=1`: smooth, with one to two frames of lag. Software gets no direct access,
because the chip also clocks the processor and the memories; a guard in the FPGA allows only the few writes that
move V16.

More: [`de25-si5332-overview.md`](de25-si5332-overview.md), [its safety rules](de25-si5332-overview.md#8-safety).

### 17. Why does a core start in two stages?

When a core has been loaded, only a small "shell" runs, on a clock that is always there. The framework gives
everything else no clock until the host has read the shell's identity, measured the 50 MHz clock and written a
release. A wrong or unknown core therefore stays dark and touches no memory. It also gives registers no clock edge
before their start values matter. One consequence for a port: `CLK_50M` starts late, and a PLL at certain sites
never locks on it. The PSX core ran at 37 % speed for that reason **[V, owner's board]**; such a PLL takes
`PLL_REFCLK`.

More: [DE25.md, "The two-stage release"][fw-stage];
[`de25-core-clocks.md` §5](de25-core-clocks.md#5-the-fix-and-the-rule-for-a-port).

## For people working on the system

### 18. Why does the flash hold no core?

The flash holds only what starts the processor: Altera's firmware, the pin and memory set-up ("phase-1") and the
first boot loader. This order is called HPS-first. The other order, FPGA-first, was rejected because Quartus then
makes only full images, and the chip refuses a full image after boot. Two ways around that were also rejected, both
used by another port: a core in a flash slot takes minutes to switch, and a reboot for each core about 30 seconds.
With HPS-first a load takes about 2 seconds and every core is a file. The price is an empty FPGA at power-on, so
U-Boot loads the Menu core at every boot, or the screen stays dark.

More: [`de25-core-loading.md` §1 to §5](de25-core-loading.md#1-the-short-answer);
[ADR 0035 D2](decisions/0035-de25-own-qspi-image-first-boot-flash.md#2-decision).

### 19. Why can the card write the flash only once?

The card writes through the chip's configuration processor, the SDM. Under the factory image the SDM keeps the flash
and accepts that. Altera's 26.3 image hands the flash to the ARM side, and the SDM then refuses every request (error
`0x81`) **[V, owner's board]**. Writing from the ARM side instead was rejected: it would bring flash-write code into
U-Boot or Linux, which the project keeps out on purpose. A build of Altera's design that leaves the flash with the
SDM did not boot with Altera's loader, so the owner stayed with Altera's unmodified image. A later change needs a
PC, or ADR 0039's plan.

More: [ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md) (on hold);
[ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) (proposed).

### 20. Why prebuilt cores, from other repositories, and no Quartus here?

Anyone can build this image without Quartus or a licence. Quartus Prime Pro needs two free licences, each tied to
one computer and valid for a year, and we may not redistribute it. So the build downloads finished cores, pinned by
checksum, and refuses one whose hash does not match the flash image. Cores live elsewhere because each keeps its own
upstream, licence and release dates; some files allow non-commercial use only. MiSTer-de25-ports stores only the
patches and the exact original commit, and each release carries the full source. An early FPGA design in this
repository was removed when Altera's image and the Menu core replaced it.

More: [ADR 0036 D2 and D6](decisions/0036-de25-scope-and-base-generations.md#2-decision);
[`de25-quartus.md` §3](de25-quartus.md#3-the-licences-two-both-free); [`de25-base-image.md`](de25-base-image.md).

### 21. Why is the kernel newer than the DE10-Nano's, and why is there no real-time one?

The DE10-Nano uses the long-term 6.18 kernel. That one has no clock driver for the Agilex 5, so the SD card and most
other devices would never start; mainline has it since 6.19. The DE25-Nano is on 7.4 because that version also
brings the driver for its SD card controller. Carrying the vendor's drivers on 6.18, or using the vendor's kernel,
was rejected in favour of plain mainline with a small patch set. The price is that each new version has to be
checked again.

A real-time kernel exists for the DE10-Nano only. This chip has two small and two large processor cores, and which
of them should do what is undecided. That is to be measured first; it has not been.

More: [`de25-kernel-config.md`](de25-kernel-config.md);
[ADR 0029 D6](decisions/0029-de25-implementation-path.md#d6--the-kernel-is-pinned-to-mainline-72-not-618) (written for 7.2);
[`de25-nano-tasks.md`, task D3.6](de25-nano-tasks.md#open).

### 22. Why is core loading repaired in the firmware, and why is the SMMU off?

Linux hands a core to TF-A, the resident firmware, and TF-A hands it to the SDM. Stock TF-A rejects every buffer in the
memory window it offers, and reports finished buffers under another address, so mainline Linux cannot load a core
through it. The project builds TF-A anyway, so the repair is a small patch there. A kernel patch was rejected, because
that driver is still changing upstream. The SMMU (the IOMMU) is off because loading works without it **[V, both
boards]** and shielding memory from devices is not a goal; the DE10-Nano has no SMMU either. Another port reports
stalls with it on.

A later patch cured loads that hung now and then. They hung more often with faster processor clocks, but the clocks
were not the cause: the SDM stops for good when a core's second block comes too late. The firmware now sends the first
blocks together, and 245 of 245 loads passed **[V, owner's board]**. A reboot did not clear such a hang, because the
reset request goes through the SDM too.

More: [ADR 0034](decisions/0034-de25-fpga-service-path.md); [`de25-dts-rationale.md` §4](de25-dts-rationale.md#4-the-smmu--mmc0-decision-implementation-path-8-q2-and-8-q1);
[`de25-cpu-clocks.md` §5](de25-cpu-clocks.md#5-why-core-loads-hung).

[318]: https://github.com/mcfbytes/Buildroot_MiSTer/issues/318
[fw-de25]: https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md
[fw-stage]: https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#the-two-stage-release
[fw-pll]: https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25_PLL.md
