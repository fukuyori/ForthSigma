# 613 Detailed design for core extensions

English · [日本語](CORE_EXTENSION_DETAILED_DESIGN.ja.md) · [Index](README.md)

Created 2026-11-19
Scope covers the common infrastructure, TUI and asynchronous infrastructure, sound and graphics, game display, task control and integration acceptance under tque 613.
Status is a preimplementation design proposal. Existing user decisions stand. New APIs, structures and numerical values below are candidates for prototyping and validation during implementation, pending adoption.

Implementation progress. On 2026-11-19 we implemented the components and host context of 900 and signal ownership mediation for NS and audio waits, then addressed review findings. See the [implementation record](../development/CORE_EXTENSION_IMPLEMENTATION.md) for coverage of implementation, automated validation and pending Mac hardware checks. Other APIs and methods in this document remain proposals.

Claude Code reviewed the first draft on 2026-11-19 and reported 20 findings. See the [original review](../reviews/CORE_EXTENSION_CLAUDE_REVIEW.md), [response record](../reviews/CORE_EXTENSION_REVIEW_RESPONSE.md) and [decision record](CORE_EXTENSION_DESIGN_DECISIONS.md) for adoption criteria. This proposal incorporates review findings. The review did not approve the initial draft or validate the implementation.

The [follow-up](../reviews/CORE_EXTENSION_CLAUDE_FOLLOWUP.md) found no critical issues, 1 high-severity issue and supplementary points. This version incorporates the additional findings. There was no third external review after these changes.

## 1. Reading the design and its evidence

This document elaborates the [overall schedule](../plans/CORE_EXTENSION_PLAN.md), [shared contracts proposal](ASYNC_COMMON_RULES.md), [TUI plan](../plans/ASYNC_CORE_PLAN.md), [emulator plan](../plans/EMULATOR_CORE_PLAN.md) and [task control plan](../plans/TASK_CONTROL_PLAN.md). The overall schedule governs stages and direct dependencies. This document proposes implementation structure, operation contracts and test design. Resolve discrepancies in favor of recorded decisions, log them in the design decision record and update both documents.

We inspected source at `ea30da41cd65870a6a7fe1667a2d5ff27c09f2ae` and the 2026-11-19 working tree. The design documents already contained uncommitted edits. We ran no builds, runtime measurements or OS hardware tests for this document. The findings below refer to the inspected source.

| Source inspected | Current behavior and design constraints |
|---|---|
| `build.zig` | Existing options include `audio`, `graphics`, `debug` and `files`. Task 1056 added and verified `extension` (default true) |
| `src/core/library_loading.zig` | Loads prerequisite wordlists first. On failure rolls back the newly added group and retains prerequisites. Handles search order, CURRENT and the one-shot definition name |
| Storage, State and runOperations in `src/forth.zig` | Storage holds stacks and logical memory. State holds execution state. Counted loop selection occurs at entry. Continuations and arbitrary worker isolation require separate work |
| checkWorkBlock in `src/core/words_numeric.zig` | Consumes execution budget without checking interruptions |
| `src/host_wait.zig` | active/interrupted are process-wide. NS temporarily owns terminal interrupt settings and handlers. Duplicating them per VM requires redesign |
| `src/core/host_interface.zig` | Passes I/O and window operations via callbacks. Display sizing and full-screen operations are separate from the proposed query and notification APIs |
| `src/core/image_restore.zig` | Restoration currently retains block buffers and host file state. Switching to closing every resource in one change would alter this behavior |
| startThread in `src/host_audio.zig` | One path detaches the audio thread. PCM shutdown requires a stop and join design |

### Decisions to preserve

- Make sound, graphics and the extension module independently removable at build time.
- Check both names and behavior for Gforth compatibility. Avoid claiming Gforth conformance for candidate names in this document.
- Use Gforth GPL source as evidence of behavior. Check licensing before copying code or descriptions. Implement changes under terms compatible with this repository's license.
- Give physical keys a separate GRAPHICS path outside EKEY. Preserve INKEY and KEY-HELD? semantics.
- For initial Windows terminal input, keep input records and omit paste start/end markers.
- Support partial writes and waiting for writability. Use reader threads for Windows pipes.
- Exclude 652 without debug. Avoid permanent interruption or budget checks in the ordinary execution loop.
- PCM depends only on 1064, implementation verification for shared infrastructure 900. It need not wait for 639. Use Forth measurements to assess the need for sound chip and drawing helpers.
- Resolve the 24 open questions during implementation. The proposals and adoption criteria here leave individual decisions open.

## 2. Layers and owners

| Layer | Responsibility | Permitted state |
|---|---|---|
| Forth application | Game updates, HUD, adoption of task results, pause and explicit resource release | Logical handles, application data and next deadline |
| Word adapter | Stack validation, logical memory checks and conversion of results and ior | Metadata for the last event consumed |
| RuntimeServices (proposed) | Clock, waits, resource registry, event delivery and VM ownership | Runtime epoch, owner, generation, cancellation and shutdown state |
| OS adapter | Terminal, pipes, display, sound and processes | OS handles, threads and notification mechanisms |

RuntimeServices is a proposed internal concept without a current type of that name. The main host creates it and passes context and required callbacks to State. Avoid sharing host state by simply copying State/Storage. Allow shared Zig components while minimizing calls between public Forth wordlists.

The main host owns the terminal, window and audio. Pipe receiver threads belong to file records, and compute workers to the task runtime. OS threads must avoid reentering the main VM. Route application UI requests through the main path. On Windows send asynchronous OS UI requests to the window owner thread and check completion by generation. Prevent synchronous mutual waits between main and window threads. On macOS extend existing child process communication. Worker notifications only copy data and issue wakeups, without executing Forth callbacks.

### Responsibility for shared internal infrastructure (review R04)

Extend 900 beyond contract documentation to minimal implementations and substitution tests for the internal clock, wakeups, common typed registry operations, cancellation markers and signal ownership. Establish shared boundaries and minimal implementations while leaving details of the 24 questions, specific capacities and word arguments for later stages. Task 998 depends directly only on shared infrastructure verification 1064 (Mac hardware remains in 1065). It need not wait for 639 or public extension words. The 1056 wordlist infrastructure, 638, display and tasks reuse the components. Make them accessible under each audio/graphics/extension condition outside extension-only comptime blocks. Add resource-specific registry entries in the feature responsible.

Minimal signal ownership in 900 starts with an ownership scope abstraction, mediation for new paths and substitution tests. Migration of all existing sigaction or signal mask handling is outside the completion criteria. Tasks 638, 639 and 998 connect actual waits or threads and test delivery, conflicts and existing behavior within their integration scope. Verify existing behavior before switching.

### Proposed file locations

- `src/core/words_extension.zig` was implemented in 1056 and 1036. Existing library_loading handles loading, library_groups lists append groups and image_features checks features.
- `src/host_runtime.zig` was implemented in 900 for ownership and shared wait/notification handling. host_events is a future candidate.
- Proposed `src/core/task_runtime.zig` and `host_tasks.zig` cover task state and worker boundaries.
- `src/core/host_interface.zig` provides new capability, query and notification callbacks.
- `src/host_window*.zig` and the existing Linux X11 path provide presentation, screen and notification adapters.
- `src/core/graphics_images.zig` and `words_graphics.zig` handle rendering, pixel formats and clipping.
- `src/host_process.zig` and file management in `src/main.zig` generalize files and processes.

Check imports before implementation and adjust file boundaries while preserving existing responsibilities.

## 3. Wordlists, loading and OS detection (900, 1056, 1036)

### Assigning work to the core and optional components

Distinguish placement of shared internal components from registration of public Forth words in wordlists. The following layout is proposed. Section 1 records existing decisions and the decision record defines adoption criteria for new proposals.

| Location | Scope | Exclusion and use boundaries |
|---|---|---|
| Shared internal infrastructure | Clock, common wake and wait operations, registry, cancellation markers, signal ownership and host interfaces | Shared by audio/graphics/extension. Required internal components remain usable even with public groups removed. Inspect link results for unused implementations |
| Core and saved application startup | Register and save a startup word, run after dictionary restoration, handle application arguments, exit, diagnostics and cleanup | Planned for 1066 under 1003. Independent of audio/graphics/extension. Excludes LOGO-specific features. See the [plan](../plans/SAVED_APPLICATION_STARTUP_PLAN.md) |
| Graphics wordlist | Physical keys, screen information, window state and placement, viewport, frame presentation, image transfers and rendering | Select with graphics and register via REQUIRE-GRAPHICS. No dependency on public extension words |
| Sound wordlist | PCM, audio shutdown and cleanup, sound processing supported by evidence of need | Select with audio and register via REQUIRE-AUDIO. No dependency on public graphics/extension words |
| Extension module | Terminal, events, I/O, Unicode, child processes, file information, task management, public clock words and OS detection (HOST-OS adopted) | Task 1056 defined, implemented and verified build selection and loading. File operations also require files, and 652 requires debug |
| Forth application | LOGO language processing, turtle, UI and startup word, game progression, HUD, pause decisions, task result adoption and machine-specific emulation | Combine elementary operations. Consider moving only slow sound chip or drawing helpers into the core after measurement |

The current proposal combines build-time exclusion with runtime registration in the dictionary. Dynamic plug-ins such as replaceable DLLs are outside scope. Tasks 1056 and 1036 defined extension (default true), REQUIRE-EXTENSION and the home for OS detection. The responsible items will finalize individual public clock APIs and the task execution model.

### Registration conditions and loading

Adopt, implement and verify `extension` (default true) and `REQUIRE-EXTENSION` in 1056. See the [wordlist infrastructure design](EXTENSION_GROUP_DESIGN.md). Generate or check built-in selection, Forth libraries, HELP and ABI signatures from one feature table to avoid retaining a library when its words have been excluded from the enumeration.

| Feature | Proposed availability |
|---|---|
| Terminal, events, Unicode, task management and clocks | extension. Task management does not require debug |
| File I/O, child processes and file information | extension and files. Provide terminal-only waits even without files |
| Execution limits 652 | extension and debug |
| Physical keys, screens, presentation and drawing | graphics. Internal clock and waits work without extension |
| PCM | audio. Internal waits work without graphics/extension |
| OS detection | HOST-OS in extension. First small implementation exercising 1056 registration, loading, HELP and exclusions |

The adopted OS detection API is `HOST-OS ( -- c-addr u )`. A string replaces the earlier proposal for numbers and OS constants. Report the build target OS family as lowercase ASCII windows / linux / macos / unknown independently of environment variables or terminal type. Linux binaries for WSL or Android return linux. Unknown and freestanding targets return unknown. Rewrite a dedicated 8-byte logical memory region on every call. The caller borrows the read-only result until the next call or image restoration. Use a separate operation if specific launch environment detection is needed.

To load a group, check feature availability, load prerequisites, save dictionary and search order entry state, register and evaluate libraries, then record loaded on success or roll back this addition on failure. Preserve the existing retention of prerequisites. Test retry after failure, reload after FORGET/MARKER and detection after image append. Keep the existing policy of changing ABI signatures on built-in additions without adding an old image compatibility requirement.

## 4. Shared data, errors and clocks

### 4.1 Memory and handles

Check all Forth addr/len pairs against State's logical range after detecting addition and multiplication overflow. Apply the same rules to array count × element width, pixel row pitch × height and PCM frames × channels. Define empty-range acceptance per operation. Asynchronous operations retain no raw pointers into Forth memory after a call returns.

Manage new tasks, processes, screen snapshots and similar resources in typed registries. One option encodes resource-kind/epoch/slot-generation/index in a positive cell, reserving 0 as invalid. Determine field widths and limits after estimating memory. Reject generation wraparound and signal exhaustion explicitly. Verify epoch uniqueness and representation width separately before promising reliable rejection of stale references across launches. Until then saved image cells may still match new resources. Preserve existing file ID and image handle formats unless a separate migration is approved.

Validate type, owner, epoch/generation and state on each operation. Never treat another task's logical addr, a released handle or a handle of the wrong kind as a raw OS handle.

### 4.2 Result categories

Proposed new words report ordinary operation errors via ior and use existing THROW codes -21 for unavailable features, -265 for broken host infrastructure and -28 for interruption. Assign new ior numbers during implementation without conflicts with the existing table. Distinguish expected end of data, timeout and full capacity from OS failures.

Proposed compound wait tags are ready/timeout/end/cancelled, with a separate ior field. A cancellation request for a new task is a normal operation result distinct from Ctrl+C in the main VM. Keep existing word return conventions. Define empty output values even on query failure. Only partial writes preserve progress counts.

### 4.3 Clocks and waits

Prefer a 1-cell monotonic clock in nanoseconds. Distinguish units from resolution and leave the origin private. Centralize internal access through a host clock callback. Propagate failure without treating 0 as a successful reading. Record advancement during suspension per OS and let applications choose how to handle lag on resume.

Candidate APIs are `MONOTONIC-NS ( -- ns )` and `WAIT-UNTIL-NS ( deadline -- )`. For new words accepting relative ms, propose 0 for polling and negative for unlimited waits. Treat deadline saturation or overflow as input errors. Compute the absolute deadline once at entry. Partial input or spurious wakeups never extend it.

A shared wait reads current state, records wake generation, registers conditions, rechecks state and generation, waits under a single deadline, reevaluates state and unregisters. Use state locking or an atomic generation counter per OS to avoid losing notifications between the check and registration. Document that ready reserves nothing. Data can disappear after return.

Proposed precedence for simultaneous outcomes is host infrastructure failure → main interruption → satisfied condition → deadline. Rotate the starting index among multiple ready targets for fairness. Treat EOF as readiness and return target number and end. Interrupted waits preserve input and already accepted output.

Propose a single host signal handler owned by the main VM control scope. Workers use their own cancellation markers and wakeups without altering terminal modes or signals. Migrate existing NS in stages with separate compatibility tests. Avoid sharing the current global active flag unchanged across VMs.

Candidate wakeups use nonblocking self-pipe and poll on POSIX and a common wake Event and console wait on Windows. Include the macOS window child notification fd in poll. Connect new queues to shared state and one aggregate wakeup to bound the number of OS handles in wait arrays. Update state, increment generation and issue the wakeup in order. Use the same protocol for clearing and rechecking. Check official OS wait limits before implementation. Avoid hard-coding assumptions into the specification.

Tasks 900 and 638 own signal handling (open point 18). Task 652 verifies nested use. To avoid races at POSIX thread startup, prototype temporarily blocking relevant signals in the creator, inheriting the mask and restoring only the main mask. Audit delivery of SIGINT, SIGWINCH and SIGPIPE and conflicts with scoped sigaction. Compare ignoring SIGPIPE at startup and handling EPIPE against per-thread blocking, considering inheritance by SYSTEM/exec children. Prototype and check compatibility before migrating masks, including the existing audio thread, or changing signal dispositions.

## 5. Terminal, events and physical keys (637, 638, 997)

Separate requested/applied/suspended terminal state and manage raw mode independently of display state. Roll back only successful changes after partial failure. Make release idempotent. Temporarily release before SYSTEM and line input, then restore requested settings. Distinguish requested from effective state queries. Retain TERM-MODE!/@ and COLS/ROWS as candidates from the existing plan. Recheck Gforth behavior during implementation.

Terminal input remains consumed once by one of EKEY, INKEY or similar words. Avoid duplicate delivery or independent cursors where an unused consumer could block the terminal. Limit separate paths to 997 physical window keys versus existing character/mouse events. EKEY and INKEY must leave physical events intact. Even when applications ignore physical keys, keep existing input flowing and recover via bounded queue overflow notices and current state. Unread mouse notifications follow existing bounded rules without applying backpressure to other paths.

Keep EKEY events in a cell. On consumption copy mouse metadata from the queue item into each VM's last-event. EKEY? read-ahead leaves last-event unchanged. Update the event range and EKEY>FKEY classification table together.

The EKEY-WAIT decoder uses idle/escape/utf8/paste states and retains received bytes, initial deadline and paste state. On timeout during a partial sequence retain it and return timeout. In paste mode handle everything except the end marker as ordinary text, including value 3. Determine rules for malformed UTF-8, unterminated paste and newline conversion in the 638 prototype.

The [detailed design](PHYSICAL_KEY_DESIGN.md) for 997 adopted and implemented physical keys 0–255 on USB HID page 0x07, a dedicated 256-bit state and a 256-entry press/release queue. On overflow retain earlier history, then return a sticky resynchronization request. KEY-RESYNC atomically takes a snapshot, discards history and acknowledges the request. Leave it pending when awaiting a snapshot over the communication channel. Repeats generate no edges. Release all keys on focus loss or close. SCAN-INPUT? and SCAN-SUPPORTED? report availability and per-key support. Terminal and Tk are unsupported. The [implementation record](../development/PHYSICAL_KEY_IMPLEMENTATION.md) distinguishes implementation and automated checks from actual keyboard checks.

### Queue rules

| Category | Examples | Proposed full queue handling and recovery |
|---|---|---|
| Input retained at source | Terminal and pipes | Stop reading. Keep an independent path for main interruption detection |
| Input with recoverable state | Physical keys and window state | Physical keys use a bounded queue, sticky notification and atomic snapshot + ack (997). Define window state generation and capture in 1042 |
| Irrecoverable input | Committed characters and wheel | Follow existing bounded contracts and report loss. Accept or discard each character as a complete Unicode scalar |
| Coalescible notifications | Motion, size and DPI | Keep latest state and generation. Latch close requests until consumed and protect them from motion updates |
| Output | PCM and pipe writes | Return the count written. Waiting for space is separate |

## 6. I/O, child processes, files and Unicode (639, 643, 646, 640)

### 6.1 File records

Proposed FileRecord fields include existing fid, OS resource, type, synchronous/monitored read mode, read-ahead, receive queue, EOF, first error, read owner, closing and wake generation. Prevent simultaneous OS reads by synchronous READ-FILE and the monitor. Prototype transferring buffered input from the C stream without loss when monitoring starts. Explicitly reject unsupported types.

Candidate APIs are `READ-AVAILABLE ( addr cap fid -- n eof? ior )` and `WRITE-AVAILABLE ( addr len fid -- n closed? ior )`. Refine existing `WAIT-FILES` candidates into one interface taking an array of wait targets with read/write direction. Decide how to handle unregistered or invalid fids, EOF, zero targets and duplicates before implementation. Use cell-based Forth records and avoid exposing Zig structure memory directly.

Use poll for POSIX read/write readiness and receiver threads, queues and wakeups for Windows pipes. Design a separate cancellable partial send path to prevent indefinite synchronous writes blocking the main thread. Verify concrete Windows APIs in a prototype without assuming anonymous pipes support asynchronous APIs.

Cover both reads and writes in transitions between synchronous C streams and monitored mode. The preferred approach explicitly rejects mixing existing synchronous I/O on monitored fids and defines buffer draining and restoration when monitoring ends. Flush output before switching and reject types whose read-ahead cannot transfer. Avoid silently changing existing fread/fwrite semantics by setting O_NONBLOCK on a shared fd. Check whether duplicate fds also share OS state.

Close in this order. Set closing, wake waiters, unblock receives/sends, await thread termination, release queues and OS resources, then invalidate fid. Recheck leftover ready results after close to detect disconnection.

### 6.2 Child processes

Proposed ProcessRecord fields are logical ID, starting/running/exited/reaped state, OS process, stdin/out/err fids, exit status, owner and termination request. Use an array of length-prefixed UTF-8 arguments and distinguish shell launch from direct launch. Task 643 will define Windows quoting, environment variables, working directory and separate or merged stderr.

Roll back each partial resource acquisition during startup. On POSIX report exec failure to the parent via a notification pipe or equivalent. Exit code 127 alone cannot establish successful launch. Retain exit notification separately from output EOF. After requesting termination continue draining output until the deadline and force termination and reap if necessary. Determine coverage of grandchildren after studying process groups per OS.

Limit inheritance to specified stdin/out/err and similar resources. Preserve and extend Windows exclusion of parent ends and POSIX close-on-exec. Test leaks when pipe creation races fork/exec. Include a case where an unwanted fd in a child prevents EOF in task 643 completion criteria.

### 6.3 Files and Unicode

Task 646 reuses existing RENAME-FILE and adds a COMPACT-FILENAME equivalent, real paths and queries for modification time and size. For safe saves distinguish buffer flush, same-filesystem replacement and OS synchronization. Require measurements before guaranteeing atomicity or durability. Propose copying real path strings into a caller buffer.

Task 640 pins the Unicode version, UAX #29 revision and input file checksums. Handle leading and trailing grapheme boundaries, passing the string start to operations at the end. Define behavior for empty strings, invalid UTF-8, starting away from a boundary and long combining sequences. Add the UCD license notice to existing THIRD_PARTY_NOTICES and check distribution terms for test data. Treat cluster width and word boundaries separately from grapheme boundary extraction.

## 7. Execution limits (652)

The EXEC-LIMITED proposal takes an execution token and budget, explicitly selecting counted execution. Propose 0 for interruption checks only, distinct from today's inactive path when step_limit=0. Maintain a stack of entry budgets separately from the CLI budget and charge each operation to all enclosing budgets too.

Include the entry owning the exhausted budget in the internal exit reason. Inner entries must propagate outer exhaustion without converting it to their own ior. CLI exhaustion still propagates outward. On entry budget exhaustion unwind to that entry and restore data/return/floating-point stacks, calls, locals, exception depth and related state under CATCH-like rules. Define guarantees for saved stack contents separately.

Extend the checkWorkBlock equivalent in long native loops to check both budget and interruption. For interruption during rendering, document partial updates or transactional behavior per operation without promising automatic rollback. Leave the ordinary loop unchanged and exclude this wordlist without debug. Keep cancellation in the task runtime independent of 652.

Even with u=0 keep dedicated state selecting the counted path while inside the entry. Test that nested EXECUTE and similar calls cannot escape to the ordinary loop. Keep cancellation markers separate from existing in_counted and halted.

## 8. PCM and conditional emulator extensions (998–1001)

At PCM startup specify format, frequency, channels and capacity. Copy samples into a dedicated bounded ring and return the accepted frame count. Each frame contains all channels. Only the audio thread reads. Initial input candidates are signed 16-bit mono/stereo. The engine performs rate conversion, MML/SFX mixing and saturation.

Candidate APIs include `PCM-OPEN`, `PCM-WRITE`, `PCM-QUEUED`, `PCM-WAIT`, `PCM-STOP` and `PCM-CLOSE`. The opening configuration record contains format, Hz, channels and capacity-frames. WRITE returns copied frame count and ior. STOP takes explicit drain/discard mode and a deadline. Interruption preserves accepted samples. Propose silence on an empty ring and an observable underrun count.

Distinguish remaining data, engine read position, device submission position and actual playback position. Report whether devices can provide actual playback position through capabilities. Implement audio thread stop requests, unblocking device waits, stopping callbacks, joining and cleanup independently of process termination.

For 999 first create an example synthesizing a sound chip in Forth and sending PCM. Move only necessary machine models into the core. For 1001 also prototype a tile row and bitplane conversion in Forth. Record measurement conditions, input, version and inclusion of sound and display. Follow existing confirmation policy when measuring. Record reasons even when a feature proves unnecessary.

The 1000 RGB transfer proposal takes addr/width/height/stride/format/destination with explicit formats such as RGB24/BGR24. Initially reject negative stride and validate required bytes per row and bounds of the final row. Define conversion to and from RGBA in 1046. Borrow caller memory during transfer only and retain no references after return.

## 9. Displays and windows (1038–1043)

### 9.1 Display snapshots

Enumeration returns a consistent snapshot. Proposed record fields are id, configuration-generation, pixel-rect, work-rect, scale-x/y, refresh-numerator/denominator, primary and valid-fields. Use physical pixels for resolutions and rectangles and rational numbers for scaling and refresh rates without rounding to integer Hz. Distinguish physical from logical DPI. Mark unavailable values via valid-fields.

Candidate APIs are `DISPLAYS-OPEN ( -- snapshot ior )`, `DISPLAYS-COUNT ( snapshot -- n ior )`, `DISPLAY-INFO ( index snapshot addr -- ior )` and `DISPLAYS-CLOSE ( snapshot -- ior )`. Refine the design to publish record width and field constants and check caller buffer capacity. Keep snapshot information after connection changes but revalidate placement on an old display and report stale targets.

For windows spanning displays, consider assigning by largest intersection area and specify tie-breaking. Allow negative coordinates. Avoid assuming full display information on Wayland/XWayland, Tk or remote environments.

| Display backend | Initial capability survey and responsibility |
|---|---|
| Windows native | Compare enumeration in the existing window thread DPI context with temporarily switching DPI context. Verify on hardware that rectangles and scaling avoid virtualization |
| Linux X11/XWayland | Start with existing Xinerama rectangles. Assess additional RandR or similar support. Clear valid-fields for unsupported primary display, DPI, Hz, work area and ID |
| Linux x11=false and terminal | Report lack of native display information via capabilities. Avoid fabricating values in automatic backend selection |
| Tk | Investigate Tk query coverage and enumeration constraints independently of native capabilities |
| macOS native | Extend child process requests, replies and frame notifications. Separate CI coverage from user checks on Mac hardware |

#### Windows display information prototype (1038, 2026-11-22)

Ran a read-only prototype (`.work/1038/probe_windows.zig`, outside Git) on Windows 11 Pro 10.0.26300 with 4 displays, all at 100% scaling. Using an executable without a manifest, we enumerated both in the initial thread context and in a thread switched to per-monitor-aware V2 with `SetThreadDpiAwarenessContext`.

| Information | API used | Result |
| --- | --- | --- |
| Count and enumeration | `EnumDisplayMonitors` | 4 displays. `SM_CMONITORS` also returned 4 |
| Position and resolution | `rcMonitor` in `GetMonitorInfoW` | Primary 2560×1440 at 0,0. Others start at -1920,55, 2560,69 and 374,1440. Negative coordinates occur |
| Work area | `rcWork` in the same structure | Only the primary starts at 48,0 due to the taskbar. Others match the display bounds |
| Primary display | Bit 0 of `dwFlags` in the same structure | Only 1 display returned 1 |
| Name | `szDevice` in `MONITORINFOEXW` | `\\.\DISPLAY1` through `\\.\DISPLAY4` |
| Scaling | `GetDpiForMonitor` in shcore (effective) | 96 (100%) on all 4 displays |
| Physical DPI | Same API (raw) | 108, 95 and 95×94. One display returned 0 with `0x80070032` (unsupported) |
| Refresh rate (integer) | `dmDisplayFrequency` in `EnumDisplaySettingsW` | 59, 60, 60, 60 |
| Refresh rate (fraction) | `targetInfo.refreshRate` in `QueryDisplayConfig` | 59951/1000, 60/1, 60/1 and 60/1. Names from `DisplayConfigGetDeviceInfo` map these to the 4 displays above |

- The integer refresh rate reports 59 for the 59.951 Hz display. `QueryDisplayConfig` supplies the fraction.
- Some displays cannot report physical DPI. This supports treating unavailable readings separately from successful zero values.
- Both thread contexts produced identical results. Since all 4 displays used 100% scaling, the setup could not establish whether coordinates are virtualized at mixed scales.
- At the time we had not tested whether the handle (`HMONITOR`) persists across connection changes. Reconnection later changed it (see [Windows record](../validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md)).
- At this Windows prototype stage we had no runs on Linux (X11, Wayland), macOS or Tk. Later sections record Linux/X11 in 1258 and macOS in 1259.

#### Implementation (1038, 2026-11-22, Windows)

The user made the following 4 decisions and we implemented them in the Windows host. We dropped the candidate API above that opened and closed snapshots by handle and copied records into a buffer.

| Issue | Decision |
| --- | --- |
| Interface | Keep 1 latest snapshot internally and read values via individual words. No handles or records |
| Coordinate units | Physical pixels, with origin at the primary display's upper left. Return negative coordinates unchanged |
| Unavailable values | Use 0 for the denominator. On hosts without display information `DISPLAYS` returns 0. Avoid placeholder values |
| Initial scope | Windows host only. Subsequent Linux/X11 and macOS support are recorded in 1258 and 1259. Windows enumerates even before opening a window regardless of `SHOW` destination (native, Tk or terminal) |

On macOS (1259), coordinates use backing pixels (rendering pixels) after applying `NSScreen.backingScaleFactor`. These are scaled logical points and may differ from native panel pixels in scaled modes.

| Word | Stack | Meaning |
| --- | --- | --- |
| `DISPLAYS` | ( -- n ) | Capture current state and return display count |
| `DISPLAY-RECT` | ( i -- x y w h ) | Position and dimensions |
| `DISPLAY-WORK` | ( i -- x y w h ) | Work area |
| `DISPLAY-SCALE` | ( i -- num den ) | Scale as a reduced fraction (150% gives 3 2) |
| `DISPLAY-HZ` | ( i -- num den ) | Refresh rate as a fraction |
| `DISPLAY-PRIMARY` | ( -- i ) | Primary display or -1 if absent |
| `WINDOW-DISPLAY` | ( -- i ) | Display containing the window, or -1 when the window is absent or outside the captured list |

- Components include `src/core/display_info.zig` (retained state and fields), host interfaces `displays_fn` and `window_display_fn` (`src/core/host_interface.zig`), primitives `GFX-DISPLAYS ( flag -- n )`, `GFX-DISPLAY-INFO ( i field -- n )` and `GFX-WINDOW-DISPLAY ( id -- i )` (appended to `Builtin` and the `GFX-` word list), library words (`src/graphics/graphics.fs`) and the Windows host (`src/host_display.zig` and `windowDisplay` in `src/host_window.zig`).
- Runtime state holds up to 16 displays and stays outside dictionary images.
- Invalid display indices and fields raise -24.
- On Windows switch the thread to per-monitor-aware V2 only during enumeration and restore it afterward. Scaling is effective `GetDpiForMonitor` ÷ 96. Refresh rate uses the `QueryDisplayConfig` fraction, falling back to the `EnumDisplaySettingsW` integer (0 and 1 mean default, reported as unknown). Resolve `SetThreadDpiAwarenessContext`, shcore and `QueryDisplayConfig` at runtime so older Windows versions lacking them can start.
- If switching to per-monitor-aware V2 fails or Windows predates Windows 10 1703, use the position and dimensions Windows returns to DPI-unaware programs and mark scaling unknown (denominator 0, Codex finding on 2026-11-22). This fallback lacks hardware testing. The user waived older Windows checks on 2026-12-31.
- Codex reported that Microsoft documentation advises against `GetDpiForMonitor` on per-monitor-aware threads. We have not read that document ourselves. On Windows 11 both the prototype and hardware tests confirmed the switched thread receives 144 for a 150% display. We did not check other Windows versions.
- Match `MonitorFromWindow` (nearest display) against captured handles for window membership. The core does not compute the largest intersection rule proposed in section 9.1.
- Checks on Windows 11 with 4 displays at 100% included `zig build test` (the “DISPLAYS takes the displays, …” case in `graphics_test.zig` uses a mock 2-display host to test negative coordinates, 3/2 scaling, unknown refresh rate, window membership, a display removed on the next `DISPLAYS` and out-of-range access), `zig build test` with `-Dgraphics=false`, `zig build` with `-Dfloat=false`, Linux and macOS cross-builds, `word-reference.py --check` and `check-docs.py`. The executable matched the prototype table for all 4 displays. `WINDOW-DISPLAY` returned -1 before opening a window and 0 (primary) afterward.
- Mixed scaling (1257, 2026-11-22). The user changed 1 of the 4 displays (index 2) to 150% for testing.
  - `DISPLAY-RECT` returned 1920×1080 at 2560,69. `DISPLAY-SCALE` returned 3 2. The other 3 displays retained their 100% values.
  - The prototype reported 1280×720 and 96 (100%) to a DPI-unaware thread and 1920×1080 and 144 to a per-monitor-aware V2 thread for the same display. Restoring the original context returned 1280×720 again. Switching thread context only during enumeration gave physical pixels.
  - As the user dragged the open window, `WINDOW-DISPLAY` changed 0 → 2 (150% display) → 0 → 1 → 0. Display count and individual values remained constant.
- Connection change (1261, 2026-11-22). While polling `DISPLAYS` every 0.25 seconds, the user removed 1 display (index 3, 1920×1280 at 374,1440) and restored it about 35 seconds later. The Sigma window was on the primary display.
  - Immediately after removal `DISPLAYS` returned 3. Indices 0–2 still identified the same displays. Positions changed (index 1 from -1920,55 to -1920,72 and index 2 from 2560,69 to 2560,0). Dimensions, scale and refresh rates remained unchanged.
  - After reconnection `DISPLAYS` returned 4 with the same indices, positions and values as before removal.
  - `WINDOW-DISPLAY` returned 0 using both the old and refreshed lists.
  - At the time we had not removed the display holding the window or the primary display. Task 1344 later checked disconnection of the window's display and tque 4681 checked primary display removal on 2027-01-01 (see [Windows record](../validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md)). One run cannot establish a stable ordering of indices.
  - User decision (2026-11-22). Close 1261 on this single run. Check removing the window's display and primary display in 1039 (display selection) when handling removal of a requested display.
- Tk (1260, 2026-11-22). Per user decision Windows now also reports which display contains a Tk window.
  - Tested with Tk 8.6.18 (MSYS2 `C:\msys64\ucrt64\bin\wish.exe` selected via `TCL-PROGRAM`). Tk supplies only primary display dimensions (`winfo screenwidth` etc., 2560×1440) and the whole desktop (`winfo vrootx` etc., 5760×2720 at -1920,0). Per-display positions, scaling and refresh rates are unavailable. Desktop width is 640 below the physical 6400 because the 150% display counts as 1280. Mixed scaling makes Tk coordinates differ from physical pixels.
  - We therefore pass the Tk window ID (`winfo id .`) to the host to query Windows directly. For primitive `GFX-WINDOW-DISPLAY ( id -- i )`, id 0 selects the host window. Other values specify window IDs. The host validates with `IsWindow` before calling `MonitorFromWindow`. Absent window IDs and negative numbers yield -1.
  - With Tk showing (`(TK-SHOWN?)`), `WINDOW-DISPLAY` reads `expr {[winfo ismapped .] ? [winfo id .] : 0}` as a decimal number (Tcl `expr` converts `0x…` to decimal). An unmapped window gives -1.
  - `DISPLAYS` returned 4 while `DISPLAY-TK` was active. Dragging the Tk window changed `WINDOW-DISPLAY` from 0 → 2 (150% display) → 0 → 1. Native window results remained unchanged.
  - Unit tests skip the Tk path because they do not launch Tk. `graphics_test.zig` checks primitive ID handling. Testing this approach with Tk on Linux and macOS was left to 1258 and 1259.
- Linux (1258, 2026-11-22). Use X RandR 1.5. Every `DISPLAYS` opens a dedicated X connection, queries information and closes it, even without a window. A single 2-second deadline covers the call. If the monitor list fails to arrive, return 0 displays. If later queries fail to arrive, leave affected values unknown and fall back to the whole monitor for the work area.
  - Queries include `RRGetMonitors` (active monitor positions, dimensions and primary status), `RRGetScreenResourcesCurrent` (mode list), and `RRGetOutputInfo` and `RRGetCrtcInfo` for each monitor's first output (current mode). Refresh rate is dot clock ÷ dots per frame as a reduced fraction, doubled for interlace and halved for doublescan.
  - Move the origin to the primary monitor's upper left by subtracting its position from X coordinates, whose origin is at the screen's upper left. If no primary is marked, use the first monitor.
  - The X server lacks scaling information, so report an unknown scale (denominator 0). Intersect `_NET_WORKAREA` for the current desktop with each monitor. If disjoint, return width and height 0 at the monitor's position. For missing, invalid or inaccessible `_NET_WORKAREA` use the full monitor.
  - `src/display_randr.zig` parses replies and can be tested without a connection on any OS. `src/host_display_linux.zig` queries X directly like the existing window implementation, without Xlib.
  - Checks in Ubuntu on WSL using the WSLg X server returned 4 displays with positions and dimensions matching `xrandr --listmonitors` and Windows values (0 0 2560 1440, -1920 55, 2560 69, 374 1440). Refresh rates included 19515625/325474 (59.96 Hz, matching `xrandr`). Results matched without a window. Empty `DISPLAY` gave 0 displays. WSLg lacked `_NET_WORKAREA`, so work areas covered entire monitors.
  - Codex review (no High, 3 Medium, 2 Low). Fixed reply parsing to use the connection's little-endian order. Switched work area calculations to 64 bits to avoid overflow even at 32-bit extremes from a window manager. Return width and height 0 for monitors disjoint from the work area. Documented RandR 1.5, an X11-enabled build and a maximum 2-second wait.
  - Remaining checks at the time included non-WSL Linux (native X server and Wayland desktop), a server marking the primary, a window manager with `_NET_WORKAREA`, servers older than RandR 1.5 and rotated monitors. We later checked non-WSL Linux and work areas on GNOME hardware (see [placement record](../validation/LINUX_WINDOW_ON_VALIDATION.md)). The user excluded unusual display layouts on 2026-12-08. Task 1265 implemented `WINDOW-DISPLAY` below.
- Linux window state (1265 and 1296, 2026-11-22). Linux X windows now also support `WINDOW-PIXELS`, `WINDOW-CHANGES`, `WINDOW-DISPLAY`, `WINDOW-OPEN?`, `WINDOW-FOCUSED?`, `WINDOW-MINIMIZED?`, `WINDOW-CLOSES` and `WINDOW-IMAGE-RECT`.
  - Each loop iteration the window thread publishes current state under lock in `shared` (`publish` in `host_window_linux.zig`). Forth reads it via `windowState`. Get dimensions from `ConfigureNotify`, focus from `FocusIn` and `FocusOut`, close count from `WM_DELETE_WINDOW` and minimized state from `WM_STATE` (3 for iconic, reread on unmap and property changes) and `_NET_WM_STATE_HIDDEN`. The first `SHOW` returns after publishing state.
  - Increment the change count on window opening, removal, resize or movement to another monitor. Requery position and monitor only after moving or resizing (`TranslateCoordinates` and the same RandR monitors as `WINDOW-DISPLAY`). Query the RandR number and version once each on the window connection, retrying failed stages on the next opportunity. On failure retain prior values and change count and keep the window alive. Handle events received during queries immediately afterward before newer events. X positions are 16-bit, limiting window positions to 32767. Linux initially missed display configuration changes. A physical disconnection on 2026-11-23 exposed missing notifications. We added subscriptions to RandR and root work area notifications to trigger updates. See [record](../validation/LINUX_DISPLAY_HOTPLUG_VALIDATION.md).
  - `WINDOW-DISPLAY` returns the monitor overlapping the largest drawable area (`monitorOf` in `display_randr.zig`, earlier monitor on equal halves). Each call opens a dedicated X connection. Tk windows on Linux remain unsupported (-1).
  - `WINDOW-FIT` and `WINDOW-SMOOTH` (1285 and 1319, 2026-11-22) work on Linux windows too. Reuse Windows `window_layout.placeFit` for placement and `scaleRows` and `smoothRows` to generate output rows. Send one row at a time to X, falling back to per-pixel extraction on allocation failure. Derive mouse coordinates, input candidate window position and `WINDOW-IMAGE-RECT` from the same placement. Changing settings triggers redraw on the next iteration.
    Checks on WSL read window pixels via X `GetImage`. Presenting 200×120 at 700×500 yielded 0 40 700 420 for fit 0, 50 70 600 360 for 1 (black outside) and 0 0 700 500 for 2. Scaling 4 black/white columns to 610 pixels made pixel 152 black without interpolation and `808080` with interpolation. Reducing 1200 columns to 600 pixels produced all `808080` with interpolation and all black without. Windows gave identical values.
    Calculate `WINDOW-IMAGE-RECT` at query time from `WINDOW-FIT` and window and image dimensions. As on Windows, image dimensions change when `SHOW` submits the image. Recompute `MOUSE` from the last pointer position after a placement change even without movement, as on Windows.
    Following a second Codex review (no High, 4 Medium, 2 Low), we corrected these 3 points, monitor query failure handling, caching of the RandR number and outdated descriptions.
    Rendering time (2027-01-01, tque 4680). Each iteration changed 1 pixel, called `SHOW` and waited via `WINDOW-PAINT-WAIT`. Values in milliseconds per frame are ranges across 2 release-build runs averaging 60 frames each. Linux used an i7-8700K, GNOME XWayland and scale 1.0. macOS used Apple M5, 27.2.1 and the built-in display.

    | Display | Linux false | Linux true | macOS false | macOS true |
    | --- | --- | --- | --- | --- |
    | 320×200 to 960×600 (3× integer scaling) | 2.4–3.2 | 2.3–3.3 | 1.5–1.6 | 1.6 |
    | 320×200 to 700×437 (2.1875×) | 2.2–2.3 | 3.3–3.4 | 1.6–1.9 | 2.9 |
    | 320×200 to 1700×1000 (stretch) | 6.6–6.7 | 7.8–8.1 | 1.4–1.5 | 2.7–2.8 |
    | 640×400 to 1600×1000 (2.5×) | 6.8–7.1 | 9.9–10.6 | 1.8 | 3.0–3.6 |
    | 1280×800 to 700×437 (downscale) | 3.0–3.1 | 9.0–9.4 | 3.1–3.3 | 4.4–4.6 |

    All were shorter than a 60 Hz frame (16.7 ms). Hardware differed, precluding OS speed comparisons. Other applications remained active on Linux. Of the 2 macOS 1700×1000 display settings, only the first false run measured 2.8–3.2 ms. The table uses the second run there. We did not investigate the cause.
  - `WINDOW-FRAMES` and `WINDOW-PAINT-WAIT` (1301, 2026-11-22). Each `SHOW` submission increments the count and tags the image with that number. Mark it painted only after the window thread draws the complete image and the X server finishes processing it (`GetInputFocus` round trip). Process incoming events immediately in order while waiting for the reply. Exclude incomplete frames interrupted by resize or stop, including resizes on the last row or while awaiting a reply. Exclude minimized windows by rereading `WM_STATE` and `_NET_WM_STATE` immediately. We fixed these 3 points after Codex review (no High, 3 Medium). `WINDOW-PAINT-WAIT` polls every 1 ms until painted catches up with submitted, returning false for missing or closed windows. `VSYNC-WAIT` remains false because X lacks a simple display refresh wait.
    On WSL (`.work/1301/frames.fs`, same steps as Windows 1043), waiting after the first `SHOW` returned true with 1 1. Submitting 30 frames rapidly yielded 31 1 and waiting returned true with 31 31. Waiting after every submission returned true all 30 times and reached 61 61. With no new image the wait returned true immediately. Without a window it returned false. `VSYNC-WAIT` returned false.
    We initially lacked checks for closing a window during a wait and waiting while minimized (minimization could not be established under WSL). Both waits later returned false on hardware (1332, [Linux record](../validation/LINUX_NATIVE_VALIDATION.md)).
  - Checks on Ubuntu under WSL (`.work/1265/wsl-state.sh`, window controlled directly through X with `.work/x11ctl.py`). `400 300 WINDOW-SIZE` gave 400 300, `700 500` gave 700 500 and an external resize to 900×600 gave 900 600. Moving right changed `WINDOW-DISPLAY` to 2, left to 1 and back to 0. Each move advanced the change count. Closing gave dimensions 0 0, open false and close count 1. The next `SHOW` reopened the window. `WINDOW-IMAGE-RECT` was 0 40 700 420 at 700×500 and 0 30 900 540 at 900×600.
  - Codex review (no High, 4 Medium, 2 Low). Fixed an early return from the first `SHOW` before state publication. Prevented position or monitor query failure from ending the window thread. Read `WM_STATE` for minimization instead of relying solely on unmap. Used the same RandR monitor selection for change counts and `WINDOW-DISPLAY`. Corrected obsolete user documentation reporting false on Linux.
  - Minimization remained uncertain on WSL. `WINDOW-MINIMIZED?` stayed false after an iconify request and actual minimization was unclear. Once `WINDOW-DISPLAY` returned -1 immediately after opening. One possible explanation is that WSLg initially reports only a temporary 640×480 monitor before opening a window (hypothesis). Non-WSL Linux remained outside this check. We later confirmed minimization on Linux hardware (see [Linux record](../validation/LINUX_NATIVE_VALIDATION.md)). Windows-side operations such as `SetWindowPos` failed to move the WSL window.
- Other checks still open at this stage covered removing the window's display or the primary, 17 or more displays and older Windows. Task 1344 later checked removal of the window's display and tque 4681 checked primary display removal on 2027-01-01. See 1259 below for macOS implementation and coverage. The user excluded 17 or more displays and older Windows and waived checks on 2026-12-31.

### 9.2 Display selection, size and state

Before window creation store display selection as requested. After creation submit a request to the OS and await an actual update. If the selected display disappears, report stale status and allow querying current placement. Prefer the primary display for recovery but distinguish API failure from automatic recovery notification.

Proposed window state includes requested size, client pixel size, scale, display id, focused, minimized, close-requested, destroyed and generation. Notifications carry the latest value and generation. Latch close requests. Investigate rejection or deferral of close per OS and preserve existing behavior unless approved. Task 1041 will decide precedence between OS automatic resize on DPI changes and application requests.

#### Display selection implementation (1039, 2026-11-23)

We checked Linux 1345 on hardware on 2026-11-23 and fixed placement, sizing, cancellation and request rejection on leaving full screen. All 38 steps passed on 2 displays and 38 again with primary 1× and secondary 2×. Confirm placement and restoration of original normal size before shrinking if needed and reentering full screen. Request waits have deadlines. Linux coordinates are X server pixels. Under mixed scaling in XWayland they differ from physical pixels and positions can round by 1 pixel. See [placement validation](../validation/LINUX_WINDOW_ON_VALIDATION.md), [scaling and restoration validation](../validation/LINUX_MIXED_SCALE_VALIDATION.md) and [Claude Code review response](../reviews/1037-linux-window-on-review-response.md). The Linux “compile only” entry below refers to the initial cross-build. Physical disconnection and reconnection for Linux 1345 and 1336 later passed [final hardware checks](../validation/LINUX_DISPLAY_HOTPLUG_VALIDATION.md#最終実機確認完了). Windows 1344 and similar items remain separate.

- The user chose `WINDOW-ON ( i -- )`. i selects a display from `DISPLAYS`. The initial -1 leaves selection to the system. Before opening, select the display for the next `SHOW`. For an open window, immediately center it in that display's work area, preserving size or shrinking to fit. Check placement via `WINDOW-DISPLAY` because the word returns no success flag. In full screen, leave full screen, move and cover the new display. If the requested display is missing at open time, defer to the system and stay there on reconnection. Indices outside the `DISPLAYS` count raise -24 (`NUMBER ERROR`). Tk and terminal only remember the request. It stays outside dictionary images. Implemented on all 3 OSs, with checks in 1343 (macOS), 1344 (Windows) and 1345 (Linux).
- The core adds primitive `GFX-WINDOW-ON` at the end of `Builtin`, preserving existing execution tokens. Rebuild old saved applications and dictionary images due to the new Builtin. Pass the host display identifier (`display_info.Display.id`) from the `DISPLAYS` list to `window_place_fn(id)`, mapping -1 to 0. Also added library word `WINDOW-ON`, HELP and test “WINDOW-ON gives the host its name for the display, 0 for none, and refuses others”.
- Preserve size in system units (points on macOS, monitor-scaled size on Windows). Moving between displays of different scales changes `WINDOW-PIXELS` as when dragged by the user.
- On macOS the parent sends `PLACE id` to the child before `FULLSCREEN` at startup. The child finds the `NSScreen` with matching `displayKey` and uses `setFrame:` to center in `visibleFrame`. In full screen, leave as a Sigma transition, wait 0.4 seconds for AppKit to restore the previous frame, move and reenter full screen. Hardware tests showed that without the wait AppKit returns the window to the old display.
  - Hardware checks (internal 2× and external 1×). Before opening, `1 WINDOW-ON` opened externally. Moving between 0 and 1 while open converted 640×480 at 1× to 1280×960 at 2×. From external full screen `0 WINDOW-ON` covered the primary at 2940×1846 and leaving full screen returned to the primary. -1 left placement unchanged, oversized windows shrank, `5 WINDOW-ON` raised -24 and reopening remembered the selection. Selecting external then unplugging before opening used primary (0). Reconnecting left it at 0 until another `1 WINDOW-ON` moved it externally.
- Windows (compile only at this point). HMONITOR identifies displays. Send `wm_place` to the window thread and use `SetWindowPos` to center within the work area from `GetMonitorInfoW`. On a different scale, `WM_DPICHANGED` changes size, so recenter. In full screen cover the entire monitor and set the return position to the work area center. Position before showing a new window. On `GetMonitorInfoW` failure (monitor absent) take no action. Centering unit tests run only on Windows. Cross-build and host test compilation succeeded.
- Linux (compile only at this point). The identifier is RandR monitor name + 1. `host_display_linux.monitorPlace` finds the monitor and its intersecting work area using the window connection. Center including the frame via `_NET_MOVERESIZE_WINDOW`. In full screen set the return position to that center, exit full screen and request full screen again after the window manager restores the window. Move new windows after showing. Added a work area intersection unit test. Cross-build succeeded.

#### Actual size and change notifications (1041, 2026-11-22, Windows)

We implemented the following 4 user decisions for native Windows windows. They cover dimensions and generation in the proposed window state above.

| Issue | Decision |
| --- | --- |
| Notification | Read change count and current values without queuing events. Omit intermediate dimensions |
| Changes counted | Drawable size (including opening and closing), window scaling, containing display and display configuration. Task 1042 covers focus, minimization and close requests |
| Scaling word | No addition. After `DISPLAYS` use `WINDOW-DISPLAY DISPLAY-SCALE` |
| Initial scope | Native Windows windows only. Tk, Linux, macOS and terminal return size 0 0 and count 0 |

| Word | Stack | Meaning |
| --- | --- | --- |
| `WINDOW-PIXELS` | ( -- w h ) | Current drawable size in physical pixels, or 0 0 without a window |
| `WINDOW-CHANGES` | ( -- n ) | Count incremented on each change |

- Components include host interface `window_state_fn` (`src/core/host_interface.zig`, using `WindowState` in `display_info.zig`), primitive `GFX-WINDOW-STATE ( -- w h n )` (appended to `Builtin` and `GFX-` words, returning width, height and count from 1 host reply), library words (`graphics.fs`) and the Windows host (`noteWindow` and `windowState` in `host_window.zig`).
- For Windows the window thread queries client area size and containing monitor on every `WM_SIZE`, `WM_MOVE`, `WM_DPICHANGED` and `WM_DISPLAYCHANGE`. Increment the count by 1 on a difference. DPI and display configuration changes increment it even at the same dimensions. On `WM_DESTROY` set size to 0 0 and increment. Keep size unchanged while minimized. The count survives window close and never decreases during execution.
- On macOS (1266, 2026-11-23), the AppKit child converts content view `bounds` using `convertRectToBacking:` and sends backing pixel dimensions as `INPUT WINDOW w h c`. Send at startup (`applicationDidFinishLaunching:`), `windowDidResize:`, `windowDidChangeBackingProperties:`, `windowDidChangeScreen:` and `applicationDidChangeScreenParameters:`. Set c to 1 for scale, screen or display configuration changes so the parent increments the count even with unchanged dimensions. At 0 increment only for size changes. Preserve lines even on a full pipe (`keep` in `outputInput`). The parent (`WindowSize`) counts the first report as opening and resets to 0 0 on `CLOSED`, child reaping or `close`, counting closure only once. `window_state_fn` returns only dimensions and count. The 4 words including `WINDOW-OPEN?`, `WINDOW-IMAGE-RECT` and `WINDOW-FRAMES` still yielded false and 0 at this stage (1297, 1286 and 1302). Added `state_size_available` in `host_window.zig` and continued omitting fit, smooth, close and wait callbacks on macOS at this stage.
  - Unit test “macOS window size reports count opening, size, scale, and closing” in `host_window_macos.zig` covers first report, same size, resize, c=1, malformed lines, closing, double closing and reopening.
  - Hardware checks (macOS 27.2.1, internal 2× and external 1×). Before opening, size 0 0 and count 0. Opening with a 160×120 image gave 160 120 and count 2 (opening and resizing from initial 640×480). `640 480 WINDOW-SIZE` gave 640 480. Full screen gave 2940 1846 below the notch, restoring to 640 480. Changing the external display mode preserved size and added 3 to the count. Restoring added 5. Moving externally (1×) gave 320 240 with unchanged point size and `WINDOW-DISPLAY` 1. Dragging the frame gave 587 436. Returning to primary gave 1174 872 and 0. Closing gave 0 0 and added 1 to the count.
  - One change may count several times (3–5 for mode changes and each intermediate size during dragging). This fits the documented omission of individual changes between 2 reads. Minimizing and restoring initially preserved size 640 480, count and `WINDOW-DISPLAY`. Task 1297 revealed that Stage Manager was enabled and had only moved the window aside. Task 1297 tested actual minimization with Stage Manager disabled and size remained 640 480 as documented.
- macOS `WINDOW-FIT` and `WINDOW-IMAGE-RECT` (1286, 2026-11-23). For rendering, mouse and IME candidate placement (`fittedRect`), the AppKit child uses `window_layout.placeFit` like Windows and Linux, with integer backing pixel sizes converted to AppKit's upward y axis. The parent retains `WINDOW-FIT` and sends `FIT n` to the child including at startup. As on Linux, the parent computes `WINDOW-IMAGE-RECT` on query from the dimensions in 1266, last `SHOW` image size and `WINDOW-FIT`. It yields 4 zeros for no window, after close or before the first image. Added `host_window.fit_available` and connected `window_fit_fn` on macOS. Task 1320 added `WINDOW-SMOOTH` below.
  - Unit test “fittedRect lays out by WINDOW-FIT as window_layout.placeFit, y upward” covers integer scaling, full stretch, aspect preservation and odd excess below.
  - Hardware checks (primary 2×, 700×500). With a 200×120 image `WINDOW-IMAGE-RECT` gave `0 40 700 420` for 0, `50 70 600 360` for 1 and `0 0 700 500` for 2, matching the guide. The user verified correct placement of a red image with a yellow border visible on all four sides. On the 1× external display (350×250), mode 1 gave unscaled `75 65 200 120`. In mode 1, user clicks produced `MOUSE-EVENT` values 102 61 at the white point (100, 60), 1 0 at the upper left corner and 7 -12 in the top margin. This terminal lacked Screen Recording permission, preventing window capture.
- macOS `WINDOW-SMOOTH` (1320, 2026-11-23). The parent sends `SMOOTH 0/1` to the child including at startup. Extracted image resizing in child rendering into `scaleImage`. With interpolation and noninteger scaling, use `window_layout.smoothRows` (area averaging) like Windows and Linux and make output opaque. Retain nearest-neighbor sampling at integer scales or on failure to allocate averaging memory. Clear cached rows with `Smooth.begin` for each draw. Connected `window_smooth_fn` on macOS.
  - Unit test “scaleImage averages by area with WINDOW-SMOOTH, and takes the nearest pixel without” scales 2 black and white pixels to 3. It checks nearest sampling without interpolation, gray center with interpolation, nearest at integer scales even when interpolation is on, and isolation of rows from other images.
  - Hardware check. Displayed a 400×300 single-pixel checkerboard at 290×217. Switching twice each way, the user observed stripes and uneven areas without interpolation and uniform gray with interpolation. Speed was measured on 2027-01-01 (Linux `WINDOW-SMOOTH` table above, tque 4680).
- Four macOS state words (1297, 2026-11-23). The AppKit child sends `INPUT STATE f m` (key input focus and minimization) at startup and on `windowDidBecomeKey:`, `windowDidResignKey:`, `windowDidMiniaturize:` and `windowDidDeminiaturize:`. Values come from `isKeyWindow` and `isMiniaturized`. In `windowShouldClose:`, called only on user closure and skipped during program shutdown, send `INPUT CLOSE-ASKED` to count user closes and allow closure (deferral in 1328). The parent's `WindowSize` records open state from the first 1266 report until close, key focus, minimization and close count. Closing clears key focus and minimization but retains count. Queries still describe an open native window when terminal output is selected.
  - Unit test “macOS window state lines tell focus and minimizing, and the window going clears them”.
  - Hardware checks. Before opening, false and 0. After opening, open true and key focus false because Terminal was in front. Clicking the window made focus true and clicking Terminal made it false. The close button set open false and count 1. Reopening set open true and retained count 1. Closing again gave count 2.
  - Minimization. With Stage Manager enabled in the user's environment, the minimize button only moved the window aside. Both macOS `isMiniaturized` and accessibility `AXMinimized` were false. Thus `WINDOW-MINIMIZED?` also returned false, matching macOS. After disabling Stage Manager, pressing the minimize button through accessibility made `WINDOW-MINIMIZED?` true with size still 640 480. Setting `AXMinimized` false restored the window and returned false. Documented Stage Manager behavior in both language guides.
- macOS `WINDOW-KEEP-OPEN` and `WINDOW-CLOSE` (1328, 2026-11-23). `windowShouldClose:` must decide immediately on a user's click. The AppKit child keeps 2 atomic flags indicating deferral and an unread deferred request. With deferral enabled and no unread request, return NO, mark unread and send `INPUT CLOSE-ASKED 1`. Otherwise return YES and send `INPUT CLOSE-ASKED 0`. A second request before the first is read closes the window as on Windows and Linux. The parent sends `KEEP-OPEN 0/1` including at startup and sends `CLOSES-SEEN` when reading `WINDOW-CLOSES` with a pending request. The child's parent-reader thread changes both flags directly. `WINDOW-CLOSE` uses existing `close` (send QUIT, wait up to 1 second, then terminate the child) and does not increment the count. Connected `window_close_fn` on macOS.
  - Unit test “macOS close requests count, and reading WINDOW-CLOSES takes one kept open as read”.
  - User-operated hardware checks. With deferral and the program reading, 2 clicks kept the window open and gave count 2. `WINDOW-CLOSE` closed it with count still 2. With deferral but no reads, the first click kept it open and the second closed it at count 4. Without deferral 1 click closed it at count 5.
  - Clicking again before `CLOSES-SEEN` reaches the child counts as unread and closes the window. The interval is just a pipe round trip. Windows and Linux decide under a lock, but both approaches satisfy the close-if-unread rule.
- macOS `WINDOW-FRAMES`, `WINDOW-PAINT-WAIT` and `VSYNC-WAIT` (1302, 2026-11-23). The parent counts images the child accepts (`FRAME-ACCEPTED`) and remembers the last FRAME number. After drawing a new image in `drawRect:` the child sends `INPUT PAINTED seq` once. FRAME numbers received by one child are consecutive because a failed send terminates that child. The parent marks images painted through shown − (last − seq), never moving backward. Like Linux, `WINDOW-PAINT-WAIT` checks every 1 ms and returns false when the window is absent, closed or the wait expires. Painted means AppKit has finished drawing into the window's backing store. Window server composition displays the result later.
  - `VSYNC-WAIT` remains unsupported and returns false immediately. The parent lacks AppKit and macOS 15 deprecated `CVDisplayLink` for waits synchronized with display composition. Its replacements, `NSView`/`NSScreen` display links, live in the AppKit child and require a pipe round trip per wait. An implementation could forward child display link notifications to the parent. We omitted it here.
  - Unit test “macOS PAINTED sequences give the place in the count of images shown” covers a previous child's number, newer numbers, older numbers and malformed lines.
  - Automated hardware checks. Before opening, counts were 0 0 and wait false. After the first `SHOW`, wait returned true with 1 1. Immediately after 50 consecutive `SHOW` calls counts were 51 32, rising to 51 51 after waiting. A `SHOW` and wait cycle took about 16.7 ms (primary display interval at 60 Hz). After `WINDOW-CLOSE` wait returned false and counts stayed at 152 152.
  - Even when minimized (Stage Manager off, `AXMinimized` and `WINDOW-MINIMIZED?` true), each `SHOW` drew the image and wait returned true. macOS calls `drawRect:` to keep the Dock image current. Linux skips painting minimized windows and wait returns false. Both language guides document the difference.
- The window thread now remembers the containing monitor. For the host window, `WINDOW-DISPLAY` reads this value under lock to avoid querying a closing window from the Forth thread.
- Windows 11 checks included `zig build test` (“WINDOW-PIXELS and WINDOW-CHANGES tell of the host's window as it is now” uses a mock host returning dimensions and count). The executable reported 0 0 and count 0 before opening, 200 120 and count 1 after opening with a 200×120 image, then 640 360 and count 2 after `640 360 WINDOW-SIZE`. Rereading without action gave identical values. Full screen gave 2560 1440 and count 3, windowed mode restored 640 360 and count 4, and `0 0 WINDOW-SIZE` gave 200 120 and count 5.
- Changes following Codex review (2026-11-22)
  - Separate host queries for width and height could combine measurements from different points during resize. The primitive now returns all 3 values from 1 reply. Added a mock host test changing dimensions on each reply.
  - The first `SHOW` could return before window display and full-screen application. It now waits for showing, full-screen application and recording size and monitor. In the executable `WINDOW-PIXELS` returned 2560 1440 immediately after the first `SHOW` following `TRUE FULLSCREEN`.
  - Documented that Windows versions unable to set per-monitor-aware V2 (before 10 1703) report dimensions as for DPI-unaware programs.
  - Codex also noted that official descriptions do not establish delivery of `WM_DISPLAYCHANGE` for every display addition and removal. Task 1263 will check hardware delivery.
- External control checks (1263, 2026-11-22). A PowerShell script (`.work/1042/drive.ps1`, outside Git) sent the window the same requests as title bar and frame operations. Sigma read state every 0.1 seconds. Of 4 displays, index 2 used 150% scaling.
  - Resize gave 484 361, count +1.
  - Moving to the left display gave index 1, count +1.
  - Moving to the 150% display gave index 2, size 726 542 (1.5×), count +3 (move, dimensions and DPI).
  - Moving to the lower display gave index 3, size 319 229, count +3. Returning to the primary gave index 0, count +1.
  - Minimizing and restoring preserved size and count.
  - Maximizing gave 2512 1417, count +1. Restoring gave count +1.
  - Closing gave size 0 0, index -1, count +1. The next `SHOW` reopened at 200 120, count +1.
- Actual Tk window size (1264, 2026-11-22). When Tk displays the window, `WINDOW-PIXELS` returns its dimensions in physical pixels (implementer's proposal aligned with the `WINDOW-PIXELS` description and `DISPLAY-RECT` units).
  - As in 1260 pass the Tk window ID (`winfo id .`) to the host. Switch the thread to per-monitor-aware V2, call `GetClientRect` and restore the context (`windowSize` in `host_display.zig`, callback `window_size_fn`, primitive `GFX-WINDOW-PIXELS ( id -- w h )`).
  - Checks (Tk 8.6.18 with display 2 at 125%). On the primary the size was 320 200 and then 640 400 after `640 400 WINDOW-SIZE`, matching Tk `winfo width`. On the 125% display `WINDOW-PIXELS` gave 800 500 while Tk retained 640 400. Returning to the left display (100%) or primary gave 640 400 again. Before opening it returned 0 0.
  - At 1264 the 4 state words including `WINDOW-OPEN?` still described only the host window. Task 1298 made them describe Tk while selected, and 1326 made `WINDOW-CLOSE` close selected Tk windows too. `WINDOW-CHANGES` remains native-only and excludes Tk changes.
  - Changes after Codex review (no High, 3 Medium, 2 Low)
    - Calling `WINDOW-PIXELS` or `WINDOW-DISPLAY` after selecting `DISPLAY-TK` but before `SHOW` launched Tk. Added primitive `GFX-TCL? ( -- flag )` to check whether Tk is running before querying. Treat failed queries, e.g. after Tk exits, as absence of a window. Tests and the executable confirmed 0 0 and -1 after `DISPLAY-TK` before `SHOW` without launching wish.
    - If the thread context switch function exists but fails, units are unknown. Return no dimensions (0 0). When the function is absent (before Windows 10 1703), use values returned to DPI-unaware programs.
    - Removed an unsupported guarantee of never missing changes from the user documentation. Explained that the count and `DISPLAYS` list come from different times.
    - Each call queries Tk without caching the ID. The documentation notes higher latency than for the host's own window. Times per call follow (2027-01-01, tque 4680, microseconds, range of averages over 200 calls).

      | Word | Windows native | Windows Tk | Linux native | Linux Tk | macOS native | macOS Tk |
      | --- | --- | --- | --- | --- | --- | --- |
      | `WINDOW-PIXELS` | 0.14 | 41–50 | 0.1 | 98–113 | 0.2 | 55–92 (returns 0 0) |
      | `WINDOW-IMAGE-RECT` | 0.14 | 126–140 | 0.1 | 160–177 | 0.3 | 71–91 |
      | `WINDOW-DISPLAY` | 0.13 | 41–51 | 82–121 | 23–38 (returns -1) | 1259–1266 | 34–37 (returns -1) |
      | `WINDOW-OPEN?` | 0.14 | 38–47 | 0.1 | 111–124 | 0.2 | 37–38 |

      Native `WINDOW-DISPLAY` may take longer on Linux and macOS because each call opens an X connection or queries a child process respectively. No breakdown was measured.
- Display configuration changes (1268, 2026-11-22). With a window open on the primary, we read `WINDOW-CHANGES` and `DISPLAYS` every 0.25 seconds while the user changed the configuration.
  - Removing 1 display reduced `DISPLAYS` from 4 to 3 and increased `WINDOW-CHANGES` by 1 in the same read.
  - On reconnection `WINDOW-CHANGES` stayed unchanged in the read where `DISPLAYS` returned to 4, then increased by 1 on the next read (0.25 seconds later). Notifications can lag slightly behind list changes.
  - Changing another display's scale (150% → 100% → 125%) changed `DISPLAY-SCALE` and increased `WINDOW-CHANGES` by 1 in the same read each time.
  - `WINDOW-CHANGES` increased for all 4 changes. Rereading `DISPLAYS` after each increase caught all 4.
  - Checks excluded resolution changes and notifications preceding a list change (rereading still returns the old list). The user excluded resolution changes on 2026-12-08.
- Other gaps were intermediate readings while the user dragged a frame with the mouse and resolution changes (excluded by user decision on 2026-12-08).

- `WINDOW-DISPLAY` for Tk (1259) remains unsupported on macOS (-1). Aqua Tk identifiers differ from `CGWindowID` and cannot be passed to AppKit native window queries.
- Preliminary macOS query checks (1259, 2026-11-23). A command-line process on this Mac could call `CGGetActiveDisplayList` and `NSScreen.screens` before creating AppKit `NSApplication`. Only 1 built-in display was visible (display id 1, primary).
  - CoreGraphics `CGDisplayBounds` and NSScreen `frame` both reported 1710×1112. Current `CGDisplayMode` showed logical size 1710×1112 and pixel size 3420×2224, with `backingScaleFactor` 2. To follow the existing contract, convert `CGDisplayBounds` position and size to rendering pixels using that display's `backingScaleFactor` and apply the same scale to work area differences. NSScreen `visibleFrame` was (60, 0, 1650, 1074). CoreGraphics refresh rate was 60.0 Hz and NSScreen 60 Hz.
  - This single-display observation could not determine origin conversion across scales, external displays or mirroring, or display ID lifetime after connection changes. Connection changes had yet to be tested.
- Additional macOS implementation checks (1259, 2026-11-23). Retested with internal (ID 1, 2×) and external (ID 3, 1×) displays visible. `CGMainDisplayID` was 1. Internal NSScreen `frame` was (0, 0, 1470, 956), `visibleFrame` (0, 0, 1470, 923) and current mode 1470×956 points / 2940×1912 backing pixels / 60 Hz. External `frame` was (-1920, -324, 1920, 1280), `visibleFrame` (-1860, -324, 1860, 1280) and current mode 1920×1280 points / 1920×1280 backing pixels / 60 Hz.
  - Command-line Forth returned 2 from `DISPLAYS` and primary index 0 from `WINDOW-DISPLAY` for the shown native window. Each explicit display list refresh starts a short-lived probe child. AppKit can run without creating `NSApplication` but needs an autorelease pool per call, which we added. Identify the primary with `CGMainDisplayID`. `NSScreen.mainScreen` identifies keyboard focus.
  - For mixed scales, place the primary at (0,0). In CGDisplayBounds select the nearest unplaced screen with the longest shared edge. Break distance and edge ties by larger scale, then ID. Touching edges remain adjacent in rendering pixels. Convert offsets along an edge with the parent scale and gaps with the scale of the screen to the left or above. If scale differences cause overlap, select the smallest single-axis move resolving all overlaps with placed screens at once. Complex layouts may differ slightly from macOS relative positions because the algorithm performs no global layout optimization. Unit tests covered 2× to the right of a 1× primary, 1× on each side of a 2× primary, gaps, vertical offsets of a left screen, 3 displays touching at corners, 4 displays with 3 differently scaled screens below and placement surrounded on all four sides. We verified absence of overlap and preservation of already disjoint layouts. Hardware with a 2× primary and 1× display to its left yielded primary (0, 0, 2940, 1912) and external (-1920, 0, 1920, 1280), adjacent at x=0. The Forth executable returned `DISPLAY-RECT` primary (0, 0, 2940, 1912), external (-1920, 0, 1920, 1280) and `DISPLAY-WORK` primary (0, 66, 2940, 1846), external (-1860, 0, 1860, 1280). We compared probe results with `_spdisplays_displayID`, `_spdisplays_pixels` (rendering backing pixels), Hz in `_spdisplays_resolution` and `spdisplays_main` from `system_profiler -json SPDisplaysDataType`. IDs, rendering dimensions, 60 Hz and primary flags matched. system_profiler lacks desktop positions and work areas, preventing independent comparison of those values. On hardware the top edges aligned, yielding zero offset across scales. Nonzero offsets initially had unit test coverage only. The setup did not use mirroring. We later checked mirroring, list updates and ID lifetime after connection changes. HiDPI backing pixels equal logical points times backing scale and can differ from native panel pixels.
  - A follow-up review found that if the display membership reply exceeded the 1-second timeout, the next frame wait treated the delayed reply as an unknown line and failed valid rendering. Updated `readFrameStatus` to consume `DISPLAY` lines as normal replies and keep reading. A long-lived parent could see stale AppKit screen information, so the short-lived probe child now returns the list too. Limit the probe to 3 seconds and return an empty list on launch, response or validation failure. Hardware checks covered explicit refresh before opening a window and while showing one. Launching the probe 10 times on hardware yielded the same complete list every time. Unit tests covered protocol failures (incomplete replies, invalid IDs, rectangles, fractions, primary counts and extra data) and empty lists. Hardware acceptance of 1259 remained open pending refresh after physical connection, placement and scale changes, mirroring, ID lifetime and nonzero edge offsets across differently scaled displays.
- Mac hardware checks for connection and placement changes (1259, 2026-11-23). One Sigma process kept a native window open and logged `DISPLAYS`, `DISPLAY-RECT`, `DISPLAY-WORK`, `DISPLAY-SCALE`, `DISPLAY-HZ`, `DISPLAY-PRIMARY` and `WINDOW-DISPLAY` every 1 second. A separate Swift process simultaneously logged `CGGetOnlineDisplayList`, `CGDisplayBounds`, `CGDisplayMirrorsDisplay`, current mode and NSScreen `frame`, `visibleFrame` and `backingScaleFactor` every 1 second for comparison. The configuration included internal (ID 1, 2×) and external (ID 3, 1×, JH-105TF) displays. Every change appeared in the next `DISPLAYS` within 1 second.
  - Edge offset. Moving the external display upward gave CGDisplayBounds (-1920, -562, 1920, 1280) points and `DISPLAY-RECT` (-1920, -1124, 1920, 1280). The parent (primary, 2×) scaled the -562 point offset to -1124 and edges met at x=0. This confirmed a nonzero mixed-scale offset on hardware.
  - Resolution changes. At 1280×854 and 1600×1066 externally, `DISPLAY-RECT` gave (-1280, -1124, 1280, 854) and (-1600, -1124, 1600, 1066). The work area excluded 60 pixels for the left Dock. Both modes were 1× and `DISPLAY-SCALE` stayed 1/1.
  - Mirroring. CG marked the external display an inactive mirror of ID 1. NSScreen returned only 1 primary. `DISPLAYS` returned 1, primary (0, 0, 2940, 1912) and work area (120, 66, 2820, 1846) excluding the Dock now at primary left, matching visibleFrame (60, 0, 1410, 923). Disabling mirroring restored 2 displays. Mirrored screens count as 1 like NSScreen.
  - Disconnect and reconnect. Unplugging the external display reduced `DISPLAYS` to 1. macOS changed internal mode to 1710×1112 points, yielding primary (0, 0, 3420, 2224) and work area (120, 76, 3300, 2148), matching visibleFrame (60, 0, 1650, 1074). Reconnection restored internal mode 1470×956 points and the external display with the same CG ID 3 and index 1. The window remained on primary and `WINDOW-DISPLAY` stayed 0 throughout.
  - Window movement. Moving the window externally gave `WINDOW-DISPLAY` 1 and returning it gave 0.
  - `WINDOW-CHANGES` remained 0 on macOS as documented at the time. Task 1266 later added support.
  - Scale changes (later the same day). Switched modes using `CGConfigureDisplayWithDisplayMode` (`.forSession`). At external 960×640 points / 1920×1280 pixels (2×), CG gave (-960, -562, 960, 640) and visibleFrame width 906, with `DISPLAY-RECT` (-1920, -1124, 1920, 1280), `DISPLAY-WORK` (-1812, -1124, 1812, 1280) and `DISPLAY-SCALE` 2/1. Returning to 1× restored the original values. Setting primary to 1920×1200 (1×) gave primary (0, 0, 1920, 1200), work area (0, 30, 1920, 1170), `DISPLAY-SCALE` 1/1 and external edge offset -562 at parent scale 1. Returning to 2× restored the original values.
  - Removing the display holding the window. After moving externally with `WINDOW-DISPLAY` 1, unplugging caused macOS to move the window internally. `DISPLAYS` became 1 and `WINDOW-DISPLAY` 0. On reconnect macOS restored the window externally. `DISPLAYS` became 2 and `WINDOW-DISPLAY` 1. For about 1 second after disconnection CG retained the external display as inactive while NSScreen already reported the internal display's new size. Sigma logs showed no mixed intermediate state.
  - Display ID reuse. CGDirectDisplayID may reassign a disconnected monitor's ID to another monitor. An old `DISPLAYS` list could then report the removed monitor's index for a window on a different monitor. We changed Sigma's display identifier (`display_info.Display.id`) to store the CG ID in the low 32 bits and an FNV-1a digest of `CGDisplayVendorNumber`, `CGDisplayModelNumber` and `CGDisplaySerialNumber` in the high 32 bits (`displayKey` in `host_display_macos.zig`). Both the probe child and the AppKit child answering `WINDOW-DISPLAY` use this function. A different monitor fails to match and `WINDOW-DISPLAY` reports -1 as documented for displays absent from the last `DISPLAYS`. Two identical models without serial numbers remain indistinguishable. Unit tests verified that differing vendor, model, serial or CG ID prevents matching, `find` returns -1 and 64-bit values pass through the probe protocol. We found that `zig build test` omitted `host_display_macos.zig` tests and added them to the `main.zig` test list. Existing placement and protocol tests now run and passed. On hardware the updated executable reported 1 after moving externally, 0 after disconnection and 1 after reconnection, preserving matches for the same monitor. Another physical monitor was unavailable for testing. Current identifiers are internal vendor 1552 and model 41058, external vendor 19083 and model 4190, serial 16843009.

#### Implemented state notifications (1042, 2026-11-22, Windows)

Added focus, minimization and close requests using the same current-value queries. We implemented the recommended approach pending user confirmation.

| Word | Stack | Meaning |
| --- | --- | --- |
| `WINDOW-OPEN?` | ( -- flag ) | Whether the host's own window currently exists |
| `WINDOW-FOCUSED?` | ( -- flag ) | Whether it currently receives key input |
| `WINDOW-MINIMIZED?` | ( -- flag ) | Whether it is currently minimized |
| `WINDOW-CLOSES` | ( -- n ) | Number of times the user has closed the window during this run |

- Closing behavior remained unchanged. A user close removes the window and the next `SHOW` reopens it. A counter preserves close requests for the program to compare with its previous reading. Programmatic closure (`close` on exit) does not count. A marker in `wparam` of `WM_CLOSE` distinguishes it.
- Deferred close requests (1267, 2026-11-22, user decision) use `WINDOW-KEEP-OPEN ( flag -- )` and `WINDOW-CLOSE ( -- )`.
  - With `WINDOW-KEEP-OPEN` true, user requests (`WM_CLOSE`) increment `user_closes` and leave the window open except for the escape mechanism below. A program detects requests through changes in `WINDOW-CLOSES` and either calls `WINDOW-CLOSE` or continues. False (default) retains normal closure.
  - Escape mechanism. If the user requests closure again before the program reads `WINDOW-CLOSES` (`close_unseen`), close the window. `WINDOW-CLOSES` (primitive `GFX-WINDOW-CLOSES ( -- n )`) returns the count and marks it read under one host lock. Splitting these operations could misclassify an intervening request as read or unread (Codex finding). Other state words such as `WINDOW-OPEN?` leave this marker untouched. Disabling deferral (false) discards pending requests.
  - `WINDOW-CLOSE` invokes the same `close` as shutdown. Send a program-marked `WM_CLOSE` and wait up to 5 seconds for the window thread to finish, blocking Forth meanwhile. This does not count. The next `SHOW` reopens the window.
  - Callback `window_close_fn(ctx, what)` returns the count. Values 0 and 1 set `WINDOW-KEEP-OPEN` false and true, 2 means `WINDOW-CLOSE` and 3 means `WINDOW-CLOSES`. Settings reside in `State.gfx_window_keep_open` and host `keep_open` at runtime only. `closeAsked` in `host_window.zig` decides.
  - Checked via `.work/1267/drive.ps1` sending external `WM_CLOSE`. While reading counts, 1 request and then 2 consecutive requests kept the window open at counts 1 and 3. During `MS` with no reads, 2 requests left it open after the first and closed after the second at count 5. `WINDOW-CLOSE` closed it with count still 5. Restoring false closed on 1 request and gave count 6.
  - User-operated checks (1329, 2026-11-22, `.work/1329/keep.fs`). With deferral and reads active, 3 close button clicks and 2 Alt+F4 presses left the window open and advanced the count from 1 through 5. During 10 seconds without reads, 2 close clicks closed the window at count 7. A single Alt+F4 in full screen kept the window open (count 8). `WINDOW-CLOSE` closed it with count still 8. With deferral off, 1 close click closed it at count 9. Asked about text readability, full-screen corruption, accidental closure of other windows and unexpected behavior, the user reported no problems.
  - Checks excluded exits via taskbar or Task Manager and Windows shutdown (logoff). Those messages still use Windows default handling. The user excluded logoff on 2026-12-08.
  - Linux (1327, 2026-11-22). X windows now behave the same way. `closeAsked` in `host_window_linux.zig` counts `WM_DELETE_WINDOW` requests and preserves the window during deferral. `WINDOW-CLOSE` calls the shutdown `close` (stop the window thread and wait up to 5.2 seconds). The next `SHOW` recreates the thread and window. If timeout leaves the thread running, the next `SHOW` waits for it within its own deadline. After Codex review (no High, 2 Medium, 2 Low) we corrected this wait, ensured only `SHOW` sets image dimensions for `WINDOW-IMAGE-RECT` so the window thread cannot overwrite them with older dimensions, and fixed obsolete compatibility table entries.
    Checks on WSL used `.work/1327/wsl-keep.sh` to run the same `keep.fs` as Windows and send `WM_DELETE_WINDOW` at the same times. The window stayed while counts were read (1, 3), closed on the second request between reads (5), closed on `WINDOW-CLOSE` with count still 5 and closed after 1 request when deferral was off (6). Results matched Windows.
    Initial checks omitted actual window manager close button clicks, translation of the WSL window's Windows close button into X `WM_DELETE_WINDOW` and non-WSL Linux. The user later confirmed actual close button checks on 2027-01-01.
- Focus and minimization changes do not increment `WINDOW-CHANGES` (1041 decision). The 3 status words are lightweight enough for per-frame queries.
- Added `open`, `focused`, `minimized` and `closes` to `WindowState`. Primitive `GFX-WINDOW-FLAGS ( -- open focus minimized closes )` returns all 4 from 1 reply. Windows updates on `WM_SETFOCUS`, `WM_KILLFOCUS`, `SIZE_MINIMIZED` of `WM_SIZE`, `WM_CLOSE` and `WM_DESTROY`.
- Windows 11 checks included `zig build test` (“WINDOW-OPEN?, WINDOW-FOCUSED?, WINDOW-MINIMIZED?, and WINDOW-CLOSES tell of the host's window”). In the external operations above, focus was false immediately after opening. Minimizing set minimized true. Restoration set minimized false and focus true. Closing gave no window, focus false and close count 1. After the next `SHOW` the window existed with count still 1.
- Changes following Codex review (2026-11-22)
  - After a first `SHOW` timeout, one path could still report success before display and full-screen application. The window thread now announces opening only after display, full-screen application and size recording. Earlier timeout fails `SHOW` and destroys any late window. Added a test pausing after display (“the Windows window that is shown too late is destroyed and not told as opened” in `host_window.zig`).
  - Corrected the user guide's guarantee of focus in full screen. The system may deny attempts to obtain key focus.
  - Added missing Windows-side update tests. Extracted close counting and state on destruction into `countClose` and `windowDestroyed` for tests in `host_window.zig`. `graphics_test.zig` also verifies a single host query per word.
- Initial gaps included user close clicks and Alt+F4 (the script sent the same `WM_CLOSE`), full-screen focus, losing focus to another window and minimization in full screen. The user later verified the close button and Alt+F4 including full screen in 1329. At this stage Tk, Linux and macOS returned false and 0 pending implementation.

### 9.3 Viewport and coordinate conversion

Proposed policies are fit-aspect, integer-fit, native and stretch. Specify margin color and nearest/linear sampling. Expose original image and actual display rectangle separately. When even 1× cannot fit in integer-fit mode, propose explicit selection of downscaled fit to preserve the integer scaling guarantee unless requested otherwise.

Convert input from physical client coordinates to positions in the display rectangle and then to original image coordinates. Preserve existing window_layout conversion, out-of-range coordinates and button events in margins. Keep MOUSE/MOUSE-EVENT notifications active. Return outside metadata in the new conversion API. Avoid changing a click by clamping into the image. Use DPI and rectangle from one generation and specify boundary rounding through image tests.

#### Viewport and scaling implementation (1040, 2026-11-22, Windows)

Implemented 3 proposed policies corresponding to fit-aspect, integer-fit and stretch. We used the recommended approach pending user confirmation.

| Word | Stack | Meaning |
| --- | --- | --- |
| `WINDOW-FIT` | ( n -- ) | 0 selects the largest aspect-preserving fit (existing default), 1 the largest integer scale that fits, 2 the entire window |
| `WINDOW-IMAGE-RECT` | ( -- x y w h ) | Current image rectangle within the drawable area |

- When 1× cannot fit at integer scale (window smaller than image), use the same placement as 0. We chose automatic fallback over section 9.3's proposed explicit downscale mode.
- Derive mouse coordinates from the same rectangle as rendering (`fitted` in `host_window.zig`). Every layout reports image pixels. Preserve out-of-range values outside the image without clamping as before.
- Components include `Fit` and `placeFit` in `window_layout.zig` (tested OS-independent calculations), host callback `window_fit_fn`, `WindowState.view`, primitives `GFX-WINDOW-FIT ( n -- )` and `GFX-WINDOW-VIEW ( -- x y w h )`. The core also retains settings (`State.gfx_window_fit`, runtime only). Without a host callback just retain the setting without error as for `FULLSCREEN`.
- Windows 11 checks included `zig build test` (`placeFit` tests and “WINDOW-FIT tells the host how to lay the image out, and WINDOW-IMAGE-RECT where it is”). Showing a 200×120 image in a 700×500 window, the executable gave `WINDOW-IMAGE-RECT` 0 40 700 420 for 0, 50 70 600 360 for 1 and 0 0 700 500 for 2. An external script (`.work/1040/look.ps1`, outside Git) simultaneously read pixels at the center, left edge, top edge and inside and outside the integer rectangle corners. Each placement showed the expected image color (`$204060`) or black.
- Changes following Codex review (2026-11-22)
  - Changing `WINDOW-FIT` left stationary mouse pixel coordinates and IME candidate placement stale. Notify the window thread via `wm_fit`, redraw, recompute pixels from the last pointer position and reposition the IME. Recompute mouse pixels after resizing too. Extracted `placeMouse` and tested all 3 placements and points outside the image.
  - `WINDOW-IMAGE-RECT` derives from dimensions and placement at query time. Documented that immediately after changes the redraw may still be pending, and minimized windows use the previous dimensions.
- `MOUSE` checks (1273, 2026-11-22, external mouse script `.work/1273/drive.ps1`). For a 200×120 image we held the pointer at 60 80 in the drawable area, changed `WINDOW-FIT` through 0, 1 and 2 and read `MOUSE`.
  - Primary (700×500) gave 17 11, 3 3 and 17 19, matching `placeMouse` tests.
  - Moving to the 125% display (875×625) gave 13 6, 5 2 and 13 15. `WINDOW-IMAGE-RECT` values were 0 50 875 525, 37 72 800 480 (4×) and 0 0 875 625.
  - Full screen (1920×1080) gave 0 8, 0 8 and 6 8. `WINDOW-IMAGE-RECT` for 0 and 1 gave 60 0 1800 1080 (9×), and for 2 gave 0 0 1920 1080.
  - All matched values calculated from the `WINDOW-IMAGE-RECT` rectangle. This also verified changes after updating placement without moving the mouse.
  - In the first run only primary values differed (4 10, -12 2 and 4 18). We suspect window movement after positioning the pointer 0.7 seconds after opening (hypothesis, cause not investigated). A second run positioning it twice at 0.5 seconds and 1 second matched.
- Tk windows (1284, 2026-11-22). `WINDOW-IMAGE-RECT` also returns a rectangle for Tk. `WINDOW-FIT` has no effect on Tk (implementer's proposal approved by the user on 2027-01-01).
  - Tk photo images support only integer enlargement and subsampling every n pixels (`sigma_fit` in `sigma_tk.tcl`). The largest aspect-preserving fit (0) and stretching across the window (2) require noninteger scales and are omitted. Tk retains centered aspect-preserving integer scaling and subsamples when the window is smaller than the image.
  - Tcl procedure `sigma_view_rect` returns the displayed copy's position and size and the label size in Tk units. `(TK-IMAGE-RECT)` converts to `WINDOW-PIXELS` physical pixels (`x pw cw */`). Avoid querying inactive Tk. Return 4 zeros when hidden.
  - Checks (`.work/1284/tk-rect.fs`, 200×120 image, Tk 8.6.18) returned `50 70 600 360` (3×) in a 700×500 window, `62 87 750 450` on the 125% display (875×625 pixels) and `25 15 100 60` (every 2 pixels) in a 150×90 window. All `WINDOW-FIT` values gave identical results. Simulated motion at label location 350 250 produced `MOUSE` 100 60 on both displays. After hiding the window or `TCL-STOP` the rectangle was 4 zeros.
  - Changes after Codex review (no High, 2 Medium, 2 Low). Return the entire copy rectangle even when larger than the label, matching `sigma_mouse` and `sigma_ime_apply` placement. `(TK-N)` reads a minus sign for negative locations. Read window size between 2 Tk queries. If the replies differ repeat the entire operation up to 3 times and use the last value if still different. The usual total is 3 Tk queries.
  - Actual mouse checks (2027-01-01, user operation, tque 4672, Tk 8.6.18 and 2560×1440 at 100%). `MOUSE` matched targets both full-screen and after resizing. All 969 reads during resize returned values. Only 13 rectangle rows differed from calculation and each matched again on the next row. We found and fixed a full-screen startup bug where the first image retained `WINDOW-SIZE` dimensions. Because size notifications arrive before mapping, refit on mapping too (`tests/scripts/check-tk-fullscreen.fs`, tque 4698). macOS (Tk 9.1.0) and Linux (Tk 8.6.17, GNOME) showed no such bug even before the fix and retained the same image size afterward.
  - Actual Tk buttons and Japanese input conversion (2027-01-01, user operation, tque 4679). Minimizing, restoring and closing changed `WINDOW-MINIMIZED?`, `WINDOW-OPEN?` and `WINDOW-CLOSES` as expected (Windows, Tk 8.6.18 and macOS 27.2.1, Tk 9.1.0. `WINDOW-KEEP-OPEN` retention tested only on Windows). Windows Japanese input committed “日本語” in a `GUI-FIELD` input field and allowed cancellation with Esc. The composition text appeared in the field and candidates nearby.
- Interpolation when scaling a window image (1272, 2026-11-22) uses `WINDOW-SMOOTH ( flag -- )`. The user decided to add it, its name and initial value (false). The user approved the implementer's method on 2027-01-01.
  - Each output pixel averages the image area it covers (area averaging in `smoothRows` in `window_layout.zig`, integer arithmetic only). With noninteger enlargement every source pixel has equal size and only boundary pixels mix colors from both sides. Downscaling averages each covered region. Integer scaling yields the same pixels as nearest-neighbor sampling, so retain the existing path there.
  - Bilinear interpolation (blending 4 surrounding pixels by distance) would blur the whole image on enlargement and skip rows or columns when downscaling. The goal is more legible text and fine lines at noninteger scales.
  - The window already generates pixels at output size and passes them unchanged to GDI in row bands (`drawScaled`). Switch the pixel generation method. Cache 2 horizontally scaled rows and add them with vertical weights. Working storage costs 32 bytes per pixel of output width (3 colors × (2 rows of 16-bit values + 1 row of 32-bit values) and 2 32-bit column bounds). Keep allocated memory when width decreases. Fall back to nearest-neighbor drawing on allocation failure.
  - The callback is `window_smooth_fn`, the primitive `GFX-WINDOW-SMOOTH ( flag -- )` and the settings `State.gfx_window_smooth` and host `smooth_on` (runtime only, excluded from dictionary images).
  - Checks (`.work/1272/look.ps1`, screen pixel reads). Enlarging 4 black/white columns to 610 pixels (152.5 pixels each) made pixel 152 black for false and 0x808080 for true. Pixel 457 behaved likewise and other pixels were identical. Reducing 1200 black/white columns to 600 pixels made all black for false and all 0x808080 for true. At 4 columns to 600 pixels (150×) boundaries stayed black and white even with true.
  - Rendering time (1289, 2026-11-22, [measurement record](../measurements/2026-11-22-window-smooth-windows.json)). Each iteration changed 1 pixel, invoked `SHOW` and waited via `WINDOW-PAINT-WAIT` in a release build (`-Doptimize=fast -Dcpu=baseline`). Values are medians of 20 averages of 200 frames each (ms). We took no per-frame timings. `WINDOW-PAINT-WAIT` returns after submitting the entire image to GDI, before painting margins.

    | Display | False (nearest neighbor) | True (average) |
    | --- | --- | --- |
    | 320×200 to 960×600 (3×, integer) | 0.31 | 0.31 |
    | 320×200 to 700×437 (2.1875×) | 0.21 | 1.48 |
    | 320×200 to 1700×1000 (stretched) | 0.80 | 2.52 |
    | 640×400 to 1600×1000 (2.5×) | 0.77 | 4.75 |
    | 1280×800 to 700×437 (downscaled) | 0.28 | 5.63 |

    Integer scaling follows the same path in both modes and takes the same time. Otherwise, true takes 3–20 times as long as false. In these tests the 200-frame average stayed below 6 ms (one frame at 60 Hz takes 16.7 ms). Individual frame times are unknown. In an unoptimized build (`zig build`), true took 5–22 ms for the four noninteger cases.
  - Reducing division (1292, 2026-11-22, [measurements](../measurements/2026-11-22-window-smooth-faster-windows.json)). Two changes were made. Instead of dividing for each pixel on every row to find which source columns each display column covers, `Smooth.begin` now computes and caches those ranges once per change in the pair of widths. `Reciprocal` replaces color division with multiplication by a reciprocal, yielding the same quotient for dividends below 2^31. Output pixels remain unchanged. Added tests compare the result with direct division for 12 sizes and 3 band heights, and compare reciprocal quotients with division.

    | Display | False | True (before) | True (after) |
    | --- | --- | --- | --- |
    | 320×200 to 960×600 (3×, integer) | 0.31 | 0.31 | 0.31 |
    | 320×200 to 700×437 (2.1875×) | 0.21 | 1.47 | 0.93 |
    | 320×200 to 1700×1000 (stretched) | 0.79 | 2.51 | 1.96 |
    | 640×400 to 1600×1000 (2.5×) | 0.77 | 4.70 | 3.00 |
    | 1280×800 to 700×437 (downscaled) | 0.28 | 5.54 | 4.25 |

    Using the same method (200-frame average in milliseconds), the after column gives the median of 20 values from two processes. The before column gives the median of 10 values measured immediately afterward with the previous build. True took 20–40% less time for the four noninteger cases. The individual contributions of the two changes were not measured.
  - Other displays, scale factors, full screen and large images (2027-01-01, tque 4673, [measurements](../measurements/2027-01-01-window-fit-displays-windows.json)). Displays were 1920×1080 (100%), 1920×1280 (150%) and 2560×1440 (100%).
    - Screen pixels were checked with `WINDOW-FIT` 0, 1 and 2 on 200×120 and 3840×2160 images, and with `WINDOW-SMOOTH` false and true on a seven-column stripe pattern. All 8 scenes matched calculations in windowed mode on all three displays and in full screen on both 100% displays. Windows 11 rounding of the lower window corners was disabled for comparison. Another always-on-top program covered the bottom of the 150% full-screen display, so only the exposed points could be matched.
    - Timing (same method as 1289, median in milliseconds). The same five cases took 8–21% longer on this date than on 2026-11-22. Do not compare the new values below directly with the earlier tables.

    | Display | False | True |
    | --- | --- | --- |
    | 320×200 to full screen 1920×1080 | 0.99 | 2.77 |
    | 1280×800 to full screen 1920×1080 | 1.11 | 9.07 |
    | 1280×800 to full screen 1920×1280 (150%) | 1.25 | 6.68 |
    | 1280×800 to full screen 2560×1440 | 1.82 | 10.4 |
    | 1920×1080 to full screen 2560×1440 | 2.32 | 14.5 |
    | 2560×1440 to 1700×1000 window (downscaled) | 1.95 | 19.8 |
    | 3840×2160 to full screen 2560×1440 (downscaled) | 4.53 | 36.5 |
    | 7680×4320 to 1700×1000 window (downscaled) | 10.8 | 86.5 |

    With true, downscaling images of 2560×1440 or larger took more than one 60 Hz frame (16.7 ms) on average. With false, even the largest image tested, 7680×4320, took less than 12 ms.
- The user ruled out centering at original size, a word for changing the margin color and a word for converting window coordinates to image pixels (1272).
- The possibility of the window moving just after opening (first run above) was checked on 2027-01-01 (tque 4678). In 12 openings on a display scaled to 100%, position and size remained stable for about 2.3 seconds after display. The cause of the first-run discrepancy remains unknown.
- Tk, Linux and macOS only remember the `WINDOW-FIT` setting. `WINDOW-IMAGE-RECT` returns a rectangle under Tk. Native Linux and macOS windows do not implement it.

### 9.4 Frame presentation

Proposed FrameRecord fields include id, window generation, accepted/rendered/presented/dropped/failed, source-owned-copy, timestamp-valid and error. Consider explicit submit/query/wait operations while preserving the existing SHOW contract. Treat request acceptance, rendering completion and actual presentation as distinct capabilities. If the OS provides no presentation timestamp, an estimate cannot establish success.

Under this proposal submit owns a copy of the screen image when it returns, allowing the main thread to modify or free the source. Bound pending frames and choose a reject/latest policy. With latest, retain a terminal dropped state for displaced frames so waits cannot remain pending forever. Determine copy limits and costs during implementation.

On window destruction or display mode changes, finalize pending frames and wake waiters before freeing images. Distinguish a vertical sync request from actual support. Sixty successful clock waits do not prove presentation of 60 frames.

#### Frame presentation implementation (1043, 2026-11-22, Windows)

`SHOW` remains unchanged. The implementation adds counters and wait words in place of the proposed FrameRecord (per-frame id and state, submit/query/wait). It follows the recommended approach pending user review.

| Word | Stack | Description |
| --- | --- | --- |
| `WINDOW-FRAMES` | ( -- shown painted-through ) | Number of images `SHOW` has submitted to the window and number submitted as of the last paint |
| `WINDOW-PAINT-WAIT` | ( ms -- flag ) | Wait up to ms for the window to paint the image from the last `SHOW` |
| `VSYNC-WAIT` | ( -- flag ) | Wait for the next display refresh (system composition) |

- Request acceptance occurs when `SHOW` returns. As before, the host holds a copy and the source may then change. Painting is complete when the two `WINDOW-FRAMES` counts match or `WINDOW-PAINT-WAIT` returns true. Actual presentation is unobservable, so no word guarantees it. `VSYNC-WAIT` only follows the compositor cadence.
- Only the latest image remains pending. As before, when submissions outpace painting, newer images replace earlier ones. No word reports replacements because they are not counted. There is no terminal state per frame.
- `WINDOW-PAINT-WAIT` returns false immediately without a window, or on the next check if the window closes during a wait. Minimized windows do not paint, so the wait times out and returns false.
- Neither keys nor Ctrl+C interrupt `WINDOW-PAINT-WAIT` or `VSYNC-WAIT`. Both have time limits. `WINDOW-PAINT-WAIT` uses the requested duration (up to 60000 ms) and `VSYNC-WAIT` uses 0.1 seconds. Since `DwmFlush` has no timeout, a dedicated thread calls it and the Forth thread waits up to 0.1 seconds for completion. After a timeout, `VSYNC-WAIT` immediately returns false until that `DwmFlush` returns.
- Components include `frames_shown` and `frames_painted` in `WindowState`, host hook `window_wait_fn` and primitives `GFX-WINDOW-FRAMES`, `GFX-FRAME-WAIT ( ms -- flag )` and `GFX-VSYNC-WAIT`. The Windows host counts submissions in `show`, records the count at paint time in `WM_PAINT` and signals an event. `VSYNC-WAIT` resolves and calls `DwmFlush` from `dwmapi.dll` at runtime.
- Checks on Windows 11 with a 59.951 Hz primary display included `zig build test` (“WINDOW-FRAMES, WINDOW-PAINT-WAIT, and VSYNC-WAIT tell of the images the window was given and drew” tests wait boundaries with a simulated host that delays painting). In the executable, `WINDOW-PAINT-WAIT` returned false before opening a window and true after the first `SHOW`, with counts 1 1. Immediately after 30 `SHOW` calls without waiting, counts were 31 22 (painting had only partly caught up), then 31 31 after `WINDOW-PAINT-WAIT` and 61 61 after another 30 calls each followed by `WINDOW-PAINT-WAIT`. All 120 `VSYNC-WAIT` calls returned true in about 1993 ms total (indicative only, with other apps running, versus 2000 ms at 60 Hz).
- Responses to Codex review (2026-11-22, 1 High, 4 Medium, 1 Low)
  - High. `VSYNC-WAIT` called `DwmFlush` directly, blocking the Forth thread until return. A dedicated thread now makes the call and the wait is limited to 0.1 seconds. Documentation now states that the loop follows the system composition cadence and the system selects the display, replacing the claim that it follows `DISPLAY-HZ`.
  - Medium. Every `WM_PAINT` previously marked the latest image as painted. This now requires all four conditions to hold. The window is not minimized, an image exists, painting succeeded and the Windows paint region covers the entire image rectangle (`paintedWhole`, tested).
  - Medium. Splitting `WINDOW-PAINT-WAIT` into 50 ms chunks in Forth distorted the total duration. The host now sets one deadline for a single wait. Since the status lock may wait for painting, documentation says “up to approximately ms.”
  - Medium. Closing the window during a wait left the remaining timeout running. Destruction now wakes waiters. This also removed busy waiting in Forth when there is no window.
  - Medium. `dwmapi.dll` previously loaded by name alone. Loading is now restricted to the system directory (`LoadLibraryExW` and `LOAD_LIBRARY_SEARCH_SYSTEM32`). The same applies to `user32.dll` and `shcore.dll` in `host_display.zig`.
  - Low. Removed the incorrect claim that callers can determine the number of replaced images.
- Responses to the second Codex review (2026-11-22, no High, 3 Medium, 1 Low)
  - A subsequent `VSYNC-WAIT` could receive the completion signal of a timed-out call. Completion is now signaled under the same lock that stores the result. The next call clears the signal under the same lock that marks it running.
  - Normal band-by-band painting ignored failures. Even one failed band now prevents counting the image as painted (`band_failed`).
  - The `WINDOW-PAINT-WAIT` timeout bounds the wait alone. The status lock can block while the window paints one image. User documentation now explains this and no longer claims the entire call takes at most one minute.
  - Documentation now limits the composition cadence claim to periods when `VSYNC-WAIT` returns true. False provides no synchronization.
- Minimize and close checks (1276, 2026-11-22, external automation script `.work/1043/drive.ps1`). While minimized, `300 WINDOW-PAINT-WAIT` returned false after about 310 ms and the painted count stayed constant (only submissions increased from 5 to 8). After restoration the next `WINDOW-PAINT-WAIT` immediately returned true and the counts matched. After closing it immediately returned false.
- Checks outstanding at the time of 1276 included prompt wakeup on close during a wait, `DwmFlush` unavailable or taking over 0.1 seconds, `VSYNC-WAIT` cadence after moving across displays with different refresh rates, partial window repaint and actual on-screen presentation. Close during wait and cadence were later checked in 1276. The user chose to skip testing on a real system without `DwmFlush` on 2026-11-23 ([Windows records](../validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md)). Tk then reused native frame values until 1300 changed them to 0/0 and false. Native Linux frame words were implemented in 1301. Testing on Linux hardware in 1303 reproduced the lack of Tk support. Frame numbers, completion notifications and timed waits remain unimplemented there. Neither native nor Tk on macOS supports waiting, and Tk hardware checks remain in 1304.


## 10. Drawing (1044–1046)

Proposed clipping uses a half-open rectangle [x0,x1)×[y0,y1) per destination image. Store the intersection with the image bounds. An empty rectangle disables drawing. List the affected operations including PSET, lines, fills, text, copies and rotated transfers. Validate COPY input separately from clipping output. Restore each image's clip when switching images and discard it on FREE.

### 10.1 Clipping implementation (1044, 2026-11-22)

Implemented the proposal above (a half-open rectangle per destination image, intersected with the image, with no drawing for an empty rectangle). This follows the recommended approach pending user review.

| Word | Stack | Description |
| --- | --- | --- |
| `CLIP!` | ( x y w h -- ) | Set the drawable region of the destination image |
| `CLIP@` | ( -- x y w h ) | Return the drawable region (the entire image by default) |
| `NO-CLIP` | ( -- ) | Enable drawing over the entire image |

- All nine core pixel writers support clipping. They are `GFX-PSET`, `GFX-HLINE`, `GFX-CLS`, `GFX-COPY`, `GFX-TILEMAP`, `GFX-INDEXED`, `GFX-RGB`, `GFX-ROW-SHIFT` and `GFX-ROW-COLOR`. Library words for lines, rectangles, circles, text, `PUT-IMAGE`, sprites and similar operations draw through these primitives and inherit clipping.
- `CLS` clears only the drawable region. `PAINT` tests fill colors only inside it to avoid endless attempts to spread beyond the boundary.
- `GFX-ROW-SHIFT` rotates rows across the entire rectangle but writes only pixels inside the drawable region.
- Copy operations validate the input (source) range separately from clipping the output. The source image's `CLIP!` has no effect.
- The screen stores its clip in `State.gfx_clip`, pooled images in `Slot.clip`. The stored region is restricted to the image bounds. A region equal to the entire image clears the setting. `GFX-INIT` clears the screen setting and `FREE-IMAGE` clears the corresponding image setting. These runtime settings stay out of dictionary images.
- Clipping does not affect reads (`GFX-PGET`, `GFX-PIXEL`, copy sources), display or saving (`SHOW`, `SAVE-PNG`, etc.).
- Checks included `zig build test` (“CLIP! keeps the drawing words inside a part of the image drawn on” and “each image has its own CLIP!, and a new image has none” in `graphics_test.zig`, and “CLIP! keeps the game words' drawing inside a part of the image” in `game_test.zig`). In the executable, counting pixels after `LINE`, `RECT`, `FILL-RECT`, `CIRCLE`, `FILL-CIRCLE`, `TEXT` and `PAINT` on a 64×40 image with a 20×12 `CLIP!` confirmed no changes outside the region. Inside it, `FILL-RECT`, `FILL-CIRCLE` and `PAINT` changed all 240 pixels, `LINE` changed 17 and `TEXT` changed 33.
- Responses to Codex review (2026-11-22, no High, 1 Medium, 2 Low)
  - Scaled copies with a rectangle origin near the minimum cell value drew nothing even when pixels were drawable. Subtracting the left edge of the drawable region from the origin overflowed a cell. This calculation now uses 128 bits and has a regression test.
  - Added tests for overlapping copies within one image clipped by `CLIP!` (right, left and flipped), ignoring the source image's `CLIP!`, and `PAINT` with no drawable area.
  - Updated both English and Japanese descriptions of `CLS` and `GFX-CLS` to qualify “entire image” when `CLIP!` restricts clearing to the drawable region.
  - Codex found no issues with drawing path coverage, `Clip.of` and index calculations, row shifts, image and setting lifetimes or `PAINT`.
- Interaction with other libraries (1321, 2026-11-22). Tests verified behavior and user documentation records it. No code changed.
  - `DRAW-SPRITES` counts sprites per row in Forth before drawing (`(DRAW-LIMITED)` in `game.fs`), ignoring `CLIP!`. Sprites outside the drawable area still count toward that row's limit and may prevent later sprites from drawing on that row, just like sprites outside the image. Tests confirm that horizontal and vertical clipping preserve the selection of sprites on rows inside the region.
  - GUI words in `gui.fs` do not use `CLIP!` directly. Drawing goes through the image words and follows the destination image's `CLIP!`. `GUI-ASK`, `GUI-MESSAGE`, `GUI-CHOOSE` and `GUI-CHOOSE-XT` switch to the screen and use its `CLIP!`. Forth computes mouse hit areas independently, so even invisible buttons receive clicks. `CLIP@` retains the same value across GUI calls.
  - `zig build test` also passed on Linux under WSL.
  - `zig build test` also passed on physical macOS 27.2.1 (arm64) hardware (2026-11-23, `592e5a3`, Zig 0.17.1, core 1193 passed and 10 skipped, host 170 passed and 21 skipped, 0 failures. Skipped tests run only in builds that exclude features). All six `CLIP!` tests passed, including GUI and `DRAW-SPRITES` interactions (1308).
- Performance impact remained to be measured (1306). See the subsequent [performance measurements](../validation/DRAWING_SPEED_VALIDATION.md) in 1306.


### 10.2 Per-pixel alpha implementation (1046, 2026-11-22)

Implemented the first proposal below (straight RGBA8 storage preserving existing RGB values). The alternative of separate formats per image was dropped. This follows the recommended approach pending user review.

| Word | Stack | Description |
| --- | --- | --- |
| `IMAGE-KEEP-ALPHA` | ( flag -- ) | Whether `LOAD-IMAGE` retains file alpha in pixels (off by default) |
| `IMAGE-MODE` 4 | | Composite each pixel using its own alpha (source-over) |
| `IMAGE-MODE` 5 | | Composite using pixel alpha × `IMAGE-ALPHA` ÷ 255 |
| `GFX-ALPHA-PSET` | ( x y a -- ) | Set alpha for one destination pixel |
| `GFX-ALPHA-CLS` | ( a -- ) | Set uniform alpha over the drawable region of the destination |
| `GFX-IMAGE-ALPHA@` | ( img x y -- a \| -1 ) | Read alpha for one pixel of any image |

- The internal format remains 32-bit `0xAARRGGBB` with unpremultiplied color. Previously alpha was always 255. Only pooled images may have pixels with alpha other than 255.
- Results remain unchanged for `GFX-PGET` and `GFX-PIXEL` (return color only), color keys (compare color only), compositing modes 0–3 (ignore alpha, modes 1–3 produce opaque results), saving with `SAVE-PNG` and similar words (write color only, discard alpha), and `LOAD-IMAGE` without `IMAGE-KEEP-ALPHA`.
- Compositing for modes 4 and 5 uses a for source pixel alpha in mode 4 and a × `IMAGE-ALPHA` ÷ 255 in mode 5.

  | Destination pixel | Result alpha | Result color |
  | --- | --- | --- |
  | Opaque (255) | 255 | (source × a + destination × (255−a)) divided by 255, rounded to nearest |
  | Alpha d | a + d × (255−a) ÷ 255 | Weighted average of source and destination with weights a and d × (255−a) ÷ 255 |
  | a = 0 | Unchanged | Unchanged |
  | a = 255 | 255 | Source color |

  As in other modes, color-keyed pixels are excluded before compositing. `sourceOver` in `graphics_images.zig` performs the calculation and has tests. Premultiplied values serve only as weights during calculation and are never stored.
- The screen (the `GFX-INIT` image) always stays opaque. Copies (including mode 0) and tilemaps set alpha to 255 for screen writes. `GFX-ALPHA-PSET` and `GFX-ALPHA-CLS` return -278 (INVALID IMAGE HANDLE) for the screen. Pixels sent to host windows therefore retain alpha 255 as before, avoiding per-OS checks.
- Loading retains pixel alpha directly from PNG alpha channels (gray + alpha, RGBA), `tRNS` (palette entry alpha or single color) and BMP alpha masks. When `IMAGE-KEEP-ALPHA` is false, values below 128 map to the transparent color and others become opaque as before. A separate core primitive `GFX-IMAGE-LOAD-ALPHA ( c-addr u -- img ior )` preserves the meaning of `GFX-IMAGE-LOAD` arguments.
- Interaction with `GFX-RGB` from 1000 remains unchanged. `GFX-RGB` ignores the fourth byte and writes opaque pixels.
- Checks included `zig build test` (“sourceOver puts a pixel over another by its alpha” in `graphics_images.zig`, “IMAGE-MODE 4 and 5 put each pixel over by its own alpha, and the screen stays opaque” in `graphics_images_test.zig` and “IMAGE-KEEP-ALPHA makes LOAD-IMAGE keep the file's alpha in the pixels” in `load_image_test.zig`). Existing image tests (loading all file types, modes 0–3) passed unchanged.
- Responses to Codex review (2026-11-22, no High, 1 Medium, 4 Low)
  - Using `key` -2 in `GFX-IMAGE-LOAD` to preserve alpha changed the meaning of -2 under the old rule that negative numbers mean black. A separate primitive `GFX-IMAGE-LOAD-ALPHA` restores the original `GFX-IMAGE-LOAD` behavior.
  - User documentation now limits “128 gives an even mix” to opaque destinations, explains that `0 GFX-ALPHA-CLS` makes the entire image transparent only without `CLIP!`, and corrects the error number to -278.
  - Added tests for mode 5 rounding, modes 1–3 with alpha in both images (opaque results with unchanged colors), screen copies with flipping, scaling and transparent color (screen remains opaque), and moving pixels of different alpha within one image.
  - Codex found no issues with screen opacity, compositing math, loading without retaining alpha, saving or display.
- Existing words that ignore alpha (Codex review). Sprite drawing and GUI image copies use mode 0, and `PIXEL-HIT?` checks only the color key. Even zero-alpha pixels are drawn and participate in hit testing. Text blends colors without considering destination alpha and writes opaque pixels. Task 1281 will decide whether to add alpha support here.
- At this point the implementation lacked alpha PNG saving, scaling interpolation and alpha-aware drawing words. The user later requested SAVE-PNG-ALPHA/GFX-SAVE-PNG-ALPHA, which were added and verified in 1339. See [specification and validation](../development/PNG_ALPHA_SAVE.md). On 2026-11-23 the user ruled out scaling interpolation (1340) and drawing words (1341), as described below.
- BMP alpha (1322, 2026-11-22). Test files already included a BMP with an alpha mask (`src/tests/images/argb32_v5.bmp`, 32-bit, version 5 header, mask `FF000000`). An added `IMAGE-KEEP-ALPHA` test checks top-row alpha values of 0, 200, 100 and 255 and colors matching the file. A 32-bit BMP without a mask (`xrgb32.bmp`, fourth byte 0) becomes opaque (255). No implementation changes. `zig build test` also passed on Linux under WSL.
  - `zig build test` also passed on physical macOS 27.2.1 (arm64) hardware (2026-11-23, `592e5a3`, Zig 0.17.1, core 1193 passed and 10 skipped, host 170 passed and 21 skipped, 0 failures. Skipped tests run only in builds that exclude features). Seven alpha tests passed including BMP loading with `IMAGE-KEEP-ALPHA` (1313).
- Appearance in real artwork (smoke and outlines) and performance remained to be checked. Appearance was later checked in 1310 ([pixel comparison](../validation/ALPHA_VISUAL_VALIDATION.md)).


### 10.3 Rotation and arbitrary scaling implementation (1045, 2026-11-22)

The angle and arithmetic choice in the proposal below was resolved in favor of integers (fixed point). Implementation follows the recommended approach pending user review.

| Word | Stack | Description |
| --- | --- | --- |
| `COPY-ROTATED-RECT` | ( src sx sy w h cx cy angle100 xscale1000 yscale1000 -- ) | Rotate a rectangle and draw with independent horizontal and vertical scales |
| `PUT-ROTATED` | ( src cx cy angle100 scale1000 -- ) | Rotate the entire image and draw with a uniform scale |
| `IMAGE-SMOOTH` | ( flag -- ) | Whether to blend the four surrounding pixels (off by default) |

- Angles are clockwise in hundredths of a degree. Any cell value is valid and reduced modulo one turn. Scales are in thousandths (1–64000, with zero, negative values or values above 64× giving -24). Runtime arithmetic uses no floating point. Sine and cosine come from a compile-time table for 0–90 degrees in one-degree steps (integers scaled by 2^30), with linear interpolation for hundredths of a degree. Quarter turns are exact. Tests bound the interpolated sine error to 4 in 100000.
- Map each destination pixel back to its source position by inverse rotation and scaling. Positions use 128-bit integers with 31 fractional bits. Each pixel step adds fixed increments to both the quotient and remainder of division. This produces exactly the position from evaluating the full expression regardless of where the row begins (which depends on `CLIP!`). Scan the intersection of `CLIP!` and a square covering the rectangle's possible extent. The half side of this square is the sum of the horizontal and vertical distances from the center pixel to the edge, each scaled independently. Use w/2 + 2 for width and the analogous height term to allow for asymmetric even widths and interpolation reaching one pixel past the edge.
- Align the center of the rectangle's pixel at w/2 h/2 (rounded down) with the center of pixel cx cy. At angle 0 and scale 1000 the result matches `COPY-RECT` at cx−w/2, cy−h/2.
- Round positions down to pixels. At integer magnifications, preserving the center of the middle pixel extends the enlarged image one extra pixel toward the upper left (at 2× the central pixel spans cx−1 through cx).
- Interpolation (`IMAGE-SMOOTH`) blends the four surrounding pixels with proximity weights in units of 1/256. Multiply colors by alpha before summing and divide at the end (premultiplication only during calculation). Pixels outside the rectangle or image and color-keyed pixels count as zero alpha to prevent color bleeding. Skip results with zero alpha.
- Without interpolation, apply the same rules as `COPY-RECT` to source pixels (mode 0 copies alpha too, 1–3 use color only, 4 and 5 composite by alpha). With interpolation, apply the same rules to the blended pixel (color and alpha), but skip pixels with alpha below 128 in modes 0–3 because these modes cannot show partial coverage. `IMAGE-ALPHA`, color keys, `CLIP!` and screen opacity follow `COPY-RECT`. `IMAGE-FLIP` and `IMAGE-SCALE` have no effect.
- The destination image cannot be the source (-24). Negative scaling (flipping) is unsupported. Charge the execution limit before drawing at one unit per 256 pixels in the scan area.
- Components include `src/core/graphics_rotate.zig` (calculation and drawing), primitive `GFX-ROTATE` (14 arguments) and library words (`graphics.fs`). Implementation is OS-independent with no host changes. To include embedded tests, added `graphics_images.zig` and `graphics_rotate.zig` to `src/forth_test.zig` and `host_display.zig` to the test list in `src/main.zig`.
- Checks included `zig build test` (“sineCosine is exact at the quarter turns and close between them” in `graphics_rotate.zig`, “COPY-ROTATED-RECT turns a rectangle around its middle and makes it larger or smaller” and “IMAGE-SMOOTH mixes the pixels around each place, by their alpha” in `graphics_images_test.zig`). Visual inspection of a 24×16 picture rotated by 0, 30, 45, 90 and 200 degrees with and without interpolation (`.work/1045/picture.png`, outside Git) confirmed clockwise rotation, the top left moving to the top right at 90 degrees and smoother edges with interpolation.
- Responses to Codex review (2026-11-22, no High, 3 Medium)
  - An insufficient scan area cut off edges at high magnification because the pivot is a pixel center and its displacement from the rectangle center scales too. Corrected the bounds and added a test for drawing both edges at 64×.
  - Truncating each pixel increment in advance accumulated error and occasionally selected an adjacent pixel at boundaries. `Walk` now advances quotient and remainder separately to match the full calculation exactly. Tests compare 20000 steps and check pixels at 6× (an inexact division).
  - Even without interpolation, pixels below alpha 128 were discarded and the rest made opaque. Restored `COPY-RECT` rules. Added tests for preserving alpha in mode 0 when drawing to another image and using only color in modes 1–3.
  - Codex found no issues with inverse rotation signs, quadrants, negative angles, 128-bit arithmetic range, interpolation weights and sums, argument order or execution limits. It also noted that compile-time sine calculations had yet to demonstrate identical tables across build machines (later checked below).
- The sine table uses `@sin` at compile time. Integer-only runtime arithmetic produces identical pixels on every machine running the same executable. Tables also matched across executables compiled on different machines (2027-01-01, tque 4677). Tables were extracted from seven builds including the Windows version published 2026-12-27, CI builds for Windows x86_64, Linux x86_64, Linux arm64 and macOS arm64, and local Windows and Linux builds. All 91 values matched independent calculations at 60-digit precision. Tests fix the values at quarter turns, 30 and 45 degrees.
- Large-image appearance (1323, 2026-11-22, `.work/1323/big.fs`). A 640×480 picture of concentric circles, a grid, diagonal lines and text was rotated and inspected as a saved PNG without displaying it in a window.
  - At 17 degrees and 1.3×, shape, position and edges were correct. Lines showed stair steps without interpolation and became smooth and slightly lighter with interpolation. Text remained readable in both.
  - At 17 and -33 degrees and 0.45×, many one-pixel lines broke up without interpolation. Concentric circles showed a pattern of short lines aligned with the screen axes at both 17 and -33 degrees. The cause was not investigated. Undersampling thin lines is a hypothesis. Interpolation connected the lines but left uneven intensity. Text was unreadable in both cases.
  - Below half size, interpolation still samples only four neighbors instead of averaging the full covered area. This makes it unsuitable for substantial reductions of thin line art. On 2026-11-23 the user ruled out area averaging (1330, below).
  - `zig build test` also passed on Linux under WSL.
  - `zig build test` also passed on physical macOS 27.2.1 (arm64) hardware (2026-11-23, `592e5a3`, Zig 0.17.1, core 1193 passed and 10 skipped, host 170 passed and 21 skipped, 0 failures. Skipped tests run only in builds that exclude features). Seven rotation and scaling tests passed (1317).
- Performance initially remained unmeasured. Computing positions with 128-bit integers was expected to be slower than `COPY-RECT` (hypothesis, 1314). See subsequent [performance measurements](../validation/DRAWING_SPEED_VALIDATION.md) in 1314.


Candidate rotation arguments are source rect, destination center, angle, scale-x/y and filter. Compare angle units and fixed-point versus float including builds without float support. Do not require float without approval. Use inverse mapping for source positions, compute the output bounding rectangle and clip it. Define fractional rounding, negative and zero scales, output size limits and interruption of long loops.

The first pixel storage proposal uses straight RGBA8 to preserve existing RGB values. In 1046 compare temporary premultiplication during compositing and interpolation with distinct formats per image. Acceptance requires unchanged results for existing pixel reads, RGB color keys and copies. Define combinations of source-over, overall opacity via IMAGE-ALPHA, color keys, addition and XOR in a table. Evaluate the color key at transfer time without modifying the source. Treat only temporary interpolation samples as alpha=0. Specify alpha retention when loading PNG and similar files and background compositing when saving formats without alpha. Establish conversion boundaries after checking the handling of pixel alpha passed to window_fn and similar functions in source and on hardware.

## 10.4 Common specification and support matrix (1047, 2026-11-22)

This section summarizes conventions for display support words added on 2026-11-22 (1038, 1040–1046). The support matrix appears in the user documentation under display and window word availability ([English](../manual/GRAPHICS_AND_SOUND.md), [Japanese](../manual/GRAPHICS_AND_SOUND.ja.md)).

### Capability queries and errors

- There is no dedicated capability word. On unsupported hosts or display targets, words report absence without raising errors. `DISPLAYS` returns 0, `WINDOW-DISPLAY` returns -1, `WINDOW-PIXELS` returns 0 0, `WINDOW-OPEN?` and similar words return false, counts return 0, `WINDOW-PAINT-WAIT` and `VSYNC-WAIT` return false, and unavailable values on existing displays use fractions with denominator 0. No placeholder values are fabricated. When `DISPLAYS` is 0, `DISPLAY-RECT` and similar words report -24 for a nonexistent display number. On Windows in native or terminal mode, `VSYNC-WAIT` depends on `DwmFlush` availability and success. It returns false under Tk since 1300 and on Linux and macOS where unsupported.
- The Tk and terminal columns assume no open native host window. `WINDOW-OPEN?`, `WINDOW-FOCUSED?`, `WINDOW-MINIMIZED?` and `WINDOW-CLOSES` report on Tk when selected and otherwise the native host window. `WINDOW-CHANGES` always reports on the native window. Since 1300, `WINDOW-FRAMES` and `WINDOW-PAINT-WAIT` return 0/0 and false under Tk on all OSes, otherwise reporting on the native window. Native Windows and Linux support them (Linux in 1301), while macOS returns 0/0 and false. Testing on Linux hardware confirmed the Tk limitation in 1303. The four status words initially (2026-11-22) saw only the native window until 1298 (2026-11-23) made them report Tk when selected. macOS lacks native status words and uses the common implementation only under Tk. `WINDOW-PIXELS` and `WINDOW-IMAGE-RECT` report the Tk window when displaying through Tk (Linux builds with X11). On Windows `WINDOW-FIT` always reaches the host and changes image placement in an open window. Switching to `DISPLAY-TK` or `DISPLAY-TERMINAL` leaves the window open.
- On unsupported platforms, setting words (`WINDOW-FIT`) only remember the requested value, as with `FULLSCREEN`.
- Host and OS differences alone never raise errors. For words added this day, nonexistent display numbers and out-of-range numbers give -24 (`NUMBER ERROR`), screen calls to `GFX-ALPHA-PSET` and `GFX-ALPHA-CLS` give -278 (`INVALID IMAGE HANDLE`), and `GFX-RGB` gives -9 if the image read extends outside Forth memory. Out-of-image coordinates are valid (`GFX-IMAGE-ALPHA@` returns -1 and `GFX-ALPHA-PSET` does nothing). Errors shared with existing drawing words, such as drawing before image creation or failure to allocate an image, are omitted.

### State ownership and dictionary images

| State | Storage | In dictionary image |
| --- | --- | --- |
| List captured by `DISPLAYS` | `State.gfx_displays` | No |
| `CLIP!` (screen) | `State.gfx_clip` | No |
| `CLIP!` (pooled image) | `Slot.clip` | No (pooled images themselves are excluded) |
| Tk close count and observed session count | `State.tcl.window_closes/window_closes_seen`, fixed-length W notification | No. Retained on live restore, 0 in a new State |
| `WINDOW-FIT` setting | `State.gfx_window_fit` and host | No |
| Window size, change count, focus, minimized state, close count, submitted and painted image counts | Host (`host_window.zig`, under lock) | No |
| Library settings including `IMAGE-SMOOTH`, `IMAGE-KEEP-ALPHA` and `IMAGE-MODE` | Dictionary variables (`graphics.fs`) | Saved as variable values when the dictionary includes the graphics words |

- Entries marked “No” are runtime state. A fresh Sigma process starts with defaults. Restoring into a running Sigma (`image_restore.zig`) clears the screen and image pool but retains `gfx_displays`, `gfx_window_fit`, host `fit_mode` and counters and leaves the host window open. On 2026-11-23 a test in `graphics_test.zig` began comparing values across restore. Live restore preserves current fit/smooth/keep-open and the display list, invokes no host query, setting or close callbacks, and clears the screen, image pool and clips. With `restoreFreshImage` into a new State, runtime settings and display list stay at defaults while dictionary IMAGE-MODE/ALPHA/SMOOTH/KEEP-ALPHA variables load saved values. This does not imply resetting an existing State.
- Settings stored in library variables (last row) retain their values in the saved dictionary like existing `IMAGE-MODE` settings.

### Builds without graphics

`-Dgraphics=false` leaves all these words undefined. `zig build test` passed for this configuration at each step.

### Acceptance status (updated 2026-11-23)

| Scope | Status |
| --- | --- |
| Native Windows window | Implemented. Checks on four displays (including mixed scales) covered word results, moving, minimizing, maximizing, closing and reopening windows, Tk windows and configuration changes (see checks in each section). |
| Common Windows acceptance | In 1334, nine checks covering native/Tk/terminal, fresh saved app startup, graphics exclusion and errors passed, as did normal and graphics-disabled regression tests. See [validation](../validation/WINDOWS_DISPLAY_CONTRACT_VALIDATION.md). Further checks on Tk paint completion, physical connections, DPI differences and actual presentation have separate tasks. The operation matrix from 1295 and close controls from 1326 passed [additional validation](../validation/WINDOWS_TK_DISPLAY_VALIDATION.md). |
| OS-independent drawing (`CLIP!`, alpha, rotation, `GFX-RGB`) | Implemented. `zig build test` passed on Windows, Linux and macOS (macOS 1308, 1313, 1317, 2026-11-23). Background prototype comparison for `GFX-RGB` also passed on macOS in 1294 ([record](../measurements/2026-11-23-background-prototype-macos.json), no timing). |
| Linux (X11/XWayland) | Implemented native window information, placement, interpolation and paint completion waits, checked on WSL and hardware. VSYNC-WAIT returns false. Task 1333 checked common native/Tk/terminal requirements, saved app initial state, builds without X11 or graphics and moves between the two current displays. Task 1336 also verified physical scale differences and connection changes and is complete. See [final hardware checks](../validation/LINUX_DISPLAY_HOTPLUG_VALIDATION.md#最終実機確認完了). |
| Tk on Linux | Builds with X11 obtain size and display region. Task 1298 implemented open/closed state, focus, minimization and close count and verified them on Linux hardware. Task 1326 added close request deferral and programmatic close control (Linux hardware checks remain in 1337). Frame presentation is separate (1303). |
| macOS and Tk on macOS | Implemented `DISPLAYS`, `DISPLAY-RECT`, `DISPLAY-WORK`, `DISPLAY-SCALE`, `DISPLAY-HZ`, `DISPLAY-PRIMARY` and native `WINDOW-DISPLAY`. Checked values on physical internal 2x and external 1x displays and obtained the same list across 10 probe launches. Unit tests cover protocol errors and empty lists. Implemented native `WINDOW-PIXELS` (backing pixels) and `WINDOW-CHANGES` (1266), `WINDOW-FIT` and `WINDOW-IMAGE-RECT` (1286), `WINDOW-SMOOTH` (1320), four status words (`WINDOW-OPEN?`, `WINDOW-FOCUSED?`, `WINDOW-MINIMIZED?`, `WINDOW-CLOSES`, 1297), `WINDOW-KEEP-OPEN` and `WINDOW-CLOSE` (1328), `WINDOW-FRAMES` and `WINDOW-PAINT-WAIT` (1302). `VSYNC-WAIT` still returns false (1302). Tk returns 0 0 for `WINDOW-PIXELS` and -1 for `WINDOW-DISPLAY`. Synthetic Tcl operations on macOS hardware checked the four Tk status words (1299), `WINDOW-CLOSE`/`WINDOW-KEEP-OPEN` (1338), frames (1304), display region (1288) and interpolation ([validation](../validation/MACOS_TK_DISPLAY_VALIDATION.md)). Aqua sends no `<FocusOut>` on minimization, so `<Unmap>` now releases keys too. All six groups in common acceptance 1335 passed (terminal, Tk matrix, errors, target switching, saved apps, no graphics, [validation](../validation/MACOS_DISPLAY_CONTRACT_VALIDATION.md)). Hardware checks included nonzero offsets along mixed-scale edges and refreshing after layout or resolution changes, unplugging and reconnecting, and mirroring (counted as one display). Also verified runtime backing scale changes (1× and 2× on both displays) and disconnecting and reconnecting the display containing the window. To handle display ID reuse, match the CG ID along with vendor, model and serial (no physical test with a different monitor) (1259). |
| Word interfaces | The user decided the words in 1038 and 1040–1046 (respective DECISIONS.md rows, names in the display support word names row). The implementer's proposal for 1264 (`WINDOW-PIXELS` returning physical pixels for Tk windows, section 9.2) received user approval on 2027-01-01. |


### Tk status notifications (1298, 2026-11-23)

Common implementation began on Linux ahead of Windows hardware acceptance 1295. The four existing status words route to internal primitive `GFX-TK-WINDOW-FLAGS` when `(TK-SHOWN?)` is true, otherwise to native. Merely selecting Tk does not start wish. Minimized windows count as open and withdrawn windows as closed. Focus is true only for widgets belonging to the root toplevel, including IME widgets.

On WM_DELETE_WINDOW Tk withdraws as before and sends key releases and a W notification with the absolute close count. W bypasses the normal pending event limit and uses a fixed 19-byte receive buffer. Add only the observed delta to State so a subsequent snapshot reporting the same absolute value cannot count it twice. A wish restart resets only the observed session value to 0. SAVE/restore retains partial W messages. New States and saved apps inherit no runtime counters.

Internal status response R also uses a fixed 96-byte receive buffer and leaves the user's TCL-EVAL result and TCL-ERROR$ intact. Discard oversized internal responses and report no status while retaining wish. TCL-STOP discards ordinary messages without heap allocation or dispatch and collects W within limits of 64 messages and 64 KiB per read. Notifications still unread at the limit cannot be recorded. Retain cleanup failures for retry at the next stop/start. Avoid two shutdown attempts within one operation.

On Mutter/XWayland, Tk wm state remained normal even with WM_STATE=Iconic. Linux builds with X11 start at Tk's internal window ID and search up to 32 ancestor levels within 2 seconds total for a WM-managed window. Prefer WM_STATE when available. Otherwise, or without X11, fall back to Tk. During transitions while the WM still reports normal, minimized and focused may temporarily both be false. Each query uses a separate connection. No connection caching or performance measurements.

In 1298 WINDOW-CLOSE and WINDOW-KEEP-OPEN were native-only. Task 1326 later added shared Tk controls, checked with the Windows 1295 operation matrix (below). Hardware checks remained in 1337 for Linux and 1299 and 1338 for macOS. WINDOW-CHANGES remains native-only. Task 1300 changed public frame words under Tk to return 0/0 and false instead of reusing native values. Each backend maintains a separate close count, so differences across target switches do not indicate close events.

### Common Linux contract checks (1333, 2026-11-23)

`tests/scripts/verify-linux-display-contract.py` compares three executables (normal, without X11 and without graphics). Tk size and display region were checked at scale 1. Without X11, Tk can still display but reports zero size and region. In new runs using only terminal and Tk, native host window status and presentation counts are zero. Switching from native to terminal or Tk retains the native window and counts. Explicit WINDOW-CLOSE does not increment the user close count. Tk and native window sizes were checked separately during Tk display.

Nonexistent display numbers and invalid WINDOW-FIT give -24, alpha writes to the screen give -278 and out-of-range GFX-RGB memory gives -9. DISPLAY-WINDOW without X11 and FULLSCREEN in terminal mode give -21, while SHOW forced to native gives -265. Without graphics, REQUIRE-GRAPHICS gives -270 and GRAPHICS and the new words are absent (their presence in normal builds was also checked).

A fresh launch of an executable saved with SAVESYS during display on hardware confirmed that the host window, display list and presentation counts did not carry over and dictionary IMAGE-MODE/ALPHA/SMOOTH variables retained saved values. The Zig tests above separately check exclusion of fit/smooth/keep-open and clips from serialization and the boundary between retained and discarded state in live restore.

`tests/scripts/verify-linux-monitor-moves.py` compared RandR X root coordinates with primary-relative DISPLAY-RECT coordinates and moved only the owned window between two displays. Checks confirmed display membership, retained 64×40 size and a WINDOW-CHANGES increment on display change. The display configuration stayed unchanged. Physical Linux configuration changes remained in 1336 at that point. Later checks covered scale differences and physical disconnection and reconnection, completing 1336 and parent 1047 (all child completions queried again, including Windows 1334 and macOS 1335).

### Word names and stacks (user decisions, 2026-11-22)

After requesting Codex feedback on names and stacks, the user decided each item individually. No old names remain.

| tque | Words |
| --- | --- |
| 1040 | `WINDOW-FIT ( n -- )` and constants `FIT-ASPECT` (0), `FIT-INTEGER` (1), `FIT-STRETCH` (2), `WINDOW-IMAGE-RECT ( -- x y w h )` |
| 1042 | `WINDOW-OPEN? ( -- flag )`, `WINDOW-FOCUSED? ( -- flag )`, `WINDOW-MINIMIZED? ( -- flag )`, `WINDOW-CLOSES ( -- n )` |
| 1043 | `WINDOW-FRAMES ( -- shown painted-through )`, `WINDOW-PAINT-WAIT ( ms -- flag )`, `VSYNC-WAIT ( -- flag )` |
| 1044 | `CLIP! ( x y w h -- )`, `CLIP@ ( -- x y w h )`, `NO-CLIP ( -- )` |
| 1046 | `IMAGE-KEEP-ALPHA ( flag -- )`, `IMAGE-MODE` 4 and 5, constants `MODE-COPY` `MODE-XOR` `MODE-ADD` `MODE-BLEND` `MODE-SOURCE-OVER` `MODE-SOURCE-OVER-FADE` (0–5), `GFX-ALPHA-PSET ( x y a -- )`, `GFX-ALPHA-CLS ( a -- )`, `GFX-IMAGE-ALPHA@ ( img x y -- a \| -1 )` |
| 1045 | `COPY-ROTATED-RECT ( src sx sy w h cx cy angle100 xscale1000 yscale1000 -- )`, `PUT-ROTATED ( src cx cy angle100 scale1000 -- )`, `IMAGE-SMOOTH ( flag -- )` (name to be decided alongside 1272) |

- The second `WINDOW-FRAMES` value identifies the last image painted. It is a sequence number rather than a count of paints.
- `VSYNC-WAIT` retained its name with documentation clarifying that it does not synchronize to any specific display's vertical refresh.
- User documentation separates the two uses of `DISPLAY-` words, selecting a display target and querying a monitor.
- Primitive names such as `GFX-WINDOW-VIEW`, `GFX-FRAME-WAIT`, `GFX-CLIP`, `GFX-ROTATE` and `GFX-IMAGE-LOAD-ALPHA` and the `Builtin` ordering remain unchanged. Only `GFX-ALPHA-PSET` and `GFX-IMAGE-ALPHA@` were renamed, retaining their positions.

## 11. Task control (1049–1054)

### 11.1 Criteria for selecting an approach

| Candidate | Continuation and responsiveness | Checks before implementation |
|---|---|---|
| Zig native jobs only | Original initial proposal runs Forth only on the main thread. Jobs cancel at their own checkpoints | Boundedness of permitted jobs, I/O copies, interrupting native waits, inability to express computation in Forth |
| Small cooperative jobs | Application stores state and returns each time. No arbitrary resumption | Splitting long work and keeping the main thread responsive during waits |
| Saving stacks and other continuation state | Suspend and resume partway through Forth | Continuations across native Zig calls, saving all stacks, exceptions and locals, consistency with dictionary changes |
| Independent worker VM | Compute in another VM and pass results back. Arbitrary main VM continuations stay local | Global state outside State, host permissions, dictionary synchronization, VM initialization and reuse costs |
| Independent process | Copy inputs and outputs across processes. Terminate the process if it cannot stop | Startup, transfer and reclamation costs, child permissions, dictionary format, integration with 643 |

Use short main-thread jobs and native jobs alone as the initial baseline. An independent Forth VM also requires a dedicated cancellable execution path. Continuation storage is optional initially. Select the approach after the isolation and shutdown prototype and review in 1049. This document alone makes no final choice. Safe parallel execution of arbitrary existing words is not guaranteed.

Before prototyping in 1049, audit the minimum set of words allowed in the prototype, their static and dynamic targets and host references. Expand this in 1053 to all permitted words and a recursive audit of State internals. If the isolation and shutdown tests in 1053 fail, halt public exposure of the Forth VM, revisit 1049 and return to native jobs alone or independent processes. Begin the audit before adopting an approach.

### 11.2 Proposed state and API

Proposed TaskRecord fields include handle, owner, dictionary-generation, state, cancel-requested, input-owned-bytes, result-owned-bytes, error, completion-generation and references. States follow created→runnable→running↔waiting→succeeded/failed/cancelled. Keep cancel-requested separate from terminal states and enter a terminal state exactly once.

| Candidate operation | Proposed contract |
|---|---|
| TASK-SUBMIT | Copy the permitted word specification and input bytes and return an ID. Never use arbitrary main VM xt values directly on workers |
| TASK-STATE | Query current state, cancellation request, result size and generation without consuming them |
| TASK-CANCEL | Latch the cancellation request and wake the task. This does not imply shutdown completion. Leave terminal states unchanged |
| TASK-WAIT | Wait for termination until one deadline. Restrict synchronous waits that block the main UI and allow use in composite waits |
| TASK-RESULT | Copy results into a caller buffer. If too small, return the required size and retain the result |
| TASK-RELEASE | Release the caller reference. Retain resources while an active owner reference exists. Decide how to bound orphan tasks |

Publish actual stack effects after deciding record format and maximum input and result sizes in 1049–1050. The proposal allows repeated retrieval of result snapshots. State survives lost notifications. Resolve completion and cancellation races with one decision under the terminal transition lock. Specify whether normal completion is permitted if cancellation was requested first.

### 11.3 Scheduling, waiting and permissions

Bound input, drawing and notification work on each main-loop pass so neither input nor completions monopolize it. Consider a circular runnable queue for fairness between tasks. Priorities and preemption are optional initially. Represent wait targets as kind/id/generation/events values without exposing OS pointers.

In the Forth worker proposal, create fresh Storage and call State.init instead of copying State. Provide a worker-specific Writer following the [field-level isolation audit](../reviews/CORE_EXTENSION_WORKER_STATE_AUDIT.md). Set disallowed optional callbacks to null. Required write_fn copies to a bounded task output buffer. Record overflow and convert it to failure without touching main output. Some words and fallbacks remain usable with null callbacks, so check word permissions at entry and dynamic call targets and test that indirect EXECUTE and similar calls cannot bypass them. Initially exclude input, UI, main files, audio, compilation, dictionary changes, synchronous MS, SYSTEM, task submission and synchronous waits. The initial proposal reserves TASK-SUBMIT/TASK-WAIT for the main thread. Compare an approach that structurally excludes inter-worker waits.

Also cover static calls to colon definitions, direct builtin Ops and Ops after inlining short definitions. The first proposal has two stages. Before submission scan reachable code from the entry point and validate permissions. In the worker execution path check dynamic targets and direct builtin Ops again. Targets unresolved statically must be rejectable at runtime. An approved entry name alone cannot authorize prohibited words within it. Test that checks survive loop optimization and specializeCall. For example, confirm rejection of TYPE, SYSTEM and MS compiled inside permitted entries or inlined through short definitions.

In the first proposal, the application explicitly captures a consistent dictionary and input data snapshot and submits against that version. Subsequent main variable changes are invisible to the worker. Worker writes stay local and only explicitly designated result copies return to the main thread. Compare costs with taking a snapshot per submission. Avoid relying solely on existing image_generation to detect ordinary variable updates or adding update tracking to ordinary !.

One initialization candidate uses existing validation and relocation through encodeImage and restoreFresh into a new State. Check data and host references excluded from images, existing image release and inline call restoration before drawing conclusions. Equivalence to a full memory copy is not guaranteed. Define the input contract as an explicitly captured dictionary, data within its saved range and submission data. Design a separate copy path for all logical memory if needed. Measure the sizes of the multi-MB State and Storage, initialization and saved-range transfer volume separately.

Current restoreFresh preflight checks matching m/l memory layout and builtin_count plus heap capacity. A larger Storage alone is insufficient. Reconstruct addresses relocation records from the restored state instead of leaving them empty. Distinguish newly initialized State from logical state after snapshot restoration.

Resolve entries at submission against the specified Snapshot version. The user decision of 2026-11-24 allows explicit submission against old Snapshots after ordinary variable changes. Reject new submissions against older versions after FORGET, MARKER or full restore while preserving running versions to completion. Users must recapture for the latest values. Start with a new VM per task (Storage.allocate + State.init). Defer VM reuse (pools or skipped initialization). See [section 8 of the method decision](TASK_CONTROL_METHOD_DECISION.md#8-user-responses-2026-11-24).

The initial parent-child proposal has the owner cancel and join children at exit. Decide in 1052 whether to allow detachment. Also decide whether to detect and reject inter-task wait cycles or forbid them in the specification and issue diagnostics. Test the case where every worker waits for results and no new work can run.

### 11.4 Cancellation and normal builds

Limit cancellation checks to task entry points and permitted native boundaries. Design a dedicated path that works without debug and adds no checks to the normal main loop. Budget-based unwinding in 652 is unsuitable for continuation storage or normal-build cancellation.

In 1049 compare (a) finite Zig jobs with cancellation checkpoints only, (b) a comptime worker-only execution loop with atomic cancellation checks at operation boundaries, (c) independent processes and (d) only bounded operations explicitly designated noncancellable. For (b), keep main fast/counting loop bodies intact and separately compile worker entry points and native loops. Preserve worker mode through indirect calls. Avoid unconditional atomic operations in normal native loops without debug.

Pass worker mode from entry to nested executeOperations calls as an immutable execution context separate from in_counted/keep_counting in 652. Preserve it in builds without debug. Changing a dynamic State flag alone cannot switch an already running fast loop. If adopted, verify entry selection and all static and dynamic call paths.

Leave the interpretation of “keep the normal loop unchanged” to the user in 1049, including acceptable extra loops, binary growth and entry branches. This document adopts no interpretation. Before exposing the API, test that (a) rejects infinite Forth submissions, (b) reliably stops BEGIN AGAIN, or (c) permits reclamation, as applicable. Keep halted separate from cancellation because it is non-atomic BYE state with different CATCH semantics.

Proposed cancellation order is to interrupt waits, stop at a safe boundary, finalize results/errors, clean up owned resources and notify the owner. If a worker misses the deadline, report it as incomplete and unavailable. Forced thread termination risks corrupting shared state. Compare process isolation separately if required. Assess guaranteed finite shutdown only after restricting permitted words and defining interruptible waits.

## 12. Shutdown, dictionary restore and resource limits

| Scenario | Proposed management of new resources |
|---|---|
| Ordinary error caught by CATCH | Avoid automatic global release. Roll back only partial acquisitions still private to the operation |
| Return to QUIT | Temporarily suspend terminal display. Decide task and process retention by ownership scope and provide enumeration and cancellation upon return to interactive use |
| Normal exit or BYE | Stop submissions → cancel tasks → request child termination and drain output → reclaim I/O and workers → stop display and audio → release images and other resources → restore terminal |
| Exit with workers that cannot be interrupted | Avoid continuing through defer and freeing referenced Storage, dictionary or registry. Test reporting unreclaimed resources and moving to final host process exit while retaining referenced objects. Record this separately from successful join and cleanup |
| Default SIGINT, forced exit or crash | Normal reclamation cannot be guaranteed. Decide separately where to use persistent signal handling and document limits on surviving child groups and terminal recovery |
| Full dictionary restore | Initially reject as busy while new tasks, pending display operations, PCM or similar resources are active. Restore after explicit shutdown. Preserve existing file and block save contracts separately |
| Dictionary extension | Check whether additions can retain active task generations while updating the generation for new submissions |
| SAVE/SAVESYS | Exclude runtime resources themselves. Document constraints on reusing handles in saved cells from 4.1 |

Never join while holding locks across multiple owners during shutdown. Reproduce cancellation, completion notification and image release ordering in tests. Continue reclaiming remaining resources after errors and provide diagnostics for the first error and all unreclaimed resources.

When workers cannot stop, the final exit path must explicitly request termination of independently owned children, request audio device shutdown and restore the terminal without relying on normal defer processing. Avoid freeing or waiting indefinitely on locks, Storage, dictionaries or registries shared with stuck workers. Give each independent cleanup a deadline. Record attempts, failures and unreclaimed resources before OS process exit. Default SIGINT and forced exit cannot guarantee even these attempts.

Set and check separate limits for VM memory, task count, wait target count, queue capacity, input and result bytes, pending frames and image copies, PCM and OS threads. Present estimates at startup. Consider process-wide budgets and per-owner limits and avoid unrestricted allocation up to OS limits.

## 13. Ownership and criteria for resolving open issues

Retain all 24 common contract issues and assign them as follows. Numbers refer to ASYNC_COMMON_RULES.md.

| Issue | Owner | Evidence needed |
|---|---|---|
| 1–4, 24 | 900, 638 | Clock representation, saturation, deadlines, suspension, injected clock failures |
| 5–7, 14–17 | 900, 638, 639 | Stack effects for termination/deadline/interruption/ior, interruption and paste tests at capacity |
| 8, 19 | 997 | Overflow generation, state recovery, focus loss and short key press tests |
| 9 | 998 | Capacity, latency, underrun, resampling and sample retention on interruption |
| 10, 20 | 652, 900 | Nested budgets, CLI separation, full stack restoration, preserving paths for zero limits and nested EXECUTE |
| 18 | 900, 638 | Signal ownership by process and thread, SIGPIPE and inheritance by children. Task 652 checks nested use |
| 11, 21 | 643, 998, 1052 | Blocked child output, audio device waits, exit deadlines and shutdown order |
| 12–13 | 1056, 638 | Eight word-set configurations, normal build, internal clock use with graphics alone |
| 22–23 | 900, 1053 | Stale handles, startup/restore, dictionary extensions, rejecting or stopping active resources |

Additional decisions cover coordinates and query capabilities (1038), margins and rounding (1040), presentation guarantees (1043), numeric representation (1045), pixel compatibility (1046), approach comparison (1049), handles and state transitions (1050), wait races (1051), and cancellation and ownership (1052). Review acceptance or revision of a proposal cannot establish verification for items still requiring prototypes or measurements.

## 14. Verification by phase

| Phase | Automated tests and review | Hardware checks |
|---|---|---|
| 0 (900, 1056, 1036) | Internal clock, wakeups, registry, word availability, reload, failure rollback, OS values, ABI rejection, representative files/debug combinations across 8 configurations. Include representative builds without x11/float/image | OS values and normal startup on target OSes |
| A (637, 638, 997, 1038–1042) | Partial UTF-8, lookahead, full buffers, notification and state generations, coordinate conversion | Terminal restoration, IME, physical keys, multiple displays, mixed DPI, disconnection, focus |
| B (639, 643, 998, 1043) | Partial I/O, EOF, startup failure, sample ring, terminal display states on drop/close | Blocked output, process reclamation, audio shutdown, display capabilities and presentation timestamps |
| C (640, 646, 652, 1000, drawing) | Official Unicode test data, file boundaries, nested budgets, expected images | OS filenames and synchronization, real workloads. Decide 999 and 1001 after measurement |
| D (1053, 1050, 1051, 1052 in child dependency order) | VM isolation, stale xt, state transitions, result capacity, lost wakeup, cyclic waits, cancellation races | Game example maintaining input and drawing, diagnostics for waits, exit and inability to stop |
| E (1047, 1054, 1057) | Agreement among HELP, English and Japanese documentation, complete word list and feature configurations, leftover resources | Cross-feature acceptance on 3 OSes, explicit unsupported and pending items |

Separate reproducible tests with substituted clocks, input and OS operations from hardware checks. Unit test success or cross-builds alone cannot establish OS acceptance. Record inputs, conditions and versions for timing results and distinguish frame submissions from actual presentation.

Verify Tk separately from native paths. Provide concrete instructions and expected values to the user for macOS hardware checks and record them as pending until run. Before implementation, compare OS API limits and signal inheritance rules whose external specifications were not checked during review with primary sources within the authorized scope.

## 15. Review and follow-up

Record the Claude Code review request, results, responses and decisions separately. Scope includes the overall plan, this document, original decisions and related source. Request review only. Check findings against source and decisions and update proposals and open issues here. Preparing this design alone does not change implementation completion flags.


### macOS Tk checks (1288, 1299, 1304, 1338, 2026-11-23)

See [validation](../validation/MACOS_TK_DISPLAY_VALIDATION.md). Ported Windows scripts to `tests/scripts/verify-macos-tk-*.py` (`macos_display_test_support.py` manages ownership by process group). Homebrew wish (Tk 9.1.0) checks covered 23 status notification steps, 17 close control steps, 6 frame steps, 9 display region cases and interpolation. Aqua Tk sends only `<Unmap>` on `wm iconify`, omitting `<FocusOut>`, which left keys pressed on minimize. `sigma_tk.tcl` now calls `sigma_keys_released` on top-level `<Unmap>` too. Tk on macOS returns zero for `WINDOW-PIXELS` and `WINDOW-IMAGE-RECT` because Aqua `winfo id` differs from macOS window numbers. Tests used synthetic Tcl operations and excluded physical buttons and live IME input.

### Additional Windows Tk checks and close control (1295, 1318, 1326, 2026-11-23)

[Additional validation](../validation/WINDOWS_TK_DISPLAY_VALIDATION.md) with Windows wish covered 23 status notification steps, 17 close control steps
and expected pixels for both interpolation settings. Tests used synthetic Tcl operations and excluded physical buttons and live IME input.

WINDOW-KEEP-OPEN applies to native and Tk windows. Before wish starts, only the setting is recorded.
The next SHOW passes the current value, including after TCL-STOP/restart. The default is false.
WINDOW-CLOSE withdraws Tk when selected and otherwise closes the native window.
Explicit closes do not count. Only WINDOW-CLOSES acknowledges pending Tk requests.
OPEN/FOCUSED/MINIMIZED queries and W notifications alone leave them pending.
A second close attempt while pending withdraws the window. Even pending requests release keys and clear preedit.

Internal word GFX-TK-WINDOW-CLOSE ( action -- closes ) takes 2 for explicit close and 3 for reading and acknowledging the count.
Other actions give -24. It uses a fixed status response buffer without starting wish and preserves the user's TCL-EVAL result and TCL-ERROR$.
The received close count lifetime and SAVE/restore behavior follow 1298.
Rebuild old saved applications and images because adding a Builtin changes the saved dictionary ABI.

WINDOW-SMOOTH is documented as unsupported under Tk. The current photo zoom/subsample path uses integer nearest-neighbor scaling.
Both settings produced identical expected pixels. No new interpolation method was specified.
Linux/macOS Tk close control runs, macOS status notifications and Tk frame presentation remained separate work.

Task 1300 explicitly marked Tk paint completion and VSYNC as unsupported because the current protocol cannot identify them. Public words return 0/0 and false when Tk is selected, avoiding confusion even alongside native windows. See [validation](../validation/WINDOWS_TK_DISPLAY_VALIDATION.md). Linux 1303 and macOS 1304 runs remained pending.

Completed [Windows timing measurements](../validation/DRAWING_SPEED_VALIDATION.md) for 1306 and 1314 and [smoke and outline pixel comparisons and generated image inspection](../validation/ALPHA_VISUAL_VALIDATION.md) for 1310. The user later decided on alpha PNG saving and related items in 1309 and downscaling averages in 1330 (add saving, omit interpolation, drawing words and averaging).

### Adding PNG saving with alpha (1339, 2026-11-23)

At user request, added SAVE-PNG-ALPHA and GFX-SAVE-PNG-ALPHA while retaining RGB output from SAVE-PNG. Save the entire destination as straight RGBA8, preserving RGB even at zero alpha. Ignore CLIP! and display color conversion. The screen stays opaque. A comptime branch in the existing PNG writer uses a 4-byte-per-pixel row buffer only for RGBA and leaves RGB/Tk row buffers unchanged. See [validation](../development/PNG_ALPHA_SAVE.md). Split remaining 1309 decisions into 1340 and 1341 and leave the overall task open.

The user ruled out these additions on 2026-11-23. Adding them later would leave existing word behavior unchanged.

- 1340. Interpolation for scaled copies. `IMAGE-SCALE` continues scaling without blending pixels. Use `COPY-ROTATED-RECT` with angle 0 and `TRUE IMAGE-SMOOTH` to blend color and alpha while scaling. A run drawing a 2×1 image (opaque red | transparent) at 4× onto a transparent image in mode 4 confirmed blending. Alpha values were 255 191 128 64 0 with interpolation and 255 255 0 without.
- 1341. Drawing words with alpha. Existing drawing words continue writing opaque pixels. For translucent shapes, draw on an image cleared to transparent with `0 GFX-ALPHA-CLS` and composite with `IMAGE-MODE` 5 and `IMAGE-ALPHA`. A run drawing a red `FILL-CIRCLE` on a transparent 9×9 image and copying it onto a blue screen with mode 5 and `128 IMAGE-ALPHA` confirmed `$80007F` inside the circle and unchanged `$0000FF` outside.
- 1330. Averaging for downscaling. Interpolation continues using four neighbors. Prepare smaller images in advance for substantial reductions.
- English and Japanese user documentation now describes alternatives under `IMAGE-SCALE`, `GFX-ALPHA-CLS` and `IMAGE-SMOOTH` respectively. Task 1309 completed with 1339, 1340 and 1341 resolved.
