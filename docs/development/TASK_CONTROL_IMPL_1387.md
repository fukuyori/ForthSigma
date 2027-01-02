# Task 1387 — Task Control 03-F Schedule integration

English · [日本語](TASK_CONTROL_IMPL_1387.ja.md) · [Index](README.md)

Updated 2026-11-24 by Roku. The dedicated worktree is D:/tmp/forthz-1387 at HEAD 83987a2 (detached). Uncommitted changes from the previous implementation were present at the start of this revision.

## Files and key changes

| File | Summary |
|---|---|
| src/core/task_schedule_host.zig (new) | Integrates the actual queue and ledger, FIFO replacement, cancellation, generations, result copying, application and collection. Rejects unknown Jobs with InvalidJob. stage also rejects stale generations |
| src/core/task_schedule.zig | Permission-checked admit and pure propose, owner-specific series and backpressure on a full ledger. The copy budget defaults to 96KiB and is configurable through Input.copy_bytes |
| src/core/task_context.zig | WorkerScope covering the entire worker lifetime and VM-independent context queries |
| src/core/task_permissions.zig | requireHostSubmission rejects submission from an actual worker context |
| src/core/task_ledger.zig | Added worker_failed to QueueFailure. Reverted register changes to restore the 1364 contract |
| src/core/task_queue.zig | Added atomic FIFO replacement, queue observation, acquisition records and worker context. While a stop cannot be confirmed, submissions continue and only acquisition for execution stops |
| src/runtime_test.zig | Registered host-only integration tests |
| src/tests/task_schedule_host_test.zig (new) | 11 integration tests with actual Wake and workers |
| src/tests/task_schedule_test.zig | Updated for pure proposals and checked entry |
| src/tests/task_queue_test.zig | Updated existing tests for acceptance of submissions while a stop cannot be confirmed |
| This document | Records design, review changes, verification and remaining work |

Restored src/tests/task_ledger_test.zig to HEAD. The normal VM instruction execution path, forth.zig, normal instruction loop and State layout are unchanged. No periodic per-instruction cancellation checks, public Forth words, public error numbers or permissions for dynamic execution, exceptions, counted, PAD or DO-family words were added. No third-party code or libraries were added.

## Design choices and rationale

Host is restricted to a single serial host thread. It owns a dedicated Queue and a fixed ledger of 16 entries. Keep Job, Host, Queue and runner context at stable addresses. Workers never receive the ledger. WorkerScope covers initialization, runner execution, cleanup and exit notification, replacing submission permission based on a self-reported flag. Input task_result is rejected after checking its identifier and owner in the actual ledger. This does not track the origin of independent bytes.

Before submission the caller reserves Job, input, Snapshot and other resources. Reserve a created entry in the ledger and publish after successful enqueueing. Failure reclaims the unpublished reservation and preserves the generation and previous request. A ledger with all 16 entries occupied applies backpressure even on replacement because each old ID still occupies an entry until collection.

Only game/TUI requests with matching owner, kind and stream replace a waiting FIFO entry in place. After losing an acquisition race, append at the tail or fail without changes if full. I/O stays FIFO. On acceptance, request cancellation of older requests in the same series in both the ledger and queue. Observe actual acquisition and return to update ledger execution references. Deadline expiry alone never establishes a completed stop.

Generations use a monotonically increasing host-wide stamp. Each record retains its series' current generation to prevent stale generations from reviving when the newest record is collected. stage, copy selection and takeResult check freshness. takeResult returns the result only once after the final copy.

Copy the result and 4 independent diagnostic buffers in stages under one shared budget without concatenating them. Host.copy_bytes defaults to 96KiB and applies to both copyTurn and decide. Pure schedule.decide uses Input.copy_bytes. Copy in ascending ID order, with at most 4 completions. The caller guarantees budget reservations, non-overlap and lifetime for sealed sources and copy destinations and retains them until collect.

## Review responses

1. Accepted. USAGE_CONDITIONS prohibits new execution when a stop cannot be confirmed. The 1364 decision stands — accept submissions and reject only execution starts in that state. Reverted the extra register check and ledger test changes, and removed the equivalent check in admit. submitReplacing accepts waiting entries even then. The queue's unresponsive latch blocks acquisition. Host poll uses expire to time out waiting entries. Tests cover acceptance, no acquisition, expiry and ledger failed status while a stop cannot be confirmed.
2. Accepted. The initial 16KiB came from the implementation. The user had set no such value. Changed to a configurable budget defaulting to 96KiB and tested copying the maximum G1 result with diagnostics in 6 turns. The next section corrects the calculation.
3. Accepted. Host.queue stays fixed after init. No current host API moves waiting items to a new queue. The previous report's “resume with a new queue” described a recovery path that remains to be implemented. Safe queue replacement must preserve waiting items, ledger IDs, generations and deadlines. Never create a replacement VM before confirming return and join of the old worker.
4. Accepted. byJob now returns errors propagated through submit, poll and decide. Tests check InvalidJob from submit and decide with an unknown waiting Job. Even release builds avoid executing unreachable.
5. Accepted. stage checks the generation immediately after find and returns InvalidTransition for a stale generation before validating or retaining buffers. Host itself allocates no buffers, so callers must still reserve them in advance. Tests cover rejection of stale generations by stage.

No findings were dismissed as incorrect.

## Calculating 96KiB per turn and 100ms from submission to publication

These figures describe arithmetic and design allocations only. No speed or time measurements were taken. 1KiB equals 1,024 bytes. At 60Hz, 100ms spans approximately 6 frames. With 1ms of management per 1 frame, the total is approximately 6ms. Additional turns through run_again do not increase this budget.

| Target with no earlier completion | Turns required at the default 96KiB |
|---|---:|
| 512KiB result | ceil(512/96) = 6 turns |
| G1 512KiB result + 16KiB diagnostics | ceil(528/96) = 6 turns |
| 512KiB result + 4 diagnostic buffers of 16KiB each | ceil(576/96) = 6 turns |

Copying G1's 528KiB in 6 turns requires at least 88KiB per turn. The current 96KiB budget allows 5 turns of 96KiB each and a final 48KiB. After 6 turns copying is complete and publication can proceed. The previous 33-turn calculation applied to the old 16KiB budget and is superseded here.

The 6 turns describe copying alone. Meeting the 100ms submission-to-publication target also depends on waiting, input copying, restoration, permission checks, computation, worker result allocation, waking, rendering and earlier completions. Whether management including the 96KiB copy fits each frame's 1ms remains for subsequent acceptance measurements. This assignment excludes speed and timing measurements.

## Edits outside the assigned files and their rationale

Changes to task_context and task_permissions allow querying the actual worker context without self-reporting. Existing cancellation lookup and the allowed word list remain unchanged. The only remaining task_ledger change is an enum addition for worker_failed as a distinct reason from the real queue. register and its unit tests reverted to 1364.

task_queue changed to support atomic replacement, observation, acquisition records and submission while a stop cannot be confirmed. Corresponding queue tests now expect acceptance. Host-only tests are registered solely in runtime_test, keeping host modules out of the core test root.

## Tests and execution results

The table records verification from PowerShell with caches in the working tree. The first runtime-test could not start because manifest_create returned AccessDenied in the default global cache. It was rerun with ZIG_GLOBAL_CACHE_DIR set to .zig-cache/global-review inside the working tree.

| Command | Result |
|---|---|
| zig build test --summary all | Exit 0, 23/23 steps succeeded. New runs had 1317 passes and 13 skips (core 1268 passes and 10 skips, runtime 49 passes and 3 skips). Host was cached |
| zig build test -Ddebug=false --summary all -j2 | Exit 0, 23/23 steps succeeded. New runs had 1195 passes and 83 skips. Host/runtime were cached |
| zig build runtime-test --summary all -j2 | Exit 0, 5/5 steps succeeded. Final invocation was cached. The test above ran runtime on the same final sources with 49 passes and 3 skips |
| zig build -Dtarget=x86_64-linux --summary all | Exit 0, 13/13 steps succeeded. Main binary cross-built only |
| zig build -Dtarget=aarch64-macos --summary all -j2 | Exit 0, 11/11 steps succeeded. Main binary cross-built only |
| zig build runtime-check -Dtarget=x86_64-linux --summary all -j2 | Exit 0, 5/5 steps succeeded. Final integration tests cross-compiled only |
| zig build runtime-check -Dtarget=aarch64-macos --summary all -j2 | Exit 0, 5/5 steps succeeded. Final integration tests cross-compiled only |
| zig fmt --check (all 10 modified Zig files) | Exit 0, no diagnostics |
| git diff --check | Exit 0, no whitespace errors. Only LF→CRLF warnings |

Zig version was 0.17.1. Logs are in .zig-cache/review-*.log. Counts of new runs exclude cached results. debug=false is the project's -Ddebug switch. Build Summary reports debug optimization. This run provides no independent Release optimization test.

During revision, runtime-test exposed a compilation error for an undeclared identifier after a bulk test variable rename reached another test. Restoring the variable name in that test allowed the full tests, runtime-test and cross-compilation above to pass. No speed or time measurements were taken.

## Pending checks and decisions for the user

- Linux and macOS initially reached cross-compilation only. Execution was verified later. Claude on another machine handles Linux execution.
- Full acceptance was pending and later completed. It combines actual host providers, probes, shared Wake, OS waits and paint with public Forth entry points and task_job's fresh VM, Snapshot, transfer and permission checks.
- Host-level recovery after failure to stop remains follow-up work. The current implementation accepts waiting requests in the old queue and lets them expire. It cannot migrate them to a new queue.
- Measured compliance with 60Hz, management at 1ms/frame, submission to publication in 100ms, request to stop in 10ms, collection in 100ms and 128MiB additional memory was pending and verified later. (For the 128MiB limit, macOS measurements on 2027-01-01 showed maximum increases from immediately after startup of 92.1 MiB in reserved memory and 87.3 MiB in DIRTY+SWAP, within 128 MiB. See tque 4685.)
- This revision restores existing decisions and requires no further specification choice. Implementing recovery and deciding how to handle budget overruns in acceptance measurements remain open. Changes to the usage conditions themselves require Lemon's decision.

No commits, branch creation, tags, pushes, tque changes, edits outside the working tree or speed or timing measurements were made.

## Final Git state

HEAD remains detached at 83987a2. There are 8 modified and 3 new files.

```text
 M src/core/task_context.zig
 M src/core/task_ledger.zig
 M src/core/task_permissions.zig
 M src/core/task_queue.zig
 M src/core/task_schedule.zig
 M src/runtime_test.zig
 M src/tests/task_queue_test.zig
 M src/tests/task_schedule_test.zig
?? docs/development/TASK_CONTROL_IMPL_1387.md
?? src/core/task_schedule_host.zig
?? src/tests/task_schedule_host_test.zig
```
