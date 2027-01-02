# ZX Spectrum 48K/128K sound in Forth (1169)

English · [日本語](ZX_SPECTRUM_AUDIO_FORTH.ja.md) · [Index](README.md)

2026-11-21. The models and supporting tables moved to `include/`. Demo words such as `*-DEMO-SETUP` moved to separate `examples/<name>-demo.fs` files (1185). Each `*-play.fs` loads its demo file. Model paths under `examples/` below predate the move.

2026-11-21. Word names and interfaces were standardized (1187). All models provide `*-RESET ( -- )`, `*-WRITE`, `*-EVENT! ( value target tick -- )`, `*-READ ( target tick -- value )`, `*-RUN ( clocks -- )`, and `*-RENDER ( addr frames -- )`. The common word checks are in `tests/scripts/verify-model-common-words.py`.

On 2026-11-20 Lemon approved coverage of the 48K beeper and 128K beeper+AY. Task 1169 covers audio specification, implementation and independent verification. Windows 1170/Linux 1171/Mac 1172 measurements and listening are separate. Excludes CPU/ROM/display/keyboard/tape/MIDI implementation.

## Mac acceptance 1172 completed (2026-11-20)

Main `c205820`, macOS 27.2.1 / Apple M5 / Zig 0.17.1. Zig source was unchanged since 53ebe81. Reused the 4 ReleaseFast / cpu=baseline / strip=true configurations from 1154 (full, without debug/graphics/extension, without float/debug/graphics/extension, without audio/graphics/extension). Working files in `.work/1167-1172-mac/` are outside Git.

| Target | Result |
| --- | --- |
| zx-ay-levels.py --check | Reproduced 16 entries |
| verify-zx-spectrum-audio.py (4 configurations) | 13 groups passed each. All results matched Windows |
| verify-zx-spectrum-audio-stream.py (3 audio-enabled configurations) | 19 checks passed each, matching Windows/Linux after initial supply fix (startup_fix.ram_reports) |
| Logical dictionary space | 122880→148040, difference 25160 bytes |

Real-time factors measured on the standard build with Lemon's approval (6 workloads, 32768 frames×7 processes, median wall time, all PCM/39 state values/queue checked)

| Workload | Mac | Windows | Linux/WSL |
| --- | ---: | ---: | ---: |
| 48k_beeper | 110.68 | 78.81 | 91.59 |
| 128k_tone | 6.34 | 4.11 | 4.90 |
| 128k_mix | 14.81 | 9.99 | 11.83 |
| 128k_period_zero | 5.34 | 3.59 | 4.14 |
| 128k_changes384 | 13.55 | 9.53 | 11.20 |
| 128k_8khz_bus | 5.92 | 3.95 | 4.50 |

Lemon listened in Ghostty (`.work/1167-1172-mac/zx.fs`, same setup as Windows 1170). The 48K buzzer for about 1 second then silence, followed by 128K AY high tone, low tone and low tone with intermittent beeper sounded as described. The first physical Ctrl+C arrived during synthesis and caused OS termination. The second gave `CATCH= -28 handle=0`, about 3 seconds of low-tone replay, `ACCEPT` input and status 0. Each run had 0 underruns, fd13 unchanged, threads 8→7. Of 20 randomly timed SIGINTs during continuous silent AY submission, 13 gave -28 and 7 terminated under the same interrupt rules as other audio examples. Completed 1172 and parent 1168.

## Latest acceptance status

Windows 1170 completed through listening and stop/replay after physical Ctrl+C. Linux 1171 retest gave CATCH=-28/handle 0 and replay underrun 0/DEPTH 0/code 0. Lemon confirmed by listening and 1171 closed. The initial SIGINT exit=-2 remains a separately recorded failure. Programmatically injected diagnostics and physical retesting are distinguished. Mac 1172 was pending at this stage and parent 1168 remained open (Mac 1172 completed the same day).

Only the Linux retest lengthened inaudible B/C and noise periods. Compared all PCM/state against an independent model and verified identical audible PCM to the original test. Catching remains confined to the wait scope. No changes catch Ctrl+C during rendering or similar work. No Linux Sigma/pacat remained. Stopped the owned sleep 1800 connection holder after checking cmdline.

This document covers current specifications and results. See [full results](../measurements/2026-11-20-zx-spectrum-os-acceptance.json) for individual trial histories.

## Sources and model conventions

Consult the [Sinclair 48K service manual OCR](https://k1.spdns.de/Vintage/Sinclair/82/Sinclair%20ZX%20Spectrum/Repair/ZX%20Spectrum%20Service%20Manual%20%28OCRed%29.pdf), [Sinclair 128 service manual scan](https://www.rwapsoftware.co.uk/DOC/spectrum128servicemanual.pdf) and [GI AY data sheet](https://hansotten.file-hunter.com/uploads/files/AY38910.pdf). These third-party copies carry no guarantee of authorized redistribution or completeness. Copy no text, ROMs or other implementations.

Use CPU T-states as time units and declare nominal 48K=3500000 Hz, 128K=3546895 Hz. Preserve 128K AY clock as the rational CPU/2=1773447.5 Hz without rounding to integer Hz. Internal PSG steps occur at CPU ticks 16k (k>=1) after RESET. Tone toggles every TP steps, noise updates every 2NP steps and each of 16 envelope levels lasts 2EP steps. Internally use 32 states verified for existing YM and output level>>1. Full cycle frequency is AY clock/(256EP). GI divider terminology is ambiguous, so explicitly test the illustrated 16-level cycle and this execution rule. Noise taps 0 xor 3/seed 1, period 0→1, R13 restart and shared divider phase are conventions derived from existing native behavior without new silicon measurements.

Use an original ideal 3 dB table with 16 entries (0=mute, 1..15=floor(32767*10^(3*(L-15)/20))). No claim of equality with native AY measured coefficients, YM's 32-level DAC or nonlinear mixing/analog filters on real boards. 48K gives 4096 when ULA D4 is 1 and 0 when 0. 128K adds floor((AY A+B+C)/6) to the same beeper, maximum 20479. Retain MIC D3/border D0..2 in raw ULA latch without connecting audio, display or recording devices. Point sampling at 48 kHz s16LE mono retains aliasing, DC and clicks.

AY handles R0..14 and masks unused bits. R14 separates virtual port A latch and external pin byte. R7 bit6=0 reads input pins, 1 reads latch AND pins (low wins by convention). R15/port B is outside the model. Direct API returns -21. Bus reads give FF and writes are ignored. This makes no empirical claim about internal 8912 register presence. Real RS232/MIDI I/O remains untouched.

## OUT/IN and timing

OUT accepts all 16-bit ports. A0=0 writes the ULA latch. 128K also decodes AY for A15=1/A1=0, with A14=1 selecting a register (canonical FFFD) and A14=0 writing data (BFFD). Matching even aliases deliver the same byte to ULA and AY. Only raw select bytes 0..14 are valid. Unsupported 15 or nonzero high nibble ignores data and reads FF. Unknown OUT advances only time without affecting audio.

IN handles only 128K AY reads with A15=1/A14=1/A1=0/A0=1. ULA keyboard/EAR reads, BFFD reads and bus conflicts on even aliases return -21. Unsupported behavior cannot be assumed to read FF on hardware. Invalid byte/port/model/reg and past/out-of-order ticks give -24, full queue -528. Check unsupported IN and invalid input before changing time/queue/state.

At the same tick process PSG step, already scheduled events in insertion order, immediate OUT/direct write/IN, then sample. Same-tick events inserted after immediate operations apply at the next TO/RUN without retroactive reordering. The queue holds 1024 three-cell (value,target,tick) entries for direct registers 0..14, virtual input 15 and port OUT 16+port. Scheduled port data uses select at application time. Reads advance to tick. SAMPLE is a pure query of applied state. Flush pending same-tick events using RUN 0/IN/AY@.

RESET first validates model 0=48K/1=128K then initializes all state. Only RESET switches modes. RESET also restores ZX-SLOW to FALSE. Before an R13 write the envelope holds maximum level 15 even if amplitude bit4 is enabled. On 48K AY does not advance, direct AY/PIN APIs give -21 and IN is unsupported. 128K AY OUT aliases affect 48K only where they match ULA.

RENDER advances from current CPU tick with fractional carry and outputs state at that time. It generates no PCM for intervals skipped via direct TO/OUT/IN. Only RESET clears fraction to 0. TO/OUT/IN preserve it. Separate quotient and remainder for clock increments to prevent 64-bit overflow. RENDER and STREAM precheck full duration against MAX by division. Time errors preserve state/output. Only invalid output memory -9 leaves partial state progress intact. Caller supplies a valid frames*2-byte buffer.

## Public words

| Word | Stack/use |
| --- | --- |
| ZX-MODEL! | ( model -- ) 0=48K/1=128K. Applies on the next `ZX-RESET`. Current model stays active until `ZX-RESET`. Others give -24 |
| ZX-RESET | ( -- ) Initialize clock/counters/queue/latch for the model selected by `ZX-MODEL!` |
| ZX-WRITE / ZX-EVENT! | ( byte target tick -- ) Common immediate/scheduled writes. Targets 0..14 AY registers, 15 virtual port A external pins, 16+port CPU I/O write |
| ZX-READ | ( target tick -- byte ) Common read. 0..14 use `ZX-AY@`, 16+port use `ZX-IN`, 15 gives -21, out of range -24 |
| ZX-OUT / ZX-OUT-EVENT! | ( byte port tick -- ) Immediate/scheduled CPU I/O write |
| ZX-IN | ( port tick -- byte ) Supported AY read. Advance to tick |
| ZX-AY! / ZX-AY-EVENT! / ZX-AY@ | ( byte reg tick -- ) / same / ( reg tick -- byte ) direct sound/virtual A |
| ZX-INPUT! / ZX-INPUT-EVENT! | ( byte tick -- ) Virtual port A external pins |
| ZX-TO / ZX-RUN | ( tick -- ) / ( ticks -- ) Absolute/relative monotonic time |
| ZX-SAMPLE / ZX-RENDER | ( -- s16 ) / ( addr frames -- ) Return a mono mix |
| ZX-SLOW | Variable. TRUE advances 1 CPU tick at a time, FALSE batches to next PSG boundary |
| ZX-DEMO-SETUP / ZX-BEEPER-SETUP | ( -- ) Original 128K AY+beeper / 48K beeper schedules |
| ZX-STREAM | ( blocks audible -- ) play.fs only. FALSE zeroes after synthesis. Only TRUE sends generated audio |

The CPU adapter provides T-states and I/O access times. Completion of this sound model implies no support for ULA contention/clock stalls, 7FFD memory paging, CPU opcode timing, full bus/keyboard/floating bus or +2/+3/clones.

## Verification strategy

Compare OUT decoding for all 65536 ports and supported IN set using independent bit conditions. Verify all 16 envelopes and 16 levels, all volumes/mixer settings, virtual port A, period 0/shortening/R13, same-tick and select/data order, input atomicity, queue reclamation and 48/128K clock/fraction using hand calculations and independent Python. Python uses a different 16-level AY representation to reduce shared implementation dependencies with the Forth 32-state step path. Compare slow/fast/split rendering, all PCM and final state. Separate nonzero RAM checks from silent real PCM. Time only after Lemon's approval.

Input error precedence follows API check order. OUT checks port, byte/target, tick, model. Direct AY checks register range/unsupported R15, byte/target, tick, model. IN checks port, tick, supported set. After common checks the queue checks capacity then tail time order. For multiple faults return the first error in this order.


## Source locations checked

128K manual PDF page 20 (printed 1.17) covers FFFD/BFFD and register table. PDF page 21 (printed 1.18) section 5.6.3 covers decoding A15=1/A1=0 with A14 selecting operation. Section 5.7.2 gives R7 D6 input 0/output 1. Checked port 254/D4 and even-port ULA selection in 48K OCR. GI data sheet PDF page 1 covers 8912 port A, page 2 register/address conditions, pages 4–5 division and envelope/16-level diagrams. Nominal clocks, shared divider, noise phase, ideal DAC, mixing and unsupported R15 handling are separate model conventions above. Source PDF fingerprints are saved in results JSON.

## Verification results (2026-11-20)

Across 8 Windows/Linux standard/no-debug/no-float/no-audio configurations, verified all 65536 OUT ports for each 48K/128K model, IN sets, 15 registers×256 bytes, handwritten expectations for 16 shapes×96 levels, 64 mixer conditions and full PCM/39 state values/queue over 4096 frames against independent CPU-tick oracle/slow/fast/split rendering. Also checked period 0/shortening, high bytes, R13/shared divider, same-tick order, complete state/queue atomicity on input errors, 1024-entry queue reclamation and success/failure boundaries just before MAX. Verified that invalid buffer -9 advances time/fraction. See [all 1169 results/source fingerprints](../measurements/2026-11-20-zx-spectrum-audio.json) and [implementation review assessment](../reviews/1169-review-response.md).

After initial submission fixes, each of 6 audio-enabled configurations passed 19 RAM callback checks. Includes initial/continuing partial/full/timeout/cleanup, short/0 blocks, time limits and comparison against single RENDER for all 9216 bytes and clock/fraction crossing the 4096-frame boundary on 48K/128K. OS acceptance below distinguishes silent real PCM from listening to generated sound.

## Size and speed (1170/1171)

Standard binaries were Windows 2145792 bytes and Linux 2356352 bytes. Reused 332 native sources and 8 binaries after matching actual hashes against verified build records. Native binary growth was 0. Logical dictionary HERE for the sound core alone went from 122880 to 148040 (25160 bytes growth), separate from RSS. Playback wrapper has a separate 8192-byte initial buffer. Saved size/hash and build provenance for 8 configurations in [full results](../measurements/2026-11-20-zx-spectrum-os-acceptance.json).

After Lemon approved the start, measured standard configurations on Windows then WSL/Linux. Each workload used 32768 frames×7 fresh processes in rotating order with median wall time. Excluded warmup/RESET/A5 and prior state checks. Every run checked full PCM/39 state values/2 queue entries outside timing. Saved all 7 values without excluding outliers and recalculated medians and real-time factors for all 12 sets. CPU time is indicative with uncalibrated resolution. Clock corrections may affect NTIME. Wall interval includes 2 CPUTIME calls.

| Workload | Windows ns/frame | Windows real-time factor | Linux ns/frame | Linux real-time factor |
| --- | ---: | ---: | ---: | ---: |
| 48k_beeper | 264.36 | 78.81× | 227.46 | 91.59× |
| 128k_tone | 5070.49 | 4.11× | 4253.29 | 4.90× |
| 128k_mix | 2085.89 | 9.99× | 1761.30 | 11.83× |
| 128k_period_zero | 5803.28 | 3.59× | 5033.23 | 4.14× |
| 128k_changes384 | 2185.60 | 9.53× | 1860.23 | 11.20× |
| 128k_8khz_bus | 5274.20 | 3.95× | 4625.81 | 4.50× |

Timing covers synthesis core alone, excluding playback wrapper/device/full CPU/ROM. Dense adds 2 OUT events per 8 kHz update, including calculation/queue/compaction decisions, without triggering MOVE of pending data. Slow path was untimed. Linux used WSL2. Avoid extrapolating to physical Linux/direct ALSA/Mac.

## Initial supply shortage fix

First Windows 48K listening showed 2 underruns, reproduced with silence. Windows renders 8×480 frames continuously at startup while ZX initially published only 512 frames. Changed the wrapper to synthesize min(blocks,8)×512 frames in a dedicated 8192-byte buffer for the first submission and publish together via PCM-WRITE. Silence after OPEN until first data precedes transport started and does not count as underrun. Subsequent blocks hold 512 frames. Midstream errors/stops preserve elapsed time even for synthesized but unsent data.

Comparing only initial 1-block versus 8-block supply, control underruns were 1/1/1, corrected 48K 0/0/0 and 128K 0/0/0. Corrected listening also recorded 0 underruns. This addresses the reproduced startup shortage without guaranteeing dropout-free playback under arbitrary host load. [Fix review](../reviews/1170-stream-prime-claude-review.md) had no High/Medium findings.

## Listening and physical Ctrl+C

| OS | Generated sounds and behavior checked | Result |
| --- | --- | --- |
| Windows | 48K buzzer about 1 second then silence, 128K AY high tone then low then low+intermittent beeper, physical Ctrl+C stop then about 3 seconds of low replay | Lemon confirmed all. After fix underrun 0/handle 0, CATCH=-28, replay underrun 0/DEPTH 0/code 0. Completed 1170 |
| Linux WSL2 | Same 48K/128K listening and physical Ctrl+C stop then about 3 seconds of low replay | Lemon confirmed all. Normal playback underrun 0/handle 0. Of 2 physical attempts the second used modified test settings and gave CATCH=-28/handle 0, replay underrun 0/DEPTH 0/code 0. Completed 1171 |
| Mac | Same 48K/128K listening and physical Ctrl+C stop then about 3 seconds of low replay | Lemon confirmed all. CATCH=-28/handle 0, underrun 0. Completed 1172 (above) |

The first Linux run terminated after READY with SIGINT exit=-2, preventing CATCH/cleanup/replay verification. Exact instruction location remains unknown. OS process termination reclaimed resources. No claim of explicit cleanup in that run. Saved failed source/JSON.

Separate silent diagnostics inspected SigCgt in `/proc/PID/status`, froze state with SIGSTOP and injected SIGINT/SIGCONT. Without trapping, exit=-2. With trapping, CATCH/cleanup/replay worked. Programmatic injection was separate from physical acceptance.

Only the second physical Linux trial changed inaudible tone B/C periods to 4095 and noise to 31 for testing. R7=62 preserves tone A. Compared all PCM/39 state values for 49152 frames each of high/low against independent Python and confirmed matching PCM hashes against Windows 128K preparation high/low tones (same tone A-only setup as first interrupt). This changed test workload. Physical success under the original heavier conditions remains unestablished. The contract still catches SIGINT only inside NativeScope. Timing matters and the process can exit outside that scope during rendering/WRITE etc.

Interrupted stream underruns cannot be checked after close. After playback verified no Linux Sigma/pacat remained and stopped owned sleep 1800 after cmdline verification. Reproduced a Windows title-setting ZX error as a quoting issue using silent label assignment, fixed and verified with EncodedCommand. Audio tests ran normally even after that error.

## Decision and remaining work

Keep the measured model in Forth. Even minimum medians were 3.59× on Windows and 4.14× on Linux. Sound-only results gave no reason for native migration. This decision provides no guarantee for arbitrary worst-case register sequences, whole machines, dropout-free hardware output or Mac performance.

1169 and Windows 1170 completed. Linux 1171 also completed after listening, physical retesting and final review. Parent 1168 stays open until Mac 1172 completes. [Review responses and assessment](../reviews/1170-1171-review-response.md) preserves original reviews and decisions by stage. No commit or push occurred during this work.

Final follow-up review had [no High/Medium findings](../reviews/1170-1171-final-followup-claude-review.md). Parent 1168 awaited Mac 1172 at auto 75%.
