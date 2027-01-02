# Task 1371 — Task control 03-D scheduling

English · [日本語](TASK_CONTROL_IMPL_1371.ja.md) · [Index](README.md)

## Scope of fixes and review

All 5 findings from the 2026-11-24 follow-up review were verified against the source and addressed. None was rejected as incorrect. This round changed 3 files.

| File | Highlights |
|---|---|
| `src/core/task_schedule.zig` | Added proposed replacement at the original FIFO position, proposed cancellation of a running request, stream generations, distinct wait outcomes, and input limit constants. |
| `src/tests/task_schedule_test.zig` | Adapted 7 existing tests to the API and added 3 tests covering replacement during continuous I/O, cancellation of running requests and generations, and the 3 wait outcomes (10 tests total). |
| `docs/development/TASK_CONTROL_IMPL_1371.md` | Records the revised contract, verification results, and handoff to 03-F. |

The existing normal execution path, State layout, `src/forth.zig`, and worker instruction path remain unchanged. This work adds no periodic per-instruction cancellation checks, public Forth words, stack effects, or public errors. The test import in `src/forth_test.zig` from the original implementation remains intact. Because numerous changes and untracked files from other tasks were present at the start, this round covers only the 3 files above.

## Design choices and rationale

Sources checked were section 10 of the detailed plan, section 8 of the approach decision, the user decision dated 2026-11-24 in the decision record, state machine 1363, section 9 and W16 of wait registration 1368, and usage conditions G1/T1. The scheduler remains a pure decision API with no allocations. It owns no actual queues, ledgers, VMs, OS waits, or threads. `turn` reads the injected Clock once and propagates clock errors. The host performs the actual operations and synchronization.

### 1. Replacement position and fairness

The previous implementation returned only the waiting ID from the same stream and specified appending its replacement to the tail. The review correctly noted that continuous I/O additions and game replacements could repeatedly push it back to the tail.

`Admission.placement.replace` returns the old ID and queue index. Replace the item in that position only for a matching kind and stream. Keep the FIFO position and take the input, ID, and deadline from the new request. After reserving resources, the host commits the change using a consistent view of the queue and exclusive acquisition. Preserve the old item on failure.

The test starts with `[io1, io2, io3, g]`. After each I/O dispatch, add another I/O item and replace the game request 3 times. Verify that the game advances from its original position to the head and the latest game ID becomes eligible for dispatch after 3 I/O dispatches. This deterministic ordering test cannot establish a 50 ms real-time bound.

### 2. Running cancellation and result freshness

Pass the ID, kind, and stream of the one running item through `Submission.running`. Accepting a game/TUI request of the same kind and stream returns the running item's old ID in `Admission.cancel_running`. Get the old waiting ID from `placement.replace.id`. Proposed cancellation only requests a change. The state machine still determines terminal state and the worker may continue running.

The host supplies the current generation of each stream in `Submission.current_generation`. For an accepted game/TUI request, return the current generation plus 1 in `Admission.generation`. The host stores this generation on the request and its result and checks it against the current generation of the same stream with `resultIsCurrent` before publication. Advance the generation even when only a stale completed result remains, with nothing waiting or running. Leave running requests of another kind or stream alone. I/O is exempt from replacement, generation advancement, and same-stream cancellation.

Backpressure and policy refusals return neither a generation nor cancellation. At the u64 generation maximum, return `ResultOutOfRange` without wrapping. This existing internal error assigns no public number. Never reset or reuse a stream generation while old results might still arrive. The initial current generation is 0.

Commit placement, the current generation update, and cancellation request as a single operation at the host synchronization boundary. Preserve everything on failure. Recheck result publication at the same synchronization boundary as submission acceptance. This module owns no state. Integration code connects actual cancellation tokens and result publication.

### 3. Distinguishing wait outcomes

Replace the ambiguous `sleep_until: ?Instant` with the following distinct outcomes in `Decision.next`.

| Result | Condition and meaning |
|---|---|
| `run_again` | Work remains, removal or dispatch is proposed, or a deadline has arrived. Start another pass without an OS wait. |
| `sleep_until(Instant)` | No work remains. Wait until the earliest queue or host internal deadline. |
| `wait_for_wake` | No work or deadline remains. Wait for a wakeup signaling new work, a change in capacity, or another event. |

Both waits require probing every condition and rechecking the wake generation after terminal updates. The host supplies absolute deadlines for notification failure recovery, cancellation, collection, decoding, painting, or other internal work as needed. Preserve each deadline across wakeups. A read suppressed because a buffer is full cannot by itself justify a busy loop.

### 4. Finite limits

Set the 16 completion records limit in `Limits.completion_records` and the 16 deadline records limit in `Limits.deadlines`. Both are independent of `Limits.notifications` for accepting completion notifications.

| Per-pass limit | Value |
|---|---:|
| Full scan of waiting items | 4 entries |
| Input completion records | 16 entries |
| Completions selected for copying | 4 entries |
| Total result and diagnostic copies | 16 KiB combined |
| Completion notifications accepted | 16 entries |
| Each other source | 8 events each |
| Reads for computation and draining other output | 16 KiB each |
| Absolute deadline inputs | 16 entries |
| Proposed handoff to worker | 1 item |

Retain the policy of rotating the starting scan position among input, I/O reads, output draining, completion, painting, cancellation, and collection. Give each source an independent bounded allowance. The host retains partial copy positions. Publish only after copying and validating the final piece. These limits alone cannot establish response or processing times.

## Tests and results

Run with PowerShell and Zig 0.17.1. Process environment variables `ZIG_GLOBAL_CACHE_DIR` and `ZIG_LOCAL_CACHE_DIR` placed caches in `.zig-global-cache` and `.zig-cache` inside the worktree. No speed or timing measurements were taken. Performance evaluation excludes elapsed times in standard build summaries.

| Command | Result |
|---|---|
| `zig build test --summary all -j2` | Exit 0, 23/23 steps succeeded. Core 1258 passed and 10 skipped. |
| `zig build test -Ddebug=false --summary all -j2` | Exit 0, 23/23 steps succeeded. Core 1185 passed and 83 skipped. |
| `zig fmt --check src/core/task_schedule.zig src/tests/task_schedule_test.zig` | Exit 0, no diagnostics. |
| `git diff --check` | Exit 0. Only an LF-to-CRLF warning for `src/forth_test.zig`, already changed at the start. |

Core tests ran in both configurations. All 10 scheduler tests, including the 3 additions, passed. Other runs had cached results and are excluded from the count of fresh executions. This round excluded builds with word sets disabled. The module refers only to Clock and Instant from runtime_base and adds no dependencies on word sets or State. Since `git diff --check` excludes untracked files, the 3 affected files were also checked separately for trailing whitespace.

## Outstanding checks and handoff

As finding 4 notes, `worker` and `result_dependencies` currently rely on declarations from the caller. Tests verify rejection based on these declarations alone. They cannot authenticate the caller or enforce prevention of dependency edge creation.

Hand off the following work to the new user-specified task “Task control 03-F” under parent 1051. This work included no tque queries, edits, or registrations.

- Block worker submissions and inter-task result dependencies at the actual entry points.
- Integrate backpressure on a full ledger with resource reservation, submission commit, and release. The 16-entry completion input limit does not implement ledger capacity checks.
- Check whether the combined copy budget of 16 KiB per pass can meet G1's 100 ms submission-to-publication goal. Include input copying, result validation, and application of the result.

Integration of actual queue replacement, cancellation tokens, generation retention and result publication, claim races, fresh VMs, Snapshot invalidation, common Wake, OS waits, probing all conditions, actual I/O, painting, and collection was pending at this stage and checked later. The host must maintain 1 worker slot, consistent input with no duplicate IDs or multiple waiting items from the same stream, and synchronized generations. Real-time deadlines, 60 Hz, 1 ms management per pass, 10 ms cancellation, and 100 ms collection remained to be verified.

Finalizing and publishing the approach, public Forth words and error values, and VM reuse remain deferred. The current fixes require no additional user decisions. There were no commits, branches, tags, pushes, tque changes, package creation, or changes outside the worktree.

## Final Git status

HEAD was detached at 35523f6. The full output of `git status --short` below includes existing changes. The 3 files were already untracked, so the listing shows no additions or removals.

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
?? docs/development/TASK_CONTROL_IMPL_1371.md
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
?? src/core/task_schedule.zig
?? src/core/task_snapshot.zig
?? src/core/task_transfer.zig
?? src/tests/task_control_1384_test.zig
?? src/tests/task_control_w1_test.zig
?? src/tests/task_permissions_test.zig
?? src/tests/task_schedule_test.zig
?? src/tests/task_snapshot_test.zig
?? src/tests/task_transfer_test.zig
```
