# 1484. AVR CPU, bus, HEX and headless execution

English · [日本語](IMPLEMENTATION-1484.ja.md) · [Index](../README.md)

Implemented and tested on 2026-11-28 from the repository root.
The emulator consists entirely of external Forth. The Sigma core, Zig and native core remained unchanged.
This work involved no Git operations, Sigma rebuild, external ROM retrieval, Rust execution or speed measurements.

## Files

| File | Contents |
| --- | --- |
| `arduboy.fs` | ARDUBOY vocabulary, saving/restoring the loading environment and public runner |
| `preflight.fs` | Vocabulary, public and reserved name collision checks. Report -4300 without overwriting. |
| `state.fs` | flash 32768 byte, data 2816 byte, EEPROM 1024 byte, PC/cycle/IRQ/sleep/reset |
| `bus.fs` | Data/flash/registers/SP/SREG, I/O hooks, synchronization, diagnostics and a 256-entry trace ring |
| `cpu.fs` | All forms in section 4.1, flags/cycles, decode cache, stack/skip/IRQ/sleep and stops |
| `loader.fs` | Full Intel HEX validation in temporary storage, replacement and headless LOAD |
| `tests/run.fs` | Test entry without opening a window or audio device, per-group CATCH and summary |
| `tests/test-cpu.fs` | Instruction, bus, runner and IRQ checks |
| `tests/test-loader.fs` | Valid and invalid HEX, ROM preservation and hand-assembled programs |
| `tests/roms/sum.md` | Hand-assembled words, instruction annotations and expected results for 33 instructions/43 cycles |
| `tools/generate-cpu.py` | Forth source generation for specialized handlers and cold decoding |
| `tools/preflight.py` | Collision check generation from definition names in the implementation |
| `tools/fixtures.py` | Generates hand-assembled HEX plus 7 valid and 35 invalid inputs |
| `tools/prepare-checks.py` | Generates environment restoration checks and a LOGO test copy with only the output path changed |

The generated `cpu.fs` and `preflight.fs` are included, so normal use requires no Python.
Python prepares source and test data only. Forth executes instructions and parses HEX.
Sources use UTF-8/LF. The HEX cases include deliberate CRLF, invalid CR, BOM and other format tests.
All test outputs, including generated files, logs and saved LOGO applications, stayed in `.work/arduboy/1484/`.

## Implementation scope and behavior

Every row of specification section 4.1 is implemented, including all BSET/BCLR aliases, LDD/STD with q=0, all multiplication forms,
32-bit LDS/STS/JMP/CALL, skips, relative and indirect control flow, RETI and SLEEP.
WDR is a 1-cycle no-op. BREAK stops before commit with -4305. SPM, SPM Z+ and unlisted opcodes stop before commit with -4302.
After a stop, AB-STEP returns the same exception until reset. Exceptions from host hooks also retain their original values.

Execution uses an opcode-specific handler. A cache indexed by PC stores xt, d/r/K/q, length,
cycles, control flow category and values from the second word. Hot CPU words use no locals.
Public flash writes and successful LOAD invalidate the entire cache.
The emulator omits the benchmark's flat 64 KiB RAM and its treatment of unknown instructions as no-ops.

SP/SREG have a single authoritative copy in data space. Stack accesses check both SRAM limits first.
Push the return PC low byte first, then high. Reject overlapping operands in updating indirect instructions before execution.
Check branch targets, truncated long instructions, skip targets and bus bounds, stopping before register/PC updates whenever possible.
Select among 18 interrupt sources by flag/mask and vector order. Acceptance takes 4 cycles plus another 4 when waking from idle.
Defer acceptance after SEI/RETI until the next instruction completes.

The public words are AB-LOAD, AB-RESET, AB-STEP, AB-RUN-CYCLES, AB-RUN-INSTRUCTIONS,
AB-RUN-UNTIL, AB-HEADLESS, AB-REG@/!, AB-DATA@/!, AB-PC@, AB-SP@, AB-SREG@,
AB-TRACE-ON, AB-TRACE-OFF, AB-CYCLES@, AB-FLASH!, AB-EEPROM@/!, AB-SEED!, AB-BUTTONS! and AB-DISPOSE.
The instruction runner's actual count excludes IRQ acceptance and waking.
Sleep without an event returns the number already executed. AB-RUN-CYCLES still advances to the budget in that case.
Include all cycles beyond the budget needed to finish an instruction or IRQ in the actual count.

```powershell
.\zig-out\bin\sigma.exe emu/arduboy/arduboy.fs -e 'ALSO ARDUBOY S" .work/arduboy/1484/sum.hex" AB-LOAD 33 AB-RUN-INSTRUCTIONS . AB-PC@ . AB-CYCLES@ . BYE'
```

The result is `33 7 43`. For conditional execution, for example, define `: DONE? AB-PC@ 7 = ;`
and use `100 ' DONE? AB-RUN-UNTIL`. The predicate must obey `( -- flag )`.

## Interface to task 1485

I/O retains its own access rules. Registered addresses cover only SP/SREG, the CPU's SMCR and
the storage-only USB registers specified in section 6.6. SMCR discards reserved bits.
All other I/O raises -4304 for reads, nonzero writes and **even writes of 0**. This includes timers and SPI at this stage.
Tests temporarily install hooks for all IN/OUT addresses and then restore the original table.
This check gives no evidence of peripheral implementation.

Task 1485 uses `AB@BUS-INSTALL ( read-xt write-xt check-xt address -- )`.
The read effect is `( address -- byte )`. Write and check use `( byte address -- )`.
Check validates settings before any side effect. The write path uses that decision directly.
Synchronize I/O to the current cycle before check/read/write.

`AB@STATE-SYNC-XT ( -- )` batches events through AB-CYCLES@ in time order.
`AB@STATE-NEXT-XT ( -- absolute-cycle|-1 )` returns the earliest pending event.
`AB@STATE-RESET-XT ( -- )` resets peripherals.
Stub sync/reset are no-ops and the next event is -1. There is no per-cycle callback.
Budgeted sleep synchronizes at intervals of at most 4096 cycles and never jumps past the budget to a future event.
Accept IRQs at instruction boundaries after full synchronization and synchronize the 4 acceptance cycles too.

Flags and masks occupy Boolean cells of `AB@STATE-FLAGS` / `AB@STATE-MASKS` in source order.
Sources follow the vector table in section 4.3. The machine is a single instance without reentrant execution inside hooks.
Diagnostic `AB@BUS-TRACE-DUMP` shows the last 256 entries oldest first. Event 0 is an instruction, 1 a bus read and 2 a write.

## HEX and diagnostics

Check the 1 MiB limit, LL, length, all hex digits, checksum, EOF, base replacement by 02/04, lengths of 03/05, overlap,
the 16-bit address boundary and the 32 KiB range. Whitespace or newlines alone cannot substitute for EOF or data.
Accept a missing final newline but reject CR without LF.
Transfer temporary flash, fill EEPROM with FF and reset only on success.
Failure preserves all current flash and the diagnostic path of the loaded ROM. There is no eep disk I/O.
Retain the first exception even during close/free.

Diagnostics use `ARDUBOY error phase=... code=... file=... line=... pc=... opcode=... cycle=...`.
Include reasons such as checksum, overlap or length. CPU PC/bytepc/opcode are hexadecimal, cycle and line decimal.
ARDUBOY error lines in negative test logs are intentional diagnostics. FAIL indicates an actual test failure.

## Test results

Preparation and execution used PowerShell from the repository root.

```powershell
python emu/arduboy/tools/fixtures.py
.\zig-out\bin\sigma.exe emu/arduboy/tests/run.fs
.\.work\arduboy\fast\bin\sigma.exe emu/arduboy/tests/run.fs
```

Both runs ended with **`passed 4541045 failed 0 skipped 0`** and exit status **0**.
The logs are `.work/arduboy/1484/standard-final.log` and `fast-final.log`.

- ADD/ADC/SUB/SUBI/SBC/SBCI/CP/CPC/CPI covered all byte input pairs and carry values. The SBC family covered both old Z values.
  ADC sets Z for a zero result even with old Z=0. All 8 unary forms covered every byte and initial SREG.
  These exhaustive tests called the actual specialized handlers directly and compared them with independent formulas based on carries, borrows and signed ranges.
- Through STEP, tests covered all register pairs, immediate positions and constants, q values, indirect forms, bit and I/O positions,
  ADIW/SBIW K values and word boundaries, and multiplication signs, fractional modes, C and Z.
- Tests covered skips of all 32-bit forms, false conditions, 16-bit skips, end of flash, every positive and negative branch offset, stack bounds,
  both return PC bytes, all 18 IRQ vectors, simultaneous pending priority, SEI/CLI/RETI, I=0, sleep/wake and budget boundaries.
- HEX tests covered 7 valid and 35 invalid inputs. Each invalid case compared all 32768 bytes of existing flash.
- The hand-assembled sum ROM ran 33 instructions in 43 cycles with R17/SRAM[0300]=55. All 2816 bytes matched independent expected values
  under STEP, the cycle runner and HEADLESS.
- Tests covered CPU/HEX. STEP/batch comparison with actual timers, pins and PCM remained outside this stage.

Existing executables were used. The work excluded rechecking the fast build conditions and evaluating speed.

| Executable | Bytes | SHA256 |
| --- | ---: | --- |
| `zig-out/bin/sigma.exe` | 15864320 | `744def2a4252e6dfc77765fe292176c233baa49db472cb608af8659441f451f1` |
| `.work/arduboy/fast/bin/sigma.exe` | 2610688 | `a341ee9e6b1a979c487d3dfe4eb7d4cc1ac0dc1850189fb84eae702dfe552e8f` |

Environment restoration tests in separate processes saved HEX BASE, another vocabulary's search order and compilation wordlist. They tested normal loading, reserved name collisions
and loading with an exception injected partway through. All restored the environment and exited with status 0.
Prepare reproducible inputs with `python emu/arduboy/tools/prepare-checks.py`.

| Existing test | Final line | Exit status |
| --- | --- | ---: |
| `emu/chip8/test-chip8.fs` | `passed 3257 failed 0` | 0 |
| `emu/logo/test-turtle.fs` | `passed 3415 failed 0` | 0 |
| `.work/arduboy/1484/test-logo.fs` | `passed 19830 failed 0` | 0 |

LOGO normally writes under `.work/1479`. We used a copy changing only the output path to `.work/arduboy/1484/logo`.
The same output-only edit applied to the test-savesys it calls. These tests created a SAVESYS test application
without compiling or rebuilding Sigma. The original `emu/logo/` and `emu/chip8/` remained unchanged,
with 0 differences in SHA256 before and after testing. Logs retain the existing tests' duplicate-name warnings.

## Specification additions, differences and remaining work

Only 2 rows changed in the public word table in specification section 8.1.

1. Added `AB-RUN-INSTRUCTIONS ( limit -- actual )`.
2. Added `AB-RUN-UNTIL ( limit predicate-xt -- actual )`.

Task 1484 requested instruction-count and conditional execution, but the earlier public word table
omitted names and stack effects. Both entries now document instruction counts, sleep/IRQ handling and zero budgets.
CPU instruction tables, flags, cycles and HEX acceptance limits stayed unchanged.

There are no known deviations from the specification within task 1484's implementation scope.
Subsequent tasks cover actual timer/PLL/ADC/SPI/EEPROM operation, USB ready/GPIO/OLED/audio, UI, eep saving,
all peripheral payloads in AB-SNAPSHOT and STATE_FORMAT, ordinary AB-MAIN startup and SAVESYS.
The stubs establish no full peripheral support. This stage excluded avr-gcc, Rust comparison, actual games and live UI/audio tests.

No further user decision is needed. The recommendation is to connect and test the hooks with real peripheral implementations in 1485 as planned,
continuing the Forth implementation with preserved virtual cycles. Speed shortfalls do not justify moving it into the core.

## 1606. Optional bus trace recording

Recording starts OFF on load. Every `AB-TRACE-ON ( -- )` resets the count to 0 and begins a fresh recording.
`AB-TRACE-OFF ( -- )` stops recording. The buffer and count stay unchanged while OFF.
AB-RESET and AB-LOAD preserve the setting. The 7-cell recording format and dump output remain unchanged while ON.
While OFF, `AB@BUS-TRACE-DUMP` prints only `ARDUBOY trace disabled; use AB-TRACE-ON to start recording.`
on a single line and omits retained entries. For diagnostics call `AB-TRACE-ON` before execution.
