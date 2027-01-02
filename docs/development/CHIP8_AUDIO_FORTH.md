# CHIP-8 / SUPER-CHIP / XO-CHIP audio model (1164)

English · [日本語](CHIP8_AUDIO_FORTH.ja.md) · [Index](README.md)

2026-11-21. The models and supporting tables moved to `include/`. Demo words such as `*-DEMO-SETUP` moved to separate `examples/<name>-demo.fs` files (1185). Each `*-play.fs` loads its demo file. Model paths under `examples/` below predate the move.

2026-11-21. Word names and interfaces were standardized (1187). All models provide `*-RESET ( -- )`, `*-WRITE`, `*-EVENT! ( value target tick -- )`, `*-READ ( target tick -- value )`, `*-RUN ( clocks -- )`, and `*-RENDER ( addr frames -- )`. The common word checks are in `tests/scripts/verify-model-common-words.py`.

## Mac acceptance 1167 complete (2026-11-20)

Main `c205820`, macOS 27.2.1 / Apple M5 / Zig 0.17.1. Zig sources remained unchanged from 53ebe81, so we reused the 4 ReleaseFast / cpu=baseline / strip=true configurations from 1154 (full, without debug/graphics/extension, without float/debug/graphics/extension, and without audio/graphics/extension). Working files are in `.work/1167-1172-mac/` outside Git.

| Target | Result |
| --- | --- |
| chip8-pitches.py --check | Reproduced 256 entries (default 357913). |
| verify-chip8-audio.py (4 configurations) | All 13 groups passed in each build. Every result matched the Windows record. |
| verify-chip8-audio-stream.py (3 audio-enabled configurations) | All 11 checks passed in each build and matched Windows. |
| Logical dictionary space | 122880→166000, an increase of 43120 bytes |

After Lemon's approval we measured speeds relative to real time on the normal build. The table gives median wall times expressed as speed ratios for 6 workloads of 32768 frames, each run in 7 fresh processes. All PCM and state were checked against Python.

| Workload | Mac | Windows | Linux/WSL |
| --- | ---: | ---: | ---: |
| classic | 96.46 | 65.03 | 76.92 |
| xo_default | 90.36 | 63.72 | 74.84 |
| xo_pitch255 | 95.56 | 64.84 | 74.42 |
| classic_60hz_gates | 95.73 | 66.96 | 77.30 |
| xo_changes128 | 120.34 | 83.21 | 91.90 |
| xo_8khz_pattern_pitch | 50.59 | 33.78 | 38.23 |

Lemon listened in Ghostty (`.work/1167-1172-mac/chip8.fs`, same settings as Windows 1165). The classic buzzer sounded for about 1 second followed by about 1 second of silence. XO played a high tone and then a tone one octave lower for about 2 seconds each, as described. A physical Ctrl+C during a continuous XO tone gave `CATCH= -28 handle=0`, followed by about 3 seconds of replay and status 0. Every run had 0 underruns. The fd count stayed at 13 and threads went from 8 to 6. Task 1167 and parent 1163 closed. The decision to keep the model in Forth stands.

## Windows 1165 and Linux 1166 acceptance complete (2026-11-20)

We gave Lemon time to stop other applications and received approval to start before the formal rerun on Windows followed by WSL/Linux. We used median wall times from 7 fresh processes per workload, 6 workloads of 32768 frames each. Every timed run checked the A5 buffer, initial RESET state, all PCM, 22 semantic state values, queue count, stack depth 0, and normal exit. The earlier figures taken before approval remain under reports_reference_only in the JSON and played no part in the decision.

| Workload | Windows speed vs. real time | Linux/WSL speed vs. real time | Frames with active timer |
| --- | ---: | ---: | ---: |
| classic | 65.026 | 76.924 | 1.000 |
| xo_default | 63.724 | 74.843 | 1.000 |
| xo_pitch255 | 64.835 | 74.416 | 1.000 |
| classic_60hz_gates | 66.962 | 77.296 | 0.683 |
| xo_changes128 | 83.212 | 91.902 | 0.290 |
| xo_8khz_pattern_pitch | 33.781 | 38.232 | 1.000 |

All measurements cover the declared audio model alone. We did not independently verify fixed clock frequency or that other applications had stopped. Avoid comparing change-heavy workloads with low active ratios against continuous sound production. The 8 kHz workload includes pattern generation, copying, enqueueing, reclamation, and rendering. It measures neither worst-case compaction nor the immediate API alone. CPU time is supplementary, with no calibrated resolution guarantee.

Both systems also passed listening tests covering classic timer stop, an XO octave change, physical Ctrl+C, and replay. The real-time headroom under the measured workloads, independent PCM and state comparisons, and listening tests support retaining this scope in Forth without new native words. These results offer no guarantee for a complete emulator or other workloads. See the [full record](../measurements/2026-11-20-chip8-os-acceptance.json). Tasks 1165/1166 closed. At that stage parent 1163 remained open at auto 75% and Mac 1167 was pending. Statements below about pending formal measurements and checks describe earlier stages. Mac 1167 closed later that day.

2026-11-20, baseline 53ebe81. Lemon approved XO-CHIP pattern and pitch support alongside the original and SUPER-CHIP buzzers. The Forth prototype covers the audio side called by Fx18 and related instructions. It excludes CPU, instruction decoding, display, and ROM. Task 1164 covers specification, implementation, and independent verification. Windows 1165, Linux 1166, and Mac 1167 are separate acceptance tasks. Keep parent 1163 open through Mac acceptance. Relative INCLUDED paths assume launch from the repository root.

## References and declared scope

- The instruction table in the [copy of the RCA COSMAC VIP manual](https://storage.googleapis.com/wzukusers/user-34724694/documents/130d458901764787969269f48aeeee2a/VIP_Manual.pdf) gives Fx18 duration in units of 1/60 second. The text states that the original speaker does not respond to a value of 1. This model uses a modern timer>0 gate. It makes no claim to electrical or cycle accuracy for the original speaker, Q, or interrupts.
- The [XO-CHIP specification by its author](https://johnearnest.github.io/Octo/docs/XO-ChipSpecification.html) specifies a 16-byte copy, default pitch 64 (4000 bit/s), rate=4000*2^((pitch-64)/48), resetting the offset when the timer reaches 0, and keeping the offset when overwriting a positive timer. We used only the specification and reused no third-party implementation, ROM, or audio assets.
- SUPER-CHIP support shares the basic audio timer and gate. The scope excludes full SCHIP CPU compatibility, XO instruction decoding, the original hardware's timbre, effects of Fx0A on sound, and real-time CPU interrupts.

The standard buzzer uses an original 440 Hz square wave at ±4096. XO uses a 128-bit sequence in MSB-first order with point samples of 0 for bit 0 and 4096 for bit 1. Both use 48 kHz s16LE mono without anti-aliasing or filtering. XO bit order, PCM levels, and phase reset on mode changes are model conventions. They imply no undocumented hardware rules. High-pitch aliasing, DC, and clicks remain.

## Time, phase, and events

Virtual time runs at 48 MHz, with a 60 Hz boundary every 800000 ticks and 1000 ticks per PCM frame. This is the project's time unit and says nothing about a CHIP-8 CPU running at 48 MHz. Timer boundaries stay fixed from RESET. Fx18 leaves their positions unchanged. At a shared tick the order is timer decrement and stop reset, scheduled events in insertion order, immediate writes/reads, then sampling. While the timer is 0 the boundary phase advances and only audio phase stops.

XO phase is a Q32 bit position modulo 128 (2^39), with a step of floor(rate*2^32/48000000) per tick. We independently generated the table for all 256 pitches using high-precision Decimal. Runtime calculations use integers only. The standard buzzer uses Q32 cycles modulo 2^32 with step=floor(440*2^32/48000000). Splitting TO or RENDER preserves fractional phase. Changes in pitch or pattern and resetting a positive timer preserve phase. Setting the timer to 0 or letting it naturally reach 0 resets phase to 0. MODE resets phase to 0 only when its value changes. Reapplying the same MODE preserves phase. At phase=0, SAMPLE gives +4096 in classic mode and follows the leading MSB of the pattern in XO mode.

TO, RUN, and immediate writes advance time and state without generating PCM for skipped intervals. RENDER advances by 1000 ticks per frame from the current time and outputs the resulting state. Schedule events to produce continuous audio. SAMPLE is a pure query of state already applied. Use RUN 0 or TIMER@ to apply pending events at the same tick.

The queue holds 1024 entries of 40 bytes each (3 cells for tick/kind/value and 16 owned pattern bytes). Kinds are 0 timer, 1 pitch, 2 mode, and 3 pattern. The pattern value cell is 0. Immediate and scheduled operations copy 16 pattern bytes on acceptance so later changes to the original buffer have no effect. Append events in nondecreasing tick order. Reclaim consumed space for continued insertion. Invalid input gives -24 before state or queue changes, a full queue gives -528, and the VM reports -9 for invalid Forth memory. Queue insertion checks tick, value, capacity, and order before reading the pattern into a scratch buffer and finally reclaiming and appending. A full queue takes precedence over a bad pointer and gives -528. Partial scratch writes are separate from public state. Pattern reads finish before time advancement or queue reclamation.

RENDER first checks that frames is nonnegative and frames <= (MAX-CYCLE)/1000 for the entire request. Time overflow gives -24 and preserves output and state. Only -9 from invalid Forth destination memory leaves earlier output and state changes without a rollback guarantee. RESET handles the timer boundary at tick 0. Repeating TO at that tick or running RUN 0 causes no decrement. Splitting phase products at timer boundaries of at most 800000 ticks keeps them within 64 bits.

## Public words

| Word | Stack and purpose |
| --- | --- |
| C8-RESET | ( -- ) Classic mode, muted, pitch 64, pattern 0, time/phase/queue 0. |
| C8-TIMER! / C8-TIMER-EVENT! | ( byte tick -- ) Immediate or scheduled Fx18 value, 0..255. |
| C8-PITCH! / C8-PITCH-EVENT! | ( byte tick -- ) Fx3A equivalent. Classic mode retains the value while sounding at 440 Hz. |
| C8-MODE! / C8-MODE-EVENT! | ( mode tick -- ) 0=classic, 1=XO. |
| C8-PATTERN! / C8-PATTERN-EVENT! | ( addr tick -- ) Copy 16 bytes as in F002. |
| C8-TO / C8-RUN | ( tick -- ) / ( ticks -- ) Monotonic absolute or relative advance. |
| C8-WRITE / C8-EVENT! | ( value kind tick -- ) Common immediate or scheduled write. Kinds 0=timer, 1=pitch, 2=mode, 3=pattern (value is addr). |
| C8-READ | ( kind tick -- value ) Common read. Kinds 0..2 select timer/pitch/mode, 3 gives -21, and other values give -24. |
| C8-TIMER@ | ( tick -- byte ) Advance to tick, apply scheduled events, and read the timer. |
| C8-SAMPLE / C8-RENDER | ( -- s16 ) / ( addr frames -- ) Caller supplies a valid buffer of frames × 2 bytes. |
| C8-DEMO-SETUP / C8-XO-DEMO-SETUP | ( -- ) Set up the original classic/XO demos. Loading alone does not play sound. |
| C8-STREAM | ( blocks audible -- ) Available only after loading play.fs. FALSE sends zeros after synthesis. Only TRUE sends generated audio. |

MODE is a host setting outside the CHIP-8 instruction set. A CPU adapter maps Fx18/F002/Fx3A to these words and determines CPU time conversion to ticks and the access point within each instruction separately. This work does not verify CPU speed or ROM compatibility.

## Verification plan

Use an independent Python mathematical model advancing one sample at a time. Check all 256 pitch entries, hand-calculated timer boundaries, zero and reset behavior, same-tick order, 128-bit pattern order and copy ownership, split advances, queue reclamation, and atomic failures. Compare Q32 rounding to an independent double-precision table and record differences from the ideal rate. Compare all PCM and final state for classic/XO and changing sequences. Use the existing PCM helper for mono output and cleanup. Distinguish a silent real host from nonzero RAM fixtures. Successful implementation cannot substitute for measurements and listening tests in 1165/1166 or Mac acceptance in 1167.

## Implementation and independent verification results (2026-11-20)

All 8 configurations on Windows and Linux passed 13 test groups each. These were normal, without debug/graphics/extension, additionally without float, and without audio/graphics/extension. We checked all PCM and state for all 256 pitches over 65536 frames, a changing sequence of 8192 frames, 2730 events of 8 kHz pattern and pitch changes, and reclamation with 512 outstanding owned patterns. Each process also checked a final Forth stack depth of 0. The independent double-precision table matched all 256 Decimal entries. Bit rate error was below 48M/2^32 for every value (maximum about 0.0111757 bit/s). The quantized classic rate is about 439.994037 Hz compared with the ideal 440 Hz.

All 6 audio-enabled builds passed 11 nonzero RAM-only fixtures. A partial mono write sequence of 5 frames → 0 → 507 frames checked all 1024 bytes and 2-byte offsets. Tests also covered timeout, close retry, primary exception precedence, retention of an owned handle, open/drain failures, and rejection of stream time overflow before OPEN. Separately, real PCM on Windows and Linux synthesized 8192 frames each of classic and XO, then sent zeros. We checked drain/close, handle 0, time 8192000, and stack depth 0. Listening to the generated waveforms was a separate test.

Loading the pure model on Windows changed HERE from 122880 to 166000, an increase of 43120 bytes in the logical dictionary. This excludes RSS and total code area size. Native source fingerprints for 332 existing files matched the YM2149 stage, so we reused the same ReleaseFast/baseline/strip executables. The core, built-ins, and ABI remained unchanged.

```powershell
python scripts/chip8-pitches.py --check
python tests/scripts/verify-chip8-audio.py .work/1138/matrix/windows/bin/sigma.exe
python tests/scripts/verify-chip8-audio-stream.py .work/1138/matrix/windows/bin/sigma.exe
sigma tests/audio/chip8-audio-play.fs -e "C8-XO-DEMO-SETUP 16 FALSE C8-STREAM BYE"
```

See the [full results, commands, sources, and fingerprints](../measurements/2026-11-20-chip8-audio.json) and [Claude review assessment](../reviews/1164-review-response.md). The final review had no High or Medium findings. At this stage speed measurements and listening tests per OS remained under 1165/1166/1167. A final decision between Forth and core implementation would follow those measurements.

Task 1164 closed. Windows 1165, Linux 1166, and Mac 1167 remained open and parent 1163 was open at auto 25%. Implementation alone did not establish listening and performance acceptance on each OS.

## Windows/Linux listening and measurement preparation (1165/1166)

On both systems Lemon confirmed classic playback for about 1 second followed by about 1 second of silence, high and low XO tones for about 2 seconds each with pitch 247→199, and stop by physical Ctrl+C followed by about 3 seconds of replay. Every run ended with handle 0, underruns 0, and code 0. Linux output came from a static musl executable in WSL2 through pacat and WSLg PulseAudio RDPSink. This does not cover physical Linux ALSA hardware.

We recorded HERE and executable sizes for 8 configurations. Normal HERE growth was 43120 bytes on both systems. The timing script covers 6 workloads of 32768 frames, 7 fresh processes, warmup/RESET, A5 buffer and initial state checks, full PCM and 22 final state values plus queue count for every timed run, file output outside the timed interval, and rotating order. The dense case includes generation, copying, enqueueing, reclamation, and rendering. Wall time is primary. CPU time is supplementary and may be quantized. Use medians, keep outliers, and retain all raw data. Distinguish standalone model speed from performance of an entire CPU emulator.

Since these timings preceded user approval to begin, they were retained only as low-confidence reference values. A formal decision and completion of 1165/1166 required a rerun after giving the user a chance to close other applications and confirm readiness. See the [record](../measurements/2026-11-20-chip8-os-acceptance.json) and [measurement and listening review](../reviews/1165-1166-review-response.md). The final review found no High or Medium code issues. Mac 1167 remained open.
