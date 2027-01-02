# Task 1365 — Owned buffers for results and diagnostics

English · [日本語](TASK_CONTROL_IMPL_1365.ja.md) · [Index](README.md)

Updated 2026-11-24 by Roku.

## Changed files and highlights

These review fixes cover only 3 files, `src/core/task_results.zig`, `src/tests/task_results_test.zig`, and this document. Changes and untracked files from other tasks were preserved. The test import in `src/forth_test.zig` from the first implementation of 1365 remains unchanged.

## Findings and design choices

All 5 findings were verified in the original source and accepted. None was dismissed as incorrect. The basis was the terminal state, RESULT, and lifetime contracts in `TASK_CONTROL_STATE_MACHINE.md` and the budget in section 4 of `TASK_CONTROL_USAGE_CONDITIONS.md`.

1. Writer.write called reserve/release on the shared Budget and invoked the allocator. Added `WorkerOutput.init` so the owning host reserves and allocates 16 KiB before submission. write now only copies to a private buffer, updates usage, and sets a failure flag. Source comments state that Budget is host-only and has no internal locking.
2. Each write previously reallocated and copied the entire contents. Writes now append to the unused part of a fixed buffer, avoiding copies of previous output. No speed or timing measurements were taken.
3. Replace the assertion in `Budget.release` with a panic on an explicit condition. This detects underflow before subtraction even in ReleaseFast. It signals an internal ownership contract violation without exposing a public error number.
4. `Buffer.copyResult` validates once with `transfer.resultBytes` and copies the resulting slice using allocator.dupe. Allocation failure returns the reservation. The VM and Storage require exclusive ownership until the copy finishes.
5. Move successful output from the `.writer_output` diagnostic to `Completion.output`. Add a caller-supplied secondary argument to `finish`. When a primary execution diagnostic exists, record the Writer failure in its own `writer_failure` field and preserve the secondary cleanup diagnostic.

`Buffer` retains the owned memory and the budget holding its reservation. For Writer, distinguish the initialized slice `bytes` from the entire allocation `allocation`. This keeps unused space private while counting the actual 16 KiB held against the budget. Empty output still retains the reservation. finish transfers memory and reservation to Completion without shrinking or reallocating. The host frees both through Completion.deinit, or through WorkerOutput.deinit if interrupted before finish.

The owning host thread performs all Budget operations, Buffer creation and destruction, and WorkerOutput.init/finish/deinit. Call finish/deinit only after join or equivalent synchronization has returned exclusive ownership to the host. Keep the Writer address stable while State holds it. This component requires no thread-safe allocator. The host-only restriction is a documented contract without type-level thread identification.

Reject an entire write exceeding the output limit and ignore later writes. Keep earlier output in output. A Writer failure alone becomes the primary diagnostic. If a primary execution diagnostic already exists, store the failure in writer_failure. A successful return with a Writer failure becomes failed. A cancelled job remains cancelled. Always keep secondary. Discard partial results on failure or cancellation. Successful output alone creates no diagnostic.

Budget exhaustion and allocation failure in init return errors before submission and restore the reservation. Remove the obsolete writer_budget/writer_allocation cases. Preserve the 512 KiB result limit, 16 KiB diagnostic and Writer limit, and 1 MiB shared diagnostic budget. Retain nonconsuming queries, an unchanged destination on insufficient capacity, and the distinction between an absent result and a 0-byte result. Never duplicate owning values by copying and freeing them twice. The allocator and Budget must outlive the memory they own.

## Existing files and normal path

This round made no further changes to existing files. Only the 2 Zig files created in the initial 1365 implementation changed. The normal execution loop, State layout, src/forth.zig, and task_transfer.zig remain unchanged. There are no normal-path changes, periodic per-instruction cancellation checks, new public Forth words, stack effects, or public error numbers.

## Tests and results

Run from PowerShell with Zig 0.17.1 and ZIG_GLOBAL_CACHE_DIR set to `.zig-global-cache` in the worktree.

The 9 tests cover result boundaries, nonconsuming reads, aggregate limits, discarding partial results, and copying VM results. Additional coverage includes restoring reservations on initial allocation failure, insufficient budget before submission, writing 16 KiB a byte at a time, reservation lifetime for empty and short output, ownership transfer, separation of successful output from diagnostics, simultaneous execution, Writer, and cleanup diagnostics, and cancellation precedence. A real thread writes through Writer while the host operates on the same Budget. Check the output after join. FailingAllocator rejects every allocation after the initial one to verify that write/finish allocate nothing further. Use std.testing.allocator to detect leaks.

| Command | Result |
|---|---|
| `zig build test --summary all` | Exit code 0, 23/23 steps passed. Rerun targets had 1257 passed and 10 skipped (1267 total). |
| `zig build test -Ddebug=false --summary all` | Exit code 0, 23/23 steps passed. Rerun targets had 1184 passed and 83 skipped (1267 total). |
| `zig fmt --check src/core/task_results.zig src/tests/task_results_test.zig` | Exit code 0 |
| `git diff --check` | Exit code 0 |

Both builds reused cached results for some other targets. The core tests included the 9 added or updated tests and reported no failures or memory leaks. The default configuration result is the final rerun after including the 2 additional tests.

## Outstanding checks and user decisions

Integration with the actual scheduler, ledger, notifications, and reference management and enforcement of host-only ownership on every path were pending during this task and verified later. The explicit condition and panic for Budget underflow were checked in source without adding a test for abnormal termination. This round excluded representative word set exclusion builds and measurements of speed, time, or OS memory usage.

No new user decisions are needed. Finalizing and publishing the approach, VM reuse, public diagnostic formats, and Forth words remain deferred. This work involved no commits, branches, tags, pushes, tque edits, package creation, or changes outside the worktree.

## Final Git status

The complete output of `git status --short` follows, including existing changes. Only the 3 files listed at the start were edited for these fixes.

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
?? docs/development/TASK_CONTROL_IMPL_1365.md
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
?? src/core/task_results.zig
?? src/core/task_snapshot.zig
?? src/core/task_transfer.zig
?? src/tests/task_control_1384_test.zig
?? src/tests/task_control_w1_test.zig
?? src/tests/task_permissions_test.zig
?? src/tests/task_results_test.zig
?? src/tests/task_snapshot_test.zig
?? src/tests/task_transfer_test.zig
```
