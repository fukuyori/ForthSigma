# Native window study (Windows, macOS and Linux)

English · [日本語](NATIVE_WINDOW_STUDY.ja.md) · [Index](README.md)

Written 2026-11-14. **Exploratory document. No implementation selected at drafting.** Using the existing Windows design as a baseline, this study examines approaches and costs for presenting `SHOW` images in Sigma's own window on macOS and Linux. Sections 3–8 focus on macOS, section 9 considers Linux and section 10 proposes a common Forth interface across all three systems.

- Incorporates Claude Code repository review and further review using Apple documentation and public source. Section 5.1 records retrieval limits and pending checks. Prototyping and hardware tests took place later.
- File names identify code findings. “Pending” marks outstanding checks. Estimates and hypotheses are labeled.
- All size and workload estimates are tentative. Before implementation, run small experiments from [section 6](#6-preliminary-checks).
- This study makes no decisions. See [section 7](#7-decisions-needed) for open choices. Record outcomes in [Decisions](DECISIONS.md).

## 1. Current state

| Item | Current state | Evidence |
|---|---|---|
| Sigma window | Windows only. `available` is `builtin.os.tag == .windows` | `src/host_window.zig` |
| Host interface | Three operations. `show` presents pixels, width, height, color mode and display dimensions. `poll` returns the next key or mouse change. `close` closes before exit | `src/host_window.zig` |
| Windows implementation | A dedicated window thread handles messages. `SHOW` copies pixels under lock and requests repainting | `src/host_window.zig` |
| Core integration | Set `window_fn` to `host_window.show`. When terminal input is absent, `INKEY` and `MOUSE` read `host_window.poll`. Call `host_window.close` at shutdown | `src/main.zig` |
| Linux `SHOW` | Local X11/XWayland enabled by default. Automatic order native → Tk → terminal. `-Dx11=false` excludes native | `src/graphics/graphics.fs`, `src/host_window.zig`, [Linux validation](../validation/LINUX_NATIVE_VALIDATION.md) |
| macOS `SHOW` | Tk window if the desktop can start `wish`, otherwise terminal | `docs/manual/GRAPHICS_MODES.ja.md` |
| Tk limitations | Every `SHOW` sends a complete PNG. Integer scaling only. Requires separate Tcl/Tk installation (system `wish` 8.5 fails to launch on recent macOS) | `docs/manual/GRAPHICS_AND_SOUND.ja.md` |
| Existing macOS framework use | Audio loads AudioToolbox at runtime via `std.DynLib.open` and resolves functions by name. Builds require no macOS SDK | `src/host_audio.zig` |

## 2. Goals

Start with a concrete macOS design and extend to Linux in section 9. Linux should also display through existing words without requiring Tcl/Tk. X11 and Wayland coverage remains open at this point.

- Display a window on macOS without Tcl/Tk.
- Reduce `SHOW` overhead by passing raw pixels without PNG encoding (hypothesis).
- Allow fractional scaling to the largest aspect-preserving size as on Windows.
- Retain `TCL` words and `DISPLAY-TK`. Programs using Tk widgets (`examples/calculator.fs` and `examples/graphs-tk.fs`) should continue unchanged.

## 3. Existing design and the main thread

### 3.1 Decisions and interfaces to preserve

Use current code and the graphics design policy and G3 in [Decisions](DECISIONS.md) as the baseline.

| Requirement | Rationale and approach |
|---|---|
| Keep OS-specific work in the host | Use `src/core/host_interface.zig` interfaces `window_fn` and `InputEvent`. Keep AppKit and communication outside the core. Retain platform independence checks via `src/freestanding_check.zig` |
| Zig drawing infrastructure and Forth shapes | Preserve the decision against new C graphics libraries. Check how an Objective-C bridge fits that policy before adding one |
| Existing Forth library selects output | Keep the public words in `src/graphics/graphics.fs` including `SHOW`, `DISPLAY-WINDOW` and `DISPLAY-TK`. Decide separately whether automatic selection and `GFX-WINDOW?` checks need changes (4.1). `FRAME` waits and calls `SHOW`. Avoid embedding macOS event processing in it |
| Image transfer | `window_fn` receives top-down rows of 32-bit `0xAARRGGBB` and display dimensions. Match existing color conversion, aspect ratio, black borders and image coordinate conversion |
| Terminal focus | Windows preserves focus on display. Test macOS for continued terminal input and window keys after a click. Decision 2026-11-17 allows macOS to come forward and take keys only on first display (10.13, additional check #922) |
| Exclude OS resources from dictionaries | Host owns windows, children, pipes and framework references. Recreate at runtime even for `SAVESYS` executables |
| Reduced builds | Check normal, `-Dgraphics=false`, `-Dfiles=false` and freestanding builds. Since `window_fn` registration, `poll` and `close` are currently unconditional, specify when macOS backend and internal launch are enabled and test internal arguments on disabled builds |
| Shutdown and redisplay | Clean up with `host_window.close()`. Closing the window leaves Forth running. Reopen on next `SHOW` |

SDK-free builds, a single executable and deferred initialization until first display are candidate constraints preserving existing implementation and distribution. Their formal status varies. Keeping `main` independent of `std.Io` is an established binary size decision.

`docs/plans/ASYNC_OVERVIEW.md` remains a proposal. Its centralized input, event queue, nonblocking I/O and child process management overlap this work without being settled here. “Forth runs on the main thread” concerns excluding worker execution and is separate from OS main-thread requirements. Revisit GUI centralization in the main VM when reassessing A. Reconcile future preservation of keys and text with the current bounded Windows queue later. Retain existing input interfaces without introducing a public event API solely for this feature.

The existing staged policy prioritizes image files and terminal output on macOS and investigates direct X11 socket communication on Linux (same design policy in `docs/design/DECISIONS.md`). Section 9 starts from this Linux direction alongside the next macOS candidates. No approach selected here.

### 3.2 Main-thread constraints

Apple assigns event handling and `NSView` creation, destruction and resizing to the main thread. A 2014 document allows creating `NSWindow` on a secondary thread in some cases. Current Swift declarations mark `NSWindow` and `NSView` as `@MainActor`. The older exception's scope remains pending. Centralize AppKit operations on the main thread without relying on it. Swift declarations alone cannot establish Zig runtime constraints. See [NSWindow](https://developer.apple.com/documentation/appkit/nswindow), [NSView](https://developer.apple.com/documentation/appkit/nsview) and [Apple threading guidance](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/Multithreading/ThreadSafetySummary/ThreadSafetySummary.html).

Sigma's Forth interpreter occupies the main thread and blocks while waiting for line input. The Windows dedicated window thread therefore needs adaptation.

The approaches differ in how they address this constraint.

## 4. Implementation options

### A. Run Forth on another thread

Start the macOS Forth interpreter on a separate thread at launch. Reserve the main thread for window handling and let it wait until needed.

- **Benefit**. Moving, resizing and closing remain possible while Forth waits for input or computes, matching Windows usability.
- **Effort**. High. Changes startup and shutdown in `src/main.zig`.
- **Risk**. Regressions in terminal input, Ctrl+C, shutdown and native stack size. Verify thread stack capacity and explicitly request the required size (see CHANGELOG on `CATCH` for a previous deep recursion stack exhaustion fix).
- **Exit paths**. Consider alternatives to nib-dependent `NSApplicationMain`, namely `sharedApplication` and `run`. Apple also says `terminate:` bypasses `main` cleanup. Coordinate terminal restoration, output flushing, child termination and Forth exit for Cmd+Q, Dock quit and logout (5.1).
- **Scope**. All macOS users, including terminal-only sessions, get a changed startup path.

### B. Process events inside words on the main thread

Retain threading and drain pending events in host handlers for `SHOW`, `INKEY`, `MOUSE` and `MS`. Leave `FRAME` unchanged by processing indirectly through its existing `MS` and `SHOW`.

- **Scope**. A prototype limited to `SHOW` and `poll` can focus on host window code. Supporting `MS` or input waits touches other host operations.
- **Effort**. Low.
- **Drawback**. The window freezes without movement or repaint while Forth waits for a line or computes without calling these words. Interactive drawing suffers compared with Windows and Tk. Games invoking `FRAME` every frame should be less affected (hypothesis).
- **Mitigation**. Processing events during line waits limits freezes to long computations but affects terminal input (`src/host_line.zig`, `src/host_input.zig`). Check waived 2026-12-31 by user decision after adopting C.

### C. Put the window in a separate process

A child owns the window. Sigma sends pixels and receives events as for Tk, replacing `wish` with a native program. Launching the same executable with a special argument avoids additional distribution files.

- **Benefit**. Interpreter threading stays unchanged. The child's main thread owns the window and could stay responsive while the parent ignores input if communication never blocks it (pending proof). Use startup and pipe handling in `src/host_process.zig` as a reference. Keep native state separate from its singleton Tcl process state.
- **Implementation size**. Estimate later including pixel and event transport, bounded waits, crash handling and restart.
- **Drawback**. Each `SHOW` sends pixels over a pipe (about 0.6 MB at 480×300). This avoids PNG encoding. Comparative measurements against Tk and A/B are pending. Large images might require shared memory (hypothesis).
- **Subsequently verified**. Cleanup after child crashes, Dock icon behavior and signing and notarization implications.

### Candidate architecture for C (decision pending)

- Parent continues running Forth and manages the child through `show / poll / close`.
- Child owns AppKit and the display image only. Branch to internal mode near the start of `run`, before `forth.State` allocation, terminal detection, resize monitoring and console initialization. Skip normal argument parsing and embedded dictionary loading.
- Pair the dedicated argument with an initial handshake over inherited descriptors to avoid user argument collisions. Check protocol version and consider detecting executable replacement. Verify this route in `SAVESYS` executables too.
- Convert input into existing `InputEvent` records and return them through `host_window.poll()` after terminal input. The parent does not consume them while waiting at a prompt or computing without `INKEY`/`MOUSE`. Continuous terminal input also delays window reads (`src/main.zig`, `inputEvent`). Separate transport reception from Forth consumption.
- Child main thread handles AppKit events. Try receiving images on a secondary thread or run loop source and forwarding display updates to the main thread. Verify SDK-free notification, pixel ownership and autorelease pool lifetime.
- Evaluate `posix_spawn` for launch. Preserve the policy avoiding `std.Io`. Before using standard library launch APIs inspect dependencies and linked code. Inherit only communication descriptors and explicitly required standard streams. Compare `POSIX_SPAWN_CLOEXEC_DEFAULT`, file actions and close-on-exec to prevent cross-inheritance involving Tk, files and `OPEN-PIPE`. Existing Tcl `pipe()` lacks close-on-exec (`src/host_process.zig`).
- Decide child process group, signal defaults and masks. Distinguish terminal Ctrl+C, Ctrl+Z, SIGHUP and parent crashes. Compare macOS `F_SETNOSIGPIPE` with temporarily changing process-wide SIGPIPE behavior before adapting it to a sender thread (5.1).
- Define message types, lengths, size limits, pixel format and protocol version. Handle partial transfers, disconnection and invalid sizes.
- Input transmission must leave the child's main thread free to handle movement, resizing and closure while the parent ignores input. Windows drops newest key presses when 64 are queued, drops oldest mouse button and wheel changes at 64 and retains latest movement. Define coalescing, discard rules and limits including transport.
- Key releases need state tracking. Windows compares current pressed state with state reported to the core. For C specify synchronization and ensure the parent releases reported keys on focus loss, disconnect, child exit or window closure.
- Bound parent sends and initial handshake waits. If timeout maps to `HostFailed`, bound child termination and reaping too. If dropping stale frames decide how to discard partially sent frames.
- On first `SHOW` and reopening, wait with a deadline for confirmation that frameworks loaded and the window exists. Subsequently either send all pixels into the pipe or copy into parent-owned buffers and hand off to a sender such as a dedicated thread. Both must allow Forth to modify original pixels immediately after return.
- Windows waits for creation in `open()` initially and on reopening. Later calls copy all pixels and request repaint, returning errors on failed requests without waiting for drawing completion (`src/host_window.zig`, `show` and `open`).
- Decide whether parent converts colors. Windows keeps one display copy. Specify parent send buffers, child retention and drawing image counts and peak memory relative to that baseline. Define which allocation failures return `MemoryExhausted` and when the old display can survive.

This proposed design still needed prototyping at the time.

### Comparison (architectural estimates)

| | A (separate thread) | B (inside words) | C (separate process) |
|---|---|---|---|
| Window during input wait | Responsive | Frozen | Responsive |
| Changes to `main.zig` | Startup, shutdown, execution thread | If handling input waits | Early dispatch, registration and build conditions (size pending) |
| Main impact | Startup, shutdown, terminal input | Responsiveness and input wait processing | Child management, communication and internal startup |
| Pixel transfer | In-process | In-process | Interprocess (timing pending) |
| Key challenge | Moving Forth execution | Responsiveness during computation and input waits | Stalls, crashes and large images |

### 4.1 Automatic output and saved dictionaries (open)

`GFX-WINDOW?` currently checks only `window_fn != null` (`src/core/words_graphics.zig`). On true, `SHOW` selects native display without catching failure via `CATCH` (`src/graphics/graphics.fs`). Unconditional macOS callback registration alone prevents Tk/terminal fallback when GUI access fails. Current automatic selection also cannot default to Tk while leaving native enabled.

Evaluate separately.

1. Detect GUI availability at startup and omit `window_fn` when unavailable. Existing `__CFBundleIdentifier` is only a clue. This works with old `SHOW` definitions but misses later child failures.
2. Catch native failures only in automatic `SHOW` and try Tk/terminal. This changes the Forth library and leaves old `SHOW` in saved dictionaries unchanged. Separately decide whether to hide explicit `DISPLAY-WINDOW` failures.
3. Change `GFX-WINDOW?` to report runtime availability. Investigate query side effects, initialization costs and compatibility with other systems and saved dictionaries.

Linux faces similar registration and fallback issues. Checking only `DISPLAY`/`WAYLAND_DISPLAY` at startup misses connection failures. Actual connection probes raise startup cost and timeout questions. Preserve Tk/terminal paths on consoles, SSH, WSL and old dictionaries. Decide environment checks, connection tests and automatic `SHOW` failure handling independently.

`(TRY-TK)` changes `(DISPLAY)` to terminal or Tk. Later saves retain the resolved choice, unlike saves in automatic mode. Test dictionaries moved across systems and save/restore after explicit and automatic selection. Clarify the existing statement about choosing local output on another OS for both unresolved automatic values and saved selection results.

## 5. Work common to all options

- **Objective-C calls**. Load and invoke AppKit dynamically from Zig. Create classes and add methods at runtime for keyboard and mouse events. Support arm64 and x86_64 with different structure return conventions. The applicability of the audio technique to AppKit was verified later.
- **Drawing**. Create an image from pixels and scale proportionally against black. Support Retina and `WINDOW-SIZE`. Match Windows color counts for `DISPLAY-COLORS` and `DITHER`.
- **Keyboard**. Map key codes to numbers such as `K-UP` and encode characters as UTF-8 bytes. Track press, release and focus loss for `KEY-HELD?`. Convert Ctrl+C to `USER INTERRUPT !`.
- **Mouse**. Return the image pixel beneath the pointer after scaling. Deliver buttons and wheel to `MOUSE` and `MOUSE-EVENT`.
- **Window management**. Reopen on the next `SHOW` after closure. Display from the command line while preserving terminal focus and accept keys after clicks (behavior without an app bundle subsequently verified).
- **Documentation**. User and graphics mode manuals in English and Japanese, implementation notes, compatibility list, CHANGELOG and decisions.
- **Tests**. Automate key mapping, image fitting, split transfers, malformed sizes, disconnection, child termination and restart. Manually verify display, keys, mouse and closing on hardware. Include existing samples such as `paddle.fs`, `runner.fs`, `hopper.fs`, `shmup.fs`, `klondike.fs` and `graphs.fs`.

Disregard the unsupported earlier estimate of 600–900 lines for adoption. Estimate after prototyping, including communication, crashes and both architectures.

### 5.1 Points from official references

We examined official references and public source on 2026-11-14 and checked them again in a Claude Code review. Distinguish documented behavior from demonstrations in Sigma. Some normal reference pages were inaccessible during further review, so we used Apple's official `tutorials/data/documentation/` JSON. Coverage of `NSWindow`, `NSView` and `NSApplication` was partial. Missing sections may contain additional information. Public source on `main` cannot establish macOS 11 availability. Verify on the minimum OS and both architectures.

- **Objective-C ABI**. Apple's public headers require correct function pointer types and mark `objc_msgSend_stret` unavailable on arm64. Check x86_64 calling conventions per structure against ABI documentation and demonstrate with Zig C calling conventions. Prototype by-value structure arguments and results and `drawRect:` callback registration. [message.h](https://github.com/apple-oss-distributions/objc4/blob/main/runtime/message.h)
- **Dynamic classes**. Public APIs support creating classes and adding methods. SDK-free AppKit display from Sigma awaited demonstration. [objc_allocateClassPair](https://developer.apple.com/documentation/objectivec/objc_allocateclasspair(_:_:_:)), [class_addMethod](https://developer.apple.com/documentation/objectivec/class_addmethod(_:_:_:_:))
- **Startup and shutdown**. `NSApplicationMain` exits the process at termination. `NSApplicationMain` loads a bundle nib. Even with `sharedApplication` and `run`, documentation for `terminate:` says cleanup in `main` is bypassed. A must coordinate termination notifications with Forth cleanup. C must treat child exit as disconnection and reap it. Return via `stop:` was verified later. [terminate:](https://developer.apple.com/documentation/appkit/nsapplication/terminate(_:)), [NSApplicationMain](https://developer.apple.com/documentation/appkit/nsapplicationmain?language=objc)
- **Dock and input**. `regular` gives normal Dock presence, `accessory` allows activation by click without Dock or menu bar, and `prohibited` prevents windows. Behavior in unbundled Sigma verified later. [ActivationPolicy](https://developer.apple.com/documentation/appkit/nsapplication/activationpolicy-swift.enum)
- **Activation**. From macOS 14 activation is a request without guaranteed success. Its release notes advise against deprecated `activate(ignoringOtherApps:)`. Review found inconsistent availability dates in the individual reference, so the precise deprecation version remains open. Existing policy separately avoids activation on every `SHOW`. Deployment scripts default to macOS 11.0 minimum, requiring alternatives to new APIs. [AppKit macOS 14 Release Notes](https://developer.apple.com/documentation/macos-release-notes/appkit-release-notes-for-macos-14)
- **Inactive display**. `orderFrontRegardless()` reportedly fronts an inactive application's window without changing key or main windows. Test terminal focus on first display, updates and resizes. Check click activation and first-click notification separately. [orderFrontRegardless](https://developer.apple.com/documentation/appkit/nswindow/orderfrontregardless())
- **Retina**. View coordinates and backing pixels differ. Conversion APIs exist. Existing documentation defines `WINDOW-SIZE` in pixels, so point units need justification. Decide units, monitor transitions, fractional interpolation and inverse pointer mapping. Use appropriate size and point conversions instead of simply multiplying by `backingScaleFactor`. Test odd physical pixel sizes. [backingScaleFactor](https://developer.apple.com/documentation/appkit/nswindow/backingscalefactor), [convertToBacking](https://developer.apple.com/documentation/appkit/nsview/converttobacking(_:)-4ra9y)
- **Drawing area**. macOS 14 release notes describe SDK-dependent defaults for `clipsToBounds` and dirty rectangles extending outside the view. Base black margins on `bounds` and clip explicitly. Later check on 2026-12-31 found SDK 27.0.0 in `LC_BUILD_VERSION` for both Zig 0.17.1 alone and SDK-built distribution pkg executables. Both take macOS 14 or later defaults.
- **Text input**. Distinguish UTF-8 conversion from IME input. Document game key support and committed IME strings separately. `NSTextInputClient` includes range and candidate position methods requiring structures. Receipt of committed text without the protocol was checked later. Examine compatibility with Windows `WM_CHAR` UTF-8 input. [interpretKeyEvents](https://developer.apple.com/documentation/appkit/nsresponder/interpretkeyevents(_:)), [NSTextInputContext](https://developer.apple.com/documentation/appkit/nstextinputcontext)
- **Scrolling**. `NSEvent` provides precise deltas. Distinguish these from line deltas and define trackpad conversion to integer Sigma wheel events. Windows accumulates fractions at 120 per step. Choose a macOS-specific rule. Momentum and direction verified later. [NSEvent](https://developer.apple.com/documentation/AppKit/NSEvent)
- **Descriptors and signals**. Apple `posix_spawn` documentation describes inheritance of descriptors lacking close-on-exec, ignored signals and signal masks. Public xnu manuals list `POSIX_SPAWN_CLOEXEC_DEFAULT`, `SETPGROUP`, `SETSIGDEF` and `SETSIGMASK`. In `fcntl`, `F_SETNOSIGPIPE` suppresses SIGPIPE per descriptor. Test minimum OS availability, file actions and descriptor collisions. [posix_spawn](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/posix_spawn.2.html), [setflags](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/man/man3/posix_spawnattr_setflags.3), [file actions](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/man/man3/posix_spawn_file_actions_addclose.3), [fcntl](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/man/man2/fcntl.2)
- **Signing and notarization**. Command-line binaries also require Hardened Runtime. Existing `scripts/sign-and-notarize-macos.sh` uses `--options runtime`. Library validation permits Apple-signed libraries. These references do not establish whether dynamic AppKit loading and class creation require additional entitlements. SDK requirements for SDK-free binaries and signatures after `SAVESYS` append were open then. Later distribution builds used an SDK and passed notarization. `SAVESYS` output retains its original ad-hoc signature and cannot use Developer ID signing. See the `SAVESYS` signing record here. Standalone binaries cannot be stapled. Existing procedures staple the pkg. [Library Validation](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.cs.disable-library-validation), [Customizing notarization](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow), [Notarizing macOS software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

## 6. Preliminary checks

Use small prototypes before choosing implementation. Evaluate C first by running items 1–3 in a display-only child of the CLI using the same executable. Distinguish experiments loading AppKit in the CLI itself. These are proposed acceptance criteria.

| Test | Proposed pass condition | If missed |
|---|---|---|
| 1. SDK-free AppKit and ABI | Display and exit on arm64 and x86_64 with correct structure arguments, returns and method registration | Investigate ABI and dependencies, reconsider SDK constraints or invocation |
| 2. Terminal coexistence | Preserve terminal focus through first display, updates and resizing. Accept keys after click. Check Dock policy and first click | Revisit policy and APIs. A/B success cannot validate C |
| 3. Pixels and coordinates | At 2× for 480×300, on Retina and ordinary displays, across displays and at odd pixel dimensions, match aspect, margins, interpolation, color and mouse coordinates | Settle units and drawing before timing |
| 4. Communication and responsiveness | Confirm creation acknowledgment and version. Child moves, resizes and closes even without parent reads. No deadlock during continuous transmission or input bursts | Revisit queues, receivers and synchronization. Change transport if needed |
| 5. Crashes and resources | Detect stalled or exiting child during transmission within deadline and restart on next display. Release keys on disconnect. Leave no child after normal or abnormal parent exit. Prevent pipe inheritance in either Tk startup order | Fix descriptors, signals and reaping. Test terminal Ctrl+C, Ctrl+Z and SIGHUP |
| 6. Memory and performance | Limit copies and memory given 1 GiB image cap. Check allocation errors and old display retention. Compare acceptance time, drawing delay, CPU, memory, input latency and 30fps size against equivalent Tk | Compare shared memory and alternatives, then choose targets and scope from measurements |
| 7. Builds and existing paths | Check `zig build test`, normal, graphics disabled, files disabled, freestanding, terminal input, Ctrl+C, `SYSTEM` and `SAVESYS`. Handle internal arguments as specified without graphics | Fix boundaries and early dispatch. For A also check deep recursion, stack and AppKit termination |
| 8. Display and dictionaries | Apply 4.1 decisions to missing GUI including SSH, child launch failure, explicit and automatic selection, dictionaries saved after selection and legacy dictionaries | Reconsider `window_fn` registration and Forth library migration |
| 9. Signing and notarization | Test framework loading, class creation and internal launch in signed binaries. Check `SAVESYS` signatures and test child launch separately | Investigate signatures, SDK data and distribution constraints. Require evidence before entitlement exceptions |

Record numeric timeouts, performance goals and queue limits before prototyping. Packaging falls outside this study. Handle any distribution checks separately.

## 7. Decisions needed

- **Approach**. Choose A, B or C. Section 6 results may change these initial views.
  - Evaluate C first because it best preserves Forth execution and host boundaries. Adoption remains open.
  - B suits drawing prototypes but falls short during input waits and calculations. Reassess A if startup and execution thread changes are acceptable.
- **Default output**. Decide whether macOS `SHOW` should default to native instead of Tk. Registering `window_fn` currently changes both `GFX-WINDOW?` and automatic `SHOW`. Coordinate with registration, selection and failure handling in 4.1.
- **Compatibility**. Decide `GFX-WINDOW?` without GUI, automatic versus explicit `DISPLAY-WINDOW` failures, `WINDOW-SIZE` units, IME and scrolling coverage, and success points for initial and subsequent `SHOW`. Document migration or compatibility limits for old `SHOW` and `(DISPLAY)` values in saved dictionaries.
- **Linux**. Decide X11, XWayland and Wayland scope, execution model and verification order in section 9. Start with the existing direct X11 investigation. Implementation remains open.
- **Sequence**. Decide how much of section 6 to prototype first.

## 8. Runtime costs

- **Display**. A and B pass pixels within one process, likely cheaper than Tk sending PNG over a pipe. C pipes raw pixels. These are estimates pending measurement.
- **When unused**. Deferring framework loading until first `SHOW` should preserve terminal-only startup and memory use (hypothesis). Check A's changed startup separately.
- **Executable size**. Runtime loading avoids bundling frameworks. Additional code and metadata size remain to measure.

### 8.1 Pixel traffic for C

Calculated for 32-bit pixels alone. MB means 1,000,000 bytes. These are theoretical rates.

| Image | Per frame | 30fps |
|---|---:|---:|
| 480×300 | 0.576 MB | 17.28 MB/s |
| 1920×1080 | 8.2944 MB | 248.832 MB/s |

Excludes protocol overhead, color conversion, copies, rendering and receiving input. Measure before deciding on shared memory.

### 8.2 Reconciling terminology

`docs/design/DECISIONS.md` says “RGBA8888” while current `src/core/host_interface.zig` says `0xAARRGGBB`. Specify integer meaning, memory byte order and alpha use in the protocol and reconcile existing descriptions. Compare with Windows using varying alpha values too.

Official public source served as reference for behavior. Check individual licenses before incorporating any code.


## 9. Shared requirements and Linux options

**Progress on 2026-11-18.** Implemented experimental direct X11/XWayland communication with a dedicated thread and XIM. Completed several Claude Code reviews and regression checks, including physical IME and a common five-second automatic discovery deadline. Accepted documented physical interactions and independent server tests. Changed default to `-Dx11=true`. Mixed DPI and physical ARM hardware remained outside coverage. The following records the original study. See [Linux validation](../validation/LINUX_NATIVE_VALIDATION.md) for implementation and outstanding acceptance items.

Added 2026-11-14. Study Linux windows using the same public words as Windows and macOS. Implementation, hardware verification and timing followed later. The sequence and architecture below were proposals.

### 9.1 Shared interfaces

Use public `SHOW`, `DISPLAY-WINDOW`, `WINDOW-SIZE`, `INKEY`, `KEY-HELD?`, `MOUSE` and `MOUSE-EVENT` and host interfaces `window_fn`/`InputEvent` as the baseline. Each OS may choose its own thread or process model.

| Environment | Display method or candidate | Role in study |
|---|---|---|
| Windows | Win32 dedicated thread | Retain as behavioral baseline |
| macOS | AppKit, candidate C display-only child | Evaluate C first, selection pending |
| Linux X11 | Direct X11 communication in Zig | Start from existing investigation policy |
| Linux Wayland with XWayland | Connect to XWayland via same X11 backend | Validate compatibility route separately |
| Linux Wayland only | Direct Wayland communication | Potential later investigation independent of X11 |

Proposed shared verification conditions follow. Section 10 details contracts and open decisions. Treat Linux focus as an environment-specific goal.

- Define success and failure for initial creation, subsequent image acceptance and disconnect detection. Allow modification of source pixels when `SHOW` returns.
- Keep moving, resizing, closing and repainting possible during Forth input waits and computation.
- Aim to preserve terminal focus during first display, updates and resizing, accepting keys after click. X11 window managers influence focus. Record requests and results per environment without imposing a universal client guarantee. Keep key reception enabled. Investigate ICCCM input models and EWMH mechanisms (EWMH unavailable in this review). [ICCCM](https://xorg.freedesktop.org/archive/current/doc/xorg-docs/icccm/icccm.html)
- Closing leaves Forth running. Reopen on next `SHOW`. Release held keys on focus loss and disconnect.
- Match pixel semantics, color conversion, interpolation, aspect and margins. Specify the relationship between physical pixels and logical coordinates for `WINDOW-SIZE`.
- Coordinate automatic output, explicit `DISPLAY-WINDOW`, missing GUI and saved dictionaries with 4.1.
- Exclude OS resources from dictionaries. Preserve `SAVESYS`, reduced graphics/files builds and freestanding boundaries.

### 9.2 Existing Linux policy and X11

“G3 Linux X11 investigation (#368)” in `docs/design/DECISIONS.md` considers direct X11 over sockets without libX11 or libxcb. Static musl distribution policy appears under “S5 Linux output layer” in `docs/design/DECISIONS.md`. `.github/workflows/release.yml` specifies x86_64, arm32 and arm64 musl targets. `src/host_gamepad.zig` disables dynamic loading because static musl cannot resolve required shared libraries. Target names alone cannot verify static linking. Design recommendation. Evaluate direct X11 first to preserve distribution without new required shared libraries.

Official X11 defines pixel formats, byte order, visual color information and request length limits at connection time. Convert according to server data without assuming 24-bit color occupies 32 bits. [X.Org X11 protocol](https://xorg.freedesktop.org/releases/current/doc/xproto/x11protocol.html)

Main investigation and prototype items follow.

- Parse `DISPLAY`, choose connection and credentials, handle `XAUTHORITY`, failures and timeouts. Exclude credential values from logs. Investigate connections without explicit credentials. `.Xauthority` file format and entry selection verified later. [Xsecurity](https://xorg.freedesktop.org/archive/current/doc/man/man7/Xsecurity.7.xhtml)
- Separate Unix domain, TCP for host-qualified `DISPLAY` and SSH forwarding. MIT-MAGIC-COOKIE-1 travels unencrypted during connection. Document allowed destinations if TCP is added. An initial local Unix-only prototype excludes SSH forwarding. User waived OpenSSH details on 2026-12-31 when excluding forwarding. [X](https://xorg.freedesktop.org/archive/current/doc/man/man7/X.7.xhtml)
- Create windows and drawing resources, repaint on `Expose`, resize and close through `WM_PROTOCOLS`/`WM_DELETE_WINDOW`.
- Split `PutImage` requests, considering row padding, depth and maximum request sizes. Core guarantees at least 16384 bytes per whole request. A 16384-pixel-wide 32-bit image needs 65536 bytes per row. Compare horizontal splitting with BIG-REQUESTS and include headers within limits. Read events and replies during sends to prevent deadlock. [X11 protocol](https://xorg.freedesktop.org/releases/current/doc/xproto/x11protocol.html), [BIG-REQUESTS](https://xorg.freedesktop.org/archive/current/doc/bigreqsproto/bigreq.html)
- Determine where scaling occurs. `PutImage` lacks a scale parameter. Compare client conversion at display size against extensions (client conversion without RENDER was later selected). Test interpolation, resize buffers and extra copies. Client-side scaling makes traffic depend on display area, invalidating section 8.1 source-image estimates for X11.
- Check layouts, modifiers, press/release, repeat and focus loss. Avoid mapping physical codes to fixed characters. Input methods including Japanese IME and avoiding dependencies were checked later. Investigate keysym to Unicode coverage, table size and licensing. Ensure `KEY-HELD?` stays held through repeats. Further review confirmed XKB default release/press pairs and optional DetectableAutorepeat. Consider requesting detectable repeat and recognizing pairs to suppress false releases otherwise. [XKB protocol](https://xorg.freedesktop.org/archive/current/doc/kbproto/xkbproto.html). Evaluate XIM separately from core. [XIM protocol](https://xorg.freedesktop.org/releases/current/doc/libX11/XIM/xim.html)
- Check mouse, wheel, window manager focus, DPI and scaling. Verify high-DPI XWayland on hardware.
- Bound stalled reads and writes, handle X server shutdown or disconnection and clean up at exit. Connection failure must leave Forth alive.
- Suppress SIGPIPE on disconnected writes. Prevent socket inheritance by `wish`, `SYSTEM` and others using close-on-exec. Avoid reusing process-wide temporary signal changes in sender threads. Check Linux `MSG_NOSIGNAL` and alternatives against official references (later verified). Test disconnect and cleanup with Tk started before and after.

Proposed Linux architecture. Evaluate a dedicated host thread owning connection, drawing and input. Keep the Forth thread unchanged and avoid macOS C parent-child transport. A dedicated thread alone cannot prevent stalls. Bound X server waits and queues. Share public behavior and host interfaces with macOS while leaving IPC optional.

### 9.3 XWayland versus direct Wayland

XWayland is an X11 server running as a Wayland client. Label this reuse of the X11 backend as compatibility support. Native Wayland is separate. Some Wayland environments lack XWayland. [Wayland X11 application support](https://wayland.freedesktop.org/docs/book/Xwayland.html)

Official Wayland documentation defines an asynchronous object protocol over Unix domain sockets, interface version negotiation and descriptor passing through ancillary data separate from ordinary messages. [Wayland protocol](https://wayland.freedesktop.org/docs/book/Protocol.html)

Shared memory rendering uses `wl_shm` buffers. Protect buffers while the compositor owns them and reuse after `wl_buffer.release`. [Wayland protocol specification](https://wayland.freedesktop.org/docs/html/apa.html)

Direct Wayland would also need desktop xdg-shell, configure handling and resizing, buffer update notification, keyboard layout and text input, cursors, decorations and scaling. Retrieval of official xdg-shell XML failed. User waived detailed procedures and versions on 2026-12-31 after excluding direct Wayland. `wl_keyboard.keymap` passes an `xkb_v1` keymap via descriptor, requiring a layout and text handling strategy. Implementing without libraries likely requires substantial custom keymap parsing (hypothesis). Full XKB review waived for the same reason. Investigate which side draws decorations and how to move, resize and close without a title bar (decoration specification unavailable). Evaluate libwayland and alternatives against existing restrictions on external C libraries and static distribution. Runtime shared loading is unsuitable as a general static musl solution. Compare static dependencies, licensing and cross-builds with distribution changes.

Design recommendation. Separate direct Wayland into its own study because library-free simultaneous X11 and Wayland support is broad. Defer estimates for implementation size, performance and compositor coverage.

### 9.4 Availability and verification sequence

Use `DISPLAY`, `WAYLAND_DISPLAY` and inherited descriptor `WAYLAND_SOCKET` as clues. Environment variables alone cannot establish successful connection, authentication or window creation. SSH may forward X11, so avoid treating every SSH session as GUI-free. Separate local and forwarded connections. User waived forwarding authentication, transport, performance and scope checks on 2026-12-31 when excluding SSH forwarding.

With `WAYLAND_DISPLAY` unset Wayland can still use the default `wayland-0`. Missing variables alone cannot rule it out. [Wayland protocol](https://wayland.freedesktop.org/docs/book/Protocol.html)

Per-environment Linux criteria and numeric wait, performance and capacity limits remain open. Define environments and scope before prototyping. Separate environment-dependent goals such as focus from mandatory communication and resource handling. Suggested sequence follows.

1. Detail the contract in 9.1 and output and dictionary compatibility in 4.1. Set regression conditions preserving Tk/terminal fallback for console, SSH, WSL and failed connections.
2. Build a minimal direct X11 prototype for authentication, pixel display, input, resizing and closing.
3. Test Forth input waits, long computations, repeated `SHOW`, input bursts, server disconnect, reconnect and memory limits.
4. Repeat under XWayland and record focus, input and high-DPI differences.
5. Check x86_64/arm32/arm64 musl, reduced builds and `SAVESYS`. Current release workflow separates ordinary host tests from musl distribution builds. Verify dedicated threads and windows on each architecture and explicitly mark platforms awaiting tests.
6. Treat Wayland without XWayland separately. Investigate dependencies and protocols before deciding on direct support.

This addendum leaves Linux implementation, method selection and default output open. Check licenses before incorporating official material or code.

### 9.5 Linux addendum review scope

Claude Code review with external access covered relevant X11 setup, PutImage and event sections, Xsecurity, X, ICCCM, XIM, BIG-REQUESTS, Wayland protocol and buffer lifetimes, and XWayland. It did not cover all X11 rules, XKB, MIT-SHM, EWMH, Xauthority format or OpenSSH forwarding. XIM and related items were later checked during implementation. User waived SSH forwarding on 2026-12-31 as out of scope. Official xdg-shell XML was unavailable and subsequent review waived after excluding direct Wayland. Only some Apple references from 5.1 were rechecked.


## 10. Proposed common Forth specification across three operating systems

Added 2026-11-14. This proposal outlines words and requirements for running the same program on Windows, macOS and Linux. User adoption, implementation and three-platform validation were still pending. At the time only Windows had native windows.

### 10.1 Word design and responsibilities

Design assessment. Combining small words by stack effect, defining drawing and `FRAME` in Forth and isolating platform details in the host fits Sigma's design. These graphics words are Sigma extensions without a standard Forth window conformance claim.

- Ordinary drawing and input programs should need neither OS-specific branches nor native handles.
- Proposed requirement. Users call `SHOW` and other words without initializing the OS or running an event loop. Display stays responsive during Forth input waits and calculations. This excludes B if adopted, so coordinate with section 7.
- Core and host communicate through `window_fn` and `input_fn` (returning `InputEvent`). `show / poll / close` are internal host interfaces and CLI cleanup calls `close` directly. Standardize the public Forth words and these responsibilities. Each OS may choose threads, processes and transport.
- Use existing `CATCH`/`THROW` paths for errors. Host failures must leave Forth running.
- Check Windows against the common contract too. Review existing behavior individually and document compatibility effects of changes.

### 10.2 Proposed contracts by word

| Word or feature | Existing basis | Proposal and open decisions |
|---|---|---|
| `SHOW ( -- )` | `graphics.fs`, `words_graphics.zig`, `host_window.zig` | Present to selected output. Confirm creation initially and on reopening. Return on updates when the host (including C's parent send buffer) retains a pixel copy and submits it for display. Child receipt and physical drawing may follow. Allow immediate source modification. Decide notices and deadlines for creation, acceptance and failure |
| `WINDOW-SIZE ( w h -- )` | Each dimension 1–16384 or `0 0`. Windows `0 0` fits within 1600×1200. Manual resize persists until image dimensions or requested values change. Repeating values preserves size | Compare physical pixels with OS logical units in 10.7. Distinguish requested size, actual display area and image rectangle. Derive drawing and inverse mouse transforms from actual area. Standardize `0 0` limits and resize rules. Exact requested area cannot be guaranteed |
| Rendering | Host pixels `0xAARRGGBB`. Windows centers and preserves aspect | Standardize color, alpha, interpolation, rounding and black margins. Compare reference images across OS implementations. Windows without interpolation is a candidate |
| `INKEY ( -- key or -1 )` | UTF-8 bytes, special keys 256–277, Enter 13, Backspace 8, Tab 9, Esc 27 | Retain values. Return `-1` immediately without input. Ctrl+C raises UserInterrupt (`-28`). See 10.4 for layout, repeat, IME and mixed terminal input |
| `KEY-HELD? ( key -- flag )` | `graphics_input.zig` and host input | Track native presses and releases. Clear reported state on focus loss, closure and disconnect. Avoid false repeat releases. Query current state. Use `INKEY` for short presses between reads. Core holds 16 simultaneously. Non-ASCII held state and overflow policy remain open |
| `MOUSE ( -- x y buttons )` | Source pixel coordinates. Left 1, right 2, middle 4 | Match source coordinates across scaling and DPI. Consider returning out-of-range positions using Windows truncating division and ±2^20 bounds. Clamping conflates exterior and edge, so test dragging. Missing position `-1 -1` can overlap outside coordinates, preventing full distinction with existing words |
| `MOUSE-EVENT ( -- x y button kind true or false )` | Kind press 1, release 2, wheel 3. Wheel button up 1, down -1 | Retain numbering and standardize ordering, capacity, coalescing and discard rules. Decide wheel and precise scroll thresholds and momentum handling |
| Close and reopen | Windows `SHOW`/`close` | Keep Forth running after user closure and reopen on next `SHOW`. Distinguish OS termination and disconnect. Define key and mouse states, remaining events, retries, coordinates after leaving and button release on lost focus or capture. Windows retains last position outside. Check button recovery further |
| Errors | Exception numbers in `src/core/defs.zig` | Use HostUnavailable (`-21`), HostFailed (`-265`) and MemoryExhausted (`-257`). Retain errors for invalid size or missing image. Define display and selection after failure |

Standardization here describes goals. Before implementation specify concrete input and output examples, especially coordinates, sizes and event sequences.

### 10.3 Automatic and explicit selection

Proposal. Without specified output, `SHOW` chooses an available destination. Explicit `DISPLAY-WINDOW` returns the existing error when unavailable without silently switching to terminal. Preserve existing uses of `DISPLAY-TK` and `DISPLAY-TERMINAL`.

Decide automatic order alongside 4.1. Distinguish missing native support or GUI (try Tk/terminal) from failures after initialization. Avoid hiding memory exhaustion, invalid input and protocol violations through fallback. Decide which connection, creation and disconnect failures to catch and when selection changes.

`GFX-WINDOW?` currently reports callback presence only, insufficient for this proposal. `DISPLAY-WINDOW` can throw `-21` at selection when unavailable. `SHOW` can separately fail during image generation, creation or update. Define selection and presentation errors separately.

Current `(TRY-TK)` catches every error and sets `(DISPLAY)` to 1 or 3. Preserving state after failure and exposing memory exhaustion require changes. Specify affected words and scope.

Design option. Separate explicit intent from automatic resolution. Consider keeping dictionary `(DISPLAY)` at 0 in automatic mode and storing resolved output in host/runtime state excluded from images. If using `State`, check save, restore and initialization and consistency with existing public word responsibilities.

Old dictionaries already lost the distinction between explicit and automatic selection. Avoid guessing on restore. Old `SHOW` cannot catch native failures. Host registration in 4.1 limits guarantees and cannot cover creation failures. Document known limitations and migration such as rebuilding from source. A possible reset word (tentative `DISPLAY-AUTO ( -- )`) concerns display selection, separate from the public event API excluded in 3.1.

### 10.4 Input equivalence and guarantees

Matching word names alone cannot establish event equivalence. Decide the shared scope for these sequences and states.

- Convert special keys, characters, modifiers, layouts and repeats to Sigma values. Exclude combinations reserved by the OS and withheld from applications.
- Investigate intact multibyte UTF-8 at queue limits, IME committed text and composition. Windows `pushCharacter` called `pushKey` per byte. Both host and core `pushKey` discarded individual bytes when full. Inspection revealed a path for partial characters when capacity ran short (without hardware demonstration then, later fixed for whole characters in `src/host_window.zig` function `pushCharacter`). Proposed contract. Accept or discard each character as a whole at every stage. Preserve or reconstruct boundaries through byte-based `InputEvent`. Consider committed IME text only, discarding whole characters on overflow and excluding composition state. Defer Japanese input equivalence claims until coverage and validation agree across all three systems.
- Distinguish queued key presses, physical pressed state and state already consumed by Forth. Recover releases after overflow.
- Decide key and mouse ordering, terminal/window priority and cross-device order. Continuous terminal input currently starves window reads. Windows `poll` prioritizes key presses, releases, mouse changes and latest position in that order. Consider preserving order within retained presses and within mouse events without strict chronology across them or terminal/window. Overflow may expose a release without a press. Ensure `MOUSE` buttons converge to current state. Separate release events from synchronization.
- When `MOUSE` or similar words refresh input, preserve keys for `INKEY`. Verify capacities, losses and coalescing across both host and core.
- Terminal `KEY-HELD?` assumes a 0.6-second hold after press because no release is reported. Record native, Tk and terminal conformance separately. Fallback does not promise native state tracking.

### 10.5 Platform-dependent behavior

Title bars, decoration, placement, final focus, drawing time, refresh and physical appearance depend on OS, window manager or compositor. Record equivalent requests and observed results per environment. Repeat availability and rate also depend on OS settings. Limit common guarantees to converting received input and avoiding false releases.

Native backends may be absent. For example, X11 alone cannot provide native display on Wayland without XWayland. Accompany “Windows/macOS/Linux support” with backend, verified environments and known limits.

### 10.6 Proposed verification with the same Forth program

Specify stack effects, state changes, post-failure state and input sequences before adoption. Run identical Forth drawing and input checks on each backend including Windows.

| Check | Compare |
|---|---|
| Display and update | Reference images, color count, dither, repeated `SHOW` and retained image integrity after immediate source modification |
| Size and coordinates | Portrait and landscape, odd sizes, integer and fractional scales, black margins, edges, outside and movement between DPI levels |
| Keys and text | Special codes, UTF-8, press/release, repeat, focus loss, IME and near-capacity queues |
| Mouse | Button numbers, brief clicks, dragging, wheel, coalescing and delayed reads |
| Lifecycle | Operations during waits and computation, closure, reopening, disconnect, shutdown and subsequent key and button state |
| Errors and output | Missing image, invalid size, unavailable output, allocation failure, timeout, automatic and explicit selection, retries |
| Distribution and dictionaries | Reduced builds, `SAVESYS`, saved outputs, legacy dictionaries and GUI-free environments |

Automate pure calculations and core contracts with fake hosts in `src/tests/support.zig` injecting input sequences and `-21`/`-265`/`-257` failures. Investigate possible Windows baseline issues including DPI, indefinite waits and UTF-8 loss. `WINDOW-SIZE` is runtime state separate from dictionary variables. Trace restoration to determine whether `SAVESYS` apps must set it again. Combine hardware checks for events, connections, focus and display. A shared Forth program alone cannot prove drawing timing or OS behavior. Classify results as conforming, nonconforming or pending. Keep images, input logs, error numbers and environment.

Adoption, outstanding decisions and implementation including Windows changes fall outside this update.


### 10.7 Key decisions before finalizing the common specification

**Size and DPI**

Searching `src`, `build.zig`, `scripts` and `.github` found no Windows DPI awareness declaration or configuration. External manifests and environment settings were checked later. Microsoft describes bitmap scaling of DPI-unaware apps by default. Hypothesis. Current requests on high-DPI screens may differ from physical pixels and OS scaling may change interpolation. [High DPI Desktop Application Development](https://learn.microsoft.com/en-us/windows/win32/hidpi/high-dpi-desktop-application-development-on-windows)

Options are physical pixels with Windows DPI adjustments or OS logical units. Physical units may change apparent size in existing programs. Logical units may prevent matching integer pixel magnification physically. Check hardware compatibility before adoption. Coordinate with `WINDOW-SIZE` in section 7. Defer three-platform equivalence claims until units are settled.

Separate requested size, actual area and placement rectangle. Consider sharing pure placement and inverse mapping calculations and standardizing interpolation inside the rectangle. Test integer pixel matching separately from fractional sampling. Rounding in `StretchDIBits` was outside this review. Later implementation scales internally and presents at 1:1, using GDI scaling only under memory pressure. Consider ignoring alpha on display independently of alpha rules for image operations.

**Acceptance, waiting and post-failure state**

Windows `open()` waits indefinitely for previous thread termination and creation completion. Common timeouts require Windows changes too. Design exit, cancellation and timeout for paths unable to consume graphics Ctrl+C during `SHOW` waits. Coalesce to the latest accepted image if rendering merely lags. Report unsent frames, disconnect and timeout as failures.

Proposed failure contract. Failed explicit `SHOW` preserves the original Forth image and selection intent for retry. Display rollback is not guaranteed. Windows may show a copied new image even after a repaint request error. Automatic selection handles permitted unavailability internally and updates the resolved destination only after the next output succeeds. Specify state when all candidates fail too.

Candidate classification. Use `-21` for absent backend, missing initial endpoint or initial denial, `-265` for later disconnects, protocol violations and timeouts, `-257` for allocation failure. Automatic fallback catches only `-21`. Use logs and examples to classify authentication refusal and child startup failure. Check each implementation against these candidates.

**Input and compatibility**

Whole-character UTF-8 acceptance requires host and core changes beyond macOS/Linux backends. Decide whether to retain the overlap between out-of-image mouse `-1 -1` and unknown position as a limitation or introduce a state query. Assess need, stack effect and dictionary compatibility for new words separately. Avoid inferring new automatic selection semantics when restoring older dictionaries.

### 10.8 Review scope and remaining checks

Incorporated further Claude Code review and current code comparison. Retrieved Microsoft DPI guidance, `WM_IME_CHAR` and parts of XKB repeat rules. Apple materials were outside this review. An unofficial Wayland xdg-shell viewer report cannot replace official XML verification for section 9. User waived this on 2026-12-31 after excluding direct Wayland.

Remaining checks included Windows size limits, drawing rounding, default IME handling, mouse exit and capture loss, macOS long presses and function keys, Wayland fractional scaling and Tk coordinates and sizes. The unsupported stub in `host_window.zig` has a different arity from `window_fn`. Consider aligning types when adding backends. This review left code unchanged.

### 10.9 Recommended common specification (2026-11-17, tque #909)

Based on current code and this study, the design was adopted on 2026-11-17 and recorded in [Decisions](DECISIONS.md). Implementation and compatibility checks are separate.

| Item | Recommended common contract | Checks before adoption |
|---|---|---|
| `WINDOW-SIZE` and DPI | Use backend raster pixels. Separate requests, actual client area and drawing rectangle. Map pointers back to the original through that rectangle. Standardize `0 0` and manual resizing | Existing Windows virtualizes high-DPI values without awareness. Enabling awareness may change apparent size despite retaining pixel units. Prototype macOS backing pixels and Linux X11 drawable pixels |
| `SHOW` success | Wait for readiness at creation. Return on updates after host copy and successful notification or bounded mailbox acceptance. Actual presentation may follow | Define startup deadlines, failed notifications and asynchronous error reporting. Preserve source on failure without rolling back displayed images |
| Errors and automatic fallback | Separate internal availability before readiness from public API numbers. Later disconnects, protocol errors and failed updates use `-265`, memory exhaustion `-257` | Tk startup currently returns `-265`. Detect initialization stage within automatic selection while preserving public errors. Verify conversion and compatibility in prototypes and implementation |
| Automatic selection and saved dictionaries | Retain automatic intent as dictionary value 0. Keep resolved output and failed candidates outside images. Save explicit choices | Define prerequisites, transitions and old dictionary limitations. Decide placement and compatibility for proposed `DISPLAY-AUTO` upon adoption |
| Text | Preserve special key codes and UTF-8 byte results from `INKEY`. Accept or discard all bytes per committed Unicode scalar without fragments | Preserve ASCII `KEY-HELD?`. Redesign both byte queues and priority Ctrl+C delivery. Determine Tk and terminal scope |
| GUI-FIELD IME | Send only committed text to `INKEY`. Deliver marked text separately for inline display in focused `GUI-FIELD`. Update field only on commitment and align candidate window with caret | Extend Tk inline behavior to native. Trace `setMarkedText` to GUI-FIELD rendering and verify cancellation, empty text, focus loss, caret and candidates |

Apply this contract to native backends. Tk and terminal have separate coverage. Allow OS-specific threads, processes and drawing APIs. Identical raster counts across different DPI displays may appear different physically. Retain prototype and verification items in 10.2–10.7 for implementation.

### 10.10 Detailed recommended contract (tque #909)

This native contract excludes Tk and terminal conformance. Tk has separate interpolation, size and DPI rules. The design below was adopted on 2026-11-17 following Claude Code review. Implementation and hardware verification remained separate. See [DECISIONS.md G3](DECISIONS.md#g3-common-native-window-specification-for-3-operating-systems-909-2026-11-17) for the formal record.

#### Size, DPI, rendering and coordinates

- Positive `WINDOW-SIZE ( w h -- )` values specify **backend raster pixels** for the window client area. Panel elements may differ. Each dimension accepts 1–16384. `0 0` means automatic. A single zero, negative size or excessive value raises existing `NUMBER ERROR` (`-24`) and preserves previous settings. Values live in `State` outside dictionary images.
- Automatic `0 0` fits within 1600×1200 raster pixels. For source `(iw, ih)` use original dimensions if within bounds. Otherwise when `1600 × ih <= 1200 × iw` use `(1600, max(1, floor(ih × 1600 / iw)))`, else `(max(1, floor(iw × 1200 / ih)), 1200)`. Use sufficiently wide integer multiplication. This targets initial client area. Use actual area if OS constraints intervene. Addition 2026-11-18. Reduce each limit of 1600 and 1200 independently if monitor work area excluding taskbar and subtracting frame size is smaller. Keep the original limit where work area is unavailable. All three systems use `src/window_layout.zig` function `autoClientSize` (Windows #1006, macOS and Linux #1013). Explicit positive dimensions bypass work area limits.
- Apply positive requests initially and when source dimensions or requested values change. Preserve manual resize until either changes. Repeating the same `WINDOW-SIZE` leaves it intact. Treat DPI transitions as OS area changes and recalculate using actual dimensions without forcing requested size again.
- Compute the largest aspect-preserving integer rectangle for actual client `(cw, ch)` and image `(iw, ih)`. If `cw × ih <= ch × iw` use `rw=cw, rh=max(1, floor(ih × cw / iw))`, else `rh=ch, rw=max(1, floor(iw × ch / ih))`. Set origin `x0=floor((cw-rw)/2), y0=floor((ch-rh)/2)`, leaving odd extra pixels on right or bottom. Include top and left, exclude bottom and right. Use black margins and ignore alpha for display.
- Output pixel `(dx,dy)` inside the rectangle samples `(floor(dx × iw / rw), floor(dy × ih / rh))`. Use this nearest-neighbor rule for enlargement and reduction independently of OS interpolation. `MOUSE` and `MOUSE-EVENT` return `(floor((x-x0) × iw / rw), floor((y-y0) × ih / rh))`. Preserve negative or beyond-image coordinates outside the rectangle without clamping. Retain the overlap with unknown position `-1 -1` and add no new query.
- Windows uses DPI-aware raster coordinates. macOS converts view coordinates and backing pixels. Linux X11 uses drawable pixels. Physical appearance may vary across displays. Existing Windows code lacked a DPI awareness setting, so high-DPI size may change while units stay pixels. Verify scaling, monitor transitions and odd dimensions on hardware.

#### `SHOW` states, waiting and failure

- Backend states are unselected, preparing, ready and failed. Creation and recreation wait for readiness after window, input and drawing initialization. Allow at most five seconds on a monotonic clock for one entire automatic search and five seconds for initial explicit native creation. Try automatic candidates within the remaining time. Treat expired candidates as unavailable. Close and discard late windows. Bound cleanup and retries after timeout.
- Before readiness treat startup failure, connection or authentication denial, early child exit and handshake timeout as internal `unavailable` for automatic selection. Move to the next candidate. Successful `fork` or child creation alone is insufficient. Require acknowledgment of `wish` execution and Tk initialization or AppKit/X11 display connection. After readiness disconnect, protocol violation, send failure and response timeout return `-265`. Memory exhaustion `-257`, invalid size `-24` and missing image `-271` never trigger fallback. Preserve existing public errors and distinguish phases only in automatic trials. Avoid blanket changes to explicit Tk or `TCL-EVAL` errors.
- Explicit native selection returns `-21` if unsupported or GUI access is known unavailable. Once creation starts, timeout and launch failure return host failure `-265`. Internal automatic `unavailable` advances without public exception. Try terminal after all window candidates are unavailable. Propagate its error on failure.
- Updates copy the whole image into host-owned storage and return after notifying the renderer or entering a bounded latest-image mailbox. Caller may then modify or free the source without waiting for screen or child rendering. Intermediate frames may coalesce. Immediate notification failure returns from that `SHOW` with `-265`. Keep the latest copy and retry notification on next `SHOW`. Record asynchronous transfer failure once and report at next `SHOW` as `-265`. Mark backend failed after reporting. Leave displayed images in place.
- Normal user closure permits recreation on next `SHOW` with the same explicit or resolved output. Crash or disconnect makes current `SHOW` return `-265`. In automatic mode mark the candidate failed on disconnect, protocol violation or asynchronous failure. Explore later candidates on next `SHOW` without hiding the error by switching during the same `SHOW`. Immediate drawing notification failure alone retries the same destination on next `SHOW`. Explicit selection retries the selected destination on next `SHOW` without fallback.
- `SHOW` avoids reading terminal or window keys ahead during creation. Ctrl+C becomes `USER INTERRUPT` (`-28`) when existing input paths read it. Immediate interruption during creation cannot be guaranteed. Waits end by the deadlines above. Prototype signal and OS shutdown coordination per host separately.

#### Automatic selection, explicit selection and dictionaries

- `(DISPLAY)` values are 0 automatic, 1 terminal, 2 native window and 3 Tk. Automatic order native, Tk, terminal. Try native when implemented, registered and GUI clues exist. Try Tk only if `(DESKTOP?)` is true. Final availability depends on initialization response within five seconds. Record each candidate's internal `unavailable` reason.
- While unresolved try in order. Pin first success at runtime without restarting search every `FRAME`/`SHOW`. Cache unavailable candidates for that run. After one automatic backend error `-265`, resume with next candidate on next `SHOW`. Reset candidates on `DISPLAY-AUTO` or new process. After resolving to terminal keep using it despite GUI environment changes until explicit `DISPLAY-AUTO`.
- `DISPLAY-WINDOW`, `DISPLAY-TK` and `DISPLAY-TERMINAL` save explicit intent in the dictionary. Preserve selection on unavailability. `DISPLAY-WINDOW` returns `-21` and `DISPLAY-TK` retains conventional failures. Proposed `DISPLAY-AUTO ( -- )` resets dictionary value to 0 and runtime candidates. Decide placement and visibility in saved dictionaries before adoption.
- Keep `GFX-WINDOW?` as a side-effect-free capability query returning true for registered host functions. Connection and creation may still fail. Even after explicit preflight `SHOW` may fail.
- New dictionaries retain automatic 0 with resolved output and failed candidates in runtime state outside images. `SAVESYS` executables resolve anew at startup. Loader accepts only `SIGIMG45`, `46` and `47`. ABI signatures, memory layout, built-in counts and identities must also match. If a compatible saved dictionary contains older Forth graphics, `REQUIRE-GRAPHICS` considers it loaded and leaves it intact. Its `SHOW` may fail connecting after new backend registration. User waived specific old same-format loading tests 2026-12-31 because changed built-ins reject old images and policy favors source rebuilds. Test old images before promising compatibility or explain rebuilding from source.

#### Key, text and mouse input

- Preserve `INKEY` codes. Return UTF-8 one byte at a time and special keys 256–277. Send only committed IME text to `INKEY`, accepting all UTF-8 bytes per Unicode scalar together. Never duplicate composition text into `INKEY`. Focused `GUI-FIELD` displays marked text inline at the caret, changes edit buffers only on commitment and positions candidates at the same caret. Host and core queues each discard an entire scalar if space is insufficient. Preserve order for multi-character commits. Public `INKEY` still returns individual bytes.
- All input sources (terminal, Tk, native) process committed text by scalar. Existing `InputEvent` uses bytes, requiring a character event or boundary-preserving reconstruction in host and core. Never expose partial bytes before completing a character. Give Ctrl+C separate pending interrupt state immune to ordinary queue overflow. Return `-28` on read.
- `KEY-HELD?` covers single-byte ASCII and special keys only. Exclude IME commits and non-ASCII. When one physical key changes character code, release the previous code before pressing the next. Keep 16 held keys, evicting oldest when full. Release all keys from a source on focus loss, closure or disconnect.
- `MOUSE` resets buttons to 0 on focus loss. On closure or disconnect emit releases, set unknown position `-1 -1` and clear buttons. Preserve press/release order in `MOUSE-EVENT`. Even after overflow ensure `MOUSE` buttons converge to 0 or actual state. Coalesce movement to latest position. Decide precise scrolling separately.

The contract changes Windows high-DPI dimensions, Tk `WINDOW-SIZE` behavior, current `(TRY-TK)` handling of all errors and key byte queues. Legacy images, initialization handshakes, post-timeout cleanup, DPI transitions and queue overflow require implementation and hardware checks.

### 10.11 Claude Code review and revisions (2026-11-17)

Requested static review of 10.9–10.10 and related implementation from Claude Code 2.1.326. Restricted tools to Read/Grep/Glob without builds, tests, edits or Git operations. Incorporated these findings into 10.10.

- Falling back only on `-21` would miss Tk `wish` startup failures currently returning `-265` and prevent automatic desktop selection from reaching terminal. Track pre- and post-readiness internally while preserving public exceptions.
- Classified refusal, exit, stall and timeout between launch and handshake. Distinguished initialization timeouts from established communication failures. Limited searches to five seconds, discarded late windows and bounded retry waits.
- Added transitions for pinning resolved output, caching failed candidates and triggering resolution again. Avoid retrying failed candidates every frame.
- Existing Windows pixel values are virtualized without DPI awareness. Changed terminology to backend raster pixels and documented apparent size changes at high DPI.
- Left old dictionary loadability pending and documented the risk that old `SHOW` may lack new automatic fallback despite successful loading.
- Added Tk precondition `(DESKTOP?)`. Withdrew Ctrl+C read-ahead in `SHOW`. Documented input preservation during waits and maximum interrupt delay.
- Successful `SHOW` updates require copying plus notification or mailbox acceptance. Report asynchronous send failure once at next `SHOW`. Distinguish normal closure and abnormal disconnect.
- Preserve ASCII `KEY-HELD?` behavior, 16-key limit and oldest eviction. Accept whole UTF-8 characters at both queues. Add reliable Ctrl+C delivery and mouse release on closure.
- Excluded Tk from native contract. Retained `DISPLAY-AUTO` as a proposal and corrected error name to `NUMBER ERROR`.

Section 10.12 adds legacy format and ABI checks and handshake candidates. Static review alone cannot establish actual legacy same-format loading, client areas during DPI changes or post-timeout resource cleanup. Carry these to prototypes and hardware checks. Review alone establishes neither user adoption nor completion on all three systems.

### 10.12 Static findings for tque #919–921 (2026-11-17)

Reviewed source and primary references for three tasks and recommended approaches before implementation. Read-only investigation excluded running tests, building and editing.

#### #919 Initial readiness handshake

Ready means the window and input destination are initialized and display event processing can begin. First physical pixels and foreground permission are outside success criteria. For child processes use fixed-header `HELLO(version)`/`READY(version,status)` messages. Parent verifies matching version and success. Early exit, refusal or timeout counts as initialization failure.

| Backend | Proposed readiness evidence | Limits and notes |
|---|---|---|
| Existing Windows thread | After successful `CreateWindowExW`, calling `ShowWindow` and publishing the window handle, signal the existing event. Current code sets `opened` and signals in this order | `CreateWindowEx` processes `WM_NCCREATE`/`WM_CREATE` before returning the handle. Skip waiting for paint. Since the message loop starts after signaling, readiness covers creation and display request only. [Microsoft CreateWindowExW](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-createwindowexw) |
| macOS AppKit child | Initialize `NSApplication`, delegate, window and view. Enter `run()` and use `applicationDidFinishLaunching` to send `READY` to parent | Apple defines this notification after initialization before the first event. Paint and activation may follow. [Apple NSApplication.run](https://developer.apple.com/documentation/appkit/nsapplication/run%28%29) |
| Linux X11 | Connect as with `XOpenDisplay`, set window, event mask and protocol, request mapping and on `MapNotify` send `READY` | `MapNotify` reports transition to mapped. An equivalent of `XSync` confirms processing of earlier requests. Skip waiting for Expose or first paint. [X.Org X11 protocol](https://www.x.org/releases/current/doc/xproto/x11protocol.pdf), [X.Org Xlib XSync](https://www.x.org/releases/X11R7.6/doc/libX11/specs/libX11/libX11.html) |
| Tk | Treat first `GFX-SHOW-TK` reply `R 0` as readiness. `sigma_show` creates image and widgets and processes deiconify before replying | Current `process_start_fn` success only indicates fork/CreateProcess. POSIX fork can succeed without wish and first read returns EOF. `R 0` confirms Tcl success before actual presentation. Automatic selection classifies failures through this reply as internal `unavailable` without changing explicit Tcl errors |

#### #920 Cleanup after deadlines and automatic output state

- Allow at most five seconds for startup and candidate search per `SHOW` using a shared monotonic deadline. Carry remaining time to the next candidate without renewing it. Avoid reading ahead. Process Ctrl+C on the next ordinary input read.
- States are `unresolved`, `starting(candidate)`, `ready(candidate)` and `failed(candidate)`. Pin successful initialization at runtime and remember failures within the process. Recreate the same candidate after normal closure. On established disconnect the affected `SHOW` returns `-265`. Next automatic `SHOW` advances to later candidates. Explicit display retries the chosen candidate next time. `DISPLAY-AUTO` and process restart trigger fresh evaluation.
- After deadline close communication endpoints, send TERM then KILL. Return from `SHOW` without indefinite waits and delegate cleanup to a reaper. Current POSIX `stopProgram` continues synchronous `waitpid` after SIGKILL, unsuitable for bounded calls. Apply consistent timeouts to Windows process waits too.
- Existing Windows native windows run in-process. On timeout signal generation-specific cancellation and destroy late windows after creation returns. Never forcibly terminate threads. Microsoft cautions that `TerminateThread` bypasses safe cleanup and should be avoided except in extreme cases. [Microsoft Terminating a Thread](https://learn.microsoft.com/en-us/windows/win32/procthread/terminating-a-thread). If `CreateWindowExW` never returns from OS code, callers can still meet five seconds but cannot reclaim the thread. Avoid indefinite joins at cleanup or exit and disable retries on that backend for the process lifetime. If unacceptable, consider Windows children or revised support requirements.
- Bound timeout reporting to five seconds. Explicitly document that full asynchronous OS resource reclamation may take longer.

#### #921 Saved dictionary compatibility

- Current loader accepts `SIGIMG45` (normal), `SIGIMG46` (graphics) and `SIGIMG47` (audio) and rejects earlier magic as `INVALID IMAGE`. It also checks header ABI signature, `Word`/`Op` sizes and memory layout, requiring matching built-in count, types and identifiers before restoration (`src/core/image_format.zig` and `src/core/image_restore_plan.zig`). Compatibility varies by image.
- Matching formats and ABIs can restore old graphics libraries. Current `REQUIRE-GRAPHICS` skips existing vocabularies and libraries (`src/core/library_loading.zig`). Old `SHOW` definitions may therefore survive. Adding a host backend alone cannot upgrade dictionaries.
- Proposed policy. Preserve old Forth definitions. Load only images meeting current format and ABI checks. Rebuild and save from source for new `DISPLAY-AUTO` or automatic selection. Old `SHOW` has no guaranteed headless fallback with new backends. Verify restoration and execution on a real old `SIGIMG46` fixture before advising migration.

Documented #919–921 proposals and adopted them as parent #909 design specifications. Resource cleanup in #920, a concrete old dictionary fixture in #921 and backend READY notifications still required implementation and hardware verification in follow-up work.

### 10.13 macOS work plan (#912, #913, #922)

Available macOS 27.2 arm64 and Zig 0.17.1 support hardware prototyping for selection. Add another environment or distribution signing configuration when needed for x86_64, mixed DPI displays, signing and notarization.

#### Stage 1. Method selection (tque #912)

With #909 established, prototype C (dedicated AppKit child) minimally first. Reconsider A (separate Forth thread) or B (event processing during calls) only if specific contract failures emerge.

1. Examine normal and graphics-disabled builds on this Mac, AppKit linking or dynamic loading and existing `host_process` and `host_window` interfaces. Reuse existing examples under identical source and build conditions. Test AppKit calling conventions and ABI on a small scale.
2. Start AppKit in the display-only child, create a window, send initial `READY`, show one image, close and reap on parent exit. Keep AppKit operations on child main thread.
3. Test initialization under #909's five-second deadline and moving, resizing and closing without parent reads. Check terminal focus, partial transfers, early child exit or stall and descriptor inheritance.
4. For selection cover ABI and creation, AppKit events, startup acknowledgment, basic communication and normal exit from items 1–5 in section 6. Defer performance, maximum memory, build variants and default output (6–8) to #922 after implementation. Exclude signing, notarization (item 9) and installers from #922. Only if C misses basic requirements use those failures to scope further A/B prototypes and reassess.

**Completion criteria**. Document the #913 candidate, process and thread boundaries, AppKit conditions, communication, exit and outstanding or failed checks. Carry outstanding checks to #922 without marking them passed.

#### Evaluation programs and measurement conditions (#928)

**Scope of #922**. Accept the Sigma executable and AppKit input and display paths. Exclude installer creation, signing, notarization and Gatekeeper assessment.

| Area | Existing program | Observations |
|---|---|---|
| Drawing, resizing and continuous updates | `examples/graphs.fs` | Show a 480×300 image at 960×600. Check eight diagrams, lines and curves with fractional coordinates, black margins, repeated `SHOW` and keys to advance or exit |
| Keyboard and frame response | `examples/paddle.fs` | Check arrow press and release, `KEY-HELD?`, Q/Esc exit and responsiveness during updates. Use the same audio-disabled build if excluding audio |
| Pointer input | `examples/klondike.fs` | Left click, drag, right click, release outside and state after closing |
| Drawing load indicator | `examples/shmup.fs` | Use F1 frame timing to compare FPS and processing time at the same stage and control interval. Includes game updates, drawing and display beyond `SHOW` alone |

To switch outputs run `REQUIRE-GRAPHICS ALSO GRAPHICS` then `DISPLAY-TK` or `DISPLAY-WINDOW` after Forth startup and `INCLUDE` the same example. Test automatic selection separately. Initially compare Tk and native on the same arm64 Mac, display, power conditions and ReleaseFast build. Separate startup and first `SHOW` from updates. After warmup run three times and record median, minimum and maximum. Collect frame values for at least 30 seconds. Use 480×300/960×600. Separate Retina checks from transitions to available non-Retina displays. Mark disconnected display conditions pending.

Set performance criteria after measuring Tk and the Windows baseline on the same Mac before native implementation. Avoid assumed macOS native figures. Apply #909's five-second readiness limit. Record macOS build, CPU, Zig version, optimization, dimensions, destination and trial count.

#### Progress at the time

Added `experiments/macos_appkit_probe.zig` (prototype source since removed from worktree, implementation now in `src/host_window_macos.zig`) and parent-side [`run_macos_appkit_probe.py`](../../experiments/run_macos_appkit_probe.py). Without Xcode Command Line Tools SDK headers or AppKit link flags, Zig loads `libobjc` and AppKit at runtime. On arm64 pass `NSRect` by value via Objective-C runtime to create a 640×480 `NSWindow`. Custom `NSView` draws four colors through `drawRect:` and starts `NSApplication.run`. Child uses `applicationDidFinishLaunching:` to return versioned `READY 1`. On receiving `FRAME 17` from parent, it queues redraw on the main queue and acknowledges `FRAME-ACCEPTED 17`. On `QUIT` it invokes `stop:` on the main queue and posts an application-defined `NSEvent` to leave the event loop and close. Parent sets an overall five-second monotonic deadline, then sends TERM followed by KILL and reaps on timeout.

Ran `zig build-exe experiments/macos_appkit_probe.zig -lc -femit-bin=/tmp/macos_appkit_probe` and `python3 experiments/run_macos_appkit_probe.py /tmp/macos_appkit_probe` and observed `READY 1, FRAME-ACCEPTED 17, CLOSED, EXIT 0 (within 5 s)`. Pixel transport, same-executable launch from Sigma, forced cleanup on timeout, user mouse actions, key input and x86_64 were outside this standalone check (later waived for this test). This alone cannot demonstrate full C or #919 READY conformance. Apple describes `stop:` as setting a flag for loop exit after processing an event, hence posting a synthetic event too ([Apple NSApplication.stop](https://developer.apple.com/documentation/appkit/nsapplication/stop%28_%3A%29)).

Moved prototype into `src/host_window_macos.zig`. Added child mode dispatch from Sigma arguments before Forth VM and parent-side bounded READY, notification and exit handling via `posix_spawn` launching Sigma itself. Normal `zig build` succeeded. Forth `GFX-INIT`/`SHOW`/`BYE` launched the child, accepted display notification and closed with exit code 0. Added parent transmission of dimensions, requested size and little-endian pixel data. Child copies pixels into owned storage, updates on main queue and acknowledges. Displays opaque Quartz image with aspect-preserving nearest-neighbor scaling in initial 4:3 area of 640×480 points. Verified actual Forth `SHOW` and child startup and shutdown including 2×2 pixels.

When received dimensions or `WINDOW-SIZE` change, derive child size from common limit 1600×1200 or explicit request, convert to points via `NSView.convertSizeFromBacking:` and pass to `NSWindow.setContentSize:`. Preserve manual resize for unchanged request and source. Convert view `bounds` via `convertRectToBacking:` into actual backing area for placement. CPU generates nearest-neighbor pixels with `floor(x*width/outputWidth)`/`floor(y*height/outputHeight)` and maps back via `convertRectFromBacking:` to draw Quartz at 1:1. Added x86_64 ABI branch. `zig build -Dtarget=x86_64-macos` built successfully without running on that architecture. Completed #940 integration. Retain Retina transitions, manual resizing and visual Quartz row order for acceptance. Parent timeout and crash cleanup, keys, IME and mouse were subsequently checked under #942, #975 and #922 below.

Added AppKit view callbacks for keyboard and mouse. Send special keys 256–277, releases, image-coordinate movement, left/right/middle buttons and wheel via `INPUT` lines. Send Unicode scalars through `interpretKeyEvents:`/`insertText`. From `InputEvent.window_text` the core enqueues all UTF-8 bytes together according to free capacity. Send releases on focus loss or closure. Parent queues input separately even during `SHOW` waits. `poll` returns common `InputEvent` records. Nonblocking child writes keep AppKit responsive while parent ignores input. Following review, a separate protocol carries marked AppKit text to `GUI-FIELD`, linking Forth presentation and candidates to the field caret. Clear empty composition immediately. Earlier user checks received committed text only. On 2026-11-17 physical keyboard inline display, cancellation, commitment and candidate position passed #975 (10.13). Later #922 checks covered physical mouse and scroll momentum. Synthetic events addressing Codex review covered queue overflow.

#### Selection record (#930)

This limited prototype demonstrated a dedicated AppKit child running `NSApplication.run` on its main thread. Select C as the #913 implementation candidate. Defer A, which moves Forth execution, and B, which freezes during input waits and calculations. Full #909 compliance remains separate. Image transfer, interactive keys and mouse, user closure, terminal focus, child cleanup after timeout and x86_64 remained for #922 at this point (later results below, x86_64 execution waived). Exclude signing, notarization and installers. Reconsider A/B if acceptance exposes architectural failure.

#### Stage 2. Implementation (tque #913)

Implement in `src/host_window.zig` and host registration, connecting Forth to #909. Order (a) launch, READY, deadlines and cleanup, (b) image ownership, drawing, resizing and DPI conversion, (c) input and release on focus loss, (d) automatic and explicit selection and error classification, (e) normal and abnormal exit and graphics-disabled builds. Preserve Windows, Tk and terminal paths at each boundary. Distinguish initialization waits from update acceptance in `SHOW`.

**Completion criteria**. Connect to the common contract and enable same-program acceptance below. Document untested features as limitations.

#### Stage 3. Acceptance (tque #922)

**#975 completion criteria**. Run `tests/scripts/check-ime.fs` in AppKit with a physical keyboard. Record all five checks. (1) Underlined composition appears at the GUI-FIELD caret. (2) Candidates follow the current caret after moving and reconverting. (3) Only Enter-committed text enters the field and terminal UTF-8 matches. (4) Escape or other cancellation adds nothing. (5) Empty composition or focus loss never blocks further input. Keep #975 open on failure and record bug and reproduction.

**#975 run (2026-11-17, macOS 27.2 arm64, built-in keyboard, worktree after `zig build`)**. User operated `zig-out/bin/sigma tests/scripts/check-ime.fs -e "IME-WINDOW"` in AppKit using the physical keyboard. Font Hiragino Sans.

| Item | Result | Evidence |
|---|---|---|
| (1) Inline composition underlined at caret | Pass | User reported display was fine |
| (2) Candidates follow moved caret | Pass | Same report |
| (3) Only Enter commits, UTF-8 matches | Pass | Terminal `[1] 日本語`, `9 bytes: E6 97 A5 E6 9C AC E8 AA 9E`, `entered 1 line(s)`. Quit returned 0 with no surviving parent or child |
| (4) Cancellation leaves field unchanged | Pass | User reported all OK on second run. Terminal showed only `[1] aedb` and `4 bytes: 61 65 64 62`. Cancelled composition reached neither field nor terminal |
| (5) Keys remain responsive after empty composition and focus loss | Pass | Same run. User checked ASCII letters, Backspace and arrows immediately after cancellation and after switching away and back |

First run covered (1)(2)(3), second (4)(5). Both quit with exit code 0 and left no parent or child. Closed #975 after all five passed.

Pass #975 first. Then use the same Forth program to check size and Retina scale, possible monitor transitions, READY, failure classes, automatic and explicit display, saved dictionaries, committed UTF-8, key and button release and restart after normal exit, forced termination or timeout. Check movement, resize and closing during input waits and long computations. Record unavailable equipment such as external displays and its implications for support.

Eight #922 areas from section 6 are ABI, terminal coexistence, pixels and coordinates, transport and responsiveness, crashes and resources, memory and performance, build boundaries, and output and dictionaries. Record pass, fail or environmental limitation with evidence or reproduction. Exclude item 9 signing and notarization, installer creation and Gatekeeper assessment.

Compare Tk on the same Mac with identical image and Forth code. Record first display, repeated `SHOW` acceptance (median and p95), CPU, peak memory and input latency. Verify #909 five-second readiness limit. Report measurements without introducing actual display FPS or per-frame pass guarantees. Include environment, reproduction, evidence and limitations.

**#922 completion criteria**. Pass #975 and perform feasible checks. Record results and evidence in all eight areas. Explain environmental exclusions and macOS support implications. Record performance and identify metrics without pass claims. Resolve defects and classify every item. Exclude installer work.

#### #942 implementation integration (2026-11-17)

Automatic display in `src/graphics/graphics.fs` initially tries native, Tk on desktops, then terminal. Retain successful output in runtime state outside saved dictionaries. `DISPLAY-AUTO` resets to automatic. During initialization `HOST FUNCTION UNAVAILABLE`/`HOST FUNCTION ERROR` advance to next candidate. Rendering errors in selected backends propagate. Explicit `DISPLAY-WINDOW` returns `HOST FUNCTION ERROR` for unsupported windows or startup failure.

AppKit child signals readiness before receiving frames and distinguishes image allocation failures as `MEMORY EXHAUSTED`. Bound transfers, startup and shutdown and use nonblocking parent writes. After normal user closure restart on next `SHOW`. Distinguish restart failure after previous success from initial unavailability. With `-Dgraphics=false` omit window callback and AppKit launch registration.

Verified ordinary builds, `-Dgraphics=false`, `-Dfiles=false`, x86_64 macOS/Linux cross-builds, AppKit frame and exit protocol and Forth `SHOW`. After clicking close, subsequent `SHOW` recreated child and window. Sent ASCII, Up, committed “あ” and 😀 via Swift CGEvent. Verified `INKEY`=97/256, UTF-8 bytes 227 129 130 and 240 159 152 128, `KEY-HELD?` press/release, left/right/middle `MOUSE-EVENT` press/release, wheel up/down (kind 3, button 1/-1), release after dragging outside and unclamped coordinates. System Events automation hit Accessibility denial (osascript -25211). Synthetic events have separate coverage from physical devices. User's physical keyboard entered “漢字入力” in `tests/scripts/check-ime.fs` AppKit window, yielding 12 bytes (`E6 BC A2 E5 AD 97 E5 85 A5 E5 8A 9B`) on terminal. User reported missing inline composition before changes. Added separate marked text and candidate position notifications after review. Physical keyboard inline display, cancellation, commitment and candidate positions later passed #975 (10.13). Other #922 acceptance items remained. PID-targeted synthetic CGEvent cannot test IME and was excluded from failure judgments. Killing child after READY made next `SHOW` return `HOST FUNCTION ERROR` (-265), then `SHOW` succeeded through Tk. Fixed a stack underflow (-4) on automatic error rethrow and repeated to confirm -265 and subsequent Tk. SIGSTOP before READY timed out after about 5.32 seconds, fell back to Tk (`GFX-AUTO-DISPLAY`=3) and reaped child. Explicit `DISPLAY-WINDOW` returned `HOST FUNCTION ERROR` (-265) on the same timeout. From current GRAPHICS dictionary including `DISPLAY-AUTO` built an arm64 `SAVESYS` executable that launched its own AppKit child and ran `SHOW`. A Developer ID signed copy with Hardened Runtime passed verification and displayed through AppKit. Additional #922 checks that day covered exit races, forced termination and post-timeout restart. External display unavailable for Retina scale changes and monitor transitions. Tk performance results below have no pass rating. Exclude installer creation, signing, notarization and Gatekeeper checks.

On 2026-11-17 changed `WINDOW-SIZE` to 320×200, 640×480 and `0 0` across successive `SHOW` calls. A single zero in `1 0 WINDOW-SIZE` returned `NUMBER ERROR` (-24) preserving 320×200. Built-in Retina reported scale 2.0 and 1710×1112 pt. Outer dimensions were 160×132 pt at 320×200 and 320×272 pt at 640×480, including 32 pt title bar. This matches backing conversion. Window-ID capture showed red and green above blue and white with preserved aspect and orientation ([PNG evidence](../measurements/2026-11-17-macos-appkit-quadrants.png), 544×488 px). External display absent for transitions. Preliminary comparison used macOS 27.2 (26B123), arm64 Apple M5, Zig 0.17.1, ReleaseFast and AC power. One warmup then three runs per backend and case for the same 480×300 image. Median time from Sigma launch through first `SHOW` was native 0.139 s (0.133–0.143), Tk 0.234 s (0.229–0.243). Through 31 `SHOW` calls medians were native 0.149 s (0.136–0.152), Tk 0.558 s (0.556–0.566). Dividing median differences by 30 updates estimates native 0.31 ms and Tk 10.80 ms per additional `SHOW`.

Same day measured 480×300 with Sigma `UTIME` in three runs per backend, each with 501 calls (one initial and 500 updates). Median initial native 105.881 ms (105.869–110.960), Tk 186.134 ms (181.540–192.081). Across 1500 updates each, native median 0.289 ms and p95 0.322 ms (0.236–5.223), Tk median 8.328 ms and p95 8.700 ms (7.471–28.865). Application `SHOW` times exclude actual display completion and input latency. Initial values exclude Sigma launch.

Also ran default-optimized Sigma separately per backend, repeating `SHOW` on identical 480×300 images until Forth monotonic elapsed time exceeded 30 seconds. Native 105,633 calls (external wall time 30.016 seconds), Tk 3,558 (30.018 seconds). Counts represent completed application `SHOW` calls. Accepted and actually displayed frames may differ. One run each. Actual drawing counts were measured later. Native calls took less time here but no threshold was set.

A separate default-optimization trial sampled parent Sigma and child (`wish` for Tk) with `ps` about every 250 ms. Over 30 seconds per backend mean combined CPU was native 116.1%, Tk 159.3%. Peak observed combined RSS was 209.5 MiB and 217.9 MiB respectively. RSS uses the maximum simultaneous sum, CPU the average `ps` sample. Treat single runs with monitoring process launches as indicative. `SHOW` counts fell to 27,096 and 2,172 versus unmonitored 105,633 and 3,558. Monitoring overhead and run variation preclude throughput or pass judgments. Actual drawing counts were measured later.

Input latency used five synthetic CGEvents from a separate process. Compared time after `CGEventPost` with Forth receipt of `INKEY` immediately followed by `UTIME`. Launched Sigma each trial, Kotoeri Japanese Romaji input, key `a`. Values 9.550, 9.557, 9.705, 14.852 and 15.445 ms, median 9.705 ms, range 9.550–15.445 ms. Five preliminary samples exclude physical input, IME conversion and display latency. No pass rating.

Same day applied Developer ID Application signing and Hardened Runtime to an isolated copy of `zig-out/bin/sigma`. `codesign --verify --strict` succeeded. The copy launched an AppKit child and completed `SHOW`. This confirms signed startup locally. Installer notarization and Gatekeeper assessment fall outside #922.

A separate temporary `SAVESYS` executable started and displayed through AppKit. Subsequent Developer ID signing via `codesign --verify --strict` returned “main executable failed strict validation”. `codesign -dv` showed original ad-hoc/linker-signed state without Hardened Runtime. `LC_CODE_SIGNATURE` pointed to original code end (dataoff 7,440,912, datasize 14,680). Appended dictionary brought file size to 7,588,301 bytes. `codesign --remove-signature` also failed with an internal Code Signing subsystem error. This method cannot provide Developer ID and Hardened Runtime for `SAVESYS` output. Distinguish ordinary signed binaries from runtime-generated `SAVESYS` files. Removed samples from `/tmp`.

Temporary test interposition via `DYLD_INSERT_LIBRARIES` forced `ENOMEM` only for the child's first frame buffer allocation. Both explicit and automatic display returned `MEMORY EXHAUSTED` (-257). Automatic selection remained unresolved (`GFX-AUTO-DISPLAY`=0), confirming memory errors cannot silently fall back to Tk. Removed interposer and artifacts. Repository lacked a legacy `SIGIMG46` fixture. Additional checks below used a dictionary generated by the preceding release (`072d474`).

| #922 item | Result then |
|---|---|
| Automatic and explicit output | Native launched automatically and with `DISPLAY-WINDOW`. Selected Tk via `DISPLAY-TK` and reset with `DISPLAY-AUTO` to display natively. Verified fallback before READY timeout and after post-READY crash |
| Size, DPI, pixels | Multiple `WINDOW-SIZE` values with repeated `SHOW`. One zero gave -24 preserving previous settings. Confirmed built-in Retina 2.0 backing dimensions and quadrant orientation and aspect in [PNG evidence](../measurements/2026-11-17-macos-appkit-quadrants.png). `system_profiler` reported built-in display only, preventing monitor transition checks |
| READY, transport, shutdown | Verified READY, FRAME, FRAME-READY/ACCEPTED, QUIT/CLOSED/EXIT and recreation after closure. Forced post-READY termination returned -265 and next `SHOW` used Tk. Pre-READY stall timed out at 5.32 seconds, automatic used Tk, explicit returned -265 and both reaped child. Failed frame allocation returned -257 in both modes preserving unresolved automatic state |
| Keys, IME, mouse | CGEvent confirmed ASCII `a` (97), Up (256), “あ” (UTF-8 227 129 130) and 😀 (240 159 152 128). `KEY-HELD?` true while pressed then false. Verified synthetic left/right/middle press and release, wheel in both directions and exterior drag release coordinates. Physical keyboard initially received “漢字入力” (12 bytes) without inline composition. Added marked text and caret routing after review. Physical retest #975 passed inline display, candidates, committed UTF-8, cancellation and typing after empty composition or focus loss. Later terminal logs confirmed physical left/right press/release and wheel directions |
| Dictionaries and build boundaries | New arm64 `SAVESYS` executable completed `SHOW`. Normal, `-Dgraphics=false`, `-Dfiles=false` and x86_64 macOS/Linux cross-builds succeeded. Prior release `SIGIMG46` dictionary rejected with `INVALID IMAGE` in additional checks |
| Performance | Recorded median and p95 for 1,500 updates, 30-second `SHOW` count and monitored CPU/RSS estimates. `SAVESYS` output starts and displays normally. Additional checks measured actual drawing counts. Signing, notarization and installers outside #922 |

#### Additional #922 checks (2026-11-17, macOS 27.2 arm64, Apple M5, built-in Retina only, Zig 0.17.1, `zig build` worktree)

Found three bugs, fixed `src/host_window_macos.zig` and repeated the same checks.

| Bug | Reproduction | Fix and retest |
|---|---|---|
| Display child and window survive parent termination by signal | Sent SIGKILL, SIGTERM, SIGINT and SIGHUP to parent repeating `SHOW`. Child survived six seconds in all four cases | Child reader now shuts down on EOF or read failure without parent QUIT. All four exited in 0.03–0.04 seconds |
| User closure overlapping `SHOW` causes `HOST FUNCTION ERROR` (-265) instead of reopening | User saw failure on `SHOW` after closing during computation. Synthetic close click during repeated `SHOW` every 1 ms produced one -265 in each of three runs without resend | If child replies `CLOSED` or exits with status 0 during transmission, recreate and retry once. Zero errors across three repeats. Third user check confirmed reopening after closing during computation (below) |
| Starting Tk after native causes `wish` to inherit parent window pipe ends | After `DISPLAY-WINDOW SHOW DISPLAY-TK SHOW`, `lsof` showed `wish` descriptors 4 and 5 used the same pipes as parent 4 and 5 | Set close-on-exec on both parent endpoints. In either order `wish` and display child no longer hold each other's pipes |

Parent now supplies key releases and mouse position `-1 -1` on child exit because a full pipe may lose notifications while parent ignores input. Changed prototype title “Sigma AppKit event-loop probe” to “FORTH/Sigma graphics” matching Windows and Tk. Builds `zig build test`, `-Dgraphics=false`, `-Dfiles=false`, `-Dtarget=x86_64-macos` and `-Dtarget=x86_64-linux-musl` passed after fixes.

User operated `tests/scripts/check-window.fs` (instructions at top). Terminal logs A showed three left button press/release pairs, one right pair and wheel up/down. B closed during a 20-second input wait (`KEY`), leaving mouse `-1 -1` and reopening on next `SHOW`. C first returned -265 after 20 seconds of computation. Second run after fix opened final window and exited by key, though logs and user recollection could not establish closure during computation. On third run with final input fixes the user closed during computation. Mouse position became `-1 -1` and final window reopened, confirmed by terminal log and user report. The first failure now reopened correctly. Synthetic clicks tested the precise race with `SHOW`. User's first “all OK” confirmed move, resize and close during waits and computation and crosshair tracking.

**Scroll momentum**. In `check-window.fs` using `WINDOW-CHECK-W` the user flicked the trackpad with two fingers and released. Three gestures produced 377 wheel events in groups of 150 over about 2.43 seconds, 150 over about 2.43 seconds and 77 over about 1.33 seconds. Intervals near 16 ms grew to 30–40 ms near each end. Momentum continued as ordinary single-step notifications after release. This log captured upward motion only. User noticed no issues. First check A logs include downward events.

**Actual window drawing counts**. Timed calls to `drawRect:` in a diagnostic ReleaseFast working copy without changing production source. Apple M5, built-in Retina (2560×1664, maximum 60 draws/s), macOS 27.2. Changed the image every frame, repeating `FRAME` for about six seconds while counting `SHOW` and drawing calls. Default `WINDOW-SIZE` value `0 0` fits within 1600×1200.

| Image | `WINDOW-SIZE` | Draws/s at `33 FRAME` | `16 FRAME` | At `0 FRAME`, `SHOW`/s and draws/s |
|---|---|---|---|---|
| 480×300 | 0 0 | 30.3 | 59.5 | 3269／60.0 |
| 960×600 | 0 0 | 30.3 | 60.0 | 956／60.0 |
| 1600×1200 | 0 0 | 30.3 | 60.0 | 278／60.0 |
| 1920×1080 | 1920 1080 | 30.3 | 60.0 | 240／60.0 |
| 2560×1600 | 2560 1600 | 30.3 | 60.0 | 120／60.0 |
| 3840×2160 | 0 0 | 30.3 | 59.9 | 67／60.1 |
| 3840×2160 | 3840 2160 | 30.3 | 60.1 | 60／60.1 |
| 5120×2880 | 0 0 | 30.3 | No measurement | 38.7/38.9 |
| 6400×3600 | 0 0 | 25.1 | No measurement | 24.8/24.9 |
| 7680×4320 | 0 0 | 17.4 | No measurement | 17.3/17.4 |
| 10240×5760 | 0 0 | 9.7 | No measurement | 9.8/9.9 |

With `33 FRAME` through 5120×2880, median drawing intervals were 33.0–33.3 ms, p95 34.8–38.5 ms and maxima 37.3–50.3 ms. This machine sustained 30 draws/s through 5120×2880 and fell short at 6400×3600. One run per condition counted drawing callbacks without measuring physical light output. Forth drew only two eight-pixel strips, excluding full scene drawing cost. No acceptance threshold.

Subsequent Codex review led to preserving key releases and mouse button changes under full queues and pipes ([review](../reviews/MACOS_WINDOW_CODEX_REVIEW.md), [response](../reviews/MACOS_WINDOW_REVIEW_RESPONSE.md)). Initial user IME and physical mouse checks preceded this fix. User retested IME (terminal “日本語” 9 bytes and composition display reported fine), wheel notifications and reopening after closing during computation on the revised build.

Results by section 6 criterion follow.

| Item | Result | Evidence and reproduction |
|---|---|---|
| 1. SDK-free AppKit and ABI | arm64 passed. x86_64 build only | Display, input and shutdown worked on arm64. Without an x86_64 Mac, exclude runtime checks after successful cross-build. No x86_64 macOS runtime guarantee |
| 2. Terminal coexistence | First `SHOW` activates the window and receives keys. Accepted macOS behavior by user decision | Temporary child diagnostics showed `isActive` and `isKeyWindow` both 1 initially. After foregrounding terminal, both stayed 0 during 121 updates and resizing. This differs from the original focus goal in 4.1 and 6. `orderFrontRegardless` and accessory policy still activated initially. User accepted on 2026-11-17 (decision G3). Click terminal once after first display to continue terminal input |
| 3. Pixels and coordinates | Built-in Retina passed. Monitor transitions and non-Retina excluded | Quadrant and `WINDOW-SIZE` records above. No external monitor for mixed-scale transitions. User excluded these on 2026-11-17. Layout during transitions lacks hardware evidence |
| 4. Communication and responsiveness | Pass | Earlier READY and version records. User verified moving, resizing and closing during 20-second waits and 20-second computations. Child survived two seconds of parent SIGSTOP and completed after SIGCONT |
| 5. Crashes and resources | Pass after three fixes | See above. Child disappeared within 0.02 seconds on `BYE` and end of input. Pre-READY SIGSTOP returned -265 in about 5.0 seconds for explicit display. Next two `SHOW` calls succeeded in same process and stopped child was reaped. Pseudoterminal Ctrl+C caught as -28 in `INKEY` loop and subsequent `SHOW` succeeded. Ctrl+Z failed to suspend parent in pseudoterminal so used SIGSTOP |
| 6. Memory and performance | Measurements only | First display, update median and p95, CPU, RSS, input delay and -257 checks above. See actual drawing counts for 30 draws/s image limits. No performance threshold or pass claim |
| 7. Builds and existing paths | Pass | Post-fix `zig build test` and four configurations above. Earlier `SAVESYS` display record |
| 8. Output and dictionaries | Pass. SSH excluded | Automatic, explicit, `DISPLAY-AUTO` and startup failures above. Previous release (`072d474`) graphics dictionary made with `SAVE` (`SIGIMG46`) gave the current `LOAD-DICTIONARY` error `INVALID IMAGE` and vice versa. ABI signature in `src/core/image_format.zig` includes every built-in name and value. Four added words changed all eight bytes at header offset 104. Dictionaries regenerated from source load. Remote login disabled (port 22 closed) prevented testing automatic selection without GUI via SSH. User excluded this on 2026-11-17. Design advances to Tk/terminal after five seconds without hardware evidence for this case |

### 10.14 Fullscreen mode (#1015, 2026-11-18)

User requested fullscreen execution on Windows, macOS and Linux and adopted the recommendations and details. See [DECISIONS.md G10](DECISIONS.md). Rationale and implementation checks follow.

- Avoid resolution switching. It is difficult on X11 and macOS and may leave resolution changed after a crash (hypothesis without prototype). Borderless coverage extends existing windows on all three systems.
- Reuse 10.10 layout and inverse mouse mapping rules. Only the drawing area expands to the whole screen.
- Always provide an escape key so users can leave an unresponsive program. Alt+Enter avoids `INKEY` special codes 256–277.
- Windows focus. `SetForegroundWindow` rejects requests from background processes. During #1016 Chrome remained in front while the user worked. Avoid `AttachThreadInput` to attach foreground thread input because `SetForegroundWindow` can hang (Codex review, [Microsoft AttachThreadInput](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-attachthreadinput)). Click for keys when activation fails. Test foreground terminal launch on hardware (#1019).
- Verify Windows multi-monitor and mixed DPI coverage, taskbar stacking and Alt+Tab. Handle Linux window managers lacking EWMH fullscreen. Check `SHOW` and switching to terminal while macOS fullscreen moves to a separate Space. Verify Tk `wm attributes -fullscreen` behavior per OS.
