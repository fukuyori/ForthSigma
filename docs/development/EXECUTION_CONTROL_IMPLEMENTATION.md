# 652 Execution control — implementation and verification

English · [日本語](EXECUTION_CONTROL_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-20. Baseline main `8f4a968`, Windows PowerShell / Zig 0.17.1 / WSL Linux.
Implementation preserved the changes from 640/646. Mac acceptance (1122) passed on 2026-11-20 (see “Acceptance on a Mac” below).

## Implementation

- EXTENSION with debug exposes `EXEC-LIMITED ( i*x xt u -- j*x ior )`. Up to 16 levels can nest. A limit of 0 checks interrupts without a step limit. Normal completion returns 0 and exhaustion of the current entry's budget returns -280.
- Keep CLI and entry budgets separate and charge every enclosing budget. Check exhaustion in order from the CLI through the outer entries to the innermost entry. Ordinary CATCH passes StepLimit through. Only the owning entry restores depth. An explicit -280 THROW retains its previous behavior.
- Keep the normal VM loop(false) body free of extra checks. Connect the common charge operation to counted execution, interpreted tokens within active entries, and native checkWorkBlock. Add a fast path for execution without a budget.
- Host ExecutionOps is optional. Nested calls share interrupt-only signal ownership and coexist with NS/audio/input waits. POSIX uses SA_RESTART when EXEC takes initial ownership. Restoration failure takes priority, followed by a callee exception, a pending interrupt, and normal completion or the entry's ior.
- Preserve input in a byte queue on POSIX and a ring of undecoded INPUT_RECORD values on Windows. Polling leaves modes and standard/GFX conversion alone. Replay through a copy of the standard decoder and use source tags to remove only the 3 that triggered an interrupt. A Windows cancellation marker prevents incorrect pairing of surrogates.
- A full bounded queue can hide a later Ctrl+C. Preserve a 3 inside pasted text and keep characters already read when switching to cooked mode.
- The large replay scratch area is static and process-owned. Overwrite only the part in use. Skip probing while the modern decoder runs its source.
- The new State.execution is direct field number 170. Budgets are excluded from encoding and remain active after append/LOAD. The new built-in changes the ABI signature, so recreate older images from source.

## Reviews and regressions

See the [adopted design](../design/EXECUTION_CONTROL_DESIGN.md), [decisions](../reviews/652-review-response.md), [original design review](../reviews/652-design-claude-review.md), [original implementation review](../reviews/652-implementation-claude-review.md), and [focused follow-up review](../reviews/652-followup-claude-review.md). Claude used only Read/Glob/Grep. Roku ran the tests.

Implementation review finding H1 led to a fix for incorrect position calculation when the source returned a 3 after an incomplete ESC sequence. The fix distinguishes an interrupt immediately after the source from one at the start of the buffer. Regression tests covered ESC, CSI, and partial UTF-8, and real console/PTY tests confirmed ESC retention. For M2, the inner end operation stopped consuming the interrupt marker. A core/host integration test verified that an exhausted outer budget and a marker at inner end produce -28 at outer end. The focused follow-up review found no specific high- or medium-severity defects in the changes.

Without debug, omit EXEC-LIMITED from the registration table while retaining the full table for HELP. We fixed and retested 4 HELP/image restoration failures found in builds with features excluded. The suggestion to prioritize -28 over ordinary THROW conflicted with the adopted exception order. We kept the original order and added a test for it.

## Verification logs

Compilation, core/host, public word, console/PTY, performance, and documentation check logs are in `.work/652/`. Final totals follow below.

- Check inner and outer entry budgets, CLI and explicit -280 THROW, ordinary exceptions, host begin/end failures, depth restoration, the interpreter loop, partial native FAXPY updates, exclusion from saved images, append, and continued limits after LOAD.
- In a private Windows console, check F1, Japanese input, paste, incomplete ESC, Backspace from raw to KEY, UTF-8 from raw to READ-FILE, cooked Ctrl+C/KEY, NS, and OS interruption with 70 characters retained at capacity. Send no input to the user's console.
- On a Unix PTY, check raw characters, paste, ESC, UTF-8, cooked SIGINT/KEY, NS, and terminal mode restoration. WSL results cannot establish Mac hardware acceptance.

The 20 ms interval is a target without a guarantee. This implementation provides no elapsed time bound, forced interruption of every native/OS operation, rollback of side effects, scheduling, or resumption at the interruption point. See the [Mac procedure](../validation/EXECUTION_CONTROL_MAC_ACCEPTANCE.md).

## Final totals

| Configuration | Core | Host |
| --- | --- | --- |
| Windows debug/full | 1093 passes, 10 skips, 0 failures | 148 passes, 12 skips, 0 failures |
| Linux musl/WSL without graphics/audio | 938 passes, 165 skips, 0 failures | 138 passes, 15 skips, 0 failures |
| Windows without debug | 1021 passes, 82 skips, 0 failures | 147 passes, 13 skips, 0 failures |
| Windows without extension | 1069 passes, 34 skips, 0 failures | 147 passes, 13 skips, 0 failures |

We cross-compiled for Mac aarch64 without graphics/audio and separately ran 1122 on a Mac as described below. Windows ReleaseFast public word and private console tests also passed. Checks found no omissions among 1802 live dictionary entries, 1588 HELP entries, 28 documentation examples, and 398 individual executable examples. check-docs reported 0 findings and git diff --check passed.

Primary evidence includes final-windows-{core,host}.log, final-linux-{core,host}.log, final-no-debug-{core,host}.log, final-no-extension-{core,host}.log, final-macos-compile.log, windows-fixed-{public,console}.json, linux-fixed-public.json, final-fast-{public,console}.json, final-docs.log, final-runtime-reference.log, and timing-final.json. The fingerprints for build.zig and src are in source-fingerprints.json.

## Check interval and cost

ReleaseFast without graphics/audio. Times are wall-clock seconds for the entire process, using 1 warmup and the median of 5 runs in fixed order with no concurrent builds. Normal, CLI, and entry tests ran an XOR loop 10,000,000 times. Native tests ran 100 iterations of FAXPY with 100,000 elements. Process startup and initialization are included. Measurement error particularly affects the short native times. These figures cannot guarantee lasting performance or interrupt response times. The older timing-current/candidates data precede the fixes. The table uses timing-final after the fixes.

| Check interval | Normal | CLI counted | Unlimited entry | Normal native | Native entry |
| --- | --- | --- | --- | --- | --- |
| Before changes (646) | 0.056933 | 0.068668 | N/A | 0.014566 | N/A |
| 256 | 0.053733 | 0.077390 | 0.164305 | 0.014168 | 0.021090 |
| 1024 | 0.052967 | 0.075520 | 0.150688 | 0.015521 | 0.022086 |
| 4096 | 0.054308 | 0.078595 | 0.146203 | 0.015844 | 0.021875 |

We chose 1024. It reduces entry loop overhead compared with 256 and checks more often than 4096. Native execution polls at each existing checkWorkBlock, so this interval alone does not change the native polling frequency. The normal loop body has no additional operations. Counted CLI and normal native execution incur extra cost. The CLI median rose by about 10% over baseline. The table also shows the cost of computation within an entry. The short branch added for CLI execution without an entry still has a measurable cost.

The seconds reported by real console/PTY tests include the interval from interruption through process exit, reading pending input, a 50 ms wait to resolve ESC, and similar work. They do not demonstrate a response within 20 ms.

## Acceptance on a Mac (1122)

2026-11-20, macOS 27.2.1 (26B131) / Apple M5 arm64 / Zig 0.17.1, target commit `789420e`.
All steps 1–5 of the [hardware procedure](../validation/EXECUTION_CONTROL_MAC_ACCEPTANCE.md) ran and passed.

| Step | Result |
| --- | --- |
| 1. Build and tests | `zig build` passed. `zig build test` completed 23/23 steps, with 1248 passes, 26 skips, and 0 failures. |
| 2. `verify-execution-control.py` | All 7 public word cases (budgets, nesting, THROW, NS, and limits after LOAD) and 9 PTY cases (raw characters/ESC/incomplete CSI/UTF-8, raw to KEY and READ-FILE, a 3 during paste, cooked SIGINT/KEY, and NS) passed. JSON results are in `.work/652-mac/verify.json`. |
| 3. Physical terminal operated by the user | Cooked and raw Ctrl+C reached CATCH as -28. Input retained a, 日, and ↑ (97 26085 2147483650) and 71 pasted bytes. After exit the terminal echoed line input and displayed `got: hello`. With TERM-PASTE enabled, pasting x, 0x03, and y in Terminal.app and WezTerm gave `2147483683 120 3 121 2147483684`. The 3 was preserved without causing an interrupt. |
| 4. Exclusion builds | Without debug, EXEC-LIMITED was absent from the dictionary and HELP. Without extension, both REQUIRE-EXTENSION and EXEC-LIMITED were absent. Without debug, EXTENSION words FILE-METADATA and X-GRAPHEME worked after image save and restore. |
| 5. Nested waits | SIGINT during NS returned -28. Subsequent EXEC-LIMITED calls succeeded with -280 and normal 0. SIGINT during a wait for space in a full audio command queue (16 entries) returned -28. A later PLAY also succeeded. |

Ghostty converts 0x03 to a space (32) during TERM-PASTE. As a result Sigma never receives the pasted 3 and retains `120 32 121`.
On the first run the PTY test in step 2 failed on a terminal mode mismatch. Only `PENDIN` in lflag differed. The macOS/BSD kernel sets this state bit whenever ICANON is restored. A Python-only raw-to-restore transition reproduced it without Sigma. We therefore changed the test script to exclude `PENDIN` from the comparison. On Linux its value stays unchanged.
Logs, source fingerprints, and manual results are in `.work/652-mac/` (`verify.json`, `exclusion.txt`, `audio-wait.txt`, `manual-results.txt`, and `source-fingerprints.json`). As specified in the procedure, a 20 ms response, forced interruption of OS calls, and resumption of continuations are outside the scope.
