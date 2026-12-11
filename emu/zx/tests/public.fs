\ Public test programs that run on the Spectrum (not in the repository): Patrik Rak's z80test (.tap, MIT) and Richard
\ Butler's 48K and 128K timing tests (.z80; the 128K ones made from .szx by szx2z80.py: 5 of them fail, as on a real
\ 128K, so the exit code is 1). From the repository root:   sigma emu/zx/tests/public.fs [--128] file [pictures]
\ A tape runs on the 48K, with --128 on the 128K; a snapshot on its own machine.
\ For a tape it types LOAD "" (on the 128K it chooses Tape Loader); for a snapshot it presses Enter at picture 300
\ (all of the timing tests). It catches
\ what the program prints through RST $10, answers "scroll?" by keeping SCR-CT high (as POKE 23692,255 does) once the
\ ROM has tested the memory, and stops at the end of the results or after so many pictures (60000 by default).
\ Exit code 1 unless the last line of the results says "all tests passed." or "All Tests Complete 100% Pass".
: NO-PLAY-START ;
INCLUDE emu/zx/play.fs
ALSO Z80 ALSO SPECTRUM DEFINITIONS DECIMAL
CREATE PRINTED 65536 ALLOT VARIABLE PRINTED#
MAIN-OPS $D7 CELLS + @ CONSTANT RST-10
: PRINTING ( -- ) \ RST $10: the character in A
 PRINTED# @ 65536 < IF R.A @ PRINTED PRINTED# @ + C! 1 PRINTED# +! THEN RST-10 EXECUTE ;
' PRINTING MAIN-OPS $D7 CELLS + !
: TEXT ( -- c-addr u ) PRINTED PRINTED# @ ;
: SEARCHED ( c-addr u -- flag ) TEXT 2SWAP SEARCH NIP NIP ;
: AFTER-LAST ( c-addr u -- c-addr2 u2 true | false ) \ the text after the last time it printed c-addr u
 2>R 0 0 TEXT BEGIN 2DUP 2R@ SEARCH WHILE 2SWAP 2DROP 2SWAP 2DROP 2R@ NIP /STRING 2DUP REPEAT 2DROP 2DROP 2R> 2DROP
 OVER IF TRUE ELSE 2DROP FALSE THEN ;
: VERDICT ( -- c-addr u true | false ) \ the last line of the results, once it is complete
 S" Result: " AFTER-LAST 0= IF S" All Tests Complete " AFTER-LAST 0= IF FALSE EXIT THEN THEN
 2DUP 13 SCAN NIP DUP 0= IF DROP 2DROP FALSE EXIT THEN - TRUE ;
: DONE? ( -- flag ) VERDICT DUP IF NIP NIP THEN ;
: STARTS? ( c-addr u c-addr2 u2 -- flag ) ROT OVER < IF 2DROP DROP FALSE ELSE TUCK COMPARE 0= THEN ;
: PASSED? ( -- flag ) \ judged on the last line only
 VERDICT 0= IF FALSE EXIT THEN 2DUP S" all tests passed." STARTS? >R S" 100% Pass" STARTS? R> OR ;
VARIABLE ENTER-AT -1 ENTER-AT ! \ a picture to press Enter in, or -1
: SHOW ( -- ) \ the text as lines; 23 col row moves the print position (two bytes follow)
 TEXT 0 ?DO DUP I + C@ DUP 13 = IF DROP CR ELSE DUP 23 = IF DROP SPACE ELSE DUP 32 127 WITHIN IF EMIT
 ELSE DROP THEN THEN THEN LOOP DROP CR ;
VARIABLE LIMIT 60000 LIMIT !
VARIABLE ANSWERED VARIABLE PRESS-AT \ "Press any key for next test." (Butler's 128K tests, after a failure): how many
\ were answered; SPACE is held 5 pictures from 10 pictures after a new one
: PROMPTS ( -- n ) 0 TEXT BEGIN S" Press any key for next test." SEARCH WHILE ROT 1+ -ROT 1 /STRING REPEAT 2DROP ;
: ANSWER ( picture -- ) PROMPTS DUP ANSWERED @ > IF ANSWERED ! DUP 10 + PRESS-AT ! ELSE DROP THEN
 PRESS-AT @ DUP 5 + WITHIN IF 56 SPECTRUM-KEY THEN ;
: RUN-TAPE ( c-addr u -- )
 0 ANSWERED ! -10 PRESS-AT ! POWER LOAD-PROGRAM LOADED-KIND @ TAPE-FILE = IF 0 TYPING ! -1 ELSE -1 TYPING ! 300 THEN ENTER-AT ! 0 PRINTED# ! 0
 BEGIN KEYS-UP TYPED DUP ENTER-AT @ DUP 3 + WITHIN IF 48 SPECTRUM-KEY THEN DUP TYPE-AT > IF 255 $5C8C MEMORY + C! THEN
  DUP ANSWER FRAME 0 SAMPLE# ! 1+ DUP LIMIT @ < DONE? 0= AND WHILE REPEAT
 SHOW IS-128K @ IF ." 128K, " ELSE ." 48K, " THEN . ." pictures" CR ;
: PUBLIC ( -- )
 NEXT-ARG 48K 2DUP S" --128" COMPARE 0= IF 2DROP 128K NEXT-ARG THEN
 DUP 0= IF 2DROP ." sigma emu/zx/tests/public.fs [--128] file [pictures]" CR -4599 THROW THEN
 NEXT-ARG DUP IF 0 0 2SWAP >NUMBER NIP 0<> >R D>S DUP 1 < R> OR IF ." not a number of pictures" CR -4599 THROW THEN LIMIT !
 ELSE 2DROP THEN
 RUN-TAPE PASSED? 0= IF -4599 THROW THEN ;
PUBLIC BYE
