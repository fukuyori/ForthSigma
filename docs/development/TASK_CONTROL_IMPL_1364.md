# Task 1364 — Task ledger and handles

English · [日本語](TASK_CONTROL_IMPL_1364.ja.md) · [Index](README.md)

Updated 2026-11-24. Covers 1364 under 1048.

## Changed files and highlights

- src/core/task_ledger.zig implements a host-only ledger using ResourceTable and Handle. Defaults are 16 entries and 1 execution slot. Ledger(capacity) sets the entry count at compile time. LedgerWithConcurrency(capacity, workers) also sets concurrency. workers=0 is a compilation error.
- src/tests/task_ledger_test.zig contains 11 ledger unit tests for ID checks, state transitions, reference retention, owner shutdown, execution slots, and capacity across mixed states.
- docs/development/TASK_CONTROL_IMPL_1364.md is this report.

The initial implementation added a one-line test import to src/runtime_test.zig for the shared runtime tests independent of the dictionary and UI. Review fixes affected only the 3 files above. Existing files needed no further changes. Changes and untracked files from other tasks were preserved.

This round left the ordinary executor, State, recovery path, forth.zig, and existing ResourceTable unchanged. There were no normal-path changes or new periodic per-instruction cancellation checks. No public Forth words, stack effects, or numeric errors were added or finalized. This work involved no commits, tags, branches, pushes, tque edits, changes outside the worktree, speed or timing measurements, or new third-party code or libraries.

## Design choices and rationale

The design follows sections 2–6 of TASK_CONTROL_STATE_MACHINE.md, the user decisions in sections 4 and 10 of TASK_CONTROL_USAGE_CONDITIONS.md, and the reference contract of TASK_CONTROL_WAIT_REGISTRATION.md.

- register privately reserves an entry in created. publish exposes it as queued once the queue reservation succeeds. The entry count includes created, queued, running, internal records retained after RELEASE, and terminal entries awaiting collection.
- RELEASE invalidates the external ID and latches cancel_requested for a nonterminal entry. It preserves internal and execution references without manufacturing a terminal state. lookup/inspect return copies by value.
- finish accepts any terminal transition from running. From queued it accepts only cancelled after a cancellation request. A repeated report of the same terminal state returns false. A conflicting report gives ConflictingTerminal. Normal return after a request may still produce succeeded.
- finish retains execution_ref. Release it through executionStopped once physical return, join, or an equivalent ownership transfer has been confirmed. Manage internal references with retain/drop. collect returns ReferencesRemain while any external, execution, or internal reference remains. With 0 references, it still rejects queued or running with InvalidTransition. A created entry may be collected to roll back a reservation. The caller must clean up actual resources.
- endOwner invalidates external access to every record of the owner and latches cancellation requests for all nonterminal entries. Keep terminal states and references. The host must stop accepting new submissions for an ended owner. The ledger stores no tombstones for ended owners.
- Preserve ResourceTable's check order of ID, kind, then owner. register checks for owner=0, exhausted IDs, then full capacity. Public numeric errors remain open.

Only the host thread uses the ledger. Workers never receive ledger pointers. The implementation adds no locks or OS thread checks.

## Responses to review

1. As reported, finish previously allowed queued → cancelled without a request. It now rejects the transition with InvalidTransition when cancel_requested is false. Tests cover this fix. A separate API described below handles queue deadline expiry.
2. start counts records holding execution_ref and returns WorkerOccupied at or above the configured slot count. A terminal record retains its slot until executionStopped. Tests cover the default of 1 slot and an explicit 2 slots. Preserve the conservative rule blocking all new execution when any record lacks confirmation that execution stopped, regardless of configured capacity.
3. Removing the worker occupancy check from register allows submission even while stopping is unconfirmed. Tests show that only execution start is rejected and expiry of the queue deadline can still produce a terminal state.
4. The table field is now table_for_testing, with comments marking direct access as test-only. Zig still permits field access. Direct access tests the maximum serial, injection of another kind, and rejection of collection in the abnormal running state with 0 references, which the ordinary API cannot construct.
5. The existing host contract continues to govern register after endOwner.
6. Tests cover rejection of finish on created, queued → succeeded/failed, start outside queued, duplicate publish, collect on released queued/running entries with 0 references, and markStopUnconfirmed without execution_ref. A 16-entry configuration mixes created, queued, running, released running, and uncollected terminal records to verify that all count toward capacity. This test uses 2 explicit slots for 2 simultaneous running records. The default contract permits 1.

All review findings were accepted in substance.

## Integration with expiry in 1366

Read-only inspection of D:/tmp/forthz-1366/src/core/task_queue.zig showed that Queue.expire exclusively removes a waiting item and seals it with Result.kind=failed and reason=queue_expired. On a clock read failure, failWaiting uses failed / clock_failed.

A dedicated internal API failQueued(id, owner, reason) handles both cases. After the host confirms exclusive removal and a sealed failure result, it moves queued → failed. Ordinary finish still rejects queued → failed. A repeated failed report returns false, and a conflicting terminal state gives ConflictingTerminal. The reason enum distinguishes the entry cases without storing the reason in the ledger. The result management layer preserves and publishes diagnostics. The ledger relies on the host for evidence of exclusive removal. Tests cover both reasons, duplicates, conflicts, and invalid source states.

Queue.submit in 1366 itself returns WorkerUnresponsive in the unresponsive state. The ledger accepts submissions, so integration requires reconciling the queue contract. This work left 1366 unchanged.

## Tests and results

Run from Windows PowerShell with ZIG_GLOBAL_CACHE_DIR set to .zig-global-cache inside the worktree. Settings outside the worktree were preserved.

- zig build test passed with exit code 0.
- zig build runtime-test passed with exit code 0, including 11 ledger tests.
- zig build test -Ddebug=false passed with exit code 0.
- zig fmt --check src/core/task_ledger.zig src/tests/task_ledger_test.zig passed with exit code 0.
- git diff --check passed with exit code 0. Git warned of line-ending conversion for the existing src/runtime_test.zig.

The shared runtime tests cover the ledger independently of the dictionary, build_options, and word sets. The run therefore omitted additional configurations with word sets disabled.

## Outstanding checks and user decisions

Integration with workers, queues, result ownership, a real VM, Snapshot, and wait registration was pending at the time and was checked later. Subsequent management-layer integration must verify exclusive queue acquisition, sealing and publication of results and diagnostics, forwarding to cancellation tokens and waking waiters, stopping new admissions for an owner, and releasing actual resources. The passing full test suite here does not establish completion of those integrations.

Speed and timing criteria, responsiveness in actual use, and the additional 128 MiB budget were outside these measurements. No claim is made that those requirements are met. Finalizing and publishing the approach, public words and public error values, and VM reuse remain deferred. This fix alone calls for no new user decisions.
