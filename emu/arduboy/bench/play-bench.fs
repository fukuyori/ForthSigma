\ Speed of whole games (1690), SPECIFICATION.md 10. One process per run:
\   sigma -e 'INCLUDE emu/arduboy/bench/play-bench.fs S" game.hex" BENCH-UI BYE'
\ BENCH-HEADLESS: all devices, the picture expanded and the samples taken 60 times a virtual second.
\ BENCH-UI: AB-RUN's own frames with window, keys, sound and waiting.
\ tools/run-play-bench.py runs the core set and rejects runs during which the clock was set.
\ Hot traces (fast.fs) are used, as AB-PLAY does.
\ Warm-up 2 virtual seconds, then 10 virtual seconds are timed.
INCLUDE emu/arduboy/arduboy.fs
DECIMAL ALSO ARDUBOY DEFINITIONS
4096 CONSTANT BN-MAX CREATE BN-TIMES BN-MAX CELLS ALLOT VARIABLE BN-N
VARIABLE BN-LAST-POLL VARIABLE BN-POLL-GAP VARIABLE BN-INKEY VARIABLE BN-PAINT
: BN-US UTIME DROP ;
: BN-INKEY-HOOK BN-US DUP BN-LAST-POLL @ - BN-POLL-GAP @ MAX BN-POLL-GAP ! BN-LAST-POLL ! BN-INKEY @ EXECUTE ;
: BN-SORT { | t -- } \ insertion sort, about 600 values
 BN-N @ 1 ?DO BN-TIMES I CELLS + @ TO t I
 BEGIN DUP 0> IF DUP 1- CELLS BN-TIMES + @ t > ELSE FALSE THEN WHILE
 DUP 1- CELLS BN-TIMES + @ OVER CELLS BN-TIMES + ! 1- REPEAT t SWAP CELLS BN-TIMES + ! LOOP ;
: BN-FRAMES { frame-xt cycles | end t -- us }
 0 BN-N ! AB-CYCLES@ cycles + TO end BN-US
 BEGIN AB-CYCLES@ end < WHILE BN-US TO t frame-xt EXECUTE
 AB@HOST-DONE @ IF ." stopped by the user" CR -28 THROW THEN
 BN-N @ BN-MAX < IF BN-US t - BN-N @ CELLS BN-TIMES + ! 1 BN-N +! THEN REPEAT BN-US SWAP - ;
: BN-FIELD ( n addr u -- ) TYPE ." =" 0 <# #S #> TYPE SPACE ;
: BN-REPORT { us cycles -- }
 BN-SORT us S" us" BN-FIELD cycles S" cycles" BN-FIELD cycles 1000 * 16 / us / S" permille" BN-FIELD
 BN-N @ S" frames" BN-FIELD BN-TIMES BN-N @ 95 * 100 / CELLS + @ S" p95us" BN-FIELD
 BN-TIMES BN-N @ 1- CELLS + @ S" maxus" BN-FIELD ;
CREATE BN-PCM 4096 ALLOT
: BN-HEADLESS-FRAME
 1 AB@HOST-N +! AB@HOST-N @ 16000000 * 60 / AB@HOST-ORIGIN-CYCLE @ + AB-CYCLES@ - AB-RUN-CYCLES DROP
 BEGIN BN-PCM 2048 AB-PCM-READ 0= UNTIL AB-FRAMEBUFFER 2DROP ;
: BENCH-HEADLESS { | start -- }
 AB-LOAD AB-FAST-ON 0 AB-CYCLES@ AB@HOST-REBASE ['] BN-HEADLESS-FRAME 32000000 BN-FRAMES DROP
 AB-CYCLES@ TO start ['] BN-HEADLESS-FRAME 160000000 BN-FRAMES
 ." BENCH mode=headless " AB-CYCLES@ start - BN-REPORT CR AB-FAST-OFF ;
VARIABLE BN-UNDER VARIABLE BN-SENT VARIABLE BN-SHOWS
VARIABLE BN-LENGTH 160000000 BN-LENGTH !
: BN-UI { | start -- }
 TRUE AB@HOST-OPENED ! AB@HOST-OPEN-XT @ EXECUTE AB-FRAMEBUFFER DROP AB@HOST-SHOW-XT @ EXECUTE
 AB@HOST-CLOSES-XT @ EXECUTE AB@HOST-CLOSES ! AB@SOUND-DRAIN AB@AUDIO-OPEN
 AB@HOST-NOW-XT @ EXECUTE AB-CYCLES@ AB@HOST-REBASE
 ['] AB@HOST-FRAME 32000000 BN-FRAMES DROP
 AB@AUDIO-UNDERRUNS-XT @ EXECUTE BN-UNDER ! AB@AUDIO-SENT @ BN-SENT ! AB@HOST-SHOWS @ BN-SHOWS ! 0 AB@AUDIO-MAX !
 BN-US BN-LAST-POLL ! 0 BN-POLL-GAP ! AB-CYCLES@ TO start
 ['] AB@HOST-FRAME BN-LENGTH @ BN-FRAMES
 AB@AUDIO-UNDERRUNS-XT @ EXECUTE BN-UNDER @ - BN-UNDER ! \ before sorting and printing let the stream run dry
 ." BENCH mode=ui " AB-CYCLES@ start - BN-REPORT
 AB@HOST-SHOWS @ BN-SHOWS @ - S" shows" BN-FIELD AB@AUDIO-SENT @ BN-SENT @ - S" sent" BN-FIELD
 BN-UNDER @ S" underruns" BN-FIELD AB@AUDIO-MAX @ S" maxqueue" BN-FIELD
 BN-POLL-GAP @ S" pollgapus" BN-FIELD AB@HOST-CLOCK-JUMPS @ S" jumps" BN-FIELD CR ;
: BN-PLAY AB@HOST-INKEY-XT @ BN-INKEY ! ['] BN-INKEY-HOOK AB@HOST-INKEY-XT !
 FALSE AB@HOST-DONE ! ['] BN-UI CATCH AB-DISPOSE THROW ;
: BENCH-UI ( addr u -- ) AB-LOAD AB-FAST-ON BN-PLAY AB-FAST-OFF ;
\ Real-time check: a machine that only sleeps, 60 seconds with a black window and a silent
\ sound stream. Expected: permille=1000 and underruns=0.
CREATE BN-SLEEP $01 C, $E0 C, $03 C, $BF C, $88 C, $95 C, $FE C, $CF C, \ ldi r16,1 / out SMCR,r16 / sleep / rjmp .-2
: BENCH-REALTIME ( -- )
 8 0 DO BN-SLEEP I + C@ I AB-FLASH! LOOP AB-RESET 960000000 BN-LENGTH ! BN-PLAY ;
