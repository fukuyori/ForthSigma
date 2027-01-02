# NES (an emulator written in Forth)

It runs games of the NTSC NES in a window, with sound. It is written in Forth only; Sigma itself is unchanged. The CPU is the [6502](../6502/README.md). It runs only cartridges of the kinds (mappers) 0 to 4. The plan is [NES_PLAN.md](../../plans/NES_PLAN.md) (in Japanese).

## Playing

Give an `.nes` file, or a ZIP file that holds exactly one. From the repository root, or in any folder with the full ZIP or the full Windows installer (0.15.0 or later), which hold the program in `include/emu`.

```sh
sigma emu/nes/play.fs game.nes
```

| NES | Keyboard | Gamepad (standard layout) |
|---|---|---|
| Cross | Arrows | Cross, left stick |
| A | X | Lower or right button |
| B | Z | Left or upper button |
| Select | Right Shift or Tab | Back |
| Start | Enter | Start |

F3 saves a machine state, F4 restores it, and F5 is the reset button. Esc or the close button of the window ends the game. Player 1 has the keyboard and the first gamepad, player 2 the second gamepad. While the window is not in front, no button counts as pressed.
Quick states require versions of `play.fs` and `state.fs` that include this feature. F3 and F4 are reserved and cannot be assigned to game buttons with `NES-KEY!`.

Gamepads need SDL3. The Windows packages of the full version 0.15.0 and later hold it. With 0.14.0 or older, or your own build, put `SDL3.dll` into the folder of `sigma.exe` (`scripts/install-gamepad-runtime.ps1 -DestinationDirectory FOLDER` does it). Without it the game runs with the keyboard only and says nothing. `sigma tests/scripts/gamepad.fs` shows whether a gamepad is seen.

On a gamepad of unknown layout, buttons 1 and 2 (counted from 0) are A, 0 and 3 are B, 8 and 10 Select, 9 and 11 Start.

From Forth you can change the settings.

```forth
INCLUDE emu/nes/play.fs
ALSO NES
2 SCALE !                      \ window size, 1 to 8 times (at first 3)
CHAR c 0 NES-KEY!              \ key c is A. Numbers: 0 A, 1 B, 2 Select (right Shift always works too), 3 Start, 4 up, 5 down, 6 left, 7 right
8 0 FALSE NES-PAD!             \ on a gamepad of unknown layout, button 3 (bit 3) is A
FALSE TO SOUND-ON              \ no sound (TRUE: with sound, as at first)
S" game.nes" NES-PLAY
SOUND-GAPS @ .                 \ how often the sound was interrupted in the last game
```

A slow computer leaves out no time of the game. It only shows fewer pictures, at least every third, and the sound has gaps.

## Battery-backed saves (.sav)

For a game with a battery, the 8 KiB of its memory are kept in a file beside the game: `game.sav` for `game.nes` or `game.zip`. It is written when the game ends, and every five seconds if something has changed. The file holds just these bytes, as in many other emulators. Two games with the same name in one folder use the same file. A `.sav` file of another size is never overwritten; the game then does not start.

## Quick states (.nss)

**Press F3 to save the current machine state and F4 to return to it.** This is separate from the battery-backed `.sav` file.

- The default is `game.nss` beside the ROM or ZIP, replacing its extension. There is one slot per game; each F3 replaces that file.
- A state contains the CPU, RAM, PPU scanning/rendering and sprites, APU/DMC and audio phase, scheduled interrupts, controller shift state, and mapper 0–4 banks and IRQ state.
- Restoring also rewinds battery-backed RAM. Its restored contents will be written by subsequent automatic or exit-time `.sav` saves.
- Results are printed to the console. Holding F3 or F4 does not repeat the operation. Quick states are not saved automatically on exit.

To resume after closing the application, specify the same ROM with `--load-state FILE`. ZIP games work too when the ROM contents match.

```sh
sigma emu/nes/play.fs game.nes --load-state game.nss

# Choose a file for F3/F4
sigma emu/nes/play.fs game.nes --state states/scene1.nss

# Resume from a saved scene
sigma emu/nes/play.fs game.nes --load-state states/scene1.nss

# Actual command-line help
sigma emu/nes/play.fs --help
```

`--state FILE` selects the F3/F4 file. With only `--load-state FILE`, that file is also used for later F3/F4 operations. If both are given, startup reads `--load-state` and later operations use `--state`.

The PowerShell [launcher](../../../emu/nes/run.ps1) also works from another current directory. It resolves game and state paths relative to the calling directory.

```powershell
D:\home\source\zig\forthz\emu\nes\run.ps1 -Game D:\games\game.nes -LoadState D:\games\game.nss
```

States use the Sigma NES `SIGNEST1` format, with an 8 MiB limit. Other emulators' state formats are not supported. ROM CRC32, format, length, payload CRC, major values and page mappings are checked before changing the machine. A failed load leaves the current game intact. Saves are written to a temporary file, synced and closed before replacement. Overwriting the loaded ROM/ZIP or its battery `.sav` is rejected.

For Forth use, load `emu/nes/play.fs` and select vocabulary `NES`. Call these words after loading the game, between pictures:

| Word | Action |
|---|---|
| `NES-STATE-SAVE ( c-addr u -- )` | Save to the named file |
| `NES-STATE-LOAD ( c-addr u -- )` | Restore from the named file; the same ROM must be loaded |
| `NES-STATE! ( c-addr u -- )` | Select the F3/F4 file |

Host pointers, execution tokens and OS handles are excluded. CPU page mappings and PPU rendering caches are rebuilt on load; the player restarts the physical audio queue and rebases its clock.

## Without a window

Load it from the repository root.

```forth
INCLUDE emu/nes/nes.fs
ALSO NES-PPU ALSO M6502 ALSO NES
S" game.nes" LOAD-NES
RUN-PICTURE                         \ one picture
PICTURE 1000 + C@ COLORS + C@ .     \ color (0-63) of dot 1000, counted from 0
```

| Word | Action |
|---|---|
| `LOAD-NES ( c-addr u -- )` | Reads an `.nes` file and switches on. It throws `-4601` for another format, `-4602` for another mapper or size, `-4603` for a short file |
| `CARTRIDGE! ( c-addr u -- )` | Takes the contents of an `.nes` file from memory. `NES-POWER` must follow |
| `NES-POWER` | Switches on again |
| `NES-RESET` | The reset button. Use it between two pictures |
| `RUN-PICTURE` | Runs to the end of the next picture |
| `PICTURE` `COLORS` | 256×240 bytes of color numbers, and the table from these numbers to the colors 0-63 |
| `SAMPLES#` `PULSE-SUM` `OTHER-SUM` | The number of sound samples of this picture (48000 in a second), and the samples: the sum of both pulses, and the weighted sum of triangle, noise and DMC, one cell each, times 2^20. In the vocabulary `NES-APU` |
| `BUTTONS` | Two cells, the first for controller 1. From bit 0: A, B, Select, Start, up, down, left, right |

## How it works

It computes in groups what a dot-by-dot computation would give. The picture stands still until the CPU touches a register; then it catches up to that dot. A tile of eight dots is drawn at once, and only the ends of a part are drawn dot by dot. The times of the NMI and of the sprite 0 hit are found in advance. So is the interrupt of mapper 4 (`mmc3.fs`): from the registers it knows which parts of each line read the upper half of the patterns, and it counts ahead with the same words, then puts its state back.

Sound works in the same way: it goes on when the CPU touches a sound register, and at the end of a picture. Only the times at which the output changes are computed; a sample is the exact mean of the output in its time. The interrupts of the sound unit and the times at which the DMC stops the CPU are found in advance. `sound.fs` mixes the channels with the formulas of the NES and takes away the constant part. About 50 ms of sound wait in the stream. The clock of the sound device differs a little from that of the pictures, so the number of samples is changed by at most one in 200.

## Limits

- There is no mapper other than 0 to 4 and no PAL machine. A NES 2.0 file marked PAL is run as NTSC (games that find the region themselves work; the others run 20% fast); one marked Dendy is refused. The unofficial opcodes are there (see [6502](../6502/README.md)), but not the 12 that stop the CPU: they throw `-4500`.
- Small effects of the picture unit that are left out are listed at the top of `emu/nes/tests/ppu_model.py`, such as the delay of a few dots after writes to `$2001` and `$2006`, the decay of the bus value, and color emphasis.
- The time for which the DMC stops the CPU is at the right cycle in instructions that touch I/O. In others it is added after the instruction. In and next to a sprite DMA it follows the results of blargg's `sprdma_and_dmc_dma` tests: 2 cycles in most places.
- Small effects of the sound unit that are left out are listed at the top of `emu/nes/tests/apu_model.py`. A triangle above 27 kHz stands still.
- Mapper 1: the memory at `$6000` has 8 KiB at most. With 512 KiB of program, the upper half is chosen by the first CHR register only; games write the same to both.
- Mapper 4 (MMC3): the line counter counts when bit 12 of the picture address rises after it was low for 10 dots or more. On a real NES the limit is three clocks of the CPU, so 7 to 9 dots count or not by the phase of the CPU clock. While the picture is drawn with settings that stay, low times are 4 dots or 12 and more. A difference can come when a program switches bit 12 with `$2006` with the picture off, or switches the picture on or the pattern halves in the middle of a line.
- Mapper 4: `$A001` (protection of the memory at `$6000`) is left out, and that memory is always on. MMC6 cartridges (such as StarTropics) have the same mapper number and use the register differently; the nesdev wiki gives the same advice. The interrupt behaves like the newer Sharp chips (MMC3B, MMC3C): with a reload value of 0 it comes in every line.
- At power-on the frame interrupt of the sound unit is on, as on a real NES. A program that allows interrupts without switching it off, and whose interrupt handler does not read $4015, stops there, as on a real NES (the demos `nesmas` and `StarsSE` are two). The reset button writes $00 to $4015 and the last value to $4017 again, and clears the flag of the frame interrupt.
- An address where nothing answers gives its high byte or the byte that the DMC has just read, not the value that is really left on the CPU bus.

## Speed

2026-12-09, 0.14.0 (on the i7 a build with the release settings): the time of one picture for the CPU, the picture and the sound unit together, over 600 pictures (about ten seconds of an NES), median of five runs. In brackets: the share of the 16.64 ms that a picture lasts. Two things come on top in a game. Mixing the sound takes 0.2 ms on the i7 and 0.1 ms on the Ryzen and the M5. Showing a picture in a window takes 0.2 ms on the i7 (an Xvfb screen), 0.1 ms on the Ryzen and 0.3 ms on the M5 (`bench/window.fs`, not bound to one CPU). No picture took longer than its time on the i7 and the Ryzen; on the M5 one or two did, among the first eight after the window opened.

| Program | i7-8700K (Linux) | Ryzen 7 7700 (Windows 11) | Apple M5 (macOS) |
|---|---:|---:|---:|
| Ordinary: computing, 64 sprites, scrolling (`plain`) | 3.2 ms (20%) | 2.1 ms (13%) | 1.3 ms (8%) |
| Waits for sprite 0 and splits the picture (`split`) | 3.8 ms (23%) | 2.4 ms (15%) | 1.4 ms (9%) |
| A scroll change in each line (`lines`) | 6.4 ms (39%) | 3.2 ms (19%) | 2.1 ms (13%) |
| More than seven changes in each line (`heavy`) | 11.8 ms (71%) | 5.7 ms (34%) | 3.9 ms (23%) |
| `plain` with music on all five channels (`music`) | 3.5 ms (21%) | 2.2 ms (13%) | 1.4 ms (8%) |
| `plain` with every channel as fast as it goes (`shrill`) | 7.1 ms (42%) | 4.6 ms (28%) | 3.0 ms (18%) |

`heavy` changes a register many times in each line, so more dots at the ends of parts are computed one by one.

Mapper 4 (2026-12-09, i7, one game of mapper 4, 600 pictures, without sound mixing and window): 6.0 ms a picture (36%). Of that, watching the address line for the line counter takes about 0.3 ms. The programs above (mapper 0) did not change.

## Tests

```sh
sigma emu/nes/tests/run-play.fs
python3 emu/nes/tests/test_state.py SIGMA
python3 emu/nes/tests/test_model.py
python3 emu/nes/tests/compare_ppu.py SIGMA 1000 1
python3 emu/nes/tests/compare_apu.py SIGMA 1000 1
python3 emu/nes/tests/compare_rom.py SIGMA random 100 1
python3 emu/nes/tests/compare_rom.py SIGMA FILE.nes 300 1
python3 emu/nes/tests/accuracy.py SIGMA FOLDER
python3 emu/nes/tests/test_roms.py SIGMA FOLDER OUT [NAME-PART ...]
sigma emu/nes/bench/games.fs -e "600 ALL-GAMES BYE"
```

- `run-play.fs` tests `play.fs` with a scripted clock, keyboard, window, gamepads and sound device. It opens no window and plays nothing.
- `test_state.py` compares complete state files after uninterrupted execution and after same-process or separate-process restoration, using two programs for each mapper 0–4. It also tests malformed/version-mismatched/wrong-ROM states, failure isolation, ZIP loading, battery saves, F3/F4, key repeats and startup options. Outputs stay under `emu/nes/build-state/`. Available ROM/ZIP files for mappers 0, 1, 3 and 4 also matched; mapper 2 was checked with generated programs. Physical F3/F4 operation and listening after restoration remain unverified.
- `compare_ppu.py` compares all dots, the bytes read and the state with a dot-by-dot model in Python, for random pictures and register accesses.
- `compare_apu.py` uses the sound registers at random times and compares every sample, the status, the interrupts and the DMC fetches with a Python model that computes cycle by cycle.
- `compare_rom.py` runs programs made at random, or an `.nes` file, in both and compares every picture, the sound samples, the RAM (also that of the cartridge) and the CPU state. The random programs use the five mappers in turn. For mapper 4 the model sees bit 12 of the address in every dot of the dot-by-dot picture unit, so it counts lines in another way than the Forth code.
- `test_roms.py` runs every `.nes` file in a folder and writes `results.txt` and a picture of each. Tests that report through `$6000` (blargg's way) get their result and text; for the others the last picture tells. Run on the collection [nes-test-roms](https://github.com/christopherpow/nes-test-roms) (not in this repository; it holds ROMs of many authors, most without a license), 2026-12-09: of the 114 ROMs that report through `$6000`, 105 pass, three of them only with `FRAMES=9000` (`cpu_interrupts`, `official_only`, `oam_stress` take longer than the default). The 9 that fail: 5 for the unofficial opcode LXA (`$AB`), whose result differs between NES consoles (it follows SingleStepTests here); `6-MMC6` and `6-MMC3_alt`, which test other MMC3 chips; `ppu_open_bus` #3, the decay of the bus value; `test_cpu_exec_space_ppuio`, the discarded read of RTS from I/O. Of the tests that show their result only on the screen, the older MMC3 test for revision A fails for the same reason, and `power_up_palette` fails because the palette at power-on differs between consoles. `dmc_tests` and `double_2007_read` show nothing to judge by. PAL tests do not apply, and 16 ROMs are refused at load: mappers other than 0 to 4, an NROM with 48 KiB of program, 32 KiB of battery memory, and a file that is not iNES.
- `accuracy.py` runs the public test ROM [AccuracyCoin](https://github.com/100thCoin/AccuracyCoin) (MIT License, `a4807f1`, not in this repository). It has 147 tests with a verdict: 115 pass and 32 fail. Of the 66 tests of unofficial opcodes 61 pass; the 5 of SHA, SHX, SHY and TAS fail only their last part, a DMA in the cycle before the write. Of the 18 tests that used to stop at an unofficial opcode, 12 fail for other reasons, mostly details of the picture unit and the instruction bytes that the CPU discards. All seven tests of NMI and vblank times pass, and those of the length counters, the frame counter steps and the DMC. Most of the failing ones need the exact time of a DMC fetch that meets a write cycle or a sprite DMA, the value left on the CPU bus, the decay of the bus value, or a controller strobe of a single cycle.
