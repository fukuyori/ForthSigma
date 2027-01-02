# Task 1374 — Shutdown cleanup after integration with 1375

English · [日本語](TASK_CONTROL_IMPL_1374.ja.md) · [Index](README.md)

Updated 2026-11-24 by Roku. The [1375 report](TASK_CONTROL_IMPL_1375.md) contains the detailed integration record and verification. This document records the contract for 1374 after integration.

## Changed files and highlights

- src/core/task_reap.zig provides begin/poll/finish per owner and globally, busy checks, and Disposal.retire/destroy. It delegates deadlines and diagnostics to Host.
- src/host_task_reap.zig connects optional Reaper binding, BYE, explicit owner exit, and full restoration.
- src/core/task_schedule_host.zig stops admissions, records ended owners, and supports RELEASE, cancellation through internal lookup, and collection.
- src/main.zig connects per-execution hooks, checks before embedded image restoration, and final cleanup before VM/Runtime destruction. On failure, clean up independent resources before calling abort from 1375.
- src/tests/task_reap_test.zig checks owner isolation, cleanup order, internal references, delayed return, restoration, Snapshot, hooks, and finish with a real Wake.
- src/runtime_test.zig registers host-only tests in the runtime root. Formatting was also applied during integration.

## Design choices and rationale

Following the user decision on 2026-11-24, tasks survive REPL errors, ABORT, and QUIT. Only BYE and explicit owner exit trigger cleanup. Cause values are owner_exit, bye, and restore. The restore case checks for quiescence without ending the owner.

Reaper.begin delegates to Host.beginShutdown or endOwner. Reaper.poll uses Host.poll, shutdownStatus, and collect. It has no separate 100 ms deadline, markUnresponsive, or ledger.collect. Only Host.checkStopDeadlines marks unresponsiveness in the ledger. Owner exit also preserves the first requested_at and the 10 ms stop diagnostic. The host-wide shutdown deadline falls 100 ms after the first beginShutdown, separate from older cancellation deadlines.

Retire WAIT and copy clients with retire. After verifying physical return, terminal state, and exhaustion of internal references, call Host.collect and pass the sealed result and Publication to destroy. Keep Job, Host, and related objects at fixed addresses until collection. A delayed return establishes its actual terminal result. Success remains success even after a cancellation request. Owner-specific cleanup preserves the shared worker. Global shutdown joins the worker only after confirming exit.

Run the full restoration busy check before the early return for begun. Reject with Busy if work remains active or execution or internal references remain. Quiescent completion records can stay. Full restoration leaves admissions and workers open and allows new submissions afterward. LOAD-DICTIONARY appends a dictionary and is outside this full restoration hook.

## Changes outside the assigned area and impact on ordinary paths

Changes to Host connect invalidation from 1374 and diagnostics from 1375 to the same collection path. The Queue change removes an unresponsive flag that could remain set indefinitely during idle waits. The 1375 report covers both in detail.

Normal-path changes are confined to main's per-execution hooks, pre-restoration hook, and shutdown defer. forth.zig, the normal VM instruction loop, State layout, worker allowlist, and per-instruction cancellation checks remain unchanged. No public Forth words or public errors were added.

Product startup leaves Reaper unbound. Task 1379 will integrate it with public words. The unbound shutdown hook does nothing. On final collection failure, call flushOutput, utf8_console.finish, and resize_scope.end, then use the common diagnostic and exit code 1 from host_task_stop.abort in 1375. The 1375 report describes limitations of atexit and stdio flush under C exit.

## Tests and results

Verification used PowerShell, Zig 0.17.1, and caches inside the worktree.

| Command | Final result |
|---|---|
| zig build test | Passed |
| zig build test -Ddebug=false | Passed |
| zig build runtime-test | Passed |
| zig build -Dtarget=x86_64-linux | Passed, cross-build only |
| zig build -Dtarget=aarch64-macos | Passed, cross-build only |
| zig fmt --check (9 changed Zig files) | Passed |
| git diff --check | Passed |

Every command exited with code 0. Tests covered unbound hooks, REPL typos, continued execution after ABORT/QUIT, BYE cleanup, Busy on restoration after begin for another cause, continued admissions after actual image restoration, and finish with a real Wake. Bound host test loop iterations to avoid indefinite waits on regression.

## Outstanding checks and user decisions

Execution on Linux/macOS hardware, behavior of an unresponsive VM and exit, and timing performance were pending here and checked later, with a simulation of an operation that never returns for the unresponsive case. Claude on a separate machine handled Linux execution. This round included no speed or timing measurements. Product integration of task functionality and retirement of real WAIT and copy clients remain for 1379 onward.

No additional decisions were needed. No commits, branches, tags, pushes, or tque changes were made. Conflict markers were resolved without git add. Recording resolution in the index was left to Claude.
