# Adopted design for PCM streams (998)

English · [日本語](PCM_STREAM_DESIGN.ja.md) · [Index](README.md)

Update, 2026-11-20. The public words (1128) and automated Windows/Linux checks (1129) have been implemented and verified. The [public word implementation record](../development/PCM_PUBLIC_IMPLEMENTATION.md) describes the current scope and results separately. The following is the adopted contract. Acceptance on a Mac (1130) also passed that day ([record](../development/PCM_PUBLIC_IMPLEMENTATION.md#acceptance-on-a-mac-1130)).

2026-11-20, baseline 6512916, Zig 0.17.1. Specification adopted under design task 1125. The public words and host shutdown code had yet to be implemented when the design was first written. A separate record covers the implementation and test results for the internal ring (1126). See the [initial proposal](PCM_STREAM_DESIGN_PROPOSAL.md), [source and API audit](../reviews/PCM_STREAM_SOURCE_AUDIT.md), and [review decisions](../reviews/998-review-response.md).

## Public interface

Before creating a stream, OPEN checks that the host supplies `audio_fn`, a wait scope, a clock, and `audio_wait_fn`. This prevents a host with incomplete support from opening a stream it cannot close.

These words belong to AUDIO. Following the existing convention, internal built-ins use `SND-PCM-*` and `audio.fs` exposes `PCM-*`. The build excludes them with `audio=false`. They do not require debug, graphics, or extension. Invalid numeric arguments throw -24 and invalid address ranges throw -9, preserving the arguments as they were before validation. Insufficient stack space also causes a THROW. Failures related to the state of the target use the existing `errnoIor` mapping. Missing host callbacks throw -21. Host infrastructure, clock, and terminal restoration failures throw -265. If no working device is available, consumption continues silently as before. Use AUDIO? to distinguish this case.

| Word | Stack effect | Contract |
| --- | --- | --- |
| PCM-OPEN | hz channels capacity -- pcm ior | Mono or stereo, fixed s16LE, input frequency 8000..192000 Hz. Capacity must be a power of 2 in 256..65536, with capacity ≤ hz and capacity × 25 ≥ hz (40 ms..1 s). One stream at a time. Return 0,-528 if busy, 0,-524 on allocation failure, 0,-587 (EOVERFLOW) on ID exhaustion, and a positive ID,0 on success. |
| PCM-WRITE | addr frames pcm -- written ior | Copy complete frames without blocking. First check the byte range for the entire request and check for multiplication overflow. A full buffer gives 0,0. A request with frames=0 does not access memory. The source is no longer borrowed when the call returns. |
| PCM-QUEUED | pcm -- frames ior | Return the number of input frames the engine has yet to consume, including the current frame being output by the zero-order hold (ZOH). Return 0,ior on failure. |
| PCM-WAIT | frames ms pcm -- flag ior | Wait for space for at least the requested number of frames (1..capacity). Zero ms polls, a negative value waits indefinitely, and a positive value sets one monotonic deadline. Timeout returns false,0. An interruption throws -28. |
| PCM-STOP | mode ms pcm -- flag ior | Mode 0 discards data and mode 1 drains to the engine. A timeout or interruption while waiting for drain preserves the running state and accepted audio. Once the stop request is sent, enter stopping and wait for acknowledgment within the remaining time. A timeout returns false,0 and an interruption throws -28. Both leave the request in place. A later STOP can check the acknowledgment. |
| PCM-CLOSE | pcm -- ior | Request discard and detach, then wait up to 1000 ms for acknowledgment. Success invalidates the ID. Timeout returns -528 and interruption returns -516. Both retain the ID in closing so CLOSE can be retried. Keep the buffer allocated. |
| PCM-UNDERRUNS | pcm -- u ior | After the first frame of output, count episodes in which the running stream runs out of input. Do not count a continuous empty period repeatedly or count stopped or drained states. Saturate at the u32 maximum and widen to a Forth cell. |

Invalid IDs, closed IDs, and stale IDs from the same process give -521. WRITE and WAIT in stopping, stopped, or closing give -534. QUEUED, UNDERRUNS, and CLOSE remain available after STOP. To play again after STOP, use CLOSE followed by OPEN. There is no implicit restart.

Input may be copied before the consumer acknowledges the attach request from OPEN. Until the new generation is acknowledged, UNDERRUNS returns 0 to avoid exposing the previous stream's count. STOP and CLOSE wait for acknowledgment of the previous attach request before publishing detach, so the mailbox is never overwritten. Resuming a wait does not extend the operation's deadline. Paths that involve waiting enter the scope and poll even when ms=0 or the operation is already ready. They report any observed interruption or restoration failure. Once stopped, STOP and CLOSE can return immediately on the strength of the existing acknowledgment.

When readiness and timeout coincide, validate the arguments and target state, check readiness, and then check the deadline. An observed interrupt or host failure takes precedence over success. Keep the shared signal scope active for the entire wait. Leaving it every 3 ms would create gaps in which Ctrl+C could be lost. Reuse the internal clock, Deadline, signal ownership, and input retention mechanisms. Do not add implicit VM polling.

## Ownership and persistence

Place the Stream, Control, and up to 65536 Frame entries (256 KiB) accessed by the audio consumer in stable storage in the host Engine. Keep them out of State.memory, the sample pool, and memory borrowed from Forth. The host allocates bounded storage once and keeps it for reuse after PCM-CLOSE. Free it only after the consumer has stopped and joined successfully. The only stream state that may reside in State is the current transient logical ID. The consumer never accesses State. Check the VM/owner and ID together to prevent one VM from operating on another VM's stream. Task 1053 separately audits worker VM audio access.

IDs increase monotonically within a process and are never reused. OPEN fails when IDs run out. IDs need not be unique across processes. An ordinary integer saved in an image may match a new stream in a later run, so a generation check alone cannot guarantee rejection. Loading an image never revives an OS resource or stream.

Allow SAVE and SAVESYS. Exclude live handles, rings, and positions from the image. If the current State owns a PCM stream, **reject a full restore as busy (-528) before applying the image**. Retry after an explicit CLOSE. Keep waits and abandonment out of `image_restore.apply`. Typed append and LOAD-DICTIONARY (loading an additional dictionary) preserve PCM on the destination and do not restart playback automatically. The temporary State used by LOAD owns no PCM stream. An unconditional busy check in the shared prepare step for full restore and append would inadvertently prevent append.

## SPSC and resampling

Only the producer updates tail and only the consumer updates head. Publish tail with release ordering after copying frames, and head with release ordering after reading them. Capacity is a power of 2 and divides 2^32, so u32 wraparound preserves the position. QUEUED returns the difference between the producer's tail and the head read with acquire ordering. Leave head on a held frame until its last use.

Use zero-order hold (sample and hold) with integer phase. The existing sound_pcm.Player also uses hold. The new implementation uses an integer ratio to avoid long-term drift. There is no anti-alias filter, so this is a basic resampler. For each output frame, compute `phase+=input_hz`, `advance=phase/output_hz`, and `phase%=output_hz`. Keep the number of frames still to skip because they have yet to arrive in the consumer's `skip` field. Drop them at the start of the next sample. If the required frame is still unavailable, output silence and reset phase and skip to 0. Splitting a WRITE must leave the position unchanged as long as there is no intervening silence.

Duplicate mono samples to both channels. Stereo uses interleaved s16LE. Unaligned input is supported. Add PCM to the existing s16 chip/MML/MOD/SFX output after DC removal and 0.6 gain, using i32 arithmetic and saturating to [-32768,32767]. Preserve the existing audio filter and the DC component of PCM. PLAY(0), CHIPS, FREE-SAMPLES, and STOP-MOD do not implicitly stop PCM.

Control is a single-slot mailbox with release/acquire ordering. The producer never overwrites a pending request until it receives acknowledgment. At a render boundary, the consumer discards the previous stream, resets phase, skip, and episode state for the next stream, and only then acknowledges the request. Sending a stop request alone does not establish that references have been released. Serials increase monotonically and can be compared. A completed request continues to report true. Reserve the last serial for detach so that exhaustion cannot prevent detaching the active stream. Counters and control serials use 32-bit atomics. This keeps the existing Cortex-M0+ freestanding checks free of a dependency on 64-bit atomics. The internal serial is independent of the public handle ID. The callback performs no allocation, locking, waiting, or host calls.

Before draining, the producer sets `draining` with release ordering. When the consumer observes it with acquire ordering, it excludes the intentionally empty tail from the underrun count. If drain times out or is interrupted and the stream returns to running, the producer clears the flag. Actual output with no input then counts again. The `begin` operation leaves this producer-owned flag intact. On reopening, the producer initializes the flag to false after acknowledgment of the previous detach and before republication. After a successful drain, keep it true until detach is acknowledged to avoid counting the tail of the stop wait as an underrun.

Drain ends once the engine has taken the data. Even when QUEUED=0, the OS device buffer may still contain audio awaiting playback. The first version exposes neither the actual playback position nor the position sent to the device. Audio-based emulator synchronization accuracy has yet to be measured.

## Host shutdown (implemented in 1127, tested on a Mac in 1130)

See the [implementation and verification record](../development/PCM_HOST_LIFETIME_IMPLEMENTATION.md). At this stage, the public PCM words and storage ownership were still to be implemented in 1128.

Keep the existing backends. Set stop_requested, stop resubmission, stop the consumer or callback, release OS resources, set thread_exited, join, and then free engine storage. Rollback after initialization failure uses the same ownership state. As a rule, the backend's owning thread releases OS resources so that the VM thread never enters an additional unbounded driver call after a join within the deadline.

The default shutdown deadline is 1000 ms. If the consumer is still running, report failure and retain ownership of the buffer, Engine, and device. A thread that has yet to stop must have no references to a freed State or runtime. The process may exit with a failure status. This does not count as successful cleanup or a normal audio stop. Never restart a host whose shutdown is incomplete.

| Backend | Adopted behavior |
| --- | --- |
| Windows waveOut | Check for stop with a bounded 100 ms event wait. Stop resubmission, call waveOutReset, unprepare prepared headers, close the device, and close the event. Clean up each completed stage if open fails midway. |
| Linux Pulse simple | Keep the current backend. Check for stop between writes. Never free the stream from another thread to interrupt a blocking write. If shutdown misses the deadline, report incomplete shutdown as above and retain ownership. Decide on an asynchronous implementation after separate measurements. |
| Linux ALSA | Use nonblocking mode. On EAGAIN, wait for a bounded interval and check for stop again. Check for stop on partial writes and recovery as well. The owning thread handles drop and close. Roll back failures in open and set_params. |
| Linux pipe | Make the dedicated writer nonblocking and use a bounded poll. Retain the PID and group. Send EOF, wait until the deadline, use TERM/KILL, and reap the specified PID. Avoid double reaping with the process registry. Also check file descriptor and child cleanup after partial spawn failures. |
| macOS AudioQueue | Set stopping so the callback skips rendering and enqueueing. Mark the thread exited only after synchronous Stop and Dispose succeed on the owning thread. Keep the engine allocated until then. |
| silent | Check for stop and exit even during bounded sleeps and catch-up. |

Abandoning Pulse remains a failure path. Use a blocked backend fixture to verify that shutdown returns failure within the deadline and retains storage for a consumer that has yet to stop. Complete cleanup within 1000 ms cannot be guaranteed for every device or driver failure. Distinguish information from the original API documentation from observed measurements.

## Tasks and completion criteria

Design (1125) precedes the internal ring, conversion, and Engine mixing (1126) and host lifetime (1127). These precede public words, ownership, images, and shutdown (1128), followed by Windows/Linux acceptance (1129) and testing on a Mac (1130). Keep the parent task 998 open until the public words and OS checks are complete. Waiting for the Mac checks need not hold up all work on 1126, 1127, and 1129.

For 1126, check full and partial writes, wraparound, signed and unaligned data, split input and all rates, underruns, delayed mailbox acknowledgment, reuse and exhaustion, ordering with two real threads, existing sound tests, and mixing. For 1127, check operation without a device, resource counts over 20 open/close cycles, ownership retention on timeout with a blocked backend, pipe child reaping, and rollback at every initialization stage. For 1128/1129, check atomic failure on invalid arguments, millisecond deadlines, interruptions, retries while closing, startup from a saved application, normal execution, THROW, interruption, word set exclusions, and the English and Japanese HELP and complete word references. Keep listening tests separate from numerical capture.
