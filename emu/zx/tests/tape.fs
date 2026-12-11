\ Run from the repository root: sigma emu/zx/tests/tape.fs   Exit code 1 when a check fails.
\ The trap of LD-BYTES against the ROM itself: each block is played once as the pulses of a standard tape
\ (pilot, sync, bits) on the EAR input for the ROM to read, and once given to the trap; then the registers and
\ the memory are compared. Then the same on the 128K, with ROM 1 (48 BASIC) and the port locked as 48 BASIC
\ leaves it, and page 0, 2 or 5 (copies of $8000 and $4000), 3 (with wait states) or 7 (also shown) at $C000.
\ And the picture: a block loaded into the screen shown is seen only in the groups drawn after the trap.
INCLUDE emu/zx/load.fs
ALSO Z80 ALSO SPECTRUM DEFINITIONS DECIMAL
VARIABLE CHECKS VARIABLE FAILURES

\ ---- The pulses of one block, from 20000 T-states after the start
70000 CONSTANT MOST-EDGES
CREATE EDGES MOST-EDGES CELLS ALLOT VARIABLE EDGES# VARIABLE EDGE# VARIABLE TAPE-START
: EDGE+ ( length -- )
 EDGES# @ DUP MOST-EDGES < 0= ABORT" too many edges" ?DUP IF 1- CELLS EDGES + @ + THEN
 EDGES EDGES# @ CELLS + ! 1 EDGES# +! ;
: BYTE-PULSES ( byte -- ) 8 0 DO DUP 128 I RSHIFT AND IF 1710 ELSE 855 THEN DUP EDGE+ EDGE+ LOOP DROP ;
: PULSES ( addr len -- )
 0 EDGES# ! 0 EDGE# ! 20000 EDGE+
 DUP IF OVER C@ 128 < IF 8063 ELSE 3223 THEN ELSE 3223 THEN 0 DO 2168 EDGE+ LOOP 667 EDGE+ 735 EDGE+
 0 ?DO DUP I + C@ BYTE-PULSES LOOP DROP ;
: SIGNAL ( -- 64|0 ) \ the level flips at each edge
 NOW TAPE-START @ -
 BEGIN EDGE# @ EDGES# @ < WHILE DUP EDGE# @ CELLS EDGES + @ < 0= WHILE 1 EDGE# +! REPEAT THEN
 DROP EDGE# @ 1 AND 64 * ;

\ ---- One run: LD-BYTES called with SP $7000 and the return to $6000, where DI and JR $ wait
CREATE BOOTED 65536 ALLOT CREATE BOOTED-BANKS 131072 ALLOT VARIABLE BOOTED-PAGE
VARIABLE PORT-7FFD \ on the 128K: written before each run
CREATE DATA 4000 ALLOT VARIABLE DATA-LEN
VARIABLE FLAG-IN VARIABLE LOAD? VARIABLE DE-IN VARIABLE IX-IN
DEFER PREPARE ( -- ) \ memory set the same way before both runs
: NOTHING-MORE ( -- ) ;
' NOTHING-MORE IS PREPARE
: CALL-LD-BYTES ( -- )
 BOOTED MEMORY 65536 MOVE IS-128K @ IF
  BOOTED-BANKS BANKS 131072 MOVE BOOTED-PAGE @ PAGED ! 0 LOCKED ! PORT-7FFD @ PAGING THEN PREPARE
 $F3 MEMORY $6000 + C! $18 MEMORY $6001 + C! $FE MEMORY $6002 + C!
 $00 MEMORY $6FFE + C! $60 MEMORY $6FFF + C! $6FFE R.SP !
 FLAG-IN @ 8 LSHIFT LOAD? @ 1 AND OR AF! DE-IN @ R.DE ! IX-IN @ R.IX ! $5C3A R.IY !
 0 IFF1 ! 0 IFF2 ! 1 R.IM ! 0 HALTED ! $0556 R.PC ! STOP-UPDATE ;
: WAIT-RETURN ( -- ) 1500 0 DO FRAME R.PC @ $6001 = IF UNLOOP EXIT THEN LOOP ." never returned" CR 1 FAILURES +! ;
CREATE ROM-REGS 16 CELLS ALLOT CREATE TRAP-REGS 16 CELLS ALLOT
CREATE ROM-RAM 65536 ALLOT
: REGS ( addr -- )
 >R AF@ R@ ! R.BC @ R@ CELL+ ! R.DE @ R@ 2 CELLS + ! R.HL @ R@ 3 CELLS + ! R.IX @ R@ 4 CELLS + !
 R.IY @ R@ 5 CELLS + ! R.SP @ R@ 6 CELLS + ! R.AF' @ R@ 7 CELLS + ! R.BC' @ R@ 8 CELLS + ! R.DE' @ R@ 9 CELLS + !
 R.HL' @ R@ 10 CELLS + ! IFF1 @ R@ 11 CELLS + ! BORDER @ R> 12 CELLS + ! ;
CREATE NAMES S" AF  BC  DE  HL  IX  IY  SP  AF' BC' DE' HL' IFF1BORD" HERE OVER ALLOT SWAP MOVE
: CASE-RUN ( c-addr u -- ) \ the name of the case
 FALSE TRAPS ! DATA DATA-LEN @ PULSES CALL-LD-BYTES NOW TAPE-START ! ['] SIGNAL IS EAR WAIT-RETURN
 ['] NO-EAR IS EAR ROM-REGS REGS MEMORY ROM-RAM 65536 MOVE
 TRUE TRAPS ! 1 BLOCKS# ! 0 BLOCK# ! DATA DATA-LEN @ BLOCKS 2! CALL-LD-BYTES WAIT-RETURN TRAP-REGS REGS
 0 BLOCKS# ! 0 13 0 DO
  ROM-REGS I CELLS + @ TRAP-REGS I CELLS + @ <> IF
   1+ ." FAIL " 2OVER TYPE SPACE NAMES I 4 * + 4 TYPE ."  ROM " ROM-REGS I CELLS + @ HEX . ." trap " TRAP-REGS I CELLS + @ . DECIMAL CR
  THEN LOOP
 \ the memory but the system variables and the stack, which the interrupts after the EI of the ROM change
 $10000 $4000 DO I $5C00 $5D00 WITHIN I $6E00 $7000 WITHIN OR 0= IF
  ROM-RAM I + C@ MEMORY I + C@ <> IF 1+ ." FAIL " 2OVER TYPE ."  memory at " I HEX . DECIMAL CR LEAVE THEN THEN LOOP
 IF 1 FAILURES +! THEN 1 CHECKS +! 2DROP ;

\ ---- The blocks
VARIABLE SEED 12345 SEED !
: RAND ( -- u ) SEED @ DUP 13 LSHIFT XOR DUP 7 RSHIFT XOR DUP 17 LSHIFT XOR $FFFFFFFFFFFF AND DUP SEED ! ;
: MAKE ( flag n -- ) \ a block of the flag, n random bytes and their parity
 OVER DATA C! DUP 2 + DATA-LEN ! SWAP ( n parity ) SWAP 0 ?DO RAND 255 AND DUP DATA I + 1+ C! XOR LOOP
 DATA DATA-LEN @ 1- + C! ;
: SET ( flag load? de ix -- ) IX-IN ! DE-IN ! LOAD? ! FLAG-IN ! ;
: SAME-AS-DATA ( -- ) DATA 1+ MEMORY IX-IN @ + DATA-LEN @ 2 - MOVE ; \ for verifying
: ONE-WRONG ( -- ) SAME-AS-DATA MEMORY IX-IN @ + 5 + DUP C@ 1 XOR SWAP C! ;
: BOOT ( -- ) \ the machine chosen, after 120 pictures of its ROM
 POWER 120 0 DO FRAME LOOP MEMORY BOOTED 65536 MOVE BANKS BOOTED-BANKS 131072 MOVE PAGED @ BOOTED-PAGE ! ;
: TESTS ( randoms -- )
 0 17 MAKE 0 TRUE 17 $8000 SET S" header" CASE-RUN
 255 100 MAKE 255 TRUE 100 $8000 SET S" data" CASE-RUN
 255 300 MAKE 255 TRUE 300 $5700 SET S" into the screen" CASE-RUN
 0 17 MAKE 255 TRUE 17 $8000 SET S" other flag" CASE-RUN
 255 40 MAKE DATA 20 + DUP C@ 1 XOR SWAP C! 255 TRUE 40 $8000 SET S" wrong byte" CASE-RUN
 255 40 MAKE DATA 41 + DUP C@ 1 XOR SWAP C! 255 TRUE 40 $8000 SET S" wrong parity" CASE-RUN
 255 40 MAKE 255 TRUE 30 $8000 SET S" DE short" CASE-RUN
 255 40 MAKE 255 TRUE 50 $8000 SET S" DE long" CASE-RUN
 255 40 MAKE 255 TRUE 0 $8000 SET S" DE 0" CASE-RUN
 255 40 MAKE 1 DATA-LEN ! 255 TRUE 20 $8000 SET S" only the flag" CASE-RUN
 255 40 MAKE 0 DATA-LEN ! 255 TRUE 20 $8000 SET S" nothing" CASE-RUN
 255 40 MAKE 255 TRUE 40 $FFF0 SET S" round to 0" CASE-RUN
 ['] SAME-AS-DATA IS PREPARE
 255 60 MAKE 255 FALSE 60 $9000 SET S" verify" CASE-RUN
 ['] ONE-WRONG IS PREPARE
 255 60 MAKE 255 FALSE 60 $9000 SET S" verify wrong" CASE-RUN
 ['] NOTHING-MORE IS PREPARE
 DUP 4 * 0 ?DO \ load, with the flag and DE right most of the time
  RAND 1 AND IF 255 ELSE 0 THEN RAND 200 MOD 1+ MAKE RAND 7 AND IF DATA C@ ELSE RAND 255 AND THEN TRUE
  DATA-LEN @ 2 - RAND 3 MOD 1- + RAND 3 AND 0= IF DROP RAND 300 MOD THEN RAND 32768 MOD $8000 + SET S" random" CASE-RUN
 LOOP
 ['] SAME-AS-DATA IS PREPARE
 DUP 0 ?DO 255 RAND 100 MOD 1+ MAKE 255 FALSE DATA-LEN @ 2 - RAND 3 MOD 1- + $9000 SET S" random verify" CASE-RUN LOOP
 ['] ONE-WRONG IS PREPARE
 0 ?DO 255 RAND 100 MOD 6 + MAKE 255 FALSE DATA-LEN @ 2 - RAND 3 MOD 1- + $9000 SET S" random verify wrong" CASE-RUN LOOP
 ['] NOTHING-MORE IS PREPARE ;
: CHECK ( flag c-addr u -- ) ROT IF 2DROP ELSE ." FAIL " TYPE CR 1 FAILURES +! THEN 1 CHECKS +! ;
: TRAP-AT ( rom -- moved? ) \ RET NZ at $056B of this ROM with a block on the tape: is the block taken?
 0 LOCKED ! 16 * PAGING DATA 4 BLOCKS 2! 1 BLOCKS# ! 0 BLOCK# ! TRUE TRAPS ! 1 R.F ! $056C R.PC ! TAPE-TRAP BLOCK# @ 0 BLOCKS# ! ;

48K BOOT 10 TESTS
128K BOOT $30 PORT-7FFD ! 4 TESTS $32 PORT-7FFD ! 4 TESTS $33 PORT-7FFD ! 4 TESTS $35 PORT-7FFD ! 4 TESTS
$3F PORT-7FFD ! 4 TESTS
: SCREEN-ORDER ( -- dot-before dot-after ) \ page 7 shown at $C000, its screen paper white; at line 112 the trap
 \ loads ink into the first byte of the screen: this picture still shows paper there, the next one ink
 128K MACHINE-START $1F PAGING $C000 VIEW 6144 ERASE $D800 VIEW 768 $38 FILL $18 $8000 VIEW C! $FE $8001 VIEW C!
 $8000 R.PC ! 0 IFF1 ! 0 IFF2 ! STOP-UPDATE 0 INT-LENGTH INT-SET 40000 RUN
 255 DATA C! 255 DATA 1+ C! 0 DATA 2 + C! $FF01 R.AF' ! 1 R.DE ! $C000 R.IX ! DATA 3 LOAD-BLOCK
 FRAME-T SCREEN-TO 32 24 320 * + PIXELS + C@ SCREEN-START FRAME-T SCREEN-TO 32 24 320 * + PIXELS + C@ ;
SCREEN-ORDER 0 = S" the next picture shows the block" CHECK 7 = S" this picture does not" CHECK
1 TRAP-AT 1 = S" trap at ROM 1" CHECK 0 TRAP-AT 0= S" no trap at ROM 0" CHECK 48K
DEPTH 0= S" data stack" CHECK
CHECKS @ . ." checks, " FAILURES @ . ." failed" CR
FAILURES @ [IF] -4599 THROW [THEN] BYE
