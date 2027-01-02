# CHIP-8 Emulator Specification

English · [日本語](SPECIFICATION.ja.md) · [Index](../README.md)

Created on 2026-11-28
Tracking task: tque 1468 (implementation and automated checks in 1469, hardware checks by OS in 1470–1472)

## 1. Scope

This interpreter runs CHIP-8 programs on Sigma. It consists entirely of the Forth script `emu/chip8/chip8.fs` and requires no changes to the Sigma core (`src/`, `include/`).

The target is the original CHIP-8. The interpreter executes 35 instructions, including the 31 instructions in Table I of the COSMAC VIP manual and 4 more that the VIP interpreter supports even though the table omits them (`8XY3`, `8XY6`, `8XY7` and `8XYE`).

The following features are outside the scope of this emulator.

- Additional instructions from SUPER-CHIP, XO-CHIP, CHIP-8E, CHIP-8X and CHIP-8I
- Display resolutions of 64×48, 64×64 and 128×64
- Machine code subroutines via `0NNN` (skipped)
- Reproduction of individual 1802 instruction timings

Some CHIP-8 instructions behave differently in the 1978 COSMAC VIP interpreter and in CHIP-48 for the HP48 from 1990 onward. Six variables control these differences (chapter 5). The default behavior follows CHIP-48.

## 2. Files and startup

| File | Contents |
| --- | --- |
| `emu/chip8/chip8.fs` | Interpreter |
| `emu/chip8/test-chip8.fs` | Automated checks that run without opening a window or producing sound |
| `docs/emu/chip8/README.md`, `README.ja.md` | Usage instructions |
| `emu/roms/c8games/` | 23 user-supplied ROMs with no filename extensions |
| `docs/emu/chip8/SPECIFICATION.md` | This document |

Run the emulator from the repository root.

```
zig-out/bin/sigma.exe emu/chip8/chip8.fs emu/roms/c8games/PONG
zig-out/bin/sigma.exe emu/chip8/chip8.fs emu/roms/c8games/PONG vip
```

Argument 1 is the ROM path. Optional argument 2 selects a behavior profile (section 5.2) using `vip` or `chip48`. The names are case-insensitive. Any other string displays usage instructions and exits without opening a window.

If argument 1 is missing or starts with `-`, the script only defines the words and runs nothing. This allows automated checks and calls to individual words with `-e`.

```
zig-out/bin/sigma.exe emu/chip8/chip8.fs -e 'S" emu/roms/c8games/MAZE" CH8-LOAD 300 CH8-TICKS CH8-DUMP BYE'
```

## 3. Machine state

### 3.1 Memory

Memory holds 4096 bytes. Programs load at `$200`. The maximum program size is 3584 bytes. The emulator rejects larger files with an error before loading them.

On the VIP, addresses `$000`–`$1FF` held the interpreter itself. This emulator stores 80 bytes of digit patterns starting at `$050` and fills the rest of that region with 0.

Instructions that read or write memory mask addresses with `$FFF`.

### 3.2 Registers

| Name | Width | Description |
| --- | --- | --- |
| V0–VF | 8 bits | General-purpose registers. VF also serves as the carry and collision flag |
| I | 16 bits | Memory address. Addition by `FX1E` wraps at 16 bits |
| PC | | Address of the next instruction. Initially `$200` |
| SP | | Number of return addresses on the stack. Initially 0 |
| DT | 8 bits | Delay timer |
| ST | 8 bits | Sound timer |

### 3.3 Stack

The stack holds up to 16 return addresses. A 17th nested `2NNN` call or a `00EE` return with an empty stack raises an error.

The VIP memory map specifies a maximum depth of 12. The depth of 16 comes from Cowgod's reference and the SUPER-CHIP v1.1 documentation. Programs that assume a depth of 12 also work.

### 3.4 Timers

DT and ST each decrease by 1 every 1/60 second until they reach 0. The buzzer sounds while ST is greater than 0.

### 3.5 Display

The monochrome display has 64×32 pixels. The origin is at the upper left. X increases to the right from 0 to 63 and Y increases downward from 0 to 31. Each pixel occupies 1 byte (0 or 1).

### 3.6 Keys

There are 16 keys numbered 0–F. Each key's state occupies 1 byte (0 for released, 1 for pressed).

### 3.7 Digit patterns

The font contains hexadecimal digits 0–F. Each digit occupies 8×5 pixels (5 bytes). The pattern for digit n starts at `$050 + 5n`. `CH8-RESET` writes the patterns to memory.

The default patterns come from Cowgod's reference and Mastering CHIP-8.

```
0: F0 90 90 90 F0   1: 20 60 20 20 70   2: F0 10 F0 80 F0   3: F0 10 F0 10 F0
4: 90 90 F0 10 10   5: F0 80 F0 10 F0   6: F0 80 F0 90 F0   7: F0 10 20 40 40
8: F0 90 F0 90 F0   9: F0 90 F0 10 F0   A: F0 90 F0 90 90   B: E0 90 E0 90 E0
C: F0 80 80 80 F0   D: E0 90 90 90 E0   E: F0 80 F0 80 F0   F: F0 80 F0 80 80
```

If `CH8-VIP-FONT` is true, the emulator writes the patterns from Appendix C of the VIP manual. The shapes of 1, 4, 7, B and D differ.

```
0: F0 90 90 90 F0   1: 60 20 20 20 70   2: F0 10 F0 80 F0   3: F0 10 F0 10 F0
4: A0 A0 F0 20 20   5: F0 80 F0 10 F0   6: F0 80 F0 90 F0   7: F0 10 10 10 10
8: F0 90 F0 90 F0   9: F0 90 F0 10 F0   A: F0 90 F0 90 90   B: F0 50 70 50 F0
C: F0 80 80 80 F0   D: F0 50 50 50 F0   E: F0 80 F0 80 F0   F: F0 80 F0 80 80
```

On the VIP, the patterns occupy ROM addresses `$8110`–`$8142`. Digits share bytes to fit in 51 bytes. This emulator reproduces the shapes without duplicating the addresses or byte sharing. Programs obtain the addresses through `FX29`, so their behavior remains unchanged.

## 4. Instructions

Each instruction occupies 2 bytes, high byte first. `X` is the low 4 bits of the high byte, `Y` the high 4 bits of the low byte, `N` the low 4 bits, `KK` the low byte and `NNN` the low 12 bits.

For each instruction, the interpreter reads 2 bytes, advances PC by 2 and then executes the instruction. A skip advances PC by another 2.

| Instruction | Behavior |
| --- | --- |
| `00E0` | Clear the display |
| `00EE` | Return from a subroutine |
| `0NNN` | Do nothing (except for the 2 instructions above) |
| `1NNN` | Jump to NNN |
| `2NNN` | Push the return address and jump to NNN |
| `3XKK` | Skip the next instruction if VX = KK |
| `4XKK` | Skip the next instruction if VX ≠ KK |
| `5XY0` | Skip the next instruction if VX = VY |
| `6XKK` | VX = KK |
| `7XKK` | VX = VX + KK (wrap modulo 256, leave VF unchanged) |
| `8XY0` | VX = VY |
| `8XY1` | VX = VX OR VY |
| `8XY2` | VX = VX AND VY |
| `8XY3` | VX = VX XOR VY |
| `8XY4` | VX = VX + VY. Set VF to 1 on carry and 0 otherwise |
| `8XY5` | VX = VX − VY. Set VF to 1 if VX ≥ VY and 0 if VX < VY |
| `8XY6` | Shift right by 1 bit. Set VF to the original least significant bit |
| `8XY7` | VX = VY − VX. Set VF to 1 if VY ≥ VX and 0 if VY < VX |
| `8XYE` | Shift left by 1 bit. Set VF to the original most significant bit |
| `9XY0` | Skip the next instruction if VX ≠ VY |
| `ANNN` | I = NNN |
| `BNNN` | Jump to NNN + V0 |
| `CXKK` | VX = random number (0–255) AND KK |
| `DXYN` | Draw a sprite (section 4.2) |
| `EX9E` | Skip the next instruction if the key identified by the low 4 bits of VX is pressed |
| `EXA1` | Skip the next instruction if that key is released |
| `FX07` | VX = DT |
| `FX0A` | Wait for a key (section 4.3) |
| `FX15` | DT = VX |
| `FX18` | ST = VX |
| `FX1E` | I = I + VX (leave VF unchanged) |
| `FX29` | Set I to the address of the pattern for the digit in the low 4 bits of VX |
| `FX33` | Store the 3 decimal digits of VX in memory at I, I+1 and I+2, starting with the hundreds digit. Leave I unchanged |
| `FX55` | Store V0–VX in consecutive memory locations starting at I |
| `FX65` | Read consecutive memory locations starting at I into V0–VX |

For any instruction absent from this table (such as `5XY1`, `8XY8`, `EX00` or `FXFF`), display the opcode and address in hexadecimal and raise an error.

### 4.1 Order of flag writes

`8XY4`, `8XY5`, `8XY6`, `8XY7` and `8XYE` read the operands first, write the result to VX and finally write VF. When X is F, VF retains the flag.

The VIP interpreter (Appendix C listing, starting at `$01CE`) writes in this order. The `8XYN` handler executes the 1802 instruction `FN`, stores the result in VX and then copies the 1802 carry into VF.

For `8XY5`, Cowgod's reference specifies VF as “1 if VX > VY.” When VX = VY, this differs from VIP Table I (“01 if VX ≥ VY”). This emulator follows VIP Table I.

### 4.2 `DXYN`

Read N bytes from memory starting at I and draw them with the upper-left corner at (VX, VY). Each byte represents 1 row of 8 pixels, with the most significant bit on the left.

- Toggle each pixel whose sprite bit is 1 (exclusive OR).
- Set VF = 1 if any lit pixel turns off, or VF = 0 if none do.
- Leave I unchanged.
- Read VX and VY before writing VF. Even if X or Y is F, the values before the instruction determine the drawing position.
- Wrap the starting position. X is VX AND 63 and Y is VY AND 31.
- By default, clip any pixels extending beyond the right or bottom edge from that starting position (see `CH8-WRAP` in chapter 5).

Wrapping the starting position and clipping the overflow follow the “Graphics” section of Mikolay's CHIP‐8 Technical Reference and the VIP listing. Starting at `$0070`, the interpreter masks VX with `$3F` and VY with `$1F`. At `$00C2`, if the starting position is in the rightmost byte column (X at least 56), it skips the byte containing the part of the 8 pixels extending past the right edge. At `$00D7`, drawing stops after the last row of the screen.

### 4.3 `FX0A`

Suspend program execution until a key is pressed and then released. On release, store its number in VX and proceed to the next instruction. Timers continue to count down while waiting.

The implementation holds the PC in place. Each execution of `FX0A` checks the key state and returns the PC to the address of `FX0A` until the condition is met. If several keys are down at once, select the lowest-numbered key.

Page 16 of the VIP manual describes waiting for a keypress, storing the value in VX and resuming execution when the key is released. If execution advances on keypress, programs that read successive digits can interpret 1 press as multiple inputs.

## 5. Configuring behavior

### 5.1 Variables

Each setting is a `VARIABLE`. Store true or false in the switches and numeric values in `CH8-SPEED` and `CH8-BLEND`.

| Variable | False (CHIP-48 family) | True (VIP) |
| --- | --- | --- |
| `CH8-SHIFT-VY` | `8XY6` and `8XYE` shift VX in place, ignoring VY | Store the shifted value of VY in VX. Leave VY unchanged |
| `CH8-LOAD-INC` | `FX55` and `FX65` leave I unchanged | After execution, I = I + X + 1 |
| `CH8-LOGIC-VF` | `8XY1`, `8XY2` and `8XY3` leave VF unchanged | Set VF = 0 after writing the result to VX |
| `CH8-DISPLAY-WAIT` | Execute the remaining instructions in the same tick after `DXYN` | End instruction execution for the tick after `DXYN` |
| `CH8-VIP-FONT` | Default patterns in section 3.7 | VIP patterns |
| `CH8-WRAP` | Clip pixels beyond the right or bottom edge | Draw the overflow at the opposite edge |
| `CH8-BLEND` | Numeric range 1–4, default 3. Set to 1 to disable blending. Clamped to range on use | Independent of both profiles |

`CH8-SPEED` specifies how many instructions to execute per tick (1/60 second). The default is 10. The VIP manual specifies no speed, so 10 is an emulator setting without a corresponding value from the original machine.

The following sources explain each setting.

- `CH8-SHIFT-VY`. The VIP `8XYN` handler executes the 1802 instruction `FN` with VY as input. Since `F6` and `FE` shift the input, they shift the value of VY. The CHIP-48 instruction table (reprinted in the SUPER-CHIP v1.1 documentation) specifies “VX := VX shr 1”. Cowgod's reference also specifies shifting VX.
- `CH8-LOAD-INC`. VIP Table I specifies “I = I + X + 1”. The listing (`$0155`, `$0165`) also advances I during transfer. Cowgod's reference describes no change to I.
- `CH8-LOGIC-VF`. VIP Table I says “VF changed” for `8XY1` and `8XY2`. The listing copies the 1802 carry into VF even after logical operations. The final addition in instruction decoding (at `$003C`, `ADI 0F`) produces no carry, so the carry is 0. This interpretation comes from manual disassembly of the listing.
- `CH8-DISPLAY-WAIT`. Before drawing, the VIP `DXYN` handler waits for a display interrupt with the 1802 `IDL` instruction (`$00AC`). Interrupts occur every 1/60 second, allowing 1 sprite per interrupt interval. This emulator approximates the behavior by ending the tick after drawing. It does not reproduce the timing difference between waiting before and after drawing.
- `CH8-WRAP`. Only Cowgod's reference describes drawing the overflow at the opposite edge. The VIP clips it (section 4.2).

### 5.2 Behavior profiles

| Word | Settings |
| --- | --- |
| `CH8-CHIP48 ( -- )` | Set all 6 switches to false. This is the initial state when `chip8.fs` loads |
| `CH8-VIP ( -- )` | Set `CH8-WRAP` to false and the other 5 switches to true |

Both profiles leave `CH8-SPEED` and `CH8-BLEND` unchanged. Since `CH8-RESET` writes the digit patterns, a pattern change takes effect on the next `CH8-RESET` or `CH8-LOAD`.

The user selected CHIP-48 behavior as the default on 2026-11-28. The expected behavior of individual ROMs in `c8games` has yet to be checked.

## 6. Host integration

### 6.1 Display

Create a 64×32 image and display it in a 640×320 window (`64 32 GFX-INIT`, `640 320 WINDOW-SIZE`). Copy the screen buffer into the image with `GFX-INDEXED` and display it with `SHOW`. Color 0 is black and color 1 is bright.

CHIP-8 programs erase moving sprites with XOR and redraw them at their new positions. If a tick ends between erasure and redrawing, the displayed frame lacks the sprite. In PONG the gap can exceed 1 tick. The user measured 600 ticks with the paddles stationary. Of 599 displayed frames, 265 lacked a paddle without blending, 68 with the logical OR of the last 2 frames and 0 with the logical OR of the last 3 frames.

To reduce flicker, the interactive loop saves a copy of the screen at the end of every tick, even when the screen has not changed. It retains 3 previous frames and displays the logical OR of the current screen and the preceding `CH8-BLEND - 1` frames, covering the most recent `CH8-BLEND` frames in total. The default is 3. A value of 1 disables blending. Values are clamped to 1–4 on use. Afterimages can persist for up to `CH8-BLEND - 1` ticks (about 33 milliseconds by default). Blending affects only the displayed image. The underlying CHIP-8 screen state and collision detection stay unchanged.

`CH8-BLEND-FRAME` updates the history without host output and builds `CH8-SHOWN`. It compares all 2048 bytes of the blended image with a copy of the last displayed image and sets `CH8-DIRTY` to true only if they differ. The display updates when historical pixels expire, and an unchanged image requires no call to `SHOW`. `CH8-PAINT` draws `CH8-SHOWN`. Both `00E0` and `CH8-RESET` (including `F5`) clear the history and blended image so the next display contains no traces of the old image.

There is no dedicated command-line argument. Edit the initial variable value or set it with `-e` as follows.

```powershell
zig-out/bin/sigma.exe emu/chip8/chip8.fs -e '1 CH8-BLEND ! S" emu/roms/c8games/PONG" CH8-PLAY BYE'
```

### 6.2 Keys

| CHIP-8 | | | | PC | | | |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 2 | 3 | C | 1 | 2 | 3 | 4 |
| 4 | 5 | 6 | D | Q | W | E | R |
| 7 | 8 | 9 | E | A | S | D | F |
| A | 0 | B | F | Z | X | C | V |

Read keys with `KEY-HELD?`. Both uppercase and lowercase letters are accepted.

| Key | Action |
| --- | --- |
| Esc | Exit |
| F5 | Reset. Rebuild memory from the copy of the ROM saved at load time |
| Close the window | Exit |

Reset uses a copy of the ROM because CHIP-8 programs modify their own memory.

### 6.3 Timing

Read the time with `UTIME`. The duration of 1 tick is 16667 microseconds. Perform these steps in order on each tick.

1. Execute `CH8-SPEED` instructions (if `CH8-DISPLAY-WAIT` is true, stop after `DXYN`).
2. Subtract 1 from each of DT and ST whose value is above 0.
3. Send buzzer audio (section 6.4).
4. Blend the screen, update the history and display the result if it differs from the image already on screen.

If the next tick is not due yet, wait with `1 MS`. When behind schedule, run consecutive ticks without waiting to catch up. If the delay exceeds 5 ticks (83335 microseconds), abandon catch-up and reset the schedule to the current time.

Seed the random number generator from `UTIME` when entering the interactive loop. Neither `CH8-RESET` nor `CH8-TICK` changes the seed, so automated checks give the same results on each run.

### 6.4 Sound

Write a 440 Hz square wave with amplitude around 3000 to a 48000 Hz mono signed 16-bit PCM stream. Keep the waveform phase continuous across blocks.

Open the stream with `48000 1 4096 PCM-OPEN`. The capacity for `PCM-OPEN` must be a power of 2 (256–65536), at most the sample rate and at least 1/25 of the sample rate (`docs/design/PCM_STREAM_DESIGN.md`). An out-of-range value causes a `THROW` of -24 without returning an ior.

On each tick, if ST is greater than 0, write blocks of 800 frames while the number of frames queued in the stream (`PCM-QUEUED`) is below 1600. If even 1 write accepts 0 frames, stop writing for that tick. Write nothing when ST is 0.

Limiting the queue to 1600 frames (about 33 milliseconds) means sound can continue for up to about 33 milliseconds after ST reaches 0.

Run silently if the build lacks audio words, `AUDIO?` is false, or `PCM-OPEN` returns an ior other than 0 or raises an exception via `THROW`. Only Ctrl+C (-28) propagates via another `THROW`.

Close the stream on normal exit, error or Ctrl+C (use `CATCH`, close the stream and then `THROW` again).

The sound model in `include/chip8-audio.fs` (words prefixed with `C8-`) is currently unused. It will be used when support expands to SUPER-CHIP and XO-CHIP.


### 6.5 Gamepad

Pad 0 supports both mapped (standard layout) and raw (unmapped) input. Each `CH8-INPUT` calls `GAMEPAD-POLL` once. A negative return value stops polling until the next `CH8-RUN`. The keyboard works without a gamepad. A logical OR combines `CH8-PAD-KEYS` and `CH8-PC-KEYS` into `CH8-KEYS`. `Fx0A` also uses this combined state when waiting for a press and release.

There are 36 inputs. `up down left right` have numbers 0–3 and `b0` through `b31` have numbers 4–35. Directions combine hat 0 (up 1, right 2, down 4, left 8) with axis 0 (X) and axis 1 (Y) using logical OR. Mapped mode also includes D-pad buttons 11–14. Axis values below `-16384` indicate left or up and values above `16384` indicate right or down. Check counts with `GAMEPAD-HATS`, `GAMEPAD-AXES` and `GAMEPAD-BUTTON-COUNT` to avoid querying nonexistent inputs. Ignore each raw axis until it reports a value other than `-32768` during the current run. After that, treat `-32768` as a normal value too. Evaluate X and Y independently.

`bN` denotes Sigma button number N, using the standard layout in mapped mode and the device numbering in raw mode. The aliases `a b x y back start l r` correspond to `b0 b1 b2 b3 b4 b6 b9 b10` respectively. In raw mode they refer simply to those numbers and may differ from the labels printed on the device.

Targets are `-` (unassigned), a single hexadecimal digit `0`–`F`, `reset` (`F5`) and `quit` (`Esc`). `reset` and `quit` trigger only when the corresponding input is first pressed. Defaults are `up=2 down=8 left=4 right=6 b0=5`, with other inputs unassigned. Mapped mode also defaults to `b6=reset b4=quit`. Actions explicitly assigned in the file also work in raw mode.

Run from the repository root. The configuration file is `emu/chip8/pads.txt` relative to the working directory. Each line has the form `NAME input=target ...`. `NAME` is the ROM filename with directories stripped using both forward and back slashes. `*` applies to all ROMs. Letters are case-insensitive. Blank lines are ignored and `#` starts a comment extending to the end of the line. Lines may contain up to 255 characters. An invalid token produces a warning with the filename, line number and token. Parsing skips the token and continues. A missing file produces no warning.

Apply built-in defaults first, then all `*` lines in file order, then all matching ROM lines in file order. Each line overrides only the specified inputs without resetting the others. The last valid assignment for an input wins. Read the file twice and accumulate settings in the 36-cell `CH8-PAD-OVERLAY`. `-2` means unspecified. On first detecting a pad during a run, select the mapped or raw defaults and apply the accumulated settings over them.

`CH8-PLAY` and command-line startup read the configuration. `CH8-LOAD` alone clears the settings and restores raw defaults, selecting the mode again on first detection. `CH8-RESET` preserves assignments and input history. `CH8-RUN` resets detection, press-edge and axis history.

Use the following commands to identify raw button numbers.

```powershell
sigma emu/chip8/chip8.fs padtest
# To use the existing executable in the repository
zig-out/bin/sigma.exe emu/chip8/chip8.fs padtest
```

If the first argument exactly matches `padtest` ignoring case, the program runs `CH8-PAD-TEST` and exits. It opens no window and plays no sound. About every 100 ms it prints one line showing the mapped flag, held directions and pressed button numbers. It exits on a keyboard press (`INKEY`) or after 30 seconds. Empty fields display `-` and multiple inputs are comma-separated, as in `mapped=0 directions=- buttons=-` and `mapped=0 directions=up,left buttons=0,9`. Use these numbers in assignments such as `* b9=reset b8=quit`.

| Word or storage area | Behavior |
| --- | --- |
| `CH8-PAD-DEFAULT ( mapped -- )` | Set built-in defaults for the mode without applying configuration overrides |
| `CH8-PAD! ( target input# -- )` | Assign a target from `-1` through 17 to input 0–35. Ignore out-of-range arguments |
| `CH8-PAD-LOAD ( rom-addr rom-u -- )` | Read global and ROM-specific settings |
| `CH8-PAD-LOAD-FILE ( rom-addr rom-u file-addr file-u -- )` | Read the specified file using the same rules |
| `CH8-PAD-MAP` | 36 cells. `-1` means unassigned, 0–15 select keys, 16 resets and 17 quits |
| `CH8-PAD-KEYS`, `CH8-PC-KEYS` | Key state arrays of 16 bytes each |
| `CH8-MERGE-KEYS ( -- )` | Combine both arrays into `CH8-KEYS` without reading host input |
| `CH8-PAD-STATE ( dirs buttons mapped -- )` | Process keys and press edges from direction bits 0–3 and a 32-bit button mask without reading host input |
| `CH8-PAD-DIRS ( hat x y buttons mapped -- dirs )` | Combine direction inputs |
| `CH8-PAD-AXIS-VALUE ( value axis mapped -- value )` | Suppress initial raw values for axes 0 and 1 |
| `CH8-PAD-PRINT ( dirs buttons mapped -- )` | Print one diagnostic line |
| `CH8-PAD-TEST ( -- )` | Display input for up to 30 seconds without opening a window |

Input counts and numbering follow `GAMEPAD-HAT`, `GAMEPAD-HATS`, `GAMEPAD-AXES`, `GAMEPAD-AXIS`, `GAMEPAD-BUTTON-COUNT` and `GAMEPAD-BUTTONS` in `docs/word-reference/WORD_REFERENCE.ja.md`. Initial raw axis values follow line 366 of `docs/manual/GRAPHICS_AND_SOUND.ja.md`. The meanings of directions in the six supplied ROM configurations were awaiting verification, which was later waived. Automated checks cover state conversion without host input, configuration parsing, accumulation and precedence, aliases, press edges, initial axis values and display of fixed values. Physical device operation and the diagnostic wait loop were not exercised.

## 7. Words

All words, including internal ones, start with `CH8-`.

| Word | Stack | Behavior |
| --- | --- | --- |
| `CH8-LOAD` | ( c-addr u -- ) | Read the ROM file and reset |
| `CH8-RESET` | ( -- ) | Zero memory, write digit patterns and a copy of the ROM, and initialize registers, stack, timers, screen and key state |
| `CH8-STEP` | ( -- ) | Execute one instruction |
| `CH8-TICK` | ( -- ) | Execute one tick of instructions and decrement timers. Excludes key reads, display and audio |
| `CH8-TICKS` | ( n -- ) | Run `CH8-TICK` n times |
| `CH8-BLEND-FRAME` | ( -- ) | Update history and `CH8-SHOWN` and store the difference from the displayed image in `CH8-DIRTY` without host output |
| `CH8-PAINT` | ( -- ) | Draw `CH8-SHOWN` without calling `SHOW` |
| `CH8-DUMP` | ( -- ) | Print the screen as 32 lines of `#` and `.` |
| `CH8-RUN` | ( -- ) | Open a window and run the loaded ROM |
| `CH8-PLAY` | ( c-addr u -- ) | Run `CH8-LOAD` followed by `CH8-RUN` |
| `CH8-CHIP48`, `CH8-VIP` | ( -- ) | Select a behavior profile (section 5.2) |
| `CH8-PAD-DEFAULT` | ( mapped -- ) | Set defaults for the pad mode (section 6.5) |
| `CH8-PAD!` | ( target input# -- ) | Set a mapping for one of the 36 inputs |
| `CH8-PAD-LOAD` | ( rom-addr rom-u -- ) | Read global and ROM-specific settings |
| `CH8-PAD-LOAD-FILE` | ( rom-addr rom-u file-addr file-u -- ) | Read settings from the specified file |
| `CH8-PAD-STATE` | ( dirs buttons mapped -- ) | Process keys and press edges without host input |
| `CH8-MERGE-KEYS` | ( -- ) | Combine keyboard and gamepad keys |
| `CH8-PAD-TEST` | ( -- ) | Show button numbers without opening a window |

State resides in `CH8-MEM` (4096 bytes), `CH8-V` (16 bytes), `CH8-SCREEN` (2048 bytes), `CH8-SHOWN` (2048 bytes), `CH8-LAST-SHOWN` (copy of the displayed image, 2048 bytes), `CH8-HISTORY` (previous 3 ticks, 6144 bytes), `CH8-BLEND`, `CH8-KEYS` (16 bytes), `CH8-I`, `CH8-PC`, `CH8-SP`, `CH8-DT` and `CH8-ST`.

## 8. Errors

The emulator prints a message and calls `THROW`.

| Code | Cause |
| --- | --- |
| -4100 | ROM exceeds 3584 bytes |
| -4101 | Could not read the entire ROM |
| -4102 | Undefined instruction |
| -4103 | `00EE` with an empty stack |
| -4104 | `2NNN` at the 17th nesting level |

If a file cannot be opened, the emulator passes the ior from `OPEN-FILE` directly to `THROW`.

## 9. Differences from the VIP

The following differences remain even with `CH8-VIP` selected.

| Item | VIP | This emulator |
| --- | --- | --- |
| Sound during `FX0A` | Sounds while the key is held | Silent |
| Minimum buzzer value | Requires ST of at least 02 | Sounds even at 1 |
| Stack | 12 levels | 16 levels |
| `0NNN` | Calls an 1802 machine code subroutine | Does nothing |
| Instruction timing | Varies by instruction | `CH8-SPEED` instructions per tick |
| `DXYN` wait | Waits for an interrupt before drawing | Ends the tick after drawing |
| Digit pattern location | 51 bytes starting at `$8110` in ROM | 80 bytes starting at `$050` |
| Memory | 2048 or 4096 bytes. The screen, stack and variables occupy the upper end | All 4096 bytes are available to the program |

## 10. Tests

`emu/chip8/test-chip8.fs` loads `chip8.fs`, writes short programs at `$200` and executes them with `CH8-STEP` or `CH8-TICK`. It compares registers, memory, PC, SP, I and screen bytes against hand-calculated values. Run it from the repository root.

```
zig-out/bin/sigma.exe emu/chip8/test-chip8.fs
```

Each failed check prints one line with the test name, expected value and actual value. The final line reads `passed N failed M`.

The tests cover the following items.

- All instructions in chapter 4
- True and false settings for each of the six variables in chapter 5 and the values set by `CH8-CHIP48` and `CH8-VIP`
- Flag retention when X is F (`8XY4`, `8XY5`, `8XY6`, `8XY7`, `8XYE`)
- Masking of I
- `DXYN` collisions, erasure, start position wrapping, and clipping and wrapping at edges
- The press-then-release sequence for `FX0A`
- Stack overflow and underflow, undefined instructions and oversized ROMs
- Display blending retention, clamping to range, clearing and reset, and redraw decisions based on image differences
- Timer decrements by `CH8-TICK`
- Digit pattern addresses and contents
- Running MAZE and PONG from `c8games` without errors for several hundred ticks without opening a window. ROMs are excluded from the repository (`emu/roms/` is ignored by Git). If files are missing, the test is skipped and prints a line beginning `INFO skipped, ROM not found:`
- In builds with audio words, opening and closing a stream without writing samples and writing nothing when ST is 0

Automated checks exclude window output, key reads, real-time speed, sound and cleanup on Ctrl+C. Tasks 1470–1472 cover these through manual operation.

## 11. Open verification questions

- VIP behavior absent from the manual text (`8XY6` and `8XYE` shifting VY, VF values for `8XY1`–`8XY3` and the `DXYN` wait) was inferred by manually disassembling the hexadecimal listing in Appendix C. The listing is a scanned image and transcription accuracy has not been checked by machine. Mikolay's CHIP‐8 Technical Reference also describes edge clipping.
- The VIP ROM timer interrupt handler and keyboard read routine (`$8195`) appear in the Appendix B listing of this manual. That listing was not examined.
- The consulted sources do not describe how CHIP-48 handles pixels beyond the screen edges.
- Which behavior profile correctly runs each of the 23 programs in `c8games` remains open.

## References

- RCA Corporation, *RCA COSMAC VIP CDP18S711 Instruction Manual*, VIP-311, RCA Solid State Division, 1978. Chapter III "CHIP-8 Language Programming", Appendix C "CHIP-8 Interpreter".
- Cowgod, "Cowgod's Chip-8 Technical Reference v1.0". http://devernay.free.fr/hacks/chip8/C8TECH10.HTM
- Matthew Mikolay, "CHIP‐8 Technical Reference," mattmikolay/chip-8 wiki. https://github.com/mattmikolay/chip-8/wiki/CHIP%E2%80%908-Technical-Reference (CC BY-SA 4.0. A copy is available at `docs/emu/chip8/CHIP‐8 Technical Reference.md`)
- Matthew Mikolay, "Mastering CHIP-8," mattmikolay/chip-8 wiki. https://github.com/mattmikolay/chip-8/wiki/Mastering-CHIP%E2%80%908 (CC BY-NC-ND 3.0)
- Laurence Muller, "How to write an emulator (CHIP-8 interpreter)," Multigesture.net, 2011-03-25. http://www.multigesture.net/articles/how-to-write-an-emulator-chip-8-interpreter/ (No license stated)
- Erik Bryntse, "SUPER-CHIP v1.1 (now with scrolling)", comp.sys.handhelds, 1991-05-28. (Reproduces the CHIP-48 instruction table. CHIP-48 copyright Andreas Gustafsson, 1990)

Only descriptions of behavior were consulted. No code was copied from any source.
