# Task 1359 — Production implementation of the internal explicit Snapshot API

English · [日本語](TASK_CONTROL_IMPL_1359.ja.md) · [Index](README.md)

The dedicated worktree was `D:/tmp/forthz-1359` with Zig 0.17.1. The starting HEAD was `35523f676836134c4fbaed19e3d01d2a23ec2a92` in detached HEAD mode. No public Forth words, stack effects, or public error numbers were added.

## Changed files and highlights

| File | Changes |
|---|---|
| `src/core/task_snapshot.zig` (new) | Immutable image ownership, unique ID, version, source VM identity, structural epoch, atomic reference count, submission checks and Admission, restoration into a fresh VM, and entry name resolution within a version |
| `src/tests/task_snapshot_test.zig` (new) | Tests for version pinning, invalidation boundaries, reference lifetimes, host cleanup isolation, and cleanup on allocation failure |
| `src/forth.zig` | Add two State fields and advance the structural epoch in forgetFrom |
| `src/core/image_restore.zig` | Advance the structural epoch during apply after successful preflight |
| `src/core/image_append.zig` | Advance the structural epoch when applying a typed append |
| `src/core/dictionary_image.zig` | Advance the structural epoch before the first change in appendImage between States |
| `src/forth_test.zig` | Register new tests |
| This document (new) | Record the design, verification, and remaining checks |

The 7 previously modified documents and untracked plans, audits, and prototype documents were preserved. Apply only the 8 files above for this task. The work included no commits, branch creation, pushes, tque operations, changes outside the worktree, or speed or timing measurements.

## Design choices and rationale

### Capture and immutability

`Manager.capture` is an internal API called when the main VM is quiescent at a safe boundary. The main VM owner serializes capture, admission checks, and dictionary structural changes. The API avoids copying a running State or duplicating continuations.

The implementation calls the underlying functions for `encodeImage` directly through `image_encoder.measure/encode` to reuse the same saved format and validation. The existing `State.encodeImage` wrapper places a large Workspace in a local variable. Snapshot instead allocates its Workspace on the heap with allocator.create and releases it after capture. This preserves the existing wrapper contract and minimizes conflicts with other work.

Snapshot owns the bytes. `image()` returns only `[]const u8`. Callers must leave fields untouched and avoid copying Snapshot or Admission ownership by value. Capture also saves the VM sizes used for Storage on restoration.

A process-wide atomic counter assigns monotonically increasing unique IDs. Assign the source VM a separate identity from the same counter to avoid confusion between VMs or reused State addresses. The version is the unique ID assigned at capture. Versions increase monotonically and may contain gaps. Consecutive numbers are outside the public contract. When IDs run out, fail with `IdentityExhausted` without wrapping.

### Epochs and new submissions

`task_structure_epoch` is a State field independent of `image_generation`. Ordinary variable writes and new definitions leave it unchanged. Advance it for FORGET, MARKER, and library rollback through `State.forgetFrom`, typed image append, append between States, and full restoration. `dropWordsFrom` is unchanged, so error aborts or cleanup of temporary quotation definitions alone leave the epoch unchanged.

Saturating addition prevents wraparound to an earlier epoch. At the maximum, reject both capture and submission. Full restoration never resets the epoch or source VM identity to a value in the saved image. Failed preflight for restore or typed append leaves the epoch unchanged.

The existing appendImage between States includes fallible operations using try after mutation begins. Advance the epoch after initial checks and before the first change. This conservative rule prevents new submissions of an old version even after partial failure. Early rejection such as a self-append leaves the epoch unchanged.

`canSubmit` checks that the source VM identity and epoch match. On success, `admit` acquires one reference and returns an owning `Admission`. Call it before releasing the main owner's serialization guard. Calling `canSubmit` alone reserves no submission.

### Reference lifetimes and restoration

The initial Snapshot reference, Admission reference, and FreshVm reference are independent. retain checks for count exhaustion. release frees the bytes and Snapshot only when the atomic count previously held the final reference. Never try to resurrect a Snapshot with retain on a pointer lacking a reference.

Structural changes prevent new Admissions. Already admitted work and active FreshVm instances keep their version. `FreshVm.create` takes an Admission, acquires another reference, creates fresh storage and state with Storage.allocate(false) and State.init, then calls restoreFresh. It skips the epoch recheck so an already admitted version can still be restored.

State and the restoration Plan also live on the heap. Free the Plan after restoration. The input image, Plan, and destination Storage occupy separate regions. Each failure path uses errdefer to release owned resources and the additional reference. FreshVm.deinit cleans up the image, Storage, State, and Snapshot reference in that order.

Resolve entry names in the restored VM's search order. The returned word ID belongs solely to that VM. No API passes the main VM's xt or IDs. The selected Snapshot determines resolution, including redefinitions with the same name.

FreshVm accepts no host Writer argument. Initialize it with a Writer containing context=null and just a write_fn that discards output. This keeps the main VM's callbacks and image slots out of operations such as physical key reset during apply and image release. There is no restoreFresh path that preserves callbacks from an existing VM.

The atomic reference count does not synchronize concurrent State operations or publication of a Snapshot. Transferring references to a queue or another owner requires separate synchronization. The allocator must support allocation and release from the threads using it.

## Changes to the normal path and reasons for editing existing files

The additions to existing source files total 8 lines.

- Add an epoch and source VM identity of type `u64` to State. This affects layout, size, and initialization. The exact padding was not measured.
- Add one line of saturating addition at each boundary for forgetFrom, full restore, and the 2 kinds of append. This ensures existing dictionary changes enforce invalidation.
- Add one import to the test root to include the new tests in the existing test target.

The execution loop, per-instruction cancellation checks, counted path selection, and recovery decisions remain unchanged. Ordinary variable writes have no added monitoring. zig fmt normalized line endings in existing files, but Git's content diff shows only the 8 lines above.

## Tests and results

Run from PowerShell with `ZIG_GLOBAL_CACHE_DIR` set to `.zig-global-cache` inside the worktree. Times printed automatically by the build tool are excluded from measurement data.

The first build failed because the type information API in the new tests was incompatible with Zig 0.17.1. Following existing examples in the repository, the tests now use `field_names` and `@FieldType`. Adding tests during the build caused `file contents changed during update` in another configuration, so subsequent runs used fixed sources.

The following results use the final sources. Cached results, including runtime, do not count as fresh executions. None of the 10 new Snapshot tests has a configuration-dependent skip condition.

| Command | Result |
|---|---|
| `zig build test --summary all` | Exit code 0, 23/23 steps succeeded, 1386/1411 tests passed, 25 skipped. Core 1204 pass / 10 skip, host 182 pass / 15 skip, runtime cached success. |
| `zig build test -Ddebug=false --summary all` | Exit code 0, 23/23 steps succeeded, 1313/1411 tests passed, 98 skipped. Core 1132 pass / 82 skip, host 181 pass / 16 skip, runtime cached success. |
| `zig build test -Ddebug=false -Dgraphics=false -Daudio=false -Dextension=false -Dfiles=false -Dimage=false --summary all` | Exit code 0, 13/13 steps succeeded, 850/1404 tests passed, 554 skipped. Core 685 pass / 529 skip, host 165 pass / 25 skip, runtime cached success. |
| `zig fmt --check src/forth.zig src/forth_test.zig src/core/dictionary_image.zig src/core/image_append.zig src/core/image_restore.zig src/core/task_snapshot.zig src/tests/task_snapshot_test.zig` | Exit code 0, no diagnostics. |
| `git diff --check` | Exit code 0. Git warned about line endings but found no whitespace errors. A separate search of the 3 new files found no trailing whitespace, since this check excludes untracked files. |

New tests cover variable and definition changes after capture, explicit submission of an earlier version, ID reuse after FORGET/MARKER, full restoration, both kinds of image append, library rollback, error aborts and quotations, VM references after the external owner and Admission release theirs, rejection of another VM, epoch exhaustion, and allocation failures. Host tests attach counting callbacks for physical key reset and image release and a mock image slot to the main VM. They check that all optional Writer fields on the restored side are null and the main VM retains its resources.

## Outstanding checks and user decisions

- Tests at this stage excluded contention on actual threads, ownership transfer through synchronized queues, and integration with cancellation, shutdown, and result collection. A capture contention test was added on 2026-12-31. See finding 2 below.
- The API covers restoration only. Execution of arbitrary entries still requires authorization. Task 1360 handles checks against the initial allowed set. The corresponding worker tasks must connect cancellation and execution. This work added no permission for dynamic execution, exceptions, PAD, or DO-family words.
- At this stage, work on auditing residual state across every State.init and restoreFresh field, concurrency tests using real OS resources, execution outside Windows, and evaluation of costs and limits was still pending. Later checks covered concurrency, other operating systems, and costs. The user chose to omit the audit of residual state on 2026-12-31 when deferring VM reuse. Fresh VMs remain the baseline. The results do not establish that reuse is safe.
- Tests did not iterate through the full range of unique IDs and reference counts. Epoch tests set boundary values directly.
- No additional user decisions are needed for this task. Existing decisions defer finalizing and publishing the approach, public error numbers, empirical cost validation, and VM reuse. The fixes here implement the decided limits on Snapshot size and version count.
- `docs/spec/TASK_CONTROL_STATE_MACHINE.md` was absent at the time of inspection and does not serve as evidence for this record.

The basis for this work was the user decisions in `CORE_EXTENSION_DESIGN_DECISIONS.md`, section 8 of `TASK_CONTROL_METHOD_DECISION.md`, the detailed plan, audit documents, `TASK_CONTROL_PROTO_1354.md` and the designated prototype code, and the current encode/restore/append/forget implementations. The prototype was consulted read-only. Production authorization uses separate checks from the prototype's entry validation.

## Final Git status

The complete output of `git status --short` at the final check follows. Changes outside the 8 files for this task were existing documentation edits and were left intact.

```text
 M docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md
 M docs/design/CORE_EXTENSION_DETAILED_DESIGN.md
 M docs/plans/CORE_EXTENSION_PLAN.md
 M docs/README.ja.md
 M docs/README.md
 M docs/plans/TASK_CONTROL_PLAN.md
 M docs/validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md
 M src/core/dictionary_image.zig
 M src/core/image_append.zig
 M src/core/image_restore.zig
 M src/forth.zig
 M src/forth_test.zig
?? docs/validation/TASK_CONTROL_ACCEPTANCE.md
?? docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md
?? docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md
?? docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md
?? docs/validation/TASK_CONTROL_CONFIG_MATRIX.md
?? docs/plans/TASK_CONTROL_DETAILED_PLAN.md
?? docs/development/TASK_CONTROL_IMPL_1359.md
?? docs/design/TASK_CONTROL_METHOD_COMPARISON.md
?? docs/design/TASK_CONTROL_METHOD_DECISION.md
?? docs/development/TASK_CONTROL_PROTO_1352.md
?? docs/development/TASK_CONTROL_PROTO_1353.md
?? docs/development/TASK_CONTROL_PROTO_1354.md
?? docs/development/TASK_CONTROL_PROTO_1355.md
?? docs/development/TASK_CONTROL_PROTO_1356.md
?? docs/manual/TASK_CONTROL_USAGE_CONDITIONS.md
?? src/core/task_snapshot.zig
?? src/tests/task_snapshot_test.zig
```

## Fixes following review (2026-11-24)

This round affected only `src/core/task_snapshot.zig`, `src/tests/task_snapshot_test.zig`, and this document. There were no further changes to existing sources or the normal execution path. The earlier test table and Git status describe the previous implementation. This section records the final results for these fixes.

### Finding 1 — Quiescent boundary

The finding was correct. The earlier capture and image_encoder.measure lacked a check for unfinished definitions. Aborting in error_reporting and quotations calls dropWordsFrom without advancing the epoch. All capture now goes through Manager.capture, which checks defining, quote_depth, and compiling. It also rejects pending input such as names, postponing, and control_depth.

Additional rejection conditions cover quote_closing during quotation completion, noname_next and next_name_len for anonymous definitions and reserved names, colon_is_word during deferred definitions, and interpret_loop_depth inside interpreter loops. These follow the state updates in quotations, words_names, words_value_extensions, library_loading, words_compiling, and error_reporting. The pending discriminator covers value fields such as pending_constant. Fields such as pending_key and pending_event hold host input, so they do not indicate an unfinished dictionary definition and are permitted. The owner remains responsible for quiescence and serialization. These checks cannot make concurrent State operations safe.

Tests now set each state independently and use actual input for unfinished definitions, quotations, resuming compilation inside a definition, waiting for names, and suspending compilation with `[` in a definition. Rejection precedes ID assignment, reservation, and allocation. The initial test input of `]` alone produced CompileOnly. After checking the conditions in the source, the test switched to `[` and `]` within a definition.

### Finding 2 — Size and live version count

The finding was correct. Following the decision in usage conditions section 10, question 4, the Manager defaults are max_image_bytes=4×1,024×1,024 and max_versions=3. Both are configurable internally. If measure exceeds the limit, return ImageTooLarge without allocating the image buffer. Allocate the Workspace needed for measure before the check and release it even on failure. A size equal to the limit is allowed.

The management side owns a single Manager shared across all task features. Creating a separate Manager per VM or capture to bypass limits is prohibited. Management in subsequent tasks 1364 and 1366 must own the same Manager and route all captures through its capture method. Keep the Manager address and settings stable from the start of capture until the last release of every version. Integration with the public management interface is still separate work.

The atomic live_versions count reserves a slot at the start of capture. Return VersionLimit when full. A capture in progress counts as one version. On failure, errdefer returns the slot. On success, the Snapshot holds a reference to the Manager. Releasing the last reference frees the bytes and Snapshot before returning the slot. The current version, older versions with external references, and older versions kept solely by Admission or FreshVm all count equally. Retaining the same version consumes no extra slot. A new capture never forcibly discards an older referenced version.

Tests cover sizes above and equal to the limit, rejecting a fourth version while 3 are live, counting a version held only by Admission, and capturing again after final release. Every allocation failure test now checks that the Manager count returns to 0. A real-thread contention test was initially absent. The test added on 2026-12-31 has 4 threads capture different dictionaries concurrently through one Manager. In all 64 rounds, 3 succeeded and 1 returned VersionLimit. IDs were unique and the count returned to 0 at the end. See `src/tests/task_snapshot_test.zig`.

### Finding 3 — Append epoch

The append between States in dictionary_image includes operations that can fail after the epoch changes. Keep this conservative invalidation as documented. All findings were valid.

These fixes added no public words, public error numbers, or per-instruction cancellation checks. No new user decisions are needed. Integration of Snapshot and Manager with overall budget management, real-thread contention, and validation of the overall 128 MiB budget were pending at this stage and were subsequently checked.

### Verification after the fixes

Run from PowerShell without speed or timing measurements. There are now 14 new Snapshot tests.

| Command | Result for this round |
|---|---|
| `zig build test --summary all` | Exit code 0, 23/23 steps succeeded, core 1208 pass / 10 skip (1218 total). The other run test and runtime steps had cached success and are excluded from fresh runs. |
| `zig fmt --check src/forth.zig src/forth_test.zig src/core/dictionary_image.zig src/core/image_append.zig src/core/image_restore.zig src/core/task_snapshot.zig src/tests/task_snapshot_test.zig` | Exit code 0, no diagnostics. |
| `git diff --check` | Exit code 0. A separate search for trailing spaces and tabs in the 3 untracked files found none. |
| `zig build test -Ddebug=false --summary all` | Exit code 0, 23/23 steps succeeded, core 1136 pass / 82 skip (1218 total). The other run test and runtime steps had cached success. |
| `zig build test -Ddebug=false -Dgraphics=false -Daudio=false -Dextension=false -Dfiles=false -Dimage=false --summary all` | Exit code 0, 13/13 steps succeeded, core 689 pass / 529 skip (1218 total). Other run test steps had cached success. |

All 3 configurations passed with the final sources. None of the 14 new Snapshot tests has a skip condition. The worktree holds the logs at `.zig-cache/task1359-default.log`, `task1359-nodebug.log`, and `task1359-excluded.log`.

### Git status after this round of fixes

The 3 files affected by the fixes remain untracked as in the previous round. The other changes below were present at the start and remain intact. This round involved no commits, branch changes, pushes, or tque operations.

```text
 M docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md
 M docs/design/CORE_EXTENSION_DETAILED_DESIGN.md
 M docs/plans/CORE_EXTENSION_PLAN.md
 M docs/README.ja.md
 M docs/README.md
 M docs/plans/TASK_CONTROL_PLAN.md
 M docs/validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md
 M src/core/dictionary_image.zig
 M src/core/image_append.zig
 M src/core/image_restore.zig
 M src/forth.zig
 M src/forth_test.zig
?? docs/validation/TASK_CONTROL_ACCEPTANCE.md
?? docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md
?? docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md
?? docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md
?? docs/validation/TASK_CONTROL_CONFIG_MATRIX.md
?? docs/plans/TASK_CONTROL_DETAILED_PLAN.md
?? docs/development/TASK_CONTROL_IMPL_1359.md
?? docs/design/TASK_CONTROL_METHOD_COMPARISON.md
?? docs/design/TASK_CONTROL_METHOD_DECISION.md
?? docs/development/TASK_CONTROL_PROTO_1352.md
?? docs/development/TASK_CONTROL_PROTO_1353.md
?? docs/development/TASK_CONTROL_PROTO_1354.md
?? docs/development/TASK_CONTROL_PROTO_1355.md
?? docs/development/TASK_CONTROL_PROTO_1356.md
?? docs/manual/TASK_CONTROL_USAGE_CONDITIONS.md
?? src/core/task_snapshot.zig
?? src/tests/task_snapshot_test.zig
```
