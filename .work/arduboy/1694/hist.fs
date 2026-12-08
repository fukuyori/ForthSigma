\ 1694: how often each word address runs, 5.5 virtual seconds without buttons. One line per executed address: pc count.
INCLUDE emu/arduboy/arduboy.fs DECIMAL ALSO ARDUBOY
CREATE HITS 16384 CELLS ALLOT HITS 16384 CELLS ERASE
: ALL BEGIN AB-CYCLES@ 88000000 < WHILE AB@STATE-SLEEP @ 0= IF 1 AB@STATE-PC @ CELLS HITS + +! THEN 1 AB-RUN-CYCLES DROP REPEAT ;
: GO AB-LOAD ALL 16384 0 DO I CELLS HITS + @ ?DUP IF ." H " I . . CR THEN LOOP ;
