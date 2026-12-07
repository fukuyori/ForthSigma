\ Run from repository root. No graphics/audio initialization.
INCLUDE emu/arduboy/arduboy.fs
DECIMAL ALSO ARDUBOY DEFINITIONS
VARIABLE AB@TEST-PASSED VARIABLE AB@TEST-FAILED
VARIABLE AB@TEST-NAME VARIABLE AB@TEST-NAME-N
: AB@TEST-EQ { actual expected -- }
 actual expected = IF 1 AB@TEST-PASSED +! ELSE
 ." FAIL " AB@TEST-NAME @ AB@TEST-NAME-N @ TYPE
 ." expected=" expected . ." actual=" actual . CR -4399 THROW THEN ;
: AB@TEST-GROUP { xt a n -- }
 a AB@TEST-NAME ! n AB@TEST-NAME-N !
 xt CATCH ?DUP IF 1 AB@TEST-FAILED +! ." group error=" . a n TYPE CR
 ELSE ." PASS " a n TYPE CR THEN ;
: AB@TEST-WORD! ( word wordaddress -- )
 2 * AB@STATE-FLASH + >R DUP 255 AND R@ C! 8 RSHIFT R> 1+ C! ;
: AB@TEST-OP ( word -- cost )
 0 AB@STATE-PC ! 0 AB@STATE-STOP ! 0 AB@STATE-DELAY ! 0 AB@STATE-SLEEP !
 AB@STATE-MASKS 20 CELLS ERASE AB@PENDING-REBUILD
 0 AB@CPU-CACHE ! 0 AB@TEST-WORD! AB-STEP ;
: AB@TEST-NEW AB-RESET AB@STATE-FLASH 32768 255 FILL AB@CPU-INVALIDATE ;
: AB@TEST-RR ( base d r -- word )
 DUP 15 AND SWAP 16 AND 5 LSHIFT OR SWAP 4 LSHIFT OR OR ;
: AB@TEST-IMM ( base d k -- word )
 DUP 15 AND SWAP 240 AND 4 LSHIFT OR SWAP 16 - 4 LSHIFT OR OR ;
: AB@TEST-SREG! AB@STATE-SREG! ;
: AB@TEST-ERROR ( xt expected -- ) >R CATCH R> AB@TEST-EQ ;
\ Earlier unit suites replace time hooks; disable unrelated output adapters.
' AB@STATE-NOTHING AB@BUS-OUTPUT-XT !
' AB@STATE-NOTHING AB@IRQ-OUTPUT-XT !
INCLUDE emu/arduboy/tests/test-trace.fs
INCLUDE emu/arduboy/tests/test-cpu.fs
INCLUDE emu/arduboy/tests/test-flag-equivalence.fs
INCLUDE emu/arduboy/tests/test-loader.fs
INCLUDE emu/arduboy/tests/test-peripherals.fs
INCLUDE emu/arduboy/tests/test-timer-oracle.fs
INCLUDE emu/arduboy/tests/test-timer-deadlines.fs
INCLUDE emu/arduboy/tests/test-devices.fs
INCLUDE emu/arduboy/tests/test-snapshot.fs
INCLUDE emu/arduboy/tests/test-usb.fs
INCLUDE emu/arduboy/tests/test-gpio-cache.fs
INCLUDE emu/arduboy/tests/test-pending.fs
INCLUDE emu/arduboy/tests/test-lazy-sync.fs
INCLUDE emu/arduboy/tests/test-access-cost.fs
INCLUDE emu/arduboy/tests/test-save.fs
DEPTH 0 AB@TEST-EQ
." passed " AB@TEST-PASSED @ . ." failed " AB@TEST-FAILED @ . ." skipped 0" CR
:NONAME AB@TEST-FAILED @ IF QUIT THEN ; EXECUTE
BYE
