# PCM03 Audio host shutdown and cleanup (1127)

English · [日本語](PCM_HOST_LIFETIME_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-20, baseline main `416caf9`, Zig 0.17.1. Implementation and verification record for 1127. The preceding PCM design and internal ring had been committed and pushed as 416caf9. The host changes described here were still uncommitted. See the [adopted design](../design/PCM_STREAM_DESIGN.md), [review assessment](../reviews/1127-review-response.md), and [raw data and source fingerprints](../measurements/2026-11-20-audio-lifetime.json).

**At this stage the public PCM words, host allocation and ownership of PCM Frames, and image integration were still scheduled for 1128.** Keep 998 open and retain the Mac acceptance task 1130. (Update, 2026-11-20. After implementation of 1128, task 1130 [ran and passed on a Mac](PCM_PUBLIC_IMPLEMENTATION.md#acceptance-on-a-mac-1130).)

## Implemented behavior

- Keep the audio thread joinable. Shutdown requests a stop, cleans up the backend, publishes exited, joins the thread, unloads the library, and frees the pool, in that order. The consumer references only host globals and the host pool. It has no references to State or Runtime.
- The default shutdown wait is 1000 ms. If the worker is still running, the clock or join fails, or cleanup failures persist, retain Engine and the pool and report failure. An explicit shutdown retry can reclaim resources after confirming that a delayed worker has exited. Block restarts until shutdown completes.
- Release devices and callbacks before switching from a failed backend to silent mode. Never run a silent consumer concurrently with a surviving Mac callback. Roll back the device and pool if startup cannot create the thread.
- On Windows, call Reset, unprepare prepared headers, call Close, and close the event. Check for stop with a bounded 100 ms wait. Calling SetEvent from another thread could race with the worker closing the event.
- On Linux, retain Pulse simple. Never force a blocking write or free to return from another thread. ALSA uses nonblocking mode and checks for stop between not-ready responses, partial writes, and recovery attempts. The pipe writer uses nonblocking mode and bounded polling. Keep the child PID and group, then use EOF, TERM, KILL, and waitpid for the specified PID to reap it.
- On macOS, the callback skips rendering and enqueueing during stop. The owning thread publishes exited after synchronous Stop and Dispose succeed. Unload the framework or library after join.
- POSIX audio workers block signals except synchronous faults, preserving existing signal ownership outside the audio thread.
- Deferred audio shutdown runs on normal and exceptional exits. If a worker remains active, run the other deferred actions and flush output, then exit with status 1 using POSIX _exit or Windows TerminateProcess on the current process. The fatal runtime cleanup branch uses the same protection.

A temporary cleanup failure can return to success if a retry actually reclaims the resources and no terminal failure remains. In cases such as an ALSA close error that consumes the handle, a null pointer alone does not prove successful cleanup. Keep storage allocated after a permanent failure.

## Results

| Target | Result |
| --- | --- |
| Windows Debug host | 160 passes, 15 skips, 0 failures |
| Linux musl Debug host (WSL) | 165 passes, 17 skips, 0 failures |
| Windows host without graphics/audio/extension/debug | 158 passes, 15 skips, 0 failures |
| Windows zig build test | The existing full suite passed, including core, runtime, CLI, and freestanding tests. |
| Mac aarch64 host and blocked consumer fixture | Cross-compilation passed. The binaries were not run. |
| Separate process with blocked consumer | 3 runs each on Windows and Linux, status 1, expected stdout, no stderr |

Additional tests checked handle and file descriptor counts after 20 joins of the silent consumer, pool retention after a 5 ms timeout, refusal to restart, delayed join, thread creation failure, clock failure, persistent cleanup failure, and recovery from startup and worker cleanup failures. On Windows, resource counts returned to baseline after 20 failures following event creation, partial failures with 0..7 headers, and 20 open/close cycles on a real waveOut device. Open and close once before comparing counts. The initial observation went from 86 handles cold to 185 warm, with no change during subsequent repetitions. Keep first-run and steady-state counts separate.

On Linux, filling a pipe to a dedicated player that never reads exercised EAGAIN. The tests reaped children that exited on EOF, on TERM, or on KILL after ignoring TERM. The writer fd and PID became invalid, another wait gave ECHILD, and the fd count returned to baseline. Substituted ALSA operations simulated not-ready responses, writes of 0 frames, partial writes of 17 frames, and recovery to check stop and close. A separate fixture used a consumer that ignored stop requests to stand in for blocked library calls such as Pulse writes.

The normal Windows executable gave AUDIO?=-1, normal BYE=0, THROW=1, and status 0 for a saved application using audio. The GNU Linux executable took the silent path with AUDIO?=0 and status 0. **These tests did not exercise actual Linux Pulse/ALSA devices or Mac devices, or include listening tests.** Fixture results alone cannot establish hardware audio behavior.

## API references and limits

- [Microsoft waveOutUnprepareHeader](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveoutunprepareheader) requires unpreparing a buffer before freeing it. Leave buffers still playing alone.
- The [ALSA close source](https://github.com/alsa-project/alsa-lib/blob/master/src/pcm/pcm.c) confirmed that close consumes the PCM object regardless of the return value. This informed double-close prevention without porting code.
- [Apple AudioQueueDispose](https://developer.apple.com/documentation/audiotoolbox/audioqueuedispose(_:_:)) documents synchronous disposal with inImmediate=true and the absence of further callbacks afterward. Task 1130 covers Mac hardware.
- The [Pulse simple API](https://www.freedesktop.org/software/pulseaudio/doxygen/simple.html) uses blocking writes. There is no guaranteed time bound for complete recovery from arbitrary server or driver failures. Report incomplete shutdown as a failure.

The normal audio thread stopped in the tests. Complete cleanup within 1000 ms across all possible driver and library errors remains outside the guarantee. Never force a free after a callback stop or native close failure.

## Reproduction

```powershell
zig build test
zig build host-check audio-lifecycle-check --prefix .work/1127/windows
.work/1127/windows/host-tests/x86_64-windows/test.exe
python tests/scripts/verify-audio-shutdown.py .work/1127/windows/audio-check/x86_64-windows/probe.exe
```

For Linux, build with target x86_64-linux-musl and run the test and Python script under WSL/Linux. For Mac, compile for aarch64-macos and run on hardware in 1130. Build the fixture only with the explicit audio-lifecycle-check step. Exclude it from normal installation and release builds. Force termination only of the dedicated process and never send input to the user's console.

Next, 1128 covers public words, owner/handle checks, PCM storage, busy responses to full image restoration, preservation on append, shutdown integration, and English and Japanese HELP. Complete device and generated application acceptance (1129) and Mac acceptance (1130) separately.
