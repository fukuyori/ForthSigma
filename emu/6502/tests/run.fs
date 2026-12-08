\ Run from the repository root: sigma emu/6502/tests/run.fs   Exit code 1 when a check fails.
INCLUDE emu/6502/bench/mix.fs
ALSO M6502 DEFINITIONS DECIMAL
VARIABLE CHECKS VARIABLE FAILURES
: CHECK ( actual expected c-addr u -- )
 2SWAP 2DUP = IF 2DROP 2DROP ELSE 2SWAP ." FAIL " TYPE ."  expected " . ." actual " . CR 1 FAILURES +! THEN 1 CHECKS +! ;

\ State after two seconds of the guest program, computed by a separate model in Python.
: TEST-MIX ( -- )
 MIX-INIT 3579546 RUN
 R.A @ 24 S" mix A" CHECK R.X @ 227 S" mix X" CHECK R.Y @ 2 S" mix Y" CHECK R.S @ 253 S" mix S" CHECK
 PC@ 32789 S" mix PC" CHECK F.C @ 0 S" mix C" CHECK F.V @ 0 S" mix V" CHECK F.NZ @ 227 S" mix NZ" CHECK
 CYCLES @ 3579547 S" mix cycles" CHECK MIX-SUM 50622834 S" mix RAM" CHECK ;

: FRESH ( pc -- ) BUS-RESET RAM 65536 ERASE R.PC ! 0 R.A ! 0 R.X ! 0 R.Y ! 253 R.S ! 0 F.C ! 0 F.V ! 0 F.NZ ! 0 CYCLES ! ;
: POKE ( byte address -- ) RAM + C! ;
: STEP ( -- ) CYCLES @ 1+ RUN ;
: STEP-ERROR ( -- n ) ['] STEP CATCH ;

: TEST-STOP ( -- ) \ an opcode without a definition
 $1234 FRESH $02 $1234 POKE
 STEP-ERROR BAD-OPCODE S" stop error" CHECK PC@ $1234 S" stop PC" CHECK CYCLES @ 0 S" stop cycles" CHECK
 0 FRESH $02 0 POKE STEP-ERROR BAD-OPCODE S" stop error at 0" CHECK PC@ 0 S" stop PC at 0" CHECK ;

: TEST-WRAP ( -- ) \ an instruction and a branch over the end of memory
 $FFFF FRESH $A9 $FFFF POKE $5A 0 POKE STEP R.A @ $5A S" wrap operand" CHECK PC@ 1 S" wrap PC" CHECK
 $FFFC FRESH $F0 $FFFC POKE $10 $FFFD POKE STEP PC@ $E S" branch forward PC" CHECK CYCLES @ 4 S" branch forward cycles" CHECK
 $0000 FRESH $F0 0 POKE $F0 1 POKE STEP PC@ $FFF2 S" branch back PC" CHECK CYCLES @ 4 S" branch back cycles" CHECK
 $A9 $FFF2 POKE $77 $FFF3 POKE STEP R.A @ $77 S" after branch back" CHECK
 $FFFE FRESH $20 $FFFE POKE $34 $FFFF POKE $12 0 POKE STEP
 PC@ $1234 S" JSR wrap PC" CHECK RAM $1FD + C@ 0 S" JSR wrap high" CHECK RAM $1FC + C@ 0 S" JSR wrap low" CHECK
 $60 $1234 POKE STEP PC@ 1 S" RTS wrap PC" CHECK R.S @ 253 S" RTS S" CHECK ;

VARIABLE IO-ADDRESS VARIABLE IO-BYTE VARIABLE IO-CYCLE
: TEST-IO-READ ( address -- byte ) IO-ADDRESS ! CYCLES @ IO-CYCLE ! $C3 ;
: TEST-IO-WRITE ( byte address -- ) IO-ADDRESS ! IO-BYTE ! CYCLES @ IO-CYCLE ! ;
: TEST-PAGES ( -- )
 $0400 FRESH ['] TEST-IO-READ IO-READ-XT ! ['] TEST-IO-WRITE IO-WRITE-XT !
 $20 8 MAP-IO RAM $8000 + $80 $40 MAP-ROM RAM $8000 + $C0 $40 MAP-ROM RAM $08 8 MAP-RAM
 $BD $400 POKE $02 $401 POKE $20 $402 POKE STEP \ LDA 2002,X
 R.A @ $C3 S" I/O read" CHECK IO-ADDRESS @ $2002 S" I/O read address" CHECK IO-CYCLE @ 4 S" I/O read cycle" CHECK
 $9D $403 POKE $05 $404 POKE $80 $405 POKE 1 R.X ! STEP \ STA 8005,X
 IO-ADDRESS @ $8006 S" ROM write address" CHECK IO-BYTE @ $C3 S" ROM write byte" CHECK
 IO-CYCLE @ 9 S" ROM write cycle" CHECK RAM $8006 + C@ 0 S" ROM unchanged" CHECK
 $5B $8010 POKE $C010 READ $5B S" ROM copy" CHECK $66 $0923 WRITE RAM $123 + C@ $66 S" RAM copy" CHECK
 $1FFF R.PC ! RAM $1F 1 MAP-RAM $A9 $FF POKE 0 R.A ! STEP \ LDA # with its operand in I/O
 R.A @ $C3 S" operand in I/O" CHECK IO-ADDRESS @ $2000 S" operand in I/O address" CHECK PC@ $2001 S" operand in I/O PC" CHECK
 STEP-ERROR BAD-OPCODE S" opcode in I/O" CHECK IO-ADDRESS @ $2001 S" opcode in I/O address" CHECK PC@ $2001 S" opcode in I/O PC" CHECK ;

: TEST-ASL ( -- )
 $400 FRESH $0A $400 POKE $81 R.A ! STEP R.A @ 2 S" ASL A" CHECK F.C @ 1 S" ASL carry" CHECK
 $400 R.PC ! $40 R.A ! STEP R.A @ $80 S" ASL A 2" CHECK F.C @ 0 S" ASL no carry" CHECK ;

: TEST-ALL ( -- ) TEST-MIX TEST-ASL TEST-STOP TEST-WRAP TEST-PAGES
 DEPTH 0 S" data stack" CHECK CHECKS @ . ." checks, " FAILURES @ . ." failures" CR ;
TEST-ALL FAILURES @ [IF] -4599 THROW [THEN] BYE
