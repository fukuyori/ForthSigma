\ Farkle (H206): values at the points of the drawing loop, from cycle 12200000.
INCLUDE emu/arduboy/arduboy.fs DECIMAL ALSO ARDUBOY
CREATE SEQ 4 C, 8 C, 1 C, 2 C, 16 C, 32 C, 8 C, 4 C, 5 C, 24 C,
: BUT ( i -- ) DUP 2 MOD 0= IF 2 / 10 MOD SEQ + C@ ELSE DROP 0 THEN AB-BUTTONS! ;
: R AB@STATE-DATA + C@ ; : RR DUP R SWAP 1+ R 8 LSHIFT OR ;
: SHOW ( pc -- ) HEX ." PC " U. ." r24 " 24 RR U. ." r22 " 22 RR U. ." r20 " 20 RR U. ." r18 " 18 RR U. ." r30 " 30 RR U.
 ." r26 " 26 RR U. ." r9 " 9 R U. ." r14 " 14 R U. ." r15 " 15 R U. ." r7 " 7 R U. ." Y5 " 28 RR 5 + 2815 MIN R U. ." Y6 " 28 RR 6 + 2815 MIN R U. ." cyc " DECIMAL AB-CYCLES@ U. CR ;
: LOOK AB@STATE-PC @ DUP $231C = SWAP $234A = OR IF AB@STATE-PC @ SHOW ." X,Z: " HEX 26 RR U. 30 RR U. ." regs " 32 0 DO I R U. LOOP ." stk " 93 RR 1+ 34 0 DO DUP I + 2815 MIN R U. LOOP DROP DECIMAL CR THEN ;
: ALL 80 0 DO I BUT AB-CYCLES@ 2000000 + BEGIN AB-CYCLES@ OVER < WHILE
  AB-CYCLES@ 12200000 < IF DUP 12200000 MIN AB-CYCLES@ - AB-RUN-CYCLES DROP ELSE LOOK 1 AB-RUN-CYCLES DROP THEN REPEAT DROP LOOP ;
: GO AB-LOAD ['] ALL CATCH ." END " . CR ;
S" .work/arduboy/1487/roms1670/H206.hex" GO BYE
