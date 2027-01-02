# Task control 06-C — Public words and documentation (1379)

English · [日本語](TASK_CONTROL_IMPL_1379.ja.md) · [Index](README.md)

Created 2026-11-24 by Roku. Dedicated worktree `D:/tmp/forthz-1379`.

## 1. Specification and current scope

The user's latest instructions adopt the recommendations for questions 1–10 in section 9 of the [public API proposal](../design/TASK_CONTROL_PUBLIC_API_PROPOSAL.md) as the final specification. These instructions supersede any remaining references to open decisions in the proposal. The basis is decisions D03–D08, usage conditions, the state machine, and wait registration.

Registered 10 operations and 48 constants in EXTENSION. Ordinary failures return ior. Argument errors, logical memory errors, missing interfaces, and terminal interruptions use existing THROW paths. Following the 2026-11-24 user decision in section 8, paint kind=5 connects to task_paint and host_paint from 1370.

## 2. Changed files and highlights

| File | Highlights |
|---|---|
| `src/core/defs.zig`, `words_extension.zig`, `words_task.zig` | Builtins for operations and constants, EXTENSION registration, word set exclusion, fixed numeric values, stack checks, and host interfaces. Keep EXEC-LIMITED at the end for builds without debug. |
| `src/core/host_interface.zig`, `src/main.zig` | Connect the main-only Task callback and a Service with a stable address. Borrow the common Wake from the existing Runtime. |
| `src/host_task_api.zig` | Positive opaque IDs, Snapshot and task mapping tables, lazy initialization, budgets, public operations, wait adapters, and collection. |
| `src/core/task_snapshot.zig`, `task_permissions.zig` | Check the saved image's search order, case sensitivity, and code before submission. The worker repeats the existing checks after restoration and optimization. |
| `src/core/task_job.zig`, `task_job_queue.zig` | Preserve worker execution exceptions using existing THROW codes. Keep cancellation-only return code -282 out of public diagnostics. |
| `src/core/task_wait.zig` | Add a mask for simultaneous read/write and other events on one target, an internal paint kind, and painted/capability_lost reasons. Keep Zig enum ordinals private. |
| `src/host_task_wait.zig`, `host_wake.zig` | POSIX watch capacity for bidirectional I/O on up to 64 targets and the signal pipe. Connect paint registration, queries, and deregistration from 1370 to the common wait. Preserve the Windows simultaneous handle limit. |
| `src/host_window.zig` | Expose operations to advance paint notifications from the macOS child and monitor its pipe during common waits. |
| `src/core/help_text.zig`, `words_help.zig` | English and Japanese descriptions for all 58 new words and a worker field. Classify existing words in HELP as well. |
| `scripts/word-reference.py`, `docs/word-reference/*` | Worker field based on builtin permissions and registration type, English and Japanese sources, examples, and source comparison records. |
| `docs/WORD_REFERENCE*.md`, `docs/README*.md`, and `README*.md` at the repository root | English and Japanese lists of 1,987 entries retaining every registration, minimal examples, restrictions, and links to details. |
| `src/tests/task_public_api_test.zig`, `src/runtime_test.zig` | Register public API tests using a real Wake in runtime. |
| `src/tests/help_test.zig`, `graphics_test.zig`, `extension_test.zig` | Expected worker field output and rejection of images containing excluded new builtins and constants. |
| `tests/scripts/check-task-public.fs`, `verify-task-public-matrix.py` | Forth ABI tests on the executable, representative test and build configurations, and presence checks for all 58 words. |

Existing edits to `CORE_EXTENSION_DESIGN_DECISIONS.md` and `TASK_CONTROL_DETAILED_PLAN.md` and the untracked proposal and 1386 measurement document were present before implementation. Their contents were preserved.

## 3. Design choices

### Handles and ownership

A single process-wide monotonically increasing atomic counter issues public IDs. Reject 0 and negative values, and fail on exhaustion of the positive signed cell range. Keep slot numbers and pointers private. Use separate Snapshot and task tables. Check VM ownership and the internal Handle's epoch and serial. Release invalidates every numeric copy at once. A reused slot receives a new ID.

SUBMIT takes owned copies of the input and entry name. Failed admission leaves existing requests intact. Transfer the Snapshot execution reference to the queue and retain it through cleanup. RELEASE invalidates the external ID and requests cancellation of unfinished work. The management layer collects after physical handoff without a synchronous join in RELEASE.

### One VM and budgets

A separate FreshVm for preflight would allow 2 VMs to coexist while the worker runs. Instead inspect the saved Snapshot's search order, case flag, Words, and Ops directly. Avoid copying State by value or executing the main VM. The worker still creates a fresh VM every time and rechecks restored and specialized code and runtime memory. Passing preflight alone grants no execution permission.

Input/result limits by use case are G1 128/512 KiB, G2 128/128 KiB, T1 2 MiB/64 KiB, and I1 128/4 KiB. Respective queue deadlines are 50/100/100/200 ms. Count owned input and maximum result reservations against the 16 MiB budget until release.

Preflight checks that State and all regions of Storage.allocate for the worker VM total at most 76 MiB. A shared allocator atomically limits concurrent allocations by main and worker. Subtract 4 MiB for OS and related resources, 10 MiB for management, rounding and headroom, Service, and 128 KiB of wait scratch space from 128 MiB. Allocator budget exhaustion gives LIMIT. Failure of the backing allocator gives -257. Acceptance checks on total OS reservation and commitment were pending at this point. Later measurements found a maximum increase in committed memory of about 77 MB on both Windows and Linux, or about 91 MiB on Windows including reservations. The preflight checks alone cannot guarantee a physical 128 MiB bound.

### Lazy initialization and shutdown

Service has a stable address, but initialization of the queue, worker, and Reaper waits for the first operation word. Constants and REQUIRE-EXTENSION alone leave them uninitialized. Borrow main's existing common Wake so I/O and task notifications share a destination. Service can also own a dedicated Wake for tests and embedding.

After initialization, bind Reaper to the existing host_task_reap. BYE and explicit owner exit stop admissions and initiate cancellation, collection, and worker join. Service survives REPL errors, ABORT, and QUIT. If the worker cannot stop, keep Service, the VM, and related resources alive and take the existing host_task_stop exit code 1 path.

### Waits and diagnostics

TASK-WAIT-MANY prevalidates all target and output ranges, alignment, overlaps, counts, and capacity. SHORT returns the required count without registration. Keep the internal registration only during the call, holding internal task ledger references from attach to detach. Sort all ready entries by public index and return their original tags. Distinguish the overall deadline from individual clocks and report deadline and readiness together. Return simultaneous read/write readiness as a bit set.

On the equivalent of Ctrl+C, deregister and return UserInterrupt (-28). Commit to the output array after restoring the interruption scope to prevent partial copies before THROW. With files=false, reject the I/O kind with NO-CAPABILITY. Painting uses registration, queries, and deregistration from 1370 with the window lifetime generation and fixed target. On macOS, add the AppKit child's notification pipe to the common wait and process a bounded amount of input before probing. Pipe readiness alone cannot establish paint completion.

Record worker exceptions, ABI violations, and queue expiry as a failed terminal state with a primary diagnostic. Keep these separate from STATE's own ior. Results and diagnostics use complete, nonconsuming copies. SHORT preserves the destination. State 5 identifies cancellation. The public API keeps -282 private.

## 4. Effects on existing behavior

No per-instruction cancellation checks were added to the ordinary VM. The revised storage of worker exceptions applies only to task_job. Tests check that executions using no tasks create no worker. This round excludes measurements of performance, startup speed, and size.

Additional Builtin enum entries change the inputs to the saved image ABI signature. Following the [existing image format policy](../spec/IMAGE_FORMAT45.md), matching magic values alone give no compatibility guarantee for images saved by another implementation version. This round excluded load compatibility tests with images saved before the work.

Following the user decision on 2026-11-24 and the review, HELP remains English-only. Display the worker field only with EXTENSION enabled and derive the classification from the allowlist for the described builtin. For colon definitions and synonyms display `worker: depends on definition`. Japanese descriptions belong in the Japanese complete word reference. See section 11.

## 5. Tests and results

The following checks completed with exit code 0. Commands ran from PowerShell with `ZIG_GLOBAL_CACHE_DIR` set to `.zig-global-cache` inside the worktree after AccessDenied with the default cache. Build parallelism used `-j2`. The checks excluded speed and timing commands and `--summary all` because it includes timings.

| Check | Result |
|---|---|
| `zig build test` | Passed, including existing core, host, runtime, and freestanding checks. |
| `zig build test -Ddebug=false` | Passed |
| `zig build runtime-test` | Passed, including the 16 tests from the preceding round. |
| `zig build` and `zig-out/bin/sigma.exe tests/scripts/check-task-public.fs` | Passed. The Forth file exits through BYE after its checks. |
| `python tests/scripts/verify-task-public-matrix.py` | Passed in 11 configurations C00/C01/C06/C07/C08/C09/C11/C13/C14/C15/C16. Each configuration ran tests, built the executable, and checked presence or absence of all 58 words. Builds with EXTENSION also ran Forth ABI tests. |
| Linux cross-build | Passed with `-Dtarget=x86_64-linux-musl -Dx11=false -Daudio=false`. Graphics, extension, and files enabled. |
| macOS cross-build | Passed with `-Dtarget=aarch64-macos -Dgraphics=false -Daudio=false -Dx11=false`. Extension and files enabled. |
| `zig fmt --check` on all changed and added Zig files | Passed |
| `python scripts/word-reference.py --check --sigma zig-out/bin/sigma.exe` | Passed. Complete dictionary comparison found no missing items. All 28 guide examples and 484 individual examples passed. |
| `python scripts/check-docs.py` | Passed with 0 findings. |
| `git diff --check` | Passed |

CONFIGS in `verify-task-public-matrix.py` specifies the feature flags. Records in the worktree include `.work/task-public-matrix/results.json` and each configuration's `*-test.log`, `*-build.log`, `*-forth.log`, and related logs. Cross-build output directories are `.work/task-public-cross/linux` and `.work/task-public-cross/macos`. This run excluded execution on other operating systems.

The initial full test run failed an existing output comparison after adding the worker row to HELP. Updating expectations and rerunning resolved the failure. The Forth file verification script normalizes Windows CRLF. Removed `translucent.png` generated by the individual example check. The successful results exclude the initial failure.

## 6. Public test coverage

Tests invoke the public words from Forth and check successful submission, waiting, state, results, release of both IDs, copies, retry after insufficient capacity, nonconsuming retrieval, stale IDs, IDs from another VM, invalidated Snapshots, missing entries, forbidden entries, RESULT before termination, ABI violations, failed and cancelled terminal states, older Snapshots after ordinary variable updates, and preservation of results across ABORT/QUIT.

Further tests cover BUSY, Snapshot count and image size, positive ID exhaustion, allocator failure and extra budget exhaustion, common clock failure, insufficient combined wait capacity, simultaneous readiness, duplicates, simultaneous deadline and readiness, combined I/O reason bits, and cleanup after simulated Ctrl+C. Conversion to public QUEUE-EXPIRED and STOP-UNCONFIRMED diagnostics is checked by injecting host-owned metadata after physical return. Existing queue, schedule, and reap tests separately cover actual transitions, unresponsive workers, and the race between normal return and cancellation.

## 7. Outstanding checks

- Execution on Linux and macOS and integration with actual terminal Ctrl+C and real I/O. Section 10 verifies a real Windows paint window. Cross-building alone does not establish execution on another OS. As requested, Claude handles Linux execution on another machine.
- Speed, startup, executable size, reserved and committed memory including OS resources, and acceptance against the D07 timing and capacity targets. This round excludes measurements.
- Real backend paint waits on Linux and macOS were covered by tests that passed on 3 operating systems on 2027-01-01 (tque 4687). Section 10 records the optional Windows test.

## 8. User decision on paint waits (2026-11-24)

Lemon's answer resolved the public display destination ID and target width. The current kind=5 specification follows.

- id=0 denotes the host's single native window. For id≠0 return the same TASK-E-HANDLE (-300) used by existing target checks.
- arg0 is the one-cell shown value from the existing GFX-WINDOW-FRAMES. Only 0 is valid for arg1. A nonzero value causes THROW -24 before host initialization or registration.
- Return TASK-E-NO-CAPABILITY (-311) for Tk, DISPLAY-AUTO choosing Tk, a missing native window, or graphics=false. Unresolved AUTO and terminal output also lack capability per 1370.
- Map InvalidTarget from 1370 to TASK-E-HANDLE (-300) for target 0, an unsubmitted number, or a number outside the current window lifetime. Check capability and window presence first. Internal host failures give TASK-E-HOST (-312).
- Termination of the previous lifetime through close or reopening after registration gives RELEASED (512). Loss of capability gives CAPABILITY-LOST (4096). Backend completion reaching the fixed target gives PAINTED (2048). Close takes precedence over a previously reached target. Physical presentation may still be pending.
- Future multiple display destinations can extend id semantics. Reserve arg1 for a 2-cell target extension. This work adds neither a word to issue new IDs nor a 2-cell target.

Perform ordinary target array checks and the SHORT check first. Unregister paint targets on every normal return, error, and interruption path. There are no remaining user decisions for this scope. The assigned contributors will record the decisions in the 3 higher-level documents, which are unchanged here.

## 9. Worktree

HEAD remained at `abadd1b`. There were no commits, tags, branches, pushes, tque edits, writes outside the worktree, or speed or timing measurements. Existing changes remain intact and the new work stays uncommitted. The user report includes the final `git status --short`. No third-party code or libraries were added.

## 10. Follow-up tests for paint kind=5

Additional public API cases cover paint completion after registration, an already reached target, pending, close after registration, id≠0, arg1≠0, target 0, unsubmitted targets and targets from earlier lifetimes, no window, DISPLAY-TK and AUTO → Tk, and simultaneous readiness of I/O, paint, and a clock. Both the public tests and executables in representative configurations check rejection with graphics=false.

The optional test `public paint real native window wait (opt in)` uses the existing FORTHZ_PAINT_SMOKE flag. It opens a native window, puts the actual shown value from GFX-WINDOW-FRAMES in arg0, calls public TASK-WAIT-MANY, and checks PAINTED and a repeat query after completion. The bounded wait prevents hangs without measuring elapsed time.

The Windows real-window test passed. After `zig build runtime-check -j2` installed `zig-out/runtime-tests/x86_64-windows/test.exe`, the executable ran directly with `FORTHZ_PAINT_SMOKE=1`. Both the public API real-window test and the existing 1370 real-window test passed. Of 174 tests, 169 passed, 5 skipped, and 0 failed. The direct run log `.work/1379-paint-smoke.log` serves as evidence for optional tests independently of build cache skips.

The initial added tests required fixes to test display word names and array alignment. The real-window follow-up exposed HANDLE from frame numbers left by a simulated test. That test now restores Source at exit. The successful rerun excludes the initial failure.

The requested checks `zig build test -j2`, `zig build test -Ddebug=false -j2`, and `zig build runtime-test -j2` passed again. After revising test sources, update the generation source record for the complete word reference. `python scripts/word-reference.py --check` and `python scripts/check-docs.py` also passed with 0 documentation findings. The representative configurations and all subsequent checks exited with code 0.

| Follow-up check | Result |
|---|---|
| `zig build test -j2` | Passed |
| `zig build test -Ddebug=false -j2` | Passed |
| `zig build runtime-test -j2` | Passed |
| `python tests/scripts/verify-task-public-matrix.py` | All 11 configurations passed. Checked tests, builds, presence of the 58 public words, Forth ABI when EXTENSION is enabled, and NO-CAPABILITY when files/graphics are disabled. |
| Linux — `zig build -Dtarget=x86_64-linux-musl -Dx11=false -Daudio=false -j2 --prefix .work/task-public-cross/linux` | Passed. Build only. |
| macOS — `zig build -Dtarget=aarch64-macos -Dgraphics=false -Daudio=false -Dx11=false -j2 --prefix .work/task-public-cross/macos` | Passed. Build only. |
| `zig build -j2` | Passed |
| `zig fmt --check` on all added or changed Zig files | Passed. The first check detected formatting differences in the HELP table. Rechecked after `zig fmt`. |
| `python scripts/word-reference.py --check --sigma zig-out/bin/sigma.exe` | Passed for all 1,987 entries, with no omissions against the actual dictionary. All 28 guide examples and 484 individual examples passed. |
| `python scripts/check-docs.py` | Passed, 0 findings |
| `git diff --check` | Passed |

The final formatting difference involved whitespace in the HELP table. Rebuilt the executable after formatting and checked documentation examples against it. Also updated the generation source record to the final sources. Removed the generated `translucent.png`. Results are in `.work/1379-validation.json` and command logs in `.work/1379-*.log`. The rectangle paint check tests functionality only. It measures no speed, time, size, or resource consumption.

Integration of kind=5 and the requested checks are complete following the user decision. Remaining work covers execution on other operating systems in section 7 and acceptance in a separate scope. No outstanding decision blocks this implementation.

### git status --short during the paint follow-up

The existing edits and untracked status of the 3 designated documents were preserved. No writes to those documents, commits, tags, branches, pushes, or tque changes were made.

```text
 M README.ja.md
 M README.md
 M docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md
 M docs/README.ja.md
 M docs/README.md
 M docs/plans/TASK_CONTROL_DETAILED_PLAN.md
 M docs/word-reference/WORD_REFERENCE.ja.md
 M docs/word-reference/WORD_REFERENCE.md
 M docs/word-reference/WORD_REFERENCE_GUIDE.ja.md
 M docs/word-reference/WORD_REFERENCE_GUIDE.md
 M docs/word-reference/guide.en.txt
 M docs/word-reference/guide.ja.txt
 M docs/word-reference/translation-sources.json
 M docs/word-reference/translations.ja.tsv
 M docs/word-reference/usage-overrides.json
 M scripts/word-reference.py
 M src/core/defs.zig
 M src/core/help_text.zig
 M src/core/host_interface.zig
 M src/core/task_job.zig
 M src/core/task_job_queue.zig
 M src/core/task_permissions.zig
 M src/core/task_snapshot.zig
 M src/core/task_wait.zig
 M src/core/words_extension.zig
 M src/core/words_help.zig
 M src/host_task_wait.zig
 M src/host_wake.zig
 M src/host_window.zig
 M src/main.zig
 M src/runtime_test.zig
 M src/tests/extension_test.zig
 M src/tests/graphics_test.zig
 M src/tests/help_test.zig
?? docs/development/TASK_CONTROL_IMPL_1379.md
?? docs/measurements/TASK_CONTROL_MEAS_1386.md
?? docs/design/TASK_CONTROL_PUBLIC_API_PROPOSAL.md
?? src/core/words_task.zig
?? src/host_task_api.zig
?? src/tests/task_public_api_test.zig
?? tests/scripts/check-task-public.fs
?? tests/scripts/verify-task-public-matrix.py
```

## 11. Review fixes (2026-11-24)

The following results reflect source inspection for each finding. The 3 designated documents covering design decisions, the detailed plan, and the public API proposal remained unchanged. This round involved no measurements, commits, tags, branch operations, pushes, or tque edits.

| Finding | Verification and response |
|---|---|
| 1 | `words_help.describe` classified words by the kind of the lookup result, so search order and name collisions could separate the classification from the description. Look up the described name in the startup, EXTENSION, GRAPHICS, and AUDIO builtin definition tables and pass it to `task_permissions.policy`. User definitions show the existing SEE guidance and `depends on definition`. Library colon definitions and synonyms use the same classification. Avoid describing PLOT containing EXECUTE as conditionally allowed. HOST-OS is absent from the current allowlist and therefore forbidden regardless of search order. The allowlist itself remains unchanged. |
| 2 | Display the worker field in English only when EXTENSION is enabled. Remove parallel Japanese text and duplicate worker descriptions from HELP for all 58 words. Point users to `docs/word-reference/WORD_REFERENCE.md`. Update the Japanese TSV references to `WORD_REFERENCE.ja.md` too. Revise the English and Japanese manuals, expected HELP and graphics results, and classification generation for the complete word reference. Verify word names and stack effects against the common source and numbers, units, and success conditions against the existing English and Japanese descriptions. The Japanese TASK-FAILED description now also notes that a TASK-STATE query itself can succeed with ior=0. |
| 3 | notification_failed did remain set. CANCEL/RELEASE clear the previous flag before the call and clear the current flag when reading it afterward. For a terminal task, return 0 without letting a past or concurrent notification failure cause the operation to fail. RELEASE consumes the external ID as specified. |
| 4 | On state retrieval failure in STATE and similar words, return as many zero values as there are outputs and ior=-312. A clock failure during WAIT deadline calculation also returns `0 8 -312` without throwing HostFailed. |
| 5 | Confirmed the failure path for deadline addition ran after ensure. Compute the WAIT deadline, WAIT-MANY overall deadline, and kind=4 deadlines once before ensure. Use the calculated values during registration. Because ms is i64 and addition uses i128, even the largest ms value fits with ordinary clock readings. Check overflow when adding to the i128 clock value. |
| 6 | Clearing allocation_limited at allocator entry allowed another allocation to erase the flag. Clear it only where allocationCode reads it. Added a regression test that still gets -305 after an intervening successful allocation following a limit violation, then returns to -257 after reading the flag. |
| 7 | Remove paint_source.select from paintCapable to keep preflight read-only. Call select in registerPaint and probePaint to retain capability loss checks during registration and probing. |
| 8 | Compared the saved format, restoration logic, and permission checks below. No Op kind found only in the saved format lacked preflight handling. |

### Comparing saved and worker Ops

`image_encoder.encode` converts the start of an inline expansion back into `.call` holding the original word ID and fills the rest with `.branch`. Ordinary `.call_colon` also becomes `.call`, and specialized primitives revert to `.call_builtin`. `image_format.writeOperation` additionally checks the upper bound on serializable OpKind values.

`task_permissions.Inspector.code` handles every saved `.call`, `.call_builtin`, and `.branch`. For `.call` it enqueues the same word ID and examines that Word's kind. For `.call_builtin` it checks the same builtin's policy. After copying saved code, `image_restore.apply` uses `State.specializeCall` to refer to the same Word from `.call` or `.call_builtin` and specialize it into a primitive or `.call_colon`. The same Inspector on the worker handles those forms too. No path rejects an instruction solely because its saved form lacks support. Strings, execution tokens, branches, floats, and return instructions use the same switch.

Preflight conservatively scans the entire body, including both branches and unexecuted regions. This remains unchanged. The comparison establishes correspondence between Op kinds transformed by saving and specialization and classifications for the same word IDs. It cannot establish general equivalence of saved and restored checks.

### Verification for this round

The following commands ran in PowerShell after the latest fixes and all exited with code 0. Zig's global cache used `.zig-global-cache` inside the worktree. These results are separate from the earlier sections.

| Check | Result |
|---|---|
| `zig build test -j2` | Passed. A standalone rerun also passed after the final WAIT failure flag fix. |
| `zig build test -Ddebug=false -j2` | Passed, including a standalone rerun on the final sources. |
| `zig build runtime-test -j2` | Passed, including regressions for retained notification failures, the LIMIT flag, and clock failures. |
| `python tests/scripts/verify-task-public-matrix.py` | All 11 configurations C00/C01/C06/C07/C08/C09/C11/C13/C14/C15/C16 passed. Checked tests, executable builds, presence of 58 words, and Forth ABI when EXTENSION is enabled. |
| Linux cross-build | `zig build -Dtarget=x86_64-linux-musl -Dx11=false -Daudio=false -j2 --prefix .work/task-public-cross/linux` passed |
| macOS cross-build | `zig build -Dtarget=aarch64-macos -Dgraphics=false -Daudio=false -Dx11=false -j2 --prefix .work/task-public-cross/macos` passed |
| `zig build -j2` | Passed |
| `zig fmt --check` on all changed or new Zig files | Passed |
| `python scripts/word-reference.py --check` | Passed. Checked consistency of generated Japanese descriptions, examples, and notes across all 1,987 entries. This round omitted rerunning all examples with `--sigma`. |
| `python scripts/check-docs.py` | Passed, 0 findings |
| `git diff --check` | Passed |

Checked that all 58 HELP entries were free of duplicate Japanese text, duplicate worker fields, and references to the proposal, and had corresponding Japanese TSV entries. Additional regressions cover HOST-OS HELP after a search order change, the description after redefining DUP, a terminal task with a past notification failure, LIMIT detection across intervening allocations, and fixed outputs on WAIT clock failure.

Saved the result list to `.work/1379-review-validation.json`, final standalone reruns to `.work/1379-review-final-tests.json`, and formatting checks to `.work/1379-review-fmt.json`. Command logs are in `.work/1379-review-*.log` and per-configuration details in `.work/task-public-matrix/`.

All verification completed successfully. Linux and macOS artifacts were built only. The round excluded speed, timing, size, and resource measurements, package creation, and additional real-window tests.

HEAD at the final check was `abadd1b`. Preserved existing changes and untracked status of the 3 designated documents without writing to them. There were no Git mutations or tque changes. The fixes remain uncommitted in the worktree. No third-party code or libraries were added.


## 12. Public submissions while stopping is unconfirmed (2026-11-24)

Public Service.submit from 1379 returned FULL when the internal ledger contained a record with an unconfirmed stop.
The agreement in 1364 and 1387 accepts submissions and blocks only execution start. The public submission check conflicted with that agreement and was removed.
Preserve FULL and LIMIT for other ledger, waiting-count, and budget limits.
Accepted requests that exceed the queue deadline enter failed and report TASK-E-QUEUE-EXPIRED.
The example resubmits the latest request even after failure or expiry. See TASK_CONTROL_IMPL_1380.md for details and verification.
Claude handles Linux checks.
