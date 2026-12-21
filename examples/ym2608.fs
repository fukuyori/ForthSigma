\ YM2608 through the sound chip words: FM on the left, on the right and on both sides,
\ an SSG note, then the rhythm section.
\ Needs a build made with -Dymfm=true:
\   zig build -Dymfm=true
\   zig-out/bin/sigma examples/ym2608.fs
\ The rhythm section needs the chip's 8192-byte rhythm ROM, which FORTH/Sigma does not
\ include. Put your own copy at emu/roms/ym2608/ym2608_adpcm_rom.bin; without it the rhythm
\ part is silent and the rest plays.
\ The chip is computed in steps of 1/50 second (159744 ticks of the 7.9872 MHz clock,
\ 960 stereo frames at 48 kHz) and each step's PCM goes to a PCM stream.

REQUIRE-AUDIO ALSO AUDIO

7987200 CONSTANT YM-CLOCK
159744 CONSTANT STEP-TICKS
960 CONSTANT STEP-FRAMES
CREATE YM-PCM STEP-FRAMES 4 * ALLOT
CREATE ROM-BUF 8192 ALLOT
VARIABLE YM
VARIABLE STREAM
VARIABLE NOW

\ Write value to register reg at the current tick: ports 0 and 1 reach the lower
\ registers, ports 2 and 3 the upper ones (FM channels 4 to 6).
: YM! ( value reg -- )
  0 NOW @ YM @ SND-CHIP-WRITE THROW
  1 NOW @ YM @ SND-CHIP-WRITE THROW ;
: YMH! ( value reg -- )
  2 NOW @ YM @ SND-CHIP-WRITE THROW
  3 NOW @ YM @ SND-CHIP-WRITE THROW ;

\ Pass stereo frames from YM-PCM to the stream, waiting while it is full.
: SEND ( frames -- )
  YM-PCM SWAP
  BEGIN DUP 0> WHILE
    DUP 1000 STREAM @ SND-PCM-WAIT THROW DROP
    2DUP STREAM @ SND-PCM-WRITE THROW
    TUCK - >R 4 * + R>
  REPEAT 2DROP ;

\ Advance the chip by one step and play what it produced.
: STEP ( -- )
  STEP-TICKS NOW +!
  YM-PCM 0 NOW @ YM-PCM STEP-FRAMES YM @ SND-CHIP-RUN THROW
  DROP NIP SEND ;

: STEPS ( n -- )  0 ?DO STEP LOOP ;

\ One FM voice: operator 1 alone makes a sine with a slow decay. xt is YM! or YMH!.
: VOICE ( xt -- )
  >R
  1 48 R@ EXECUTE  8 64 R@ EXECUTE  31 80 R@ EXECUTE
  8 96 R@ EXECUTE  4 112 R@ EXECUTE  38 128 R@ EXECUTE
  127 68 R@ EXECUTE  127 72 R@ EXECUTE  127 76 R@ EXECUTE
  7 176 R> EXECUTE ;
: FREQ ( fnum block xt -- )
  >R  3 LSHIFT OVER 8 RSHIFT OR 164 R@ EXECUTE  255 AND 160 R> EXECUTE ;

\ Register 41 bit 7 turns on FM channels 4 to 6; register 7 enables the SSG's tone A.
: SETUP ( -- )
  128 41 YM!
  ['] YM! VOICE  ['] YMH! VOICE
  62 7 YM! ;

\ pan: 128 left, 64 right, 192 both.
: FM1-OFF ( -- )  0 40 YM! ;
: FM1-NOTE ( fnum block pan -- )  FM1-OFF  180 YM!  ['] YM! FREQ  240 40 YM! ;
: FM4-OFF ( -- )  4 40 YM! ;
: FM4-NOTE ( fnum block pan -- )  FM4-OFF  180 YMH!  ['] YMH! FREQ  244 40 YM! ;
: SSG-OFF ( -- )  0 8 YM! ;
: SSG-NOTE ( period -- )  DUP 255 AND 0 YM!  8 RSHIFT 1 YM!  12 8 YM! ;

\ Read the rhythm ROM and give it to the chip; false when the file is missing or short.
: LOAD-ROM ( -- flag )
  S" emu/roms/ym2608/ym2608_adpcm_rom.bin" R/O BIN OPEN-FILE IF DROP FALSE EXIT THEN
  >R  ROM-BUF 8192 R@ READ-FILE  SWAP 8192 = 0= OR  R> CLOSE-FILE DROP
  IF FALSE EXIT THEN
  ROM-BUF 8192 YM @ SND-CHIP-ROM THROW  TRUE ;

\ Rhythm keys: 1 bass drum, 2 snare drum, 4 top cymbal, 8 hi-hat, 16 tom, 32 rim shot.
: RHYTHM-SETUP ( -- )  63 17 YM!  30 24 DO 223 I YM! LOOP ;
: HIT ( key -- )  16 YM!  15 STEPS ;
: RHYTHM ( -- )  RHYTHM-SETUP  1 HIT  2 HIT  8 HIT  8 HIT  16 HIT  32 HIT  4 HIT  15 STEPS ;

: DEMO ( -- )
  SND-CHIP-YM2608 YM-CLOCK 48000 2 SND-CHIP-S16LE SND-CHIP-CREATE THROW YM !
  48000 2 4096 SND-PCM-OPEN THROW STREAM !
  0 NOW !  SETUP
  618 4 128 FM1-NOTE 20 STEPS
  779 4 64 FM1-NOTE 20 STEPS
  926 4 192 FM1-NOTE  618 5 192 FM4-NOTE  30 STEPS  FM1-OFF FM4-OFF
  119 SSG-NOTE 20 STEPS  SSG-OFF  5 STEPS
  LOAD-ROM IF RHYTHM ELSE ." No rhythm ROM at emu/roms/ym2608/ym2608_adpcm_rom.bin: rhythm skipped." CR THEN
  10 STEPS
  1 2000 STREAM @ SND-PCM-STOP THROW DROP
  STREAM @ SND-PCM-CLOSE THROW
  YM @ SND-CHIP-DESTROY THROW ;

DEMO
BYE
