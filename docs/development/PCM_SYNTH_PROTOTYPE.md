# Forth audio prototype and measurement (999 / 1131)

English · [日本語](PCM_SYNTH_PROTOTYPE.ja.md) · [Index](README.md)

2026-11-20, base main `9d1c528`, Zig 0.17.1. Following instructions to proceed with Mac1130 left aside, created a custom Forth synthesis example and PCM output example as the first child of 999, 1131. This is not a reproduction of specific model audio; the overall 999 and model-specific measured/accepted status 1132 remain incomplete. This diff is uncommitted.

## Placement and execution

- [pcm-synth.fs](../../tests/audio/pcm-synth.fs): Synthesis independent of both AUDIO and host. Loading alone does not activate audio.
- [pcm-synth-play.fs](../../tests/audio/pcm-synth-play.fs): Explicitly sends PCM. Loading alone does not play.
- [verify-pcm-synth.py](../../tests/scripts/verify-pcm-synth.py): Independent Python verification, boundary and output example failure recovery, optional benchmarks.

Example synthesizing approximately 1 second from the repository root and sending silence:

```powershell
zig-out/bin/sigma tests/audio/pcm-synth-play.fs -e "PS-DEMO-SETUP 96 FALSE PS-STREAM BYE"
python tests/scripts/verify-pcm-synth.py zig-out/bin/sigma --benchmark
```

On Windows, sigma.exe is also usable. Synthesis waveform is sent only if TRUE is explicitly set. All automatic tests are FALSE, passing the post-synthesis buffer filled with zeros to PCM-WRITE. Audible verification of generated waveforms was not performed.

## Prototype specifications

48kHz, mono s16LE, 64bit cell. Synthesizes 4 voices as integers, limiting each voice's peak to at most 8191 so the sum fits in s16 within -32764..32764. All voice phases are Q24, increment is floor(hz×2^24/48000). At each sample, advance phase, take modulo 2^24, and output based on that phase. Phase and noise state advance even with silence/gain0.

`PS-REG! ( value voice register -- )` specifies voice 0..3. Checks all arguments before rewriting only one item, without resetting phase or noise. Invalid values THROW -24.

| register | content | range |
| --- | --- | --- |
| 0 | kind: 0 silence, 1 pulse, 2 triangle, 3 noise | 0..3 |
| 1 | integer Hz | 0..23999 |
| 2 | peak gain | 0..8191 |
| 3 | pulse duty (fraction of 256) | 1..255 |

PS-RESET sets kind/Hz/gain/phase to 0, duty to 128, noise to 1. Pulse is +gain if phase < duty×65536, else -gain. For a triangle wave, set x to phase >> 14. Use 128x − 32768 when x < 512 and 98304 − 128x otherwise. Multiply the selected value by gain and round the quotient after division by 32768 toward negative infinity. Noise updates 16-bit state n to `(n>>1) OR (((n XOR (n>>1)) AND 1)<<15)` each phase cycle, selecting +gain/−gain based on lower bit 1/0. Does not guarantee real chip period/characteristics or anti-aliasing performance.

`PS-RENDER ( addr frames -- )` writes s16LE to consecutive memory at `addr` for `frames × 2` bytes, rejects negative `frames` with error -24, and does not access memory if `frames` is zero; the caller must allocate a valid output area, and low-level PS-VOICE implementations handle internal processing without supporting reentrancy or concurrent synthesis jobs.

PS-STREAM composes every 512 frames and sends them to a PCM buffer with capacity 4096. After partial writes, advance the address by written×2 bytes and retry undelivered data. When full, wait up to 1000ms for 1 free frame; timeout at -528. Wrap everything in CATCH, attempting CLOSE on both success and failure. CLOSE already includes discard/detach. On failure, keep the ID in PS-HANDLE so `PS-CLEANUP ( -- ior )` can explicitly retry. Even if cleanup itself THROWS, preserve the primary error from the body.

## Verification results

Executed standard and debug/graphics/extension-excluded versions on Windows/Linux respectively, achieving 18 test groups with 0 failures; pure synthesis examples also executed on audio/graphics/extension-excluded versions; reused ReleaseFast/cpu=baseline/strip=true Windows GNU/Linux musl binaries from build 1129, confirming LF-normalized source SHA256 matches base 9d1c528; OS/binary/source fingerprints and all results are in [JSON](../measurements/2026-11-20-pcm-synth.json).

- Verified hand-calculated 1/4-cycle pulse, triangle, and noise samples, as well as s16LE -32768/32767.
- Compared against independent Python calculations for 3 settings × 8193 frames; single synthesis and splitting to 1/511/7681 frame yield identical results; output consistency holds even with mid-cycle frequency, gain, and kind changes.
- Tested 12 invalid register arguments, negative and zero frame counts, and stack depth. On rejection, all 24 state cells and the 12 guard cells around the array remained unchanged.
- Verified mock dedicated process behavior for partial write → full → remainder, wait timeout, retry after close failure, primary error priority, and not closing other owners during OPEN busy; directly compared address differences of 0/10/10 bytes and all counters for partial writes; on real hosts, assuming parallel consumers means the first WRITE does not necessarily return only capacity.
- Verified silence to real PCM with 32 blocks, 0 blocks, re-open, and separate 96 blocks passed, checking acceptance total and completion.

## Synthesis-only speed

Each process performed one warm-up of 1000 blocks, then measured the next 1000 blocks (512,000 frames) with seven new processes. The measurement includes synthesis, Forth dispatch/loop, and s16LE storage, but excludes audio host, PCM-WRITE/WAIT, startup, and shutdown. We recorded NTIME differences and total CPU time for all processes, cross-checking the byte sum of the last 512 frames (140,426) against Python. Nonpositive elapsed times and negative CPU differences were excluded; there were zero exclusions in this run. Clock jumps in the positive direction cannot be detected by this inspection alone.

| Target | Median ns/frame | Scale factor for 48kHz | Range of elapsed time over 7 runs |
| --- | --- | --- | --- |
| windows | 615.96 | 33.82x | 311.458..393.040 ms |
| linux | 496.73 | 41.94x | 252.234..265.727 ms |

The scale factor applies to this simple 4-voice synthesis only. It excludes register write timing management, CPU emulation, and overheads specific to the hardware such as envelope/sweep/DMC/DMA/filter/interrupts. It is not suitable for judging real-time NES/SID/Paula operation or portability to other consoles.

## Silent output adjusted to engine consumption

For each run sending 96 blocks (49,152 frames, equivalent to 1.024 seconds of input), we recorded a single value. The outer monotonic clock measured the entire new process, including startup, silent output after synthesis, host start, write/wait/engine drain/close/shutdown. This does not indicate device playback completion or audible latency. "full" accepts 0; "partial" returns a count greater than zero but less than requested.

| Target | Total seconds | WRITE | partial | full | WAIT | underrun | AUDIO? |
| --- | --- | --- | --- | --- | --- | --- | --- |
| windows | 1.141 | 173 | 75 | 2 | 77 | 2 | -1 |
| linux | 1.660 | 282 | 185 | 1 | 186 | 0 | 0 |
| windows-no-debug | 1.127 | 152 | 54 | 2 | 56 | 1 | -1 |
| linux-no-debug | 1.663 | 281 | 184 | 1 | 185 | 0 | 0 |

The standard Windows version recorded underruns twice, while the excluded version recorded it once. The raw counts do not establish whether a dropout was audible. Linux records AUDIO?=0 silent consumption, which does not confirm device operation. Backend names were not measured. This send example uses polling to return if necessary space exists before WAIT, so wait counts are not treated as sleep counts.

## Review and remaining items

[Initial review text](../reviews/1131-design-claude-review.md) and [decision](../reviews/1131-review-response.md) are separated. Two insufficient Medium tests in the implementation review were supplemented, and [re-review](../reviews/1131-followup-claude-review.md) confirmed resolution with no new High/Medium issues. 1131 is complete; 999 is at 50%.

The direct dependencies of 999 are set to 1064 and 1129, leaving Mac1130 unfinished without halting the preliminary prototype. In 1132, measure the load of the Forth sound source with defined target models and reproduction scope; decide on the feasibility of moving to the Sigma core based on the results. This prototype alone will not complete 999. Audible verification of generated waveforms has not been performed at this stage (confirmed on 2026-12-31: verified on Linux physical machines (Ubuntu, PipeWire) with both standard output and ALSA direct connection; users listened and confirmed it matched the description. Also verified on Mac physical machine (arm64); matched description with zero underruns). Per-model accuracy verification is omitted (confirmed by user judgment on 2026-12-31; decided as finalized based on declared models). Commits and pushes have not been performed this time.

## Ctrl+C during synthesis (added note on 2026-11-20)

[pcm-synth-play.fs](../../tests/audio/pcm-synth-play.fs) and NES/SID/Paula playback examples alternate between 512-frame synthesis and PCM-WAIT. Ctrl+C received during PCM-WAIT is captured at -28, closing the stream via the example's CATCH and cleanup routine. If received during synthesis, there is no interrupt checkpoint; per existing interrupt rules ([User Manual](../manual/USER_MANUAL.md)), the OS terminates the process without guaranteeing cleanup. In the Mac NES example, 1.02 seconds out of 3.18 seconds (300 blocks) were spent on synthesis; among 20 random-time SIGINTs, 7 resulted in termination. In the full-featured version (including extensions and debug), wrapping synthesis calls with EXEC-LIMITED (budget 0) allows capturing Ctrl+C during synthesis at -28. However, calculations wrapped according to execution control records slow down by approximately 2.8 times; on Mac, the SID demo was estimated to run at about 1.3 times real time, compared with 0.9 times real time on Windows, so they are not included in the example (tested on 2026-11-20, confirmed -28 in all 20 cases with the full-featured version before being removed).
