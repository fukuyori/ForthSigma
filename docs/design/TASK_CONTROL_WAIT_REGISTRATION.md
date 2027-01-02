# Task Control 03-A (1368) — Wait registration design

English · [日本語](TASK_CONTROL_WAIT_REGISTRATION.ja.md) · [Index](README.md)

Created 2026-11-24 for 1368 under 1051 and 1048.
Status — Internal design for follow-up implementation. Implementation, reproduction testing and measurements remain separate. Public word names, stack effects, numeric values and error codes remain open.

## 1. Basis and design boundaries

Connect input, I/O readiness, task termination and monotonic deadlines to common registration. Include paint completion only on capable backends. This follows the user's D08 decision (`docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md:50` and `docs/design/TASK_CONTROL_METHOD_DECISION.md:189`–`190`). Section 10 of the detailed plan requires handling readiness before and after registration and during removal, simultaneous readiness and recovery from coalesced notifications (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:268`–`285`). Structure names and internal rules below are design proposals. They make no claims about existing implementation.

| Source | Application here |
|---|---|
| `docs/design/TASK_CONTROL_METHOD_DECISION.md:164`–`190` and `docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md:43`–`50` | The restricted independent VM is a verification candidate. Keep periodic per-instruction cancellation checks off the normal path. Use a fresh VM each time and retain termination and RELEASE decisions |
| `docs/spec/TASK_CONTROL_STATE_MACHINE.md:67`–`99` | Use termination through atomic host removal, or seal completion → release publication → acquire receipt → host finalization. WAIT expiry and waiter interruption leave target termination unchanged |
| `docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:798`–`802`, `docs/reviews/CORE_EXTENSION_WORKER_STATE_AUDIT.md:8`, `:25` and `:31` | Identify targets by value and keep main input, UI resources and Writer separate from workers |
| `docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md:564`–`574` | Respect ownership boundaries of the decoder and modern_depth. Avoid reentrant queries in input callbacks |
| `docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md:532`–`537` and `docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md:173`–`178` | Adding waits leaves worker permissions unchanged. Cancellation propagation and public errors require separate implementation and decisions |
| `docs/development/TASK_CONTROL_PROTO_1352.md:178`–`183`, `docs/development/TASK_CONTROL_PROTO_1353.md:73`–`76` and `docs/development/TASK_CONTROL_PROTO_1354.md:62`–`68` | Partial prototypes for cancellation, isolation and Snapshot cannot establish that integrated waiting and collection work |
| `docs/development/TASK_CONTROL_PROTO_1355.md:322`–`326` and `docs/development/TASK_CONTROL_PROTO_1356.md:220` | Generated code and single-VM evidence cannot establish combined wait responsiveness or cost |

Approved usage conditions specify normal operation at 60 Hz, management occupancy of main at most 1 ms per turn, input reflected in state within 16.67 ms, display updates within 2 cycles and TUI terminal updates within 50 ms. Stop within 10 ms and collect within 100 ms of a request. Publish termination for queued cancellation on the next main turn and within 10 ms (`docs/manual/TASK_CONTROL_USAGE_CONDITIONS.md:165`–`166`). These values constrain the design. Compliance requires separate evidence.

## 2. Ownership and internal data

A single owning host thread serializes registration, validation of all targets, input decoder progress, public ledger updates, RELEASE acceptance and return finalization. OS I/O helpers, rendering threads and Forth workers may exist but never modify the host ledger or registration array. The existing ResourceTable also requires a single owner thread (`src/core/runtime_base.zig:70`–`72`). Never create multiple consumers of the same Wake. Existing Wake supports one consumer and multiple producers, prohibits moving after sharing and prevents destruction while in use (`src/host_wake.zig:1`–`3`).

Represent common registration with the following logical data. The Forth ABI remains separate.

| Data | Contents and rules |
|---|---|
| Registration ID | Owner and nonreusable registration generation. Identifies delayed notifications for removed registrations |
| Target description | Target number within this call, kind, resource ID and generation, requested conditions. I/O separates read and write. Paint includes window generation and fixed target number |
| Retained reference | Internal reference to a validated target. Retain the underlying object until removal even after external ID invalidation |
| Notification destination | Common host Wake. Producers never reference the wait call's stack or return array |
| State | Preparing, registering, removing or removed. Track registered portions for rollback on failure |
| Deadlines | Absolute call deadline D and next internal processing deadline S, both represented by Instant from the same Clock |
| Return record | Stores observations for every target, waiter interruption, call expiry and host failures |

Allocate target list and return capacity before registration to avoid discarding ready conditions on return. Duplicate specifications of a resource may share internal references and monitoring but must map back to each original target number. Reject excess capacity, invalid IDs, wrong owners, wrong kinds and missing capabilities during complete preflight. Never wait only on the valid subset. Task 1369 specifies finite limits on target count and allocation. Charge these to the overall additional 128 MiB budget. The 16-entry task ledger does not set the wait target limit (per-resource limits `docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:845`, overall conditions `docs/manual/TASK_CONTROL_USAGE_CONDITIONS.md:163`).

## 3. Ready conditions and return values

Return the set of target numbers found ready during a query pass, including every ready target. Each element holds target number, kind, validated identity, readiness reason and supplemental information. Use an array internally. Public representation remains a separate decision.

| Target | Reasons and supplemental information |
|---|---|
| Input | Semantic event available, EOF or input failure. Retain the event in the existing input retrieval path without consuming it during the wait |
| I/O | Readable, writable, EOF, failure or close. Observed availability reserves no guarantee of full success on subsequent operations |
| Task | Host-finalized succeeded, failed or cancelled, or target release. Record termination and identity without fetching or consuming results |
| Clock | Reaching the registered absolute time. Return under its own target number separately from overall call deadline D |
| Paint | Backend paint completion at or above the fixed target number, window close, generation invalidation or capability loss. Physical presentation remains separate |

Retain waiter interruption, D expiry and host failures independently of the set in the return record. Preserve all simultaneously observed input, termination, deadlines and interruptions. Where an internal caller needs a single exit category, prioritize failure → waiter interruption → nonempty ready set → D expiry while retaining the set and every flag. Public value mapping remains open.

After complete preflight, return existing readiness without OS waiting. Even if D has already arrived or the wait is 0, query every target at least once and report the ready set alongside the deadline flag. A cancellation request alone cannot satisfy task termination. Follow the state machine contract for immediate return of finalized termination (`docs/spec/TASK_CONTROL_STATE_MACHINE.md:92` and `:97`–`99`).

The set records observations over one pass. Different OS resources may be observed at different instants. Check each target under its provider lock or at the acquire publication boundary. Include conditions arriving during set construction if observed by that check. Later arrivals remain available from retained state next time. Returned readiness creates no reservation for retrieval.

## 4. Registration through removal

### 4.1 Preparation and observing the wake generation

Validate owner, target generation, capability, requested conditions and capacity. Retain internal references without consuming semantic input or results. Obtain start time through Clock.now and construct D once. Use existing Deadline behavior where negative duration means indefinite waiting and addition overflow fails (`src/core/runtime_base.zig:23`–`35`).

Prohibit auto-reset Wakes or events other than the common Wake as combined wait targets. Exclude file_wake and painted_event too. Add provider notification paths to the common Wake (sections 6.2 and 6.5). Only the owning host in this procedure consumes the common Wake. Observe its generation g **before querying target state**. Existing observe uses an acquire load (`src/host_wake.zig:73`–`74`). The next state recheck must recover notifications sent before registration by already active providers.

### 4.2 Registering targets

Give each provider internal register, nonconsuming probe and unregister operations. register connects a notification path or OS monitor to the retained target and returns the boundary at which the connection became active. When provider publication races with connection, serialize them under one lock or compensate through a post-connection probe and persistent state. All changes after successful registration must be observable through the common Wake or an OS target waited on concurrently.

On partial failure, remove connected items in reverse order and wait for active callback references to end before releasing retained resources. If an existing reader was started and belongs to the resource, ending the wait alone must never destroy it. Record newly acquired registration resources separately from continuing I/O resources.

### 4.3 Rechecking conditions

Receive completion reports at the host using acquire and finalize state machine termination. For queued cancellation and queue expiry, also apply terminal states for items atomically removed by the host before probing all targets in this turn. These host-local terminal updates need no notify (section 6.3). Then probe every target. Advance the input decoder without blocking, query retained bytes, EOF, errors and I/O availability, and query the fixed paint generation and number. Continue past the first ready item.

Then collect waiter cancellation, invalidation due to owner exit or RELEASE and deadlines using Clock.now. If the set is nonempty or there is a removal reason, interruption or D expiry, continue to 4.6. Return to host processing if internal work remains or the turn budget is exhausted. Never sleep with pending work.

### 4.4 Waiting until a single deadline

Compare generations immediately before sleeping. If the generation differs from g, skip sleep and proceed to 4.5. Otherwise pass g and the absolute deadline to the common wait. Require the OS target to retain notifications arriving between generation comparison and OS wait.

OS wait deadline E is the earliest of D, any target clock deadline, the next frame, input decoder decision time, queue expiry, next cancellation or collection processing deadline and notification failure recovery turn deadline. Keep internal deadlines even when D is indefinite. An internal deadline triggers another pass without fabricating D expiry. Never rebuild D from current time plus the original relative duration after each wake.

Existing WakeOps.wait_fn can wait for one Wake until a deadline but cannot accept arbitrary input and I/O OS targets (`src/core/runtime_base.zig:16`–`20` and `src/host_wake.zig:125`–`139`). Add a host-internal multiplexed wait for common Wake and OS input and I/O targets together. Direct use of existing wait_fn requires every provider to bridge to the common Wake.

On POSIX include the common Wake read end and input and I/O fds in the same wait set. Always consume notifications in this order — first read a bounded amount from the Wake pipe per turn, then perform pending.swap(false, .acq_rel), then compare the generation again with saved g (`src/host_wake.zig:148`–`155` and `:129`). Preserve this order even when another fd triggers the pipe read. Leaving pending true may cause later notify calls to skip writing, allowing sleep until deadline E on an empty pipe (`:104`). Retry on read INTR. Treat EOF and errors as host failures and avoid going back to sleep directly.

On Windows wait simultaneously for the common Wake event and monitorable input and I/O targets. A dedicated thread handles window messages. Host waits never pump them (`src/host_window.zig:1290` and `:1727`–`1729`). Add paths that publish lock-protected state for paint completion, close and window input before notifying the common Wake. Existing painted_event is auto-reset. Retain it for frameWait but exclude it from combined waits (`:528`, `:772`–`782` and `:1786`–`1790`). Existing I/O workers also need connection to the common Wake. Adopt startup integration from section 6.2. Include nonblocking child input draining in host turns. Keep native wait target acquisition and waiting within the host. Never expose OS pointers to Forth. Add safe borrowing of Wake's internal OS target and the notification consumption procedure above. No separate consumer may drain the common Wake.

### 4.5 Rechecking and rearming

notified, timeout and cancelled trigger requery. They cannot directly determine target readiness. Existing Wake prioritizes cancellation → generation change → deadline, so a single Outcome cannot represent simultaneous conditions (`src/host_wake.zig:128`–`134`).

Keep registration active, observe a fresh g first and then probe all targets under 4.3. Repeat this order on every retry. Never refresh g alone after requery and go straight to sleep. This would absorb notifications arriving just after probe into the new g. Retry for unrelated notifications, stale OS signals or restart alone, preserving D.

### 4.6 Finalizing return and removing registrations

The host sealing the return record defines the return boundary. Reflect any RELEASE accepted by the host before that point as target release. Never return termination for that same target instead. Treat external operations after sealing as subsequent work. Preserve readiness of other targets.

After sealing, transition to removal, disconnect notification destinations and synchronize with the end of active callback references before releasing registration references. Never wait for callbacks or workers to finish while holding provider locks. Preserve new conditions arriving during removal in provider queues, terminal states, completion numbers, EOF and similar persistent state for subsequent queries. Removal never resets provider state or Wake generation.

On removal failure retain remaining references and targets and record host failure and incomplete collection. Never report successful removal or free memory still referenced by callbacks.

## 5. Conditions for preventing missed events and analysis of races

This reasoning assumes providers publish state before notification and retain it until retrieval, probe synchronizes correctly, post-registration changes connect to wake paths and there is one consumer. Current Wake also requires notify after state update and observe before state query (`src/host_wake.zig:1`–`3`). The following design argument depends on follow-up implementation satisfying these assumptions. Physical testing is separate.

| Point of readiness or race | Observation and handling |
|---|---|
| Before first g observation | Even with no generation change, post-registration probe reads retained state. Never sleep on already satisfied conditions |
| After observing g and before registration | Probe finds retained state even without a notification destination. Provider contracts must offer more than a transient pre-registration pulse |
| Immediately after registration and before probe | Probe reads readiness. Coalescing notifications leaves the answer unchanged |
| After probe and before OS registration | Requery immediately on a difference from g, or a persistent OS signal wakes the waiter. Preserve state-before-notification order |
| During OS waiting | Return via common Wake or a concurrently watched target and requery every target |
| Multiple simultaneous conditions | Scan all targets into the set. Neither the first OS handle returned nor notification counts determine membership or size |
| Cancellation and D expiry | Keep both flags on final requery along with ready targets. Never send CANCEL to the target task or change its termination |
| Task CANCEL and normal completion | Receive published completion and return state machine termination. A true request marker alone cannot produce cancelled (`docs/spec/TASK_CONTROL_STATE_MACHINE.md:76`–`81`) |
| RELEASE before sealing | Return target release. Continue receiving internal worker completion and collecting resources |
| Readiness after sealing or during removal | Avoid retroactive additions to this return set. Retain state for the next query. Destroy notification callbacks only after synchronized reference removal |
| Duplicate or coalesced notifications | Generation indicates change only. Recover through a complete probe of retained state. Notification counts cannot measure job counts |
| Continuous unrelated notifications | Keep D unchanged. Use bounded turns to reach clocks, cancellation and other targets. Prevent endless notification draining |

Existing POSIX Wake coalesces notifications with pending. The new multiplexed wait must likewise read the pipe → pending.swap(false, .acq_rel) → compare again with the saved generation. Current implementation resets pending after reading and compares generations on the next loop (`src/host_wake.zig:103`–`113` and `:145`–`156`). Windows uses auto-reset events with a separate atomic generation (`:26`, `:34`–`35` and `:98`–`101`). On both systems always recheck conditions after clearing OS signals.

If another host path consumes an auto-reset event, a failed probe may be followed by provider notification, consumption by the other path and a combined wait sleeping until E. Existing fileWaitFiles also waits on file_wake (`src/main.zig:1719`–`1721`). Excluding all auto-reset objects except common Wake avoids this race. In current sources fileWaitFiles observes at line 1684 before probe (`:1683`–`1685`).

OS conditions may cause I/O readiness to disappear. Distinguish this from notification loss. Retain arrived input in host-owned queues and preserve EOF, failures, termination and paint numbers. Writable probes report current state and permit partial acceptance and further waits for subsequent WRITE. This design gives no guarantees for another external consumer reading the same input.

OS notification failure and generation exhaustion differ from normal coalescing. Existing notify may return ResultOutOfRange at the generation limit and HostFailed on OS failures (`src/host_wake.zig:93`–`111`). Producers retain a separate failure latch and completion state. The host must requery at a finite internal turn deadline. Never ignore notify failure and wait indefinitely. Treat exhaustion as notification infrastructure failure. Never reset, wrap or move a Wake in use. Replace only after all users stop and unregister.

## 6. Provider integration and additional implementation

### 6.1 638 — Input

Current event_input.ready queries modern(self, 0, true) and retains retrieved data in pending for legacy mode (`src/core/event_input.zig:55`–`68`). standard.read peek preserves input without finalizing semantic state and handles Ctrl+C UserInterrupt and EOF (`src/core/standard_event.zig:129`–`159`). The modern redirection branch calls FileOps.event_wait without passing peek. Avoid reusing this branch directly for common probe (`src/core/event_input.zig:155`–`164`).

The added adapter advances the normal input decoder without blocking on the owning host and retains events, EOF, errors and interruptions separately. For redirected input use the nonconsuming probe from 639. Return retrieved bytes to the same source in order. Add access to pending decision times such as ESC as internal deadlines. The existing decoder sets a 50 ms deadline from the start of ESC (`src/core/standard_event.zig:164`–`167`).

Windows console input polls GetNumberOfConsoleInputEvents/ReadConsoleInputW without a dedicated input notification thread (`src/host_input.zig:534`–`545`). Combined wait probe must also move irrelevant records such as focus and key releases from the OS to a host-owned queue for ordered decoder processing. This movement leaves semantic events unconsumed. Leaving records in the OS can keep the console handle signaled and cause busy looping that may exceed the 1 ms management limit per turn. On reaching queue capacity or turn budget, return control to the host with pending work and skip OS wait.

Check both OS input targets and host read-ahead, unread, pending and decoder state. Drain window and child input to host-owned queues. Connect empty-to-nonempty transitions, EOF, failures and input mode changes to common wakeup. Avoid requerying the same decoder during provider callbacks. Defer to a later turn if necessary. Keep the shared modern_depth boundary away from workers (`docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md:564`–`574`).

### 6.2 639 — I/O readiness

Existing FileOps includes io_check, wait_files, read_available, write_available and event_wait (`src/core/host_interface.zig:55`–`60`). After validating all IDs, fileWaitFiles prepares readers/writers and checks readiness via writableProbe, retained bytes, stdinProbeByte/filePollByte and pushback (`src/main.zig:1660`–`1671` and `:1685`–`1708`). Extract and reuse this probe in an internal adapter. Never consume data via READ/WRITE to query wait conditions.

Windows readers notify file_wake returned by ioWake, and start rejects a different Wake while running (`src/main.zig:1222`–`1224`, `:1304` and `src/host_file_reader.zig:50`–`68`). Keep destinations stable across waits. This design adopts connection at startup to a common Wake with resource lifetime. Allocate it before first reader or similar startup and unify notification destinations and consumption procedures for ioWake and existing I/O waits. Never migrate by passing another Wake to start on a running reader. Reconnect resources requiring migration only after current users stop, references end and retained data is protected. Excluding existing file_wake from multiplexed waits unifies generation and consumer and avoids tracking consumption of auto-reset events through other paths. Task 1369 implements startup, migration and integration with existing waits.

On POSIX move fd/POLL.IN and OUT construction from existing fileWaitFiles into simultaneous waits (`src/main.zig:1723`–`1725`). Also probe host stdio read-ahead and pending decoder state. Preserve EOF, failure and close as reasons for returning ready. Existing Windows queues, POSIX poll and read-ahead are documented at `docs/development/ASYNC_IO_IMPLEMENTATION.md:7`–`9`.

### 6.3 Task termination

Workers seal the completion area, publish with release and notify common Wake. The host receives with acquire, checks internal ID and association and finalizes ledger termination once (`docs/spec/TASK_CONTROL_STATE_MACHINE.md:73`–`79`). Probe reads finalized termination and external validity. Worker notify alone cannot establish succeeded.

For queued cancellation, host and worker race for atomic removal. Host acquisition finalizes unstarted termination once (`docs/spec/TASK_CONTROL_STATE_MACHINE.md:67`). Queue expiry also requires exclusive acquisition and terminal publication. Task 1366 defines its exact representation (`:71`). Apply these host-side terminations to the ledger without notify before probing all targets in this turn. WAIT's own D expiry never terminates the target task.

Connect the 1366 completion area to the host common Wake. In 1369 integrate draining completions → finalizing termination → probing all targets. Drain completion of released internal tasks too. Never discard reports because external IDs are invalid. WAIT consumes no results. Never pass the ledger itself to a worker callback.

### 6.4 Monotonic clock, cancellation and signals

Reuse Clock.now, Deadline.expired and remainingMilliseconds (`src/core/runtime_base.zig:6`–`47`). Use the same Runtime clock throughout and round remaining time only when converting to OS waits. Support the same procedure with an injected fake clock. Retain absolute deadlines for individual clock targets and reflect the earliest in E.

Keep waiter cancellation separate from each target task's Cancellation. Cancellation.request only release-stores the marker and cannot wake the OS alone (`src/core/runtime_base.zig:52`–`59` and `src/host_wake.zig:132`–`134`). Always add the path from request publication to common notify. Runtime-wide shutdown can use existing beginShutdown's marker → notify sequence (`src/host_runtime.zig:71`–`75`). Runtime.wait always uses Runtime's own token, requiring an adapter for wait-specific tokens as well (`:56`–`59`).

Reuse host_wait's signal and terminal restoration paths while keeping waitWithRuntime separate from combined waits. Its current loop uses Sleep/nanosleep of up to 20 ms and waitUsing rejects nesting (`src/host_wait.zig:330`–`367`). Existing Wake also only rechecks cancellation at intervals of up to 20 ms (`src/host_wake.zig:132`–`139`). Those values cannot establish the 10 ms requirement. The current POSIX handler only sets an interruption marker (`src/host_wait.zig:108`–`111`). Async-signal safety of Wake.notify in a handler has yet to be established, so avoid direct calls. In 1369 allow the handler only to set a marker verified async-signal-safe and write to a preallocated nonblocking self-pipe. Connect that pipe to multiplexed waits and add a path for normal host turns to receive the marker and issue required common notifications. Retain finite internal deadlines and manage signal ownership within one scope. Report restoration failures and preserve existing restoration priority (`src/host_wait.zig:363`–`367`).

Maintain separate deadlines for WAIT's D, queue residence, cancellation request to stop, collection and frames. Queue deadlines are G1 50 ms, G2/T1 100 ms and I1 200 ms. Task 1366 owns transitions (`docs/spec/TASK_CONTROL_STATE_MACHINE.md:71`). WAIT timeout cannot fabricate queue expiry or stop completion.

### 6.5 1043 — Paint completion on capable backends

Existing windowWait branches to Linux, macOS and Windows (`src/host_window.zig:122`–`127`). Windows frameWait targets the initial frames_shown and checks frames_painted and window existence, including time to acquire the lock shared with rendering (`:774`–`798`). Linux requeries the shared number every 1 ms (`src/host_window_linux.zig:163`–`177`). macOS advances readChildInput and waits while updating the number from PAINTED (`src/host_window_macos.zig:585`–`603`). None implements common registration.

Task 1370 adds capability queries, window lifetime generations, a fixed target number at registration, nonblocking completion queries and notification paths for completion, close and capability loss. Never move the target to later SHOW numbers. A later image painted at or above the target number satisfies the target. After closing and reopening a window, never satisfy an old registration with the new window's number.

On Windows send common notifications after publishing completion number updates and close. Separate short state query and registration synchronization from locks held during lengthy painting. On Linux connect notifications to shared updates too. On macOS connect I/O reading child PAINTED messages to common waits and turns so the waiting host never stalls by failing to drain its own input.

Detect and reject unsupported backends, missing windows and nonexistent targets at registration. After registration report close as target release and lost capability as capability loss. Minimization never counts as paint completion. Wait for redraw or D. Never substitute a timer for paint completion on incapable backends. Physical presentation and backend paint completion are separate (`docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:549`).

## 7. Why sequential existing waits are insufficient

WAIT-FILES returns at the first ready I/O target. Internally it waits only for the I/O Wake or fd (`src/main.zig:1685`–`1725`). WINDOW-PAINT-WAIT maps kind and ms to a Boolean without explicit registration target numbers or removal operations (`src/core/host_interface.zig:332`–`338`). Existing paint waits also have a contract of continuing through key input and Ctrl+C (`docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:552`).

Calling WAIT-FILES → paint wait → task wait sequentially therefore delays response to other conditions satisfied during earlier waits. Passing the original relative duration to each call also extends the overall deadline. Sequential 0-duration probes can be reused, but if none are ready, transition to a single OS wait set with deadline E. This meets the detailed plan's prohibition on sequential wait calls (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:274`–`280`).

## 8. Target lifetime and collection

Retain target objects, notification destinations, tokens and registration records from registration reference acquisition through completed removal. Check public IDs by epoch/serial, owner and kind. Slot position alone is insufficient (`src/core/runtime_base.zig:63`–`68` and `:97`–`108`). For existing integer IDs such as I/O IDs, add lifetime generations and pins in the registration adapter. Never follow a replacement target occupying the same slot after close.

On close/RELEASE first invalidate external access, publish target release and wake, then physically free resources after registration references disappear. Avoid a synchronous close that waits forever on the host's own wait removal. Process the close request, advance wait removal and reference release, then collect.

Reject new WAIT after task RELEASE as an invalid ID without side effects. End existing registrations with target release, retaining running VMs, completion areas, Snapshots and similar resources via separate execution references (`docs/spec/TASK_CONTROL_STATE_MACHINE.md:94` and `:105`–`115`). Wait removal alone cannot establish stop, join or completed result copying. Existing remove also neither stops nor destroys payloads (`src/core/runtime_base.zig:71` and `:110`–`116`).

At owner exit stop new registrations, remove all registrations and destroy notification destinations only after callback references end. If workers or readers borrow a destination, first confirm stop and join or equivalent reference disappearance. On inability to stop or remove, retain target and destination and diagnose incomplete collection. Never free retained memory solely because 100 ms have passed since a request (`docs/spec/TASK_CONTROL_STATE_MACHINE.md:119`–`127`).

## 9. Implementation items for 1369–1372

| Assignment | Implementation and handoff |
|---|---|
| 1369 — Input, I/O and deadlines | Implement common registration and full probing, target generations and pins, partial failure rollback, the complete ready set, separate D/E, multiplexed OS waits, next input decoder deadline, nonconsuming stdin/redirect queries, I/O notification integration, signals and waiter interruption and a notification failure latch. Connect the 1366 completion area and finalization. Specify target and memory limits and API changes |
| 1370 — Paint completion | Connect capability, window generation, fixed targets, probe/register/unregister, close and capability loss, short state publication and macOS child input progress. Distinguish painting from physical presentation |
| 1371 — Scheduling | Process bounded amounts of input, I/O, completion, paint, cancellation and collection per turn. Resume unfinished work. Rotate the scan start to prevent starvation by repeatedly ready early entries. Separate full queries from expensive result copying and application and split the latter. Include queue and 10 ms/100 ms deadlines in E. Keep cancellation independent of a 60 Hz-only cycle |
| 1372 — Reproduction tests | Integrate 1369–1371 with the synchronization points below. Record state, generations, registrations, retained references, returned sets and removal for assessment. Distinguish fake-clock ordering checks from actual hardware response and cost acceptance |

The 1 ms management budget per turn gives no license for busy looping. Avoid unnecessary periodic probes. Wake on notifications, OS targets and the earliest deadline. Return to the host without sleeping when work remains and avoid unlimited draining of any one target. Obtain separate confirmation from Lemon for required performance measurements. This task takes none.

## 10. Follow-up reproduction tests

These are planned tests. Fix ordering with a fake clock and pause points at registration, probe, OS wait entry, return sealing and removal. Avoid relying on arbitrary sleeps to induce races.

- W01 — Make input, I/O, termination, clock expiry and paint individually ready before registration. Verify the corresponding target numbers return without OS waits.
- W02 — Insert publication and notification before observing g, between observation and registration, just after registration, just after probe and immediately before OS wait. Verify requery returns readiness.
- W03 — Insert notifications between observation of g and probe during requery and after probe. Check that rearming never absorbs a notification and sleeps. Also check that separate file_wake and painted_event stay outside the combined set.
- W04 — Make input, I/O, task, clock and paint ready simultaneously. Verify every target number and reason returns without consuming input or results.
- W05 — Inject duplicate targets, unrelated notifications, coalescing, stale OS signals and restart. Check that the set and D remain unchanged.
- W06 — Pair waiter interruption and D expiry, readiness and interruption, and readiness and D expiry in one turn. Check retention of the set and both markers and unchanged target task state.
- W07 — Order CANCEL before and after normal, failed and cancelled returns. Verify only finalized termination under the state machine is returned. For queued cancellation or expiry atomically acquired by the host, verify the same turn's probe sees termination without notify.
- W08 — Insert RELEASE before and after registration, immediately before sealing and after sealing. Verify new WAIT rejection, target release for existing waits and continued receipt of internal completion.
- W09 — Inject input arrival, I/O EOF, termination and paint completion during removal. Verify retention until callback references end and retrieval from retained state on the next query.
- W10 — Inject invalid IDs, wrong owners, wrong kinds, insufficient capabilities, short capacity and partial registration failures. Check complete preflight or reverse removal, reclamation of partial acquisitions and unchanged input order.
- W11 — Check ordinary input, redirection, read-ahead, split UTF-8, ESC decision deadlines, EOF, Ctrl+C and input mode changes. Detect decoder reentry. Feed only focus and key-release records to the Windows console and verify the wait avoids spinning after transfer to the host.
- W12 — Mix migrated Windows reader/writer resources, POSIX fds and stdio read-ahead, reads, writes, EOF, failures and close. Verify progress in common waits and later I/O. On POSIX fix the Wake drain order even when another fd fires. Insert notify at each boundary of read → clear pending → recheck generation to detect missed notifications.
- W13 — Test unsupported paint, absent window, minimization, close, reopening, SHOW after fixing the target, capability loss and macOS PAINTED arrival. Verify other generations and physical presentation cannot count as success.
- W14 — Use a fake clock for 0 duration, already expired deadlines, indefinite D, addition overflow, earlier internal deadlines and repeated notifications. Verify D remains fixed and internal deadlines never report D expiry.
- W15 — Inject notify failure, generation limit, clock failure, OS wait failure and removal failure. Verify bounded detection, requery of retained state, reference retention and collection diagnostics.
- W16 — Provide continuous input, I/O and completions simultaneously. Check progress of other conditions and deadlines under bounded processing and rotating scan starts. Detect OS waiting while work remains.
- W17 — Order owner exit before and after completion, close and removal. Verify notification destinations remain alive while borrowed and unresponsive work remains retained for collection.
- W18 — Release and reuse the same slot. Ensure stale registrations, delayed notifications and old IDs never affect the new target.

Existing I/O tests appear in `docs/development/ASYNC_IO_IMPLEMENTATION.md:40`–`62` and Windows paint acceptance in `docs/validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md:207`–`210`. Keep those passes separate from results of the common registration tests above.

## 11. Open checks at this stage and user decisions

Common registration, OS multiplexed waiting, separate nonconsuming probes, target pins, paint capability and generations, callback removal synchronization, notification failure recovery and bounded scheduling are designs here. Integrated behavior remained to be checked at this stage, as did 60 Hz, 1 ms per turn, input responsiveness, 10 ms stop and 100 ms collection. See the [acceptance summary](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.md) for subsequent measurements and acceptance.

Public word names, stack effects, ready set representation, error values, final adoption and public exposure remain user decisions outside this document. Retain D08, existing finite usage conditions, immutable termination and retention after RELEASE. If the implementation cannot meet usage conditions, present cause logs, differences and alternatives for reconsideration.

## Appendix A. Counts and verification commands

This work includes no recounting of source items or performance figures and no measurements. Existing numerical conditions are quoted. The following PowerShell command counts only test specification items in this document.

```powershell
@(Select-String -Path docs/design/TASK_CONTROL_WAIT_REGISTRATION.md -Pattern '^- W\d{2}：').Count
```

The result was 18 planned items. Static verification also checked that referenced files and line numbers exist and the specified prohibited words are absent from the text. No implementation tests or measurements were run.
