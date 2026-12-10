\ ZX Spectrum 48K: the Z80 of emu/z80, the ULA (picture, border, keyboard, beeper, wait states, floating bus)
\ and the ROM of Amstrad (48.rom next to this file). INCLUDE emu/zx/zx.fs loads the words into SPECTRUM.
\ The times are those of Fuse for the 48K (Issue 3): 69888 T-states a picture, 224 a line, the interrupt for 32.
INCLUDE emu/z80/z80.fs
\ The sound model: from the repository root, or from include beside the executable (FPATH) as in the packages
S" include/zx-spectrum-audio.fs" FILE-STATUS NIP 0= [IF] INCLUDE include/zx-spectrum-audio.fs [ELSE] INCLUDE zx-spectrum-audio.fs [THEN]
BASE @ DECIMAL
VOCABULARY SPECTRUM
ALSO Z80 ALSO SPECTRUM DEFINITIONS

69888 CONSTANT FRAME-T
32 CONSTANT INT-LENGTH
VARIABLE FRAME-BASE \ T-states of the pictures before this one; CYCLES counts from the start of this one

\ ---- The ROM
CREATE ROM-NAME 256 ALLOT VARIABLE ROM-NAME#
: DIRECTORY ( c-addr u -- c-addr u' ) \ up to the last / or \
 BEGIN DUP WHILE 2DUP + 1- C@ DUP [CHAR] / = SWAP [CHAR] \ = OR 0= WHILE 1- REPEAT THEN ;
: NAME+ ( c-addr u -- ) DUP >R ROM-NAME ROM-NAME# @ + SWAP MOVE R> ROM-NAME# +! ;
SOURCEFILENAME DIRECTORY NAME+ S" 48.rom" NAME+
: ROM-LOAD ( c-addr u -- ) \ 16 KiB at 0; error -4591 if the file has another size
 R/O BIN OPEN-FILE THROW >R
 RAM 16385 R@ READ-FILE R> CLOSE-FILE THROW THROW 16384 <> IF -4591 THROW THEN ;

\ ---- Wait states: at the start of each memory cycle and each T-state without memory at $4000-$7FFF,
\ and for the ports, as in Fuse. From 14335 for 128 T-states of each of the 192 lines: 6 5 4 3 2 1 0 0.
CREATE WAITS FRAME-T 1024 + ALLOT \ for each T-state of the picture; the last instruction may go past its end
CREATE PATTERN 5 C, 4 C, 3 C, 2 C, 1 C, 0 C, 0 C, 6 C,
: WAIT-AT ( t -- n )
 DUP 8944 - DUP 0< IF 2DROP 0 EXIT THEN 224 / 24 216 WITHIN 0= IF DROP 0 EXIT THEN
 8936 - 224 MOD DUP 23 151 WITHIN 0= IF DROP 0 EXIT THEN 7 AND PATTERN + C@ ;
:NONAME FRAME-T 1024 + 0 DO I WAIT-AT WAITS I + C! LOOP ; EXECUTE
FRAME-T 1023 + CONSTANT WAITS-END \ 0 there, and for all later T-states
TEXT: DELAY ( -- ) CYCLES @ WAITS-END MIN WAITS + C@ CYCLES +!
: ULA-WAIT ( address -- ) DROP DELAY ;

\ ---- The picture: 320 x 240 dots, the 256 x 192 of the screen with 32 dots of border at the sides and 24 above and
\ below, as in Fuse. A dot is a colour 0-15 (8-15 bright). Each group of 8 dots of a line (40 a line) shows the
\ memory and the border as they are before T-state 8948 + 224 * line + 4 * group; a write at that T-state or later
\ is seen in the next picture. The groups are drawn late, just before something they show changes.
CREATE PIXELS 76800 ALLOT
CREATE EXPAND 256 CELLS ALLOT \ the 8 bits of a byte as 8 bytes of 255 or 0, bit 7 first
CREATE PAPERS 512 CELLS ALLOT CREATE DIFFS 512 CELLS ALLOT \ for an attribute: paper in 8 bytes, ink XOR paper; flash
CREATE LINE-ADDRESS 192 CELLS ALLOT \ host address of the first byte of each line of the screen
: EIGHT ( byte -- cell ) $0101010101010101 * ;
: ATTR-COLOURS ( attribute -- ink paper ) DUP 7 AND OVER 64 AND 3 RSHIFT OR SWAP DUP 3 RSHIFT 7 AND SWAP 64 AND 3 RSHIFT OR ;
:NONAME
 256 0 DO 0 8 0 DO J 128 I RSHIFT AND IF 255 I 8 * LSHIFT OR THEN LOOP EXPAND I CELLS + ! LOOP
 256 0 DO I ATTR-COLOURS 2DUP EIGHT DUP PAPERS I CELLS + ! SWAP EIGHT XOR DIFFS I CELLS + !
  I 128 AND IF SWAP THEN EIGHT DUP PAPERS I 256 + CELLS + ! SWAP EIGHT XOR DIFFS I 256 + CELLS + ! LOOP ; EXECUTE
: LINE>ADDRESS ( line -- address ) DUP 192 AND 5 LSHIFT OVER 7 AND 8 LSHIFT OR SWAP 56 AND 2 LSHIFT OR $4000 + ;
RAM CONSTANT MEMORY
:NONAME 192 0 DO I LINE>ADDRESS MEMORY + LINE-ADDRESS I CELLS + ! LOOP ; EXECUTE

VARIABLE BORDER       \ 0-7
VARIABLE FLASH-OFFSET \ 0, or 256 cells in the 16 pictures of 32 with the flashing colours swapped
VARIABLE NEXT-ROW VARIABLE NEXT-COL VARIABLE NEXT-FIXED \ the first group not drawn, and its T-state
: GROUP ( line col -- byte attribute-entry ) \ of the screen
 OVER CELLS LINE-ADDRESS + @ OVER + C@ CELLS EXPAND + @ -ROT
 SWAP 3 RSHIFT 5 LSHIFT + $5800 + MEMORY + C@ CELLS FLASH-OFFSET @ + ;
: DRAW-SCREEN ( address line col -- ) GROUP DUP PAPERS + @ SWAP DIFFS + @ ROT AND XOR SWAP ! ;
: DRAW-BORDER ( address count -- ) BORDER @ EIGHT -ROT 0 ?DO 2DUP ! 8 + LOOP 2DROP ;
: DRAW-PART ( end start -- ) \ groups of NEXT-ROW
 NEXT-ROW @ DUP 320 * PIXELS + { row at }
 row 24 - DUP 192 U< 0= IF DROP 2DUP - DUP 0> IF SWAP 8 * at + SWAP DRAW-BORDER ELSE 2DROP THEN DROP EXIT THEN { line }
 ?DO I 4 - DUP 32 U< IF at I 8 * + line ROT DRAW-SCREEN ELSE DROP at I 8 * + 1 DRAW-BORDER THEN LOOP ;
: SCREEN-TO ( t -- ) \ draw the groups that show the state before t
 BEGIN NEXT-ROW @ 240 < WHILE
  DUP NEXT-ROW @ 224 * 8948 + - DUP 0< IF 2DROP EXIT THEN
  2 RSHIFT 1+ 40 MIN DUP NEXT-COL @ DRAW-PART DUP NEXT-COL !
  NEXT-ROW @ 224 * 8948 + OVER 4 * + NEXT-FIXED !
  40 < IF DROP EXIT THEN 0 NEXT-COL ! 1 NEXT-ROW +!
 REPEAT DROP NEVER NEXT-FIXED ! ;
: SCREEN-START ( -- ) 0 NEXT-ROW ! 0 NEXT-COL ! 8948 NEXT-FIXED ! ;
: SCREEN-NOW ( -- ) CYCLES @ DUP NEXT-FIXED @ < IF DROP ELSE SCREEN-TO THEN ;

\ ---- Memory: the ROM at $0000-$3FFF, 48 KiB of RAM. Writes to the screen ($4000-$5AFF) go through SCREEN-WRITE.
: SCREEN-WRITE ( byte address -- ) DUP $4000 < IF 2DROP EXIT THEN SCREEN-NOW MEMORY + C! ;
: MEMORY-MAP ( -- )
 BUS-RESET MEMORY 0 64 MAP-ROM MEMORY $4000 + $40 27 MAP-ROM
 ['] SCREEN-WRITE IO-WRITE-XT ! ;

\ ---- Sound: the beeper of include/zx-spectrum-audio.fs, 48000 samples a second. Sample n shows the beeper as
\ the writes before T-state n * 3500000 / 48000 (counted from the start) left it. A write is queued for the
\ T-state after it, and the samples are made up to it, but never past the end of this picture.
2048 CONSTANT MOST-SAMPLES
CREATE SAMPLES MOST-SAMPLES 2* ALLOT
VARIABLE SAMPLES-DONE \ since the start
VARIABLE SAMPLE#      \ in SAMPLES, of this picture
: NOW ( -- tick ) FRAME-BASE @ CYCLES @ + ;
: SOUND-TO ( tick -- ) \ the samples up to this T-state
 1+ 48000 * 1- 3500000 / SAMPLES-DONE @ - DUP 0> IF
  SAMPLE# @ OVER + MOST-SAMPLES > IF -4592 THROW THEN
  SAMPLES SAMPLE# @ 2* + OVER ZX-RENDER DUP SAMPLES-DONE +! SAMPLE# +! ELSE DROP THEN ;

\ ---- Ports. The ULA answers the even ones. Its picture reads give the odd ones that nothing answers: the
\ "floating bus" of Fuse, the first byte at T-state 14338.
CREATE KEY-ROWS 8 ALLOT \ the 5 keys of each half-row, bit 0 the outer one; 0 when pressed
VARIABLE ULA-BYTE      \ the last byte written to the ULA
DEFER ODD-PORT ( port -- byte ) \ also for things that answer there
: KEYBOARD ( high -- bits ) 255 SWAP 8 0 DO DUP 1 AND 0= IF SWAP I KEY-ROWS + C@ 224 OR AND SWAP THEN 2/ LOOP DROP ;
DEFER EAR ( -- 64|0 ) \ the EAR input: 64 flips bit 6, as a tape signal does in Fuse
: NO-EAR ( -- 0 ) 0 ;
' NO-EAR IS EAR
: ULA-READ ( port -- byte ) 8 RSHIFT KEYBOARD ULA-BYTE @ 16 AND IF 255 ELSE 191 THEN AND EAR XOR ;
: FLOATING ( -- byte )
 CYCLES @ 14320 - DUP 0< IF DROP 255 EXIT THEN 224 /MOD DUP 192 < 0= IF 2DROP 255 EXIT THEN
 SWAP 8 + DUP 24 152 WITHIN 0= IF 2DROP 255 EXIT THEN 24 - 8 /MOD 2* ( line phase col )
 SWAP CASE
  2 OF SWAP CELLS LINE-ADDRESS + @ + C@ ENDOF
  3 OF SWAP 3 RSHIFT 5 LSHIFT + $5800 + MEMORY + C@ ENDOF
  4 OF 1+ SWAP CELLS LINE-ADDRESS + @ + C@ ENDOF
  5 OF 1+ SWAP 3 RSHIFT 5 LSHIFT + $5800 + MEMORY + C@ ENDOF
  >R 2DROP 255 R> ENDCASE ;
: NOTHING-THERE ( port -- byte ) DROP FLOATING ;
' NOTHING-THERE IS ODD-PORT
: ULA-WRITE ( byte -- )
 NOW FRAME-BASE @ FRAME-T + MIN SOUND-TO CYCLES @ SCREEN-TO DUP ULA-BYTE ! DUP 7 AND BORDER ! 254 NOW 1+ ZX-OUT-EVENT! ;
\ The CPU adds 4 T-states after these. Fuse: the T-state, then the ULA (wait, 2) or, at $40-$7F, 3 times
\ wait and 1; the read is after that, the write after the first T-state.
: CONTENDED? ( port -- flag ) 8 RSHIFT CONTEND-PAGES + C@ ;
: EARLY ( port -- port ) DUP CONTENDED? IF DELAY THEN 1 CYCLES +! ;
: LATE ( port -- port )
 DUP 1 AND 0= IF DELAY 2 CYCLES +! EXIT THEN
 DUP CONTENDED? IF DELAY 1 CYCLES +! DELAY 1 CYCLES +! DELAY ELSE 2 CYCLES +! THEN ;
: PORT-READ ( port -- byte ) EARLY LATE DUP 1 AND IF ODD-PORT ELSE ULA-READ THEN -3 CYCLES +! ;
: PORT-WRITE ( byte port -- ) EARLY DUP 1 AND 0= IF OVER ULA-WRITE THEN LATE 2DROP -3 CYCLES +! ;

\ ---- The machine
VARIABLE FRAMES \ pictures since POWER
: PORTS-MAP ( -- )
 PORTS-RESET CONTEND-PAGES $40 + 64 1 FILL ['] ULA-WAIT CONTEND-XT !
 ['] PORT-READ PORT-IN-XT ! ['] PORT-WRITE PORT-OUT-XT ! ;
: KEYS-UP ( -- ) KEY-ROWS 8 31 FILL ;
: MACHINE-START ( -- ) \ power on with the ROM in memory
 MEMORY-MAP PORTS-MAP KEYS-UP POWER-ON 255 BUS-BYTE !
 0 CYCLES ! 0 FRAME-BASE ! 0 ZX-MODEL! ZX-RESET 0 SAMPLES-DONE ! 0 SAMPLE# !
 0 ULA-BYTE ! 0 BORDER ! 0 FLASH-OFFSET ! 0 FRAMES ! SCREEN-START ;
: POWER ( -- ) \ the ROM of this folder, the RAM cleared
 MEMORY 65536 ERASE ROM-NAME ROM-NAME# @ ROM-LOAD MACHINE-START ;
: FRAME ( -- ) \ one picture: PIXELS, and SAMPLE# samples in SAMPLES
 0 SAMPLE# ! 0 INT-LENGTH INT-SET FRAME-T RUN
 FRAME-T SCREEN-TO FRAME-BASE @ FRAME-T + SOUND-TO SCREEN-START
 FRAME-T NEGATE CYCLES +! FRAME-T FRAME-BASE +! 1 FRAMES +!
 FRAMES @ 16 AND IF 256 CELLS ELSE 0 THEN FLASH-OFFSET ! ;

PREVIOUS PREVIOUS DEFINITIONS BASE !
