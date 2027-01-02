# Task control 04-D (1376) — Cleanup reproduction tests

English · [日本語](TASK_CONTROL_IMPL_1376.ja.md) · [Index](README.md)

Updated 2026-11-24. Covers 1376 under 1048.

## Changed files and highlights

- src/tests/task_reap_reproduction_host_test.zig provides host integration tests using production Execution, Queue, Host, Reaper, and shutdown hooks. Following review, the tests revised synchronization, checking cancellation outcomes, and verifying worker retention after owner exit.
- src/tests/task_reap_child_driver.zig is a parent driver that launches the runtime test executable as a child process and verifies exit code 1 and the complete diagnostic marker.
- build.zig registers the parent driver with test and runtime-test and supplies the generated runtime test executable path through addArtifactArg.
- src/runtime_test.zig adds one line registering the host integration tests.
- docs/development/TASK_CONTROL_IMPL_1376.md is this report.

Existing changes for 1372, 1374, and 1375 were preserved. Production modules needed no further fixes. There are no normal-path changes or new public Forth words or error values.

## Design choices and review responses

### 1. Six cleanup scenarios

In all scenarios (success, failure, explicit cancellation, RELEASE, owner exit, and BYE), start the Queue and use f.entered to verify the worker has entered the runner. On success and failure, open the synchronization gate and wait for termination. For explicit cancellation and RELEASE, open the gate after the respective request, then verify the terminal state before starting shutdown. This separates the effects of RELEASE from cancellation caused by shutdown.

For owner exit, open the gate after Reaper.begin and verify queue.thread != null even after collection. Check that Host continues to accept submissions but rejects resubmission by that owner. Stop and join the worker during fixture cleanup. In other scenarios also verify that no thread remains after collection.

For BYE, a synchronization thread opens the gate after the production hook requests cancellation. This prevents a race in which opening the gate too early could allow the job to succeed. Scenarios 2–5 check terminal state cancelled and TaskCancelled in Execution.failure.

In every scenario verify 1 destroy call, input Budget 0, 0 ledger records, 0 waiting jobs, no active job, and no result or admission in Execution. Poll again to check that destroy is called only once. After the last Snapshot reference is released, verify that Manager's version count returns to 0. Also check actual memory leaks using testing.allocator.

The runner boundary precedes VM creation. Scenarios 2–5 pass work claimed by the worker to production Execution and cancel it. These cases do not establish that a VM has already been created. The RestoreGate test below checks destruction of a VM after creation and restoration.

### Cancellation of a fresh VM and sequential execution

Use a single Snapshot and a Queue started once and kept running until the end. Run cancellation, success, failure, success, and success in that order. Each Execution uses a fresh VM. Both the success and failure words change variable V. Verify the change is absent from the next job and the original VM. Success transforms the input to AAA. Failure gives DivisionByZero.

For the first cancellation, stop at a RestoreGate where a test Allocator intercepts release of the restoration Plan in FreshVm.create. After VM allocation and restoration, verify 3 Snapshot references and outstanding allocations. Issue duplicate cancellation through production Binding.cancel and Host.requestCancel. After opening the gate, verify TaskCancelled, 0 allocations, and 1 Snapshot reference. Production code gains no test callbacks.

### 2. Testing exit in a separate process

The parent driver sets FORTHZ_1376_FATAL_CHILD only for the child and launches the runtime test executable produced by the build. It checks for both exit code 1 and the marker “1376: retained runner; independent cleanup; fatal diagnostic; exit 1”. Abnormal termination, another exit code, or a missing marker fails the build. No platform-specific fixed path or manual PowerShell check is needed.

Zig 0.17.1 lacks std.process.Child.run. Inspection of the installed standard library led to using std.process.run, which internally spawns a Child, collects stdout and stderr, and waits. The first driver build failed on the old argsAlloc API. It now uses the current Init, Args.Iterator, and Environ.

The child keeps the synchronization gate closed after verifying retention of the nonreturning runner and calls production host_task_stop.abort. This runs independent cleanup, the diagnostic callback, and C exit(1). The callback checks cleanup order and the exact production diagnostic string before printing the marker.

The Windows, Ubuntu, Ubuntu ARM, and macOS jobs in .github/workflows/release.yml run zig build test, so the child process check runs in the same procedure. This round collected no CI results.

### 3. Retention while stopping is unconfirmed and delayed return

Stop the worker at a synchronization point immediately after runner entry. Verify that rejecting full restoration as busy leaves cancellation clear. After RELEASE, start BYE cleanup. Advance the fake clock beyond the collection deadline and poll repeatedly. Check stop_unconfirmed, the diagnostic ID, owner, request time, exceeded deadline, and stopped=false, the execution reference, 1 ledger record, 2 Snapshot references, 3 input Budget bytes, a retained thread, and 0 destroy calls.

In the normal test, open the gate and additionally verify terminal kind cancelled and execution.failure=error.TaskCancelled. After collection expect 1 destroy call, Budget 0, 0 ledger records, 1 Snapshot reference, no thread, and no active job.

### 4. Monitoring synchronization

A real-clock deadline of 20 seconds guards the runner, RestoreGate, waits for entry, termination and collection, join, and the wait for BYE cancellation. Remove the old limit of 100 million iterations. Keep the Guard using an independent Wake and watchdog thread. The clock prevents hangs only. It provides no performance or usage-condition measurements. A fake clock read only by the host tests branches for stop and collection deadlines.

### 5. Wording about the same worker

Since tests do not compare OS thread IDs, their names and descriptions now claim only consecutive execution on the same Queue.

### 6. Scope of checks for decision A

Trigger QUIT, ABORT, and an undefined-word error through explicitly bound host_task_reap.interpret. Verify that Reaper remains idle, no cancellation occurs, and ledger, Snapshot, and Budget are preserved. On rejection of full restoration as busy, verify preservation of the epoch, HERE, and the lookup result for JOB.

main.zig does not call host_task_reap.bind, so the unbound shutdown hook does nothing in the application itself. Tests exercise explicitly bound hook functions. They bypass the reportDiagnostic and pauseForRepl paths in main's REPL and cannot establish the application's REPL behavior.

All review findings were accepted. Only the use of Child needed adjustment to the API available in this version.

## Changes outside the assigned area and reasons

Registration in src/runtime_test.zig keeps tests using a real host Wake out of the core test root. Changes to build.zig include the separate-process check in test and runtime-test. No production defect was found or corrected.

## Tests and results

PowerShell used ZIG_GLOBAL_CACHE_DIR inside the worktree. The following results were obtained on Windows with Zig 0.17.1.

| Check | Result |
|---|---|
| zig build test | Passed. Runtime 125 passed, 5 skipped. Child process driver passed. |
| zig build test -Ddebug=false | Passed. Runtime 124 passed, 6 skipped. Child process driver passed. |
| zig build runtime-test | Passed. Ordinary tests reused cached results. The child process driver ran and passed. |
| zig build -Dtarget=x86_64-linux | Passed |
| zig build -Dtarget=aarch64-macos | Passed |
| zig build runtime-check -Dtarget=x86_64-linux | Passed |
| zig build runtime-check -Dtarget=aarch64-macos | Passed |
| zig fmt --check on changed Zig files | Passed |
| git diff --check | Passed |

The parent driver also passed standalone compilation checks with zig build-exe -fno-emit-bin for x86_64-linux, aarch64-linux, and aarch64-macos. The cross-target binaries were not run. Formatting checks covered build.zig, src/tests/task_reap_child_driver.zig, src/tests/task_reap_reproduction_host_test.zig, and src/runtime_test.zig.

## Outstanding checks and user decisions

Execution on Linux and macOS hardware and in CI on each OS was pending at this stage and checked later. Cross-builds alone cannot establish successful stopping and joining on hardware. Linux execution was planned on another machine.

This round excluded measurements and acceptance of 10 ms/100 ms, 60 Hz, 1 ms management per pass, and 128 MiB. The tests do not interrupt arbitrary Forth instructions during execution. Budget checks cover the host-owned input Buffer only. Application-wide transfer budget integration requires separate evidence.

Leave resources retained by the exiting child process to the OS. Since join counts and Allocator leaks cannot be inspected after abort, check collection, join, and release in the ordinary delayed-return test.

These fixes require no new user decision. Final adoption and acceptance of usage conditions remain separate decisions. No commits, branch creation, tags, pushes, tque changes, or changes outside the worktree were made.
