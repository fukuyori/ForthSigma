# Forth model of the C64 SID (1136, 1141/1142)

English · [日本語](SID_FORTH.ja.md) · [Index](README.md)

2026-11-21. The models and supporting tables moved to `include/`. Demo words such as `*-DEMO-SETUP` moved to separate `examples/<name>-demo.fs` files (1185). Each `*-play.fs` loads its demo file. Model paths under `examples/` below predate the move.

## Linux listening acceptance 1158 completed (2026-11-20)

Lemon checked the Linux build on WSL through pacat and WSLg PulseAudio RDPSink. The three-voice demo played for about 4 seconds and stopped. Physical Ctrl+C also stopped playback, followed by about 4 seconds of replay. Recorded CATCH=-28/handle=0, REPLAY-OK handle=0, code 0 and 0 underruns. Completed 1158 and parent 1136. [Environment and full results](../measurements/2026-11-20-linux-audio-listening.json). Native Linux ALSA and SID hardware/ROM compatibility were outside this test. References below to pending Linux checks reflect earlier stages.

## Windows listening acceptance 1157 completed (2026-11-20)

On Windows 11 Pro 10.0.26300 with default waveOut output, Lemon checked about 4 seconds of the SI-DEMO-SETUP three-voice demo and the subsequent stop. Physical Ctrl+C in foreground PowerShell stopped continuous playback with CATCH=-28/handle=0. Replay lasted about 4 seconds with REPLAY-OK handle=0. All processes returned code 0 with 0 underruns per run. [Source, commands and listening log](../measurements/2026-11-20-nes-sid-windows-listening.json). Completed 1157. Linux 1158 remained open. References below to pending Windows checks predate acceptance. 6581/8580 hardware and ROM compatibility were outside scope.

Task status (updated 2026-11-20). Mac acceptance 1143 passed and parent 1136 also closed. See Mac hardware acceptance below. Earlier status and progress figures remain as historical records.

2026-11-20, baseline main 8eff166. Added an independently written deterministic three-voice register model and a sample-domain integer filter approximation. It omits 6581/8580 analog characteristics and ROM compatibility. Existing C64-SOUND and builtins are unchanged. Execution results and measurements follow.

## References and scope

Consulted a [copy of the MOS6581 data sheet](https://myoldcomputer.nl/Files/mos_6581_sid.pdf) on 2026-11-20. Verified register layout, FREQ/2^24, 12-bit PW, waveforms, GATE/TEST/SYNC/RING, nominal ADSR times and filter routing. The data sheet leaves internal counters and unit variation unspecified.

| Evidence | Treatment in this model |
| --- | --- |
| Data sheet registers and frequency formula | 24-bit phase, 16-bit frequency, 12-bit width, 3 voices and a shared filter path |
| [Asger Alstrup Nielsen's 1995 measurement report](https://groups.google.com/g/comp.sys.cbm/c/8c3qOxM6e_8) | Adopt rising bit19 based on reported noise updates every 32 clocks at FREQ=$8000. Left-shifting 23-bit register, feedback 22 XOR 17, output bits 22,20,16,13,11,7,4,2, seed 7FFFF8 |
| [SID technical article published by its author](https://github.com/ImreOlajos/SID-Article/blob/main/SID-Article.md) | Adopt ADSR periods 9,32,63,95,149,220,267,313,392,977,1954,3126,3907,11720,19532,31251 and exponential division as model conventions without manufacturer guarantees |
| [Oxyron register documentation](https://www.oxyron.de/html/registers_sid.html) | Lists different noise output bits 20,18,14,11,9,5,2,0. We chose the direct measurements reported in 1995 and record the discrepancy here |
| Model-specific conventions | Integer PAL 985248 Hz, 48 kHz point samples, single waveforms, sync order, pulse polarity, immediate TEST and filter formulas below. These are design choices independent of hardware measurements |

No GPL source from other emulators, music or ROMs were imported. Mathematical facts from third-party references are distinct from the original implementation. Existing MML sound_c64.zig behavior remains unchanged.

## Public library words

Load from repository root. Loading alone produces no sound. Uses 64-bit cells.

| Word | Contract |
| --- | --- |
| SI-RESET ( -- ) | Initialize time, phase, ADSR, filter, schedule and statistics. Set LFSR to 7FFFF8 |
| SI-WRITE ( value address cycle -- ) | Write byte 0..255 to D400..D418 at a specified time. Past times give -24. Process scheduled writes at the same time first |
| SI-EVENT! ( value address cycle -- ) | Schedule in time order, insertion order for ties. Capacity 1024 pending, full -528. Reclaim consumed space |
| SI-TO ( cycle -- ) / SI-RUN ( clocks -- ) | Advance to absolute time/by relative clocks. Negative deltas, backward time and signed 64-bit time addition overflow give -24 |
| SI-READ ( address cycle -- byte ) | D41B OSC3 gives the top 8 waveform bits and D41C ENV3 gives ADSR. POT/write-only reads give -21, out of range -24 |
| SI-SAMPLE ( -- s16 ) | Mix current voices and advance the filter by 1 sample. This changes state |
| SI-RENDER ( address frames -- ) | Generate 48 kHz mono signed 16-bit little-endian PCM with fractional clock carry. Negative frames give -24. Caller supplies output storage |
| SI-DEMO-SETUP ( -- ) | Original 3-voice setup without existing music |
| SI-STREAM ( blocks audible -- ) | Available only after loading sid-play.fs. Send 512-frame PCM blocks. FALSE zeroes output after synthesis. TRUE sends generated audio |

Validate input values, addresses, combined waveforms, time and schedule capacity/order before changing state or time. Writes at D419 and above give -24. Reject multiple waveforms ($51/$61 etc.) with -21 on submission. No waveform gives 0. Omit bus behavior for read-only registers. Time overflow during rendering does not roll back generated samples or state.

```powershell
sigma tests/audio/sid-play.fs -e "SI-DEMO-SETUP 16 FALSE SI-STREAM BYE"
python scripts/sid-filter-coeffs.py --check
python tests/scripts/verify-sid.py zig-out/bin/sigma --benchmark
```

SI-TO/RUN/READ advance only clock state, leaving the filter unchanged. Use SI-RENDER for intervals requiring continuous audio. SI-SLOW TRUE selects the single-clock version. FALSE (default) batches until the next ADSR/noise/MSB boundary. As the versions share helpers, check them separately against an independent single-clock Python implementation and hand-calculated boundaries.

## Single-clock order and waveforms

Apply writes at time N after advancing through N and before N+1. Increment all phases and detect pre-sync MSB/bit19 rising edges. Update LFSR on rising bit19, then reset SYNC destinations to phase 0 on the preceding voice's rising MSB (1←3, 2←1, 3←2). Determine all edges from the same pre-sync state. SYNC preserves noise updates on the same clock. Then advance ADSR and calculate waveforms and RING XOR from post-sync phases.

TEST immediately restores phase 0 and the seed. Clearing TEST also sets the seed. Omit hardware noise changes taking thousands of clocks under TEST and rising-edge delays. Pulse gives 4095 for PW=0 and 0 for PW=4095. Otherwise it gives 4095 when the high 12 phase bits are >=PW. This reverses the design review proposal of high for phase<PW. The model fixes comparator polarity by convention. The nominal duty formula alone cannot establish hardware polarity. Under TEST only pulse gives 4095. Triangle/saw/noise return 0, including noise regardless of seed.

GATE preserves the 15-bit ADSR rate counter. A counter past the new period waits for wrap. Exponential division is stateful, switching to 1/2/4/8/16/30/1 when passing 255/93/54/26/14/6/0 respectively. Switching from attack at 150 to release retains divisor 2. Raising sustain above the current level causes no jump. Hardware internal pipelines and same-clock write contention are omitted.

## Custom filter and integer arithmetic

Advance a Q16 state-variable approximation twice per sample with identical input. Use alpha[FC]=floor(2*sin(pi*(30+5.8*FC)/96000)*65536) and damping=floor((1414-80*res)*65536/1000). Generate the FC 0..2047 table using an original 70-digit Decimal script. Check every entry independently with Python double-precision sin. Loading works without the float word set.

Each substep computes hp=input*65536-lp-floor(damping*bp/65536), bp=clamp(bp+floor(alpha*hp/65536)), lp=clamp(lp+floor(alpha*bp/65536)). Limit Q16 bp/lp to ±8589934592 and increment SI-FILTER-LIMITS. Sum selected LP/BP/HP then apply floor(/65536). Check signed floor division on this runtime. Coefficients are independent of 6581/8580 measurements.

Normalize voices using floor((wave12-2048)*envelope/255). Per-voice D417 bits route to the filter. EXT input is 0. Routed output is 0 for mode=0. 3OFF mutes only direct voice 3, preserving the filter path. Limit floor((direct+filtered)*VOL/3) to s16 after mixing and increment SI-CLIPS. Omit D418 voltage offsets/digital playback, capacitor decay with no waveform selected, combined waveform coupling, noise lockup, bus decay, OSC/ENV read pipelines, sync suppression and band limiting. Listening later completed on 3 operating systems (1143, 1157, 1158). NTSC, hardware variation and ROM compatibility were outside scope and untested.

## Verification and measurements

Execution results, workloads and decisions follow. Existing PCM Mac 1130 was complete. Mac execution of this SID example was pending then (update: passed in [1143](#mac-hardware-acceptance-1143)). Automated Windows tests send zero PCM after synthesis and do not test listening.

## Results and decision (2026-11-20)

Each of 6 configurations on Windows GNU and WSL Linux musl, standard, without debug/graphics/extension and additionally without float, passed 12 groups. These 12 groups include 48 points across all 16 attack periods, 14 phase/ADSR boundary points, hand-calculated noise/pulse/ring/routing and positive/negative filter values, all 2048 coefficients and 64 impulses, 27 invalid inputs, time order/capacity reclamation and continuous 8 kHz writes over 8192 frames. Fixed 3-voice 2048-frame PCM SHA256 was ad597ded6f6f2c5e26d3e167ed23be3881aa25b55fef9148a3c0e842553990c7. Every byte matched across reference, batched, split rendering and Python. This is a model baseline independent of hardware.

Use 5 workloads of 32768 frames (about 0.683 seconds, 672595 clocks). Normal uses 3 voices and 128 timed writes. Reference uses the same workload one clock at a time. Heavy mixed conditions use 3 voices at FREQ=FFFF/7FFF/5555, SYNC disabled for the noise voice, AD=0/SR=F0, PW=2048, SYNC/RING/noise, FC2047/res15/LP+BP+HP/VOL15 and 128 GATE changes. A separate case uses FREQ=FFFF/SYNC/noise on all 3 voices. Mixed and 8 kHz tests count occurrences of high RING source MSB and both high and low pulse levels. This phase check includes volume 0 intervals and cannot establish audibility. SYNC mainly affects the second voice. Compare all PCM and final ADSR/filter state against Forth for all 5 workloads. The 8 kHz case holds sustain 255, replenishing 5461 frequency writes during rendering and timing enqueue and schedule reclamation. Scheduling future GATE events first would break time order, so only streaming writes occur after cycle 0 in the 8 kHz case.

For each workload, generate all 32768 frames separately in Forth, compare every byte to Python, then time 7 fresh processes. Each process warms up with the same workload, resets and sets up cycle 0 and the initial schedule before measuring NTIME and CPUTIME (user+system). Compare each final buffer sum, clock and clipping count against Python. A separate section covers silent PCM with full startup time, distinct from synthesis timing.

| Workload | Windows real-time factor | Linux real-time factor | clipping/frame |
| --- | --- | --- | --- |
| Normal batched | 2.525 | 2.878 | 0/32768 |
| Normal 1-clock | 0.690 | 0.813 | 0/32768 |
| Maximum filter/sync/mixed | 1.031 | 1.173 | 2594/32768 |
| Maximum filter/3 noise voices | 1.131 | 1.291 | 8525/32768 |
| Sustained level/8 kHz writes | 1.052 | 1.183 | 5737/32768 |

Factor is audio duration divided by median wall time. The heaviest case had little headroom on Windows and provides no evidence of capacity for a full C64. The synthetic maximum cutoff/resonance setting with all modes/VOL15 clips frequently and cannot guarantee output quality. Filter state limits triggered 0 times across all 5 workloads. Saved all 7 raw wall/CPU times, final ADSR/filter state, commands and SHA for full output comparison, source text and LF fingerprints in [measurement JSON](../measurements/2026-11-20-sid.json). Windows/Linux ran sequentially on the same AMD Ryzen 7 7700 host with other applications running and clocks unrestricted.

Keep the standalone prototype as defined here in Forth without adding builtins. Heavy conditions leave little headroom. Avoid extrapolating to the full C64 with CPU/VIC/bus/devices. Faithful hardware filtering requires separate modeling and measurement. Final decision 1140 across machines remains separate.

Core Zig source was unchanged. Reused ReleaseFast/cpu=baseline/strip=true executables after matching every PCM 1128 source fingerprint. Standard executable size growth was 0. Standard Windows HERE grew 41688 bytes (122880 before load, 164568 after), measuring logical dictionary space separately from RSS. Major fixed tables hold 2048 coefficient cells and 3072 schedule cells. Pure synthesis also ran on Windows/Linux with audio/graphics/extension=false, reaching 10509 clocks and stack depth 0 after 512 frames.

Standard Windows had AUDIO?=-1. WSL Linux used a silent consumer with AUDIO?=0, bypassing Linux hardware. Automated PCM tests zeroed 8192 synthesized frames for open/write/wait/drain/close and released the handle even on time overflow. Listening, running SID on Mac and hardware/ROM comparisons were pending then (update: Mac execution and listening passed in 1143, Windows/Linux listening in 1157/1158. Hardware/ROM agreement is outside scope). These checks remain separate from existing PCM Mac 1130. Other machines and target comparisons under parent 999 continue.

Saved [design, implementation, supplementary and final reviews and decisions](../reviews/1136-review-response.md). Resolved 3 implementation Medium findings and supplementary N1. Final Claude review had no High/Medium findings. Reviews were read-only. Roku ran the tests recorded here.

## Mac hardware acceptance (1143)

2026-11-20, main `1f1a67c`, macOS 27.2.1 / Apple M5 / Zig 0.17.1. Zig source was unchanged since 9d1c528, so we reused ReleaseFast / cpu=baseline / strip=true executables from 1130 (full, without debug/graphics/extension, without audio/graphics/extension). Working files in `.work/1144-mac/` and `.work/1143-mac/` are outside Git. A new build without float (float/debug/graphics/extension=false, audio=true) used the same settings.

| Target | Result |
| --- | --- |
| verify-sid.py --benchmark (full, without debug etc., without float) | 12 groups passed each, all results matched Windows. Fixed 3-voice 2048-frame PCM ad597ded…990c7, 2048 coefficients 09a84573… |
| Without audio/graphics/extension | `10509 0`, status 0 |
| Logical dictionary space | 122880→164568, difference 41688 bytes |
| Silent PCM submission | 8192 frames, AUDIO?=-1, clipping 0, whole process about 0.284 seconds |
| Executable size | Full 1,990,632, without debug etc. 1,497,752, without float 1,046,648 bytes |

Synthesis workloads (32768 frames, median of 7 processes each, audio duration divided by wall time)

| Configuration | Normal batched | 1 clock | Maximum filter/sync/mixed | 3 noise voices | 8 kHz writes |
| --- | --- | --- | --- | --- | --- |
| Full | 3.58× | 1.02× | 1.43× | 1.63× | 1.46× |
| Without debug etc. | 3.19× | 0.86× | 1.31× | 1.41× | 1.34× |
| Without float | 3.20× | 0.84× | 1.32× | 1.42× | 1.33× |

Clipping counts (0/2594/8525/5737) and 0 filter limits matched Windows/Linux. The conclusion of limited headroom under heavy conditions still holds.

Lemon listened in Ghostty (`.work/1144-mac/sid.fs`). The three-voice demo lasted about 4 seconds. Ctrl+C during continuous playback gave `CATCH= -28 handle=0`, followed by replay, `ACCEPT` input and status 0. There were 0 underruns, fd13 unchanged, threads 8→7. No audible discrepancy was reported alongside the screen output.

PS-SEND alternates PCM-WAIT and synthesis. On Mac, synthesis took 1.02 seconds of 3.18 seconds over 300 blocks. Ctrl+C during a wait is caught as `-28` and releases the handle. During synthesis the OS terminates computation without checkpoints under the [existing rules](../manual/USER_MANUAL.md) (20 randomly timed SIGINTs gave 13 cases of -28 and 7 signal exits). This follows current interrupt rules and is expected behavior for the example. In the full build (including extension and debug), wrapping synthesis in EXEC-LIMITED (budget 0) also catches Ctrl+C during synthesis as -28. As documented for execution control, wrapped calculations run about 2.8× slower. Estimates put the SID demo at about 1.3× real time on Mac and below real time at about 0.9× on Windows. We therefore omitted the wrapper from the example (prototyped 2026-11-20 and reverted after 20 of 20 full-build trials returned -28).

Windows/Linux listening to generated waveforms was pending then (later completed in 1157 for Windows and 1158 for Linux). 6581/8580 hardware and ROM compatibility remain outside scope.
