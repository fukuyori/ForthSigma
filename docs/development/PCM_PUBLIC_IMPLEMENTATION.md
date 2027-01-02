# PCM public words — implementation and Windows/Linux verification (1128 / 1129)

English · [日本語](PCM_PUBLIC_IMPLEMENTATION.ja.md) · [Index](README.md)

## Linux PCM listening test 1149 and completion of parent task 998 (2026-11-20)

We installed pulseaudio-utils and its dependencies on WSL Ubuntu 26.04.1. The static musl build of Sigma sent output through a pacat pipe to the WSLg PulseAudio RDPSink. AUDIO? returned -1. Lemon listened and approved all 8 items, covering mono, left and right stereo channels, MML/SFX mixing, discard and restart, stopping after drain, a saved application, and audio stopping and hello input after a physical Ctrl+C. Cases 1–7 had 0 underruns. Case 8 gave CATCH=-28/CLOSE=0. All processes exited with code 0. Tasks 1149, 1133, and 998 are complete. See the [environment, commands, and listening record](../measurements/2026-11-20-linux-audio-listening.json). This confirmed actual output from the WSL/Linux executable through PulseAudio. Testing an ALSA device on physical Linux hardware was a separate step. References below to pending Linux checks and AUDIO?=0 reflect earlier stages.

## Windows listening acceptance 1148 complete (2026-11-20)

Lemon listened to 8 items in sequence on a physical Windows device and confirmed each with “ok”. These covered 48000 Hz mono, 22050 Hz stereo left and right, mixing with MML/SFX, discard and reopen, stopping after drain, and 2 tones from a SAVESYS application. For the final case, Lemon pressed Ctrl+C in the foreground PowerShell window. We recorded CATCH=-28/CLOSE=0, ACCEPT of hello, and code 0. Lemon also confirmed that audio stopped after the interrupt. All UNDERRUNS counts for cases 1–7 were 0. The system was Windows 11 Pro 10.0.26300 with the default waveOut output. The individual endpoint display name was not recorded. See the [full run and user confirmations](../measurements/2026-11-20-pcm-windows-listening.json).

At this point 1148 was complete. Linux 1149 remained open at 0%, 1133 at auto 50%, and 998 at auto 94%. WSL then reported AUDIO?=0, so Linux listening acceptance was still pending. References below to pending Windows listening tests predate this acceptance.

## Outstanding work for 998 and recheck of word set exclusions (2026-11-20)

Tasks 1159 (Windows) and 1160 (Linux) are complete. The old `[DEFINED] REQUIRE-AUDIO / PCM-OPEN` check in 1129 gave 0 0 even with audio enabled, so we withdrew it as evidence of audio exclusion. REQUIRE-AUDIO is a parsing word that remains in the dictionary. We executed `S" REQUIRE-AUDIO" EVALUATE` inside a definition under CATCH. For each OS, the 4 audio-disabled configurations gave -275. AUDIO and all 7 pairs of words (14 words total) were absent from the current search order, and stack depth was 0. In the 4 enabled configurations, execution succeeded with 0, all 7 pairs (14 words) were found after ALSO AUDIO, and stack depth was 0. We checked the SHA values of 16 archived 1129 configurations against the original records and added 4 normal and audio-disabled executables from both operating systems after the YM fix. All 20 passed. See the [check script](../../tests/scripts/verify-pcm-exclusion.py) and [all commands and raw data](../measurements/2026-11-20-pcm-exclusion-recheck.json). The earlier measurement JSON remains unchanged.

At this point 998 remained open at auto 88%. Implementation tasks 1125–1128, automated acceptance 1129, and Mac acceptance 1130 remained complete. The outstanding tasks were the Windows (1148) and Linux (1149) listening tests under 1133. We added the [8-item procedure](../validation/PCM_LISTENING_ACCEPTANCE.md) and dedicated scripts. On both systems we ran cases 1–7 silently and checked case 8 with simulated keys in a dedicated console or PTY. Listening and physical input checks came later. The script produces audible output only with an explicit --audible option. At the time WSL reported AUDIO?=0, and libpulse0 and libasound2t64 were absent. We made no system installation or configuration changes at that stage.

PCM listening task 1133 was split into Windows 1148 and Linux 1149. Both initially remained open at 0%. Record device checks and listening results for each OS and keep parent task 1133 open until both are complete.

Earlier task reorganization moved Windows/Linux listening task 1133 under 998, reopening 998 at auto 85% (see the later 88% recheck above). Implementation tasks 1125–1128, automated acceptance 1129, and Mac acceptance 1130 remained complete. Keep pending listening tests separate from final integration 1057.

2026-11-20, Zig 0.17.1, baseline main `416caf9`. The host lifetime changes in 1127 and public words in 1128 were still uncommitted. This record describes the state at that point. Mac acceptance 1130 ran and passed the same day at 9d1c528 ([below](#acceptance-on-a-mac-1130)).

## Implementation scope

AUDIO now includes 7 words, PCM-OPEN, PCM-WRITE, PCM-QUEUED, PCM-WAIT, PCM-STOP, PCM-CLOSE, and PCM-UNDERRUNS, plus their `SND-PCM-*` counterparts. See the [usage and stack effects in English and Japanese](../manual/GRAPHICS_AND_SOUND.md#pcm-streams) and [adopted contract](../design/PCM_STREAM_DESIGN.md).

- Input is s16LE mono/stereo at 8000..192000 Hz with a power-of-2 capacity of 256..65536 input frames (40 ms..1 second). Allow 1 stream per audio host. The host allocates 256 KiB of Frame storage for the maximum capacity at startup and reclaims it after a successful join. PCM-WRITE copies accepted input and keeps no reference to the original memory after returning.
- Check the transient State field audio_pcm_handle against the Session owner and ID. Reject other States and stale IDs. Within a process IDs are never reused, even after restarting the host. Another process may use the same number. An integer in an image never revives a live handle.
- Hold the existing native execution scope throughout WAIT/STOP/CLOSE. The normal VM loop gains no implicit budget or poll. The words work even with debug/graphics/extension=false. Raw input goes through the existing executionRawPoll. CLOSE invalidates the ID only after successful scope exit. Interruption and timeout retain the closing state for retry.
- Full restoration while owning PCM gives -528. Appending via LOAD-DICTIONARY preserves ownership on the destination. Temporary States and the fresh State of a saved application start without ownership. SAVE/SAVESYS exclude the audio thread, ring, and owner. Adding 7 Builtin tags changes the image ABI, so recreate older images from source.
- QUEUED and drain track engine consumption. Neither indicates the device playback position. Resampling uses sample and hold without anti-aliasing. Saturating addition mixes PCM after existing audio processing.

## Claude Code review

We requested read-only reviews at 3 stages, covering the proposal and work in progress, implementation, and final code. The [original review](../reviews/1128-final-claude-review.md) and [assessment and decisions](../reviews/1128-review-response.md) are separate. Changes addressed drain and detach publication order, internal publication failure, actual output rate, and release invariants. The final static review found no High or Medium implementation defects. To cover gaps identified in review, we added tests for pending STOP, UNDERRUNS before attach, host restart IDs and storage, and real native scopes. The reviewer did not run the tests.

## Results

There were 0 failures. The [JSON record](../measurements/2026-11-20-pcm-public.json) contains raw data, commands, binary SHA256 values, and LF-normalized source fingerprints. Earlier measurement JSON is unchanged.

| Target | Passed | Skipped | Scope |
| --- | --- | --- | --- |
| Windows core | 1124 | 10 | Public words, boundaries, State/images, pending detach, and related tests |
| Linux core (WSL) | 1124 | 10 | Same scope as above |
| Windows host | 162 | 15 | Includes native scopes, ID/storage restart, and lifetime tests from 1127 |
| Linux host (WSL) | 167 | 17 | Includes preservation of interrupts for the outer scope |

`zig build test` passed. The aarch64-macos core/host cross-build also passed. Runtime checks on a Mac are recorded separately.

We built and ran 11 configurations each for Windows GNU and Linux musl, 22 total, with ReleaseFast / cpu=baseline / strip=true. These comprised 8 graphics/audio/extension combinations plus no-debug (also excluding graphics/extension), no-files, and no-image. With audio enabled we checked silent PCM writes, waiting for space, drain, stop/close, invalid IDs, recovery from memory errors, and busy responses. With image enabled we checked that an application generated by SAVESYS while PCM was owned started without ownership. We also checked reopening and preservation of existing ownership through SAVE/LOAD-DICTIONARY. The initial test for absence of audio support was insufficient, so we withdrew it and repeated the checks by execution in 1159/1160 as described above.

A dedicated Windows console and Linux PTY each ran 5 cases. We verified -28 on WAIT/STOP, -516 and retry on CLOSE, retention of ab, Japanese text, and incomplete ESC sequences, restoration of terminal settings, and normal exit of all child processes. Windows used the normal build and one without debug/graphics/extension. Linux used builds without graphics/extension and without debug/graphics/extension. The tests sent no input to the user's console.

English and Japanese HELP covered 1605 entries, the complete reference 1819 entries, and AUDIO 87 words. The live dictionary comparison, 28 documentation examples, and 415 individual examples passed. Checks covered all existing words. See the [1127 record](PCM_HOST_LIFETIME_IMPLEMENTATION.md) for resource shutdown, join, and forced exit fixtures. New host tests also verified Frame storage reclamation and increasing IDs.

## Size and processing time

The table shows binary sizes in bytes for the same source and settings. The difference covers all audio features, including PCM. It does not measure growth since an earlier version.

| Target | All features | Without audio | Difference |
| --- | --- | --- | --- |
| x86_64-windows-gnu | 2,145,280 | 2,050,048 | 95,232 |
| x86_64-linux-musl | 2,356,304 | 2,251,440 | 104,864 |

To establish an initial baseline for the new API, we measured UTIME differences inside a dedicated Forth loop in 7 fresh processes. Each process warmed up with 1 run of the same loop. Startup and close times were excluded. PCM-QUEUED ran 1 million times. PCM-WAIT with space available (1 frame, 0 ms) ran 10,000 times. The medians below include Forth dispatch and loop overhead and concurrent audio processing.

| Target | QUEUED ns/call | WAIT poll ns/call |
| --- | --- | --- |
| Windows | 26.692 | 424.7 |
| Linux WSL | 16.198 | 1048.8 |

WAIT includes scope and poll overhead. These figures do not measure device latency or compare performance against an earlier version or Gforth. We kept these results separate from general performance measurements and stored the 7 raw runs and measurement code in JSON.

## Checks outstanding at this stage and next steps

All public process tests used silent frames. Audible output, physical keys, and actual Linux PulseAudio/ALSA devices still required separate checks at this stage. Audio, physical keys, and PulseAudio were subsequently verified. On 2026-12-31, the user listened on physical Linux hardware using ALSA directly with a USB audio device. Both the synthesis prototype delivered via PCM and ZX Spectrum audio sounded as described and had 0 underruns. Mac AudioQueue execution, generated applications, mixing, wait interruption, stop/restart, and resource reclamation were verified in 1130 below. Ownership when an embedding host destroys State without CLOSE remains part of audit 1053.

## Acceptance on a Mac (1130)

2026-11-20, main `9d1c528`, macOS 27.2.1 / Apple M5 / Zig 0.17.1. Acceptance passed using sources matching all 19 files in `source_sha256_lf` in `docs/measurements/2026-11-20-pcm-public.json`. Working files are in `.work/1130-mac/` outside Git.

| Target | Result |
| --- | --- |
| `zig build test` | Passed |
| Core (aarch64-macos) | 1124 passes, 10 skips, 0 failures |
| Host (aarch64-macos, run at the repository root) | 152 passes, 21 skips, 0 failures. Windows/Linux-only lifetime tests were excluded. Shared checks for stop/join, retention after timeout, clock failure, cleanup failure, and PCM ID/storage restart passed. |
| Blocked consumer (`verify-audio-shutdown.py`) | All 3 runs returned status 1 and expected stdout (0.305/0.022/0.018 seconds). |

We built 11 configurations with ReleaseFast / cpu=baseline / strip=true. All 7 audio-enabled configurations (4 graphics/extension combinations, no-debug, no-files, no-image) passed `verify-pcm-stream.py`. The no-image build ran 3 cases after excluding 3 image cases. In the 4 audio-disabled configurations, executing `REQUIRE-AUDIO` failed with -275. With audio enabled it succeeded, and `PCM-OPEN` was found after `ALSO AUDIO` (`0 -1`). Correction on 2026-11-20. The original `[DEFINED] REQUIRE-AUDIO . [DEFINED] PCM-OPEN .` check returned `0 0` even with audio enabled because `[DEFINED]` does not find REQUIRE words and PCM-OPEN is outside the search order before `ALSO AUDIO`. This did not establish absence. We repeated the check by the method above. The full build was 1,990,632 bytes and the build without audio, graphics, or extension was 1,513,160 bytes.

We ran the 5 dedicated PTY cases in `verify-pcm-terminal.py` on the full build, the build without graphics/extension, and the build without debug/graphics/extension. WAIT/STOP returned -28. CLOSE returned -516, followed by 0 on retry. The tests retained `ab`, the partial ESC sequence, and `日`. Terminal settings matched after restoration, excluding PENDIN.

Checks on the actual device included the following.

- `AUDIO?` returned -1, using the default AudioQueue output.
- One process ran 1000 cycles of PCM-OPEN/WRITE/CLOSE, using a drain STOP in half the cycles and alternating between 22050 Hz mono and 48000 Hz stereo. After the first open/close, there were 13 descriptors and 7 threads. Both counts stayed the same after 1000 cycles. The next ID was 1002, confirming no reuse. Initial growth came from starting the audio host and AudioQueue.
- We ran 50 processes that called BYE immediately after writing 32768 frames. All exited with status 0 and no stderr. Median exit time was 0.077 seconds and the maximum was 0.090 seconds. This confirmed that AudioQueue Stop/Dispose during playback did not hang, addressing a review item from 1127. The test did not directly observe synchronization inside Apple's callback implementation.

Lemon listened in Ghostty using a triangle wave with amplitude 4096. In addition to the recorded screen output, Lemon reported no differences from the expected sound described before each test.

1. A 440 Hz tone for 2 seconds in 48000 Hz mono.
2. Left only, then right only, for 1.5 seconds each in 22050 Hz stereo (resampling and channels).
3. Simultaneous playback of 220 Hz PCM and an MML `PLAY` melody (mixing).
4. PCM-STOP 0 (discard) 150 ms after writing 32768 frames. Playback stopped immediately, then resumed on reopening 1 second later.
5. PCM-STOP 1 displayed `drained` after drain. UNDERRUNS was 0.
6. A SAVESYS application played 523 Hz followed by 784 Hz and exited with status 0.
7. Ctrl+C interrupted a continuous 550 Hz tone during PCM-WAIT. The display showed `CATCH= -28 CLOSE= 0`. Audio stopped, the next `ACCEPT` received `hello`, and the process exited with status 0. The following shell `echo` also worked normally.

Physical keyboard input consisted only of Ctrl+C and `hello`. At this stage listening tests on actual Linux PulseAudio/ALSA devices and Windows waveOut remained pending and were registered as tque 1133. The tests were subsequently completed, including the ALSA hardware check on 2026-12-31.
