# 1486. SSD1306, button input, PCM conversion and headless tests

English · [日本語](IMPLEMENTATION-1486.ja.md) · [Index](../README.md)

Implemented and tested on 2026-11-28. All execution uses Forth in the ARDUBOY vocabulary.
Changes were confined to `emu/arduboy/` and `.work/arduboy/`. This task involved no Git operations, Sigma rebuild, speed measurements,
window or audio device initialization, external ROM retrieval, web/GitHub access or consultation of other repositories.
The implementation follows the bundled SPECIFICATION.md and interfaces from 1484/1485. No library code was imported.

## Files

| File | Contents |
| --- | --- |
| `peripherals/gpio.fs` | Ports B/C/D/E/F, DDR/PORT/PIN, 6 buttons, pull-ups/PUD, timer override, active-low LEDs, OLED reset and output finalization |
| `ssd1306.fs` | Command and argument parser, 3 addressing modes, 1024-byte GDDRAM and 8192-byte framebuffer with orientation and other transformations |
| `sound.fs` | Integer rational integration of PC6−PC7, 48 kHz s16LE, 9600-sample queue, READ, automatic collection hash and statistics |
| `snapshot.fs` | Public AB-SNAPSHOT, version 1 little-endian wire image |
| `bus.fs` | Output hook after I/O write commit. Timer COM/FOC/PUD also immediately affect GPIO and audio. |
| `peripherals/spi.fs` | Replaceable hook reading effective CS/DC/RST from GPIO at transfer start |
| `arduboy.fs` | Include new Forth code, apply AB-BUTTONS! at the current cycle and update effective inputs |
| `tools/generate-peripherals.py` | Updated SPI literal template to retain the interface on regeneration |
| `tools/preflight.py` / `preflight.fs` | Check collisions of all public and reserved names, including OLED, sound, snapshot and GPIO |
| `tests/test-devices.fs` | OLED, input, LEDs, PCM, ROM, snapshot capacity and repeatability, 1-cycle/batch comparison |
| `tests/test-snapshot.fs` | Independent wire decoding/encoding, invalid versions/tags/lengths, STEP/batch, timer output and PWM waveforms |
| `tests/roms/devices.fs` / `display-sound.md` | Handwritten assembly and OLED sequences, hand calculations of instruction encodings, times, pixels and waveforms |
| `tests/run.fs` / `test-peripherals.fs` | Register new checks and explicitly isolate hooks in existing unit tests |
| `docs/STATE_FORMAT.md` | Fixed payload tags, field order, widths and offsets |
| `docs/SPECIFICATION.md` | Address the 3 inconsistencies and omissions below |
| `CREDITS.md` | Notice on original Forth implementation and reference scope |

New and changed sources use UTF-8/LF without BOM. Python only assists with preparation, generation and testing.
Forth handles AVR execution, pins, OLED, PCM and snapshot generation independently.

## Integration and behavior

Synchronize I/O to the current cycle before each operation. Call the same GPIO output path after the scheduler completes simultaneous peripheral events
and after I/O writes. Audio integrates the old level up to the event time before updating the pin difference.
GPIO writes, DDR, PUD, COM connection/disconnection, FOC, compare and PWM all share this path.
GPIO prechecks and the output hook diagnose CS/DC/RST changes while SPI is busy, including timer-driven changes.
GPIO/DDR/PUD prechecks temporarily query values and restore them, avoiding latch commits on invalid writes.
Diagnostics preserve side effects that already occurred, such as timer output events.

The 6 buttons follow the bit order and wiring in section 6.3, with pressed low. Presses leave output pins under device control.
Inputs support pull-ups and PUD. Floating inputs read 0. LEDs light only on effective low DDR outputs.
OC4A and the speaker share one source of truth for PC7.

Latch effective CS/DC at SPI start and deliver to OLED only on completion.
CS high and RESET low both block delivery. A falling RESET initializes the parser, display state and RAM.
Pending arguments survive CS deassertion. DC=data in place of an argument produces a diagnostic with byte, command and argument.
All specified commands are supported. Contrast, pump, clock, precharge, COM and VCOMH only store state.
Expand the framebuffer on public access and keep it separate from RAM. Inversion, orientation and all-on/off preserve RAM.

Integrate in integer units of 1000 per sample and 3 per cycle. Preserve 1/3-cycle interval endpoints exactly
and truncate negative quotients toward 0 as well. Retain phase and area for incomplete samples and exclude them from READ.
AB-PCM-READ measures capacity in samples. The caller owns the retrieved s16LE data.
Before reusing a full chunk, accumulate every byte into FNV-1a32 and update the collected sample count to avoid silent loss on long runs.
READ returns the samples remaining after automatic collection. Also record peak queue depth and the number of full chunks collected.
In headless mode without a playback device, underrun=0 and an empty READ returns 0 samples. Task 1488 covers UI waits and partial device writes.

The snapshot occupies 189034 bytes with 0 USB records. Insufficient capacity raises -4307 before any write or synchronization.
Store the actual stop reason as s64 alongside the Boolean stop flag. Include full timer state, SPI transmission records,
GPIO, LEDs, OLED parser and PCM phase, integral, queue and hash. Store the queue in logical read order with unused bytes zero-filled.
Exclude host pointers, padding, decode cache, trace and hook tokens. This comparison format has no resume or save/load function.
Actual USB transmission belongs to a later task, so tag 10 currently has count=0. Future records use cycle u64/endpoint u8/byte u8.

## Independent expectations and test results

Expected values were calculated independently of implementation output. Hand calculations covered small RAM patterns, all pixel positions, address wrap,
an 8000 Hz square wave with 3 samples per half period, absolute cycles including the AVR setup prefix and PWM integration.
Separate integer formulas check 48000 samples in 1 second and the hash of the zero-byte sequence.
See `tests/roms/display-sound.md`. The new tests run entirely in Forth.

- OLED checks covered a 2-byte pattern over all 1024 bytes and all 8192 pixels, 3 addressing modes, CS retention/release, reset, every command, invalid arguments and pin transitions while busy.
- Button tests covered all 64 masks, AVR IN, pull-ups/PUD, DDR outputs and PIN toggle. RGB/TX/RX checks covered active-low behavior and timer override release.
- The OLED ROM sent 25 command bytes equivalent to begin and 3 data bytes over SPI from the AVR, then checked 6 pixels.
- The tone ROM set Timer3 CTC on the AVR, ran RJMP and checked 24 samples through cycle 8000.
- Tests covered Timer4 OC4A/PC7, Timer3/4 fast PWM, equal GPIO levels, opposite phases, one pin as input, negative partial samples, 0 capacity, empty READ and full sink/hash/underrun statistics.
- Snapshot tests covered preservation of the entire area on insufficient capacity, version/size/offsets, independent decoder-to-encoder round trips, invalid inputs and repeatability after reset.
- Byte-by-byte comparisons of full peripheral snapshots matched a 6000-cycle batch to repeated 1-cycle requests, and STEP on actual NOPs to the cycle runner.

Existing numeric expectations for 1484/1485 stayed unchanged. Existing unit tests substitute time/IRQ/SPI hooks.
Only during those tests, explicitly set the output adapter to a no-op and SPI pins to the previous raw PORTD query.
Restore all GPIO, OLED and audio hooks before the new tests to exercise the actual paths.

We used existing executables from PowerShell at the repository root.

| Command | Final line | Exit status |
| --- | --- | ---: |
| `.\.work\arduboy\fast\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 5170350 failed 0 skipped 0` | 0 |
| `.\zig-out\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 5170350 failed 0 skipped 0` | 0 |

Logs are `.work/arduboy/1486/fast-final.log` and `standard-final.log`.
ARDUBOY error lines in negative cases are expected diagnostics. Timing was outside the scope.
Rerunning `generate-peripherals.py` and `preflight.py` reproduced SHA256 values for all 7 files including generated sources and GPIO.
All 45 final source files and documents used UTF-8/LF without BOM.

## Three specification changes

1. Section 6.4 now restricts high column commands to 10..17 and specifies a range diagnostic for 18..1F.
   The old 10..1F range allowed columns 128..255, inconsistent with 128 columns and 1024 bytes of GDDRAM.
2. Section 6.5 now specifies 9600-sample chunks for headless collection, hashing with FNV-1a32 and counting before reuse,
   READ returning outstanding samples, peak queue depth, full chunk collection count and underrun=0 without a device.
   Previously, only collection into a hash and sample count was specified. The exact headless counting and retrieval scope was open.
3. Section 8.1 specifies snapshot stop u8 as 1 while stopped and 0 normally. The payload records the actual stop reason as s64.
   Narrowing negative diagnostic codes directly to u8 would lose the reason.

Other wiring, CPU, timers, SPI deadlines, pixel formulas, 48000 Hz and ordering of simultaneous events remain unchanged.

## Remaining work and decisions

No additional user decision is needed for the scope of 1486.
The recommendation is to continue with the Forth implementation and the fixed comparison format.
Task 1488 covers windows, live audio devices and UI operations. USB transmission, EEPROM persistence on disk and other items remain for later tasks.
These headless results alone cannot establish success on hardware, in external games or in listening tests.
