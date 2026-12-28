# DE25-Nano: the processor clocks, and changing them at run time

What clocks the four CPUs, what can be changed while Linux runs, and what a change can break.
Neighbours: [`de25-kernel-config.md`](de25-kernel-config.md) §4.1 (the kernel options),
[`de25-uboot.md`](de25-uboot.md) §8 (the TF-A patches),
[`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) (how a core reaches the FPGA).

**Status as of 2026-12-24**, measured on one board. Both setups below work. Core loads hung now and
then under setup 2; the cause was a deadline inside the SDM, not a clock (§5), and TF-A patch 0004
fixes it.

## 1. The clock tree

The HPS has two PLLs of its own, both fed by the 25 MHz `osc1`. They are not FPGA PLLs, and no
core uses them. Each has four divided outputs, C0 to C3.

| Output | Setup 1 (the SPL's, from Terasic's handoff) | Setup 2 (rated speeds) | Feeds |
|---|---|---|---|
| Main PLL | 3200 MHz | 2800 MHz | |
| main C0 | /4 = 800 | /3 = 933, /2 = 1400 | the A76 pair (CPU 2, 3) |
| main C1 | /4 = 800 | /7 = 400 | setup 1: the A55 pair (CPU 0, 1); EMAC-B, which is unused |
| main C2 | /6 = 533 | /3 = 933 | the DSU: the shared L3 cache; the CCU runs at half of it |
| main C3 | /8 = 400 | /7 = 400 | the NoC: SD, USB, UART, timers |
| Peripheral PLL | 3000 MHz | 2500 MHz | |
| peripheral C0 | /5 = 600, unused | /3 = 833, /2 = 1250 | setup 2: the A55 pair |
| peripheral C3 | /6 = 500 | /5 = 500 | Ethernet, and the PSI reference: the SDM's link to the HPS |

The limits are Quartus's for speed grade 4: 1400 MHz (A76), 1250 MHz (A55), 933 MHz (DSU). The
board has no voltage scaling, so a lower speed saves little power.

Setup 2 is a TF-A patch by Ruben Aparicio (@raparici). BL31 programs both PLLs once, before any
other CPU or U-Boot runs.

## 2. Speed, and which CPUs are the fast ones

**The CPUs run at top speed all the time** (owner, 2026-12-28; the kernel's `performance` governor). The card
`de25-test-20261226` still starts at the lower speeds. Measured on that card, menu loaded, each job held on one pair:

| Job | A76 pair, 933 to 1400 MHz | A55 pair, 833 to 1250 MHz | A55 time against A76, both at top speed |
|---|---|---|---|
| unpack gzip | 0.51 to 0.34 s | 1.16 to 0.77 s | 2.3x |
| unpack xz | 0.51 to 0.36 s | 0.92 to 0.62 s | 1.7x |
| compress gzip | 0.43 to 0.29 s | 0.97 to 0.65 s | 2.2x |
| start Python, five times | 0.73 to 0.59 s | 1.89 to 1.48 s | 2.5x |

- **No gain:** reading the SD card, and loading a core (about 2.12 s in the SDM at either speed).
- **`schedutil` gave the same gain.** Constant speed was chosen because it is simpler and costs almost no heat.
- **The fan does not change.** Its controller was read by a bench core. The duty stayed at the 30 % minimum, 4390 to
  4560 rpm, idle and with four busy CPUs, at both speeds. The die was 38.0 °C busy at the low speed and 38.5 °C at the
  top one. The controller's own reading was about 17 °C above the die's, so its curve starts near 51 °C.

**Linux is told which CPUs are the fast ones.** Mainline's device tree has neither `cpu-map` nor `capacity-dmips-mhz`,
and the kernel reads the second only if the first is there. So all four CPUs
had the same `cpu_capacity`, and a single job landed on an A55 as readily as on an A76. Our device tree gives 1024 for
the A76 and 530 for the A55, per MHz. The jobs above give 1.5 to 2.2 for that ratio; ours is 1.93.

Measured on the board, top speed, the same `gzip` job 15 times with no pinning: before, 14 of 15 ran on an A55 (0.65 s);
after, all 15 ran on an A76 (0.30 s). With four busy processes, `Main`'s menu thread waited 75 ms in 8 s for a CPU, against
62 ms before. `Main` pins its own threads, so this does not move them.

## 3. Changing speed while Linux runs

`linux-patches/0106` is a small cpufreq driver. For one pair of CPUs it:

1. sets the pair's bypass bit, which puts it on the 12.5 MHz boot clock;
2. waits until the clock manager is idle;
3. writes the new divider, and waits 2 µs;
4. clears the bypass bit and waits again.

Altera documents no such sequence that we could find. This one is from the register descriptions
in U-Boot and TF-A, and from the tests in §4. The PLL itself never changes at run time.

**Register trap.** Linux's `clk-agilex5.c` has the source registers of the CPU clocks wrong. U-Boot
and TF-A have one per pair: `CORE01CTR` at 0x100 and `CORE23CTR` at 0x104, then `CORE2CTR` at
0x108 and `CORE3CTR` at 0x10C. The board agrees: changing 0x100 alone moved both A55s.

**Do not read the clock manager's address range blindly from Linux.** The board went silent during
a `devmem` walk over it, at or just after 0x10D100E4, which no source we have defines. Use
`/sys/kernel/debug/clk/clk_summary`.

## 4. Test results

Each run: random speed changes on both pairs, four CPUs hashing data, SD card reads with the
cache dropped, and a core load about every 10 to 14 s.

| | Setup 1, 800 / 1067 MHz | Setup 2, 833 to 1250 / 933 to 1400 MHz |
|---|---|---|
| Measured top speed | 1057 MHz (A76), about 1030 (A55) | 1387 MHz (A76), about 1210 (A55) |
| Speed changes | 17,752 in 15 min, no error | 15,800 in 10 min, no error |
| Data errors | none | none |
| Core loads, without TF-A patch 0004 | 63 of 63 | hung at load 16, load 2 and load 27 in three runs |
| Core loads, with it | not run | 64 of 64, 64 of 64 (DSU at 560), 65 of 65 and 52 of 52 (DSU at 933) |
| Highest temperature | 39 °C | 43 °C |

*2026-12-28,* on the published card: 198 of 198 loads over 25 minutes with 44,228 speed changes, then 10 minutes at
constant top speed with every load good; no data error; at most 42.1 °C.

The runs with the patch loaded NES, SNES, PSX and the menu. The last one used the image as it ships.

**The shared cache's clock matters for main memory.** Measured at the CPUs' top speed, 32 MiB of random reads for
the delay:

| | DSU 560 MHz | DSU 933 MHz |
|---|---|---|
| A76: delay to DDR | 430 ns | 338 ns |
| A76: copy / read | 2.4 / 4.1 GB/s | 3.4 / 6.0 GB/s |
| A55: delay to DDR | 465 ns | 361 ns |
| A55: copy / read | 1.4 / 2.0 GB/s | 2.0 / 2.6 GB/s |

This is the CPUs' path only. The FPGA reaches HPS memory by its own port, which was not measured here.

**Open, and not a clock problem as far as we know:** in runs that loaded N64 and PSX often, about 1 load in 50 of those cores
ended with the FPGA programmed but its own LPDDR4 never reporting ready, and `Main` then refused every later load until a
restart. The cores without that memory never did this. The framework has a guard against the likely cause since
2026-12-24; no count of loads with it is recorded ([`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md#a-start-that-never-ends)).

## 5. Why core loads hung

**The SDM needs the second data block before it has finished the first.** If the second is late, it
never answers a block again.

- `BL31` sends a core to the SDM in blocks of up to 512 KiB, at most four at a time. A message holds only the
  block's address; the SDM fetches the data from HPS memory.
- The SDM takes about 9 to 11 ms for the first block.
- Stock `BL31` sends each block only when Linux delivers the next one. So the second block's arrival
  depends on how soon Linux gets processor time.

| Measured | Second block sent after | Result |
|---|---|---|
| 11 good loads | 1.0 to 7.9 ms | all good |
| Two hung loads | 10.0 and 10.6 ms | the SDM had answered the first block already |
| Every block delayed by 15 ms on purpose, stock behaviour | 15 ms | hung at the first load, three times out of three |
| The same delay, blocks held and sent together (the fix) | together with the first | 6 of 6 good |

So the clocks were not the cause. Setup 2 changed the timing enough to miss the deadline more often, and
busy CPUs do the same. Any setup is exposed without the fix. An earlier version of this page suspected the peripheral
PLL; that was wrong.

**What a hang looks like.** The SDM still answers one status request, then takes no more commands. A
reboot does not help, because the reset request goes through the SDM: only a power cycle does.

**The fix**, in TF-A patch `0004` ([`de25-uboot.md`](de25-uboot.md) §8):

1. `BL31` holds the blocks until it has four, or until Linux asks for completions, and sends them together.
2. If nothing completes for 4 s, it sends `CANCEL`. The stopped SDM answers that, if it is the first
   command it gets, and then works again.
3. It then forgets the failed load's blocks and refuses late ones, so that Linux's thread does not wait
   for ever.

Kernel patch `0107` clears the FPGA driver's old error flag, which made the first load after a failed
one fail too. It has run in normal loads; that exact case has not been repeated with it.

## 6. Method, for the next mailbox problem

- TF-A keeps the last 1024 mailbox events (time, message header, all four queue pointers) in a
  ring, and a private SMC reads them out. A test module calls it. Reading does not disturb a load.
- A second SMC sends any argument-less command to the SDM, such as `CONFIG_STATUS`. Its reply can be
  taken by the thread that waits for the core load; the time stamps still show that it came.
- This was a debug build. It is not in the image.
