# 1354 — Explicit Snapshot prototype (review revision)

English · [日本語](TASK_CONTROL_PROTO_1354.ja.md) · [Index](README.md)

This prototype record informs the choice of method in 1357. Adoption remains open. The target is a dedicated Windows worktree using Zig 0.17.1 at detached HEAD `35523f676836134c4fbaed19e3d01d2a23ec2a92`. Commands verified both HEAD and detached status during this revision.

## Assumptions and changed files

G1 provisionally rejects dynamic execution (EXECUTE, .execute Op, .local_execute, DEFER, DOES>, CATCH/THROW), avoids the counted path in workers and excludes PAD from the allowed set. The specification remains open. Tests perform limited entry validation and check that the counted condition is false (`src/tests/task_snapshot_proto_test.zig:32`, `:54` and `:185`).

- `src/tests/task_snapshot_proto_test.zig` — Revised the previous 4 tests and added 1 test for residual state (`:81`, `:122`, `:163`, `:185` and `:207`).
- `src/forth_test.zig:4` — Registered in the test suite by the previous prototype. Unchanged in this revision.
- `docs/development/TASK_CONTROL_PROTO_1354.md` — Updated this report.

Left existing changes to `docs/plans/TASK_CONTROL_PLAN.md` and other untracked documents untouched. Production src and build.zig were unchanged. No commits, branch creation, pushes, tque operations, external data access or file changes outside the working tree occurred.

## Review and implementation of 8 findings

No finding was dismissed as incorrect. The table below classifies residual state individually. Some items beyond Tcl result/event are also cleared.

1. After the main VM executes `9 V ! : ENTRY 999 ;`, a new test allocates a fresh worker `late` and calls restoreFresh on the old bytes. It checks V=7 and ENTRY=50. Main has ENTRY=999. The previous check examined only the already restored target and could not establish that old bytes remained restorable after the change (`src/tests/task_snapshot_proto_test.zig:101` and `:106`).
2. Changing V in the worker and checking that main retains V=9 provides a basic check of isolation between separate Storage objects. Concurrent safety and host resources generally require further evidence (`:112`).
3. Added comparisons of word_count and code_start/end, kind and value for all active words to sameCode. It also compares Op kind/value and code_count (`:66`). inline_calls.restore returns immediately when keepsCalls is true, which requires debug enabled and plain_calls (`src/core/inline_calls.zig:73` and `src/forth.zig:1834`). Equality here applies to plain_calls=false. Different plain_calls or other settings may change optimized code. Cross-setting equality was checked later. (On 2026-12-31, restoring with `plain_calls` true left inline expansion unrestored, so definitions with expansions differed. In the example, 27 of 75 `Op` entries differed. Words were identical and the resaved image matched the original.)
4. Separated memory from State/Storage when describing clearing by restore. Added a residual-state test for initialized inactive array elements and representative fields (`src/tests/task_snapshot_proto_test.zig:207`). See the next section.
5. The threading prerequisites, ownership, lifetimes, stack and allocator considerations appear below. They require separate threaded verification.
6. Removed std.debug.print from successful tests. Exit codes and summaries determine this round's results (`:118`). Earlier byte displays and the failed command line associated with stderr provide no evidence for this round.
7. A comment now clarifies that check is specific to the prototype fixture. It has no visited set and rejects cycles solely through the remaining bound (`:28`).
8. Results for the 2 requested configurations appear below.

## Design choices and rationale

Snapshot is an owned byte sequence allocated using encodedSize and saved with encodeImage. Full comparison against a duplicate verifies unchanged bytes after restoration, execution and main VM changes (`src/tests/task_snapshot_proto_test.zig:21`, `:87` and `:115`). The implementation copies neither State by value nor a running continuation.

Restoration applies specializeCall and inline restoration after copying code (`src/core/image_restore.zig:47` and `:85`). Compare restored words and Ops, keeping stored and runtime representations distinct. This fixture also checks for inline guards (`src/tests/task_snapshot_proto_test.zig:95`). Equality across arbitrary definitions and different builtin layouts was checked later. (On 2026-12-31, restoration of 12 groups of definitions including audio libraries in `include/` produced identical `Op` and words for 11 groups. Only `snes-dsp-audio.fs` differed in 10 of 1,885 entries, all conversions of `call` to `call_builtin` targeting the same builtin. `src/core/image_restore_plan.zig` rejects images with a different builtin count or order before restoration.)

Tests restore ENTRY=42 from old bytes even after word ID reuse following FORGET and after MARKER (`src/tests/task_snapshot_proto_test.zig:163`). This leaves old-version invalidation open. The D03 proposal gives Snapshot a unique ID and owning reference and resolves the entry by name inside the Snapshot, including wordlist if necessary. Never carry forward only the main word ID. If destructive changes must prevent new submissions, a dedicated structural epoch could advance at FORGET, MARKER and full restoration boundaries. The proposal avoids monitoring ordinary `!` or relying on image_generation to detect every change. New submissions from old versions, epoch scope and exhaustion remain open for 1357 and 1359 (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:203`).

## What is cleared or retained on reuse

Storage.allocate(false) zeroes memory and data/return/float arrays but only allocates loop_stack, frames and catches (`src/forth.zig:162` and `:177`). Tests read only explicitly initialized elements and avoid uninitialized ones (`src/tests/task_snapshot_proto_test.zig:205`). Default State.init initialization differs from clearing every Storage array (`src/forth.zig:483`).

| Target | Classification and checks after restore | Evidence |
|---|---|---|
| Saved memory range | Overwritten from Snapshot | `src/core/image_restore.zig:55` |
| Unsaved memory outside blocks | restore zeroes it. Observed 0xa5 at data_here+64 become 0 | `src/core/image_restore.zig:50` and `src/tests/task_snapshot_proto_test.zig:138` |
| block buffer | 0xb6 remains. The design also preserves host block state | `src/core/image_restore.zig:49` and `src/tests/task_snapshot_proto_test.zig:140` |
| Unsaved memory with restoreFresh | Deliberate misuse for reuse leaves 0xa5 | `src/tests/task_snapshot_proto_test.zig:136` |
| data/return/float stacks | Depth becomes 0. Elements 101/102/103 above the depth remain | `src/tests/task_snapshot_proto_test.zig:244` |
| loop_stack | loop_depth becomes 0. Inactive index=104 remains | `src/tests/task_snapshot_proto_test.zig:248` and `:252` |
| frames and catches | Inactive pc=106 and frame_depth=108 remain. Checks cover selected elements and fields only | `src/tests/task_snapshot_proto_test.zig:253` |
| random_state | 109 remains | `src/tests/task_snapshot_proto_test.zig:255` |
| source_line/source_kind | The worker-owned fixture string and evaluate remain. Checks of all other source_* fields were omitted by user decision on 2026-12-31 when VM reuse was deferred | `src/tests/task_snapshot_proto_test.zig:256` and `src/forth.zig:272` |
| gfx_input | mouse_x=110 remains. Full field checks were omitted by user decision on 2026-12-31 when VM reuse was deferred | `src/tests/task_snapshot_proto_test.zig:258` |
| pending_key | Resets to null | `src/tests/task_snapshot_proto_test.zig:259` and `src/core/image_restore.zig:28` |
| Tcl result/error_text/event and event_count | forgetHeap clears logical references and counts. Tests check result/error_text/event addresses and event_count | `src/core/tcl.zig:85` and `src/tests/task_snapshot_proto_test.zig:265` |
| Tcl program/input/header | program_length=3, program[0]='x', input_start=2, header_length=1 and header[0]='R' remain. Protocol state is only partially initialized | `src/tests/task_snapshot_proto_test.zig:261` |
| Tcl partial and related state | dropPartial(false) handles partial messages and retains skip. A partial U also affects input information. Direct checks of the partial path were omitted by user decision on 2026-12-31 when VM reuse was deferred | `src/core/tcl.zig:91` and `:96` |
| Image slots and usage | Worker-owned mock image slots and usage are cleared. A null callback skips host release | `src/tests/task_snapshot_proto_test.zig:142` and `src/core/graphics_images.zig:316` |

Thus restore alone cannot clear all unsaved state, leaving the VM reuse stopping condition unresolved. Even fresh Storage offers no guarantee that all loop/frame/catch storage is zero. Tasks 1358 and 1362 need to check all fields and collection after success, failure and cancellation (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:209`). Unchanged Tcl counts in main provide only a basic check of independent State objects (`src/tests/task_snapshot_proto_test.zig:156`).

## Considerations for worker threads

The following design requirements still need evidence beyond this sequential test.

- Construct new dedicated State/Storage/Writer objects for workers. Never copy borrowed references such as source_line from main by value. The current worker helper uses a test-only configuration with a discard write_fn and no other callbacks (`src/tests/task_snapshot_proto_test.zig:12` and `src/forth.zig:272`).
- Capture Snapshot at a safe main boundary. Once published to workers, keep bytes immutable and owned through the final restoration and use. Retain State/Storage through stop, result copying and collection (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:165` and `:183`). Shared publication synchronization, ownership transfer and result collection remain to be implemented.
- Plan is mutable caller-owned workspace borrowing the image and its own workspace. Never share one Plan across concurrent restorations or modify the target between prepare and apply (`src/core/image_restore_plan.zig:11` and `:23`). Check required stack space before placing large State and Plan locals on a worker stack. Thread stack limits and actual startup were checked later.
- std.testing.allocator provides no basis for production thread allocator selection (`src/tests/task_snapshot_proto_test.zig:15` and `:22`). Check the concurrent alloc/free contract, allocation and release threads and object lifetimes for production. Selection of a dedicated or synchronized allocator was checked later.
- Avoid reusing a State with host images simply by nulling its callbacks. releaseAll needs the callback and slots for cleanup, so the contract must reclaim owned resources first (`src/core/graphics_images.zig:316`). Never pass the main Writer because restore also calls physical_key_ops.reset (`src/core/image_restore.zig:104`).
- Null callbacks and limited fixture checks alone cannot guarantee thread safety. Audit reachability of shared variables and host resources separately and perform dedicated permission, cancellation and stop checks (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:194` and `docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md:562`). Actual concurrent execution, races and OS resource collection were checked later.

## Test commands and results

Run from PowerShell with caches restricted to this worktree. No speed or timing measurements are taken. Automatically displayed build durations are excluded from decisions.

```powershell
$env:ZIG_GLOBAL_CACHE_DIR = "$PWD\.zig-global-cache"
zig build test --summary all
zig build test -Ddebug=false --summary all
zig fmt --check src/tests/task_snapshot_proto_test.zig
git diff --check
```

| Check | Summary of actual output |
|---|---|
| `zig build test --summary all` final recheck | Exit 0. `Build Summary: 23/23 steps succeeded`, `test success`. The run test step was cached and excluded from fresh runs |
| `zig build test -Ddebug=false --summary all` | Exit 0. `Build Summary: 23/23 steps succeeded; 1127/1209 tests passed (82 skipped)`. Core had 1127 passes/82 skips. Host/runtime succeeded from cache |
| `zig fmt --check src/tests/task_snapshot_proto_test.zig` | Exit 0 with no diagnostics |
| `git diff --check` | Exit 0 with no diagnostics. This command excludes untracked files |

None of the 5 prototype tests has a debug-dependent skip condition. Only disabling graphics changes which Tcl checks run (`src/tests/task_snapshot_proto_test.zig:81`, `:122`, `:163`, `:185`, `:207` and `:260`). Other word group exclusion configurations and actual threaded configurations were outside this run.

## Stopping criteria in detailed plan 4.1 and evidence for 1357

The criteria come from `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:121`.

| Stopping criterion | Findings |
|---|---|
| Cannot cancel an infinite loop with debug=false | Cancellation implementation and infinite loop tests were outside scope and checked later |
| Dynamic calls or inlining bypass checks | Fixture tests reject dynamic execution, exceptions and PAD. General runtime enforcement was checked later (`src/tests/task_snapshot_proto_test.zig:185`) |
| Interference with main resources | Only variables in independent Storage and counts in independent State were checked here. Concurrent safety and host hardware were checked later (`:112` and `:156`) |
| Early release or residual state on reuse | Sequential tests release after use. Multiple residual values after restore rule out complete reuse through restore alone (`:207`) |
| Startup, copy and stop costs | Timing and adoption thresholds were checked later. This evidence alone cannot establish acceptable cost |

Task 1357 must decide whether to allow new submissions from old Snapshots, define D03 entry and invalidation rules, choose fresh initialization as baseline or implement full reinitialization for reuse, determine when to compare restored code including plain_calls settings, and define ownership contracts for Plan, allocator, stack and Snapshot lifetime. Passing these tests alone cannot establish method adoption or clearance of all stopping criteria. Remaining work includes recursive audit in 1358, permission checks in 1360, reuse in 1362, cancellation and concurrent lifetimes, and separately authorized cost measurements (`docs/design/TASK_CONTROL_METHOD_COMPARISON.md:140`).
