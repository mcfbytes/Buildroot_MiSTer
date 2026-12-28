# DE25-Nano: checking a port before its first build

A Quartus Prime Pro build of a DE25 core takes 10 to 20 minutes or more, needs a licensed machine, and often succeeds
with a wrong core. Free tools find most of those faults in minutes. This page says which tools work, how to make a
bench that proves something, and what to run before the first build. The board side is in
[`de25-bench-methods.md`](de25-bench-methods.md); the faults themselves are in
[`de25-porting-lessons.md`](de25-porting-lessons.md).

**Status, 2026-12-28.** Written from the simulation work on the first released cores, on the framework, and on the
ports in [MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports). Those 64 ports have since been built and
start on one board; most have not been tested further. What this page calls a result is a result of a simulator or
another free tool, unless it says otherwise.

## 1. The tools, and what each one misses

| Tool | Use it for | What we saw |
|---|---|---|
| Icarus Verilog **12** | the framework's own benches, SDRAM controllers | A newer development build refuses some of the framework's text ("declared after use" and more), so a failure there alone is not a design fault. Version 12 refuses `x = c ? ENUM_A : ENUM_B` on an enum variable ("requires an explicit cast"), which is legal: add the cast in the script's copy, on both texts. Its "sorry: constant selects in always_*" lines are harmless |
| GHDL **7** (7.0.0-dev used) | VHDL analysis, and `ghdl --synth` to turn VHDL into Verilog for a mixed design | GHDL 5.0.1 wrote Verilog that Verilator refuses: a net named `do`, and nets used before their declaration |
| Verilator **5** | whole-core lint, long benches | It reports **neither a net used above its declaration nor a net with two drivers**. Both were planted, and both passed |
| slang, and yosys with the slang plugin | the two faults Verilator misses | About 1 to 15 s for a whole `emu` |

Use slang twice: once strictly, for names used before their declaration, and once relaxed, so that yosys can look at
the drivers:

```
slang --lint-only ...                                    # strict: "used before its declaration"
yosys -m slang -p "read_slang --allow-use-before-declare --top emu ...; hierarchy; proc; check"
```

`check` then names each undriven and each multiply driven bit. A loop variable shared by several `for` loops appears as
"multiple drivers" and is harmless. Accept such lines by file and name, never by switching the check off.

**Mixed designs.**

- A netlist from GHDL or yosys is Verilog-2005, where `do`, `break` and `packed` are ordinary names. Verilator reads
  `.v` as SystemVerilog. Wrap the netlist in `` `begin_keywords "1364-2005" `` and `` `end_keywords ``.
- Analyse the VHDL in the version the project file sets. A core that sets none is VHDL-93 in Quartus; in VHDL-2008,
  `release` is a reserved word.
- Give the simulator the include and search paths the `.qsf` has, then check that the `.qsf` really has them.
- Replace `altera_syncram` by a model or a black box in the script, never in the core.
- Verilator reports an unconnected **output** as `PINMISSING` too. Fail on inputs only. A net narrower than the
  output that drives it is `WIDTHEXPAND`, not `WIDTHTRUNC`.

**What these tools cannot show.** They do not build what Quartus builds. The classes in
[`de25-synthesis-differences.md`](de25-synthesis-differences.md), the contents of a ROM in the image, RAM inference,
PLL sites and timing need a Quartus run. Two faults that no simulation of the source showed, found on the board in
December 2026:

- **CDi's black picture from a disc.** Quartus moved a FIFO's read pointer into the block RAM, where it has no known start
  value. The framework's build lists such RAMs in `<rev>.addrreg.txt`.
- **The Mega Drive's hiss.** Quartus Prime Pro converts a negative decimal constant wrongly
  ([`de25-synthesis-differences.md`](de25-synthesis-differences.md#negative-decimal-numbers)). A simulation of the
  netlist beside the RTL shows it.

## 2. A bench that proves something

1. **Plant faults.** Change one line of the design, and the bench must fail. A bench that never failed has shown nothing.
2. **Run the unchanged design first, with the faults' own run length.** One bench failed every fault because it also
   failed the good design in short runs.
3. **Check why a fault fails.** Count it only when the bench printed the mismatch you expected, not on a build error or a
   timeout. Check that the edit matched a line, and that the line is ever used.
4. **Print what was covered:** reads that met a busy port, writes that met a refresh, instructions executed. In one of
   the framework's DDR benches a flag had kept a directed test from writing anything, and it had passed for weeks.
5. **Compare with the data sheet, not only with the DE10's text.** Lockstep with the DE10 copies the DE10's
   violations ([`de25-porting-lessons.md`](de25-porting-lessons.md) section 3.1).
6. **Drive inputs away from the clock edge.** An input set in the wrong half of the clock was taken twice, and it looked
   like wrong read data from the design. The first run of a new bench is a test of the bench.
7. **Give relaxed paths their real time.** For each multicycle path in the SDC, delay that input in the bench by just
   under the allowed time: the answers must not change. With one clock more it must fail.

A Python model is a good way to find a design. It is not evidence for the RTL.

### Models that found faults

| Model | What it must do |
|---|---|
| SDRAM | Check every limit in the table of [`de25-porting-lessons.md`](de25-porting-lessons.md#31-sdram) in nanoseconds, tRFC at 80. Check command and data hold, not only setup. Check DQ only at a WRITE. Report when the FPGA and the chip drive DQ together. Count each auto-precharge that starts before tRAS, and have a switch that does not grant the chip's lockout. Refuse LOAD MODE with a bank address other than 0, and a start without its wait and refreshes. Count refreshes in every 64 ms, downloads and pauses included. Start it once filled with another core's data, not only with zeros: the real chips keep theirs over a core load, and the cause of the TI-99/4A's cyan screen was found this way |
| SDRAM clock | Give the clock, command and data paths a board delay, and run several values of it |
| DDR port | Hold BUSY high at random, now and then for 30 µs or more (28.5 µs was measured on the HPS DDR's port, on the scaler's side). Try BUSY high and low while read words arrive. Obey the order rules of the port in use. Count the beats of a write burst, so that a cut burst shows |
| Host | Send downloads at the core's real gap, write a file straight after another, change the menu's reset at any moment. Answer block requests late, and after the guest has gone on to its next command. Send a mount as soon as the shell reports `released` |
| Resets | At a random clock of every kind of transfer, then use the memory again |
| PLL and selector | Lock late, stop the outputs during a switch, start the two clocks at several phases |
| RAM forms | Compare with the vendor's simulation model at every port shape the core uses, collisions included |

## 3. Running many simulations on rented machines

The slow benches run well on short-lived cloud machines. What mattered:

- **Send the job with everything it reads:** the core's tree at one commit, the bench, the exact simulator versions. A bench
  that finds another version on the machine gives another answer.
- **Never send a Quartus licence, a ROM or a BIOS file.** The simulations need none of them.
- One job for each CPU, less one. Give every job a time limit of its own.
- Collect the exit code, the PASS line and the end of the log. A job without a PASS line has failed, also when its exit
  code is 0. Compare the number of results with the number of jobs.
- Copy the results off, then delete the machine. Give the watcher a time limit, and look at the list of machines at the
  end: a forgotten one goes on costing money.
- Try each script once with a tiny setting first. Most first failures are the script's.

## 4. Checklist before the first build

The commands are in the framework's [de25/README.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/de25/README.md).

| # | Check | Tool |
|---|---|---|
| 1 | The core's own text without `MISTER_DE25` is upstream's | the core's `de10_same` script |
| 2 | Nothing the core had changed in `sys/` was lost at the framework import ([`de25-porting-lessons.md`](de25-porting-lessons.md#214-what-a-framework-import-can-replace)) | a diff against the framework's history |
| 3 | Every SDC file and active macro of the DE10 project is carried over, or left out with a reason. Look in the `.qsf` as well as in `files.qip` | `port-check.py --pre`, and by hand |
| 4 | The traps and the pin banks | `fetch-baseline.sh`, then `lint-a5.sh --strict` |
| 5 | Names used before their declaration, nets with no driver or two, nets assigned in an `always` block | slang, yosys |
| 6 | The whole `de25_top` elaborates with the core's own macros | Verilator, with the VHDL through GHDL |
| 7 | The SDRAM controller on a strict model, with a phase sweep | Icarus or Verilator |
| 8 | Each RAM form against the vendor's model | the same |
| 9 | Every DDR client with long waits and resets | the same |
| 10 | A region or clock switch under traffic, memory contents compared before and after | the same |
| 11 | Downloads at the chosen gap, through the real `hps_io` | the same |
| 12 | An estimate of ALMs and M20K, to compare the first fit with | by hand |

`tb/de25/all.sh`, `tb/static.sh` and the Template's `de10_same.sh` need the Template's sources or history. In a core's
repository they cannot pass, so run them in the Template.

**After the first synthesis**, before trusting an image: section 1, step 12 of
[`de25-porting-lessons.md`](de25-porting-lessons.md#1-the-porting-checklist).
