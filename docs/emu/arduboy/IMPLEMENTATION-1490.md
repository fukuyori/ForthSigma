# 1490 — Comparison with the Rust version (2026-12-07)

English · [日本語](IMPLEMENTATION-1490.ja.md) · [Index](../README.md)

## Findings

- We ran the 20 titles in the core set for 10 seconds each, with and without input, on both the Rust and Forth versions. We compared 741 screen captures per run, sampled every 0.0135 seconds (216,000 cycles).
- **Without input, every stable screen in the Forth version appeared in the Rust version for all 20 titles.** A screen counted as stable if it appeared at least twice in succession.
- With input, 10 titles still matched in full. Differences in the other 10 involved randomness and the frame in which the game sampled the buttons. **We found no defect in the Forth version and made no code changes.**
- The comparison revealed one bug in the Rust version and one difference from the hardware, described below.

## Conditions

- Rust version — The user's `arduboy-emu` v0.8.1 (`32b69ac`), run with permission on this Linux machine. A small recorder in `.work/arduboy/1490/` called only the core library (`crates/core`). The source was unchanged.
- Forth version — `f71d906`.
- Input — Hold A for frames 223–260, B for frames 371–408 and Right for frames 519–556.
- We did not compare audio, CPU state or I/O order. Matching screens cannot establish that interrupts or sound are correct.

## How the Rust version advances time

- During normal execution (`run_frame`), the Rust version counts elapsed time twice whenever it reads Timer0. In `timer8.rs`, `do_update` advances `tcnt_shadow` without advancing `tick`, so the next `update` adds the same interval again. This shortens waits that use `delay()` or `micros()`. The startup logos in Pong, Helii and Ardu-man last about 0.15 seconds, compared with about 2 seconds in Forth.
- For the comparison we used `step_one`, which advances the timers after each instruction. This avoids double counting and brings logo timing within about one frame of the Forth version. During sleep we placed a NOP in the last unused word of flash to advance time and corrected the return address on wake-up.
- In `do_interrupt`, the Rust version pushes the high byte of the return address at the higher address. AVR puts the high byte at the lower address, as does `AB@CPU-PUSH-PC` in Forth. This affects only programs that read the return address directly from the stack.

## Ten titles with differences under input

| Game | Evidence |
| --- | --- |
| 1943, Ardu-man, Pong, Rogue, Galaxion, Night Raid | Randomness. Two Forth runs diverged at similar times when we changed the seed to 2 with `AB-SEED!`. |
| Helii, CastleBoy | The games sampled buttons on different frames. Delaying Forth input by 80,000 cycles (5 ms) made every screen appear in the Rust run as well. |
| Bangi | The same timing effect. Releasing Right 520,000 cycles (about 33 ms) earlier reproduced all 72 screens. |
| 1944 | The scenes progressed in the same order. A few pixels in the propeller differed, followed by differences in enemy spawns. Changing the seed between Forth runs also changed the spawns. We did not look for conditions that would produce a complete match. |

## Repeating the comparison (`.work/arduboy/1490/`, outside Git)

Run `record.py` (normal Forth and Rust execution, about 8 minutes), `record1.py` (Rust with `step_one`, about 2 minutes), then `compare.py [rust1|rust|seed|late]`. The recordings are in `rec-out/`.
