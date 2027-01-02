# NES APU prototype in Forth (4 NTSC voices, 1134)

English · [日本語](NES_APU_FORTH.ja.md) · [Index](README.md)

2026-11-21. The models and supporting tables moved to `include/`. Demo words such as `*-DEMO-SETUP` moved to separate `examples/<name>-demo.fs` files (1185). Each `*-play.fs` loads its demo file. Model paths under `examples/` below predate the move.

2026-11-21. Word names and interfaces were standardized (1187). All models provide `*-RESET ( -- )`, `*-WRITE`, `*-EVENT! ( value target tick -- )`, `*-READ ( target tick -- value )`, `*-RUN ( clocks -- )`, and `*-RENDER ( addr frames -- )`. The common word checks are in `tests/scripts/verify-model-common-words.py`.

Update, 2026-11-20. See the [NES DMC record](NES_DMC_FORTH.md) for the current 5-voice contract including DMC. The 4 voices, DMC exclusion, -21 rejection, and IRQ behavior below describe the earlier stage of 1134. The measurement JSON retains the old sources in source_snapshots_lf.

2026-11-20, baseline main `816129a`, Zig 0.17.1. The user selected the NES APU as the first target. Task 1134 under 1132 implemented a register model separate from the general synthesis in 1131. Changes were uncommitted at the time.

## Scope and decisions

Forth models 2 NTSC pulse voices, triangle, noise, envelopes, length, sweep, the linear counter, and frame IRQ. It supports timed writes, status reads, and 48 kHz mono s16LE output. The existing NES-SOUND approximation for MML and the core built-ins remain unchanged.

This deterministic subset omits DMC/DMA, CPU/PPU bus contention, half-cycle length reload races, PAL/Dendy, physical power-on state, band limiting, and analog filters. It carries no guarantee of ROM compatibility or complete hardware accuracy. DMC and remaining compatibility work moved to 1135. Tasks 1132 and 999 stayed open.

## Sources and licensing

The numerical values and behavior descriptions came from NESdev technical material, which is independent of Nintendo's official specifications. We used no other emulator source code. Both Forth and Python implementations are original. We checked indexed NESdev content through search. Some direct requests returned 403, preventing full retrieval of the latest text. Accessed on 2026-11-20.

| Source | Scope of comparison |
| --- | --- |
| [APU registers](https://www.nesdev.org/wiki/APU_registers) | Write addresses, enable/status, unused addresses, length table |
| [APU Pulse](https://www.nesdev.org/wiki/APU_Pulse) | Duty sequences, CPU/2 timer, phase reset on high register writes |
| [APU Envelope](https://www.nesdev.org/wiki/APU_Envelope) | Start/divider/decay, independent constant and loop controls |
| [APU Sweep](https://www.nesdev.org/wiki/APU_Sweep) | Target and muting, subtraction difference between the 2 voices, reload and divider |
| [APU Length Counter](https://www.nesdev.org/wiki/APU_Length_Counter) | 32 length entries, clearing to 0 on disable, halt |
| [APU Triangle](https://www.nesdev.org/wiki/APU_Triangle) | CPU timer, linear reload, DAC hold when stopped |
| [APU Noise](https://www.nesdev.org/wiki/APU_Noise) | NTSC period table, 2 taps on the 15-bit LFSR |
| [APU Mixer](https://www.nesdev.org/wiki/APU_Mixer) | Nonlinear approximation for DMC=0 and the 2 DAC groups |
| [Frame Counter](https://www.nesdev.org/wiki/APU_Frame_Counter) / [signal investigation](https://www.nesdev.org/wiki/Talk:APU_Frame_Counter) / [phase and delay discussion](https://forums.nesdev.org/viewtopic.php?t=23803) | Frame clock intervals and reset delay. The prototype fixes phase and collision behavior as described below. Testing hardware boundaries is separate. |

## Words and timing contract

Loading [nes-apu.fs](../../include/nes-apu.fs) alone leaves audio off. One model occupies logical memory. Reentry and multiple simultaneous instances are unsupported. Low-level words such as NA@/NA! are internal helpers for the example. They provide no public interface accepting invalid channel or field values.

| Word | Stack effect | Behavior |
| --- | --- | --- |
| NA-RESET | -- | Deterministically initialize state and schedule. |
| NA-WRITE | value address cycle -- | Validate, advance to the specified time, then write immediately. Useful for setup and state checks. |
| NA-EVENT! | value address cycle -- | Append to the schedule in time order without advancing time. |
| NA-RUN | clocks -- | Advance by the specified number of CPU clocks and apply scheduled writes without storing audio. |
| NA-TO | cycle -- | Advance to an absolute CPU time without storing audio. |
| NA-READ | address cycle -- byte | Common read. Address 4015 behaves like `NA-STATUS`. Other addresses in 4000–4017 give -21 except 4014 and 4016, which give -24, as do addresses outside the range. |
| NA-STATUS | cycle -- status | Read length and IRQ status corresponding to 4015 at the specified time and clear frame IRQ. |
| NA-IRQ? | -- flag | Query frame IRQ without clearing it. |
| NA-RENDER | addr frames -- | Advance time and store 48 kHz mono s16LE audio. |
| NA-SAMPLE | -- s16 | Mix the current DAC values of all 4 voices without advancing time. |

A write at time N occurs after tick N and before N+1. Scheduled writes at the same time run in acceptance order. An NA-WRITE at that time follows all previously scheduled writes. Use the schedule and NA-RENDER for continuous audio. NA-RUN, NA-TO, NA-WRITE, and NA-STATUS at a future time store no output. They support state inspections where the caller deliberately discards audio.

The schedule holds up to 1024 pending entries. At the physical end of storage, reclaim consumed space only after all admission checks pass. More events can be appended without resetting the APU. Times earlier than the last scheduled or current time give -24. A full queue gives -528. Check values in 0..255 and APU addresses in 4000..4017. Ignore 4009/400D and reject 4014/4016 with -24. DMC addresses 4010..4013 and enabling bit 4 of 4015 give -21. Ignore bits 5..7 of 4015. Reject invalid input before changing time or state. Also reject overflow in 64-bit time addition.

For NA-RENDER the caller supplies a valid output buffer of frames × 2 bytes. Negative frames give -24. Zero frames access no memory. Convert to CPU time with the integer quotient and carried remainder of 1789773/48000. Take a point sample after the final tick of each interval without interval averaging or band limiting. Split calls retain fractional time. NA-RUN leaves this sampling remainder unchanged.

## Model parameters

The single-CPU-clock and batched implementations use the same state. Set `TRUE NA-SLOW !` to select the former. The default is batched processing. One model second is fixed at 1,789,773 CPU clocks.

- Reset clears all registers, lengths, and phases to 0, sets the noise LFSR to 1, and sets the noise timer period to 2 APU clocks (4 CPU clocks). The triangle holds DAC value 15 at step 0. These defaults make no claim to reproducing the physical power-on state.
- Clock pulse and noise at even CPU times and triangle at every CPU time. A divider at 0 reloads and clocks its output. Otherwise decrement it by 1. Divide noise table values by 2 because the table uses CPU clocks.
- A pulse high-register write resets the sequence to 0 and sets envelope start while preserving the timer count. Reload length only on enabled channels. Even with sweep disabled, mute on target overflow or period<8. Only pulse 1 subtracts an extra 1 on negate.
- Advance the triangle only while both length and linear counters are nonzero. Advance even for timer values 0/1 and hold the last DAC value when stopped.
- Quarter frames clock envelope/linear and half frames clock length/sweep. At each CPU time, advance timers before frame processing.
- In 4-step mode, quarter events occur at relative CPU times 7457/14913/22371/29829, half events at 14913/29829, IRQ at 29828/29829/29830, and wrap at 29830. In 5-step mode the final quarter/half event is at 37281 and wrap at 37282. These prototype integer phase rules offer no guarantee for power-on phase or half-cycle collisions.
- A write to 4017 resets the counter after 3 clocks at an even time and 4 clocks at an odd time. Apply the mode change and mode 1 quarter/half events at reset. Apply inhibit at write time and clear IRQ. Reset takes precedence over a coincident old frame event. This collision rule lacks hardware verification.
- The mixer converts the documented approximate DAC formula for DMC=0 to rational arithmetic and initializes a 31-entry pulse table and 256-entry triangle/noise table. Add the results after taking floor(level × 32767) separately for each table. The alternative 3t+2n approximation is omitted. Output is positive s16 with a DC component and excludes analog sound characteristics.

## Tests and measurement entry points

[verify-nes-apu.py](../../tests/scripts/verify-nes-apu.py) compares state and output among an independent Python model running one clock at a time and both Forth variants. The 2 Forth versions share NA-CLOCK, NA-FRAME-END, NA-STORE, and NA-TARGET. Only Python is independent, and it uses the same specification and state layout, so it cannot detect shared misinterpretations. The schedule uses original synthetic data without ROMs, code, or output from other emulators. Comparisons also include hand calculations for pulse, envelope, sweep, IRQ, LFSR taps, and 2 mixer table points. This does not establish hardware or public ROM test conformance.

Run the following commands from the repository root.

```powershell
python tests/scripts/verify-nes-apu.py zig-out/bin/sigma --benchmark
zig-out/bin/sigma tests/audio/nes-apu-play.fs -e "NA-DEMO-SETUP 16 FALSE NA-STREAM BYE"
```

[nes-apu-play.fs](../../tests/audio/nes-apu-play.fs) reuses the existing PS-SEND and cleanup code to handle partial writes, waits for space, drain, and close. FALSE clears the synthesized buffer to 0 before sending. Automated tests run silently and did not assess the audible waveform produced with TRUE. Restoring a live handle in another process and running multiple streams concurrently are outside this example.

## Review

After addressing the findings we completed the [final implementation review](../reviews/1134-final-claude-review.md) and [focused document follow-up](../reviews/1134-doc-final-claude-review.md). No High or Medium findings remained. Task 1134 closed, bringing NES task 1132 to 50%. Adding tasks for SID, Paula, ST, and the target inventory brought 999 to 25% by equal weighting. Work on DMC 1135 had yet to start.

The [original proposal](../reviews/1134-design-claude-review.md), [original implementation review](../reviews/1134-implementation-claude-review.md), and [assessment and decisions](../reviews/1134-review-response.md) are separate. Claude did not run the tests.

## Results and primary data

All 4 configurations, normal and without debug/graphics/extension on Windows GNU and Linux musl (WSL), ran 12 groups each with 0 failures. Coverage included boundary comparison of 59 state values, byte-for-byte comparison of 2048 frames with scheduled writes, split calls, enqueueing midway, reclaiming storage after full or partial consumption, same-time order, early rejection of overflow or insufficient stack, unused addresses, hand calculations, and recovery from real PCM errors. The pure NA example also ran without audio/graphics/extension.

The [raw measurement and test data](../measurements/2026-11-20-nes-apu.json) include all tests, schedules, commands, 7 run values, binary SHA256 values, and LF-normalized source fingerprints. Executables came from PCM 1129 with Zig 0.17.1, ReleaseFast, cpu=baseline, strip=true. The core sources matched the measurement record. This implementation used Forth examples and Python verification without changing the Zig core.

The host CPU was an AMD Ryzen 7 7700 (8 cores/16 threads). Other applications remained active and OS load and frequency varied. There is no direct comparison to 1131 or Gforth. Keep measurements with different implementation and source scopes separate.

## Synthesis workload measurements and decision

Each measurement covered 32768 frames (about 0.683 seconds of input), equivalent to 1,221,690 CPU clocks. Each fresh process warmed up once with the same workload, then reset, populated the schedule, and applied cycle 0 settings before timing. All 4 voices were clocked throughout the timed interval, with 128 timed writes spread across it. The JSON includes the event sequence and initial setup.

Each of the normal workload, single-clock version, and workload with the fastest noise (period index 0) ran in 7 processes. We recorded wall time differences from NTIME and CPU time differences from CPUTIME. Nonpositive wall time or negative CPU time constituted a failure. All wall times were positive and all CPU differences nonnegative. We also checked the byte sum for the final 512 frames, final CPU time, and stack depth 0. A separate full byte comparison supplements the sum, which can miss reordering. Windows CPU time has coarser resolution than wall time, and these checks alone cannot detect forward jumps in wall time.

| OS | Implementation/workload | Median ns/frame | Median ns/CPU clock | Speed vs. real time |
| --- | --- | --- | --- | --- |
| windows | reference | 17091.65 | 458.38 | 1.22× |
| windows | fast | 1843.27 | 49.43 | 11.30× |
| windows | fast_max_noise | 2283.91 | 61.25 | 9.12× |
| linux | reference | 14380.18 | 385.66 | 1.45× |
| linux | fast | 1628.61 | 43.68 | 12.79× |
| linux | fast_max_noise | 2016.99 | 54.09 | 10.33× |

We adopted the batched version and **kept this 4-voice NTSC subset in Forth**. Both the normal and fastest-noise workloads exceeded real-time 48 kHz standalone APU synthesis on Windows and Linux, so we added no new audio source to the core. Batching about 37 CPU clocks of state processing produced this gain. The 2 Forth versions do not count as independent implementations.

The ratios exclude emulated 6502/PPU work, DMC/DMA, band limiting and filtering, PCM writes and waits, and device latency. They cannot establish real-time performance for the entire NES. Task 1135 will repeat measurements and reassess the decision after adding DMC.

## Silent output to real PCM

Each time covers 1 complete process that synthesized 8192 frames (about 0.171 seconds), cleared them to 0, and sent them to PCM. It includes startup, configuration, synthesis, silencing, open/write/wait/engine drain/close, and exit. Device playback may continue after this interval. Partial counts writes accepting more than 0 but less than requested. Full counts writes accepting 0. We also induced overflow in NA-RENDER and verified propagation of -24 and restoration of the owned handle to 0.

| Target | Total process seconds | WRITE | partial | full | WAIT | underrun | AUDIO? |
| --- | --- | --- | --- | --- | --- | --- | --- |
| windows | 0.312 | 22 | 5 | 1 | 6 | 0 | -1 |
| linux | 0.819 | 32 | 16 | 0 | 16 | 0 | 0 |
| windows-no-debug | 0.303 | 22 | 5 | 1 | 6 | 1 | -1 |
| linux-no-debug | 0.827 | 32 | 16 | 0 | 16 | 0 | 0 |

With AUDIO?=0, Linux consumed silently without exercising physical audio hardware. We recorded actual underruns without rounding to 0. At this stage physical keys, listening to generated waveforms, and running this NES example on a Mac remained pending. A later update records Mac execution and listening in [1144](NES_DMC_FORTH.md#mac-hardware-acceptance-1144). The earlier Mac acceptance of PCM infrastructure in 1130 at dde0547 was separate from coverage of this NES example.

## Targets beyond NES

Starting with NES leaves C64 SID, Amiga Paula, Atari ST, and other targets in scope. See the [status table for all targets](../plans/EMULATOR_CORE_PLAN.md#音源の対象と現在状態999). Work on the SID 1136 and Paula 1137 Forth register models and measurements had yet to start. Atari ST 1138 first assesses the coverage and gaps of the existing YM2149 register path. Completion of 999 includes decisions per machine and a check against the target list in 1139. The speed of this NES subset cannot determine implementation or migration needs for other machines.
