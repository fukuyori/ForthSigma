# PCM streams — internal implementation and verification (998 / 1125 and 1126)

English · [日本語](PCM_STREAM_IMPLEMENTATION.ja.md) · [Index](README.md)

Latest update, 2026-11-20. The public words (1128) and automated Windows/Linux checks (1129) are complete. See the [public word implementation and verification record](PCM_PUBLIC_IMPLEMENTATION.md) for current coverage. Acceptance on a Mac (1130) also passed, completing 998. The entries below describe the work at each earlier stage.

Update, 2026-11-20. Host shutdown and cleanup (1127) were implemented. See the [record for 1127](PCM_HOST_LIFETIME_IMPLEMENTATION.md). The following record describes the end of 1125/1126. At that point the PCM public words (1128) and device acceptance (1129/1130) were still pending.

2026-11-20, baseline main `6512916`, Zig 0.17.1. This record covers the design in 1125 and the internal components implemented in 1126. **At this stage applications could not yet use PCM because the public words and host shutdown and cleanup were still pending.** The parent task 998 remained open.

See the [adopted design](../design/PCM_STREAM_DESIGN.md), [initial proposal](../design/PCM_STREAM_DESIGN_PROPOSAL.md), [source and API audit](../reviews/PCM_STREAM_SOURCE_AUDIT.md), [review assessment](../reviews/998-review-response.md), and [raw data, commands, and source fingerprints](../measurements/2026-11-20-pcm-internal.json).

## Implementation scope

- `src/core/sound_stream.zig` implements an SPSC ring with borrowed storage, complete-frame copying, partial writes, full-buffer behavior, u32 index wraparound, and unaligned signed s16LE input in mono or stereo.
- Integer-phase sample and hold retains the skip count for input yet to arrive. Splitting a WRITE preserves the downsampling position. After an actual empty output, phase starts over. There is no anti-alias filter.
- QUEUED includes the held frame. The underrun counter excludes the period before the first input and suppresses intentional drain events. Playback restart initializes the consumer state.
- The Control mailbox uses 32-bit atomics, handles delayed acknowledgments, preserves earlier completion results, reserves the last serial for detach, and rejects requests on exhaustion. At the render boundary the consumer releases old references before acknowledging the request.
- `sound_engine.Engine.render` now accepts an optional PCM connection. Saturating addition mixes s16 PCM after the existing filter and gain. Existing resets such as PLAY and MOD leave PCM running.
- The public capacity validator enforces 40 ms..1 s, a power of 2, and 256..65536 frames. Internal tests can use smaller rings independently of public limits.

The caller owns the actual Stream/Frame storage. At this stage the host had yet to allocate or publish it, and the normal executable had no entry point for connecting PCM. The code leaves the existing append-only sound_pcm pool untouched. Forth built-ins, the image ABI, and the public word list were unchanged.

## Reviews and fixes

Claude Code reviewed the design and internal ring and performed 2 focused follow-up reviews, using only Read/Glob/Grep. The original reviews were saved separately. The design settled host ownership, transient resources, millisecond timeouts, THROW behavior, capacity, and the busy response on image restoration. Full restore requires an explicit CLOSE first. The proposal for automatic abandonment during apply was rejected. A host timeout remains a cleanup failure.

The ring fixes addressed loss of the downsampling skip count beyond available input, earlier completed requests incorrectly returning false after later acknowledgments, and spurious underruns at the end of a drain. The final focused review identified no specific high- or medium-severity defects in scope. Review findings alone do not establish audio behavior on hardware or test execution.

## Verification results

| Target | Result |
| --- | --- |
| Windows ReleaseFast core | 1113 passes, 10 skips, 0 failures |
| Windows Debug core / host | 1113 passes and 10 skips / 151 passes and 12 skips, 0 failures |
| Linux musl Debug core / host (WSL) | 1113 passes and 10 skips / 155 passes and 15 skips, 0 failures |
| Windows without graphics, audio, or extension | Core 933 passes and 190 skips / host 149 passes and 12 skips, 0 failures |
| Windows `zig build test` | Passed, including thumb-freestanding-eabi/Cortex-M0+ compilation and runtime checks. |
| Mac aarch64 core-check / host-check | Cross-compilation passed. The binaries were not run. |

The 16 additional tests covered full and partial writes, overflow, u32 wraparound, ratios from 8k to 192k, unaligned stereo, integer boundaries for 44100→48000, and a producer and consumer on 2 real threads (100,000 frames at unity and 44100 input/48000 output at a non-unity ratio). They also covered pending mailbox acknowledgments, earlier completions, exhaustion, reuse after detach, lifting drain suppression, and engine mixing. The concurrency tests did not measure real-time audio dropouts or device latency.

The first full test failed because 64-bit atomics did not compile for Cortex-M0+. Switching counters and control serials to u32 and defining saturation and exhaustion explicitly fixed the issue. The rerun passed. Logs from both runs remain in `.work/998`.

Checks also covered 1805 live dictionary entries, 1591 HELP entries, 28 documentation examples, and 401 individual examples. check-docs reported 0 findings. The existing public saved application tests ran again with the normal ReleaseFast executable. They found no regressions in arguments, corrupt images, resaving, aliases for the executable itself, read-only destinations, Japanese paths, or related cases. These tests did not check hardware audio.

## Reproduction

```powershell
zig build test
zig build core-check host-check --prefix .work/998/windows-final
.work/998/windows-final/core-tests/x86_64-windows/test.exe
.work/998/windows-final/host-tests/x86_64-windows/test.exe
```

For Linux we built core-check/host-check with `-Dtarget=x86_64-linux-musl` and ran the resulting tests under WSL. Mac coverage at this stage consisted of compilation with `-Dtarget=aarch64-macos`. The original saved application acceptance on a Mac (1124) remained pending.

## Follow-up work

1. **1127 Host lifetime.** Make the audio thread joinable, end device waits, roll back initialization failures, report failure and retain storage when Pulse blocks, and reap pipe children. At this stage host_audio still used detached threads and indefinite consumption. The internal implementation alone left those problems open.
2. **1128 Public words, ownership, and images.** Give the host up to 256 KiB of reusable storage and register AUDIO words. Implement millisecond deadlines, interruption, retries while closing, explicit close, busy responses to full restore, preservation on append, and English and Japanese HELP.
3. **1129 Windows/Linux and 1130 Mac hardware.** Cover generated applications, audio capture and listening, stop/error/interruption cases, file descriptors, handles, threads, feature exclusions, and documentation. Keep Mac hardware acceptance separate.

Measure sound synthesis under 999 once the public PCM infrastructure is available. The ring tests alone cannot establish synthesis speed or complete audio acceptance across all 3 operating systems.
