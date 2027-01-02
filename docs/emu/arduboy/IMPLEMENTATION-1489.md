# 1489. Additional features and documentation

English · [日本語](IMPLEMENTATION-1489.ja.md) · [Index](../README.md)

## 1695 Support FX (external flash) (user decision, 2026-12-07)

The available FX-only games are ArduGolf, Manic Miner, Prince of Arabia (v1.0–v1.2) and Shadows and Eternity (NoIntro with data). Do not commit ROMs or data.

### 1700 Flash memory (`peripherals/fx.fs`)

- Connect a W25Q128 (16 MiB) with chip select on PD1 to the OLED's SPI bus. `AB@FX-ATTACH` attaches an erased chip and `AB-LOAD` detaches it. Without the chip, MISO remains FF and snapshots stay unchanged.
- Commands include 03 and 0B (read), 9F (EF 40 18), AB and B9 (wake and power down), 05, 35 and 15 (status), 06 and 04 (WEL), 02 (page program) and 20 (4 KiB erase). Others stop with -4304.
- Typical W25Q128JV timings are 0.7 ms (11,200 cycles) for programming and 45 ms (720,000 cycles) for erasing. Contents change when chip select rises. While BUSY, the chip ignores everything except status, so we can check completion on the next access. Suspend (75) and reset (66, 99) stop execution because hardware honors them even while BUSY.
- If chip select rises mid-byte, the byte does not arrive and MISO returns FF. Programming and erasing do not occur.
- When PD1 is an input the board pull-up deselects the chip.
- Allocate space once on the heap and retain it after detachment. The heap holds 32 MiB. Releasing the block could allow a small allocation to prevent the next 16 MiB block from fitting.
- Snapshots include tag 11 only when FX is attached (`STATE_FORMAT.md`).
- `AB@FX-DIRTY` records modified 4 KiB sectors for saving in 1702.
- See `tests/test-fx.fs`. Emulator growth pushed `run.fs` over the instruction limit. We moved gpio-cache, pending, lazy-sync and access-cost to `run-host.fs`. Count changes reflect only the 43,109 moved tests and the FX additions.
- Headless 1943 on the i7-8700K retained its previous speed of 36.8% and final state.
- We addressed 3 of 4 Codex findings (suspend diagnostics, wake during ID and factory defaults for status 2 and 3). We declined to stop accesses violating tRES1 (3 µs) after wake. The datasheet leaves behavior during this interval unspecified and stopping could reject games that work on hardware.

References include the Winbond W25Q128JV datasheet, ArduboyFX and Arduboy-Python-Utilities (Mr.Blinky, CC0-1.0, consulted only for command usage and data layout without copying code), and the user's Rust version of `fx_flash.rs`.

### 1701 Data files (`fxload.fs`)

- Search beside the game's actual path for `game.bin`, `game-fx.bin` (as in the user's Rust version) and `fxdata.bin` (the name in NoIntro ZIPs), in that order. Use the first match. Only with `fxdata.bin`, read `fxsave.bin` as the initial save. All files are read-only. Without a match, leave the chip detached.
- Use the development programming layout. Data in 256-byte units precedes saves in 4 KiB units at the end of 16 MiB. The data pages match those in Manic Miner (FFB5), Prince of Arabia (v1.0 F15C, v1.1 and v1.2 F5B3) and Shadows and Eternity (FF9F).
- As in the flash cart builder, write RETI and the page (high byte first) to reserved interrupt vectors 0x14 (data) and 0x18 (when a save file exists). ArduGolf needs this because its embedded page FFB2 assumes no save and its embedded save page is 0.
- Oversized, empty or unreadable files stop with `phase=fx` before the window opens.
- Codex found no major defects. Task 1719 covered missing open, read and close fault injection tests and long paths.
- In 1719 (2026-12-08, Linux, OS failures injected with `strace`), failures during search, open, size query, read or close for any of the 4 names stopped with `phase=fx` and the filename. No chip or open file remained and another game could load immediately. A read failing partway reports `short read`. Paths work through 4087 bytes, 4088–4095 give `path too long` and 4096 or more stop with -4300 (`arduboy.fs` displays `window, sound or system error`).

### 1702 FX saves (`fxsave.fs`)

- Save only the 4 KiB sectors changed by the game to `game.fxs` beside it. Comments at the top of the source describe the format. If the data and save pages in the header or the hash of the first 64 KiB of loaded data differ, stop startup and preserve the file.
- On normal exit save after EEPROM (`AB@PLAY-SAVE`). Attempt both even if one fails and throw the first error. On error stops, skip saving and warn.
- Replacement follows the order in `save.fs`. Here any tmp or bak left after failure prevents the next save and startup until handled manually. This protects complete saves from being overwritten.
- One Codex finding, that `AB@FXS-UNCHANGED` consumes 1 extra value, was incorrect. `DUP E <> SWAP H AND OR` takes 1 value and returns 1. Added stack depth checks before and after saving.
- We split the tests into 3 suites (`run.fs`, `run-devices.fs` and `run-host.fs`) because emulator growth repeatedly exceeded the instruction limit (65535).

### 1703 Checks with 4 local games (Linux, 2026-12-07)

- Ran each headless for 30 virtual seconds with buttons. All 6 ROMs (4 games, including 3 versions of Prince of Arabia) reached gameplay beyond the title without stopping.
- We found and fixed two issues.
  - **Initial state.** The Arduboy FX bootloader (Cathy3K) leaves DDRD and PORTD in place, sends power-down to flash and starts the game with `jmp 0`. Manic Miner, Shadows and Eternity and ArduGolf only perform `in DDRD; ori D0; out DDRD`, leaving PD1 unconfigured as an output. With a chip attached, reset now sets PD1 to output high and the chip to power-down. We chose PD1 because all 4 programs manipulate PORTD bit 1. We did not reproduce other bootloader settings such as SPCR.
  - **Last bit.** Mode 0 samples the last bit half an SCK period before transfer completion. Subsequent CS and D/C changes treat the byte as delivered. ArduGolf had stopped because it raised OLED CS 1 cycle before completion.
- Fixed 1 Codex finding. Determine status BUSY at the last sampling instant instead of the time CS rises.
- Speed (i7-8700K, headless, first 30 virtual seconds, buttons enabled, 1 run) was 16% for ArduGolf, 14% for Manic Miner, 21% for Prince of Arabia v1.2 and 12% for Shadows and Eternity.
- Remaining checks at this stage covered actual games writing to FX (none did so in 30 seconds, though `tests/test-fxsave.fs` tested saving), FX games with window and audio, Windows and Mac. **The user directed us on 2026-12-07 to defer Windows tests.**

## 1696 Opening `.arduboy` and ZIP files directly (`archive.fs`, 2026-12-08)

- Pass the file just like HEX, e.g. `sigma emu/arduboy/arduboy.fs game.arduboy`. The initial `PK` signature identifies archives regardless of extension. Sigma ZIP words (1704) avoid extracting files to disk. Handling inside `AB-LOAD` makes this available to `AB-HEADLESS` as well. Only `AB-PLAY` attaches FX data, as for extracted files.
- FX ZIPs also open directly. This took little extra work and lets local FX ZIPs run unchanged. Read data directly into chip memory. For archives skip the search for a neighboring `.bin`.
- See the end of `SPECIFICATION.md` 7.1 for selection rules. Exclude `ArduboyMini` because its wiring differs. When both candidates exist, choose the first in `info.json` order.
- A small JSON reader handles `info.json`. To accommodate handwritten files it tolerates a BOM, trailing commas, newlines inside strings and characters after the end. Fields used in selection must be strings or null. Names serve only for archive lookups and never become disk paths.
- Create saves (`.eep`, `.fxs`) beside the ZIP using its base name. A `game.hex` extracted from `game.zip` in the same directory shares the save.
- HEX and `info.json` are limited to 1 MiB each and ZIP entry names to 255 bytes.
- Tests include `tests/test-archive.fs` (included in `run-host.fs`, passed 133280) and `.arduboy` coverage in `tools/check-play.py` (script and standalone executable, Linux).
- For all 532 local ZIPs and 4 `.arduboy` files (7 FX games), direct loading and loading after Python extraction yielded identical program and FX contents.
- The user-supplied `.arduboy` games SIEGE, Omega Horizon and Omega Monsters - Pocket Pet (FX) ran headless with buttons for 30 virtual seconds without stopping and reached gameplay. Speeds were 19%, 25% and 19% (i7-8700K, 1 run). Do not commit ROMs.
- Speed for 1943 was 37.2%, comparable to the earlier 37.4%. We rebuilt the executable in `.work/arduboy/sigma-fast/` from the current main branch.
- Of 5 Codex findings, we fixed incorrect field types, ZIP close failures and whitespace inside values. We documented and retained 2 behaviors consistent with extracted files. A failed FX load does not restore the previous ROM, and headless execution does not attach FX.
- Remaining checks included real `.arduboy` files with window and audio, Windows and Mac.

## 1697 Leave LEDs hidden (user decision, 2026-12-08)

`gpio.fs` continues to track on/off state. LEDs do not affect display, sound or controls. We did not count games using LEDs.

## 1698 User README (2026-12-08)

- Linked `README.md` and `README.ja.md` from both languages of `docs/README`.
- Ran the configuration examples (`AB-SCALE`, `AB-MUTE` and `AB-KEY!` with `-e`) on a virtual Linux display. Verified 6× window size and key settings. Copied the standalone executable to another directory and checked its usage display.
- Addressed 3 Codex findings (cleanup of leftover `.tmp` and `.bak` files, limits of testing and Zig instructions).

## 1699 Summary (2026-12-08)

| Item | Result |
| --- | --- |
| FX (1695) | Implemented and checked on Linux |
| `.arduboy` and ZIP (1696) | Implemented and checked on Linux |
| LED (1697) | Hidden |
| README (1698) | Japanese and English |

Remaining checks at this point

- Windows, window and audio, and FX saves were checked in 1710 below.
- Mac display, keys and audio.

Next steps were Windows checks (1710) and a performance prototype (1694).

## 1710 Windows checks (2026-12-08)

Claude on Windows ran the tests on a Ryzen 7 7700 with Windows 11 Pro 10.0.26300, using `0b1f612` built with `-Doptimize=fast`.

- 1712. `run.fs` passed 75764086, `run-devices.fs` 5050900 and `run-host.fs` 133280. All reported failed 0 and matched Linux. `build-app.fs` produced `arduboy.exe`, which shows usage without arguments.
- 1711 and 1713. With `tools/check-packages.py` we ran 6 FX files and 4 `.arduboy` files (2 with identical contents) headless with buttons for 30 virtual seconds. For all 10 files the cycle counts, CRC32 values for screen, data memory and FX contents, and save contents matched Linux. Saving and reloading in a directory with a Japanese name also passed. We later updated the tool to compare contents before saving and after reloading. All 10 files passed on Linux and skipping the save caused a failure as expected.
- Approximate speeds with 4 concurrent games were 14.8–29.8% on Windows and 11.4–23.4% on the Linux i7-8700K.
- No game wrote to FX during the 30 seconds.
- 1714. The user played Omega Monsters - Pocket Pet (FX, `.arduboy`) with `arduboy.exe` on Windows and **the display, audio and keys worked**. Exit created a `.fxs` file (4132 bytes, 1 sector) and left the original unchanged.
- Restarting began at the start. The user had only moved, and the record still held initial values. According to the distribution page, saving requires the computer aboard the spaceship. Starting over after movement alone is plausible. We found no evidence of a defect.
- Saving progress (Linux, headless). Starting from a `.fxs` file with modified record values, we moved to the computer. The game read the values and wrote the next record itself. The next launch read the same `.fxs` contents. Changes to bytes 1, 2, 4, 6 and 7 (zero-based) of the 8-byte record persisted in the new record. Byte 5 reverted from 1 to 0, and changing byte 0 from `0x50` to `0x40` reset all values. Both behaviors match the game program. Byte 0 marks the version. Byte 5 counts meals for the second pet and is ignored when there is no second pet.
- After the user played again on Windows, `.fxs` gained a changed record (`50 00 00 00 03 00 00 00`). Launching a copy headless changed only 2 game RAM locations (0x228 and 0xAEA) from 0 to 3. **The next launch restored a value changed during actual play**, as verified by Claude on Windows. The user could not see the difference because the initial screen does not show this value, the first pet's meal count.
- 1716. Saving an evolved pet (Linux, headless, `.work/arduboy/1716/evolve.py`). According to the program, the first pet evolves after 60 meals. We prepared a save with 59 meals and some food, then let the game proceed. In 3 of 6 random input sequences, the pet reached 60 meals, evolved and was saved at the computer. **Relaunching showed the evolved pet.** The other 3 sequences did not feed the pet in time, so it stayed unchanged. On Windows the 3 successful sequences matched Linux in intermediate values, screens and saves. The updated `check-packages.py` also passed all 10 files on Windows with unchanged values.
- 1715. No program changes. Updated README test coverage and save precautions.

## 1718 Stops found with button input (2026-12-08)

We ran the 410 games from 1670 plus BitWars and crates for 10 virtual seconds with buttons (`.work/arduboy/1718/play.py`). Of these, 399 continued without stopping and 13 stopped. These results predate the 1739 fix.

After the 1739 fix, we ran the remaining 297 ArduboyCollection games (1737, `.work/arduboy/1737/play.py`) under the same conditions. The 4 stops were Catacombs of the Damned, Farkle, Arduminer and Ardynia, at the points described below. Of the 412 games, we reran 186 plus all previously stopped games except the 2 FX-only games. Lion Tamer and Micro Tower Defense continued without stopping. The others stopped at the same points. We skipped rerunning the remaining roughly 220 games at the user's request to minimize tests through selection.

- Emulator defects affected Lion Tamer (1738, Timer1/3 PWM COM=1) and Micro Tower Defense (1739, interrupt immediately after `OUT SREG`). We fixed both and added tests that fail on the previous version.
- Game accesses outside the valid range (-4303 under decision 1668) affected Catacombs of the Dead, Farkle (1740), Dungeons 2 (2 versions), Arduminer (2 versions) and Ardynia. Farkle passes the first character of a name as the destination address, corrupting r0–r9.
- Unsupported features affected Launcher (flash self-programming) and Arduboy Visual Novel Demo (watchdog transfer to bootloader).
- ArduGolf (FX Only) and Shadows and Eternity ran without FX data. See above for runs with data.
- The Codex review of 1739 found no defects affecting game execution. We documented the difference in host SREG writes in SPECIFICATION.
- Linux window checks (`.work/arduboy/1718/window.py` and `golf.py`, virtual X11 display, real keys, audio to file) covered 1 game per loading method. We used Omega Monsters (FX) as `.arduboy` and ArduGolf with separate HEX and FX data files. Display, keys, sound and Esc exit worked in both and the original files stayed unchanged. We played ArduGolf through hitting the ball. An `.eep` file was also created. Neither game wrote to FX in these 2 runs, so neither created `.fxs` (see 1710 and 1716 for `.fxs` reads and writes).
