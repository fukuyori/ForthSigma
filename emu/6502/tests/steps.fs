\ Runs the single instructions that compare.py writes and prints the registers after each one.
INCLUDE emu/6502/6502.fs
ALSO M6502 DEFINITIONS DECIMAL
: FILL-RAM ( -- ) 1 65536 0 DO 1103515245 * 12345 + 2147483647 AND DUP 16 RSHIFT RAM I + C! LOOP DROP ;
: CODE! ( byte offset pc -- ) + 65535 AND RAM + C! ;
\ One instruction: its three bytes, then the registers before it
: T ( b0 b1 b2 pc a x y s p -- )
 P! R.S ! R.Y ! R.X ! R.A ! DUP R.PC ! >R 2 R@ CODE! 1 R@ CODE! 0 R> CODE!
 0 CYCLES ! ['] RUN 1 SWAP CATCH ?DUP IF ." error " . DROP THEN
 PC@ . R.A @ . R.X @ . R.Y @ . R.S @ . P@ . CYCLES @ . DEPTH . CR ;
: SAVE-RAM ( c-addr u -- ) W/O BIN CREATE-FILE THROW >R RAM 65536 R@ WRITE-FILE THROW R> CLOSE-FILE THROW ;
FILL-RAM
