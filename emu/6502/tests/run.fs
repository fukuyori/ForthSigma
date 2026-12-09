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

: FRESH ( pc -- ) BUS-RESET RAM 65536 ERASE POWER-ON R.PC ! 0 F.NZ ! 0 CYCLES ! ;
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

VARIABLE IO-ADDRESS VARIABLE IO-BYTE VARIABLE SEEN-CYCLE
: TEST-IO-READ ( address -- byte ) IO-ADDRESS ! IO-CYCLE @ SEEN-CYCLE ! $F2 ; \ as an opcode it stops the CPU
: TEST-IO-WRITE ( byte address -- ) IO-ADDRESS ! IO-BYTE ! IO-CYCLE @ SEEN-CYCLE ! ;
: TEST-PAGES ( -- )
 $0400 FRESH ['] TEST-IO-READ IO-READ-XT ! ['] TEST-IO-WRITE IO-WRITE-XT !
 $20 8 MAP-IO RAM $8000 + $80 $40 MAP-ROM RAM $8000 + $C0 $40 MAP-ROM RAM $08 8 MAP-RAM
 $BD $400 POKE $02 $401 POKE $20 $402 POKE STEP \ LDA 2002,X
 R.A @ $F2 S" I/O read" CHECK IO-ADDRESS @ $2002 S" I/O read address" CHECK SEEN-CYCLE @ 3 S" I/O read cycle" CHECK
 $9D $403 POKE $05 $404 POKE $80 $405 POKE 1 R.X ! STEP \ STA 8005,X
 IO-ADDRESS @ $8006 S" ROM write address" CHECK IO-BYTE @ $F2 S" ROM write byte" CHECK
 SEEN-CYCLE @ 8 S" ROM write cycle" CHECK RAM $8006 + C@ 0 S" ROM unchanged" CHECK
 $5B $8010 POKE $C010 READ $5B S" ROM copy" CHECK $66 $0923 WRITE RAM $123 + C@ $66 S" RAM copy" CHECK
 $1FFF R.PC ! RAM $1F 1 MAP-RAM $A9 $FF POKE 0 R.A ! STEP \ LDA # with its operand in I/O
 R.A @ $F2 S" operand in I/O" CHECK IO-ADDRESS @ $2000 S" operand in I/O address" CHECK PC@ $2001 S" operand in I/O PC" CHECK
 STEP-ERROR BAD-OPCODE S" opcode in I/O" CHECK IO-ADDRESS @ $2001 S" opcode in I/O address" CHECK PC@ $2001 S" opcode in I/O PC" CHECK ;

: TEST-ASL ( -- )
 $400 FRESH $0A $400 POKE $81 R.A ! STEP R.A @ 2 S" ASL A" CHECK F.C @ 1 S" ASL carry" CHECK
 $400 R.PC ! $40 R.A ! STEP R.A @ $80 S" ASL A 2" CHECK F.C @ 0 S" ASL no carry" CHECK ;

: TEST-RESET ( -- )
 0 FRESH $CD $FFFC POKE $AB $FFFD POKE 7 R.A ! 1 R.S ! 0 F.I ! 100 CYCLES ! 5 IRQ-SET 5 NMI-SET RESET
 PC@ $ABCD S" reset PC" CHECK R.S @ 254 S" reset S" CHECK F.I @ 1 S" reset I" CHECK R.A @ 7 S" reset A" CHECK
 CYCLES @ 107 S" reset cycles" CHECK NMI-AT @ NEVER S" reset drops NMI" CHECK
 $AB00 $FFFE RAM + W! $58 $ABCD POKE $EA $ABCE POKE $EA $ABCF POKE 112 RUN \ CLI NOP, then the IRQ that is still active
 PC@ $AB00 S" IRQ after reset PC" CHECK CYCLES @ 118 S" IRQ after reset cycles" CHECK ;

: BRANCH-NMI ( -- ) \ BNE +0 taken, NOP; the NMI in cycle 1 is too late for the branch
 $400 FRESH 1 F.NZ ! $D0 $400 POKE $EA $402 POKE $EA $403 POKE 1 NMI-SET ;
: TEST-PARTS ( -- ) \ one run and the same in parts
 BRANCH-NMI 4 RUN PC@ $403 S" branch NMI PC" CHECK CYCLES @ 5 S" branch NMI cycles" CHECK
 BRANCH-NMI 1 RUN 4 RUN PC@ $403 S" branch NMI parts PC" CHECK CYCLES @ 5 S" branch NMI parts cycles" CHECK
 6 RUN CYCLES @ 12 S" branch NMI served" CHECK ;

: STALL-WRITE ( byte address -- ) 2DROP 513 STALL 100 IRQ-CLEAR ;
: STALL-IRQ ( irq -- ) \ STA 4014, NOP; the line is inactive again from cycle 100
 $400 FRESH ['] STALL-WRITE IO-WRITE-XT ! $40 1 MAP-IO 0 F.I ! IRQ-SET $8000 $FFFE RAM + W!
 $8D $400 POKE $14 $401 POKE $40 $402 POKE $EA $403 POKE 518 RUN ;
: TEST-STALL ( -- )
 0 STALL-IRQ PC@ $8000 S" IRQ before stall PC" CHECK CYCLES @ 524 S" IRQ before stall cycles" CHECK
 50 STALL-IRQ PC@ $404 S" IRQ in stall PC" CHECK CYCLES @ 519 S" IRQ in stall cycles" CHECK ;

: CLEAR-READ ( address -- byte ) DROP IO-CYCLE @ IRQ-CLEAR 0 ;
: TEST-CLEAR ( -- ) \ LDA 20FF,X: its unused read in cycle 3 clears the IRQ, just when the CPU looks
 $400 FRESH ['] CLEAR-READ IO-READ-XT ! $20 1 MAP-IO 0 F.I ! 1 R.X ! 0 IRQ-SET
 $BD $400 POKE $FF $401 POKE $20 $402 POKE $EA $403 POKE 6 RUN
 PC@ $404 S" IRQ cleared PC" CHECK CYCLES @ 7 S" IRQ cleared cycles" CHECK ;

: TEST-ALL ( -- ) TEST-MIX TEST-ASL TEST-STOP TEST-WRAP TEST-PAGES TEST-PARTS TEST-STALL TEST-RESET TEST-CLEAR
 DEPTH 0 S" data stack" CHECK CHECKS @ . ." checks, " FAILURES @ . ." failures" CR ;
TEST-ALL FAILURES @ [IF] -4599 THROW [THEN] BYE
