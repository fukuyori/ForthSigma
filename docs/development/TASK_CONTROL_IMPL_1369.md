# Task control 03-B (1369) implementation record

English · [日本語](TASK_CONTROL_IMPL_1369.ja.md) · [Index](README.md)

Created 2026-11-24 at detached HEAD `83987a2`. No public Forth words or error values were added.

## Changed files and highlights

| File | Changes |
|---|---|
| `src/core/task_wait.zig` | Added fixed-capacity wait registration, validation of all targets, attachment and reverse-order detachment, a ready set, independent interrupt, call deadline and failure flags, earliest deadline, and registration generation. |
| `src/host_task_wait.zig` | Added nonconsuming input and task_queue completion adapters, merging of host interrupt flags, and simultaneous waits on the common Wake and native targets. |
| `src/host_signal_pipe.zig` | Added nonblocking writes in the POSIX signal handler and bounded draining by the owning host. |
| `src/host_wake.zig` | Added waits on a common Wake plus multiple fds and multiplexed Windows console waits. Preserved the POSIX sequence of read → pending.swap(false) → generation recheck. |
| `src/host_input.zig` | Shared Windows input record retention with the combined wait probe. Avoid sleep while native or retained records remain unprocessed. |
| `src/main.zig` | Extracted a nonconsuming I/O probe and reused it in WAIT-FILES. Added the internal I/O adapter and retrieval of native monitoring targets. Connected the common Runtime Wake before starting the first reader/writer. |
| `src/host_runtime.zig` | Added a ResourceBusy guard against destroying Runtime while a native producer borrows its Wake. |
| `src/host_wait.zig` | Tied the self-pipe lifetime to opening and restoring the POSIX signal scope. |
| `src/tests/task_wait_test.zig` | Added OS-independent tests for registration, races, fake clocks, and capacity. |
| `src/tests/task_wait_host_test.zig` | Test real Wake, task termination, input peeking, native waits, POSIX signal pipes, and protection of borrowed Wake objects. |
| `src/forth_test.zig` and `src/runtime_test.zig` | Register core tests in the former and real host-dependent tests in the latter. |
| `build.zig` | Also pass existing build_options to the runtime test module for State and input types referenced by runtime tests. |

## Design choices and rationale

### Registration, results, and lifetimes

A Registration accepts at most 64 targets. The ledger's 16-entry limit applies separately. The target list and result array use fixed storage. Scan all targets even after a match. Preserve a result for every original index of a duplicate target. Native waits deduplicate identical monitoring conditions.

This API accepts internal references validated and retained by the owning host. The outer ledger first checks public handle ownership and resource generation. Validate every entry with Source.validate before attaching any. A failing attach rolls back its own partial acquisition. Detach previously attached Sources in reverse order. Concrete adapters keep registration stack frames and return arrays private. Producers notify only the common Wake associated with the resource lifetime.

Keep Registration, Source contexts, input VM, Queue, Job, and file slots alive at stable addresses until close. Never close or reuse a registered fileid. Because the Task adapter uses queue.poll, pass a Job already accepted by and belonging to that Queue. Public handle resolution and reference retention stay outside this module. Increment the registration generation on reuse and reject registration on exhaustion.

Obtaining the returned set seals the result. A subsequent close only disconnects notification links. Conditions that become ready during detachment remain in the source state for the next call, leaving the returned set unchanged. Current adapter detach operations include no fallible native operations or producer callback replacements. Deregistration leaves the reader active. The file's actual owner stops it.

### Clocks, terminal states, and cancellation

On each pass, observe the Wake generation, receive task completions with acquire semantics in prepare for all Sources, then probe all targets. The Task adapter drains completion even for released Jobs before reporting external release. A cancellation request alone cannot establish a terminal state. The result remains available. Obtain queue deadlines from queue.nextDeadline.

Track individual clock targets and the overall call deadline separately. Return simultaneous conditions as an array of target index, kind, identity, reason, and supplementary information. Maintain separate flags for interruption, reaching deadline D, and host failure. Keep D fixed across wakeups. Clock supports injection. Include the deadline for resolving ESC in the earliest deadline.

The waiter's Cancellation is separate from the target Job's Cancellation. requestCancellation publishes the registration token before sending a common notification. The host uses `host_task_wait.poll(&registration, guard.inputInterrupted())` to merge the signal interruption flag into the result even when there is no input target. The caller holds the signal scope under the existing host_wait ownership rules.

Pass the earliest deadline from the probes to the native wait. Remove periodic 1 ms cutoffs. Keep the existing 20 ms upper bound on Wake recovery checks. Callers that need host processing of drawing, frames, or child input must advance that work and merge its next deadline into Result.next. If again is set, return immediately to the next host pass without sleeping.

### Input, I/O, and OS waits

Ordinary input uses modern(..., 0, true) on the existing decoder without consuming semantic events. Reject a reentrant probe during modern_depth with HostFailed. Redirected input bypasses modern and uses a dedicated nonconsuming I/O Source. Distinguish events, EOF, failures, and interruptions.

On Windows, retain OS records in order, including focus and key releases, in the existing host-owned queue of 64 records. The existing decoder interprets them in order, preserving physical key state updates. Return again if capacity or the per-pass budget leaves work pending. Existing EXEC retention uses the same read/retain operations.

I/O follows the startup integration proposal in design section 6.2. Connect common_io_runtime immediately after Runtime initialization in main and before any reader or writer starts. ioWake subsequently returns Runtime's native_wake. This avoids changing reader/writer startup and notification code or replacing notification targets at runtime. The existing file_wake remains solely as a fallback for standalone host tests without a Runtime. Leave file_wake out of the common wait. WAIT-FILES and the common wait share the same owning host as their sole consumer. They must never wait concurrently from separate threads.

Windows allows only consoles as additional native targets. Validate through GetConsoleMode to reject unrelated auto-reset events. The OS limit includes the common Wake, leaving room for 63 additional handles. POSIX allows the common Wake fd plus 64 additional fds. Host sleep counts the signal pipe toward that limit and rejects overflow. Check the 64-target limit separately from the number of required native watches. Build the watch set from Input.interest and IoWaitSource.interest.

The POSIX signal handler only sets the interrupt flag and writes to the self-pipe. It never calls Wake.notify. Use a nonblocking CLOEXEC pipe and preserve errno in the handler. The owning host reads a bounded amount and sends a common notification. After restoring the previous handler, invalidate the write fd and synchronize with any outstanding handler before closing. On systems other than Linux, serialize pipe plus fcntl setup with child creation on the same owning host, as for the existing Wake.

### Capacity budget

A test checks that the static size of Registration plus Result is below 32 KiB. Reserve 32 KiB for them from the 1 MiB allocation for queues, ledgers, notifications, and cancellation tokens within the agreed 128 MiB budget. Each owning host has only one active common registration. Count fixed arrays for native targets and OS-managed resources such as the signal pipe in the same notification budget. Reuse the existing 64-entry input buffer. Add no reader threads, VMs, or dynamic queues. Actual OS reservations and totals with all features integrated were outside this measurement. Compliance with the full 128 MiB budget remains to be established.

## Changes outside the assigned area and effects on normal paths

The existing host files, test roots, and build.zig above changed to connect actual sources to common registration, protect notification target lifetimes, and isolate OS-dependent tests. Core modules from other tasks, including task_queue, remain unchanged.

Changes to normal paths follow.

- I/O targets the common Runtime Wake from startup and tracks lifetime borrows.
- The WAIT-FILES probe moved to a shared function with the same behavior. It preserves first-ready selection, byte pushback, deadlines, and interrupts.
- Existing Wake.wait and waitReadable delegate to multiplexed waiting. Windows still uses WaitForSingleObject when there are no additional targets.
- Windows EXEC input record retention now has separate read/retain operations shared with common waiting.
- Existing POSIX signal scopes gained self-pipe setup and restoration. Restoration failure priorities remain unchanged.
- Runtime.deinit preserves a Wake borrowed by native producers.

forth.zig, the ordinary instruction loop, State layout, and worker permission set are unchanged. No periodic per-instruction cancellation checks were added to the normal path.

## Tests and results

The following checks passed during the previous implementation. Rerun results appear at the end. Tests used Zig 0.17.1 in PowerShell with ZIG_GLOBAL_CACHE_DIR and ZIG_LOCAL_CACHE_DIR under .zig-cache in the worktree because the default cache produced manifest_create AccessDenied. Parallelism was limited to -j2.

| Check | Result |
|---|---|
| `zig build test -j2` | Passed |
| `zig build test -Ddebug=false -j2` | Passed |
| `zig build runtime-test -j2` | Passed |
| `zig build -Dtarget=x86_64-linux -j2` | Passed. Execution followed later. |
| `zig build -Dtarget=aarch64-macos -j2` | Passed. Execution followed later. |
| `zig build runtime-check -Dtarget=x86_64-linux -j2` | Passed. Compiled the actual tests, including new POSIX wait and signal pipe cases. |
| `zig build runtime-check -Dtarget=aarch64-macos -j2` | Passed. Compiled the actual tests, including new POSIX wait and signal pipe cases. |
| `zig fmt --check` on every modified Zig file | Passed |
| `git diff --check` | Passed. Git warned about CRLF conversion but found no whitespace errors. |

Added tests cover readiness before registration and during attach, state retention during detachment, notification just after probing, simultaneous readiness of multiple targets, simultaneous interruption and deadline, a fixed D, notification coalescing, rollback of partial registration, excessive target counts, static capacity, fake clocks, nonconsuming receipt of terminal task states and RELEASE, input peeking, and the ESC deadline. An injected reader checks preservation of Windows focus, key release, and key press order. The POSIX self-pipe test was cross-compiled only and is skipped on Windows.

During test development, waiting for a future deadline without advancing a fake clock caused a test session to hang. The session was interrupted. The revised test explicitly supplies an elapsed absolute deadline and was rerun. Duplicate identifiers and a mismatched cancellation API call also caused compile errors that were corrected. These intermediate runs are excluded from the final successful results.

## Outstanding checks

- Linux execution belonged on a separate machine managed by Claude and was outside this run. macOS execution was pending at this stage and completed later.
- Manual testing under heavy focus and key release traffic on a Windows console and restoration races during actual POSIX SIGINT delivery were still pending at this stage. On 2026-12-31, EKEY and EKEY-WAIT received the next character after 20,000 focus-change and key-release notifications were written into a Windows console. These were injected events rather than physical keystrokes. On Linux, sending SIGINT 1–3 times in succession during NS and TASK-WAIT-MANY waits always returned -28 and preserved terminal settings. The injected-reader and self-pipe unit tests alone cannot establish hardware acceptance.
- Consumer acceptance with the final host loop including frames, drawing, and child input and with reference retention through the public handle ledger is subsequent work. Observe the lifetime contract of this internal API.
- This work did not measure the 10 ms request-to-stop interval, 100 ms collection, 60 Hz, 1 ms of management per pass, or 128 MiB total. It makes no performance or timing claims.
- No installers or packages were produced. No commits, tags, branches, pushes, or tque changes were made.

## User decisions

This internal API needs no public specification decision. Acceptance of the overall approach, public words and values, and assessment of performance criteria remain deferred. Use the list above to review the newly introduced normal-path changes.

## Final worktree

`git status --short` shows the following 14 changed or new files. The base commit is unchanged.

```text
 M build.zig
 M src/forth_test.zig
 M src/host_input.zig
 M src/host_runtime.zig
 M src/host_wait.zig
 M src/host_wake.zig
 M src/main.zig
 M src/runtime_test.zig
?? docs/development/TASK_CONTROL_IMPL_1369.md
?? src/core/task_wait.zig
?? src/host_signal_pipe.zig
?? src/host_task_wait.zig
?? src/tests/task_wait_host_test.zig
?? src/tests/task_wait_test.zig
```

## Review fixes (2026-11-24)

Findings 1–10 were checked against the source and design and all were accepted.

1. Removed the 1 ms cutoff from sleep. Wake on a notification, native target, or earliest deadline. Preserve the existing 20 ms Wake recovery check. A new test uses the notification generation alone to receive publication after a probe even with an injected clock access failure. It is independent of the recovery deadline return.
2. The Windows Ctrl handler sets the interruption flag and notifies the borrowed common Wake. Connect at sleep entry and disconnect at exit. Notify on connection if an interruption has already occurred. Synchronize the handler and disconnection with read_lock to prevent access after borrowing ends. A test calls the handler function directly to check notification. Actual Ctrl+C delivery was checked later.
3. sleep checks that the registered WakeOps and native Wake share the same context and every operation function. Reject a mismatch or injected Wake with HostFailed. Added a regression test passing a different Wake.
4. Distinguish retained records by the for_execution flag. Wait retention leaves execution_captured clear. Exclude those records from EXEC candidate scans and reinsertion of EXEC bytes on leave. The ordinary decoder handles both kinds. An injected reader checks ordering, unchanged flags, and exclusion from EXEC scanning.
5. A reentrant modern probe gives HostFailed, preventing indefinite retries through again. Added a test for reentry rejection.
6. host_task_wait and main use pending before consumption. A record containing only focus or key release can therefore cause 1 additional pass without sleep. This is bounded and remains unchanged.
7. Add Result.cancelled to distinguish registration cancellation from interrupted (SIGINT or input UserInterrupt). Preserve both flags, the ready set, deadline, and failure independently. A caller choosing a single action prioritizes failure, user interruption, registration cancellation, the ready set, then the call deadline. The result itself retains all information. Restoration failure priority remains unchanged. Windows, like POSIX, checks cancellation first even if an additional console becomes ready. Added simultaneous-condition tests.
8. If a reader fails to stop and native_users remains nonzero, Runtime.deinit returns ResourceBusy. run diagnoses retained resources and returns exit code 1. Previously it kept file_wake alive and exited normally. This change guards against use after release of borrowed resources.
9. A pipe creation failure in POSIX signal Scope.begin gives HostFailed. The possibility of NS or KEY failing to begin a signal scope due to EMFILE or similar errors is a new normal-path failure condition.
10. Input adapter tests use support.createMachine/destroyMachine for proper State initialization. Added the required embedded text and floating-point implementation to the runtime test module.

This round changed src/core/task_wait.zig, src/host_task_wait.zig, src/host_wait.zig, src/host_wake.zig, src/host_input.zig, src/tests/task_wait_test.zig, src/tests/task_wait_host_test.zig, build.zig, and this report. Items 2, 4, 7, and 10 explain changes outside the assigned area. The ordinary instruction loop, worker allowlist, public Forth words, and public error values are unchanged.

No new user decisions are needed. This round excluded performance and timing measurements. Claude handled Linux execution. macOS execution and real terminal acceptance were pending then and checked later.

### Final verification after review fixes

Run from PowerShell using Zig 0.17.1, caches in the worktree, and parallelism -j2. All commands exited with code 0. No measurements were taken.

| Command | Result |
|---|---|
| `zig build test -j2` | Passed |
| `zig build test -Ddebug=false -j2` | Passed |
| `zig build runtime-test -j2` | Passed |
| `zig build -Dtarget=x86_64-linux -j2` | Passed. Execution followed later. |
| `zig build -Dtarget=aarch64-macos -j2` | Passed. Execution followed later. |
| `zig build runtime-check -Dtarget=x86_64-linux -j2` | Passed. Compiled the POSIX tests. |
| `zig build runtime-check -Dtarget=aarch64-macos -j2` | Passed. Compiled the POSIX tests. |
| `zig fmt --check` on all 13 modified Zig files | Passed |
| `git diff --check` | Passed |

Intermediate verification exposed compile and link failures because the embedded LICENSE and cr_* functions needed for normal test State initialization were missing from registration. Applying existing registration functions in build.zig fixed them, as the reruns above confirmed. An undefined identifier in test record initialization was also corrected. The successful results exclude intermediate failures.

The final git status --short showed the same 14 files as in the previous section. HEAD remained at 83987a2. No commits, tags, branches, pushes, or tque changes were made.
