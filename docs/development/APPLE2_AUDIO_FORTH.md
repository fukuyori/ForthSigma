# Forth audio for the Apple II/II+ built-in speaker and Mockingboard (1179)

English · [日本語](APPLE2_AUDIO_FORTH.ja.md) · [Index](README.md)

On 2026-11-22, the user selected the Apple II/II+ (NTSC) built-in speaker and Mockingboard (two AY-3-8910 chips controlled via 6522s). Task 1179 covers the audio specification, Forth implementation, and independent verification. Configuration checks, speed measurements, and listening tests are complete on Windows (1180), Linux (1181), and Mac (1182). This work excludes the CPU, ROM, display, keyboard, and cassette.

- Model in `include/apple2-audio.fs` with word prefix `A2-`
- Demo and playback in `tests/audio/apple2-audio-demo.fs` and `tests/audio/apple2-audio-play.fs`
- Checks in `tests/scripts/verify-apple2-audio.py`, `tests/scripts/verify-apple2-audio-stream.py`, and `tests/scripts/verify-model-common-words.py`
- Results and reference fingerprints in [measurements/2026-11-22-apple2-audio.json](../measurements/2026-11-22-apple2-audio.json)
- [Review](../reviews/1179-claude-review.md) and [response](../reviews/1179-review-response.md)

## Scope and exclusions

| Component | Coverage |
| --- | --- |
| Apple II/II+ (NTSC) built-in speaker | Included. A 1-bit output toggles on access to `$C030`–`$C03F`. |
| Mockingboard (audio-only configuration with two 6522s and two AY-3-8910s) | Included in slots 1–7. Only ports A and B and their direction registers are modeled on each 6522. |
| 6522 timers, interrupts, shift register, and handshake (registers 4–14) | Excluded. Writes are ignored and reads return -21. |
| Mockingboard speech synthesis chips (SC-01, SSI263) | Excluded |
| IIe, IIc, IIgs (including DOC), PAL models, cassette output (`$C020`) | Excluded. No equivalence is assumed. |
| Sound cards other than Mockingboard | Excluded |

Exclusion means only that the item falls outside the scope declared here. It implies no judgment that the item is unnecessary. Task 1140 deferred these items on 2026-11-22 (see the final decisions in the [audio target audit](../reviews/AUDIO_TARGET_AUDIT.md)).

## References and sections checked

All references are copies posted by third parties. Authorized distribution and completeness cannot be guaranteed. We copied no text, schematics, ROMs, or code from other implementations. The results JSON includes SHA256 values for the PDFs and text files.

| Reference | Section checked | Findings |
| --- | --- | --- |
| [Apple II Reference Manual (1978)](https://apple2history.org/dl/Apple_II_Redbook.pdf) | Printed page 43 (PDF page 51) and tables on pages 31, 75, and 137 | `$C030` (`PEEK(-16336)`) toggles the speaker. One toggle produces no sustained pitch. Regularly spaced toggles produce a tone. |
| [W. Gayler, The Apple II Circuit Description](https://www.applefritter.com/files/2023/10/26/W.%20Gayler%20-%20The%20Apple%20II%20Circuit%20Description.pdf) | Printed page 30 (PDF page 29) | Normal cycles take 14 ÷ 14.31818 MHz = 978 ns. Once every 65 cycles, one cycle takes 16 ÷ 14.31818 MHz = 1117 ns. |
| Same source | Printed page 81 (PDF page 80) | On cycle 4 of `LDA $C030`, `$C030` appears on the address bus. Decoder F13-12 goes low during Φ2. Its rising edge toggles flip-flop J13. The speaker returns no data, leaving the data bus at high impedance. |
| Same source | Printed page 96 (PDF page 95) | F13-12 goes low for `$C030`–`$C03F`. One period requires two accesses. The J13 output goes through C11 and R24 to Q4 (Darlington), which drives the speaker through R25. C12 provides slight integration. The mean cycle takes 980 ns. |
| [Mockingboard manual (text)](https://downloads.reactivemicro.com/Apple%20II%20Items/Hardware/Mockingboard_A/Mockingboard%20Manual.txt) | Slot 4 listing in Appendix F (pages A-9–A-11) | The first 6522 uses `$C400` (ORB), `$C401` (ORA), `$C402` (DDRB), and `$C403` (DDRA). The second uses `$C480`–`$C483`. Initialize DDRA with `$FF` and DDRB with `$07`. Write the following pairs to ORB in order. LATCH uses `$07` then `$04`, WRITE uses `$06` then `$04`, and RESET uses `$00` then `$04`. |
| Same source | Page 3-10 and Appendix E | Chip 1 drives speaker 1 and chip 2 drives speaker 2, separating left and right. The pitch table uses “fCLOCK 1.023 MHz”. |
| [GI AY-3-8910/8912/8913 data sheet](https://hansotten.file-hunter.com/uploads/files/AY38910.pdf) | PDF page 2 | Pulling RESET low clears all registers to 0. The pin has a pull-up. With BC2 high, BDIR and BC1 select inactive (00), read (01), write (10), and latch address (11). The chip is selected only when the high address bits (DA7–DA4) are 0000. A latched address stays valid until the next latch. I/O pins have pull-ups, so disconnected inputs read high. |
| Same source | PDF pages 4–5 (checked in 1169) | Frequency division and 16-level envelope |
| [Rockwell R6522 data sheet](http://archive.6502.org/datasheets/rockwell_r6522_via.pdf) | PDF pages 2 and 4 | RES clears internal registers other than T1, T2, and SR to 0. A 1 in a direction register means output. Port A reads the pin levels. Port B reads the output register for bits configured as outputs. |

## Model conventions

The following sections distinguish documented behavior from choices made for this model. A “model convention” is a declared choice without hardware measurements to confirm it.

### Timing

- Time is measured in CPU cycles (one Φ0 period), starting at 0 on `A2-RESET`.
- The documented ratio of 65 cycles to 912 periods at 14.31818 MHz (315/22 MHz) gives an average of 1020484.45 cycles per second. Each 48 kHz frame spans 284375/13376 cycles (about 21.26). The model keeps the integer numerator and denominator and carries the remainder into the next frame. Exactly 13376 frames span 284375 cycles.
- Model convention. The model treats all cycles as equally long without tracking the position of the long cycle that occurs once every 65 cycles. The difference from hardware is at most about 1/7 of a cycle within one scanline and does not accumulate.
- The Mockingboard manual's 1.023 MHz is nominal. The model clocks each AY at the CPU cycle rate above.

### Speaker

- Each bus access to `$C030`–`$C03F` toggles the output once. The circuit description treats reads and writes alike.
- A claim that writing to `$C030` toggles the output twice circulates as a quotation from Apple's IIe technical documentation. We could not verify the original and omitted it from the reference table. This model has no CPU and leaves the number of bus accesses per instruction to the CPU adapter. The adapter passes through actual bus accesses cycle by cycle. Passing two accesses in the same cycle toggles the output twice and restores its previous value.
- A read toggles the output and returns 0. The hardware speaker drives no data, so the read value is indeterminate. Zero is a modeling choice.
- Model convention. The output after `A2-RESET` is 0. The power-on state of the hardware is indeterminate.
- Model convention. A toggle counts from the start of the access cycle. The documentation places it at the end of Φ2 in that cycle, so the model runs just under one cycle early. The offset is constant.
- Sampling counts cycles with high output across all cycles since the last frame produced by `A2-RENDER`. The value is `4096 × high cycles ÷ total cycles`, rounded down. Each frame spans 21 or 22 cycles, so toggles within a frame contribute to its value. Compared with the ZX model's point sampling, averaging reduces aliasing from rapid toggles used to control volume by duty cycle.
- Model convention. The output is unipolar, from 0 to 4096. The model omits AC coupling through C11, integration by C12, and speaker characteristics. If the output remains high, a DC level of 4096 remains.

### Mockingboard bus

- `A2-CARD!` selects a slot (1–7, or 0 for no card). The selection takes effect on the next `A2-RESET`.
- The source gives the card page as `$C100` × slot + `$C000` and gives `$C400`–`$C4FF` for slot 4. **The formula and the slot 4 example disagree in the Japanese original.** Address bit 7 selects the 6522 (0 for the first and 1 for the second), and the low 4 bits select the register.
- Model convention. Bits 4–6 are ignored (`$C400` and `$C410` are equivalent). The manual lists only `$C400`–`$C403` and `$C480`–`$C483`. The mirroring has yet to be checked against a schematic.
- The model handles register 0 (ORB), registers 1 and 15 (both ORA because handshaking is omitted), 2 (DDRB), and 3 (DDRA). Writes to 4–14 only advance time. Reads return -21.
- `A2-RESET` clears the 4 registers of each 6522 to 0, making all pins inputs.

### 6522 pins and AY functions

- Output pins drive the output register values. As documented, port A reads pin values. Port B reads output register values for output bits and pin values for input bits.
- Model convention. Undriven PB0 (BC1) and PB1 (BDIR) read 0 and all other undriven pins read 1. PB2 (AY RESET) reads 1 because of the documented pull-up. The 0 levels on PB0/PB1 and 1 levels on port A and PB3–7 have no board measurements behind them.
- The documentation only states that low RESET clears the registers to 0. Model convention. When PB2 falls to 0, also initialize the oscillator state and address latch. While PB2 stays at 0, the AY stays in its initial state without advancing. It silently ignores writes through the 6522 and direct writes (`A2-AY!`). The divider phase described below is unchanged.
- Model convention. The mappings PB0 to BC1, PB1 to BDIR, PB2 to RESET, and BC2 tied high follow from the manual's listing (`$07` `$06` `$04` `$00`) and the data sheet table. We did not verify them against a schematic. The manual omits the read value (`$05`).
- When PB2 is 1, PB1 (BDIR) and PB0 (BC1) together select the function. Value 0 is inactive, 1 reads, 2 writes, and 3 latches the address.
- Model convention. Each function acts once when the function changes. Changing port A while the write function stays active leaves the register unchanged. Switching directly from latch to write performs the write even without an intervening inactive state. On leaving reset, the previous function is considered inactive.
- Model convention. The latch captures all 8 bits on the port A pins. Addresses of 16 or more deselect the chip. Writes are ignored and the AY leaves port A undriven during reads. The data sheet says only that an invalid upper address places the bus at high impedance. It leaves retention of the previous latched address unspecified.
- During a read, port A input bits show the AY register value. Output bits retain the 6522 values. Model convention. The model ignores contention when both devices drive a line.

### AY-3-8910

- There are 16 registers (R0–R15). Writes clear unused bits to 0. R14 and R15 (I/O ports) return the written values when R7 bits 6 and 7 are 1 (output) and 255 when they are 0 (input). The Mockingboard ports have no connections, so the model accepts no external pin values.
- Sound generation follows the ZX model (1169). Each step takes 8 CPU cycles, with the AY clock equal to the CPU clock. Tone toggles every TP steps, noise updates every 2×NP steps, and each envelope level lasts 2×EP steps. Period 0 counts as 1. Noise taps and seed, restart on R13 writes, and the 16 volume levels (ideal 3 dB table `zx-ay-levels.fs`) also follow the ZX model. They are model choices without physical chip measurements.
- Model convention shared with ZX. After `A2-RESET` or pin reset, the envelope stays at its highest level (15) until a write to R13. Mockingboard programs often issue resets. Selecting envelope volume with bit 4 alone without writing R13 leaves the output at maximum volume.
- Model convention. Both AY chips share the same step phase. Steps occur at multiples of 8 cycles after `A2-RESET`. An AY reset leaves the phase unchanged.
- Each AY outputs `(A + B + C) ÷ 6` rounded down, with a maximum of 16383.

### PCM

- PCM is 48 kHz, signed 16-bit little-endian stereo, 4 bytes per frame, left then right.
- Left = speaker + first AY. Right = speaker + second AY. The maximum is 4096 + 16383 = 20479. Without a card both channels have the same value.
- Model convention. The physical built-in speaker and Mockingboard have separate outputs (the computer speaker and two card connectors). Mixing them into one stereo stream is a model choice. The volume ratio was not measured.
- Sample each AY once at the end of each frame, as in the ZX model. Aliasing, DC, and clicks remain.
- The model generates no frames for intervals advanced with `A2-TO` or similar words. The speaker state during that interval contributes to the next frame's average.

## Ordering and scheduling within a cycle

- Schedule up to 1024 events in time order with `A2-EVENT!` and related words. Each entry uses 3 cells for value, target, and time.
- Within a cycle, the AY step comes first, followed by events already scheduled for that time in registration order, immediate accesses, and sampling. If an event for that cycle is scheduled after an immediate access, it runs the next time the clock advances, even with `0 A2-RUN`.
- Reads such as `A2-READ` advance to the requested time and run scheduled events before reading. `A2-SAMPLE` leaves the state unchanged.

## Public words

| Word | Stack and purpose |
| --- | --- |
| `A2-CARD!` | ( slot -- ) 0 means no card. Slots 1–7 select the Mockingboard slot. Takes effect at the next `A2-RESET`. Other values give -24. |
| `A2-RESET` | ( -- ) Initialize time, speaker, 6522s, AY chips, and scheduled events. Set `A2-SLOW` back to FALSE. |
| `A2-WRITE` `A2-EVENT!` | ( byte target tick -- ) Immediate or scheduled access. Target 0–65535 writes to a CPU address. Target 65536 + chip × 16 + register (65536–65567) writes directly to an AY register. |
| `A2-READ` | ( target tick -- byte ) A speaker read toggles it and returns 0. Reads of 6522 registers 0–3 and 15 return their values. Targets 65536–65567 read AY registers. Other addresses give -21. |
| `A2-TOGGLE` `A2-TOGGLE-EVENT!` | ( tick -- ) One immediate or scheduled access to `$C030`. |
| `A2-AY!` `A2-AY-EVENT!` `A2-AY@` | ( byte reg chip tick -- ) / same / ( reg chip tick -- byte ) Direct AY register writes and reads bypassing the 6522. Chip is 0 or 1. |
| `A2-TO` `A2-RUN` | ( tick -- ) / ( clocks -- ) Advance to an absolute time or by a relative interval. Time cannot move backward. |
| `A2-SAMPLE` | ( -- left right ) Sample the current instant without changing model state. |
| `A2-RENDER` | ( addr frames -- ) Generate frames. The caller supplies frames × 4 bytes. |
| `A2-MAX-FRAMES` | ( -- frames ) Number of frames that fit before the time limit. |
| `A2-SLOW` | Variable. TRUE advances one cycle at a time for comparison. FALSE advances in batches with identical results. Batched advance takes nearly constant time regardless of the interval (about 0.02 seconds for 1 billion cycles). |
| `A2-DEMO-SETUP` `A2-SPEAKER-SETUP` | ( -- ) Set up the demo (slot 4 card and speaker) or the speaker alone. See `tests/audio/apple2-audio-demo.fs`. |
| `A2-STREAM` | ( blocks audible -- ) Play blocks of 512 frames. FALSE synthesizes the signal and then sends zeros. See `tests/audio/apple2-audio-play.fs`. |

To write through the 6522, supply the manual's sequence as writes to CPU addresses. See `A2-DEMO-PSG!` in the demo. An emulator with its own 6522 should first write `$FF` to the model's DDRA and `$07` to DDRB. Otherwise the ports remain inputs and nothing happens. Write to `$Cs00` and `$Cs01` whenever port values change. Alternatively, use `A2-AY!`.

`A2-CHIP!` and other internal words beginning with `A2-`, such as `A2-R@` and `A2-ORB`, let tests inspect state. Time advancement, `A2-RESET`, `A2-SAMPLE`, and reads and writes can all change the selected chip. Always call `A2-CHIP!` before inspecting state with internal words. The statement that `A2-SAMPLE` leaves state unchanged refers to model time, registers, and oscillation.

## Input errors

- -24 indicates a value outside 0–255, an invalid target, register, chip, or slot, a time in the past, a scheduled time before the previous event, or a negative or excessive frame count.
- -21 indicates unsupported access, such as direct AY access without a card or a read outside the speaker and 6522 registers 0–3 and 15.
- -528 means 1024 scheduled events are pending.
- Writes and scheduling check the value and target ranges (-24), time (-24), then direct access without a card (-21). Scheduling then checks queue capacity (-528) and chronological order (-24). Reads check target range (-24), time (-24), then unsupported target (-21). Errors preserve time, state, and scheduled events.
- `A2-RENDER` checks all frames against the time limit before rendering. If they do not fit, it returns -24 without changing anything. Only -9 for invalid destination memory leaves time advanced to the point of failure.

## Verification

The independent Python model in `verify-apple2-audio.py` advances one cycle at a time, stores the speaker output as a sequence of per-cycle states and averages them, evaluates 6522 pins bit by bit, and tracks 16 envelope levels plus half steps. Forth uses a different representation with 32 substeps, accumulated high cycles, and division to count elapsed periods in batches. Python rational arithmetic computes the cycle ratio from 315/22 MHz × 65/912 ÷ 48000 for comparison with the Forth constant.

On 2026-11-22, all the checks below passed on Linux (Ubuntu 26.04.1 LTS, x86_64, Zig 0.17.1) using the executable from `zig build` in a worktree based on `0ae456d` with these changes.

| Check | Coverage |
| --- | --- |
| `verify-apple2-audio.py` (20 groups) | Write decoding for all 65536 addresses with no card and in slot 4, pages for slots 1–7, reads from all 65536 addresses, 2 chips × 16 registers × 256 values, 11 hand calculations for 6522 and AY functions, every read and the final state after 6000 random bus accesses, handwritten expected sequences for 16 envelopes, and hand calculations for division, period 0, period shortening, R13, and pin reset. Also all 64 mixer combinations, hand calculations for speaker averaging, `$C030`–`$C03F` boundaries and ratios, all PCM and state over 4096 frames (no card and slot 4, batched, single-cycle, and split), 900 random register writes and a 54321-cycle jump, long advances without events (up to 3000001 cycles, more than one noise cycle), AY held in reset by pin, same-cycle ordering, atomicity and validation order for 31 errors, full queue and reclamation, and time and frame limits checked by integer search. |
| `verify-apple2-audio-stream.py` (19 cases) | In-memory substitute `PCM-` words checked partial sends, byte-for-byte copies, the first 8 blocks, timeouts, cleanup, and preflight limits. No audible output. |
| `verify-model-common-words.py` (42 cases including 9 for Apple II) | All 6 common words are present. `A2-READ` and `A2-EVENT!` behave like their dedicated counterparts. |
| Silence sent to hardware audio output | The ReleaseFast executable sent zeros for 49152 frames in each of the two demos in `tests/audio/apple2-audio-play.fs` with 0 underruns and handle 0. |

Checks of other configurations (excluding debug, float, audio, or graphics), Windows and Mac comparisons, listening tests, and Ctrl+C stop and replay were then pending under 1180–1182. Windows (1180), Linux (1181), and Mac (1182) have since completed.

### Speed observations

The first implementation underran during silent output. Batch advance fell back to individual steps at noise period 1 (the reset value). We changed it to count elapsed periods by division, switch chips by swapping state, and compute periods at register write time. After review we used the fact that noise returns to its initial state after 131071 updates and a repeating envelope after 64 updates to bound iterations on long advances. Every change was followed by a rerun of all checks above.

The ranges below come from a few diagnostic runs with other applications still running. Times varied by about 30% between runs. The formal measurements in 1180 and 1181 required user approval first.

| Executable | Card and speaker demo, 49152 frames | Speaker alone |
| --- | ---: | ---: |
| ReleaseFast (ZIP configuration) | 0.23–0.32 seconds (about 3–4.5× real time) | 0.03–0.045 seconds (about 23–31×) |
| Default `zig build` (Debug) | 3.0–4.4 seconds (about 0.23–0.34×) | 0.43–0.54 seconds (about 1.9–2.4×) |

The Debug executable cannot keep up with the card demo in real time (85–87 underruns during silent output). Loading the model increases dictionary use from 122880 to 148840 bytes (25960 bytes including the volume table).

## Linux acceptance (1181, 2026-11-22)

Native Ubuntu 26.04.1 LTS (kernel 7.0.0-43-generic, x86_64, Intel Core i7-8700K, outside WSL), Zig 0.17.1. Sigma sends audio to PipeWire (pipewire-pulse) through `pw-play` because `pacat` is absent. These checks excluded direct ALSA output. See the [full measurement record](../measurements/2026-11-22-apple2-audio-linux-acceptance.json) and working files in `.work/1181-linux/`.

### Checks and sizes by configuration

Adding the options below to `zig build -Doptimize=fast -Dcpu=baseline` produced 4 configurations. All 20 groups in `verify-apple2-audio.py` passed and results, including PCM and state fingerprints, matched across all 4 builds and the Debug executable. The 19 cases in `verify-apple2-audio-stream.py` passed on the 3 configurations with audio words.

| Configuration | Extra option | Executable | Comparison | Playback wrapper |
| --- | --- | ---: | --- | --- |
| Normal | None | 2,364,240 bytes | 20 groups passed | 19 cases passed |
| Without debug | `-Ddebug=false` | 2,245,168 bytes | 20 groups passed | 19 cases passed |
| Without float | `-Dfloat=false` | 1,842,840 bytes | 20 groups passed | 19 cases passed |
| Without audio | `-Daudio=false` | 2,211,904 bytes | 20 groups passed | N/A (audio words absent) |

The Forth library leaves executable size unchanged. Dictionary use increased from 122880 to 148840 bytes (25960 bytes) in every configuration.

### Speed

After the user closed other applications and approved measurement, we timed the normal configuration. `measure-apple2-audio.py --measure` ran 6 workloads of 32768 frames each in rotating order, with 7 runs each in separate processes. We took the median of synthesis time alone, excluding preparation, file output, and comparison. Each run checked all PCM data and the final state against the independent model.

| Workload | Description | Per frame | Speed relative to real time |
| --- | --- | ---: | ---: |
| speaker_tone | No card, toggle every 1160 cycles (about 440 Hz) | 731 ns | 28.5× |
| speaker_dense | No card, 4 toggles at 31-cycle intervals per 6 frames | 1436 ns | 14.5× |
| card_chord | Three voices on each of 2 AY chips | 4521 ns | 4.61× |
| card_mix | Tone, noise, envelope, and speaker | 5004 ns | 4.16× |
| card_least_periods | All periods 0 or 1 with active envelope | 5994 ns | 3.48× |
| card_8khz_bus | Write sequence through the 6522 (6 accesses) every 6 frames | 7594 ns | 2.74× |

The 7 runs varied by about ±2% from the median. Synthesis timings exclude the playback wrapper, device, and single-cycle path (`A2-SLOW`).

### Listening and Ctrl+C

`accept-apple2-audio.py` used the normal executable.

| Step | Procedure | Result |
| --- | --- | --- |
| Silent | Synthesize 3 sounds and send zeros | 49152, 98304, and 98304 frames, 0 underruns, handle 0 |
| `--play` | A 440 Hz speaker tone on both channels for about 1 second, a chord from the first AY on the left for about 2 seconds, and a varying-volume low tone and noise from the second AY on the right for about 2 seconds | The user confirmed the sounds matched the description. 0 underruns. |
| `--interrupt` | Press Ctrl+C once in the foreground terminal during a high tone on both channels | The user ran the test twice and confirmed “OK”. Both runs gave `CATCH=-28`, handle 0, subsequent playback of 98304 low-tone frames with 0 underruns, stack depth 0, and exit code 0. |

Neither Sigma nor `pw-play` remained running after Ctrl+C. As in other audio examples, Ctrl+C is caught only during audio waits. These tests did not cover interrupts during synthesis. In other audio examples, the OS terminated the process in that case ([record](PCM_SYNTH_PROTOTYPE.md)).

## Mac acceptance (1182, 2026-11-22)

macOS 27.2.1, arm64 (Apple M5), Zig 0.17.1. Worktree HEAD was `9a1af86fcb04a5d37b97e72821dbdddbfc2b2f1e`. See the [full measurement record](../measurements/2026-11-22-apple2-audio-macos-acceptance.json) and build and run logs in `.work/1182-macos/`.

All 4 ReleaseFast baseline CPU configurations passed 20 independent comparison groups with identical PCM and state results. All 19 playback wrapper cases passed on the 3 audio-enabled configurations. Dictionary use increased from 122880 to 148840 bytes (25960 bytes) in every configuration.

| Configuration | Extra option | Executable | Comparison | Playback wrapper |
| --- | --- | ---: | --- | --- |
| Normal | None | 2,072,824 bytes | 20 groups passed | 19 cases passed |
| Without debug | `-Ddebug=false` | 1,957,896 bytes | 20 groups passed | 19 cases passed |
| Without float | `-Dfloat=false` | 1,605,352 bytes | 20 groups passed | 19 cases passed |
| Without audio | `-Daudio=false` | 1,940,600 bytes | 20 groups passed | N/A (audio words absent) |

The normal configuration ran 6 workloads for 32768 frames each, 7 times. All PCM data and state matched the independent model. Medians follow.

| Workload | Per frame | Speed relative to real time |
| --- | ---: | ---: |
| speaker_tone | 268.25 ns | 77.66× |
| speaker_dense | 522.74 ns | 39.85× |
| card_chord | 1964.69 ns | 10.60× |
| card_mix | 2109.10 ns | 9.88× |
| card_least_periods | 2532.38 ns | 8.23× |
| card_8khz_bus | 2780.88 ns | 7.49× |

During normal playback with `accept-apple2-audio.py`, the user reported no problems with the 440 Hz speaker tone, left AY chord, and right AY volume changes and noise. Ctrl+C stopped playback with `CATCH=-28` and handle 0. The next 98304 frames played with 0 underruns, stack depth 0, and exit code 0. The 3 playback sounds contained 49,152, 98,304, and 98,304 frames, with 0 underruns and handle 0. The audio path reported `AUDIO?=-1`. No Sigma process from the test build remained afterward.

## Windows acceptance (1180, 2026-11-22)

Windows 11 Pro 10.0.26300, x86_64 (AMD Ryzen 7 7700), Zig 0.17.1, Python 3.14.3. The executable was built from `a12b41e`. See the [measurement record](../measurements/2026-11-22-apple2-audio-windows-acceptance.json) and build and run logs in `.work/1180-windows/`.

### Checks and sizes by configuration

All 4 configurations built with `zig build -Doptimize=fast -Dcpu=baseline` plus the options below passed all 20 groups in `verify-apple2-audio.py`. Results, including PCM and state fingerprints, matched across all 4 configurations. The 19 cases in `verify-apple2-audio-stream.py` passed with identical results in all 3 builds with audio words. Results for the 20 groups and 19 cases on the normal build matched Linux (1181).

| Configuration | Extra option | Executable | Comparison | Playback wrapper |
| --- | --- | ---: | --- | --- |
| Normal | None | 2,226,688 bytes | 20 groups passed | 19 cases passed |
| Without debug | `-Ddebug=false` | 2,107,392 bytes | 20 groups passed | 19 cases passed |
| Without float | `-Dfloat=false` | 1,772,032 bytes | 20 groups passed | 19 cases passed |
| Without audio | `-Daudio=false` | 2,084,352 bytes | 20 groups passed | N/A (audio words absent) |

Dictionary use increased from 122880 to 148840 bytes (25960 bytes) in every configuration.

### Speed

After the user reported closing other applications, we measured the normal build as on Linux. `measure-apple2-audio.py --measure` ran 6 workloads of 32768 frames each for 7 iterations in separate processes. We took the median of synthesis time alone. Every run checked all PCM and the final state against the independent model.

| Workload | Per frame | Speed relative to real time |
| --- | ---: | ---: |
| speaker_tone | 383.64 ns | 54.30× |
| speaker_dense | 729.77 ns | 28.55× |
| card_chord | 2446.99 ns | 8.51× |
| card_mix | 2649.26 ns | 7.86× |
| card_least_periods | 3212.89 ns | 6.48× |
| card_8khz_bus | 3577.27 ns | 5.82× |

Across 7 runs, speaker_tone ranged from -3% to +8% of the median and all other workloads stayed within ±5%. Synthesis timings exclude the playback wrapper and device. We did not time the single-cycle path (`A2-SLOW`).

### Listening and Ctrl+C

`accept-apple2-audio.py` used the normal executable. `AUDIO?` returned -1. Output went to the default audio device. The equipment downstream of that device was outside the checks.

| Step | Procedure | Result |
| --- | --- | --- |
| Silent | Synthesize 3 sounds and send zeros | 49152, 98304, and 98304 frames, 0 underruns, handle 0, stack depth 0, exit code 0 |
| `--play` | A 440 Hz speaker tone on both channels for about 1 second, a chord from the first AY on the left for about 2 seconds, and a varying-volume low tone and noise from the second AY on the right for about 2 seconds | The user confirmed “ok”. All 3 sounds had 0 underruns and handle 0. |
| `--interrupt` | Press Ctrl+C once in the foreground Command Prompt window during a high tone on both channels | The user confirmed “ok”. `CATCH=-28`, handle 0, subsequent playback of 98304 low-tone frames with 0 underruns, stack depth 0, and exit code 0. |

No Sigma process remained after any run.

The `--interrupt` result came from a Command Prompt window running `python` directly. In 1 earlier attempt a PowerShell script piped `python` output through `Tee-Object`. After Ctrl+C no `CATCH=` line appeared, no low tone played, and the run was not recorded. We excluded that attempt from acceptance. The reason the pipeline ended was not investigated. Run `--interrupt` without piping output.

## Decisions on adoption

The following points required decisions by the user or consideration under 1140.

On 2026-11-22 the user accepted the recommendations for 1, 3, and 4. Retain the present design, omitting 6522 timers and interrupts, keeping cycle averaging for the speaker unless DC or timbre becomes a listening concern, and retaining channel assignment and volume ratios.

1. **6522 timers and interrupts.** The model omits them. They produce no sound themselves, but some programs use the timers to detect a Mockingboard or play audio under interrupt control. Connecting only this model to a CPU cannot run those programs. Supporting them would require T1, T2, IFR, IER, and reading the interrupt line. An emulator with its own 6522 does not need these additions.
2. **The claim that writes toggle twice.** Each bus access toggles the speaker once. The CPU determines the number of accesses per instruction. A standalone audio model without a CPU cannot specify more.
3. **Speaker waveform.** The output averages cycles (0–4096) without modeling the coupling capacitor or speaker characteristics. The user confirmed “ok” for the 3 sounds in Windows listening tests (1180) and reported no concerns about DC or timbre.
4. **Channels and relative volume.** The speaker feeds both channels, the first AY feeds the left, and the second feeds the right. The ratio is a model choice without measurements.
5. **Moving into the core.** The implementation stays in Forth. Policy 1184 keeps machine-specific models out of the core, so no migration was proposed. The heaviest workload (card_8khz_bus) ran at 5.82× real time on Windows (1180), 2.74× on Linux (1181), and 7.49× on Mac (1182). Task 1140 decided on 2026-11-22 to keep it in Forth without adding core components.
6. **Excluded features.** Task 1140 deferred IIe, IIc, IIgs, PAL, cassette output, speech synthesis chips, and other cards on 2026-11-22. Add machine-specific tasks when an emulator needs them.

## Remaining work

- Tasks 1180 (Windows), 1181 (Linux), and 1182 (Mac) are complete.
- Task 1140 (final decisions on 8 targets) is complete as well. No Apple II audio work remains.
