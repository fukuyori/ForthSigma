# Task control 02-D — Submission queue and completion storage (1366)

English · [日本語](TASK_CONTROL_IMPL_1366.ja.md) · [Index](README.md)

Created 2026-11-24 by Roku.

## Changed files and highlights

- `src/core/task_queue.zig` adds the internal API, configurable FIFO with 4 waiting slots by default, a single worker, JobRunner, per-item completion storage, cancellation, RELEASE, owner exit, expiry, retention when a worker cannot stop, shutdown, and join.
- `src/tests/task_queue_test.zig` adds tests with a fake runner, a fake clock, notification failure injection, competing claims, lifetimes, and shutdown.
- `src/forth_test.zig` adds a one-line import for these tests. fmt also normalized line endings. Existing imports from other tasks were retained.
- Added this report.

Many tracked changes and untracked files were already present. This work builds on them. Only part of the diff against Git HEAD belongs to 1366.

## Design choices and rationale

### Ownership and mutual exclusion

`Queue(capacity)` assumes 1 host thread and 1 worker. `DefaultQueue` holds 4 waiting jobs in addition to the 1 running job. The host and worker take jobs under the same atomic gate so only one side receives the queue reference. Call the runner, cleanup, and common notification callbacks outside the gate. The critical section covers queue movement and brief state operations. VM execution and data transfer run outside it.

When the host removes a job for cancellation, the same call seals the cancellation result. On the next host pass, `poll(job)` publishes it with a release store and notifies the common Wake. If the worker claimed the job first, only set the cancellation token. The worker checks the token before execution. Once the runner starts, its return determines the result. A pending request cannot convert success or failure to cancellation. Neither a repeated query nor cancellation changes an established terminal state.

`release` invalidates external access and follows the cancellation path. `stop` closes admissions, invalidates external access to waiting and running items, and requests cancellation of the running item. Retain claimed items and their result storage. The subsequent integration layer owns public handle identity and owner checks and the complete ledger. This queue keeps no duplicate public handle table.

### Results and references

`JobRunner` returns success, failure, or cancellation, an internal reason, and an internal value. These are private to the implementation. The caller owns the context holding the result and diagnostic buffers. This module adds no copies or allocations. `cleanup_fn` drops the execution-side references to the input and Snapshot exactly once. Call it when the host removes a waiting job or after the runner returns. This callback must keep the Job itself, stored result, and notification target alive.

After writing completion data and performing cleanup, publish the ready flag with a release store and notify the common WakeOps. The host reads the result after an acquire load and accepts it exactly once into the host-only terminal field. The worker leaves the host ResourceTable untouched. Latch notification failure in `notification_failed` and recover through `poll` independently of the presence or number of notifications. Existing WakeOps and subsequent task 1369 own the common Wake generation and OS registration.

Keep Queue, runner context, and notification context at stable addresses from start until join completes. Keep each accepted Job alive at least until `poll` receives its terminal state. Retain stored result memory while anyone uses it. Use a new Job for every resubmission. Never reinitialize and resubmit a previously used Job. Even after external invalidation, preserve the Job in the internal ledger and continue polling it.

### Deadlines

The injected Clock and common WakeOps callbacks must be callable from both host and worker. At submission, convert the timeout to an absolute deadline with `Clock` and `Deadline.afterMilliseconds`. Per-use defaults are G1=50, G2/T1=100, and I1=200 ms. submit can set an individual timeout. Reject negative values for indefinite waits. A value of 0 expires immediately.

The host's `expire` scans the entire queue and claims expired items exclusively. Process later expired items even if the head is still within its deadline. The worker checks the same clock after claiming a job and before starting the runner. Expired work never reaches the runner. The result `failed / queue_expired` distinguishes expiry from cancellation, runner failure, and clock failure. This internal representation permits resubmission without deciding public states or numeric errors. A clock failure gives `failed / clock_failed` and ends the wait.

On every pass, the host polls all internal Jobs and includes `nextDeadline` when determining the earliest common wait deadline. Queries in that pass can receive cancellations and expirations even without notifications. Establishing a real-time guarantee of main-loop polling and publication within 10 ms requires integration tests such as 1371.

### Stopping and notification targets

The worker requests a fixed 1 MiB OS stack to fit the 4 MiB allowance for OS stacks and related resources in the usage conditions. Adequacy with a real VM and actual OS reservation sizes were pending at this point. Windows and Linux were measured later. On 2027-01-01, macOS measurements showed maximum increases from startup of 92.1 MiB in reserved memory and 87.3 MiB in DIRTY+SWAP, within 128 MiB (tque 4685). The worker waits for jobs on a dedicated Wake, leaving the host's common Wake untouched. Limit each idle wait to 10 ms of real time so the worker rechecks stop requests even if dedicated Wake notification fails. This deadline applies only during idle waits. Use the injected Clock for job queue deadlines and a fake clock in tests.

When diagnosing an exceeded stop deadline, the host calls `markUnresponsive`. Subsequent submit calls return `WorkerUnresponsive`, distinct from full and shutdown. Keep existing waiting items out of execution and retain the running slot with associated references. The flag alone cannot establish success, cancellation, or a stopped state. The host can use stop to advance cancellation of waiting items.

`joinIfStopped` returns false without entering a blocking join when it cannot confirm the exit flag. Once confirmed, perform the actual join and wait until the worker releases all references, including those for the final notify. deinit rejects an outstanding join or unprocessed queue. It neither detaches nor forcibly terminates the worker. The host monitors and diagnoses the stop deadline itself.

## Impact on existing paths

Ordinary Forth execution, runAsWorker, and instruction dispatch are unchanged. There are no new periodic cancellation checks per instruction. The addition to existing files consists of a single import in the test root. The module remains separate from the executable application. It introduces no public Forth words, stack effects, or public error numbers.

## Tests and results

Run in PowerShell with Zig `0.17.1`. Set the following environment variables during execution to confine caches to the worktree.

```powershell
$env:ZIG_LOCAL_CACHE_DIR = Join-Path $PWD '.task1366-cache'
$env:ZIG_GLOBAL_CACHE_DIR = Join-Path $PWD '.task1366-global-cache'
```

Creating the default cache initially failed with `AccessDenied`. After setting the environment variables, compilation proceeded. An existing host test then failed to create a file because the parent directory of its fixed path `.zig-cache/...` was missing. After creating `.zig-cache` in the worktree, rerun each configuration in turn. The tests themselves retain their original requirements.

All checks below passed with exit code 0 for the initial implementation.

| Command | Result |
|---|---|
| `zig build test -j2` | Passed |
| `zig build test -Ddebug=false -j2` | Passed |
| `zig build test -Ddebug=false -Dfloat=false -Dfiles=false -Dgraphics=false -Daudio=false -Dextension=false -j2` | Passed |
| `zig fmt --check src/core/task_queue.zig src/tests/task_queue_test.zig src/forth_test.zig` | Passed |
| `git diff --check` | Passed |

All 6 new tests in the initial implementation passed in the 3 configurations above. `-j2` specifies build parallelism without affecting test coverage. After verification, the local cache moved to `.zig-cache/task1366-local` and the global cache to `.zig-global-cache`, both already ignored. Git settings and ignore rules remained unchanged.

The 6 new tests cover the following cases.

1. A full queue, publication of host cancellation on the next pass, RELEASE, the G1 deadline boundary, and cleanup without execution.
2. Hold worker acquisition at a synchronization point in a fake runner. Repeat host acquisition of the following item and cancellation during execution 256 times. Even when every notify fails and events coalesce without a generation change, poll retrieves all results. Check that success is preserved and cleanup runs 512 times.
3. The initial test repeated a race between cancellation and worker acquisition 1024 times. Review fixes replaced it with a synchronized test forcing both outcomes (see below).
4. Check the distinct rejection after diagnosing an unresponsive worker, continued incompletion before stopping, retention equivalent to RELEASE during execution, owner exit while waiting, and join after return.
5. Check per-item deadlines, a later deadline of 0, the earliest deadline, clock failures, and defaults by use case.
6. Check worker expiry without a host expire call and preservation of runner failure, cancellation returns, and diagnostic values following a cancellation request.

Each test has a 20-second deadline enforced by an independent watchdog thread. If the gate, runner, or join stalls, the watchdog ends the test process with failure. The deadline prevents hangs and provides no speed or latency measurements.

## Outstanding checks

Integration with the execution function from 1362, actual Snapshot and VM references, ledger 1364, diagnostics 1365, common wait 1369, and polling 1371 is still pending at this point. Fake-runner cleanup counts cannot demonstrate actual Snapshot release or VM destruction. This work measured neither speed nor timing, including the 10 ms cancellation publication, 100 ms collection, real submission-to-publication times by use case, or additional memory budget. The design provides no forced stop for a runner stuck in native code. Tests simulate an unresponsive worker by holding the return at a synchronization point and explicitly releasing it after checks.

## User decisions

Final adoption and publication, public word names, stack effects, and error numbers remain deferred. This internal API settles none of those decisions. Existing decisions on 1 worker, 4 waiting jobs, old Snapshot rules, and a fresh VM per task still apply. No specification change in this module requires a new user decision.

## Final Git status

The work involved no commits, branch creation, tags, pushes, or tque changes. The complete git status --short output below includes changes present at the start. Task 1366 concerns the 4 files listed at the beginning.

```text
 M docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md
 M docs/design/CORE_EXTENSION_DETAILED_DESIGN.md
 M docs/plans/CORE_EXTENSION_PLAN.md
 M docs/reviews/CORE_EXTENSION_WORKER_STATE_AUDIT.md
 M docs/README.ja.md
 M docs/README.md
 M docs/plans/TASK_CONTROL_PLAN.md
 M docs/validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md
 M src/core/defs.zig
 M src/core/dictionary_image.zig
 M src/core/error_reporting.zig
 M src/core/exception_registry.zig
 M src/core/image_append.zig
 M src/core/image_restore.zig
 M src/core/words_system.zig
 M src/forth.zig
 M src/forth_test.zig
?? docs/validation/TASK_CONTROL_ACCEPTANCE.md
?? docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md
?? docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md
?? docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md
?? docs/validation/TASK_CONTROL_CONFIG_MATRIX.md
?? docs/plans/TASK_CONTROL_DETAILED_PLAN.md
?? docs/development/TASK_CONTROL_IMPL_1359.md
?? docs/development/TASK_CONTROL_IMPL_1360.md
?? docs/development/TASK_CONTROL_IMPL_1361.md
?? docs/development/TASK_CONTROL_IMPL_1366.md
?? docs/development/TASK_CONTROL_IMPL_1384.md
?? docs/design/TASK_CONTROL_METHOD_COMPARISON.md
?? docs/design/TASK_CONTROL_METHOD_DECISION.md
?? docs/development/TASK_CONTROL_PROTO_1352.md
?? docs/development/TASK_CONTROL_PROTO_1353.md
?? docs/development/TASK_CONTROL_PROTO_1354.md
?? docs/development/TASK_CONTROL_PROTO_1355.md
?? docs/development/TASK_CONTROL_PROTO_1356.md
?? docs/spec/TASK_CONTROL_STATE_MACHINE.md
?? docs/manual/TASK_CONTROL_USAGE_CONDITIONS.md
?? docs/design/TASK_CONTROL_WAIT_REGISTRATION.md
?? src/core/task_context.zig
?? src/core/task_permissions.zig
?? src/core/task_policy.zig
?? src/core/task_queue.zig
?? src/core/task_snapshot.zig
?? src/core/task_transfer.zig
?? src/tests/task_control_1384_test.zig
?? src/tests/task_control_w1_test.zig
?? src/tests/task_permissions_test.zig
?? src/tests/task_queue_test.zig
?? src/tests/task_snapshot_test.zig
?? src/tests/task_transfer_test.zig
```
## Fixes following review (2026-11-24)

Findings 1, 2, 3, 5, and 6 were verified and addressed. Finding 4 required no change. Only 3 files changed in this round, this report, src/core/task_queue.zig, and src/tests/task_queue_test.zig. The ordinary Forth path and existing files needed no further edits.

- Completion notification — Include a recheck deadline 10 ms ahead in nextDeadline() while running, while notifying, or when notificationFailed() is true. The notification-in-progress flag covers the gap between ready publication and recording notification failure. Recheck immediately on clock or deadline calculation errors. The host observes, polls all internal Jobs, determines the deadline through nextDeadline, then waits on the common Wake. Notification failure remains latched. The host must never ignore it and switch to indefinite waiting. The 10 ms interval has no real-time guarantee.
- Wait errors — Store the original base.Error in worker_failed. Reject new submissions with WorkerFailed. Publish waiting items immediately after cleanup as failed / worker_failed. Once the result is ready, publish sealed and ready inside the gate to prevent partial receipt. Read the cause field either after confirming exit or while holding the gate exclusively. Distinguish this from an owner-initiated Closed. Set the internal injection points worker_clock and worker_wake only before start. Defaults are the real clock and dedicated Wake.
- joinIfStopped returns true before startup. Remove the test helper's shortcut that skipped waiting based on thread presence. Retain the double-deinit guard.
- Move submit's kick after gate release. The waiter observes first and then checks state inside the gate, avoiding a lost wakeup in a race with submission.
- Check cancellation before entry in accordance with the queued-to-running transition in section 3 of TASK_CONTROL_STATE_MACHINE.md. Check an existing request before invoking the entry. After the runner starts, keep a normal result even if cancellation was requested.
- Even after markUnresponsive, repeat idle waits of up to 10 ms after the runner returns. This allows rechecking stop even if the dedicated kick fails. It adds no per-instruction checks during execution. The owner must follow through with stop and join confirmation.

Tests now cover a host deadline wait without notification on a real Wake, recovery from failure of a dedicated kick, worker wait and clock errors, waiting item failure and cause retention, resubmission rejection, and join before startup. Release the runner from the real Wake wait's clock callback and check that the wait times out without notification. The test leaves the exact OS scheduling of the worker unconstrained. Replace the 1024-iteration probabilistic cancellation race with a deterministic test covering host acquisition before startup and worker acquisition after synchronizing at runner entry. Check both outcomes and counts of execution and cleanup. Keep the existing 256-iteration test of both paths and the independent 20-second watchdog deadline.

Integration with the actual VM, host ledger, and wait registration from 1369, and the stop limit on hardware were pending here and verified later. Adoption of the approach, public Forth words, public error values, and VM reuse await user decisions. This round made no further public specification decisions.

### Verification after review fixes

Every command below passed with exit code 0 in PowerShell using Zig 0.17.1. The suite now has 9 tests after replacing 1 of the initial 6 and adding 3. -j2 sets build parallelism.

| Command | Result |
|---|---|
| zig build test -j2 | Passed |
| zig build test -Ddebug=false -j2 | Passed |
| zig build test -Ddebug=false -Dfloat=false -Dfiles=false -Dgraphics=false -Daudio=false -Dextension=false -j2 | Passed |
| zig fmt --check src/core/task_queue.zig src/tests/task_queue_test.zig | Passed |
| git diff --check | Passed |

After verification, review caches moved to .zig-cache/task1366-review-local and .zig-cache/task1366-review-global, already ignored inside the worktree. Git settings remained unchanged. Only the implementation, tests, and this report changed. This round involved no commits, branches, tags, pushes, tque changes, or speed or timing measurements.

The git status --short output after review fixes follows. It includes changes present from the start. The 3 files in scope have remained untracked since the initial implementation.

```text
 M docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md
 M docs/design/CORE_EXTENSION_DETAILED_DESIGN.md
 M docs/plans/CORE_EXTENSION_PLAN.md
 M docs/reviews/CORE_EXTENSION_WORKER_STATE_AUDIT.md
 M docs/README.ja.md
 M docs/README.md
 M docs/plans/TASK_CONTROL_PLAN.md
 M docs/validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md
 M src/core/defs.zig
 M src/core/dictionary_image.zig
 M src/core/error_reporting.zig
 M src/core/exception_registry.zig
 M src/core/image_append.zig
 M src/core/image_restore.zig
 M src/core/words_system.zig
 M src/forth.zig
 M src/forth_test.zig
?? docs/validation/TASK_CONTROL_ACCEPTANCE.md
?? docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md
?? docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md
?? docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md
?? docs/validation/TASK_CONTROL_CONFIG_MATRIX.md
?? docs/plans/TASK_CONTROL_DETAILED_PLAN.md
?? docs/development/TASK_CONTROL_IMPL_1359.md
?? docs/development/TASK_CONTROL_IMPL_1360.md
?? docs/development/TASK_CONTROL_IMPL_1361.md
?? docs/development/TASK_CONTROL_IMPL_1366.md
?? docs/development/TASK_CONTROL_IMPL_1384.md
?? docs/design/TASK_CONTROL_METHOD_COMPARISON.md
?? docs/design/TASK_CONTROL_METHOD_DECISION.md
?? docs/development/TASK_CONTROL_PROTO_1352.md
?? docs/development/TASK_CONTROL_PROTO_1353.md
?? docs/development/TASK_CONTROL_PROTO_1354.md
?? docs/development/TASK_CONTROL_PROTO_1355.md
?? docs/development/TASK_CONTROL_PROTO_1356.md
?? docs/spec/TASK_CONTROL_STATE_MACHINE.md
?? docs/manual/TASK_CONTROL_USAGE_CONDITIONS.md
?? docs/design/TASK_CONTROL_WAIT_REGISTRATION.md
?? src/core/task_context.zig
?? src/core/task_permissions.zig
?? src/core/task_policy.zig
?? src/core/task_queue.zig
?? src/core/task_snapshot.zig
?? src/core/task_transfer.zig
?? src/tests/task_control_1384_test.zig
?? src/tests/task_control_w1_test.zig
?? src/tests/task_permissions_test.zig
?? src/tests/task_queue_test.zig
?? src/tests/task_snapshot_test.zig
?? src/tests/task_transfer_test.zig
```
