# Arduboy emulator study

English · [日本語](STUDY.ja.md) · [Index](../README.md)

Created 2026-11-28 for tque 1481. This study and speed prototype inform the specification. Implementation of the emulator itself is separate. The style and structure follow `docs/design/LOGO_TURTLE_STUDY.md`. Chapter 5 groups decisions for numbered replies. Recommendations are Roku's proposals, subject to the user's decision.

## 1. Assumptions and scope

- Under the 2026-11-19 decision, the emulator belongs in external Forth scripts like `emu/chip8` and `emu/logo`, outside Sigma itself.
- The target has an ATmega32u4, 16 MHz clock, 32 KiB program flash, 2.5 KiB SRAM, 1 KiB EEPROM, 128×64 SSD1306, 4 directional buttons and A/B. Gamebuino, ATmega328P and PCD8544 are excluded.
- We inspected the user's Rust version at `D:/home/source/rust/arduboy-emu` read-only. `crates/core/Cargo.toml` specifies version 0.8.1 and license `MIT OR Apache-2.0`. We did not run it.
- The initial study involved no Sigma rebuilds, Git operations or web retrieval. This revision incorporates Claude's new measurement logs for an optimized build and the user's report. Roku did no rebuilds, measurements, Git operations or web retrieval for this revision. Independent hardware checks against primary sources were pending at this point (the specification later checked datasheets). Hardware descriptions below rely on the designated Rust source. Its “cycle-accurate” description alone cannot establish hardware compatibility.
- `tque show 1481` encountered access denied creating a lock in the storage location. We could not recheck the title, description or parent/child relationships. The task number and scope follow the current request.

## 2. Scope identified in the Rust version

### 2.1 CPU instructions

Sources are `Instruction` and `decode` in `crates/core/src/opcodes.rs` and `execute_inst` in `cpu.rs`. We had not disassembled ROMs at this stage, so the minimum set needed by each game was still open (later checked). The table proposes initial CPU coverage. Chapter 4 separately describes the prototype subset.

| Category | Candidates with decode and execute branches in Rust |
|---|---|
| Arithmetic | ADD, ADC, SUB, SUBI, SBC, SBCI, ADIW, SBIW, INC, DEC, NEG |
| Logic | AND, ANDI, OR, ORI, EOR, COM |
| Comparison | CP, CPC, CPI, CPSE |
| Multiplication | MUL, MULS, MULSU, FMUL, FMULS, FMULSU |
| Transfers | MOV, MOVW, LDI, LDS, STS, PUSH, POP, IN, OUT |
| Indirect SRAM | LD/ST via X, Y or Z, unchanged, post-increment or pre-decrement, LDD/STD with Y/Z displacement |
| Program reads | LPM (R0, Rd, Rd with Z post-increment) |
| Shifts and bits | LSR, ASR, ROR, SWAP, BST, BLD, SBI, CBI |
| Branches and calls | RJMP, RCALL, RET, RETI, JMP, CALL, IJMP, ICALL, BRBS, BRBC, SBRC, SBRS, SBIC, SBIS |
| Status | BSET/BCLR for all 8 bits (SEC/CLC, SEZ/CLZ, SEN/CLN, SEV/CLV, SES/CLS, SEH/CLH, SET/CLT, SEI/CLI) |
| Other | NOP, SLEEP, WDR, BREAK, SPM (see below) |

Treat conditional names such as BREQ/BRNE as aliases for BRBS/BRBC, LSL for ADD Rd,Rd, ROL for ADC Rd,Rd, CLR for EOR Rd,Rd, TST for AND Rd,Rd and SER for LDI Rd,255. They require no separate handlers.

Rust also implements 3 forms of ELPM and EIJMP/EICALL. We propose omitting them initially for the 32 KiB 32u4 and checking the target device instruction table during CPU design. Even in Rust, SPM is a 1-cycle no-op, WDR a no-op, BREAK a debugger stop request and unknown instructions a 1-cycle operation with conditional diagnostics. These do not count as full implementations. We recommend loading games directly without a bootloader, excluding self-programming and watchdog behavior initially, and stopping with PC and opcode on unknown instructions.

PC addresses words, while LPM addresses bytes. JMP/CALL/LDS/STS occupy 2 words, so skips must inspect the next instruction length. SREG holds I/T/H/S/V/N/Z/C. Update only the bits defined by each instruction. SBC/SBCI/CPC chain Z with its previous value. Test PC saving on interrupt, clearing I, RETI and interrupt acceptance immediately after SEI separately.

### 2.2 Cycles, timers, PLL and ADC

| Item | Reference behavior and proposed design |
|---|---|
| CPU time | `cpu.rs` returns instruction cycles, distinguishing taken and untaken branches and skip lengths. Maintain a 64-bit cumulative AVR cycle count independent of elapsed host time |
| Timer0 | `peripherals/timer8.rs` covers 8-bit counting, prescaling, compare matches, overflow and interrupts. Include it from the start for Arduino millis/micros/delay |
| Timer1/3 | `peripherals/timer16.rs` covers 16-bit counting, WGM, compare values, prescaling, overflow/compare IRQs and output compare. Include it from the start for audio and game timing |
| Timer4 | `peripherals/timer4.rs` handles the high-speed timer's distinct registers and clock. Duplicating Timer0 is insufficient. Include Timer4 initially and state mode coverage at each stage |
| PLL | `peripherals/pll.rs` sets PLOCK immediately on write in Rust, omitting oscillator settling time. Initially use a functional approximation that releases wait loops. Handle Timer4's PLL-derived clock ratio separately |
| ADC | `peripherals/adc.rs` approximates conversion in Rust with xorshift values and immediate completion on start. Provide selectable fixed-seed pseudorandom values and completion state for initRandomSeed. Hardware analog noise and conversion timing may differ |

We recommend preserving instruction cycle counts, advancing in batches to the next peripheral event and accepting interrupts on instruction boundaries. Avoid invoking Forth timer words on every 16 MHz clock. Synchronize time just before I/O, and define priority for simultaneous events. Initial acceptance excludes precise intra-instruction bus phases, oscillator behavior and analog fidelity. Hypothesis: event-based advancement could cost less than computing every timer per instruction. Savings remain unmeasured.

### 2.3 SSD1306 and SPI

We consulted `display.rs`, `peripherals/spi.rs`, SPDR handling in `lib.rs` and `flush_spi`. Receive SPI transfers and interpret CS, DC and reset GPIO lines to distinguish commands from data. AVR SPI completion flags and polling are also essential. Reading a screen buffer from SRAM alone is insufficient.

Initial command candidates in hexadecimal include 20 (addressing mode), 21 (column range), 22 (page range), 00–1F (column), B0–B7 (page), 40–7F (start line), 81 (contrast), 8D (charge pump), A0/A1 (segment remap), A4/A5 (RAM/all-on), A6/A7 (normal/inverse), A8 (multiplex), AE/AF (off/on), C0/C8 (scan direction), D3/D5/D9/DA/DB (offset/clock/precharge/COM/VCOMH) and E3 (NOP). Consider scroll commands 26–2F separately.

Rust stores state for 21/22, 81, AE/AF and A6/A7 and skips a 1-byte argument for 20/A8/D3/D5/D9/DA/DB/8D. Commands 00–1F, 40–7F, A0/A1, A4/A5 and C0/C8 leave state unchanged. Data always advances by column then page. This limits Rust as a reference for addressing modes and rotation. We propose keeping 1024 bytes of GDDRAM as authoritative in Sigma and expanding it into 128×64 color indices at presentation. Log unsupported commands and avoid interpreting their arguments as opcodes.

### 2.4 EEPROM, audio, input and extensions

| Item | References and candidates |
|---|---|
| EEPROM | `memory.rs`, `peripherals/eeprom.rs` and `lib.rs`. Model 1 KiB, EEAR/EEDR/EECR, read/write controls and write enable timing. Use a per-game `.eep` file, FF if missing and an error on wrong length. Design dirty tracking, explicit saves, normal exit saves, concurrent launches using the same file and write failures. Keep game saves separate from SAVESYS |
| Audio | `lib.rs` documentation and GPIO handling cover Timer3 CTC, Timer1 CTC and direct PC6/PB5 toggling. Also test Timer4 through timer and GPIO output paths. A notes-only API loses high-speed GPIO and PWM. Integrate AVR-timestamped pin changes into PCM samples for Sigma's PCM stream. Use the difference between Arduboy's 2 pins for mono. Rust's separate left/right outputs are specific to that reference implementation and differ from the physical speaker arrangement |
| Buttons | `lib.rs::set_button` uses active-low Up PF7, Down PF4, Left PF5, Right PF6, A=PE6 and B=PB4. Combine DDRx/PORTx/PINx, pull-ups and output state. We recommend remappable host arrows and Z/X, Esc to quit and F5 to reset |
| FX | `peripherals/fx_flash.rs` covers W25Q128, 16 MiB, PD1 CS, 03/0B read, 9F ID, AB wake, 05 status, B9 sleep, 06/04 write enable/disable, 02 page program and 20 sector erase. Defer until non-FX games pass acceptance. Define data and save regions, addresses, persistence and SPI device selection alongside OLED |
| USB serial | `lib.rs` includes USB registers and a transmit buffer. Initially omit USB device connection to a host and provide only the minimal state to release startup waits plus a transmit log. Exclude actual USB enumeration, programmers and bootloaders. Investigate remaining waits with PC/I/O logs |
| LED | `lib.rs` derives LED state from GPIO. Initially keep state in snapshots and defer RGB presentation in the UI. Test PWM brightness integration separately |

### 2.5 File formats

Treat `.hex` as Intel HEX. Check record lengths, checksums, EOF, address extension, the 32 KiB boundary, overlaps and gaps. Compare with Rust's `hex.rs`. Optional ELF/DWARF support can wait.

`.arduboy` is a ZIP archive. `arduboy_file.rs` handles stored/deflate entries to retrieve info.json, hex and FX bin/save. We found no public ZIP extraction words in Sigma's `docs/word-reference/WORD_REFERENCE.md`. The inflate code in `src` belongs to internal PNG decoding in `graphics_decode.zig` and does not establish ZIP access from Forth.

We recommend initially accepting extracted hex only, with users extracting ZIP files first. Alternatives include a separate external conversion script or ZIP/deflate in Forth. Stored-only support cannot read ordinary compressed arduboy archives and would be incomplete. Future archive support needs size limits, CRC checks, entry selection, path containment, multiple-game handling and info.json references.

## 3. Existing Sigma features and gaps

| Area | Existing features and examples | Work for Arduboy |
|---|---|---|
| Rendering | `REQUIRE-GRAPHICS`, GFX-INIT, GFX-INDEXED, SHOW and WINDOW-SIZE. `emu/chip8/chip8.fs::CH8-PAINT` transfers an indexed screen in one operation | GDDRAM, command state, expansion to 128×64 and integer scaling |
| Pixel transfer 1000/1001 | `GFX-RGB ( addr w h stride x y key -- )` uses 4-byte pixels. Existing GFX-INDEXED suffices for monochrome. The 1001 background prototype used a table to expand 8 pixels together | Transpose vertical 8-bit SSD1306 groups into row order. The NES-style tile processing in 1001 is unnecessary here |
| Audio 998/999 | REQUIRE-AUDIO, PCM-OPEN/WRITE/QUEUED/WAIT/STOP/CLOSE/UNDERRUNS. CHIP-8 sends 48 kHz mono PCM | Sample AVR pin outputs, control volume, advance time during silence and handle partial writes, interruption, resumption and cleanup on exit. Existing PSGs cannot replace AVR behavior |
| Input 997 | KEY-HELD?, INKEY and K-UP etc. Physical input uses SCAN-INPUT?, SCAN-SUPPORTED?, SCAN-HELD?, KEY-EVENT and KEY-RESYNC. Check backend support separately | Combine 6 buttons into GPIO, configure mappings and release on focus loss. KEY-HELD? as in CHIP-8 may initially suffice |
| Files | OPEN-FILE, READ-FILE, WRITE-FILE, CLOSE-FILE and NEXT-ARG. The CHIP-8 README/spec consumes ROM arguments using NEXT-ARG and separates headless and UI paths | Hex parser, EEPROM files, diagnostics and optional ZIP layer |
| Time and execution | UTIME, MS, EXECUTE, CREATE/ALLOT and byte/cell access. CHIP-8 uses a 16667µs tick and resynchronizes when late | AVR instruction decode, bus, IRQ, virtual cycles and real-time synchronization. Preserve all internal AVR cycles when behind |
| Saved applications | SAVESYS, APP-ENTRY! and `docs/development/SAVED_APPLICATION_STARTUP_IMPLEMENTATION.md` | Recreate graphics and audio handles and reacquire ALLOCATE regions on startup. Separate dictionary saves from EEPROM and machine state saves |

Sources were `docs/word-reference/WORD_REFERENCE.md`, tasks 997–1001 and the saved application section in `docs/plans/EMULATOR_CORE_PLAN.md`, `emu/chip8/chip8.fs` and `README.ja.md`. Earlier planning paragraphs predate implementation, so we prioritized appended implementation records and public words. We confirmed feature availability without testing graphics, audio or input on hardware with the current binary.

## 4. Speed prototype and measurements

### 4.1 Budget and prototype scope

At 16 MHz, execution requires 16,000,000 AVR cycles per second, or about 266,667 per 60 Hz frame. Instructions and cycles differ. Our prototype executes 34 instructions in 47 cycles per iteration, averaging about 1.382 cycles per instruction. Real time for this mix requires about 11.57 million instructions per second.

`bench/avr-bench.fs` builds a 65536-entry execution token table at startup. With 8-byte cells it occupies 512 KiB and dispatches directly from each 16-bit ROM opcode to its handler. At runtime, fetch the opcode at PC and extract register numbers and immediates. The second approach runs the same mask checks per instruction without a table. Timing excludes table construction.

The implemented set is NOP, LDI, MOV, ADD, ADC, SUB, SUBI, CP, CPI, AND, OR, EOR, INC, DEC, LSR, ROR, BRBS/BRBC (all SREG bits including BREQ/BRNE), RJMP, RCALL, RET, LD/ST X+, LDS/STS, IN/OUT and PUSH/POP. It handles SREG updates and preservation of unaffected bits for arithmetic, logic and shifts, 1/2-cycle branches, 2-word LDS/STS and AVR stack byte order. Unknown instructions raise THROW.

The hand-assembled loop mixes immediate operands, arithmetic, comparisons, logic, shifts, SRAM transfers, I/O, stack operations, taken BREQ, RCALL/RET and RJMP. Each iteration resets initial values. The run covers 100,000 iterations, 3,400,000 instructions and 4,700,000 cycles. The mix does not represent the frequency of all supported instructions. We took no real-game speed measurements at this stage.

The timer hook adds each instruction's cycles, wraps at 256 and increments an overflow count. It excludes the 4 timers, prescalers, WGM and IRQ delivery. Memory is a flat 64 KiB array with special handling only for SREG IN/OUT. SP I/O aliases, SPI, EEPROM, display, PCM, input and actual 32u4 bus constraints are absent. These results cannot guarantee full emulator performance.

### 4.2 Correctness checks

`bench/avr-check.fs` performs the following checks. Independent Python helpers in `.work/arduboy/oracle-addsub.py` and `oracle-unary.py` derive expected hashes from signed arithmetic, carry and half-borrow calculations without executing the Rust reference.

- ADD/ADC/SUB family flags. For 262,144 cases covering all 8-bit input pairs and carry, we compared a 32-bit rolling hash of Forth results including I/T preservation.
- INC/DEC/LSR/ROR. We compared flag sequence hashes for 262,144 cases covering every input and initial SREG. Independent comparison of all result registers was pending at this point (later completed by exhaustive `test-cpu.fs` tests), separate from loop result checks.
- BRBS/BRBC. For 4,096 cases covering all SREG values × 8 bits × 2 conditions we directly checked negative offsets, PC and cycles for taken and untaken branches.
- After 1 loop iteration we also compared all 32 registers and the 64 KiB data array byte by byte with an independent expected image and directly verified SREG=2 and 47 cycles. All matched.
- After 1 iteration and each measured run we checked R16/R20/R21/R22/R23=160, SRAM[512]/[768]=160, SP=2815, PC=0 and data stack depth 0. With the hook we also verified overflow×256+remainder=cumulative cycles. Output showed 34 instructions and 47 cycles per iteration.

Hash comparisons can collide and cannot replace conformance testing for all instructions and operands. Future CPU tests should cover every MOV, logic and transfer boundary, positive-offset branches, stack limits and interrupts. Raw logs are in `.work/arduboy/correctness.txt`.

### 4.3 Measurement conditions and full results

The main results use `.work/arduboy/fast/bin/sigma.exe` built with `zig build -Doptimize=fast --prefix .work/arduboy/fast`. `scripts/build-release.ps1` also specifies `-Doptimize=fast`. Claude built and measured the approximately 2.6 MB executable on 2026-11-28 using source reported identical to HEAD `1476448` without local changes. We did not recheck source identity with Git for this revision.

We inspected raw logs for 3 runs per condition. Forth UTIME (epoch µs, low cell) brackets only the execution loop, excluding initialization, table construction, verification and output. The clock is nonmonotonic and may reflect time corrections. We could not isolate interference from other host applications.

- Mode 0 uses table dispatch without the hook.
- Mode 1 uses table dispatch with a timer hook on every instruction.
- Mode 2 dispatches by checking masks in sequence without the hook.

For reproduction run PowerShell from the repository root and always use a `-Doptimize=fast` executable. The commands build it, recheck correctness and measure each mode 3 times in separate processes. This revision checked existing logs without rerunning the commands.

```powershell
zig build -Doptimize=fast --prefix .work/arduboy/fast
./.work/arduboy/fast/bin/sigma.exe emu/arduboy/bench/avr-check.fs
foreach ($run in 1..3) {
    foreach ($mode in 0..2) {
        ./.work/arduboy/fast/bin/sigma.exe emu/arduboy/bench/avr-bench.fs -e "$mode AB-MEASURE BYE" | Tee-Object -FilePath ".work/arduboy/fast-run-$run-mode-$mode.txt"
    }
}
```

| Condition | Run | µs | Instructions/s | Cycles/s | Share of 16 MHz |
|---|---:|---:|---:|---:|---:|
| Table, no hook | 1 | 832,351 | 4,084,815 | 5,646,656 | 35.29% |
| Table, hook | 1 | 918,839 | 3,700,321 | 5,115,150 | 31.97% |
| Mask checks, no hook | 1 | 1,352,828 | 2,513,253 | 3,474,203 | 21.71% |
| Table, no hook | 2 | 828,009 | 4,106,235 | 5,676,266 | 35.48% |
| Table, hook | 2 | 916,926 | 3,708,041 | 5,125,822 | 32.04% |
| Mask checks, no hook | 2 | 1,377,811 | 2,467,682 | 3,411,208 | 21.32% |
| Table, no hook | 3 | 830,359 | 4,094,614 | 5,660,202 | 35.38% |
| Table, hook | 3 | 905,832 | 3,753,455 | 5,188,600 | 32.43% |
| Mask checks, no hook | 3 | 1,331,562 | 2,553,392 | 3,529,689 | 22.06% |

All 9 runs reported validation=PASS and depth=0. Median cycles/s in order were 5,660,202, 5,125,822 and 3,474,203. The hook-enabled median reaches about 32.04% of 16 MHz, requiring 16,000,000 / 5,125,822 ≈ **3.12×** speedup before adding display, audio or full timers.

Median table dispatch was about 1.63× faster than mask checks. Adding the hook cut table throughput by about 9.4%. Even omitting the entire lightweight hook achieves only 35.38%, short of real time. See raw logs `.work/arduboy/fast-run-1-mode-0.txt` through `fast-run-3-mode-2.txt`. We show every run without averaging.

The earlier measurement used a Debug build of `zig-out/bin/sigma.exe` (15,864,320 bytes, accompanied by sigma.pdb). Its hook-enabled median of 519,625 cycles/s was about 3.25%, requiring roughly 30.8× speedup. Claude identified it from sigma.pdb and the size difference from the optimized build. We retain this figure only for historical context and exclude it from design decisions.


### 4.4 Options and recommendation

| Approach | Advantages | Constraints and assessment |
|---|---|---|
| (a) Forth only, accept slower than real time | Preserves the external script policy of 2026-11-19. Useful for studying and comparing instructions and peripherals | Disclose slower execution. Decide how to handle virtual time and pitch |
| (b) Optimize Forth | Reduce repeated work with fewer locals in hot words, register-specific dispatch, predecoded operands, basic blocks and timer updates using cycle deltas | Hypothesis: small reductions could accumulate. Individual speedups remain unmeasured and there is no evidence yet of a combined 3.12× or more. Self-programming would require decode cache invalidation |
| (c) Add a native AVR core to Sigma's Zig implementation | Batch many fine-grained Forth operations | Requires a user decision to change the external script policy. Outside this study's implementation scope. Native performance remains unmeasured and 16 MHz is uncertain |

We recommend evaluating (b) first. The optimized build revises the required speedup from about 30.8× in Debug to 3.12×. This makes optimization within the external Forth policy worth measuring. Real-time play in pure Forth remains unproven.

Hypothesis: SPI/OLED, actual Timer0/1/3/4, interrupts, audio generation and presentation will increase host time per AVR cycle. The cost depends on game I/O frequency, timer modes and audio methods. We lack measurements for a percentage. Assuming a 25–100% time increase over mode 1 for planning yields about 25.6–16.0% of target and required speedups of about 3.9–6.2×. This sensitivity example sets no forecast bounds. Higher overhead remains possible.

Hypothesis: fewer locals in hot words could reduce variable traffic, and register-specific handlers could reduce per-instruction operand extraction. The 1.63× table dispatch gain already contributes to the main results and cannot count twice. Batching timers to the next event with cycle deltas could limit peripheral overhead while preserving I/O and IRQ acceptance boundaries. Such local savings differ in scope from native execution of all Forth instructions and memory accesses.

First measure CPU improvements while matching state and cycles against the reference prototype. Then measure representative ROMs with full timers, IRQs, SPI/OLED and audio. If still short, choose (a) when slow operation is acceptable or consider (c) when real time is essential. Hypothesis: grouping CPU, bus and event advancement in a native core could reduce Forth call costs broadly, but native speed remains unmeasured and real time uncertain.

The precedent in `docs/design/SNES_DSP_NATIVE_DESIGN.md` kept state, queues and APIs in Forth, extracted only a synchronous bounded native kernel and compared all state against reference Forth. AVR could use a similar split, though Forth callbacks on arbitrary I/O might hurt speed (hypothesis). Whether to include the bus and event advancement alongside the CPU needs separate design. Define borrowed buffers, state commit, interruption, SAVESYS ABI and builds without the feature while keeping host pointers private.

## 5. Decisions

Each row lists options, a recommendation and the rationale. A reply can use numbers such as “1-1 ②, 2-1 ①”.

| ID | Item | Options | Recommendation and rationale |
|---|---|---|---|
| 1-1 | Speed and implementation | ① Forth only, accept lower speed ② Further Forth optimization study ③ Change policy and consider a native core | ②. With the optimized build at about 32.04% and a required gain of about 3.12×, measure further external Forth improvements. Real-time play with all peripherals remains unproven. If short, consider ① if slower operation is acceptable or ③ if real time is essential |
| 1-2 | Initial hardware and CPU coverage | ① 32u4 and ordinary game instructions in 2.1 ② Include FX and other AVRs immediately | ①. Testing 32u4 peripherals alone requires considerable work |
| 1-3 | Unsupported instructions and peripheral accesses | ① Diagnose and stop ② Warn and continue ③ Silently ignore | ①. Makes startup failures and incorrect behavior traceable. Declare known approximations individually |
| 2-1 | Cycle accuracy | ① Instruction cycles and event boundaries ② Detailed clock-by-clock emulation ③ Frame-level approximation | ①. Preserve timer and audio timing without per-clock processing |
| 2-2 | Timers | ① Test 0/1/3/4 in stages ② Start with 0 only | ①. Audio and delays may use timers beyond Timer0 |
| 2-3 | PLL/ADC | ① Functional lock/conversion completion with selectable fixed seed ② Reproduce settling and conversion times | ①. Prioritize startup and repeatable random seeds |
| 3-1 | OLED | ① Basic addressing, inversion, orientation and on/off ② Skip as in Rust ③ Include scrolling immediately | ①. Avoid relying on games tolerating missing command semantics. Defer scrolling |
| 3-2 | Audio | ① Mono PCM from pin difference ② Stereo by pin as in Rust ③ Initially silent | ①. Use a common timeline for GPIO toggles and timer outputs, matching differential drive of 1 speaker |
| 3-3 | Buttons | ① Remappable arrows and Z/X ② Fixed mapping ③ Require a gamepad from the start | ①. Existing input covers 6 buttons. Allow gamepad support later |
| 4-1 | EEPROM saves | ① Per-game eep, explicit and normal exit saves ② 1 shared file ③ No saves | ①. Prevent games overwriting one another and preserve state across ordinary restarts. Define filename collisions and concurrent launches in detailed design |
| 4-2 | FX flash | ① Initially excluded ② Read only ③ Include save/erase immediately | ①. Keep 16 MiB storage, SPI selection and separate persistence outside initial acceptance |
| 4-3 | Input formats | ① Extracted hex ② Also supply external conversion ③ Forth ZIP/deflate | ①. No public ZIP words exist in the surveyed interface. Separate compression from CPU evaluation |
| 4-4 | USB serial | ① Minimal startup state and transmit log ② Full USB ③ Exclude entirely | ①. Handle game waits and diagnostics without requiring host USB connections |
| 4-5 | LED | ① Start with state and snapshots only ② Include RGB UI/PWM immediately ③ Ignore | ①. Preserve CPU-visible state while deferring UI |
| 5-1 | Comparative testing | ① Custom tests and Rust headless comparison after permission ② Custom tests only | ①. Independent implementation comparisons can expose wiring and timing errors. Obtain separate permission to run Rust |
| 5-2 | Launch and distribution | ① Start with external fs, later SAVESYS ② Distribute a saved executable immediately | ①. Avoid extra saved-image compatibility and distribution work while specifications change frequently |

## 6. Test plan

1. Build a CPU execution word without opening a window or audio output. Check each instruction's registers, SREG, PC, SP, memory effects and cycles. Cover all operands, carry chains, 32-bit instruction skips, positive and negative branches, stack limits, interrupt acceptance and RETI.
2. Use custom ROMs to test Timer0/1/3/4 prescaling, WGM, overflow/compare, IRQ priority, PLL waits, ADC completion, EEPROM enable windows, SPI completion and CS/DC separately. Derive expectations independently of the reference implementation where possible.
3. Check SSD1306 command streams, 1024-byte GDDRAM and 8192 expanded pixels. Isolate mismatches due to behavior omitted by Rust as reference specification differences. Identical snapshots cannot establish interrupt or audio correctness.
4. After user permission run Rust `--headless --frames N --snapshot F` with the same ROM, seed, initial EEPROM and button timings. Compare screens, CPU state and I/O events. According to the README, snapshot outputs the display at the specified frame. Decide how to normalize formats after inspecting actual output. We did not run this command for the study.
5. Choose authorized custom or redistributable game ROMs and record licenses. Obtain prior permission for network retrieval as well. Record working games and unsupported accesses.
6. Use a silent PCM sink to test cycle-to-sample conversion, pin differences, partial writes, full queues, underruns and stop/resume. Then check actual input, display and audio with the user. Separate hardware results for Windows, Linux and Mac. Finally, measure CPU, all peripherals, display and audio together using selected games.

## 7. Licensing and reuse

The Rust `LICENSE-MIT` states `Copyright (c) 2025 arduboy-emu contributors`. `Cargo.toml` offers MIT or Apache-2.0. Under MIT, translation, porting, modification and distribution are permitted with the copyright notice and complete permission text accompanying substantial incorporated portions. Under Apache-2.0, check license inclusion, modification notices and retention of applicable NOTICE text. Preserve distribution notices even when the user is the author.

Candidates for reuse include opcode masks, CPU and peripheral state transitions and tests. We propose recording incorporated files, source versions, selected licenses and changes in a notice under `emu/arduboy/`. Dependencies such as miniz_oxide and serde and game ROMs carry separate rights. Do not assume the Rust project's license covers them all. The benchmark is an original Forth prototype. It copies no Rust source text, dependency libraries or game ROMs. We consulted the Rust sources above to check instruction categories and behavior.

## 8. Proposed work breakdown after decisions

| Order | Work | Completion criterion |
|---|---|---|
| 1 | Record chapter 5 answers. Design CPU, peripheral, loader and UI responsibilities and state formats | Establish initial coverage, accuracy, speed targets and exclusions |
| 2 | For 1-1 ②, prototype reducing hot-word locals, register-specific dispatch and event batching by cycle delta, then measure all peripherals together. For ③, design native boundaries and assess a bounded kernel separately | Decide using state agreement with reference Forth and approved measurements. If short, drop real time as a requirement or reconsider the approach |
| 3 | CPU, bus, hex loader and headless runner | Pass tests for agreed section 2.1 instructions, SREG, stack, skips and exceptions |
| 4 | Timer0/1/3/4, IRQ, PLL, ADC, SPI and EEPROM | Pass custom ROM cycle/state/IRQ tests and save failure tests |
| 5 | SSD1306, GPIO input and PCM conversion | Pass headless display and waveform tests |
| 6 | Rust comparison after permission and game compatibility testing | Analyze discrepancies and retain evidence for declared target games |
| 7 | UI, settings, EEPROM saves, SAVESYS startup and per-OS acceptance | Check display, controls, listening tests, stop/resume and overall speed |
| 8 | Decide on additions such as FX, arduboy ZIP and LED display. Write user documentation in Japanese and English | Manage separately from initial acceptance |

This is a proposed registration plan. We made no tque additions or completion updates. README.md/README.ja.md and the emulator itself are outside this study's deliverables.

## Addendum. Final approach (2026-11-28)

At the user's direction we removed the option of putting a CPU core in Sigma (section 4.4(c), chapter 5 item 1-1 ③). It conflicts with the 2026-11-19 decision to implement emulators as external Forth scripts. Build the emulator entirely in Forth and accept slower operation than hardware if it falls short of real time. We retain the study text as a historical record.
