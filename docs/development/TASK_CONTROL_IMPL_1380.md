# Task control 06-D — Examples and integration tests (1380)

English · [日本語](TASK_CONTROL_IMPL_1380.ja.md) · [Index](README.md)

Created 2026-11-24 by Roku. The worktree was `D:/tmp/forthz-1380`,
with HEAD detached at `29f3d03` and a clean working tree at the start.
The work builds on the public API decisions, usage conditions, configuration plan, and 1379 implementation.

## 1. Deliverables and implementation scope

The primary user documentation is the English [examples guide](../../tests/task/TASK_EXAMPLES.md).
A [Japanese version](../../tests/task/TASK_EXAMPLES.ja.md) is also available. Both are linked from the English and Japanese docs READMEs.
Following the boing, calculator, and trig examples, start each example with its purpose, build requirements, launch commands, and controls.
The new Forth examples also omit a license line at the top. Both user guides explain licensing.
No third-party code or libraries were added.

| File | Contents |
|---|---|
| `tests/task/task-path-worker.fs` and `task-path.fs` | G1 breadth-first search and terminal UI. Square byte grids with sides of 64–256 cells, 4 neighbors, obstacles, unreachable goals, and identical start and goal. The example uses a 64×64 grid. |
| `tests/task/task-search-worker.fs` and `task-search.fs` | T1 fixed byte sequence search. Count overlapping matches, store up to 1,000 positions, and indicate truncation. The example searches 1 MiB of text for a 1-byte query. |
| `tests/task/task-checksum-worker.fs` and `task-checksum.fs` | I1 file reading and byte sums with chunk numbers. Each chunk is at most 64 KiB. Sums are modulo 2^32. Only the main thread performs file operations. |
| `tests/task/task-console.fs` | Use public words for submission, zero-time queries, generation checks, status display, and ID release. Keep main input and terminal rendering active. |
| `tests/scripts/check-task-examples.fs` | Test algorithms, results, and generation checks through public words alone. |
| `tests/scripts/check-task-console.fs` | With a nonterminating calculation, test actual process input, terminal output, writing, reading, comparing every byte and removing a 64 KiB file, replacement, cancellation, RELEASE, and BYE. |
| `tests/scripts/verify-task-examples.py` | Drive Forth tests, all 3 examples, repeated replacements, and independent checksum comparisons across multiple chunks. Save logs. |
| `src/tests/task_examples_test.zig` and `src/runtime_test.zig` | Test 20 rounds of cancellation and release through public words, RELEASE before completion, and zero managed resources after BYE. |
| `docs/word-reference/translation-sources.json` | Update generation records after verifying that test additions and registration preserve public word semantics and English and Japanese descriptions. |

Workers follow `( input-addr input-u -- result-addr result-u )` and iterate with BEGIN-family loops.
They exclude dynamic execution, CATCH, PAD, DO-family loops, files, and output.
All task operations use public TASK words. The examples call no internal APIs.
G1 keeps a FIFO and parent vertices and never requeues visited vertices.
Paths contain 32-bit little-endian vertex IDs from goal to start, with a maximum result of 262,160 bytes.
Workers avoid bulk initialization exceeding the 64 KiB limit per native operation.
Both guides document input formats and caller requirements.

G1/T1 replace requests with matching profile and stream 7. Release the old public ID only after successful submission.
Include the generation in the input and request. Update the display only if both the submitted generation and the result generation
match the current generation. Even after an earlier submission failure, keep stale results off the new screen.
The G1 terminal display marks the path with `*`, the start with `S`, and the goal with `G`.
T1 shows the count, number stored, truncation, and first position. I1 displays the chunk number and checksum.
On failure or cancellation, G1/T1 preserve the previous display and show status. I1 stops with an error.

I1 maintains ordering by limiting outstanding requests to 1. The example demonstrates neither filling all 4 waiting slots nor sustained throughput.
Main-thread file operations are bounded synchronous calls. On slow or stalled devices,
they offer no guarantee of asynchronous I/O or input responsiveness during the call.
The 10 MS pause reduces polling frequency. It does not establish a 60 Hz rate.
Print the status line only when the requested generation, applied generation, or terminal state changes.
This round leaves the task control product implementation unchanged.

## 2. Basis of automated checks

Forth tests run workers through actual TASK-SUBMIT. G1 cases include an open 64×64 board,
an impassable full-width wall, a wall requiring a detour around the edge, a 256×256 board, and matching start and goal.
Check the known shortest path vertex counts of 127, 190, 511, and 1. Verify that every returned vertex
is in bounds and traversable, consecutive vertices have Manhattan distance 1, and both endpoints match.
At this stage the tests covered the largest board without a fixture for a maximum-length path of 65,536 vertices. On 2026-12-31, the review established that a shortest path cannot cover every cell, so a 65,536-vertex shortest path is impossible. On a 256×256 grid with winding walls, the public `sigma` executable ran `TP-SEARCH` directly and returned a path of 32,895 vertices. All vertices were traversable and every neighboring pair met the distance criterion. This check used a direct call outside worker execution.
T1 checks overlapping match positions, 0 matches, and truncation to 1,000 out of 2,000 matches.
I1 checks a 64 KiB chunk and an empty chunk. In addition to testing the generation predicate, pass a real successful older result
to TC-POLL. Verify that it releases the ID without changing the applied generation.

Python waits for output from the actual process before sending keys. Once Forth verifies the nonterminating worker is RUNNING,
proceed through input, file write, readback, full comparison, and terminal output.
Check the old request's cancelled state, the new request reaching RUNNING, explicit cancellation, immediate ID invalidation after RELEASE of unfinished work,
and BYE while another RUNNING request and a Snapshot remain.
For repeated G1/T1 replacements, check the final generation's result and ensure displayed generations never go backward.
Also check match counts and truncation in the search UI. I1 uses a fixture of 2 full 64 KiB chunks plus 7 bytes,
comparing against independent Python byte sums, chunk numbers, and result ordering.

The additional Zig test performs 20 submissions, cancellations, and releases, exceeding the ledger's 16-entry capacity over time.
It also tests RELEASE before completion and host shutdown equivalent to BYE while an ID and Snapshot remain.
Check that ledger entries, task/Snapshot slots, transfer reservations, and task allocator usage
all return to 0 after shutdown. This check excludes OS reservations, commitments, and handle counts.

## 3. Windows results

Run in PowerShell using Zig 0.17.1 with `ZIG_GLOBAL_CACHE_DIR` set to the worktree's
`.zig-global-cache`. No benchmarks or measurements of speed, time, or resource use were performed.
Test timeouts detect hangs and have no role in acceptance deadline decisions.

| Command | Result |
|---|---|
| `zig build -j2` | Passed. Built the Windows executable. |
| `zig build test -j2` | Passed |
| `zig build test -Ddebug=false -j2` | Passed |
| `zig build runtime-test -j2` | Passed, including the resource collection test added for 1380. |
| `python tests/scripts/verify-task-examples.py --sigma zig-out/bin/sigma.exe` | All 8 groups passed, covering public word calculations and generation checks, actual process integration, normal and repeated replacement runs for G1 and T1, and normal and multiple-chunk I1 runs. |
| `python scripts/check-docs.py` | Passed with 0 findings. The first run detected generation record mismatches after test source additions. Updating the record resolved them. |
| `zig fmt --check src/runtime_test.zig src/tests/task_examples_test.zig` | Passed after correcting initial formatting at runtime test registration. |
| `git diff --check` | Passed |

Windows logs for the Forth tests and 3 examples driven from Python are under `.work/1380/` in
`algorithms.log`, `integration.log`, `path.log`, `path-replace.log`, `search.log`,
`search-replace.log`, `checksum.log`, `checksum-chunks.log`, and `results.json`.
Retain these logs in untracked workspace storage. Manual checks on a real terminal and display are separate.

## 4. Mapping to acceptance criteria

Leave all entries in the acceptance table marked as awaiting execution.
Automated checks below cover only the listed portions of each AC. Manual procedures also appear in the
[Japanese examples guide](../../tests/task/TASK_EXAMPLES.ja.md).

| AC | Automated coverage | Prepared procedure | Outstanding checks and limitations |
|---|---|---|---|
| AC-02 | Input, terminal output, cancellation during actual worker computation, and managed resource cleanup at shutdown | Operate G1/T1 in a foreground terminal. Check cancellation and exit during computation and continued display. | Actual terminal and screen, stop/collection deadlines, observation of OS resources, Linux execution |
| AC-05 | Keep host operations out of workers while main-thread file round trips and terminal output run alongside a real worker. | Enter input during calculation. Check that output destinations and file contents stay separate. | Acceptance of display, audio, and shared state isolation. The full allowlist audit remains separate. |
| AC-18 | Related checks of the event loop through zero-time public queries and input alongside actual tasks | Enter continuous input, exit during processing, and use Ctrl+C on a terminal. Combined wait integration is covered separately below. | These added tests omit TASK-WAIT-MANY. Later testing covered combined waits for actual input/I/O/deadlines/painting and real backend close. Painting and close passed on 3 operating systems on 2027-01-01 (tque 4687). |
| AC-20 | The main thread continues input, file round trips, and terminal output during a nonterminating calculation. | Run I1 with a multiple-chunk file and check controls and draining during processing. | Sustained throughput, draining other streams when full, fairness, timing targets, slow I/O |
| AC-21/22 | Cancellation, replacement, RELEASE, BYE, and cleanup of ledger entries, references, and allocator usage after host shutdown | Repeat exit during computation and observe OS resources. | All OS resources, retention while stopping is unconfirmed, and cleanup deadlines. Existing reap tests provide separate evidence. |
| AC-25 | Real G1/T1 request replacement, final generation display, rejection of old successful results, integration with I/O, and I1 order and sums | Check G1 path display, T1 counts and positions, input and exit during processing on a real terminal. | Actual terminal and screen response, G2 map generation, all maximum workloads, Linux/macOS execution |
| Usage deadlines and response | No measurements. Functional test timeouts cannot establish compliance. | Measurement procedure in section 5 below requires separate permission. | Checks of all timing targets followed later. |

## 5. Handoff for manual checks and deadline measurements

On an actual terminal, type `n` repeatedly in G1 and `a`/`b` in T1. While waiting for results, verify continued input and display updates
on status changes, monotonic generations, and the ability to quit with `q` during computation.
Check that G1's `*` follows a 4-neighbor path and T1 gives 1,048,576 matches for `a` and 0 for `b`.
For multiple I1 chunks, compare independent byte sums and order. Test line input, EOF, and Ctrl+C separately.
Record terminal name, OS, executable, source, input, exit method, display evidence, and OS resource evidence.
Manual checks of actual terminal operation, physical presentation, and OS resources were pending in 1380 and completed later.

Before evaluating deadlines, obtain Lemon's permission to measure.
Under sections 3, 5, 6, and 8 of the usage conditions, fix input fixtures, frequency, limits, controls, load, repetitions, order, and exclusion rules.
Observe submission, result publication, input acquisition, state updates, drawing, cancellation requests, stopping, and collection separately.
Evaluate the 16.67 ms G1/T1 input-to-state interval, 50 ms TUI terminal updates, 10 ms request-to-stop, 100 ms collection,
and other targets over their corresponding intervals. Retain median, p95, maximum, exceedance counts, and raw data.
Logical frame numbers alone cannot establish 60 Hz or the 2-cycle input-to-screen requirement.
This work did not carry out the measurement procedure.

## 6. Commands for Claude on Linux

Claude on another machine handles Linux execution. This round excluded local Linux runs.
Run the following with Zig 0.17.1 at the repository root after applying the complete set of changed files.
Keep caches, executables, temporary files, and logs within that worktree.

```sh
set -e
export ZIG_GLOBAL_CACHE_DIR="$PWD/.zig-global-cache"
zig version
zig build test -j2
zig build test -Ddebug=false -j2
zig build runtime-test -j2
zig build -j2
python3 tests/scripts/verify-task-examples.py --sigma zig-out/bin/sigma
python3 scripts/check-docs.py
zig fmt --check src/runtime_test.zig src/tests/task_examples_test.zig
git diff --check
git status --short
```

These examples display on the terminal and need neither X11 nor Tk. If the default build dependencies are unavailable,
check the relevant configuration plan row and supply flags such as `-Dx11=false -Daudio=false` consistently on every command.
Report that configuration separately from the default. Keep extension and files enabled.
For manual checks in a foreground terminal run `zig-out/bin/sigma tests/task/task-path.fs`,
`zig-out/bin/sigma tests/task/task-search.fs`, and `zig-out/bin/sigma tests/task/task-checksum.fs`.
This handoff grants no permission for speed or timing measurements. Report Linux results, terminal details, resources, and outstanding items
separately from the Windows record.

## 7. Git and work constraints

No commits, tags, branches, pushes, or tque changes were made.
The work excluded edits outside the worktree, external data retrieval, benchmarks, and packaging.
The public API specification, usage conditions, and acceptance table status remain unchanged.
Also include the final `git status --short` and test results in the Japanese report to the user.

## 8. Review responses (2026-11-24)

At the start of this round, deliverables from 1380 existed as tracked changes and untracked files.
The fixes build on them. HEAD remained at `29f3d03`.

| Finding | Verification and response |
|---|---|
| 1 | Confirmed indefinite waiting after cancelling BUSY. Changed the Zig and console tests to bounded 30,000 ms waits, checking TASK-CANCELLED and that TASK-WAIT-EXPIRED remains clear. This prevents hangs without setting an acceptance deadline. Line 26 of the Zig file mentioned in the finding submits a job for BYE cleanup, so keep that submission. |
| 2 | Main lacked CATCH and some THROW paths bypassed explicit cleanup. Each MAIN now wraps initialization and the entire main loop in CATCH. I1 closes its file, and shared cleanup releases task and Snapshot before rethrowing. Even if one release returns an ior, TC-CLOSE attempts the other and returns the first error. Preserve any primary processing exception as the higher priority. Only main gained CATCH. |
| 3 | I1 could advance to the next chunk even after failure or cancellation. A terminal state other than success now causes THROW -4095 and stops processing after cleanup. |
| 4 | Confirmed the implementation emitted a newline on every pass. Print a status line only when the requested generation, applied generation, or terminal state changes. Avoid continually scrolling the board. Manual visibility checks on a terminal followed later. |
| 5 | Confirmed a call to KEY after EKEY? and that EKEY>CHAR returns true only for characters in 0–255. Read with EKEY and EKEY>CHAR and discard noncharacter events. At this point the special-key hang and actual Windows console behavior still needed investigation. On 2026-12-31, injecting an arrow key into a Windows console made the old KEY wait for a character and Enter. The current code discarded the arrow key and received the next character. This used injected input rather than a physical key. |
| 6 | The test assumed .work/ existed before file creation. Its opening comments now specify running at the repository root with .work/ already created. Python creates it automatically. |
| 7 | Confirmed that boing, calculator, and trig begin with build conditions and no license line. Removed license lines from the new Forth examples and added build conditions, commands, and controls to UI examples. Updated section 1 of this report. |

All findings were accepted. The table explains the line number in finding 1 and the evidence available for finding 5.
Public word semantics, registration, and Japanese descriptions remain unchanged. After confirming only the tests changed,
update the generation source hashes for documentation checks.

Additional public Forth tests pass a real I1 cancelled terminal result to TC-POLL to check for an exception,
verify explicit release of task and Snapshot even on rethrow, and check that a failed release of an invalid task ID
still allows an attempt to release the Snapshot. Without arguments Python uses the platform's zig-out/bin/sigma.

The first Zig run exposed a test defect leaving new check values in the next iteration.
Corrected it by popping both check values after validation. Also corrected the first fmt differences.
The initial documentation check detected test source hash differences. Updated the hashes after the checks described above.
On Linux run every command in section 6. Python also runs the additional exception tests.
Benchmarks, deadline measurements, Linux execution, and manual terminal checks followed later.

### Rerun results after review fixes

| Command | Result |
|---|---|
| `zig build test` | Passed |
| `zig build test -Ddebug=false` | Passed |
| `zig build runtime-test` | Passed |
| `zig build` | Passed. Updated the executable for integration tests. |
| `python tests/scripts/verify-task-examples.py` | Passed all 12 groups, including the original 8 and 4 exception path groups. |
| `python scripts/check-docs.py` | Passed with 0 findings |
| `zig fmt --check src/runtime_test.zig src/tests/task_examples_test.zig` | Passed |
| `git diff --check` | Passed |

Additional logs are `.work/1380/checksum-read-error.log`, `checksum-submit-error.log`,
`path-wait-error.log`, and `search-result-error.log`. The READ-FILE, WAIT, and RESULT
cases inject exceptions immediately after each call without simulating actual device failure.
The submission failure case submits a nonexistent worker name. Catch each exception outside MAIN and
verify that variables holding the public task/Snapshot IDs and the I1 file ownership flag are all 0.

### Git status after the fixes

The output of `git status --short` follows, including the 1380 deliverables inherited at the start.

```text
 M docs/README.ja.md
 M docs/README.md
 M docs/word-reference/translation-sources.json
 M src/runtime_test.zig
?? docs/development/TASK_CONTROL_IMPL_1380.md
?? tests/task/TASK_EXAMPLES.ja.md
?? tests/task/TASK_EXAMPLES.md
?? tests/task/task-checksum-worker.fs
?? tests/task/task-checksum.fs
?? tests/task/task-console.fs
?? tests/task/task-path-worker.fs
?? tests/task/task-path.fs
?? tests/task/task-search-worker.fs
?? tests/task/task-search.fs
?? src/tests/task_examples_test.zig
?? tests/scripts/check-task-console.fs
?? tests/scripts/check-task-examples.fs
?? tests/scripts/verify-task-examples.py
```

## Investigating a Linux G1 stall during rapid replacement (2026-11-24)

### Conclusion and scope of evidence

The cause was still unknown at this stage. The Linux symptom remained open. The added deterministic
tests with synchronization points did not reproduce the stall on Windows. Production code remained unchanged.
Added a procedure to collect public diagnostics for Claude to run on Linux.
This work used the main worktree (HEAD `29f3d03` with existing uncommitted changes for 1380 and 1381).
No Git mutations, tque changes, or speed measurements were made.

The reported symptom on Linux x86_64 with Zig 0.17.1 appeared after sending `nnn` together following the G1 display.
The frame advanced to generation=4, but the final result never appeared. `q` still exited normally.
This Linux observation came from the user. This round did not run the program on Linux locally.

### Findings from source inspection

- `Host.submit` selects a replacement candidate from the queue View. `Queue.submitReplacing` checks
  under the queue gate whether the candidate is still waiting. If already claimed, append the new request.
  After accepting the new request, ask existing Entries with matching owner, kind, and stream to cancel.
  Registration of the new Entry follows that pass, so it cannot cancel the new request itself.
- The same gate serializes replacement and removal for cancellation while waiting.
  `latchCancellation` sets the ledger cancellation flag without triggering a terminal transition on its own.
- `Queue.work` rechecks `count` inside the gate to acquire requests independently of notification counts.
  Waits also have a finite 10 ms deadline. Completion `ready` and `acquired` are persistent atomic values,
  and `Host.poll` checks them even without a notification.
- POSIX Wake coalesces notifications with `pending` and a nonblocking pipe. Windows uses an auto-reset event.
  Both update the generation first. The waiter rechecks generation and deadline.
  POSIX reads the pipe, clears `pending`, then rechecks the generation.
  Coalescing 3 notifications into 1 cannot by itself explain the prolonged stall.
  This analysis leaves open cases where the OS wait, runner, or cleanup fails to return.
- The public API retains a Job after release of the old ID until physical handoff.
  In the examples `TC-SUBMIT` releases the old ID after accepting a new one. `TC-POLL` queries with timeout=0.

Windows execution cannot verify POSIX-specific waits. Hypothesis — a Linux-specific wait,
worker execution or cleanup, or a different race ordering might be involved.
Evidence at this stage provides no basis for changing notifications. Use the diagnostics below to locate the stall before attempting any fix.

### Added production module tests

Added 2 tests to `src/tests/task_schedule_host_test.zig`. Use the production Host, Queue, and Ledger directly,
replacing only the runner, clock, and notification mechanisms with test synchronization points.

1. `three rapid replacements survive coalesced wakes and cancelled runner handback`
   holds the generation=1 runner while submitting 2, 3, and 4.
   Verify removal of 2 and 3 from the waiting set, leaving only 4.
   Run both cases, with and without the host already having observed the first execution start.
   Release each previous ID after submission in the same order as the example. Drop all common notifications.
   After releasing the synchronization gate, verify success of 4 in the ledger, collection of old requests, application of the result exactly once,
   release of execution references, and cleanup of all 4 jobs.
2. `three replacements when worker acquires the proposed waiting replacement`
   queues generation=2, then makes 1 return and 2 get claimed after submission of 3 obtains a View but before it acquires the queue gate.
   Force this ordering by using the clock callback as a synchronization point.
   Submission of 3 switches to append and 4 replaces 3. Verify the claim of 2, absence of a claim for 3, waiting position of 4,
   that 4 has no cancellation request, and successful return, collection, and result application after release.
   This test also replaces the private wake with a backend that drops notifications and returns timeouts.
   It tests the predicate recheck path without notifications. It does not emulate a POSIX pipe.

Both tests passed on Windows. This establishes only that these race orderings did not reproduce the stall there.

### Diagnostics for Claude to run on Linux

At the repository root, use Zig 0.17.1 and the executable built from these sources.
Linux build and execution results were pending at this point and verified later.

```sh
zig version
zig build
python3 tests/scripts/diagnose-task-path.py
python3 tests/scripts/diagnose-task-path.py --keep-old
python3 tests/scripts/verify-task-examples.py
```

The diagnostic driver waits to receive `G1 diagnostic:` before sending `nnn` together.
By default it watches public diagnostics for 20 seconds, then sends `dq` and verifies exit.
This observation period serves diagnostics only and cannot establish performance or stop deadline acceptance.
Adjust the observation period with `--observe-seconds 45` if needed. The diagnostic version skips board output but uses
the same worker, input, profile, stream, 10 MS polling interval, and TC-POLL.
Keep results from the original `path-replace` as well because diagnostic instrumentation can affect execution order.

- Default mode releases the old ID immediately upon acceptance of the new request. Query only the latest ID.
- `--keep-old` is a separate comparison run retaining old IDs. It differs from the normal release order.
  Query cancellation, status, and diagnostics for all 4 generations and release old IDs at the end.
  Remove the latest successful ID from queries once TC-POLL releases it.
- Save output in `.work/1380/diagnose-task-path-released.log` and
  `.work/1380/diagnose-task-path-retained.log`.
  If an exception occurs during observation, preserve the output received up to that point.

For a Forth-only run use the following. Enter `nnn` after the banner, `d` during a stall, and finally `q`.

```sh
zig-out/bin/sigma tests/scripts/diagnose-task-path.fs
```

`tests/scripts/diagnose-task-path.fs` uses public TASK-STATE and
TASK-DIAGNOSTIC channel=0 (primary) and 3 (stop) without environment variables or private logs.
Inspect `state-ior`, `state`, `cancel`, and `result-bytes` on each output, plus `ior` and `code` on each diagnostic.

| Observation | Next area to examine |
|---|---|
| Latest ID remains in state=1 (queued) | Worker claim, physical return of old work, and ledger updates. Public state alone cannot establish whether physical acquisition occurred. |
| Latest ID remains in state=2 (running) | Return from the runner or cleanup and publication of completion. |
| state=3 (succeeded), 396 bytes, cancel=0 | Expected for the generation=4 path result in this case. If still unapplied, check TC-POLL and generation matching. |
| state=4 (failed) or 5 (cancelled) | Check primary diagnostics and cancellation flag. `-313` denotes queue deadline expiry. |
| stop code=-314 | This ID has a history of an unconfirmed stop. The history persists after termination and cannot establish that execution is still active. |
| Diagnostic ior=-306 | The diagnostic is unavailable for that query. Distinguish diagnostic call failure from task failure. |
| Only the diagnostic version succeeds | Keep the original stall open and investigate whether observation changes ordering. |

First collect these logs and the original example results from Claude. Establish the stalled state before
narrowing down the production code involved. Depending on the evidence, collect Linux thread stacks or similar records
for physical acquisition or OS wait state hidden from public diagnostics.

### Windows verification results

Run with Zig 0.17.1 in PowerShell.
The first `zig build runtime-test` was denied access to the default global cache.
Subsequent runs set `ZIG_GLOBAL_CACHE_DIR` to `.work/zig-global-cache` inside the worktree.

| Check | Result |
|---|---|
| `zig build test` | Passed (rerun with final sources including the 2 new tests). |
| `zig build test -Ddebug=false` | Passed |
| `zig build runtime-test` | Passed (including the 2 new tests). |
| `zig build` | Passed. Verified the executable used for diagnostic and integration tests. |
| `python tests/scripts/verify-task-examples.py` | All 12 groups passed. |
| `zig fmt --check src/tests/task_schedule_host_test.zig` | Passed. Only this Zig file changed in this round. |
| `python -m py_compile tests/scripts/diagnose-task-path.py` | Passed |
| Diagnostic driver (default and `--keep-old`, both with `--observe-seconds 1`) | Both confirmed generation=4, vertices=95, 396 bytes, cancel=0, state=3 and exited normally. |

Remaining work at this stage was collecting Linux diagnostics, determining the cause, and making and verifying any required production fixes on Linux.

## Addendum — Rapid G1 replacement and retaining the latest request after FULL (2026-11-24)

Main worktree `D:/home/source/zig/forthz`, Zig 0.17.1.
Logs collected by Claude on Linux showed that after accepting generation=2, generation=3's
`TASK-SUBMIT` returned `TASK-E-FULL (-301)` and the diagnostic script exited through THROW.
This round involved no Git operations, tque edits, or speed measurements. Claude handles Linux verification after the fixes.

### Public submission and deterministic reproduction

Removed the remaining ResourceFull check for stop_unconfirmed in Service.submit.
Even when polling the public API reports an unconfirmed stop, accept submissions if other limits allow.
Retain limits of 16 ledger entries, 4 waiting jobs, public Task slots, input, results, and total budget.

The public API test blocks physical return of the runner at an atomic synchronization point and advances a fake clock to cancellation time + 10 ms + 1 ns.
Check the third successful submission on the same stream, retention of the execution reference and unconfirmed stop after releasing the old public ID, and the latest request waiting in the queue.
Keep the previous execution from returning until after G1's 50 ms queue deadline. Verify that the latest request enters failed with
public diagnostic TASK-E-QUEUE-EXPIRED (-313). After releasing the gate and ending the owner, verify zero ledger entries and 0 allocation usage.
Acceptance is independent of real elapsed time and OS stopping speed.

### Interpretation of the specification

Following the decision in 1364 and verification in 1387, accept submissions while stopping is unconfirmed and reject only execution start.
In TASK_CONTROL_USAGE_CONDITIONS.md and TASK_CONTROL_STATE_MACHINE.md,
“reject new execution” leaves submissions open. Exceeding 10 ms alone cannot produce FULL.
Hold the worker slot until physical return of the previous execution. Deadline expiry alone does not establish stopping.
A request exceeding its waiting deadline after acceptance becomes a failure with an expiry diagnostic.

For FULL caused by other limits, examples keep the latest request pending. Also return the latest request to pending after failure, cancellation, or expiry
and resubmit it. Leave old results unapplied.
The cancellation speed difference between Windows and Linux was not measured, so it cannot be identified as the cause.

### Changes

- `tests/task/task-console.fs` — Add `TC-PENDING` referencing the most recent input, word name, and generation.
  On FULL, keep the existing handle and hold the request pending. Retry at most once per `TC-POLL`.
  New input overwrites the pending request with current contents. Update the handle and submitted generation only on success.
  Keep generation checks for old results. THROW errors other than FULL into the existing shutdown handling.
  If the latest request fails, is cancelled, or expires, return it to pending and resubmit.
  Clear pending on close. The caller keeps input and word name storage alive until acceptance.
- `tests/task/task-checksum.fs` — Support shared pending handling and avoid overwriting input with the next chunk while a submission is pending.
  Defer FULL instead of immediately throwing. Keep running at EOF while anything is pending.
- `tests/scripts/diagnose-task-path.fs` — On FULL, print generation, ior, public state, and diagnostics and continue.
  Keep the latest request pending and resubmit on the next pass. In keep-old mode, clear the ID record for the submitted generation actually released.
  Exit on submission errors other than FULL with the original ior.
- `src/tests/task_examples_test.zig` — Test the public API, unconfirmed stop, external ID release, and queue expiry described above.
- `tests/scripts/verify-task-examples.py` — Inject FULL twice each into the G1 example and diagnostic version.
  Add 2 groups that reach generation=4 and vertices=95 without stalling.
  This injection checks caller retry handling separately from tests producing FULL through the production API.

### Windows verification

Run with Zig 0.17.1 in PowerShell with ZIG_GLOBAL_CACHE_DIR inside the worktree.

| Check | Result |
|---|---|
| `zig build test` | Passed, including public submission acceptance, queue expiry, and diagnostics. |
| `zig build test -Ddebug=false` | Passed |
| `zig build runtime-test` | Passed |
| `zig build` | Passed. Updated the executable for example integration tests. |
| `python tests/scripts/verify-task-examples.py` | All 15 groups passed, including resubmission after injected FULL and after terminal failure of the latest request. |
| `python tests/scripts/verify-task-public-matrix.py --configs C08` | Passed |
| `zig fmt --check src/host_task_api.zig src/tests/task_examples_test.zig` | Passed |

Public API tests check actual queue deadline expiry and diagnostics. Additional example integration tests inject a single terminal failure of the latest request into the wait result and verify eventual receipt of the same generation's result. These tests serve different purposes.
The existing I1 cancellation test now expects cancellation of an old request to release it without resubmission.
Configure the diagnostic version so shared resubmission handling can also reference the latest input and word name.

Save execution results in `.work/1380/stop-unconfirmed-validation.json` and example results in
`.work/1380/results.json` and the logs for each group.
Linux verification was pending here and completed later by Claude. No Git operations, tque edits, or speed measurements were performed.
