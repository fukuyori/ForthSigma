# Task 1352 — W1 cancellation path prototype

English · [日本語](TASK_CONTROL_PROTO_1352.ja.md) · [Index](README.md)

Created 2026-11-23 for 1352 under 1049. This document informs the choice of method. Adoption is a separate decision.
Work took place in `D:/tmp/forthz-1352` starting at `35523f6` (detached HEAD).

## 1. Assumptions and scope

The source references are `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:29`, `:121`, `:129`, `:251`, `:368`,
`docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md:17`、`docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md:5`、
`docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md:5`、`docs/validation/TASK_CONTROL_ACCEPTANCE.md:35`、
and `docs/design/TASK_CONTROL_METHOD_COMPARISON.md:90`.

The **provisional conditions** for G1 reject dynamic execution (EXECUTE, .execute Op, .local_execute, DEFER, DOES>, CATCH/THROW),
avoid counted in workers and exclude PAD. These conditions have no public specification status.
Rejection is implemented at `src/forth.zig:1855`, `src/forth.zig:1862` and `src/forth.zig:1868`.

This prototype covers cancellation and provisional rejection only. It excludes the full allowed-set checks of 1353/1360, Snapshot, TaskManager,
submission, result transfer, notification and resource ownership. Arbitrary Forth cannot yet be safely submitted to a worker.
The output and KEY-IOR callbacks provide test-only synchronization and reentry. Input and output remain outside the initial allowed set
(`src/tests/task_control_w1_test.zig:9`, `:24` and `:52`).

## 2. Changed files and design choices

| File | Changes, rationale and evidence |
|---|---|
| `src/forth.zig` | Added `worker_cancellation` defaulting to null and a check interval of 1024 to State (`:204`). Entry checks worker first, selecting `counted=false, worker=true` (`:1908`). Normal execution follows existing debug conditions and the plain instance. |
| `src/forth.zig` | Added a separate comptime worker argument to `runOperations` and `runOperationsLoop` (`:1913` and `:1957`). Combining worker/count is a compile error (`:1960`). |
| `src/forth.zig` | Confined entry and periodic checks every 1024 Ops to the worker instance (`:1963`, `:1976` and `:2014`). Frame boundaries do not consume the counter. Each fetched Op decrements it by 1. An inline guard also counts as 1 Op. |
| `src/forth.zig` | Only workers check expanded Ops (`:2016`). Rejects direct Ops, dictionary-based builtins, DEFER and DOES> (`:1855`–`:1878`). Added provisional rejection at direct host word entry (`:1546`). Removed executeBuiltin's worker check after review (now `src/forth.zig:2347`). |
| `src/core/defs.zig` | Added `RuntimeError.TaskCancelled` and code -282 (`:1266` and `:1532`). This prototype value follows the existing table's final -281. |
| `src/core/words_system.zig` | `CatchContext.handleError` returns cancellation before recovery, stack restoration or code conversion (`:124`). The VM CATCH recovery loop also returns before resumeCatch (`src/forth.zig:1930`). |
| `src/core/error_reporting.zig` | Added `TASK CANCELLED !` to existing message selection (`:109`). Quit's silent, stack-preserving contract remains separate. |
| `src/core/exception_registry.zig` | Workers return false without traversing or executing the message registry (`:85`–`:87`). Since the bool API cannot propagate cancellation, callbacks are skipped. |
| `src/forth_test.zig` | Registered the new test file in the root (`:4`). |
| `src/tests/task_control_w1_test.zig` | Added the following 10 tests (from `:74` onward). |
| `docs/development/TASK_CONTROL_PROTO_1352.md` | This report. |

The cancellation marker uses the existing release store in `Cancellation.request` and acquire load in `isRequested`
(`src/core/runtime_base.zig:52`–`:60`). No other thread changes the pointer in State during execution.
The requesting thread changes only the atomic value in Cancellation. Retain the token through stop and join
(`src/tests/task_control_w1_test.zig:19` and `:58`–`:63`).

The prototype constant 1024 guarantees no cancellation deadline. Native processing contains no checkpoints from this loop.
The real-time stop bound including native calls was pending and later verified (`src/forth.zig:1976` and `:2014`).

### Error code and diagnostics

Errors absent from the registered table lead `throwCodeOf` to unreachable, so the code was registered as well
(`src/core/error_reporting.zig:273`–`:280`). As with StepLimit, the implementation both registers the code and bypasses CATCH.
The provisional -282 goes to 1357/D06 for decision. The public TASK API value remains open.
Reverse THROW lookup excludes only TaskCancelled to keep -282 THROW in normal VMs producing Thrown
(`src/core/words_system.zig:275`–`:285`). Initial workers reject THROW itself (`src/forth.zig:1855`).

Diagnostics follow the existing report behavior for ordinary failures, including cleanup, debug logging and backtrace conditions
(`src/core/error_reporting.zig:22`–`:79` and `:109`). This implementation does not use report for task termination notification.
A future TaskManager must decide how to recognize TaskCancelled before diagnostics and map it to cancelled.

## 3. Reentry and conversion sites

Checked the audit table's 22 sites against current sources using `rg -n 'executeWord\(' src/core`.
In the table, rejection refers to W1's provisional builtin rejection (`src/forth.zig:1855`). Full allowed-set checks are separate.
Propagation indicates local inspection of try/return at the call site. Paths without tests remain unproven.

| Current file:line | Local behavior and W1 handling |
|---|---|
| `src/core/csv_reader.zig:137` | Propagates with try. Rejects READ-CSV. |
| `src/core/exception_registry.zig:136` | catch return false loses the original failure. `:87` stops worker registry processing before callback entry. |
| `src/core/execution_control.zig:76` | Saves the failure. `:80` converts only its own StepLimit to a code, but end failure at `:88` can replace the original error. Rejects EXEC-LIMITED and never selects counted. |
| `src/core/input_redirect.zig:35` | Propagates with try. Rejects INFILE-EXECUTE. |
| `src/core/macro_substitute.zig:139` | Propagates with try and converts capture failure to ior only after success. Rejects the SUBSTITUTE family. |
| `src/core/output_redirect.zig:27` | Propagates with try and checks output errors only after success. Rejects OUTFILE-EXECUTE. |
| `src/core/words_compiling.zig:75` | Propagates with try. Rejects EXECUTE and its direct Op. |
| `src/core/words_debug.zig:341` | Propagates with try. Rejects DBG. |
| `src/core/words_dictionary.zig:57` | Propagates with try. Rejects TRAVERSE-WORDLIST. |
| `src/core/words_names.zig:32` | Propagates with try. Rejects IN-VOCABULARY/IN-WORDLIST. |
| `src/core/words_names.zig:147` | Propagates with try. Rejects MAP-VOCS. |
| `src/core/words_names.zig:156` | Propagates with try. The same rejection covers the Macros branch of MAP-VOCS. |
| `src/core/words_numeric.zig:31` | Propagates with try. Rejects BASE-EXECUTE. |
| `src/core/words_parsing.zig:118` | Propagates with try. Rejects EXECUTE-PARSING. |
| `src/core/words_parsing.zig:165` | Propagates with try and closes via defer. Rejects EXECUTE-PARSING-FILE. |
| `src/core/words_strings.zig:123` | Propagates with try. Rejects $ITER. |
| `src/core/words_strings.zig:179` | Propagates with try. Rejects $[]MAP. |
| `src/core/words_strings.zig:271` | Saves the result and evaluates try result before capture failure at `:276`. Rejects $TMP/$EXEC. |
| `src/core/words_strings.zig:298` | Propagates with try and converts capture failure to ior only after success. Rejects >STRING-EXECUTE. |
| `src/core/words_system.zig:268` | Propagates with try. Rejects PERFORM. |
| `src/core/words_system.zig:297` | Added cancellation exclusion to common CATCH handleError (`:124`). Workers reject CATCH itself. |
| `src/core/words_value_extensions.zig:124` | Propagates with try. Rejects WRAP-XT. |

The VM's `wordInLoop` can route DEFER and DOES> back to executeWord (`src/forth.zig:1731`).
Worker Op checks and executeWord entry checks reject them (`:1546`, `:1862` and `:2016`).
Colon calls use frames within the same loop. Reentry from native code into executeWord selects the dedicated path again using the State marker
(`:1881`–`:1910`). Tests also verify native reentry with an existing worker marker
（`src/tests/task_control_w1_test.zig:89`）。

## 4. Additional tests and results

Tests ran from PowerShell with Zig 0.17.1. Caches stayed inside the working tree.
No speed or time measurements, benchmarks or disassembly comparisons were performed.

```powershell
$env:ZIG_GLOBAL_CACHE_DIR = 'D:\tmp\forthz-1352\.zig-global-cache'
$env:ZIG_LOCAL_CACHE_DIR = 'D:\tmp\forthz-1352\.zig-cache'
zig build test --summary failures
zig build test -Ddebug=false --summary failures
zig build test -Ddebug=false -Doptimize=fast --summary failures
```

| Added test | Coverage and evidence |
|---|---|
| Infinite loop | A request from another thread causes BEGIN AGAIN to return TaskCancelled (`src/tests/task_control_w1_test.zig:77`). Checks that a worker consumes no budget even with step_limit and keep_counting set (`:54`–`:69`). |
| Nested colon definitions | Cancels a loop containing INNER→MIDDLE→JOB calls and specialized one_plus (`:78`). |
| Inline expansion | Checks that INC in the loop has an inline guard and specialized Ops are present before cancellation (`:37`–`:47` and `:82`). |
| Native reentry | An existing worker JOB enters SPIN through the test KEY-IOR callback and returns with the same cancellation (`:23` and `:86`). |
| CATCH bypass | A test callback enters a worker from outer interpreted and compiled CATCH. TaskCancelled propagates outward (`:90`). CATCH remains forbidden inside workers. |
| Entry check, code and diagnostics | A pending request cancels before pushing 99. Checks code -282, common CatchContext bypass and diagnostic text (`:95`). |
| Provisional rejection | Rejects EXECUTE Op, XT locals, DEFER, words with DOES>, CATCH, THROW and PAD (`:112`). |
| Blocking diagnostic callbacks | A registered callback leaves SEEN unchanged in a worker and runs once the marker is removed (`:135`). |

The requester waits atomically for a test-only write callback to signal entry, then calls Cancellation.request.
No clock or sleep is used. After return the test joins the requester and checks restoration of frame and catch depths.
With the marker removed it also checks that 40 2 + yields 42 in the same VM (`src/tests/task_control_w1_test.zig:9`–`:75`).
This cannot establish reuse of every State field.

The revision including 10 additional tests exited with code 0 and no failure output in all 3 configurations.
`--summary failures` omits success counts. Existing configuration and OS skips preclude a claim that all tests ran in every configuration.
The execution wrapper produced the following output.

```text
PASS: zig build test --summary failures (exit 0)
PASS: zig build test -Ddebug=false --summary failures (exit 0)
PASS: zig build test -Ddebug=false -Doptimize=fast --summary failures (exit 0)
```

`zig fmt --check` exited 0 for every changed Zig file.
`git diff --check` also exited 0 (Git warned about LF/CRLF line endings).
The table above gives test implementation locations by file:line. Registration is at `src/forth_test.zig:4`.

Initial failures and corrections are recorded separately. AccessDenied on cache creation first stopped the build before compilation.
Restricting caches to the working tree through environment variables resolved this. A Zig 0.17.1 build attempt with `--global-cache-dir`
failed because the argument was unsupported, so the final commands used the environment variables above.
The first test run lacked `.zig-cache`, causing 15 host tests to fail on file creation and related operations.
The 1 additional CATCH test used KEY, which did not connect to the callback, so the expected error was missing.
Prepared `.zig-cache` and changed the test to KEY-IOR. These failures predate the final results.

## 5. Results against the stopping criteria in detailed plan 4.1

| Condition (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:121`–`:127`) | Findings and limits |
|---|---|
| Cannot cancel an infinite loop with debug=false | BEGIN AGAIN, nesting and inline/specialize cancellation tests passed with debug=false and optimized builds (section 4). No failure to stop was observed within this scope. The native processing time bound was pending and later verified. |
| Reentry or inlining escapes to the normal path | Additional tests of reselection via the State marker, dynamic execution rejection and propagation through outer CATCH passed (section 4). These tests showed no escape. Execution tests of the entire allowed set and all callbacks were pending and later completed. |
| Interference with main memory, I/O, UI or other resources | Pending then verified later. Dedicated test State/Storage/Writer objects alone cannot establish concurrent isolation for 1353/1358. |
| Release before collection or residual state on reuse | Tests destroy the token and VM only after cancellation returns and the requester joins (`src/tests/task_control_w1_test.zig:36` and `:58`–`:63`). Result transfer and production reuse were outside this check. Result transfer was tested later. Reuse checks were omitted by user decision on 2026-12-31 when VM reuse was deferred. |
| Cost violates usage conditions | Pending then verified later. No thresholds were adopted or speed or time measurements made here. Hand off to 1355/1356/1357. |

Outstanding conditions do not count as passes. This prototype alone cannot establish suitability of an independent Forth VM.
It offers partial cancellation evidence for acceptance rows AC-01/AC-03. Actual task acceptance also requires continued main operation under AC-02
（`docs/validation/TASK_CONTROL_ACCEPTANCE.md:40`〜`:42`）。

## 6. Normal-path generated code and leads for 1355

The entry uses `.never_inline` to call `runOperations(false, false, ...)` and `runOperations(false, true, ...)` separately
(`src/forth.zig:1908`–`:1910`). The check counter, atomic load and Op rejection checks sit inside worker comptime conditions
(`:1957`–`:1964`, `:1976` and `:2014`). These source details help identify the plain instance.

**Whether machine code was unchanged remained to be checked at this stage and was checked later.** The executeBuiltin marker check was removed, but executeWord retains one. This adds 1 branch to ordinary interpretation and native reentry (`src/forth.zig:1546`). Compare changes to State layout, error sets, call targets, optimization and inline decisions too.
The “only 1 read at entry” expectation in detailed plan 9.1 cannot be applied directly to all generated code in this prototype.

Proposed procedure for 1355

1. Build the starting HEAD and this prototype into separate output locations with identical Zig 0.17.1, target, optimization, word groups and strip settings.
2. Obtain symbols and call relationships with debug=false and strip=false. Identify plain and worker runOperations instances by callers and arguments. Post-optimization names and whether a separate loop function survives were pending and later checked.
3. Compare disassembly for the plain loop body and its callees. Distinguish relocation and address differences from instruction changes. Verify that neither atomic loads nor the 1024 counter have entered the plain path.
4. Record extra branches in executeOperations and executeWord, effects on executeBuiltin callers, State field offsets and error set changes separately.
5. Record byte differences in executables and sections. Equal sizes alone cannot establish unchanged instruction sequences.

## 7. Pending checks and decisions for 1357

- The choice between W1, W2/W3 and other approaches remains open (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:255`–`:259`).
- Decide whether provisional dynamic execution rejection, PAD exclusion and avoidance of counted should become initial public restrictions. If extending access, audit and test each path. These tests cannot establish safety across all dynamic paths.
- Decide the 1024 Op interval, native processing to check, cancellation deadline, worker count and limits. Cost and response bounds were pending and later verified.
- Error -282, diagnostic format, precedence of success/failure/cancellation, conflicts with errors such as output_error, terminal notification and resource collection remain open. Existing executeBuiltin returns output errors before result (`src/forth.zig:2357`–`:2358`). Recheck this precedence if arbitrary callbacks become permissible.
- Compare runtime boundary costs for provisional rejection with moving checks toward reachability analysis in 1353/1360. Extra branches can remain elsewhere on the normal path even if the plain loop has no cancellation processing.
- Concurrent workers, TaskManager, result collection, Snapshot lifetime, all reuse items and actual Linux/WSL/macOS environments were outside checks at this stage. Collection, lifetime and other OSs were checked later, and the worker count was set to 1. Reuse checks were omitted by user decision on 2026-12-31 when VM reuse was deferred.
- Existing documents were left unchanged apart from test additions. Changes to `docs/plans/TASK_CONTROL_PLAN.md` and untracked supporting documents and other files existed at the start. No commits, tags, branch creation, pushes or tque updates were made.


## 8. Review changes and reassessment

This section records evidence after revisions. Added lines shifted initial investigation references in earlier sections. The following references use current line numbers for revised items.

### 8.1 Normal-path cost

Finding 1 is valid. Normal builtinInLoop also calls executeBuiltin (`src/forth.zig:1726`).
Removed the worker check in executeBuiltin (`src/forth.zig:2347`). Worker rejection occurs at executeWord entry
(`src/forth.zig:1546`) and in worker-only Op checks (`src/forth.zig:2016`).
FAST-THROW internally calls executeBuiltin(.throw) (`src/core/words_diagnostics.zig:27`),
so FAST-THROW itself joined the provisional rejection list (`src/forth.zig:1858`).
Direct host calls to the executeBuiltin API bypass this rejection. Safety for arbitrary host callbacks and direct API calls
remains outside this change. Full allowed-set and host contract checks remain for 1353/1360.

Finding 2 is also valid. The executeWord marker check adds 1 branch to ordinary interpretation and native reentry
(`src/forth.zig:1546`). In 1355 compare executeOperations entry as well as executeWord and its callees.
Also check call relationships between executeBuiltin and the normal loop after branch removal.
This task made no generated code or size comparison and no speed or time measurements.

Moving checks to a worker-only entry was considered. Op checks are already worker-only, but executeWord includes
forward/synonym recursion and builtin execution (`src/forth.zig:1548`), and allows native reentry.
Checking only 1 initial entry cannot cover reentry targets of callbacks that may be allowed later.
A dedicated executeWord requires separate native call contracts or complete pre-submission reachability checks with a guarantee
that targets cannot change at runtime. This design question was pending and feasibility was checked later. This revision retained the check.
Leave acceptance of this cost, migration toward 1353/1360 checks or selection of W2/W3 to 1357.

Added source interpreters EVALUATE, INCLUDE, INCLUDED, REQUIRE, REQUIRED and INCLUDE-FILE,
block LOAD/THRU and ASSERT(/ASSERT0(–ASSERT3( to provisional rejection (`src/forth.zig:1858`).
The sources are `src/core/words_input.zig:56`, `src/core/words_files.zig:117`, `:230`,
`src/core/blocks.zig:197` and `src/core/words_tools.zig:339`.
The current source shows no dictionary entry or Builtin named `INTERPRET`. `NAME>INTERPRET` is a separate word
(`src/forth.zig:870`). The change rejects existing interpreter entry points without adding a nonexistent Builtin.
Safety of all immediate words remains outside these checks.

### 8.2 THROW compatibility in normal VMs

Finding 3 is valid. Reverse THROW lookup now excludes only TaskCancelled (`src/core/words_system.zig:283`).
Numeric -282 is treated as Thrown and can be caught through interpreted CATCH, compiled CATCH and FAST-THROW.
Internal error.TaskCancelled continues to escape CATCH as in the original prototype (`src/core/words_system.zig:124`,
`src/forth.zig:1932`). The provisional diagnostic throwCodeOf value remains -282. Numeric input cannot generate internal cancellation.
Public adoption of the value remains a decision for 1357/D06.

### 8.3 Additional tests after revision

- `src/tests/task_control_w1_test.zig:154` — Convert 16 rejected Builtin types to word IDs via builtinWord and execute them through direct executeWord and manually placed call, call_builtin and builtin
  Ops. Check that all 3 Op types reject with InvalidExecutionToken. Pass no arguments to verify rejection before argument consumption.
- `src/tests/task_control_w1_test.zig:178` — Catch -282 THROW in a normal VM with interpreted and compiled CATCH.
  Also catch -282 FAST-THROW and verify that 3 copies of -282 remain on the stack.
- Retain the existing 8 prototype tests. Distinguish internal cancellation bypassing CATCH from catching numeric THROW.

For stopping criteria 4.1, this revision corrects changed normal THROW behavior and adds rejection paths. The pending conditions in section 5 remain.
The revision leaves adoption open. No external data or files outside the working tree were read or changed.


Test revision failures are also recorded. With debug=false, dictionary names ASSERT0(–ASSERT3( are excluded
(`src/core/defs.zig:67` and `src/forth.zig:982`). The first added test obtained word IDs with lookup(name).?,
causing a null unwrap panic with debug=false and StackUnderflow in optimized builds.
A missed replacement of names with builtins also caused 1 compilation error during correction.
The final version uses builtinWord to test unnamed registrations too (`src/tests/task_control_w1_test.zig:166`,
`src/forth.zig:1631`). Corrected normal and debug=false reruns exited 0 with no output.

The final 3 commands below all exited 0 with empty stdout and stderr.
The test target passed including 10 additional tests. Cache environment variables used the working-tree settings in section 4.

```text
zig build test --summary failures                                      exit 0
zig build test -Ddebug=false --summary failures                        exit 0
zig build test -Ddebug=false -Doptimize=fast --summary failures        exit 0
```

zig fmt --check on changed Zig files and git diff --check also exited 0.
Git warned of LF to CRLF conversion but reported no whitespace errors.
The 4 files edited for this review were src/forth.zig, src/core/words_system.zig,
src/tests/task_control_w1_test.zig and this report. Other changes and untracked files were present at the start.
No commits, tags, branch creation, pushes or tque updates were made.

## 9. Additional revisions for findings 5–7

This section records the final state. Test results and line numbers in sections 4 and 8 describe earlier work.
Retain G1's provisional rejection of dynamic execution, worker avoidance of counted and exclusion of PAD. Adoption remains open.
This round edited 3 files — `src/forth.zig`, `src/tests/task_control_w1_test.zig` and this report.

### 9.1 Ownership and restoration (finding 5)

Added synchronous entry `runAsWorker` to State. It sets the cancellation marker and uses defer to restore its prior value on success or failure.
A normal VM returns to null and worker reentry restores the outer marker. The caller must retain the token until return
(`src/forth.zig:1541`–`:1548`). This API does not permit concurrent execution of the same State on multiple threads.

Removed all direct assignments from tests. Callbacks also use runAsWorker and compare markers before and after reentry
(`src/tests/task_control_w1_test.zig:33`–`:40`). Tests check for null after TaskCancelled, rejection via InvalidExecutionToken, diagnostic test HostFailed
and normal completion (`:79`, `:123`, `:149`, `:175`, `:198` and `:220`).
The diagnostic callback blocking check moved into a test-only KEY-IOR callback running within the entry API's active scope (`:153`–`:180`).

### 9.2 Hang protection (finding 6)

Added a watchdog to the cancellation requester thread. At startup it sets a 30-second monotonic deadline and watches
finished both before entry and after requesting cancellation. Deadline expiry or clock lookup failure triggers panic and fails the test process.
Monitoring also covers escapes to the normal path where cancellation is no longer observed (`src/tests/task_control_w1_test.zig:21`–`:29`).
This protects against hangs. It provides neither performance measurements nor production worker stop guarantees. No elapsed time is collected or reported.
It cannot guarantee OS scheduling of the watchdog thread.

When execution returns, publish finished with release, let the watchdog read it with acquire and destroy the token and VM after join.
The watchdog changes only test atomics and Cancellation, leaving the State marker untouched
（`src/tests/task_control_w1_test.zig:24`〜`:25`、`:68`〜`:73`）。
On expiry, fail the process without attempting to reclaim a VM that is still running.
On 2026-12-31, deliberately disabling cancellation polling on Windows caused the watchdog to panic at the 30-second deadline and the test process to fail with exit code 3.

### 9.3 Debug conditions (finding 7)

Split out the check that counted is never selected. It returns SkipZigTest if defs.debug_enabled is false.
Only this test sets step_limit=1 and keep_counting=true and verifies TaskCancelled and zero budget consumption
(`src/tests/task_control_w1_test.zig:64`–`:78` and `:91`–`:94`). This check provides no evidence with debug=false.
Basic BEGIN AGAIN, nesting, inline, native reentry and outer CATCH cancellation tests still run with debug=false
(`:87` and `:96`–`:110`). Adding 2 tests for normal completion restoration and debug-only checks brought W1 to 12 tests (`:87`–`:222`).

### 9.4 Stopping criteria and decisions for 1357

Of detailed plan 4.1's failure to cancel, reentry escape and residual state on reuse, this round checked cancellation propagation and restoration of the entry marker.
Full State reuse, concurrent isolation, resource collection, native stop bounds, generated normal-path code and cost were outside the checks at this stage. Isolation, collection, stop bounds and cost were checked later. Reuse checks were omitted by user decision on 2026-12-31 when VM reuse was deferred
(`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:121`–`:127`). These checks alone cannot justify adopting the method.
Task 1357 must decide whether to use the synchronous entry lifetime contract and reentry restoration in production and retain test deadlines and process failure policy in CI.
Decide separately on production cancellation deadlines. All findings 5–7 were addressed.
No commits, tags, branch creation, pushes or tque updates were made. No external data or files outside the working tree were accessed.

### 9.5 Results of this round

The following commands ran from PowerShell with Zig 0.17.1 and the working-tree cache settings from section 4.
`--summary all` displays result counts. Automatically reported build durations are excluded from measurements.

| Command | Summary of actual output | Exit code |
|---|---|---|
| `zig build test --summary all` | Final sources had 23/23 steps succeeded. Rerun core tests had 1206/1216 passed, 10 skipped. Other tests and execution checks were cached. | 0 |
| `zig build test -Ddebug=false --summary all` | 23/23 steps succeeded, 1314/1413 tests passed, 99 skipped. Core had 1133 passed, 83 skipped. | 0 |

The initial normal run succeeded with 1387/1412 passed and 25 skipped. The normal completion restoration test was added after compilation started,
so the table uses a rerun on final sources. The debug=false run used sources including the normal completion test.
Both had 1216 total core tests. With debug=false the dedicated test from 9.3 is skipped
(`src/tests/task_control_w1_test.zig:91`–`:94`). Counts from other cached tests were excluded from final displayed counts.
`zig fmt --check src/forth.zig src/tests/task_control_w1_test.zig` and `git diff --check` exited 0.
The latter warned of LF/CRLF conversion in existing modified files and reported no whitespace errors.
These additional revisions included neither an optimized rerun nor speed or timing measurements.
