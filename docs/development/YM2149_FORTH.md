# Atari ST YM2149 support audit and Forth model (1138)

English · [日本語](YM2149_FORTH.ja.md) · [Index](README.md)

2026-11-21. The models and supporting tables moved to `include/`. Demo words such as `*-DEMO-SETUP` moved to separate `examples/<name>-demo.fs` files (1185). Each `*-play.fs` loads its demo file. Model paths under `examples/` below predate the move.

2026-11-21. Word names and interfaces were standardized (1187). All models provide `*-RESET ( -- )`, `*-WRITE`, `*-EVENT! ( value target tick -- )`, `*-READ ( target tick -- value )`, `*-RUN ( clocks -- )`, and `*-RENDER ( addr frames -- )`. The common word checks are in `tests/scripts/verify-model-common-words.py`.

## Mac hardware acceptance 1154 (2026-11-20)

Main `53ebe81`, macOS 27.2.1 / Apple M5 / Zig 0.17.1. Rebuilt 4 ReleaseFast / cpu=baseline / strip=true configurations from source including the fixed volume 0 correction (full, without debug/graphics/extension, without float/debug/graphics/extension, without audio/graphics/extension). Working files in `.work/1154-mac/` are outside Git.

| Target | Result |
| --- | --- |
| native | `zig build test` passed. Core 1126 passed, 10 skipped. Host 152 passed, 21 skipped. Failures 0. `fixed zero volume mutes every PSG channel without muting envelope level one` passed |
| ym2149-levels.py --check | Reproduced 32 entries |
| verify-ym2149.py --benchmark (full, without debug etc., without float) | 11 groups passed each. All results matched Windows |
| verify-ym2149-stream.py (same 3 configurations) | 12 checks passed each, matching Windows |
| Without audio/graphics/extension | 512-frame PCM SHA256 141e367c… matched Windows. Chip time 21333 |
| Logical dictionary space | 122880→148032, difference 25152 bytes |
| Silent PCM submission | 8192 frames, AUDIO?=-1, whole process about 0.30 seconds |
| Executable size | Full 1,990,632, without debug etc. 1,497,752, without float 1,046,648, without audio 1,513,160 bytes |

Real-time factors (32768 frames, median of 7 processes each)

| Configuration | fast | reference | period1 | staggered | 8kHz volume | 8kHz bus/I/O |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Full | 14.27 | 8.05 | 4.87 | 5.93 | 13.23 | 12.70 |
| Without debug etc. | 11.62 | 6.80 | 3.77 | 4.69 | 11.58 | 10.44 |
| Without float | 12.25 | 6.74 | 4.07 | 5.06 | 12.12 | 10.94 |

Lemon listened in Ghostty (`.work/1154-mac/ym.fs`, same setup as Windows 1161). The three-voice/noise/envelope demo for about 3 seconds, noise alone (R7=55, volumes 12,0,0) for about 1.5 seconds and a tone with cyclic volume changes from the envelope (R7=62, volume 16, period 3906, shape 14) for about 3 seconds all sounded as described. Ctrl+C during continuous playback gave `CATCH= -28 handle=0`, followed by about 3 seconds of replay and `ACCEPT` input. Each run had 0 underruns, fd13 unchanged, threads 8→7. Completed 1154 and parent 1138. Atari hardware compatibility was outside scope.

## Linux listening acceptance 1162 completed (2026-11-20)

Lemon checked the Linux build on WSL through pacat and WSLg PulseAudio RDPSink. The three-voice/noise/envelope demo lasted about 3 seconds, noise alone about 1.5 seconds and envelope volume changes about 3 seconds. Physical Ctrl+C stopped playback and replay lasted about 3 seconds. Recorded CATCH=-28/handle=0, REPLAY-OK handle=0, code 0 and 0 underruns. Completed 1162. Mac 1154 remained todo, parent 1138 todo at auto 80%. [Environment and full results](../measurements/2026-11-20-linux-audio-listening.json). Native Linux ALSA and Atari hardware compatibility were outside this test. References below to pending Linux checks reflect earlier stages.

## Windows listening acceptance 1161 completed (2026-11-20)

On Windows 11 Pro 10.0.26300 with default waveOut output, Lemon checked about 3 seconds of the YM-DEMO-SETUP three-voice/noise/envelope demo and the subsequent stop. Additional listening verified noise alone for about 1.5 seconds at R7=55/volumes 12,0,0, then a tone with cyclic volume changes for about 3 seconds at R7=62/volumes 16,0,0 and envelope period 3906/shape 14. Physical Ctrl+C stopped continuous playback with CATCH=-28/handle=0. Replay lasted about 3 seconds with REPLAY-OK handle=0. All processes returned code 0 with 0 recorded underruns. [Commands, source and listening log](../measurements/2026-11-20-paula-ym-windows-listening.json). Completed 1161. Linux 1162 and Mac 1154 remained open. Pending Windows checks and earlier progress figures below are historical. Atari hardware compatibility was outside scope.

## Listening tasks by OS (added 2026-11-20)

Added Windows listening 1161 and Linux listening 1162 directly under 1138. Both depend on 1153 and remained open at 0%. Use TRUE in tests/audio/ym2149-play.fs to listen to 3 voices, noise and envelope. Record stop and replay after physical Ctrl+C, handle release, OS/version/output device and results. Distinguish listening from silent automation and Atari hardware compatibility. Keep Mac 1154 under 1138 and close the parent only after all 3 systems pass. With additional children 1138 remained open at auto 40%.

2026-11-20, baseline main cf080b4. Completed implementation/audit 1152 and Windows/Linux verification and measurements 1153. Mac acceptance 1154 remained open under 1138. Keep parent 1138 open until 1154 completes.

## Coverage and gaps in existing paths

| Path | Existing behavior verified | Action |
| --- | --- | --- |
| ST-SOUND / CHIPS ST | sound_engine.zig selects Psg.init(.ym2149,2000000,rate) | Keep existing MML path |
| SOUND ( reg value -- ) | words_audio.zig checks 0..13/0..255 and writes asynchronously to the audio command queue | Preserve MSX BASIC compatibility scope |
| Native Psg | 16-byte register file/read, 3 tones, noise and 32-level envelope. Outputs internal step averages to PCM | Correct only fixed volume 0 muting |
| Time, reads, I/O and ST bus | Public native words lack timed chip reads/writes and R14/15 I/O contracts | Add independent Forth model and mono PCM wrapper |

Native ST selection still uses MSX initial registers (R7=B8 etc.). Forth RESET sets all registers to 0, precluding direct comparison of initial states or PCM. Forth uses point sampling while native averages internal steps. Identical register sequences need not yield identical PCM.

## References and coverage

Checked a [copy of Yamaha's YM2149 PDF](https://map.grauw.nl/resources/sound/yamaha_ym2149.pdf), including figures and tables. SHA256 is 5a6be927846ef56142a17b4223a81b830d0ff75345b2eec7abe4276169dce8cb. Checked the 32-step envelope, shapes, DAC diagram and I/O latch on pp. 7/8. Confirmed 2 MHz in a [copy of Atari Corporation's Engineering Hardware Specification (1986), section 4.1](https://www.temlib.org/AtariForumWiki/index.php/Engineering_Hardware_Specification). Verified FF8800/FF8802 in a [public copy of Dan Hollis's original Hardware Register Listing v7 (1994)](https://raw.githubusercontent.com/ggnkua/Atari_ST_Sources/master/Docs/Hardware.txt). No manufacturer guarantees are assumed for voltages, bus delays or mirrors. Accessed 2026-11-20.

References cover tone=clock/(16TP), noise=clock/(16NP), envelope cycle frequency=clock/(256EP), 32 levels, R7 bits 6/7 with 0 input/1 output, envelope restart on R13 write and 16 registers. Exact LFSR taps/seed, period 0, unused bit readback and subclock phase could not be established and are declared as model conventions below. No third-party emulator code, ROMs or YM music data were imported. Distribution excludes reproductions of reference images and tables.

## Regression fix for native fixed volume 0

The existing formula mapping fixed volume L to 2L+1 of 32 levels returned index 1≈0.005623413 even for L=0. Unlike AY rounding to index 0, this left the PSG source nonzero at ST initial volume and MML rests/stops. A small independent Zig probe reproduced expected 0/found 0.0056234132.

Map only fixed 0 to index 0. Preserve nonzero fixed levels 1..15 and envelope mode. This corrects the internal contract where volume 0 means stop. No new measurement of actual hardware voltage at level 0 was made. Regression coverage includes 2 models, 3 voices, 64 mixer settings, both tone/noise states, unused upper bits, fixed 1/envelope 1/envelope 0 and source after ST selection and stop.

Existing coupling filter decay persists after stop. Check source=0 separately from PCM=0 after decay. Preserve filter state to avoid disrupting SFX/MOD/PCM on stop. No new builtins or changes to native public API or image ABI.

## Forth model conventions

2 MHz master clock, 8 master clocks per internal step, 48 kHz mono signed 16LE (nonnegative 0..32767). Treat tone/noise/envelope period 0 as 1, omitting reported silicon envelope 0 half-period behavior. Period writes preserve counters. If already past a shortened period, trigger on the next applicable step.

Tone toggles every period internal steps. Noise uses 17 bits, seed 1, right shift, feedback bit0 XOR bit3 and counts internal steps 1,3,5… by convention matching existing native behavior. Envelope uses 32 steps and all 16 shapes like native. RESET sets step 31/attack 0/holding. R13 writes set step 31, attack/hold/alternate, count 0 and release holding. R13 writes preserve the shared master divider. Hardware power-on and R13 subclock pipelines are outside scope.

Mixer logic is (tone OR disableTone)AND(noise OR disableNoise). Disabling both outputs a DC level in the model. Interpret the manufacturer's “no sound” as referring to AC tone/noise. Fixed 0 gives 0, fixed 1..15 use index 2L+1 and envelope uses indices 0..31. The ideal 1.5 dB/step table uses floor(32767*10^(-1.5*(31-i)/20)) except index 0 defined as 0. Use the 70-digit Decimal [generator](../../scripts/ym2149-levels.py) and independently check all 32 entries using Python double precision. This is a calculated table independent of hardware DAC measurements.

Combine 3 voices with floor((A+B+C)/3) within 0..32767. Unfiltered point sampling causes high-frequency aliasing. Excludes nonlinear analog mixing, DC reference voltage, unit variation, STE DMA, MFP/CPU/TOS and emulation of YM music or peripherals.

## Word contracts

Load from repository root. Loading alone leaves playback stopped. Each dictionary holds 1 model. Time counts 64-bit master clocks.

| Word | Contract |
| --- | --- |
| YM-RESET ( -- ) | Initialize registers, counters, queue, time, fractions and slow selection. I/O pins FF, raw select 0 |
| YM-WRITE ( byte target tick -- ) | Advance to tick and write byte to target. Targets 0..15 are registers, 16/17 external pins for ports 0/1, 18 FF8800 select and 19 FF8802 data. Others give -24 |
| YM-EVENT! ( byte target tick -- ) | Same targets as `YM-WRITE`. Schedule in time order, insertion order for ties. Capacity 1024 pending, full -528. Reclaim space |
| YM-READ ( target tick -- byte ) | Read at tick. Targets 0..15 use `YM-REG@`, 18 reads selected register (as `YM-BUS@` at FF8800). 16/17/19 give -21, others -24 |
| YM-REG@ ( reg tick -- byte ) | Read registers 0..15. R0..13 give raw 8 bits, R14/15 give pin values below |
| YM-TO ( tick -- ) / YM-RUN ( clocks -- ) | Advance to absolute/relative master time. Backward time, negative delta or addition overflow give -24 |
| YM-INPUT! / YM-INPUT-EVENT! ( byte port tick -- ) | Set/schedule external pins of port 0/1 without host I/O |
| YM-PORT@ ( port -- latch drive-mask ) | Current CPU output latch and 0/FF drive mask. Time unchanged |
| YM-PIN@ ( port -- byte ) | Current modeled pin values. Time unchanged |
| YM-BUS! / YM-BUS-EVENT! ( byte address tick -- ) | Direct/scheduled writes to FF8800 select or FF8802 data |
| YM-BUS@ ( address tick -- byte ) | Read selected register through FF8800. FF8802 reads give -21 |
| YM-SAMPLE ( -- s16 ) | Mix current 3 voices without advancing time |
| YM-RENDER ( address frames -- ) | Generate 48 kHz mono s16LE in caller-provided storage. Negative frames give -24 |
| YM-DEMO-SETUP ( -- ) | Original 3-voice/noise/envelope setup |
| YM-STREAM ( blocks audible -- ) | Available only after loading ym2149-play.fs. FALSE zeroes output after synthesis. Only TRUE sends generated audio to PCM |

Invalid byte/reg/port/address or past tick gives -24 before changing clock/queue/state. Backward schedule order also gives -24, capacity -528. Of BUS reads, only FF8802 gives -21. Public input guarantees exclude internal helpers. Time overflow during rendering leaves earlier progress intact.

Internal steps occur at tick 8k (k>=1). At tick t process the step, queued events in insertion order and immediate writes/reads in sequence. Each YM-RENDER advances relative to current YM-CYCLE with YM-FRACTION carry. If only rendering has advanced time since RESET, sample n (1-based) uses state advanced through floor(n*2000000/48000). Immediate write/read/TO/RUN produce no PCM for elapsed intervals. For continuous audio use EVENT! words and advance via RENDER. YM-SLOW=TRUE advances 1 master clock at a time. FALSE (default) batches to the next tone/noise/envelope boundary without crossing queue/sample times. R0..13 preserve all 8 raw bits including unused bits, without guaranteeing silicon values.

## I/O latches and ST bus

R7 bits 6/7 select input at 0 and output at 1. CPU writes during input still update R14/15 latches for use on switching to output. YM-PORT@ returns the latch with mask 0 during input. YM-READ for R14/15 and YM-PIN@ return injected pins for input or latch AND injected pins for output. This digital convention gives external low priority over high. No new measurements of drive strength or hardware pin readback were made. Reads neither acknowledge nor update latches.

Bus select holds 1 raw 8-bit value. Only 0..15 are valid. A nonzero upper nibble deselects, giving FF on reads and ignoring data writes. Scheduled data writes use select at application time rather than insertion. Omit address mirrors, 68000 word access and bus waits. Unsupported addresses give -24. No real floppy/printer/RS232 or host devices are operated.

## Verification and measurement

```powershell
python scripts/ym2149-levels.py --check
python tests/scripts/verify-ym2149.py zig-out/bin/sigma --benchmark
sigma tests/audio/ym2149-play.fs -e "YM-DEMO-SETUP 16 FALSE YM-STREAM BYE"
```

Independent Python advances one master clock at a time. Compare all state and PCM against reference and batched Forth. Check hand-calculated 96-level sequences for all 16 shapes, 64 mixer truth table cases, all 32 coefficients, 3072 combinations for both ports, ST bus/read/retrigger/noise phase, queue reclamation and invalid input atomicity. Shared misinterpretations remain possible. These values cannot establish hardware correctness.

Compare every byte and semantic state over 32768 frames for 6 workloads (normal, 1-clock, all periods 1, staggered short periods, 8 kHz volume and 8 kHz bus/I/O), then measure 7 fresh processes each. Exclude initialization/warmup/reset/initial queue and include 8 kHz enqueue/reclamation. Save NTIME wall ns and user+system CPUTIME us. Exclude native mean renderer and device time. Results and decisions appear below.

Pure queries (YM-SAMPLE/YM-PORT@/YM-PIN@) see only applied state. To include pending same-tick events, pass 0 to YM-RUN or use YM-READ/YM-BUS@. Immediately after RESET, even with reg13=0, internal envelope holds at level 31, differing from shape 0's final state 0. Switching to envelope mode before writing R13 therefore gives maximum level by direct reset rules of this model and native Psg, without hardware guarantees. Engine ST-SOUND initialization additionally applies MSX initial registers including an R13 write, producing another initial internal state.

Auxiliary `python tests/scripts/verify-ym2149-stream.py path-to-SIGMA` uses a separate-process callback fixture without opening native PCM. Checks mono 1-channel/2-byte offsets, equality and nonzero content across all 1024 bytes for 5 frames→0→remaining 507 frames, timeout, close retries, main/cleanup exception priority and ID retention, open/drain failures. Hand calculations also check relative rendering time, pure queries and pending events, both port reads over BUS and RESET envelope conventions.

For all 7 timed runs, compare and save the final 37 semantic state values against Python after warmup/reset. The auxiliary script creates its own working directory and can run independently.

## Windows/Linux results and decision (2026-11-20)

Completed 1152 (implementation/audit) and 1153 (Windows/Linux verification). Mac 1154 remained under 1138 and parent 1138 stayed open. Each of 6 configurations on both systems (standard, without debug/graphics/extension and additionally without float) passed 11 groups and 12 auxiliary checks. Without audio/graphics/extension on both systems all PCM and state over 512 frames matched Python. Native Windows full tests passed. Linux core 1126 passed/10 skipped, host 167 passed/17 skipped, 0 failures. Rebuilt all 8 executables after the fixed-zero correction.

Real-time factors use median wall time for 32768 frames over 7 processes each (higher means more headroom). AMD Ryzen 7 7700, Zig 0.17.1, ReleaseFast/baseline/strip. Systems measured sequentially with CPU frequency unrestricted and other applications running.

| Workload | Windows | Linux |
|---|---:|---:|
| fast | 9.532 | 11.431 |
| reference | 5.479 | 6.584 |
| fast_period1 | 3.212 | 3.834 |
| fast_staggered | 3.952 | 4.797 |
| fast_8khz_volume | 9.773 | 11.353 |
| fast_8khz_bus_io | 8.917 | 10.289 |

Dictionary HERE rose 122880→148032 by 25152 bytes, separate from RSS. Standard executables were Windows 2145792 bytes and Linux 2356352 bytes. Relative to saved PCM 1128 standard executables the increases were +512/+48 bytes respectively, independent of Forth source size. Adopt only fixed volume 0 muting in the core and retain register/I/O/timing models in Forth. No builtin or ABI additions. Preserve the filter tail after stop.

[Full raw data, source fingerprints/text and executable sizes](../measurements/2026-11-20-ym2149.json), [review assessment and decisions](../reviews/1138-review-response.md). Final Claude review had no High/Medium findings. Model speed cannot establish overall ST or native PSG speed. Independent comparison cannot establish hardware compatibility or listening acceptance. For Mac 1154 also verify native fixed-zero regression with new executables and record standard/reduced configurations, size/speed, listening, interruption and resource reclamation.
