# Design study for core audio (1184)

English · [日本語](SOUND_CORE_DESIGN_STUDY.ja.md) · [Index](README.md)

2026-11-21, baseline main b5e25e4. This records a study before implementation. All names are provisional.

## 1. Policy (user instructions, 2026-11-21)

- The core is machine-independent. Keep machine names out of both word names and values.
- Provide core words that work conveniently on their own.
- Supply machine-specific sound characteristics as effects in libraries.
- Reserve `examples/` for demos. Keep libraries elsewhere.
- Create `include/` for libraries.

## 2. Organization

| Location | Contents |
| --- | --- |
| Core (`AUDIO` vocabulary) | Playback, instruments, sound effects, music, PCM and output. Machine-independent units (Hz, milliseconds, ratios 0–65535, dB) |
| Effects library (`include/`) | Settings that add a machine's character to core sound. Use only generic core words |
| Emulator models (`include/`) | Reproduce register writes and timing (section 5) |
| Demos (`examples/`) | Examples using libraries and core to play sounds |

The core alone can express music and sound effects. Loading effects gives the same piece the character of a particular machine.

## 3. Core words

### 3.1 Standard sound (superset)

Standard sound should impose fewer restrictions than any target machine and include the capabilities of all of them (user decision, 2026-11-21). Effects impose machine-specific constraints such as steps, voice counts and resolution (section 3.5).

| Item | Standard sound | Origin of features |
| --- | --- | --- |
| Voices | 16 (section 3.6) | All machines (SNES has the most at 8) |
| Waveforms | Square, pulse (arbitrary width), triangle and sawtooth. Play SID waveform combinations via wavetables (section 11) | PSG, NES, SID |
| Noise | Configurable LFSR length, feedback tap and period. Supports short-period noise | PSG/YM, NES, SID |
| Wavetable | Arbitrary length and bit depth | SCC, CHIP-8's XO-CHIP (128 samples of 1 bit) |
| Samples | 8/16-bit and looping. Components from 1188 decode compressed formats (1-bit differential and BRR). Until then decode in Forth and pass to `SAMPLE` (section 11) | Paula, STE, NES DMC, SNES |
| Tone/noise mixing | Play tone and noise simultaneously in 1 voice | PSG |
| Envelope | Per-voice ADSR, repeating shapes (including PSG), linear and exponential changes | SID, PSG, NES, SNES GAIN |
| Pitch changes | Sweep (including muting outside range), portamento, vibrato and pitch modulation by another voice | NES, SNES, Paula |
| Volume | Continuous. Independent left/right values per voice (including phase inversion). Volume modulation by another voice | SNES, Paula |
| Modulation source | Use a voice solely for modulation without direct output | SID voice 3 mute, Paula attach |
| Note onset and duration | Optional phase reset on note onset. Automatic stop after specified duration | NES pulse, length and linear counters, SID GATE and TEST |
| Filters | Per-voice resonant low-pass, band-pass, high-pass and notch. Select voices to filter | SID (1 shared filter) |
| Global effects | Echo (delay, feedback, FIR), fixed low-pass/high-pass, bass/treble adjustment | SNES, Paula, NES, STE |
| Voice status reads | Oscillator value, envelope value, sample playback position, end/loop notifications | SID OSC3 and ENV3, Paula and NES DMC interrupts, NES length status |
| Output | 48 kHz, 16-bit stereo | Unchanged |

Checked sections 1 and 2.1 of `docs/design/SOUND_RESEARCH.md`, `docs/development/SNES_DSP_AUDIO_FORTH.md`, `docs/development/CHIP8_AUDIO_FORTH.md`, `docs/development/NES_APU_FORTH.md`, `docs/development/NES_DMC_FORTH.md`, `docs/development/SID_FORTH.md`, `docs/development/PAULA_FORTH.md`, `docs/development/YM2149_FORTH.md` and `docs/development/ZX_SPECTRUM_AUDIO_FORTH.md` (2026-11-21).

The audio thread never calls Forth. Store notifications such as playback completion in state that Forth can read.

The following sounds use timed output switching or volume/DAC writes in place of fixed-waveform voices. Standard sound handles these via PCM (section 3.4).

- ZX Spectrum beeper and Apple II speaker (switch a 1-bit output at arbitrary times)
- Sample playback by timer-driven volume writes on Atari ST and similar machines
- Direct DAC writes such as NES $4011 and Paula manual DAT

The following non-audio features belong to emulator models (section 5) outside standard sound.

- YM2149 R14/R15 I/O ports
- CPU interrupt timing, DMA/bus contention and memory mapping (NES DMC read addresses, Paula chip memory)

### 3.2 Immediate playback

| Word | Stack effect | Behavior |
| --- | --- | --- |
| `BEEP` | `( -- )` | Fixed short tone using standard sound (default square wave), independent of PSG |
| `PLAY-TONE` | `( hz ms -- )` | 1 tone at specified frequency and duration (new) |
| `PLAY` `PLAY2` `PLAY3` `PLAYS` | Unchanged | Play MML |
| `PLAY?` | `( n -- flag )` | Is playback active? |
| `SFX` | `( n -- )` | Sound effect |
| `LOAD-MOD` `PLAY-MOD` `STOP-MOD` `MOD?` | Unchanged | Music files |

### 3.3 Instruments

Use the following words to configure the instrument selected by `INSTRUMENT ( n -- )`. Select it in MML with `@n`.

| Word | Purpose | Change from current word |
| --- | --- | --- |
| `SQUARE` `PULSE` `TRIANGLE` `SAW` `NOISE` | Waveform | Unchanged |
| `DUTY ( ratio -- )` | Pulse width (0–65535) | Change percentages to 0–65535 for finer resolution than SID's 12 bits |
| `WAVETABLE ( addr n -- )` | Arbitrary single-cycle waveform | Generalize `SCC-WAVE` beyond fixed length 32 |
| `SAMPLE-INSTRUMENT ( n -- )` | Play a sample | Unchanged |
| `ADSR ( attack decay sustain release -- )` | Envelope shorthand. Configure `ENVELOPE` with 3 segments (attack, decay, release) and a release point | Use milliseconds and 0–65535 (currently SID table 0–15) |
| `FILTER ( mode cutoff-hz resonance -- )` | Filter | Use Hz (currently SID register values 0–2047) |
| `RING ( voice -- )` `SYNC ( voice -- )` | Source voice for ring modulation and hard sync (1–16). 0 disables | Replace boolean with source voice (currently fixed to preceding voice) |


#### 3.3.1 Additional instrument words (proposal, 2026-11-21)

These words cover features from section 3.1 missing above. All configure the instrument selected by `INSTRUMENT` and apply to notes started with it. All arguments are integers for use even in `-Dfloat=false` builds.

Use Hz for frequency, milliseconds for time, 0–65535 for ratios, cents (1/100 semitone) for pitch differences and -65535 to 65535 for left/right levels (negative inverts phase). Ratios of 0–65535 give finer resolution than any machine (user decision, 2026-11-21. SNES envelopes use 11 bits).

| Feature | Word | Stack effect | Behavior |
| --- | --- | --- | --- |
| Noise | `NOISE-LFSR` | `( bits tap -- )` | LFSR length (1–32 bits) and feedback tap. Noise rate follows pitch. Their combination produces short-period noise |
| Tone/noise mix | `NOISE-MIX` | `( mode -- )` | 0 no mixing, 1 add, 2 gate (high only when both high, PSG mixing) |
| Envelope | `ENVELOPE` | `( addr n loop release -- )` | Specify an envelope as segments. Each segment holds 3 cells for target (0–65535), time (milliseconds) and curve (0 linear, 1 exponential). `loop` is the segment to return to. `release` is the segment to hold until stop (either uses -1 for none). `n`=0 disables. Supports all 8 PSG shapes and SNES GAIN curves (user decision, 2026-11-21) |
| Sweep | `PITCH-SWEEP` | `( cents ms -- )` | Adjust pitch by `cents` every `ms` (negative lowers pitch) |
| Sweep range | `PITCH-SWEEP-LIMIT` | `( low-hz high-hz -- )` | Mute outside the range. 0 0 means unrestricted |
| Portamento | `PORTAMENTO` | `( ms -- )` | Glide time between notes. 0 disables |
| Vibrato | `VIBRATO` | `( cents hz delay-ms -- )` | Depth, rate and onset delay. 0 0 0 disables |
| Pitch modulation | `PITCH-MOD` | `( voice cents -- )` | Source voice and pitch change depth driven by its output. Voice 0 disables |
| Volume modulation | `VOLUME-MOD` | `( voice ratio -- )` | Source voice and volume change depth driven by its output. Voice 0 disables |
| Modulation only | `MOD-ONLY` | `( flag -- )` | If true, use this voice only as a modulation source and omit it from the output mix |
| Phase reset | `PHASE-RESET` | `( flag -- )` | If true, start the waveform from the beginning at note onset |
| Automatic stop | `NOTE-LIMIT` | `( ms -- )` | Stop `ms` after note onset. 0 means unlimited |
| Filter | `FILTER` | `( mode hz resonance -- )` | 0 off, 1 low-pass, 2 band-pass, 3 high-pass, 4 low-pass + high-pass (notch), 5 low-pass + band-pass, 6 band-pass + high-pass, 7 all three (5–7 added in 1239). Resonance 0–65535. Filter voices whose instruments have `FILTER` set |
| Panning | `INSTRUMENT-PAN` | `( left right -- )` | Left/right volumes (-65535 to 65535). Default 65535 65535. Renamed from `VOICE-PAN` in 1239 (section 11.3 E) |
| Echo send | `REVERB-SEND` | `( ratio -- )` | Amount of this instrument sent to echo (section 3.7). 0 disables send |

Combine these words with existing `RING`, `SYNC`, `DUTY`, `ADSR`, waveform words and `SAMPLE-INSTRUMENT`.

### 3.4 Samples and PCM

Keep `LOAD-SAMPLE` `SAMPLE` `LOOP-SAMPLE` `FREE-SAMPLES` and `PCM-OPEN` through `PCM-UNDERRUNS` unchanged.

### 3.5 Effects interface

The core provides generic per-instrument and global processing for machine-specific sounds. Libraries configure it. Core Zig handles synthesis on the audio thread without calling Forth.

| Processing | Behavior | Example library use |
| --- | --- | --- |
| Pitch steps | Round frequency to clock divided by an integer. Support noninteger rational clocks | 1.79 MHz clock, 11-bit period, CPU/2 for ZX 128K AY |
| Pitch range | Minimum and maximum periods | Paula minimum period |
| Volume steps | Quantize volume and envelope to a given number of levels using a table | 16 or 32 levels, logarithmic table, 3 dB step table |
| Waveform resolution | Wavetable length and bit depth | 32 samples, 4 bits |
| Noise generation | LFSR length and feedback tap | 15 bits |
| Output resolution | Output bits and rate | 8 bits, 28 kHz |
| Filters | Fixed low-pass etc. | 4.4 kHz |
| Panning | Routing per voice | Left, right, right, left |
| Voice count | Reduce available voices | 3 voices |
| Mixer response | Nonlinear formulas or tables for combining voices | NES formula, PSG logarithmic table |
| Sample interpolation | None, linear or fixed-coefficient interpolation | None, SNES Gaussian interpolation |

The following 8 core words were selected based on processing in the removed machine settings (`sound_psg.zig` etc. as of `e90b6f6`) (user decision, 2026-11-21, 1190). Clock units are 1/1000 Hz to represent fractional clocks such as ZX 128K CPU/2.

| Word | Scope | Behavior |
| --- | --- | --- |
| `PITCH-PERIOD ( clock divider offset min max -- )` | Instrument | Round frequency to clock÷(divider×(period+offset)), limiting period to min–max (min+offset at least 1). For sample instruments round playback rate. Clock 0 disables rounding |
| `PITCH-STEP ( clock bits -- )` | Instrument | Round frequency to clock×n÷2^bits (SID frequency register form) |
| `VOLUME-STEPS ( addr n -- )` | Instrument | Round volume and envelope to the nearest step in dB from an ascending table of n levels (0–128) with values 0–65535. 0 levels disables rounding |
| `DUTY-STEPS ( n -- )` | Instrument | Round duty to n steps |
| `INTERPOLATION ( mode -- )` | Instrument | Wavetable and sample reading. 0 no interpolation (current sound, default), 1 linear |
| `VOICE-LIMIT ( n -- )` | Global | Play only `PLAY` voices 1–n (1–8, default 8) |
| `MIXER ( mode -- )` | Global | 0 linear, 1 mixes voices 1–5 with the NES formula (voices 1 and 2 square, 3 triangle, 4 noise, 5 DMC, voice 5 added in 1239). Ignores per-voice panning, filters and reverb sends |
| `OUTPUT-BITS ( bits rate -- )` | Global | Quantize final output (16-bit full scale) to signed levels of the specified bit depth (0 disables), updating at rate Hz (0 uses output rate) |

For panning, fixed filters and noise LFSR use `VOICE-PAN` (per voice, 1239), `INSTRUMENT-PAN` (per instrument), `FILTER`, `MASTER-FILTER` and `NOISE-LFSR`.

Added `V-STEPS ( addr n -- )` to map MML `V` directly to machine volume steps (user decision, 2026-11-21, 1206). On configured instruments `V0`–`V15` directly select 16 values at addr (0–65535). n is 16 or 0 (none, 3 dB per step). Excludes `S` `M` envelopes. For `S` `M` added `S-STEPS ( flag -- )` (user decision, 2027-01-01, 4694). A single curve to -60 dB made one `MSX-SOUND` descent (`M2560`) fade out after about 290 ms instead of 360 ms. Now each `VOLUME-STEPS` level lasts equally long. `MSX-SOUND` and `ST-SOUND` enable it.

Also added 2 core words for `SOUND` (PSG register writes) (user decision, 2026-11-21, 1190).

- `VOICE-HOLD ( instrument hz volume voice -- )` plays instrument 0–63 on voice 1–16 at hz (1/1000 Hz) and volume 0–65535 until the next command. Specifying the same instrument on an active voice changes pitch and volume, preserves phase and envelope and applies current instrument settings (waveform, duty, filters etc., excluding envelope) (1239, section 11). Another instrument starts from the beginning. If the envelope ends at 0 the voice stays active at 0. Volume 0 stops immediately. `PLAY`, `SFX`, MOD and stop reclaim their respective voices when used.
- `NOISE-RATE ( hz -- )` sets instrument noise updates per second (1/1000 Hz). At 0 retain the existing 16 updates per tone cycle. Represents the shared PSG noise period.

### 3.6 Voice count and organization (study, 2026-11-21)

Standard sound should be a less restrictive superset of target machines (user instruction).

Currently 3 mechanisms handle voices (`src/core/sound_engine.zig`).

| Mechanism | Voices | Capabilities |
| --- | --- | --- |
| `PLAY` (MML) | 8 (`max_voices`) | All instrument features |
| `SFX` | 4 (`sfx_voices`). New sound effects replace the oldest | Sample playback only |
| MOD | 4 (`sound_mod.zig`, 4 ProTracker channels) | Sample playback and MOD effects |

Target counts are AY/YM 3, SID 3, Paula 4, SCC 5, NES 5 (including DMC) and SNES 8. Combining MSX and SCC with current `CHIPS` gives 8.

**Decision to combine into 1 pool of 16 voices (user decision, 2026-11-21)**

- `PLAY`, `SFX` and MOD share a voice pool. Effects gain all instrument features (envelopes, filters etc.). MOD voices follow the same sample playback and mixing path.
- 16 equals the combined maximum of the current 3 mechanisms (8+4+4), enough to layer sound effects and MOD over an 8-voice piece.
- Allocation rules are needed. A proposal starts `PLAY` at voice 1, assigns 4 fixed MOD voices and gives `SFX` the remainder, replacing the oldest effect when full (as in current `SFX`). Sound effects cannot take music voices.
- **Allocation decision (user, 2026-11-21)** Use fixed partitions. `PLAY` uses voices 1–8 (`PLAYS` stays at most 8 voices), `SFX` voices 9–12 (newest replaces oldest), MOD voices 13–16. Music, effects and MOD never compete for voices. With `PLAY` still at 8 voices, `sounding` can remain 8-bit.
- **MOD filter decision (user, 2026-11-21)** Remove Amiga filters (A500 fixed low-pass and LED filter) from the core. MOD effect `E0x` switches a generic filter for the 4 MOD voices. A new word (`MOD-FILTER ( mode hz -- )`, default off) sets type and frequency. The Amiga library from 1190 sets characteristic values. Keep stereo routing (voices 1 and 4 left, 2 and 3 right) and period-to-frequency conversion (PAL clock) in the core as MOD format conventions.
- The audio thread avoids allocation, so fix the voice count at build time.

**Changes required**

- Widen `sounding`, representing active voices, from 8 bits (`u8`) to 16 bits. Voice ranges for `PLAY?` and `PLAYS` also change.
- Provide 16 per-voice queues of 32 entries each.
- Move `SFX` and MOD from dedicated players to the voice pool.

**Pending at this stage (later checked)**

- The 16-voice synthesis workload had yet to be measured (later measured in 1201, see “16-voice workload (1201)” below). Ask the user to stop other applications before measuring.
- Current targets require no further increase to, for example, 32 voices for formats with more channels. Change the build-time count if needed.

### 3.7 Global effects (proposal, 2026-11-21)

Apply after mixing all voices. These global settings take effect immediately and are independent of instruments.

| Word | Stack effect | Behavior |
| --- | --- | --- |
| `REVERB` | `( delay-ms feedback volume -- )` | Echo delay, feedback (-65535 to 65535), output amount (0–65535). Amount 0 disables echo |
| `REVERB-FIR` | `( addr n -- )` | Coefficient sequence for echo feedback (signed integers with 128 representing 1). n=0 means no coefficients |
| `MASTER-FILTER` | `( mode hz stage -- )` | Fixed global filter. Apply stages 1 and 2 in series (stage 1 or 2). 0 off, 1 low-pass, 3 high-pass (2 poles), 11 low-pass, 13 high-pass (1 pole). Stages and 1-pole modes added in 1239 |
| `TONE-CONTROL` | `( bass treble -- )` | Bass and treble adjustment (dB, -12 to 12) |
| `MASTER-VOLUME` | `( ratio -- )` | Overall volume |

### 3.8 Voice status reads (proposal, 2026-11-21)

Forth reads values written by the audio thread. Since the audio thread never calls Forth, store notifications as counts and let readers compare with previous values.

| Word | Stack effect | Behavior |
| --- | --- | --- |
| `VOICE-OSC` | `( voice -- n )` | Current oscillator value (-32768 to 32767) |
| `VOICE-ENV` | `( voice -- ratio )` | Current envelope value |
| `VOICE-POS` | `( voice -- n )` | Sample playback position (sample index). -1 for nonsample voices |
| `VOICE-ENDS` | `( voice -- n )` | Cumulative sample end and loop count |
| `VOICE-ON?` | `( voice -- flag )` | Is the voice sounding? |

Voice numbers are 1–16. Values update at audio thread block boundaries without timestamps inside blocks.

### 3.9 Decisions requested for this proposal

1. Units settled. Ratios use 0–65535 (user decision, 2026-11-21).
2. `NOISE-MIX` gate settled. Include in standard sound (user decision, 2026-11-21).
3. Envelope settled. Use a segment sequence (`ENVELOPE`) with `ADSR` as shorthand (user decision, 2026-11-21).
4. Modulation sources settled. Specify a source voice per modulation type (`RING` `SYNC` `PITCH-MOD` `VOLUME-MOD` take a source voice, user decision, 2026-11-21).
5. MML commands settled. Configure instruments with instrument words and switch using `@n` (user decision, 2026-11-21). Task 1186 decided to add 6 commands for per-note panning, vibrato etc. (section 5 of [MML command study](MML_COMMANDS_STUDY.md), user decision, 2026-11-21). Implemented in 1195 (section 6 there).
7. MML `V` settled. `V15` is maximum, descending by 3 dB per step (`V1` is -42 dB). `V0` is silent (user decision, 2026-11-21). Add PSG level tables through effects in 1190.
8. MML `S` and `M` settled. Convert to time following MSX BASIC MML and play through `ENVELOPE` segments. One rise or fall (16 PSG steps) lasts 256×`M`÷1789773 seconds (same as MSX PSG, user decision, 2026-11-21, 1190). Represent the 8 `S` shapes with linear, repeating and holding segments (user decision, 2026-11-21). Add PSG step reproduction through effects in 1190.
6. Word names settled. Keep proposed names except where conflicts with samples or overly generic names warrant longer ones (`TONE`→`PLAY-TONE`, `SWEEP`→`PITCH-SWEEP`, `SWEEP-LIMIT`→`PITCH-SWEEP-LIMIT`, `PAN`→`VOICE-PAN`, `EQ`→`TONE-CONTROL`, user decision, 2026-11-21). `ALSO AUDIO` finds these before identically named user words. Use `REVERB` for echo since `ECHO` already aliases `EMIT` in `src/forth.zig`.

### 3.10 Implementation (1196, 1197, 1199, 2026-11-21)

Implemented the voice pool (1196), instrument words (1197) and machine word removal (1199) together because all change with replacement of the instrument type.

- `src/core/sound_voice.zig` synthesizes 16 voices. `src/core/sound_engine.zig` assigns voices 1–8 to `PLAY`, 9–12 to `SFX` and 13–16 to MOD. Removed machine settings (`sound_psg` `sound_nes` `sound_c64` `sound_scc` `sound_amiga` `sound_parts`).
- Retained names and positions of `SND-SOUND` `SND-CHIP` `SND-CHIPS` `SND-STYLE` `SND-AMIGA-FILTER` to preserve saved dictionary (image) word order. Calling them returns -21. Removed `SOUND`, machine words such as `MSX-SOUND`, `CHIPS`, `STYLE`, constants `MSX`–`AMIGA`, `SCC-WAVE` and `AMIGA-FILTER` from the sound library. Libraries in include/ define them in 1190.
- One primitive `SND-TONE ( ... key -- )` handles section 3.3.1 words. The audio library defines each using a distinct number. Added primitives for `PLAY-TONE` and `MOD-FILTER`. Appended new primitives to preserve existing word numbers.
- Time arguments span 0–3600000 milliseconds (1 hour), within voice sample count limits even at 192 kHz.
- `PLAY-TONE` uses `SFX` voices (9–12). `WAVETABLE ( addr n -- )` copies signed 16-bit values from n cells (1–65536) into the pool. The noise LFSR advances 16 times per tone cycle.
- MOD retains row/effect processing and 4-channel sample playback, passing channel values to voices 13–16 through voice pool panning, filtering and mixing.
- `S` `M` play at maximum volume regardless of `V` (same as current PSG).
- Updated programs in `examples/` and `try/` using removed or changed words in 1192 (section 9).
- Implemented global effects and voice status (1198) in `src/core/sound_master.zig` and primitives `SND-GLOBAL` `SND-VOICE`. `REVERB` delay is 0–341 ms (16384 frames at 48 kHz). Saturate feedback at ±4. `REVERB-FIR` uses 0–8 coefficients only on feedback (first echo is the delayed sound itself). `MASTER-FILTER` uses 2 poles at Q 0.707. `TONE-CONTROL` uses single-pole splits near 200 Hz and 4 kHz for boosts/cuts. Global settings survive `BEEP` and stop. The audio thread writes voice status each output block (`VOICE-POS` returns 32 bits).
- 16-voice workload (1201). The user ran `tests/scripts/measure-standard-sound-load.py` to measure engine-only synthesis of 10 seconds of 48 kHz stereo on Windows 11 (AMD64 Family 25 Model 97) (2026-11-21, [docs/measurements/2026-11-21-standard-sound-load.json](../measurements/2026-11-21-standard-sound-load.json)). Medians over 7 runs were 112.7 ns/frame for 16 plain square waves (184.9× real time), 640.9 ns for 16 full-featured voices plus global effects (32.5×), and 137.4 ns for 16 wavetable/sample voices (151.7×). Excludes device and Forth program time.
  - Linux (1204, 2026-11-22, after the user stopped other applications). Ubuntu 26.04.1 LTS (kernel 7.0.0-43-generic), Intel Core i7-8700K, working tree `0ae456d`. Medians over 7 runs were 329.4 ns/frame for 16 plain square waves (63.2× real time), 1193.1 ns for 16 full-featured voices with global effects (17.5×), and 391.8 ns for 16 wavetable/sample voices (53.2×) ([measurements](../measurements/2026-11-22-standard-sound-load-linux.json)). All 3 cases sounded all 16 voices without silence or saturation.
  - macOS (1205, 2026-11-22). macOS 27.2.1 arm64. Respectively 129.5×, 50.9× and 105.8× real time ([measurements](../measurements/2026-11-22-standard-sound-load-macos.json)).
- Listening (1201). The user heard 21 cases in `tests/scripts/listen-standard-sound.py` and reported no problems (2026-11-21). After 1190 corrected `S` and `M` timing, the user replayed case 3 with corrected values and reported no problems (2026-11-21). Linux (1204, 2026-11-22). On physical Ubuntu 26.04.1 LTS hardware, cases 1–21 ran consecutively (`--no-wait`). The user reported no problems. All 21 exited with code 0 and no error output. Case 20 displayed `voices on: 16` ([record](../measurements/2026-11-22-standard-sound-listen-linux.json)). At volume 0 (`--silent`) all 21 also completed successfully.
- Playing 16 square waves simultaneously at `V12` clips beyond full scale. Listening (case 21, 8 voices at `V15`) revealed no objectionable distortion, so leave mix gain and limiter unchanged (user decision, 2026-11-21, 1202).

## 4. Effects libraries

- Each file represents 1 machine and defines a word configuring processing via section 3.5 words (e.g. `NES-LIKE ( -- )`). Only library words include machine names.
- Move existing `MSX-SOUND` `ST-SOUND` `NES-SOUND` `C64-SOUND` `SCC-SOUND` `AMIGA-SOUND`, `CHIPS`, `STYLE`, constants `MSX`–`AMIGA` and `AMIGA-FILTER` out of the core into libraries.
- Move `SOUND ( reg value -- )` to the MSX effects library. It translates PSG register writes into standard sound settings (`NOISE-MIX` gate, `ENVELOPE`, `NOISE-LFSR`, pitch and volume step effects), keeping playback on the audio thread (user decision, 2026-11-21). Check conversion against current test waveforms (internal value tests and listening followed). On 2027-01-01 compared waveforms (tque 4689) using the same 25 write cases as `e90b6f6`. Pitch, harmonics, volume steps and noise bandwidth nearly matched (overall volume about 3×, short envelope periods drift in phase due to 1 ms granularity). A single envelope descent curve to -60 dB silenced notes around 290 ms instead of 360 ms. Divided a rise or fall into 7 segments so the 16 AY levels each last equally long (tque 4693).
- Loading `include/` libraries enables machine-specific sounds while core words stay unchanged.
- Add a machine by adding a library file. Effects can represent only combinations of section 3.5 processing. For unsupported sounds such as FM synthesis, add machine-independent components to the core (user decision, 2026-11-21). Keep machine names out of component names and units.
- Store libraries in `include/` and ship as `include\` beside `sigma.exe` in ZIP and installer (user decision, 2026-11-21). The current installer omits `examples/` but must include libraries required for using words.
- Default startup `FPATH` to working directory followed by `include/` beside the executable, allowing `REQUIRE msx-sound.fs` from anywhere (user decision, 2026-11-21). This changes the existing rule of no startup/environment search paths (`docs/manual/USER_MANUAL.ja.md`).
- Implementation decisions include finding the executable on each OS, choosing between `FPATH` saved by `SAVE` or `SAVESYS` and startup defaults, and handling `-Dfiles=false`. gforth 1.0.2 also provides `fpath`, `path+`, `path=` and `.path`. Defaults differ and gforth also uses `GFORTHPATH` (checked on WSL 2026-12-31).
- With `include\` beside the executable, libraries load regardless of executable and launch locations. Decide handling for these exceptions.
  - If moving only the executable, also move `include\` or add its location via `FPATH PATH+`.
  - Development builds place executables in `zig-out/bin/` with `include/` at repository root. Using repository root as working directory finds it. Decide whether the build copies `include/` into `zig-out/bin/`.
  - `SAVESYS` applications also need `include\` beside their executable. Loading libraries before `SAVESYS` saves words in the dictionary and removes this runtime requirement.
  - Launching via symlinks (Linux, macOS) can report the link or target location depending on OS lookup. Choose and verify on each OS (later verified).
- Implementation in 1191 (2026-11-21)
  - Startup `FPATH` contains `~+` followed by `include` in the executable folder. Locate the executable as for `SAVESYS`, resolving symlinks to targets on Linux and macOS. Windows link launches and Linux/macOS behavior were later checked in 1194.
  - `SAVESYS` executables retain `FPATH` stored in the image without overwriting with defaults. Skip setup for `-Dfiles=false`.
  - `zig build` copies `include/*.fs` to `zig-out/bin/include`. ZIPs (Windows, all OSes, CI) and installers include `include\`, even in builds without floating-point words.
  - Libraries under `include/` load each other with `S" ./name.fs" REQUIRED` (relative to the loading file). An empty `FPATH` (after `FPATH CLEAR-PATH`) resolves `./` against the current directory, so configure `FPATH` for library loading.
- Verified default `FPATH` in 1194 (2026-11-22, build from working tree `2546d43`). Each case used a working directory different from the executable folder and checked `FPATH .PATH` output and loading via `REQUIRE ym2149-levels.fs` (no audio words) and `REQUIRE msx-sound.fs` (loads `chip-sound.fs` relatively).
  - Linux on WSL (Ubuntu 26.04.1 LTS, kernel 6.18.33.2-microsoft-standard-WSL2, virtualized). Placed `include/` and a Windows cross-build using `-Dtarget=x86_64-linux-musl -Dgraphics=false -Dx11=false` under `/tmp`. All 6 launch methods (absolute, relative, `PATH`, executable symlink, directory symlink, symlink in `PATH`) gave `FPATH` containing `~+` and `include` beside the target executable. Both libraries loaded.
  - Windows 11 (10.0.26300). Absolute paths, directory junctions and UNC shares (`\\localhost\C$\...` with local and UNC working directories) gave `FPATH` containing `include` beside the executable and loaded the 2 libraries.
  - At this stage Windows executable symlinks set `FPATH` to `include` under the link folder. Without `include` there, `REQUIRE` returned `NO SUCH FILE OR DIRECTORY`. To match Linux/macOS target resolution, changed Windows to resolve targets too (user decision, 2026-11-22, tque 1243). Only when the executable name is a symlink use the final name of the open file (`GetFinalPathNameByHandleW`) as executable location (`windowsLinkTarget` in `src/main.zig`). Otherwise retain the name supplied by Windows. After correction launched through an executable link, link to another link (different name), link to a UNC name and link within a UNC share. All loaded the 2 libraries from `include` beside the target. A `SAVESYS` executable created after launching via link also worked. Absolute path, junction and UNC share results were unchanged.
  - Launching through a hard link in another Windows folder sets `FPATH` to `include` under that folder. Loading fails if `include` is absent there. Hard links have no target, so retain this behavior.
  - Physical Linux (1250, 2026-11-22). On native Ubuntu 26.04.1 LTS (kernel 7.0.0-43-generic, x86_64, outside WSL), Zig 0.17.1, working tree `0ae456d`, ran `scripts/build-zip.sh`, extracted the full ZIP (without `-forth2012`) and ran `tests/scripts/verify-default-fpath.sh`. The 22 `.fs` files in `include/` matched repository `include/`. All 6 methods (absolute, relative, `PATH`, executable symlink, directory symlink, symlink in `PATH`) passed. `FPATH` contained `~+` and `include` beside extracted `sigma`, and the 2 libraries loaded. The FORTH 2012 profile ZIP (`-forth2012`) lacks `include/` and was excluded. See [measurements](../measurements/2026-11-22-linux-zip-acceptance.json) for SHA256 etc.
  - Physical macOS (1252, 2026-11-22). On macOS 27.2.1 arm64, Zig 0.17.1, working tree `bfaa9276dc72c831f67ff8ce39fa8bc9892d1fa7`, native build and `zig build test` passed (1321 passed, 31 skipped). From another working folder all 6 methods (absolute, relative, `PATH`, executable symlink, directory symlink, symlink in `PATH`) produced `FPATH` with `~+` and `include` beside the executable and loaded `ym2149-levels.fs` and `msx-sound.fs` (the latter loading `chip-sound.fs` relatively). Relative testing initially failed due to the macOS temporary directory symlink. Corrected test script relative path calculations to use real paths and reran. Logs in `.work/1252-macos/`. macOS ZIP (1253, 2026-11-22). Built standard and no-float ZIPs and confirmed each included 22 libraries in `include/`. After extracting both, all 6 launch methods from another folder and loading `ym2149-levels.fs` and `msx-sound.fs` (relative `chip-sound.fs`) succeeded. SHA256, sizes and logs in [measurements](../measurements/2026-11-22-macos-zip-acceptance.json) and `.work/1253-macos/`.
  - Windows ZIP (1248, 2026-11-22). Checked 2 ZIPs built by the user with `scripts/build-zip.ps1` (floating-point words included and `-nofloat`, both created 2026-11-22 07:21). Both contained `include\` with 22 `.fs` files matching repository `include/` in name and contents. After extraction, launching from another folder set `FPATH` to `~+` and `include` beside `sigma.exe` and loaded the 2 libraries.
  - Windows installer (1248, 2026-11-22). The user installed the installer built with `scripts/build-installer.ps1` (created 2026-11-22 07:22). Checked destination `C:\Program Files\FORTH Sigma`. It contained `include\` and 22 `.fs` files matching repository `include/` in name and contents. Launching installed `sigma.exe` from another folder set `FPATH` to `~+` and `C:\Program Files\FORTH Sigma\include` and loaded the 2 libraries.
  - Linux ZIP (1251, 2026-11-22). Checked 2 Linux x86_64 ZIPs the user built on WSL via `scripts/build-zip.sh` (floating-point words included and `-nofloat`, both created 2026-11-22 07:42) on WSL Linux (Ubuntu 26.04.1 LTS, virtualized). Both contained `include/` and 22 `.fs` files matching repository `include/` names and contents. Extracted `sigma` had executable permissions. Launching from another folder gave `FPATH` with `~+` and `include` beside `sigma` and loaded the 2 libraries.
  - Both standard and no-float macOS ZIPs passed launch and loading after extraction (tque 1253).

- Implemented machine effects libraries in 1190 (2026-11-21). Words enter the AUDIO vocabulary.
  - `include/chip-sound.fs` supplies shared `STANDARD-STEPS` (remove machine quantization from current instrument) and `STANDARD-SOUND` (remove machine quantization from 64 instruments and restore `VOICE-LIMIT` `MIXER` `OUTPUT-BITS` `MASTER-FILTER` `MOD-FILTER` to startup values, preserving instrument waveform, envelope, portamento etc. and `MASTER-VOLUME`).
  - `include/msx-sound.fs` provides `MSX-SOUND` (3 voices, AY-3-8910 1789773 Hz period 1–4095, 16 volume levels, 17-bit noise), `MSX-STEPS`, `AY-STEPS ( clock -- )`, `SOUND ( reg value -- )`. AY volume uses Matthew Westcott's public-domain measurements as in the earlier implementation.
  - `include/st-sound.fs` provides `ST-SOUND` (YM2149 2 MHz, 3 voices, 32 levels at 1.5 dB steps), `ST-STEPS`, `STE-SOUND` `STE-STEPS` `STE-LEFT` `STE-RIGHT` (1239, section 11.3).
  - `include/nes-sound.fs` provides `NES-SOUND` (5 voices, `MIXER 1`, 11-bit timer, 16 levels, duty in eighths, output filters), `NES-STEPS`, `NES-PULSE`, `NES-TRIANGLE` (32-step wavetable, clock÷32, full volume regardless of `V`), `NES-NOISE`, `NES-SHORT-NOISE` and `NES-DMC` (5 voices, filters and last 2 words in 1239, section 11.3).
  - `include/c64-sound.fs` provides `C64-SOUND` (3 voices, `PITCH-STEP` at 985248 Hz×n÷2^24, 12-bit pulse width, 23-bit noise), `C64-STEPS`, `C64-FILTER` (1239, section 11.3).
  - `include/scc-sound.fs` provides `SCC-SOUND` (5 voices, 3579545÷(32×(period+1)), 16 levels), `SCC-STEPS`, `SCC-WAVE ( c-addr n -- )` (use 32 signed bytes as instrument n waveform).
  - `include/amiga-sound.fs` provides `AMIGA-SOUND` (4 voices, sample rate 3546895÷period (minimum 123), 65 levels, A500 low-pass about 4.9 kHz on `MASTER-FILTER` stage 1, LED filter about 3.3 kHz on stage 2 and MOD `E0x`. Minimum and stages in 1239, section 11.3), `AMIGA-STEPS`, `AMIGA-FILTER ( flag -- )`.
  - `include/chips.fs` loads all 6 and defines constants `MSX` `ST` `NES` `C64` `SCC` `AMIGA` (1, 2, 4, 8, 16, 32) and `STYLE ( chip -- )` (0 for standard steps).
  - `SOUND` maps registers 0–13 to instruments 61–63 on voices 1–3 with `VOICE-HOLD`. R7 starts at 184 as in MSX BASIC (tone on, noise off). Voices with both tone and noise disabled in R7 output the volume or envelope value directly like AY (0 Hz square wave). For stopped voices reconfigure instruments 61–63 before playback. Restart only when instrument settings change or R13 is written for an envelope voice. Otherwise change only pitch and volume. Internal `INSTRUMENT` selection of instruments 61–63 changes the selected instrument.
  - `MSX-SOUND` and similar words select all 64 instruments in turn, leaving instrument 0 selected.
  - Remaining differences include NES duty allowing any eighth-step value despite only 4 hardware settings (12.5, 25, 50, 75%). NES noise periods are integers 4–4068 instead of a 16-entry table. Since 1239 `AMIGA-SOUND` sets Amiga per-voice panning (voices 1 and 4 left, 2 and 3 right) through `VOICE-PAN` (section 11.3 E). PSG envelope durations use 1 ms units (periods below 7 become 1 ms). Instead of 3 voices sharing 1 envelope and 1 noise with aligned phases, each advances separately. SID 8-bit noise output is omitted and tones can exceed the 16-bit register limit (about 3849 Hz).
  - Added listening cases 22–32 in `tests/scripts/listen-standard-sound.py` (each machine, `SOUND` pitch/noise/envelope, `STYLE`, 1207). On Windows 11 the user heard cases 3 and 22–32 without problems (2026-11-21). On 2026-12-31 the user heard 22–32 as described on physical Linux (Ubuntu, PipeWire). Case 28 initially lacked harmonics to reveal filtering, so retested with a tone containing harmonics. The same day the user also heard 22–32 as described on Mac (arm64).
  - Compared pre-removal machine settings (`e90b6f6`) against library-configured standard sound (`58bc7ba` and the working tree with `V-STEPS`) via `tests/scripts/compare-chip-libraries.py` (1206, 2026-11-21, [docs/measurements/2026-11-21-chip-libraries-compare.json](../measurements/2026-11-21-chip-libraries-compare.json)). Measured fundamental frequency, RMS, zero crossing count and harmonics 2–8 for 2 seconds per note in 21 cases. No listening comparison.
    - Matches included pitch (except MSX O7), harmonics for 3 C64 waveforms, SCC wavetable, NES triangle and 1/8 pulse and Amiga samples. ST volume steps matched (YM 1.5 dB steps include the same levels as `V` at 3 dB per step).
    - MSX A in O7 (3520 Hz) was 3608 Hz previously (period 31, truncated) and is now 3496 Hz (period 32, nearest). MSX BASIC also rounds to period 32 (verified 2026-12-31 against ROM disassembly documentation for MSX BASIC 1.0 and 2.0).
    - MML `V` and volume steps. Previously `V` directly indexed machine levels (AY steps on MSX, YM step 2V+1 on ST, `V`÷15 on NES/SCC/C64, rounded `V`×64÷15 on Amiga). In the first comparison (`58bc7ba`, setting `V` at 3 dB per step then rounding to the nearest level), attenuation from `V15` exceeded earlier values by 2–4 dB at MSX `V12`–`V3` and about 12 dB at NES `V9`. Added `V-STEPS`, configured the old tables in each library and compared again (current working tree, JSON above). Volume changes with `V` now match earlier behavior. New and old cases varying `V` differ only by a constant factor per machine. Differences remain for MSX O7 pitch, MSX `PLAY` `NOISE` and NES noise as described below. For the new setup `new_probe.zig` reproduces library settings directly without reading `include/` (`src/tests/audio_test.zig` verifies the libraries set them).
    - Overall volume. Earlier mixing used distinct gains per machine. The new version is about 9.5 dB louder on MSX/ST, 8 dB louder on SCC, 3.5 dB louder on C64 and 6 dB quieter on NES (except NES noise at +6.4 dB due to a different noise rate). Amiga is unchanged. Leave gains as they are (user decision, 2026-11-21).
    - NES noise. Previously notes mapped to a 16-entry period table. A in O4 used period 4, updating the LFSR about 447443 times per second (1789773÷4). The new pitch-based period yields an estimated 7046 updates per second (440.4 Hz×16), about 63× slower. Earlier output had about 7× as many zero crossings (JSON `crossings` counts all zero crossings per second. Noise `f0` counts rising zero crossings per second and does not measure noise rate).
    - MSX `PLAY` `NOISE` formerly played a square wave. It now plays noise.

## 5. Register-level emulator models

NES, SID, Paula, YM, CHIP-8, ZX and SNES models in `examples/` are libraries reproducing register writes and timing, separate from effects. They send PCM output to the core. Move them from `examples/` to `include/` too, keeping only demo `*-DEMO-SETUP` and `*-play.fs` under `examples/`.

Standardize model word names and forms (user decision, 2026-11-21). All models supply `*-RESET` `*-WRITE ( value target tick -- )` `*-EVENT! ( value target tick -- )` `*-READ ( target tick -- value )` `*-RUN ( clocks -- )` `*-RENDER ( addr frames -- )`. Map target types (ZX ports and AY, SNES registers and ARAM etc.) to numeric `target` values. Retain machine prefixes. Set initialization parameters such as the ZX model number beforehand using separate words. Consider a common layer for selecting and operating machines (descriptors and handles) separately if needed.

Implemented in 1187 (2026-11-21). Added `NA-READ` `YM-REG@` (formerly `YM-READ`) `C8-EVENT!` `C8-READ` `ZX-MODEL!` `ZX-EVENT!` `ZX-READ` `SD-EVENT!` `SD-READ`. Changed `YM-WRITE` `YM-EVENT!` `YM-READ` to take `target` (0–15 registers, 16/17 external pins, 18 select, 19 data). `ZX-RESET` takes no arguments. Select the machine first via `ZX-MODEL!`. Keep machine-specific words such as `ZX-OUT` and `SD-REG!`. Tests are in `tests/scripts/verify-model-common-words.py`.

## 6. Items requiring verification

- Can combinations of section 3.5 processing express existing machine settings (`sound_psg.zig` `sound_nes.zig` `sound_c64.zig` `sound_scc.zig` `sound_amiga.zig`)? How should unsupported features such as SID filter characteristics and PSG envelope shapes be handled?
- How much will effects change existing test waveforms?
- Can the SNES model sustain real time after splitting `SNES-FRAMES` into components (section 7 item 5)? Timing breakdowns for individual calculations were also pending (later decision in 1188 to retain `SNES-FRAMES` in the core, section 12.4).
- Synthesis speed with added processing remains to be measured.

## 7. Decisions for the user

1. `SOUND` settled. Move to the MSX effects library (section 4).
2. Removed words settled. Remove from the core and redefine migrated words under the same names in libraries. Adopt new argument semantics for `RING` `SYNC` `ADSR` `FILTER` `DUTY` and update affected programs (`examples/` files `fur-elise` `hopper` `music` `pastoral`, 3 `shmup` variants and `snes-dsp-native-backend`, plus 3 mario files in `try/`) (user decision, 2026-11-21).
3. `include/` location and loading settled (section 4).
4. Emulator model words settled. Standardize names and forms (section 5).
5. `SNES-FRAMES`. **On 2026-11-22 the replacement was canceled and the word retained in the core (section 12).** The original decision was to remove it from the core, add necessary calculations as machine-independent core components (compressed sample decoding, fixed-coefficient interpolation, FIR etc.) and use those components in the SNES model (user decision, 2026-11-21). Keep current `SNES-FRAMES` until measuring whether the component version sustains real time, then remove it. Ask the user to stop other applications before measuring.
6. New words and unit changes settled (section 3.9).

## 8. Implementation order and 1140 (user decision, 2026-11-21)

- Aligned final decision criteria for 1140 with machine independence in the core. Evaluate whether to add slow calculations as machine-independent core components in place of moving entire machine models into the core.
- Complete locations and word forms (1185, 1187) before Apple II model (1179). Task 1179 depends on 1185 and 1187.
- Proceed with core implementation (1189–1192) in parallel with 1140.

| Work | tque |
| --- | --- |
| Create `include/` and move models | 1185 |
| Study MML commands | 1186 |
| Implement MML commands | 1195 |
| Standardize model words | 1187 |
| Replace `SNES-FRAMES` | 1188 |
| Implement standard sound | 1189 |
| Effects interface and machine effects libraries | 1190 |
| Default `FPATH` and distributions | 1191 |
| Program and documentation updates | 1192 |

## 9. Program and documentation updates (1192, 2026-11-21)

### 9.1 Programs updated

- In `examples/` updated `music.fs` `fur-elise.fs` `pastoral.fs` `hopper.fs` `shmup.fs` `shmup-c64.fs` `shmup-amiga.fs`. Leave `include/snes-dsp-native-backend.fs` unchanged until 1188 because it uses only `SNES-FRAMES`.
- In `try/` (outside Git) updated `mario-audio.fs` `mario-bgm.fs` `mario-sigma-feature-test.fs`.

### 9.2 Conversions

Converted from pre-removal machine settings (`sound_parts.zig` `sound_c64.zig` `sound_nes.zig` `sound_amiga.zig` at `e90b6f6`) as follows.

| Previous value | Current value |
| --- | --- |
| `DUTY` percentage | Percentage×65535÷100 (NES 12 becomes 8192 for one eighth) |
| `ADSR` attack 0–15 | SID table milliseconds (2, 8, 16, 24, 38, 56, 68, 80, 100, 250, 500, 800, …) |
| `ADSR` sustain 0–15 | ×4369 |
| `ADSR` decay 0–15 (nonzero sustain) | 3 times SID table milliseconds |
| `ADSR` decay (sustain 0) and release | 4.5 times SID table milliseconds. Previously reached -40 dB in 3 times the table duration. Now reaches -60 dB over the specified duration |
| `FILTER` cutoff 0–2047 | 30+cutoff×5.8 Hz |
| `FILTER` resonance 0–15 | (0.586+resonance×0.08)÷1.98×65535. Equates previous k=1.414−resonance÷15×1.2 to current k=2−1.98×value÷65535 |
| `TRUE RING` (C64 voice 3) | `2 RING` (preceding voice as source) |
| NES noise notes (`O3 C`–`O4 D#` represent 16 periods) | For period p use the nearest note to 1789773÷p÷16 Hz (`O3 C`→`O1 C`, `O3 G`→`O5 C#`, `O4 D#`→`O8 B`). Clamp periods 4068, 8 and 4 outside MML range (`O1 C`–`O8 B`) to endpoint notes |
| NES voice 3 (triangle) and voice 4 (noise) | Configure instruments with `NES-TRIANGLE` and `NES-NOISE` and select via MML `@n` |
| Stopping music via machine words | `0 PLAYS` (keeps effects). To also stop effects, use `VOICE-HOLD` at volume 0 on voices 9–12 |
| Initializing MML settings via machine words | Specify `@n` and `V` inside strings. Run the machine word once at program start |
| Amiga voice panning (1 and 4 left, 2 and 3 right) | In `music.fs` and `shmup-amiga.fs`, where each instrument uses one voice, set instrument `VOICE-PAN`. In `fur-elise.fs` and `pastoral.fs`, where instruments span voices, route 8 voices left, right, right, left with MML `P100,0` and `P0,100` (1195) |
| Voices exceeding machine counts (C64 voice 4, Amiga voices 5–8) | Increase `VOICE-LIMIT` after the machine word |
| `SCC-WAVE` in `pastoral.fs` (32-sample waveform on Amiga) | `WAVETABLE` and `AMIGA-SOUND` steps. Pitch is 3546895÷period Hz (at least 54 Hz), lowest note 65.4 Hz |
| `mario-bgm.fs` plays `AMIGA STYLE` samples with `PLAY2` using 2 voices (left and right) | Play samples without machine quantization using `PLAY` on 1 voice (center). Each side retains the same level (formerly 1 voice sent 1/2 to one side, now 1 voice sends `mix_gain` of 0.5 to both). Sample rate 22030 Hz is 3546895÷161 so pitch is unchanged. A500 low-pass (about 4.9 kHz) no longer applies |

### 9.3 Verification

- On Windows 11 all 10 updated files ran through without errors with `MASTER-VOLUME` at 0. Loaded the 4 games with `NO-AUTORUN` defined and checked that starting music activated voices 1–4 (`VOICE-ON?`) and `STOP-MUSIC` stopped them. Tests in `try/` passed for `mario-sigma-feature-test.fs` (22 items), `mario-audio-test.fs` (28 items) and `mario-bgm-test.fs` (23 items).
- No listening at this stage. Differences from earlier audio (envelopes, filters, NES drums, panning and standard sound added to `music.fs`) awaited listening (tque 1237), and Linux/Mac runs were pending. Linux checks followed on 2026-11-22 as below. On Mac (arm64) on 2026-12-31 the user heard music from `music.fs`, `fur-elise.fs` and `hopper.fs` without problems. Mac checks for `pastoral.fs`, `shmup.fs`, `shmup-c64.fs` and `shmup-amiga.fs` were omitted by user decision.
- On 2026-11-22 played `music.fs`, `fur-elise.fs` and `pastoral.fs` through on physical Linux (Ubuntu 26.04.1 LTS). The user reported “no problems” (including standard sound panning and reverb, NES drums and Amiga panning in `music.fs`). No listening comparison with previous audio. The same day played about 13 seconds of music each from `hopper.fs`, `shmup.fs`, `shmup-c64.fs` and `shmup-amiga.fs` without starting games (load with `NO-AUTORUN`, run `SET-INSTRUMENTS`, advance the first piece using `START-MUSIC` and `MUSIC-TICK`, stop with `STOP-MUSIC`). The user said “OK.” In-game effects and music transitions were outside listening. This machine lacked `try/`, so mario in `try/` (stopping BGM and effects) could not be heard. The user excluded mario from 1237 (2026-11-22), closing 1237 with 7 `examples/` files. Mario listening remains under port tasks such as 958. [Record](../measurements/2026-11-22-listening-linux.json).

### 9.4 Documentation

- Rewrote sound sections of English and Japanese `GRAPHICS_AND_SOUND` in order of standard sound, instruments, machine quantization, settings affecting all voices and machine libraries. Aligned sound descriptions in `COMPATIBILITY`, `README`, `docs/README` (each bilingual), `IMPLEMENTATION.md` and `CHANGELOG.md`.
- Removed machine references from `PLAYS` HELP and regenerated both English and Japanese full word references. HELP for other words had already been updated in 1197, 1198 and 1190.
- Library words in `include/` (e.g. `MSX-SOUND`) are defined in Forth source and absent from HELP and the full word reference. See “Machine libraries” in `GRAPHICS_AND_SOUND` and the start of each file.

### 9.5 Remaining item

- At 1192 there was no word to silently restore part MML settings (instrument, volume, `S`). Machine words used to do this too. Alternatives were `BEEP` (audible) or `@n` and `V` in strings.
- Added `PLAY-RESET ( -- )` (user decision, 2026-11-22, tque 1238). Like `0 PLAYS` it stops MML playback and associated voices. It restores startup MML settings for 8 voices (octave, length, tempo, volume, instrument, `S` and `M`, `P`, `Y`, `K`, `Q`). Silent and preserves effects, modules, samples and instrument settings. `0 PLAYS` stops but retains settings, `PLAY-RESET` stops and restores settings, `BEEP` sounds, restores settings and also stops effects and modules. Uses key 10 of primitive `SND-GLOBAL` with no new primitive. See test “PLAY-RESET stops MML and puts the voices' MML settings back, without a sound, while SFX goes on” in `src/tests/audio_test.zig`.

## 10. Envelope at note onset (2026-11-21)

- The user heard `examples/pastoral.fs` and reported muddy sound and noticeable onset noise (Windows 11, 2026-11-21).
- Used a test host to synthesize `pastoral.fs` silently on both pre-redesign (`b5e25e4`) and current versions and compared waveforms.
  - Sustained portions of 4 single notes and 2 four-voice chords nearly matched prior volume, pitch and harmonics with no clipped samples.
  - In the first 15 seconds, abrupt drops at note onset (right channel dropping below 25% within 4 milliseconds) occurred once before and 26 times now.
- Cause. `startEnvelope` in `src/core/sound_voice.zig` reset envelope level to 0 at every onset. The earlier implementation (`Adsr.start` in `sound_parts.zig`) continued attack from the level left by the previous note.
- Fix. When starting a note on an active voice, begin the first envelope segment at current volume. Inactive voices start at 0. After correction the first 15 seconds had only 1 such drop, matching previous behavior. See “a note on a sounding voice starts its envelope from the level the note before left” in `src/tests/sound_voice_test.zig`.
- Applies to all standard sound instruments (`ADSR`, `ENVELOPE`, MML `S`). For `S` envelopes with a first segment of duration 0, playback still begins at the first value.
- The user heard the corrected opening 15 seconds (synthesized WAV) and reported improvement (Windows 11, 2026-11-21). Then played `examples/pastoral.fs` through with the executable and the user reported no problems (Windows 11, 2026-11-21). Listening to `fur-elise.fs`, 4 games and mario in `try/` was pending at this stage (subsequent checks in tque 1237).

## 11. Comparing standard sound against each machine's features (1239, 2026-11-22)

Compared the table in section 3.1 and machine features in `docs/design/SOUND_RESEARCH.md` against core words (`src/audio/audio.fs`), synthesis implementation (`src/core/sound_voice.zig` `sound_master.zig` `sound_pcm.zig` `sound_engine.zig`) and machine libraries under `include/`. No audio playback.

### 11.1 Results by machine

| Machine | Features reproducible via words and libraries | Gaps (section 11.2 numbers) |
| --- | --- | --- |
| MSX | 3 voices, 12-bit period, 16 AY levels, 17-bit noise, R7 mixing, 8 envelope shapes, `SOUND` | 1, 2 |
| ST | YM 2 MHz, 32 levels | 1, 2, 3 |
| NES | Pulse, triangle, noise, formula mixer, sweep (`PITCH-SWEEP`, constant relative period change gives constant cents) and out-of-range muting (`PITCH-SWEEP-LIMIT`), decay looping (`ENVELOPE`), length and linear counters (`NOTE-LIMIT`) | 5, 6, 7 |
| C64 | 3 voices, 16-bit frequency, 4 waveforms, 12-bit pulse width, ADSR, `RING`, `SYNC`, modulation-only voices (`MOD-ONLY`), `VOICE-OSC` and `VOICE-ENV`, per-voice `FILTER` | 8, 9 |
| SCC | 5 voices, 32-sample waveforms, 12-bit periods, 16 levels | None |
| Amiga | 4 sample voices, periods, 65 levels, no interpolation, loops, `VOICE-ENDS`, volume and pitch modulation (`VOLUME-MOD` `PITCH-MOD`. Paula uses sample values directly for volume/period, standard sound multiplies by depth) | 6, 10, 11 |

Section 4 limitations remain (NES duty in eighths, NES noise periods beyond 16 choices, SID 8-bit noise and SID tones above 3849 Hz).

### 11.2 Gaps

1. Shared PSG resources. Envelope and noise advance independently for each voice. No phase alignment from sharing one among 3 voices.
2. Short-period PSG envelopes. `ENVELOPE` uses 1 ms units. Techniques using the envelope as sound (Sync-Buzzer etc.) miss target pitch (one cycle at period 20 takes 2.86 ms, rounded to 3 ms).
3. STE. Samples load as mono (`convertFrames` in `sound_pcm.zig`), so split stereo across 2 voices. `TONE-CONTROL` can adjust bass and treble. `st-sound.fs` sets neither.
4. Changes during playback. Addressed in 1239 (section 11.3 A).
5. NES DMC. `MIXER 1` covers only voices 1–4 without a DMC term. No word decodes 1-bit differential data. Decode in Forth and pass to `SAMPLE` for linear mixing.
6. Global filters. There is 1 `MASTER-FILTER` with 2 poles (Q 0.707). It cannot represent the NES 90 Hz high-pass and 14 kHz low-pass combination, and `nes-sound.fs` leaves it unset. Physical Amiga combines a single-pole RC low-pass and LED filter in series, while `AMIGA-FILTER` switches between 4900 Hz and 3275 Hz.
7. NES short-period noise. `15 6 NOISE-LFSR` provides it but `nes-sound.fs` lacks a word for it.
8. SID combined waveforms. The core selects only one waveform at a time.
9. SID filter modes. Low-pass + high-pass notch exists. Other combinations such as low-pass + band-pass are absent. `c64-sound.fs` leaves filters unset.
10. Paula panning. Only instrument settings (then `VOICE-PAN`) and MML `P` control panning. `AMIGA-SOUND` omits left, right, right, left routing.
11. Paula minimum period. `amiga-sound.fs` uses minimum 124 with the PAL clock. `docs/design/SOUND_RESEARCH.md` lists PAL minimum 123.

### 11.3 Resolutions

- **A (4). Add a way to update active voice instruments (user decision, 2026-11-22).** When `VOICE-HOLD` specifies the same instrument on an active voice, retain phase and envelope and apply current instrument settings (waveform, duty, filter, modulation, steps etc.). Keep the original onset envelope segments. If a filter is active, change coefficients while retaining filter state. If a sample instrument changes sample, restart from the new sample's beginning. Forth programs can reconfigure instruments and call `VOICE-HOLD` for SID pulse width modulation and filter sweeps, NES duty changes during playback and SCC waveform writes. Changes during MML notes are unsupported. Implementation is `retone` in `sound_voice.zig`. See “VOICE-HOLD with the same instrument takes its settings as they are now, and the envelope goes on” in `src/tests/audio_test.zig`. Listening followed later.
- **B (8). Exclude waveform combinations from standard sound (user decision, 2026-11-22).** Actual SID values depend on measured tables, so play required waveforms via `WAVETABLE`. Components in 1188 handle decoding compressed formats (1-bit differential and BRR). Updated section 3.1 accordingly.
- **D (1, 2). Retain as limitations (user decision, 2026-11-22).** Use the emulator model (`include/ym2149.fs`) when accuracy matters.
- **C (6). Provide 2 `MASTER-FILTER` stages and a 1-pole option (user decision, 2026-11-22).** Stack effect `( mode hz stage -- )`. `nes-sound.fs` sets stage 1 to 1-pole high-pass at 90 Hz and stage 2 to 1-pole low-pass at 14 kHz. `amiga-sound.fs` sets stage 1 to 1-pole low-pass at 4900 Hz (A500 RC). `AMIGA-FILTER` toggles only the stage 2 LED filter (2-pole low-pass at 3275 Hz). Primitive `SND-GLOBAL` key 8 takes a stage. Keep key 2 for stage 1 without a stage argument.
- **F (3, 5, 7, 9, 11). Correct all 5 (user decision, 2026-11-22).**
  - 3. Added `STE-SOUND` (5 voices), `STE-STEPS` (sample playback at 50066÷period (1–8)), `STE-LEFT` and `STE-RIGHT` to `st-sound.fs`. STE has 4 rates for periods 1, 2, 4, 8 but any period 1–8 plays.
  - 5. Added voice 5 as DMC (0–127) to `MIXER 1` and increased `NES-SOUND` to 5 voices. Added `NES-DMC` to `nes-sound.fs` (sample playback at 1789773÷period (54–428) at full volume regardless of `V`). DMC has 16 periods but any period 54–428 plays. Leave 1-bit differential decoding to 1188. Until then decode values in Forth and pass to `SAMPLE`.
  - 7. Added `NES-SHORT-NOISE` (`15 6 NOISE-LFSR`) to `nes-sound.fs`.
  - 9. Added modes 5 (low-pass + band-pass), 6 (band-pass + high-pass) and 7 (all three) to `FILTER` and `MOD-FILTER`. Added `C64-FILTER ( mode cutoff resonance -- )` to `c64-sound.fs`. Mode sums SID bits (1 low-pass, 2 band-pass, 4 high-pass), cutoff 0–2047 (30+cutoff×5.8 Hz), resonance 0–15 (section 9.2 conversion). Filters are per voice, differing from SID's single filter for all routed voices. No 6581 distortion.
  - 11. Set `amiga-sound.fs` minimum period to 123 (PAL minimum in `docs/development/PAULA_FORTH.md`).
- Verified C and F through “MASTER-FILTER has two stages, one after the other, of one pole or two” and “MIXER 1 takes voice 5 as the DMC, and adds the voices after it as they are” in `src/tests/sound_voice_test.zig` and “the chip libraries set the steps and the global hooks (tque 1190)” in `src/tests/audio_test.zig`. Listening followed later. NES gained output filters and Amiga low-pass changed from 2 poles to 1, changing the sound.
- Repeated old/new comparison (1241, 2026-11-22). Updated `tests/data/chip-compare/new_probe.zig` for 1239 settings (5 NES voices and 2 output filters, Amiga minimum period 123, 1-pole low-pass and voice panning). Ran `compare-chip-libraries.py --new WORKTREE` on `9582bcb` with listening cases and test program changes ([docs/measurements/2026-11-22-chip-libraries-compare.json](../measurements/2026-11-22-chip-libraries-compare.json)). Results below compare with the new side of the previous comparison (2026-11-21). No listening comparison.
  - All 17 MSX/ST/C64/SCC cases matched previous fundamental frequency, RMS, zero crossings and harmonics.
  - For 2 NES pulse cases RMS dropped 0.14–0.18 dB and harmonics differed by at most 0.14 dB. Noise RMS fell 0.41 dB.
  - NES triangle RMS dropped 0.66 dB. Zero crossings rose from 440.7 to 562.7 per second and the fundamental estimated from them rose from 220.2 Hz to 281.8 Hz. Instrument pitch was unchanged and only linear filters were added, so the period stays the same. This likely reflects extra crossings near 0 after high-pass filtering the stepped waveform (conjecture, waveform was not inspected). Harmonic values use that estimated fundamental and cannot be compared with earlier ones.
  - The 2 Amiga cases differed by at most 0.08 dB RMS and 0.78 dB in harmonics. RMS difference from the old side stayed 0.00 dB.
- Added listening cases 33–40 to `tests/scripts/listen-standard-sound.py` (33/34 vary pulse width and filter with `VOICE-HOLD`, 35 `VOICE-PAN`, 36 `NES-SHORT-NOISE`, 37 `NES-DMC`, 38 `C64-FILTER`, 39 `AMIGA-SOUND` voice panning, 40 `STE-LEFT` and `STE-RIGHT`). Case 28 checks cascaded `AMIGA-FILTER`. On Windows 11 cases 28 and 33–40 ran without error with `--silent` (volume 0). Listening followed later (tque 1240, 1241, 1242).
  - Listening (1240, 1241, 1242, 2026-11-22). On physical Linux (Ubuntu 26.04.1 LTS, PipeWire), played 3 consecutive groups using ReleaseFast. Described expected sound before each group and obtained user feedback. Cases 33/34 (`VOICE-HOLD`) sounded “as described” (smooth, no clicks or retriggering), 28/36/37/38/40 (Amiga, NES, C64, STE) “as described”, 35/39 (panning) “as described”. All 9 exited with code 0. [Record](../measurements/2026-11-22-listening-linux.json).
- **E (10). Add per-voice panning and align names (user decision, 2026-11-22).**
  - `VOICE-PAN ( left right voice -- )` sets left/right volume for voice 1–16 (-65535 to 65535, negative inverts phase, default 65535 65535). Applies to anything that voice plays and persists after `BEEP` and stop. Global, immediate. Primitive `SND-GLOBAL` key 9.
  - `INSTRUMENT-PAN ( left right -- )` controls instrument panning. Renamed the previous `VOICE-PAN` to ensure words beginning `VOICE-` take a voice number.
  - Final panning is instrument `INSTRUMENT-PAN` × MML `P` × voice `VOICE-PAN`. All three are ignored for voices 1–5 entering the NES formula in `MIXER 1`.
  - `AMIGA-SOUND` places voices 1–4 left, right, right, left. `STANDARD-SOUND` and machine words center all 16 voices before applying machine values.
  - Updated `examples/music.fs` (use `INSTRUMENT-PAN` for standard sound and remove Amiga instrument panning), `examples/shmup-amiga.fs` (remove instrument panning), `examples/fur-elise.fs` and `examples/pastoral.fs` (replace MML `P` with `VOICE-PAN` for voices 5–8). All 4 completed without errors on Windows 11 with `MASTER-VOLUME` 0 (`shmup-amiga.fs` loaded with `NO-AUTORUN` then ran `SET-INSTRUMENTS`). On 2026-11-22 played `fur-elise.fs`, `pastoral.fs` and `music.fs` through on physical Linux. The user reported “no problems” (no dropouts or distortion, clear stereo separation). The same day played about 13 seconds of `shmup-amiga.fs` music without starting the game (load with `NO-AUTORUN`, run `SET-INSTRUMENTS`, advance stage 1 music with `START-MUSIC` and `MUSIC-TICK`). The user replied “OK” (melody and drums left, chords and bass right). In-game effects were outside listening. This completed 1242.
  - See “VOICE-PAN sets a voice's sides, times its instrument's” in `src/tests/sound_voice_test.zig` and machine library tests in `src/tests/audio_test.zig`.

## 12. Replacing `SNES-FRAMES` (1188)

### 12.1 Forth model timing breakdown (2026-11-22)

As a first step for section 7 item 5, measured where the Forth-only SNES model (`include/snes-dsp-audio.fs` without `SNES-FRAMES`) spends time per frame. After the user stopped other applications and approved, used a ReleaseFast `-Dcpu=baseline` executable on physical Linux (Ubuntu 26.04.1 LTS, Intel Core i7-8700K). For 6 workloads from `measure-snes-dsp-audio.py`, `tests/scripts/profile-snes-dsp-audio.py --measure` starts after 256 frames, times 4096 `SD-STEP` calls and individual repeated frame generation words, then takes medians across 3 fresh processes ([measurements](../measurements/2026-11-22-snes-dsp-forth-profile.json)). Repeating words separately advances voice state. Figures indicate cost per call without giving an exact decomposition of any one frame.

Cost per call (8-voice workload, little variation across workloads)

| Word | Purpose | Per call |
| --- | --- | ---: |
| `SD-CONSUME` | Decode 1 compressed sample (BRR) nibble and manage blocks and loops | About 2.7 µs |
| `SD-GAUSS-SAMPLE` | Table-based 4-point interpolation | About 1.3 µs |
| `SD-ENV-STEP` | Envelope | About 1.1 µs |
| `SD-VOICE` | All work for 1 voice (3 above, pitch, noise, ENVX/OUTX writes) | About 4.7 µs (16.4 µs at maximum pitch) |
| Mixing | Add 1 voice's left and right to main and echo sums | About 0.7 µs |
| `SD-FIR` | 8 taps for one side | About 1.7 µs |
| `SD-ECHO` | Both FIRs, echo buffer reads/writes and output | About 5.0 µs |

Frame time (real-time budget 31.25 µs) and shares

| Workload | Per frame | Real-time factor | 8 voices | Mixing | Echo | Rest | Decoding + interpolation + FIR | If those costs were 0 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| one_voice | 20.1 µs | 1.55× | 37% | 27% | 25% | 11% | 5.2 µs (26%) | 14.9 µs (2.10×) |
| eight_voices | 51.8 µs | 0.60× | 73% | 11% | 10% | 6% | 19.9 µs (38%) | 31.9 µs (0.98×) |
| brr_filter3_pitchmax | 145.2 µs | 0.22× | 91% | 4% | 4% | 2% | 107.6 µs (74%) | 37.6 µs (0.83×) |
| adsr_shared_noise | 48.8 µs | 0.64× | 72% | 11% | 10% | 7% | 19.8 µs (41%) | 29.0 µs (1.08×) |
| echo_fir8 | 55.7 µs | 0.56× | 68% | 14% | 11% | 8% | 20.0 µs (36%) | 35.7 µs (0.88×) |
| dense_8khz_reg_ram | 51.9 µs | 0.60× | 73% | 10% | 10% | 7% | 19.8 µs (38%) | 32.1 µs (0.97×) |

“Decoding + interpolation + FIR” sums nibbles per frame derived from pitch registers × `SD-CONSUME`, active voices × `SD-GAUSS-SAMPLE` and 2×`SD-FIR`. These correspond to the 3 components in section 7 item 5.

Findings

- Even moving the 3 computations to the core at zero cost would yield only 0.83–1.08× real time on 8-voice workloads. Remaining time accumulates from Forth calls for per-voice envelopes, pitch and state access, mixing and echo buffer reads/writes. Actual performance will be slower because component calls themselves cost time.
- The Forth-only model runs slower on this machine than in earlier records (8 voices at 1.44× on WSL) due to CPU differences. Earlier core `SNES-FRAMES` results were 28–48× real time.
- Costs are spread across operations. Only maximum pitch gives decoding (32 nibbles/frame) a 74% share.

Splitting into only the 3 fine-grained components in section 7 item 5 therefore appears unlikely to sustain real time. The user decided to “first speed up the Forth model, measure, and add only what is still needed as machine-independent core components. If that still falls short, discuss again” (2026-11-22).

### 12.2 Forth model rewrite (2026-11-22)

Rewrote frame generation words in `include/snes-dsp-audio.fs` with unchanged results.

- On this runtime measured about 55 ns per call to a word with locals (about 14 ns without), 120 ns for a 4-way `CASE` and 4 ns per primitive. `SD-V@` (with locals) read a voice field in 72 ns and was called hundreds of times per frame.
- Copy the voice record (14 cells) into fixed-address workspace `SD-WK` before calculation and copy back afterward (`SD-LOAD`, `SD-SAVE`). Workspace field addresses are constants, allowing reads in about 9 ns each.
- Removed locals and `CASE` from inner frame words (`SD-WCONSUME` `SD-WENV` `SD-WGAUSS` `SD-WVOICE` `SD-WMIX` `SD-FIRS` `SD-ECHO` etc.). Implemented sign extension and saturation (equivalent to `SD-S8` `SD-S16` `SD-SAT`) as inline expansion words such as `SD-S8,`. Combined left and right FIR in one loop.
- Retained original words taking voice numbers (`SD-CONSUME` `SD-START` `SD-ENV-STEP` `SD-GAUSS-SAMPLE` `SD-VOICE`, `SD-V@` `SD-V!` `SD-BRR`) with identical stack effects. State layout (`SD-VOICES` etc.) remains unchanged so switching directly to core `SNES-FRAMES` works. Removed `SD-FIR` `SD-ADD-MIX` `SD-PUBLISH` `SD-ENV-PHASE` (unused in tests and examples).
- Moved key-on, key-off and soft reset checks from a preliminary loop over all voices to the beginning of each voice iteration. Key-on writes only that voice's record and its ENDX bit, so reordering preserves results.

Verification passed 19 groups in `verify-snes-dsp-audio.py` on 4 standard/no-debug/no-float/no-audio configurations with pre-rewrite results. All 6 workloads in `measure-snes-dsp-audio.py` (all PCM, state and ARAM) passed using both Forth alone and core calculations, with PCM and ARAM fingerprints unchanged. `verify-snes-dsp-native.py` (Forth/core comparison), `verify-snes-dsp-audio-stream.py` and `verify-model-common-words.py` also passed.

Speed on the same Linux machine after user approval (`measure-snes-dsp-audio.py --measure`, 6 workloads of 16384 frames each, median across 7 fresh processes. [Forth](../measurements/2026-11-22-snes-dsp-forth-timing-rewritten.json), [core calculations](../measurements/2026-11-22-snes-dsp-native-timing-linux.json), [post-rewrite breakdown](../measurements/2026-11-22-snes-dsp-forth-profile-rewritten.json))

| Workload | Before (`SD-STEP` only) | After (`SD-STEP` only) | After (full `SD-RENDER`) | Real-time factor | With `SNES-FRAMES` | Real-time factor |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| one_voice | 20.1 µs | 10.4 µs | 12.2 µs | 2.57× | 1.90 µs | 16.4× |
| eight_voices | 51.8 µs | 18.4 µs | 20.2 µs | 1.54× | 2.00 µs | 15.6× |
| brr_filter3_pitchmax | 145.2 µs | 39.5 µs | 42.4 µs | 0.74× | 2.22 µs | 14.1× |
| adsr_shared_noise | 48.8 µs | 18.5 µs | 20.4 µs | 1.53× | 2.01 µs | 15.5× |
| echo_fir8 | 55.7 µs | 20.5 µs | 22.2 µs | 1.41× | 2.06 µs | 15.2× |
| dense_8khz_reg_ram | 51.9 µs | 18.2 µs | 21.6 µs | 1.44× | 2.85 µs | 11.0× |

`SD-STEP` alone became 2.0–3.7× faster. The 8-voice workload exceeded real time in Forth alone but had only 1.4–1.5× headroom. Maximum pitch remained at 0.74×.

After rewriting, per-call costs for 8 voices (words taking voice numbers include about 0.3 µs of record transfers) were `SD-CONSUME` 0.70 µs, `SD-GAUSS-SAMPLE` 0.45 µs, `SD-ENV-STEP` 0.51 µs, `SD-VOICE` 1.34 µs (3.95 µs at maximum pitch), mixing 0.40 µs, both FIRs 1.63 µs and `SD-ECHO` 2.72 µs.

### 12.3 Estimated impact of separate components

The post-rewrite breakdown supports the following estimates for moving the 3 components in section 7 item 5 to the core.

- Candidates include both FIRs (1.6 µs), interpolation (about 0.3 µs per voice×8) and arithmetic for nibble decoding (about 0.2 µs per nibble). Together these account for about 4 µs per frame at 8 voices and about 10 µs at maximum pitch.
- Forth must still prepare component calls. SNES FIR wraps the first 7 taps' sum to 16 bits before adding tap 8. Interpolation wraps the first 3 points' sum to 16 bits before adding point 4. Coefficients are spaced 16 register addresses apart and history uses a circular buffer. A generic component such as “sum of products with per-term right shifts” requires Forth to reorder coefficients and history or call twice across the wrap boundary. Preparation would consume much of the saved time.
- The model reads ARAM per nibble, allowing intervening writes to change results (used by echo writes and 8 kHz RAM write workloads). This rules out a component decoding entire blocks ahead. Forth must still manage block starts, loops and ENDX per nibble.
- Even with all 3 components, estimates give about 14–16 µs for 8 voices (about 2× real time) and 30–35 µs at maximum pitch (about 0.9–1.0×), far from `SNES-FRAMES` at about 2 µs (11–16×). Remaining Forth time accumulates from primitives costing about 4 ns each on this runtime. Further rewrites are unlikely to reduce it much.

Fine-grained components may miss real time at maximum pitch and leave only about 2× headroom for 8 voices. These estimates derive from the breakdown. The components were never built and measured.

### 12.4 Decision (user, 2026-11-22)

**Keep `SNES-FRAMES` in the core.** Cancel section 7 item 5's decision to remove it and substitute machine-independent components. Measurements and estimates in sections 12.1–12.3 show insufficient real-time headroom with fine-grained generic components. This is an exception to the machine-independent core policy (1184). Adopt the optimized Forth model (section 12.2). The pure Forth model without `SNES-FRAMES` remains for reference and builds without audio words. This conclusion closed 1188.
