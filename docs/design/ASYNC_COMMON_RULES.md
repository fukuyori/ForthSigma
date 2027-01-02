# Core extensions. Shared conventions (stage 0)

English · [日本語](ASYNC_COMMON_RULES.ja.md) · [Index](README.md)

Created 2026-11-18
Status is a draft specification. Task 900 covered minimal internal infrastructure, host integration and automated validation. Task 1065 passed on physical Mac hardware (2026-11-19, [implementation record](../development/CORE_EXTENSION_IMPLEMENTATION.md#2026-11-19-1065-mac-hardware-acceptance)). The user decided wordlist organization (section 8) on 2026-11-18. Resolve open questions during implementation of the responsible items. Individual sections contain proposals whose full adoption and implementation remain open.

Tracking task is tque **900** (parent 1055 shared infrastructure, ancestor 613 core extensions).

Following the project reorganization on 2026-11-19, build the shared infrastructure in order from 1064 (verification of 900) to 1056 (building and loading wordlists) to 1036 (OS detection). After Claude Code review R04 of the detailed design, extend 900 beyond contracts to minimal implementation and substitution tests for the internal clock, wakeups, shared registry operations, cancellation markers and signal ownership. Align shared boundaries, contracts for later work and owners of unresolved issues while leaving 24 cross-feature questions open for their respective stages. Add concrete APIs and values during implementation. Internal components remain available with extension excluded. See the [detailed design](CORE_EXTENSION_DETAILED_DESIGN.md) and the [overall plan](../plans/CORE_EXTENSION_PLAN.md) for direct dependencies and stages.

These conventions apply to items 1–12 in [Core extensions](../plans/CORE_EXTENSION_PLAN.md). See [TUI and asynchronous execution infrastructure](../plans/ASYNC_CORE_PLAN.md) for items 1–7 and [Extensions for retro PC emulators](../plans/EMULATOR_CORE_PLAN.md) for items 8–12. Topics include waits, deadlines, interruption, queues, resource ownership, state excluded from dictionary images, wordlist dependencies and execution control (item 7). Word names and stack effects are candidates. Each “Current behavior” section describes the source as inspected. “Proposal” sections give recommendations awaiting decisions and implementation guarantees. The final sections collect points requiring decisions.

We incorporated 16 findings from a read-only Codex review on 2026-11-18 (codex-cli 0.169.0, see “Changes from the Codex review” below). We checked the cited source locations before applying the findings. Codex performed no builds, tests or Gforth runs. Requests and results are in `.work/emulator-core/` outside Git.

## Alignment with game display support (2026-11-19)

Determine where clock, deadline, interruption, queue, resource ownership and dictionary image conventions apply to game display support under 613 (1037, see [overall plan](../plans/CORE_EXTENSION_PLAN.md)). Tasks 1041, 1042 and 1043 depend on 900. Also consider image lifetime while waiting for presentation, releasing waits on close, state recovery after notification overflow and initialization that prevents restoring OS resources. Share the monotonic clock and deadline waits with 638 and check access from graphics-only configurations. Specific methods remain open.

## Alignment with task control (2026-11-19)

Task 1048's [supplementary task control plan](../plans/TASK_CONTROL_PLAN.md) covers approach comparisons, state and results, compound waits, cancellation and isolation of execution state. Check the scope of the proposed single concurrent wait, signal handler and input ownership, resource recovery on cancellation, dictionary generations and restoration, and availability in standard builds. Update relevant sections after deciding the approach without assuming workers or continuations already exist. These considerations supplement the existing 24 open questions.

## Scope of inspection

- Waits included `src/host_wait.zig` (`NS`), `terminalEventKey` and `monotonicMilliseconds` in `src/main.zig`, `read` and `ready` in `src/core/event_input.zig`, `Waiter` and `putCommand` in `src/core/words_audio.zig` and `AudioWait` in `src/core/host_interface.zig`.
- For interruption we searched sites returning `error.UserInterrupt` (`src/host_wait.zig`, `src/main.zig`, `src/core/graphics_input.zig` and `src/core/words_audio.zig`).
- For queues we checked capacity constants in `src/host_window.zig`, `src/core/graphics_input.zig`, `src/core/sound_engine.zig`, `src/core/tcl.zig` and `src/host_input.zig`.
- For shutdown we checked `defer` in `main` in `src/main.zig`, `closeAllFiles` and `startThread` in `src/host_audio.zig`.
- For execution control we checked `runOperations` and `runOperationsLoop` in `src/forth.zig` and `checkWorkBlock` in `src/core/words_numeric.zig`.
- For wordlists we checked options in `build.zig` and `*_enabled` in `src/core/defs.zig`.
- On Gforth 1.0.2 (Linux), `find-name` confirmed `ntime`, `ns`, `deadline` and `stop-ns` were present, while `monotonic`, `mtime` and `clock-gettime` were absent. We read the source for `deadline` and `ns` in `kernel/io.fs`.

- To address review findings we also read `MS` in `src/core/words_system.zig`, `sleepMilliseconds` and file ID allocation in `src/main.zig`, `pushKey`, `pushMouseEvent` and `windowText` in `src/core/graphics_input.zig`, `dispatch` in `src/core/tcl.zig`, ID allocation in `src/host_gamepad.zig`, `src/host_evdev.zig` and `src/host_directories.zig`, `src/core/image_restore.zig`, `loadWords` in `src/core/library_loading.zig`, `docs/spec/IMAGE_FORMAT45.md` and section 10.10 of `docs/design/NATIVE_WINDOW_STUDY.md`.

Outside the survey were macOS and Windows behavior, the contents of `src/core/pipes.zig` and `src/host_process.zig`, other possible Gforth clock word names and counted loop speed. The only runtime checks concerned the existence of Gforth words.

## 1. Clocks

### Current behavior

- `UTIME ( -- d )` and `NTIME ( -- d )` read wall time and jump when it changes.
- We found 4 internal host monotonic clocks. `monotonicMilliseconds` in `src/main.zig` uses `GetTickCount64` on Windows and `CLOCK_MONOTONIC` elsewhere, in milliseconds. `now` in `host_wait.zig` uses `QueryPerformanceCounter` on Windows, in nanoseconds. Other clocks are `monotonicNanoseconds` in `host_audio.zig` and `milliseconds` in `host_evdev.zig`. The macOS window also has `monotonicNs`. None are public words. Failure handling varies, with `now` returning an error and `monotonicMilliseconds` returning 0.
- `FRAME ( ms -- )` uses `UTIME` and truncates waits to milliseconds (`src/graphics/graphics.fs`).
- Gforth `deadline ( d -- )` waits for an absolute time in nanoseconds since 1970 using `ntime` (wall time). We found no monotonic clock word under the names checked (`monotonic`, `mtime` and `clock-gettime`). We did not search other names.

### Proposal

- **Add 1 word to read a monotonic clock.** Leave the origin unspecified and allow it to vary by launch. Values never decrease but consecutive reads can agree. Wall clock changes have no effect. Use nanoseconds without promising nanosecond resolution. Base the host implementation on `now` in `host_wait.zig`. Decide whether to unify internal clocks after defining failure behavior and calls from the audio thread.
- **Return 1 cell.** A 64-bit cell represents about 292 years in nanoseconds. `NTIME` uses 2 cells, but typical monotonic clock operations compute differences and 1 cell simplifies Forth arithmetic. Ignore wraparound.
- **Add 1 word to wait until an absolute time.** Accept a monotonic timestamp and wait until then. Return immediately for a past time. Applications add the frame period to the next timestamp and accumulate fractional periods (about 16.67 ms at 60 Hz) using rational arithmetic.
- **Use Sigma-specific names.** We found no equivalent Gforth words in the survey. Candidates are `MONOTONIC-NS ( -- n )` and `WAIT-UNTIL-NS ( n -- )`.
- **Preserve `FRAME` semantics.** After item 12 decide whether to add a Forth word taking a period in nanoseconds on top of the new words.

### Guarantees

- Normal completion never returns before the specified time. Interruptions and errors may return earlier.
- Open issues include negative deadlines, overflow when adding a period and clock advancement while the OS is suspended.
- Late return has no guaranteed bound and depends on OS scheduling. Windows `Sleep` uses milliseconds and `NS` already rounds positive waits up to milliseconds.

## 2. Waiting

### Current behavior

| Wait | Deadline | Interruption handling | Return |
|---|---|---|---|
| `NS` | Single monotonic deadline, waits split into 20 ms intervals | Installs a signal handler and enables terminal signals only during the wait | `THROW` -28 on interruption |
| `MS` | Windows uses `Sleep`. Elsewhere `nanosleep` retries the remaining time after a signal | Installs no handler and misses interruptions | — |
| `EKEY` | No deadline for first byte or UTF-8 continuation. ESC continuation has 50 ms total | Converts input value 3 to -28 | Event or dedicated end value |
| `PLAY`, `SOUND` (waiting for queue space) | None | Host `audio_wait_fn` reports a signal or Ctrl+C read from input | `THROW` -28 on interruption. `PLAY` cancels queued notes |
| `KEY` and line input | None | Return to terminal line input lets interruption arrive as a signal | — |

Only 1 positive `NS` wait can be active per process. Nesting yields `HostFailed`. Nonpositive waits return at entry.

### Proposal

**Scope**

The rules in this section and section 3 apply to new wait words (`EKEY-WAIT`, `WAIT-FILES`, waits for write space, absolute deadlines and PCM space). Preserve existing word behavior. The following table lists differences from the conventions.

| Existing word | Difference | Treatment |
|---|---|---|
| `MS` | Misses interruptions | Keep unchanged. Any behavior change requires a separate decision |
| `SHOW` (window creation wait) | No key read-ahead or immediate Ctrl+C exit. Ends by a 5-second deadline (contract #909) | Keep unchanged |
| `KEY` and line input | No deadline | Keep unchanged |
| Synchronous file operations such as `READ-FILE` | No deadline or interruption checks | Keep unchanged |
| Waiting for a Tcl program response | Outside this inspection | Keep unchanged |
| `PLAY` and `SOUND` | Wait for space | Keep unchanged |

**Deadlines**

- Set 1 monotonic deadline per call. Receiving something partway through never extends it.
- Words taking time arguments (`EKEY-WAIT` and `WAIT-FILES`) use relative milliseconds. Zero means no wait. Negative values mean no deadline.
- Applications needing submillisecond periods use the absolute wait word from section 1.

**Distinct outcomes**

Wait words must distinguish 4 outcomes.

| Outcome | Reporting |
|---|---|
| Available | Value and true flag |
| Timeout | False flag without error |
| End or disconnect | Flag or dedicated value without error |
| OS error | Nonzero ior without `THROW` |

- **Interruptions (Ctrl+C) use `THROW` -28.** Keep them outside ior, as for `NS`, `EKEY` and `PLAY` today.
- **Use `THROW` for unavailable host features (`HostUnavailable`, -21) and execution infrastructure failures (`HostFailed`, -265)** as `NS` already does.
- **Choose between ior and `THROW` by failure type regardless of where the failure occurred.** Return ior for ordinary failures involving the target, such as a missing file, closed peer, denied permissions or child process launch failure. Use `THROW` for failures beyond application control, such as an absent feature, unreadable clock or inability to restore terminal settings.
- **Preserve existing word return conventions.** `EKEY` returns a dedicated end value and reports host read failure as `HostFailed`. `KEY-IOR` converts host failure to ior. The table applies to new words returning ior.
- Open issues include each word's stack effect and precedence when several outcomes coincide, e.g. readable data and an expired deadline.

**Partially completed waits**

- On timeout or interruption retain partially read bytes (ESC or UTF-8 sequences) for the next call.
- Keep other inputs read while an input word waits (`INKEY` keys, physical keys and mouse) in their respective queues.
- The current audio wait (`graphics_input.readPending`) retains input while queue space permits. A full core key queue drops new keys. Committed window text drops an entire character when its complete UTF-8 sequence cannot fit. Reading continues even when full to detect Ctrl+C and mouse events.
- Preserving terminal characters (type A in section 4) requires detecting interruption even after reads stop on a full queue. The current `readPending` alone cannot satisfy both conditions. The mechanism remains open.

**Writers**

- **Make writes nonblocking by default.** Return the number written, allowing partial writes. A full queue yields 0 without error. Report a closed peer (disconnect) distinctly from a full queue. If an error follows a partial write, return both the count and ior.
- Even after waiting for space, a write may accept 0 or only part of the data. Applications must loop based on the actual count.
- **Use a separate wait word for space.** This mirrors pairing reads of available data with a wait word. Items 3 (writing to child processes) and 9 (PCM) follow this convention.
- Keep `PLAY` and `SOUND` unchanged (wait for space, -28 on interruption).

**Nested and concurrent waits**

- Avoid nesting waits. A single thread executes Forth, so only 1 word waits at a time.
- Route waits changing signal handlers or terminal settings through the same entry as `NS` (`host_wait.zig`). Centralize handler installation. The audio wait currently installs and removes its own handler for each 3 ms wait (`wait` in `src/host_audio.zig`).
- Open issue. How to save and restore handlers when counted execution (section 5) calls a wait word.

## 3. Interruption

### Current behavior

Ctrl+C delivery depends on terminal state. The table describes ordinary behavior outside periods when wait words install handlers.

| Terminal state | Ctrl+C delivery | Detection |
|---|---|---|
| Line input (outside raw mode) | Signal (console control handler on Windows) | Detected only with a handler installed by `NS` or an audio wait. Otherwise the default signal action terminates the program |
| Raw mode (after using `INKEY` or `EKEY`) | Key value 3 | Only detected when reading input |
| Window | Arrives as a window key | When read by `INKEY` or a similar word |

- Even in raw mode, `NS` enables terminal signals while waiting, so Ctrl+C arrives as a signal.
- Enabling signals later cannot turn a value 3 already buffered by the OS into a signal.

### Proposal

- **Report all interruptions via `THROW` -28.** `CATCH` can handle it.
- **All new wait words detect interruptions.** Leave existing words as listed in section 2. Input waits detect a read value of 3. Other waits either enable signals only while waiting, like `NS`, or poll input at intervals like audio waits. Target detection within 20 ms (the `NS` interval) without guaranteeing it.
- **Interrupt computation only in code run through the counted entry (section 5).** Keep the ordinary execution loop free of added checks (decided).
- **Interruption ends only the wait.** Leave queued input, playing sound and open resources unchanged. The application cleans up using `CATCH`. Preserve existing `PLAY` cancellation of queued notes.
- **A value of 3 during paste does not interrupt** (decided in item 2). This applies only where paste is detectable. The initial Windows version lacks paste markers and cannot distinguish it.
- Open issues include preserving value 3 during paste while enabling signals as `NS` does, and coordinating signal handler ownership during computation (section 5) with handlers installed by wait words.

## 4. Queues

### Current behavior

| Queue | Capacity | When full |
|---|---|---|
| Terminal input | OS buffer | Unread input stays in the OS |
| Window key presses (Windows) | 64 | Drop new presses. Derive releases from state differences |
| Window mouse buttons and wheel (Windows) | 64 | Drop older entries. Keep only the latest position for motion |
| Core keys (`graphics_input.zig`) | 64 | Drop new keys. Accept committed window characters only if all UTF-8 bytes fit |
| Core mouse events | 64 | Discard the oldest event and insert the new one |
| Keys held by `KEY-HELD?` | 16 | Remove the oldest (decided in #909) |
| Events from Tcl (`TCL-EVENT`) | 64 | Drop new events. Tk window keys and mouse events bypass this queue and reach core queues directly |
| Notes per audio voice | 32 | `PLAY` waits for space |
| Audio commands | 64 | `SOUND` and related words wait for space |

Gamepads use state polling for up to 8 devices. The SDL path disables event notifications and polls state. The static Linux path reads state via evdev `ioctl` (`src/host_gamepad.zig` and `src/host_evdev.zig`). A brief press ending between reads can go undetected.

### Proposal

Divide queues into 4 categories with separate overflow policies.

| Category | Examples | When full |
|---|---|---|
| A. Input retained at the source until read | Terminal, pipes, child output | Stop reading. Preserve input in the OS and let the peer wait |
| B1. Input lost at source with recoverable state | Physical keys, mouse buttons | Use a bounded queue. Drop excess events and report overflow. Allow rereading pressed/released state from a state table |
| B2. Input lost at source without recovery | Window characters, wheel deltas | Use a bounded queue and discard overflow. Lost input cannot be recovered |
| C. Coalescible input | Mouse motion, terminal resize | Retain only the latest value |
| D. Output | PCM, audio commands, writes to a child process | Write as much as possible and return. Wait for space with a wait word (section 2) |

- **Apply the promise to preserve keys and characters in the proposal and [item 2](../plans/ASYNC_CORE_PLAN.md) to category A.** This proposed limitation narrows item 2's unconditional wording. If adopted, update the item 2 document the same day.
- **Window input falls under category B and follows contract #909.** Retain its Unicode scalar rule, accepting or discarding all bytes of a character together. Store Ctrl+C separately so it survives a full input queue. Mouse button state must converge to actual state after overflow. Contract #909 does not require overflow notifications throughout category B. The new physical key support reports overflow.
- **Gamepads currently expose state only.** Classify future events as B1.
- **Physical keys (item 8) use B1.** The [detailed design](PHYSICAL_KEY_DESIGN.md) for 997 specified and implemented 256 entries. On overflow retain the first 256, drop new edges and continue updating state. After returning history, keep requesting resynchronization. KEY-RESYNC takes a 32-byte snapshot, discards history and acknowledges the request atomically. Preserve the request while waiting for a snapshot over the communication channel.
- **PCM (item 9) uses D.** Specify ring length in the startup word. A proposed limit is 1 second.
- **Windows pipe reader threads (item 3) use A.** Stop reading when the receive queue fills.

## 5. Execution control specification (item 7)

### Current behavior

- Only builds with debugging features include the counted execution loop. Selection occurs on loop entry (`runOperations` in `src/forth.zig`).
- `StepLimit` propagates outward on reaching the limit, bypassing `CATCH`.
- Native iterations count as 1 per 256 iterations (`checkWorkBlock`). Without a limit this does nothing. It never checks for interruption.
- There is only 1 budget pair, `step_limit` and `steps_left`. `in_counted` is set and restored but does not control loop selection or budget consumption. Each `runOperations` restores `catch_depth` to its entry value on exit.

### Proposal

- **Entry word.** `EXEC-LIMITED ( i*x xt u -- j*x ior )` executes xt in the counted loop. The execution limit is u, with 0 meaning unlimited (interruption checks only).
- **Return behavior.** Normal completion returns ior 0. At the limit unwind to the entry and return a nonzero ior. Treat stack depth as when `CATCH` handles `THROW`, restoring entry depth with unspecified contents. Propagate `THROW` inside xt outward unchanged.
- **Distinguish budgets.** Keep entry-specific budgets separate from the command-line budget and identify the exhausted one internally. Catching the single current `StepLimit` at entry would also convert `--max-steps` exhaustion to ior.
- **Nesting.** Charge inner execution against all enclosing entry budgets and the command-line budget. On inner exhaustion unwind to the inner entry. If an outer budget expires first, unwind through the inner entry to the corresponding outer one. This proposal remains open, with returning ior first at the inner entry as an alternative.
- **State restored at entry.** Data stack depth alone is insufficient. Compare with `CATCH` handling `THROW` (`enterCatch` in `src/forth.zig`) to define restoration of return stack, floating-point stack, call frames, locals, `catch_depth` and backtrace suppression.
- **Command-line `--max-steps`.** Keep terminating the program as today. Count independently of entry word budgets.
- **Interruption checks.** Poll periodically after a fixed number of counted loop operations. Choose the interval after timing tests. Target 20 ms without guaranteeing it. Long native operations or OS calls vary the elapsed time for an identical count. Follow audio waits by checking the signal marker and polling input in raw mode. For value 3 invoke `THROW` -28. Queue other keys as space allows (section 2).
- **Unlimited interruption checks (u=0)** require a mechanism independent of budgeting. The current `checkWorkBlock` takes no action with a zero budget.
- **Signals during computation.** Detecting Ctrl+C while computing in line input mode requires a handler throughout computation. Ownership and nesting with wait word handlers remain open (section 3).
- **Native processing.** Extend `checkWorkBlock` so the common native loop check handles both budget consumption and interruption. Call it from large transfer and conversion loops added by items 11 and 12. Wait words check interruption themselves under sections 2 and 3, independently of the counted loop.
- **Builds without debugging features.** Omit the entire wordlist (decided).

## 6. Resource ownership

“Other threads” identifies threads reading or writing the resource in addition to the Forth execution thread.

### Existing resources

| Resource | Creator | Closer | Other threads | Shutdown |
|---|---|---|---|---|
| Terminal raw mode and mouse reporting | First `INKEY`, `EKEY` etc. | `host_input.leave` (before line input, `SYSTEM` and exit) | None | Restore with `leave` |
| File IDs | `OPEN-FILE` etc. | `CLOSE-FILE` | None | `closeAllFiles` |
| Pipes (`OPEN-PIPE`) | `OPEN-PIPE` | `CLOSE-PIPE` | None | `closeAllFiles` closes as a pipe (`pclose`, waits for the peer to exit) |
| Directory enumeration | `OPEN-DIR` | `CLOSE-DIR` | None | `host_directories.closeAll` |
| Tcl program | First `TCL` | `TCL-STOP` | None | `host_process.stop` |
| Window | First `SHOW` | User close or exit | Window thread | `host_window.close` |
| Gamepads | First read | Exit | None (no dedicated reader thread in inspected code) | `host_gamepad.close` closes devices and library or evdev descriptors |
| Image pool | `NEW-IMAGE`, `LOAD-IMAGE` | `FREE-IMAGE` | None | `releaseImages` |
| Audio engine and thread | First audio word | None | Audio thread (starts detached and runs indefinitely) | No stop request or `join` path. Ends with the process |
| Audio output device, external playback command and pipe | Audio thread | None | Audio thread | End with the process |
| Sample storage | `LOAD-SAMPLE`, `SAMPLE` | `FREE-SAMPLES` (clears contents) | Audio thread (read-only) | Retained until process exit |
| Block buffers | `BLOCK`, `BUFFER` | `FLUSH`, `SAVE-BUFFERS` | None | Write back on normal exit (`finishBlocks`) before closing files |
| Fonts and framebuffer | `LOAD-FONT`, `SYSTEM-FONT`, `GFX-INIT` | — | None | Release in `main` via `defer` |
| Terminal resize handler | Startup | Exit | Signal handler | Remove in `main` via `defer` |

### New resources

| Resource | Item | Creator | Closer | Other threads | Shutdown |
|---|---|---|---|---|---|
| Terminal display state (alternate screen, paste, cursor, mouse) | 1 | `TERM-MODE!` | `TERM-MODE!`, temporarily disable before line input and `SYSTEM` | None | Restore |
| Pending input (partial sequences, read-ahead) | 2 | Input words | Input words | None | Discard |
| Per-file ID state (read-ahead, end, errors) | 3 | Open word | Close word | Reader thread on Windows | Close with file |
| Reader thread and receive queue (Windows) | 3, 5 | When adding a pipe to waits | When closing file ID | Reader thread | Stop and `join` before closing handle |
| Child process table | 5 | `PROC-*` launch word | Reaping word | None | Request termination and reap |
| Physical key state table and event queue | 8 | Window | Window | Window thread | With window |
| PCM ring | 9 | Start word | Stop word | Audio thread (reader) | Stop (requires a stoppable audio thread) |
| Counted execution budget | 7 | `EXEC-LIMITED` | Return from the same word | None | — |

### Conventions

- **Close resources with the word paired with their creation word.** Make internal cleanup safe to retry after partial failure. Releasing a public ID twice follows the word's contract. CLOSE-DIR and PROC-FREE return EBADF for released IDs. Never rebind stale IDs to other resources.
- **Stop and `join` any other thread accessing a resource before freeing it.**
- **Current shutdown order** (`defer` in `main`) is stop Tcl program → restore terminal (`leave`) → gamepads → window → images → directories → files. Console restoration, output flushing and related actions follow.
- **Proposed revised shutdown order.** (1) Stop child processes as described below. (2) Stop reader threads and `join` them. (3) Close files and pipes. (4) Stop windows and audio. (5) Restore terminal state last to prevent other cleanup output or failures disturbing the restored terminal.
- **Child process shutdown.** Request termination, wait up to a deadline while draining and discarding output, force termination if necessary and reap the child. Stopping readers first could block child output and prevent reaping (untested design concern). Timeout duration remains open.
- **Handle existing `OPEN-PIPE` separately.** It closes through `pclose` and stays outside the new child process table.
- **Make the audio thread stoppable.** Add a stop notification, unblock device output waits, stop callbacks, `join` and release resources. This requires implementation beyond listing audio shutdown in the sequence. Include it in item 9.
- **Keep resources open on errors returning to `QUIT`.** Temporarily disable only terminal display state before line input (item 1).
- **Never reuse handle numbers for new resources within a process.** Access through a closed handle must fail. This is an additional requirement. Current file IDs derive from reusable table slots. Directory enumeration IDs increase within a process but restart at the same value on every launch (`src/host_directories.zig`). Changes to existing file IDs remain open. Fixed standard input/output IDs are exceptions.

## 7. State excluded from dictionary images

`SAVE` and `SAVESYS` exclude resources from section 6 and their state. They already omit pixels, cursor position and editor state. Separate saved user preferences such as display destination from transient queues, connections and other runtime state.

The table describes a fresh launch from a saved image.

| State | Value immediately after launch |
|---|---|
| Terminal display state | All disabled |
| Pending input and queues | Empty |
| Physical keys | All released, no overflow marker |
| Child processes and open file IDs | None |
| PCM streams | Stopped |
| Monotonic clock | Varies by launch. Never compare against a saved value |
| Counted execution budget | None |

- **Allow saving with open resources.** Exclude resources from the image without raising an error.
- **Decide runtime loading (full restoration) and dictionary addition separately.** Full restoration currently preserves host file state and block buffers, releases images and forgets Tcl heap references (`src/core/image_restore.zig`). Exclusion from saves is independent of closing open resources on restoration. Whether to retain or close new resources (child processes, reader threads, PCM and terminal display state) on restoration remains open.
- **Handles left in saved image variables may refer to new resources.** Variables restore as ordinary cells, so their numbers can match resources opened after launch. Current numbering cannot guarantee errors for every stale handle. Such a guarantee would require a design such as per-launch generation numbers in handles. Whether to add this remains open. In all cases prevent crashes.

## 8. Wordlist dependencies

Current builds have 9 options, `float`, `files`, `help`, `tools`, `image`, `graphics`, `audio`, `extension` and `debug`. Adding built-ins changes the dictionary ABI and makes older images unreadable under existing policy.

### User decision (2026-11-18)

**Extensions must be independently removable at build time. Divide them into 3 groups for sound, graphics and the extension module.**

| Wordlist | Option | Included items |
|---|---|---|
| Sound | `audio` (existing) | 9 PCM streams, 10 sound chip register writes (if moved into the core) |
| Graphics | `graphics` (existing) | 8 physical keys, 11 direct-color pixel transfer, 12 drawing helpers |
| Extension module | `extension` (added in 1056, default true) | 1 terminal control, 2 event queues, 3 nonblocking I/O, 4 Unicode processing, 5 child process management, 6 filesystem, 7 execution control and clock words (section 1) |

### Adopted infrastructure and proposals for each feature

- **Option name.** Task 1056 adopted `-Dextension` (default true).
- **The 3 groups have no mutual dependencies at the public word level.** All exclusion combinations must build with retained groups functional. New sound and graphics words and Forth libraries must avoid calling extension module words. Internal Zig components may be shared. Keep wait and clock internals in the core regardless of wordlists. Audio waits already use `graphics_input` to detect interruption.
- **Put clock words in the extension module.** Without the module, emulators run using `UTIME` and `FRAME` (milliseconds). This fallback lacks equivalent monotonicity and fine-period accuracy. Emulators needing periods below 1 ms require both graphics and the extension module.
- **Extension module words depending on other groups.** File ID words in items 3, 5 and 6 require `files`. Item 7 requires `debug` (decision of 2026-11-17). Without a dependency omit just the affected words and allow the build to succeed. The built-in exclusion table (`excluded_builtins` in `src/core/defs.zig`) unions sets across groups and supports overlap. But library loading (`loadWords` in `src/core/library_loading.zig`) adds all definitions in a group without consulting exclusions. Add conditional selection of definitions and Forth libraries. Verify that references to excluded words cannot cause an entire library load to fail.
- **Loading.** Sound and graphics words are absent from the startup dictionary and load through `REQUIRE-AUDIO` and `REQUIRE-GRAPHICS`. Task 1056 adopted registration on first `REQUIRE-EXTENSION` for the extension module too. This limits changes to entry counts and word numbers for programs that skip extensions. The image ABI signature includes the entire built-in enumeration, even unloaded words (`docs/spec/IMAGE_FORMAT45.md`). Adding built-ins changes the signature regardless of loading method. Existing policy does not guarantee image compatibility across implementation versions.
- **Terminal input for `WAIT-FILES`.** Terminal input already works independently of wordlists. Within the extension module, keep terminal-only waits working even without `files`.
- **For words requiring host services, return `HostUnavailable` (-21) on builds lacking them, such as freestanding builds (proposal).** This follows existing `NS` behavior. HOST-OS uses no OS services and returns unknown on freestanding targets.
- **Exclusion checks.** `tests/scripts/verify-extension-matrix.py` tests all 8 combinations of the 3 groups plus representative builds without files/debug and other options. We also added extension to existing individual exclusion scripts. See [Wordlist infrastructure and OS detection](EXTENSION_GROUP_DESIGN.md) for the adopted contract and the implementation record for results.

## 9. Application by item

| Item | Clock | Wait | Interruption | Queue category | Resources |
|---|---|---|---|---|---|
| 1 Terminal control | — | — | — | — | Terminal display state |
| 2 Event queues | Yes | `EKEY-WAIT` | Value 3 | A, C (resize, mouse motion), B (`K-MOUSE` buttons and wheel) | Pending input |
| 3 Nonblocking I/O | Yes | `WAIT-FILES`, write wait | Check during wait | A, D | File ID state and reader threads |
| 4 Unicode processing | — | — | — | — | — |
| 5 Child process management | — | Wait via item 3 words | Same as above | A, D | Child process table |
| 6 Filesystem | — | — | — | — | Existing directory enumeration |
| 7 Execution control | — | — | Counted execution loop | — | Budget |
| 8 Physical keys | — | No new wait word | — | B | State table and event queue |
| 9 PCM streams | Yes | Wait for space | Check during wait | D | PCM ring and audio thread shutdown |
| 10 Sound chip register writes | — | Only if moved into the core | Same as above | D (existing `SOUND` continues waiting) | Audio command queue |
| 11 Direct-color pixel transfer | — | — | Extended `checkWorkBlock` (section 5) | — | — |
| 12 Drawing helpers | — | — | Extended `checkWorkBlock` (section 5) | — | — |

[Item 9](../plans/EMULATOR_CORE_PLAN.md) leaves interruption behavior open, including whether to retain or discard unplayed samples and whether the stop word drains them. Applying section 3's rule that interruption preserves resource state would retain them.

## Decisions needed

The user decided on 2026-11-18 to defer these decisions until prototyping and measurement during each item's implementation. The proposals provide starting points.

| # | Decision | Proposal |
|---|---|---|
| 1 | Monotonic clock representation | 1 cell, nanoseconds, unspecified origin |
| 2 | Clock and wait word names | `MONOTONIC-NS` and `WAIT-UNTIL-NS` (Sigma-specific) |
| 3 | Add Gforth `DEADLINE` (wait until absolute wall time)? | Defer until needed |
| 4 | Time units and no-deadline representation | Relative milliseconds. Zero skips waiting, negative means no deadline |
| 5 | Treat timeout and end as ordinary outcomes, interruption as `THROW` -28 | As proposed |
| 6 | Separate nonblocking writes and waits for space | As proposed. Keep `PLAY` and `SOUND` unchanged |
| 7 | Preserve resource state on interruption | As proposed. Preserve `PLAY` cancellation |
| 8 | Physical key queue capacity and overflow | 256 entries. Drop new entries and set a marker |
| 9 | PCM ring length | Specify at startup with a 1-second maximum |
| 10 | `EXEC-LIMITED` interface, nested budgets and polling interval | Section 5 proposal. Measure before choosing the interval |
| 11 | Shutdown order | Section 6 proposal |
| 12 | Extension module option and loading | Task 1056 adopted `-Dextension` (default true) and `REQUIRE-EXTENSION`. See [adopted specification](EXTENSION_GROUP_DESIGN.md) and implementation record for test results |
| 13 | Include clock words in extension module | Include them. Emulators without the module use millisecond `FRAME` |
| 14 | Scope of conventions | New words only. Keep existing `MS`, `SHOW`, `KEY`, `PLAY` etc. unchanged |
| 15 | ior vs `THROW`, per-word stack effects and outcome precedence | Section 2 proposal for failures. Decide stack effects and precedence in individual specifications |
| 16 | Limit key and character retention guarantee to category A | Yes. Update item 2 documentation too |
| 17 | Detect interruption after stopping reads on a full queue | Open, no proposal |
| 18 | Signal handler ownership during computation, waits and nesting | Centralize entry in `host_wait.zig`. Nesting remains open |
| 19 | Clearing overflow markers and rereading state | Decide in item 8 specification |
| 20 | `EXEC-LIMITED` return point on outer budget exhaustion and state restoration | Unwind to the outer entry. Compare with `CATCH` to decide what to restore |
| 21 | Child deadline and forced termination on exit, stopping audio thread | Section 6 procedure. Timeout duration open. Include audio shutdown in item 9 |
| 22 | New handle numbers, generations across launches and changes to existing file IDs | Never reuse new resource numbers within a process. Generations open. Preserve existing file IDs |
| 23 | New resources on runtime full restoration and dictionary addition | Open, no proposal |
| 24 | Scope of clock consolidation and failure handling | Align with `now` in `host_wait.zig`. Scope open |

## Changes from the Codex review (2026-11-18)

Codex (codex-cli 0.169.0, read-only) reviewed this document. We checked the 16 findings against source before incorporating them. Codex considered the 3-group division feasible as decided. The main recommendation was to avoid promises beyond current implementation guarantees and clearly mark proposals requiring additional work.

| # | Severity | Finding | Source check | Revision |
|---|---|---|---|---|
| 1 | High | `NS` and `MS` wait differently | `MS` uses `sleep_fn` without installing a handler (`words_system.zig` and `sleepMilliseconds` in `main.zig`) | Separated rows in section 2 and listed `MS` among unchanged existing words |
| 2 | High | Deferred loading still changes the dictionary ABI | ABI signature includes the entire built-in enumeration (`IMAGE_FORMAT45.md`) | Changed section 8 rationale to limiting effects on entry counts and word numbers |
| 3 | High | Claiming the audio wait approach preserves other keys exceeds current guarantees | `pushKey` drops keys when full. `windowText` drops characters unless all bytes fit | Section 2 separates current behavior from the new mechanism required (open) |
| 4 | High | Universal interruptible waits conflict with `SHOW` contract #909 | #909 gives no immediate Ctrl+C exit guarantee during creation (`NATIVE_WINDOW_STUDY.md` section 10.10) | Limited scope to new words and added existing word table in section 2 |
| 5 | High | A single `StepLimit` cannot distinguish budgets | Only 1 pair of `step_limit` and `steps_left` exists | Added separate budgets, charging all enclosing budgets and state restoration at entry to section 5 |
| 6 | Medium | Operation counts cannot guarantee a 20 ms response | `checkWorkBlock` charges budget only, ignores interruption and does nothing at zero budget | Made 20 ms a target. Added requirement to extend `checkWorkBlock` and check unlimited runs |
| 7 | Medium | Ctrl+C table needs waits and buffered input | `NS` enables signals even in raw mode. Audio waits install handlers every 3 ms | Narrowed the section 3 table and added notes and open issues |
| 8 | Medium | Missing entries can be completed. Gamepads use state polling | Core drops new keys and old mouse events. Tcl drops new events. Gamepads only read state | Completed the section 4 table, separated gamepads and updated section 6 |
| 9 | Medium | The 4 categories differ from #909 | #909 defines scalar-level acceptance, separate Ctrl+C and mouse state convergence | Split B into B1/B2 and described retained rules and narrower item 2 wording |
| 10 | Medium | Applying outcomes uniformly to existing words changes compatibility | `EKEY` has a dedicated end value. `KEY-IOR` reports host failures as ior | Defined ior vs `THROW` by failure type and preserved existing words. Added write cases |
| 11 | High | Current numbering cannot guarantee errors for saved handles | File IDs reuse table slots. Directory numbering starts at the same value each launch | Reframed sections 6 and 7 as new requirements and open issues |
| 12 | Medium | Distinguish launch, full restoration and dictionary addition | Full restoration preserves file state and block buffers and releases images (`image_restore.zig`) | Limited section 7 table to fresh starts. Left restoration and addition open |
| 13 | High | Shutdown order changes and stopping audio requires new work | Checked `defer` order. Audio thread has no stop path | Added current order, proposed order, child shutdown steps, audio work and missing resources to section 6 |
| 14 | Medium | Clarify clock range and consolidation scope | evdev also has an internal clock. Failure behavior differs | Updated section 1 to specify nondecreasing values with no resolution guarantee and added open issues |
| 15 | Medium | Exclusion table alone cannot select deferred words | `loadWords` adds all definitions in a group | Added required selection logic and clarified independence at the public word level in section 8 |
| 16 | Medium | Section 9 and decision list are incomplete | Item 2 delivers mouse input through `EKEY`. Item 6 uses directory enumeration | Revised section 9 table and increased decision points from 13 to 24. Updated group descriptions in the overall document |

## Validation

This document proposes shared contracts. The [implementation record](../development/CORE_EXTENSION_IMPLEMENTATION.md) separately covers implemented and verified minimal internal components. Check the following during implementation of each item.

- For waits, verify no early normal return, distinct timeout/end/error/interruption outcomes and continuation of partially read sequences on the next call. Substitute host input and clock as in the `EKEY` deadline test in `src/tests/xchar_test.zig`.
- For interruptions, verify that waits and counted execution detect Ctrl+C in line input, raw mode and window contexts. Interactive checks require user input.
- For queues, test capacity, overflow markers and state after rereading.
- For resources, call the close word twice, use a handle after closing it, exit with a resource open and run `SAVE` with a resource open.
- For wordlists, build all 8 combinations of sound, graphics and extension module and verify retained groups work. Without `files` or `debug` verify that only affected extension module words disappear.
- Check that ordinary execution loop speed remains unchanged. Consult the user before timing.
