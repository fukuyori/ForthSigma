# Sound feature research and specification overview

English · [日本語](SOUND_RESEARCH.ja.md) · [Index](README.md)

## Source update during SID implementation (2026-11-20)

The following preserves the initial literature review. For SID 1136 we also checked the data sheet and a 1995 direct measurement report and selected noise output bits 22,20,16,13,11,7,4,2, differing from the earlier Oxyron table. The bit19 update interval, feedback 22 XOR 17 and seed 7FFFF8 also follow that report. The original [R-WAVE]/[OXY] citations trace the earlier investigation and are only part of the current evidence. See [evidence and declared values by item](../development/SID_FORTH.md#references-and-scope) for the current model. No direct hardware tests were performed.

Created 2026-11-07. Research for designing sound features, including retro MSX BASIC-style sound and more advanced audio. Reference machines are MSX, Atari ST, C64, NES and Amiga.

- Each section includes source URLs. “Pending verification” flags points the sources could not establish. “Conjecture” marks inferences.
- No emulator or player code was transcribed, whether GPL (reSID, UAE etc.) or other (MAME, ST-Sound, pt2-clone etc.). Only behavior and values described in comments were consulted. Write forthz independently from behavior documented in public materials.
- Many numbers passed through summaries during web retrieval. Verify values against original sources before implementation.

## 1. Machine comparison

| Item | MSX (AY-3-8910) | Atari ST (YM2149) | C64 (SID) | NES (2A03) | Amiga (Paula) |
|---|---|---|---|---|---|
| Voices | 3 square waves + noise mixed into each | Same as MSX (STE adds 2 PCM channels) | 3 | 2 pulse, 1 triangle, 1 noise, 1 DPCM | 4 PCM |
| Waveforms | 50% square | Same | Triangle, sawtooth, pulse (12-bit width), noise, combinations | Pulse (12.5/25/50/75%), stepped 4-bit triangle, long/short noise, 1-bit differential | Signed 8-bit samples |
| Pitch | 12-bit period, clock/(16×TP) | Same | 16-bit, Fn×clock/2^24 | 11-bit, CPU/(16×(t+1)) | Period, clock/period |
| Volume | 4-bit logarithmic | 4-bit (5-bit envelope), logarithmic | 4-bit master, 8-bit envelope | 4-bit (none for triangle) | 0–64 linear |
| Envelope | 1 shared hardware envelope, 8 shapes | Same (32 levels) | ADSR per voice | Decay (loopable), length counter, sweep | None (software writes) |
| Modulation | None | None (timer-driven volume writes possible) | Ring modulation, hard sync | Sweep | Volume/period modulation (attach) |
| Filter | None | None (STE bass/treble) | State-variable filter (LP/BP/HP, resonance) | Output high-pass and low-pass only | RC low-pass + switchable LED filter |
| Mixer | Logarithmic table | Same | Linear | Nonlinear formula | Fixed stereo (0 and 3 left, 1 and 2 right) |
| Clock | 1.7897725 MHz | 2 MHz | PAL 985248 Hz / NTSC 1022727 Hz | NTSC 1.789773 MHz / PAL 1.662607 MHz | PAL 3546895 Hz / NTSC 3579545 Hz |
| Sequencing | Vertical sync interrupt (50/60 Hz) | 50 Hz (Timer C) | Frame (VBI) or CIA timer | Frame counter (240 Hz steps) | tick = 2.5/BPM seconds (50 Hz at 125 BPM) |
| Music conventions | MML (PLAY) | YM format (register dumps) | SID format (6502 code) | MML (MCK), trackers | MOD (trackers) |

## 2. Implications for forthz

### 2.1 What a common synthesis engine can express

Combinations of the following components can represent the sound of the 5 machines studied.

| Component | Machines |
|---|---|
| Phase accumulator oscillators (variable pulse width, triangle, sawtooth) | SID, NES, AY (fixed 50%) |
| Stepped waveforms (such as 4-bit triangle) and short wavetables | NES triangle, SCC, N163, AHX |
| LFSR noise (17/15/23 bits, machine-specific taps) | AY/YM, NES, SID |
| PCM (signed 8-bit, zero-order hold, looping, 1-bit differential) | Paula, STE, NES DPCM |
| Envelopes including 8 AY shapes, SID ADSR (exponential approximation), NES decay | Various |
| Modulation including ring modulation, hard sync, sweep, volume and period modulation | SID, NES, Paula |
| State-variable filters and first/second-order low-pass and high-pass filters | SID, NES, Amiga |
| Mixers using logarithmic tables, linear mixing, nonlinear NES formulas and fixed stereo | Various |

A machine configuration specifies component counts, value ranges, clocks and mixer. Findings support the earlier proposal of shared components with machine configurations.

### 2.2 Timing

- Chip clocks determine pitch (AY clock/16, SID every cycle). In forthz synthesize directly at output rate (likely 48 kHz), using BLEP-style band limiting at discontinuities such as square wave edges to suppress aliasing. Counting every chip cycle is accurate but expensive.
- Sequencing (note changes or one envelope/macro step) uses frames around 50/60 Hz across machines. Frame-based ticks in forthz allow common handling of MSX PLAY, NES MML macros and MOD ticks.

### 2.3 MSX BASIC behavior that can be reproduced directly

- `PLAY` MML (table under “MSX BASIC sound” in chapter 4), pitch divisor table and duration formula `12000 / (L × T)` ticks.
- Per-part queues and blocking until all data fits. Synchronize 3 voice starts for each PLAY statement.
- Playback status query equivalent to `PLAY(n)`.
- `SOUND` register ranges (top 2 bits of R7 forced).
- `BEEP` tone (1316 Hz, volume 7, 40 ms) and subsequent initialization.

Omitted argument defaults and errors for out-of-range values require checking. Confirmed the duration constant for the 60 Hz Japanese ROM is 14400 (2026-11-17, “MSX MML” in [Decisions](DECISIONS.md)).

### 2.4 Output layer

- Windows research suggested WASAPI (shared, event-driven, default 10 ms) first and waveOut as fallback. Using waveOut alone would take less work with an estimated 20–50 ms delay. The current implementation (8 blocks of 10 ms) measured a median of 160 ms (2027-01-01, Windows 11, default output, 48 kHz, tque 4690). Called `PLAY-TONE` 60 times and used recording timestamps to measure from immediately before the word to waveform onset in a WASAPI loopback recording of mixer output. The 10%–90% range was 151–166 ms. With waveOut alone and the same queue without Sigma, delay was about 147 ms, about 128 ms for 4 blocks and 203 ms for 12 blocks (12 trials each). Most delay comes from queued blocks (about 70 ms) and subsequent Windows processing. Official documentation leaves inclusion of recording-path latency unclear. Device latency downstream of the mixer is excluded.
- Linux reports indicate WSLg may lack ALSA `default`. PulseAudio provides a reliable path. Static musl builds cannot use dlopen, suggesting a pipe to an external command such as `pacat`.
- Avoid locks, allocation and blocking calls on the audio thread. Send commands from Forth via a lock-free queue.

## 3. Decisions requested (revised after research)

1. **Fidelity.** (a) Recreate the character using common components and machine settings, (b) accurately emulate each chip at register level or (c) use (a) with register access only for AY (MSX `SOUND`). Recommend (c). Accurate SID combined waveforms and 6581 filtering require measured tables, making (b) difficult given available documentation.
2. **Additional audio hardware.** Decide which to include among SCC (small effort), OPLL (FM, substantial effort), STE PCM and NES expansion audio such as VRC6.
3. **Music files.** Include MOD and YM playback? YM needs LHA decompression. Recommend excluding SID files because they require 6502 emulation.
4. **Output layer.** Start with WASAPI or waveOut for Windows? Allow pipes to external commands on static Linux builds?
5. **MSX compatibility.** Reproduce blocking `PLAY` until all data fits in the queue? Also provide a nonblocking version for games?
6. **`PLAY` arguments.** How to pass 3 strings? Possibilities include single-voice `PLAY` plus `PLAY2` and `PLAY3`, or passing a count last.
7. **Dictionary persistence.** Is it acceptable to exclude instrument definitions etc. from `SAVE` and `SAVESYS` as recommended?

---

## 4. Research details by machine

## AY-3-8910 / YM2149 (MSX and Atari ST PSG)

Update 2026-11-20. Confirmed ST 2 MHz in Atari Corporation's Engineering Hardware Specification (1986), section 4.1. Read Yamaha original PDF pages 7/8. The [YM2149 audit](../development/YM2149_FORTH.md) summarizes the model, references and measurements. The following historical research predates verification of Atari primary sources. Generated the 32 coefficients independently using an ideal 1.5 dB table, distinct from exact hardware DAC values. See the new document for conventions including LFSR and period 0.


Sources include [GI-DS] GI AY-3-8910 data sheet http://map.grauw.nl/resources/sound/generalinstrument_ay-3-8910.pdf, [YM-DS] Yamaha YM2149 data sheet http://www.ym2149.com/ym2149.pdf, [TH] MSX2 Technical Handbook chapter 5 https://github.com/Konamiman/MSX2-Technical-Handbook/blob/master/md/Chapter5a.md, [RB] The MSX Red Book https://github.com/gseidler/The-MSX-Red-Book/blob/master/the_msx_red_book.md, [MAME] ay8910.cpp/.h comments (BSD-3) https://github.com/mamedev/mame/blob/master/src/devices/sound/ay8910.cpp, [WIKI-PLAY] https://www.msx.org/wiki/PLAY, [WIKI-PLAYF] https://www.msx.org/wiki/PLAY(), [WIKI-SOUND] https://www.msx.org/wiki/SOUND, [WIKI-BEEP] https://www.msx.org/wiki/BEEP, differences https://maidavale.org/blog/ay-ym-differences/

### Registers [GI-DS][YM-DS][TH]

| Reg | Contents | Bits |
|---|---|---|
| R0/R1, R2/R3, R4/R5 | Tone period for ch A/B/C | Low 8 + high 4 = 12-bit TP |
| R6 | Noise period | 5 bits |
| R7 | Mixer and I/O | Bits 0-2 tone A/B/C, bits 3-5 noise A/B/C (0 enables), bits 6/7 port A/B direction (1 output) |
| R8/R9/R10 | Volume | Bits 3-0 fixed volume, bit4 = 1 envelope |
| R11/R12 | Envelope period | 16 bits (R11 low) |
| R13 | Envelope shape | CONT ATT ALT HOLD |
| R14/R15 | I/O ports | |

### Frequencies [GI-DS][YM-DS][TH]

- Tone frequency f = clock / (16 × TP). On MSX, 111860.78 / TP Hz (TP 1–4095).
- Noise frequency f = clock / (16 × NP) (NP 1–31).
- Envelope frequency f = clock / (256 × EP). On MSX, 1 cycle = 143.03493 × EP µs. AY has 16 steps per cycle and YM 32 (same duration).
- Period 0 acts as 1 for tone and noise and half of 1 for envelope [MAME] (absent from data sheets).
- Clocks are MSX 1.7897725 MHz [TH][RB], Atari ST 2 MHz (YM format documentation and ST-Sound. Atari primary source pending at the time, later checked).

### Mixer [MAME]

- Output = (tone | tone disabled) & (noise | noise disabled). Disabling both gives constant 1, directly outputting the volume register (used for digital drums).

### Envelope shapes (R13)

| R13 | Waveform |
|---|---|
| 0–3, 9 | `\___` Falls once and stays at 0 |
| 4–7, 15 | `/___` Rises once then falls to 0 |
| 8 | `\\\\` Repeating falling sawtooth |
| 10 | `\/\/` Triangle (from below) |
| 11 | `\¯¯¯` Falls then stays at maximum |
| 12 | `////` Repeating rising sawtooth |
| 13 | `/¯¯¯` Rises and stays at maximum |
| 14 | `/\/\` Triangle (from above) |

Writing R13 restarts the envelope.

### Noise and DAC

- Noise uses a 17-bit LFSR, input = bit0 XOR bit3, output bit0, initial value 1 ([MAME] comments report confirmation on AY and YM hardware).
- The DAC is logarithmic. AY measurements follow (Matthew Westcott, public domain, cited in [MAME], voltage including DC offset).

| L | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| V | 1.147 | 1.162 | 1.169 | 1.178 | 1.192 | 1.213 | 1.238 | 1.299 | 1.336 | 1.457 | 1.573 | 1.707 | 1.882 | 2.06 | 2.32 | 2.58 |

- Approximation vol(i) = exp(i/2 − 7.5) ([MAME], about 4.3 dB per step).
- Normalized YM2149 values from the data sheet diagram are 15 = 1, 14 = .707, 13 = .5, 12 = .354, 11 = .25, 10 = .177, 9 = .125 (about −3 dB per step). The 5-bit envelope fills gaps in approximately −1.5 dB steps. Values below 9 are illegible (an ideal table in 1.5 dB steps was later adopted instead of measured values).
- Measured AY step ratios vary, disagreeing with YM's 3 dB per step (source discrepancy).

### Differences between YM2149 and AY [YM-DS]

| Item | AY-3-8910 | YM2149 |
|---|---|---|
| Envelope | 16 steps | 32 steps |
| Pin 26 | TEST | /SEL (Low halves clock to 1/2) |
| Clock | 1–2 MHz | 1–4 MHz (maximum 2 MHz with /SEL High) |
| DC offset | About 0.2 V | About 2 V |
| Unused bit readback | 0 | Value written (MAME lists as unknown) |

## MSX BASIC sound

### SOUND reg, val [WIKI-SOUND][RB]

- R14, R15 and the top 2 bits of R7 cannot be changed (R7 bits 7/6 always forced to 10 for I/O protection).
- Ranges are R0/2/4 0–255, R1/3/5 0–15, R6 0–31, R7 128–191, R8–10 0–16 (16 selects envelope), R11/R12 0–255, R13 0–15. A register number of 14 or higher or a value above 255 gives `Illegal function call`. Individual register ranges are unchecked. Only the upper 2 bits of R7 are forced to 10 (verified 2026-12-31 against ROM disassembly documentation and the Red Book).
- Initialization (GICINI) sets R0 = 55h, R7 = B8h, R11 = 0Bh, others 0 [TH].

### BEEP [RB][WIKI-BEEP]

- Plays 1316 Hz (E in O6) at volume 7 for 40 ms. GICINI then initializes PSG and PLAY work areas, restoring MML defaults. MSX2 onward supports `SET BEEP instrument,volume` (each 1–4).

### PLAY [RB][WIKI-PLAY]

- `PLAY A$[,B$[,C$]]` (4 or more gives Syntax error). Extension `PLAY #n,...` (#2/#3 use MSX-MUSIC FM).

| Command | Meaning | Range | Initial value |
|---|---|---|---|
| A–G[+#-][length][.] | Note. B+ and C- also allowed | Length 1–64 | L value |
| `.` | Length × 1.5 (repeatable) | | |
| O n | Octave | 1–8 | 4 |
| L n | Default length | 1–64 | 4 |
| T n | Tempo (quarter notes/minute) | 32–255 | 120 |
| V n | Volume (disable envelope) | 0–15 | 8 |
| R n | Rest | 1–64 | 4 |
| N n | Note number (0 rest) | 0–96 | Required |
| S n | Envelope shape | 0–15 | 0 |
| M n | Envelope period | 1–65535 | 255 |
| `<` `>` | Octave ∓1 | | |
| X variable; | Expand string variable as MML | | |
| =variable; | Variable as numeric argument | | |

- Convert lowercase to uppercase. Unlisted characters give Illegal function call. Numeric arguments cannot contain expressions.
- Omitted arguments use fixed defaults (`O4` `L4` `T120` `V8` `R4` `M255` `S1`) regardless of previous values. `N` requires its argument (verified 2026-12-31 against ROM disassembly documentation and the Red Book). Sigma defaults `S` to `S0`. Shapes 0–3 sound identical.
- V and S write the same byte. The latest wins. S rewrites R13 on each note, restarting the envelope.
- Pitch divisors in O1 are C = 3421, C+ = 3228, D = 3047, D+ = 2876, E = 2715, F = 2562, F+ = 2419, G = 2283, G+ = 2155, A = 2034, A+ = 1920, B = 1812. Halve each octave [RB]. A in O4 = 254 (about 440.4 Hz) [TH].
- Duration ticks = 12000 / (L × T), × 1.5 per dot, with values below 5 raised to 5. L4 and T120 give 25 ticks = 0.5 seconds at 50 Hz [RB] (UK ROM). The Japanese 60 Hz ROM uses 14400, giving L4 and T120 the same duration of 30 ticks = 0.5 seconds at 60 Hz (verified 2026-11-17 using ROM constant at 7754h).
- Each voice queues 128 bytes. MML enters as 3/5/7-byte packets. If space runs out, processing waits for room, so **PLAY may block until all data fits in the queues**. Once queued, it returns without waiting for playback to finish.
- Synchronization starts the next PLAY group together only after all 3 voices stop, aligning the 3 voices at each statement.
- Playback advances on vertical sync interrupts (every 20 ms on UK machines). CTRL-STOP stops it.

### PLAY(n) [WIKI-PLAYF]

- n = 0 queries all voices, 1–3 individual parts. Returns −1 during playback and 0 when finished. Immediately after PLAY it returns −1.

## MSX expansion audio overview

- Konami SCC (http://web.archive.org/web/2012id_/http://bifi.msxnet.org/msxnet/tech/scc.html) offers 5 wavetable voices (32 bytes, signed 8-bit), 12-bit periods, 4-bit volume and no envelope. ch4 and ch5 share waveforms (independent on SCC+). f = 3579545 / (32 × (TP+1)).
- MSX-MUSIC / YM2413 OPLL (https://bitsavers.mirrorservice.org/components/yamaha/YM2413_198604.pdf) offers 2-operator FM with 9 melodic voices or 6 melodic + 5 rhythm. Includes 15 presets + 1 user instrument (1 at a time). Accurate synthesis is substantial work requiring internal EG, phase and log sine tables among other elements.

## Atari ST

Sources include Dosound/Giaccess https://freemint.github.io/tos.hyp/en/xbios_interface.html, https://st-news.com/issues/st-news-volume-2-issue-3/education/the-xbios-dosound-function, YM format http://leonard.oxg.free.fr/ymformat.html, STE DMA https://discmaster.textfiles.com/view/22208/VECTRONIX2.iso/FILES_01/STE_ADRE.LZH/STEPROGR.DOC

- YM2149 (2 MHz). Select and read at $FF8800, write at $FF8802. Port A controls disks and printers.
- Dosound (XBIOS 32) uses `00–0F data` to write a register, `80 data` for a temporary register, `81 reg inc end` to repeatedly write the temporary register and add inc each tick until end, `82 n` to wait n ticks (0 terminates). Ticks run at 50 Hz.
- Giaccess (XBIOS 28) reads/writes registers.
- MFP timer techniques (clock 2,457,600 Hz, ÷4–÷200, 8-bit count)
  - Digital drums write samples at timer intervals to the volume of a voice with tone and noise disabled.
  - SID voice toggles volume between 0 and maximum by timer and multiplies by a square wave (C64-style sound).
  - Sinus-SID uses a 4-bit sine wave as a digital drum.
  - Sync-Buzzer repeatedly restarts the envelope with timer writes to R13.
- STE DMA sound uses signed 8-bit stereo (high byte left) or mono, 6258 / 12517 / 25033 / 50066 Hz, one-shot or looped, with double-buffered start/end addresses. LMC1992 controls volume (−80 to 0 dB), bass and treble (±12 dB) and YM mixing.
- YM format (YM2!–YM6!) dumps registers at 50 Hz (YM5/YM6 use 16 bytes/frame). Header includes clock, frame rate, loop position and digital drums. YM6 supports 2 effects per frame (SID, digital drums, Sinus-SID, Sync-Buzzer). Most public files use LHA compression.

## C64 SID (MOS 6581 / 8580)

Sources include [DS] MOS 6581 data sheet http://www.6502.org/documents/datasheets/mos/mos_6581_sid.pdf, [YAN] Bob Yannes interview https://landley.net/history/mirror/commodore/yannes.html, [WIKI-C64] https://www.c64-wiki.com/wiki/SID, [WP] https://en.wikipedia.org/wiki/MOS_Technology_6581, [OXY] https://www.oxyron.de/html/registers_sid.html, [R-ENV] https://docs.rs/resid-rs/latest/src/resid/envelope.rs.html, [R-ENV-OLD] https://sources.debian.org/src/lmms/0.4.10-2.3/plugins/sid/envelope.cc, [R-WAVE] https://docs.rs/resid-rs/latest/src/resid/wave.rs.html, [R-FLT] https://sources.debian.org/src/lmms/0.4.10-2.3/plugins/sid/filter.cc, [R-VOICE] https://sources.debian.org/src/lmms/0.4.10-2.3/plugins/sid/voice.cc, [CH20] https://gist.github.com/munshkr/30f35e39905e63876ff7, [HVSC] https://www.hvsc.c64.org/download/C64Music/DOCUMENTS/SID_file_format.txt
For reSID derivatives (GPL), consulted only behavior and values in comments without reading code.

### Registers ($D400–$D41C) [DS]

Voice 1 (voice 2 at +7, voice 3 at +14)

| Offset | Name | Contents |
|---|---|---|
| $00/$01 | FREQ LO/HI | 16-bit frequency |
| $02/$03 | PW LO/HI | 12-bit pulse width |
| $04 | CONTROL | NOISE PULSE SAW TRI TEST RING SYNC GATE (bit7→0) |
| $05 | AD | Attack (high 4) / Decay (low 4) |
| $06 | SR | Sustain (high 4) / Release (low 4) |

| Addr | Name | Contents |
|---|---|---|
| $D415/$D416 | FC LO/HI | 11-bit cutoff (low 3 bits of LO + 8 bits HI) |
| $D417 | RES/FILT | RES (high 4), FILT EX, FILT3, FILT2, FILT1 |
| $D418 | MODE/VOL | 3OFF, HP, BP, LP, VOL (low 4) |
| $D419/$D41A | POTX/POTY | Paddle (read) |
| $D41B | OSC3 | Upper 8 bits of oscillator 3 (read) |
| $D41C | ENV3 | Voice 3 envelope (read) |

- SYNC and RING sources are voice 1 ← oscillator 3, voice 2 ← 1, voice 3 ← 2.
- PW duty = PW / 40.95 %. Values 0 and $FFF give constant DC. $800 gives 50%.
- Filter modes add (LP + HP gives a notch). 3OFF silences unfiltered voice 3 for use solely as a modulation source. VOL has 16 linear levels.

### Oscillators

- Add FREQ to a 24-bit phase accumulator each cycle. Fout = Fn × Fclk / 16777216 [DS].
- Clocks are PAL ≈ 985248.6 Hz (17734475/18), NTSC ≈ 1022727.3 Hz (14318182/14) [OXY].
- Waveforms (12-bit) [YAN][R-WAVE]
  - Sawtooth uses the upper 12 bits.
  - Triangle inverts the lower 11 bits if MSB is 1 and shifts left 1 bit.
  - Pulse compares the upper 12 bits against PW to produce all 0 or all 1. Sources disagree on direction. reSID gives all 1 when the upper 12 bits ≥ PW. Other descriptions reverse this. Sigma adopts reSID's direction by convention without hardware measurements.
  - Noise uses a 23-bit LFSR (bit22 XOR bit17 → bit0, left shift) [OXY], clocked by accumulator bit19 [R-WAVE]. Source numbering of the 8 output bits differs by 2 ([R-WAVE] 22,20,16,13,11,7,4,2 / [OXY] 20,18,14,11,9,5,2,0). Conflicting sources and lack of hardware measurements prevent establishing which is correct.
- TEST holds the accumulator at 0. Clearing it sets LFSR to 0x7FFFF8 [R-WAVE].
- Hard sync resets the destination to 0 in the cycle when the source MSB changes 0→1 [R-WAVE].
- Ring modulation replaces the triangle MSB with its own MSB XOR the source MSB [R-WAVE].
- Combined waveforms are described as logical AND in the data sheet, but actual values differ from simple AND. reSID uses separate measured tables for 6581/8580. Combining noise with another waveform fills the LFSR with 0 and silences it [DS][YAN].

### ADSR [DS][R-ENV][R-ENV-OLD]

- 8-bit up/down counter. Attack is linear. Decay/Release approximate exponentials with linear segments.

| Value | Attack | Decay/Release | Period (cycles) |
|---|---|---|---|
| 0 | 2 ms | 6 ms | 9 |
| 1 | 8 ms | 24 ms | 32 |
| 2 | 16 ms | 48 ms | 63 |
| 3 | 24 ms | 72 ms | 95 |
| 4 | 38 ms | 114 ms | 149 |
| 5 | 56 ms | 168 ms | 220 |
| 6 | 68 ms | 204 ms | 267 |
| 7 | 80 ms | 240 ms | 313 |
| 8 | 100 ms | 300 ms | 392 |
| 9 | 250 ms | 750 ms | 977 |
| 10 | 500 ms | 1.5 s | 1954 |
| 11 | 800 ms | 2.4 s | 3126 |
| 12 | 1 s | 3 s | 3907 |
| 13 | 3 s | 9 s | 11720 |
| 14 | 5 s | 15 s | 19532 |
| 15 | 8 s | 24 s | 31251 |

- Divisors for exponential approximation are 1 at envelope value 255, 2 at 93, 4 at 54, 8 at 26, 16 at 14, 30 at 6 and 1 at 0.
- Sustain has 16 effective levels $00, $11, …, $FF.
- At 0 the counter stops until Attack.
- ADSR bug. State changes preserve the rate counter (15 bits, older description 16 bits). If already beyond the new period it counts to 0x8000 before wrapping. Envelope stalls up to about 33 ms. A “hard restart” workaround clears gate about 2 frames before the next note, writes ADSR $0000 or $0F00 and restores target values at onset. Some playback routines also write $09 in the first frame to reset the oscillator (checked in documentation 2026-12-31).

### Filter [DS][YAN][R-FLT][WP]

- State-variable filter with 2 integrators. LP/HP 12 dB/oct, BP 6 dB/oct. Resonance uses 4 bits.
- Data sheet describes linear 11-bit FC but gives conflicting ranges on different pages (30 Hz–10 kHz / 30 Hz–12 kHz).
- Hardware 6581 (470 pF) has a nonlinear tanh-like response over about 220 Hz–18 kHz with large unit variation and distortion. 8580 is nearly linear over about 30 Hz–12 kHz with strong resonance.
- The reSID model approximates Q ≈ 0.707 + res/15.
- On 6581, output DC offset makes VOL changes act as 4-bit samples for digital playback. This effect is weaker on 8580 [CH20].

### Output and 6581/8580 differences

- Waveform D/A (12-bit) → envelope multiplying D/A (8-bit) → filter or direct → master volume (4-bit) [YAN].
- Measured 6581 voice zero is asymmetric around 0x380 versus ideal 0x800. The 8580 lacks offset [R-VOICE].

| Item | 6581 | 8580 |
|---|---|---|
| Supply | 12 V (NMOS) | 9 V (HMOS-II) |
| Filter capacitor | 470 pF | 22 nF |
| Cutoff | Nonlinear, wide unit variation | Nearly linear |
| Combined waveforms | Quiet, muddy | Loud, clear |
| DC offset / $D418 digital playback | Present / loud | Nearly absent / quiet |

### SID files (PSID/RSID) [HVSC]

- Big-endian header includes magicID, version (1–4), dataOffset, load/init/play addresses, song count, starting song, speed, name/author/released (32 bytes each) and flags (PAL/NTSC clock, SID model). Playback requires CPU emulation because files include 6502 code (reference only).

### Unresolved points and discrepancies

Conflicting sources or the need for hardware measurements prevent settling noise output bits, rate counter width, filter range, pulse comparison direction and waveform × envelope formula. Documentation checked on 2026-12-31 established the hard restart procedure and pulse value under TEST (0xFFF per reSID comments). The C64 Programmer's Reference Guide was not consulted.

## NES / Famicom (2A03 NTSC / 2A07 PAL) APU

Main source is NESdev Wiki (retrieved 2026-11-07). No emulator source was consulted.

### Clocks (https://www.nesdev.org/wiki/Cycle_reference_chart)

| System | Master clock | Divider | CPU | Frame |
|---|---|---|---|---|
| NTSC (2A03) | 21.477272 MHz | ÷12 | 1.789773 MHz | 60.00 Hz |
| PAL (2A07) | 26.601712 MHz | ÷16 | 1.662607 MHz | 50.00 Hz |
| Dendy | 26.601712 MHz | ÷15 | 1.773448 MHz | 59.46 Hz |

APU cycle = 2 CPU cycles.

### Registers (https://www.nesdev.org/wiki/APU)

| Address | ch | Bits | Meaning |
|---|---|---|---|
| $4000/$4004 | Pulse1/2 | `DDLC VVVV` | D=duty, L=envelope loop and length halt, C=constant volume, V=volume or envelope period |
| $4001/$4005 | Sweep | `EPPP NSSS` | E=enable, P=period, N=negate, S=shift |
| $4002/$4006 | Timer lo | `TTTT TTTT` | |
| $4003/$4007 | Len/Timer hi | `LLLL LTTT` | Write restarts envelope and resets phase |
| $4008 | Triangle | `CRRR RRRR` | C=length halt and linear counter control, R=reload value |
| $400A/$400B | Tri timer | | Writing $400B sets the linear counter reload flag |
| $400C | Noise | `--LC VVVV` | |
| $400E | Noise | `M--- PPPP` | M=short period mode, P=period index |
| $400F | Noise len | `LLLL L---` | |
| $4010 | DMC | `IL-- RRRR` | IRQ, loop, rate |
| $4011 | DMC | `-DDD DDDD` | Set 7-bit output level directly |
| $4012 | DMC | Address = $C000 + A×64 | |
| $4013 | DMC | Length = L×16 + 1 bytes | |
| $4015 W/R | Status | `---D NT21` / `IF-D NT21` | Enable channels/read status |
| $4017 | Frame | `MI-- ----` | M=mode (4-step/5-step), I=IRQ inhibit |

### Pulse (https://www.nesdev.org/wiki/APU_Pulse)

- f = f_CPU / (16 × (t+1)), with 11-bit t.
- Duty (8 steps in output order) uses 0 = `01000000` (12.5%), 1 = `01100000` (25%), 2 = `01111000` (50%), 3 = `10011111` (75%).
- Silence occurs with sequencer output 0, target sweep period > $7FF, length counter 0 or t < 8.
- Envelope (https://www.nesdev.org/wiki/APU_Envelope) runs each quarter frame (about 240 Hz NTSC). Start decay at 15 and decrement by 1 every V+1 updates. At 0 with L=1 return to 15. C=1 uses V directly as volume.
- Sweep (https://www.nesdev.org/wiki/APU_Sweep) uses change = period >> S. Pulse1 negates by 1's complement (−c−1), Pulse2 by 2's complement (−c). Update each half frame. Mute when target > $7FF even at E=0. A claim of 96 Hz PAL half frames lacks supporting evidence. The same Wiki's period table gives about 100 Hz for 4-step and 80 Hz for 5-step by calculation.
- Length counter table (decrement by 1 per half frame)

| idx | Value | idx | Value | idx | Value | idx | Value |
|---|---|---|---|---|---|---|---|
| $00 | 10 | $08 | 160 | $10 | 12 | $18 | 192 |
| $01 | 254 | $09 | 8 | $11 | 16 | $19 | 24 |
| $02 | 20 | $0A | 60 | $12 | 24 | $1A | 72 |
| $03 | 2 | $0B | 10 | $13 | 18 | $1B | 26 |
| $04 | 40 | $0C | 14 | $14 | 48 | $1C | 16 |
| $05 | 4 | $0D | 12 | $15 | 20 | $1D | 28 |
| $06 | 80 | $0E | 26 | $16 | 96 | $1E | 32 |
| $07 | 6 | $0F | 14 | $17 | 22 | $1F | 30 |

### Triangle (https://www.nesdev.org/wiki/APU_Triangle)

- 32 steps, 4 bits, 15,14,…,0,0,1,…,15. f = f_CPU / (32 × (t+1)) (1 octave below pulse for the same t).
- No volume control. Advance only when linear counter (quarter frame) and length counter are both nonzero. Hold value when stopped.
- Period 0 gives ultrasound (55.9 kHz), outputting the average value (a source of pops).

### Noise (https://www.nesdev.org/wiki/APU_Noise)

- 15-bit LFSR, initial value 1. feedback = bit0 XOR (bit6 for M=1, bit1 for M=0). Shift right and insert into bit14.
- Period is 32767 steps for M=0 and 93 or 31 steps for M=1. Output 0 when bit0 = 1.
- Period table (CPU cycles)

| P | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | A | B | C | D | E | F |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| NTSC | 4 | 8 | 16 | 32 | 64 | 96 | 128 | 160 | 202 | 254 | 380 | 508 | 762 | 1016 | 2034 | 4068 |
| PAL | 4 | 8 | 14 | 30 | 60 | 88 | 118 | 148 | 188 | 236 | 354 | 472 | 708 | 944 | 1890 | 3778 |

### DMC (https://www.nesdev.org/wiki/APU_DMC)

- 1-bit differential coding. A 1 adds +2 if below 126, a 0 adds −2 if above 1. Output level is 7-bit (0–127). Read LSB first.
- Loop and IRQ (when ending without looping). Repeated $4011 writes allow PCM playback.
- Rates (CPU cycles/bit)

| R | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | A | B | C | D | E | F |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| NTSC | 428 | 380 | 340 | 320 | 286 | 254 | 226 | 214 | 190 | 160 | 142 | 128 | 106 | 84 | 72 | 54 |
| PAL | 398 | 354 | 316 | 298 | 276 | 236 | 210 | 198 | 176 | 148 | 132 | 118 | 98 | 78 | 66 | 50 |

NTSC R=F gives about 33.1 kHz and R=0 about 4.18 kHz.

### Frame counter (https://www.nesdev.org/wiki/APU_Frame_Counter)

- Q (quarter) updates envelope and linear counter. H (half) updates length counter and sweep.
- 4-step (NTSC, APU cycles) 3728.5 Q / 7456.5 Q+H / 11185.5 Q / 14914.5 Q+H and IRQ. IRQ period is 29830 CPU cycles (PAL 33254).
- 5-step sequence 3728.5 Q / 7456.5 Q+H / 11185.5 Q / 14914.5 none / 18640.5 Q+H, no IRQ.
- The current Wiki identifies .5 as the second half (PUT) of an APU cycle (checked 2026-12-31). The 5-step sequence uses CPU cycles 7457, 14913, 22371, 29829 and 37281, matching `include/nes-apu.fs`.

### Mixer (https://www.nesdev.org/wiki/APU_Mixer)

- `pulse_out = 95.88 / (8128 / (p1 + p2) + 100)`
- `tnd_out = 159.79 / (1 / (t/8227 + n/12241 + d/22638) + 100)` (0 if the inner denominator sum is 0)
- Table approximations use `pulse_table[n] = 95.52 / (8128.0/n + 100)` (31 entries) and `tnd_table[n] = 163.67 / (24329.0/n + 100)` (203 entries, n = 3t + 2n + d).
- Linear approximations use `0.00752*(p1+p2)` and `0.00851*t + 0.00494*n + 0.00335*d`.
- NES output filtering uses first-order high-pass at 90 Hz and first-order low-pass at 14 kHz. Famicom uses first-order high-pass at 37 Hz. A 440 Hz high-pass appears in an older mirrored Wiki but is absent from the current version (source discrepancy).

### Famicom expansion audio (NESdev Wiki pages for individual chips)

- VRC6 has 2 pulse voices (duty 1/16–8/16, 4-bit volume) and 1 sawtooth.
- VRC7 has 6 voices of YM2413-derived FM, 15 fixed instruments + 1 user instrument, no rhythm.
- FDS has 1 wavetable voice with 64 steps × 6 bits, FM-like pitch changes via modulation table and a volume envelope.
- MMC5 has 2 pulse voices without sweep and 1 8-bit PCM channel.
- Namco 163 has up to 8 voices with 4-bit wavetable memory (shared 128-byte RAM). Multiplexed output causes 14.9 kHz switching noise at 8 voices.
- Sunsoft 5B is equivalent to YM2149F (used only in Gimmick!).
- https://www.nesdev.org/wiki/Expansion_audio returned 404 and could not be retrieved.

### NES MML and trackers

- MCK/PPMCK (https://wikiwiki.jp/mck/MML%E3%83%AA%E3%83%95%E3%82%A1%E3%83%AC%E3%83%B3%E3%82%B9) uses `t` `l` `o` `v` `q` `D` (detune), `s` (hardware sweep). Macros include `@n={…}` (duty sequence), `@v` (volume sequence), `@EP` (pitch offset sequence), `@EN` (note offset sequence), `@MP` (software LFO). The loop starts after `|`. Also supports `@DPCM`, loop `L` and `[ … | … ]n`. Sources disagree on whether `@MP` takes 3 or 4 arguments.
- FamiTracker (https://dn-programming-core-management.github.io/Dn-help/hlp/2a03.htm) instruments contain frame-stepped sequences (volume, arpeggio, pitch, duty). Each has a loop point `|` and release point `/`.
- A common pattern uses per-frame values + loop point + release point consistently for volume, duty, pitch and note sequences.

## Amiga Paula and ProTracker MOD format

Implementation update 2026-11-20. The following preserves initial research. Checked HRM chapter 5 and appendices A/B to verify AUD0–3 IRQ bits 7–10, VOL bit6 giving 64, ADKCON attach assignments and PAL minimum 123. Estimates and pending items below reflect that earlier stage. For current model rules and omitted Agnus/pipeline details see the [Paula contract](../development/PAULA_FORTH.md).

Sources include [A] Amiga Hardware Reference Manual chapter 5 https://www.amigarealm.com/computing/knowledge/hardref/ch5.htm, [A2] volume section https://scratch.grimore.org/HARDWARE_MANUAL_GUIDE/node00dc.html, [B] appendix B https://sblive.w10.site/ZX-Spectrum/AMIGAHardware/APPENDIXB.html, [C] ADKCON https://amigadev.grimore.org/Hardware_Manual_guide/node0194.html, [D] Free Pascal Amiga constants https://www.freepascal.org/daily/packages/amunits/hardware/, [E] pt2-clone pt2_paula.c comments (BSD-3) https://raw.githubusercontent.com/8bitbubsy/pt2-clone/master/src/pt2_paula.c, [G] https://forum.renoise.com/t/disabling-amiga-internal-filter/46412, [H] https://www.aes.id.au/modformat.html, [I] FMODDOC https://resources.openmpt.org/resources/FMODDOC.txt, [J] https://wiki.openmpt.org/Manual:_Effect_Reference, [K] https://wiki.openmpt.org/Development:_Test_Cases/MOD, [L] AHX http://ftp.modland.com/pub/documents/format_documentation/Abyss%27%20Highest%20eXperience%20(.ahx).txt

### Registers (offsets from $DFF000) [B]

| Register | ch0 | ch1 | ch2 | ch3 | Contents |
|---|---|---|---|---|---|
| AUDxLCH/LCL | 0A0/0A2 | 0B0/0B2 | 0C0/0C2 | 0D0/0D2 | Start address (chip RAM, word-aligned) |
| AUDxLEN | 0A4 | 0B4 | 0C4 | 0D4 | Length in words |
| AUDxPER | 0A6 | 0B6 | 0C6 | 0D6 | Period (clocks/sample) |
| AUDxVOL | 0A8 | 0B8 | 0C8 | 0D8 | Volume 0–64 |
| AUDxDAT | 0AA | 0BA | 0CA | 0DA | Data (2 samples) |

- DMACON (096) uses bit15 SET/CLR, bit9 DMAEN, bits 0–3 AUD0EN–AUD3EN [A].
- ADKCON (09E) modulation bits are bit7 USE3PN, 6 USE2P3, 5 USE1P2, 4 USE0P1, 3 USE3VN, 2 USE2V3, 1 USE1V2, 0 USE0V1 [C][D] (some inferred from ordering).
- INTENA/INTREQ use AUD0 = bit7, AUD3 = bit10 [D]. AUD1 = 8 and AUD2 = 9 were inferred (later verified).

### Behavior

- Signed 8-bit samples, 2 samples per 1 word, high byte first [A].
- Frequency = clock / period. Clocks are NTSC 3,579,545 Hz, PAL 3,546,895 Hz [A]. Period 428 gives PAL 8287.14 Hz, NTSC 8363.42 Hz [I].
- Minimum period is NTSC 124, PAL 123 (DMA limit 28,867 samples/second) [A]. pt2-clone clamps values below 113 to 113 and treats period 0 as 65536 [E] (sources differ).
- Volume 0–64 is proportional to amplitude, 64 = 0 dB, 32 = −6.0 dB, 1 = −36.1 dB [A2]. HRM describes 6 bits while giving maximum 64, a discrepancy.
- Fixed stereo routes ch0 and ch3 left, ch1 and ch2 right [A].
- Modulation (attach) silences the source channel and uses its data to change volume (bits 6–0) or period (16 bits) of the next channel [A].
- DMA copies LC/LEN internally at playback start and immediately interrupts. LC/LEN changes there take effect in the next segment. Otherwise the same segment repeats [A]. Period applies on the next read and volume at sampling [E].
- Typical MOD playback plays the entire sample once, then rewrites pointers to the loop segment [K].

### Output filters

| Item | pt2-clone [E] | Forum [G] |
|---|---|---|
| A500 fixed RC low-pass | About 4421 Hz, 6 dB/oct | 4900 Hz |
| LED filter (switchable) | Second-order Sallen-Key, about 3091 Hz, Q≈0.66 | 3275 Hz, 12 dB/oct Butterworth |
| A1200 fixed filter | About 34.4 kHz (effectively absent) | Effectively absent |
| High-pass | About 5.1 Hz (A500), 5.3 Hz (A1200) | |

- LED filter switching shares the power LED brightness control bit, used by MOD E0x [A].
- Hold each sample unchanged for the period without interpolation (zero-order hold). Amiga Hardware Reference Manual chapter 5 says the next sample is fetched each period and the previous value remains at the D/A output until a new one arrives (without the term “zero-order hold”, checked 2026-12-31).

### MOD format [H][I]

| Offset | Size | Contents |
|---|---|---|
| 0 | 20 | Song title |
| 20 | 30×31 | Sample headers |
| 950 | 1 | Song length (1–128) |
| 951 | 1 | Restart (conventionally 127) |
| 952 | 128 | Order table |
| 1080 | 4 | Signature ("M.K.", "M!K!", "FLT4", "4CHN"/"6CHN"/"8CHN"). If absent, 15-sample format |
| 1084 onward | | Patterns followed by samples |

- Sample header (30 bytes) contains name 22, length 2 (words), finetune 1 (low 4 bits, −8 to 7, 1/8 semitone), volume 1 (0–64), loop start 2, loop length 2 (all big-endian).
- Pattern contains 64 rows × 4 channels × 4 bytes. Cell = `wwwwxxxx xxxxxxxx yyyyzzzz zzzzzzzz` (sample number = wwww and yyyy, 12-bit period, 12-bit effect).
- Period table (finetune 0)

| Note | C | C# | D | D# | E | F | F# | G | G# | A | A# | B |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 856 | 808 | 762 | 720 | 678 | 640 | 604 | 570 | 538 | 508 | 480 | 453 |
| 2 | 428 | 404 | 381 | 360 | 339 | 320 | 302 | 285 | 269 | 254 | 240 | 226 |
| 3 | 214 | 202 | 190 | 180 | 170 | 160 | 151 | 143 | 135 | 127 | 120 | 113 |

  See [I] for all 16 finetune tables.

- Effects include 0xy arpeggio, 1xx/2xx portamento up/down, 3xx tone portamento, 4xy vibrato, 5xy/6xy continuation + volume slide, 7xy tremolo, 8xx (unused in PT), 9xx sample offset (xx×256, sources disagree on units), Axy volume slide, Bxx jump, Cxx volume, Dxx pattern break (decimal row), E0x filter, E1x/E2x fine portamento, E3x glissando, E4x/E7x waveform, E5x finetune, E6x pattern loop, E9x retrigger, EAx/EBx fine volume, ECx cut, EDx delay, EEx pattern delay, EFx invert loop, Fxx speed/tempo.
- Initial speed 6, BPM 125. Fxx sets speed for 00–1Fh and BPM for 20h upward ([I][J], [H] differs by 1 at the boundary). 1 tick = 2.5/BPM seconds (50 Hz at 125 BPM).
- Vibrato sine table (32 entries) `0,24,49,74,97,120,141,161,180,197,212,224,235,244,250,253,255,253,250,244,235,224,212,197,180,161,141,120,97,74,49,24`. Change = value × depth / 128 (tremolo / 64) [I].
- Test cases in [K] list behaviors trackers interpret differently, such as a sample switch without a note taking effect after the current loop.

### AHX (synthesized Amiga chiptunes) [L]

- 4 channels loop short 4–128-sample waveforms (triangle, sawtooth, square, noise). Updating pulse width modulation, filter modulation, ADSR and vibrato each frame produces C64-style sound. Successor HivelyTracker has 16 channels.

### Licensing (reference only)

- MOD is a de facto public format. libmodplug is public domain, libxmp currently MIT (formerly LGPL), libopenmpt BSD-3, pt2-clone BSD-3 and UAE derivatives GPL. No code is used.

## Audio output layer and threads

### Windows: waveOut (winmm)

- `waveOutOpen` (`WAVE_MAPPER`) → `waveOutPrepareHeader` → `waveOutWrite`. A straightforward notification strategy waits for `CALLBACK_EVENT` on a dedicated thread (https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveoutopen).
- Calling other wave functions inside `CALLBACK_FUNCTION` deadlocks (https://learn.microsoft.com/en-us/previous-versions/dd743869(v=vs.85)).
- Without a device, `waveOutGetNumDevs` returns 0 and `waveOutOpen` may return `MMSYSERR_BADDEVICEID` / `MMSYSERR_NODRIVER` etc. Official documentation gives no single error for missing devices. Sigma treats every nonzero result as failure.
- The safest format is 16-bit PCM. Float can use `WAVEFORMATEXTENSIBLE` and waveOut accepts it (verified 2026-12-31 using Windows 11 `WAVE_FORMAT_QUERY`. `WAVEFORMATEX` also works).
- No official latency figure exists. Anecdotal estimates of 20–50 ms cannot be verified against an official value. Since Vista, MME runs on the shared-mode audio engine.

### Windows WASAPI (shared, event-driven)

- Sequence `CoInitializeEx` → `IMMDeviceEnumerator` → default output device → `Activate(IID_IAudioClient)` → `GetMixFormat` → `Initialize(SHARED, EVENTCALLBACK, 0, 0, fmt)` → `SetEventHandle` → `GetService(IAudioRenderClient)` → loop over event wait → `GetCurrentPadding` → `GetBuffer` → write → `ReleaseBuffer` (https://learn.microsoft.com/en-us/windows/win32/api/audioclient/nf-audioclient-iaudioclient-initialize).
- Default period is 10 ms. `IAudioClient3` supports 2.66–10 ms with standard HDAudio (https://learn.microsoft.com/en-us/windows-hardware/drivers/audio/low-latency-audio).
- `AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM` delegates format and sample rate conversion to the engine.
- Device attachment/removal may produce `AUDCLNT_E_DEVICE_INVALIDATED`, requiring recreation.
- From Zig, handwrite COM vtables (estimated 4 interfaces, several hundred lines, conjecture).

### Linux

- ALSA (libasound.so.2) uses `snd_pcm_open` → `snd_pcm_set_params` (total latency in µs) → `snd_pcm_writei`, recovering underruns with `snd_pcm_recover` (https://www.alsa-project.org/alsa-doc/alsa-lib/group___p_c_m.html).
- PulseAudio Simple API (libpulse-simple.so.0) uses `pa_simple_new` → `pa_simple_write` (blocking). Fits a dedicated thread design (https://freedesktop.org/software/pulseaudio/doxygen/simple.html).
- WSLg runs a PulseAudio server and sets `PULSE_SERVER` (https://github.com/microsoft/wslg). Some reports indicate ALSA `default` is absent under WSLg. PulseAudio offers a reliable path.
- PipeWire `pw-play` reads raw standard input (defaults 48000 Hz, 2 ch, s16). Official documentation describes pipewire-pulse as a drop-in replacement for the PulseAudio daemon (https://docs.pipewire.org/page_man_pipewire-pulse_1.html ).
- Options for static musl without dlopen include (a) piping to external `pacat` / `pw-play` / `aplay` (no dependencies, small implementation), (b) implementing PulseAudio native protocol directly (no specification, substantial effort), (c) OSS `/dev/dsp` (likely often unavailable by default, conjecture).

### SDL3 and small libraries

- SDL3 uses `SDL_OpenAudioDeviceStream` and a callback (called on an arbitrary thread under SDL's lock). zlib license. Unavailable with static musl.
- miniaudio is public domain or MIT-0. Supports WASAPI/WinMM/ALSA/PulseAudio etc. Runtime linking by default suggests it may fail with static musl (conjecture).
- sokol_audio uses zlib license. Linux links PulseAudio by default.

### Comparison

| Method | Estimated latency | Dependency | Static musl | Effort |
|---|---|---|---|---|
| waveOut | About 160 ms (current implementation measurement above, tque 4690) | OS built-in | N/A | Small |
| WASAPI | 10 ms + device | OS built-in | N/A | Medium |
| ALSA (dlopen) | Configurable | libasound | No | Small–medium |
| PulseAudio Simple (dlopen) | Server-dependent | libpulse-simple | No | Small |
| Pipe to external command | Median time to sound server was `pacat` 65 ms, `pw-play` 53 ms, `aplay` 91 ms. PulseAudio Simple gave 30 ms by the same method (2026-12-31, Ubuntu 26.04.1, PipeWire 1.6.2, measured twice using Sigma settings and submission method. Includes recording latency, excludes delay to speakers) | Command available | Yes | Small |
| SDL3 (dlopen) | Check omitted by user decision (2026-12-31, SDL3 unused) | SDL3 | No | Small |

### Threading and synthesis

- Avoid locks, memory allocation, file I/O and blocking calls on the audio thread. Use a lock-free queue.
- On Windows raise priority with `AvSetMmThreadCharacteristicsW("Games" / "Pro Audio")`, ignoring failure (https://learn.microsoft.com/en-us/windows/win32/api/avrt/nf-avrt-avsetmmthreadcharacteristicsw).
- On Linux ordinary users often cannot use SCHED_FIFO because `RLIMIT_RTPRIO` is 0 (https://man7.org/linux/man-pages/man7/sched.7.html).
- Synthesis at 48 kHz will likely avoid conversion on many paths (conjecture).
- Reduce square wave aliasing using BLEP / PolyBLEP (correct only around discontinuities). blip_buf (Shay Green) is LGPL, so use only the idea of adding a band-limited step at each state change without copying code (http://www.slack.net/~ant/libs/audio.html).

### Researcher's recommendations (proposal)

1. Prefer WASAPI on Windows with waveOut as fallback.
2. Prefer PulseAudio Simple on dynamically linked Linux with ALSA as fallback.
3. For static musl try pipes in order `pacat` → `pw-play` → `aplay`.
4. Use SDL3, miniaudio and sokol_audio as references outside the main paths.
5. Fix synthesis at 48 kHz, use BLEP-style band limiting and expose a deterministic core API function generating N frames.
