\ The picture unit of the NES (NTSC 2C02): background, sprites, scrolling and registers.
\ Nothing happens by itself: PPU-RUN catches up to a time, and the register words are called right after it.
\ Time is a number of dots since power-on, as in tests/ppu_model.py: an access at time T comes after all dots before T.
\ Whole tiles are drawn eight dots at once. Single dots are used only before and after an access inside a tile.
\ INCLUDE emu/nes/ppu.fs loads the words into the vocabulary NES-PPU.
BASE @ DECIMAL
VOCABULARY NES-PPU
ALSO NES-PPU DEFINITIONS

\ ---- Registers and time
VARIABLE P.CTRL VARIABLE P.MASK VARIABLE P.STATUS VARIABLE P.OAMADDR VARIABLE P.BUFFER VARIABLE P.BUS
VARIABLE P.V VARIABLE P.T VARIABLE P.X VARIABLE P.W \ address, its copy, fine X, and which write is next
VARIABLE LINE VARIABLE DOT   \ the next dot to be done: lines 0-261, dots 0-340
VARIABLE NOW                 \ its time
VARIABLE ODD                 \ 1 in odd frames
VARIABLE NO-VBLANK           \ a status read just before the flag suppresses it
VARIABLE NMI-TIME            \ when the NMI line became active last, -1 for never or too short to count
VARIABLE FRAME-XT            \ ( -- ) called when the 240 lines are complete
: RENDERING? ( -- flag ) P.MASK @ 24 AND 0<> LINE @ DUP 240 < SWAP 261 = OR AND ;

\ ---- Memory. Patterns and name tables are kept twice: as bytes, and in the form that drawing needs.
CREATE CHR 8192 ALLOT CHR 8192 ERASE VARIABLE CHR-RAM? 0 CHR-RAM? !
CREATE WINDOWS 8 CELLS ALLOT WINDOWS 8 CELLS 255 FILL  \ the bank of the cartridge in each KiB, -1 for none
VARIABLE CHR-SHARED? FALSE CHR-SHARED? !               \ RAM, and a bank is in two windows
CREATE VRAM 2048 ALLOT VRAM 2048 ERASE
CREATE PALETTE 32 ALLOT PALETTE 32 ERASE
CREATE MIRROR 0 , 0 , 1 , 1 , \ the 1 KiB page of each name table

\ One cell for a row of a tile: eight bytes 0-3, the left dot in the lowest byte.
CREATE PATTERNS 512 8 * CELLS ALLOT
CREATE FLIPPED 512 8 * CELLS ALLOT \ the same from right to left, for sprites
CREATE SPREAD 256 CELLS ALLOT \ the bits of a byte as eight bytes 0 or 1
: SPREAD-INIT ( -- ) 256 0 DO 0 8 0 DO J 7 I - RSHIFT 1 AND I 8 * LSHIFT OR LOOP I CELLS SPREAD + ! LOOP ;
SPREAD-INIT
: PATTERN-UPDATE ( chr-address -- ) \ the row that this byte belongs to
 8 INVERT AND DUP CHR + DUP C@ CELLS SPREAD + @ SWAP 8 + C@ CELLS SPREAD + @ 2* OR
 SWAP DUP 4 RSHIFT 8 * SWAP 7 AND + CELLS ( row offset )
 2DUP PATTERNS + ! SWAP 0 8 0 DO 8 LSHIFT OVER 255 AND OR SWAP 8 RSHIFT SWAP LOOP NIP SWAP FLIPPED + ! ;
: PATTERNS-UPDATE ( -- ) 512 0 DO 8 0 DO J 16 * I + PATTERN-UPDATE LOOP LOOP ;

\ Two cells for each byte of the two 1 KiB pages: the offset of its tile in PATTERNS, and the attribute times 4 in eight bytes.
CREATE CELLS-OF-PAGES 2048 2* CELLS ALLOT
: NAME-CELLS ( vram-index -- address ) 4 LSHIFT CELLS-OF-PAGES + ;
$0404040404040404 CONSTANT FOURS
: ATTRIBUTE-UPDATE ( byte vram-index -- ) \ index of an attribute byte: 4 x 4 places
 DUP 1024 AND SWAP 63 AND DUP 7 AND 4 * SWAP 8 / 128 * + + { b first -- }
 4 0 DO 4 0 DO b J 2 AND 2* I 2 AND + RSHIFT 3 AND FOURS * first J 32 * + I + NAME-CELLS CELL+ ! LOOP LOOP ;
: VRAM! ( byte vram-index -- )
 2DUP VRAM + C! OVER 6 LSHIFT OVER NAME-CELLS !
 DUP 1023 AND 959 > IF ATTRIBUTE-UPDATE ELSE 2DROP THEN ;
: VRAM-UPDATE ( -- ) 2048 0 DO VRAM I + C@ I VRAM! LOOP ; \ after the bytes were set directly
: NAME-INDEX ( ppu-address -- vram-index ) DUP 1023 AND SWAP 10 RSHIFT 3 AND CELLS MIRROR + @ 10 LSHIFT OR ;
: PALETTE-INDEX ( address -- 0..31 ) 31 AND DUP 3 AND 0= IF 15 AND THEN ;

\ ---- The picture: 240 rows of 256 bytes. A byte is a color number in COLORS.
\ 0-191: six banks of 32 palette entries. 192-255: the color 0-63 itself.
\ When the palette changes inside a picture, the next bank is used. After the sixth, the dots so far become plain colors.
CREATE PICTURE 61440 ALLOT PICTURE 61440 ERASE
CREATE COLORS 256 ALLOT \ the color 0-63 of each number, for GFX-INDEXED with a table of the 64 colors
: COLORS-INIT ( -- ) COLORS 192 ERASE 64 0 DO I COLORS 192 + I + C! LOOP ; COLORS-INIT
$0101010101010101 CONSTANT ONES
VARIABLE BANK VARIABLE BANK-CELL \ 0, 32 ... 160, and the same in eight bytes
VARIABLE BANK-USED VARIABLE COLORS-OLD \ dots were drawn with this bank; the palette has changed
VARIABLE PLAIN-TO   \ the dots before this one are plain colors already
: DOTS-DONE ( -- n ) LINE @ 240 MIN 8 LSHIFT LINE @ 240 < IF DOT @ 1- 0 MAX 256 MIN + THEN ;
: MAKE-PLAIN ( -- ) DOTS-DONE DUP PLAIN-TO @ ?DO PICTURE I + DUP C@ COLORS + C@ 192 OR SWAP C! LOOP PLAIN-TO ! ;
: BANK! ( n -- ) DUP BANK ! ONES * BANK-CELL ! 0 BANK-USED ! ;
: COLORS-UPDATE ( -- )
 BANK-USED @ IF BANK @ 160 = IF MAKE-PLAIN 0 ELSE BANK @ 32 + THEN BANK! THEN
 P.MASK @ 1 AND IF 48 ELSE 63 THEN
 32 0 DO PALETTE I PALETTE-INDEX + C@ OVER AND COLORS BANK @ + I + C! LOOP DROP 0 COLORS-OLD ! ;
: PICTURE-START ( -- ) 0 BANK! 0 PLAIN-TO ! TRUE COLORS-OLD ! ;

\ ---- Background. SHIFTER stands for the shift registers of the chip: 16 dots from position AT on, one byte each with
\ attribute * 4 + color. A shift moves AT by one. Each eighth dot brings a tile into the upper eight.
CREATE SHIFTER 400 ALLOT SHIFTER 400 ERASE VARIABLE AT
VARIABLE L.PLACE VARIABLE L.TILE VARIABLE L.ATTR VARIABLE L.LOW VARIABLE L.HIGH \ what was fetched last
: SHIFTER-START ( -- ) AT @ SHIFTER + 2@ SHIFTER 2! 0 AT ! ; \ there is room again for a line
: PATTERN-ROW ( -- address ) P.CTRL @ 16 AND 10 LSHIFT P.V @ 12 RSHIFT CELLS + PATTERNS + ; \ of tile 0
: NEXT-TILE ( -- ) P.V @ DUP 31 AND 31 = IF 31 - 1024 XOR ELSE 1+ THEN P.V ! ;
: NEXT-ROW ( -- )
 P.V @ DUP $7000 AND $7000 <> IF $1000 + P.V ! EXIT THEN
 $0FFF AND DUP 5 RSHIFT 31 AND { v row -- }
 row 29 = IF v $800 XOR TO v 0 ELSE row 1+ 31 AND THEN 5 LSHIFT v $3E0 INVERT AND OR P.V ! ;
: COPY-X ( -- ) P.V @ $41F INVERT AND P.T @ $41F AND OR P.V ! ;
: COPY-Y ( -- ) P.V @ $41F AND P.T @ $41F INVERT AND OR P.V ! ;

\ Tiles from one name table row: no change of name table inside.
: TILES-IN-ROW ( target name-cells count -- )
 PATTERN-ROW { row -- } 0 ?DO DUP 2@ SWAP ROT >R SWAP row + @ OR OVER ! CELL+ R> 16 + LOOP 2DROP ;
: FETCH-TILES ( count -- ) \ shifts by 8 dots for each
 AT @ 16 + SHIFTER + { count target -- } count 8 * AT +!
 BEGIN count WHILE
  32 P.V @ 31 AND - count MIN { n -- }
  target P.V @ NAME-INDEX NAME-CELLS n TILES-IN-ROW
  count n - TO count n 8 * target + TO target
  P.V @ DUP n + 1- NAME-INDEX NAME-CELLS L.PLACE !
  DUP 31 AND n + 32 = IF 31 INVERT AND 1024 XOR ELSE n + THEN P.V !
 REPEAT
 \ single dots may go on from here
 L.PLACE @ @ L.TILE ! target CELL - @ DUP ONES AND L.LOW ! DUP ONES 2* AND L.HIGH ! ONES 12 * AND L.ATTR ! ;

\ Dots 1-256 in groups of eight, with the picture on. Colors 4, 8 and 12 are the common background 0.
$0F0F0F0F0F0F0F0F CONSTANT FIFTEENS
: SOLID ( cell -- mask ) DUP 1 RSHIFT OR ONES AND 15 * ; \ 15 in the bytes whose color is not 0
: DRAW-TILES ( x count -- ) \ after FETCH-TILES with the same count
 P.MASK @ 8 AND 0= IF 8 * SWAP LINE @ 8 LSHIFT + PICTURE + SWAP BANK @ FILL EXIT THEN
 DUP 8 * AT @ SWAP - P.X @ + SHIFTER + BANK-CELL @ { x count from bank -- }
 LINE @ 8 LSHIFT x + PICTURE +
 count 0 ?DO from @ DUP SOLID AND bank OR OVER ! CELL+ from 8 + TO from LOOP DROP
 x 0= P.MASK @ 2 AND 0= AND IF bank LINE @ 8 LSHIFT PICTURE + ! THEN ;

\ ---- Sprites. OAM has 64 of them: line - 1, tile, attributes, X. For each line the chip looks for the first eight
\ in dots 65-256 and puts them into SECOND, and reads their patterns in dots 257-320 for the next line.
CREATE OAM 256 ALLOT CREATE SECOND 32 ALLOT
VARIABLE FOUND VARIABLE ZERO-FOUND \ number in SECOND; whether the first is sprite 0
VARIABLE E.PHASE VARIABLE E.N VARIABLE E.M VARIABLE E.COPIED VARIABLE E.BYTE \ the search, dot by dot
0 CONSTANT COPYING 1 CONSTANT OVERFLOWING 2 CONSTANT SEARCHED
: HEIGHT ( -- 8|16 ) P.CTRL @ 32 AND IF 16 ELSE 8 THEN ;
: INSIDE? ( y -- flag ) LINE @ SWAP - DUP 0< 0= SWAP HEIGHT < AND ;

\ The sprites of every line are listed when OAM or the height has changed. This serves lines with less than eight.
CREATE ON-LINE 240 ALLOT CREATE LISTS 240 8 * ALLOT VARIABLE LISTS-OLD
: LIST-ADD ( sprite line -- )
 DUP ON-LINE + C@ DUP 8 < IF 2DUP SWAP 8 * + LISTS + >R 1+ SWAP ON-LINE + C! R> C! ELSE 2DROP DROP THEN ;
: LISTS-UPDATE ( -- )
 ON-LINE 240 ERASE HEIGHT { h -- }
 64 0 DO I 4 * OAM + C@ DUP 240 < IF DUP h + 240 MIN SWAP DO J I LIST-ADD LOOP ELSE DROP THEN LOOP 0 LISTS-OLD ! ;

: NEXT-N ( -- ) E.N @ 1+ 63 AND DUP E.N ! 0= IF SEARCHED E.PHASE ! THEN ;
: NEXT-M ( -- ) E.M @ 1+ 3 AND DUP E.M ! 0= IF NEXT-N THEN ;
: COPY-STEP ( dot -- )
 E.BYTE @ FOUND @ 4 * E.COPIED @ + SECOND + C!
 E.COPIED @ IF
  DROP 1 E.COPIED +! NEXT-M
  E.COPIED @ 4 = IF E.BYTE @ INSIDE? 0= IF 0 E.M ! THEN 0 E.COPIED ! \ X is compared with the line like Y: if it is outside, back to a multiple of 4
   1 FOUND +! FOUND @ 8 = E.PHASE @ COPYING = AND IF OVERFLOWING E.PHASE ! THEN THEN
 ELSE E.BYTE @ INSIDE? IF 66 = IF TRUE ZERO-FOUND ! THEN 1 E.COPIED ! NEXT-M ELSE DROP 0 E.M ! NEXT-N THEN THEN ;
: OVERFLOW-STEP ( -- ) \ the fault of the chip: after a miss it goes to the next byte of the next sprite
 E.BYTE @ INSIDE? IF P.STATUS @ 32 OR P.STATUS ! SEARCHED E.PHASE ! ELSE E.M @ 1+ 3 AND E.M ! NEXT-N THEN ;
: SEARCH-DOT ( dot -- ) \ odd dots read, even dots write
 DUP 65 = IF COPYING E.PHASE ! 0 E.COPIED ! 0 FOUND ! 0 ZERO-FOUND ! P.OAMADDR @ DUP 2 RSHIFT E.N ! 3 AND E.M ! THEN
 DUP 1 AND IF DROP E.N @ 4 * E.M @ + OAM + C@ E.BYTE ! EXIT THEN
 E.PHASE @ COPYING = IF COPY-STEP EXIT THEN DROP
 E.PHASE @ OVERFLOWING = IF OVERFLOW-STEP ELSE E.N @ 1+ 63 AND E.N ! THEN ;
: SEARCH-LINE ( -- ) \ dots 65-256 at once, with less than eight sprites and OAMADDR 0
 LINE @ DUP ON-LINE + C@ DUP FOUND ! SWAP 8 * LISTS + { n list -- }
 n 0<> list C@ 0= AND ZERO-FOUND !
 n 0 ?DO list I + C@ 4 * OAM + L@ I 4 * SECOND + L! LOOP
 OAM 252 + C@ DUP INSIDE? IF DROP ELSE n 4 * SECOND + C! THEN \ the last one that it looked at in vain
 31 n 3 * - DUP 4 * OAM + C@ E.BYTE !              \ it goes on reading from sprite 0 until dot 255
 1+ E.N ! 0 E.M ! 0 E.COPIED ! SEARCHED E.PHASE ! ; \ the next line may go on from here if its dot 65 is left out
\ Most register writes inside a line do not touch the search. So it waits until dot 257, or until something needs it.
VARIABLE SEARCH-FROM VARIABLE SEARCH-TO \ the dots of this line that wait; SEARCH-FROM 0 for none
: FEW? ( -- flag ) \ less than eight on this line, from the first sprite on: no overflow
 P.OAMADDR @ IF FALSE EXIT THEN LISTS-OLD @ IF LISTS-UPDATE THEN LINE @ ON-LINE + C@ 8 < ;
: SEARCH-NOW ( -- ) \ before a change of OAM, OAMADDR, the height or rendering, and before its results are used
 SEARCH-FROM @ 0= IF EXIT THEN
 SEARCH-FROM @ 65 = SEARCH-TO @ 257 = AND IF FEW? ELSE FALSE THEN
 IF SEARCH-LINE ELSE SEARCH-TO @ SEARCH-FROM @ DO I SEARCH-DOT LOOP THEN 0 SEARCH-FROM ! ;
: SEARCH-FLAG ( -- ) \ before the overflow flag is used
 SEARCH-FROM @ 65 = IF FEW? IF EXIT THEN THEN SEARCH-NOW ;
: SEARCH-PART ( from end -- ) \ dots of a visible line
 OVER 2 < OVER 1 > AND IF SECOND 32 255 FILL THEN
 257 MIN SWAP 65 MAX 2DUP > 0= IF 2DROP EXIT THEN
 SEARCH-FROM @ IF DROP ELSE SEARCH-FROM ! THEN DUP SEARCH-TO ! 257 = IF SEARCH-NOW THEN ;

\ The sprites being shown: X, attributes, and eight bytes 0-3.
CREATE U.X 8 CELLS ALLOT CREATE U.ATTR 8 CELLS ALLOT CREATE U.CELL 8 CELLS ALLOT
VARIABLE U.COUNT VARIABLE U.ZERO \ how many; whether the first is sprite 0
VARIABLE LAYER-OLD
: SPRITE-ROW ( slot -- address ) \ of its pattern for the next line
 4 * SECOND + DUP C@ OVER 1+ C@ ROT 2 + C@ { y tile attr -- }
 LINE @ y - HEIGHT 1- AND attr 128 AND IF HEIGHT 1- SWAP - THEN
 P.CTRL @ 32 AND IF DUP 7 AND SWAP 8 AND 3 RSHIFT tile 254 AND + tile 1 AND 8 LSHIFT +
 ELSE tile P.CTRL @ 8 AND 5 LSHIFT + THEN 8 * + CELLS attr 64 AND IF FLIPPED ELSE PATTERNS THEN + ;
: UNIT-START ( slot -- ) \ slots that were left out stay empty
 BEGIN U.COUNT @ OVER > 0= WHILE
  U.COUNT @ 0= IF ZERO-FOUND @ U.ZERO ! THEN
  DUP 4 * SECOND + DUP 3 + C@ U.COUNT @ CELLS U.X + ! 2 + C@ U.COUNT @ CELLS U.ATTR + !
  0 U.COUNT @ CELLS U.CELL + ! 1 U.COUNT +!
 REPEAT DROP ;
: SPRITE-DOT ( dot -- ) \ one bit plane in the sixth dot of eight, the other in the eighth
 257 - DUP 3 RSHIFT SWAP 7 AND { slot step -- }
 slot FOUND @ < step 5 = step 7 = OR AND 0= IF EXIT THEN
 slot UNIT-START slot SPRITE-ROW @ ONES step 7 = IF 2* THEN AND slot CELLS U.CELL + +! ;
: SPRITES-PART ( from end -- ) \ dots 257-320
 321 MIN SWAP 257 MAX 2DUP > 0= IF 2DROP EXIT THEN
 0 P.OAMADDR ! SWAP FOUND @ 8 * 257 + MIN SWAP { end at -- } \ nothing is read for empty slots
 BEGIN at end < WHILE
  at 7 AND 1 = end at - 7 > AND IF at 257 - 3 RSHIFT DUP UNIT-START DUP SPRITE-ROW @ SWAP CELLS U.CELL + ! at 8 + TO at
  ELSE at SPRITE-DOT at 1+ TO at THEN
 REPEAT ;
: UNITS-CLEAR ( -- ) 0 U.COUNT ! 0 U.ZERO ! TRUE LAYER-OLD ! ;

\ LAYER: the sprites of this line as bytes. 0 is nothing; else the palette entry 16-31, +32 behind the background, +64 sprite 0.
CREATE LAYER 264 ALLOT
VARIABLE HIT-TIME 1 62 LSHIFT CONSTANT NEVER \ the dot that sets the sprite 0 flag
VARIABLE LINE-TIME \ the time of dot 0 of this line
: LAYER-UNIT ( unit -- )
 CELLS DUP U.CELL + @ DUP DUP 1 RSHIFT OR ONES AND 255 * { offset cell mask -- }
 offset U.ATTR + @ DUP 3 AND 4 * SWAP 32 AND OR 16 OR offset 0= U.ZERO @ AND 64 AND OR ONES * cell OR mask AND
 offset U.X + @ LAYER + DUP @ mask INVERT AND ROT OR SWAP ! ;
: LAYER-UPDATE ( -- ) LAYER 264 ERASE U.COUNT @ 0 ?DO U.COUNT @ 1- I - LAYER-UNIT LOOP 0 LAYER-OLD ! ;
: HIT ( x -- ) HIT-TIME @ NEVER = IF LINE-TIME @ + 2 + HIT-TIME ! ELSE DROP THEN ; \ one dot after the dot itself
: SOLID-ONES ( cell -- ones ) DUP 1 RSHIFT OR ONES AND ;
: SPRITE-HIT ( x background layer -- ) \ eight dots from x on; never at x 255
 6 RSHIFT SWAP SOLID-ONES AND OVER 248 = IF 8 LSHIFT 8 RSHIFT THEN
 ?DUP IF CTZ 3 RSHIFT + HIT ELSE DROP THEN ;
: SPRITE-MIX ( background layer -- cell )
 2DUP 5 RSHIFT SWAP SOLID-ONES AND INVERT OVER 4 RSHIFT AND ONES AND 255 * { mask -- }
 [ 31 ONES * ] LITERAL AND mask AND SWAP mask INVERT AND OR ;
: SPRITES? ( -- n ) P.MASK @ 16 AND IF U.COUNT @ ELSE 0 THEN ;
: DRAW-SPRITES ( x count -- ) \ over the background that is in PICTURE
 LAYER-OLD @ IF LAYER-UPDATE THEN
 LINE @ 8 LSHIFT PICTURE + { row -- }
 8 * OVER + SWAP ?DO
  LAYER I + @ I 0= P.MASK @ 4 AND 0= AND IF DROP 0 THEN
  ?DUP IF
   row I + @ BANK-CELL @ XOR SWAP
   U.ZERO @ IF I -ROT 2DUP 2>R SPRITE-HIT 2R> THEN
   SPRITE-MIX BANK-CELL @ OR row I + !
  THEN
 8 +LOOP ;
: DRAW-SPRITE-DOT ( address -- ) \ of this dot in PICTURE
 LAYER-OLD @ IF LAYER-UPDATE THEN
 DOT @ 9 < P.MASK @ 4 AND 0= AND IF DROP EXIT THEN
 DOT @ 1- LAYER + C@ DUP 0= IF 2DROP EXIT THEN
 OVER C@ BANK @ XOR SWAP ( address background layer )
 2DUP 64 AND 0<> SWAP 0<> AND DOT @ 256 <> AND IF DOT @ 1- HIT THEN
 2DUP 32 AND 0<> SWAP 0<> AND IF 2DROP DROP ELSE NIP 31 AND BANK @ OR SWAP C! THEN ;

\ One dot
: PICTURE-ADDRESS ( -- address ) LINE @ 8 LSHIFT DOT @ 1- + PICTURE + ;
: DRAW-DOT ( -- )
 P.MASK @ 8 AND 0<> DOT @ 8 > P.MASK @ 2 AND OR 0<> AND
 IF AT @ P.X @ + SHIFTER + C@ DUP 3 AND 0= IF DROP 0 THEN ELSE 0 THEN BANK @ + PICTURE-ADDRESS C!
 SPRITES? IF PICTURE-ADDRESS DRAW-SPRITE-DOT THEN ;
: FETCH-DOT ( -- )
 DOT @ 1- 7 AND
 DUP 1 = IF P.V @ NAME-INDEX NAME-CELLS @ L.TILE ! THEN
 DUP 3 = IF P.V @ NAME-INDEX NAME-CELLS CELL+ @ L.ATTR ! THEN
 DUP 5 = IF L.TILE @ PATTERN-ROW + @ ONES AND L.LOW ! THEN
 7 = IF L.TILE @ PATTERN-ROW + @ ONES 2* AND L.HIGH ! NEXT-TILE THEN ;
: SHIFT-DOT ( -- )
 0 AT @ 16 + SHIFTER + C! 1 AT +!
 DOT @ 7 AND 0= IF AT @ 8 + SHIFTER + DUP @ L.LOW @ OR L.HIGH @ OR L.ATTR @ OR SWAP ! THEN ;

\ ---- Parts of a line. "end" is the first dot that is not done.
: TILE-PART ( end draw? -- ) \ dots 1-256 or 321-336 up to end, from DOT
 { end draw? -- }
 BEGIN DOT @ end < WHILE
  DOT @ 7 AND 1 = end DOT @ - 8 / AND ?DUP IF
   DUP FETCH-TILES draw? IF DOT @ 1- OVER 2DUP DRAW-TILES SPRITES? IF DRAW-SPRITES ELSE 2DROP THEN THEN 8 * DOT +!
  ELSE draw? IF DRAW-DOT THEN FETCH-DOT SHIFT-DOT 1 DOT +! THEN
 REPEAT ;
: LINE-ON ( end -- ) \ a line with the picture on
 DOT @ { end from -- }
 LINE @ 240 < IF from end SEARCH-PART ELSE from 2 < end 1 > AND IF 0 FOUND ! 0 ZERO-FOUND ! THEN THEN
 DOT @ 0= IF 1 DOT ! THEN
 DOT @ 257 < IF
  end 257 MIN LINE @ 240 < TILE-PART
  DOT @ 257 = IF NEXT-ROW THEN
 THEN
 from 258 < end 257 > AND IF UNITS-CLEAR COPY-X THEN
 from end SPRITES-PART
 LINE @ 261 = DOT @ 305 < AND end 280 > AND IF COPY-Y THEN
 DOT @ 321 < IF end 321 MIN DOT @ MAX DOT ! THEN
 DOT @ 321 < 0= DOT @ 337 < AND IF
  DOT @ 321 = IF SHIFTER-START THEN end 337 MIN FALSE TILE-PART
 THEN end DOT @ MAX DOT ! ;
: OFF-COLOR ( -- n ) P.V @ $3F00 AND $3F00 = IF P.V @ 31 AND ELSE 0 THEN BANK @ + ; \ the palette entry that v points to
: LINE-OFF ( end -- )
 LINE @ 240 < IF
  DUP 257 MIN DOT @ 1 MAX 2DUP > IF TUCK - SWAP 1- LINE @ 8 LSHIFT + PICTURE + SWAP OFF-COLOR FILL ELSE 2DROP THEN
 THEN DOT @ 258 < OVER 257 > AND IF UNITS-CLEAR THEN DOT ! ;
: FLAGS ( end -- end ) \ dot 1 of the lines 241 and 261
 DOT @ 2 < OVER 1 > AND 0= IF EXIT THEN
 LINE @ 241 = IF
  NO-VBLANK @ 0= IF P.STATUS @ 128 OR P.STATUS ! P.CTRL @ 128 AND IF NOW @ 1+ DOT @ - NMI-TIME ! THEN THEN 0 NO-VBLANK !
 THEN LINE @ 261 = IF 0 P.STATUS ! NEVER HIT-TIME ! THEN ;
: LINE-PART ( end -- ) \ from DOT to end, inside the line
 NOW @ DOT @ - LINE-TIME !
 LINE @ 240 < IF
  COLORS-OLD @ IF COLORS-UPDATE THEN TRUE BANK-USED !
  P.MASK @ 24 AND IF LINE-ON ELSE LINE-OFF THEN EXIT THEN
 LINE @ 240 > IF FLAGS THEN
 LINE @ 261 = P.MASK @ 24 AND 0<> AND IF LINE-ON ELSE LINE-OFF THEN ;
: LINE-NEXT ( -- )
 0 DOT ! 1 LINE +! AT @ 16 > IF SHIFTER-START THEN
 LINE @ 240 = IF FRAME-XT @ ?DUP IF EXECUTE THEN THEN
 LINE @ 262 = IF 0 LINE ! 1 ODD @ - ODD ! PICTURE-START THEN ;
VARIABLE SKIP-NEXT 0 SKIP-NEXT ! \ dot 340 of line 261 is skipped
: SKIP-AHEAD? ( -- flag ) \ will dot 340 of line 261 of this frame be skipped, as far as is known now?
 LINE @ 261 = DOT @ 338 > AND IF SKIP-NEXT @ ELSE ODD @ P.MASK @ 24 AND 0<> AND THEN ;
VARIABLE A12-XT 0 A12-XT ! \ ( from end -- ) for a cartridge that watches the address lines: these dots of LINE are done; or 0
: PPU-RUN ( time -- ) \ all dots before this time
 BEGIN DUP NOW @ - DUP 0> WHILE
  DOT @ + LINE @ 261 = IF DOT @ 339 < IF 339 ELSE DOT @ 340 < IF 340 ELSE 341 THEN THEN ELSE 341 THEN MIN
  DOT @ OVER LINE-PART A12-XT @ IF 2DUP SWAP A12-XT @ EXECUTE THEN OVER SWAP - NOW +!
  \ odd frames are one dot shorter, when the picture is on as dot 339 begins: a write in dot 339 is too late
  DUP 339 = LINE @ 261 = AND IF ODD @ P.MASK @ 24 AND 0<> AND SKIP-NEXT ! THEN
  340 = LINE @ 261 = AND SKIP-NEXT @ AND IF 341 DOT ! THEN
  DOT @ 341 = IF LINE-NEXT THEN
 REPEAT 2DROP ;

\ ---- Registers as the CPU sees them, after PPU-RUN
: PPU-READ ( ppu-address -- byte ) $3FFF AND DUP $2000 < IF CHR + C@ ELSE NAME-INDEX VRAM + C@ THEN ;
: CHR-WRITE ( byte chr-address -- ) TUCK CHR + C! PATTERN-UPDATE ;
: SHARED-WRITE ( byte chr-address -- ) \ to all windows with this bank
 DUP 10 RSHIFT CELLS WINDOWS + @ SWAP 1023 AND { b bank at -- }
 8 0 DO I CELLS WINDOWS + @ bank = IF b I 10 LSHIFT at + CHR-WRITE THEN LOOP ;
: PPU-WRITE ( byte ppu-address -- )
 $3FFF AND DUP $3EFF > IF SWAP 63 AND SWAP PALETTE-INDEX PALETTE + C! TRUE COLORS-OLD ! EXIT THEN
 DUP $1FFF > IF NAME-INDEX VRAM! EXIT THEN
 CHR-RAM? @ 0= IF 2DROP EXIT THEN CHR-SHARED? @ IF SHARED-WRITE ELSE CHR-WRITE THEN ;
: NEXT-ADDRESS ( -- ) RENDERING? IF NEXT-TILE NEXT-ROW ELSE P.V @ P.CTRL @ 4 AND IF 32 ELSE 1 THEN + $7FFF AND P.V ! THEN ;
: NMI-DROP ( -- ) NMI-TIME @ 0< 0= NOW @ NMI-TIME @ - 3 < AND IF -1 NMI-TIME ! THEN ; \ too short for the CPU

: CTRL! ( byte -- )
 DUP P.CTRL @ XOR 32 AND IF SEARCH-NOW TRUE LISTS-OLD ! THEN
 P.CTRL @ 128 AND OVER P.CTRL ! SWAP DUP 3 AND 10 LSHIFT P.T @ $73FF AND OR P.T ! 128 AND ( before after )
 2DUP SWAP 0= AND P.STATUS @ AND 128 AND LINE @ 261 = DOT @ 1 = AND 0= AND IF NOW @ NMI-TIME ! THEN 0= AND IF NMI-DROP THEN ;
: MASK! ( byte -- ) DUP 24 AND 0= IF SEARCH-NOW THEN DUP P.MASK @ XOR 1 AND IF TRUE COLORS-OLD ! THEN P.MASK ! ;
: SCROLL! ( byte -- )
 P.W @ IF DUP 7 AND 12 LSHIFT SWAP $F8 AND 2 LSHIFT OR P.T @ $0C1F AND OR P.T ! 0
 ELSE DUP 7 AND P.X ! 3 RSHIFT P.T @ 31 INVERT AND OR P.T ! 1 THEN P.W ! ;
: ADDRESS! ( byte -- )
 P.W @ IF P.T @ $7F00 AND OR DUP P.T ! P.V ! 0 ELSE 63 AND 8 LSHIFT P.T @ 255 AND OR P.T ! 1 THEN P.W ! ;
: DATA! ( byte -- ) P.V @ PPU-WRITE NEXT-ADDRESS ;
: STATUS ( time -- byte ) P.STATUS @ SWAP HIT-TIME @ > IF 64 OR THEN ;
: STATUS@ ( -- byte )
 SEARCH-FLAG
 NOW @ STATUS P.BUS @ 31 AND OR P.STATUS @ 127 AND P.STATUS ! 0 P.W !
 LINE @ 241 = DOT @ 1 = AND IF TRUE NO-VBLANK ! THEN NMI-DROP ;

\ Programs read the status again and again to wait for sprite 0. Drawing up to each read would cost many single dots.
\ So the read draws whole lines only, and looks ahead for a hit in the line that has begun.
VARIABLE AHEAD-LINE \ the time of dot 0 of the line that was searched, with the registers as they are
VARIABLE AHEAD-HIT  \ its hit, or NEVER
CREATE SAVED 7 CELLS ALLOT
: HIT-OPEN? ( -- flag ) U.ZERO @ HIT-TIME @ NEVER = AND P.MASK @ 24 AND 24 = AND ; \ sprite 0 may hit in this line
: HIT-AHEAD ( -- ) \ draws nothing and leaves no trace; at dot 0 of a visible line
 NOW @ AHEAD-LINE ! NEVER AHEAD-HIT !
 HIT-OPEN? 0= IF EXIT THEN
 P.V @ AT @ L.PLACE @ L.TILE @ SAVED 4 CELLS + 2! SAVED 2 CELLS + 2! L.ATTR @ L.LOW @ SAVED 2! L.HIGH @ SAVED 6 CELLS + !
 AT @ P.X @ + SHIFTER + 32 FETCH-TILES U.CELL @ SOLID-ONES U.X @ { from dots x -- }
 SAVED 6 CELLS + @ L.HIGH ! SAVED 2@ L.LOW ! L.ATTR ! SAVED 2 CELLS + 2@ SAVED 4 CELLS + 2@ L.TILE ! L.PLACE ! AT ! P.V !
 8 0 DO
  x I + 255 < dots I 8 * RSHIFT 1 AND AND IF
   from x + I + C@ 3 AND x I + 7 > P.MASK @ 6 AND 6 = OR AND IF NOW @ x + I + 2 + AHEAD-HIT ! UNLOOP EXIT THEN THEN
 LOOP ;
: NO-FLAGS? ( -- flag ) \ inside a line: neither a hit nor an overflow before its end
 HIT-OPEN? IF FALSE EXIT THEN DOT @ 65 > DOT @ 257 < AND SEARCH-FROM @ 65 <> AND IF FALSE EXIT THEN FEW? ;
: STATUS-READ ( time -- byte ) \ the same as PPU-RUN and STATUS@
 DUP NOW @ - DOT @ + 341 /MOD { time rest lines -- } \ where that time is, counted from this line
 LINE @ lines + 240 < 0= IF time PPU-RUN STATUS@ EXIT THEN
 lines IF time rest - PPU-RUN THEN
 DOT @ IF NO-FLAGS? ELSE FEW? THEN 0= IF time PPU-RUN STATUS@ EXIT THEN
 time STATUS DOT @ 0= IF NOW @ AHEAD-LINE @ <> IF HIT-AHEAD THEN time AHEAD-HIT @ > IF 64 OR THEN THEN P.BUS @ 31 AND OR P.STATUS @ 127 AND P.STATUS ! 0 P.W ! ;

: OAM@ ( -- byte )
 SEARCH-NOW
 RENDERING? LINE @ 240 < AND IF
  DOT @ 1 65 WITHIN IF 255 EXIT THEN DOT @ 65 257 WITHIN IF E.BYTE @ EXIT THEN
  DOT @ 257 321 WITHIN IF DOT @ 257 - DUP 3 RSHIFT 4 * SWAP 7 AND 3 MIN + SECOND + C@ EXIT THEN
  SECOND C@ EXIT THEN
 P.OAMADDR @ OAM + C@ ;
: OAM! ( byte -- )
 SEARCH-NOW
 RENDERING? IF DROP P.OAMADDR @ 4 + 252 AND P.OAMADDR ! EXIT THEN
 P.OAMADDR @ 3 AND 2 = IF 227 AND THEN P.OAMADDR @ OAM + C! P.OAMADDR @ 1+ 255 AND P.OAMADDR ! TRUE LISTS-OLD ! ;
: DATA@ ( -- byte )
 P.V @ $3FFF AND DUP $3EFF > IF
  DUP PALETTE-INDEX PALETTE + C@ P.MASK @ 1 AND IF 48 AND THEN P.BUS @ 192 AND OR SWAP $1000 - PPU-READ P.BUFFER !
 ELSE P.BUFFER @ SWAP PPU-READ P.BUFFER ! THEN NEXT-ADDRESS ;
: REGISTER! ( byte register -- ) \ register 0-7
 OVER P.BUS ! -1 AHEAD-LINE !
 CASE 0 OF CTRL! ENDOF 1 OF MASK! ENDOF 3 OF SEARCH-NOW P.OAMADDR ! ENDOF 4 OF OAM! ENDOF
 5 OF SCROLL! ENDOF 6 OF ADDRESS! ENDOF 7 OF DATA! ENDOF NIP ENDCASE ;
: REGISTER@ ( register -- byte )
 CASE 2 OF STATUS@ ENDOF 4 OF OAM@ ENDOF 7 OF DATA@ -1 AHEAD-LINE ! ENDOF P.BUS @ SWAP ENDCASE DUP P.BUS ! ;
\ For the CPU: access at a time
: WRITE-AT ( byte register time -- ) PPU-RUN REGISTER! ;
: READ-AT ( register time -- byte ) OVER 2 = IF NIP STATUS-READ DUP P.BUS ! ELSE PPU-RUN REGISTER@ THEN ;

: PPU-RESET ( -- ) \ as after power-on
 0 P.CTRL ! 0 P.MASK ! 0 P.STATUS ! 0 P.OAMADDR ! 0 P.BUFFER ! 0 P.BUS ! 0 P.V ! 0 P.T ! 0 P.X ! 0 P.W !
 0 LINE ! 0 DOT ! 0 NOW ! 0 ODD ! 0 SKIP-NEXT ! 0 NO-VBLANK ! -1 NMI-TIME !
 NEVER HIT-TIME ! -1 AHEAD-LINE ! OAM 256 ERASE SECOND 32 255 FILL 0 FOUND ! 0 ZERO-FOUND ! COPYING E.PHASE ! 0 E.N ! 0 E.M ! 0 E.COPIED ! 255 E.BYTE !
 0 SEARCH-FROM ! TRUE LISTS-OLD ! UNITS-CLEAR SHIFTER 400 ERASE 0 AT ! 0 L.TILE ! 0 L.ATTR ! 0 L.LOW ! 0 L.HIGH ! PICTURE-START ;
0 FRAME-XT ! PATTERNS-UPDATE VRAM-UPDATE PPU-RESET
PREVIOUS DEFINITIONS
BASE !
