\ Run from the repository root: sigma emu/zx/tests/run.fs   Exit code 1 when a check fails.
\ The ROM, the keyboard, and the times of the ULA worked out by hand from its description (compare_zx.py
\ compares the rest with a model).
INCLUDE emu/zx/zx.fs
ALSO Z80 ALSO SPECTRUM DEFINITIONS DECIMAL
VARIABLE CHECKS VARIABLE FAILURES
: CHECK ( actual expected c-addr u -- )
 2SWAP 2DUP = IF 2DROP 2DROP ELSE 2SWAP ." FAIL " TYPE ."  expected " . ." actual " . CR 1 FAILURES +! THEN 1 CHECKS +! ;
: FRAMES-RUN ( n -- ) 0 ?DO FRAME LOOP ;
: PEEK ( address -- byte ) RAM + C@ ;
: DOT ( x y -- colour ) 320 * + PIXELS + C@ ;

: TEST-WAITS ( -- )
 \ 6 5 4 3 2 1 0 0 from 14335, 128 T-states in each line of 224, 192 lines
 14334 WAIT-AT 0 S" before the screen" CHECK 14335 WAIT-AT 6 S" first" CHECK 14336 WAIT-AT 5 S" second" CHECK
 14340 WAIT-AT 1 S" sixth" CHECK 14341 WAIT-AT 0 S" seventh" CHECK 14343 WAIT-AT 6 S" next group" CHECK
 14462 WAIT-AT 0 S" last of the line" CHECK 14463 WAIT-AT 0 S" right border" CHECK 14559 WAIT-AT 6 S" line 1" CHECK
 14335 191 224 * + WAIT-AT 6 S" line 191" CHECK 14335 192 224 * + WAIT-AT 0 S" line 192" CHECK ;
: TEST-FLOATING ( -- )
 \ From 14338: bitmap, attribute, the next bitmap, the next attribute, 4 times 255
 MACHINE-START 11 $4000 RAM + C! 22 $5800 RAM + C! 33 $4001 RAM + C! 44 $5801 RAM + C! 55 $4002 RAM + C! 66 $4100 RAM + C!
 14337 CYCLES ! FLOATING 255 S" before" CHECK 14338 CYCLES ! FLOATING 11 S" bitmap" CHECK
 14339 CYCLES ! FLOATING 22 S" attribute" CHECK 14340 CYCLES ! FLOATING 33 S" next bitmap" CHECK
 14341 CYCLES ! FLOATING 44 S" next attribute" CHECK 14342 CYCLES ! FLOATING 255 S" idle" CHECK
 14346 CYCLES ! FLOATING 55 S" third bitmap" CHECK 14338 224 + CYCLES ! FLOATING 66 S" line 1" CHECK
 14338 128 + CYCLES ! FLOATING 255 S" right border" CHECK ;
: TEST-KEYS ( -- )
 \ Row 1 (A8 low) is A S D F G; the rows add up when several address lines are low
 MACHINE-START 30 KEY-ROWS 1+ C! $FDFE ULA-READ $BE S" A on its row" CHECK $FEFE ULA-READ $BF S" other row" CHECK
 $FCFE ULA-READ $BE S" two rows" CHECK 16 ULA-BYTE ! $FDFE ULA-READ $FE S" EAR bit after OUT 16" CHECK ;
: TEST-ROM ( -- )
 S" emu/zx/zx.fs" ['] ROM-LOAD CATCH NIP NIP -4591 S" wrong size" CHECK
 \ After 150 pictures the ROM waits for a key with a white border, and counts the pictures in FRAMES ($5C78)
 POWER 150 FRAMES-RUN BORDER @ 7 S" border" CHECK 0 0 DOT 7 S" corner" CHECK
 $5C78 PEEK 10 FRAMES-RUN $5C78 PEEK SWAP - 10 S" FRAMES counts" CHECK
 \ The copyright line is black on white, in the last line of characters
 0 216 200 DO 320 0 DO I J DOT 0= - LOOP LOOP 0 > TRUE S" copyright text" CHECK
 \ A in keyword mode is NEW, 230 in LAST-K ($5C08)
 30 KEY-ROWS 1+ C! 5 FRAMES-RUN 31 KEY-ROWS 1+ C! 5 FRAMES-RUN $5C08 PEEK 230 S" key A" CHECK ;
: TEST-SOUND ( -- )
 \ 3500000 T-states a second, 48000 samples: 958 or 959 a picture
 POWER FRAME SAMPLE# @ 958 S" samples" CHECK SAMPLES @ 65535 AND 0 S" silent" CHECK ;

: TEST-EDGES ( -- )
 \ OUT ($FE),A from 69887 in picture 2 writes at 139783, past its end 139776: the samples to 139776 are 1916,
 \ so 958 in picture 2; sample 1917 (T-state 139781) belongs to picture 3, which has 2875 - 1916 = 959
 RAM 65536 ERASE MACHINE-START $D3 $8000 RAM + C! $FE $8001 RAM + C! FRAME
 $8000 R.PC ! 69887 CYCLES ! FRAME SAMPLE# @ 958 S" picture 2 stops at its end" CHECK FRAME SAMPLE# @ 959 S" picture 3" CHECK
 \ Far past the table of waits there is no wait, whatever follows the table in memory
 PIXELS 76800 255 FILL FRAME-T 5000 + CYCLES ! DELAY CYCLES @ FRAME-T 5000 + S" no wait past the table" CHECK ;
: INT-AT-35 ( -- pc ) \ EI at T-state 27, a NOP to 35: the interrupt is still there on the 128K (36), not on the 48K (32)
 MACHINE-START $FB $8000 RAM + C! 0 $8001 RAM + C! 0 $8002 RAM + C! $8000 R.PC ! 0 IFF1 ! 0 IFF2 ! 1 R.IM !
 27 CYCLES ! 0 INT-LENGTH INT-SET 40 RUN R.PC @ ;
: TEST-128 ( -- )
 \ The times of the 128K: the screen from 14362, lines of 228; 6 5 4 3 2 1 0 0 counted in each line
 128K MACHINE-START FRAME-T 70908 S" 128K picture" CHECK INT-LENGTH 36 S" 128K interrupt" CHECK
 14360 WAIT-AT 0 S" 128K before the screen" CHECK 14361 WAIT-AT 6 S" 128K first" CHECK 14367 WAIT-AT 0 S" 128K eighth" CHECK
 14361 228 + WAIT-AT 6 S" 128K line 1" CHECK 14361 228 + 2 + WAIT-AT 4 S" 128K line 1, third" CHECK
 14361 191 228 * + WAIT-AT 6 S" 128K line 191" CHECK 14361 192 228 * + WAIT-AT 0 S" 128K line 192" CHECK
 \ The floating bus from 14364, of the screen shown
 11 $4000 RAM + C! 22 $5800 RAM + C! 14363 CYCLES ! FLOATING 255 S" 128K floating before" CHECK
 14364 CYCLES ! FLOATING 11 S" 128K floating bitmap" CHECK 14365 CYCLES ! FLOATING 22 S" 128K floating attribute" CHECK
 77 7 HOME C! 8 PAGING 14364 CYCLES ! FLOATING 77 S" 128K floating of page 7" CHECK
 INT-AT-35 $38 S" 128K interrupt at 35" CHECK 48K INT-AT-35 $38 <> TRUE S" 48K no interrupt at 35" CHECK
 \ Pages: 3 at $C000, then 6; 3 keeps what was written; the lock keeps 6 until the next reset
 128K MACHINE-START 3 PAGING 33 $C000 RAM + C! 6 PAGING $C000 VIEW C@ 0 S" page 6 empty" CHECK
 3 HOME C@ 33 S" page 3 kept" CHECK 5 PAGING $C123 VIEW $4123 RAM + = TRUE S" page 5 at $C000" CHECK
 $26 PAGING 3 PAGING PAGED @ 6 S" locked" CHECK MACHINE-START 3 PAGING PAGED @ 3 S" reset unlocks" CHECK
 \ The AY read as Fuse reads it: the register chosen by the low 4 bits; R14 the input $BF, ANDed with R14 when
 \ R7 bit 6 is set; R15 $FF unless R7 bit 7 is set
 $10 $FFFD PORT-WRITE-128 $7B $BFFD PORT-WRITE-128 0 $FFFD PORT-WRITE-128 $FFFD PORT-READ-128 $7B S" AY register $10 is 0" CHECK
 14 $FFFD PORT-WRITE-128 $FFFD PORT-READ-128 $BF S" AY R14 input" CHECK $3C $BFFD PORT-WRITE-128 $FFFD PORT-READ-128 $BF S" AY R14 not an output" CHECK
 7 $FFFD PORT-WRITE-128 $C0 $BFFD PORT-WRITE-128 14 $FFFD PORT-WRITE-128 $FFFD PORT-READ-128 $3C S" AY R14 output" CHECK
 15 $FFFD PORT-WRITE-128 $5A $BFFD PORT-WRITE-128 $FFFD PORT-READ-128 $5A S" AY R15 output" CHECK
 7 $FFFD PORT-WRITE-128 0 $BFFD PORT-WRITE-128 15 $FFFD PORT-WRITE-128 $FFFD PORT-READ-128 255 S" AY R15 not an output" CHECK
 \ After 100 pictures the ROM shows its menu: the stripes of the title, the bar of Tape Loader
 128K POWER 100 FRAMES-RUN 160 82 DOT 10 S" 128K menu title" CHECK 100 92 DOT 13 S" 128K menu bar" CHECK
 \ 3546895 T-states a second: 959 or 960 samples a picture
 SAMPLE# @ 959 961 WITHIN TRUE S" 128K samples" CHECK 48K ;
: TEST-ALL ( -- ) TEST-WAITS TEST-FLOATING TEST-KEYS TEST-ROM TEST-SOUND TEST-EDGES TEST-128
 DEPTH 0 S" data stack" CHECK CHECKS @ . ." checks, " FAILURES @ . ." failures" CR ;
TEST-ALL FAILURES @ [IF] -4599 THROW [THEN] BYE
