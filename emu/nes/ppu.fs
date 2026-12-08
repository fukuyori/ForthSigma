\ The picture unit of the NES (NTSC 2C02): background, scrolling and registers. Sprites follow in task 1767.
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
CREATE VRAM 2048 ALLOT VRAM 2048 ERASE
CREATE PALETTE 32 ALLOT PALETTE 32 ERASE
CREATE MIRROR 0 , 0 , 1 , 1 , \ the 1 KiB page of each name table

\ One cell for a row of a tile: eight bytes 0-3, the left dot in the lowest byte.
CREATE PATTERNS 512 8 * CELLS ALLOT
CREATE SPREAD 256 CELLS ALLOT \ the bits of a byte as eight bytes 0 or 1
: SPREAD-INIT ( -- ) 256 0 DO 0 8 0 DO J 7 I - RSHIFT 1 AND I 8 * LSHIFT OR LOOP I CELLS SPREAD + ! LOOP ;
SPREAD-INIT
: PATTERN-UPDATE ( chr-address -- ) \ the row that this byte belongs to
 8 INVERT AND DUP CHR + DUP C@ CELLS SPREAD + @ SWAP 8 + C@ CELLS SPREAD + @ 2* OR
 SWAP DUP 4 RSHIFT 8 * SWAP 7 AND + CELLS PATTERNS + ! ;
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

\ One dot
: PICTURE-ADDRESS ( -- address ) LINE @ 8 LSHIFT DOT @ 1- + PICTURE + ;
: DRAW-DOT ( -- )
 P.MASK @ 8 AND 0<> DOT @ 8 > P.MASK @ 2 AND OR 0<> AND
 IF AT @ P.X @ + SHIFTER + C@ DUP 3 AND 0= IF DROP 0 THEN ELSE 0 THEN BANK @ + PICTURE-ADDRESS C! ;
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
   DUP FETCH-TILES draw? IF DOT @ 1- OVER DRAW-TILES THEN 8 * DOT +!
  ELSE draw? IF DRAW-DOT THEN FETCH-DOT SHIFT-DOT 1 DOT +! THEN
 REPEAT ;
: LINE-ON ( end -- ) \ a line with the picture on
 { end -- }
 DOT @ 0= IF 1 DOT ! THEN
 DOT @ 257 < IF
  end 257 MIN LINE @ 240 < TILE-PART
  DOT @ 257 = IF NEXT-ROW THEN
 THEN
 DOT @ 257 = end 257 > AND IF COPY-X THEN
 LINE @ 261 = DOT @ 305 < AND end 280 > AND IF COPY-Y THEN
 DOT @ 321 < IF end 321 MIN DOT @ MAX DOT ! THEN
 DOT @ 321 < 0= DOT @ 337 < AND IF
  DOT @ 321 = IF SHIFTER-START THEN end 337 MIN FALSE TILE-PART
 THEN end DOT @ MAX DOT ! ;
: OFF-COLOR ( -- n ) P.V @ $3F00 AND $3F00 = IF P.V @ 31 AND ELSE 0 THEN BANK @ + ; \ the palette entry that v points to
: LINE-OFF ( end -- )
 LINE @ 240 < IF
  DUP 257 MIN DOT @ 1 MAX 2DUP > IF TUCK - SWAP 1- LINE @ 8 LSHIFT + PICTURE + SWAP OFF-COLOR FILL ELSE 2DROP THEN
 THEN DOT ! ;
: FLAGS ( end -- end ) \ dot 1 of the lines 241 and 261
 DOT @ 2 < OVER 1 > AND 0= IF EXIT THEN
 LINE @ 241 = IF
  NO-VBLANK @ 0= IF P.STATUS @ 128 OR P.STATUS ! P.CTRL @ 128 AND IF NOW @ 1+ DOT @ - NMI-TIME ! THEN THEN 0 NO-VBLANK !
 THEN LINE @ 261 = IF 0 P.STATUS ! THEN ;
: LINE-PART ( end -- ) \ from DOT to end, inside the line
 LINE @ 240 < IF
  COLORS-OLD @ IF COLORS-UPDATE THEN TRUE BANK-USED !
  P.MASK @ 24 AND IF LINE-ON ELSE LINE-OFF THEN EXIT THEN
 LINE @ 240 > IF FLAGS THEN
 LINE @ 261 = P.MASK @ 24 AND 0<> AND IF LINE-ON ELSE DOT ! THEN ;
: LINE-NEXT ( -- )
 0 DOT ! 1 LINE +! AT @ 16 > IF SHIFTER-START THEN
 LINE @ 240 = IF FRAME-XT @ ?DUP IF EXECUTE THEN THEN
 LINE @ 262 = IF 0 LINE ! 1 ODD @ - ODD ! PICTURE-START THEN ;
: PPU-RUN ( time -- ) \ all dots before this time
 BEGIN DUP NOW @ - DUP 0> WHILE
  DOT @ + LINE @ 261 = DOT @ 340 < AND IF 340 ELSE 341 THEN MIN
  DOT @ OVER LINE-PART OVER SWAP - NOW +!
  340 = LINE @ 261 = AND ODD @ AND P.MASK @ 24 AND 0<> AND IF 341 DOT ! THEN \ odd frames are one dot shorter
  DOT @ 341 = IF LINE-NEXT THEN
 REPEAT 2DROP ;

\ ---- Registers as the CPU sees them, after PPU-RUN
: PPU-READ ( ppu-address -- byte ) $3FFF AND DUP $2000 < IF CHR + C@ ELSE NAME-INDEX VRAM + C@ THEN ;
: PPU-WRITE ( byte ppu-address -- )
 $3FFF AND DUP $3EFF > IF SWAP 63 AND SWAP PALETTE-INDEX PALETTE + C! TRUE COLORS-OLD ! EXIT THEN
 DUP $1FFF > IF NAME-INDEX VRAM! EXIT THEN
 CHR-RAM? @ IF TUCK CHR + C! PATTERN-UPDATE ELSE 2DROP THEN ;
: NEXT-ADDRESS ( -- ) RENDERING? IF NEXT-TILE NEXT-ROW ELSE P.V @ P.CTRL @ 4 AND IF 32 ELSE 1 THEN + $7FFF AND P.V ! THEN ;
: NMI-DROP ( -- ) NMI-TIME @ 0< 0= NOW @ NMI-TIME @ - 3 < AND IF -1 NMI-TIME ! THEN ; \ too short for the CPU

: CTRL! ( byte -- )
 P.CTRL @ 128 AND OVER P.CTRL ! SWAP DUP 3 AND 10 LSHIFT P.T @ $73FF AND OR P.T ! 128 AND ( before after )
 2DUP SWAP 0= AND P.STATUS @ AND 128 AND IF NOW @ NMI-TIME ! THEN 0= AND IF NMI-DROP THEN ;
: MASK! ( byte -- ) DUP P.MASK @ XOR 1 AND IF TRUE COLORS-OLD ! THEN P.MASK ! ;
: SCROLL! ( byte -- )
 P.W @ IF DUP 7 AND 12 LSHIFT SWAP $F8 AND 2 LSHIFT OR P.T @ $0C1F AND OR P.T ! 0
 ELSE DUP 7 AND P.X ! 3 RSHIFT P.T @ 31 INVERT AND OR P.T ! 1 THEN P.W ! ;
: ADDRESS! ( byte -- )
 P.W @ IF P.T @ $7F00 AND OR DUP P.T ! P.V ! 0 ELSE 63 AND 8 LSHIFT P.T @ 255 AND OR P.T ! 1 THEN P.W ! ;
: DATA! ( byte -- ) P.V @ PPU-WRITE NEXT-ADDRESS ;
: STATUS@ ( -- byte )
 P.STATUS @ P.BUS @ 31 AND OR P.STATUS @ 127 AND P.STATUS ! 0 P.W !
 LINE @ 241 = DOT @ 1 = AND IF TRUE NO-VBLANK ! THEN NMI-DROP ;
: DATA@ ( -- byte )
 P.V @ $3FFF AND DUP $3EFF > IF
  DUP PALETTE-INDEX PALETTE + C@ P.MASK @ 1 AND IF 48 AND THEN P.BUS @ 192 AND OR SWAP $1000 - PPU-READ P.BUFFER !
 ELSE P.BUFFER @ SWAP PPU-READ P.BUFFER ! THEN NEXT-ADDRESS ;
: REGISTER! ( byte register -- ) \ register 0-7
 OVER P.BUS !
 CASE 0 OF CTRL! ENDOF 1 OF MASK! ENDOF 3 OF P.OAMADDR ! ENDOF
 5 OF SCROLL! ENDOF 6 OF ADDRESS! ENDOF 7 OF DATA! ENDOF NIP ENDCASE ;
: REGISTER@ ( register -- byte )
 CASE 2 OF STATUS@ ENDOF 7 OF DATA@ ENDOF P.BUS @ SWAP ENDCASE DUP P.BUS ! ;

: PPU-RESET ( -- ) \ as after power-on
 0 P.CTRL ! 0 P.MASK ! 0 P.STATUS ! 0 P.OAMADDR ! 0 P.BUFFER ! 0 P.BUS ! 0 P.V ! 0 P.T ! 0 P.X ! 0 P.W !
 0 LINE ! 0 DOT ! 0 NOW ! 0 ODD ! 0 NO-VBLANK ! -1 NMI-TIME !
 SHIFTER 400 ERASE 0 AT ! 0 L.TILE ! 0 L.ATTR ! 0 L.LOW ! 0 L.HIGH ! PICTURE-START ;
0 FRAME-XT ! PATTERNS-UPDATE VRAM-UPDATE PPU-RESET
PREVIOUS DEFINITIONS
BASE !
