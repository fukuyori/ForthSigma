# Forth prototype of NES DMC and five voices (1135)

English · [日本語](NES_DMC_FORTH.ja.md) · [Index](README.md)

2026-11-21. The models and supporting tables moved to `include/`. Demo words such as `*-DEMO-SETUP` moved to separate `examples/<name>-demo.fs` files (1185). Each `*-play.fs` loads its demo file. Model paths under `examples/` below predate the move.

## Linux listening acceptance 1151 completed (2026-11-20)

Lemon listened to the Linux build on WSL through pacat and WSLg PulseAudio RDPSink, checking the four-voice demo for about 3 seconds, the 17-byte DMC buzzer alone, and the four voices with DMC. A physical Ctrl+C stopped playback and replay lasted about 3 seconds. Results were CATCH=-28/handle=0, REPLAY-OK handle=0, code 0, and 0 underruns. Completed 1151 and parent 1132. [Environment and full results](../measurements/2026-11-20-linux-audio-listening.json). This did not test native Linux ALSA or NES hardware/ROM compatibility. References below to pending Linux checks reflect earlier stages.

## Windows listening acceptance 1150 completed (2026-11-20)

On Windows 11 Pro 10.0.26300 with default waveOut output, Lemon listened in turn to the four-voice demo for about 3 seconds, the DMC buzzer alone for about 3 seconds, and four voices plus DMC for about 3 seconds. An original 17-byte loop (FF×8, 00×9), rate 15, DAC 0 made DMC distinguishable both alone and over four voices. Pressing Ctrl+C in foreground PowerShell stopped continuous playback with CATCH=-28/handle=0. Replay lasted about 3 seconds with REPLAY-OK handle=0. All processes returned code 0 with 0 underruns per run. The Python parent stayed alive through the interrupt and saved results. [Full source, commands and listening log](../measurements/2026-11-20-nes-sid-windows-listening.json). Completed 1150. Linux 1151 remained open. References below to pending Windows checks predate acceptance. Hardware DMA/ROM compatibility was outside scope.

Task status (updated 2026-11-20). Mac acceptance 1144 passed. Parent 1132 remained open because Windows/Linux listening tasks 1150/1151 were added as children. See Mac hardware acceptance below. Earlier status and progress figures remain as historical records.

2026-11-20, baseline main 816129a. Added DMC to the [NTSC four-voice work in 1134](NES_APU_FORTH.md). Completed modeling, measurements and adoption decisions for 1135 and NES 1132. Overall task 999 remained open at auto 28%. These changes were uncommitted. Builtins and existing NES-SOUND remain unchanged. Prior comparisons 1139, final decision 1140 and SID 1136/Paula 1137/ST 1138 remain separate tasks.

## References and scope

Checked the indexed text of NESdev [APU DMC](https://www.nesdev.org/wiki/APU_DMC), [memory reads and output](https://www.nesdev.org/wiki/DMC), [status](https://www.nesdev.org/wiki/APU_Status) and [mixer](https://www.nesdev.org/wiki/APU_Mixer) on 2026-11-20. These are unofficial references. No other emulator source or commercial ROMs were used.

Covers DMC control/status at 4010..4013 and 4015, memory reader, 1-byte buffer, 8-bit LSB-first output, DAC, loop/IRQ and mixing with the existing four voices. Excludes CPU/PPU, DMA CPU stalls and bus contention, mapper/open bus, power-on phase, unstable behavior when 4011 and timer writes coincide, PAL, analog filters and band limiting. No claim of ROM compatibility or exact hardware DMA timing.

## DMC contract

- Rates in CPU clocks are 428,380,340,320,286,254,226,214,190,160,142,128,106,84,72,54. Index 13 uses 84, superseding the old 85. The divider is rate/2−1 because clocks occur at even CPU times.
- Reset sets DAC=0, timer=0, period=213, bits=8, silent=1 and reader/buffer/shift/IRQ to 0. Timer and bits advance even when disabled or silent.
- At the start of each clock, fetch 1 byte if the buffer is empty and the remaining byte count is nonzero. The prototype omits hardware DMA waits and applies the reader fetch on the next CPU clock, before output on that clock. The fast version also splits at this boundary.
- Start address is C000+64×4012 and byte length is 16×4013+1. Reads wrap from FFFF to 8000. The last fetch restarts the reader if looping, otherwise it asserts DMC IRQ if enabled. This occurs separately from output of the final bit.
- On an output clock, unless silent, adjust by ±2 according to the low bit of shift. Leave the value unchanged if it would exceed 0..127 (126+2 stays 126, 1−2 stays 1). Always advance shift and bits. Transfer the buffer to shift at each 8-bit boundary or enter silence if empty.
- Writing 4015 clears DMC IRQ. With bit4=0, set the remaining reader byte count to 0. With bit4=1 and 0 bytes left, restart from the configured start and length. Preserve buffered bits, shift bits and DAC.
- Clearing IRQ enable to 0 in 4010 clears DMC IRQ. Changing rate updates period without resetting the current timer. 4011 ignores bit7. DAC output reaches the mixer regardless of reader enable.

## Memory and word changes

Map 32768 dedicated bytes to emulated CPU addresses 8000..FFFF. Zero them only at module load. NA-RESET preserves them. No bank switching or host callbacks.

`NA-MEM! ( byte address -- )` validates byte 0..255 and the address range before writing immediately at the current NA-CYCLE. Invalid values return -24 without changing time, state or memory. Writes bypass the schedule and cannot specify a future time. Advance time first with NA-TO/NA-RENDER to write at the resulting current time. Already fetched buffers remain unchanged.

Existing NA-WRITE/NA-EVENT! now accept 4010..4013 and 4015 bit4, removing the previous -21 rejection. Other prechecks, same-time ordering, capacity for 1024 pending events and space reclamation remain unchanged.

| Word | Behavior in 1135 |
| --- | --- |
| NA-STATUS ( cycle -- status ) | bit4 indicates remaining reader bytes and bit7 indicates DMC IRQ. Clears only frame IRQ, preserving DMC IRQ. Omits open bus bit5 |
| NA-IRQ? ( -- flag ) | True if frame IRQ or DMC IRQ is asserted. Clears neither |
| NA-RESET ( -- ) | Initializes APU and schedule, preserving dedicated sample memory |
| NA-SAMPLE ( -- s16 ) | Mixes 5 voices using nonlinear DAC tables. Includes the DAC value even with DMC disabled |

## Mixing and arithmetic

Use 31 pulse entries and 32768 triangle/noise/DMC entries with index=(triangle×16+noise)×128+DMC. Evaluate the approximate DAC formula from the references using rational arithmetic. Sum floor(level×32767) computed separately for pulse and TND. Double-width UM*/UM/MOD operations prevent signed 64-bit overflow in large intermediate products. Cap the result at 32767. The table occupies 256 KiB of logical memory and the sample map 32 KiB. These values are calculated without analog circuit measurements.

With DMC=0 the values match the four-voice table in 1134. Preserved earlier measurements and fingerprints and added the old source needed for reproduction to source_snapshots_lf in [1134 JSON](../measurements/2026-11-20-nes-apu.json). The new five-voice values do not overwrite earlier results.

## Verification and measurements

Rerun existing four-voice tests from [verify-nes-apu.py](../../tests/scripts/verify-nes-apu.py) with DMC state and add tests in [verify-nes-dmc.py](../../tests/scripts/verify-nes-dmc.py). The independent implementation is a per-CPU-clock Python model. Both Forth versions share helpers. Python uses the same references and state layout, so shared interpretation errors remain possible. Hand calculations for output, IRQ and boundaries and arbitrary-precision calculations for all LUT entries supplement these tests. Hardware/ROM tests are separate.

```powershell
python tests/scripts/verify-nes-dmc.py zig-out/bin/sigma --benchmark
```

Original sample bytes follow byte[i]=(37i+11)&255. No commercial ROMs or third-party audio are used. Automated PCM tests pass 0 after synthesizing 5 voices. Listening to the generated waveform, hardware DMA and running the new example on Mac were pending at this point (Windows/Linux listening completed in 1150/1151. Hardware DMA is outside scope). Existing PCM infrastructure task Mac 1130 was complete. (Update: Mac execution and listening passed in [1144](#mac-hardware-acceptance-1144).)

### Measurement comparability

Whole-process silent PCM timing includes initialization of the 32768-entry mixer table and generation of a 32 KiB DATA pattern. Avoid direct comparisons with the 256-entry table in 1134. Synthesis-only timing excludes initialization, warm-up, reset, sample data generation and cycle 0 setup. Only fast_dac_8khz includes enqueue and space reclamation during playback. The results record whether reduced builds loaded the tables successfully.

## Results

All 4 configurations, standard and debug/graphics/extension-excluded builds on Windows GNU and Linux musl (WSL), passed 12 APU regression groups and 8 additional DMC groups. Pinned the four-voice PCM SHA256 to c63131af…d94755 to prevent simultaneous changes to Forth and Python from redefining the baseline. Coverage includes all generated bytes, 80 boundary points across all 16 rates, 36 loop/stop/restart/IRQ/DAC/wrap boundaries and hand calculations for timer preservation on rate change, wrap and re-enabling.

Continuous 8 kHz DAC submissions beyond 1024 scheduled events verified space reclamation and every byte of 8192 frames. Invalid memory writes left all 32768 bytes and 74 state values unchanged. All 32799 LUT entries matched Python arbitrary-precision integer calculations. Pulse peaked at 8469, TND at 24297 and the sum at 32766. The final 32767 cap has no effect for current valid inputs.

The pure five-voice synthesis example also ran on Windows/Linux without audio/graphics/extension. Builds without debug/graphics/extension loaded the 256 KiB table and 32 KiB sample map successfully. Core source was unchanged. After matching source fingerprints, we reused the ReleaseFast/cpu=baseline/strip=true executables from PCM 1129.

Saved [full results, commands, fingerprints and raw data](../measurements/2026-11-20-nes-dmc.json). Results for all 4 earlier 1134 configurations matched the objects in the original .work/1132 JSON. Saved source text reproduced the original LF SHA256.

## Size and synthesis workload

The core executable stays unchanged. On standard Windows, HERE differences before and after loading just the module were 27768 bytes for four voices and 320880 bytes for five voices, an increase of 293112 bytes in logical dictionary space. This excludes process RSS and reserved memory measurements. Most growth comes from the 256 KiB TND table and 32 KiB sample map.

Each workload used 32768 frames (about 0.683 seconds, 1,221,690 CPU clocks) and 7 fresh processes. Each process warmed up with the same workload and completed RESET and cycle 0 setup before measurement. Includes four voices plus DMC state, memory reader and loop/IRQ, and 128 timed writes. Maximum rates use noise index 0 and DMC rate 15. A separate fast_dac_8khz test submitted 5461 direct DAC writes in batches during rendering and timed enqueue and space reclamation too.

Checked NTIME wall time, CPUTIME CPU time, final buffer byte sum, final cycle and stack depth 0. A separate byte-for-byte test covers ordering differences missed by the sum. Forward time jumps may escape detection. Windows CPU time has coarser resolution than wall time. Host was an AMD Ryzen 7 7700 (8 cores/16 threads) with other applications running and CPU frequency unrestricted.

| OS | Workload/implementation | Median ns/frame | Median ns/CPU clock | Real-time factor |
| --- | --- | --- | --- | --- |
| windows | fast | 2398.04 | 64.31 | 8.69× |
| windows | reference | 20260.49 | 543.37 | 1.03× |
| windows | fast_max_noise_dmc | 3376.32 | 90.55 | 6.17× |
| windows | fast_dac_8khz | 3045.18 | 81.67 | 6.84× |
| linux | fast | 2062.53 | 55.32 | 10.10× |
| linux | reference | 17635.65 | 472.97 | 1.18× |
| linux | fast_max_noise_dmc | 3029.41 | 81.25 | 6.88× |
| linux | fast_dac_8khz | 2656.19 | 71.24 | 7.84× |

Keep the batched implementation of this five-voice NTSC APU model in Forth. Both Windows and Linux exceeded real time on the measured workloads including maximum noise/DMC rates and 8 kHz direct DAC. This scope provides no reason to add a new sound source to the core. Keep the single-clock version with shared helpers for verification.

These results exclude full NES performance factors such as CPU/PPU, DMA stalls, analog filtering and device latency. Decisions for SID/Paula/ST and other machines require separate evidence.

## Silent PCM submission results

One run each, passing 0 after synthesizing 8192 frames of 5 voices. Whole-process time includes initialization, sample map generation, open/write/wait/drain/close and exit. It cannot be compared directly with earlier four-voice whole-process timing or used as device playback completion time.

| Target | Whole process, seconds | frames | AUDIO? |
| --- | --- | --- | --- |
| windows | 0.320 | 8192 | -1 |
| linux | 0.836 | 8192 | 0 |
| windows-no-debug | 0.311 | 8192 | -1 |
| linux-no-debug | 0.815 | 8192 | 0 |

Linux AUDIO?=0 consumed silence without testing an actual audio device. Listening to generated waveforms and running this example on Mac were pending at this stage. (Update: Mac passed in 1144 and Windows/Linux listening in 1150/1151.)

## Reviews

Separate files contain the [original design review](../reviews/1135-design-claude-review.md), [original implementation review](../reviews/1135-implementation-claude-review.md), [original final review](../reviews/1135-final-claude-review.md) and [assessment and decisions](../reviews/1135-review-response.md). Claude performed a read-only review without running tests. The final review had no High/Medium findings. Improvements covered the pinned four-voice hash, hand calculations for timer retention on rate changes, dependencies for final decisions across targets and measurement conditions.

## Mac hardware acceptance (1144)

2026-11-20, main `1f1a67c`, macOS 27.2.1 / Apple M5 / Zig 0.17.1. Zig source was unchanged since 9d1c528, so we reused ReleaseFast / cpu=baseline / strip=true executables from 1130 (full, without debug/graphics/extension, without audio/graphics/extension). Working files in `.work/1144-mac/` and `.work/1143-mac/` are outside Git.

| Target | Result |
| --- | --- |
| verify-nes-apu.py (full and reduced without debug etc.) | 12 groups passed each. Four-voice fixed PCM SHA256 c63131af…d94755 matched Windows/Linux |
| verify-nes-dmc.py --benchmark (same 2 configurations) | 8 groups passed each. All SHA256 values and boundaries matched Windows (5 voices, 2048 frames 57913656…, 32799 LUT entries 56ac605a…, pulse maximum 8469, TND maximum 24297) |
| Without audio/graphics/extension | `1000 23039 0`, status 0 (same as Windows/Linux) |
| Logical dictionary space | Before load 122880 → after 443760, difference 320880 bytes (same for full and without debug) |
| Silent PCM submission | 8192 frames, AUDIO?=-1, whole process about 0.287 seconds |

Synthesis workload (32768 frames, median of 7 processes each, Apple M5, other applications running)

| Configuration | fast | reference | Fastest noise+DMC | 8 kHz DAC |
| --- | --- | --- | --- | --- |
| Full | 12.99× (1604 ns/frame) | 1.53× | 9.17× | 10.03× |
| Without debug etc. | 10.13× | 1.31× | 7.04× | 7.97× |

Lemon listened in Ghostty (`.work/1144-mac/nes.fs`). The four-voice demo ran about 3 seconds and the five-voice version with DMC about 3 seconds. Ctrl+C during continuous playback produced `CATCH= -28 handle=0`, followed by replay and status 0. Each run had 0 underruns. Counts showed no growth, from fd13/thread8 after audio startup to fd13/thread7 before exit.

The five voices using test DMC data (65-byte loop of (37i+11)&255) sounded identical to four voices. Calculating the difference showed DMC concentrated around 64 Hz and its harmonics. AC RMS was 1162 versus 3542 for 1 second of four voices, with a mean (DC) shift from 9216 to 18047. The difference was hard to hear on built-in MacBook speakers. We therefore made a DMC-only tone in `.work/1144-mac/dmc-tone.fs` with a 17-byte loop (FF×8, 00×9), rate 15, starting DAC 0. After checking waveform zero crossings at 243.5 Hz and min 8074/max 22248, listening distinguished the DMC buzzer alone, four voices alone and four voices plus buzzer.

PS-SEND alternates PCM-WAIT and synthesis. On Mac, synthesis took 1.02 seconds of 3.18 seconds over 300 blocks. Ctrl+C during a wait is caught as `-28` and releases the handle. During synthesis the OS terminates computation without checkpoints under the [existing rules](../manual/USER_MANUAL.md) (20 randomly timed SIGINTs gave 13 cases of -28 and 7 signal exits). This follows current interrupt rules and is expected behavior for the example. In the full build (including extension and debug), wrapping synthesis in EXEC-LIMITED (budget 0) also catches Ctrl+C during synthesis as -28. As documented for execution control, wrapped calculations run about 2.8× slower. Estimates put the SID demo at about 1.3× real time on Mac and below real time at about 0.9× on Windows. We therefore omitted the wrapper from the example (prototyped 2026-11-20 and reverted after 20 of 20 full-build trials returned -28).

Windows/Linux listening to generated waveforms was pending then (later completed in 1150 for Windows and 1151 for Linux). Hardware DMA and ROM compatibility remain outside scope.
