# Task 1375 — Handling an unresponsive worker and integration with 1374

English · [日本語](TASK_CONTROL_IMPL_1375.ja.md) · [Index](README.md)

Updated 2026-11-24 by Roku. Base ab21c51. This record covers integration in a dedicated worktree with the 1374 changes already applied.

## Changed files and highlights

| File | Role and fixes after integration |
|---|---|
| src/core/task_schedule_host.zig | Resolved 2 conflicts. Integrated admission shutdown and owner exit from 1374 with deadlines and diagnostics from 1375. Centralized cancellation through internal lookup and latchCancellation and collection through Host. |
| src/core/task_reap.zig | begin uses Host.beginShutdown/endOwner and poll uses Host.poll/shutdownStatus/collect. Host centralizes marking unresponsiveness and ledger collection. Subsequent fixes give Reaper a 100 ms owner exit deadline. |
| src/core/task_queue.zig | markUnresponsiveFor now requires a nonoptional Job pointer. Existing markUnresponsive delegates only for an active Job and leaves idle workers unmarked. |
| src/host_task_reap.zig | Return REPL errors, ABORT, and QUIT to the caller. Only BYE calls the shutdown hook. Full restoration proceeds after the busy check without stopping admissions. |
| src/host_task_stop.zig | Use the common path from 1375 for independent resource cleanup, diagnostics, and C exit(1). Integration required no source changes here. |
| src/main.zig | On final collection failure, run flushOutput, utf8_console.finish, and resize_scope.end before calling host_task_stop.abort. |
| src/tests/task_schedule_host_test.zig | Test old cancellation deadlines, shutdown after RELEASE, and ordering of handoff and marking a worker unresponsive. Bound host wait and cleanup loops. |
| src/tests/task_reap_test.zig | Test owner-specific and global collection, restoration, unbound hooks, typos, ABORT/QUIT/BYE, and finish with a real Wake. Bound host wait and cleanup loops. |
| src/runtime_test.zig | Keep cleanup test registration from 1374 and apply zig fmt. Confine host-only tests to the runtime root. |
| docs/development/TASK_CONTROL_IMPL_1374.md and this document | Update the integrated contract, verification, and outstanding checks. |

## Design choices and rationale

### Cancellation, deadlines, and diagnostics

requestCancel fetches an internal entry with findInternal and ledger.inspect, then calls ledger.latchCancellation and queue.cancel. Since no valid external ID is required, this path also applies to internal records after RELEASE, owner exit, or generation replacement. Keep the original StopDiagnostic and requested_at, the 10 ms stop deadline, and the 100 ms collection diagnostic. Repeated requests preserve diagnostics.

Host.beginShutdown closes admissions, removes waiting jobs first, applies requestCancel and endOwner to all retained entries, then stops the queue. Diagnostics include released records and records of ended owners. endOwner invalidates external IDs and requests cancellation for each entry after removing waiting jobs. Keep the fixed-size records from 1374 that block resubmission by ended owners.

Host has one dedicated shutdown_deadline, 100 ms from the first beginShutdown and independent of individual cancellation collection_exceeded flags. After a successful join, shutdownStatus polls again. Return resources_active only if join has failed, the dedicated shutdown deadline has elapsed, and a record remains nonterminal or holds an execution reference. Exclude records that have stopped and merely await collection. This prevents immediate fatal shutdown based solely on an old cancellation deadline.

Only Host.checkStopDeadlines marks unresponsiveness in the ledger. Remove Host.markUnresponsive. Even if poll cannot reflect an active record in the ledger, continue to the stop deadline check without returning early.

### Collection and restoration

Reaper holds the owner exit deadline and delegates marking unresponsiveness to Host. Consult Host diagnostics and shutdown decisions, verify physical return, terminal state, and exhaustion of references, then call Host.collect and pass copied entry information to Disposal.destroy. Preserve the reference graph for VM, Job, results, Snapshot, and related objects until collection. Disposal.retire connects retirement of WAIT and result copy clients. Keep their references until they stop using them.

At host-wide shutdown, shutdownStatus excludes stopped records retaining only internal references from resources_active. Reaper returns stop_unconfirmed if internal references remain beyond the dedicated shutdown deadline. This collection failure is distinct from inability to confirm worker termination. The diagnostic covers both. Owner-specific collection keeps the shared worker running and observes a 100 ms deadline from owner exit in Reaper.begin. A stale collection_exceeded flag cannot trigger immediate failure.

Shutdown causes are owner_exit, bye, and restore. The restore case checks for quiescence. If work is active or execution or internal references remain, return Busy without cancellation, ID invalidation, or admission shutdown. Perform this check even if begin has already run for another cause. Full restoration can preserve quiescent completion records for ordinary collection at a later explicit shutdown. Host admissions and the shared worker stay available after restoration.

Tasks survive REPL interpretLine errors, ABORT, and QUIT. The same contract applies to include/runEntry. Only BYE and explicit owner exit enter shutdown processing.

### Unresponsive flag and physical return

Queue clears unresponsive each time the runner and cleanup actually return. A single worker cannot claim new work while active, so this flag alone introduces no further stopping state. Account for the ledger's execution_ref and stop_unconfirmed and physical ownership of the Job together.

markUnresponsiveFor compares the target Job against active under lock. If the old Job has returned and another Job has been acquired, it neither marks nor cancels the new Job. Atomic gates in a fake runner force two orderings. One marks the old Job before return. The other marks and collects after return and acquisition of the next Job. Both were tested. Remove the null-target case that could leave an unresettable flag during an idle wait.

### Fatal shutdown

In main, register the final collection defer before the defers for runtime.beginShutdown, terminal recover/finishPresentation/leave, audio stop, and gamepad and window shutdown. Reverse execution order completes these independent cleanups before assessing collection failure. After output, UTF-8 console, and resize cleanup, call host_task_stop.abort. If audio fails to stop, call abortIncomplete as well. Use the same diagnostic, “error: runtime resources remain active: task worker stop unconfirmed or collection limit exceeded”, and exit code 1 throughout. This follows the existing cleanup and exit code policy for fatal errors due to remaining runtime resources.

abort calls C exit, bypassing Zig defer cleanup of VM, Storage, and Queue. C exit runs atexit handlers and flushes stdio, including on POSIX. The worker may still be running. This implementation cannot guarantee safe access by those handlers to retained task resources. This round documents the limitation without switching to _exit or executing a process termination test.

## Changes outside the assigned area and effects on ordinary paths

Changes to task_schedule_host from integration task 1387 and task_queue from ownership task 1366 align them with shutdown. task_reap, host_task_reap, and main are integration points for 1374. runtime_test and both test files handle registration and verification. Other core modules remain unchanged.

Ordinary-path changes consist of the per-execution interpret/include/runEntry hooks in main, the pre-restoration hook for embedded images, and the shutdown defer added in 1374. This integration revised their termination conditions and fatal handling. Ordinary VM instruction execution, State layout, comptime worker selection, cancellation checkpoints, and worker allowlist remain unchanged. No periodic per-instruction cancellation checks were added.

Reaper remains unbound at product startup. Users who do not use tasks retain the unbound hooks. Task 1379, which implements public words, will connect stable Host/Queue/Reaper addresses, Disposal and retirement of WAIT references, and bind/unbind lifetimes. This work adds no public Forth words or public errors.

## Tests and results

Run in PowerShell with Zig 0.17.1. Set ZIG_GLOBAL_CACHE_DIR to the worktree's .zig-global-cache, already covered by .gitignore. The first attempt using the default cache failed with manifest_create AccessDenied. Intermediate runtime tests exposed a mismatch in the deadline for retained collection references and a waiting deadline calculated from the wrong baseline in a test advancing the clock for cancellation diagnostics. Unified the decision under the dedicated shutdown deadline, expressed the waiting deadline relative to submission, and reran verification.

| Command | Final result |
|---|---|
| zig build test | Passed, exit code 0 |
| zig build test -Ddebug=false | Passed, exit code 0 |
| zig build runtime-test | Passed, exit code 0 |
| zig build -Dtarget=x86_64-linux | Passed, exit code 0 (cross-build) |
| zig build -Dtarget=aarch64-macos | Passed, exit code 0 (cross-build) |
| zig fmt --check (9 changed Zig files) | Passed, exit code 0 |
| git diff --check | Passed, exit code 0 |

Before additional fixes, the runtime suite had 117 passes and 5 skips out of 122 tests. Results after the additional fixes appear at the end.

Host wait tests limit iterations to 10,000,000 and return error.Timeout on exhaustion. Worker collection in defer explicitly panics at the same bound. Release the fake runner's stop gate through defer. The iteration count provides no real-time guarantee or measurement.

## Outstanding checks

- Execution on Linux and macOS hardware was pending here and completed later. Claude on a separate machine handled Linux execution.
- Actual timing targets including 10 ms stopping, 100 ms collection, 60 Hz, and 1 ms management per pass were checked later. This round included no speed or timing measurements.
- Execution tests excluded an actually unresponsive VM, fatal exit(1), and concurrent operation of atexit and a worker. Fatal exit(1) was tested later in [the 1376 record](TASK_CONTROL_IMPL_1376.md).
- Public words, production Reaper integration, and lifetime integration with actual WAIT and copy clients belong to 1379 onward.

## User decisions

These fixes require no new decision. They implement continued execution after REPL errors, ABORT, and QUIT, cleanup only on BYE and explicit owner exit, and Busy for full restoration while active.

There were no Git writes, commits, branches, tags, pushes, or tque edits.

## Additional fixes after integration review (2026-11-24)

Findings 1–4 were verified against source and corrected. Finding 5 confirmed an existing contract.

- src/main.zig — Move shutdown defer registration so collection failure terminates the process before releasing the VM, Storage, images, files, or runtime that the worker might reference. Preserve independent resource cleanup order on ordinary success. reportDiagnostic suppresses the HostFailed message for shutdown hook failure in favor of one final exit diagnostic.
- src/host_task_reap.zig — Add an internal shutdown failure latch and endFailed accessor. Reset on bind. No new public Forth words or errors.
- src/core/task_reap.zig — Set the 100 ms owner exit deadline at the first begin. Repeated begin calls leave it fixed. After the deadline, return stop_unconfirmed for any remaining nonterminal state, execution reference, or internal reference. Global shutdown continues to use Host.shutdown_deadline.
- src/tests/task_schedule_host_test.zig — Return error.Timeout at the awaitResult iteration bound.
- src/tests/task_reap_test.zig — Check unbound interpret and restore calls and restored word results, the stale cancellation deadline before owner exit, instants just before and exactly at the new deadline, retained internal references, collection after delayed reference release, and the BYE failure latch. Use injected clock readings without timing measurements.

STATE_MACHINE sections 5.1–5.3 require exhaustion of internal references such as copies and waits before collection and separately diagnose stalled collection after terminal reporting. When references remain in internal_refs because Disposal.retire is null or fails to drop them, count resources as retained even after termination and join. Although distinct from inability to confirm stopping, the existing internal value Progress.stop_unconfirmed still covers collection failure. Keep references even beyond the deadline without forcibly releasing them. Collection can proceed after their release.

After confirming termination, Host.collect calls ledger.release if external_valid and then ledger.collect. Thus even when remaining internal references give ReferencesRemain, the external ID has already been invalidated. For nonterminal entries, ReferencesRemain precedes release. This fix leaves that contract unchanged.

Changes outside the assignment are limited to main's shutdown order and diagnostics, diagnostic integration with host_task_reap, and the designated tests. All were necessary for these findings. Additional ordinary-path changes are limited to comparing HostFailed and reading the internal latch when displaying errors. Ordinary VM execution, the comptime worker path, cancellation checkpoints, and the allowlist remain unchanged. No further decisions were required. Hardware testing of actual fatal exit and terminal restoration, Linux/macOS runs, and real-time requirements were pending here and later marked for omission.

### Verification after additional fixes

Run from PowerShell with the worktree's .zig-global-cache. Every command below exited with code 0.

| Command | Result |
|---|---|
| zig build test | Passed |
| zig build test -Ddebug=false | Passed |
| zig build runtime-test | Passed (also rerun after the final change to main) |
| zig build -Dtarget=x86_64-linux | Passed. Execution followed later. |
| zig build -Dtarget=aarch64-macos | Passed. Execution followed later. |
| zig fmt --check src/main.zig src/host_task_reap.zig src/core/task_reap.zig src/tests/task_schedule_host_test.zig src/tests/task_reap_test.zig | Passed |
| git diff --check | Passed (line-ending conversion warning) |

The final git status --short follows. The Git index was left unchanged. Only this document and the 5 files listed in the fmt command above were edited in this round.

```text
AM docs/development/TASK_CONTROL_IMPL_1374.md
AM docs/development/TASK_CONTROL_IMPL_1375.md
MM src/core/task_queue.zig
AM src/core/task_reap.zig
UU src/core/task_schedule_host.zig
AM src/host_task_reap.zig
A  src/host_task_stop.zig
MM src/main.zig
MM src/runtime_test.zig
AM src/tests/task_reap_test.zig
MM src/tests/task_schedule_host_test.zig
```
