\ YM2203 through the sound chip words: an FM arpeggio, an SSG arpeggio, then both.
\ Needs a build made with -Dymfm=true:
\   zig build -Dymfm=true
\   zig-out/bin/sigma examples/ym2203.fs
\ The chip is computed in steps of 1/50 second (80000 ticks of the 4 MHz clock,
\ 960 frames at 48 kHz) and each step's PCM goes to a PCM stream.

REQUIRE-AUDIO ALSO AUDIO

4000000 CONSTANT YM-CLOCK
80000 CONSTANT STEP-TICKS
960 CONSTANT STEP-FRAMES
CREATE YM-PCM STEP-FRAMES 2* ALLOT
VARIABLE YM
VARIABLE STREAM
VARIABLE NOW

\ Write value to register reg at the current tick: the address to port 0, the data to port 1.
: YM! ( value reg -- )
  0 NOW @ YM @ SND-CHIP-WRITE THROW
  1 NOW @ YM @ SND-CHIP-WRITE THROW ;

\ Pass frames from YM-PCM to the stream, waiting while it is full.
: SEND ( frames -- )
  YM-PCM SWAP
  BEGIN DUP 0> WHILE
    DUP 1000 STREAM @ SND-PCM-WAIT THROW DROP
    2DUP STREAM @ SND-PCM-WRITE THROW
    TUCK - >R 2* + R>
  REPEAT 2DROP ;

\ Advance the chip by one step and play what it produced.
: STEP ( -- )
  STEP-TICKS NOW +!
  YM-PCM 0 NOW @ YM-PCM STEP-FRAMES YM @ SND-CHIP-RUN THROW
  DROP NIP SEND ;

: STEPS ( n -- )  0 ?DO STEP LOOP ;

\ FM channel 1: operator 1 alone makes a sine with a slow decay; the SSG's tone A is on.
: SETUP ( -- )
  1 48 YM!  8 64 YM!  31 80 YM!  8 96 YM!  4 112 YM!  38 128 YM!
  127 68 YM!  127 72 YM!  127 76 YM!
  7 176 YM!
  62 7 YM! ;

: FM-OFF ( -- )  0 40 YM! ;
: FM-NOTE ( fnum block -- )
  FM-OFF  3 LSHIFT OVER 8 RSHIFT OR 164 YM!  255 AND 160 YM!  240 40 YM! ;
: SSG-OFF ( -- )  0 8 YM! ;
: SSG-NOTE ( period -- )  DUP 255 AND 0 YM!  8 RSHIFT 1 YM!  12 8 YM! ;

: DEMO ( -- )
  SND-CHIP-YM2203 YM-CLOCK 48000 1 SND-CHIP-S16LE SND-CHIP-CREATE THROW YM !
  48000 1 4096 SND-PCM-OPEN THROW STREAM !
  0 NOW !  SETUP
  617 4 FM-NOTE 15 STEPS  778 4 FM-NOTE 15 STEPS
  925 4 FM-NOTE 15 STEPS  617 5 FM-NOTE 15 STEPS  FM-OFF
  119 SSG-NOTE 15 STEPS  159 SSG-NOTE 15 STEPS
  190 SSG-NOTE 15 STEPS  239 SSG-NOTE 15 STEPS  SSG-OFF
  617 4 FM-NOTE  119 SSG-NOTE  30 STEPS  FM-OFF SSG-OFF  10 STEPS
  1 2000 STREAM @ SND-PCM-STOP THROW DROP
  STREAM @ SND-PCM-CLOSE THROW
  YM @ SND-CHIP-DESTROY THROW ;

DEMO
BYE
