# Forth sound model of the standard SNES S-DSP (1174)

English · [日本語](SNES_DSP_AUDIO_FORTH.ja.md) · [Index](README.md)

2026-11-22. Rewrote the frame generation words in the Forth model for speed (1188), preserving results and state layout. Retained words taking voice numbers (such as `SD-CONSUME`) and removed `SD-FIR`, `SD-ADD-MIX`, `SD-PUBLISH` and `SD-ENV-PHASE`. The decision was to retain `SNES-FRAMES` in the core. For measurements and history see section 12 of [SOUND_CORE_DESIGN_STUDY.md](../design/SOUND_CORE_DESIGN_STUDY.md). Timings below predate the rewrite.

2026-11-21. The models and supporting tables moved to `include/`. Demo words such as `*-DEMO-SETUP` moved to separate `examples/<name>-demo.fs` files (1185). Each `*-play.fs` loads its demo file. Model paths under `examples/` below predate the move.

2026-11-21. Word names and interfaces were standardized (1187). All models provide `*-RESET ( -- )`, `*-WRITE`, `*-EVENT! ( value target tick -- )`, `*-READ ( target tick -- value )`, `*-RUN ( clocks -- )`, and `*-RENDER ( addr frames -- )`. The common word checks are in `tests/scripts/verify-model-common-words.py`.

Lemon approved 8 voices/BRR, envelope/noise, pitch modulation and echo/FIR for the standard S-DSP. Excludes SPC700 CPU/ROM/APU ports/hardware bus/analog circuits. Task 1174 covers specification, implementation and independent verification. Windows 1175/Linux 1176/Mac 1177 cover speed, adoption and listening. Parent 1173 remains open until Mac completion.

## References and implementation provenance

Consulted the DSP register/BRR/ADSR/GAIN/FIR chapters of a [copy of Nintendo development documentation](https://floating.muncher.se/bot/manual/book1_text.pdf) and [Martin Korth's fullsnes hardware research](https://problemkaputt.de/fullsnes.htm). Official permission to redistribute the third-party copy could not be established. The repository reproduces no original documents, text, figures or pseudocode and uses no SDK, ROM or other emulator source. Implementation uses new Forth and independent Python code. The fullsnes author reports hardware checks based on Anomie's material, but also identifies unknowns and conjecture. Hardware agreement at every boundary cannot be assumed.

The 512 Gaussian coefficients use hardware numbers from fullsnes as data. Record extraction source hash, count, range and data hash. This makes no claim that licenses for external code or documentation apply to core code. Permission to redistribute documentation is separate from writing new code using technical values and arithmetic rules. No third-party implementation is ported.

## Timing and public API

Nominal 32000 Hz stereo s16LE at 1024000 virtual ticks/second (32 ticks per 1 frame). From CYCLE 0/DIV 0 the first frame occurs at tick 32. SAMPLE before it returns 0 0. At each boundary process the frame, same-tick scheduled events in insertion order, immediate operations, then sampling. Writes at tick 31 affect the frame at tick 32 (frame 1). Writes at tick 32 apply from the next frame. This does not model CPU clocks or fine DSP access slots.

RESET clears all 128 registers, 64 KiB of owned ARAM, voices/echo/history, clock and queue. Set FLG=E0h, noise seed=4000h, ENV to release 0 and other registers to 0. The reset state is deterministic and omits indeterminate hardware RAM and initial reads.

| Word | Stack/use |
| --- | --- |
| SD-RESET | ( -- ) Initialize all owned state, ARAM and queue |
| SD-REG! / SD-REG-EVENT! / SD-REG@ | ( byte reg tick -- ) / same / ( reg tick -- byte ) reg 0..127 |
| SD-RAM! / SD-RAM-EVENT! / SD-RAM@ | ( byte addr tick -- ) / same / ( addr tick -- byte ) addr 0..65535 |
| SD-WRITE / SD-EVENT! / SD-READ | ( byte target tick -- ) / same / ( target tick -- byte ) Common words. Targets 0..127 are registers, 128+addr selects ARAM |
| SD-TO / SD-RUN | ( tick -- ) / ( ticks -- ) Monotonic absolute/relative time |
| SD-SAMPLE / SD-RENDER | ( -- left right ) / ( addr frames -- ) Query/generate. Advance 32 ticks per generated frame |
| SD-DEMO-SETUP | ( -- ) Original BRR and 8-voice setup. Leaves audio closed |
| SD-STREAM | ( blocks audible -- ) play.fs only. FALSE zeroes generated output. 1 block holds 512 frames |

All registers retain raw bytes. Mask unused bits such as those in PitchH only during operation. Overwrite ENVX/OUTX every frame. Any ENDX write clears all bits. KON retains the raw value, with a separate pending latch replaced by the last write. Polling clears only pending. The API excludes 0xF2/0xF3 and SPC700 I/O.

The schedule holds 1024 three-cell (value,target,tick) entries for registers 0..127 and RAM 128+addr. Ticks are nondecreasing. Reclaim consumed prefixes. Validate value, target, past tick, capacity and tail order before mutation. Errors -24/-528 preserve state and queue. Reads advance to the specified tick. SAMPLE leaves pending events queued. Same-tick events added after immediate operations apply at the next flush without retroactive reordering. RENDER/STREAM precheck the entire duration using division. Negative values or exceeding MAX give -24 without changing state/output. Caller provides frames*4 bytes. Invalid memory -9 leaves any partial time/state advancement intact.

## Sample-boundary model conventions

1. Frame numbers start at 1. Poll KON/KOFF on odd frames and FLG reset every frame. KOFF/soft reset enters release (reset sets ENV 0). KON at that poll restarts the voice and clears ENDX. Silence lasts 5 frames after KON. The last delay frame loads the first BRR value into history. Exact subframe read and internal phases are omitted.
2. Voices read BRR start/loop as LE16 from DIR*256+SRCN*4. All ARAM access wraps at 16 bits. Each 9-byte block holds 16 signed 4-bit nibbles, most significant first. For shift 0..12 use floor(nibble*2^shift/2), for 13..15 use -2048 if negative and 0 otherwise. Predictors use the previous two 15-bit values. Filter 1=old+floor(-old/16), 2=2old+floor(-3old/32)-older+floor(older/16), 3=2old+floor(-13old/64)-older+floor(3older/16). Saturate the sum to signed 16 bits, wrap to signed 15 bits and save in history.
3. Read BRR sequentially as samples are consumed. After consuming 16 values, process END, set ENDX and jump to the current DIR/SRCN loop address. END=1/LOOP=0 sets ENV 0/release. LOOP=1 preserves it. BRR advances even during release, ENV 0 and noise. This defines model boundaries independently of hardware prefetch and ENDX update slots. Clear all 4 Gaussian history values to 0 at KON.
4. Pitch is 14-bit Q12. Add after frame output and consume BRR according to the integer part. PMON applies only to voices 1..7. Convert the previous voice's 15-bit post-ENV value to factor=1024+floor(prev/16) and limit floor(pitch*factor/1024) to 0..16383. Gaussian uses oldest..newest history and phase bits 4..11. Apply floor(/1024) to coefficient products, wrap the first 3 terms' sum to signed 16 bits, add the last term, saturate to signed 16 bits and take floor(/2) to obtain 15 bits. Noise bypasses Gaussian.
5. ENV is 11-bit. Attack rate=2A+1, increment +32 (+1024 for A15), entering decay at 2016 or above. Decay rate=16+2D, sustain rate=S, decrease by ceil(ENV/256). Enter sustain at or below SL=(level+1)*256. Release subtracts 8 each frame. GAIN direct=low7*16. The 4 modes are linear -32, exponential decay, linear +32 and bent (+32 if ENV<1536, otherwise +8). Saturate to 0..2047. Update attack/decay/sustain state even under GAIN and use ADSR2 for boundaries (hardware garbage-boundary behavior omitted).
6. Of 32 rates, 0 stops updates. Remaining periods are 2048,1536,1280,1024,768,640,512,384,320,256,192,160,128,96,80,64,48,40,32,24,20,16,12,10,8,6,5,4,3,2,1 frames. All voices and noise share updates when frame number mod period=0. KON preserves this phase. Individual hardware rate counter offsets are omitted. Update noise once before voices by right-shifting the 15-bit seed 4000h with bit0 XOR bit1 fed into bit14. Share the signed 15-bit result among all NON voices.
7. Post-ENV output is floor(sample15*ENV/2048), ENVX=ENV>>4 and OUTX=post-ENV>>7. Apply signed 8-bit left/right volume with floor(/64), saturating to signed 16 bits after each addition in voice order. EON echo input uses the same arithmetic. Wrap each MVOL/EVOL floor(/128) to signed 16 bits and saturate the final sum to signed 16 bits. Omit analog post-amplifier inversion.
8. After voices, read echo from ARAM as LE16 and put floor(/2) into 8-value histories on each side. FIR0 is oldest and FIR7 newest. Apply floor(/64) to products, wrap the first 7 terms' sum to signed 16 bits, add the final term and saturate to signed 16 bits. Saturate echo input+floor(FIR*EFB/128) to signed 16 bits, clear bit0 to 0 and write to the same ARAM location. FLG bit5 suppresses only writes. Mute zeroes output while internal processing continues. Use current-frame ESA. At offset 0 latch EDL as max(4,low4*2048). Advance offset by 4 and wrap at length. Omit fine ESA write delays and echo RAM slot contention.

## Verification plan

Cross-check all BRR headers/nibbles and sign/saturation boundaries, 16-bit wrap, all 32 rates/ADSR/GAIN, all 256 Gaussian phases, 8-voice stereo/signed volume/PMON, shared noise, all echo taps/feedback/EDL/ESA and same-ARAM contention using differently structured Python and hand calculations. Also check same-tick queue events, reclamation, full capacity, error atomicity, MAX success/failure and all PCM/state for split and single renders. Check standard/no-debug/no-float/no-audio builds on Windows/Linux and test partial submission and cleanup with RAM callbacks. Automated checks use only nonzero RAM output and silent real PCM. Start speed measurements after Lemon's approval and test listening in OS subtasks.


## Ordering finalized in design review

KON poll frame f begins the delay. Frames f..f+4 are silent. Read start address at f. Suspend pitch/PMON during delay. Append the first BRR value to history at the end of f+4. Gaussian uses oldest×g[255-i], older×g[511-i], old×g[256+i], new×g[i] in order (i=(phase>>4)&255), adding interpolation delay.

In a normal voice frame, first produce output and ENVX/OUTX using pre-update ENV, then update ENV and evaluate mode boundaries every frame, then add pitch and consume BRR. When the 16th value enters history, the same consumption step sets ENDX, reads the current DIR/SRCN loop address and sets ENV 0/release for nonlooping data. Read the next block header once on consumption of its first nibble. ENVX and internal ENV can thus differ within one frame.

Wrap every MVOL/EVOL/EFB floor(/128) to s16 before addition. Multiplication boundaries at -128 including EFB, PMON limits 0..16383 and BRR s16 saturation then s15 wrap (+7FFF→-1, -8000→0) are model choices. No measurement is claimed for uncertain or inconsistent references. Omit unclamped GAIN bent internals, garbage-boundary behavior and ENDX prefetch slots.

Immediate operations/read/TO/RUN also validate all arguments before advancing time. Check reg/addr range, byte/target, past tick, capacity of 1024 pending events and tail order in that sequence. Negative RUN or addition overflow and past TO give -24. If both full and out of order, -528 takes precedence. Valid read/write/TO/RUN and positive-frame RENDER flush current-tick events before the next frame. RENDER 0/SAMPLE leave them queued. Frame number never exceeds CYCLE/32, so signed 64-bit overflow is impossible within public MAX time.

STREAM checks negative blocks -24, existing handle -528, then full duration MAX -24. Generate the initial min(blocks,8)×512 frames in 16384 bytes and publish together. Continue with 512 frames/2048 bytes and offset written*4. Native output is 32000 Hz stereo. Sample hold to host 48000 Hz is separate from internal DSP Gaussian interpolation.


## Verification at completion of 1174 (2026-11-20)

All 8 standard/no-debug/no-float/no-audio Windows/Linux configurations passed 19 model groups each. Included all BRR headers×nibbles×3 histories, all Gaussian phases×4 histories, all 32 rates, 317 ENV cases, all 128 registers×256 bytes/all 65536 ARAM addresses, hand-calculated signed boundaries, 8 FIR impulses, 20 noise values and KON delay.

Checked 10 integrated 2048-frame cases as single and split renders. Compared all stereo PCM, 266 semantic state values and all 64 KiB ARAM with independent Python. Included nonloop/noise, maximum pitch/PMON clamp, negative FIR/first 7 terms wrapping, echo 16-bit wrap and BRR/DIR aliasing, ADSR/GAIN and DIV 17. Asserted that required oracle branches actually occurred. Queue/error state, ARAM and queue preservation, reclamation/full capacity, MAX success/failure and partial progress on invalid memory also passed.

All 6 audio-enabled builds passed 19 stereo RAM callback tests each. Verified the saved source HTML hash, independently extracted tokens and compared all 512 Gaussian coefficients. Also checked pinned numeric hash, monotonicity and coefficient sums. Shared hardware numeric data is distinct from independent arithmetic and heap queue verification.

Sent 8192 frames each with FALSE via real Windows/Linux PCM paths, confirming AUDIO?=-1, handle 0/underrun 0/stack 0/code 0. Retained the initial Linux AUDIO?=0 run as reference and separately checked the real path after holding an owned connection. No Sigma/pacat processes remained and the connection holder stopped. Functional checks in 1174 excluded listening and speed measurements. Subsequent timing follows.

Windows full HERE rose from 122880 to 218632 (95752 bytes of logical HERE space only, excluding RSS and total allocator usage). Playback wrapper buffers of 16384 initial bytes and 2048 normal bytes are separate. Reused 8 verified configurations matching fingerprints of 332 native source files. Native binary growth was 0. Saved [full results, sources and provenance](../measurements/2026-11-20-snes-dsp-audio.json) and [review assessment](../reviews/1174-review-response.md).

Task 1174 closed with no High/Medium findings in final review. Tasks 1175/1176 were under reassessment after initial measurements. Task 1177 was pending then (completed 2026-11-22). Parent 1173 remained open until Mac 1177 completion. No claim of bit equality across all standard units, CPU/ROM execution or fine slot compatibility.

After final Low fixes, reran 8 configurations×19 model checks and 6 configurations×19 RAM checks successfully. Verified independent extraction from saved HTML and current source hashes in all 8 model reports. Parent 1173 remained open at auto 25%.

For 1175/1176 preparation, checked 6 untimed workloads of 16384 frames each on both systems. All PCM/state/ARAM and initial ARAM reset matched. See [preparation data](../measurements/2026-11-20-snes-dsp-os-preparation.json) and [plan review](../reviews/1175-1176-review-response.md). These records precede initial measurements. Current measurements and candidate checks follow. Listening was pending then (later completed in 1175–1177).


## Initial measurements for 1175/1176 and ARSHIFT candidate

After Lemon approved the start, measured 6 standard-build workloads of 16384 frames each in 7 separate processes, Windows first then WSL/Linux. All runs matched all PCM/266 state values/2 queue values/full ARAM, initial ARAM reset, prior state, A5 and DEPTH 0. Saved all 7 values without removing outliers and recalculated medians and real-time factors. [Measurements, earlier source and candidate verification](../measurements/2026-11-20-snes-dsp-os-acceptance.json).

| Workload | Windows ns/frame | Windows real-time factor | Linux ns/frame | Linux real-time factor |
| --- | ---: | ---: | ---: | ---: |
| one_voice | 12421.03 | 2.516× | 10247.19 | 3.050× |
| eight_voices | 29504.86 | 1.059× | 24337.81 | 1.284× |
| brr_filter3_pitchmax | 73515.50 | 0.425× | 62119.90 | 0.503× |
| adsr_shared_noise | 26645.77 | 1.173× | 22358.42 | 1.398× |
| echo_fir8 | 31794.02 | 0.983× | 26649.05 | 1.173× |
| dense_8khz_reg_ram | 30100.57 | 1.038× | 25247.48 | 1.238× |

The heaviest workload missed real time on both systems and Windows echo fell below 1×. The initial build cannot sustain real-time playback for all declared workloads. These figures cover the sound core alone, excluding SPC700/ROM/devices. They provide no upper bound for arbitrary traces.

First created an equivalent Forth candidate replacing double-width floor division in SD-ASR with an alias to existing ARSHIFT. Shifts 1/4/5/6/7/10/11 give identical floor results. Native code, ABI and public API remain unchanged. Directly compared 115 boundary vectors for old and new helpers on both systems. Passed 8 configurations×20 model groups including 1344 new helper 64-bit boundary vectors, and 6 configurations×19 submission groups. Untimed verification of all 6 workloads exactly matched initial PCM/ARAM hashes and all state/queue values. Verified unchanged oracle brr/Model/demo AST and harness.

[Claude's candidate review](../reviews/1175-1176-arshift-claude-review.md) also found equivalence within scope and recommended evaluation before core migration. The improvement remained unmeasured. With initial timings and old source preserved, retiming awaited fresh start approval. A core migration decision remained if results fell short. Candidate HERE stayed 122880→218632. Fingerprints for 332 native sources and 8 binaries remained unchanged.

Tasks 1175/1176 awaited reevaluation and listening. Mac 1177 and parent 1173 also remained open. The results JSON separates the earlier timed version from current candidate source.

## After ARSHIFT measurements and native frame kernel 1183

After renewed start approval, measured the same 6 workloads 7 times each on Windows then WSL/Linux, checking all PCM/state/queue/ARAM and initial state every run. Earlier values remain above and in the JSON baseline.

| Workload | Windows ns/frame | Windows real-time factor | Linux ns/frame | Linux real-time factor |
| --- | ---: | ---: | ---: | ---: |
| one_voice | 9653.31 | 3.237× | 8550.28 | 3.655× |
| eight_voices | 24517.14 | 1.275× | 21680.68 | 1.441× |
| brr_filter3_pitchmax | 62966.55 | 0.496× | 56192.56 | 0.556× |
| adsr_shared_noise | 22653.36 | 1.379× | 20192.02 | 1.548× |
| echo_fir8 | 26467.44 | 1.181× | 23377.65 | 1.337× |
| dense_8khz_reg_ram | 24944.02 | 1.253× | 22314.15 | 1.400× |

Every workload improved but the heaviest BRR stayed below 1×. Deferred real-time Forth adoption across all declared workloads. Following the approved policy of moving only underperforming sound models into the core, added 1183 directly under 1173 as a prerequisite for 1175/1176/1177. OS acceptance including Mac remained open.

Following the [design and review changes](../design/SNES_DSP_NATIVE_DESIGN.md), appended synchronous `SNES-FRAMES` and internal `SND-SNES-FRAMES` to AUDIO. Forth owns the timed queue, registers and ARAM. The core performs only frame processing without opening a device. Existing IDs remain. The changed builtin ABI signature requires recreating old saved images.

Reference Forth remains the default. The following loads select in-memory processing without playback.

```forth
S" tests/audio/snes-dsp-audio-native-demo.fs" INCLUDED
SD-DEMO-SETUP
CREATE OUT 4096 ALLOT
OUT 1024 SD-RENDER
SD-USE-FORTH
SD-USE-NATIVE
```

`SD-RESET` preserves backend selection. Avoid referencing native scratch SD-MIX/SD-EMIX whose values are unspecified. Typed pointer registration inside state records is outside intended use. Full-write notifications for each cell can produce classifications different from Forth. Byte regions notify only actual ENVX/OUTX/ENDX/echo writes. Return to Forth before removing the adapter with MARKER/FORGET.

Native functional results follow. Speed was pending at this stage, as were real-time adoption, listening, interrupted playback by OS and Mac acceptance. Original Forth HERE values are historical. Record them separately from values after contiguous globals and dispatcher changes.

## Functional verification of native 1183

[All 36 reports, source/executable fingerprints and reproduction details](../measurements/2026-11-20-snes-dsp-native.json), [review assessment](../reviews/1183-review-response.md). Completed 1183 without High/Medium findings in final review. Checked 19 reference Forth model groups on 8 configurations, 23 native groups on 6 audio-enabled configurations, 19 RAM groups per backend, batched frames/DIV, switching, reset and SAVESYS. Both 2 standard builds matched Python for complete state/ARAM at k completed frames on EXEC-LIMITED interruption, with queue retention and resume also matching. Untimed runs of 6 workloads matched all PCM/266 state values/2 queue values/full ARAM on both systems and backends.

No-audio leaves the word undefined and rejects native images. Old ABI images also gave INVALID IMAGE/exit 1 on both systems. Core 1130/host 162 passed, 10/15 skipped. Standard Windows measured 2161664 bytes (+15872), Linux 2371680 bytes (+15328). HERE on both systems was 122880→218640 (logical increase 95760 bytes), unchanged by AUDIO/adapter loading. This excludes overall RSS/heap/code/dictionary measurement.

At functional completion of 1183, native speed remained unmeasured. Results for 6 workloads×7 runs after renewed approval follow. Tasks 1175/1176/1177 and parent 1173 (auto 40%) remained open pending listening, physical interruption/replay and Mac checks.

## Native candidate timing (after 1183, 2026-11-20)

After Lemon approved another start, measured 6 workloads of 16384 frames each in 7 processes on Windows then WSL/Linux. All runs matched all PCM/266 state values/2 queue values/full ARAM and prior state/initial ARAM reset/A5. Full PCM/ARAM hashes and final state matched existing Forth. Actual binary/source hashes matched functional verification records. Recalculated medians from all 7 values without excluding outliers. See native_candidate_timings in [all 7 values, source, comparison and decision](../measurements/2026-11-20-snes-dsp-os-acceptance.json).

| Workload | Windows ns/frame | Windows real-time factor | Linux ns/frame | Linux real-time factor | Relative to Forth, Windows / Linux |
| --- | ---: | ---: | ---: | ---: | ---: |
| one_voice | 653.43 | 47.82× | 645.42 | 48.42× | 14.77 / 13.25× |
| eight_voices | 726.12 | 43.04× | 711.77 | 43.90× | 33.76 / 30.46× |
| brr_filter3_pitchmax | 863.01 | 36.21× | 846.08 | 36.94× | 72.96 / 66.42× |
| adsr_shared_noise | 743.78 | 42.02× | 712.26 | 43.87× | 30.46 / 28.35× |
| echo_fir8 | 759.03 | 41.17× | 736.91 | 42.41× | 34.87 / 31.72× |
| dense_8khz_reg_ram | 1089.35 | 28.69× | 1030.12 | 30.34× | 22.90 / 21.66× |

Core processing alone met real time for all 6 declared workloads on both systems. Adopt the native candidate for upcoming playback acceptance. Dense 8 kHz had the smallest margin at 28.69× on Windows and 30.34× on Linux. Previously insufficient BRR/filter3/maxpitch reached 36.21/36.94×. Reference Forth stays default with native selected through an explicit adapter. Results exclude SPC700/ROM/actual devices and cannot guarantee worst-case times for arbitrary traces.

Sizes remained as verified at Windows 2161664 (+15872)/Linux 2371680 (+15328) bytes without rebuilding. Tasks 1175/1176 listening and physical Ctrl+C stop/replay, Mac 1177 and parent 1173 remained open. This run sent no generated audio to a real device.

## Windows 1175 acceptance (2026-11-20)

Checked functionality and size for standard/no-debug/no-float/no-audio on Windows 11 build 26300/x86_64. All 7 runs of 6 standard workloads matched PCM/state/ARAM, minimum real-time factor 28.69×. Lemon heard the generated high right tone initially and the original low left tone in an isolated retest. The initial continuous LEFT LOW→RIGHT HIGH report “I only heard the right side” was retained. That sequence did not receive a passing rerun. Successful raw 440 Hz L/R/B and isolated original low left retests establish neither the initial cause nor a fix through core/settings changes.

Physical Ctrl+C stopped at CATCH=-28, handle 0 and 81856 accepted frames. After 500 ms, 98304 low-tone frames gave handle 0/underrun 0/DEPTH 0/exit 0 and Lemon's approval. No sigma.exe remained. Verified executables and included sources per listening run. Saved actual Windows supervisor source and hash.

Scope covers human listening, stop and replay through the default waveOut/WAVE_MAPPER path on a physical Windows host. Post-test default console/multimedia output was `CABLE Input (VB-Audio Virtual Cable)`. Downstream physical speakers/headphones and the open handle's endpoint during playback were unidentified. This cannot establish directly attached device acceptance. See windows_acceptance in [execution, initial failure, follow-up, device snapshot and full source](../measurements/2026-11-20-snes-dsp-os-acceptance.json) and [original final review](../reviews/1175-windows-final-claude-review.md).

Final review found 0 High and 3 Medium issues. As recommended, resolved status discrepancies and documented the device path and initial sequence limitations before completing 1175 within declared Windows scope. Linux 1176, Mac 1177 and parent 1173 (auto 60%) remained open. Physical interruption was checked once. A signal outside protected PCM waits may still terminate the process.

## Linux 1176 listening preparation

Initial Pulse query on Ubuntu 26.04.1/WSL2 received connection refused, followed immediately by a missing PulseServer socket. Logs during an owned connection showed socket creation, initial WSLg RDPSink connection failure then success. PulseAudio 17/RDPSink became accessible. Original failures are retained separately. Additional same-process silent tests gave AUDIO?=-1 before and after, each with 98304 frames/handle 0/underrun 0/DEPTH 0/code 0. Recorded actual pacat sink input as s16le/2ch/48000 Hz, front-left/right, balance 0. OS/audio settings were unchanged.

--check-ready also passed, verifying both channels' complete PCM/state/ARAM proof, silent results and all source hashes. Generated Linux sound and physical Ctrl+C awaited start approval then (later completed in 1176). Avoid extrapolating WSLg results to physical Linux hardware or ALSA. Keepalive used an owned sleep 1800 with both OS PIDs in .work/1175-1176, to be removed after verifying identity at Linux completion. See linux_acceptance_preparation in [failures, environment, same-process device checks and preparation](../measurements/2026-11-20-snes-dsp-os-acceptance.json).

## Linux 1176 acceptance completed (2026-11-20)

On Ubuntu 26.04.1/WSL2, static musl executable 5054e20f… produced low left then high right, 98304 frames each, accepted by the listener. Physical Ctrl+C gave CATCH=-28/handle 0/155136 accepted frames. After 500 ms, 98304 low-tone frames gave handle 0/underrun 0/DEPTH 0/exit 0/no timeout and Lemon's approval. Accepted counts are logical input frames including queued data and cannot measure elapsed time to keypress.

The first auxiliary silent log lacked LEFT LOW. Isolated and reproduced the loss of prefetched lines when mixing readline then communicate on Linux without audio. Saved the original incomplete log and helper. Recorded that Windows did not reproduce the issue. After changing output capture to one temporary file, silent retesting confirmed both labels, AUDIO?=-1 before and after, two stages of handle 0/underrun 0/98304 frames and DEPTH 0/code 0. Verified pacat PID 460 had PPid 459 matching test Sigma PID 459. Sound core and executable were unchanged.

Recorded the Linux launcher using a snapshot with matching pre-launch readiness and post-run hashes and the actual launcher tool path. Retained the original supervisor's incorrect Windows launcher hash field as raw data, adding Linux caller attribution separately. Future helpers select the OS-specific launcher. Distinguish the actual-run supervisor snapshot from the current helper with corrected metadata.

Scope follows prior Linux acceptance through WSL/PulseAudio. Direct ALSA, physical Linux and all backends are outside this acceptance. Retained initial Pulse refusal, missing socket and subsequent RDPSink success. Corrected silent retest recorded active pacat sink input ID 1. Mapping ID 1 to RDPSink relied indirectly on earlier ready-session information without rechecking concurrent names. Saved this limitation in full results. Core 1130/host 162 unit tests ran on Windows. Linux used separate CLI/oracle/stream/image checks across 4 configurations.

Addressed 1 High and 3 Medium findings from the [initial review](../reviews/1176-linux-final-claude-review.md). [Follow-up review](../reviews/1176-linux-followup-claude-review.md) found no blocking High/Medium issues conditional on updating current status. Aligned status and cleanup records and completed 1176 within declared WSL scope. See linux_acceptance in [complete and earlier incomplete logs, reproduction and source/launcher snapshots](../measurements/2026-11-20-snes-dsp-os-acceptance.json). No Sigma/pacat remained. Verified PID 310 and command line before sending SIGTERM to owned sleep 1800. Confirmed Windows controller 29088 exited. Other user processes and WSL itself continued.

Tasks 1174/1183/1175/1176 completed. Mac 1177 completed on 2026-11-22 as below. Update aggregate status for 1173 in task management. Mac requires a new build supporting the native builtin/ABI. Recreate old saved images. Apple II 1179 is next, pending agreement with the user on model and additional audio scope.

## Acceptance procedure (Mac 1177, 2026-11-22)

### Mac hardware acceptance results (2026-11-22)

- macOS 27.2.1 / arm64 / Zig 0.17.1, working tree `bfaa9276dc72c831f67ff8ce39fa8bc9892d1fa7`. All 4 builds succeeded. Standard 2,072,824 bytes, no-debug 1,957,896 bytes, no-float 1,605,352 bytes, no-audio 1,940,600 bytes.
- All 16 configuration checks (5 each for standard/no-float/no-debug and 1 for no-audio) exited with code 0. All 6 Forth/native workload comparisons passed, matching all PCM, state and ARAM.
- Isolated execution showed an empty CoreAudio device list. The user heard silence in 2 `--play` attempts. Since isolation hid real hardware audio output, retried `--play` outside the sandbox with corrected Sigma. It completed with `AUDIO?=-1`, 98304 frames per side, underrun 0 and exit code 0. After final playback the user confirmed “I heard it.”
- Updated `src/host_audio.zig` to check the CoreAudio default output device ID before AudioQueue creation. Verified `AUDIO?=0` in isolation and `AUDIO?=-1` outside the sandbox. After changes `zig build test` gave 1321 passed / 31 skipped.
- Also ran `--interrupt` outside the sandbox. Ctrl+C via PTY yielded `CATCH=-28 handle=0 accepted-frames=256896`, 98304 replay frames, underrun 0, `DEPTH=0` and exit code 0.
- Measured 6 workloads 7 times each with `--measure --native`. Medians were one voice 803.3 ns/frame (38.90×), eight voices 830.4 (37.63×), BRR/filter3/pitchmax 914.8 (34.16×), ADSR/shared noise 822.3 (38.00×), echo/FIR8 831.1 (37.60×), dense 8 kHz register/RAM 1114.5 (28.04×). All exceeded 1× real time.
- Evidence includes [acceptance record](../measurements/2026-11-22-snes-dsp-macos-acceptance.json), [timings](../measurements/2026-11-22-snes-dsp-macos-timing.json), [final playback and user confirmation](../measurements/2026-11-22-snes-dsp-macos-final-play.json), plus isolated/hardware path differences and extra logs in `.work/snes-mac/`.

Follow these steps for each OS. Scripts used for Windows and Linux acceptance (1175/1176) now reflect models in `include/` and demos in `examples/`. Listening and Ctrl+C checks in 1175/1176 used helpers under `.work`. These 2 are now combined into `tests/scripts/accept-snes-dsp-audio.py` without hardcoded OS or executable.

These commands ran on Windows 11 and Mac. Initial Mac isolation hid hardware audio, so the 2 tests requiring real output were rerun outside the sandbox. See the preceding results for Mac measurements and limitations.

### 0. Prerequisites

- A physical Mac, Zig 0.17.x, Python 3 and this repository. Run all commands from the repository root.
- Record macOS version, CPU (Apple silicon or Intel), Zig version, repository commit and audio output device (built-in speakers, headphones etc.).
  ```
  sw_vers; uname -m; zig version; git rev-parse HEAD
  ```

### 1. Build 4 configurations

```
zig build -Doptimize=fast -Dcpu=baseline --prefix .work/snes-mac/normal
zig build -Doptimize=fast -Dcpu=baseline -Ddebug=false --prefix .work/snes-mac/no-debug
zig build -Doptimize=fast -Dcpu=baseline -Dfloat=false --prefix .work/snes-mac/no-float
zig build -Doptimize=fast -Dcpu=baseline -Daudio=false --prefix .work/snes-mac/no-audio
```

Record the sizes of all 4 `bin/sigma` executables in bytes.

```
ls -l .work/snes-mac/*/bin/sigma
```

### 2. Silent comparisons per configuration

Compare PCM, state and ARAM to the independent Python model without using an audio device. All should exit with code 0.

| Configuration | Commands (`SIGMA` is `bin/sigma` for that configuration) |
| --- | --- |
| normal, no-float | `python3 tests/scripts/verify-snes-dsp-audio.py SIGMA` |
| | `python3 tests/scripts/verify-snes-dsp-audio.py SIGMA --native` |
| | `python3 tests/scripts/verify-snes-dsp-native.py SIGMA` |
| | `python3 tests/scripts/verify-snes-dsp-audio-stream.py SIGMA` |
| | `python3 tests/scripts/verify-snes-dsp-audio-stream.py SIGMA --native` |
| no-debug | Same 5 as above, except the 3rd is `python3 tests/scripts/verify-snes-dsp-native.py SIGMA --no-debug` |
| no-audio | Only `python3 tests/scripts/verify-snes-dsp-audio.py SIGMA`. Audio words are absent, so `--native` and `verify-snes-dsp-audio-stream.py` stop with `AUDIO UNAVAILABLE` (outside scope) |

Record exit codes for all 16 runs.

### 3. Compare 6 workloads without timing

In the normal configuration, verify that the 6 timing workloads generate correct audio. Omit `--measure` to skip timing.

```
python3 tests/scripts/measure-snes-dsp-audio.py .work/snes-mac/normal/bin/sigma
python3 tests/scripts/measure-snes-dsp-audio.py .work/snes-mac/normal/bin/sigma --native
```

### 4. Measure speed

Run after the user stops other applications (confirm with the user before measuring). Measure 6 workloads 7 times each in the normal configuration. Save the JSON output.

```
python3 tests/scripts/measure-snes-dsp-audio.py .work/snes-mac/normal/bin/sigma --native --measure > .work/snes-mac/timing.json
```

Record median ns/frame and real-time factor for each of 6 workloads. Check that the factor exceeds 1× (Windows and Linux minima were 28.69× and 30.34×).

### 5. Check the device path silently

Compare 2 tones (low left and high right) in memory with the model and send silence of equal duration to the audio device.

```
python3 tests/scripts/accept-snes-dsp-audio.py .work/snes-mac/normal/bin/sigma --record .work/snes-mac/acceptance.json
```

Check `AUDIO?` is `-1` and look for 7 `PASS` messages (2 tone comparisons and 5 checks) and `RESULT: the run's checks passed`. Even 1 `FAIL` causes exit code 1.

### 6. Listen

```
python3 tests/scripts/accept-snes-dsp-audio.py .work/snes-mac/normal/bin/sigma --play --record .work/snes-mac/acceptance.json
```

Expect 4 `PASS` messages. After `LEFT LOW`, a low tone should sound only on the left for about 3 seconds. After a 0.5-second pause and `RIGHT HIGH`, a high tone should sound only on the right for about 3 seconds. The user reports whether sides and pitches matched and whether dropouts or noise occurred.

### 7. Stop with Ctrl+C and replay

Run in the foreground terminal to receive Ctrl+C.

```
python3 tests/scripts/accept-snes-dsp-audio.py .work/snes-mac/normal/bin/sigma --interrupt --record .work/snes-mac/acceptance.json
```

1. `READY` appears and a high tone plays continuously on both sides.
2. Wait about 1 second and press Ctrl+C once.
3. Sound stops immediately and `CATCH=-28 handle=0` appears.
4. After 0.5 seconds `REPLAY` appears and a low tone plays on both sides for about 3 seconds.
5. `REPLAY-OK DEPTH=0` and 5 `PASS` messages appear.

The user reports whether Ctrl+C stopped sound and the low tone played. Ctrl+C before `READY` or after audio ends can terminate the whole program (same limitation as 1175). In that case restart the procedure.

### 8. Cleanup and records

- Check that no `sigma` processes remain after execution.
  ```
  pgrep -l sigma
  ```
- Record results for 0–7 here (environment details, 16 exit codes, sizes, speed and user report). Copy `.work/snes-mac/acceptance.json` and `timing.json` to `docs/measurements/`.
- State the scope checked, including output device and number of Ctrl+C attempts. Report only checks actually performed.

After 1188 (replacing `SNES-FRAMES` with machine-independent components), runs using `--native` and `verify-snes-dsp-native.py` will change to match the replacements. Update this section then.
