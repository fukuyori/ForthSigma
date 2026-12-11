\ Runs a program without a window or sound device and reports how it goes: sigma emu/zx/tests/try.fs [--128] FILE [pictures]
\ (pictures: 3000 by default). A tape runs on the 48K, with --128 on the 128K, and gets LOAD "" typed or Tape Loader
\ chosen, as in play.fs; a snapshot runs on its own machine. No keys are pressed. Every 250 pictures one line: the PC,
\ on the 128K the page at $C000, the ROM, the screen shown and the lock, how many dots changed since the last line, the
\ lowest and highest sample of those pictures, and the volumes of the AY. An error stops it and is shown.
: NO-PLAY-START ;
INCLUDE emu/zx/play.fs
ALSO Z80 ALSO SPECTRUM DEFINITIONS DECIMAL
CREATE BEFORE 76800 ALLOT VARIABLE LOW VARIABLE HIGH
: CHANGED ( -- n ) 0 76800 0 DO PIXELS I + C@ BEFORE I + C@ <> - LOOP PIXELS BEFORE 76800 MOVE ;
: SAMPLED ( -- ) \ the samples of this picture, signed
 SAMPLE# @ 0 ?DO SAMPLES I 2* + W@ DUP $8000 AND IF $10000 - THEN DUP LOW @ MIN LOW ! HIGH @ MAX HIGH ! LOOP ;
: .HEX ( n -- ) BASE @ >R HEX 0 <# # # # # #> TYPE R> BASE ! ;
: REPORT ( picture -- )
 ." picture " 5 .R ."   PC " R.PC @ .HEX
 IS-128K @ IF ."   page " PAGED @ . ." ROM " ROM# @ . ." screen " SHOWN @ . LOCKED @ IF ." locked" ELSE ." free  " THEN THEN
 ."   dots changed " CHANGED 6 .R ."   samples " LOW @ 6 .R HIGH @ 6 .R
 IS-128K @ IF ."   AY volumes " 11 8 DO I ZX-R@ 3 .R LOOP THEN CR 32767 LOW ! -32768 HIGH ! ;
: TRY ( c-addr u pictures -- )
 >R LOAD-PROGRAM LOADED-KIND @ TAPE-FILE = IF 0 ELSE -1 THEN TYPING !
 IS-128K @ IF ." 128K" ELSE ." 48K" THEN ." , " LOADED-KIND @ TAPE-FILE = IF ." tape" ELSE ." snapshot" THEN CR
 BEFORE 76800 ERASE 32767 LOW ! -32768 HIGH !
 R> 0 ?DO KEYS-UP TYPED FRAME SAMPLED 0 SAMPLE# ! I 1+ 250 MOD 0= IF I 1+ REPORT THEN LOOP
 LOADED-KIND @ TAPE-FILE = IF ." tape blocks read: " BLOCK# @ . ." of " BLOCKS# @ . CR THEN ;
: MAIN ( -- )
 NEXT-ARG 2DUP S" --128" COMPARE 0= IF 2DROP 128K NEXT-ARG ELSE 48K THEN
 DUP 0= IF 2DROP ." sigma emu/zx/tests/try.fs [--128] FILE [pictures]" CR EXIT THEN
 NEXT-ARG DUP IF 0 0 2SWAP >NUMBER 2DROP D>S ELSE 2DROP 3000 THEN
 ['] TRY CATCH ?DUP IF ." stopped: " ERROR-TEXT CR THEN ;
MAIN BYE
