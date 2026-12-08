\ Replays the register accesses that compare_ppu.py writes, and saves what was read and the pictures.
INCLUDE emu/nes/ppu.fs
ALSO NES-PPU DEFINITIONS DECIMAL
VARIABLE OUT
: OUT-OPEN ( c-addr u -- ) W/O BIN CREATE-FILE THROW OUT ! ;
CREATE PLAIN 61440 ALLOT
: SAVE-PICTURE ( -- ) 61440 0 DO PICTURE I + C@ COLORS + C@ PLAIN I + C! LOOP PLAIN 61440 OUT @ WRITE-FILE THROW ;
' SAVE-PICTURE FRAME-XT !
: LOAD-BYTES ( to count c-addr u -- ) R/O BIN OPEN-FILE THROW >R TUCK R@ READ-FILE THROW <> IF -4699 THROW THEN R> CLOSE-FILE THROW ;
: MIRROR! ( a b c d -- ) 4 0 DO MIRROR 3 I - CELLS + ! LOOP ;
: W ( time register byte -- ) ROT PPU-RUN SWAP REGISTER! ;
: R ( time register -- ) SWAP PPU-RUN REGISTER@ . ;
: SHOW-STATE ( time -- ) PPU-RUN CR P.V @ . P.T @ . P.X @ . P.W @ . P.STATUS @ . LINE @ . DOT @ . NOW @ . NMI-TIME @ . DEPTH . CR ;
: OUT-CLOSE ( -- ) OUT @ CLOSE-FILE THROW ;
