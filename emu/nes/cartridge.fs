\ Cartridges: the iNES file format and bank switching. Mappers 0 (NROM), 1 (MMC1), 2 (UxROM), 3 (CNROM) and 4 (MMC3).
\ It is loaded into the vocabulary NES.

\ ---- Program memory: four slots of 8 KiB from $8000 on
VARIABLE PRG RAM $8000 + PRG ! VARIABLE PRG# 4 PRG# ! \ where it is, and how many banks of 8 KiB
CREATE SLOTS 4 CELLS ALLOT                             \ the bank in each slot, -1 for none
: PRG-BANK! ( bank slot -- ) \ the entry of all 32 pages is the same number
 SWAP PRG# @ MOD SWAP 2DUP CELLS SLOTS + @ = IF 2DROP EXIT THEN 2DUP CELLS SLOTS + !
 TUCK - 13 LSHIFT $8000 - PRG @ + SWAP 256 * READ-PAGES + 128 CELLS + TUCK ! DUP CELL+ 31 CELLS CMOVE ;
: PRG-16K! ( bank half -- ) 2* SWAP 2* SWAP 2DUP PRG-BANK! 1+ SWAP 1+ SWAP PRG-BANK! ;
: PRG-LAST ( -- bank ) PRG# @ 2/ 1- ; \ of 16 KiB

\ ---- Pattern memory: eight windows of 1 KiB. The picture unit knows only what is in the windows, so drawing costs the same
\ as without banks. A switch copies the bytes and their two drawing forms.
VARIABLE CHR-STORE 0 CHR-STORE ! VARIABLE CHR# \ the banks of 1 KiB; 0 for none: CHR itself is all there is
1024 4096 2* + CONSTANT STORE-SIZE
: STORE-PARTS ( bank window -- store chr store+ patterns store+ flipped )
 SWAP STORE-SIZE * CHR-STORE @ + { window store -- }
 store window 1024 * CHR + store 1024 + window 4096 * PATTERNS + store 5120 + window 4096 * FLIPPED + ;
: WINDOW-LOAD ( bank window -- ) STORE-PARTS 4096 MOVE 4096 MOVE 1024 MOVE ;
: WINDOW-SAVE ( bank window -- ) STORE-PARTS SWAP 4096 MOVE SWAP 4096 MOVE SWAP 1024 MOVE ;
: WINDOW-BANK ( window -- address ) CELLS WINDOWS + ;
: WINDOWS-SAVE ( -- ) 8 0 DO I WINDOW-BANK @ DUP 0< IF DROP ELSE I WINDOW-SAVE THEN LOOP ; \ RAM: the game has written to it
: SHARED-UPDATE ( -- ) FALSE 8 1 DO I 0 DO I WINDOW-BANK @ J WINDOW-BANK @ = OR LOOP LOOP CHR-RAM? @ AND CHR-SHARED? ! ;
: CHR-BANK! ( bank window -- ) \ after PPU-RUN
 SWAP CHR# @ MOD SWAP 2DUP WINDOW-BANK @ = IF 2DROP EXIT THEN
 CHR-RAM? @ IF WINDOWS-SAVE THEN 2DUP WINDOW-BANK ! WINDOW-LOAD -1 AHEAD-LINE ! ;
: CHR-BANKS! ( bank window count -- )
 CHR-STORE @ 0= IF 2DROP DROP EXIT THEN 0 ?DO 2DUP CHR-BANK! 1+ SWAP 1+ SWAP LOOP 2DROP CHR-RAM? @ IF SHARED-UPDATE THEN ;

: MIRROR-PAGES ( a b c d -- ) 4 0 DO MIRROR 3 I - CELLS + ! LOOP -1 AHEAD-LINE ! ;
: MIRROR-SET ( vertical? -- ) IF 0 1 0 1 ELSE 0 0 1 1 THEN MIRROR-PAGES ;

\ ---- The mappers. Each has a word for power-on ( -- ) and one for a write to $8000-$FFFF ( byte address -- ).
VARIABLE MAPPER 0 MAPPER !
VARIABLE CONFLICTS 0 CONFLICTS ! \ the ROM answers at the same time as the CPU writes: only bits that are 1 in both count
: CONFLICT ( byte address -- byte ) CONFLICTS @ IF DUP READ-ENTRY + C@ AND ELSE DROP THEN ;
: WRAM! ( on? -- ) IF RAM $6000 + $60 $20 MAP-RAM ELSE $60 $20 MAP-IO THEN ;
: ALL-FIXED ( -- ) 4 0 DO I I PRG-BANK! LOOP 0 0 8 CHR-BANKS! TRUE WRAM! ;
: UXROM-WRITE ( byte address -- ) CONFLICT 0 PRG-16K! ;
: UXROM-POWER ( -- ) ALL-FIXED 0 0 PRG-16K! PRG-LAST 1 PRG-16K! ;
: CNROM-WRITE ( byte address -- ) CONFLICT 8 * 0 8 CHR-BANKS! ;

\ MMC1: one bit in each write, the fifth fills one of four registers.
CREATE M1 4 CELLS ALLOT          \ control, CHR 0, CHR 1, PRG
VARIABLE M1.BITS VARIABLE M1.AT  \ the bits so far from bit 4 down, with a 1 that is in bit 0 before the fifth; the cycle of the last write
: M1@ ( n -- bits ) CELLS M1 + @ ;
: M1-PRG ( -- ) \ boards with 512 KiB take the upper half from a CHR register
 3 M1@ 15 AND PRG# @ 32 > IF 1 M1@ 16 AND ELSE 0 THEN 0 M1@ 2 RSHIFT 3 AND { bank half mode -- }
 mode 2 < IF bank 14 AND DUP 1+ ELSE mode 2 = IF 0 bank ELSE bank PRG-LAST 15 MIN THEN THEN
 half + 1 PRG-16K! half + 0 PRG-16K! 3 M1@ 16 AND 0= WRAM! ;
: M1-CHR ( -- )
 0 M1@ 16 AND IF 1 M1@ 4 * 0 4 CHR-BANKS! 2 M1@ 4 * 4 4 CHR-BANKS! ELSE 1 M1@ 30 AND 4 * 0 8 CHR-BANKS! THEN ;
: M1-MIRROR ( -- ) 0 M1@ 3 AND CASE 0 OF 0 0 0 0 MIRROR-PAGES ENDOF 1 OF 1 1 1 1 MIRROR-PAGES ENDOF 2 = MIRROR-SET 0 ENDCASE ;
: M1-UPDATE ( -- ) M1-PRG M1-CHR M1-MIRROR ;
: MMC1-POWER ( -- ) M1 4 CELLS ERASE 12 M1 ! 16 M1.BITS ! -9 M1.AT ! M1-UPDATE ;
: MMC1-WRITE ( byte address -- )
 IO-CYCLE @ DUP M1.AT @ - SWAP M1.AT ! 1 = IF 2DROP EXIT THEN \ the second write of INC and the like is not seen
 OVER 128 AND IF 2DROP 16 M1.BITS ! M1 @ 12 OR M1 ! M1-UPDATE EXIT THEN
 SWAP 1 AND 4 LSHIFT M1.BITS @ 1 RSHIFT OR M1.BITS @ 1 AND ( address bits full? )
 IF SWAP 13 RSHIFT 3 AND CELLS M1 + ! 16 M1.BITS ! M1-UPDATE ELSE M1.BITS ! DROP THEN ;

INCLUDE emu/nes/mmc3.fs
: MAPPER-POWER ( -- )
 0 A12-XT ! NEVER MAPPER-IRQ !
 WRITE-PAGES 128 CELLS + 128 CELLS ERASE SLOTS 4 CELLS 255 FILL
 MAPPER @ CASE 1 OF MMC1-POWER ENDOF 2 OF UXROM-POWER ENDOF 4 OF MMC3-POWER ENDOF ALL-FIXED ENDCASE ;
: MAPPER-WRITE ( byte address -- )
 MAPPER @ 0= IF 2DROP EXIT THEN IO-CYCLE @ DUP CYCLE>TIME PPU-RUN APU-RUN \ what came before this still sees the old banks
 MAPPER @ CASE 1 OF MMC1-WRITE ENDOF 2 OF UXROM-WRITE ENDOF 3 OF CNROM-WRITE ENDOF 4 OF MMC3-WRITE ENDOF >R 2DROP R> ENDCASE ;

\ ---- Files
-4601 CONSTANT NOT-INES -4602 CONSTANT OTHER-MAPPER -4603 CONSTANT SHORT-FILE
CREATE HEADER 16 ALLOT VARIABLE BATTERY? FALSE BATTERY? ! \ the memory at $6000 is kept when the NES is switched off
VARIABLE CARTRIDGES 0 CARTRIDGES ! \ counts them, so that a save file is not mixed up
: H@ ( n -- byte ) HEADER + C@ ;
: NES2? ( -- flag ) 7 H@ 12 AND 8 = ;
: HEADER-MAPPER ( -- n ) \ old tools wrote their name into bytes 7 to 15
 6 H@ 4 RSHIFT NES2? HEADER 12 + L@ 0= OR IF 7 H@ 240 AND OR THEN ;
: PRG-MOST ( mapper -- banks ) CASE 1 OF 32 ENDOF 2 OF 255 ENDOF 4 OF 32 ENDOF 2 SWAP ENDCASE ; \ of 16 KiB
: CHR-MOST ( mapper -- banks ) CASE 1 OF 16 ENDOF 3 OF 255 ENDOF 4 OF 32 ENDOF 1 SWAP ENDCASE ; \ of 8 KiB
: NES2-OTHER? ( mapper -- flag ) \ what NES 2.0 can ask for and is not here: more mappers, larger memories, other boards
 NES2? 0= IF DROP FALSE EXIT THEN
 2 4 WITHIN IF 8 H@ 47 > ELSE 8 H@ 0<> THEN 8 H@ 15 AND OR 9 H@ OR 0<>
 10 H@ 15 AND 7 > OR 10 H@ 4 RSHIFT 7 > OR 10 H@ 15 AND 0<> 10 H@ 4 RSHIFT 0<> AND OR \ more than 8 KiB at $6000
 5 H@ 0= 11 H@ 0<> AND 11 H@ 7 <> AND OR 7 H@ 3 AND OR 12 H@ 3 AND 3 = OR 0<> ; \ other CHR RAM, arcade machines, Dendy. PAL runs as NTSC
: HEADER-CHECK ( -- )
 HEADER 3 S" NES" COMPARE 3 H@ 26 <> OR IF NOT-INES THROW THEN
 HEADER-MAPPER DUP 4 > 6 H@ 8 AND OR OVER NES2-OTHER? OR 4 H@ 0= OR OVER PRG-MOST 4 H@ < OR SWAP CHR-MOST 5 H@ < OR
 IF OTHER-MAPPER THROW THEN ;
: STORE-FILL ( tiles -- ) \ all banks, each made ready in window 0; 0 for RAM
 CHR# @ 0 ?DO CHR OVER IF OVER I 1024 * + SWAP 1024 MOVE ELSE 1024 ERASE THEN
 64 0 DO 8 0 DO J 16 * I + PATTERN-UPDATE LOOP LOOP I 0 WINDOW-SAVE LOOP DROP ;
: STORE-BYTES ( -- n ) HEADER-MAPPER DUP 1 = SWAP 2 > OR IF 5 H@ 1 MAX 8 * STORE-SIZE * ELSE 0 THEN ;
: FREE-CELL ( variable -- ) DUP @ ?DUP IF FREE DROP THEN 0 SWAP ! ;
VARIABLE PRG-HELD 0 PRG-HELD ! \ the memory of PRG, unless it is in RAM
: CARTRIDGE! ( c-addr u -- ) \ takes the bytes of an .nes file; NES-POWER must follow. After an error the old cartridge is still there
 { a n | code tiles size held store -- } n 16 < IF SHORT-FILE THROW THEN a HEADER 16 MOVE HEADER-CHECK
 4 H@ 14 LSHIFT TO size a 16 + 6 H@ 4 AND IF 512 + THEN TO code \ a trainer is not used
 code size + TO tiles tiles 5 H@ 13 LSHIFT + a n + U> IF SHORT-FILE THROW THEN
 HEADER-MAPPER IF size ALLOCATE THROW TO held THEN
 STORE-BYTES IF STORE-BYTES ALLOCATE IF DROP held ?DUP IF FREE DROP THEN -59 THROW THEN TO store THEN
 \ nothing can fail from here on
 PRG-HELD FREE-CELL CHR-STORE FREE-CELL held PRG-HELD ! store CHR-STORE !
 held IF held ELSE RAM $8000 + THEN PRG ! code PRG @ size MOVE size 13 RSHIFT PRG# !
 HEADER-MAPPER MAPPER ! NES2? 8 H@ 32 = AND CONFLICTS ! 6 H@ 2 AND 0<> BATTERY? !
 5 H@ 0= CHR-RAM? ! FALSE CHR-SHARED? ! WINDOWS 8 CELLS 255 FILL CHR 8192 ERASE
 store IF 5 H@ 1 MAX 8 * CHR# ! 5 H@ IF tiles ELSE 0 THEN STORE-FILL ELSE 5 H@ IF tiles CHR 8192 MOVE THEN THEN
 6 H@ 1 AND MIRROR-SET RAM $6000 + 8192 ERASE 1 CARTRIDGES +! ;
