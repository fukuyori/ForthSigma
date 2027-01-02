# 613 Implementation and validation record

English · [日本語](CORE_EXTENSION_IMPLEMENTATION.ja.md) · [Index](README.md)

## 2026-11-19. 638 Event queue (1074–1077)

The baseline was `e66c701 Record Mac acceptance for terminal controls`. We built and ran target commit `7e2b9e9` on physical hardware with macOS 27.2.1 Build 26B131 (Darwin 27.2.0, arm64), Zig 0.17.1 and Python 3.15.2. The working tree was clean at the start. Tque tasks 1074–1077 and 638 are complete.

We added EKEY-WAIT, EKEY-MOUSE and K-MOUSE/K-PASTE-BEGIN/K-PASTE-END to EXTENSION. The core holds a pure incremental Decoder and a single stdin state. The host provides typed input, shared Clock and checked pushback. EKEY/EKEY? retain their existing groups and the previous embedding interface remains available. Shared handling covers partial UTF8/ESC, read-ahead, native notifications, paste, EOF and switching input APIs. See the [design](../design/EVENT_QUEUE_DESIGN.md).

We asked Claude Code to review the design, implementation and scope of file support, followed by several additional reviews. The final review used a fixed snapshot to check pushback and EOF ordering. The [review assessment](../reviews/638-review-response.md) records the original text separately from our decisions. We restricted the new EKEY-WAIT to stdin and added deadline waits on selected files and per-handle pending state to 1078 under 639. Existing file EKEY/EKEY? behavior is unchanged.

| Check | Results and evidence |
|---|---|
| Windows full suite | `zig build test --summary all` passed 23/23 steps. Core 1050 passed and 8 skipped, host 96 passed and 11 skipped, runtime 15 cached passes. Cortex-M0+ freestanding passed too. `.work/638-review/release-candidate-tests.log` |
| Windows executable | Debug build passed 10/10. `.work/638-windows/bin/sigma.exe` and `.work/638-review/release-candidate-native.log` |
| New Windows input | 5 cases with standalone console and pipe covered deadlines, native mouse modifiers/read-ahead, empty pipe EOF, EOF mid-ESC/UTF8 and switching to the byte API. `.work/event-queue/windows/result.json` and `.work/638-review/release-candidate-windows.log` |
| Windows regressions | 36 input record cases, 8 cases from 637 and the next KEY after ConPTY Ctrl+C passed. `.work/windows-console.json`, `.work/terminal-modes/windows/result.json` and `conpty.json` |
| Linux build and execution | All 16/16 musl core/host/runtime steps passed. WSL execution gave core 1050 passed and 8 skipped, host 108 passed and 5 skipped, runtime 15 passed. `.work/638-review/release-candidate-linux-build.log` and `release-candidate-linux-execution.log` |
| Linux executable | ReleaseFast built in 12/12 steps. Aligned UTF8 byte conversion with the existing unsigned path and passed execution tests. `.work/638-linux/bin/sigma` |
| New Linux PTY/pipe | 15 cases passed, covering the overall deadline, split UTF8/ESC, Ctrl+C inside and outside paste, mouse read-ahead, switching to KEY/ACCEPT/INKEY/STDIN file APIs, 32-byte pushback and EOF ordering. `.work/event-queue/posix.json` |
| Linux regressions | 13 PTY cases from 637, NS sigma-only pass=true (8 deadline, 1 range, 2 redirect, 2 signal and 5 PTY). `.work/terminal-modes/posix.json` and `.work/p05b-ns-check/sigma-only.json` |
| Compile for Mac | aarch64-macos core/host/runtime excluding audio/graphics/float passed 14/14 steps. Compilation only. `.work/638-review/release-candidate-macos-build.log` |
| Mac full suite | `zig build test --summary all` passed 23/23 stages, 1148 passed and 14 skipped. Core 1050 passed and 8 skipped, host 98 passed and 6 skipped. Cortex-M0+ freestanding passed. |
| Mac executable | `zig build --prefix .work/638-native --summary all` passed 10/10. |
| Mac event input | All 15 PTY/pipe cases in `verify-event-queue.py` passed. The 13 terminal mode cases from 637 and NS sigma-only regressions passed too (8 deadline, 1 range, 2 redirect, 2 signal and 5 PTY). |
| Mac configurations, reference and docs | Extension matrix passed 12 configurations and rejected excluded images correctly. Word reference had 1549 entries, 28 examples and 149 individual runs passed, no omissions. check-docs findings=0. |
| English/Japanese HELP and word reference | 1549 entries, HELP 1335, all 35 existing EKEYS values matched, no actual dictionary omissions. 28 examples and 149 individual examples passed. `.work/638-review/release-candidate-word-reference.log` |
| 3 groups and exclusion builds | Final code passed tests and builds in 12/12 configurations, rejected excluded images and preserved the existing dictionary. matrix.json source_sha256 matched current build.zig/src. `.work/638-review/release-candidate-matrix.log` |

Running the existing SIGWINCH restoration test on Linux exposed a difference due to SA_RESTORER added by musl. We verified the ABI flag addition in the musl source bundled with the Zig version in use and excluded only that bit from comparison. We still compare the handler, mask and other flags.

On Windows we reproduced a bug where peeking ESC[ immediately before EOF then switching to KEY yielded `ESC → EOF → [`. We now clear the core EOF cache on each successful pushback and rely on the host to report stream end again. Added runtime tests for `ESC → [ → EOF` and partial UTF8. The 19 new core tests cover checked rejection, an error after legacy void acceptance, XYZ ordering with legacy pending data, nested stdin, image restoration and related cases.

Substituted callbacks verified retention on rejection and error. The new wait adds no multiple input sources or workers and allows one concurrent stdin consumer. OS signals outside input scope and forced termination share the limitations of 637. This work excludes LOGO language features and saved application startup tasks 1067–1069.


## 2026-11-19. 637 Terminal control (1070–1073)

The baseline was `b4af2fb Record Mac acceptance for core extension`. The implementation, design and review records for this section share this document's commit. Tque tasks 1070–1073 and 637 are complete. For 1073 we built and ran `15a7cd82a4fef36ff4bcda4357d4ccd21d8b0e50` on physical hardware with macOS 27.2.1 Build 26B131 (Darwin 27.2.0, arm64), Zig 0.17.1 and Python 3. The working tree was clean at the start.

Added TERM-MODE!/@, COLS/ROWS and 4 constants to EXTENSION. The host Manager owns display requests independently of raw input. KEY/ACCEPT preserve alt/cursor, REPL and SYSTEM suspend them, and uncaught diagnostics and normal exit release them. Windows excludes paste requests. The core handles words, shared FORM and input error propagation. The host handles OS operations and resource cleanup. See the [detailed design](../design/TERMINAL_CONTROL_DESIGN.md).

We requested design, implementation, Windows input resumption and final read-only reviews from Claude Code, then assessed and incorporated findings. We kept original reviews, adoption decisions and specifications separate. See [review decisions](../reviews/637-review-response.md). We reproduced loss of the next line after cancellation of a Windows cooked read and resolved it by closing a dedicated CONIN$ handle after interruption. Further review prompted stronger handling for read completion and Ctrl+C handler ordering, POSIX signals immediately before read and explicit release from dirty state.

| Check | Results and evidence |
|---|---|
| Windows `zig build test --summary all` | 23/23 steps passed. Host 95 passed and 10 skipped. Core 1031 passed and 8 skipped and runtime 15 passed include cached successes from the previous run. Cortex-M0+ freestanding checks also passed. `.work/637-review/final3-tests.log` |
| Windows standard executable | Debug executable build passed 10/10. `.work/637-windows/bin/sigma.exe` and `.work/637-review/final3-native-build.log` |
| New standalone Windows console | 8 cases passed, covering display before raw mode, paste exclusion, mouse, release, invalid mask, SYSTEM, CATCH and FILE-EOF?=0 and the next KEY after externally generated Ctrl+C. `.work/terminal-modes/windows/result.json` |
| Windows ConPTY | Ctrl+C byte → CATCH=-28 → next KEY Q=81 passed 10 consecutive times. Rechecked FILE-EOF?=0 and next KEY after the final EOF fix. `.work/terminal-modes/windows/conpty.json` contains the last run only. This used simulated input |
| Existing Windows console | 36 input record injection cases passed. `.work/windows-console.json` |
| Linux compile and execution | Built musl core/host/runtime in 16/16 steps and ran in WSL. Core 1031 passed and 8 skipped, host 106 passed and 5 skipped, runtime 15 passed. `.work/637-review/final3-linux-build.log` and `final3-linux-execution.log` |
| Linux PTY | 13 cases passed, covering KEY/ACCEPT display preservation and SIGINT, suppression of partially typed BYE execution in REPL, SYSTEM, exceptions, profile, redirection and termios/screen restoration. `.work/terminal-modes/posix.json` |
| Linux NS regressions | sigma-only pass=true. Cases included 8 deadline, 1 range, 2 redirection, 2 signal recovery and 5 PTY. `.work/p05b-ns-check/sigma-only.json` |
| Compile for Mac | aarch64-macos core/host/runtime excluding audio/graphics/float passed 14/14 steps. `.work/637-review/final3-macos-build.log`. Compilation only |
| English/Japanese HELP and full word reference | 1544 entries, HELP 1330, no actual dictionary omissions, 28 examples and 144 individual examples passed. check-docs findings=0. `.work/637-review/final3-word-reference.log` and `final3-check-docs.log` |
| 3 groups and feature exclusions | Final code passed tests and executable builds in 12/12 configurations. The extension-excluded build rejected the image and preserved the existing dictionary. matrix.json source_sha256 matched current build.zig/src. `.work/637-review/final3-extension-matrix.log` and `.work/extension-matrix/matrix.json` |
| Mac `zig build test --summary all` | 23/23 steps passed. Core 1031 passed and 8 skipped, host 96 passed and 6 skipped, total 1127 passed and 14 skipped. Runtime 15 passes include cached successes. Standalone `zig build runtime-test --summary all` also passed (cached). |
| Mac standard build | `zig build --prefix .work/637-native --summary all` passed 10/10. |
| Mac terminal mode and PTY | `verify-terminal-modes.py` passed 13 cases. `verify-p05b-ns.py --sigma-only` also reported pass=true (8 deadline, 1 range, 2 redirection, 2 signal recovery and successful PTY cases). |
| Mac overall acceptance | Extension matrix passed 12 configurations and excluded image rejection. Word reference 1544 entries (HELP 1330, 28 documentation examples, 144 individual runs, no omissions), check-docs findings=0. |

Comparing Mac termios showed Darwin temporarily reapplying `PENDIN` after raw-mouse-and-paste restoration. Python's standard `tty.setraw()` followed only by `tcsetattr()` with saved attributes reproduced the same difference. We updated `verify-terminal-modes.py` to exclude only this transient flag on Darwin and compare all other attributes strictly. All 13 cases then passed.

Acceptance with arbitrary OS API fault injection, physical keyboard use and actual terminal emulator display checks remained pending at this stage (fault injection later waived, other checks later completed). The Manager's substitute Backend verified partial failure, rollback, dirty retention, nesting and explicit release. We cannot guarantee complete restoration for default SIGINT or Ctrl+Break outside input/wait scope, SIGTERM/SIGHUP or forced termination. This work added no signal handling to the ordinary VM loop.

Next came 638 event queues. Task 1067 saved application startup remained planned. LOGO features stayed outside Sigma.


## 2026-11-19. 1065 Mac hardware acceptance

Target commit `b7411f68d9430d495906d30fefc4e14efb399213` ran on macOS 27.2 (Darwin 27.2.0, arm64), Zig 0.17.1 and Python 3. The working tree started clean. We built and ran the same code locally on this Mac.

| Check | Result |
|---|---|
| `zig build runtime-test --summary all` | 15/15 passed |
| `zig build test --summary all` | 23/23 steps passed. Core 1027 passed and 8 skipped, host 88 passed and 6 skipped, runtime 15/15 cached passes. Total 1115 passed and 14 skipped. Skips reflect OS-specific tests, explicit opt-ins or display/external library availability. The build succeeded |
| `zig build --prefix .work/runtime-native --summary all` | 10/10 steps passed. Built the validation executable |
| `verify-p05b-ns.py --sigma-only` | pass=true, Sigma only without comparison. Passed 8 deadline, 1 range, 2 redirection, 2 signal recovery and 5 PTY cases for canonical/raw modes, control characters and terminal restoration |
| `REQUIRE-EXTENSION ALSO EXTENSION HOST-OS TYPE PREVIOUS` | Actual output `macos` |
| `verify-extension-matrix.py` | Passed 12/12 configurations (8 combinations of audio/graphics/extension and 4 configurations involving files/debug etc.). The build excluding extension rejected the extension image and preserved the existing dictionary. See `.work/extension-matrix/matrix.json` |

Tests verified NS/PTY and the stated wordlist and infrastructure contracts. Physical keyboard input, actual OS API fault injection and full recovery on forced termination were outside scope. The exclusion configuration in 1065 ran as matrix case `001-no-files-no-debug-no-float-no-image-no-x11` and passed with wordlist restrictions at least as strict as `zig build test -Dgraphics=false -Daudio=false -Ddebug=false --summary all`.

### 1055 review

We compared the plan, detailed design and existing 1056/900 review responses against key implementation paths (wordlist loading, image feature checks, HOST-OS and Runtime/Wake/signal Broker). We found no new critical or high-severity issues in scope. The Windows/Linux records and Mac checks satisfy 1055 end-to-end conditions for standard and feature-excluded builds. Retain requirements to initialize macOS pipe + fcntl before future child creation and release Runtime after participants join. Injection of real OS API restoration failures was still pending then (later waived). The review excluded the rest of 613 and future features.

## 2026-11-19. 1056 Wordlist infrastructure and 1036 OS detection (before 1065)

The user asked to leave the Mac portion for later and continue. We kept Mac hardware task 1065 and 900 open while implementing the next work. Implementation and final regressions for 1056 and 1036 finished and tque reflected completion. Status was 1055 auto 97%, 900 auto 91% and 1063 auto 50%. Mac hardware task 1065 remained open.

### Implementation and adoption decisions

- Added `-Dextension` with default true, independent of audio/graphics. Internal Runtime, clock and Wake remain available without extension.
- `REQUIRE-EXTENSION` registers the EXTENSION vocabulary and HOST-OS only on first use. It reuses library_loading and preserves CURRENT, search order, BASE and the one-shot definition name. Failed dictionary additions roll back for retry. Reloading also works after FORGET/MARKER.
- `HOST-OS ( -- c-addr u )` returns the executable's target OS family as windows / linux (including WSL/Android) / macos / unknown. We chose strings over the earlier numeric proposal. Each call copies into a dedicated logical region to avoid retaining a saved string from another OS. The result is a read-only borrowed string valid until the next call or image restoration.
- Excluding extension removes the loader parser branch, vocabulary and HELP, giving ordinary UnknownWord (-13). When enabled, the loader is an interpretation entry like existing REQUIRE-AUDIO and cannot be detected with `[DEFINED]`.
- Centralized wordlist inventories in library_groups. Both State and byte-stream additions update loaded status. Verified reloading after addition leaves word count unchanged.
- New Builtin values update the ABI signature while retaining existing magic. The wire codec keeps structural checks. Restoration and addition preflight share checks for excluded added built-in words and direct builtin Ops. This rejects some previously readable audio/graphics images. Ordinary calls to reserved base dictionary slots remain loadable and raise -261 at runtime. Runtime protection for raw xt data remains.
- Added State's new extension_library to the worker isolation audit table, checked 168 immediate fields against source and updated the title of task 1053. Recursive auditing remains separate.
- Updated HELP, English/Japanese READMEs, compatibility lists and full word references. Future public clock APIs, task execution methods and individual files/debug conditions remain separate work.

See the [adopted design](../design/EXTENSION_GROUP_DESIGN.md) and [decision record](../design/CORE_EXTENSION_DESIGN_DECISIONS.md). We treat HOST-OS as a Sigma-specific word without comparing it against any same-named external Gforth word.

### Claude Code reviews

We requested 3 read-only reviews limited to Read/Glob/Grep while implementation continued. We preserved the [requests](../reviews/1056-requests.md), [original design review](../reviews/1056-design.md), [original implementation review](../reviews/1056-implementation.md), [original follow-up on fixes](../reviews/1056-followup.md) and [assessment and response](../reviews/1056-response.md) separately.

Follow-up found no new high- or medium-severity issues in the inspected scope and confirmed fixes to existing test expectations, range checks, HELP and region boundaries. It did not cover acceptance of runtime tests or the entire documentation. For further low-severity findings we strengthened invariant checks, explicit skips on default builds, unknown values in HELP and feature check examples, then ran regressions.

### Validation

Windows PowerShell, Zig 0.17.1. This stage excluded performance comparisons, release packages and actual Mac execution.

| Target | Result |
|---|---|
| Windows standard final full suite | 23/23 steps passed. Core 1027 passed and 8 skipped, host 87 passed and 10 skipped, runtime reused earlier cached passes. Cortex-M0+ passed too |
| Windows 8 combinations of 3 groups plus 4 representative configurations | All 12 passed even after additional low-severity fixes. Images were rejected across incompatible extension configurations. Variants excluded files alone, debug alone, files/debug with all 3 groups enabled, and files/debug/float/image/x11 with only extension enabled. Checked full suite, executable and word registration for each |
| Windows integration | 38 cases passed each for standard and extension-excluded builds, including existing graphics/audio image saves, additions and standalone execution |
| WSL/Linux standard final core/host/runtime | Core 1027 passed and 8 skipped, host 98 passed and 5 skipped, runtime 15/15 passed. All three ran on the target OS |
| WSL/Linux executable | HOST-OS output was linux |
| WSL/Linux without extension | Core 1023 passed and 12 skipped, host 98 passed and 5 skipped, runtime 15/15 passed, plus 38 successful integration cases. Updated the individual exclusion script to place and run tests explicitly via core-check/host-check/runtime-check, replacing inference of 2 executables from failure logs |
| aarch64-macos | Core/host/runtime with extension and without graphics/audio/float compiled in 14/14 steps. Actual Mac execution followed later |
| Full word reference | Comparison against the actual dictionary covered 1536 entries, HELP 1322 entries, 28 documentation examples and 136 independent examples, all successful. Also passed 5 selector tests and 19 behavior regressions |

Configuration tests use `tests/scripts/verify-extension-matrix.py`. Logs and JSON are in `.work/extension-matrix/` and reviews and individual validation logs in `.work/1056-review/`. JSON source_sha256 identifies source at run start, independently of Git commit IDs. Final formatting during the run touched only comments in library_loading without changing behavior.

### Tque and remaining work

Changed 1056's prerequisite from all of 900 to completed 1064. Later work also waits on 1064 for shared infrastructure verification. Task 900 retains contract responsibility and Mac hardware acceptance. Since 1057 still waits on open 900 via 1055, final acceptance retains the Mac check.

Task 1065 still required running the shared infrastructure on a Mac, verifying macos output from HOST-OS and exercising wordlist configurations. Updated the [Mac hardware procedure](../validation/CORE_EXTENSION_MAC_ACCEPTANCE.md). Task 900 remained open at auto 91%. This implementation had yet to be committed or pushed at that point.


## 2026-11-19. Host integration and review changes for 1061 and 1062

At this stage 1061 (host context), 1062 (signal ownership integration) and 1064 (automated acceptance) were complete. Task 1063 was at 50% and 900 at auto 91%. Mac hardware task 1065 remained. The 91% reflects task completion, independent of effort or duration. Tasks 1056 and 1036 originally waited for 900, but we changed the prerequisite for 1056 at the user's direction below.

### Implementation and boundaries

- Runtime in `src/host_runtime.zig` owns the clock, Wake, cancellation and signal Broker. A common process-wide allocator issues owner and registry incarnation epochs without reuse. Atomic shutdown state allows requests while notifiers remain active. Stop and join all participants before deinit.
- OwnedTable binds to a stable address with `initTable(out)` and rejects operations on copies or moved instances. Live registries or signal scopes block Runtime disposal. A pointer from get is borrowed until remove/deinit. Cross-launch epoch uniqueness and encoding into Forth cells remain outside this implementation.
- Connected NS and audio waits to Runtime through the executable's HostContext. Fallback clients share the process signal ownership gate to prevent handler overwrites. One host thread handles metadata and terminal operations.
- On failed restoration, retain NativeScope in process-owned storage and Ticket in Broker for retry at the next wait and shutdown. Record partial restoration per item so restored handlers are never removed twice. Retain ownership if rolling back a partial begin fails.
- Retry pending restoration before terminal enter/leave/setMouse. When restoration fails, enter avoids adopting temporary NS settings as the baseline. Discard terminal snapshots invalidated by another legitimate mode change and continue handler restoration. At shutdown attempt restoration before leave.
- Even on final exit after unrecoverable restoration or similar failures, explicitly attempt output flush, UTF-8 console cleanup and resize cleanup. Keep any Runtime or VM Storage alive as long as needed.
- Propagate audio wait host failures from `AudioWait.host_failed` to existing -265. Avoid 300 immediate failures in waitTaken and avoid treating reset consumption as success.
- Coalesce POSIX notifications via pending and clear with an acq_rel RMW. Tested renotification after write failure and EAGAIN on full capacity. Close the writer first. Process-wide SIGPIPE policy is unchanged.

### Claude Code reviews

While implementation continued, we requested 4 read-only reviews of fixed copies. We retained separate [requests](../reviews/900-runtime-requests.md), [initial review](../reviews/900-runtime-initial.md), [integration review](../reviews/900-runtime-integration.md), [restoration follow-up](../reviews/900-runtime-followup.md), [terminal restoration follow-up](../reviews/900-runtime-terminal.md) and [response record](../reviews/900-runtime-response.md).

The final terminal restoration follow-up reported no outstanding critical, high or medium defects within the inspected scope. It did not certify actual OS fault injection, Mac hardware or all behavior. A low-severity finding prompted replacing a potentially disruptive terminal test with direct inspection of disabled state without passing settings to the OS. On POSIX, if SIGINT handler restoration fails and remains pending, SIGINT outside waits cannot resume its default action. Signal delivery under OS failure and injection of actual restoration failures lack test evidence (the user excluded terminal restoration failure on 2026-12-08).

### Final validation results

Windows, PowerShell, Zig 0.17.1. We took no speed measurements for the ordinary VM loop. Test waits and deadline checks validate behavior only.

| Target | Result |
|---|---|
| Windows `zig build test --summary all` | 23/23 steps passed. Final host run had 87 passed and 10 skipped, runtime 14 passed and 1 skipped. Core used cached results for identical code (1020 passed and 5 skipped). Cortex-M0+ and actual pipe checks also passed |
| Windows full suite without graphics/audio/debug | 22/22 steps passed. Host 86 passed and 9 skipped. Core/runtime used earlier cached passes for identical code |
| Windows validation executable + `verify-windows-console.py` | 36 cases passed with input records and actual control events in a hidden independent console. Includes raw/canonical input preservation in NS and waiting again after SIGINT. Physical keyboard checks are separate |
| WSL/Linux runtime | 15/15 passed including full capacity, write failures, inheritance flags and concurrent notifications |
| WSL/Linux host | 98 passed and 5 skipped (103 total), including actual NS handler restoration, clock failure, retry of saved restoration and invalidation of old modes. Skips reflect unsupported OSs or explicit desktop requirements and similar conditions |
| WSL/Linux executable + NS sigma-only | Passed 8 duration, 1 range, 2 redirection, 2 signal recovery and 5 PTY cases. No Gforth comparison |
| aarch64-macos host/runtime | Compiled without graphics/audio/float. Actual Mac execution followed later |

Added `host-check` to place host test executables at `<prefix>/host-tests/<arch>-<os>/test[.exe]`. Like `runtime-check`, it separates cross-compilation from running on the target OS. It creates no distribution package.

### Remaining work and tque

| tque | Status |
|---|---|
| 1058–1062 | Complete. Shared components, host context, minimal signal ownership integration and tests |
| 1063 | Complete. Verified automated acceptance in 1064 and Mac hardware acceptance in 1065 |
| 1064 | Complete. Depends on 1061 and 1062. Checked Windows/Linux execution, macOS compilation and records |
| 1065 | Complete. Ran on macOS 27.2 / arm64 with Zig 0.17.1. See the 1065 record above |

On 2026-11-19 the user asked to leave Mac work for later and proceed. We initially kept 1065, 1063 and 900 open, changed 1056's dependency from 900 to completed 1064 and proceeded through 1056 → 1036. After Mac hardware acceptance for 1065, we completed 1063, 900 and 1055. At this point the code had yet to be committed or pushed.

## 2026-11-19. Initial implementation of 900 shared internal infrastructure (historical)

The following records the first 8 tests and tque split. See the host integration section above for subsequent status.

Work started on 900. We implemented minimal components and performed the validation below. Task 900 remained open and 1056 and 1036 had yet to start. Public Forth words, dictionary ABI and wordlist composition remained unchanged.

### Tque updates (2026-11-19)

We split 900 into 6 subtasks and closed the 3 verified ones. Task 900 remained open with automatic progress of 50%. This aggregates task counts independently of effort and remaining time estimates.

| tque | Work | Status and direct dependencies |
|---|---|---|
| 1058 | Minimal deadline, cancellation, registry and signal ownership components and boundary tests | Complete |
| 1059 | Shared monotonic clock and OS wake notifications | Complete. Ran on Windows/Linux, compilation only on macOS |
| 1060 | Independent tests, full suite, exclusion builds, cross-compilation and records | Complete. Excludes Mac hardware checks |
| 1061 | Integration with host context, epochs, lifetimes and substitution interfaces | Open. Depends on 1058 and 1059 |
| 1062 | Signal ownership mediation and NS/audio wait integration | Open. Depends on 1061 |
| 1063 | Post-integration OS acceptance, Mac hardware and inheritance boundary checks | Open. Depends on 1060, 1061 and 1062 |

Implement 1061 next. Avoid a cycle with 900 by keeping 1063 independent of completion of all of 643. Preserve the existing sequence of 900 completion, then 1056 and then 1036.

### Implemented scope

| Target | Implementation and boundaries |
|---|---|
| `src/core/runtime_base.zig` | OS-independent deadline and replaceable clock contracts, sticky cancellation marker, bounded resource registry checking owner and type, and LIFO signal ownership scopes |
| `src/host_clock.zig` | Extracted Windows QPC and POSIX CLOCK_MONOTONIC into a shared internal clock used by existing NS |
| `src/host_wake.zig` | One consumer and multiple notifiers. Windows auto-reset Event, Linux nonblocking/CLOEXEC pipe2, macOS pipe + fcntl. Advance generation before waking and recheck state under a single deadline |
| `src/runtime_test.zig`, `src/tests/runtime_base_test.zig` | 8 independent tests of shared components only, also included in ordinary `zig build test` |
| `src/freestanding_check.zig` | Added a Cortex-M0+ compile check for deadline calculations, registry and signal ownership metadata operations |

NS clock formulas, precision and failure results remain unchanged. We left terminal modes, existing signal handlers, other internal clocks and the ordinary execution loop intact. Internal Instant retains i128 as used by NS. Task 638 will separately consider the 1-cell public monotonic clock proposal.

### Component contracts and limitations

- **Deadlines.** Compute a deadline once from relative ms. Zero checks immediately, negative values wait indefinitely. Reject addition overflow and avoid overflow when rounding up to OS milliseconds.
- **Cancellation.** Once requested, cancellation remains set. Create a fresh token after users finish. Cancellation alone cannot wake an OS object, so check at intervals of up to 20 ms. This gives no upper bound on response time. Clients requiring immediate wakeup also call notify.
- **Wakeup.** Update state before notify. Consumers follow observe → check state → wait. A generation change returns a notification even before the deadline. Reject generation wraparound. Generations indicate only that notifications were issued. Clients synchronize mutable payloads.
- **OS resources.** Never move a shared Wake after init. Stop and join all notifiers and consumers before deinit. Since macOS pipe + fcntl sets CLOEXEC nonatomically, initialize before concurrent child creation. Verify serialization of creation and inheritance when integrating with 643.
- **Registry.** Clients specify capacity and payload type. Only the owning thread operates the registry. Clients stop and reclaim payload OS resources before removing entries. Never reuse serial numbers. Report exhaustion as an error. The host supplies a nonzero epoch identifying each registry incarnation. Unique allocation was not connected at this stage. Clients must avoid creating another registry with the same epoch. Cross-launch rejection of stale Forth cells and public cell encoding remain outside the implementation.
- **Signal ownership.** Metadata operations check ownership and LIFO nesting. Existing sigaction, mask and NS active flags remain in place at this stage. One host thread on the client side manages scopes.

### Validation performed

Environment was Windows, PowerShell and Zig 0.17.1. WSL runs are identified separately.

| Command or target | Results and scope |
|---|---|
| `zig build runtime-test --summary all` | 8/8 passed on Windows. Covered early and coalesced notifications, concurrent notifications, stale OS notifications, single deadline, clock failure, cancellation, misuse of registry and signal ownership, and ID exhaustion |
| `zig build test --summary all` | 23/23 steps passed. This run had 1091 passed and 14 skipped. The 8 independent runtime tests used cached passes. Cortex-M0+ compilation and existing real pipe tests passed too |
| `zig build test -Dgraphics=false -Daudio=false -Ddebug=false --summary all` | 22/22 steps passed. This run had 876 passed and 227 skipped. The 8 independent runtime tests used cached passes |
| `zig build runtime-check -Dtarget=x86_64-linux-musl --prefix .work/runtime-linux --summary all` | Compiled and placed the test executable successfully |
| Ran `.work/runtime-linux/runtime-tests/x86_64-linux/test` from WSL | 8/8 passed on Linux, including self-pipe notification, wait and shutdown. Limited to these tests |
| `zig build runtime-check -Dtarget=aarch64-macos --summary all` | Compiled for macOS successfully. Actual Mac execution followed later |

`runtime-check` places the test executable at `<prefix>/runtime-tests/<arch>-<os>/test[.exe]`. It stops after compiling tests for another OS so they can run explicitly there. It produces no distribution package.

### Next steps and remaining work for 900

1. Group clock, Wake, registry and signal ownership in the owning host context. Define epoch allocation and lifetime and replaceable wake and ownership interfaces.
2. Connect minimal signal ownership mediation to existing NS and audio wait boundaries. Use substitution tests for failures, nesting and release order. Avoid wholesale migration of signals and masks and document the integration scope.
3. Separate Mac hardware wake testing from integration checks involving process creation and inheritance by environment and responsibility.
4. Complete shared contract and minimal implementation criteria for 900 before starting 1056 wordlist infrastructure, then implement 1036 OS detection. Detailed specifications for all 24 points remain open.

This initial work request involved no commit or push.
