\ NES with the CPU of emu/6502 and the picture of ppu.fs. Cartridges without bank switching (NROM, mapper 0) only; no sound.
\ play.fs shows it in a window.
\ INCLUDE emu/nes/nes.fs loads the words into the vocabulary NES.
INCLUDE emu/6502/6502.fs
INCLUDE emu/nes/ppu.fs
BASE @ DECIMAL
VOCABULARY NES
ALSO NES-PPU ALSO M6502 ALSO NES DEFINITIONS

\ ---- Time. A CPU cycle is three dots. An access in cycle c is at dot time 3c, after all dots before that.
: CYCLE>TIME ( cycle -- time ) 3 * ;
: TIME>CYCLE ( time -- cycle ) 2 + 3 / ; \ the first cycle that sees an NMI of this dot: the CPU looks one dot after its access
VARIABLE VBLANK-TIME \ dot 1 of line 241 in this picture, or in the last one as long as the length of this one is open
VARIABLE NMI-PLANNED \ the cycle given to the CPU, or NEVER

\ The CPU must know an NMI in advance. This is called after everything that can change it.
: NMI-PLAN ( -- )
 NOW @ VBLANK-TIME @ > 0= IF P.CTRL @ 128 AND 0<> NO-VBLANK @ 0= AND VBLANK-TIME @ ELSE NMI-TIME @ DUP VBLANK-TIME @ < 0= SWAP THEN \ not the one of an earlier picture
 SWAP IF TIME>CYCLE ELSE DROP NEVER THEN
 DUP NMI-PLANNED @ = IF DROP EXIT THEN
 DUP NEVER = IF NMI-PLANNED @ NMI-CANCEL ELSE DUP NMI-SET THEN NMI-PLANNED ! ;

\ ---- Controllers: bit 0 A, B, Select, Start, Up, Down, Left, bit 7 Right
CREATE BUTTONS 2 CELLS ALLOT CREATE PAD-BITS 2 CELLS ALLOT VARIABLE PAD-STROBE
: PADS-LOAD ( -- ) BUTTONS 2@ PAD-BITS 2! ;
: PAD@ ( n -- 0|1 )
 PAD-STROBE @ IF PADS-LOAD THEN CELLS PAD-BITS + DUP @ DUP 1 AND SWAP 1 RSHIFT 128 OR ROT ! ; \ ones after the eight buttons
: PAD-STROBE! ( byte -- ) 1 AND PAD-STROBE @ OVER PAD-STROBE ! OR IF PADS-LOAD THEN ;

\ ---- Sprite DMA: 256 bytes of a page to $2004, while the CPU waits 513 cycles, 514 after a write in an odd cycle
: DMA-QUIET? ( page -- flag ) \ plain memory, and the picture unit does not use OAM before the end
 8 LSHIFT READ-ENTRY 0<> P.MASK @ 24 AND 0= LINE @ 240 256 WITHIN OR AND ;
: DMA-READ ( address cycle -- byte ) \ registers are read like by the CPU
 IO-CYCLE ! DUP READ-ENTRY ?DUP IF + C@ ELSE IO-READ-XT @ EXECUTE THEN ;
: DMA-ALL ( page first-cycle -- ) \ reads and writes in turn
 IO-CYCLE @ { page first at -- }
 256 0 DO page 8 LSHIFT I + first I 2* + DMA-READ first I 2* + 1+ CYCLE>TIME PPU-RUN DUP P.BUS ! OAM! LOOP at IO-CYCLE ! ;
: SPRITE-DMA ( page -- )
 IO-CYCLE @ CYCLES @ 1- <> IF DROP EXIT THEN \ the first write of an instruction that writes twice
 IO-CYCLE @ CYCLE>TIME PPU-RUN -1 AHEAD-LINE !
 DUP DMA-QUIET? IF 8 LSHIFT DUP READ-ENTRY + 256 0 DO DUP I + C@ OAM! LOOP 255 + C@ P.BUS !
 ELSE IO-CYCLE @ DUP 1 AND + 2 + DMA-ALL THEN
 513 IO-CYCLE @ 1 AND + STALL ;

\ ---- The bus
: NES-READ ( address -- byte )
 DUP $4000 < IF 7 AND IO-CYCLE @ CYCLE>TIME READ-AT NMI-PLAN EXIT THEN
 DUP $4016 = IF DROP 0 PAD@ $40 OR EXIT THEN DUP $4017 = IF DROP 1 PAD@ $40 OR EXIT THEN
 DUP $4015 = IF DROP 0 EXIT THEN 8 RSHIFT ; \ nothing answers: the last byte on the bus, mostly the high byte of the address
: NES-WRITE ( byte address -- )
 DUP $4000 < IF 7 AND IO-CYCLE @ CYCLE>TIME WRITE-AT NMI-PLAN EXIT THEN
 DUP $4014 = IF DROP SPRITE-DMA NMI-PLAN EXIT THEN
 $4016 = IF PAD-STROBE! ELSE DROP THEN ;

\ ---- Cartridge: the iNES file format
CREATE HEADER 16 ALLOT
-4601 CONSTANT NOT-INES -4602 CONSTANT OTHER-MAPPER -4603 CONSTANT SHORT-FILE
: MIRROR-SET ( vertical? -- ) IF 0 1 0 1 ELSE 0 0 1 1 THEN 4 0 DO MIRROR 3 I - CELLS + ! LOOP ;
: HEADER-CHECK ( -- )
 HEADER 4 S" NES" ROT 1- -ROT COMPARE HEADER 3 + C@ 26 <> OR IF NOT-INES THROW THEN
 HEADER 6 + C@ 4 RSHIFT HEADER 7 + C@ 240 AND OR HEADER 6 + C@ 8 AND OR
 HEADER 4 + C@ DUP 1 = SWAP 2 = OR 0= OR HEADER 5 + C@ 1 > OR
 HEADER 7 + C@ 12 AND 8 = HEADER 8 + C@ HEADER 9 + C@ OR 0<> AND OR \ NES 2.0: more bits of the mapper and of the sizes
 IF OTHER-MAPPER THROW THEN ;
: CARTRIDGE! ( c-addr u -- ) \ takes the bytes of an .nes file. After an error the old cartridge is still there
 { a n | prg -- } n 16 < IF SHORT-FILE THROW THEN a HEADER 16 MOVE HEADER-CHECK
 HEADER 4 + C@ 14 LSHIFT a 16 + HEADER 6 + C@ 4 AND IF 512 + THEN TO prg ( size ) \ a trainer is not used
 prg OVER + HEADER 5 + C@ 13 LSHIFT + a n + U> IF SHORT-FILE THROW THEN
 prg RAM $8000 + 2 PICK MOVE HEADER 4 + C@ 1 = IF RAM $8000 + RAM $C000 + $4000 MOVE THEN
 CHR 8192 ERASE HEADER 5 + C@ DUP 0= CHR-RAM? ! IF prg + CHR 8192 MOVE ELSE DROP THEN
 HEADER 6 + C@ 1 AND MIRROR-SET ;
: NES-POWER ( -- )
 BUS-RESET RAM 32768 ERASE 4 0 DO RAM I 8 * 8 MAP-RAM LOOP
 $20 $40 MAP-IO RAM $6000 + $60 $20 MAP-RAM RAM $8000 + $80 $80 MAP-ROM
 ['] NES-READ IO-READ-XT ! ['] NES-WRITE IO-WRITE-XT !
 PPU-RESET VRAM 2048 ERASE PALETTE 32 ERASE PATTERNS-UPDATE VRAM-UPDATE
 0 PAD-STROBE ! 0 0 PAD-BITS 2! POWER-ON 241 341 * 1+ VBLANK-TIME ! NEVER NMI-PLANNED ! NMI-PLAN ;
: NES-RESET ( -- ) \ the reset button, between two pictures: memory and the colors stay
 2 0 DO 0 I CYCLES @ CYCLE>TIME WRITE-AT LOOP 0 P.T ! 0 P.X ! 0 P.W ! 0 P.BUFFER ! 0 PAD-STROBE !
 RESET NEVER NMI-PLANNED ! NMI-PLAN ;
: LOAD-NES ( c-addr u -- ) \ reads an .nes file and switches on
 SLURP-FILE OVER >R ['] CARTRIDGE! CATCH DUP IF NIP NIP THEN R> FREE DROP THROW NES-POWER ;

\ ---- Running. One picture goes from line 242 to line 242.
: CPU-TO ( time -- ) DUP TIME>CYCLE RUN PPU-RUN ;
: LINE-START ( line -- time ) LINE @ - 341 * NOW @ DOT @ - + ; \ of a later line in this picture
: RUN-PICTURE ( -- ) \ PICTURE and COLORS hold it afterwards
 LINE @ 240 > IF 261 LINE-START 340 + CPU-TO THEN
 LINE @ 261 = IF NOW @ 1+ CPU-TO THEN \ the length of this picture is settled
 BEGIN NMI-AT @ CYCLES @ < WHILE CYCLES @ 1+ RUN REPEAT \ the CPU holds one NMI: serve a late one before the next is planned
 241 LINE-START 1+ VBLANK-TIME ! NMI-PLAN
 242 LINE-START CPU-TO ;
PREVIOUS PREVIOUS PREVIOUS DEFINITIONS
BASE !
