INCLUDE emu/arduboy/arduboy.fs DECIMAL ALSO ARDUBOY
CREATE SEQ 4 C, 8 C, 1 C, 2 C, 16 C, 32 C, 8 C, 4 C, 5 C, 24 C,
: STEPS 80 0 DO I DUP 2 MOD 0= IF 2 / 10 MOD SEQ + C@ ELSE DROP 0 THEN AB-BUTTONS! 2000000 AB-RUN-CYCLES DROP LOOP ;
: R AB@STATE-DATA + C@ ;
: GO AB-LOAD ['] STEPS CATCH . ." r7=" 7 R . ." r9=" 9 R . ." r18=" 18 R . ." r19=" 19 R . ." X=" 27 R 256 * 26 R + . ." Y=" 29 R 256 * 28 R + DUP . HEX U. DECIMAL ." r22:23=" 23 R 256 * 22 R + . ." buf=" $379 R 256 * $378 R + . CR ;
S" .work/arduboy/1487/roms1670/H300.hex" GO BYE
