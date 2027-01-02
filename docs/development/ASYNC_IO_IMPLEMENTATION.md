# Nonblocking I/O — implementation and verification (639)

English · [日本語](ASYNC_IO_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-19. See the [adopted design](../design/ASYNC_IO_DESIGN.md). After selected-file waits (1078), we implemented update stream boundaries (1091), reads (1094), and writes (1095). Mac acceptance ran under 1092/1096.

## Dispatch and implementation

EXTENSION registers WAIT-FILES, READ-AVAILABLE, WRITE-AVAILABLE, and WAIT-WRITABLE. The core's words_async_io.zig only validates memory and every ID in advance and calls optional FileOps. State gains no OS resources. The built-ins are appended at the end. The host's main.zig groups FileSlot, Decoder, stream direction, EOF, and workers. host_file_reader.zig owns the Windows 64 KiB receive and send queues. Workers copy data on acceptance and use host_wake for notifications without accessing VM memory.

On Windows, even pipes that have yet to migrate use ReadFile so no read-ahead bytes remain in the CRT. After migration to a reader, legacy FILE/EKEY operations use the same queue. POSIX uses raw file descriptors for pipes and FILE for regular files. It uses poll and temporary O_NONBLOCK, retaining bytes already obtained even if restoring flags fails. FILE-POSITION and related operations on nonseekable sources return ESPIPE. Task 1091 added a seek after reading a regular file, aligning subsequent writes correctly even when the decoder has no pending data or after an EOF probe.

Ordinary writes to registered files and stderr drain earlier queued data before writing directly. After stdout migrates, legacy output also uses the shared queue. Drain stdout and stderr and pause the stdin worker before SYSTEM, OPEN-PIPE, or Tcl startup. An interrupted explicit close returns -516 and keeps the ID for retry. Only during shutdown may cleanup cancel undelivered data after an interrupt or error. Waiting for child termination in pclose itself falls under 643/1048.

## Claude Code review and decisions

We retained the [original design review](../reviews/639-design-claude-review.md) and [original implementation review](../reviews/639-implementation-claude-review.md). The table records the decisions and changes.

| Finding | Decision and change |
| --- | --- |
| ResetEvent could erase a stop notification when the queue was full | Accepted. Set and recheck stop and call ResetEvent under the same lock. Tests covered 100 pause/resume cycles on a full reader and stopping a writer when the peer never reads. |
| Loss of partial READ-FILE/READ-LINE data | Accepted. Preserve both count and ior in host and core. If copying only the prefix precedes a failure, leave the prefix unconsumed. Windows Ctrl+C produced 2 bytes and -516. |
| Seeking over a pending prefix on a native pipe | Accepted. Remove the seek before pipe writes and report ESPIPE from position APIs. An OPEN-FILE R/W pipe on Linux passed an A/B round trip. |
| Truncated stderr or output reordered relative to child output | Accepted. Enqueue and drain all legacy diagnostics. Drain stdout before launch and before legacy stderr output. |
| Missing shared stdin object check on writes | Accepted. Reject stdin aliases when stdout or stderr migrates to a worker too. |
| Discarding the queue and ID on interrupted close | Accepted. Keep the ID on explicit close and document disposal at shutdown as an exception. A real Ctrl+C notification confirmed continued use of the ID and successful FLUSH/CLOSE retries. |
| Reusing a stopped thread after a pause failure | Accepted. Retry pause at the next start. Retain streams and queues that cannot be safely reclaimed. |
| Lost read error after CR | Accepted. Propagate it through the READ-LINE ior. |
| Treating a successful zero-byte ReadFile as EOF | Checked Microsoft's primary specification and fixed the handling. Continue reading the pipe and report EOF on a broken pipe or equivalent condition. A regression test covered a zero-byte write to an anonymous pipe. |
| Effects of O_NONBLOCK on shared POSIX open file descriptions | Documented the shared temporary flags as a design constraint. The stdin read following a readiness indication is also nonblocking. |
| Potential outstanding stdout queue on fatal exit | Rechecked defer order. closeAllFiles runs before runtime teardown, so the reported cleanup issue did not apply to this path. The follow-up review confirmed this. |

The integration follow-up and final focused review found no blockers. We addressed the final minor findings about zero-byte pipe reads on unmigrated stdin, errors immediately after CR on ordinary FILE streams, and the position of a design paragraph. We added the requested shutdown contract and stdout handling to the design. Subsequent small fixes included CR handling, partial counts for ordinary FILE streams, zero-byte pipe reads, POSIX stdin, and stopping standard stream workers.

## Verification and reproduction

The Windows console fixture injects events into a dedicated hidden console. It leaves the user's applications and keyboard state untouched. Physical keyboard tests are separate.

- Windows core had 1075 passes and 8 skips, host had 116 passes and 11 skips. The build test passed, including runtime and freestanding checks.
- Linux musl ran on WSL Ubuntu. Core had 1075 passes and 8 skips, host had 125 passes and 9 skips, and runtime had 15 passes. Windows-only worker tests were excluded.
- On Windows without files/extension/graphics/audio, core had 702 passes and 381 skips and host had 108 passes and 15 skips. Mac arm64 cross-compilation succeeded. See “Acceptance on a Mac (1092/1096)” below for hardware results.
- tests/scripts/verify-async-io-read.py passed on Windows and Linux. Its 5 cases covered arrival order on 2 delayed pipes, EOF readiness, migration from legacy reads to a worker, preservation of earlier data when a later ID is invalid, stdin lookahead, and the first zero-time poll with data already available.
- tests/scripts/verify-async-io-write.py passed on Windows and Linux. It covered timeout on a full queue and renewed readiness after a peer read, changes to caller memory after acceptance, ordering with a legacy tail, concurrent reading from another pipe, stdout ordering, broken pipes, legacy writes after stderr acceptance (196608 bytes total), and OUT→ERR order on shared stdout/stderr. Windows reported asynchronous errors through FLUSH and subsequent writes/close. POSIX returned EPIPE on write, leaving no undelivered queue for an empty FLUSH/close.
- tests/scripts/verify-async-io-stdin-spawn.py confirmed on Windows and Linux that after migrating the parent's stdin reader, a child started by SYSTEM received the next delayed byte and the resumed parent saw EOF.
- tests/scripts/verify-async-io-console-windows.py passed in the dedicated console. It checked the 3 UTF-8 bytes of “日” and preservation of an earlier F1 for EKEY.
- tests/scripts/verify-async-io-read-interrupt-windows.py passed in the dedicated console. Ctrl+C during READ-FILE retained a count of 2 and ior=-516.
- tests/scripts/verify-async-io-write-interrupt-windows.py passed in the dedicated console. Ctrl+C during CLOSE while sending returned -516. Continued use of the same ID and FLUSH/CLOSE retries succeeded.
- We reran verify-file-input-wait.py (4 cases) and verify-file-wait-interrupt.py from 1078 on Windows and Linux with the new executable.
- The existing word yielding 42 survived rejection of an old 1078 image. SAVE/LOAD of a new image restored the added word yielding 73 and the new API. This exercised the built-in ABI boundary.
- English and Japanese HELP and references covered 1781 words (1567 HELP entries). We checked generation and compared against the live dictionary.

Each Python fixture takes the target executable via --sigma and the JSON destination via --output. Test logs, JSON, and frozen review snapshots reside in .work/639. Mac acceptance runs the same read/write fixtures and checks pipe interruption, close, ID reuse, and builds with features excluded. Windows-only console fixtures do not substitute for Mac acceptance.

## Acceptance on a Mac (1092/1096)

2026-11-19, macOS 27.2.1 arm64 / Zig 0.17.1. The code at HEAD `164fc6b` was built and run on this Mac.

- `verify-file-input-wait.py` passed 4 delayed pipe cases covering split UTF-8 resumption, KEY-FILE/READ-FILE after scope exit, EOF mid-sequence, and prefix retention after THROW or a failed seek.
- `verify-file-wait-interrupt.py` passed the case preserving ior=-28 and the E3 prefix after SIGINT.
- `verify-async-io-read.py` passed 5 cases including readiness order across pipes, EOF readiness, migration from legacy reads to a waiting reader, invalid ID checks, and stdin lookahead/EOF.
- `verify-async-io-write.py` checked backpressure and renewed readiness, concurrency with reads, stdout ordering, broken pipes, 196608 bytes on stderr, and ordering when stdout and stderr share a destination.
- `verify-async-io-stdin-spawn.py` checked transfer of the next byte to a child while the stdin worker was paused and EOF in the parent.
- Additional Mac runs checked READ→WRITE→READ direction changes on regular files and reuse of the same slot after closing a sending pipe (`.work/639-mac/direction-id-reuse.fs`).
- The file wait, read, write, and stdin-spawn fixtures above also passed on a build without graphics/audio/float. Both normal and reduced `zig build` runs passed.
- Initial full tests in both configurations exposed a problem with child rollback after publication failure. macOS returned EPERM for SIGKILL to a process group, leaving the child behind. We updated `sigma_proc_signal` to signal the owned child PID on EPERM. The isolated test `process publication rollback is retryable and closed-stream errors still reap the child` and `zig build test --summary all` in both configurations all passed.
- Static review found no new blockers in the code for 639. Inspection confirmed that zero-byte pipe reads on unmigrated Windows stdin now loop and continue, addressing the earlier focused review. Ordinary FILE read errors after CR now return `LineSource.ior` as well.

JSON results are in `.work/639-mac/`. Windows-only console tests and Windows API fault injection fall outside Mac acceptance.
