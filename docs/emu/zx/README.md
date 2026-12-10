# ZX Spectrum 48K (written in Forth)

The ZX Spectrum 48K: the [Z80](../z80/README.md) and the ULA, with the picture, the border, the keyboard, the beeper, the wait states of the shared memory ("contention") and the floating bus. It is written in Forth only; Sigma itself is unchanged. The plan is [ZX_SPECTRUM_EMULATOR_PLAN.md](../../ZX_SPECTRUM_EMULATOR_PLAN.md) (in Japanese).

This is stage 2 of the plan: the machine. Loading snapshots and tapes (stage 3) and the window with keys and sound (stage 4) come later.

The times are those of Fuse for its 48K machine (Issue 3).

## The ROM

`emu/zx/48.rom` is the original ROM of the 48K: 16,384 bytes, SHA256 `d55daa439b673b0e3f5897f99ac37ecb45f974d1862b4dadb85dec34af99cb42`. It was taken from Debian's `spectrum-roms` package (20081224). The file `roms/48.rom` of Fuse 1.6.0 has the same hash.

Amstrad have kindly given their permission for the redistribution of their copyrighted material but retain that copyright. The ROM may not be sold, and it may only be used with emulators, not in hardware. More in [THIRD_PARTY_NOTICES.md](../../../THIRD_PARTY_NOTICES.md).

## Use

Load it from the repository root. The words are in the vocabulary `SPECTRUM`; the CPU is in `Z80`.

```forth
INCLUDE emu/zx/zx.fs
ALSO Z80 ALSO SPECTRUM
POWER                          \ the ROM of emu/zx, the RAM cleared
: PICTURES ( n -- ) 0 ?DO FRAME LOOP ;
150 PICTURES                   \ three seconds: the ROM shows © 1982 Sinclair Research Ltd
```

| Word | Action |
|---|---|
| `POWER` | Power on: clears the RAM, loads `48.rom` from the folder of `zx.fs` and starts the machine |
| `MACHINE-START` | Starts the machine with what is in memory now (a ROM of your own at 0) |
| `ROM-LOAD ( c-addr u -- )` | Loads a ROM of 16,384 bytes to 0; error -4591 if the file has another size |
| `FRAME` | One picture: 69,888 T-states, with the interrupt at its start |
| `PIXELS` | The picture: 320 × 240 bytes, a colour 0-15 each (8-15 bright) |
| `SAMPLES` `SAMPLE#` | The sound of the last `FRAME`: `SAMPLE#` samples of 16 bits, 48,000 a second |
| `KEY-ROWS` | 8 bytes, one for each half-row of keys (address line A8 to A15); bit 0 is the outer key; 0 when pressed |
| `BORDER` `ULA-BYTE` | The border colour 0-7; the last byte written to the ULA |
| `FRAMES` | Pictures since `POWER` |
| `ODD-PORT ( port -- byte )` | A deferred word for the odd ports; by default the floating bus. Stage 4 puts the Kempston joystick there |
| `RAM` `CYCLES` `FRAME-BASE` | Memory; T-states in this picture; T-states of the pictures before it |

The memory is the page table of the 6502 (`emu/6502/bus.fs`): the ROM at $0000-$3FFF, 48 KiB of RAM. Writes to the ROM are ignored.

## The ULA

- **Picture**: 69,888 T-states, 312 lines of 224. The interrupt is active for the first 32 T-states of each picture.
- **Wait states**: from T-state 14,335, for 128 T-states in each of the 192 lines of the screen, the pattern 6 5 4 3 2 1 0 0. A memory cycle at $4000-$7FFF waits at its start, and a cycle without memory waits at each of its T-states, when its address is there. This includes the cycles that have IR on the bus when I is $40-$7F.
- **Ports**, as in Fuse: the ULA answers every even port. The I/O cycle has one T-state (with a wait if the high byte of the port is $40-$7F), then for the ULA a wait and 2 T-states; for an odd port with the high byte at $40-$7F three waits with 1 T-state between them; otherwise 2 T-states. The read comes after that, and the cycle ends 1 T-state later. A write comes after the first T-state.
- **Reading port $FE**: bits 0-4 are the keys of the half-rows whose address line is low; bit 6 is bit 4 of the last write to the ULA (Issue 3); bits 5 and 7 are 1.
- **Floating bus**: an odd port gives what the ULA reads at that moment. From T-state 14,338, 16 times in each line of the screen: a byte of the bitmap, its attribute, the next byte, its attribute, then 4 T-states of 255. Everywhere else 255.
- **Drawing**: the picture shows 32 dots of border at the sides and 24 lines above and below, as Fuse does. Each group of 8 dots in a line shows the memory and the border colour as they are before T-state 8,948 + 224 × line + 4 × group (lines and groups counted from 0 at the top left of the border). So a program can change the border in the middle of a line, or the attributes between the lines of a character. Flashing colours swap every 16 pictures. The groups are drawn late, just before something they show changes, or at the end of the picture.
- **Beeper**: bit 4 of the ULA, through the model of [include/zx-spectrum-audio.fs](../../../include/zx-spectrum-audio.fs). Sample n shows the beeper as the writes before T-state n × 3,500,000 / 48,000 (counted from `POWER`) left it. The samples of a picture end at its last T-state, even when its last instruction writes to the ULA later.

## Limits

- No "snow": when I is $40-$7F, the ULA does not read the wrong bytes.
- The MIC output (bit 3) and the EAR input from a tape are not used. Tapes are loaded through the ROM in stage 3.
- Only the Issue 3 board.
- After HALT, the CPU fetches from the byte after HALT; Fuse fetches from HALT itself. The wait states differ only when the HALT is the last byte before $4000 or $8000.
- `zx.fs` loads the sound model as `include/zx-spectrum-audio.fs`, from the repository root.

## Speed

2026-12-10, i7-8700K (Linux), `zig build -Doptimize=ReleaseFast -Dcpu=native`, median of five runs: a picture at the BASIC prompt takes 3.0 ms, 15% of the 20 ms of a real picture (CPU, wait states, picture and sound; no window).

## Tests

```sh
sigma emu/zx/tests/run.fs                                 # the ROM, the keys, the times worked out by hand
python3 emu/zx/tests/test_model.py FOLDER                 # the instructions of the model against public data
python3 emu/zx/tests/compare_zx.py SIGMA [programs] [seed] [pictures]
```

- `run.fs`: 36 checks: the wait states and the floating bus at chosen T-states, the keyboard, the ROM (white border, the copyright line, the pictures counted in FRAMES, A in keyword mode gives NEW) the number of samples, a write to the ULA past the end of a picture, and no wait states past the end of the table of waits.
- `zx_model.py` is a model written apart from the Forth: a Z80 with only the instructions of the test programs, which works out everything T-state by T-state and makes the picture at the end from the list of writes. `test_model.py` checks its 268 instructions against the data of [SingleStepTests/z80](https://github.com/SingleStepTests/z80) (MIT License, commit `ebe1875`, not in this repository; FOLDER holds the files of `v1`): all 268,000 cases agree in registers, memory and the address on the bus in every T-state.
- `compare_zx.py` makes programs at random. They write the screen and the border, beep, read the keyboard and the floating bus through all kinds of ports, copy blocks, wait in loops and in HALT, and use the stack, in memory with and without wait states, with interrupts in IM 1 and IM 2 and I at $3C or $7E. After every picture it compares all dots, the samples, every value that IN read, the registers and the T-state, and at the end the RAM. 400 programs of 6 pictures and 48 programs of 40 pictures agree. 15 errors put into `zx.fs` on purpose (the wait pattern, the floating bus, the drawing times, the port timing, the EAR bit, flashing, the sound times, the keyboard rows, the attributes) were all found. A codex review found two errors that the comparison could not show (samples of the next picture made too early; reads past the table of waits); both are fixed and checked in `run.fs`.
