\ For compare_zx.py: a memory image of 64 KiB (with its own ROM), then one picture after the other.
\ Each prints the values that IN read, then = and the state; the file gets the picture and the samples.
INCLUDE emu/zx/zx.fs
ALSO Z80 ALSO SPECTRUM DEFINITIONS DECIMAL
VARIABLE OUT
: OUT-OPEN ( c-addr u -- ) W/O BIN CREATE-FILE THROW OUT ! ;
: OUT-CLOSE ( -- ) OUT @ CLOSE-FILE THROW ;
: PUT ( c-addr u -- ) OUT @ WRITE-FILE THROW ;
: LOG-IN ( port -- byte ) PORT-READ DUP . ;
: IMAGE ( c-addr u -- ) \ the image and the file for the results
 R/O BIN OPEN-FILE THROW >R RAM 65536 R@ READ-FILE THROW DROP R> CLOSE-FILE THROW
 MACHINE-START ['] LOG-IN PORT-IN-XT ! ;
: KEYS ( row0 ... row7 -- ) 0 7 DO I KEY-ROWS + C! -1 +LOOP ;
: STEP ( -- )
 ['] FRAME CATCH ?DUP IF ." stopped at " R.PC @ . CR THROW THEN
 ." = " R.PC @ . R.SP @ . R.A @ . R.F @ . R.BC @ . R.DE @ . R.HL @ . R.IX @ . R.I @ . R-REG . IFF1 @ . R.IM @ . R.WZ @ .
 CYCLES @ . SAMPLE# @ . CR PIXELS 76800 PUT SAMPLES SAMPLE# @ 2* PUT ;
: MEM ( -- ) RAM $4000 + 49152 PUT ;
