# DDR latency: DE25-Nano against DE10-Nano

The DE25-Nano has two DDR memories. The **HPS DDR** (`DDRAM`) is shared by Linux, the scaler and the core. The **fabric
LPDDR4** (`DDRAM2`) has its own controller in the FPGA and belongs to the core. Both move data faster than the DE10-Nano's
DDR and take longer to answer. Most cores ask for a few
bytes and wait, so the answer time is what they feel. This page has the measurements, their effect on games, every fix
we considered, and the plan. The memory paths themselves are in
[`de25-memory-interfaces.md`](de25-memory-interfaces.md) and [`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md).

Status, 2026-12-28: measured on one board of each kind, 2026-12-22. The new memory port, `ddr_ll`, works on the board
in a test core and in two N64 test builds. It is in the published framework since 2026-12-23, off by default ([how to
build it](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-DDR-LATENCY.md)). Six released
cores use it since 2026-12-25 (the table in section 7). The frame rates and latencies below were not measured again on
them. To port a core, start at [`de25-porting-lessons.md`](de25-porting-lessons.md).

Labels: **[M]** measured on a board, **[S]** simulated, **[C]** calculated, **[E]** estimated.

## 1. Summary

- A random 32-byte read took 172 ns on the DE10. On the DE25, with the plain port, it took 457 ns on the HPS DDR and
  409 ns on the fabric LPDDR4 [M].
- The new port brings the fabric memory down to **232 ns**, and single writes level with the DE10 [M].
- It matters for the N64: some scenes lost 7 to 30 % of their frame rate, and read latency alone explains it [M].
- The DE10 is not the same target as the console. A real N64 loads a cache line more slowly than the DE10 core does.
  With the new port and a console's waits, the N64's ordinary CPU reads came within about a cycle of the console, with no
  cache [M].
- NES and SNES keep their game memory in SDRAM and are not affected.
- **For a porter:** put what the machine waits for in SDRAM or block RAM first. If it must be DDR, work out the longest wait
  the machine allows before writing RTL, and compare it with the table below.

## 2. Measured latency

`ddrlat`, a test core with one 64-bit client at 125 MHz: 65,536 random reads for each length, 2^20 single writes, with
the scaler showing 640x480. All data was checked, with no errors. `DDRAM` is the HPS memory, shared with Linux and the
scaler. `DDRAM2` is the fabric's own LPDDR4.

| Mean [M] | DE10, HPS DDR3 | HPS DDR, plain | Fabric LPDDR4, plain | HPS DDR, `_LL` | Fabric LPDDR4, `_LL`, `_FAST` 200 MHz | Fabric LPDDR4, best case |
|---|---|---|---|---|---|---|
| 8-byte read | 156 ns | 436 | 387 | 387 | 263 | **209** |
| 32-byte read, to the last word | 172 ns | 457 | 409 | 410 | 286 | **232** |
| 128-byte read, to the last word | 276 ns | 556 | 506 | 507 | 381 | **338** |
| Single writes in order | 16.5 ns | 72 | 45 | 16 | 16 | **16** |
| Single writes at random addresses | 17.8 ns | 73 | 45 | 29 | 16 | **16** |
| N64-like mix, clocks a round | 403 | 991 | 772 | 568 | 488 | **459** |

Every figure is measured, none simulated. "Plain" is the framework's `ddr_axi4`, which a core gets when it sets none
of the macros. The macros are `MISTER_DE25_DDRAM_LL` for the HPS DDR and `MISTER_DE25_DDRAM2_LL`, `_FAST` and `_AP`
for the fabric LPDDR4.

"Best case" is all three, with the controller's port at 267 MHz, the memory at 1333 MHz and rows closed after short
reads. 1333 MHz is
the FPGA's rated maximum for this memory, so there is no margin above it.

## 3. Where the time goes

A 32-byte read before the change, by stage. Only the totals are measured directly; the stages are calculated from the
RTL, the memory's datasheet and probe runs at two memory clocks.

| Stage [C] | `DDRAM2` | `DDRAM` | Whose |
|---|---|---|---|
| Request path and clock crossing | 53 ns | 53 ns | ours |
| Controller logic on our 100 MHz clock | 129 | in the next rows | the controller, at our clock |
| Controller's fixed pipeline | 91 | 335 with the DRAM and controller logic | hard logic |
| DRAM: close a row, open a row, read | 67 | | physics |
| Return path and clock crossing | 46 | 46 | ours |
| Four words to the core | 24 | 24 | the port's width, as on the DE10 |
| Total | 410 (measured 409) | 458 (measured 457) | |

- **Why a dedicated controller is not faster.** It removes waiting behind other users, not the length of one access. It is
  built for large, overlapping transfers, and a core that asks for 32 bytes and waits cannot use that.
- **Bandwidth was capped by our clock too.** 32 bytes at 100 MHz is 3.2 GB/s. The chip's peak is 8.5 GB/s at 1066 MHz.
- **The HPS memory's settings are in the boot image.** Nothing here changes them.

## 4. Does it matter in games?

### Frame rates

Eight N64 games ran their own intros and demos on both boards, with no input and 16 readings of the core's frame counter
each. The DE10 ran them again with the core's "DDR3 Delay" option holding each 32-byte read to at least 416 ns.

| Scene, frames a second [M] | DE10 | DE10, reads slowed | DE25 |
|---|---|---|---|
| Super Mario 64, Mario's face | 27.8 | 19.9 | 19.9 |
| Perfect Dark, first in-game scene (few readings) | 15.8 | 11.3 | 12 |
| F-Zero X, demo race (opponents vary) | 59.9 | 55.9 | 55.7 |
| Ocarina of Time, Wave Race 64, Banjo-Kazooie | 20 | 20 | 20 |
| Star Fox 64; GoldenEye's 3D scenes | 30 | 30 | 30 |

The two boards ran different versions of the core. The two DE10 columns did not, and they show the same loss, so read
latency is the cause. Scenes with time to spare hide it.

| Shortest 32-byte read allowed on the DE10 [M] | Mario's face | Perfect Dark | F-Zero X |
|---|---|---|---|
| none (172 ns mean) | 27.8 | 16.3 | 59.9 |
| 224 ns | 26.4 | 16.5 | 59.9 |
| 288 ns | 21.1 | 14.3 | 59.8 |
| 352 ns | 19.9 | 12.3 | 58.8 |
| 416 ns | 19.9 | 11.3 | 55.9 |

Parity with the DE10 therefore needs about 220 ns.

### Frame rates with the new port

The same scenes, method and board with the two test builds described below:

| Scene, frames a second [M] | DE10 | DE25 before | Build A | Build B |
|---|---|---|---|---|
| Super Mario 64, Mario's face | 27.7 | 20.0 | 25.2 | 20.7 |
| F-Zero X, demo race | 59.5 | 57.2 | 59.5 | 59.7 |
| Perfect Dark, in game (two or three readings) | 15.7 | 12 | 16.7 | 15.0 |

The other five games ran as before. Build B is slower than A in Mario's face because its cache lines load at the console's
pace. Whether a console also shows about 20 there is not known: no published figure was found.

### Against a real N64

[nemu64-test](https://github.com/thelemmy/nemu64-test) times single CPU instructions and carries the values its author
expects from a console. Both boards ran it. CPU cycles of 10.7 ns, median:

| CPU read | Console | DE10 [M] | DE25 [M] | Test build A [M] | Test build B [M] |
|---|---|---|---|---|---|
| Uncached word | 32 (36 in the bank the video uses) | 33 | 48 | 33 | 33 |
| Data cache line | 41 to 42 | 34 | 49 | 34 | 42 |
| Instruction cache line | 43 to 47, derived from the CPU's manual | 32 | 48 | 34 | 43 |
| Data line, old one written back first | not published | 68 | 83 | 70 | 74 |

- Build A is the N64 core with the best-case port. Build B adds a minimum wait for each kind of read, set to the console's
  figures. Both met timing at the first attempt, with 94 and 95 % of the logic used.
- The DE10 core uses one minimum wait for every read, so it loads cache lines faster than the console.
- The console's deadline at the memory port [C] is 216 to 232 ns for a word, about 300 ns for a data line and 330 to 375
  ns for an instruction line. The best case measured 209 and 232 ns.

**Graphics.** [RDP-Timing-Tests](https://github.com/Thar0/RDP-Timing-Tests) fills a 320x240 rectangle in 100
configurations. The core lacks the counters the test reads, so a CPU timer stood in. That is a guide against the console and
an exact comparison between the boards.

| Mean time against the console [M] | DE10 | DE25 |
|---|---|---|
| Video off: average, worst | 26 % faster, 2 % slower | 26 % faster, 9 % slower |
| Video on: average, worst | 35 % faster, 2 % faster | 34 % faster, 2 % faster |

With its reads held to 416 ns, the DE10 gave the same averages and extremes to within 0.01 % [M]. Its CPU reads slowed to
50 cycles for a word and 52 for a line, much like the DE25's. Test builds A and B gave the released DE25 core's figures
exactly. So neither read latency nor faster writes change long fills, and the DE25's small deficit there is unexplained.

Small triangles, texture loads and RSP DMA were not measured. The frame-rate loss comes from CPU reads or from those.

## 5. Every option considered

Read gain is for a random 32-byte read on `DDRAM2`, unless stated.

| Option | What it speeds up | Gain | Cost and risk | Verdict |
|---|---|---|---|---|
| Shorter clock crossings | our request and return paths | 47 ns [S] | no extra logic on `DDRAM2` | **Built** |
| Merged, posted writes | writes, and reads queued behind them | 45 to 16 ns a write [M] | the HPS sees a write a few clocks later | **Built** |
| Controller port at 200 MHz | controller logic, crossings | with the two above, 409 to 286 ns [M] | one more PLL output | **Built** |
| Port at 267 MHz, memory at 1333 MHz, early row close | the same, plus the pipeline and DRAM | 286 to 232 ns [M] | the memory runs at the FPGA's limit | **Built**; N64, Minimig and 3DO ship with it |
| Port at 320 MHz | controller logic | about 10 ns [C] | almost no timing margin | Out for now |
| Raise the shared 100 MHz clock | everything on it | about 20 ns [C] | closes at 119 MHz in the N64 and 112 in the Minimig | Out |
| New port on the HPS memory | our paths, writes | 457 to 410 ns, writes 72 to 16 [M] | 600 to 750 ALMs [E]; the scaler loses its strict priority | Built; use where a core needs it |
| HPS memory port at 200 MHz | controller logic | about 75 ns more [S] | the scaler shares the port | Later |
| Read cache in block RAM | repeated short reads | a hit skips the memory | 300 to 500 ALMs [E]; coherency; hit rate unknown | Only if a core still needs it |
| Read-ahead | in-order streams | the later blocks of a stream | wrong guesses delay other reads | Only if a core still needs it |
| Several reads in flight | cores that issue them | none while a core waits for each read | needs core changes | Out |
| Critical word first | nothing | none: 32 bytes arrive in one beat | | Out |
| Time debt: a late read is repaid by later quick ones | cores with a fixed minimum wait | averages out late reads | a core change; needs a cache to repay from | Reserve |
| Console waits for each kind of read | accuracy, not speed | closer to a console than one wait for all | a small N64 core change | **Built**; on in `de25-n64-20261225` |
| On-board SDRAM as N64 main memory | CPU reads | about 200 ns [C] | 250 MB/s at 125 MHz; the console had about 560 | Out |
| On-board SDRAM and add-on module as 32 bits | CPU reads | about 136 ns [C] | everyone needs the module; graphics slower than the DE10 | Out |
| SDRAM copy for CPU reads only | CPU reads | lost when the graphics side is busy | must take every write | Out |

### By kind of traffic

| Traffic | What helps | What does not |
|---|---|---|
| One short random read | crossings, port clock, memory clock, early row close | write merging, read-ahead |
| The same data read again | a cache | |
| An in-order stream of short reads | all of the above, and read-ahead | early row close within one row |
| Long bursts | nothing much: the 64-bit port sets the pace | crossings, a cache |
| Writes in order | merging and posting | a cache, read-ahead |
| Scattered writes | posting, a faster port | merging |
| Mixed graphics traffic | write merging most, then latency | |

### By core

| Core | What waits on DDR | What helps | Where latency does not matter |
|---|---|---|---|
| N64 | CPU cache misses, RSP and RDP reads | the new port, best case | below the core's minimum wait; long video fetches |
| PSX | graphics memory: textures and single pixels | the new port and merged writes; the fast clock is not available with its framebuffer option | main memory is in SDRAM |
| Minimig (Amiga) | fast RAM | the new port: about 417 to 295 ns at its clock [S] | chip RAM is in SDRAM |
| ao486 (planned) | cache misses, many single writes | merged writes most; guest RAM on `DDRAM2`; a larger second-level cache | code that stays in the caches |
| Saturn (planned) | both CPUs wait on work RAM | not enough by itself: keep work RAM in SDRAM, which needs the add-on module | CD and cartridge data |
| NES, SNES | nothing | nothing needed | the whole core |
| Scaler | line fetches | nothing needed; it buffers lines | average latency |

## 6. Rules

- **Coherency.** The new port keeps no read data, so it cannot return stale data. A cache or read-ahead could. They must
  write through and must never cover memory the HPS writes.
- **Not faster than the original.** A cache hit could beat the original machine. A core with no minimum wait of its own
  needs one added in front of the cache.
- **Look at the client before switching the new port on.** One that takes data only while `BUSY` is low, or can drop a write
  burst at a reset, is not safe with it ([`de25-memory-interfaces.md`](de25-memory-interfaces.md#7-rules-for-a-ddr-client)).
- **Off means unchanged.** Each part has its own macro. With the macros off the framework builds as before.
- **The boot image does not change.** The fabric memory's settings travel in the core image. The HPS I/O hash must still
  equal the boot image's.

## 7. What ships, and the way forward

All on the fabric LPDDR4, `DDRAM2`. No released core uses `ddr_ll` on the HPS DDR.

| Core, release of 2026-12-25 | `_LL` | `_FAST` | `_AP` | Memory clock |
|---|---|---|---|---|
| N64, Minimig, 3DO | yes | 267 MHz | yes | 1333 MHz |
| X68000 | yes | 200 MHz | no | 1067 MHz |
| PSX | yes | no: it does not go with its framebuffer option | yes | 1067 MHz |
| CDi | yes | no | no | 1067 MHz |

Read from the project files. The release notes say what was tried on the board: N64 and PSX with sound, the others only to
start.

1. **N64:** the release has the console's waits (`N64_DE25_CONSOLEWAITS`), as build B, and "Drawing Speed" set to Console.
2. **Check Mario's face against a real console.** At about 20 frames a second, build B is right. Nearer 30, something else
   in the core is slower than the console.
3. **Cache or read-ahead only if step 2 shows a need,** after a counter in the core has measured real hit rates.
4. **Minimig and PSX** on the new port are released. A comparison with the DE10 on the board, before and after, is
   still owed. On a model of the fabric LPDDR4, PSX's drawing takes 8 to 13 % less time than with the plain port and
   stays slower than the DE10 [S]. Minimig's random fast-RAM miss goes from 444 to 274 ns, against 201 on the DE10 [S,
   on fitted models]. PSX fits with it at 44,841 ALMs, 96 %, after logic was saved in the core and with Quartus' area
   mode.
5. **ao486 and Saturn** need their studies revised with these figures before any port starts.

## 8. What is not known yet

- How the best-case port behaves over hours and temperature. The measured test builds ran for under an hour on one
  board, and no long run of the releases is recorded.
- Frame rates and latency of the released cores with the port. The card's release notes still say that N64 runs some
  scenes slower than on the DE10.
- `DDRAM` with the new port under a 1080p scaler load.
- The time from a write to its answer on the fabric LPDDR4. A read behind a write to the same line waits for it.
- Console figures for a cache line that must first be written back (DE10 68 cycles, build B 74), and for RSP DMA.
- Real play. The frame rates come from intros and demos.
- DE10 latency at other core clocks. Only 125 MHz was measured.
