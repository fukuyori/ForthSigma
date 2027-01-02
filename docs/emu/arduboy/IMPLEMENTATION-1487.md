# 1487. USB startup support and compatibility testing with real games

English · [日本語](IMPLEMENTATION-1487.ja.md) · [Index](../README.md)

## Conclusions (2026-12-07)

- Of 317 ArduboyCollection games, 315 ran for the full 3 seconds. The only two that stopped, Arduminer and Ardynia, access memory out of bounds and are outside the supported scope (1668).
- Of 410 distinct binaries from the FX collection and NoIntro, 406 ran for the full 3 seconds. We identified why the 4 that stopped and the 6 that finished with a black screen are outside the supported scope (1670).
- We ran all 20 core set games for 10 seconds with and without input. All 40 runs finished and displayed the correct image (1679).
- FX flash, self-programming flash, wiring that differs from the production model and out-of-range data accesses remain unsupported.
- We retain one known difference from the datasheet. Timer0/1/3 outputs OCnx change at the instant of a match (1677). For an unspecified case, we reset the Timer4 counter to 0 on the next tick if it exceeds OCR4C (1676).
- The following record is chronological. References to remaining work, missing tests and pending checks describe the situation at the time.

## Record for 2026-11-28

Implementation date 2026-11-28. The overall task was still in progress. This record distinguishes measured results from work still to do.
External Forth handles all AVR execution, peripheral processing, input and screen capture.
We made no changes to Sigma, did no rebuilds or Git operations, did not run the Rust version and did not copy or redistribute ROMs.
We wrote only under `emu/arduboy/` and `.work/arduboy/`.

## Implementation and files

- `peripherals/usb.fs` implements the USB startup approximation without a connected host from section 6.6, endpoint selection, ready responses and a transmission log.
- `arduboy.fs` loads the USB code and connects it to reset.
- `snapshot.fs` stores the count and the cycle/endpoint/byte transmission records in tag 10, retaining the default version 1 format.
- `bus.fs` reports the requested address for out-of-range data accesses. Previously it reported the last successful address.
- `peripherals/irq.fs` / `tools/generate-peripherals.py` stop with a diagnostic on enabling unsupported watchdog IRQs and accept only the disabled state for TWCR.
- `tests/test-usb.fs` tests USB initialization and polling with hand-assembled AVR code containing no game ROM, WDT disabling, ready/configuration, endpoints, transmission limits, reset and snapshots.
- `tools/game-runner.fs` uses AB-LOAD, AB-RUN-CYCLES and cycle-scheduled AB-BUTTONS!, captures the 8192-byte framebuffer and emits short diagnostics.
- `tools/run-games.ps1` runs one game at a time on the fast build and records checkpoints, exit status, wall time and JSON results per game. Heavy runs are sequential.
- `tools/core-set.json` lists 20 permissively licensed games selected from game.ini entries. It contains no ROM data.
- `tools/framebuffer-png.py` converts only the 8192-byte screen written by Forth to PNG. It plays no part in AVR execution.
- `preflight.fs` and `tools/preflight.py` check new reserved words for collisions.

## References and specification changes

The primary reference is section 6.6 of the accompanying SPECIFICATION.md (approved startup approximation).
We consulted [avr-libc iom32u4.h](https://github.com/avrdudes/avr-libc/blob/main/include/avr/iom32u4.h) on GitHub
to check WDTCSR at 60, the WDE/WDCE/WDIE bit positions and SE/SM in SMCR. We also checked TWCR=BC and the PWM4A/COM4A bits in TCCR4A against the header without copying its text.
We consulted the [GitHub mirror of the Atmel ATDF](https://github.com/avr-rust/avr-mcu/blob/40d15c1c56c34926f0ee3a00cff2ceda491d8389/packs/atmega/ATmega32U4.atdf) for register names and bit fields without copying its text.
The fixed USB ready values approximate startup and do not represent precise datasheet states. We used no other web sources.

We added register addresses and the limits of the approximation to SPECIFICATION.md section 6.6.

| Register (hex) | Behavior |
| --- | --- |
| UHWCON D7, USBINT DA | Retain state |
| USBCON D8 | Retain USBE/FRZCLK/OTGPADE (B0) |
| USBSTA D9 | Fixed at 08 |
| UDCON E0, UDINT E1, UDIEN E2 | Retain state. No USB IRQ |
| UDADDR E3 | Return the written value OR 80 |
| UEINTX E8 | Fixed at A1. Still ready after accepting a clear |
| UENUM E9 | Low 3 bits. Accept 0..6, return -4304 for 7 |
| UERST EA, UECONX EB, UECFG0X/1X EC/ED, UEIENX F0 | Shared state latch. No actual endpoint bank or FIFO |
| UESTA0X/1X EE/EF | Fixed at 61/00 |
| UEDATX F1 | Read=0. For ep>=3 writes, record up to 65536 cycle/ep/byte entries and log in hex |
| UEBCLX/HX F2/F3 | Fixed at 40/00 |

The only addition for TWCR=BC is read=0/write=0. It generates no TWI communication or IRQ. Nonzero writes return -4304.

We use the existing PLLCSR behavior that sets PLOCK immediately on PLLE. USB clocking, actual enumeration, host connection and reception remain outside the implementation.
The startup approximation returns USB ready values regardless of PLL or attach state.
WDTCSR accepts only preparation for disabling and the disable operation itself. Reads return 0. WDE without WDCE and WDIE return -4304.
Watchdog reset, sleep modes other than idle and other unsupported accesses still stop with diagnostics.
We added the space requirement of 189034+10×record count for tag 10 to STATE_FORMAT.md.

## Regression tests

Results for the initial USB implementation

| Command | Last line | Exit status |
| --- | --- | ---: |
| `.\.work\arduboy\fast\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 5170432 failed 0 skipped 0` | 0 |
| `.\zig-out\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 5170432 failed 0 skipped 0` | 0 |

Existing executables used without rebuilding

| path | byte | SHA256 |
| --- | ---: | --- |
| `.work/arduboy/fast/bin/sigma.exe` | 2610688 | `a341ee9e6b1a979c487d3dfe4eb7d4cc1ac0dc1850189fb84eae702dfe552e8f` |
| `zig-out/bin/sigma.exe` | 15864320 | `744def2a4252e6dfc77765fe292176c233baa49db472cb608af8659441f451f1` |

The logs are `.work/arduboy/1487/fast-test.log` and `standard-test.log`.
The final fast run included the WDIE negative test, diagnostic addresses and disabled TWCR state. It reported
`passed 5170449 failed 0 skipped 0` and exited with 0 (`fast-final.log`). The standard build printed the same last line and exited with 0 (`standard-final.log`).
The runner test that pressed and released A at cycles 10 and 20 of the hand-assembled sum ROM also reported `RUNNER PASS` and exited with 0.
The sequential PowerShell script exited with 0 and generated a checkpoint for a hand-assembled 43-cycle HEX file.
The ARDUBOY errors in negative tests are intentional diagnostics.

## Full survey before the change (requested budget of 3 virtual seconds)

ArduboyCollection contains 317 actual .hex files. Each run had no input and a budget of 48000000 cycles.
All stopped with diagnostics before reaching the budget. The batch process exited with 0 because the runner caught each game exception.
All results are in `.work/arduboy/1487/before.log`.

| Result | Games |
| --- | ---: |
| ok | 0 |
| -4304 / D8 USBCON write | 312 |
| -4304 / 4E SPDR write | 2 |
| -4304 / C0 TCCR4A write | 1 |
| -4304 / BC read | 1 |
| -4303 / data out of range | 1 |
| Total | 317 |

The old log entry address=07B3 retained the previous access, so it did not identify the failing address.
In 1487 we corrected the order in which the bus updates diagnostics. A rerun with traces will establish the cause.
The 5 stops unrelated to USBCON occurred before USB implementation and must be assessed separately from the USB change.

## Additional startup diagnostics and timing

The game 1943 (see below for the author and license)
ran for 1600000 cycles, or 0.1 virtual seconds, without stopping.
Results were code=0, cycle=1600000, 979 lit pixels, 4800 PCM samples, process exit 0 and wall time 44.1337378 seconds.
See `.work/arduboy/1487/pilot.log`, `pilot.raw` and `pilot.png`.
Visual inspection of the PNG showed large white outlined letters extending off the screen. This intermediate startup image cannot establish whether the title or gameplay screen passes.

Estimate based on extrapolating this single run at constant speed. Running 317 games for 3 seconds each would take about 116 hours,
and 20 games for 10 seconds under 2 conditions (with and without input) about 49 hours. Actual times depend on ROM speed and stops.
We will also run a 32,000-cycle startup diagnostic across all games. **The 3-virtual-second survey is still required.**
The number of post-change 3-second runs and the pass count for the 20 games remain to be determined. Successful startup alone does not count as a pass.

The additional 32,000-cycle (0.002 virtual seconds) diagnostic completed across all 317 games with process exit 0.

| Additional diagnostic result | Games |
| --- | ---: |
| Reached at least 32,000 cycles | 314 |
| -4304 / 4E | 2 |
| -4303 / data out of range | 1 |
| Total | 317 |

See `.work/arduboy/1487/startup.log`. The executable predates the final address fix, so the out-of-range address still reads 07B3.
The conditions differ from those in the 3-second budget table above. This table cannot establish a before/after compatibility comparison or completion of 3 seconds.

### Remaining stops identified in individual traces

> Interim record. We subsequently addressed each item below or classified it as out of scope (see Conclusions above).

`.work/arduboy/1487/probe.log` records the 400,000-cycle budget and the last 256 trace entries at each stop.

| Title/source | Observed stop condition | Remaining work |
| --- | --- | --- |
| Evade 2 / ArduboyCollection | At cycle 172588, write 42 to TCCR4A=C0. PWM4A and COM4A=1 | PWM COM=1 initially unsupported under section 6.1. Check the datasheet output table before deciding on an extension |
| Pipe Boy / ArduboyCollection | At cycle 351658, read TWCR=BC | Reached 400,000 cycles after adding only TWCR read=0/write=0. Nonzero writes still return -4304 |
| Ardynia / ArduboyCollection | At cycle 11001, STS to data 18C6 | Confirmed above data limit 0AFF. Check the target model and build. Do not work around this by expanding RAM |
| Starduino / ArduboyCollection | At cycle 12661, SPDR write with SPCR=5C (master/MSB/SPI mode 3) | Section 6.2 covers only mode 0. Verify SSD1306 clock requirements in primary sources before extending support |

Before the change StarduinoTurbo also stopped at the same PC/opcode/address. We collected an individual trace only for Starduino.
We left these issues open pending evidence, without implementing speculative behavior or declaring them out of scope.

## Core set (7 genres, 20 games)

We use the game.ini entries as supplied, without reauditing license texts or guessing author names.
For acceptance, compare two 10-second runs with the same seed, one with no input and one pressing A at 3 seconds, B at 5 seconds and Right at 7 seconds for 0.5 seconds each.
Both runs must finish without stopping and yield nonempty, distinct final images. Inspect the PNGs visually.
Run the control for the same number of cycles to distinguish input responses from changes over time.

| Title | Author | License | Genre | Result | Screen |
| --- | --- | --- | --- | --- | --- |
| 1943 | Simon Holmes (filmote) | MIT | Arcade | 10-second test pending | Awaiting review (later checked) |
| Bangi | Ignacio Viña (igvina) | Apache-2.0 | Action | 10-second test pending | Awaiting review (later checked) |
| Choplifter | Simon Holmes (filmote) | BSD-3-Clause | Action | 10-second test pending | Awaiting review (later checked) |
| Fire | Simon Holmes (filmote) and Stephane C (vampirics) | MIT | Action | 10-second test pending | Awaiting review (later checked) |
| Helii | BHSPitMonkey | MIT | Action | 10-second test pending | Awaiting review (later checked) |
| 1944 | Press Play On Tape (Filmote and Vampirics) | MIT | Arcade | 10-second test pending | Awaiting review (later checked) |
| Ardu-man | Seth Robinson | MIT | Arcade | 10-second test pending | Awaiting review (later checked) |
| Pong | Taylor Hansen (CrazyGuy108) | MIT | Arcade | 10-second test pending | Awaiting review (later checked) |
| CastleBoy | jlauener | MIT | Platformer | 10-second test pending | Awaiting review (later checked) |
| Nohzdyve | Daniel C (Electro L.I.B) | MIT | Platformer | 10-second test pending | Awaiting review (later checked) |
| ARDecipher | databhor | MIT | Puzzle | 10-second test pending | Awaiting review (later checked) |
| ArduLO | Jon Thysell | MIT | Puzzle | 10-second test pending | Awaiting review (later checked) |
| Minesweeper | Pharap | Apache-2.0 | Puzzle | 10-second test pending | Awaiting review (later checked) |
| Reversi | obono | MIT | Puzzle | 10-second test pending | Awaiting review (later checked) |
| Ard-Drivin | Rem and LP | MIT | Racing | 10-second test pending | Awaiting review (later checked) |
| Ardu-Racer | tonym128 | MIT | Racing | 10-second test pending | Awaiting review (later checked) |
| Dark & Under | Garage Collective (Cyril Guichard (Luxregina), Simon Holmes (Filmote), Pharap) | BSD-3-Clause | RPG | 10-second test pending | Awaiting review (later checked) |
| Rogue | BlueMax | MIT | RPG | 10-second test pending | Awaiting review (later checked) |
| Galaxion | tako2 | MIT | Shooter | 10-second test pending | Awaiting review (later checked) |
| Night Raid | Evan Barger | MIT | Shooter | 10-second test pending | Awaiting review (later checked) |

## Rerunning

Run from PowerShell at the repository root using only the existing fast build. Specify a new directory for output.

```powershell
.\emu\arduboy\tools\run-games.ps1 -Mode survey -Output .work/arduboy/1487/after
.\emu\arduboy\tools\run-games.ps1 -Mode core -Output .work/arduboy/1487/core
python emu/arduboy/tools/framebuffer-png.py .work/arduboy/1487/core
```

`-Resume` skips games completed with the same Forth source, runner, fast executable, ROM hash and settings. An interrupted game restarts from the beginning.
Each game writes `NNN.log`/`NNN-status.json`. The summary is in `results.json`. Process exit=0 alone does not constitute a pass.
Pass the original HEX path to AB-LOAD. Leave the ROM file and adjacent EEPROM unchanged.
The FX collection and NoIntro had yet to run at this point. FX .bin files are out of scope. For ROMs with unknown licenses record only title/source.

## Remaining work and recommendations

> Interim record. We subsequently addressed each item below or classified it as out of scope (see Conclusions above).

- Run all 317 games for 3 seconds after the change, plot a histogram of stop reasons and compare results before and after.
- Run 20 games for 10 seconds each with and without input, check responses and inspect PNGs visually. The pass count remains open.
- Check further evidence on SPDR, Timer4 and out-of-range data accesses. Run PipeBoy for longer after the TWCR change. Establish causes before fixing gaps within scope.
- USB host/actual CDC connections, watchdog reset and FX flash are outside scope. Do not silently ignore these operations.
- Leave the optional FX collection survey until the standard version passes acceptance.

We recommend continuing the sequential tests in Forth and reusing long-run checkpoints in the next survey.
This record alone establishes neither completion of 1487 nor compatibility with all games.

## Outstanding access to primary sources

We need to consult the clock and output tables in primary sources before implementing SPI mode 3 and Timer4 PWM COM=1 semantics.
We located the [SSD1306 datasheet file](https://github.com/libdriver/ssd1306/blob/main/datasheet/ssd1306_datasheet.pdf) on GitHub.
The GitHub connector reported the PDF as unsupported/too large, web retrieval returned a cache miss and PowerShell connections to GitHub were refused. We could not read the text.
We kept the existing diagnostics pending evidence for SPI/Timer4 extensions.
We recommend granting read access to the official Microchip/Atmel and SSD1306 PDFs cited in the specification for cross-checking.

## Long-run validation status

We started a job with `.work/arduboy/1487/long-run.ps1` to run 317 games sequentially for 3 seconds each under `after-usb-twi/`,
followed by sequential 10-second control and input runs for 20 games under `core/`.
Check `.work/arduboy/1487/long-run-state.txt` for the current phase and each `results.json` for completions and results.
At launch, the post-change 3-second survey had 0 completions and the core set had 0 runs.
A running job does not indicate a pass or completion.
If the Forth code, runner, fast executable or ROM changes, the job stops before the next game to avoid mixing conditions.
Use a new output destination for a rerun. Use `-Resume` only under identical conditions.
Visual PNG checks, fixes for stop causes, any necessary retests and the final table for this record remain after automation.

## 2026-12-05 Full Linux survey and Timer4 support

### Survey conditions

- The fast build of main `303171c` (through 1614 U8) ran on an i7-8700K with `-Doptimize=fast -Dfast-loop=on -Dnative-code=l1`.
- Optimizations 1491–1614 reduced wall time for 0.1 virtual seconds of 1943 from 44.1 seconds (11/28, Windows) to 0.49 seconds. Running 3 virtual seconds took 14 seconds.
- We retained `tools/game-runner.fs`. On Linux, `.work/arduboy/1487/run_survey.py` launched 6 games in parallel, one process per game, with deterministic results.
- No input, 48000000 cycles (3 virtual seconds).

### Results for 317 games × 3 seconds (`.work/arduboy/1487/survey-3s/`)

| Result | Games |
| --- | ---: |
| Completed 3 seconds without stopping | 304 |
| -4304 TCCR4A=42 (Timer4 PWM with COM4A=01) | 5 |
| -4304 TCCR1B=10/12 (Timer1 PWM with TOP=ICR1 at 0) | 2 |
| -4304 immediately after SPSR (0x4D) (suspected pin check during SPI transfer, pending investigation at the time and later checked) | 2 |
| -4304 SPDR write (SPCR=5C, SPI mode 3) | 2 |
| -4303 data out of range (above 0x0AFF) | 2 |
| Total | 317 |

- Of the 304 games that finished, 3 ended with blank screens. Completion establishes only that execution continued without input. Playability requires separate checks.
- The 5 Tiny games (Tiny Depth, Tiny NS-Tower, Tiny Sokoban, Tiny Asteroids and Tiny Digital Invader) finished but took about 820 seconds for 3 virtual seconds (about 60 times as long as 1943). Profiling attributed most of this time to timer synchronization (AB@TIMER-ADVANCE and AB@IRQ-SYNC almost every instruction).
- TCCR4A stopped Evade 2, BiriBiriBeat, abSynth FM, Sensitive and Ardletics. TCCR1B stopped HP35boy and CyberHack. SPSR appeared in TTyGO and Little Rook Chess. SPI mode 3 stopped Starduino and Starduino Turbo. Out-of-range accesses stopped Ardynia (cycle 11001, STS to 0x18C6) and Arduminer (cycle 18385048, ST to 0x286F).

### Timer4 support

Our primary source was the Microchip ATmega16U4/32U4 datasheet PDF (Atmel-7766J, 04/2016). We obtained it with user permission on 2026-12-05 and extracted the text locally for reading without incorporating the text into the project.

- With COM4A=01 and PWM4A (Tables 15-6/15-7), OC4A (PC7) has the same waveform as COM4A=10 and /OC4A (PC6) has its inverse. ArduboyTones uses this for high volume. Complementary outputs on channels B/D remain unsupported and stop execution. Only DT4=0 is accepted, so there is no dead time.
- For ENHC4 in TCCR4E (15.6.2), OCR4A/B/D read back as written. Comparisons use the value shifted right by 1 bit. We omit matches on the opposite edge of the same timer clock due to the LSB (half a clock late). OC4OE (PWM6) still stops execution.
- PWM4X in TCCR4B (15.12.2) inverts both OC4x and /OC4x on PWM channels.
- Added tests in `tests/test-peripherals.fs` for PC6/PC7 waveforms, PC6 disconnection at COM4A=10, ENHC4 comparison values, stops on channel B and OC4OE, and PWM4X inversion. Arduboy tests on the fast build reported passed 75992706 failed 0 with defaults and `--no-native-code`. The arduboy-long instruction count changed by +0.008%.
- We reran the 5 games for 3 seconds each (`.work/arduboy/1487/t4-3s/`). Evade 2, abSynth FM, Sensitive and Ardletics finished with nonsilent samples. BiriBiriBeat stopped at PWM4X and finished after we added support.

### Remaining work

> Interim record. We subsequently addressed each item below or classified it as out of scope (see Conclusions above).

- Establish the causes and decide on specifications for the 2 games each affected by TCCR1B (PWM with ICR1=0), stops immediately after SPSR, SPI mode 3 and out-of-range data accesses.
- Improve timer synchronization speed in the Tiny games.
- The 10-second comparison with and without input and visual PNG inspection of the 20 core set games were still pending at this point (completed later).

## 2026-12-06 Core set acceptance (Linux, 10 virtual seconds)

- We used `.work/arduboy/1487/run_core.py OUTDIR [JOBS]` with the same core conditions as run-games.ps1 (no input, then A at 3 seconds, B at 5 seconds and Right at 7 seconds for 0.5 seconds each). The executable was `sigma-u8-native` (src unchanged since `303171c`). See `.work/arduboy/1487/core-10s/`.
- All 40 runs (20 games × 2 runs) completed 10 seconds without stopping (reason=budget). Running 12 in parallel took about 37 minutes.
- Input changed the final screen in 18 games. The other 2 were
  - Nohzdyve. Both runs showed ACCEPT/REFUSE. A, B and Right appeared unable to advance this screen.
  - Ardu-Racer. Both runs showed the title menu with Cont selected. A appeared ineffective. We had yet to investigate the cause.
- With input, Helii ended on a mostly black screen with only a white stripe. At this point it was unclear whether this was a transition or corruption (resolved later).
- **Screen orientation.** AB-FRAMEBUFFER uses the SSD1306 chip orientation, applying A1 and C8 as specified. Arduboy games send A1 and C8 on startup. The actual hardware mounts the panel rotated 180 degrees, so all PNGs appeared rotated 180 degrees. After a 180-degree rotation, all 40 looked correct as title, menu or gameplay screens.
- Several ROMs beyond the Tiny games also run slowly. Bangi, Helii, Ardu-man, Nohzdyve and Galaxion take about 15–37 minutes for 10 seconds.
- **User decision (2026-12-06). AB-FRAMEBUFFER returns the screen as a person sees it on a physical Arduboy.** AB-FRAMEBUFFER in `ssd1306.fs` places panel pixel (127−x,63−y) at screen (x,y). AB@OLED-PIXEL and GDDRAM retain panel coordinates. We updated section 6.4, `tests/roms/display-sound.md` and the expected indices in `tests/test-devices.fs` for screen orientation. Tests reported passed 75992706 failed 0 on the fast build with defaults and `--no-native-code`. We verified that the 1943 title appeared upright. The raw files and PNGs in `core-10s/` retain the old orientation (rotated 180 degrees).
- We checked the remaining 3 games at 0.5-second intervals (`.work/arduboy/1487/timeline.py OUTDIR ROM "seconds:mask,…" "seconds,…"`, results under `.work/arduboy/1487/tl/`). Input timing and game progression explained all 3 cases. We found no emulator defect.
  - Ardu-Racer. A at 3 seconds enters Level 1 and B at 5 seconds returns to the title. Right at 7 seconds has no effect on the title menu.
  - Nohzdyve. The startup sequence (author credit → PLEASE WAIT … IS LOADING → face) lasts about 10 seconds. ACCEPT/REFUSE first appears at 10 seconds. All inputs fell during the sequence.
  - Helii. A starts play at 3 seconds. Releasing A makes the helicopter fall and crash at about 5.5 seconds. The score then flashes on and off. At 10 seconds it was off.
- This concludes acceptance for the 20 core set games. All 40 runs finished, every screen was correct and we explained the apparent lack of progress with input in 3 games.

## 2026-12-06 Causes of the remaining 8 stops

We examined the instructions around each stop with a small disassembler, `.work/arduboy/1487/avrdis.py ROM word-address [before] [after]`.

| Type | ROM | Cause |
| --- | --- | --- |
| Timer1 PWM with TOP=0 | HP35boy, CyberHack | Initialization writes TCCR1B (WGM13=1) first, then ICR1 a few instructions later. HP35boy writes TCCR1B=10 (no clock), then TCCR1A=0. CyberHack writes TCCR1A=F2, TCCR1B=12 (clk/8), then ICR1=00FF about 6 cycles later. TOP=0 lasts only a few cycles. The emulator currently stops as soon as it receives a PWM setting with TOP=0 |
| OLED command 2E | TTyGO, Little Rook Chess | When the SPI transfer completes, SSD1306 stops on command 2E (Deactivate scroll) with `ARDUBOY OLED byte=46`. Section 6.4 specifies a stop for scroll commands 26..2F. The transfer simply happens to complete in the SPSR wait loop |
| SPI mode 3 | Starduino, Starduino Turbo | Writing SPDR with SPCR=5C (CPOL=1, CPHA=1) stops execution. Section 6.2 accepts only mode 0 for OLED |
| Data out of range | Ardynia, Arduminer | Ardynia executes `sts 0x18C6,r28` (r28=FF). The address is a constant embedded in the instruction, a game bug. Arduminer executes `ldd r24,Z+0` with Z=0x08C7 + (32-bit value mod 20000). The 20000-byte range starting at 0x08C7 leads to a read outside SRAM (0x286F). The datasheet does not specify hardware behavior for either case |
- **User decision (2026-12-06). For PWM with TOP=0, freeze the timer until TOP becomes nonzero and let execution continue.** We added AB@TIMER-FROZEN? (PWM and TOP=0) to `generate-peripherals.py`. AB@TIMER-DIV then returns 0 as if the clock were off. We removed the 2 TOP=0 stop checks on writes to the low ICR/OCR byte and control registers. AB@TEST-ZERO-TOP replaces AB@TEST-BAD-ZERO-TOP. It checks that the HP35boy and CyberHack write sequences leave the counter frozen, writing ICR1 starts counting and returning it to 0 freezes the counter there. Tests reported passed 75992713 failed 0 (defaults and `--no-native-code`).
  - HP35boy ran for 3 seconds and showed the calculator.
  - CyberHack advanced to cycle 440207 and stopped at TIMSK1=21 (ICIE1 and TOIE1). Section 6.2 stops on capture enable. WGM1=1010 (phase correct, TOP=ICR1). The datasheet entry for ICF1 in TIFR1 states that when ICR1 serves as TOP, the counter reaching TOP sets ICF1. CyberHack has a TIMER1_CAPT handler (0x2C1D) and appears to use it as a periodic interrupt.
- **User decision (2026-12-06). Accept Timer1/3 CAPT only in WGMs using ICR as TOP and set ICF when the counter reaches TOP.** The ATmega16U4/32U4 datasheet (Atmel-7766J, 04/2016, retrieved again with user permission) describes this behavior for ICFn in TIFRn when ICRn is TOP. We also consulted the CTC, fast PWM, phase correct and phase and frequency correct sections.
  - Increased interrupt sources from 18 to 20 (18 = Timer1 CAPT, vector 0020. 19 = Timer3 CAPT, vector 003E). AB@CPU-PENDING preserves vector order (`generate-cpu.py`). Updated `state.fs` and `generate-peripherals.py` for TIFR/TIMSK bit 5, ICF at TOP, distance to a stop at TOP in CTC and stops in other WGMs.
  - Updated diagnostic snapshots to version 2 (20 flags and masks, 189038 bytes) and corrected offsets in `docs/STATE_FORMAT.md`.
  - Added AB@TEST-CAPTURE-TOP. Adding ICF to the independent oracle from 1485 (`generate-peripheral-tests.py`) increases expected values for WGM 8/10/12/14 by +32. Updated the pending order and snapshot version/size tests. Results were passed 75992758 failed 0 (defaults and `--no-native-code`).
  - CyberHack completed 3 seconds and showed the startup screen (PRESS PLAY ON TAPE). It entered the CAPT vector 480 times in about 2 million cycles at intervals of about 4060 cycles (phase correct, ICR1=FF, clk/8 period 4080 cycles).
  - We compared arduboy-long (`.work/arduboy/1609/long.fs`, 4 million cycles of 1943) with the emulator before today's timer changes (`511ffc5`). PC and GDDRAM hash matched. This Linux machine disallows perf (perf_event_paranoid=4), so we compared elapsed times. Medians of 5 runs each went from 1.277 seconds to 1.281 seconds (+0.35%, within run-to-run variation).
- **User decision (2026-12-06). Accept SSD1306 command 2E (Deactivate scroll) as a no-op.** The scroll table in chapter 9 and section 10.2.3 of the SSD1306 datasheet (Solomon Systech, Rev 1.5, Aug 2010, PDF obtained from libdriver/ssd1306 on GitHub with user permission) specify a 1-byte command without arguments that stops scrolling configured with 26h/27h/29h/2Ah. Scroll setup and activation commands (26/27/29/2A/2F) and A3 still stop execution. Updated `ssd1306.fs`, section 6.4 and `tests/test-devices.fs` (the byte after 2E is a command, 2F stops). Results were passed 75992761 failed 0 (defaults and `--no-native-code`). TTyGO and Little Rook Chess completed 3 seconds, showing the startup screen and menu.
- **User decision (2026-12-06). Also accept mode 3 (CPOL=1, CPHA=1, MSB first) for OLED SPI transfers.** Section 8.1.3 of the SSD1306 datasheet (Rev 1.5) describes SDIN shifting into the 8-bit register in D7..D0 order on each rising SCLK edge. According to ATmega16U4/32U4 datasheet Table 17-2, mode 0 samples on the rising (leading) edge and mode 3 sets up on the falling (leading) edge and samples on the rising (trailing) edge. Both deliver the same bit on the rising edge read by SSD1306. Modes 1/2 and LSB first still stop. Updated AB@SPI-CHECK in `generate-peripherals.py` → `spi.fs` (DORD|MSTR|CPOL|CPHA in SPCR equals 16 or 28), section 6.2 and tests (mode 3 transfer in `test-devices.fs`, mode 1/mode 2 stops in `test-peripherals.fs`). Results were passed 75992766 failed 0 (defaults and `--no-native-code`).
  - Starduino and Starduino Turbo completed 10 seconds (A at 3 seconds and Right at 6 seconds). A starts play from the title and the score increases (`.work/arduboy/1487/tl/Starduino*`).
  - Median arduboy-long time over 5 runs was 1.27 seconds before and after, with identical PC and GDDRAM hash.

## 2026-12-06 Codex review (6 blocks)

At the user's request, Codex (`codex exec -s read-only`) reviews each block Claude implemented. See `.work/arduboy/1487/review/` (`*-prompt.md`, `*-result.md`) for requests and results. We submitted today's 5 blocks and the preceding Timer4 change (`f2ac93b`). There were no significant findings for screen orientation or 2E.

We checked the findings and corrected those requiring no specification decision.
- CAPT. The all-vector test in `test-cpu.fs` still used 18 sources. We updated it to 20. The comparison snapshot in `test-peripherals.fs` checked just 18 cells for flags/masks. It now checks 20. We corrected the tag 10 space requirement in section 9 and STATE_FORMAT from 189034 to 189038.
- TOP=0. With Timer4 PLL (multiple ticks per 1 CPU cycle), ticks remaining in the same call after loading TOP=0 from the buffer still counted and set compare flags. We now discard them immediately. When a control write set TOP=0, AB@TIMER-ENDPOINTS saw OCR=TOP and changed the output. It now takes no action for TOP=0, consistent with section 6.1 (no flags, output or IRQ).
- 2E. Added a test that 2E in argument position (`81 2E`) is read as an argument.
- Tests reported passed 75992841 failed 0 (defaults and `--no-native-code`). The new tests fail with the preceding timers.fs (output latch 1 and, with PLL, OCF4A set and TCNT4=0). Median arduboy-long time changed from 1.27 to 1.28 seconds within run-to-run variation. PC and hash matched.

The following items require specification decisions.
- TOP=0 (`49a0cce`). In PWM with OCR as TOP (e.g. Timer1/3 WGM 15, Timer0 WGM 5/7 and Timer4 OCR4C), OCR writes enter a buffer and transfer at TOP/BOTTOM. The frozen counter never reaches TOP/BOTTOM and cannot resume.
- Timer4 (`f2ac93b`). Toggling ENHC4 does not recalculate the active compare value. Enabling both OC3A and /OC4A on PC6 combines their outputs with OR. Check the datasheet for priority.
- SPI mode 3 (`6cc5a95`). Changes to SPCR during transfer (mode or prescaler) go unchecked, a preexisting omission.
- The Codex review of `632b461` (`review/fix1-result.md`) found no new significant issues.
- **User decision (2026-12-06). Transfer OCR writes immediately while frozen at TOP=0, without waiting for a buffer update.** When TOP=0, the counter is always at both TOP and BOTTOM, so hardware should transfer on the next timer clock. This lets modes using OCR as TOP resume (e.g. Timer1/3 WGM 15, Timer0 WGM 5/7 and Timer4 OCR4C). Updated `AB@TIMER-THAW` (generator → `timers.fs`), section 6.1 and tests (Timer1 WGM15, Timer0 WGM7, Timer4 fast PWM OCR4C). Tests reported passed 75992847 failed 0 (defaults and `--no-native-code`). The new tests fail on the old timers.fs (TCNT1 stays at 0). Median arduboy-long time was 1.28 seconds before and after, with identical PC and hash.
  - The Codex review (`review/thaw-result.md`) found that endpoint outputs (e.g. 100% duty at OCR=TOP) did not update immediately on resuming. AB@TIMER-THAW now calls AB@TIMER-ENDPOINTS after the buffer transfer. A new test checks for output latch 1 with COM1A=2, OCR1A=TOP and no clock. Results were passed 75992848 failed 0 (defaults and `--no-native-code`). The test fails before the fix.
- The Codex review of `c29d488` (`review/thaw2-result.md`) found no significant issues.
- **User decision (2026-12-06). Recompute active compare values immediately when Timer4 ENHC4 changes (Codex finding, datasheet 15.6.2).** For channels with no pending buffered value, recompute from the last write. For channels with pending values, shift the active value right by 1 bit when setting ENHC4 to 1. Clearing ENHC4 to 0 with such a channel stops with -4304 because the LSB of the active value is lost. Updated `AB@TIMER-REENHANCE` and AB@TIMER-CHECK (generator → `timers.fs`), section 6.1 and test `AB@TEST-T4-ENHC4-SWITCH`. Results were passed 75992858 failed 0 (defaults and `--no-native-code`). The previous timers.fs fails (compare value remains 9).
  - Codex (`review/enhc4-result.md`) found no implementation defects but pointed out that the tests neither advanced the clock nor exercised an actual buffer transfer. Added cases for a compare value crossing the counter as the clock advances (OCF4A sets on the next pass), rewriting ENHC4=1 without a double shift, transfer at TOP (pending 16 enters as 8) and accepting ENHC4=0 when only OCR4C is pending. Results were passed 75992866 failed 0 (defaults and `--no-native-code`).
  - The second Codex review (`review/enhc4b-result.md`) found no defects. Added tests for transfer timing at TOP (4 at tick 19, 8 at TOP on tick 20), a match at 8 on the next pass, ENHC4=0 changing 4→9 with a match at 9 on the same pass and immediate output change when the compare value becomes TOP (OCR4A=41→20, OC4A high). Results were passed 75992876 failed 0 (defaults and `--no-native-code`).
  - The third Codex check (`review/enhc4c-result.md`) identified only a missing test for output when the compare value becomes 0. Added it (OCR4A=1→0, OC4A high since BOTTOM immediately goes low). Results were passed 75992879 failed 0 (defaults and `--no-native-code`).
- The same commit addressed the Codex ENHC4 finding through `4142933` (`review/enhc4c-result.md`).
- **User decision (2026-12-06). Stop with -4304 on writes enabling both Timer3 OC3A (COM3A≠0) and Timer4 /OC4A (PWM with COM4A=01) on PC6 (Codex finding).** Datasheet Table 10-7 (Atmel-7766J 04/2016) lists only OC3A for PC6 PVOV and omits /OC4A. It appears to come from another device because it retains SRE/XMM formulas for external memory absent from ATmega32U4. Section 10.3.2 also omits simultaneous operation. Unlike PB7 OC1C and OC0A (chapter 16 modulator), this case is unspecified. Updated AB@TIMER-CHECK (generator → `timers.fs`), section 6.1 and test `AB@TEST-PC6-SHARED` (stop in either write order, accept each alone and COM4A=10 with OC3A). Results were passed 75992883 failed 0 (defaults and `--no-native-code`).
  - Only games using Timer4 complementary outputs can use /OC4A. The 3-second survey found 5 such games that had stopped before complementary output support. BiriBiriBeat, Evade 2, abSynth FM, Sensitive and Ardletics all completed 3 seconds (`.work/arduboy/1487/pc6-3s/`).
  - Codex review (`review/pc6-result.md`). (1) Datasheet 15.12.3 marks TCCR4C bits 7..4 (COM4A1S/0S, COM4B1S/0S) as R/W shadow bits of COM4A/COM4B. The emulator silently discards them, a preexisting omission. Whether writes affect TCCR4A is unspecified and awaits a user decision. (2) Added tests for rejected writes leaving no changes, override restoration and independence from DDRC6. Results were passed 75992890 failed 0 (defaults and `--no-native-code`).
- The Codex check of `a1533e7` (`review/pc6b-result.md`) found no significant issues.
- **User decision (2026-12-06). Accept TCCR4C bits 7..4 (COM4A1S/0S and COM4B1S/0S) only if they match the current COM4A/COM4B in TCCR4A. Stop with -4304 otherwise. Reads return COM4A/COM4B from TCCR4A (Codex finding).** Datasheet 15.12.3 only labels these R/W shadow bits without specifying any effect on TCCR4A. Matching values yield the same result under either interpretation. Silently discarding them had allowed writes via TCCR4C to bypass the PC6 stop. Updated AB@TIMER-CHECK and AB@TIMER-READ (generator → `timers.fs`), section 6.1 and `AB@TEST-T4-SHADOW`. The existing FOC test wrote shadow 0 with COM4A=01, so we added 64 to the shadow. Results were passed 75992898 failed 0 (defaults and `--no-native-code`). All 5 Timer4 games completed 3 seconds (`.work/arduboy/1487/shadow-3s/`). Median arduboy-long time went from 1.27 to 1.28 seconds (within variation). PC and hash matched.
  - Codex (`review/shadow-result.md`) found no defects. Added tests for COM4B (with TCCR4A=32, accept 32, stop on 0 and read 32) and restoring the override after a stop. Results were passed 75992903 failed 0 (defaults and `--no-native-code`).
- After `9bed074`, the same commit addressed the Codex findings on shadow bits.
- **User decision (2026-12-06). Stop with -4304 if an SPCR write during a transfer (before SPIF is set) changes bits other than SPIE (SPE/DORD/MSTR/CPOL/CPHA/SPR), as flagged by Codex.** The datasheet leaves this unspecified. Accept SPIE-only changes and same-value writes. Updated AB@SPI-CHECK (generator → `spi.fs`), section 6.2 and tests (stops on mode, prescaler, SPE, DORD and MSTR changes, SPIE acceptance and interrupt, boundaries immediately before and after completion). Results were passed 75992918 failed 0 (defaults and `--no-native-code`).
  - Codex (`review/spcr-result.md`) found no defects. Added boundary and SPIE interrupt tests. Changing SPI2X in SPSR during transfer also affects speed. The decision covered only SPCR, leaving SPI2X for a separate decision.
  - Ran 156 games comprising the core set and ROMs writing SPCR at 2 or more locations for 3 seconds (`.work/arduboy/1487/spcr-3s/`, 49 timeouts rerun individually in `spcr-3s-rerun/`). The new check stopped 0 games. Only Arduminer stopped (known out-of-range data access, -4303).
- **User decision (2026-12-06). Also stop with -4304 if an SPSR write changes SPI2X during transfer.** Accept same-value writes and changes after SPIF. Updated AB@SPI-CHECK (generator → `spi.fs`), section 6.2 and tests (stops in both directions, same value, after SPIF and boundaries immediately before and after completion). Results were passed 75992925 failed 0 (defaults and `--no-native-code`).
  - Codex (`review/spi2x-result.md`) found no defects. Added boundary tests. A new finding, delivery continuing when DDRB switches SCK/MOSI to input mid-transfer, remains in tque 1667.
  - Ran 46 games writing SPSR at 2 or more locations for 3 seconds (`.work/arduboy/1487/spi2x-3s/`). The new check stopped 0 games. Only Arduminer stopped (known -4303). We skipped 270 games writing SPSR at a single location, typically just once at startup.
- At the user's request, we set progress for tque 1487 to auto and created subtasks 1658–1670. Tasks 1658–1665 are complete.
- **User decision (2026-12-06, tque 1667). Stop with -4304 if DDRB does not configure both SCK (PB1) and MOSI (PB2) as outputs at SPI transfer start (SPDR write with SPE=1 and PRSPI=0). Also stop if a DDRB write switches either to input during transfer (Codex finding, datasheet Table 17-1 lists master SCK/MOSI direction as User Defined).** DDRB writes outside transfers are unchanged. Updated AB@SPI-CHECK (generator → `spi.fs`), AB@GPIO-CHECK (handwritten `gpio.fs`), section 6.2 and `AB@TEST-SPI-DIRECTION`.
  - Existing tests now set DDRB=6 before SPI. Peripheral-only tests (AB@IRQ-CONNECT reset) did not reset sound, so actual GPIO writes caused -4300 (clock moved backward). We switched to raw writes (AB@BUS-RAW!) and call AB@SOUND-RESET from AB@TEST-PERIPHERAL-RESET. `run.fs` now prints the test name on group errors.
  - Codex (`review/ddrb-result.md`) found no defects. Added tests for MOSI alone as input, the boundaries immediately before and after completion and PRSPI. Results were passed 75992940 failed 0 (defaults and `--no-native-code`). Median arduboy-long time went from 1.27 to 1.28 seconds. PC and hash matched.
  - All 317 games ran for a budget of 3 seconds (`.work/arduboy/1487/ddrb-3s/`). Of these, 315 finished. The new check stopped 0 games. Only Arduminer and Ardynia stopped (known out-of-range data accesses, -4303).
- **User decision (2026-12-07, tque 1668). Keep stopping with -4303 on out-of-range data accesses (above 0x0AFF). Classify Ardynia and Arduminer as unsupported because the games access memory out of bounds.** We rejected discarding writes and returning 0 on reads outside the range because the datasheet does not establish equivalent hardware behavior and this could obscure other defects. No code changes.
- **tque 1669. Cause and remedy for slow games (2026-12-07).** Bangi, Blocks and Galaxion were slow along with the Tiny games. Timer1 or Timer3 kept running in CTC with TOP=0, no prescaling, COM=0 and interrupts disabled. Every cycle scheduled a match and repeated synchronization just to set flags already set. We now skip scheduling while ticks change nothing (`AB@TIMER-QUIET?`, generator → `timers.fs`, section 6.1). Interrupt acceptance leaves disabled source flags intact and timer register writes always reschedule, covering all transitions.
  - For 4,000,000 cycles, Tiny Depth went from 74.9 to 1.0 seconds, Tiny NS-Tower from 75.0 to 0.9 seconds and Galaxion from 44.8 to 1.4 seconds. All 19 games (14 affected, 5 unaffected) retained identical result lines and snapshot hashes (189038 bytes) before and after (`.work/arduboy/1487/quiet-before.txt`, `quiet-after.txt`).
  - Test `AB@TEST-TIMER-QUIET`. Results were passed 75992991 failed 0 (defaults and `--no-native-code`). Median arduboy-long time was 1.28 seconds before and 1.28–1.29 seconds after. PC and hash matched.
  - We regenerated `preflight.fs` with `tools/preflight.py` because it lacked the word names added in 1487.
  - Codex (`review/quiet-result.md`) found no defects. Added tests for suppression for 1 tick after writing TCNT and actual CPU interrupt acceptance.
  - In the full 317-game × 3-second survey (`.work/arduboy/1487/quiet-3s/`), all result lines and images matched the previous run (`ddrb-3s/`). The survey finished in 17 minutes and the longest run fell from 1827 to 103 seconds (12 parallel games).
- **User decision (2026-12-07, tque 1671). In CTC and fast PWM on Timer0/1/3, if the counter exceeds TOP, count to the maximum before returning to 0 (a preexisting defect found in the Codex review of 1669).** Previously it returned to 0 on the next tick. See datasheet 13.6.2 and 14.8.2 (CTC, TOV on wrap from MAX), and 14.8.3 (fast PWM, TOV only on reaching TOP). Intermediate OCR values still match. Updated `AB@TIMER-LIMIT` (generator → `timers.fs`) and section 6.1. We left Timer4 and dual-slope PWM unchanged because the datasheet leaves them unspecified.
  - Tests use an independent oracle counting 1 tick at a time (`AB@TEST-ABOVE-*`, 16 modes × 22 points) and `AB@TEST-TIMER-LOWER` to lower TOP. All 17 fail with the previous timers.fs.
  - Codex (`review/above-result.md`) found that a match on another channel could trigger steady OCR=TOP output while above TOP. We made `AB@TIMER-ENDPOINTS` take no action above TOP. The second review (`review/above2-result.md`) found no defects. Added a test for output on Timer0 buffer transfer.
  - Results were passed 75994072 failed 0 (defaults and `--no-native-code`). Median arduboy-long time was 1.29 seconds before and after. PC and hash matched.
  - In the full 317-game × 3-second survey (`.work/arduboy/1487/above-3s/`), only the 2 known games stopped. Compared with `quiet-3s/`, 40 games had different states after 3 seconds, including 11 with different screens. All 40 passed through an above-TOP state, e.g. switching to CTC with TOP=0 while retaining TCNT from startup PWM (`above-trace.txt`). The 4 screens we compared (Fanboat, Quadrastic, Evade and Bangi) showed the same scenes at different stages.
  - Investigating how an interrupt shift of only about 50µs could affect progress so much revealed another preexisting defect (tque 1672). Quadrastic's `delay(2000)` ended after 54ms before the change and 410ms after. Setting fast PWM TOV on reaching TOP let the Timer0 interrupt run while TCNT0=255, causing Arduino `micros()` to go backward and `delay()` to end early. Datasheet Figures 13-8, 13-9, 14-12 and 14-13 show TOV set on the transition from TOP to BOTTOM. Experimentally moving TOV to the return to 0 made `delay(27)` calls recur about every 30ms. Figures 13-10, 13-11 and 14-12 also show OCF and ICF set on the tick following a match.
- **User decision (2026-12-07, tque 1672). Set fast PWM TOV on Timer0/1/3 on the tick that moves from TOP to 0, one tick after reaching TOP (datasheet Figures 13-8, 13-9, 14-12 and 14-13).** Arduino `micros()` previously went backward during TCNT0=255 and ended `delay()` early. A return to 0 from MAX after missing TOP does not set TOV. Updated the generator → `timers.fs`, section 6.1 and both oracles. We aligned 3 tests that enforced the old timing with the diagrams.
  - Quadrastic now takes 2000.011ms for `delay(2000)`, 27.004–27.015ms for `delay(27)` and 750.010ms for `delay(750)` (previously 54ms or 410ms for `delay(2000)`).
  - Tests include `AB@TEST-FAST-OVF-EDGE`, `AB@TEST-MICROS` and `AB@TEST-MICROS-IRQ`, which runs an actual Timer0 interrupt using AVR instructions. Results were passed 76069129 failed 0 (defaults and `--no-native-code`). Median arduboy-long time remained 1.29 seconds. The interrupt timing change shifted the BENCH-STATE baseline to `4729 583833198 189038 2130493700`.
  - Codex review (`review/tov-result.md`). (1) Added the missing actual interrupt test. (2) Writing ICR while TCNT=TOP on Timer1/3 causes a new comparison against the updated TOP on the next tick (existing behavior). Consider this together with OCF and ICF timing.
  - In the full 317-game × 3-second survey (`.work/arduboy/1487/tov-3s/`), only the 2 known games stopped. Changed delays affected states at 3 seconds in 234 games and screens in 89. Arduminer now stops at about 2.34 seconds (cycle 37425643, address 0x4FA3), up from about 1.15 seconds.
- **User decision (2026-12-07, tque 1673). Set Timer0/1/3 OCF and, when ICR serves as TOP, ICF on the timer clock after a match (datasheet 13.4 and 14.6, Figures 13-10, 13-11 and 14-10–14-13).** Previously the flags rose on the match. With a prescaler of 8 or higher, interrupts ran while TCNT was at TOP. Lowering TOP in the handler triggered the count-to-maximum behavior from 1671. Store the match in cell 15 (unused on Timer0/1/3) and set the flags on the next tick. Updated `AB@TIMER-DELIVER`, `AB@TIMER-RELATCH` (generator → `timers.fs`) and section 6.1. Output timing (OCnx) and Timer4 are unchanged.
  - Updated both oracles and added `AB@TEST-EDGES-*` (24 modes, checking the first 34 ticks individually) and `AB@TEST-FLAG-TICK`. We aligned expectations or settings with the datasheet for tests assuming immediate flags or observing the first flag with OCR still 0. Results were passed 76070902 failed 0 (defaults and `--no-native-code`). Median arduboy-long time remained 1.29 seconds. The BENCH-STATE baseline became `4729 583833198 189038 1023269999`.
  - Across 5 Codex reviews (`review/ocf-result.md` through `ocf5-result.md`), we fixed flag timing when freezing at TOP=0, recomparison on mode changes and resuming from TOP=0, TCNT writes suppressing flags twice and matches immediately after reset. The fifth review found no defects.
  - Open finding. Timer0 fast PWM and dual-slope PWM modes that transfer buffers at TOP do so on reaching TOP. The figures show transfer on the next timer clock. OCR writes while at TOP therefore take effect one period late (existing behavior). This needs a separate decision.
  - In the full 317-game × 3-second survey (`.work/arduboy/1487/ocf5-3s/`), only the 2 known games stopped. All 317 screens at 3 seconds matched `tov-3s/`. Result lines (PC, cycles etc.) differed for 27 games.
- **User decision (2026-12-07, tque 1674). Transfer the PWM OCR buffer on Timer0/1/3 on the tick leaving TOP (BOTTOM for WGM 8 and 9), one tick after arrival (datasheet Figures 14-12 and 14-13, Codex review of 1673).** Timer0 fast PWM and dual-slope PWM previously transferred 1 tick early, delaying values written while at TOP by 1 period. Timer1/3 fast PWM already transferred on the tick returning to 0. Updated the generator → `timers.fs` (dual-slope PWM waits in cell 16) and section 6.1. Timer4 is unchanged.
  - Tests use an independent model `AB@TEST-BUFFERED-*` that writes OCR at arbitrary ticks (14 modes × 400 ticks, comparing TCNT, TIFR and active OCR every tick) and `AB@TEST-CATCH-DUAL` comparing bulk advancement with 1 cycle at a time. Updated 4 tests assuming old timing to match the figures. Results were passed 76098171 failed 0 (defaults and `--no-native-code`). Median arduboy-long time was 1.29–1.30 seconds. BENCH-STATE matched.
  - The model revealed a preexisting issue. When TOP decreased in dual-slope PWM, a counter descending from above the new TOP missed matches with OCR values above that TOP. Fixed in `AB@TIMER-DIST` (Timer0/1/3).
  - Codex reviews (`review/buf-result.md` and `buf2-result.md`). Fixed the loss of a transfer when writing the same TCNT value at TOP or BOTTOM. The second review found no defects. Added a bulk advancement test.
  - Remaining issue. Dual-slope PWM TOV sets on reaching BOTTOM. The explanation of Figure 14-12 applies the same timing to modes setting TOV at BOTTOM, implying the next timer clock. This needs a separate decision.
  - In the full 317-game × 3-second survey (`.work/arduboy/1487/buf-3s/`), only the 2 known games stopped. All result lines and screens matched `ocf5-3s/`.
- **User decision (2026-12-07, tque 1675). Set dual-slope PWM TOV on Timer0/1/3 on the tick leaving BOTTOM, one tick after arrival (explanation of datasheet Figure 14-12).** Save the event in bit 4 of cell 15 and let `AB@TIMER-DELIVER` set the flag on the next tick (generator → `timers.fs`, section 6.1). Writing the same 0 to TCNT at BOTTOM preserves it. Writing a different value or leaving dual-slope PWM clears it, as for the transfer in 1674. Timer4 is unchanged.
  - Aligned both oracles and 1 existing test with the figure and added `AB@TEST-DUAL-TOV`. Results were passed 76098264 failed 0 (defaults and `--no-native-code`). Median arduboy-long time was 1.29 seconds and BENCH-STATE matched (both measured before the next ICR fix).
  - Codex reviews (`review/dtov-result.md` and `dtov2-result.md`). Fixed pending flags persisting when writing 0 to ICR froze the timer at TOP=0. The second review found no defects.
  - In the full 317-game × 3-second survey (`.work/arduboy/1487/dtov-3s/`), only the 2 known games stopped. Compared with `buf-3s/`, 2 result lines (MUGICGEN POCKET and Petitseq) and 1 screen (MUGICGEN POCKET) changed.
  - MUGICGEN POCKET stopped advancing past the startup logo. A loop (words 3335–3394) randomly changes 16 sounds and retries if none change. If all 16 values are ineligible, it cannot exit. Varying the random seed (`AB-SEED!` 6–35) produced the same hang for 6 of 30 seeds before and 3 after the fix. This is a game bug. The timing change made the default seed hit that sequence.
- **User decision (2026-12-07, tque 1676 and 1677). Keep resetting the Timer4 counter to 0 on the next tick when it exceeds OCR4C, and keep changing Timer0/1/3 OCnx outputs at the instant of a match.** The datasheet leaves the first case unspecified. The second differs by only 1 timer clock and should have little effect on games.

## 2026-12-07 FX collection and NoIntro checks (tque 1670)

- We examined 233 .hex files from `arduboy-fx-collection` and 532 zip files from `NoIntroArduboy`. Deduplication by flash contents (`.work/arduboy/1487/tools1670/collect.py`) removed 351 matches with ArduboyCollection and 4 duplicates within the new set. We ran the remaining **410 games** (225 FX collection, 185 NoIntro) for 3 seconds each (`run_survey_1670.py`, `new-3s/`, implementation `264007a`). We used no FX data.
- **The 225 FX collection games lack a HEX EOF record.** The loader rejected them with -4301 as specified (exactly 1 EOF required). We appended an EOF record to local copies only for the check. Task 1678 later added acceptance with a warning (below).
- Of these games, 406 completed 3 seconds and 4 stopped.
  - Arduminer and Ardynia (FX collection) made known out-of-range data accesses (-4303, out of scope under 1668).
  - Launcher (FX collection) wrote to SPMCSR (-4304). Flash self-programming is unsupported.
  - ArduGolf (FX Only) (NoIntro) changed OLED pins on PORTD during SPI transfer (-4304). FX-only games are outside scope.
- The following 6 games finished with a black screen, which persisted at 10 seconds.
  - Prince of Arabia (v1.0, v1.1 and v1.2) and Shadows and Eternity (NoIntro) require FX data that was absent. Shadows and Eternity reported -4303 after 3 seconds at cycle 65316756.
  - Chrome Dino (World) (NoIntro) uses PD6 as RESET and PD7 as CS. Its wiring reverses the production model (CS=PD6, RESET=PD7) and falls outside scope. Other Chrome Dino versions work.
  - 1nvader (v1.0) (NoIntro) leaves PD6 as input and drives PD7 (RESET) low. This alternate wiring is outside scope. Versions (v1.0) (Alt) and (v1.1) work.
- Visual review of a contact sheet for the remaining 400 completed games revealed no apparent corruption in titles, startup logos or gameplay screens. We did not run them with input.

## 2026-12-07 HEX files without an EOF record (tque 1678)

- **User decision (2026-12-07). Load HEX files missing an EOF record if they pass all other checks and emit a 1-line warning.** See `AB@LOAD-WARN` in `loader.fs` and section 7.1. Truncated lines, files without data, lines following EOF and 2 EOF records still fail with -4301. Truncation at a line boundary is indistinguishable from a missing EOF, so the loader accepts it with a warning.
- Tests cover `no-eof.hex` (accepted), `bad-no-eof-cut.hex` and `bad-no-eof-empty.hex` (rejected), and output via `AB@TEST-HEX-WARNING`. Results were passed 76098279 failed 0 (defaults and `--no-native-code`).
- We loaded all 225 FX collection games unchanged. Every result line at 160,000 cycles matched the corresponding copy with EOF added. Each game generated 1 warning line.
- Codex (`review/eof-result.md`) found no implementation defects. We added the missing test for warning output.

## 2026-12-07 Final core set check (tque 1679)

- Conditions matched 2026-12-06 (20 games, 10 seconds, no input and A at 3 seconds, B at 5 seconds, Right at 7 seconds). Implementation `2b0ea58` predates the loader change in 1678, which has no effect because all 20 have EOF. We used `.work/arduboy/1487/run_core_wt.py` and stored results under `core-final/`.
- All 40 runs completed 10 seconds without stopping. Running 12 in parallel took about 8 minutes (about 37 minutes on 2026-12-06). All 40 screens looked correct.
- As on 2026-12-06, only Nohzdyve and Ardu-Racer had identical final screens with and without input. We established the reasons earlier (startup sequence in progress and B returning to the title).
