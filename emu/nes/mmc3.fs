\ MMC3 (mapper 4): banks of 8 KiB and 1 KiB, and an interrupt after a number of lines. It is loaded into the vocabulary NES.

\ ---- The line counter. The chip sees only bit 12 of the address that the picture unit puts out (A12): the half of the pattern
\ memory. It counts when A12 rises after at least 10 dots low. (The chip wants three cycles of the CPU.)
\ In a line with the picture on there are 42 places of eight dots: 32 tiles, 8 sprites, 2 tiles of the next line. Place k reads
\ patterns in the dots 8k+5 to 8k+8, and A12 is low in the others (mmc3_test 4-scanline_timing passes with this). So a line is a number with one bit for each place.
VARIABLE A12-LAST  \ A12 was high until this time
VARIABLE M4.LATCH VARIABLE M4.COUNT VARIABLE M4.RELOAD VARIABLE M4.ON
VARIABLE M4.IRQ    \ the time of the interrupt that waits, or NEVER
: A12-CLOCK ( time -- )
 M4.COUNT @ 0= M4.RELOAD @ OR IF M4.LATCH @ ELSE M4.COUNT @ 1- THEN DUP M4.COUNT ! FALSE M4.RELOAD !
 0= M4.ON @ AND IF M4.IRQ @ MIN M4.IRQ ! ELSE DROP THEN ;
: A12-HIGH ( from end -- ) \ times
 OVER A12-LAST @ - 9 > IF OVER A12-CLOCK THEN NIP A12-LAST ! ;
: A12-PLACES ( places from end start -- ) \ dots of the line that began at the time start
 { places from end start | k n -- }
 places -1 from 1- 0 MAX 3 RSHIFT LSHIFT AND 1 end 2 + 3 RSHIFT LSHIFT 1- AND TO places
 BEGIN places WHILE
  places CTZ TO k places k RSHIFT INVERT CTZ TO n \ n places running: low for four dots between them, which does not count
  k 8 * 5 + from MAX start + k n + 8 * 1+ end MIN start + A12-HIGH
  places -1 k n + LSHIFT AND TO places
 REPEAT ;
$300FFFFFFFF CONSTANT TILE-PLACES $FF00000000 CONSTANT SPRITE-PLACES
: SECOND-PLACES ( -- places ) 0 8 0 DO I 4 * 1+ SECOND + C@ 1 AND 32 I + LSHIFT OR LOOP ; \ high sprites: bit 0 of the tile
: OTHER-PLACES ( -- places ) P.CTRL @ 16 AND IF TILE-PLACES ELSE 0 THEN P.CTRL @ 40 AND 8 = IF SPRITE-PLACES OR THEN ;
: HIGH-SPRITES? ( -- flag ) P.CTRL @ 32 AND 0<> ;
: V-HIGH? ( -- flag ) P.V @ $1000 AND 0<> ; \ with the picture off, v is on the bus
: A12-PART ( from end -- ) \ called by PPU-RUN for each part of a line
 RENDERING? IF OTHER-PLACES HIGH-SPRITES? IF SECOND-PLACES OR THEN -ROT LINE-TIME @ A12-PLACES
 ELSE V-HIGH? IF LINE-TIME @ + SWAP LINE-TIME @ + SWAP A12-HIGH ELSE 2DROP THEN THEN ;

\ ---- The CPU must know the interrupt in advance. The same words run ahead, with the registers as they are, and the state is put back.
CREATE SAVED-SECOND 32 ALLOT CREATE SEARCH-STATE 10 CELLS ALLOT
: LIST-PLACES ( line -- places ) \ of high sprites; an empty place reads tile 255
 LISTS-OLD @ IF LISTS-UPDATE THEN DUP 8 * LISTS + SWAP ON-LINE + C@ { list n -- }
 0 8 0 DO I n < IF list I + C@ 4 * 1+ OAM + C@ 1 AND ELSE 1 THEN 32 I + LSHIFT OR LOOP ;
: SEARCH-SAVE ( -- ) \ the sprite search of this line, done in advance and taken back
 SECOND SAVED-SECOND 32 MOVE FOUND @ ZERO-FOUND @ E.PHASE @ E.N @ E.M @ E.COPIED @ E.BYTE @ P.STATUS @ SEARCH-FROM @ SEARCH-TO @
 10 0 DO SEARCH-STATE I CELLS + ! LOOP ;
: SEARCH-BACK ( -- )
 SAVED-SECOND SECOND 32 MOVE 0 9 DO SEARCH-STATE I CELLS + @ -1 +LOOP
 SEARCH-TO ! SEARCH-FROM ! P.STATUS ! E.BYTE ! E.COPIED ! E.M ! E.N ! E.PHASE ! ZERO-FOUND ! FOUND ! ;
: SEARCH-AHEAD ( -- places ) \ as the chip does it: it starts at OAMADDR, and that need not be a sprite
 SEARCH-SAVE SEARCH-NOW DOT @ 2 < IF SECOND 32 255 FILL THEN 257 DOT @ 65 MAX ?DO I SEARCH-DOT LOOP SECOND-PLACES SEARCH-BACK ;
: PLACES-AHEAD ( line -- places )
 OTHER-PLACES SWAP HIGH-SPRITES? 0= IF DROP EXIT THEN
 DUP LINE @ = IF DROP DOT @ 256 > IF SECOND-PLACES ELSE SEARCH-AHEAD THEN ELSE
 DUP 261 = IF DROP SECOND-PLACES ELSE LIST-PLACES THEN THEN OR ;
: V-HIGH-LATER? ( -- flag ) \ in line 240: bit 12 is the lowest bit of the row in a tile, and changes in each line
 LINE @ 240 < IF V-HIGH? LINE @ DOT @ 256 > IF 1+ THEN 1 AND 0<> XOR EXIT THEN
 LINE @ 261 = DOT @ 304 > AND IF V-HIGH? ELSE P.T @ $1000 AND 0<> THEN ;
: LINES-SKIP ( line start -- line start ) \ low sprites: each line is like the last one
 OTHER-PLACES DUP TILE-PLACES = SWAP SPRITE-PLACES = OR { line start counts? -- }
 240 line - counts? IF M4.COUNT @ 1- MIN THEN 0 MAX
 counts? IF DUP NEGATE M4.COUNT +! THEN DUP 341 * DUP A12-LAST +! start + SWAP line + SWAP ;
: INTERRUPT-AHEAD ( -- ) \ to the first interrupt, at most to line 240
 P.MASK @ 24 AND 0= IF V-HIGH? IF NOW @ DUP 1+ A12-HIGH THEN EXIT THEN
 LINE @ DOT @ NOW @ OVER - 0 { line dot start done -- }
 line 240 261 WITHIN IF 261 line - 341 * start + TO start V-HIGH? IF NOW @ start A12-HIGH THEN 261 TO line 0 TO dot THEN
 BEGIN M4.IRQ @ NEVER = line 240 <> AND WHILE
  line PLACES-AHEAD dot 341 start A12-PLACES 0 TO dot done 1+ TO done
  line 261 = IF 0 TO line start SKIP-AHEAD? IF 340 ELSE 341 THEN + TO start ELSE line 1+ TO line start 341 + TO start THEN
  done 3 = HIGH-SPRITES? 0= AND IF line start LINES-SKIP TO start TO line THEN
 REPEAT
 M4.IRQ @ NEVER = V-HIGH-LATER? AND IF start DUP 1+ A12-HIGH THEN ;
: M4-PLAN ( clear-cycle -- ) \ after everything that can change it
 M4.IRQ @ DUP NEVER = M4.ON @ AND IF
  DROP A12-LAST @ M4.COUNT @ M4.RELOAD @ INTERRUPT-AHEAD M4.RELOAD ! M4.COUNT ! A12-LAST ! M4.IRQ @ NEVER M4.IRQ !
 THEN DUP NEVER <> IF TIME>CYCLE THEN MAPPER-IRQ ! LINE-UPDATE ;

\ ---- Registers
CREATE M4 8 CELLS ALLOT VARIABLE M4.SELECT
: M4@ ( n -- bank ) CELLS M4 + @ ;
: M4-PRG ( -- )
 M4.SELECT @ 64 AND IF 2 0 ELSE 0 2 THEN { low high -- } \ the slot that switches, and the one with the last bank but one
 6 M4@ low PRG-BANK! 7 M4@ 1 PRG-BANK! PRG# @ 2 - high PRG-BANK! PRG# @ 1- 3 PRG-BANK! ;
: M4-CHR ( -- )
 M4.SELECT @ 128 AND IF 4 ELSE 0 THEN { half -- }
 2 0 DO I M4@ 254 AND I 2* half XOR 2 CHR-BANKS! LOOP 4 0 DO I 2 + M4@ I 4 + half XOR 1 CHR-BANKS! LOOP ;
: MMC3-WRITE ( byte address -- )
 DUP 1 AND SWAP 13 RSHIFT 3 AND 2* OR CASE
 0 OF M4.SELECT ! M4-PRG M4-CHR ENDOF
 1 OF M4.SELECT @ 7 AND CELLS M4 + ! M4.SELECT @ 7 AND 5 > IF M4-PRG ELSE M4-CHR THEN ENDOF
 2 OF 1 AND 0= MIRROR-SET ENDOF
 4 OF M4.LATCH ! ENDOF
 5 OF DROP 0 M4.COUNT ! TRUE M4.RELOAD ! ENDOF
 6 OF DROP FALSE M4.ON ! NEVER M4.IRQ ! ENDOF
 7 OF DROP TRUE M4.ON ! ENDOF
 NIP ENDCASE IO-CYCLE @ 1+ M4-PLAN ;
: MMC3-POWER ( -- )
 0 2 4 5 6 7 0 1 8 0 DO M4 7 I - CELLS + ! LOOP 0 M4.SELECT ! TRUE WRAM! M4-PRG M4-CHR
 0 A12-LAST ! 0 M4.LATCH ! 0 M4.COUNT ! FALSE M4.RELOAD ! FALSE M4.ON ! NEVER M4.IRQ ! ['] A12-PART A12-XT ! ;
