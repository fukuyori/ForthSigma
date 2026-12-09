\ The sound unit of the NES (2A03, NTSC): two pulses, triangle, noise, DMC and its interrupts.
\ INCLUDE emu/6502/6502.fs first. The words are in the vocabulary NES-APU.
\ Nothing is computed until the CPU touches a register or a picture ends. Then each channel goes on alone
\ from one change of its output to the next. tests/apu_model.py does the same cycle by cycle.
\ Time is in CPU cycles. A write in cycle c comes before what the unit does in cycle c. Odd cycles are "put" cycles.
BASE @ DECIMAL
VOCABULARY NES-APU
ALSO M6502 ALSO NES-APU DEFINITIONS

\ ---- Output. The mixer has two groups: the pulses, and the rest. A change of a level at any time goes into two
\ samples in proportion; after SOUND-END a sample is the exact mean of the level in its time, times 2^20.
20 CONSTANT SHARE-BITS 1 SHARE-BITS LSHIFT CONSTANT WHOLE
28122 CONSTANT STEP-48K  \ samples in a cycle, times 2^20: 48000 samples in a second
VARIABLE SAMPLE-STEP STEP-48K SAMPLE-STEP ! VARIABLE NEXT-STEP STEP-48K NEXT-STEP ! \ the second is taken by SOUND-NEXT
2048 CONSTANT MOST-SAMPLES
CREATE PULSE-SUM MOST-SAMPLES 2 + CELLS ALLOT CREATE OTHER-SUM MOST-SAMPLES 2 + CELLS ALLOT
VARIABLE SOUND-BASE VARIABLE SOUND-SHARE   \ the cycle of the last SOUND-END, and the part of a sample before it
VARIABLE PULSE-LAST VARIABLE OTHER-LAST    \ the level at the end of the samples given out
: POSITION ( cycle -- n ) SOUND-BASE @ - SAMPLE-STEP @ * SOUND-SHARE @ + ;
: CHANGE ( delta cycle sums -- )
 SWAP POSITION DUP SHARE-BITS RSHIFT CELLS ROT + SWAP WHOLE 1- AND ( delta cell share )
 ROT TUCK * ( cell delta part ) ROT 2DUP CELL+ +! >R SWAP SHARE-BITS LSHIFT SWAP - R> +! ;

\ ---- Channels. The fields are the same for all, as far as a channel has them.
: CHANNEL-CELL ( n "name" -- ) >R : R> CELLS POSTPONE LITERAL POSTPONE + POSTPONE ; ; \ "name" ( channel -- cell )
: FIELDS ( n "name" ... -- ) 0 DO I CHANNEL-CELL LOOP ;
25 FIELDS .DONE .START .DECAY .DIVIDER .LOOP .CONSTANT .VOLUME .LENGTH .ENABLED .PERIOD .NEXT .STEP .LEVEL .DUTY .SWEEP-ON .SWEEP-PERIOD .NEGATE .SHIFT .SWEEP-DIVIDER .SWEEP-RELOAD .FIRST .LINEAR .LINEAR-LOAD .LINEAR-RELOAD .MODE
25 CELLS CONSTANT /CHANNEL
CREATE CHANNELS /CHANNEL 4 * ALLOT
CHANNELS CONSTANT PULSE1 PULSE1 /CHANNEL + CONSTANT PULSE2 PULSE2 /CHANNEL + CONSTANT TRIANGLE TRIANGLE /CHANNEL + CONSTANT NOISE
VARIABLE A.NOW \ everything before this cycle is done
: LEVEL! ( level cycle channel sums -- )
 { level cycle channel sums -- } level channel .LEVEL @ - ?DUP IF cycle sums CHANGE level channel .LEVEL ! THEN ;
: TICKS ( to next period -- n ) -ROT - DUP 0> IF 1- SWAP / 1+ ELSE 2DROP 0 THEN ; \ how many of next, next+period ... are before "to"

: ENVELOPE ( channel -- level ) DUP .CONSTANT @ IF .VOLUME @ ELSE .DECAY @ THEN ;
: ENVELOPE-CLOCK { c -- }
 c .START @ IF 0 c .START ! 15 c .DECAY ! c .VOLUME @ c .DIVIDER ! EXIT THEN
 c .DIVIDER @ IF -1 c .DIVIDER +! EXIT THEN c .VOLUME @ c .DIVIDER !
 c .DECAY @ IF -1 c .DECAY +! ELSE c .LOOP @ IF 15 c .DECAY ! THEN THEN ;
: LENGTH-CLOCK { c -- } c .DONE @ A.NOW @ = IF EXIT THEN c .LENGTH @ IF c .LOOP @ 0= IF -1 c .LENGTH +! THEN THEN ;

\ Pulses
CREATE DUTIES 2 C, 6 C, 30 C, 249 C, \ bit n is the output in step n
: SWEEP-TARGET { c -- period }
 c .PERIOD @ DUP c .SHIFT @ RSHIFT c .NEGATE @ IF - c .FIRST @ - 0 MAX ELSE + THEN ;
: MUTED? ( pulse -- flag ) DUP .PERIOD @ 8 < SWAP SWEEP-TARGET 2047 > OR ;
: SWEEP-CLOCK { c -- }
 c .SWEEP-DIVIDER @ 0= DUP c .SWEEP-ON @ 0<> AND c .SHIFT @ 0<> AND IF c MUTED? 0= IF c SWEEP-TARGET c .PERIOD ! THEN THEN
 c .SWEEP-RELOAD @ OR IF c .SWEEP-PERIOD @ c .SWEEP-DIVIDER ! 0 c .SWEEP-RELOAD ! ELSE -1 c .SWEEP-DIVIDER +! THEN ;
: PULSE-RUN { goal c | volume duty period next step -- }
 c .LENGTH @ IF c MUTED? IF 0 ELSE c ENVELOPE THEN ELSE 0 THEN TO volume
 c .PERIOD @ 1+ 2* TO period c .NEXT @ TO next c .STEP @ TO step
 volume 0= IF
  0 A.NOW @ c PULSE-SUM LEVEL!
  goal next period TICKS DUP step + 7 AND c .STEP ! period * next + c .NEXT ! EXIT
 THEN
 DUTIES c .DUTY @ + C@ TO duty
 duty step RSHIFT 1 AND volume * A.NOW @ c PULSE-SUM LEVEL!
 BEGIN next goal < WHILE
  step 1+ 7 AND TO step duty step RSHIFT 1 AND volume * next c PULSE-SUM LEVEL! next period + TO next
 REPEAT next c .NEXT ! step c .STEP ! ;

\ Triangle. Above 27 kHz (period 0 or 1) it stands still. The weights are 10^9 / 8227, 12241 and 22638.
121551 CONSTANT TRIANGLE-WEIGHT 81693 CONSTANT NOISE-WEIGHT 44173 CONSTANT DMC-WEIGHT
: TRIANGLE-LEVEL ( step -- level ) DUP 16 < IF 15 SWAP - ELSE 16 - THEN TRIANGLE-WEIGHT * ;
: TRIANGLE-RUN { goal | period next step -- }
 TRIANGLE .PERIOD @ 1+ TO period TRIANGLE .NEXT @ TO next
 TRIANGLE .LENGTH @ 0= TRIANGLE .LINEAR @ 0= OR period 3 < OR IF goal next period TICKS period * next + TRIANGLE .NEXT ! EXIT THEN
 TRIANGLE .STEP @ TO step
 BEGIN next goal < WHILE step 1+ 31 AND TO step step TRIANGLE-LEVEL next TRIANGLE OTHER-SUM LEVEL! next period + TO next REPEAT
 next TRIANGLE .NEXT ! step TRIANGLE .STEP ! ;
: LINEAR-CLOCK ( -- )
 TRIANGLE .LINEAR-RELOAD @ IF TRIANGLE .LINEAR-LOAD @ TRIANGLE .LINEAR ! ELSE TRIANGLE .LINEAR @ IF -1 TRIANGLE .LINEAR +! THEN THEN
 TRIANGLE .LOOP @ 0= IF 0 TRIANGLE .LINEAR-RELOAD ! THEN ;

\ Noise: a shift register of 15 bits, here in .STEP. Up to 9 steps (14 in the long mode) need only bits that are there already.
CREATE NOISE-PERIODS 4 , 8 , 16 , 32 , 64 , 96 , 128 , 160 , 202 , 254 , 380 , 508 , 762 , 1016 , 2034 , 4068 ,
: NOISE-STEPS ( bits n -- bits ) \ n at most 9 or 14
 { bits n -- } bits n RSHIFT bits bits NOISE .MODE @ IF 6 ELSE 1 THEN RSHIFT XOR 1 n LSHIFT 1- AND 15 n - LSHIFT OR ;
: NOISE-RUN { goal | volume period next bits most -- }
 NOISE .LENGTH @ IF NOISE ENVELOPE NOISE-WEIGHT * ELSE 0 THEN TO volume
 NOISE .PERIOD @ TO period NOISE .NEXT @ TO next NOISE .STEP @ TO bits
 volume 0= IF
  0 A.NOW @ NOISE OTHER-SUM LEVEL! NOISE .MODE @ IF 9 ELSE 14 THEN TO most
  goal next period TICKS DUP period * next + NOISE .NEXT !
  BEGIN DUP WHILE bits OVER most MIN NOISE-STEPS TO bits most - 0 MAX REPEAT DROP bits NOISE .STEP ! EXIT
 THEN
 bits 1 AND 1- volume AND A.NOW @ NOISE OTHER-SUM LEVEL!
 BEGIN next goal < WHILE
  bits 1 NOISE-STEPS TO bits bits 1 AND 1- volume AND next NOISE OTHER-SUM LEVEL! next period + TO next
 REPEAT next NOISE .NEXT ! bits NOISE .STEP ! ;

\ DMC: one bit of a sample at a time. A fetch stops the CPU, so the CPU must know its time in advance: see DMC-PLAN.
CREATE DMC-PERIODS 428 , 380 , 340 , 320 , 286 , 254 , 226 , 214 , 190 , 160 , 142 , 128 , 106 , 84 , 72 , 54 ,
VARIABLE D.IRQ-ON VARIABLE D.LOOP VARIABLE D.PERIOD VARIABLE D.NEXT VARIABLE D.LEVEL VARIABLE D.SHOWN
VARIABLE D.ADDRESS VARIABLE D.SIZE VARIABLE D.AT VARIABLE D.LEFT
VARIABLE D.BUFFER                    \ the next byte, or -1
VARIABLE D.SHIFT VARIABLE D.BITS     \ the byte that plays, or -1 for silence; how many bits are left
VARIABLE D.START                     \ no fetch before this cycle after a start, or NEVER
VARIABLE D.IRQ                       \ the cycle from which its interrupt is active, or NEVER
VARIABLE DMC-WAIT                    \ cycles that the CPU still has to wait
VARIABLE DMA-FROM VARIABLE DMA-TO    \ the last sprite DMA: a fetch inside it costs less
: FETCH-WAIT ( cycle -- cycles ) \ by the results of blargg's sprdma_and_dmc_dma tests
 DUP DMA-FROM @ 1- = IF DROP 2 EXIT THEN                         \ in the cycle of the write to $4014
 DUP DMA-FROM @ DMA-TO @ WITHIN IF DMA-TO @ - DUP -3 = IF DROP 1 EXIT THEN -1 = IF 3 ELSE 2 THEN EXIT THEN
 DUP DMA-TO @ 3 + = IF 1 AND 2 + EXIT THEN 1 AND 3 + ;          \ one less three cycles after the end
: DMC-FETCH ( cycle -- )
 D.LEFT @ 0= D.BUFFER @ 0< 0= OR IF DROP EXIT THEN
 D.AT @ DUP READ-ENTRY + C@ D.BUFFER ! D.AT @ 1+ DUP 65535 > IF DROP $8000 THEN D.AT !
 DUP FETCH-WAIT DMC-WAIT +! -1 D.LEFT +! D.LEFT @ IF DROP EXIT THEN
 D.LOOP @ IF DROP D.ADDRESS @ D.AT ! D.SIZE @ D.LEFT ! EXIT THEN D.IRQ-ON @ IF 1+ D.IRQ ! ELSE DROP THEN ;
: DMC-SHOW ( cycle -- ) D.LEVEL @ D.SHOWN @ - ?DUP IF DMC-WEIGHT * SWAP OTHER-SUM CHANGE D.LEVEL @ D.SHOWN ! ELSE DROP THEN ;
: DMC-BIT ( cycle -- )
 D.SHIFT @ 0< 0= IF
  D.SHIFT @ DUP 1 RSHIFT D.SHIFT ! 1 AND IF D.LEVEL @ 126 < IF 2 D.LEVEL +! THEN ELSE D.LEVEL @ 1 > IF -2 D.LEVEL +! THEN THEN DUP DMC-SHOW
 THEN
 -1 D.BITS +! D.BITS @ IF DROP EXIT THEN
 8 D.BITS ! D.BUFFER @ DUP D.SHIFT ! 0< IF DROP EXIT THEN -1 D.BUFFER ! D.START @ NEVER = IF DMC-FETCH ELSE DROP THEN ;
: DMC-STARTED ( cycle -- ) D.START @ > IF D.START @ NEVER D.START ! DMC-FETCH THEN ;
: DMC-RUN ( to -- )
 A.NOW @ DMC-SHOW
 D.SHIFT @ D.BUFFER @ AND 0< D.START @ NEVER = AND IF \ silent
  DUP D.NEXT @ D.PERIOD @ TICKS DUP D.PERIOD @ * D.NEXT +! 8 D.BITS @ - + 7 AND 8 SWAP - D.BITS ! DROP EXIT
 THEN
 BEGIN D.NEXT @ OVER < WHILE D.NEXT @ DUP DMC-STARTED DUP DMC-BIT D.PERIOD @ + D.NEXT ! REPEAT DMC-STARTED ;
: DMC-PLAN ( -- cycle ) \ of the next fetch, or NEVER
 D.LEFT @ 0= IF NEVER EXIT THEN D.BUFFER @ 0< IF D.START @ EXIT THEN
 D.BITS @ 1- D.PERIOD @ * D.NEXT @ + D.START @ NEVER <> IF D.START @ MAX THEN ;

\ ---- The frame counter clocks envelopes and the linear counter (quarter), lengths and sweeps (half), and has an interrupt
VARIABLE F.BASE                      \ the cycle in which its count was 0
VARIABLE F.MODE VARIABLE F.INHIBIT   \ 1: five steps; 1: no interrupt
VARIABLE F.RESET                     \ the cycle of the new start after a write to $4017, or NEVER
VARIABLE F.IRQ                       \ the cycle from which its interrupt is active, or NEVER
VARIABLE F.CLEAR                     \ the cycle in which F.IRQ goes after a read, or NEVER
VARIABLE F.STEP                      \ number of the next step
: QUARTER ( -- ) PULSE1 ENVELOPE-CLOCK PULSE2 ENVELOPE-CLOCK NOISE ENVELOPE-CLOCK LINEAR-CLOCK ;
: HALF ( -- ) PULSE1 LENGTH-CLOCK PULSE1 SWEEP-CLOCK PULSE2 LENGTH-CLOCK PULSE2 SWEEP-CLOCK TRIANGLE LENGTH-CLOCK NOISE LENGTH-CLOCK ;
CREATE STEPS 7457 , 14913 , 22371 , 29828 , 29829 , 29830 , NEVER , 7457 , 14913 , 22371 , 37281 , 37282 , NEVER , NEVER ,
: STEP-CYCLE ( -- cycle ) F.MODE @ 7 * F.STEP @ + CELLS STEPS + @ F.BASE @ + ;
: STEP-FIND ( cycle -- ) 0 F.STEP ! BEGIN STEP-CYCLE OVER < WHILE 1 F.STEP +! REPEAT DROP ; \ after a change of the mode, until F.RESET
: FRAME-IRQ ( -- ) F.MODE @ F.INHIBIT @ OR 0= IF A.NOW @ 1+ F.IRQ @ MIN F.IRQ ! THEN ;
: HALF-NOW? ( cycle -- flag ) \ does the frame counter clock lengths in this cycle? Call APU-RUN with it first
 DUP F.RESET @ = IF DROP F.MODE @ 0<> EXIT THEN STEP-CYCLE <> IF FALSE EXIT THEN
 F.STEP @ DUP 1 = OVER 3 = F.MODE @ 0<> AND OR SWAP 4 = F.MODE @ 0= AND OR ;
: HALT! ( flag channel -- ) \ the halt (loop) flag: a clock of the length in this cycle still sees the old one
 A.NOW @ HALF-NOW? IF DUP LENGTH-CLOCK A.NOW @ OVER .DONE ! THEN .LOOP ! ;
: FRAME-STEP ( -- )
 F.STEP @ 1 F.STEP +! CASE
  0 OF QUARTER ENDOF 1 OF QUARTER HALF ENDOF 2 OF QUARTER ENDOF
  3 OF F.MODE @ IF QUARTER HALF ELSE FRAME-IRQ THEN ENDOF
  4 OF F.MODE @ IF 37282 F.BASE +! 0 F.STEP ! ELSE FRAME-IRQ QUARTER HALF THEN ENDOF
  FRAME-IRQ 29830 F.BASE +! 0 F.STEP !
 ENDCASE ;

: CHANNELS-TO ( cycle -- )
 DUP A.NOW @ = IF DROP EXIT THEN
 DUP PULSE1 PULSE-RUN DUP PULSE2 PULSE-RUN DUP TRIANGLE-RUN DUP NOISE-RUN DUP DMC-RUN A.NOW ! ;
: NEXT-EVENT ( -- cycle ) STEP-CYCLE F.RESET @ MIN F.CLEAR @ MIN ;
: EVENT ( cycle -- ) \ all that the frame counter does in this cycle
 DUP F.CLEAR @ = IF NEVER F.IRQ ! NEVER F.CLEAR ! THEN
 DUP F.RESET @ = IF F.BASE ! NEVER F.RESET ! 0 F.STEP ! F.MODE @ IF QUARTER HALF THEN EXIT THEN
 STEP-CYCLE = IF FRAME-STEP THEN ;
: APU-RUN ( cycle -- ) \ all before this cycle
 BEGIN NEXT-EVENT 2DUP > WHILE DUP CHANNELS-TO EVENT REPEAT DROP
 DUP A.NOW @ > IF CHANNELS-TO ELSE DROP THEN ;

VARIABLE MAPPER-IRQ NEVER MAPPER-IRQ ! \ the interrupt of the cartridge: active from this cycle, or NEVER
\ ---- The interrupt line. The CPU gets the time of the frame interrupt in advance.
VARIABLE LINE-PLANNED \ what the CPU knows: active from this cycle, or NEVER
: FRAME-IRQ-AT ( -- cycle ) \ active from this cycle, in the past or in the future
 F.CLEAR @ NEVER = IF F.IRQ @ NEVER <> IF F.IRQ @ EXIT THEN THEN
 F.MODE @ F.INHIBIT @ OR IF NEVER EXIT THEN
 A.NOW @ F.CLEAR @ NEVER <> IF F.CLEAR @ MAX THEN \ set again in this cycle or later
 F.BASE @ 29828 + MAX DUP F.BASE @ 29830 + > IF DROP F.BASE @ 29830 + 29828 + THEN
 F.RESET @ NEVER <> IF DUP F.RESET @ < 0= IF DROP F.RESET @ 29828 + THEN THEN 1+ ;
: DMC-IRQ-AT ( -- cycle ) \ also in the past or in the future
 D.IRQ @ NEVER <> D.LEFT @ 1 <> OR D.LOOP @ OR D.IRQ-ON @ 0= OR IF D.IRQ @ ELSE DMC-PLAN 1+ THEN ;
: LINE-UPDATE ( clear-cycle -- ) \ after an access that can change it; the cycle from which a flag that has gone is inactive
 FRAME-IRQ-AT DMC-IRQ-AT MIN MAPPER-IRQ @ MIN DUP LINE-PLANNED @ = IF 2DROP EXIT THEN
 DUP LINE-PLANNED @ > IF SWAP IRQ-CLEAR ELSE NIP THEN DUP LINE-PLANNED ! DUP NEVER = IF DROP ELSE IRQ-SET THEN ;

\ ---- Registers, at the cycle of the access
CREATE LENGTHS 10 C, 254 C, 20 C, 2 C, 40 C, 4 C, 80 C, 6 C, 160 C, 8 C, 60 C, 10 C, 14 C, 12 C, 26 C, 14 C,
 12 C, 16 C, 24 C, 18 C, 48 C, 20 C, 96 C, 22 C, 192 C, 24 C, 72 C, 26 C, 16 C, 28 C, 32 C, 30 C,
: LENGTH! ( byte channel -- ) \ in a cycle that clocks lengths: ignored when the length is not 0, which is clocked; else not clocked
 DUP .ENABLED @ 0= IF 2DROP EXIT THEN
 A.NOW @ HALF-NOW? IF A.NOW @ OVER .DONE ! DUP .LENGTH @ IF -1 OVER .DONE ! DUP LENGTH-CLOCK A.NOW @ SWAP .DONE ! DROP EXIT THEN THEN
 SWAP 3 RSHIFT LENGTHS + C@ SWAP .LENGTH ! ;
: ENVELOPE! { b c -- } b 5 RSHIFT 1 AND c HALT! b 4 RSHIFT 1 AND c .CONSTANT ! b 15 AND c .VOLUME ! ;
: PERIOD-LOW! ( byte channel -- ) .PERIOD DUP @ $700 AND ROT OR SWAP ! ;
: PERIOD-HIGH! ( byte channel -- ) .PERIOD DUP @ 255 AND ROT 7 AND 8 LSHIFT OR SWAP ! ;
: SWEEP! { b c -- } b 7 RSHIFT c .SWEEP-ON ! b 4 RSHIFT 7 AND c .SWEEP-PERIOD ! b 3 RSHIFT 1 AND c .NEGATE ! b 7 AND c .SHIFT ! 1 c .SWEEP-RELOAD ! ;
: PULSE! { b register c -- }
 register CASE
  0 OF b 6 RSHIFT c .DUTY ! b c ENVELOPE! ENDOF 1 OF b c SWEEP! ENDOF 2 OF b c PERIOD-LOW! ENDOF
  b c PERIOD-HIGH! 0 c .STEP ! 1 c .START ! b c LENGTH!
 ENDCASE ;
: ENABLE! ( flag channel -- ) 2DUP .ENABLED ! SWAP IF DROP ELSE 0 SWAP .LENGTH ! THEN ;
: ENABLES! { b cycle -- }
 b 1 AND PULSE1 ENABLE! b 2 AND PULSE2 ENABLE! b 4 AND TRIANGLE ENABLE! b 8 AND NOISE ENABLE! NEVER D.IRQ !
 b 16 AND 0= IF 0 D.LEFT ! NEVER D.START ! EXIT THEN D.LEFT @ IF EXIT THEN
 D.ADDRESS @ D.AT ! D.SIZE @ D.LEFT ! cycle 4 + cycle 1 AND - D.START ! ;
: FRAME! { b cycle -- }
 b 7 RSHIFT F.MODE ! b 6 RSHIFT 1 AND F.INHIBIT ! cycle 3 + cycle 1 AND - F.RESET ! cycle STEP-FIND F.INHIBIT @ IF NEVER F.IRQ ! NEVER F.CLEAR ! THEN ;
: REGISTER! { b register cycle -- }
 register 4 < IF b register PULSE1 PULSE! EXIT THEN register 8 < IF b register 4 - PULSE2 PULSE! EXIT THEN
 register CASE
   8 OF b 7 RSHIFT TRIANGLE HALT! b 127 AND TRIANGLE .LINEAR-LOAD ! ENDOF
  10 OF b TRIANGLE PERIOD-LOW! ENDOF
  11 OF b TRIANGLE PERIOD-HIGH! 1 TRIANGLE .LINEAR-RELOAD ! b TRIANGLE LENGTH! ENDOF
  12 OF b NOISE ENVELOPE! ENDOF
  14 OF b 7 RSHIFT NOISE .MODE ! b 15 AND CELLS NOISE-PERIODS + @ NOISE .PERIOD ! ENDOF
  15 OF 1 NOISE .START ! b NOISE LENGTH! ENDOF
  16 OF b 7 RSHIFT D.IRQ-ON ! b 6 RSHIFT 1 AND D.LOOP ! b 15 AND CELLS DMC-PERIODS + @ D.PERIOD ! D.IRQ-ON @ 0= IF NEVER D.IRQ ! THEN ENDOF
  17 OF b 127 AND D.LEVEL ! ENDOF
  18 OF b 64 * $C000 + D.ADDRESS ! ENDOF
  19 OF b 16 * 1+ D.SIZE ! ENDOF
  21 OF b cycle ENABLES! ENDOF
  23 OF b cycle FRAME! ENDOF
 ENDCASE ;
: APU-WRITE ( byte register cycle -- ) \ register 0-19, 21 and 23: the address without $4000
 DUP APU-RUN DUP >R REGISTER! R> 1+ LINE-UPDATE ;
: FRAME-FLAG? ( -- flag ) \ shown in two cycles even when the interrupt is off
 F.IRQ @ NEVER <> F.MODE @ 0= A.NOW @ 1- F.BASE @ - 29828 29830 WITHIN AND OR ;
: APU-STATUS ( cycle -- byte ) \ a read of $4015
 DUP APU-RUN
 PULSE1 .LENGTH @ 0<> 1 AND PULSE2 .LENGTH @ 0<> 2 AND OR TRIANGLE .LENGTH @ 0<> 4 AND OR NOISE .LENGTH @ 0<> 8 AND OR
 D.LEFT @ 0<> 16 AND OR FRAME-FLAG? 64 AND OR D.IRQ @ NEVER <> 128 AND OR SWAP ( byte cycle )
 F.IRQ @ NEVER <> F.CLEAR @ NEVER = AND IF DUP 1 AND 1 XOR + DUP F.CLEAR ! THEN 1+ LINE-UPDATE ; \ the flag goes before the next get cycle

\ ---- Samples
: SUM-UP ( n sums last -- ) \ changes become levels
 { n sums last -- } last @ n 0 ?DO sums I CELLS + TUCK @ + DUP ROT ! LOOP last ! ;
: SOUND-END ( -- n ) \ up to A.NOW: the first n cells of PULSE-SUM and OTHER-SUM are samples until SOUND-NEXT
 A.NOW @ POSITION SHARE-BITS RSHIFT DUP PULSE-SUM PULSE-LAST SUM-UP DUP OTHER-SUM OTHER-LAST SUM-UP ;
: KEEP-REST ( n sums -- ) \ the changes after the last whole sample are the first of the next part
 { n sums -- } n CELLS sums + 2@ sums n 2 + CELLS ERASE sums 2! ;
: SOUND-NEXT ( n -- )
 DUP IF DUP PULSE-SUM KEEP-REST DUP OTHER-SUM KEEP-REST THEN DROP
 A.NOW @ POSITION WHOLE 1- AND SOUND-SHARE ! A.NOW @ SOUND-BASE ! NEXT-STEP @ SAMPLE-STEP ! ;

: APU-RESET ( cycle -- ) \ the reset button: $4015 is written with 0, the frame counter starts again in its mode, its flag is clear
 DUP APU-RUN 0 OVER ENABLES! NEVER F.IRQ ! NEVER F.CLEAR ! DUP F.RESET ! DUP STEP-FIND 1+ LINE-UPDATE ;
: APU-POWER ( -- ) \ at cycle 0, after POWER-ON of the CPU
 \ as if $00 were written to $4017 just before: the frame interrupt is on, as on a real NES
 CHANNELS /CHANNEL 4 * ERASE 4 0 DO -1 CHANNELS I /CHANNEL * + .DONE ! LOOP 1 PULSE1 .FIRST ! 1 PULSE1 .NEXT ! 1 PULSE2 .NEXT ! 4 NOISE .PERIOD ! 1 NOISE .STEP !
 0 D.IRQ-ON ! 0 D.LOOP ! 428 D.PERIOD ! 427 D.NEXT ! 0 D.LEVEL ! 0 D.SHOWN ! $C000 D.ADDRESS ! 1 D.SIZE ! $C000 D.AT ! 0 D.LEFT !
 -1 D.BUFFER ! -1 D.SHIFT ! 8 D.BITS ! NEVER D.START ! NEVER D.IRQ ! 0 DMC-WAIT ! 0 DMA-FROM ! 0 DMA-TO !
 0 F.BASE ! 0 F.MODE ! 0 F.INHIBIT ! NEVER F.RESET ! NEVER F.IRQ ! NEVER F.CLEAR ! 0 F.STEP ! 0 A.NOW !
 PULSE-SUM MOST-SAMPLES 2 + CELLS ERASE OTHER-SUM MOST-SAMPLES 2 + CELLS ERASE 0 SOUND-BASE ! 0 SOUND-SHARE ! 0 PULSE-LAST !
 0 TRIANGLE-LEVEL DUP TRIANGLE .LEVEL ! SHARE-BITS LSHIFT OTHER-LAST !
 NEVER LINE-PLANNED ! 0 LINE-UPDATE ;
PREVIOUS PREVIOUS DEFINITIONS
BASE !
