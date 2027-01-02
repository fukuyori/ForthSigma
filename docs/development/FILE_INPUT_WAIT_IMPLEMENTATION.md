# 1078 Implementation record for file input waits

English · [日本語](FILE_INPUT_WAIT_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-19. Task 1078 complete. Base commit 085fef2. The implementation and this record were still uncommitted at the time of writing. See the [detailed design](../design/FILE_INPUT_WAIT_DESIGN.md) for the specification and the [review record](../reviews/FILE_INPUT_WAIT_CLAUDE_REVIEW.md) for Claude Code's findings and the decisions on them.

## Implementation

An optional event_wait callback in FileOps passes EKEY-WAIT on a selected file to the host. Ordinary EKEY/EKEY? and stdin retain their existing paths. The host keeps a standard_event.Decoder for each of the existing 64 slots. State, Builtin numbering, and the dictionary image ABI are unchanged. Pushback uses the same pending buffer, avoiding multiple ungetc calls for non-stdin input.

KEY-FILE, READ-FILE, READ-LINE, KEY/XKEY/EKEY on selected input, INCLUDE, and SLURP share pending data. Subtract the unconsumed prefix from the reported position. Clear pending data after a successful seek and on open, close, or reclamation. FILE-SIZE, a zero-length READ-FILE, and a failed seek preserve it. With pending data, WRITE-FILE seeks back to the logical position before writing. READ-FILE copies the prefix and consumes it only after reading the remainder successfully or reaching EOF.

POSIX uses a nonblocking probe with the existing stdio buffers. Windows handles disk files and unbuffered pipes. No general-purpose thread was added. Ordinary EKEY still works on Windows character devices. The new file path for EKEY-WAIT returns an EINVAL ior for sources other than disks and pipes.

The host_wait input guard protects the entire operation and detects Ctrl+C even during an indefinite wait. The decoder peeks to decode and commits only after successful guard cleanup, preserving the character on interruption. If restoring flags fails, retain the bytes already retrieved at the end of the buffer. The descriptor state after such a failure is uncertain. Report the failure through ior.

## Verification

- The full Windows build passed 23/23 steps. Core had 1072 passes and 8 skips, host had 110 passes and 11 skips, and the common runtime used the existing cache. Cortex-M0+ compilation also passed.
- On Windows with graphics/audio/float=false, core had 854 passes and 200 skips and host had 109 passes and 10 skips. The rerun after the final READ-FILE fix passed.
- On Linux musl, core had 1072 passes and 8 skips, host had 123 passes and 5 skips, and runtime had 15 passes. Rerunning host after the final READ-FILE fix gave 123 passes and 5 skips.
- Four cases passed on real pipes with delayed writes on Windows and Linux. They covered resuming a split UTF-8 sequence after timeout to obtain “あ”, KEY-FILE/READ-FILE after scope exit, EOF mid-sequence yielding U+FFFD then K-EOF, and prefix retention after THROW or a failed seek.
- A Ctrl+C notification in a separate Windows console and SIGINT on Linux made an indefinite wait return -28. KEY-FILE retrieved the E3 prefix afterward. The tests sent control notifications to their own processes without physical keyboard input.
- A test-only fault injection point verified interruption at the cleanup/commit boundary, prefix order after failure to restore flags, and prefix retention on READ-FILE failure. These tests simulated faults without inducing kernel failures.
- Existing scope/THROW tests with a null callback in legacy FileOps verified -21, unconsumed input, and the previous EKEY behavior. Additional tests checked fixed callback results and preservation of input on a full stack.
- English and Japanese HELP, references for 1777 words, runtime checks of 8 vocabularies, 28 examples, and 377 individual usage examples passed. No public words were added.
- Initial arm64 Mac coverage was limited to cross-compilation. Task 1092 completed acceptance on a Mac.

### Acceptance on a Mac (1092)

Acceptance passed on 2026-11-19 on macOS 27.2.1 arm64 with Zig 0.17.1 at HEAD `164fc6b`. Both the normal build and the build excluding graphics/audio/float ran the four delayed pipe cases in `verify-file-input-wait.py`. These covered resuming split UTF-8, KEY-FILE/READ-FILE after scope exit, EOF mid-sequence, and prefix retention after THROW or a failed seek. Interrupting an indefinite wait with SIGINT also gave ior=-28 and retained the prefix. After a fix for the process management SIGKILL failure found by the initial full test, all tests passed in both configurations. See the [record for 639](ASYNC_IO_IMPLEMENTATION.md#acceptance-on-a-mac-10921096) and the structured results in `.work/639-mac/file-input-wait.json` and `file-wait-interrupt.json`.

Raw logs and structured pipe results are in `.work/1078/`. The pipe test uses `tests/scripts/verify-file-input-wait.py` and the control notification test uses `verify-file-wait-interrupt.py`.

## Remaining work

When 1078 closed, the four main words of 639 and the general Windows reader thread were still scheduled for later work. Subsequent tasks implemented update stream direction switching (1091), reads (1094), and writes (1095). See [ASYNC_IO_IMPLEMENTATION.md](ASYNC_IO_IMPLEMENTATION.md) for details and tests. Mac acceptance covered 1078 in task 1092 and the four new words in 1096. For ordinary files, READ-FILE still reads until the requested length or EOF.

The SHA-256 values of the final sources and each executable are in `.work/1078/final-validation.json`. Changes incorporated the follow-up implementation review, and the final READ-FILE review confirmed resolution of the blocker.
