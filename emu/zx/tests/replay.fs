\ For compare_zx.py: a memory image of 64 KiB (with its own ROM), or for the 128K one of 160 KiB (ROM 0, ROM 1,
\ the pages 0-7 of RAM), then one picture after the other.
\ Each prints the values that IN read, then = and the state; the file gets the picture and the samples.
INCLUDE emu/zx/zx.fs
ALSO Z80 ALSO SPECTRUM DEFINITIONS DECIMAL
VARIABLE OUT VARIABLE IN-XT
: OUT-OPEN ( c-addr u -- ) W/O BIN CREATE-FILE THROW OUT ! ;
: OUT-CLOSE ( -- ) OUT @ CLOSE-FILE THROW ;
: PUT ( c-addr u -- ) OUT @ WRITE-FILE THROW ;
: LOG-IN ( port -- byte ) IN-XT @ EXECUTE DUP . ;
: READ-IN ( host u fileid -- ) >R R@ READ-FILE THROW DROP R> DROP ;
: LOGGED ( -- ) PORT-IN-XT @ IN-XT ! ['] LOG-IN PORT-IN-XT ! ;
: IMAGE ( c-addr u -- ) \ the image and the file for the results
 R/O BIN OPEN-FILE THROW >R RAM 65536 R@ READ-IN R> CLOSE-FILE THROW
 48K MACHINE-START LOGGED ;
: IMAGE-128 ( c-addr u -- ) \ page 0 at $C000
 R/O BIN OPEN-FILE THROW >R ROMS 32768 R@ READ-IN
 8 0 DO I 5 = IF MEMORY $4000 + ELSE I 2 = IF MEMORY $8000 + ELSE I 0= IF MEMORY $C000 + ELSE I HOME THEN THEN THEN
  16384 R@ READ-IN LOOP R> CLOSE-FILE THROW
 128K MACHINE-START LOGGED ;
: KEYS ( row0 ... row7 -- ) 0 7 DO I KEY-ROWS + C! -1 +LOOP ;
: STEP ( -- )
 ['] FRAME CATCH ?DUP IF ." stopped at " R.PC @ . CR THROW THEN
 ." = " R.PC @ . R.SP @ . R.A @ . R.F @ . R.BC @ . R.DE @ . R.HL @ . R.IX @ . R.I @ . R-REG . IFF1 @ . R.IM @ . R.WZ @ .
 CYCLES @ . SAMPLE# @ . CR PIXELS 76800 PUT SAMPLES SAMPLE# @ 2* PUT ;
: MEM ( -- ) IS-128K @ IF 8 0 DO I BANK-HOST 16384 PUT LOOP ELSE RAM $4000 + 49152 PUT THEN ;
