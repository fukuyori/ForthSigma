# Task 1361 — Input and result transfer (review fixes)

English · [日本語](TASK_CONTROL_IMPL_1361.ja.md) · [Index](README.md)

## Changed files and scope

This round changed `src/core/task_transfer.zig`, `src/tests/task_transfer_test.zig`, and this report. It added no public Forth words, public stack effects, or public error numbers. Existing product sources, the State layout, and the instruction execution loop remain unchanged. The ordinary path has no changes or new periodic per-instruction cancellation checks.

The import added to `src/forth_test.zig` during the previous implementation registers tests and needed no further changes. Other existing documentation changes were left intact. This work involved no commits, branch or tag operations, pushes, tque edits, changes outside the worktree, package creation, or speed or timing measurements.

## Design decisions and responses to review

All 7 findings were checked against the source and `CORE_EXTENSION_WORKER_STATE_AUDIT.md` and accepted. None was dismissed as incorrect.

1. In `checkFresh`, add defining, pending, postponing, quote_closing, noname_next, local_count, locals_frame_size, locals_top, assert_depth, backtrace_suppression, source_kind/source_line, wrap_guard, abort_message, sh_get_result, and block_storage to ActiveVm. Add input_file/output_error to CapturingVm and lint/line_trace/cell_watch_count/watched_count to CountedVm. Require locals_top to equal localsBase, pointers to be null, and the source to be an empty terminal input. Compare all block_storage metadata against initial values. Avoid reading uninitialized array entries beyond the active depth. Inactive history values after dictionary construction need not match State.init exactly.
2. The values of `default_input_limit` and `default_result_limit` are 2 MiB and 512 KiB respectively. Use them as both defaults and maxima in Limits. Both APIs check the configuration itself with Limits.validate, rejecting excessive limits with InvalidLimits. Smaller settings including 0 are allowed. Define the aggregate transfer limit of 16 MiB as `transfer_total_limit`. API comments specify where management in 1364 and 1366 must reserve concurrently held bytes in a shared ledger before copying or allocating and release them on every path, including submission failure, cancellation, collection, and release. Count coexisting copies separately. This module has no shared ledger of its own.
3. Start input on an 8-byte boundary at or above HERE and set the new HERE to an 8-byte boundary at or above the end of input. Allow for initial alignment padding even for empty input. Check remaining data space and padding on both sides before addition to keep the aligned end in bounds and avoid overflow. Finish every check before writing.
4. After @memmove, call discardRange(start, end, .data, false) for the copied range [start, end). Remove overlapping memory registrations and invalidate references to the affected data.
5. resultBytes checks the limit settings and return_depth, loop_depth, compiling, halted, and local_count. Violating the stopped-state contract gives the internal error ResultVmNotStopped. Then apply the existing checks for data/float depths, length, addition overflow, region bounds, and result limit. Allow the 2 result cells in data_depth.
6. Create a task VM with Storage.allocate(allocator, false, sizes) and State.init. Only allocators guaranteeing zeroed memory may use already_zero=true. Snapshot restoration must preserve initialization through dataLimit. State stores no allocation history, so checkFresh cannot validate this contract. Checking the whole region for zeroes would reject valid Snapshot data. Tests allocate with false.
7. Restore temporarily shortened data_stack and memory slices in tests with defer. Free the original allocation even on expected failures.

The input is borrowed. Failure leaves its ownership with the caller. On submission failure the integration layer discards the VM. resultBytes is a borrowed view after execution stops. copyResult returns a caller-owned copy. Only the data region is valid for results, including space beyond HERE up to dataLimit. Hold the VM exclusively until copying finishes and free the result with the same allocator. Never use the worker's logical memory as backing storage for the result allocator.

## Tests and results

Tests ran from Windows PowerShell using Zig 0.17.1 and a global cache in the worktree. The 11 tests including additions cover preconditions, limit configuration, stopped state, odd HERE and input alignment, address registration removal, region boundaries, result ownership, and allocation failures.

The initial run failed because the tests had incorrect expectations for aligned HERE and registration removal by discardRange. Source inspection established the behavior. The expectations were corrected and the tests rerun on the final sources with the following results.

| Command | Final result |
|---|---|
| `zig build test --summary all` | Exit 0, 23/23 steps passed. Core ran with 1205 pass and 10 skip. Other runs were cached. |
| `zig build test -Ddebug=false --summary all` | Exit 0, 23/23 steps passed. Core ran with 1133 pass and 82 skip. Other runs were cached. |
| Word set exclusions below | Exit 0, 13/13 steps passed. Core ran with 621 pass and 568 skip. Other runs were cached. |
| `zig fmt --check src/core/task_transfer.zig src/tests/task_transfer_test.zig src/forth_test.zig` | Exit 0, no diagnostics. |
| `git diff --check` | Exit 0. Only line-ending warnings for existing tracked files. Untracked files are excluded. |

The build with word sets disabled used `zig build test -Ddebug=false -Dfloat=false -Dfiles=false -Dhelp=false -Dtools=false -Dimage=false -Dgraphics=false -Daudio=false -Dextension=false --summary all`. Cached runs were excluded from the count of fresh executions.

## Outstanding checks

This task did not demonstrate integration with the shared 16 MiB ledger or queue submission failures, real-thread synchronization, cancellation and shutdown races, Snapshot invalidation, word permission checks, or Writer isolation and cleanup. Fresh-VM precondition checks cannot establish allocation history or a safe boundary for arbitrary Forth code. VM reuse is prohibited.

## User decisions

The input limit of 2 MiB, result limit of 512 KiB, and aggregate transfer limit of 16 MiB are settled. Finalizing and publishing the approach, public Forth words, and public error values remain deferred. This fix requires no new decisions.

## Final Git status

HEAD was detached at 35523f6. The following output from `git status --short` includes existing changes.

```text
 M docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md
 M docs/design/CORE_EXTENSION_DETAILED_DESIGN.md
 M docs/plans/CORE_EXTENSION_PLAN.md
 M docs/README.ja.md
 M docs/README.md
 M docs/plans/TASK_CONTROL_PLAN.md
 M docs/validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md
 M src/forth_test.zig
?? docs/validation/TASK_CONTROL_ACCEPTANCE.md
?? docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md
?? docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md
?? docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md
?? docs/validation/TASK_CONTROL_CONFIG_MATRIX.md
?? docs/plans/TASK_CONTROL_DETAILED_PLAN.md
?? docs/development/TASK_CONTROL_IMPL_1361.md
?? docs/design/TASK_CONTROL_METHOD_COMPARISON.md
?? docs/design/TASK_CONTROL_METHOD_DECISION.md
?? docs/development/TASK_CONTROL_PROTO_1352.md
?? docs/development/TASK_CONTROL_PROTO_1353.md
?? docs/development/TASK_CONTROL_PROTO_1354.md
?? docs/development/TASK_CONTROL_PROTO_1355.md
?? docs/development/TASK_CONTROL_PROTO_1356.md
?? docs/manual/TASK_CONTROL_USAGE_CONDITIONS.md
?? src/core/task_transfer.zig
?? src/tests/task_transfer_test.zig
```
