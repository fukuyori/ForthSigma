# Z80 (a CPU written in Forth)

An NMOS Z80 with all its instructions: the prefixes CB, ED, DD, FD, DD CB and FD CB, the undocumented ones, the flag bits 5 and 3, and the internal register WZ (MEMPTR). It is written in Forth only; Sigma itself is unchanged. It is the CPU of the ZX Spectrum emulator; the plan is [ZX_SPECTRUM_EMULATOR_PLAN.md](../../plans/ZX_SPECTRUM_EMULATOR_PLAN.md) (in Japanese).

Every memory access has its own T-state inside the instruction, and so has every T-state in which the CPU does not use memory. A machine can therefore add wait states for the address on the bus at that time, as the ULA of the ZX Spectrum does ("contention").

## Use

Load it from the repository root. The words are in the vocabulary `Z80`. The memory is the page table of [the 6502](../6502/README.md) (`emu/6502/bus.fs`).

```forth
INCLUDE emu/z80/z80.fs
ALSO Z80
$3E RAM C!  $2A RAM 1+ C!     \ LD A,$2A at 0
POWER-ON  CYCLES @ 1+ RUN     \ one instruction
R.A @ .                       \ 42
```

| Word | Action |
|---|---|
| `POWER-ON` `RESET` | Power on (AF and SP $FFFF, the other registers 0), reset (PC, I, R, IFF1, IFF2 and IM 0) |
| `RUN ( cycle -- )` | Runs instructions and interrupts until `CYCLES` (T-states) reaches this value; it does not stop inside an instruction |
| `R.A` `R.F` `R.BC` `R.DE` `R.HL` `R.IX` `R.IY` `R.SP` `R.PC` `R.I` `R.IM` `R.WZ` | Registers; pairs hold 16 bits |
| `R.AF'` `R.BC'` `R.DE'` `R.HL'` | The second set |
| `AF@` `AF!` `R-REG` `R-REG!` | AF as one value; the register R |
| `IFF1` `IFF2` `HALTED` | Interrupt flip-flops; 1 while the CPU waits after HALT |
| `MAP-RAM` `MAP-ROM` `MAP-IO` `IO-READ-XT` `IO-WRITE-XT` | Memory and memory-mapped I/O, as for the 6502. `IO-CYCLE` is the second T-state of the access |
| `CONTEND-PAGES` | 256 bytes, one for each page; not 0: `CONTEND-XT` runs for that page |
| `CONTEND-XT` | `( address -- )` runs at the start of each memory cycle and each cycle without memory whose address is on a marked page. It may add T-states to `CYCLES` |
| `PORT-IN-XT` `PORT-OUT-XT` | `( port -- byte )` and `( byte port -- )` for IN and OUT, called at the start of the I/O cycle with the full 16-bit port. They may add wait states to `CYCLES`; the CPU adds the 4 T-states of the cycle afterwards |
| `INT-SET ( from until -- )` | The INT line is active from T-state `from` to just before `until` |
| `NMI-SET ( cycle -- )` | An NMI at this T-state or at the first end of an instruction after it |
| `BUS-BYTE` | What the CPU reads from the data bus when it takes an interrupt in IM 0 and IM 2; 255 after `POWER-ON` |

### Interrupts

As in Fuse, the CPU looks at the INT line at the end of each instruction: an instruction that ends while the line is active is followed by the interrupt, unless it was EI. IM 1 takes 13 T-states, IM 2 takes 19, an NMI 11. The 7 T-states of INT before the pushes have no wait states. The NMI first fetches from PC and does not use the byte (4 T-states, with wait states), then has 1 T-state with IR on the bus. RETN and RETI copy IFF2 to IFF1, and unlike EI they let an interrupt come at once, as in Fuse and MAME. After HALT, PC points to the next byte; the CPU then fetches from there every 4 T-states and counts R, without reading memory, until an interrupt.

When an interrupt comes just after LD A,I or LD A,R, the flag P/V of that instruction reads 0, as on the NMOS chip.

## Limits

- IM 0 only runs an RST that is on the data bus (the bus byte AND $38 is the address). For any other byte, `RUN` stops with error -4590.
- The fetches during HALT do not reach memory-mapped I/O.

## Speed

2026-12-10, i7-8700K (Linux), `zig build -Doptimize=ReleaseFast -Dcpu=native`. The time for 20 seconds of a 3.5 MHz CPU as a share of 20 seconds, median of five runs. The program is that of the prototype, with an interrupt 50 times a second (`emu/z80/bench/mix.fs`). No wait states. **Picture and sound are not included.**

| Load | i7-8700K (Linux) |
|---|---:|
| arithmetic, subroutine, block copy, interrupts (`mix`) | 9.9% |

The prototype without the times of each access and without interrupts took 5.1%. The CPU uses about 13,000 of the 65,535 operations of Sigma's code area.

## Tests

```sh
sigma emu/z80/tests/run.fs                       # interrupts, HALT, wait states, the run loop
python3 emu/z80/tests/public.py SIGMA FOLDER      # the public data below
sigma emu/z80/tests/cpm.fs -e "S\" zexdoc.com\" CPM-RUN BYE"
sigma emu/z80/bench/mix.fs -e "ALSO Z80 20 MIX-TIME BYE"
```

- `public.py` runs the data of [SingleStepTests/z80](https://github.com/SingleStepTests/z80) (MIT License, commit `ebe1875`, not in this repository; FOLDER holds the 1,604 files of `v1`). All 1,604,000 cases agree in all registers (with WZ, the internal Q of SCF and CCF, and the state after EI and after LD A,I), in memory, and on the bus in every T-state: address, data and kind of access, also in the cycles without memory. The refresh address after each fetch is the I and R that the CPU prints at that read. The data has no interrupts and none of the ED opcodes that do nothing.
- `run.fs`: 61 checks of what the data does not cover, worked out by hand.
- `cpm.fs` runs CP/M programs that print through the BDOS only, such as zexdoc and zexall by Frank D. Cringle (GPL 2, not in this repository). zexdoc and zexall: all 67 tests OK, 46,800,001,974 T-states each, about 22 minutes each on the i7-8700K.
