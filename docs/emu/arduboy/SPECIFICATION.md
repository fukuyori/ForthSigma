# Arduboy emulator specification

English · [日本語](SPECIFICATION.ja.md) · [Index](../README.md)

Created on 2026-11-28
Tracking task tque 1482 (implementation and tests in 1483–1488)

## 1. Target, basis and scope

Develop external Forth scripts under `emu/arduboy/` for the full-featured ForthSigma build. Target only the standard Arduboy with ATmega32u4, 16 MHz and a 128×64 SSD1306. Follow the Arduboy emulator policy in `docs/design/DECISIONS.md` (2026-11-28) and the 16 approved choices in chapter 5 of [STUDY.md](STUDY.md). Item 1-1 uses option 2 and all others use option 1.

Build the entire emulator in external Forth scripts. Keep the CPU core and other emulator components out of Sigma itself (decision of 2026-11-19, reconfirmed on 2026-11-28 by the user). If real-time speed proves unattainable, allow slower execution while preserving virtual time. This specification gives no guarantee of real-time operation, compatibility with every game or reproduction of electrical behavior.

Follow `docs/emu/logo/SPECIFICATION.md` for structure, public entry points, diagnostics and documentation of design choices. Follow `docs/emu/chip8/SPECIFICATION.md` and both implementations for separation of state, headless testing, input and PCM. Use CHIP-8's `CH8-` prefix and LOGO's dedicated vocabulary and reserved prefixes as models.

The read-only reference is `crates/core/src/{opcodes,cpu,memory,lib,hex,display}.rs` and `peripherals/*.rs` under `D:/home/source/rust/arduboy-emu`. This task did not run it. The Rust version's multiple target machines, silent ignoring of unsupported accesses and per-pin stereo are outside the requirements. Use `docs/word-reference/WORD_REFERENCE.md` and `docs/manual/USER_MANUAL.md` as the basis for Sigma words. Distinguish successful implementation from design rules.

Out of scope are ELF/DWARF, automatic detection of other AVRs, Gamebuino or alternate wiring, USB host connection, real enumeration, programmers, bootloaders, flash self-programming, watchdog reset, external clocks, input capture, OLED scrolling, on-screen LEDs, integrated PWM brightness, gamepads, rewind and persistent whole-game saves. Start from scripts and defer SAVESYS. This task produces no packages or installers.

## 2. Files, names and responsibilities

The following layout is planned for later implementation. Resolve includes from the repository root as the working directory.

| File | Responsibility | Internal word prefix |
| --- | --- | --- |
| `state.fs` | Storage for all state, initialization and test copies | `AB@STATE-` |
| `bus.fs` | Data/flash access, I/O dispatch, synchronization and bounds checks | `AB@BUS-` |
| `cpu.fs` | Decoding, instructions, flags, stack and IRQ acceptance | `AB@CPU-` |
| `peripherals/timers.fs` | Timer0/1/3/4, prescaling, compare and output | `AB@TIMER-` |
| `peripherals/irq.fs` | Pending flags, masks, priority and next event | `AB@IRQ-` |
| `peripherals/pll-adc.fs` | PLL approximation, ADC and seed | `AB@PLL-`, `AB@ADC-` |
| `peripherals/spi.fs` | SPI completion, CS/DC and OLED delivery | `AB@SPI-` |
| `peripherals/eeprom.fs` | EEPROM enable window, busy and dirty state | `AB@EE-` |
| `peripherals/gpio.fs` | DDR/PORT/PIN, buttons, LEDs and pin selection | `AB@GPIO-` |
| `peripherals/usb.fs` | Minimal USB registers and transmission record | `AB@USB-` |
| `ssd1306.fs` | Command parser, GDDRAM and pixel expansion | `AB@OLED-` |
| `sound.fs` | Pin difference, PCM integration, sink and live output | `AB@SOUND-` |
| `loader.fs` | HEX, EEPROM files and paths | `AB@LOAD-` |
| `ui.fs` | Window, input setup, pacing, exit and resource cleanup | `AB@UI-` |
| `arduboy.fs` | Module loading, public API, arguments and AB-MAIN | `AB@MAIN-` |
| `tests/run.fs`, `tests/test-*.fs` | Headless tests | `AB@TEST-` |
| `tests/roms/` | Hand-assembled data, expected results and AVR sources for original test ROMs | — |
| `bench/` and the repository's `docs/emu/arduboy/` | Bounded measurements, specification, rationale and results | — |
| `README.md`, `README.ja.md` | Usage and later instructions for making a saved application | — |
| `CREDITS.md`, `LICENSE-MIT-RUST.txt` | Porting sources, changes and full MIT license | — |

Put all definitions in the `ARDUBOY` vocabulary. Prefix public words with `AB-` and reserve `AB@` for helpers, constants and storage. Keep names such as `CPU`, `RESET`, `STEP` and `IN` out of FORTH/Root. Only the entry file creates the vocabulary. Child files preserve the compilation wordlist. Report collisions with existing vocabulary and reserved names without overwriting them.

Before loading, save `GET-ORDER`, `GET-CURRENT` and `BASE @` in dedicated storage. Restore with `SET-ORDER`, `SET-CURRENT` and `BASE !` on both success and failure. Bind GRAPHICS/AUDIO words to internal aliases independently of the user's search order. Support one instance without concurrent runs or reloading during execution.

## 3. State and reset

Addresses default to hexadecimal data byte addresses. Flash holds **32 KiB = 32768 bytes = 16384 words**. Each 16-bit word takes 2 bytes. The PC counts words. Z in LPM and HEX addresses count bytes.

| State | Representation and authoritative storage | Startup/reset |
| --- | --- | --- |
| R0–R31 | 32 bytes at data `0000..001F` | 0 |
| I/O | `0020..005F`, extended I/O `0060..00FF` | 0 except as specified below |
| SRAM | 2560 bytes at `0100..0AFF` | 0 |
| Flash | 32768 bytes, fetched as little-endian words | Fill with FF before LOAD. Retain on reset. |
| EEPROM | Separate 1024-byte area | Initially FF, replaced by valid eep, retained on reset |
| PC | Cell, word addresses `0000..3FFF` | 0, bypass bootloader |
| SP | 16 bits aliased by SPL=`5D` and SPH=`5E` | `0AFF` |
| SREG | Byte shared with `5F` | 0, bits 7..0=I/T/H/S/V/N/Z/C |
| Cycle | Nonnegative cumulative 64-bit AVR cycles | 0 |
| CPU control | Sleep mode, stop reason and instruction start PC | Awake, no stop |
| IRQ | Per-source flags, masks and vectors, SEI delay | Flags/masks/delay 0 |
| Timer | Counter/TOP/OCR/buffer/direction/prescaler remainder/synchronization cycle/output latch | Counter/control/remainder 0, stopped, OCR4C=FF |
| PLL/ADC/SPI/EE | Registers, completion deadline, read latch, enable deadline and pending data | 0, idle |
| GPIO | DDR/PORT, external input, effective pins, buttons (6 bits) and LEDs | DDR/PORT 0, buttons released, LEDs off |
| OLED | 1024-byte GDDRAM, parser, address/mode and display attributes | RAM 0, page mode, column/page 0, full range, off, normal orientation and display, contrast 7F |
| Audio | Pins, sample phase, integral and generated sample count | 0 |
| Host | Image/PCM/file handles, wall clock baseline, keys and dirty flag | Recreate on startup, default keys, dirty false |

Allocate 2816 data bytes without inconsistent copies of registers, SREG or SP. X=R27:R26, Y=R29:R28 and Z=R31:R30. I/O must immediately see matching values from any CPU cache. Stop with diagnostics on out-of-range data/flash access or unimplemented I/O. Avoid a flat 64 KiB RAM substitute. Reject even zero writes to unimplemented I/O except for registers explicitly listed as storage only.

Reset values are deterministic emulator defaults. Physical SRAM contents may be undefined. `AB-RESET` and F5 retain flash, EEPROM, EEPROM dirty state and settings. Restore the other fields from the table. Cancel pending EEPROM writes while retaining completed bytes. Discard queued PCM and reset the wall clock baseline. Release buttons until the next poll.

Only EEPROM persists between games. Exclude CPU/RAM/OLED/timers and random sequence progress. Test snapshots serve as comparison copies without resume support. Include machine state, configured seed, cycles, I/O, peripherals, GDDRAM, PCM phase and USB sequence. Exclude host pointers and padding.

## 4. CPU

### 4.1 Initial instruction set

Test `(opcode AND mask) = value` with hexadecimal mask and value. Test the first word for 32-bit instructions. A dash (—) preserves SREG. Update only listed flags. Unlisted instructions are unsupported. The classification follows Rust's `opcodes.rs` and `cpu.rs`, except that unknown instructions stop execution.

| Mnemonic / form | mask | value | words | cycles | flags |
| --- | --- | --- | ---: | --- | --- |
| NOP | FFFF | 0000 | 1 | 1 | — |
| ADD | FC00 | 0C00 | 1 | 1 | H S V N Z C |
| ADC | FC00 | 1C00 | 1 | 1 | H S V N Z C |
| SUB | FC00 | 1800 | 1 | 1 | H S V N Z C |
| SUBI | F000 | 5000 | 1 | 1 | H S V N Z C |
| SBC | FC00 | 0800 | 1 | 1 | H S V N Z C |
| SBCI | F000 | 4000 | 1 | 1 | H S V N Z C |
| CP | FC00 | 1400 | 1 | 1 | H S V N Z C |
| CPC | FC00 | 0400 | 1 | 1 | H S V N Z C |
| CPI | F000 | 3000 | 1 | 1 | H S V N Z C |
| CPSE | FC00 | 1000 | 1 | 1/2/3 | — |
| AND | FC00 | 2000 | 1 | 1 | S V N Z |
| ANDI | F000 | 7000 | 1 | 1 | S V N Z |
| OR | FC00 | 2800 | 1 | 1 | S V N Z |
| ORI | F000 | 6000 | 1 | 1 | S V N Z |
| EOR | FC00 | 2400 | 1 | 1 | S V N Z |
| COM | FE0F | 9400 | 1 | 1 | S V N Z C |
| NEG | FE0F | 9401 | 1 | 1 | H S V N Z C |
| INC | FE0F | 9403 | 1 | 1 | S V N Z |
| DEC | FE0F | 940A | 1 | 1 | S V N Z |
| ADIW | FF00 | 9600 | 1 | 2 | S V N Z C |
| SBIW | FF00 | 9700 | 1 | 2 | S V N Z C |
| MUL | FC00 | 9C00 | 1 | 2 | Z C |
| MULS | FF00 | 0200 | 1 | 2 | Z C |
| MULSU | FF88 | 0300 | 1 | 2 | Z C |
| FMUL | FF88 | 0308 | 1 | 2 | Z C |
| FMULS | FF88 | 0380 | 1 | 2 | Z C |
| FMULSU | FF88 | 0388 | 1 | 2 | Z C |
| MOV | FC00 | 2C00 | 1 | 1 | — |
| MOVW | FF00 | 0100 | 1 | 1 | — |
| LDI | F000 | E000 | 1 | 1 | — |
| LDS Rd,k | FE0F | 9000 | 2 | 2 | — |
| STS k,Rr | FE0F | 9200 | 2 | 2 | — |
| LD Rd,X | FE0F | 900C | 1 | 2 | — |
| LD Rd,X+ | FE0F | 900D | 1 | 2 | — |
| LD Rd,-X | FE0F | 900E | 1 | 2 | — |
| LD Rd,Y | FE0F | 8008 | 1 | 2 | — |
| LD Rd,Y+ | FE0F | 9009 | 1 | 2 | — |
| LD Rd,-Y | FE0F | 900A | 1 | 2 | — |
| LDD Rd,Y+q | D208 | 8008 | 1 | 2 | — |
| LD Rd,Z | FE0F | 8000 | 1 | 2 | — |
| LD Rd,Z+ | FE0F | 9001 | 1 | 2 | — |
| LD Rd,-Z | FE0F | 9002 | 1 | 2 | — |
| LDD Rd,Z+q | D208 | 8000 | 1 | 2 | — |
| ST X,Rr | FE0F | 920C | 1 | 2 | — |
| ST X+,Rr | FE0F | 920D | 1 | 2 | — |
| ST -X,Rr | FE0F | 920E | 1 | 2 | — |
| ST Y,Rr | FE0F | 8208 | 1 | 2 | — |
| ST Y+,Rr | FE0F | 9209 | 1 | 2 | — |
| ST -Y,Rr | FE0F | 920A | 1 | 2 | — |
| STD Y+q,Rr | D208 | 8208 | 1 | 2 | — |
| ST Z,Rr | FE0F | 8200 | 1 | 2 | — |
| ST Z+,Rr | FE0F | 9201 | 1 | 2 | — |
| ST -Z,Rr | FE0F | 9202 | 1 | 2 | — |
| STD Z+q,Rr | D208 | 8200 | 1 | 2 | — |
| PUSH | FE0F | 920F | 1 | 2 | — |
| POP | FE0F | 900F | 1 | 2 | — |
| IN | F800 | B000 | 1 | 1 | — |
| OUT | F800 | B800 | 1 | 1 | — (replace all bits for an SREG destination) |
| LPM R0,Z | FFFF | 95C8 | 1 | 3 | — |
| LPM Rd,Z | FE0F | 9004 | 1 | 3 | — |
| LPM Rd,Z+ | FE0F | 9005 | 1 | 3 | — |
| LSR | FE0F | 9406 | 1 | 1 | S V N Z C |
| ASR | FE0F | 9405 | 1 | 1 | S V N Z C |
| ROR | FE0F | 9407 | 1 | 1 | S V N Z C |
| SWAP | FE0F | 9402 | 1 | 1 | — |
| BST | FE08 | FA00 | 1 | 1 | T |
| BLD | FE08 | F800 | 1 | 1 | — |
| SBI | FF00 | 9A00 | 1 | 2 | — |
| CBI | FF00 | 9800 | 1 | 2 | — |
| RJMP | F000 | C000 | 1 | 2 | — |
| RCALL | F000 | D000 | 1 | 3 | — |
| JMP | FE0E | 940C | 2 | 3 | — |
| CALL | FE0E | 940E | 2 | 4 | — |
| IJMP | FFFF | 9409 | 1 | 2 | — |
| ICALL | FFFF | 9509 | 1 | 3 | — |
| RET | FFFF | 9508 | 1 | 4 | — |
| RETI | FFFF | 9518 | 1 | 4 | I=1 |
| BRBS | FC00 | F000 | 1 | 1/2 | — |
| BRBC | FC00 | F400 | 1 | 1/2 | — |
| SBRC | FE08 | FC00 | 1 | 1/2/3 | — |
| SBRS | FE08 | FE00 | 1 | 1/2/3 | — |
| SBIC | FF00 | 9900 | 1 | 1/2/3 | — |
| SBIS | FF00 | 9B00 | 1 | 1/2/3 | — |
| BSET s | FF8F | 9408 | 1 | 1 | Specified bit=1 |
| BCLR s | FF8F | 9488 | 1 | 1 | Specified bit=0 |
| SLEEP | FFFF | 9588 | 1 | 1 | — |
| WDR | FFFF | 95A8 | 1 | 1 | — (no-op with watchdog disabled) |
| BREAK | FFFF | 9598 | 1 | 0 | — (diagnostic stop before commit) |
| SPM / SPM Z+ | FFFF | 95E8 / 95F8 | 1 | 0 | — (unsupported instruction stop) |

Support all BSET/BCLR aliases. SEC/CLC=9408/9488, SEZ/CLZ=9418/9498, SEN/CLN=9428/94A8, SEV/CLV=9438/94B8, SES/CLS=9448/94C8, SEH/CLH=9458/94D8, SET/CLT=9468/94E8 and SEI/CLI=9478/94F8. Each has mask FFFF and takes 1 cycle. BREQ/BRNE and related forms alias BRBS/BRBC. LSL/ROL/CLR/TST/SER/SBR/CBR are alternative spellings in the table. Exclude ELPM, EIJMP/EICALL, DES and XCH/LAS/LAC/LAT.

Decode 32-bit forms first, then exact matches and then other masks. LD/ST Y/Z with q=0 behaves as LDD/STD and needs no duplicate registration. Normally d=`(w>>4)&31`, r=`(w&15)|((w>>5)&16)` and immediate K=`(w&15)|((w>>4)&F0)`. Immediate destination d ranges from 16 to 31. MOVW doubles the 4-bit index. MULS adds 16 and MULSU/FMUL add 16 to the 3-bit index. ADIW/SBIW use d=24+2×`((w>>4)&3)` and K=`(w&15)|((w>>2)&30)`. q=`(w&7)|((w>>7)&18)|((w>>8)&20)`. IN/OUT use data address `20+(w&F)+((w>>5)&30)` and the SBI family uses `20+((w>>3)&1F)`. F/F0/18/20/30/1F here are hexadecimal.

Sign-extend the low 12 bits of RJMP/RCALL or `(w>>3)&7F` of BRxx and add the relative offset to the next PC. The JMP/CALL target is `next | ((((w>>3)&3E)|(w&1))<<16)`. Stop on an out-of-range transfer.

### 4.2 Arithmetic and side effects

Keep the low 8/16 bits of each result. H/C record carries from bits 3/7 on addition and borrows on subtraction. N is the top result bit and S=N xor V. ADD/ADC set V when like-signed inputs yield the opposite sign. SUB/SBC/CP and related forms set V when unlike-signed inputs yield a sign opposite the minuend. Z normally tests result=0. Only SBC/SBCI/CPC use old Z AND result=0. ADC never chains Z. Comparisons preserve register values.

Logical operations clear V. COM complements and sets C=1, V=0. NEG computes 0−Rd with V for old Rd=80, C for a nonzero result and H equal to result bit 3 OR old bit 3. INC sets V for old 7F and DEC for old 80. Both preserve C/H. ADIW uses V=`~old15 & result15` and C=`old15 & ~result15`. SBIW uses V=`old15 & ~result15` and C=`~old15 & result15`. Derive N/Z/S from the 16-bit result.

The MUL family writes a 16-bit result to R1:R0. C is product bit 15 before shifting and Z tests for a stored result of 0. FMUL shifts left 1 bit. MUL is unsigned, MULS/FMULS signed and MULSU/FMULSU use signed d and unsigned r. LSR sets N=0, ASR preserves the sign and ROR inserts old C at bit 7. C=old bit 0, V=N xor C, S=N xor V and Z tests result=0. BST copies the specified bit to T. BLD reverses that operation. All instructions preserve unaffected flags.

Pointers count bytes with 16-bit updates. Predecrement precedes access and postincrement follows it. Diagnose undefined overlap between pointer and operand registers (LD R26,X+ or ST -Z,R30). LPM uses Z as a byte address. Reject accesses outside flash. Unpopulated FF bytes are valid data but FFFF is an unknown opcode on fetch.

PUSH writes data[SP] and decrements SP. POP increments SP before reading. PUSH the return PC word address low byte first, then high, reversing the order on return. CALL/RCALL save the PC following their own instruction. Stop before stack access outside SRAM. Software can change SP, so maintain no hidden call depth. Detect an empty RET by bounds too.

### 4.3 Skip, IRQ, sleep and stops

A skip takes 1 cycle if false, 2 for skipping a 16-bit instruction and 3 for a 32-bit instruction. Skip without executing the next instruction. Its first word determines the length, 2 words for JMP/CALL/LDS/STS masks and 1 otherwise. Leave the second word undecoded. Missing required words at the end cause a range error.

After instruction completion and peripheral updates, if I=1 and flag AND mask is nonzero, accept 1 IRQ in ascending vector order. Each flag is a single bit, set even while disabled, merging repeat events. Clear the chosen flag, PUSH the 2 bytes of the next PC, set I=0, jump to the vector and add 4 cycles while advancing peripherals. SREG has no automatic save. After SEI or return via RETI, allow 1 instruction to finish before the next IRQ. Apply the same delay when an SREG write changes I from 0 to 1 (1739). GCC epilogues use OUT SPH, OUT SREG, OUT SPL. An interrupt before SPL corrupts SP (Micro Tower Defense). A host AB-DATA! write to 95 setting I has no write instruction completion, so the delay covers the next 2 instructions. This affects diagnostic writes only. CLI disables interrupts immediately.

| source | vector (word) |
| --- | --- |
| Timer1 CAPT | 0020 |
| Timer1 COMPA/B/C/OVF | 0022 / 0024 / 0026 / 0028 |
| Timer0 COMPA/B/OVF | 002A / 002C / 002E |
| SPI / ADC / EEPROM ready | 0030 / 003A / 003C |
| Timer3 CAPT | 003E |
| Timer3 COMPA/B/C/OVF | 0040 / 0042 / 0044 / 0046 |
| Timer4 COMPA/B/D/OVF | 004C / 004E / 0050 / 0052 |

Number sources in table order (Timer1 COMPA=0 through Timer4 OVF=17), followed by Timer1 CAPT=18 and Timer3 CAPT=19 added in 1487. Keep acceptance in ascending vector order, Timer1 CAPT first and Timer3 CAPT after EEPROM ready.

**Reference discrepancy.** Timer4 constants differ between Rust's `peripherals/mod.rs` and `timer4.rs`. On 2026-11-28 we checked [avr-libc iom32u4.h](https://github.com/avrdudes/avr-libc/blob/main/include/avr/iom32u4.h) and confirmed vector numbers 38/39/40/41 for COMPA/B/D/OVF. With 2 words per vector, use 004C/004E/0050/0052 as above. Keep test expectations independent of the Rust constants.

SLEEP is a 1-cycle no-op for SE=0 in SMCR (53). With SE=1 and idle mode, sleep at the next PC and advance cycles to the next event without fetching. Wake and accept an enabled IRQ with an approximate additional wake delay of 4 cycles. With I=0 retain pending requests and stay asleep. Only idle mode is supported. Without events a single AB-STEP returns 0 without advancing cycles. AB-RUN-CYCLES advances sleep time to its deadline. The UI repeats short bounded runs to keep polling input.

For BREAK, SPM, unknown opcodes or unsupported peripheral settings, save the instruction start PC, opcode and cycle and stop with a diagnostic. STEP returns the same error until reset. Prevalidate where possible to avoid committing PC/register changes on invalid instructions or addresses. Preserve the point of a host failure after side effects have begun, without rollback.

### 4.4 Transforming common instruction sequences (1745)

In `fast.fs`, between `AB-FAST-ON ( -- )` and `AB-FAST-OFF ( -- )`, `AB-RUN-CYCLES` converts frequently executed sequences into Forth words and runs them in place of interpretation. `AB-PLAY` uses this automatically. Registers, SREG, SRAM, cycles and IRQ timing match the interpreter bit for bit.

- Sequences begin at jump and call targets, ends of other sequences and instructions following ineligible ones. Convert after 1000 visits. Stop at 25 cycles, 32 instructions or another sequence's entry.
- Include instructions using only registers, SRAM, flash, SREG and SP. Interpret I/O, SEI, RETI, SLEEP, unsupported instructions and the final 2 words of flash. If an indirect address is I/O or outside bounds, resume interpretation before that instruction.
- Run only when no peripheral event, execution limit or eligible IRQ falls within the sequence through its end. Disable while tracing or when EERIE is set.
- Omit computing flags overwritten before any read within the sequence. All flags must be correct at the exit.
- Remove generated words with MARKER. If code space runs out (65535 operations across Sigma) or flash changes, discard all generated words and regenerate them. Double the conversion threshold each time capacity runs out.
- **Avoid defining words or changing HERE during this interval.** Those changes will be lost. `AB-FAST-ON` does nothing while sync, tick or output hooks are replaced.
- START, OPCODE and the BUS address and value in diagnostics and snapshots come from the last interpreted instruction. Errors always occur during interpretation, preserving diagnostic output.

## 5. Time model

Virtual time in seconds is cycle/16000000. Never discard instructions, timer ticks, IRQs or PCM to catch up with wall time. Synchronize peripherals to instruction start time t before I/O. Apply events through instruction completion in time order. This approximation omits bus phases within an instruction.

Each peripheral retains the last cycle and prescaler remainder. Calculate ticks from the delta and remainder. Compute the interval to the next compare, overflow, pin change, SPI/EEPROM completion or sample boundary to avoid per-tick Forth calls. Never batch across I/O or possible IRQ boundaries. Retain excess cycles at a delta limit.

For simultaneous events, process scheduled peripheral completions and timer events, finalize GPIO outputs, finalize the audio interval, apply external button changes and then perform the next instruction's I/O. Select the IRQ at the instruction boundary after all updates. For a flag coinciding with W1C, set it before the write clears it. Preserve this order for STEP and batches.

Target 60 Hz for host display with deadlines at origin+floor(n×1000000/60) µs and virtual frames at floor(n×16000000/60) cycles. Accumulate fractional remainders across 266666/266667 cycles to avoid long-term drift from fixed 16667 µs intervals. Finish instructions crossing the boundary and carry excess cycles to the next frame.

Wait with UTIME/MS only when ahead. UTIME is a nonmonotonic epoch clock. On backward jumps or leaps over 1 second, reset and record the wall clock baseline. When behind, skip waiting and draw the latest completed state up to 60 times per real second. Keep all virtual frames, but SHOW may omit older images. Poll input, Esc and close requests at least every 4096 instructions or 4096 sleeping cycles.

Generate PCM at 48 kHz in virtual time and play at 48 kHz on the host. Even when slow, avoid resampling, pitch changes and timer acceleration. Continuous portions retain pitch. Insufficient supply can cause silence and underruns, with no guarantee of real-time synchronization with the display. Avoid stretching the sound to a continuous lower pitch. Decide whether lower speed is acceptable after measurement.

## 6. Bus and peripherals

### 6.1 Registers and timers

IN/OUT add 20 to the I/O address. LDS/STS/LD/ST use the same bus. The following registers form the initial set. Reserved bits read as 0 and ignore writes. Stop on enabling existing but unsupported functions. Identify storage-only registers explicitly.

| Function | Registers (hexadecimal data addresses) |
| --- | --- |
| GPIO | PINB/DDRB/PORTB=23/24/25, C=26/27/28, D=29/2A/2B, E=2C/2D/2E, F=2F/30/31 |
| Timer0 | TIFR0=35, TCCR0A/B=44/45, TCNT0=46, OCR0A/B=47/48, TIMSK0=6E |
| Timer1 | TIFR1=36, TIMSK1=6F, TCCR1A/B/C=80/81/82, TCNT1L/H=84/85, ICR1L/H=86/87, OCR1AL/H=88/89, BL/H=8A/8B, CL/H=8C/8D |
| Timer3 | TIFR3=38, TIMSK3=71, TCCR3A/B/C=90/91/92, TCNT3L/H=94/95, ICR3L/H=96/97, OCR3AL/H=98/99, BL/H=9A/9B, CL/H=9C/9D |
| Timer4 | TIFR4=39, TIMSK4=72, TCNT4=BE, TC4H=BF, TCCR4A..E=C0..C4, OCR4A/B/C/D=CF/D0/D1/D2, DT4=D4 |
| Common | GTCCR=43, PLLCSR=49, PLLFRQ=52, SMCR=53, MCUSR=54, MCUCR=55, SPMCSR=57, WDTCSR=60, CLKPR=61, PRR0/1=64/65 |
| ADC | ADCL/H=78/79, ADCSRA/B=7A/7B, ADMUX=7C, DIDR2/0/1=7D/7E/7F |
| SPI | SPCR/SPSR/SPDR=4C/4D/4E |
| EEPROM | EECR/EEDR/EEARL/H=3F/40/41/42 |

Timer0 is 8-bit, 1/3 are 16-bit and 4 is 10-bit. For 0/1/3, CS=0 stops, 1..5 divide by 1/8/64/256/1024 and 6/7 external clocks are unsupported. Timer4 CS=0 stops, 1..15 divide by 1,2,4,...16384. Synchronize on changes and reset the remainder to 0. Approximate GTCCR's TSM as a synchronous stop and PSRSYNC/PSRASY as clearing the corresponding prescaler remainders. Because targets were unspecified, this approximation assigns PSRSYNC to Timer0/1/3 and PSRASY to Timer4. PSR4 in TCCR4B clears Timer4's remainder too.

| Timer | Accepted WGM | TOP and counting mode |
| --- | --- | --- |
| 0 | 0/2/3/7 | normal FF / CTC OCR0A / fast PWM FF / fast PWM OCR0A |
| 0 | 1/5 | phase correct FF / OCR0A |
| 1/3 | 0/4/12 | normal FFFF / CTC OCRA / CTC ICR |
| 1/3 | 1/2/3, 5/6/7 | phase correct 8/9/10bit, fast PWM 8/9/10bit |
| 1/3 | 8/9, 10/11, 14/15 | phase/frequency correct ICR/OCRA, phase correct ICR/OCRA, fast PWM ICR/OCRA |
| 4 | PWM4x=0 (any WGM) / PWM4x=1 and WGM=0/1 | normal OCR4C / fast PWM OCR4C / phase-frequency correct OCR4C. PWM6 with WGM=2/3 is unsupported. |

Normal and fast modes count up through 0..TOP and return to 0 on the next tick. Normal OVF for Timer0/1/3 occurs on wrap from the maximum. Fast OVF occurs on the tick from TOP to 0, after leaving TOP (1672, datasheet Figures 13-8, 13-9, 14-12 and 14-13). CTC changes output on match and returns to 0 with the flag set on the next tick, period TOP+1. Only maximum counter overflow sets OVF, independently of compare clear. Timer0/1/3 OCF, and ICF when ICR serves as TOP, rise on the timer clock following the match (1673, datasheet 13.4 and 14.6, Figures 13-10, 13-11 and 14-10 through 14-13). Writing an unbuffered OCR or ICR before then repeats the comparison with the new value. A TCNT write suppresses only the flag due on the next timer clock. A match on the following count remains effective. Compare again after a mode change transfers a buffer or selects ICR as TOP. Recheck all channels when leaving TOP=0. TCNT and OCR both reset to 0, so OCF rises on the first timer clock unless OCR is written. A stopped prescaler clock defers this until it resumes. At a TOP or BOTTOM buffer transfer, set flags from matches against the old values. Output changes (OCnx) and Timer4 flags still occur at the match itself. In Timer0/1/3 CTC and fast PWM, if the counter exceeds TOP after lowering TOP, writing TCNT or changing modes, it misses TOP and counts through the maximum (FF/FFFF) before returning to 0 on the next tick. Intermediate OCRs still match. Neither TOP nor BOTTOM occurs in that interval, so defer even steady output for OCR=0 or OCR=TOP until returning to 0. This wrap raises OVF for CTC. Fast PWM raises OVF only on the TOP-to-0 transition (1671, datasheet 13.6.2, 14.8.2 and 14.8.3). The datasheet leaves behavior above TOP unspecified for Timer4 and dual-slope PWM. Timer4 returns to 0 on the next tick, dual-slope PWM reverses at TOP. CTC with TOP=0 on Timer0/1/3 matches every tick. If all flags are set, those interrupts disabled and COM=0 on matching channels, only the prescaler remainder changes. Schedule no event until another timer register write (1669, same result as per-tick handling with less work). Timer4 normal also uses OCR4C as TOP and raises OVF there. Dual-slope PWM counts 0..TOP..0, period 2×TOP. Timer0/1/3 raise OVF on leaving BOTTOM (1675, explanation of datasheet Figure 14-12). Timer4 raises it on reaching BOTTOM. For Timer0/1/3, a nonzero TCNT write while at BOTTOM or a switch away from dual-slope PWM cancels that OVF. Writing back 0 or switching to another dual-slope mode preserves it. PWM with TOP=0 lies outside datasheet guarantees (minimum 2 bits, TOP≥3). Games pass through TOP=0 for a few cycles because they write WGM before ICR/OCR (1487, HP35boy and CyberHack). Continue emulation during PWM with TOP=0 but hold the counter and suppress flags, output events and IRQs until TOP becomes nonzero, equivalent to stopping the clock. Transfer OCR writes immediately while paused because the counter is at both TOP and BOTTOM. Modes using OCR as TOP can thus resume. This is an approximation of unspecified hardware behavior. Timer0/1/3 transfer OCR buffers on the tick leaving TOP in phase-correct mode, BOTTOM in phase-and-frequency-correct mode and TOP in fast mode (returning to 0 in fast mode, 1674, datasheet Figures 14-12 and 14-13). Include writes made while at TOP or BOTTOM. Changing TCNT during that interval delays transfer to the next TOP or BOTTOM. Timer4 transfers on reaching TOP in fast mode and BOTTOM in phase mode. Normal and CTC transfer immediately. After TOP decreases in dual-slope PWM, Timer0/1/3 still match intermediate OCR values while descending from above TOP. ICR as TOP updates on write.

Outside PWM, COM=0 disconnects, 1 toggles, 2 clears and 3 sets. In PWM, COM=2 clears on upward match and sets on downward match. Fast mode sets at BOTTOM and clears on match. COM=3 reverses this. Support complementary PWM with COM=1 only on Timer4 channel A (1487). Give OC4A (PC7) the COM=2 waveform and /OC4A (PC6) its inverse, as in ATmega16U4/32U4 datasheet Tables 15-6 and 15-7, the loud ArduboyTones mode. Timer1/3 PWM with COM=1 disconnects B/C in all PWM modes and A in WGM 1–3 and 5–7 (1738, datasheet Tables 14-2 and 14-3, Lion Tamer). Stop on A toggling in WGM 8–11, 14 or 15 and on COM=1 in PWM for Timer0 or Timer4 B/D. Use steady 0%/100% output for OCR=0/TOP. Stage the high byte and commit on low for 16-bit writes. A low read latches high. Timer4 combines the low 2 bits of TC4H with the next low operation. Suppress comparison for 1 timer tick after writing TCNT. FOC changes only non-PWM outputs without setting a flag.

TIFR is W1C. TIMSK enables IRQs. For 0/1/3, TOV=bit 0 and OCFA/B=bits 1/2. For 1/3, OCFC=bit 3. For 4, TOV=bit 2 and OCFA/B/D=bits 6/5/7. Bit 5 of TIFR1/3 and TIMSK1/3 holds ICF and ICIE respectively. WGM 8, 10, 12 and 14 use ICRn for TOP, disconnect ICPn and raise ICFn on the timer clock after reaching TOP (1673, ATmega16U4/32U4 datasheet on ICFn in TIFRn and individual modes, 1487, CyberHack). In CTC (WGM 12) ICFn rises on the tick from TOP to 0. Enable ICIE only in these 4 modes. Stop if enabled elsewhere or switching elsewhere while ICIE is set. Exclude pin and analog comparator capture, ICES/ICNC and copying the counter to ICRn. Stop on enabling capture, Timer4 fault/dead-time, complementary PWM on B/D or OC4OE for PWM6 in TCCR4E. Accept only 0 for DT4. Support ENHC4 in TCCR4E (enhanced compare/PWM, datasheet 15.6.2, task 1487). OCR4A/B/D read back as written. For comparison combine with 3 bits of TC4H and shift right 1 bit. Omit the half-clock delay of LSB matches on the opposite edge of the same timer clock. OCR4C remains 10-bit. Toggling ENHC4 immediately recomputes active compare values. For channels without pending buffers use the last written value. For channels with a pending buffer, enabling ENHC4 shifts the active value right 1 bit. Stop if ENHC4 is cleared with any pending buffer because the active LSB has been lost (1487, Codex review). Accept PWM4X in TCCR4B (datasheet 15.12.2) and invert both OC4x and /OC4x for PWM channels (1487). Stop on nonzero DTPS4. When DDR selects output, timer COM overrides PORT until disconnection restores PORT. Accept writes to bits 7..4 in TCCR4C (COM4A1S/0S, COM4B1S/0S, shadow bits in datasheet 15.12.3) only if they match current COM4A/COM4B in TCCR4A. Otherwise stop because the datasheet leaves the effect on TCCR4A unspecified. Reads of bits 7..4 return COM4A/COM4B from TCCR4A (1487, Codex review). Stop on writes enabling both OC3A (COM3A≠0) and /OC4A (PWM with COM4A=01) on PC6. PVOV in datasheet Table 10-7 mentions only OC3A and leaves simultaneous operation unspecified (1487, Codex review). Route OC3A→PC6, /OC4A→PC6, OC1A→PB5, OC4A→PC7, OC4B→PB6, OC4D→PD7, OC0A→PB7 and OC0B→PD0.

Avoid the Rust version's simple wrap and treatment of Timer4 WGM=1 as CTC. Follow the Waveform Generation Mode Bit Description (PWM4x/WGM41..40) in the [Atmel ATmega16U4/32U4 datasheet](https://cdn-shop.adafruit.com/product-files/1086/1086%20datasheet.pdf). Initially accept only normal, fast and phase-frequency modes for Timer4. Exclude PWM6. Test endpoint conformance during implementation. Some games may need other modes. Use traces to decide on additions.

PRR0 controls shutdown of ADC/SPI/Timer0/1, PRR1 of Timer3/4. GPIOR0/1/2=3E/4A/4B store readable values. ACSR=50 allows only comparator disable and storage. Stop on enabling ACIE/ACIC. Store only the power-down bits for unsupported USART/TWI. CLKPR supports the unlock window and divisor 1 only. Stop on changes away from 16 MHz. MCUSR retains 0 at reset. MCUCR stores JTD/PUD and controls pull-ups. Vector relocation is unsupported. SPMCSR retains only 0. WDTCSR accepts only unlocking and disabling, stopping on enable. This limited support serves Arduino initialization.

Task 1487 added only the disabled state of TWCR=BC. Reads return 0. Accept writes of 0 and raise -4304 on nonzero writes. This approximates read/clear when games disable unused TWI. TWI communication, interrupts and other registers remain unsupported.

### 6.2 PLL, ADC, SPI, EEPROM

PLLE in PLLCSR sets PLOCK=1 on completion of the same I/O operation, clearing it gives 0. Retain PINDIV/PLLFRQ. Approximate Timer4 at 16 MHz if PLLTM1:0=0 in PLLFRQ and fixed 64 MHz (4 times CPU speed) otherwise. In the latter case disabling PLL stops the timer. The 32u4 lacks a PCKE bit. Omit actual frequency adjustment, oscillator settling time and USB clock behavior. Preserve ratio remainders so splitting deltas leaves timing unchanged.

With ADEN AND ADSC, generate a 10-bit ADC value, clear ADSC and set ADIF on completion of the same I/O. Raise an IRQ for ADIE. ADIF is W1C. Support ADLAR left alignment and the ADCL→ADCH latch. ADMUX/ADCSRB/DIDR only retain selections without modeling voltage. Diagnose ADATE free running as unsupported. Use the low 10 bits of the next 32-bit xorshift13/17/5 state. Default seed=1. Set nonzero values with AB-SEED! and restore that seed on reset. AB-AUTO-SEED defaults to false. If enabled, set and record the low 32 bits of UTIME once at UI startup, substituting 1 for 0.

SPI is an 8-bit master. Support SPE/MSTR/DORD/CPOL/CPHA/SPR in SPCR, SPI2X/SPIF/WCOL in SPSR and SPDR. SPR=0..3 divides by 4/16/64/128. SPI2X halves the divisor. Complete 8×divisor cycles after writing SPDR, set SPIF and request an IRQ for SPIE. Rewriting while busy sets WCOL and retains the original transfer. Reading flags in SPSR clears SPIF/WCOL on the next SPDR access. MISO=FF. During a transfer before SPIF rises, stop on writes changing SPCR bits other than SPIE (SPE/DORD/MSTR/CPOL/CPHA/SPR) or SPI2X in SPSR because the datasheet leaves this unspecified (1487, Codex review). At transfer start on an SPDR write with SPE and PRSPI=0, require DDRB outputs for SCK (PB1) and MOSI (PB2). Stop otherwise or if a DDRB write makes either an input during transfer (datasheet Table 17-1 assigns master SCK/MOSI direction to DDRB, 1487, Codex review). OLED accepts MSB-first modes 0 and 3 only. Stop on any other active transfer. SSD1306 reads D7 first on rising SCLK edges and modes 0/3 sample on rising edges, yielding the same byte. With SPE=0 writes only update the latch.

OLED uses active-low CS=PD6, DC=PD4 (0 command/1 data) and active-low RESET=PD7. Latch CS/DC at transfer start and deliver at completion. Diagnose changes of CS/DC/RESET while busy as unsupported timing. With CS high the completion flag rises without delivery. RESET low resets parser and display controls and clears RAM to 0 as a deterministic approximation. PD1 selects FX flash (added in 1489, `IMPLEMENTATION-1489.md`) only when the chip is attached.

EEPROM uses the low 10 bits of EEAR, EEDR and EECR's EERE/EEPE/EEMPE/EERIE/EEPM. Start only when EEPE rises less than 4 cycles after EEMPE. Approximate duration as 54400 cycles for EEPM=00 and 28800 cycles for 01/10. Reject 11. Latch address, data and mode at start. On completion write the value for 00, FF for 01 and old value AND new value for 10. Ignore repeated requests and EERE while busy. Ordinary EERE reads immediately and adds 4 CPU cycles. Starting EEPE adds 2 CPU cycles. Idle AND EERIE is a level-sensitive ready request. Repeat after acceptance while the condition holds.

Set dirty on actual changes. Test EEMPE auto-clear, busy reads, 1 cycle on either side of deadlines and reset interruption. Rust's immediate updates cannot serve as the reference for busy times.

### 6.3 GPIO, buttons and LEDs

| Button number/bit | Pin | Default key |
| --- | --- | --- |
| 0 Up | PF7 | K-UP |
| 1 Down | PF4 | K-DOWN |
| 2 Left | PF5 | K-LEFT |
| 3 Right | PF6 | K-RIGHT |
| 4 A | PE6 | Z/z |
| 5 B | PB4 | X/x |

The mapping matches the standard Arduboy branch of Rust's `lib.rs::set_button`. A pressed button is low. Inputs read 0 when pressed, 1 when released with PORT pull-up enabled and 0 when floating in this implementation. PUD disables pull-ups. Output PINs reflect timer override or PORT regardless of button state. Only 1 bits written to PINx toggle the PORT latch. Noise and short-circuit current are outside the model.

LEDs track effective active-low outputs R=PB6/G=PB7/B=PB5, TX=PD5 and RX=PB0. Input DDR means off. Include on/off and GPIO/timer latches in snapshots without computing PWM average brightness. Timer4 OC4A and the speaker share PC7 and use the same underlying state as GPIO.

### 6.4 SSD1306

GDDRAM holds 1024 bytes with index=page×128+column and bit 0 at the top of the page. Keep it separate from the 8192-byte indexed framebuffer after orientation and other transformations. Display inversion leaves RAM unchanged.

| Command (hex) | Argument bytes | Behavior |
| --- | ---: | --- |
| 00..0F / 10..17 | 0 | Low/high column nibble in page mode |
| 20 | 1 | 0 horizontal / 1 vertical / 2 page. Reject 3. |
| 21 / 22 | 2 | Start and end for columns 0..127 / pages 0..7, start<=end |
| B0..B7 | 0 | page |
| 40..7F | 0 | start line0..63 |
| 81 | 1 | Store contrast without scaling white intensity |
| 8D | 1 | Retain charge pump setting, 10/14 only |
| A0 / A1 | 0 | segment normal / remap |
| A4 / A5 | 0 | RAM / all-on |
| A6 / A7 | 0 | normal / invert |
| A8 | 1 | Multiplex ratio, initially 3F only |
| AE / AF | 0 | off / on |
| C0 / C8 | 0 | COM normal / reverse |
| D3 | 1 | offset0..63 |
| D5 / D9 / DA / DB | 1 | Approximate by retaining clock/precharge/COM/VCOMH settings |
| 2E | 0 | Deactivate scroll (no-op) |
| E3 | 0 | NOP |

High column commands 18..1F address 128..255. Report them as out of range in this 128-column model.

Preserve pending arguments across bytes and CS deassertion. DC=1 while waiting for an argument is an error. Stop on unknown commands, scroll 26..2F except 2E and out-of-range arguments, reporting the byte and parser position. Accept 2E as a no-op (Deactivate scroll, no arguments, SSD1306 Rev 1.5 section 10.2.3). No scroll start command is accepted, so scrolling is never active and stopping it leaves display and RAM unchanged (1487, TTyGO and Little Rook Chess). D5/D9/DA/DB are explicit exceptions storing only 1 byte each without electrical effects.

Horizontal mode increments column, wrapping from end to start and incrementing page. Vertical mode increments page first. Page mode wraps only the column within 0..127. For pixel (x,y) use c=127−x for A1 or c=x for A0, v=63−y for C8 or v=y for C0 and read r=(v+start-line−offset) mod 64. All-on substitutes 1 for RAM, then apply inversion. If off, final output is 0. Use this order for expected values. Contrast and pump settings preserve RAM.

These (x,y) coordinates refer to the panel (SSD1306 SEG and COM). Arduboy mounts the panel rotated 180 degrees and sends A1 and C8 at startup to orient it upright. AB-FRAMEBUFFER returns the display as seen by the user. Screen pixel (x,y) corresponds to panel pixel (127−x,63−y).

### 6.5 Audio

We checked standard Arduboy pins against ARDUBOY_10 in [Arduboy2Core.h](https://github.com/MLXXXp/Arduboy2/blob/master/src/Arduboy2Core.h) on 2026-11-28. SPEAKER_1=PC6, SPEAKER_2=PC7 and RGB_ON=LOW. Standard hardware wiring takes precedence over Rust's PC6/PB5 and active-high RGB. Separate these specification differences in Rust comparisons.


Compute mono level PC6−PC7 (−1/0/+1) from the effective outputs. Input pins according to DDR contribute 0. COM outputs override PORT. Equal values yield 0 and opposite phases alternate between positive and negative. Use a common path for GPIO bit-banging, compare and PWM. Avoid per-pin stereo and estimated tones.

Sample n covers virtual cycles [n×16000000/48000,(n+1)×16000000/48000). Integrate area between pin changes with integer rational arithmetic and convert average level×16384 to s16LE by truncating toward 0. Carry fractional phase across boundaries to produce 48000 samples in 1 virtual second. Integrate the previous level up to each transition before switching to the new level. Advance phase even during silence. DC removal, analog filtering and physical speaker characteristics are outside the scope.

In headless mode, read bounded chunks from the memory sink with AB-PCM-READ. Long-running tests update the hash and sample count and drain the sink before it fills, without silent loss. Automatic headless collection works in chunks of 9600 samples. Before reuse, feed every s16LE byte to FNV-1a32 (initial 2166136261, multiplier 16777619) and record the count collected. AB-PCM-READ returns only outstanding samples and transfers ownership to the caller. Limit the queue to 9600 and include peak depth and number of full chunks collected in snapshots. With no headless playback device, underruns remain 0 and empty reads return 0 samples. The UI uses `48000 1 4096 PCM-OPEN`. After `PCM-WRITE ( addr frames pcm -- written ior )` consume only the written portion and retain the rest. When full, wait briefly via PCM-QUEUED/PCM-WAIT and poll Esc/close. Limit the buffer to 9600 samples (200 ms). Pause the CPU for transmission instead of dropping old audio. Record PCM-UNDERRUNS and maximum queue depth. On reset/exit discard via PCM-STOP, call PCM-CLOSE and invalidate the handle. Report failures. Only explicit AB-MUTE switches to a silent sink.

### 6.6 Minimal USB serial state

Keep host USB disconnected. USBCON=D8 retains USBE, USBSTA=D9 returns 08 and UDADDR=E3 returns 80 OR the written value. UENUM=E9 selects endpoint 0..6 via the low 3 bits. UEINTX=E8 returns transmit-ready A1, UESTA0X/1X=EE/EF return 61/00 and UEBCLX/HX=F2/F3 return 40/00. This matches the Rust startup approximation without modeling full hardware register semantics.

UDCON=E0, UDINT/UDIEN=E1/E2, UERST=EA, UECONX=EB, UECFG0X/1X=EC/ED, UEIENX=F0, UHWCON=D7 and USBINT=DA serve only as storage. Accept clears of UDINT/UEINTX but return the ready approximation on the next read. UEDATX=F1 writes for endpoint>=3 append cycle/ep/byte to the transmission record. Reads return 0 because there is no reception. Generate no USB IRQ or received packet.

Task 1487 connected this startup approximation in Forth's `peripherals/usb.fs`. The newly registered addresses are D7–DA, E0–E3 and E8–F3. D8 retains USBE/FRZCLK/OTGPADE (mask B0), D9 stays at 08 and E3 returns with bit 7 set. E9 accepts 0..6 and returns -4304 for 7. Storage-only endpoint settings share a latch without selection banks or actual FIFOs. Fixed ready values are independent of USBE/PLL/attach state and give no evidence of USB clock operation or successful enumeration. PLLCSR's PLLE/PLOCK still use section 6.2's immediate approximation. Generate no USB IRQ, CDC connection or received packet. Game features requiring a USB host remain out of scope.

WDTCSR (60) retains the startup approximation accepting disable preparation with WDCE and a disable write, with reads returning 0. WDE without WDCE or enabling WDIE raises -4304. Stop on watchdog reset or interrupt configuration. WDR is a 1-cycle no-op while disabled. Non-idle sleep still stops with a diagnostic.

Reset clears the transmission count to 0. Snapshot tag 10 stores the default u32 count followed by 10 bytes per record (cycle u64/endpoint u8/byte u8), requiring 189038+10×count bytes.

Log `ARDUBOY serial cycle=... ep=... byte=HH` to keep raw strings out of diagnostics. Limit headless transmission to 64 KiB of bytes. Exhaustion is a resource error. The UI outputs incrementally to limit accumulation. Investigate ROMs stuck waiting via PC/I/O traces. Add ready bits only on evidence.

## 7. Loader and EEPROM files

### 7.1 Intel HEX

Accept ASCII without BOM, LF/CRLF, blank lines and surrounding spaces or tabs. Reject internal whitespace, comments and nonempty lines lacking a colon. Check exact length of `:LLAAAATT[DD...]CC` (2×(LL+5) characters excluding colon), even digit count, hexadecimal digits and byte sum modulo 256 equal to 0. Count lines from 1.

00=data, 01=EOF (LL=0/address=0), 02=segment (LL=2/address=0, value<<4) and 04=linear (LL=2/address=0, value<<16). For 03/05=start validate LL=4/address=0, then ignore it and use entry=0. Records 02/04 replace the base. Reject unknown types. Accept at most 1 EOF. Reject nonempty lines thereafter. Load files lacking EOF if all other checks pass and print one line, `ARDUBOY warning phase=loader file="…": no EOF record, the file may be cut off` (1678, 225 files in arduboy-fx-collection lack EOF and truncation at a line boundary is indistinguishable). Reject 0 bytes of data.

Compute base+address+length without overflow and restrict data to 0000..7FFF. Reject crossing a 16-bit address boundary, out-of-range data and duplicate addresses even with equal values. Unplaced bytes remain FF. Accept odd addresses and lengths without guessing instruction boundaries. Limit input to 1 MiB and trimmed lines to 521 characters. Validate with temporary flash and a placement bitmap to preserve the current ROM on failure. Reject records skipped or truncated to fit by Rust.

Treat files starting with `PK` as ZIPs (1696). Read `.arduboy` and ordinary ZIP files without extracting to disk. If `binaries` in `info.json` has entries, select the first with `device` Arduboy, ArduboyFX or unspecified and use its `filename`, `flashdata` and `flashsave`. Otherwise use the sole HEX file and neighboring FX data in the ZIP (same names as 1701 in IMPLEMENTATION-1489.md). Multiple fallback HEX files, no eligible device, missing names, unreadable `info.json` and corrupt ZIP/HEX produce -4301 and preserve the current ROM. As with extracted files, only `AB-PLAY` reads FX data after HEX. Failure stops with `phase=fx` after ROM replacement. Save beside the ZIP under the ZIP name.

### 7.2 EEPROM paths and saving

Pair game.hex with game.eep in the same directory. Normalize the ROM with `FILE>REALPATH`, remove the final extension and append .eep. Append directly when no extension exists. Reject a path identical to the HEX path. Use 1024 bytes without a header. Fill with FF for a missing file. Report incorrect length or read failure.

Save explicitly with AB-SAVE-EEPROM or automatically on Esc, close or normal exit. Skip writes when dirty is false. At normal exit, advance peripherals through any pending EEPROM write deadline without executing more CPU instructions, then save. After abnormal stops allow only explicit Forth saves. F5 does not save.

Concurrent use of a save destination is outside the initial version. Run the same game in only 1 process at a time. The public words have no established pair for exclusive creation and lock release. Neither CREATE-FILE nor an existence check provides an exclusive lock. Before saving compare the disk contents to the 1024-byte image from startup or just after the last save. On external changes including file appearance or disappearance, report a conflict and avoid overwriting. A race remains between comparison and rename. Concurrent writes, including through hard links, aliases and network file systems, have no guarantees. This defines the single-process scope of the approved per-game save policy.

Write 1024 bytes to .eep.tmp in the same directory. After successful FLUSH-FILE and CLOSE-FILE, move an existing eep to .eep.bak, RENAME-FILE tmp to eep, remove bak and clear dirty. An existing bak requires recovery. On rename failure restore bak if possible and report each path. Never delete the old eep first. Full crash atomicity is outside the guarantee. On finding tmp or bak next time, request recovery without automatically overwriting it. Save failures give status 1.

AB-LOAD and headless mode initialize EEPROM to FF without accessing EEPROM files on disk. Only AB-PLAY prepares the path and eep file. This protects neighboring files during ROM tests.

## 8. Host, public API, startup and diagnostics

### 8.1 Public words

Use `ALSO ARDUBOY` after loading. Bytes range from 0..255. Flags are Forth Booleans. Test words also check ranges and keep internal offsets private. The first version targets 64-bit cell hosts.

| Word | Stack | Meaning |
| --- | --- | --- |
| AB-LOAD | `( addr u -- )` | Place HEX, fill EEPROM with FF and reset everything without the host interface. |
| AB-TRACE-ON / AB-TRACE-OFF | `( -- )` | Start/stop bus trace recording. Default OFF. ON always starts empty. Reset and load retain the setting. AB@BUS-TRACE-DUMP emits diagnostics or explains how to enable tracing when OFF. |
| AB-RESET | `( -- )` | Reset as in chapter 3. |
| AB-STEP | `( -- cycles )` | Run 1 instruction plus the IRQ at its completion boundary, including extra cycles. Sleep until the next event. |
| AB-RUN-CYCLES | `( budget -- actual )` | Run to the first instruction boundary reaching or exceeding the nonnegative budget. Do nothing for 0. |
| AB-FAST-ON, AB-FAST-OFF | `( -- )` | Start or stop instruction sequence translation (4.4). AB-PLAY does this automatically. |
| AB-RUN-INSTRUCTIONS | `( limit -- actual )` | Execute up to the nonnegative instruction limit and return the actual count. Exclude IRQ acceptance and sleeping time. Return early on sleep with no event. Do nothing for 0. |
| AB-RUN-UNTIL | `( limit predicate-xt -- actual )` | Run up to the nonnegative instruction limit until the predicate `( -- flag )` checked before each STEP is true. Return the instruction count. Count sleep and IRQs as in AB-RUN-INSTRUCTIONS. For limit=0 skip even the predicate. |
| AB-HEADLESS | `( addr u budget -- actual )` | LOAD followed by bounded execution, without saving to disk. |
| AB-BUTTONS! | `( mask -- )` | Apply bits 0..5 at the current cycle. 1 means pressed. |
| AB-SEED! | `( seed -- )` | Nonzero seed for the next reset. |
| AB-REG@ / AB-REG! | `( reg -- byte )` / `( byte reg -- )` | Inspect or set R0..31. |
| AB-DATA@ / AB-DATA! | `( address -- byte )` / `( byte address -- )` | Access through the bus with I/O side effects. |
| AB-PC@ / AB-SP@ / AB-SREG@ / AB-CYCLES@ | `( -- n )` | Read state. |
| AB-FLASH! | `( byte address -- )` | Place a test ROM while stopped in headless mode and invalidate the cache. |
| AB-EEPROM@ / AB-EEPROM! | `( index -- byte )` / `( byte index -- )` | Disallow ! while busy. Set dirty. |
| AB-FRAMEBUFFER / AB-GDDRAM | `( -- addr u )` | Borrowed, read-only, 8192/1024 bytes. |
| AB-PCM-READ | `( addr capacity -- frames )` | Retrieve at most capacity samples from the headless sink. |
| AB-SNAPSHOT | `( addr capacity -- used )` | Comparison copy. Fail before writing if capacity is insufficient. |
| AB-KEY! | `( key button -- )` | Assign a Sigma key code to button 0..5. |
| AB-KEY-DEFAULTS | `( -- )` | Restore arrow keys, Z and X. |
| AB-PAINT | `( -- )` | Expand and transfer the image without SHOW. |
| AB-RUN | `( -- )` | Run the loaded machine with the UI. |
| AB-PLAY | `( addr u -- )` | HEX, eep, UI, save on normal exit and cleanup. |
| AB-SAVE-EEPROM | `( -- )` | Explicitly save to the PLAY destination. Fail if unset. |
| AB-DISPOSE | `( -- )` | Release host resources. Safe to repeat. Retain machine state. |
| AB-MAIN | `( -- )` | Handle arguments and command-line termination. |

AB-SCALE is a variable ranging from 1..16 with default 4. AB-MUTE defaults to false. Configure keys with AB-KEY! and omit configuration file parsing from the first version. One key may control several buttons. Reserve Esc and F5 for the emulator.

Snapshots use version=1 and little-endian integers. The fixed order is version u32, PC/SP u16, SREG/sleep/stop u8 (stop is 1 while stopped and 0 normally, with the specific reason as s64 in the peripheral payload), cycle u64, R 32 bytes, I/O 224 bytes, SRAM 2560 bytes, flash 32768 bytes, EEPROM 1024 bytes, GDDRAM 1024 bytes and peripheral records with tag u16/length u32/payload. Fix payload field order and widths in docs/STATE_FORMAT.md during the first comparison implementation. Preserve them throughout the same version. Unknown tags are comparison errors. Exclude host handles.

### 8.2 Window, input and exit

Use REQUIRE-GRAPHICS, `128 64 GFX-INIT`, WINDOW-SIZE multiplied by the scale, `1 WINDOW-FIT` and `FALSE WINDOW-SMOOTH`. Transfer 0 black/1 white with GFX-INDEXED and display with SHOW. Resize using integer scaling and margins while preserving source pixels. Headless mode skips GFX-INIT, SHOW and PCM-OPEN. Allow substitution of the PCM sink and injected input for the live host.

Use KEY-HELD? and K-UP/DOWN/LEFT/RIGHT. For letters, OR the upper- and lowercase states. Drain INKEY, exit on 27 and reset on F5. Release all buttons when WINDOW-FOCUSED? is false. Use TRUE WINDOW-KEEP-OPEN and WINDOW-CLOSES to detect close requests and avoid reopening with SHOW. Poll input during PCM waits too.

Use CATCH to preserve the first error. Stop and close PCM, close the window and files, and restore the environment on both success and failure. A cleanup error must never overwrite the original. A save failure during normal exit makes the run a failure. Forced termination has no cleanup guarantee.

```powershell
sigma emu/arduboy/arduboy.fs path/to/game.hex
sigma emu/arduboy/arduboy.fs -e 'ALSO ARDUBOY S" path/to/game.hex" 16000000 AB-HEADLESS . PREVIOUS BYE'
```

Consume the ROM argument with NEXT-ARG so Sigma never reads it as Forth. No arguments or an initial -e loads the library only. Ordinary startup accepts exactly 1 HEX, `.arduboy` or ZIP file. Unknown options and extra arguments are usage errors. The later saved application registers AB-MAIN with APP-ENTRY! and treats missing arguments at that entry point as a usage error. Never reuse saved host handles.

Normal completion, Esc, close and exhaustion of a headless budget give status 0. Usage, load, unsupported feature, execution, save and cleanup failures give status 1. After a single diagnostic, the command line **uses QUIT without rethrowing the original error** to avoid duplicate Sigma ERROR/BACKTRACE output. Source startup uses BYE on success. Library APIs return normally or THROW the original exception and never call QUIT/BYE.

### 8.3 Diagnostics

Use an English prefix and key=value fields. Use ? for unknown positions, uppercase hexadecimal for PC/opcode/address and decimal for cycles and line numbers. Include read/write, address, value and peripheral for I/O. Escape newlines and similar characters in filenames.

```text
ARDUBOY error phase=cpu code=-4302 file="game.hex" line=? pc=0123 bytepc=0246 opcode=FFFF cycle=12345: unsupported opcode
ARDUBOY error phase=loader code=-4301 file="game.hex" line=7 pc=? cycle=0: checksum mismatch
```

| Code | Purpose |
| --- | --- |
| -4300 | Usage/configuration |
| -4301 | HEX format, length, range or checksum |
| -4302 | Unsupported opcode or SPM |
| -4303 | Data, flash or stack bounds, undefined operand overlap |
| -4304 | Unsupported I/O, mode or command |
| -4305 | BREAK diagnostic stop |
| -4306 | eep format, conflict or recovery required |
| -4307 | Snapshot, sink or resource capacity |

Preserve the original host ior and exception. Esc and close generate no errors. Keep a ring buffer of the latest 256 cycle/pc/opcode/read-write/address/value/event records and output only on request. An unsupported feature alone gives no evidence of game corruption.

## 9. Tests

tests/run.fs loads only the library and isolates each check with CATCH. Report each failure as `FAIL name expected=... actual=...` and finish with `passed N failed M skipped K`. For failed>0 use QUIT for status 1. Open no window or audio device. Derive expected values by hand or by independent arithmetic, without reusing the decoder under test.

For each instruction compare ordinary and boundary inputs, every register position, minimum and maximum immediates, and changed and preserved bits of PC/SP/memory/cycle/SREG. For 8-bit arithmetic cover every input pair with carry and Z chaining. For unary and shift operations cover every byte with initial SREG combinations. Check ADIW/SBIW at 0000/7FFF/8000/FFFF and carry boundaries and multiplication for signs, fractional forms, C and Z. In addition to hashes, compare all register and data bytes for representative cases.

Test skips of all 32-bit forms, 16-bit skips, failed skip conditions, end of flash, invalid instructions, positive and negative branches, CALL/RET byte order, stack bounds, SEI/CLI/RETI, pending requests with I=0, simultaneous IRQs and sleep/wake. Run the same ROM under STEP and batch modes and require identical state, cycles and pin sequences.

Under tests/roms, include hand-assembled word arrays for original ROMs, a HEX writer, mnemonic/operand/cycle annotations for each word and expected values. Store low byte first and recompute checksums independently. Never download external games automatically.

PowerShell's Get-Command avr-gcc found no avr-gcc on PATH on 2026-11-28. The search did not cover every disk. Required tests must work with hand assembly. If avr-gcc becomes available, record the version and also generate ROMs from original C/assembly with `avr-gcc -mmcu=atmega32u4 -DF_CPU=16000000UL -Os ...` and `avr-objcopy -O ihex -R .eeprom ...`. If absent, skip the optional tests without installing it. Put reproducible source in emu/arduboy and outputs and logs in .work/arduboy.

| Area | Required checks |
| --- | --- |
| Timer0/1/3/4 | All supported prescalers and WGM modes, 1 cycle before and after deadlines, latches/buffers/W1C/masks, merging and priority, COM/DDR, invariance under splitting deltas and PLL ratios |
| PLL/ADC | Enable/disable, lock, seed, ADLAR, ADIF/ADIE and repeatability after reset |
| SPI/OLED | Completion at 8×divisor, SPIF clear sequence, busy/WCOL, CS/DC/reset, every command, missing arguments and wrap in each mode |
| Display | Compare all 1024 bytes and 8192 pixels with independent formulas for start/offset/remap/COM/invert/all-on/off. |
| Audio | Equal levels, opposite phases, one pin set to input, GPIO/timer switching, sample boundaries, 48000 samples per second, STEP/batch and simulated partial/full/underrun sinks |
| EEPROM | FF, enable window, busy, 3 modes, IRQ, reset, dirty, normal and abnormal exit, eep length, external changes and conflicts, failure and recovery at every save stage |
| HEX | LL, checksum, EOF, types 02/04/03/05, 7FFF boundary, overlap, whitespace, BOM, invalid digits and preservation of the ROM on failure |
| USB/GPIO/LED | Ready, endpoint, transmission limit, all 6 buttons together, pull-up/PUD/PIN toggle and active-low signals |
| Startup and diagnostics | No arguments, -e, argument consumption, 1 diagnostic, QUIT status 1, normal status 0, API THROW and repeated initialization and release |

Test windows, DPI, simultaneous key presses, focus loss, Esc/close/F5, listening, device failures and long-term pacing separately on hardware for each OS. Headless results alone cannot establish these behaviors.

Run comparisons with Rust **only after permission to execute it**. Check the actual supported arguments and use headless mode and snapshots with identical ROM, seed, eep, button cycles and deadlines. Normalize and compare CPU, RAM, GDDRAM, pins and IRQ. Account for known differences in OLED, SPI, EEPROM, Timer4, mono audio and other specifications. Agreement with Rust alone cannot establish correctness. This task did not run the Rust version.

## 10. Performance targets and task 1483

Always use **Sigma built with -Doptimize=fast**. Record the path, size, SHA256 and conditions. Exclude Debug results from acceptance decisions. This task involves no rebuilding or benchmarking. The person making the measurements must check the existing fast executable's build conditions.

Task 1483 compares fewer locals, register-specific dispatch, predecoded operands and event batching by cycle delta. Basic blocks must preserve I/O, IRQ, branch, sleep and stop boundaries. Flash writes for testing invalidate the cache. Verify state equivalence after each change before timing.

Separate 4 stages. Measure CPU alone, then with timers/IRQs, then all peripherals with display expansion and PCM sink, and finally UI and live PCM. If peripherals are incomplete during 1483, document the prototype's limitations and defer the final design decision. Repeat the procedure after replacing the prototype with the implementations from 1484–1488.

Original workloads comprise (1) arithmetic/SRAM/branches, (2) Timer0 IRQ plus 1024 SPI bytes per virtual frame and (3) Timer1/3/4 plus GPIO sound, ADC, EEPROM, buttons, USB transmission and LEDs. Exercise every peripheral. Merely including it is insufficient. Record names, licenses and conditions separately for authorized real games.

Warm up for 2 virtual seconds and time at least 10 virtual seconds, with 3 runs in separate processes. Exclude initialization, table construction and reporting from timing. Include CPU, bus, IRQ, peripherals, PCM generation and display expansion. UI timing also includes SHOW, delivery and waits. Report outer wall time using System.Diagnostics.Stopwatch in PowerShell. If UTIME jumps, record why the run was excluded and repeat it. Avoid selecting only favorable runs.

For all 3 runs record cycles/s, instructions/s, wall seconds, fraction of 16 MHz, ratio of virtual to real time, maximum and 95th percentile frame processing times, frames displayed, PCM samples generated and delivered, increase in underruns, peak queue depth and maximum input poll interval. The existing benchmark result of 32.04% includes a small hook only and cannot stand for all peripherals.

Real-time acceptance requires all 3 runs of the target ROM to sustain at least 16000000 cycles/s without waits, a virtual-to-real time ratio of 0.99–1.01 over 60 real seconds with UI enabled, no lost AVR time, 0 additional underruns after warm-up and input/exit polling at most 50 ms apart. The display is capped at 60 Hz. The game itself need not achieve 60 FPS. Include both display and sound in acceptance tests.

If the target is missed, record the required speedup (16000000 divided by measured cycles per second) and bottlenecks. Treat the result as a slower Forth implementation. Keep native cores and native APIs out of Sigma itself (chapter 1). Omitting peripherals cannot yield a pass.

## 11. Licensing and limits of validation

Choose MIT for the Rust port. Preserve the original copyright and full license text in LICENSE-MIT-RUST.txt. At the top of translated or modified sources, identify the original file, MIT license and modifications. In CREDITS.md record the original project, source location, retrieval date, SHA256 of each source file, port destination and changes. This identifies the original revision even without Git.

Provide both notices alongside this specification because it also consulted the reference for opcodes, wiring and registers. Check dependency crates, game ROMs and Arduboy2 code individually on incorporation. They may have different terms.

This task covered reading and documentation consistency only. Verification of CPU conformance, timers, USB startup, display, audio, saving and speed came later. Test Timer4/PWM boundaries against the primary reference tables during implementation. Resolve technical questions by collecting evidence and document the reasons for any corrections to this specification. The user must decide the approach if measured performance falls short. No such shortfall had been established at the time of this specification.

## 12. Design choices

The following choices supply values and procedures left open by the approved policy.

| ID | Choice and rationale |
| --- | --- |
| S01 | Use the ARDUBOY vocabulary and AB-/AB@ prefixes to avoid overriding common names from other libraries. |
| S02 | Use 32768 bytes of flash and a word-based PC to distinguish units in HEX, LPM and instruction fetch. |
| S03 | Use 2816 bytes of data and aliases for SREG/SP to enforce constraints missed by the prototype's flat RAM. |
| S04 | Reset deterministically while preserving flash, EEPROM and settings for repeatable tests and F5 behavior. |
| S05 | Stop on unsupported or out-of-range operations to avoid hiding errors behind no-ops. |
| S06 | Make WDR a no-op, reject SPM and diagnose BREAK to identify the limits of support. |
| S07 | Merge IRQ flags by bit and prioritize by vector to retain events that occur while disabled. |
| S08 | Perform I/O at instruction start and accept IRQs at completion. Fix simultaneous event ordering to avoid differences between batch sizes. |
| S09 | Accumulate the remainder of division by 60 to avoid long-term drift. |
| S10 | Preserve virtual cycles and use a fixed 48 kHz to separate slower execution from pitch changes. |
| S11 | Specify timer WGM modes and unsupported bits to identify exactly what works. |
| S12 | Use instant PLL lock and a fixed ratio, immediate ADC completion and a configurable seed for reproducible approximations. |
| S13 | Complete SPI after 8×divisor cycles to test polling, IRQ and delivery at the same instant. |
| S14 | Give EEPROM an enable window and fixed busy time to preserve waits and completion timing. |
| S15 | Separate OLED RAM from display transformations to test inversion, orientation and addressing. |
| S16 | Integrate the pin difference into mono PCM to share one path for GPIO and PWM. |
| S17 | Read floating inputs as 0 and output PINs as effective levels for deterministic tests. |
| S18 | Use public words for key remapping to support configuration without another parser. |
| S19 | Use 1024-byte eep files, one process, external change detection and tmp/bak to handle conflicts and save failures within the public API. |
| S20 | Avoid disk EEPROM access in headless mode to protect user data during tests. |
| S21 | Approximate USB ready, record transmitted bytes and retain LED state only. Real USB operation and brightness are outside the scope. |
| S22 | Use QUIT after CLI diagnostics and THROW in the API to follow LOGO's exit rules. |
| S23 | Validate HEX strictly and stage data temporarily to prevent partial execution of corrupt ROMs. |
| S24 | Require hand-assembled ROMs for independent expected values without requiring avr-gcc installation. |
| S25 | Use fast builds, all peripherals, all runs and 60 seconds with the UI to distinguish CPU speed from actual play. |
| S26 | Use versioned snapshot copies for comparison independently of save states. |
| S27 | Supply the full MIT text and source hashes to document and trace the ported portions. |
