# ZX Spectrum 48K and 128K (written in Forth)

The ZX Spectrum 48K: the [Z80](../z80/README.md) and the ULA, with the picture, the border, the keyboard, the beeper, the wait states of the shared memory ("contention") and the floating bus. It is written in Forth only; Sigma itself is unchanged. The plan is [ZX_SPECTRUM_EMULATOR_PLAN.md](../../plans/ZX_SPECTRUM_EMULATOR_PLAN.md) (in Japanese).

These are stages 2 to 4 of the plan: the machine, loading snapshots and tapes, and playing in a window with keys, a joystick and sound.

The times are those of Fuse for its 48K machine (Issue 3).

The ZX Spectrum 128K (the first one, the "toastrack"; the grey +2 has the same times) is being added by the plan [ZX_SPECTRUM_128K_PLAN.md](../../plans/ZX_SPECTRUM_128K_PLAN.md) (in Japanese). Stage 1, the machine, is done: its memory pages, its times, its second screen and its sound chip (the AY-3-8910), described in [The 128K](#the-128k) below. Loading 128K snapshots and tapes, and playing the 128K, come in stages 2 and 3.

## The ROM

`emu/zx/48.rom` is the original ROM of the 48K: 16,384 bytes, SHA256 `d55daa439b673b0e3f5897f99ac37ecb45f974d1862b4dadb85dec34af99cb42`. It was taken from Debian's `spectrum-roms` package (20081224). The file `roms/48.rom` of Fuse 1.6.0 has the same hash.

The 128K has two ROMs, from the same package; the files `roms/128-0.rom` and `roms/128-1.rom` of Fuse 1.6.0 have the same hashes:

- `emu/zx/128-0.rom`, the menu and 128 BASIC: SHA256 `3ba308f23b9471d13d9ba30c23030059a9ce5d4b317b85b86274b132651d1425`
- `emu/zx/128-1.rom`, 48 BASIC: SHA256 `8d93c3342321e9d1e51d60afcd7d15f6a7afd978c231b43435a7c0757c60b9a3`

Amstrad have kindly given their permission for the redistribution of their copyrighted material but retain that copyright. The ROM may not be sold, and it may only be used with emulators, not in hardware. More in [THIRD_PARTY_NOTICES.md](../../../THIRD_PARTY_NOTICES.md).

## Use

Load it from the repository root. The words are in the vocabulary `SPECTRUM`; the CPU is in `Z80`.

```forth
INCLUDE emu/zx/zx.fs
ALSO Z80 ALSO SPECTRUM
POWER                          \ the ROM of emu/zx, the RAM cleared
: PICTURES ( n -- ) 0 ?DO FRAME LOOP ;
150 PICTURES                   \ three seconds: the ROM shows © 1982 Sinclair Research Ltd
128K POWER 100 PICTURES        \ the 128K: its menu (Tape Loader, 128 BASIC, ...)
48K POWER                      \ and back
```

| Word | Action |
|---|---|
| `48K` `128K` | Choose the machine of the next `POWER` or `MACHINE-START`; the 48K at first |
| `POWER` | Power on: clears the RAM, loads `48.rom` (the 128K: `128-0.rom` and `128-1.rom`) from the folder of `zx.fs` and starts the machine |
| `MACHINE-START` | Starts the machine with what is in memory now (a ROM of your own at 0; the 128K: in `ROMS`, `BANKS` and `MEMORY`) |
| `ROM-LOAD ( c-addr u -- )` | Loads a ROM of 16,384 bytes to 0; error -4591 if the file has another size |
| `FRAME` | One picture: 69,888 T-states (the 128K: 70,908), with the interrupt at its start |
| `PIXELS` | The picture: 320 × 240 bytes, a colour 0-15 each (8-15 bright) |
| `SAMPLES` `SAMPLE#` | The sound of the last `FRAME`: `SAMPLE#` samples of 16 bits, 48,000 a second |
| `KEY-ROWS` | 8 bytes, one for each half-row of keys (address line A8 to A15); bit 0 is the outer key; 0 when pressed |
| `BORDER` `ULA-BYTE` | The border colour 0-7; the last byte written to the ULA |
| `FRAMES` | Pictures since `POWER` |
| `EAR ( -- 64\|0 )` | A deferred word for the EAR input: 64 flips bit 6 of port $FE, as a tape signal does in Fuse. By default 0 |
| `ODD-PORT ( port -- byte )` | A deferred word for the odd ports; by default the floating bus. `play.fs` puts the Kempston joystick there |
| `RAM` `CYCLES` `FRAME-BASE` | Memory; T-states in this picture; T-states of the pictures before it |
| `IS-128K` `FRAME-T` `INT-LENGTH` | The machine running (-1 the 128K); its T-states of a picture and of the interrupt |

The memory is the page table of the 6502 (`emu/6502/bus.fs`): the ROM at $0000-$3FFF, 48 KiB of RAM. Writes to the ROM are ignored.

## The ULA

- **Picture**: 69,888 T-states, 312 lines of 224. The interrupt is active for the first 32 T-states of each picture.
- **Wait states**: from T-state 14,335, for 128 T-states in each of the 192 lines of the screen, the pattern 6 5 4 3 2 1 0 0. A memory cycle at $4000-$7FFF waits at its start, and a cycle without memory waits at each of its T-states, when its address is there. This includes the cycles that have IR on the bus when I is $40-$7F.
- **Ports**, as in Fuse: the ULA answers every even port. The I/O cycle has one T-state (with a wait if the high byte of the port is $40-$7F), then for the ULA a wait and 2 T-states; for an odd port with the high byte at $40-$7F three waits with 1 T-state between them; otherwise 2 T-states. The read comes after that, and the cycle ends 1 T-state later. A write comes after the first T-state.
- **Reading port $FE**: bits 0-4 are the keys of the half-rows whose address line is low; bit 6 is bit 4 of the last write to the ULA (Issue 3); bits 5 and 7 are 1.
- **Floating bus**: an odd port gives what the ULA reads at that moment. From T-state 14,338, 16 times in each line of the screen: a byte of the bitmap, its attribute, the next byte, its attribute, then 4 T-states of 255. Everywhere else 255.
- **Drawing**: the picture shows 32 dots of border at the sides and 24 lines above and below, as Fuse does. Each group of 8 dots in a line shows the memory and the border colour as they are before T-state 8,948 + 224 × line + 4 × group (lines and groups counted from 0 at the top left of the border). So a program can change the border in the middle of a line, or the attributes between the lines of a character. Flashing colours swap every 16 pictures. The groups are drawn late, just before something they show changes, or at the end of the picture.
- **Beeper**: bit 4 of the ULA, through the model of [include/zx-spectrum-audio.fs](../../../include/zx-spectrum-audio.fs). Sample n shows the beeper as the writes before T-state n × 3,500,000 / 48,000 (counted from `POWER`) left it. The samples of a picture end at its last T-state, even when its last instruction writes to the ULA later.

## Playing

```sh
sigma emu/zx/play.fs game.tap          # .sna, .z80, .tap, .tzx, or a .zip with them
sigma emu/zx/play.fs --128 game.tap    # a tape on the 128K
sigma emu/zx/play.fs --sinclair game.z80   # the arrows and the gamepad as Sinclair joystick 1
sigma emu/zx/play.fs games.zip z80doc.tap   # the program to load from a ZIP file that holds more than one
sigma emu/zx/play.fs --help
```

To try the emulator without a game of your own: `sigma emu/zx/play.fs emu/zx/examples/z80test/z80doc.tap` loads Patrik Rak's z80test (MIT License, with its `readme.txt` and `license.txt` beside it), which tests the Z80 for about 30 seconds and prints "Result: all tests passed."; `z80ccfscr.tap` draws a pattern of the flags after SCF and CCF instead. They show the picture and the loading of a tape; for the keys, the gamepad and the sound a game is needed.

The full ZIPs and the full Windows installer hold the emulator, with the ROM and these examples, in `include/emu`, so `play.fs` works from any directory. The file of a program is not looked for there: give the examples with their folder, as `sigma emu/zx/play.fs "C:\Program Files\FORTH Sigma\include\emu\zx\examples\z80test\z80doc.tap"` after the installer. `zx.fs` takes the sound model from `include/zx-spectrum-audio.fs` when that is there (the repository root), and otherwise finds `zx-spectrum-audio.fs` in that `include` through FPATH.

A window of 960 × 720 shows the picture with its border, and the beeper (and on the 128K the AY) plays. A snapshot runs on its own machine, 48K or 128K; a tape runs on the 48K, or with `--128` on the 128K. For a tape, the player types LOAD "" when the ROM is ready (100 pictures after power on, then 4 keys in 60 pictures), and the ROM loads it at once; on the 128K it presses ENTER at that time, which chooses Tape Loader, the first line of the menu. When a ZIP file holds more than one of the four files (the `._` files that macOS adds do not count), the name after it chooses one: its name in the ZIP file, with or without the folders, case ignored; without a name the player lists them and stops. Nothing is unpacked to the disk. As a library, `S" z80doc.tap" ZIP-CHOOSE` before `ZX-PLAY` does the same (`0 0 ZIP-CHOOSE` for none).

| PC | Spectrum |
|---|---|
| Letters, digits, Enter, Space | The same keys, by where they are on the keyboard |
| Shift (left or right) | CAPS SHIFT |
| Ctrl or Alt (left or right) | SYMBOL SHIFT |
| Backspace | DELETE (CAPS SHIFT and 0) |
| Arrows | CAPS SHIFT and 5 (left), 6 (down), 7 (up), 8 (right) |
| Gamepad | Kempston joystick: the stick, the cross or the hat; fire on any of the four buttons on the face |
| With `--sinclair` | The arrows and the gamepad are Sinclair joystick 1, the left port of the +2: 6 left, 7 right, 8 down, 9 up, 0 fire (the gamepad only); no Kempston |
| F2 | Pause, and on again |
| F5 | Reset (the Z80 starts again at 0; the ROM clears the memory; on the 128K, as in Fuse, port $7FFD and the AY are 0 again, also when the port was locked) |
| Esc, or the close button | Quit |

The Kempston joystick answers the odd ports whose bits 5 to 7 are 0 (port $1F), as in Fuse: 1 right, 2 left, 4 down, 8 up, 16 fire. Without a gamepad it gives 0. Keys and the joystick count only while the window has the focus. In a window a key counts by where it is, whatever character the keyboard layout gives it; in a terminal, where only characters can be read, the letters, digits, Enter, Space, Backspace and the arrows still work. Typing for a tape stops while the game is paused. Many 128K games of the +2 read Sinclair joystick 1 by default: with the cursor keys the arrows then move the wrong way (right goes down, down left, up right, left does nothing), as on a real Spectrum; choose Cursor or Kempston in the game, or start it with `--sinclair` (as a library: `TRUE SINCLAIR !` before `ZX-PLAY`; the command line sets it on or off).

The sound stream sets the speed: after each picture the player waits while the stream holds more than 50 ms of sound, but never longer than two pictures. Without sound (`FALSE TO SOUND-ON` before `ZX-PLAY`, or a sound device that does not open; `SOUND-ERROR` then holds why) it keeps to the clock, 19,968 µs a picture (69,888 T-states at 3.5 MHz, 50.08 pictures a second); on the 128K 19,992 µs (70,908 T-states at 3.5469 MHz, 50.02 pictures a second). A computer that is too slow runs every picture but shows at least every third one.

As a library:

```forth
INCLUDE emu/zx/play.fs
ALSO SPECTRUM
S" game.z80" ZX-PLAY           \ until Esc; then PLAY-RUN goes on with the same machine
128K S" game.tap" ZX-PLAY      \ a tape on the machine chosen by 48K or 128K
```

| Word | Action |
|---|---|
| `ZX-PLAY ( c-addr u -- )` | Loads the file (also from a ZIP) and plays it; a tape goes into the machine chosen by `48K` or `128K` and gets LOAD "" typed, or Tape Loader chosen |
| `PLAY-RUN ( -- )` | Plays the machine as it is |
| `SCALE` | The size of the window, 1-8 (3 by default) |
| `SOUND-ON` | A value: FALSE for no sound |
| `SINCLAIR` | A variable: TRUE for the arrows and the gamepad as Sinclair joystick 1 |

Errors on the command line: -4591 a ROM file that is not 16,384 bytes, -4593 a broken snapshot or one of another machine, -4594 a tape that cannot be read, -4595 another kind of file, -4596 a ZIP file without exactly one program, -4597 a wrong option or setting, -4598 a file in the ZIP larger than 4 MiB.

## Loading

```forth
INCLUDE emu/zx/load.fs         \ loads zx.fs too
ALSO Z80 ALSO SPECTRUM
S" game.z80" LOAD-FILE         \ .sna, .z80, .tap or .tzx
```

A snapshot starts the machine in the state that it holds, and chooses the machine, 48K or 128K, for itself (so after it `128K?` is that of the snapshot). A tape goes in after `POWER`, into the machine chosen by `48K` or `128K`; then LOAD "" must still be typed (J, then SYMBOL SHIFT with P twice, then ENTER), or on the 128K ENTER pressed on Tape Loader in its menu; `play.fs` does that. The files are read as Fuse 1.6.0 and its library libspectrum 1.5.0 read them.

| Word | Action |
|---|---|
| `LOAD-FILE ( c-addr u -- )` | By the extension, in capitals or not: `.sna`, `.z80`, `.tap`, `.tzx` (a tape after `POWER`); error -4595 for any other |
| `SNA-LOAD` `Z80-LOAD ( c-addr u -- )` | A snapshot |
| `TAPE-INSERT ( c-addr u -- )` | A tape: a `.tzx` by its signature `ZXTape!`, any other file as a `.tap` |
| `TAPE-REWIND` `TAPE-EJECT` | Back to the first block; the tape out |
| `BLOCKS#` `BLOCK#` | The blocks on the tape; the next one to load |
| `TRAPS` | TRUE (the default): the ROM gets the blocks at once. FALSE: the ROM reads the EAR input |

**Snapshots.** The file is checked before anything of the machine changes; a file that is not a 48K or 128K snapshot, or is cut short or broken, gives error -4593 and leaves the machine as it was.

- `.sna`: 49,179 bytes for the 48K. The PC is popped from the stack; SP must be $4000-$FFFE. 131,103 or 147,487 bytes for the 128K: pages 5, 2 and the page at $C000, then the PC, the byte of port $7FFD and one of TR-DOS (not used), then the other pages in order. When page 5 or 2 is at $C000, the copy there must be the same, and the file must be the longer one; otherwise the longer one has a sixth page that is not read, as in libspectrum. libspectrum calls these Pentagon snapshots; they are read as a 128K. The machine starts at T-state 0 of a picture, as in Fuse.
- `.z80`: versions 1, 2 and 3, packed or not. Version 1 ends in 00 ED ED 00. The machine may be a 48K, also with Interface 1, SamRam or (version 3) M.G.T., and the 16K of Spectaculator's files; or a 128K, also with Interface 1 or (version 3) M.G.T. (the kind of M.G.T. in byte 83 must be 0, 1 or 16, as libspectrum asks), and the +2 (machine 12, or a 128K with bit 7 of byte 37 set); any other is refused. On the 48K, pages 8, 4 and 5 go to $4000, $8000 and $C000 and must all be there; on the 128K pages 3 to 10 are its pages 0 to 7 and must all be there. Other pages are read and left, and so are the `.slt` data after the pages. A page that libspectrum keeps (on the 48K 4 and up, on the 128K 3 and up, but 11) must not come twice. On the 128K, byte 35 is written to port $7FFD (with its lock), and bytes 38 and 39-54 give the AY its chosen register and its 16 registers, as Fuse sets them. Version 3 sets the T-state in the picture from its counter of quarters (17,472 T-states on the 48K, 17,727 on the 128K), as libspectrum does (0 when the counter is out of range); versions 1 and 2 start at 0. Byte 12 of 255 is read as 1, as the description of the format asks (libspectrum does not). The Issue 2 flag and the joystick are not used.

**Tapes.** A `.tap` is the blocks, each after its length. A `.tzx` (major version 1) gives its standard speed blocks (ID $10). Its blocks of text, pauses and groups are skipped ($20, $21, $22, $2A, $2B, $30, $31, $32, $33, $35, $5A). Any other block (turbo speed, tones, pulses, pure data, direct recording, CSW, generalized data, loops, jumps) gives error -4594: they are for loaders of their own, which the plan leaves out. A tape cut short, more than 1,024 blocks, or another major version also give -4594.

**How the ROM gets a block.** The ROM's LD-BYTES ($0556) reaches RET NZ at $056B with the flag byte in A', load or verify in the carry of F', the length in DE and the address in IX. On the 128K that is in ROM 1 (48 BASIC), which the menu's Tape Loader and 128 BASIC page in to load; nothing is taken while ROM 0 is there. With `TRAPS` on and a block left, the block is loaded or verified there at once, and the CPU goes on at the RET at $05E2, as in Fuse. No T-states pass, and writes to the ROM are ignored; on the 128K the bytes go to the page that is at their address then. The blocks are taken in order; after the last one the ROM waits for a signal, as a real machine with no tape does (SPACE stops it), until `TAPE-REWIND`.

The registers are left as the ROM leaves them after reading the same block from a standard tape (`tests/tape.fs` compares the two), but for two things:

- C follows the level of the signal in the ROM; here it is 1, as Fuse takes it.
- With DE of $FF00 or more, the ROM takes the flag byte as data; here it does not.

So it differs from Fuse where Fuse's own comments say CHECKME: L is the last byte read, the parity byte; after a wrong flag byte, DE and IX stay and A, F, C and AF' are as the ROM leaves them (Fuse adds the expected flag byte to IX); after verifying, AF' is $0044 and not $0145; an empty block leaves A 0, F $50, B 0 and H 0, and AF' as it was (Fuse sets F' to 1). Fuse also plays a block whose length is not DE + 2 as a signal; here the trap takes it too, with the result of the ROM.

## The 128K

Its times are those of Fuse for the 128K. Everything that the 48K does above works out the same way from two numbers, the T-state of the first dot of the screen and the length of a line:

| | 48K | 128K |
|---|---:|---:|
| First dot of the screen | 14,336 | 14,362 |
| A line, lines in a picture | 224, 312 | 228, 311 |
| A picture | 69,888 | 70,908 |
| The interrupt | 32 | 36 |
| First wait state | 14,335 | 14,361 |
| First byte of the floating bus | 14,338 | 14,364 |
| Drawing: a group is fixed before | 8,948 + 224 × line + 4 × group | 8,878 + 228 × line + 4 × group |
| T-states a second (for the sound) | 3,500,000 | 3,546,895 |

The pattern 6 5 4 3 2 1 0 0 is counted from the start of the screen in each line (228 is not a multiple of 8).

- **Memory**: two ROMs and 8 pages of RAM of 16 KiB. Page 5 is always at $4000 and page 2 at $8000; port $7FFD chooses the page at $C000 (bits 0-2), the screen shown (bit 3: page 7, else page 5) and the ROM at $0000 (bit 4: ROM 1, 48 BASIC). Bit 5 locks the port until the next reset. Pages 1, 3, 5 and 7 have wait states, wherever they are: at $C000 they wait as $4000-$7FFF does, also for the ports whose high byte is $C0-$FF.
- **Ports**, decoded as in Fuse: $7FFD at A15 and A1 low. A read at such a port writes the byte read to $7FFD, as on the real machine. The AY at A15 high and A1 low: with A14 high ($FFFD) it chooses a register (by the low 4 bits), and its read gives the register as Fuse gives it: R14 is the input $BF (no serial input on bit 6), ANDed with R14 when R7 bit 6 makes it an output, and R15 is $FF unless R7 bit 7 makes it an output; with A14 low ($BFFD) it writes the register. When the ULA and the AY both answer a read (an even port such as $FFFC), the result is the AND of the two. (In Fuse only the first of the two in its list of ports counts there; which one is first depends on the order in which it turns them on.)
- **Picture and floating bus**: both show the screen chosen. The choice is fixed like a write: a group shows the screen chosen before its T-state.
- **Sound**: the beeper and the AY together, through the 128K model of [include/zx-spectrum-audio.fs](../../../include/zx-spectrum-audio.fs) (`ZX-MODEL!` 1): its CPU clock of 3,546,895 Hz, its three channels with noise and envelope, mixed with the beeper.

| Word | Action |
|---|---|
| `MEMORY` | What the CPU sees: the page at $C000 is copied there from its place in `BANKS`, and back when another is chosen. Pages 5 and 2 are never copied: when one of them is chosen, the page table sends $C000 to $4000 or $8000 of `MEMORY` |
| `VIEW ( address -- host )` | The host address of an address as the CPU sees it now; unlike `MEMORY +`, right also at $C000 while page 5 or 2 is there |
| `BANK-HOST ( page -- host )` `HOME ( page -- host )` | Where a page is now; its place in `BANKS` |
| `PAGED` `ROM#` `SHOWN` `LOCKED` `LAST-7FFD` | The state of port $7FFD |
| `PAGING ( byte -- )` | A write to port $7FFD |
| `RESET-BUTTON ( -- )` | The reset button: the Z80 starts again at 0, the RAM stays; on the 128K port $7FFD is 0 again (also when locked), and the AY registers and its choice are 0, as in Fuse, also in the sound model (not written again when they are 0 already). Fuse also starts the counters of the tones, the noise and the envelope again; the sound model keeps them, which cannot be heard, as the volumes are 0 |
| `ROMS` `BANKS` | ROM 0 and ROM 1; the 8 pages |

## Limits

- No "snow": when I is $40-$7F, the ULA does not read the wrong bytes.
- The MIC output (bit 3) is not used. Tapes are not played as a signal on the EAR input (only `tests/tape.fs` does that); the ROM gets their blocks at once.
- Only the Issue 3 board. Of the 128K machines only the first; not the +2A, +3, Pentagon, nor the "snow" of the 128K when I chooses a page of RAM with wait states.
- After HALT, the CPU fetches from the byte after HALT; Fuse fetches from HALT itself. The wait states differ only when the HALT is the last byte before $4000 or $8000.

## Speed

2026-12-10, `zig build -Doptimize=ReleaseFast -Dcpu=native` (zig 0.17): the time of one picture for the CPU, the wait states, the picture and the sound together, over 600 pictures (12 seconds of a 48K), median of five runs (`bench/games.fs`). In brackets: the share of the 19.97 ms that a picture lasts. Showing a picture in a window takes more (`bench/window.fs`): 0.1 ms on the i7 (an Xvfb screen), 0.04 ms on the Ryzen, 0.3 to 0.6 ms on the M5. On every machine no picture took longer than its time, but one among the first twelve, while the window opened.

| Program | i7-8700K (Linux) | Ryzen 7 7700 (Windows 11) | Apple M5 (macOS 27) |
|---|---:|---:|---:|
| The BASIC prompt (`basic`) | 3.1 ms (15%) | 2.0 ms (10%) | 1.3 ms (7%) |
| Computing in memory without wait states (`plain`) | 2.7 ms (14%) | 1.9 ms (9%) | 1.3 ms (6%) |
| Copying to the screen again and again (`screen`) | 3.6 ms (18%) | 2.4 ms (12%) | 1.6 ms (8%) |
| A tone on the beeper (`beep`) | 2.9 ms (15%) | 2.0 ms (10%) | 1.3 ms (7%) |
| The border changed every 30 T-states (`stripes`) | 4.4 ms (22%) | 2.8 ms (14%) | 2.0 ms (10%) |
| Reading the floating bus (`bus`) | 3.0 ms (15%) | 2.0 ms (10%) | 1.3 ms (6%) |

The 128K, 2026-12-11 (commit `cbaf642`, the same builds; Windows 11 Pro, macOS 27.2.1), the same programs and two more, over 600 pictures of 19.99 ms. The AY runs all the time on the 128K, so each picture costs more than on the 48K; its steps between two samples are taken at once (at first it went one step at a time when the registers were 0, and the menu took 7.7 ms on the i7). A write to a port, as in `stripes`, brings the sound up to its time, which costs more with the AY.

| Program | i7-8700K (Linux) | Ryzen 7 7700 (Windows 11) | Apple M5 (macOS 27) |
|---|---:|---:|---:|
| The 128 BASIC menu (`basic`) | 4.2 ms (21%) | 2.7 ms (14%) | 1.8 ms (9%) |
| Computing in memory without wait states (`plain`) | 4.1 ms (21%) | 2.8 ms (14%) | 1.9 ms (10%) |
| Copying to the screen again and again (`screen`) | 5.3 ms (26%) | 3.4 ms (17%) | 2.4 ms (12%) |
| A tone on the beeper (`beep`) | 4.9 ms (24%) | 3.0 ms (15%) | 2.0 ms (10%) |
| The border changed every 30 T-states (`stripes`) | 8.9 ms (45%) | 4.4 ms (22%) | 3.4 ms (17%) |
| Reading the floating bus (`bus`) | 4.6 ms (23%) | 2.9 ms (15%) | 2.0 ms (10%) |
| The AY: its 14 registers written every 4,500 T-states, three tones, noise and the envelope (`ay`) | 5.1 ms (26%) | 3.0 ms (15%) | 2.1 ms (10%) |
| Port $7FFD: another page and screen every 3,400 T-states (`paging`) | 5.0 ms (25%) | 3.5 ms (17%) | 2.3 ms (12%) |

```sh
sigma emu/zx/bench/games.fs -e "600 ALL-GAMES BYE"
sigma emu/zx/bench/games.fs -e "600 ALL-128 BYE"         # the 128K
sigma emu/zx/bench/window.fs -e "600 WINDOW-TIMES BYE"   # opens a window
```

## Tests

```sh
sigma emu/zx/tests/run.fs                                 # the ROM, the keys, the times worked out by hand
python3 emu/zx/tests/test_model.py FOLDER                 # the instructions of the model against public data
python3 emu/zx/tests/compare_zx.py SIGMA [programs] [seed] [pictures] [48|128]
sigma emu/zx/tests/tape.fs                                # the tape trap against the ROM reading the signal
sigma emu/zx/tests/run-play.fs                            # the player with a scripted host
python3 emu/zx/tests/snapshots.py SIGMA [count] [seed]     # snapshots written at random
python3 emu/zx/tests/loading.py SIGMA                      # LOAD "" typed on the ROM
sigma emu/zx/tests/public.fs [--128] FILE [pictures]       # a public test program that runs on the Spectrum
python3 emu/zx/tests/szx2z80.py IN.szx OUT.z80             # a 128K .szx as a .z80, for public.fs
```

- `run.fs`: 65 checks: the wait states and the floating bus at chosen T-states, the keyboard, the ROM (white border, the copyright line, the pictures counted in FRAMES, A in keyword mode gives NEW) the number of samples, a write to the ULA past the end of a picture, and no wait states past the end of the table of waits. For the 128K: its times, the waits and the floating bus at chosen T-states (also of page 7), the interrupt still there at T-state 35 (and not on the 48K), pages kept when another is chosen, page 5 at $C000, the lock and the reset that ends it, the menu of the ROM, the number of samples, and the AY read as Fuse reads it (a register chosen by $10 is R0; R14 and R15 as inputs and as outputs).
- `zx_model.py` is a model written apart from the Forth: a Z80 with only the instructions of the test programs, which works out everything T-state by T-state and makes the picture at the end from the list of writes. `test_model.py` checks its 268 instructions against the data of [SingleStepTests/z80](https://github.com/SingleStepTests/z80) (MIT License, commit `ebe1875`, not in this repository; FOLDER holds the files of `v1`): all 268,000 cases agree in registers, memory and the address on the bus in every T-state.
- `compare_zx.py` makes programs at random (`128` as the last argument: for the 128K). They write the screen and the border, beep, read the keyboard and the floating bus through all kinds of ports, copy blocks, wait in loops and in HALT, and use the stack, in memory with and without wait states, with interrupts in IM 1 and IM 2 and I at $3C or $7E. After every picture it compares all dots, the samples, every value that IN read, the registers and the T-state, and at the end the RAM. 400 programs of 6 pictures and 48 programs of 40 pictures agree. 15 errors put into `zx.fs` on purpose (the wait pattern, the floating bus, the drawing times, the port timing, the EAR bit, flashing, the sound times, the keyboard rows, the attributes) were all found. A codex review found two errors that the comparison could not show (samples of the next picture made too early; reads past the table of waits); both are fixed and checked in `run.fs`.
- On the 128K the programs also change the page at $C000, the screen shown and the ROM, through $7FFD and through other ports that are it, by OUT and by IN (which writes the byte read there), now and then locking it; choose, write and read AY registers through all kinds of ports; and write and read $C000-$DEFF with any page there (the stack, too). Both ROMs are the test ROM, the second one with other bytes after $0100, and the pages not at $4000, $8000 or $C000 start at random. The model of the AY is the one of `tests/scripts/verify-zx-spectrum-audio.py`, written apart from `include/zx-spectrum-audio.fs`. After every picture all dots, the samples, the values that IN read, the registers and the T-state agree, and at the end all 8 pages: 128 programs of 6 pictures and 24 programs of 40 pictures. In 64 programs every page was at $C000, both ROMs and both screens were chosen, 23 locked the port, and 22 made sound on the AY. 12 of 13 errors put into `zx.fs` on purpose (the waits of odd pages, the lock, the screen bit, the ROM bit, the write by a read, the first dot, the AY writes, the screen of the floating bus and the picture, copying a page back, drawing before a write to the screen, the AND of a read, page 7 at $C000 written without drawing) were found; the 13th, the length of the interrupt, by `run.fs`.
- A codex review found three errors in reading the AY, all fixed and checked in `run.fs`: the register was chosen by the whole byte, not its low 4 bits; R14 gave $FF, not the input $BF; R15 forgot what was written. The model had the same errors, so the comparison could not show them. It also pointed out that the AND of the ULA and the AY on an even port is not what Fuse does; Fuse gives no single answer there (see the 128K above), so the AND stays.

- `tape.fs`: 74 blocks, each played once as the pulses of a standard tape on the EAR input (pilot of 2,168 T-states, 8,063 pulses before a header and 3,223 before data; sync of 667 and 735; bits of 855 and 1,710) for the ROM's own LD-BYTES to read, and once given to the trap. All registers but R, and the RAM but the system variables and the stack, must be the same. The blocks: header and data, into the screen, a wrong flag, a wrong byte, a wrong parity, DE shorter and longer than the block, DE 0, only the flag, an empty block, IX running past $FFFF, verifying right and wrong, and 60 at random. All agree. Then 38 blocks on the 128K for each of page 0, 2 and 5 (the copies of $8000 and $4000), 3 (wait states) and 7 (also shown) at $C000, with ROM 1 and the port locked as 48 BASIC leaves it: all agree. Four more checks: the trap takes a block in ROM 1, and not in ROM 0; and with page 7 shown, a block loaded into its screen in the middle of a picture shows only from the next picture on where the picture was already drawn. 269 checks; it takes about 5 minutes.
- `snapshots.py` writes snapshots at random, from the format as libspectrum reads it: `.sna`; `.z80` of version 1 packed, not packed and with byte 12 of 255; versions 2 and 3 with the pages in any order, packed or not, with a page that a 48K has not, with `.slt` data, and with T-state counters in and out of range. For the 128K: `.sna` of both lengths with any page at $C000, and `.z80` of versions 2 and 3, machines 3, 4, 5, 6 and 12 (+2) and with bit 7 of byte 37, its 8 pages in any order, packed or not, with ROM, Multiface and other pages read and left, any byte of $7FFD (also locked), and the AY; the state of $7FFD, the AY as it is read and in the sound model, and all 8 pages must be what the file holds. Then broken files: cut short anywhere, also inside the second header; a page left out or given twice; a page not of 16 KiB; a 128K with the pages of a 48K, or another machine; an unknown header length; SP out of range; a page that libspectrum keeps given twice; a 128K `.sna` too short for page 5 or 2 at $C000, or with a copy there that is not the same; a 128K `.z80` without one of its pages or with one twice, or cut short; an M.G.T. of an unknown kind. Three runs of 200 good and 100 broken files all agree, and every broken file gave -4593 and left the machine as it was: half of them start from a 48K, half from a 128K with page 3 at $C000 and the AY set, and the RAM, all pages, the registers, the T-state, the machine chosen and running, the port $7FFD and the AY (also in the sound model) are compared.
- `loading.py` makes a tape of a BASIC program that loads machine code and runs it, as `.tap` and as `.tzx` with text, pauses, groups and glue around the blocks; types LOAD "" on the ROM; and checks that the code ran; and the same on the 128K, with ENTER on Tape Loader in its menu. It also checks the errors for a tape cut short, a turbo block, a `.tzx` of version 2 and an unknown extension.
- 29 errors put into `load.fs` on purpose (the registers that the trap leaves, its addresses, the lengths of the `.tzx` blocks, the fields of the snapshots, the unpacking, the T-state formula, the checks of the machine, the extension) were all found by these three tests. 16 more for the 128K (the offsets and the checks of `.sna`, the page numbers, the machines, the T-state quarter, the AY and the port of `.z80`, a page given twice, the trap in ROM 0, the trap writing past the page table) were all found, and so were three more after the codex review (the kind of M.G.T. for the 48K and the 128K, the machine changed before the checks), and drawing the picture before the trap writes.
- A codex review of the loading of the 128K found: the kind of M.G.T. in byte 83 was not checked (also not for the 48K before); the test of broken files compared only the PC and never started from a running 128K; and `tape.fs` had no page 2 at $C000 and did not look at the picture. All four are fixed. It also took the AY registers stored masked for a difference from Fuse; but Fuse masks them when they are read, so what a program reads is the same.
- A codex review found two errors: a `.z80` cut inside its second header, or with a page missing, was taken; and a file that failed to read was left open. Both are fixed; `snapshots.py` now makes such files.
- `run-play.fs` runs the player with a scripted clock, keyboard, window, gamepad and sound device; no window opens. 208 checks: every key of the table and each of the 36 letters and digits on a key of its own, the place of a key in a window and its character in a terminal, no focus; the Kempston bits from the stick, the cross, the hat and the buttons, on port $1F with any high byte, and port $3F floating; a tape that is typed for and loaded (and not yet at 140 pictures), also with a pause while typing, the same from a ZIP, a tape without the ROM, ZIP files without or with two programs, a program chosen by its name (case ignored, with or without its folders), a name not in the ZIP file, the same name in two folders, a name for a file that is not a ZIP file, snapshots from a file and from a ZIP, a broken one, another kind of file; the speed set by a sound device of 48,000, 47,900 and 48,100 samples a second, one that starts late and one that never starts, a clock set back during a wait, no sound, no sound device, a slow computer, a device that does not close (the next run closes it); the samples of a beeping program; pause, reset, the close button, errors. On the 128K (43 checks): a tape loaded from Tape Loader with only ENTER (by 120 pictures, not yet at 100), `--128` and its absence on the command line, `--128` without a file or twice, a 48K snapshot with `--128` (the snapshot chooses), the time of a picture with and without sound, the samples of a beeping program, the reset of the port and the AY (also in the sound model, and 100 resets in a row without filling its queue), F5 on a locked port. Sinclair joystick 1 (26 checks): the four arrows by place and as characters, other keys unchanged, the gamepad's cross, stick, hat and fire as keys and no Kempston, back to the cursor keys and Kempston; `--sinclair` before and after `--128`, its absence, without a file, an unknown option. 24 errors put into `play.fs` on purpose were all found, and 9 more in choosing from a ZIP file, and 10 more for the 128K (Tape Loader, the time of a picture, `--128`, the 48K by default, F5, the lock and the AY at reset, the AY in the sound model, a reset that fills the queue, a choice not reset), and 4 for `--sinclair` (left and right swapped, the gamepad left as Kempston, only one option taken, the setting kept from an earlier run).
- A codex review found six errors, all fixed and checked in `run-play.fs`: a pause used up the typing for a tape; a clock set back made the wait for the sound longer; on a keyboard that is not QWERTY a key pressed two Spectrum keys (its place and its character); a sound device that failed to close was forgotten; without a sound device the player stopped instead of running silent; and a tape from a ZIP was not freed when the ROM could not be read (2000 such tries used up the memory before; now 8 KB).
- A codex review of the player on the 128K found: F5 pressed 32 times while paused filled the queue of the sound model and stopped the player; the check of the AY in the sound model after a reset read it before the writes were made. Both are fixed. It also found that the sound model keeps the counters of the AY through a reset, which Fuse starts again; this is kept and stated under `RESET-BUTTON`.
- A codex review of `--sinclair` found no errors.
- A codex review of the 128K public tests found that `szx2z80.py` did not swap A and F for files of old libspectrum, and that the docs said more about the hardware results than the page does; both fixed.
- A codex review of stage 4 found that the AY program of the benchmark writes its registers every 4,509 T-states, not 3,500 as written; fixed. It checked 200 random cases of the AY stepping at once against the step by step Python model of `verify-zx-spectrum-audio.py`: all agree.
- `public.fs` runs a public test program as a Spectrum would, and reads what it prints through RST $10; the exit code is 1 unless the last line of its results says that all passed. For a tape it types LOAD "" (with `--128` the tape runs on the 128K, and it chooses Tape Loader), for a snapshot it presses Enter; a ZIP file with one of them works too. It prints the machine with the number of pictures. Only z80test is in this repository (`emu/zx/examples/z80test`); the timing tests and those of Woodmass are not:
  - Patrik Rak's [z80test](https://github.com/raxoft/z80test) 1.2a (MIT License), the instructions of the Z80 with their flags, compared with a real 48K: `z80full`, `z80doc`, `z80flags`, `z80docflags`, `z80ccf` (SCF and CCF after each instruction) and `z80memptr` (the hidden WZ register) all say "all tests passed" (two tests are skipped by the program itself when all before them passed). Each takes 28 to 52 seconds. On the 128K (`--128`, loaded from Tape Loader, with the wait states and the AY of the 128K) all six say "all tests passed" too, in 71 to 137 seconds when the six run at once.
  - Richard Butler's [48K timing tests](https://www.zxspectrum4.net/op_timing.php) 1.0 (the `.z80` file as packaged in [EmulatorTestSuites](https://github.com/mrkwatkins/EmulatorTestSuites), GPL 3; the original page gives no licence): the number of instructions run between two interrupts, without and with wait states, for all documented instructions, compared with real 48K machines; tests 35 to 37 also read the floating bus. The emulator is taken as early timing (as Fuse), and all 72 tests pass ("All Tests Complete 100% Pass") in 17 seconds.
  - Richard Butler's 128K timing tests 1.0 (2015; only as a `.szx` file, turned into a `.z80` by `szx2z80.py`; no licence is given): the same 34 tests on the 128K, each without and with wait states. `public.fs` answers its "Press any key for next test." after a failure. On the 128K exactly 5 of the 68 fail, tests 4, 17, 18, 26 and 33 with wait states, with the same R, loop and SP on the screen (`R=6 loop=174 sp=23305` and so on) as three real 128K machines (the Toastrack, early timing) in the [results on real hardware](https://github.com/redcode/ZXSpectrum/wiki/ZX-Spectrum-Timing-Tests-128K) (for the third the page gives the loop of test 4 only); the program was likely written on a +2 (late timing), on which none fail. `szx2z80.py` reads A and F the other way round in files of libspectrum 0.5.0 and older, as libspectrum does. With the timing of the 128K put 1 T-state later, none fail here either.
  - Mark Woodmass's FloatFFD (2018, GPL 2): reads of port $7FFD, which on the 128K also write the byte read to it. It shows the same screen as the photo of a real 128K that comes with it (`IN (#7FFD): FF`, `IN (#FF): 13`, `Paged bank: 07`, and the red band).
  - Mark Woodmass's Float128K (2008, no licence given): the byte of the floating bus at each T-state from 14357. Here the screen bytes come from 14364 (bitmap, attribute, the next ones, then four of 255), as in Fuse; there are no published results to compare with.
  - Errors put in on purpose: H of CPL left out was found by `z80doc`; a wrong wait pattern, no floating bus, and a floating bus 4 T-states late were found by the timing tests. An attribute read from the next column by the floating bus was not (the screens of these tests have the same attribute everywhere); `compare_zx.py` finds it.
  - A codex review found five errors in `public.fs`, all fixed: a pass printed before a failing last line counted; the timing tests could be judged before their last line was complete; a tape in a ZIP did not get LOAD "" typed; no file and a picture count that is not a number gave exit code 0 or were taken.
