\ Speed of the background alone: 600 pictures are ten seconds of an NTSC NES.
\ sigma emu/nes/bench/background.fs -e "600 ALL-BACKGROUNDS BYE"
INCLUDE emu/nes/ppu.fs
ALSO NES-PPU DEFINITIONS DECIMAL
VARIABLE SEED
: NOISE ( -- byte ) SEED @ 1103515245 * 12345 + $7FFFFFFF AND DUP SEED ! 16 RSHIFT 255 AND ;
: SCENE ( -- )
 1 SEED ! 8192 0 DO NOISE CHR I + C! LOOP 2048 0 DO NOISE VRAM I + C! LOOP PATTERNS-UPDATE VRAM-UPDATE PPU-RESET
 32 0 DO NOISE 63 AND PALETTE I PALETTE-INDEX + C! LOOP 10 1 REGISTER! ;
: SCROLL ( n -- ) DUP 5 REGISTER! 5 REGISTER! ;
: PICTURE-END ( -- time ) NOW @ LINE @ 341 * - DOT @ - 250 341 * + ; \ line 250 of this picture
: QUIET ( n -- ) 0 ?DO I 255 AND SCROLL PICTURE-END PPU-RUN NOW @ 12 341 * + PPU-RUN LOOP ; \ one scroll for a picture
\ A scroll write for each line; then eight writes inside each line, most of them inside a tile
: TO-LINE ( line dot -- ) SWAP LINE @ - 341 * + DOT @ - NOW @ + PPU-RUN ;
: LINES ( n -- ) 0 ?DO 240 0 DO I 260 TO-LINE I J + 255 AND SCROLL LOOP PICTURE-END PPU-RUN NOW @ 12 341 * + PPU-RUN LOOP ;
: HEAVY ( n -- ) 0 ?DO 240 0 DO 8 0 DO J I 30 * 7 + TO-LINE I J + 255 AND 5 REGISTER! LOOP LOOP PICTURE-END PPU-RUN NOW @ 12 341 * + PPU-RUN LOOP ;
: SUM ( -- n ) 0 61440 0 DO PICTURE I + C@ COLORS + C@ I 255 AND 1+ * + LOOP ;
: PICTURES-TIME ( n xt c-addr u -- )
 2>R SCENE UTIME 2SWAP SWAP >R R@ SWAP EXECUTE UTIME 2SWAP D- D>S R> 2R> TYPE
 ."  us/picture " / . ." sum " SUM . ." time " NOW @ . CR ;
: ALL-BACKGROUNDS ( n -- )
 DUP ['] QUIET S" quiet" PICTURES-TIME DUP ['] LINES S" lines" PICTURES-TIME ['] HEAVY S" heavy" PICTURES-TIME ;
PREVIOUS DEFINITIONS ALSO NES-PPU
