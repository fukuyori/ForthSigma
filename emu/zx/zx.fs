\ ZX Spectrum 48K and 128K: the Z80 of emu/z80, the ULA (picture, border, keyboard, beeper, wait states, floating
\ bus), on the 128K the memory pages and the AY, and the ROMs of Amstrad (48.rom, 128-0.rom and 128-1.rom next to
\ this file). INCLUDE emu/zx/zx.fs loads the words into SPECTRUM. 48K or 128K choose the machine of the next POWER.
\ The times are those of Fuse: the 48K (Issue 3) has 69888 T-states a picture, 224 a line, the interrupt for 32;
\ the 128K 70908, 228 and 36. The rest follows from the T-state of the first dot of the screen: 14336 and 14362.
INCLUDE emu/z80/z80.fs
\ The sound model: from the repository root, or from include beside the executable (FPATH) as in the packages
S" include/zx-spectrum-audio.fs" FILE-STATUS NIP 0= [IF] INCLUDE include/zx-spectrum-audio.fs [ELSE] INCLUDE zx-spectrum-audio.fs [THEN]
BASE @ DECIMAL
VOCABULARY SPECTRUM
ALSO Z80 ALSO SPECTRUM DEFINITIONS

VARIABLE 128K? \ the machine of the next POWER: 0 the 48K, -1 the 128K
: 48K ( -- ) 0 128K? ! ;
: 128K ( -- ) -1 128K? ! ;
VARIABLE IS-128K \ the machine running: as 128K? at the last MACHINE-START
\ The times of the machine running, all from the first dot of the screen (TOP), as Fuse works them out
0 VALUE FRAME-T    \ T-states of a picture
0 VALUE INT-LENGTH \ of the interrupt
0 VALUE LINE-T     \ of a line
0 VALUE LINE-0     \ Fuse's line_times[0]: TOP - 24 lines - 16, where line 0 of the picture (24 of border) starts
0 VALUE DRAW-0     \ LINE-0 + 4: before this T-state, the first group of the picture is fixed
0 VALUE FLOAT-0    \ TOP - 16, where line 0 of the screen starts
: TIMES ( top line frame interrupt -- )
 TO INT-LENGTH TO FRAME-T TO LINE-T DUP 16 - TO FLOAT-0 24 LINE-T * - 16 - DUP TO LINE-0 4 + TO DRAW-0 ;
70908 CONSTANT MOST-T \ the longer picture of the two
VARIABLE FRAME-BASE \ T-states of the pictures before this one; CYCLES counts from the start of this one

\ ---- The ROMs. ROM-NAME is that of the 48K, ROM0-NAME and ROM1-NAME those of the 128K.
CREATE ROM-NAME 256 ALLOT VARIABLE ROM-NAME#
CREATE ROM0-NAME 256 ALLOT VARIABLE ROM0-NAME#
CREATE ROM1-NAME 256 ALLOT VARIABLE ROM1-NAME#
: DIRECTORY ( c-addr u -- c-addr u' ) \ up to the last / or \
 BEGIN DUP WHILE 2DUP + 1- C@ DUP [CHAR] / = SWAP [CHAR] \ = OR 0= WHILE 1- REPEAT THEN ;
: NAME+ ( c-addr u buffer count -- ) \ add to the end of the name
 { buffer count } DUP >R buffer count @ + SWAP MOVE R> count +! ;
: HERE-NAME ( c-addr u buffer count -- ) \ the name of a file of this folder
 { buffer count } SOURCEFILENAME DIRECTORY buffer count NAME+ buffer count NAME+ ;
S" 48.rom" ROM-NAME ROM-NAME# HERE-NAME
S" 128-0.rom" ROM0-NAME ROM0-NAME# HERE-NAME
S" 128-1.rom" ROM1-NAME ROM1-NAME# HERE-NAME
: ROM-LOAD-AT ( c-addr u host -- ) \ 16 KiB; error -4591 if the file has another size
 >R R/O BIN OPEN-FILE THROW R> SWAP >R
 16385 R@ READ-FILE R> CLOSE-FILE THROW THROW 16384 <> IF -4591 THROW THEN ;
: ROM-LOAD ( c-addr u -- ) RAM ROM-LOAD-AT ; \ at 0

\ ---- Wait states: at the start of each memory cycle and each T-state without memory at $4000-$7FFF (and on
\ the 128K at $C000-$FFFF when a page of odd number is there), and for the ports, as in Fuse. From TOP - 1
\ (14335, 14361) for 128 T-states of each of the 192 lines: 6 5 4 3 2 1 0 0.
CREATE WAITS MOST-T 1024 + ALLOT \ for each T-state of the picture; the last instruction may go past its end
CREATE PATTERN 5 C, 4 C, 3 C, 2 C, 1 C, 0 C, 0 C, 6 C,
: WAIT-AT ( t -- n )
 LINE-0 - DUP 0< IF DROP 0 EXIT THEN DUP LINE-T / 24 216 WITHIN 0= IF DROP 0 EXIT THEN
 8 + LINE-T MOD DUP 23 151 WITHIN 0= IF DROP 0 EXIT THEN 7 AND PATTERN + C@ ;
VARIABLE WAITS-FOR \ the LINE-T of the table
: WAITS-FILL ( -- ) LINE-T WAITS-FOR @ = IF EXIT THEN MOST-T 1024 + 0 DO I WAIT-AT WAITS I + C! LOOP LINE-T WAITS-FOR ! ;
MOST-T 1023 + CONSTANT WAITS-END \ 0 there, and for all later T-states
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
0 VALUE SCREEN-HOST \ host address of the screen shown: $4000 of MEMORY, or on the 128K page 7 if chosen
0 VALUE ATTRS       \ SCREEN-HOST + $1800, the attributes
: SCREEN-AT ( host -- ) \ the screen shown is there
 DUP TO SCREEN-HOST DUP $1800 + TO ATTRS
 192 0 DO I LINE>ADDRESS $4000 - OVER + LINE-ADDRESS I CELLS + ! LOOP DROP ;

VARIABLE BORDER       \ 0-7
VARIABLE FLASH-OFFSET \ 0, or 256 cells in the 16 pictures of 32 with the flashing colours swapped
VARIABLE NEXT-ROW VARIABLE NEXT-COL VARIABLE NEXT-FIXED \ the first group not drawn, and its T-state
: GROUP ( line col -- byte attribute-entry ) \ of the screen
 OVER CELLS LINE-ADDRESS + @ OVER + C@ CELLS EXPAND + @ -ROT
 SWAP 3 RSHIFT 5 LSHIFT + ATTRS + C@ CELLS FLASH-OFFSET @ + ;
: DRAW-SCREEN ( address line col -- ) GROUP DUP PAPERS + @ SWAP DIFFS + @ ROT AND XOR SWAP ! ;
: DRAW-BORDER ( address count -- ) BORDER @ EIGHT -ROT 0 ?DO 2DUP ! 8 + LOOP 2DROP ;
: DRAW-PART ( end start -- ) \ groups of NEXT-ROW
 NEXT-ROW @ DUP 320 * PIXELS + { row at }
 row 24 - DUP 192 U< 0= IF DROP 2DUP - DUP 0> IF SWAP 8 * at + SWAP DRAW-BORDER ELSE 2DROP THEN DROP EXIT THEN { line }
 ?DO I 4 - DUP 32 U< IF at I 8 * + line ROT DRAW-SCREEN ELSE DROP at I 8 * + 1 DRAW-BORDER THEN LOOP ;
: SCREEN-TO ( t -- ) \ draw the groups that show the state before t
 BEGIN NEXT-ROW @ 240 < WHILE
  DUP NEXT-ROW @ LINE-T * DRAW-0 + - DUP 0< IF 2DROP EXIT THEN
  2 RSHIFT 1+ 40 MIN DUP NEXT-COL @ DRAW-PART DUP NEXT-COL !
  NEXT-ROW @ LINE-T * DRAW-0 + OVER 4 * + NEXT-FIXED !
  40 < IF DROP EXIT THEN 0 NEXT-COL ! 1 NEXT-ROW +!
 REPEAT DROP NEVER NEXT-FIXED ! ;
: SCREEN-START ( -- ) 0 NEXT-ROW ! 0 NEXT-COL ! DRAW-0 NEXT-FIXED ! ;
: SCREEN-NOW ( -- ) CYCLES @ DUP NEXT-FIXED @ < IF DROP ELSE SCREEN-TO THEN ;

\ ---- Memory of the 48K: the ROM at $0000-$3FFF, 48 KiB of RAM. Writes to the screen ($4000-$5AFF) go through
\ SCREEN-WRITE.
: SCREEN-WRITE ( byte address -- ) DUP $4000 < IF 2DROP EXIT THEN SCREEN-NOW MEMORY + C! ;
: MEMORY-MAP ( -- )
 BUS-RESET MEMORY 0 64 MAP-ROM MEMORY $4000 + $40 27 MAP-ROM
 ['] SCREEN-WRITE IO-WRITE-XT ! MEMORY $4000 + SCREEN-AT ;

\ ---- Memory of the 128K: two ROMs, 8 pages of RAM of 16 KiB. Port $7FFD (A15 and A1 low) chooses the page at
\ $C000 (bits 0-2), the screen shown (bit 3: page 7, else 5) and the ROM (bit 4); bit 5 locks it until the next
\ reset. Page 5 is always at $4000, page 2 at $8000. MEMORY is what the CPU sees: the page at $C000 is copied
\ there from its place in BANKS, and back when another is chosen; pages 5 and 2 are not copied, the table of
\ pages sends $C000 to $4000 or $8000 of MEMORY. So MEMORY + address is the byte at that address, except at
\ $C000-$FFFF while page 5 or 2 is there: VIEW gives the host address of any address.
CREATE BANKS 131072 ALLOT \ page n at n * 16384, while it is not in MEMORY
CREATE ROMS 32769 ALLOT   \ ROM 0, ROM 1 (and a byte for ROM-LOAD-AT)
VARIABLE PAGED  \ the page at $C000
VARIABLE ROM#   \ the ROM at $0000
VARIABLE SHOWN  \ the page of the screen shown, 5 or 7
VARIABLE LOCKED \ bit 5 of the last write to $7FFD
VARIABLE LAST-7FFD
: VIEW ( address -- host ) DUP READ-ENTRY + ;
: HOME ( page -- host ) 14 LSHIFT BANKS + ;
: IN-PLACE? ( page -- flag ) DUP 5 = SWAP 2 = OR ; \ pages 5 and 2 are never copied
: BANK-HOST ( page -- host ) \ where the page is now
 DUP 5 = IF DROP MEMORY $4000 + EXIT THEN DUP 2 = IF DROP MEMORY $8000 + EXIT THEN
 DUP PAGED @ = IF DROP MEMORY $C000 + EXIT THEN HOME ;
: SET-PAGE ( page -- )
 DUP PAGED @ = IF DROP EXIT THEN
 PAGED @ DUP IN-PLACE? IF DROP ELSE MEMORY $C000 + SWAP HOME 16384 MOVE THEN
 DUP IN-PLACE? 0= IF DUP HOME MEMORY $C000 + 16384 MOVE THEN PAGED ! ;
: SCREEN-WRITE-128 ( byte address -- ) \ the ROM, and the screens of pages 5 and 7 wherever they are
 DUP $4000 < IF 2DROP EXIT THEN VIEW DUP SCREEN-HOST - $1B00 U< IF SCREEN-NOW THEN C! ;
: MAP-128 ( -- ) \ the table of pages, the wait states and the screen shown, for the state of $7FFD
 BUS-RESET ROM# @ 14 LSHIFT ROMS + 0 64 MAP-ROM
 MEMORY $4000 + $40 64 MAP-RAM MEMORY $4000 + $40 27 MAP-ROM MEMORY $8000 + $80 64 MAP-RAM
 PAGED @ BANK-HOST $C0 64 MAP-RAM PAGED @ DUP 5 = SWAP 7 = OR IF PAGED @ BANK-HOST $C0 27 MAP-ROM THEN
 ['] SCREEN-WRITE-128 IO-WRITE-XT !
 CONTEND-PAGES $C0 + 64 PAGED @ 1 AND FILL SHOWN @ BANK-HOST SCREEN-AT ;
: MEMORY-MAP-128 ( -- ) \ $7FFD as after a reset; MEMORY holds page 0 at $C000
 0 PAGED ! 0 ROM# ! 5 SHOWN ! 0 LOCKED ! 0 LAST-7FFD ! MAP-128 ;

\ ---- Sound: the beeper and the AY of include/zx-spectrum-audio.fs, 48000 samples a second. Sample n shows them
\ as the writes before T-state n * ZX-CPU / 48000 (counted from the start) left them; ZX-CPU is 3500000 on the
\ 48K, 3546895 on the 128K. A write is queued for the T-state after it, and the samples are made up to it, but
\ never past the end of this picture.
2048 CONSTANT MOST-SAMPLES
CREATE SAMPLES MOST-SAMPLES 2* ALLOT
VARIABLE SAMPLES-DONE \ since the start
VARIABLE SAMPLE#      \ in SAMPLES, of this picture
: NOW ( -- tick ) FRAME-BASE @ CYCLES @ + ;
: SOUND-TO ( tick -- ) \ the samples up to this T-state
 1+ 48000 * 1- ZX-CPU @ / SAMPLES-DONE @ - DUP 0> IF
  SAMPLE# @ OVER + MOST-SAMPLES > IF -4592 THROW THEN
  SAMPLES SAMPLE# @ 2* + OVER ZX-RENDER DUP SAMPLES-DONE +! SAMPLE# +! ELSE DROP THEN ;

\ ---- Ports. The ULA answers the even ones. Its picture reads give the odd ones that nothing answers: the
\ "floating bus" of Fuse, the first byte at T-state TOP + 2 (14338, 14364), from the screen shown.
CREATE KEY-ROWS 8 ALLOT \ the 5 keys of each half-row, bit 0 the outer one; 0 when pressed
VARIABLE ULA-BYTE      \ the last byte written to the ULA
DEFER ODD-PORT ( port -- byte ) \ also for things that answer there
: KEYBOARD ( high -- bits ) 255 SWAP 8 0 DO DUP 1 AND 0= IF SWAP I KEY-ROWS + C@ 224 OR AND SWAP THEN 2/ LOOP DROP ;
DEFER EAR ( -- 64|0 ) \ the EAR input: 64 flips bit 6, as a tape signal does in Fuse
: NO-EAR ( -- 0 ) 0 ;
' NO-EAR IS EAR
: ULA-READ ( port -- byte ) 8 RSHIFT KEYBOARD ULA-BYTE @ 16 AND IF 255 ELSE 191 THEN AND EAR XOR ;
: FLOATING ( -- byte )
 CYCLES @ FLOAT-0 - DUP 0< IF DROP 255 EXIT THEN LINE-T /MOD DUP 192 < 0= IF 2DROP 255 EXIT THEN
 SWAP 8 + DUP 24 152 WITHIN 0= IF 2DROP 255 EXIT THEN 24 - 8 /MOD 2* ( line phase col )
 SWAP CASE
  2 OF SWAP CELLS LINE-ADDRESS + @ + C@ ENDOF
  3 OF SWAP 3 RSHIFT 5 LSHIFT + ATTRS + C@ ENDOF
  4 OF 1+ SWAP CELLS LINE-ADDRESS + @ + C@ ENDOF
  5 OF 1+ SWAP 3 RSHIFT 5 LSHIFT + ATTRS + C@ ENDOF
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

\ The ports of the 128K, decoded as in Fuse: the AY at A15 high and A1 low, its register chosen with A14 high
\ ($FFFD, the low 4 bits), written with A14 low ($BFFD); only the first is read. $7FFD (A15 and A1 low) is written
\ also by a read there, with the byte read. The sound is include/zx-spectrum-audio.fs, which gets the writes
\ queued; AY-REGS and AY-CHOSEN keep the registers as the writes left them, to be read at once as Fuse reads
\ them: R14 is the input $BF (its bit 6 low: no serial input), ANDed with R14 when R7 bit 6 makes it an output;
\ R15 (no second port on the AY-3-8912) is $FF unless R7 bit 7 makes it an output.
CREATE AY-REGS 16 ALLOT VARIABLE AY-CHOSEN
: AY? ( port -- flag ) $8002 AND $8000 = ;
: AY-CHOOSE? ( port -- flag ) $C002 AND $C000 = ;
: PAGING? ( port -- flag ) $8002 AND 0= ;
: AY-KEEP ( byte port -- ) \ byte: for a choice, the low 4 bits
 $4000 AND IF AY-CHOSEN ! EXIT THEN
 AY-CHOSEN @ DUP 15 < IF TUCK CELLS ZX-MASKS + @ AND SWAP THEN AY-REGS + C! ;
: AY-READ ( -- byte )
 AY-CHOSEN @ DUP 14 = IF DROP 7 AY-REGS + C@ 64 AND IF 14 AY-REGS + C@ ELSE 255 THEN $BF AND EXIT THEN
 DUP 15 = IF 7 AY-REGS + C@ 128 AND 0= IF DROP 255 EXIT THEN THEN AY-REGS + C@ ;
: AY-WRITE ( byte port -- )
 NOW FRAME-BASE @ FRAME-T + MIN SOUND-TO DUP $4000 AND IF SWAP 15 AND SWAP THEN
 2DUP AY-KEEP 1 OR NOW 1+ ZX-OUT-EVENT! ;
: PAGING ( byte -- ) \ a write to $7FFD
 LOCKED @ IF DROP EXIT THEN CYCLES @ SCREEN-TO
 DUP LAST-7FFD ! DUP 32 AND LOCKED ! DUP 7 AND SET-PAGE DUP 4 RSHIFT 1 AND ROM# !
 8 AND IF 7 ELSE 5 THEN SHOWN ! MAP-128 ;
: IN-128 ( port -- byte )
 DUP 1 AND IF DUP AY-CHOOSE? IF DROP AY-READ ELSE ODD-PORT THEN EXIT THEN
 DUP ULA-READ SWAP AY-CHOOSE? IF AY-READ AND THEN ;
: PORT-READ-128 ( port -- byte ) EARLY LATE DUP IN-128 SWAP PAGING? IF DUP PAGING THEN -3 CYCLES +! ;
: PORT-WRITE-128 ( byte port -- )
 EARLY DUP 1 AND 0= IF OVER ULA-WRITE THEN
 DUP AY? IF 2DUP AY-WRITE THEN DUP PAGING? IF OVER PAGING THEN LATE 2DROP -3 CYCLES +! ;

\ ---- The machine
VARIABLE FRAMES \ pictures since POWER
: PORTS-MAP ( -- )
 PORTS-RESET CONTEND-PAGES $40 + 64 1 FILL ['] ULA-WAIT CONTEND-XT !
 IS-128K @ IF ['] PORT-READ-128 ['] PORT-WRITE-128 ELSE ['] PORT-READ ['] PORT-WRITE THEN
 PORT-OUT-XT ! PORT-IN-XT ! ;
: KEYS-UP ( -- ) KEY-ROWS 8 31 FILL ;
: MACHINE-START ( -- ) \ power on with the ROMs in memory (and on the 128K the RAM in MEMORY and BANKS)
 128K? @ DUP IS-128K ! IF 14362 228 70908 36 ELSE 14336 224 69888 32 THEN TIMES WAITS-FILL
 PORTS-MAP IS-128K @ IF MEMORY-MAP-128 ELSE MEMORY-MAP THEN KEYS-UP POWER-ON 255 BUS-BYTE !
 0 CYCLES ! 0 FRAME-BASE ! IS-128K @ 1 AND ZX-MODEL! ZX-RESET 0 SAMPLES-DONE ! 0 SAMPLE# !
 AY-REGS 16 ERASE 0 AY-CHOSEN !
 0 ULA-BYTE ! 0 BORDER ! 0 FLASH-OFFSET ! 0 FRAMES ! SCREEN-START ;
: POWER ( -- ) \ the ROMs of this folder, the RAM cleared
 MEMORY 65536 ERASE 128K? @ IF
  BANKS 131072 ERASE ROM0-NAME ROM0-NAME# @ ROMS ROM-LOAD-AT ROM1-NAME ROM1-NAME# @ ROMS 16384 + ROM-LOAD-AT
 ELSE ROM-NAME ROM-NAME# @ ROM-LOAD THEN MACHINE-START ;
: FRAME ( -- ) \ one picture: PIXELS, and SAMPLE# samples in SAMPLES
 0 SAMPLE# ! 0 INT-LENGTH INT-SET FRAME-T RUN
 FRAME-T SCREEN-TO FRAME-BASE @ FRAME-T + SOUND-TO SCREEN-START
 FRAME-T NEGATE CYCLES +! FRAME-T FRAME-BASE +! 1 FRAMES +!
 FRAMES @ 16 AND IF 256 CELLS ELSE 0 THEN FLASH-OFFSET ! ;
: AY-CLEAR? ( -- flag ) AY-CHOSEN @ 0= AY-REGS 16 0 DO DUP I + C@ 0= ROT AND SWAP LOOP DROP ;
: RESET-BUTTON ( -- ) \ the RAM stays; on the 128K, as in Fuse, port $7FFD is 0 again (also when locked), and the AY
 \ registers and its choice are 0: written to the sound model, unless they are 0 already (so a reset while nothing
 \ runs does not fill its queue). The counters of the sound model go on (Fuse starts them again); with the volumes
 \ 0 that cannot be heard.
 RESET IS-128K @ 0= IF EXIT THEN 0 LOCKED ! 0 PAGING AY-CLEAR? IF EXIT THEN
 16 0 DO I $FFFD AY-WRITE 0 $BFFD AY-WRITE LOOP 0 $FFFD AY-WRITE ;
14336 224 69888 32 TIMES WAITS-FILL MEMORY $4000 + SCREEN-AT \ the 48K until the first POWER

PREVIOUS PREVIOUS DEFINITIONS BASE !
