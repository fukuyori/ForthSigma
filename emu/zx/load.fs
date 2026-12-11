\ ZX Spectrum 48K and 128K: snapshots (.sna, .z80) and tapes (.tap, .tzx) for emu/zx/zx.fs, read as Fuse 1.6.0
\ and its libspectrum 1.5.0 read them. INCLUDE emu/zx/load.fs loads zx.fs too; the words go into SPECTRUM.
\ A snapshot chooses the machine (48K or 128K) for itself; a tape goes into the machine chosen.
\ A tape is not played as a sound: the ROM's LD-BYTES gets each block at once (Fuse's "tape traps").
INCLUDE emu/zx/zx.fs
BASE @ DECIMAL
ALSO Z80 ALSO SPECTRUM DEFINITIONS

\ ---- Files: the whole file in memory from ALLOCATE
: FILE-IN ( c-addr u -- addr len ) \ the file is closed, and the memory freed, on any error
 R/O BIN OPEN-FILE THROW >R
 R@ FILE-SIZE ?DUP IF R> CLOSE-FILE DROP THROW THEN D>S
 DUP ALLOCATE ?DUP IF R> CLOSE-FILE DROP THROW THEN SWAP ( addr len )
 2DUP R@ READ-FILE R> CLOSE-FILE DROP ?DUP IF >R 2DROP FREE DROP R> THROW THEN
 OVER <> IF FREE DROP -37 THROW THEN ;
CREATE EXT 8 ALLOT
: EXTENSION ( c-addr u -- c-addr' u' ) \ from the last dot, in lower case, in EXT; 0 long without a dot
 DUP BEGIN DUP WHILE 2 PICK OVER + 1- C@ [CHAR] . <> WHILE 1- REPEAT THEN
 DUP 0= IF NIP EXIT THEN 1- TUCK - >R + R> 8 MIN ( c-addr' u' )
 TUCK EXT SWAP MOVE EXT SWAP 2DUP 0 ?DO DUP I + DUP C@ 32 OR SWAP C! LOOP DROP ;

\ ---- Snapshots. The file is read and checked before anything of the machine changes:
\ error -4593 when it is not a 48K or 128K snapshot, or is cut short or broken.
VARIABLE IMAGE VARIABLE IMAGE#
CREATE STAGE 131072 ALLOT \ the RAM of the snapshot: of a 48K $4000-$FFFF, of a 128K the pages 0-7
CREATE SPARE 16384 ALLOT \ for the pages of .z80 that the machine has not
VARIABLE SNAP-128 \ the snapshot is of a 128K
VARIABLE SNAP-7FFD VARIABLE SNAP-AY-CHOSEN CREATE SNAP-AY 16 ALLOT \ of a 128K: the last writes to $7FFD and the AY
: STAGE-PAGE ( page -- addr ) 14 LSHIFT STAGE + ;
: BROKEN ( flag -- ) IF -4593 THROW THEN ;
: IB@ ( offset -- byte ) DUP IMAGE# @ < 0= BROKEN IMAGE @ + C@ ;
: IW@ ( offset -- n ) DUP IB@ SWAP 1+ IB@ 8 LSHIFT OR ;
VARIABLE OUT-AT VARIABLE OUT-END
: OUT-BYTE ( byte -- ) OUT-AT @ OUT-END @ < 0= BROKEN OUT-AT @ C! 1 OUT-AT +! ;
: UNPACK ( offset len dest max -- count ) \ the .z80 runs: ED ED n b is n times b
 OVER + OUT-END ! DUP OUT-AT ! >R OVER + SWAP ( end offset )
 BEGIN 2DUP > WHILE
  2DUP 1+ > IF DUP IB@ $ED = OVER 1+ IB@ $ED = AND ELSE FALSE THEN IF
   2DUP 3 + > 0= BROKEN DUP 3 + IB@ OVER 2 + IB@ 0 ?DO DUP OUT-BYTE LOOP DROP 4 +
  ELSE DUP IB@ OUT-BYTE 1+ THEN
 REPEAT 2DROP OUT-AT @ R> - ;
: ULA-SET ( border -- ) DUP ULA-BYTE ! BORDER ! ;
: SNAP-START ( -- ) \ the machine of the snapshot as after POWER, then the RAM of the snapshot
 SNAP-128 @ IF
  128K POWER 8 0 DO I STAGE-PAGE I BANK-HOST 16384 MOVE LOOP SNAP-7FFD @ PAGING
 ELSE 48K POWER STAGE MEMORY $4000 + 49152 MOVE THEN ;
: AY-SET ( -- ) \ the AY of the snapshot, written at T-state 0 as Fuse does
 SNAP-AY-CHOSEN @ 15 AND DUP AY-CHOSEN ! $FFFD 0 ZX-OUT
 15 0 DO SNAP-AY I + C@ I 0 ZX-AY! LOOP
 16 0 DO SNAP-AY I + C@ I 15 < IF I CELLS ZX-MASKS + @ AND THEN AY-REGS I + C! LOOP ;

\ .sna: 27 bytes of registers, then the RAM. The 48K: 49152 bytes; the PC is popped from the stack. The 128K
\ (131103 or 147487 bytes): pages 5, 2 and the one at $C000, then the PC, the byte of $7FFD and one of TR-DOS,
\ then the other pages in order (5 of them; libspectrum reads past a sixth that the longer file has). When page
\ 5 or 2 is at $C000, the copy there must be the same. Fuse starts it at T-state 0.
: SNA-128-READ ( -- ) { | page at }
 IMAGE @ 27 + 5 STAGE-PAGE 16384 MOVE IMAGE @ 16411 + 2 STAGE-PAGE 16384 MOVE
 49180 IB@ DROP 49181 IB@ SNAP-7FFD ! SNAP-7FFD @ 7 AND TO page
 page 5 = page 2 = OR IF IMAGE @ 32795 + 16384 page STAGE-PAGE 16384 COMPARE BROKEN
 ELSE IMAGE @ 32795 + page STAGE-PAGE 16384 MOVE THEN
 49183 TO at 8 0 DO I 2 = I 5 = OR I page = OR 0= IF
  at 16384 + IMAGE# @ > BROKEN IMAGE @ at + I STAGE-PAGE 16384 MOVE 16384 +TO at THEN LOOP ;
: SNA-READ ( -- )
 IMAGE# @ DUP 131103 = SWAP 147487 = OR DUP SNAP-128 ! IF SNA-128-READ ELSE
  IMAGE# @ 49179 <> BROKEN 23 IW@ DUP $4000 < SWAP $FFFF = OR BROKEN
  IMAGE @ 27 + STAGE 49152 MOVE THEN
 SNAP-START
 0 IB@ R.I ! 1 IW@ R.HL' ! 3 IW@ R.DE' ! 5 IW@ R.BC' ! 7 IW@ R.AF' ! 9 IW@ R.HL ! 11 IW@ R.DE ! 13 IW@ R.BC !
 15 IW@ R.IY ! 17 IW@ R.IX ! 19 IB@ 4 AND 0<> 1 AND DUP IFF1 ! IFF2 ! 20 IB@ R-REG! 21 IW@ AF!
 SNAP-128 @ IF 49179 IW@ R.PC ! 23 IW@ R.SP ! ELSE
  23 IW@ DUP MEMORY + C@ OVER 1+ MEMORY + C@ 8 LSHIFT OR R.PC ! 2 + 65535 AND R.SP ! THEN
 25 IB@ 3 AND R.IM ! 26 IB@ 7 AND ULA-SET STOP-UPDATE ;

\ .z80: 30 bytes of registers. Version 1 (PC not 0): the RAM, packed when bit 5 of byte 12 is set, ending
\ in 00 ED ED 00. Versions 2 and 3: a second header of 23, 54 or 55 bytes, then pages of 16 KiB, each with
\ its length (65535: not packed) and number: 8 at $4000, 4 at $8000, 5 at $C000.
: V1-READ ( -- )
 12 IB@ DUP 255 = IF DROP 1 THEN 32 AND IF
  30 BEGIN DUP 3 + IB@ 0= OVER 2 + IB@ $ED = AND OVER 1+ IB@ $ED = AND OVER IB@ 0= AND 0= WHILE 1+ REPEAT
  30 - 30 SWAP STAGE 49152 UNPACK 49152 <> BROKEN
 ELSE IMAGE# @ 30 - 49152 < BROKEN IMAGE @ 30 + STAGE 49152 MOVE THEN ;
: PAGE-AT ( page -- dest|0 ) \ the 48K: 8, 4 and 5 at $4000, $8000 and $C000; the 128K: 3-10 are pages 0-7
 SNAP-128 @ IF DUP 3 11 WITHIN IF 3 - STAGE-PAGE ELSE DROP 0 THEN EXIT THEN
 CASE 8 OF STAGE ENDOF 4 OF STAGE 16384 + ENDOF 5 OF STAGE 32768 + ENDOF 0 SWAP ENDCASE ;
: COUNTED? ( page -- flag ) \ a page that libspectrum keeps, so that it must not come twice
 DUP 11 = IF DROP FALSE EXIT THEN SNAP-128 @ IF 3 ELSE 4 THEN < 0= ;
: PAGES-READ ( offset -- ) \ the 48K: pages 8, 4 and 5 must all be there; the 128K: 3-10
 DUP 1- IB@ DROP 0 { seen } \ the header must be all there
 BEGIN DUP IMAGE# @ < IF DUP IW@ OVER 2 + IB@ OR ELSE FALSE THEN WHILE \ length and page 0: .slt data, left
  DUP IW@ OVER 2 + IB@ ( offset len page )
  DUP 1 19 WITHIN 0= BROKEN
  DUP COUNTED? IF 1 OVER LSHIFT seen OVER AND BROKEN seen OR TO seen THEN
  PAGE-AT ?DUP 0= IF SPARE THEN ( offset len dest ) \ other pages are read and left
  OVER 65535 = IF NIP OVER 3 + IMAGE# @ OVER - 16384 < BROKEN IMAGE @ + SWAP 16384 MOVE 16387 +
  ELSE >R 2DUP SWAP 3 + SWAP R> 16384 UNPACK 16384 <> BROKEN + 3 + THEN
 REPEAT DROP
 SNAP-128 @ IF seen $7F8 ELSE seen $130 THEN TUCK AND <> BROKEN ;
: MGT-OK ( -- ) \ version 3 with an M.G.T.: byte 83 is DISCiPLE (0, 1) or +D (16)
 83 IB@ DUP 2 < SWAP 16 = OR 0= BROKEN ;
: MACHINE? ( version -- 128? ) \ the 48K, with or without Interface 1, SamRam or (version 3) M.G.T., and the 16K
 \ of Spectaculator's files; the 128K, with or without Interface 1 or (version 3) M.G.T., and the +2
 34 IB@ DUP 12 = IF 2DROP TRUE EXIT THEN
 SWAP 3 = IF DUP 3 = OVER 6 = OR IF MGT-OK THEN DUP 4 < IF DROP FALSE EXIT THEN 7 <
 ELSE DUP 3 < IF DROP FALSE EXIT THEN 5 < THEN 0= BROKEN TRUE ;
: T-STATE ( -- t ) \ version 3: from the counter of 4 quarters of the picture, as libspectrum
 SNAP-128 @ IF 17727 ELSE 17472 THEN { quarter }
 57 IB@ 1+ 3 AND 1+ quarter * 55 IW@ 1+ - DUP 0 quarter 4 * WITHIN 0= IF DROP 0 THEN ;
: Z80-READ ( -- )
 IMAGE# @ 30 < BROKEN 0 ( t ) FALSE SNAP-128 !
 6 IW@ IF V1-READ 6 IW@ ELSE
  30 IW@ CASE 23 OF 2 ENDOF 54 OF 3 ENDOF 55 OF 3 ENDOF TRUE BROKEN ENDCASE
  DUP MACHINE? SNAP-128 ! 3 = IF DROP T-STATE THEN 32 30 IW@ + PAGES-READ 32 IW@
  SNAP-128 @ IF 35 IB@ SNAP-7FFD ! 38 IB@ SNAP-AY-CHOSEN ! 16 0 DO 39 I + IB@ SNAP-AY I + C! LOOP THEN THEN ( t pc )
 SNAP-START SNAP-128 @ IF AY-SET THEN R.PC ! CYCLES !
 0 IB@ R.A ! 1 IB@ R.F ! 2 IW@ R.BC ! 4 IW@ R.HL ! 8 IW@ R.SP ! 10 IB@ R.I !
 11 IB@ 127 AND 12 IB@ DUP 255 = IF DROP 1 THEN 1 AND 7 LSHIFT OR R-REG!
 13 IW@ R.DE ! 15 IW@ R.BC' ! 17 IW@ R.DE' ! 19 IW@ R.HL' ! 21 IB@ 8 LSHIFT 22 IB@ OR R.AF' ! 23 IW@ R.IY ! 25 IW@ R.IX !
 27 IB@ 0<> 1 AND IFF1 ! 28 IB@ 0<> 1 AND IFF2 ! 29 IB@ 3 AND R.IM !
 12 IB@ DUP 255 = IF DROP 1 THEN 1 RSHIFT 7 AND ULA-SET STOP-UPDATE ;
: SNAP-BYTES ( addr len xt -- ) \ run xt on the snapshot in memory
 >R IMAGE# ! IMAGE ! R> CATCH 0 IMAGE ! 0 IMAGE# ! THROW ;
VARIABLE HELD \ memory to free
: SNAP-FREE ( addr len xt -- ) \ SNAP-BYTES, then the memory from ALLOCATE is freed
 2 PICK HELD ! ['] SNAP-BYTES CATCH DUP IF >R 2DROP DROP R> THEN HELD @ FREE DROP THROW ;
: SNAPSHOT ( c-addr u xt -- ) \ read the file and run xt on it
 >R FILE-IN R> SNAP-FREE ;
: SNA-LOAD ( c-addr u -- ) ['] SNA-READ SNAPSHOT ;
: Z80-LOAD ( c-addr u -- ) ['] Z80-READ SNAPSHOT ;

\ ---- Tapes: the data blocks of a .tap (each with its length), or the standard speed blocks (ID $10) of a .tzx.
\ The other blocks of a .tzx that only carry text or pauses are skipped; any other block gives error -4594,
\ as do a tape cut short and a .tzx of another major version.
VARIABLE TAPE VARIABLE TAPE#   \ the file
1024 CONSTANT MOST-BLOCKS
CREATE BLOCKS MOST-BLOCKS 2* CELLS ALLOT \ address and length of each block in TAPE
VARIABLE BLOCKS# VARIABLE BLOCK# \ the number of blocks, and the next one
: UNREADABLE ( flag -- ) IF -4594 THROW THEN ;
: T@ ( offset -- byte ) DUP TAPE# @ < 0= UNREADABLE TAPE @ + C@ ;
: TW@ ( offset -- n ) DUP T@ SWAP 1+ T@ 8 LSHIFT OR ;
: T3@ ( offset -- n ) DUP TW@ SWAP 2 + T@ 16 LSHIFT OR ;
: T4@ ( offset -- n ) DUP TW@ SWAP 2 + TW@ 16 LSHIFT OR ;
: BLOCK+ ( offset len -- ) \ a block at offset
 2DUP + TAPE# @ > UNREADABLE BLOCKS# @ MOST-BLOCKS < 0= UNREADABLE
 SWAP TAPE @ + SWAP BLOCKS# @ 2* CELLS BLOCKS + 2! 1 BLOCKS# +! ;
: TAP-BLOCKS ( -- ) 0 BEGIN DUP TAPE# @ < WHILE DUP TW@ >R 2 + DUP R@ BLOCK+ R> + REPEAT DROP ;
: TZX-SKIP ( offset id -- offset' ) \ past the block whose ID was at offset - 1
 CASE
  $10 OF DUP 2 + TW@ 2DUP + 4 + >R SWAP 4 + SWAP BLOCK+ R> ENDOF
  $20 OF 2 + ENDOF  $21 OF DUP T@ + 1+ ENDOF  $22 OF ENDOF  $2A OF 4 + ENDOF  $2B OF 5 + ENDOF
  $30 OF DUP T@ + 1+ ENDOF  $31 OF DUP 1+ T@ + 2 + ENDOF  $32 OF DUP TW@ + 2 + ENDOF
  $33 OF DUP T@ 3 * + 1+ ENDOF  $35 OF DUP 16 + T4@ + 20 + ENDOF  $5A OF 9 + ENDOF
  TRUE UNREADABLE ENDCASE ;
: TZX? ( -- flag ) TAPE# @ 10 < IF FALSE EXIT THEN TAPE @ 8 S\" ZXTape!\x1A" COMPARE 0= ;
: TZX-BLOCKS ( -- ) 8 T@ 1 <> UNREADABLE 10 BEGIN DUP TAPE# @ < WHILE DUP T@ SWAP 1+ SWAP TZX-SKIP REPEAT TAPE# @ <> UNREADABLE ;
: TAPE-EJECT ( -- ) TAPE @ ?DUP IF FREE DROP THEN 0 TAPE ! 0 TAPE# ! 0 BLOCKS# ! 0 BLOCK# ! ;
: TAPE-TAKE ( addr len -- ) \ a tape in memory from ALLOCATE, which is freed with the tape; .tzx by its signature
 TAPE-EJECT TAPE# ! TAPE ! TZX? IF ['] TZX-BLOCKS ELSE ['] TAP-BLOCKS THEN CATCH ?DUP IF TAPE-EJECT THROW THEN ;
: TAPE-INSERT ( c-addr u -- ) \ a .tzx by its signature, otherwise a .tap
 TAPE-EJECT FILE-IN TAPE-TAKE ;
: TAPE-REWIND ( -- ) 0 BLOCK# ! ;

\ ---- LD-BYTES ($0556). It reaches RET NZ at $056B with the flag byte in A', load (carry of F' set) or verify,
\ the length in DE and the address in IX. The next block is loaded or verified there, and the CPU goes on at the
\ RET at $05E2, as in Fuse. On the 128K only while ROM 1 (48 BASIC) is there. The registers are left as the ROM leaves them after reading the block from a tape
\ (tests/tape.fs compares the two), but C, whose bits follow the level of the signal: 1 at each byte, as Fuse.
\ Not as the ROM: with DE of $FF00 or more, the ROM takes the flag byte as data. TRAPS off: the ROM reads EAR.
VARIABLE TRAPS TRUE TRAPS !
1 CONSTANT EDGE-C
: B-REG! ( byte -- ) R.BC 1+ C! ;  : C-REG! ( byte -- ) R.BC C! ;  : H-REG! ( byte -- ) R.HL 1+ C! ;  : L-REG! ( byte -- ) R.HL C! ;
: OR-AF ( byte -- af ) \ A and F after OR or XOR gave this byte
 DUP 8 LSHIFT SWAP SZP OR ;
: TIMED-OUT ( -- ) \ no edge where the ROM waited for the next bit
 0 R.A ! $50 R.F ! 0 B-REG! 1 L-REG! ;
: LOAD-BLOCK ( addr len -- )
 SCREEN-NOW { data length } EDGE-C C-REG!
 length 0= IF TIMED-OUT 0 H-REG! EXIT THEN
 R.AF' @ 1 AND { load } R.AF' @ 8 RSHIFT { flag } R.DE @ { count }
 data C@ { parity } parity L-REG! parity H-REG! $B0 B-REG!
 count 0= IF parity R.A ! 1 CP-A EXIT THEN \ the ROM takes the flag byte as the parity
 parity flag <> IF flag parity XOR OR-AF AF! EDGE-C 2* load OR C-REG! count 8 RSHIFT count OR 255 AND OR-AF R.AF' ! EXIT THEN
 EDGE-C 8 LSHIFT $44 OR load OR R.AF' !
 length 1- count MIN { read }
 read 0 ?DO
  data I + 1+ C@ DUP parity XOR TO parity R.IX @ I + 65535 AND ( byte address )
  load IF DUP $4000 < IF 2DROP ELSE VIEW C! THEN
  ELSE VIEW C@ OVER XOR ?DUP IF \ verify failed: A is the difference; AF' from DE before this byte
    OR-AF AF! L-REG! parity H-REG! count I - DUP R.DE ! DUP 8 RSHIFT OR 255 AND OR-AF R.AF' !
    R.IX @ I + 65535 AND R.IX ! UNLOOP EXIT THEN
   DROP $0044 R.AF' ! THEN
 LOOP
 count read - R.DE ! R.IX @ read + 65535 AND R.IX !
 read 1+ length < IF data read + 1+ C@ DUP L-REG! parity XOR DUP TO parity R.A ! 1 CP-A ELSE TIMED-OUT THEN
 parity H-REG! ;
: BLOCK-NEXT ( -- addr len ) BLOCK# @ 2* CELLS BLOCKS + 2@ 1 BLOCK# +! ;
MAIN-OPS $C0 CELLS + @ CONSTANT RET-NZ
: TAPE-TRAP ( -- ) \ RET NZ
 R.PC @ $056C = IF TRAPS @ BLOCK# @ BLOCKS# @ < AND IS-128K @ 0= ROM# @ 1 = OR AND IF 1 IR-IDLE BLOCK-NEXT LOAD-BLOCK $05E2 R.PC ! EXIT THEN THEN
 RET-NZ EXECUTE ;
' TAPE-TRAP MAIN-OPS $C0 CELLS + !

\ ---- Any of the four by its extension; a tape goes in after POWER, and LOAD "" must still be typed
0 CONSTANT OTHER-FILE 1 CONSTANT SNA-FILE 2 CONSTANT Z80-FILE 3 CONSTANT TAPE-FILE
: KIND ( c-addr u -- kind ) \ by the extension, in capitals or not
 EXTENSION 2DUP S" .sna" COMPARE 0= IF 2DROP SNA-FILE EXIT THEN
 2DUP S" .z80" COMPARE 0= IF 2DROP Z80-FILE EXIT THEN
 2DUP S" .tap" COMPARE 0= >R S" .tzx" COMPARE 0= R> OR IF TAPE-FILE ELSE OTHER-FILE THEN ;
: LOAD-BYTES ( addr len kind -- ) \ memory from ALLOCATE: kept by a tape, freed after a snapshot
 CASE
  SNA-FILE OF ['] SNA-READ SNAP-FREE ENDOF
  Z80-FILE OF ['] Z80-READ SNAP-FREE ENDOF
  TAPE-FILE OF ['] POWER CATCH ?DUP IF >R DROP FREE DROP R> THROW THEN TAPE-TAKE ENDOF
  2DROP FREE DROP -4595 THROW ENDCASE ;
: LOAD-FILE ( c-addr u -- )
 2DUP KIND CASE
  SNA-FILE OF SNA-LOAD ENDOF  Z80-FILE OF Z80-LOAD ENDOF  TAPE-FILE OF POWER TAPE-INSERT ENDOF
  -4595 THROW ENDCASE ;

PREVIOUS PREVIOUS DEFINITIONS BASE !
