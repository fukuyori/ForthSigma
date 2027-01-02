# Task control 02-E — State reproduction tests (1367)

English · [日本語](TASK_CONTROL_IMPL_1367.ja.md) · [Index](README.md)

Created 2026-11-24 by Roku. Base 83987a2 in a dedicated detached worktree.

## Changed files and highlights

- `src/tests/task_state_machine_test.zig` adds a test-only Host connecting the ledger, queue, results, and synchronous jobs, and 7 reproduction tests. It exposes no public API.
- `src/runtime_test.zig` registers these tests. Their actual worker, host Wake, and watchdog thread keep them out of the core test root.
- `build.zig` passes build_options, embedded documents, and the existing Core-Math configuration when float is enabled to runtime tests. task_job needs these settings to run a real Forth VM. Application and ordinary core test settings are unchanged.
- This document records scope, choices, verification results, and limitations.

Existing `src/core/task_*.zig` and `forth.zig` remain unchanged. The ordinary execution path has 0 changes and no new per-instruction cancellation checks. No public Forth words or public error values were introduced.

## Design choices and rationale

A test-only Host connects ownership transfers between existing modules, leaving production TaskManager design for later work. Only the host updates the ledger and manages the result Budget. The worker calls task_job and transfers an independent result byte sequence through release/acquire publication in the queue. task_job creates a fresh VM per task.

Synchronization points are immediately after the worker's claim (reading the queue clock), at runner entry, inside EMIT in a test-only VM, after task_job returns but before sealing, after publication of the sealed queue result, and after host terminal acceptance. Use release/acquire operations on atomic flags to control order independently of scheduling or sleeps. Arrange a host win before worker startup or by holding another running task at entry. Arrange a worker win by confirming its claim or arrival at runner entry.

A fake clock supplies the instant just before the waiting deadline and the exact deadline. A separate watchdog thread using a real Wake panics the test process at an absolute 30-second deadline. Monitoring continues during worker release, join, and resource cleanup after an assertion fails. The real clock prevents hangs only. No speed, stopping, collection, or performance measurements were taken.

Inject coalescing by keeping the generation at 0 and lost notifications by making notify return HostFailed. The host polls for recovery independently of notification counts. Also run the existing `task_queue_test.zig` tests for recovery after bounded waits on a real Wake.

## Coverage of the state machine specification

| Item | Reproduction and scope of evidence |
|---|---|
| T01 | Check rollback of ledger reservations and Snapshot references when the queue has 4 waiting items, failed admission of an old version, unchanged input ownership, private created state, and the full 16-entry ledger. Existing checkAllAllocationFailures in task_job_test supplements coverage by injecting failure at every allocation. |
| T02 | Check queued, running, success, failure, cancellation, and nonconsuming terminal queries. |
| T03 | Check repeated cancellation, removal by the host, and cancellation after worker acquisition but before entry. Remove the independence check using the disconnected runtime_token. |
| T04–T06 | T04 and T06 cover 20 orderings (2 entries × 5 boundaries × CANCEL/RELEASE). In 4 additional orderings, a test-only Writer stops EMIT after entry validation in runAsWorker on a fresh VM. Release it after confirming the request flag is true. Check coexistence of success or DivisionByZero with cancel_requested=true. Only these 4 orderings use test-only runVm because EMIT is outside the allowed set of task_job. T05 cleanup failure generation and detection remain open. Remove direct diagnostic injection and check secondary=null. |
| T07–T08 | Reproduce CANCEL → RELEASE, RELEASE → CANCEL, repeated RELEASE, host and worker wins, and the pre-entry check after acquisition. Verify a lower Snapshot reference count, 1 cleanup, and no subsequent runner entry. |
| T09–T10 | Cover the ledger reference contract only. Tasks 1369 and 1372 cover WAIT. Waiter's bool argument models the condition without testing clock and Wake deadlines or interruptions. Remove the deadline arithmetic-only check. |
| T11 | Check a required size of 5 and unchanged destination on insufficient capacity, repeated retrieval, no result on failure or cancellation, and the sequence of acquiring a copy reference, RELEASE, rejection of a new query, existing copy completion, and reference release. |
| T12 | Check owner exit, acceptance of completion, and collection across queued, running, terminal, and released internal records. The caller stops admissions after owner exit. This test Host omits production admission management. |
| T13–T14 | Retain execution and copy references separately to check collect rejection. Hold the runner at a recoverable point to verify diagnosis of an unconfirmed stop, retention of the execution slot and nonterminal state, incomplete join, and deinit rejection. Release the hold, join, and collect. These tests have no direct view of internal VM resources. |
| T15–T16 | Check rejection without changes to the target for a different epoch, serial=0, rolled back, deleted, or released handles, wrong kind, and wrong owner. Verify same-slot reuse and exhaustion after issuing the maximum serial. Existing task_ledger_test supplements detailed check-order coverage. |
| T17 | Check multiple references to one Snapshot, version survival after one release, rejection of new admission after FORGET, and successful execution of an already admitted old version. |
| T18 | Check recovery through polling after notification failure, false on duplicate receipt of the same terminal state, ConflictingTerminal on contradiction, unchanged results, and collection. |
| T19 | Distinguish ResultTooLarge → failed at execution result limit 0 from insufficient RESULT destination capacity, which preserves the terminal state. |
| T20 | Create and collect success, failure, and cancellation across 20 orderings. Verify a fresh VM, worker join, 0 ledger entries, and 1 Snapshot reference on each run. Check transfer.used=0 after destroying Completion. Use std.testing.allocator to detect leaks. |

## Changes outside the assigned area

Only the 4 runtime_module configuration lines in `build.zig` and the registration and explanation in `src/runtime_test.zig` changed. They allow a real Forth VM and real host Wake in the same test without introducing host-only dependencies into Linux core tests. Production modules needed 0 fixes.

## Tests and results

Run with Zig 0.17.1 and Windows PowerShell. Creating Zig's default cache returned AccessDenied. Set ZIG_GLOBAL_CACHE_DIR and ZIG_LOCAL_CACHE_DIR within the worktree. Move the caches under the ignored `.work/` directory after verification. Also create `.zig-cache` for existing host tests that use a fixed path.

The first run exposed two test issues. Corrected the enum type specification and a comparison with a zero-reference record while a WAIT reference was still held. Without the fixed `.zig-cache` path, 15 existing file tests failed. They passed after creating the directory and rerunning.

The final sources including the 7 new tests produced the following results.

| Command | Result |
|---|---|
| `zig build test -j2` | Passed |
| `zig build test -Ddebug=false -j2` | Passed |
| `zig build runtime-test -j2` | Passed |
| `zig build -Dtarget=x86_64-linux -j2` | Passed |
| `zig build -Dtarget=aarch64-macos -j2` | Passed |
| `zig build runtime-check -Dtarget=x86_64-linux -j2` | Passed |
| `zig build runtime-check -Dtarget=aarch64-macos -j2` | Passed |
| `zig fmt --check build.zig src/runtime_test.zig src/tests/task_state_machine_test.zig` | Passed |

## Outstanding checks and user decisions

Linux and macOS execution were pending at this stage and checked later. Cross-build success alone cannot establish execution success. Linux execution was handed off to a separate machine.

Later work covers production WAIT registration, the public API, TaskManager admission shutdown, combined waits with actual UI, input and I/O, and integration with production cancellation and shutdown cleanup. Waiter models ledger references for tests. Host.accept also handles completion solely for tests. Production acceptance will require separate tests when implemented. T05 cleanup failures remain open. Measurements excluded the overall 128 MiB budget, 64 KiB/native, 10 ms stop, 100 ms collection, 60 Hz, and 1 ms management per pass.

This change requires no new specification decisions. Finalizing and publishing the approach and accepting performance remain separate decisions as previously agreed. No commits, branches, tags, pushes, or tque changes were made.



## Review responses (2026-11-24)

All 6 findings were verified against the source and accepted. In addition to the above, the test starting the worker after the host removes all jobs now verifies entered=false for every job after stop and join. This fix changes only the test file and this document. No production module defect was identified. The normal path has 0 changes.

The following results are from rerunning verification. The previous section records results before the fixes.

| Command | Rerun result |
|---|---|
| `zig build test -j2` | Passed (23/23 steps) |
| `zig build test -Ddebug=false -j2` | Passed (23/23 steps) |
| `zig build runtime-test -j2` | Passed |
| `zig build -Dtarget=x86_64-linux -j2` | Passed |
| `zig build -Dtarget=aarch64-macos -j2` | Passed |
| `zig build runtime-check -Dtarget=x86_64-linux -j2` | Passed |
| `zig build runtime-check -Dtarget=aarch64-macos -j2` | Passed |
| `zig fmt --check build.zig src/runtime_test.zig src/tests/task_state_machine_test.zig` | Passed |

This round also kept caches under `.work/` in the worktree. It included no speed or timing measurements.

## Fix for the hang after integrating 4 tasks (2026-11-24)

These results apply after integrating 1367, 1369, 1373, and 1387 into the main worktree. The earlier results apply to the dedicated worktree.

### Cause and investigation

The test-only VM in 1367 expected `runAsWorker` to reach the output operation in `HELD-ECHO` or `HELD-FAIL` through `EMIT`. Task 1373 connected `task_policy.checkBuiltin` to the allowlist in `task_permissions.policy`, causing rejection of `EMIT` with `InvalidExecutionToken`. The only test exceptions require `builtin.is_test` and `test_host_probes=true` and apply solely to `.` and `KEY-IOR`. The old test used neither exception.

Temporary logging showed that at `ECHO point=4 release=false`, `HELD-ECHO` returned with `failure=error.InvalidExecutionToken vm_entered=false`, after which the watchdog fired. Points 0–3 had progressed. The temporary logging code was removed.

The test file from 1367 matched its original dedicated worktree. Checks also covered the queue changes in 1373 and context and ledger changes in 1387. A cancellation request after sealing, phaseOf, observeStart, and Binding.poll cannot cause rejection before reaching the VM output callback. For submitReplacing from 1387, old=null in this test. Admissions while unresponsive and task_schedule_host are also unused at this boundary. WorkerScope checks host submission and grants no permission for this callback. Keep the Job.acquired atomic integration and the Wake connection from 1369.

### Fix

Production code remains unchanged. In `src/tests/task_state_machine_test.zig` alone, replace the synchronization operation `65 EMIT` with `65 .` and explicitly enable the existing `test_host_probes=true` for this test VM. Preserve the 20 orderings covering success/DivisionByZero, CANCEL/RELEASE, and a hold after VM entry validation. Keep the production task_job entry allowlist unchanged.

Also make `awaitVm` detect a runner return before reaching the callback and return the actual published error. This lets the existing defer release the gate, join, and clean up resources without waiting indefinitely for an unreachable synchronization point. Preserve the fake clock, the gate immediately after acquisition, the admission policy from 1364, cancellation rules from 1373, and the user's design decisions.

### Verification

Run in PowerShell with Zig 0.17.1. Every command used `-j2 --summary all`. The global cache was `.work/zig-global-cache` in the main worktree. Exclude repetitions with cached successful run steps. Where necessary, supply individual local caches with `--cache-dir .work/hang-…` and verify the actual number of executions.

| Command | Final result after integration |
|---|---|
| `zig build test` | All 3 full runs exited 0, 23/23 steps, 1575 passed and 31 skipped (1606 total). |
| `zig build test -Ddebug=false` | All 3 runs exited 0, 23/23 steps, 1500 passed and 106 skipped (1606 total). |
| `zig build runtime-test` | All 3 uncached runs exited 0, 6/6 steps, 104 passed and 5 skipped (109 total). |
| `zig build -Dtarget=x86_64-linux` | Exit code 0, 13/13 steps |
| `zig build -Dtarget=aarch64-macos` | Exit code 0, 11/11 steps |
| `zig build runtime-check -Dtarget=x86_64-linux` | Cross-compilation including updated tests succeeded, 6/6 steps |
| `zig build runtime-check -Dtarget=aarch64-macos` | Cross-compilation including updated tests succeeded, 6/6 steps |
| `zig fmt --check src/tests/task_state_machine_test.zig` | Exit code 0 |
| `git diff --check` | Exit code 0 |

Execution logs were saved as `.work/runtime-hang-test-fresh-1.log`, `runtime-hang-test-{2,3}.log`, `runtime-hang-test-nodebug-{1,2,3}.log`, `runtime-hang-runtime-1.log`, and `runtime-hang-runtime-actual-{2,3}.log`, all under `.work/`. The reproduction log is `.work/runtime-hang-diagnostic.log`. Cross-build logs also appear in the same directory under `runtime-hang-*.log`.

This round excluded execution on Linux and macOS, measurements of performance, stop and collection times, tque changes or measurements, and Git add, commit, stash, reset, checkout, tag, and push. Each dedicated worktree was accessed read-only. The new notes and test changes were left unstaged.
