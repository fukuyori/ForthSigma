# Task control 05-C — Permission checks (1360)

English · [日本語](TASK_CONTROL_IMPL_1360.ja.md) · [Index](README.md)

## Scope and changed files

This record covers the internal permission checks for 1360 under 1048 and the subsequent review fixes. It adds no public Forth words, stack effects, or public error numbers. The work excluded per-instruction cancellation checks on the normal path, speed or timing measurements, Git commits, branches, tags, pushes, and tque changes.

- src/core/task_permissions.zig implements the reachability scan, permission table, transfer of the checker, pre-execution state validation, and priority rejection of protected ranges.
- src/tests/task_permissions_test.zig contains 12 tests covering permitted and rejected operations, spoofing, cycles, execution semantics, and memory contracts.
- src/forth_test.zig contains one new test import from the preceding implementation. This round left it unchanged.
- This document records implementation, review responses, and verification.

At the start of review fixes, 7 design documents and src/forth_test.zig had tracked changes. Untracked files included this document, implementation, and tests. This round edited just 3 files, task_permissions.zig, task_permissions_test.zig, and this document. All other existing changes were preserved.

## Design choices and rationale

Sources were TASK_CONTROL_AUDIT_ALLOWED_SET.md, TASK_CONTROL_DETAILED_PLAN.md, user decisions of 2026-11-24 in CORE_EXTENSION_DESIGN_DECISIONS.md, section 8 of TASK_CONTROL_METHOD_DECISION.md, and the prototype reports for 1353 and 1354. The implementation copies no third-party or prototype code.

inspect is an internal API for checking a dedicated VM after restoration, specialization, and inlining. It leaves errors internal without conversion to public THROW values. From inspection until execution ends, code, dictionary, and settings must remain unchanged. A result applies only to the inspected VM and version. Snapshot capture, invalidation, and lifetime management are outside the scope.

Use the allocator to obtain a visited array and worklist proportional to the word count. Skip repeated visits during colon recursion and avoid host recursion. Treat a synonym cycle as a distinct internal error. Free the work arrays on both success and failure.

Conservatively scan the entire body, including both branch paths and unreachable slots. Branch targets must lie between the start and end of the same body. Reject DO-family operations, dynamic execution, exceptions, PAD, local Ops, dictionary changes, I/O, and unlisted builtins by default. Permit branch/branch_zero in the BEGIN family.

Update of 2026-12-19 — The fix for issue #9 (commit 34b5c16) lifted the default denial of the DO family and local Ops (local_frame, local_store, local_fetch). The end of section 4 of [TASK_CONTROL_AUDIT_ALLOWED_SET.md](../reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md) describes the current checks.

Like the VM, call_builtin requires an ID within builtin_count and inspects words[id].builtin. It imposes no restriction to kind builtin. Both ordinary call_colon and its packed inline guard require colon. Reject words with has_does and check the guard's original ID, expansion range, and depth. Inspect the following Ops that will actually run without resolving the original inlined body again. Normalize primitives and direct builtins through the same permission table and reject excluded builtins.

Returning an ordinary address grants no permission to dereference it. Reject implicit reads such as value/fvalue/two_value/string_value/two_constant because they fall outside the minimal set.

## Review responses and interfaces to 1384 and 1373

1. Replace the self-reported bool with Options.memory_gate: ?*const MemoryGate, defaulting to null. For null, reject conditional memory words and string Ops with MemoryChecksRequired. Return the same required pointer in Requirements.memory_gate together with max_native_bytes. Return a null pointer when no memory operations are needed.
2. MemoryGate holds a context and a required check function pointer. Access combines a logical address, length, and write flag. permits checks the total native work limit and passes all ranges to check together. On false, reject the entire operation before any read or write.
3. Workers must reject execution unless every logical access uses the same returned gate. This includes primitives, implicit string reads, both MOVE ranges, every COMPARE/SEARCH input, and COUNT/PLACE headers. Dedicate the gate and context to one VM and keep both alive until execution ends. Never fall back to unchecked ordinary dispatch. Tasks 1384 and 1373 implement the connections. Merely passing this checker to an ordinary VM cannot establish its safety.
4. Region/checkAccess rejects negative values, excessive lengths, out-of-range accesses, and writes to read-only regions. Overlap with system/block_buffer/heap_header/local_frame always takes precedence over permission from an enclosing payload, regardless of permission order. Compare half-open intervals without adding endpoints to avoid overflow. A length of 0 denotes an empty interval but still requires a position in a permitted payload. Later work handles region classification, heap liveness, and structural validation.
5. Source inspection confirmed early return on halted in runOperationsLoop and the counted selection conditions in executeOperations. inspect returns DirtyVm for halted, compiling, defining, pending, nonzero return/loop/catch/frame/call/control/interpret_loop/quote depths, or residual output_error. It returns CountedMode for step_limit, tracing, profile, keep_counting, in_counted, stepper, or watch. Debug builds also reject execution.depth. Conservative rejection of stepper/watch as prohibited settings applies even though either alone need not select counted. Settings present with debug=false face the same checks. The input data and floating-point stacks may contain values.
6. checkFresh in 1361 covers fresh allocation, initialization, and integrity before restoration. inspect in 1360 determines whether execution is allowed immediately before running after restoration and optimization. Keep the overlapping halted and stack depth checks in inspect. This change excludes implementation of 1361, so these tests cannot establish complete State initialization there.
7. Added table-driven tests for reaching a real CREATE…DOES> word through .call, rejecting value/fvalue/two_constant and allowing field/constant/variable, S"/C", branches beyond end, invalid inline guards (non-colon, original has_does, out-of-range expansion, depth 0), out-of-range execution_token, and rejection of FAST-THROW and assertions through builtins. String tests also inspect actual compiled bodies. ABORT" is syntax for which text_input generates abort_string. Since it has no builtin enum member, the tests check rejection of the generated Op and compiled body.
8. Save the kind/builtin of + and restore the original Word with defer.

All review findings were accepted in substance. Only the ABORT" test needed adjustment to match actual dispatch.

The 64 KiB max_native_bytes value is a configurable proposal. The public limit remains open. A single range length cannot stand in for total native work. Worker construction owns the Snapshot, fresh Storage.allocate plus State.init, safeguards against dynamic reentry, and immutability of settings after inspection.

## Effects on existing files and the normal path

The one-line import in src/forth_test.zig from the previous implementation registers the tests. This round changed no existing source files. src/forth.zig, the State layout, execution entry, loop and return paths, primitives, and memoryAddress are unchanged. The ordinary path has no changes.

## Tests and results

Run in PowerShell with ZIG_GLOBAL_CACHE_DIR set to .zig-global-cache within the worktree. Settings outside the worktree remained unchanged. These results for the final sources after review supersede the earlier results.

| Check | Result |
|---|---|
| zig build test -j2 --summary all | Exit code 0, 23/23 steps passed. Core 1206 pass / 10 skip (1216 total) |
| zig build test -Ddebug=false -j2 --summary all | Exit code 0, 23/23 steps passed. Core 1134 pass / 82 skip (1216 total) |
| zig build test -Ddebug=false -Dfloat=false -Dfiles=false -Dimage=false -Dextension=false -Dgraphics=false -Daudio=false -j2 --summary all | Exit code 0, 13/13 steps passed. Core 630 pass / 560 skip (1190 total) |
| zig fmt --check src/core/task_permissions.zig src/tests/task_permissions_test.zig src/forth_test.zig | Exit code 0, no diagnostics |
| git diff --check | Exit code 0, CRLF conversion notices only |

Host, runtime, and similar steps had cached success in every configuration. None of the 12 whole tests is skipped based on configuration. Only the execution.depth check requires debug. Tests also cover return of the identical MemoryGate pointer, passing multiple ranges, context, and total work to the callback, and denial. Since git diff --check excludes untracked files, check new Zig files with fmt and check this document separately for trailing whitespace.

## Outstanding checks and user decisions

Actual worker integration, immutability and version lifetime between Snapshot restoration and execution, runtime memory classification and protection of all accesses, cancellation, concurrency, host resource isolation, and runs on other OS hardware were pending at this stage and were checked later. inspect and MemoryGate by themselves establish neither adoption or publication of the independent VM approach nor satisfaction of all acceptance conditions.

The 64 KiB per operation value, when to enable actual memory word use, and future extensions to conservatively rejected implicit read words and local words require a user decision or subsequent audit. No additional decision is needed to proceed with this fix.

## Final Git status

The following is the full git status --short output, including changes present at the start.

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
?? docs/development/TASK_CONTROL_IMPL_1360.md
?? docs/design/TASK_CONTROL_METHOD_COMPARISON.md
?? docs/design/TASK_CONTROL_METHOD_DECISION.md
?? docs/development/TASK_CONTROL_PROTO_1352.md
?? docs/development/TASK_CONTROL_PROTO_1353.md
?? docs/development/TASK_CONTROL_PROTO_1354.md
?? docs/development/TASK_CONTROL_PROTO_1355.md
?? docs/development/TASK_CONTROL_PROTO_1356.md
?? docs/manual/TASK_CONTROL_USAGE_CONDITIONS.md
?? src/core/task_permissions.zig
?? src/tests/task_permissions_test.zig
```
