CREATE AB@TEST-ROM-SAVED 32768 ALLOT
CREATE AB@TEST-DATA-SAVED 2816 ALLOT
: AB@TEST-HEX-FAIL ( a n -- )
 ['] AB-LOAD CATCH DUP IF >R 2DROP R> THEN -4301 AB@TEST-EQ
 AB@STATE-FLASH 32768 AB@TEST-ROM-SAVED 32768 COMPARE 0 AB@TEST-EQ ;
INCLUDE emu/arduboy/tests/roms/loader-fixtures.fs
: AB@TEST-HEX-BAD
 S" .work/arduboy/tests/sum.hex" AB-LOAD
 AB@STATE-FLASH AB@TEST-ROM-SAVED 32768 MOVE
 AB@TEST-HEX-ALL-BAD
 AB@LOAD-NAME AB@LOAD-NAME-N @ S" .work/arduboy/tests/sum.hex" COMPARE 0 AB@TEST-EQ
;
\ INCLUDED during compilation compiles the generated calls into the group.
' AB@TEST-HEX-BAD S" HEX malformed cases keep entire existing ROM" AB@TEST-GROUP
: AB@TEST-HEX-GOOD
 S" .work/arduboy/tests/lowercase.hex" AB-LOAD
 0 AB@BUS-FLASH@ 239 AB@TEST-EQ 1 AB@BUS-FLASH@ 205 AB@TEST-EQ 2 AB@BUS-FLASH@ 171 AB@TEST-EQ
 S" .work/arduboy/tests/spaces.hex" AB-LOAD
 0 AB@BUS-FLASH@ 255 AB@TEST-EQ 1 AB@BUS-FLASH@ 18 AB@TEST-EQ
 2 AB@BUS-FLASH@ 52 AB@TEST-EQ 3 AB@BUS-FLASH@ 86 AB@TEST-EQ
 S" .work/arduboy/tests/last.hex" AB-LOAD 32767 AB@BUS-FLASH@ 66 AB@TEST-EQ
 S" .work/arduboy/tests/extensions.hex" AB-LOAD
 18 AB@BUS-FLASH@ 170 AB@TEST-EQ 3 AB@BUS-FLASH@ 187 AB@TEST-EQ AB-PC@ 0 AB@TEST-EQ
 \ 1678: without an EOF record the file loads with a warning; the next file has one again.
 S" .work/arduboy/tests/no-eof.hex" AB-LOAD AB@LOAD-EOF @ 0 AB@TEST-EQ
 0 AB@BUS-FLASH@ 18 AB@TEST-EQ 3 AB@BUS-FLASH@ 120 AB@TEST-EQ 4 AB@BUS-FLASH@ 255 AB@TEST-EQ
 S" .work/arduboy/tests/maxrecord.hex" AB-LOAD AB@LOAD-EOF @ TRUE AB@TEST-EQ
 255 0 DO I AB@BUS-FLASH@ I AB@TEST-EQ LOOP
 S" .work/arduboy/tests/maxfile.hex" AB-LOAD 0 AB@BUS-FLASH@ 0 AB@TEST-EQ
 AB-SP@ 2815 AB@TEST-EQ AB-CYCLES@ 0 AB@TEST-EQ
 1024 0 DO I AB-EEPROM@ 255 AB@TEST-EQ LOOP ;
' AB@TEST-HEX-GOOD S" HEX whitespace CRLF odd bytes last byte extensions starts maximums" AB@TEST-GROUP
: AB@TEST-PROGRAM
 S" .work/arduboy/tests/sum.hex" AB-LOAD
 33 0 DO AB-STEP DROP LOOP
 AB-PC@ 7 AB@TEST-EQ AB-CYCLES@ 43 AB@TEST-EQ
 16 AB-REG@ 0 AB@TEST-EQ 17 AB-REG@ 55 AB@TEST-EQ
 768 AB-DATA@ 55 AB@TEST-EQ AB-SP@ 2815 AB@TEST-EQ AB-SREG@ 2 AB@TEST-EQ
 AB@STATE-DATA AB@TEST-DATA-SAVED 2816 MOVE
 AB-RESET 43 AB-RUN-CYCLES 43 AB@TEST-EQ
 AB@STATE-DATA 2816 AB@TEST-DATA-SAVED 2816 COMPARE 0 AB@TEST-EQ AB-PC@ 7 AB@TEST-EQ
 S" .work/arduboy/tests/sum.hex" 43 AB-HEADLESS 43 AB@TEST-EQ
 AB@STATE-DATA 2816 AB@TEST-DATA-SAVED 2816 COMPARE 0 AB@TEST-EQ
 \ Independent complete register/SRAM expectations, including the SP aliases.
 2816 0 DO I CASE 17 OF 55 ENDOF 93 OF 255 ENDOF 94 OF 10 ENDOF
 95 OF 2 ENDOF 209 OF 255 ENDOF 768 OF 55 ENDOF 0 SWAP ENDCASE
 I AB@BUS-RAW@ SWAP AB@TEST-EQ LOOP
 165 3 AB-EEPROM! 90 100 AB-FLASH! AB-RESET
 3 AB-EEPROM@ 165 AB@TEST-EQ 100 AB@BUS-FLASH@ 90 AB@TEST-EQ
 AB@STATE-DIRTY @ 0<> TRUE AB@TEST-EQ ;
' AB@TEST-PROGRAM S" hand assembled sum full data image STEP batch HEADLESS reset retention" AB@TEST-GROUP
\ 1678: exactly one warning line without an EOF record, none with one, none for a failed load.
: AB@TEST-LOAD-QUIET ( a n -- code ) ['] AB-LOAD CATCH DUP IF NIP NIP THEN ;
: AB@TEST-LOAD-OUTPUT ( a n -- code addr u ) ['] AB@TEST-LOAD-QUIET >STRING-EXECUTE ;
: AB@TEST-HEX-WARNING { | out n -- }
 S" .work/arduboy/tests/no-eof.hex" AB@TEST-LOAD-OUTPUT TO n TO out 0 AB@TEST-EQ
 S\" ARDUBOY warning phase=loader file=\".work/arduboy/tests/no-eof.hex\": no EOF record, the file may be cut off"
 DUP n SWAP - 1 3 WITHIN TRUE AB@TEST-EQ \ only the line end follows
 out OVER COMPARE 0 AB@TEST-EQ out FREE THROW
 S" .work/arduboy/tests/sum.hex" AB@TEST-LOAD-OUTPUT TO n TO out 0 AB@TEST-EQ n 0 AB@TEST-EQ out IF out FREE THROW THEN
 S" .work/arduboy/tests/bad-no-eof-cut.hex" AB@TEST-LOAD-OUTPUT TO n TO out -4301 AB@TEST-EQ
 out n S" ARDUBOY error" SEARCH NIP NIP TRUE AB@TEST-EQ out n S" warning" SEARCH NIP NIP 0 AB@TEST-EQ out FREE THROW ;
' AB@TEST-HEX-WARNING S" 1678 HEX without an EOF record warns once" AB@TEST-GROUP
