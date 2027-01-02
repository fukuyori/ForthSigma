# Task 1370 — Connecting paint completion to the common Wake

English · [日本語](TASK_CONTROL_IMPL_1370.ja.md) · [Index](README.md)

Created 2026-11-24. Covers task control 03-C under 1048.

## 1. Conclusions and boundaries

**Change to existing words on macOS. EOF on child input now triggers `window_size.gone()`. Existing words such as `WINDOW-PAINT-WAIT` (frameWait) also detect the loss of the window and end their waits. Keep this improvement, which affects more than the new internal API.**

Review findings 1–6 were confirmed in source and implemented. Finding 7, Linux and POSIX execution testing, was handed off to WSL. No finding was dismissed as incorrect.

Added internal registration, nonconsuming queries, and deregistration for paint completion and connected Windows, X11, and macOS to the common Wake. No public Forth words, stack effects, or public error numbers were added or finalized. The Forth instruction loop and worker permission set remain unchanged. This work leaves the final approach, publication, and performance acceptance open.

Sources were sections 4 and 6.5 of TASK_CONTROL_WAIT_REGISTRATION.md, user decision D08 in CORE_EXTENSION_DESIGN_DECISIONS.md, TASK_CONTROL_STATE_MACHINE.md, and TASK_CONTROL_USAGE_CONDITIONS.md. Notify the common Wake after publishing state. Keep painted_event and similar events out of the common wait. Completion means the backend has finished painting. Physical presentation may occur later.

## 2. Changed files and highlights

| File | Changes |
|---|---|
| `src/core/task_paint.zig` (new) | Source, Registration, and Result. Check capability, window presence, and target number. Retain the fixed target, lifetime generation, capability loss generation, and notification failures. |
| `src/host_paint.zig` (new) | Persistent Source for the process's single native window. Grant initial capability only in supported configurations. |
| `src/tests/task_paint_test.zig` (new) | Test registration without a real window, fixed targets, closing and reopening, capability loss, notification generation, deregistration, notification failure, generation exhaustion, and nonconsuming waits on a POSIX child pipe. |
| `src/host_window.zig` | On Windows publish state on SHOW, creation, paint completion, and destruction. Notify after input message processing. Add internal paintCapable/registerPaint/probePaint/waitPaintChanges and an optional real-window test. |
| `src/host_window_linux.zig` | Publish state on SHOW, publish, painted, forget, and detection of closure. Notify after X11 event handling and character queue insertion. |
| `src/host_window_macos.zig` | Publish state on receipt of PAINTED, WINDOW, and similar messages and on close. Drain child input in bounded amounts, lend the child pipe fd internally, and end the window lifetime and monitoring on EOF. |
| `src/host_wake.zig` | Add an internal operation to wait simultaneously for the common Wake and an additional POSIX read fd. Leave that fd unread here. |
| `src/host_runtime.zig` | Expose borrowing of WakeOps and waiting on an extra fd with the native runtime. |
| `src/main.zig` | Add 2 lines to connect the notification target once Runtime has a stable address and disconnect it before destroying Runtime. |
| `src/runtime_test.zig` | Add 1 line to include the new unit tests in the existing test target. |

This work left `src/forth.zig`, `src/forth_test.zig`, and build.zig unchanged. Existing edits from other tasks were preserved.

## 3. Design choices and rationale

### State and lifetime

A registration stores by value the target index within the call, current window lifetime generation, fixed target number, and capability loss generation. For target=null, capture the latest SHOW number once at registration. Reject 0, numbers never submitted, and numbers from earlier window lifetimes. On close, retain the lowest number the next window may accept. Later SHOW calls leave the target fixed. Completion at or above the target satisfies it. After close the result is released even if the completion number reached the target. Linux immediately publishes termination under the same lock used to detect closure, so another SHOW before a later publish cannot retain the old window. SHOW also publishes open only when status=ready. A stale shared.open before destruction cannot establish a new window. Reopening advances the lifetime generation so a new window's completion cannot satisfy an old registration. After capability loss, existing registrations remain capability_lost even when capability returns. Preserve generation exhaustion and notification failures as HostFailed to avoid permanent pending states. Separate notification_failed from failed due to generation exhaustion. bind(null) preserves notification failures. Rebinding a non-null target retries notification and clears the notification failure only on success. If it fails, keep the failure latched. Rebinding cannot recover an exhausted generation. It preserves the completion number, lifetime generation, capability loss generation, and registered values.

The host adapter's registerPaint/paintCapable/probePaint receive the owning VM's State. Check GRAPHICS with `library_loading.isLoaded` and read that vocabulary's `(DISPLAY)` variable independently of search order. Consult gfx_auto_display only for explicit choice 0 (automatic), and permit registration only for resolved value 2 (native). Reject unresolved automatic selection, Tk, and terminals even when an old native window remains open. Neither execute Forth nor automatically select a display. Advance the capability loss generation in Source.select so a backend publication of capable=true cannot override deselection. Use internal errors NoWindow for a missing window, UnsupportedBackend for an unsupported path, and InvalidTarget for a bad number. Public error numbers remain separate. The index associates results with targets in common registration. Task 1369 checks target array capacity and index bounds.

Source provides process-lifetime storage for a single native window. A registration holds no references to window pixels or OS handles. Identify a replacement window by generation. Keep Source stationary after sharing it. Register, query, and unregister on the owning host thread. After unregistering, discard any copies of Registration. unregister invalidates only that registration value and leaves shared state, the completion number, and the common Wake intact. Because backends never hold pointers to registration stack frames or result arrays, deregistration need not wait for backend callbacks.

### Synchronization and the common Wake

Source has its own short-duration lock. On Windows, register/probe avoid the paint SRWLock so they cannot block on a long paint through that lock. Publication by the backend acquires the existing lock before Source, never in reverse order. Update retained Source state before calling WakeOps.notify_fn. Keep the actual input in existing queues and add only notifications.

main borrows the notification target from Runtime.ops(). Keep Runtime and Wake alive at stable addresses while connected. bind(null) uses the Source lock to wait for outstanding notify references to end. A non-null bind sends one notification to prompt a rescan of retained state. main runs its deferred operations in the order window close → disconnect → Runtime destruction. Registrations share the connection established at startup instead of creating a Wake per registration. Source retains readiness established before registration.

The caller observes the common Wake, probes all targets (passing State to probePaint for painting), calls waitPaintChanges, then repeats the pass. A notified result alone cannot establish paint completion. waitPaintChanges is an internal integration point for the common polling loop from 1369 onward. Multi-target registration arrays and ready sets belong to that layer.

### Backend capabilities

- Windows — Publish a completion number only under the existing paintedWhole conditions of successful whole-image rendering with the window unminimized. Preserve existing painted_event creation, SetEvent, and frameWait.
- Linux — Support X11/XWayland only with graphics=true and x11=true. Publish only numbers passing the existing rendering and minimization checks in painted(). Notify at publication points for the character queue, physical keys, mouse, preedit, and window state. Ignore unrelated X11 events.
- macOS — Completion occurs when the parent receives the PAINTED number from the AppKit child. Nonconsuming probes in the parent cannot advance the child pipe by themselves. waitPaintChanges therefore waits on the common Wake and the child read fd together and runs the existing child input drain before and after waiting, with a limit of 4096 bytes. Keep actual input in existing queues. At EOF, terminate the window lifetime and stop monitoring that fd. The caller repeats the query even on timeout or cancellation.
- Tk, Linux with x11=false, graphics=false, and other non-native paths have no paint registration support. A timer cannot substitute for paint completion.

Extra-fd waits on POSIX leave the pipe unread and return only a notification reason. If the common Wake is simultaneously ready, perform a bounded read, set pending=false, then recheck the generation. Exclude auto-reset events other than the common Wake. For an injected runtime created by Runtime.initWith, reject extra-fd waits with HostFailed. The injector must provide its own multiplexer.

## 4. Normal path changes and reasons for editing existing files

This work leaves per-instruction cancellation checks, VM State layout, Forth word execution entry points, and worker execution unchanged. Changes to normal host paths follow.

1. Connect and disconnect the notification target at Runtime startup and shutdown to let backends borrow the existing common Wake safely.
2. Add brief Source synchronization on native SHOW, window creation and destruction, and paint completion. This retains state and separates the paint lock from registration queries.
3. Add common notifications for relevant Windows input messages, X11 input, window state and character queues, and macOS child responses. Notifications can coalesce. Windows also notifies on changes to focus or the IME context, on releaseButtons from WM_CAPTURE_CHANGED, and on Shift release through timer 0x5343. Notify for releaseButtons only when a button is actually released, and for Shift only when it was held. Replace unconditional WM_MOUSEMOVE notification with notification from mouseMoved only on changes to coordinates, buttons, or unread state. X11 also replaces a deferred notification on every event with notifications at state publication points. A transition of mouse dirty from false to true is newly observable by existing input APIs and triggers notification.
4. Existing POSIX Wake.waitWithClock delegates to the internal operation with an extra fd. Existing callers use extra fd=-1, so poll ignores the invalid second array element. Before review, returning notified immediately after read broke cancellation priority. Now read, clear pending, recheck generation, then return to the loop head and check cancellation, generation, and deadline in order. Check cancellation immediately before notified both when only the extra fd is ready and when the extra fd and a stale Wake signal are ready together. Keep the existing 20 ms upper bound. Windows still waits only on the common Wake.
5. macOS child input EOF now marks gone in the existing window_size as well as Source. This prevents new registrations for a closed window and repeated wakeups from the EOF pipe.
6. Zig 0.17.1 zig fmt normalized enum conversions such as Linux fit_mode and macOS parent_fit to @fromBackingInt/@backingInt. These syntax changes satisfy fmt --check on the affected files.

This work made no comparisons of code generation, execution speed, or memory cost. The normal-path changes above are reported for individual user assessment.

## 5. Tests and results

Run in Windows PowerShell with Zig 0.17.1. The table shows results after review fixes. Caches and temporary storage were confined to the worktree. Initial attempts encountered AccessDenied during cache creation and rejection of --global-cache-dir by the build runner, prompting a switch to environment variables. A missing fixed path `.zig-cache` in existing tests then caused 15 file-related failures. Setting cache and temporary directories through environment variables and creating `.zig-cache` resolved them. Existing tests remain unchanged.

| Check | Result |
|---|---|
| `zig build test` | Passed (exit code 0). Rerun after review fixes. |
| `zig build test -Ddebug=false` | Passed (exit code 0). Rerun after review fixes. |
| Optional real-window test on Windows | Passed with FORTHZ_PAINT_SMOKE=1. Displayed a 2×2 image, received paint completion through registration, observed released on close, and verified that the old registration stayed released after reopening. |
| New unit tests without real windows | Passed on Windows. Windows skips the POSIX-only pipe test. |
| `zig build -Dtarget=aarch64-macos` | Passed. macOS execution and actual display were checked later. |
| `zig build host-check runtime-check -Dtarget=aarch64-macos` | Test executables cross-compiled successfully. Execution on macOS was checked later. |
| `zig build host-check runtime-check -Dtarget=x86_64-linux` | Test executables including POSIX wait and X11 host tests cross-compiled successfully. Linux execution was checked later. |
| `zig build -Dtarget=x86_64-linux` | Successfully cross-built the Linux executable with X11 enabled. |
| `zig build -Dgraphics=false -Dextension=false -Daudio=false` | Passed (exit code 0). Rechecked after review fixes. |
| `zig fmt --check` on 10 modified Zig files | Passed |
| `git diff --check` | Passed |
| WSL Linux real-window and POSIX wait tests | WSL checks omitted by user decision on 2027-01-01. The tests passed on Linux hardware on 2027-01-01 (tque 4684, below). The earlier access denial was as reported by the user. No retry was made here. |

Additional tests check the timeout result of waitPaintChanges. POSIX-only tests distinguish readiness of the extra fd alone, simultaneous readiness with Wake, and a cancellation request plus notification after the initial cancellation check through an injected clock callback. They also check cancellation priority in the existing waitWithClock path without an extra fd and verify the child pipe remains unread. Notification failure persists after unbind and a failed rebind but clears on rebinding to a working Wake. Generation exhaustion persists even after rebinding.

An initial test of additional display choices failed because the fake Writer lacked window_fn and DISPLAY-WINDOW was rejected. Setting the test's Output.has_window=true fixed the rerun. Production code needed no workaround.

Cached portions of existing tests are excluded from any independent test total. No speed or timing measurements were added. The 5-second deadline in the new tests prevents hangs and plays no role in performance acceptance.

## 6. Reproduction and outstanding checks

Run the following in PowerShell from the repository root to test a real window on Windows.

```powershell
New-Item -ItemType Directory -Force .zig-cache, .cache-1370 | Out-Null
$env:ZIG_GLOBAL_CACHE_DIR = "$PWD\.cache-1370\global"
$env:ZIG_LOCAL_CACHE_DIR = "$PWD\.cache-1370\local"
$env:TEMP = "$PWD\.cache-1370"
$env:TMP = $env:TEMP
$env:FORTHZ_PAINT_SMOKE = '1'
zig build test
Remove-Item Env:FORTHZ_PAINT_SMOKE
zig build test -Ddebug=false
```

The optional test is named `native paint registration real window smoke (opt in)`. A small window opens, closes, reopens, and closes at the end. No manual input is needed. Without the flag the test is skipped.

For WSL Linux, enter the worktree in a session with X11/XWayland and DISPLAY available. Verify Zig 0.17.1 for Linux, then run the following. The user chose to omit WSL execution on 2027-01-01. The same tests ran on Linux hardware on 2027-01-01 (tque 4684, Ubuntu 26.04.1, GNOME Wayland session, XWayland, `7d167e8`). All 3 exited with code 0 and 0 failures. Pass/skip counts were 194/23 for `runtime-test`, 1832/115 for `FORTHZ_PAINT_SMOKE=1`, and 1749/198 for `-Ddebug=false`. The optional real-window, POSIX cancellation priority, and nonconsuming fd tests all ran and passed.

```sh
mkdir -p .zig-cache .cache-1370/wsl
export ZIG_GLOBAL_CACHE_DIR="$PWD/.cache-1370/wsl/global"
export ZIG_LOCAL_CACHE_DIR="$PWD/.cache-1370/wsl/local"
export TMPDIR="$PWD/.cache-1370/wsl"
# POSIX cancellation priority (no extra fd, extra fd alone, both ready), nonconsuming fd, and X11 host tests
zig build runtime-test
FORTHZ_PAINT_SMOKE=1 zig build test
zig build test -Ddebug=false
```

Linux also runs the additional POSIX pipe tests. Separate real-backend integration checks are needed for pending while minimized, input wakeups, nonconsuming input queues, simultaneous readiness of multiple targets, concurrent deregistration and callbacks, and recovery from notification failures. The review on 2027-01-01 established that `WINDOW-PAINT-WAIT` while minimized had been tested on a real window. Five kinds of simultaneous readiness including real windows passed on 3 operating systems on 2027-01-01 (tque 4687). No record was found of concurrent deregistration and callback testing. Notification failure recovery has only unit coverage. Unit tests confirmed the rebind recovery conditions themselves. Tests on Mac hardware were pending here and completed later. Cross-builds alone cannot establish operation of the PAINTED protocol and OS waits on hardware. The optional real-window test explicitly skips macOS.

To integrate with 1369, use `registerPaint(state, index, target)` for registration and `probePaint(state, registration)` for queries on each pass. Avoid bypassing the display checks through direct low-level Source.register/probe calls. The owning host thread handles display changes and calls paintCapable or probePaint afterward to reflect deselection. A switch away and back can escape detection if never reflected between changes. Refresh at the display-change receipt boundary in 1369 as well. The ordinary Forth instruction loop has no additional monitoring. After a notification failure, the 1369 side receives it, synchronizes the end of references to the previous target, rebinds to a working Wake, then observes and reprobes all targets. Automatic failure retries and rebuilding Runtime are outside this implementation's scope.

Work from 1369 onward must check prevalidation of all targets, bounded capacity, probing every target, the ready set, the common Wake's single consumer, fixed absolute deadlines, and integration of macOS extra-fd waits in the polling loop. Combined WAIT and the complete task scheduler need more than this implementation alone.

## 7. User decisions

No settled condition such as D08 requires reconsideration. Final adoption and publication, public words, stack effects, and error values remain deferred. Section 4 lists changes to normal host paths for consideration. At this stage, macOS and WSL hardware checks and subsequent common registration integration tests remained open. Performance acceptance was outside this assessment.

No commits, branches, tags, pushes, tque edits, or changes outside the worktree were made.

## 8. Final Git status and handoff

The final `git status --short` output follows. It includes preexisting changes outside 1370. This task covers only the 11 files in section 2.

```text
 M docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md
 M docs/design/CORE_EXTENSION_DETAILED_DESIGN.md
 M docs/plans/CORE_EXTENSION_PLAN.md
 M docs/reviews/CORE_EXTENSION_WORKER_STATE_AUDIT.md
 M docs/README.ja.md
 M docs/README.md
 M docs/plans/TASK_CONTROL_PLAN.md
 M docs/validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md
 M src/core/defs.zig
 M src/core/dictionary_image.zig
 M src/core/error_reporting.zig
 M src/core/exception_registry.zig
 M src/core/image_append.zig
 M src/core/image_restore.zig
 M src/core/words_system.zig
 M src/forth.zig
 M src/forth_test.zig
 M src/host_runtime.zig
 M src/host_wake.zig
 M src/host_window.zig
 M src/host_window_linux.zig
 M src/host_window_macos.zig
 M src/main.zig
 M src/runtime_test.zig
?? docs/validation/TASK_CONTROL_ACCEPTANCE.md
?? docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md
?? docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md
?? docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md
?? docs/validation/TASK_CONTROL_CONFIG_MATRIX.md
?? docs/plans/TASK_CONTROL_DETAILED_PLAN.md
?? docs/development/TASK_CONTROL_IMPL_1359.md
?? docs/development/TASK_CONTROL_IMPL_1360.md
?? docs/development/TASK_CONTROL_IMPL_1361.md
?? docs/development/TASK_CONTROL_IMPL_1370.md
?? docs/development/TASK_CONTROL_IMPL_1384.md
?? docs/design/TASK_CONTROL_METHOD_COMPARISON.md
?? docs/design/TASK_CONTROL_METHOD_DECISION.md
?? docs/development/TASK_CONTROL_PROTO_1352.md
?? docs/development/TASK_CONTROL_PROTO_1353.md
?? docs/development/TASK_CONTROL_PROTO_1354.md
?? docs/development/TASK_CONTROL_PROTO_1355.md
?? docs/development/TASK_CONTROL_PROTO_1356.md
?? docs/spec/TASK_CONTROL_STATE_MACHINE.md
?? docs/manual/TASK_CONTROL_USAGE_CONDITIONS.md
?? docs/design/TASK_CONTROL_WAIT_REGISTRATION.md
?? src/core/task_context.zig
?? src/core/task_paint.zig
?? src/core/task_permissions.zig
?? src/core/task_policy.zig
?? src/core/task_snapshot.zig
?? src/core/task_transfer.zig
?? src/host_paint.zig
?? src/tests/task_control_1384_test.zig
?? src/tests/task_control_w1_test.zig
?? src/tests/task_paint_test.zig
?? src/tests/task_permissions_test.zig
?? src/tests/task_snapshot_test.zig
?? src/tests/task_transfer_test.zig
```

The patch limited to 1370 was saved at `.cache-1370/task-1370.patch`. It excludes files already modified at the start. `git apply --reverse --check .cache-1370/task-1370.patch` confirmed agreement with the current work. Actual application to the main tree and integration with other tasks were pending at this stage and completed later. Retrieve the untracked patch before clearing its cache directory.
