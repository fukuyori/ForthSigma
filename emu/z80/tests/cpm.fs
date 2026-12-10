\ Runs a CP/M program that prints through BDOS functions 2 and 9 only, such as zexdoc and zexall
\ (not part of this repository). sigma emu/z80/tests/cpm.fs -e "S\" zexdoc.com\" CPM-RUN BYE"
INCLUDE emu/z80/z80.fs
ALSO Z80 DEFINITIONS DECIMAL
\ BDOS at 5 is OUT (255),A then RET; the port word does what register C asks. 0 is HALT: the program ended.
: BDOS ( byte port -- )
 2DROP R.BC C@ CASE 2 OF R.DE C@ EMIT ENDOF
  9 OF R.DE @ BEGIN DUP RAM + C@ DUP [CHAR] $ <> WHILE EMIT 1+ 65535 AND REPEAT 2DROP ENDOF ENDCASE ;
: CPM-RUN ( c-addr u -- )
 BUS-RESET PORTS-RESET RAM 65536 ERASE R/O BIN OPEN-FILE THROW >R RAM 256 + 65280 R@ READ-FILE THROW DROP R> CLOSE-FILE THROW
 $76 0 RAM + C! $D3 5 RAM + C! $FF 6 RAM + C! $C9 7 RAM + C! ['] BDOS PORT-OUT-XT !
 POWER-ON 256 R.PC ! $F000 R.SP ! 0 R.SP @ RAM + W!
 UTIME BEGIN CYCLES @ 100000000 + RUN HALTED @ UNTIL UTIME 2SWAP D- D>S
 CR ." T-states " CYCLES @ . ." seconds " 1000000 / . CR ;
