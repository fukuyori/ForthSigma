\ For compare_apu.py: register accesses at given cycles; prints what is read and all samples.
INCLUDE emu/6502/6502.fs
INCLUDE emu/nes/apu.fs
ALSO M6502 ALSO NES-APU DEFINITIONS DECIMAL
: MEMORY ( -- ) 65536 0 DO I 37 * I 8 RSHIFT XOR 255 AND RAM I + C! LOOP ; \ the same in compare_apu.py
: W ( byte register cycle -- ) DUP CYCLES ! APU-WRITE ;
: R ( cycle -- ) DUP CYCLES ! APU-STATUS ." r " . CR ;
: E ( cycle -- ) \ the end of a part
 DUP CYCLES ! DUP APU-RUN LINE-UPDATE SOUND-END ." s " DUP . DUP 0 ?DO PULSE-SUM I CELLS + @ . OTHER-SUM I CELLS + @ . LOOP CR SOUND-NEXT
 ." x " DMC-WAIT @ . LINE-PLANNED @ DUP A.NOW @ > IF DROP NEVER THEN . DMC-PLAN . CR 0 DMC-WAIT ! ;
BUS-RESET MEMORY POWER-ON APU-POWER
