\ Sound output for play.fs: the two sums of apu.fs become samples of 16 bits, 48000 in a second, for one PCM stream.
\ It is loaded into the vocabulary NES.

\ ---- The mixer of the NES (nesdev wiki, "APU Mixer"): pulses 95.88 / (8128/p + 100), the rest 159.79 / (1/t + 100),
\ where t = triangle/8227 + noise/12241 + DMC/22638. The whole range 0 to 1 is FULL here.
28000 CONSTANT FULL
: PULSE-MIX ( sum -- n ) DUP 9588 FULL 100 */ * SWAP 100 * 8128 WHOLE * + / ;
: OTHER-MIX ( sum -- n ) 10 RSHIFT DUP 15979 FULL 100 */ * SWAP 100 * 1000000000 1024 * + / ;
\ A level that stays is no sound: a filter takes it away, about 37 Hz, as in the Famicom.
VARIABLE STILL VARIABLE STILL? \ the mean level times 65536; false: take the first sample for it
: NO-STILL ( level -- n ) \ 317 / 65536 = 2 pi 37 / 48000
 STILL? @ 0= IF DUP 16 LSHIFT STILL ! TRUE STILL? ! THEN
 16 LSHIFT STILL @ - DUP 317 * 16 ARSHIFT STILL +! 16 ARSHIFT -32768 MAX 32767 MIN ;
CREATE SAMPLES MOST-SAMPLES 2* ALLOT
: SAMPLES-MIX ( -- ) \ the sound of the last picture
 SAMPLES# @ 0 ?DO PULSE-SUM I CELLS + @ PULSE-MIX OTHER-SUM I CELLS + @ OTHER-MIX + NO-STILL SAMPLES I 2* + W! LOOP ;

\ ---- The stream
DEFER HOST-SOUND-OPEN ( -- ) DEFER HOST-SOUND-CLOSE ( -- )
DEFER HOST-SOUND-WRITE ( c-addr n -- written ) DEFER HOST-SOUND-QUEUED ( -- n )
VARIABLE PCM
: REAL-SOUND-OPEN ( -- ) 48000 1 8192 PCM-OPEN THROW PCM ! ;
: REAL-SOUND-WRITE ( c-addr n -- written ) PCM @ PCM-WRITE THROW ;
: REAL-SOUND-QUEUED ( -- n ) PCM @ PCM-QUEUED THROW ;
: PCM-SHUT ( -- ) PCM @ PCM-CLOSE THROW 0 PCM ! ;
: REAL-SOUND-CLOSE ( -- ) PCM @ IF PCM-SHUT THEN ;

TRUE VALUE SOUND-ON           \ FALSE TO SOUND-ON: the next game is silent
VARIABLE SOUND-OPEN?
2400 CONSTANT SOUND-GOAL      \ samples in the stream after each picture: 50 ms
VARIABLE SOUND-MEAN           \ how many there are, over about 16 pictures, times 16
VARIABLE SOUND-GAPS VARIABLE SOUND-LOST \ of the last game: how often the stream was empty; samples that were left out
CREATE SILENCE SOUND-GOAL 2* ALLOT SILENCE SOUND-GOAL 2* ERASE
: SOUND-PUT ( c-addr n -- ) TUCK HOST-SOUND-WRITE - SOUND-LOST +! ;
: SOUND-FILL ( -- ) SILENCE SOUND-GOAL 800 - SOUND-PUT SOUND-GOAL 16 * SOUND-MEAN ! ; \ a picture has about 800
\ The clock of the sound device and that of the pictures differ a little. With too few samples in the stream the next
\ picture gets more of them, with too many fewer: at most one in 200, which nobody hears.
: SOUND-TUNE ( queued -- )
 SOUND-MEAN @ 16 / - SOUND-MEAN +! SOUND-GOAL SOUND-MEAN @ 16 / - STEP-48K * SOUND-GOAL 50 * /
 STEP-48K 200 / TUCK MIN SWAP NEGATE MAX STEP-48K + NEXT-STEP ! ;
: SOUND-SEND ( -- ) \ after each picture
 SOUND-OPEN? @ 0= IF EXIT THEN
 HOST-SOUND-QUEUED DUP 0= IF 1 SOUND-GAPS +! SOUND-FILL THEN
 SAMPLES-MIX SOUND-GOAL 2* > IF SAMPLES# @ SOUND-LOST +! ELSE SAMPLES SAMPLES# @ SOUND-PUT THEN \ the device stood still: do not stay behind the picture
 HOST-SOUND-QUEUED SOUND-TUNE ;
: SOUND-STOP ( -- ) SOUND-OPEN? @ IF HOST-SOUND-CLOSE FALSE SOUND-OPEN? ! THEN ; \ after an error the next game tries again
\ A device takes up to 80 ms of sound at once, and may start 0.1 s later. What is sent in that time would keep the sound behind
\ the picture. So silence is sent until it goes at the speed of sound (1600 samples in 33 ms) twice running: the first time may
\ be a device that was slow to take its first part. The game waits, at most a second.
: DEVICE-WAIT { | since steady -- }
 SOUND-FILL HOST-NOW TO since
 1000 0 DO
 HOST-SOUND-QUEUED 0= IF
 HOST-NOW since - 20000 > IF steady 1+ ELSE 0 THEN TO steady
 steady 2 = IF -1 SOUND-GAPS ! LEAVE THEN \ the first picture finds the stream empty: no gap
 SOUND-FILL HOST-NOW TO since THEN
 1 HOST-WAIT LOOP ;
: SOUND-START ( -- )
 SOUND-STOP
 0 SOUND-LOST ! 0 SOUND-GAPS ! FALSE STILL? ! STEP-48K NEXT-STEP !
 SOUND-ON IF HOST-SOUND-OPEN TRUE SOUND-OPEN? ! DEVICE-WAIT THEN ;
