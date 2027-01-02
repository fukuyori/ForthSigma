# 1485：Timer0/1/3/4, IRQ, PLL, ADC, SPI, EEPROM

English · [日本語](IMPLEMENTATION-1485.ja.md) · [Index](../README.md)

Implemented and tested on 2026-11-28 using existing executables from PowerShell at the repository root.
All execution uses Forth in the ARDUBOY vocabulary. The Sigma core and Zig remained unchanged. This task involved no rebuild, Git operations,
speed measurements, external ROM downloads, consultation of other repositories, web access or GitHub access.
Values, registers and vectors are based on the bundled SPECIFICATION.md. No external header was imported.

## Files

| File | Contents |
| --- | --- |
| `peripherals/timers.fs` | 4 timers, all specified WGM modes, prescaling, direction, OCR/TOP buffering, FOC, COM output, W1C, 16/10-bit latches and PRR |
| `peripherals/irq.fs` | Time synchronization split at the nearest event, next event, reset, IRQ acceptance notification, GTCCR and selected common registers |
| `peripherals/pll-adc.fs` | Immediate PLL lock, Timer4 clock ratio, immediate ADC completion, ADIF/ADIE, ADCL/H latch and xorshift seed |
| `peripherals/spi.fs` | Completion deadline at 8×divisor, WCOL, read-clear, PRSPI stop, CS/DC retention, delivery hook and transmission log |
| `peripherals/eeprom.fs` | Enable window under 4 cycles, busy, 3 modes, startup latch, additional CPU cycles, ready level and dirty state |
| `state.fs` / `bus.fs` | IRQ acceptance hook and preservation of the dirty flag on public EEPROM writes of unchanged values |
| `arduboy.fs` | Peripheral includes, reset connection, AB-SEED! nonzero 32-bit validation and random state initialization |
| `cpu.fs` / `tools/generate-cpu.py` | Notify the acceptance hook of the source immediately after IRQ flag clearing |
| `preflight.fs` / `tools/preflight.py` | Collision checks for all public and reserved definitions, including peripheral files |
| `tools/generate-peripherals.py` | Literal templates and generation of peripheral Forth code without a runtime Python dependency |
| `tools/generate-peripheral-tests.py` / `tests/test-timer-oracle.fs` | Generate expected counts and flags for every WGM from an independent 1-tick model |
| `tests/test-peripherals.fs` / `tests/run.fs` | Original instruction sequences, boundary/IRQ/buffer checks and full state comparisons integrated into existing tests |
| `tests/roms/peripherals.md` | Encoding of hand-assembled words and independent computation of timing, flags and random values |
| `docs/SPECIFICATION.md` | Clarify the previously unspecified GTCCR prescaler reset targets in 1 place |

New and changed sources use UTF-8/LF. Working outputs and test logs are under `.work/arduboy/1485/`.
The tests reused task 1484's data under `.work/arduboy/1484/`.

## Implementation

Timer0 uses 8 bits, Timer1/3 use 16 bits and Timer4 combines TC4H and the low byte for 10 bits.
All WGM modes listed in specification section 6.1 are accepted. Separate readable OCR values from active compare values.
Transfer buffered values at TOP for phase correct, BOTTOM for phase/frequency correct and the specified boundary for fast PWM.
Timer4's OCR4C is also buffered in PWM. ICR1/3 update immediately.
Suppress comparison for just 1 tick after a TCNT write. Support COM output latches, 0%/100% endpoints and FOC.
Capture, external clocks, PWM COM=1, PWM6, fault, dead-time, enhanced and complementary settings stop with diagnostics.

The prescaler derives ticks from delta×clock ratio plus remainder. Use integer arithmetic to advance to the next compare, TOP, BOTTOM or wrap.
Ticks without events incur no individual Forth calls. The scheduler splits the delta at the earliest deadline among all timers, SPI, EEPROM and enable windows.
Apply all simultaneous peripheral updates before the output hook, next I/O and CPU interrupt selection.
Preserve the boundaries from 1484 with I/O at instruction start and IRQ at instruction completion.
Advance peripherals during the 4 CPU cycles of acceptance and the extra 4 for waking from idle. Retain the 1-instruction SEI/RETI delay.
Timer4 COMPA/B/D/OVF vectors are 004C/004E/0050/0052.

PLL and ADC approximate completion in the same I/O operation as specified. ADC omits the physical conversion delay.
AB-SEED! accepts 1..FFFFFFFF and sets the current random state and reset seed.
AB-RESET restores that seed. AB-AUTO-SEED defaults to false. The later UI handles UTIME-based initialization.

A repeat SPI request while busy sets WCOL and preserves the original transfer. Accessing SPDR after reading SPSR clears the flags.
MISO=FF. Tests covered every SPR/SPI2X combination. EEPROM latches address, data and mode at start
and updates its contents only on the deadline. EERE while busy is ignored without extra delay.
Writing an unchanged value leaves dirty unchanged. Reset cancels only incomplete requests.

## Interfaces for later tasks

- `AB@SPI-SINK-XT` has effect `( byte cs dc -- )`. Call only at completion with CS=0. Reentry is prohibited.
  CS=1 still records flags and events. `AB@SPI-RECORD` is a ring of 4096 records in cells, each containing
  completion-cycle / byte / CS / DC. `AB@SPI-COUNT` is cumulative. The storage slot is count AND 4095.
- GPIO calls `AB@SPI-PINS-CHECK ( effective-portd -- )` before a change to reject
  CS/DC/RESET transitions while busy. At stage 1485 GPIO was still disconnected, so initial CS/DC came from the PORTD latch.
  Task 1486 connects effective GPIO pins and RESET handling. Tests explicitly set raw PORTD.
- `AB@TIMER-PIN ( PORT-address bit -- level owned )` queries COM connection and output latches without side effects.
  GPIO skips overrides for DDR inputs and reverts to PORT when owned is false.
- `AB@IRQ-OUTPUT-XT ( -- )` finalizes outputs after all simultaneous peripheral completions. The event time is
  `AB@IRQ-LAST @`. During large delta synchronization AB-CYCLES@ is the requested deadline and may differ from the event time.
  This hook connects GPIO, audio and external input in 1486/1487. It defaults to a no-op.

Effective GPIO pins, SSD1306, audio and external button input remain for subsequent tasks. Current results exclude their actual operation.

## Independent expectations and tests

Expected values came from an independent integer model advancing 1 tick at a time for every WGM.
Hand calculations in comments and the ROM document supplied prescaler, IRQ, PLL, ADC, SPI, EEPROM and buffer boundary results.
The model uses neither event distances nor implementation sources or execution results.
A separate check verifies the fast PWM rule used at this stage, OVF on reaching TOP with no repeat request on the next tick's wrap.

At equal cycle counts we compared all data, flash, EEPROM, IRQs, timer buffers, remainders, directions and outputs, SPI sequences, ADC state, EEPROM deadlines,
CPU controls and seeds byte by byte. A single 60000-cycle request matched repeated 1-cycle requests.
Repeated AB-STEP on real NOPs matched the cycle runner. The comparison excluded host pointers, decode cache and diagnostic traces.
These are test copies for comparison. Public save states and a full peripheral AB-SNAPSHOT are beyond their scope.

Final results from PowerShell at the repository root follow.

| Command | Final line | Exit status |
| --- | --- | ---: |
| `.\.work\arduboy\fast\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 4879946 failed 0 skipped 0` | 0 |
| `.\zig-out\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 4879946 failed 0 skipped 0` | 0 |

Logs are `.work/arduboy/1485/fast-final.log` and `standard-final.log`.
Rerunning the 4 generators reproduced the SHA256 values of all 8 generated files.
All 20 modified source files and documents used UTF-8 with LF and no BOM.
The tests include the 4541045 checks from 1484 unchanged. ARDUBOY error lines for negative cases are expected diagnostics, distinct from FAIL.
The work excluded verifying the existing build conditions again, rebuilding and measuring speed.

## Specification changes, differences and remaining work

The sole specification change in section 6.1 clarified GTCCR prescaler reset targets as PSRSYNC=Timer0/1/3,
PSRASY=Timer4 and TCCR4B.PSR4=Timer4. The previous wording left the affected prescaler remainders unspecified.
This clarifies the emulator approximation without promising physical asynchronous clock behavior.
Immediate PLL/ADC approximation, SPI/EEPROM deadlines, vectors, WGM set and simultaneous event rules are unchanged.

The 1485 peripheral model has no known specification deviations. External ROMs were checked later in 1487. Comparisons against physical hardware, avr-gcc and Rust are omitted by user decision on 2027-01-01.
GPIO integration, SSD1306, PCM, UI, EEPROM disk persistence and public snapshots belong to later stages.
No open question requires a user decision. The recommendation is to connect the SPI and pin hooks above in 1486.
