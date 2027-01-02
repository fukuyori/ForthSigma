# Task control 03-E (1372) — Wait reproduction tests

English · [日本語](TASK_CONTROL_IMPL_1372.ja.md) · [Index](README.md)

Created 2026-11-24 at detached HEAD `ab21c51`.

## 1. Changed files and highlights

| File | Contents |
|---|---|
| `src/tests/task_wait_reproduction_test.zig` | Four tests using a fake clock and fake wakeups. Call production Registration, task_paint.Source, and task_schedule to check publication points, retained state, returned sets, reference counts, generations, and rotation order. |
| `src/tests/task_wait_reproduction_host_test.zig` | Four tests using a real Wake with production input and Task adapters, queue, scheduler Host, ledger, and paint state. |
| `src/forth_test.zig` | Register tests requiring no host resources with a single line. |
| `src/runtime_test.zig` | Register tests using the real Wake, queue, and related resources with a single line. |
| `src/host_task_wait.zig` | Minimal fix rejecting new registrations on released Jobs during prevalidation. |
| This document | Implementation, tests, and remaining checks. |

Public Forth words, public error values, and VM execution remain unchanged. There are no normal-path changes. This round involved no commits, branch creation, pushes, tque changes, packages, or speed or timing measurements.

## 2. Design choices and rationale

Tests use production `Registration.open/poll/close` directly. Only the clock, wake operations, and source publication timing are simulated. Insert publications synchronized with source attach/probe/detach and observe to avoid relying on arbitrary sleeps or accidental thread ordering.

Paint tests use production `task_paint.Source.publish/register/probe/unregister`. The current `task_wait.Kind` includes input/io/task/clock and lacks paint. Query an independent paint registration during the same publication and polling pass, leaving the existing kinds unchanged. This test cannot show paint appearing in the common return array.

Use the production queue before startup to reproduce host cancellation and deadline handling for waiting items deterministically. The runner fails if called. Test outcomes are independent of actual worker scheduling or stopping a real VM.

Core tests use a bounded number of passes and fake wakeups that immediately fail on unexpected sleep. Host tests have a 20-second watchdog deadline enforced by a separate thread, a real monotonic clock, and a dedicated Wake. Monitoring detects stalls in waits, locks, and cleanup and fails the process. It measures no response times.

## 3. Reproduced orderings and checks

W numbers below correspond to section 10 of `TASK_CONTROL_WAIT_REGISTRATION.md`. For W items covering multiple cases, the listed evidence covers only the conditions described here.

| Mapping | Checks in this round |
|---|---|
| W01–W03 | Publish at 6 points, before initial observe, after observe but before attach, inside attach, after another observe but before probe, after probe captures state, and just before native wait entry. The first 4 cases succeed without sleeping. The last 2 rely on rereading after detecting a generation difference. Check pending immediately before each publication and painted afterward. Keep paint target 2 fixed when a later SHOW uses 3. |
| W04 and W06 | Combine input, successful termination, target clock, WAIT deadline, wait cancellation, and interruption in one pass. Preserve 3 returned entries and 3 independent flags. Input bytes and result 42 remain available later. Register paint while pending, verify pending immediately before publication and painted afterward through a separate registration. For I/O, check every index of duplicate targets using a retained source in core. |
| W05 and W14 | Core checks result counts over 8 passes and a fixed absolute deadline of 100. The 32 fake notifications per pass only increment a counter that Registration.poll never reads, so they cannot demonstrate coalescing. Host tests check that sleep and repoll after 64 real Wake notifications do not terminate on unrelated notifications. Earlier readiness of target clock 40 cannot falsely trigger the WAIT deadline. |
| W06 and T09 | Through the production Task adapter, capture a WAIT deadline alone, interruption alone, and wait cancellation plus interruption plus deadline. After a deadline return, close and reopen with the next deadline. Interruption uses a bool passed to poll. Real signals, bindInterruptWake, and the signal pipe are outside this test. Verify that the production Host ledger remains queued and the execution reference, target cancellation flag, waiting count, and nonterminal state remain unchanged. Subsequent cancellation of the target itself returns cancelled in the same pass. |
| W07 | Expire a queue deadline with a fake clock. Even with common notify disabled, prepare/probe return a failed terminal state with reason queue_expired. The indefinite WAIT's own expired flag is false. |
| W08 and T10 | After an existing registration returns a terminal state, RELEASE causes repeated released results. The original failure remains intact. The registration count returns to 0 on close. Reject a new open on that released Job without changing active, count, registration.generation, registration.observed, or wake.observe(). Another test runs open → queue.release → poll on a waiting job. The existing WAIT returns released, while the ledger becomes cancelled after host.poll. |
| W09 | Publish retained I/O state and paint completion during detach. The sealed result stays empty, registration references return to 0, and the next registration generation and paint probe see readiness. |
| W16 | Feed synthetic events to all 7 sources over 7 passes. Check each production scheduler quota and rotation of the starting source. Every source leads once. Remaining work gives run_again and the WAIT deadline also arrives. Input registration is disconnected, and run_again is independent of the again guard in host_wait.sleep here. Host.decide from 1387 also checks all source quotas with real queue information and synthetic events. |

The host test of simultaneous readiness sets a successful Job to sealed using a structure literal and publishes ready. This bypasses queue submission and worker return publication.

T09 in the state machine document covers WAIT deadlines, interruptions, and notifications. T10 covers WAIT ordering relative to RELEASE, so the latter also has a separate check. Core test sources track registration reference increments and decrements. The Task adapter borrows Jobs. These tests add no physical Job collection or automatic integration of ledger registration references.

## 4. Defect found and reason for editing a file outside the assignment

`host_task_wait.Task.source()` used an unconditionally successful noop for validate. Even with `job.external_valid == false`, a new `Registration.open` could therefore succeed. This violated section 8 of the wait registration design, which requires rejecting a new WAIT after RELEASE without side effects.

Replace only validate with a dedicated function returning the existing internal error `HostFailed` for a released Job. Probes of existing registrations still return released and continue receiving internal completion. No public error value is needed. This is the only production change outside the assigned area. The original behavior was identified in source without a failure run of the earlier binary. The regression test verifies rejection after the fix.

job.external_valid and external_valid in the ledger (task_ledger.zig) remain separate flags without a connection. The Task adapter has no production caller yet. A later front end must validate and reject stale IDs in the public layer. This rejection test checks Job external validity in the internal adapter.

Both test roots gained 1 line each for registration in the designated targets. The ledger, queue, paint, and scheduler implementations remain unchanged.

## 5. Tests and results

Run in PowerShell with Zig 0.17.1. The default external cache returned AccessDenied, so subsequent runs set `ZIG_GLOBAL_CACHE_DIR` to `.zig-global-cache` inside the worktree. The existing .gitignore already covered that directory. No settings file needed editing. Use `-j2` to limit parallelism for final verification. The rerun disabled PowerShell profiles and used worktree caches. The first compilation of additional checks exposed a name collision. The first execution exposed an incorrect requirement for pending on repeated publication. Both were corrected. A cross-compilation of tests during edits failed after detecting file changes. Rerunning after the sources stabilized produced the final results below.

| Command | Result |
|---|---|
| `zig build test -j2` | Passed (exit code 0) |
| `zig build test -Ddebug=false -j2` | Passed (exit code 0) |
| `zig build runtime-test -j2` | Passed (exit code 0) |
| `zig build -Dtarget=x86_64-linux -j2` | Passed (exit code 0) |
| `zig build -Dtarget=aarch64-macos -j2` | Passed (exit code 0) |
| `zig build core-check runtime-check -Dtarget=x86_64-linux -j2` | Passed (exit code 0), test compilation only |
| `zig build core-check runtime-check -Dtarget=aarch64-macos -j2` | Passed (exit code 0), test compilation only |
| `zig fmt --check src/host_task_wait.zig src/forth_test.zig src/runtime_test.zig src/tests/task_wait_reproduction_test.zig src/tests/task_wait_reproduction_host_test.zig` | Passed (exit code 0) |
| `git diff --check` | Passed (exit code 0) |

## 6. Outstanding checks and user decisions

Execution on Linux and macOS followed later (see [acceptance on three operating systems](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.md)). Linux execution was handed off to another machine. This round added no new verification of focus or key releases sent to the Windows console, real readers/writers, each boundary in POSIX fd notification consumption, closing, minimizing and reopening real windows, or PAINTED handling in the macOS child.

The additional tests also exclude every race with actual worker return in W07, RELEASE just before sealing in W08, synchronization with actual callback completion in W09, and exhaustive coverage of W10–W13, W15, W17, and W18. Passing existing tests cannot establish all these cases. The starvation checks cover finite quotas, rotation, and run_again decisions by the production scheduler with synthetic events. They offer no guarantee of processing costs for real OS sources.

Measurements and final acceptance for 10 ms request-to-stop, 100 ms collection, 60 Hz, 1 ms management per pass, and 128 MiB additional memory were pending then and completed later. No specification change requires a new user decision. Keep adoption of the approach, public API, and performance acceptance deferred.

## 7. Review responses

Findings 1–7 were checked against the specification and source and all were addressed. None was judged incorrect. The additional fixes affected only the 2 test files and this document. Production modules needed no further changes.
