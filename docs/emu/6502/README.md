# 6502 (a CPU written in Forth)

An NMOS 6502 without decimal mode, as in the NES. It is written in Forth only; Sigma itself is unchanged. This is the CPU and its memory: the picture is in [emu/nes](../nes/README.md). The plan is [EMULATOR_CPU_PLAN.md](../../plans/EMULATOR_CPU_PLAN.md) (in Japanese).

## Use

Load it from the repository root. The words are in the vocabulary `M6502`.

```forth
INCLUDE emu/6502/6502.fs
ALSO M6502
$A9 $8000 RAM + C!  $2A $8001 RAM + C!   \ LDA #$2A
$8000 $FFFC RAM + W!                     \ start address
POWER-ON  CYCLES @ 1+ RUN                \ one instruction
R.A @ .                                  \ 42
```

| Word | Action |
|---|---|
| `POWER-ON` `RESET` | Power on, reset |
| `RUN ( cycle -- )` | Runs instructions and interrupts until `CYCLES` reaches this value; it does not stop inside an instruction |
| `R.A` `R.X` `R.Y` `R.S` `PC@` `P@` `P!` | Registers and flags |
| `MAP-RAM` `MAP-ROM ( host page count -- )` | Memory for pages of 256 bytes; writes to ROM go to the I/O word |
| `MAP-IO ( page count -- )` | Makes pages I/O |
| `IO-READ-XT` `IO-WRITE-XT` | Variables for the I/O words `( address -- byte )` and `( byte address -- )` |
| `IO-CYCLE` | Inside an I/O word: the cycle of this access |
| `NMI-SET` `IRQ-SET ( cycle -- )` | Interrupt at this cycle; give future cycles in advance. One NMI at a time |
| `NMI-CANCEL ( cycle -- )` | Drops at once an NMI that is set for this cycle or later |
| `IRQ-CLEAR ( cycle -- )` | Makes the IRQ line inactive. It cannot be set in advance: call it when it happens, from the I/O word with `IO-CYCLE @` |
| `STALL ( cycles -- )` | Stops the CPU after the current instruction, as for sprite DMA |

Pages 0 and 1 (zero page and stack) are always the first 512 bytes of `RAM`.

## Limits

- The 151 official opcodes and 93 unofficial ones. The 12 that stop a real CPU (`$02`, `$12`, `$22`, `$32`, `$42`, `$52`, `$62`, `$72`, `$92`, `$B2`, `$D2`, `$F2`) throw `-4500`, and `PC` points to them.
- The unstable ones behave as in the public data below: XAA and LXA use the constant `$EE`; SHA, SHX, SHY and TAS AND the value with the high byte of the address plus 1, and when the index carries that value becomes the high byte. Real chips differ here. When a DMA comes in the cycle before their write, a real NES leaves out that AND; this one does not.
- Instruction bytes that the CPU reads and discards are not passed to I/O. Only code inside I/O pages could notice.

## Speed

2026-12-08, a build with the settings of the 0.14.0 release (on the Ryzen the released 0.14.0; CPU use just before and after was about 20%; the M5 was measured on 2026-12-09). The time for 20 seconds of the NES CPU (1.789773 MHz) as a share of 20 seconds, median of five runs. All but `mix` include 60 NMIs a second. **Picture and sound are not included.**

| Load | i7-8700K (Linux) | Ryzen 7 7700 (Windows 11) | Apple M5 (macOS) |
|---|---:|---:|---:|
| arithmetic, subroutine, branches (`mix`) | 5.5% | 4.1% | 2.6% |
| memory copy (`copy`) | 5.2% | 3.9% | 2.1% |
| random branches (`branch`) | 6.1% | 4.8% | 2.9% |
| waiting on an I/O register (`wait`) | 7.6% | 6.2% | 3.1% |

The goal was one third. On the i7 `mix` runs about 9 million instructions a second. The CPU uses about 7,900 of the 65,535 operations of Sigma's code area.

## Tests

```sh
sigma emu/6502/tests/run.fs
python3 emu/6502/tests/compare.py SIGMA 1000 1
python3 emu/6502/tests/public.py SIGMA FOLDER
sigma emu/6502/bench/loads.fs -e "20 ALL-LOADS BYE"
```

- `compare.py` compares all opcodes, the cycles of I/O and interrupts at random times with a separate model in Python.
- `public.py` uses `nes6502/v1` of [SingleStepTests/65x02](https://github.com/SingleStepTests/65x02) (MIT License, not part of this repository). All 2.44 million cases of the 244 opcodes agree; bit 4 of P (B) is not compared, because the CPU does not hold it. The data has no interrupts.
