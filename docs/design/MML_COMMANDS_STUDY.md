# Study of adding instrument commands to MML (1186)

English · [日本語](MML_COMMANDS_STUDY.ja.md) · [Index](README.md)

2026-11-21, baseline main 5ef0955. Sections 1–4 record the study, section 5 the user's decision (2026-11-21) and section 6 the implementation (1195). The `P` proposal in section 3.1 used a single position value. Section 5 settled on separate left and right levels.

## 1. Current state

MML in `src/core/sound_mml.zig` follows MSX BASIC `PLAY` (see “MSX MML” in `docs/design/DECISIONS.md`).

| Category | Characters |
| --- | --- |
| Commands in use | `A`–`G` (`+` `#` `-` `.`), `N` `R` `O` `L` `T` `V` `S` `M` `<` `>` and Sigma's addition `@` |
| Unsupported MSX BASIC commands | `X` and `=variable;` (use BASIC variables) |
| Unused letters | `H` `I` `J` `K` `P` `Q` `U` `W` `Y` `Z` |

Design 1184 keeps MML commands unchanged. Configure instruments using instrument words and switch with `@n` (item 5 of section 3.9 in `docs/design/SOUND_CORE_DESIGN_STUDY.md`). `@` can select 64 instruments (`instrument_count`).

## 2. Limitations of instrument words alone

Instrument words configure each instrument separately. Changing just one note mid-piece requires creating a separate instrument with those settings and switching via `@n`.

- Moving across the stereo field requires an instrument for each position.
- Note-specific changes such as applying vibrato only to long notes, detuning one note or connecting two notes smoothly likewise require creating and switching instruments.
- With a limit of 64 instruments, combinations can exhaust available slots.

Instrument words suffice for settings defining the instrument itself, such as waveform, envelope, filter, noise and modulation source.

## 3. Proposal

### 3.1 Candidate commands

Consider only settings users might change per note. Keep instrument-defining settings outside MML.

| Function | Proposed character | Arguments | Related instrument word |
| --- | --- | --- | --- |
| Pan | `P` | `P-64`–`P64` (negative left, 0 center) | `VOICE-PAN` |
| Vibrato | `Y` | `Ydepth,rate` (depth in cents, rate in Hz, same units as `VIBRATO`). `Y0` stops it | `VIBRATO` |
| Detuning | `K` | `K-100`–`K100` (cents) | None (new setting) |
| Glide to next note | `_` | Write after a note to slide to the next by portamento | `PORTAMENTO` |
| Connect without interruption | `&` | Write after a note to avoid retriggering the next | None (new setting) |
| Sounding duration ratio | `Q` | `Q1`–`Q8` (number of eighths of the note duration to sound) | `NOTE-LIMIT` (fixed duration) |

- `P` `Y` `K` `Q` apply from the next note of that voice and persist across `PLAY` calls like `O` and `L`. Reselecting an instrument with `@` preserves them. `BEEP` restores defaults. `_` and `&` apply only between the marked note and the next.
- In other MML dialects, `Q` and `&` have broadly similar meanings. `Y` can write sound registers and `K` and `_` can transpose, differing from Sigma (checked against MSX-MUSIC, PMD, ppmck and MXDRV documentation on 2026-12-31).
- Both `&` and `_` currently cause MML errors. Outside MML, `&` prefixes Sigma decimal numbers. MML strings use a separate parser, preventing conflicts.

### 3.1.1 Details to settle before adding commands

1. Syntax
   - Existing `number()` reads unsigned values. `P-64` and `K-100` require signed parsing. Keep `-` immediately after a note as a flat.
   - Continue reading `.` as a duration dot. Decide whether `Y` rates may include decimals and how to distinguish them from duration dots.
   - Whitespace changes results for `C-` versus `C -` and `C4.` versus `C4 .`. Decide how to handle `Y10,5` versus `Y10 , 5`, omitted arguments and extra `,`. Another option splits `Y` (depth) and another letter (rate) without `,`.
2. `_` and `&`
   - Should `&` connect only identical pitches (tie) or also different pitches (slur)?
   - Decide whether to allow intervening rests as in `C_R D`, `C&` at the end of `PLAY`, intervening `@` or connections to the next `PLAY`. Currently `PLAY` always stops sound at the end (`src/core/sound_engine.zig`).
   - Should `_` use the `PORTAMENTO` time, take a duration argument or glide throughout the next note?
3. `P` and `VOICE-PAN`. `P` specifies one position. `VOICE-PAN` has separate left and right volumes (negative reverses phase, default 65535 65535). Decide the position-to-volume formula, center volume, preservation of instrument phase inversion and limits at the extremes.
4. `Y` and `VIBRATO`. Should `Y` use the start delay from `VIBRATO`? Should `Y0` also disable instrument vibrato?
5. `Q` and `NOTE-LIMIT`. `Q` specifies a fraction of note duration and `NOTE-LIMIT` milliseconds from onset. Decide precedence, whether duration includes dots and whether `Q` applies to notes joined with `&` or `_`.
6. Relationship of instrument word and command values. Add or replace? This varies by command depending on decisions 2–5.

### 3.2 Correspondence with MOD effects

Selected effects from `src/core/sound_mod.zig` related to the commands and instrument words above. Also implemented are 5, 6, 9, B, D, F, E0, E1, E2, E6, E9, EA, EB, EC, ED and EE (EC note cut relates to `Q` and `NOTE-LIMIT`). Missing effects are 8, E3, E4, E5, E7, E8 and EF. Although E5 is absent, sample header finetune is used. MOD handles effects separately from MML (`PLAY`), so adding commands leaves MOD playback unchanged.

The table maps similar functions. Behavior can differ.

| MOD effect | Implemented | MML command (proposal) | Instrument word |
| --- | --- | --- | --- |
| 0 Arpeggio | Yes | None | None |
| 1, 2 Pitch slide up/down | Yes | None | `PITCH-SWEEP` |
| 3 Tone portamento | Yes | `_` | `PORTAMENTO` |
| 4 Vibrato | Yes | `Y` | `VIBRATO` |
| 7 Tremolo | Yes | None | `VOLUME-MOD` (uses a source voice) |
| 8 Panning | No | `P` | `VOICE-PAN` |
| A Volume slide | Yes | None | `ENVELOPE` |
| C Volume | Yes | `V` | None |
| E5 Finetune | No | `K` | None |

- MOD 1 and 2 adjust period each tick, 3 closes the period gap at a specified speed, and 4 varies pitch using period and phase increments. They differ in both units and progression from `PITCH-SWEEP`, `PORTAMENTO` and `VIBRATO` expressed in cents and milliseconds. A changes current volume incrementally. Conditions for replacing it with `ENVELOPE` remain undecided.
- Even after moving MOD voices into the voice collection in 1189, these differences left open whether MML commands and MOD effects could share processing (subsequently checked).
- Arpeggio and tremolo are outside the proposed MML command set.

## 4. Decisions requested

1. Should commands be added? A keeps the existing 1184 decision to add none. B adds selected candidates from section 3.1.
2. For B, which of the 6 commands in section 3.1 should be added and should the proposed characters be retained?
3. For B, settle details in section 3.1.1.
4. For B, decide whether to add commands alongside 1189 (standard audio implementation) or after 1189.

## 5. Decision (user, 2026-11-21)

The 4 questions in section 4 were settled as follows. Implement separately after 1189 (tque 1195). `P` specifies left and right levels independently. A single position value would always leave one side at 100%, preventing the desired stereo placement (user decision, 2026-11-21).

| Item | Decision |
| --- | --- |
| Add commands? | Yes. Only per-note settings become commands. Keep instrument-defining settings in instrument words |
| Commands and characters | Add all 6 from section 3.1 with proposed characters, `P` (left/right levels), `Y` (vibrato), `K` (detuning in cents), `_` (glide), `&` (join), `Q` (duration ratio) |
| Negative values | `-` immediately after `P` or `K` or after the `,` in `P` is a sign. Immediately after a note it remains a flat |
| `Y` arguments | `Ydepth,rate`. Rate must be integer Hz. Missing rate or extra `,` is an error |
| Whitespace | Skip spaces between command and number and around `,` |
| Omission | `P` defaults to `P100,100`, `K` to `K0`, `Y` to `Y0` and `Q` to `Q8` |
| `&` | Join without retriggering. Equal pitches tie, different pitches slur (envelope continues) |
| `_` | Join without retriggering and glide from previous to next pitch. Use instrument `PORTAMENTO` time or the entire next note duration if 0 |
| `&` `_` errors | A following rest, end of `PLAY` or intervening `@` before the next note is an error. No connection across `PLAY` calls |
| `P` | `Pleft,right`. Set independent percentages from -100 to 100 (negative reverses phase). `P100,0` is left only, `P100,100` center. Multiply by instrument levels (`INSTRUMENT-PAN`, renamed from `VOICE-PAN` in 1239). Missing right value, extra `,` or out-of-range values are errors |
| `Y` | Initially follows instrument `VIBRATO`. `Ydepth,rate` replaces depth and rate while retaining instrument delay. `Y0` also stops instrument vibrato. `BEEP` restores instrument control |
| `Q` | Sound for the note duration including dots × `Q`/8 and treat the remainder as a rest. Use the shorter limit if `NOTE-LIMIT` also applies. For `&` or `_` chains apply only to the final note |
| `K` | Add to pitch (no corresponding instrument word) |
| Persistence | `P` `Y` `K` `Q` apply from the next note, persist across `PLAY` and `@`, and reset on `BEEP` |
| Timing | Implement separately after 1189 (standard audio implementation) as tque 1195 |

## 6. Implementation (1195, 2026-11-21)

- `src/core/sound_mml.zig` parses commands and places note-specific values (`pan_left` `pan_right` `detune` `vibrato` `gate_ticks` `join`) in `Event`. `Voice` holds persistent part values. `BEEP` and stop restore defaults by initializing `State.audio_voices`. The parser holds connection state for the next note after `&` and `_` within a single `PLAY`.
- `src/core/sound_engine.zig` multiplies instrument levels by `P`, replaces instrument vibrato depth and rate with `Y` and applies the `K` frequency multiplier at note onset. It counts `Q` in 1/50-second ticks and stops notes at `gate_ticks` (like normal note end, instrument release continues).
- `src/core/sound_voice.zig` provides `retune` (`&`, changes pitch and volume only) and `glideTo` (`_`, changes pitch over instrument `PORTAMENTO` duration or supplied sample count if 0).
- Implementation details
  - `Y` depth spans 0–65535 cents, rate 1–65535 Hz. `Y0,rate` is equivalent to `Y0`.
  - For sounding duration under `Q`, truncate `duration×Q÷8` in 1/50-second ticks with a minimum of 1 tick.
  - Between notes joined by `&` or `_` all commands except rests and `@` are allowed. Subsequent notes use new volume and `K` while retaining `P`, `Y` and instrument from the first note's onset.
  - If the initial note has already ended (envelope ended at 0 or `NOTE-LIMIT` stopped it), the joined note stays silent.
  - Notes joined after an `S` and `M` envelope continue the first note's envelope.
- Tests include 9 cases under “MML's commands for a note at a time” in `src/tests/sound_test.zig` (persistence and omission, `&` and `_` interactions with `Q`, errors, `Q` cutoff time, no retrigger on `&`, `_` glide duration, application of `P` `K` `Y` to voices and silent right channel with `P100,0`).
- Examples `examples/pastoral.fs` and `examples/fur-elise.fs` pan 8 voices using `P100,0` and `P0,100` in left, right, right, left order (same as Amiga settings before redesign).
- Listening was pending at this point (checked 2026-12-31 when the user heard all 6 commands `P` `Y` `K` `Q` `&` `_` behave as described on Windows). Linux and Mac runs were omitted by user decision on 2026-12-31 following Windows listening verification.
