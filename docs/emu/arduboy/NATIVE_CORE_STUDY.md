# Evaluating an Arduboy CPU core inside Sigma

English · [日本語](NATIVE_CORE_STUDY.ja.md) · [Index](../README.md)

Created 2026-12-13. The user (Lemon) is considering revising the emulator policy. This study supplies background for that review. The user has yet to decide. We produced no implementation or prototype and took no new speed measurements. All numbers come from existing documents.

## 1. Decisions under review

| Date | Decision | Record |
|---|---|---|
| 2026-11-19 | Keep emulators in external Forth scripts outside Sigma itself | Referenced in the LOGO (line 1086) and Arduboy (line 1107) sections of `docs/design/DECISIONS.md`. We found no record of the original rationale. Further checking waived by the user on 2027-01-01 |
| 2026-11-28 | Reject an Arduboy CPU core in Sigma because it conflicts with the above decision. If execution falls short of real time, preserve virtual time and accept slower operation than hardware | `docs/design/DECISIONS.md` line 1107 and the addendum to `SPEED-1483.md` |

The review can take 2 forms. Change the 2026-11-19 decision itself, or retain it with an exception only for the Arduboy CPU. The second option has narrower impact.

## 2. Why Arduboy runs slowly

### 2.1 Current speed

The speed section in `README.ja.md` reports the following figures relative to hardware at 100%.

| Computer | Games | Speed |
|---|---|---|
| Core i7-8700K, Linux | 20 regular games, headless | 22–106% |
| Core i7-8700K, Linux | 1943 and Bangi, window and audio | 66%, 83% |
| Core i7-8700K, Linux | 2 FX games, headless | 20%, 24% |
| Ryzen 7 7700, Windows | 1943 and Bangi, headless | 129%, 145% |
| Apple M5, macOS | 1943, headless | 176% |

### 2.2 Causes

1. Forth words interpret AVR instructions one at a time. For each instruction the VM decodes it, computes flags (H, S, V, N, Z, C), adds cycles and checks interrupts. The prototype in `SPEED-1483.md` achieved about 25–31% of 16 MHz with only CPU, timers and interrupts.
2. Forth also runs timers, SPI, the display (SSD1306), audio and interrupts. Opening the window and playing audio reduces speed.
3. `fast.fs` (1745) translates frequent instruction sequences into Forth words. It covers sequences accessing only registers, SRAM and flash (up to 32 instructions, 25 cycles). It excludes places where events, interrupts or budget exhaustion could fall within a sequence. Speed for 1943 rose from 31% to 67% on i7 and from 54% to 129% on Ryzen (`docs/development/HANDOFF.md`). Games with frequent peripheral accesses or interrupts may benefit less (hypothesis, no per-game breakdown measured).
4. FX games may run especially slowly because they read external flash 1 byte at a time over SPI (hypothesis, no profile taken).
5. Speed depends heavily on the computer and Sigma build. Execution is very slow without `zig build -Doptimize=ReleaseFast`.

### 2.3 Comparison with NES

NES also interprets one instruction at a time in Forth but has time to spare. According to `docs/development/HANDOFF.md` (1768, 1775), on i7 ordinary scenes take 19% of the 16.6 ms frame budget and the music example takes 23%.

| Item | NES | Arduboy |
|---|---|---|
| CPU clock | About 1.79 MHz (commonly cited value, source code not checked) | 16 MHz (`host.fs` line 90 counts `16000000 / 60` cycles per frame) |
| Cycles per instruction | 2–7 | About 1.4 on average in workload 1483 (115.74 million instructions in 160 million cycles) |
| Instruction forms | 256. One word per instruction, with fixed processing inlined via `TEXT:` (`emu/6502/cpu.fs`) | 65536 patterns. A cache of 16384 rows × 11 cells holds decoded instructions (`emu/arduboy/cpu.fs`) |
| Display | Forth emulates the PPU and draws a scanline at a time. This costs more than CPU execution | SSD1306 simply arranges incoming bytes and is inexpensive. Sending 1024 bytes counts toward CPU instruction work |

We estimate that Arduboy interprets between a dozen and 20 times as many instructions per second as NES, assuming 3–4 cycles per 6502 instruction. This count difference is a likely main cause of the speed gap. We have no matched measurements of interpretation time per instruction.

## 3. Integration approaches

### 3.1 Precedent in `SNES-FRAMES`

Sigma already contains 1 example of machine-specific computation in Zig. A word generates frames for the SNES S-DSP sound chip. See `src/core/words_snes_dsp.zig` for implementation and `docs/design/SNES_DSP_NATIVE_DESIGN.md` for design. It works as follows.

- Forth allocates a state buffer and passes its address to the word. Sigma retains no pointer.
- The call runs synchronously for a specified amount of work and returns.
- Validate all values on entry. Out-of-range inputs raise errors (-9, -24) without changing anything.
- Check debug execution limits, `EXEC-LIMITED` and Ctrl+C every 256 iterations. On interruption, retain completed frames.
- Notify the registry of memory writes (`registry.written`).
- Retain the Forth version as a reference and compare all state with the built-in version.

### 3.2 Comparing approaches

| Option | Description | Advantages | Drawbacks |
|---|---|---|---|
| A. Build option | Add `-Davr` (working name) to `build.zig` following `-Daudio` and `-Dextension` and write the AVR core in Zig | Expected to be fastest (unmeasured hypothesis) | Sigma source would contain a CPU core. Adds builds and tests on 3 operating systems. Requires deciding whether to enable it for distribution |
| B. Machine-independent components | Add general-purpose built-in words for decoding, flag table lookups and similar operations | Keeps machine-specific code outside Sigma | Task 1188 dropped components for SNES after estimating little benefit. Likely less effective than A |
| C. External library | Add only library loading to Sigma and keep the AVR core in a separate file | Keeps CPU core source outside Sigma | Currently only host facilities such as windows, audio and gamepads use `LoadLibrary` or `dlopen`. No user-facing loader exists. Adds infrastructure, signing targets and distribution artifacts for 3 operating systems |
| D. Compile Forth words to machine code | Extend 1560 | Keeps the CPU core outside Sigma | A 2026-12-08 decision stopped at the prototype. Previously, compiled Arduboy words ran 5.5 times slower than the VM (1601) |

### 3.3 Decisions for option A

**Boundary between Forth and Sigma**

| Option | Description | Outlook |
|---|---|---|
| a. Single instruction | Call `AB-STEP` for every instruction | Call overhead remains and may prevent a speedup |
| b. Run to a deadline | Sigma runs instructions until the specified cycle or next event, returning to Forth on an I/O register access | Closest to the current design and similar to `fast.fs`. Arduboy touches I/O for every SPI display transfer. Frequent returns could reduce the benefit (hypothesis, return count unmeasured) |
| c. Include selected peripherals | Move timers, SPI and interrupts into Sigma too | Faster, at the cost of substantially more code in Sigma |

Evaluate b first.

**State location**

Keep state in Forth memory as for `SNES-FRAMES`. Since `state.fs`, `snapshot.fs` and saves already use state in Forth memory, they may work without redesign (untested hypothesis). Internal state referenced by numeric handles would require new rules for `SAVESYS` and `MARKER`.

**Interaction with Sigma contracts**

- The AVR core performs computation only, so it should pass `zig build freestanding`, the check that compiles the core without an OS (hypothesis).
- AVR frequently writes SRAM. Notifying the registry for each write or batching notifications at the end of the call may affect speed (hypothesis).
- We have no estimate of executable size growth.

**Licensing**

The current Forth implementation used the user's Rust arduboy-emu as a reference, selected MIT and included the license in `emu/arduboy/LICENSE-MIT-RUST.txt` (`CREDITS.md`). The same approach may suffice for a Zig port (hypothesis).

## 4. Preserving Forth style and syntax

The user requires retaining the character of Forth and preserving Forth syntax.

### 4.1 Provisional criteria for Forth style

Section 1 of `docs/manual/FORTH_STYLE.md` suggests the following 4 provisional criteria for discussion. The user explicitly specified the syntax requirement in 4.2.

1. Express a problem by combining short words, each with a stack effect.
2. Inspect and modify state interactively and test one word at a time.
3. Redefine words or replace them with `DEFER`.
4. Keep overall control flow in Forth.

| Criterion | How to preserve it |
|---|---|
| 1 | Limit additions to a few words such as `AVR-RUN ( state limit -- cycles reason )`. Keep timers, SPI, display, audio, loader and saves as Forth words |
| 2 | Place state in Forth memory. After native execution, PC, registers and SRAM remain accessible through words such as `@` or `C@` and their write counterparts. Pass 1 as `limit` to step one instruction at a time |
| 3 | Use `DEFER` for execution and `IS` to switch between Forth and built-in versions. Keep Forth as a readable specification and reference for comparison |
| 4 | Stop on I/O access and return the reason on the stack. A Forth word decides what to do next. Avoid callbacks from Sigma into Forth |

`tools/generate-cpu.py` generates `emu/arduboy/cpu.fs` from the specification. Using the same generator for Zig could keep instruction semantics in one place (hypothesis, generator internals not inspected).

The built-in version loses 2 capabilities. First, implementing instructions in Zig prevents inspecting or modifying their internals from Forth. Marking user-redefined instructions for Forth execution could address this but adds complexity. Second, the built-in version bypasses `fast.fs`, which rewrites instruction sequences as Forth words.

### 4.2 Rules for preserving syntax

| Rule | Details |
|---|---|
| Add ordinary words | Add only postfix words taking arguments from the stack and returning results there |
| Avoid parsing words | Add no words reading names from input, `IMMEDIATE` words or words with different interpretation and compilation behavior |
| Preserve notation | Introduce no numeric notation, symbols, control structures or defining constructs such as `AVR: ...` |
| Leave language internals unchanged | Leave interpretation, compilation, VM instructions and the fast loop untouched. Only add built-ins as with `SNES-FRAMES` |
| Support standard mechanisms | Allow `'`, `EXECUTE`, `DEFER`, `IS`, `CATCH` and `THROW` as for other words. Report errors via `THROW` with defined numbers |
| Avoid name collisions | Place words in a dedicated wordlist visible only when selected with `ALSO`. Keep them out of the FORTH wordlist |
| Avoid hidden side effects | Preserve `BASE`, search order, input position and stack depth except as documented by the stack effect |
| Detect absence normally | With the option off, omit the words. `arduboy.fs` checks with `[DEFINED]` and falls back to Forth. We confirmed `[DEFINED]` and `[UNDEFINED]` in `src/core/help_text.zig` |

A wordlist loader such as `REQUIRE-AVR` would be an ordinary Sigma-specific word like `REQUIRE-EXTENSION`, leaving syntax unchanged. Keeping state in Forth memory without retaining native pointers should preserve `MARKER`, `FORGET` and `SAVESYS` behavior (untested hypothesis).

### 4.3 A design meeting the requirements

The following combination follows the precedent and meets the conditions.

- Integrate via A (build option), using the Forth core when disabled.
- Keep state in Forth memory.
- Run to a deadline (b), returning to Forth on I/O.
- Switch via `DEFER` and retain the Forth implementation.

This design preserves syntax and criteria 2–4. Under criterion 1, the built-in version loses the ability to express instruction internals in Forth.

### 4.4 Keeping the core outside Sigma

Speeding up the VM itself (1606–1612) benefits other Forth programs too. Together, 1606–1609 reduced Arduboy elapsed time on i7, Ryzen and M5 to 0.51–0.54× its previous value (`docs/development/HANDOFF.md`). Whether this approach can reach real time remains unclear.

## 5. Information needed for a decision

- Speedup from a Zig AVR core over current Forth. A tenfold gain or more is a hypothesis without supporting measurements.
- CPU and peripheral shares of time during gameplay. With peripherals remaining in Forth, this ratio determines overall speed.
- Returns to Forth on I/O accesses per frame under option b.

An independent prototype under `experiments/` could measure these without changing Sigma. Z80 and ARM7 prototypes under `experiments/cpu` provide precedents. This study stops before prototyping.

## 6. Decisions for the overall review

Decide the following 4 points as evidence becomes available. The outlook reflects only the material above.

| Issue | Evidence needed | Current outlook |
|---|---|---|
| 1. Scope of the exception | Can each emulator meet timing in Forth? | NES uses only 19–23% of a frame in Forth (section 2.3), giving no reason to move it into Sigma. Limit the exception to Arduboy's CPU and retain the 2026-11-19 decision |
| 2. Instruction internals moving out of Forth | Does the design meet syntax rules in 4.2 and retain the Forth version? | Syntax remains unchanged and `IS` selects the Forth version (section 4.3). This fits the requirements |
| 3. Benefit of integration | The 3 measurements in chapter 5 | Cannot decide without measurements. Measure with a prototype after the study phase ends |
| 4. Including the core in distributions | Executable size growth, benefit from item 3 and testing effort across 3 operating systems | Await the result of item 3 |

Current evidence supports a preliminary view on 1 and 2. The overall decision on integration requires measurements for 3.
