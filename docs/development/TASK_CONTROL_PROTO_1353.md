# Task 1353 — Minimal isolation prototype and review changes

English · [日本語](TASK_CONTROL_PROTO_1353.ja.md) · [Index](README.md)

Created 2026-11-23. This prototype informs the choice of method in 1357. Adoption remains open.
References are TASK_CONTROL_DETAILED_PLAN (sections 2, 5–9.1 and 12.2), TASK_CONTROL_AUDIT_REENTRY, TASK_CONTROL_AUDIT_SHARED_STATE, TASK_CONTROL_AUDIT_ALLOWED_SET, TASK_CONTROL_ACCEPTANCE and TASK_CONTROL_METHOD_COMPARISON.

## Provisional conditions and changed files

Pending G1 decisions, reject dynamic execution (EXECUTE, .execute, .local_execute, DEFER, DOES>, CATCH/THROW), avoid the counted path in workers and exclude PAD from the allowed set. These conditions remain provisional (`src/task_worker_probe.zig:45`, `:83` and `:130`).

| File | Summary |
|---|---|
| src/task_worker_probe.zig | Test harness with fresh State/Storage, dedicated Writer, static reachability checks and input and result copying. Revised call Op interpretation, residual state, cycles, loop words and output limits (`:7`, `:26`, `:58`, `:130` and `:155`). |
| src/tests/task_worker_probe_test.zig | Revised 6 existing tests and added 5 for a total of 11 (`:9` and `:197` onward). |
| src/forth_test.zig | Test import added by the previous prototype (`:4`). Unchanged in this revision. |
| docs/development/TASK_CONTROL_PROTO_1353.md | This report. |

src/forth.zig and build.zig are unchanged. Only the test root imports the prototype (`src/forth_test.zig:4`). Main execution in normal builds is unchanged. A generated code comparison was pending and completed later. No commits, branch creation, pushes or tque updates were made. Preexisting documentation differences fall outside this revision.

## Design choices and review responses

Source inspection supported all 9 findings. None was dismissed as incorrect.

1. VM call_builtin executes the builtin field from an identifier within builtin_count. A non-inlined call_colon assumes a colon word (`src/forth.zig:2101` and `:1978`). The validator now checks the range and actual builtin for the former and the colon kind for the latter. For safety, inlined calls also require a colon source word (`src/task_worker_probe.zig:97` and `:101`). Tests manually inject mismatched Ops targeting a variable, constant and synonym, and check a forbidden builtin field in a builtin word whose kind was changed to constant (`src/tests/task_worker_probe_test.zig:197`).
2. A halted VM returns without running the entry point (`src/forth.zig:1939`). Reject halted, loop/catch/frame/call depth, capture_sink/target, output_file and report_capturing as DirtyVm (`src/task_worker_probe.zig:130`). Tests cover each field and an actual threaded Job in halted state, requiring failure, result length 0 and data depth 0 (`src/tests/task_worker_probe_test.zig:231`).
3. executeWord recursively executes synonym targets (`src/forth.zig:1549`). A visited set alone cannot reject cycles. Before enqueueing, follow only synonym edges up to the word count. Out-of-range references and cycles yield InvalidCode. Ordinary colon recursion passes this check (`src/task_worker_probe.zig:58`). Tests cover acyclic references, self-cycles and 2-word cycles (`src/tests/task_worker_probe_test.zig:197`).
4. Like DO, exclude loop, plus_loop, I and J until 1360. Continue testing finite BEGIN/UNTIL computation (`src/task_worker_probe.zig:45`, `:112`, `src/tests/task_worker_probe_test.zig:165` and `:266`).
5. Set the effective Buffer limit to min(limit, array length) and calculate remaining capacity with saturating subtraction. With limit=100, write 80 bytes and an additional string and require 64 bytes and overflow (`src/task_worker_probe.zig:15` and `src/tests/task_worker_probe_test.zig:284`).
6. Replace forced unwrap of failure with optional anyerror comparison. A null value yields an expectation mismatch without panic (`src/tests/task_worker_probe_test.zig:86`, `:110` and `:160`).
7. The thread test demonstrates isolation. Synchronizing at startup before processing cannot establish overlap between main and worker Forth execution. Renamed the test to reflect isolation. Overlap was checked later (`src/tests/task_worker_probe_test.zig:9`).
8. Reject system area start 0 and end data_start-1 even for length 0. Accept addr=dataLimit with length 0. Added InputTooLarge tests for 65-byte input and 2-byte input at HERE=dataLimit-1 (`src/tests/task_worker_probe_test.zig:293`).
9. Git ignores cache logs, so this report transcribes the necessary results for preservation (`.gitignore:1`). The input limit is tied to result.len (64 bytes) with no independent setting (`src/task_worker_probe.zig:179`). BEGIN AGAIN passed validate but was never executed (`src/tests/task_worker_probe_test.zig:266`). Job lacks cancellation and deadlines and waits for executeWord to return, so running this entry would prevent join from returning. Validation cannot prove termination (`src/task_worker_probe.zig:168` and `:192`).

Each VM gets independently allocated Storage and State with no duplication by value. Preparation source is trusted test input. After validation the worker has exclusive VM access. The dedicated Writer sets only the required write_fn and context, leaving optional callbacks and operation tables null. Results are copied to an array owned by Job. The VM is freed after join (`src/task_worker_probe.zig:21`, `:26`, `:141`, `:155`, `src/tests/task_worker_probe_test.zig:9` and `:96`).

Runtime checks for permitted memory words rely on the existing VM. This validator offers no security boundary against hostile code and cannot establish operand consistency for every Op or runtime region permissions. Worker management area write restrictions remain incomplete (`src/task_worker_probe.zig:45`, `src/forth.zig:2511` and `docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md:22`).

## Tests and results

Existing tests cover memory, variable and Writer isolation across 2 workers and main, ownership of copied results, ABI depth, length and range violations, diagnostic overflow, rejection of forbidden words and expanded Ops, finite BEGIN/UNTIL computation and allocated bytes (`src/tests/task_worker_probe_test.zig:9`, `:65`, `:96`, `:115`, `:165` and `:186`). Items 1–9 above describe the 5 additional tests.

Tests ran on Windows from PowerShell. Actual zig version output was 0.17.1. Caches were written within the working tree. No speed or time measurements were taken. Build tool durations are excluded from measurements.

```powershell
$env:ZIG_GLOBAL_CACHE_DIR="$PWD\.zig-cache\global"
zig build test --summary all
zig build test -Ddebug=false --summary all
```

Both configurations exited 0 with 23/23 steps succeeded. The table summarizes actual output.

| Command | Build Summary and core tests |
|---|---|
| zig build test --summary all | 23/23 steps succeeded, 1205/1215 tests passed (10 skipped). Core had 1205 passes and 10 skips. |
| zig build test -Ddebug=false --summary all | 23/23 steps succeeded, 1133/1215 tests passed (82 skipped). Core had 1133 passes and 82 skips. |

Host/runtime and other targets were cached. The counts above cover core tests run this time. All 11 prototype tests passed without skips (`src/tests/task_worker_probe_test.zig:9` onward). Using the return value of builtinWord as an array index in an added test initially caused a type mismatch. Added explicit conversion to u16 and reran both commands above (`src/tests/task_worker_probe_test.zig:216`).

The following output gives actual allocation figures (`src/tests/task_worker_probe_test.zig:186`).

```text
default:     1353 bytes State=7171424 memory=67174400 data=32768 return=32768 float=32768 loops=131072 frames=65536 catches=1540096
debug=false: 1353 bytes State=6777936 memory=67174400 data=32768 return=32768 float=32768 loops=131072 frames=65536 catches=1540096
```

Total Storage was 69,009,408 bytes. Adding State gives 76,180,832 bytes by default and 75,787,344 bytes with debug=false. A failed command line appeared even on success after the size output to stderr, but both processes exited 0 and Build Summary reported all steps successful.

These allocation figures come directly from test output. They exclude OS page rounding, allocator overhead, thread stacks, actual committed memory, Snapshot and validation work arrays (`src/tests/task_worker_probe_test.zig:186`).

## Comparison with stopping criteria in detailed plan 4.1

| Condition | Results and pending checks |
|---|---|
| Cannot cancel an infinite loop with debug=false | The harness lacks cancellation. BEGIN AGAIN passes validation. Stop and collection require integration with 1352 before they can be demonstrated (`src/task_worker_probe.zig:168` and `src/tests/task_worker_probe_test.zig:266`). |
| Reentry or expansion bypasses validation | Rejects dynamic execution and forbidden Ops. Added missing checks for mismatched call Ops and cycles. Integration with all operands, runtime regions and restored code was pending and verified later (`src/tests/task_worker_probe_test.zig:115`, `:165` and `:197`). |
| Interference with main resources | Tests check isolation of logical memory, variables and dedicated Writers. Execution overlap and physical isolation of all host resources were pending and verified later (`src/tests/task_worker_probe_test.zig:9`). |
| Early release or residual state on reuse | Frees the VM after result copying and join. Tests result ownership after changing the source. Post-cancellation behavior and pool reuse were outside this check. Post-cancellation collection was tested later. Pool reuse checks were omitted by user decision on 2026-12-31 when VM reuse was deferred (`src/tests/task_worker_probe_test.zig:9`). |
| Cost violates usage conditions | Records bytes only. Thresholds were undecided. Timing measurements and cost acceptance checks followed later (`src/tests/task_worker_probe_test.zig:186` and `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:121`). |

## Decisions for 1357

Open questions include whether the initial version should reject dynamic execution, exclude PAD and avoid counted, and when to allow DO-family words. Decide whether to separate input limits from result capacity and how to define public errors and diagnostic limits (`src/task_worker_probe.zig:45`, `:130` and `:179`).

Checks at this stage excluded cancellation integration, validation after Snapshot restoration, runtime memory permissions, VM reuse after success, failure or cancellation, recursive auditing of all shared host state, generated code and other OS hardware. Integration, permissions, generated code and other OSs were checked later. Reuse checks were omitted by user decision on 2026-12-31 when VM reuse was deferred. This prototype alone establishes neither method adoption nor completion of the main 1053 audit. It also cannot demonstrate clearance of the stopping criteria in detailed plan 4.1 (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:121` and `docs/design/TASK_CONTROL_METHOD_COMPARISON.md:141`).

The prototype uses the existing core and Zig standard library without importing third-party code (`src/task_worker_probe.zig:2`).
