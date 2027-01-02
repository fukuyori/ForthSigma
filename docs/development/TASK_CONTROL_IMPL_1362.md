# Task 1362 — VM lifetime for a single job

English · [日本語](TASK_CONTROL_IMPL_1362.ja.md) · [Index](README.md)

Created 2026-11-24. This report covers the internal API and synchronous tests for 1362 under 1048.

## Changed files and highlights

| File | Changes |
|---|---|
| `src/core/task_job.zig` (new) | `run` takes ownership of the submission reference, restores a fresh VM, resolves the entry, checks permissions, copies input, runs the worker, checks the result and makes an owned copy, then releases the VM and submission reference. |
| `src/tests/task_job_test.zig` (new) | Tests allocation failure injection on every exit path, restoration of reference counts, isolation of consecutive runs, and retention of results after the final Snapshot release. |
| `src/forth_test.zig` | Add one line to register the new tests. Preserve registrations for other tasks. |
| `docs/development/TASK_CONTROL_IMPL_1362.md` (new) | This report. |

Many tracked changes and untracked files were present at the start. Changes for this task were confined to the above. There were no changes to the ordinary execution path, per-instruction cancellation checks, State layout, existing executor, ordinary entry points, or recovery. The work added or finalized no public Forth words, stack effects, or public errors. It involved no commits, branches, tags, pushes, tque changes, speed or timing measurements, or edits outside the worktree.

## Design choices and ownership

The design follows the 2026-11-24 decision in `CORE_EXTENSION_DESIGN_DECISIONS.md`, section 8 of `TASK_CONTROL_METHOD_DECISION.md`, the detailed plan, audit documents, PROTO_1352–1356, and the existing internal APIs from 1359–1361 and 1384. Terminal handling follows `TASK_CONTROL_STATE_MACHINE.md`. No post-execution recheck of cancellation requests replaces a successful result with cancellation. This synchronous function leaves wait registration, deadlines from the usage conditions, and publication of completion to other work.

`run` takes ownership of the value returned by `Snapshot.admit` and consumes that `Admission` on every exit path. Callers must never reuse or release it again. Serialization by the main owner and invalidation checks at submission follow 1359. An already admitted older version uses its existing reference. The function makes no second submission. `FreshVm.create` takes another reference and restores through `Storage.allocate(false)` and `State.init`. The same API allocates and frees the restoration Plan. Task 1360 owns the allocation and release of inspect's marks/pending arrays. On failure, cleanup combines errdefer in the existing APIs with defer in this function.

Input is borrowed for the call and copied into VM-owned data space through `prepareInput` from 1361. No second independent input buffer is created. Freeing Storage discards the input copy. The caller retains the original input. The entry name and Cancellation are also borrowed. The VM receives no host callbacks. On success, `copyResult` creates a separate owned buffer returned after destroying the VM and Snapshot. The caller frees it with the same allocator. Failure and cancellation return no result buffer. A timeout cannot forcibly free the VM of an operation that never stops or returns.

## Memory operation restrictions and handoff to 1373

At this stage, 1362 cannot yet run practical jobs. `task_permissions.zig` requires a MemoryGate for memory operations such as `@ ! C@ C! MOVE CMOVE FILL ERASE COUNT COMPARE SEARCH SCAN SKIP -TRAILING PLACE` and for string literals. `task_job.run` rejects every entry requiring a checker. Until 1373 is complete, no entry can read input bytes, write a result, or return a string literal. Only entries such as `ECHO` and `/STRING` that manipulate `(addr len)` on the stack without memory access can run.

As additionally requested, reject entries requiring a MemoryGate with `MemoryChecksRequired` before execution. Pass inspect an analysis-only gate that always denies access. Reject when the returned Requirements show `memory_gate != null`. Keep this gate disconnected from the VM. It grants no execution permission. Tests reject both direct C@ and indirect entries calling it. There is no unchecked fallback for paths requiring a memory checker.

Task 1373 will consider lifting this restriction after connecting a MemoryGate describing the actual VM regions to runAsWorker, checking all logical accesses including primitives and strings, and enforcing the native work limit. This task uses the post-stop range checks from 1361 when copying results. Worker execution still requires its own memory checks.

## Tests and results

Run from PowerShell with Zig 0.17.1. Set `ZIG_GLOBAL_CACHE_DIR` to `.zig-global-cache` inside the worktree. Exclude the build tool's automatic timing output from measurement data.

Cases cover ordinary success, empty results, successful bounded BEGIN loops, input and result limits, invalid result stacks, negative result lengths, PAD rejection, direct and indirect memory operation rejection, undefined entries, division by zero, and a previously requested Cancellation. Run each directly with `std.testing.allocator` and then inject failures at every allocation point in the job using `checkAllAllocationFailures`. Even cases expecting errors pass OutOfMemory back to the injector. After each return, verify that the Snapshot reference count matches its value before the call. A success case transfers the last Snapshot reference to the job, verifies live_versions=0, and checks that the result remains readable.

The sequential test runs a job that changes result length, a failing job that uses the return and data stacks, then an ordinary job. It checks preservation of the earlier result, independence of the next result, and an empty main stack. Each run uses separate Storage and State.init with no VM reuse.

These tests alone have yet to demonstrate at runtime that values written to variables cannot pass into the next job. Isolation currently follows from fresh Storage and State.init on every run. Task 1373 will add a separation test involving variable writes when it connects runtime memory checks.

## Fixes following review (2026-11-24)

All 4 findings were confirmed in the source and addressed. `run` now validates limits, creates and restores a fresh VM, calls checkFresh, resolves the name, calls inspect, copies input, runs the worker, then checks and copies the result. Limits are independent of the VM and can be validated before restoration. Run checkFresh immediately after registering defer following FreshVm.create. Retain revalidation in prepareInput under its existing API contract. The ordinary execution path remains unchanged. Added an InvalidLimits case exceeding the default input limit by 1, including it in existing reference release and allocation failure injection checks. Only 3 files changed, `src/core/task_job.zig`, `src/tests/task_job_test.zig`, and this report. None of the findings was dismissed.

PowerShell reruns after the fixes gave exit 0 for `zig build test --summary all` (23/23 steps, 1250 pass, 10 skip) and `zig build test -Ddebug=false --summary all` (23/23 steps, 1177 pass, 83 skip). Both used cached successes outside core. `zig fmt --check src/core/task_job.zig src/tests/task_job_test.zig` and `git diff --check` also exited 0. The latter warned of LF-to-CRLF conversion for the existing `src/forth_test.zig`. This round again excluded the additional word set exclusion configuration. A fresh check of `git status --short` after the fixes matched the status at the end.

The final execution results and Git status appear below.

## Outstanding checks and user decisions

Integration tests from 1364, 1366, 1373, and later tasks cover actual threads, queues and ledgers, reservation and release against the shared 16 MiB transfer limit, sealing completion data, release publication and acquire receipt, wait notifications, cancellation from another thread during execution, shutdown and collection deadlines, isolation on hardware, and performance criteria. These checks were pending during this task and completed later. Success with std.testing.allocator alone cannot establish the production allocator's concurrency contract.

VM reuse, including reuse after complete initialization, remains deferred. Resuming that work requires a user decision and a new review of the residual-state table in 1354 (inactive stacks, frames, catch state, random, source, block, Tcl, gfx, and other fields) and every State, Writer, and reachable target entry in `CORE_EXTENSION_WORKER_STATE_AUDIT.md`. Verify cleanup of owned resources before initialization, disconnection of borrowed references and callbacks, complete initialization, and isolation and cleanup after success, failure, and cancellation. Neither restore nor restoreFresh alone guarantees removal of all residual state.

This task requires no new user decisions. Finalizing and publishing the approach, public words and error values, VM reuse, and broader memory permissions remain deferred.

| Command | Result |
|---|---|
| `zig build test --summary all` | Final version exited 0, 23/23 steps, core 1250 pass/10 skip. Other tests had cached success. |
| `zig build test -Ddebug=false --summary all` (final version) | Exit 0, 23/23 steps, core 1177 pass/83 skip. Other tests had cached success. |
| `zig fmt --check src/core/task_job.zig src/tests/task_job_test.zig src/forth_test.zig` | Exit 0, no diagnostics |
| `git diff --check` | Exit 0. Untracked files are excluded. The fmt check above covered new Zig files. |

Neither of the 2 new tests has a debug-dependent skip. The additional configuration excluding word sets was outside this run. fmt also normalized line endings in `forth_test.zig`, with the only content change being the single test registration line.


## Final Git status

HEAD was detached at 35523f6. The git status --short output includes changes present at the start.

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
?? docs/development/TASK_CONTROL_IMPL_1362.md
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
?? src/core/task_job.zig
?? src/core/task_permissions.zig
?? src/core/task_policy.zig
?? src/core/task_snapshot.zig
?? src/core/task_transfer.zig
?? src/tests/task_control_1384_test.zig
?? src/tests/task_control_w1_test.zig
?? src/tests/task_job_test.zig
?? src/tests/task_permissions_test.zig
?? src/tests/task_snapshot_test.zig
?? src/tests/task_transfer_test.zig
```
