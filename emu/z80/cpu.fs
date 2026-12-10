\ Z80 instructions (NMOS), all of them, with the undocumented ones and the flag bits 5 and 3.
\ Memory is the page table of bus.fs. Every access has its own time inside the instruction, so that a
\ machine can add wait states ("contention") for the address that is on the bus at that time.

\ ---- Registers. Pairs are cells holding 16 bits; the high register is the second byte of the cell,
\ the low one the first (Sigma runs on little-endian hosts only).
VARIABLE R.A VARIABLE R.F VARIABLE R.BC VARIABLE R.DE VARIABLE R.HL VARIABLE R.IX VARIABLE R.IY
VARIABLE R.SP VARIABLE R.PC VARIABLE R.WZ VARIABLE R.I VARIABLE R.IM
VARIABLE R.AF' VARIABLE R.BC' VARIABLE R.DE' VARIABLE R.HL'
VARIABLE IFF1 VARIABLE IFF2 VARIABLE HALTED
VARIABLE R.R   \ opcode fetches (M1 cycles) since power-on; it only grows
VARIABLE R-ADJ VARIABLE R7 \ register R = (R.R + R-ADJ) & 127 | R7
\ R.R at the end of the last instruction that set the flags, that was EI, that was LD A,I or LD A,R
VARIABLE Q-AT VARIABLE EI-AT VARIABLE P-AT

: R-REG ( -- byte ) R.R @ R-ADJ @ + 127 AND R7 @ OR ;
: R-REG! ( byte -- ) DUP 128 AND R7 ! R.R @ - R-ADJ ! ;
: Q@ ( -- byte ) Q-AT @ R.R @ = IF R.F @ ELSE 0 THEN ; \ the internal Q after the instruction that ran last
: AF@ ( -- n ) R.A @ 8 LSHIFT R.F @ OR ;
: AF! ( n -- ) DUP 255 AND R.F ! 8 RSHIFT R.A ! ;

\ TEXT: name text   defines a word that compiles the text in place, without a call.
: TEXT: ( "name" "text" -- )
 CREATE IMMEDIATE 0 PARSE DUP , HERE SWAP DUP ALLOT MOVE ALIGN DOES> DUP CELL+ SWAP @ EVALUATE ;

\ ---- The bus. A machine marks pages in CONTEND-PAGES; at the start of every memory cycle and of every
\ cycle without memory (the CPU leaves the last address on the bus) on such a page, CONTEND-XT runs
\ with the address. It may add T-states to CYCLES. Ports go to PORT-IN-XT and PORT-OUT-XT at the start
\ of the I/O cycle; they may add T-states, too, and the CPU adds the 4 of the cycle afterwards.
CREATE CONTEND-PAGES 256 ALLOT CONTEND-PAGES 256 ERASE
VARIABLE CONTEND-XT  \ ( address -- )
VARIABLE PORT-IN-XT  \ ( port -- byte )
VARIABLE PORT-OUT-XT \ ( byte port -- )
: NO-CONTEND ( address -- ) DROP ;
: NO-PORT-IN ( port -- byte ) DROP 255 ;
: NO-PORT-OUT ( byte port -- ) 2DROP ;
: PORTS-RESET ( -- )
 CONTEND-PAGES 256 ERASE ['] NO-CONTEND CONTEND-XT ! ['] NO-PORT-IN PORT-IN-XT ! ['] NO-PORT-OUT PORT-OUT-XT ! ;
PORTS-RESET

TEXT: +T ( n -- ) CYCLES +!
TEXT: CONTEND ( address -- address ) DUP 8 RSHIFT CONTEND-PAGES + C@ IF DUP CONTEND-XT @ EXECUTE THEN
\ Memory-mapped I/O sees in IO-CYCLE the second T-state of the cycle, when the CPU asserts the read or write.
\ The opcode fetch (M1): 4 T-states, R counts it.
TEXT: OPCODE ( -- byte ) R.PC @ CONTEND DUP 1+ 65535 AND R.PC ! 1 R.R +! 4 +T DUP 8 RSHIFT CELLS READ-PAGES + @ ?DUP IF + C@ ELSE 3 IO-READ THEN
: RD ( address -- byte ) CONTEND 3 +T DUP 8 RSHIFT CELLS READ-PAGES + @ ?DUP IF + C@ ELSE 2 IO-READ THEN ;
: WR ( byte address -- ) CONTEND 3 +T DUP 8 RSHIFT CELLS WRITE-PAGES + @ ?DUP IF + C! ELSE 2 IO-WRITE THEN ;
: IDLE ( address n -- ) \ cycles without memory, with this address on the bus
 OVER 8 RSHIFT CONTEND-PAGES + C@ IF 0 ?DO DUP CONTEND-XT @ EXECUTE 1 +T LOOP DROP ELSE +T DROP THEN ;
: IR ( -- address ) \ what the bus holds after an opcode fetch: I and the R of that fetch
 R.I @ 8 LSHIFT R.R @ 1- R-ADJ @ + 127 AND OR R7 @ OR ;
: IR-IDLE ( n -- ) IR SWAP IDLE ;
: PORT-IN ( port -- byte ) PORT-IN-XT @ EXECUTE 4 +T ;
: PORT-OUT ( byte port -- ) PORT-OUT-XT @ EXECUTE 4 +T ;

: IMM ( -- byte ) R.PC @ DUP 1+ 65535 AND R.PC ! RD ;
: IMM16 ( -- n ) IMM IMM 8 LSHIFT OR ;
: PC-IDLE ( n -- ) R.PC @ 1- 65535 AND SWAP IDLE ; \ at the address of the byte just read
: RD16 ( address -- n ) DUP RD SWAP 1+ 65535 AND RD 8 LSHIFT OR ;
: WR16 ( n address -- ) OVER 255 AND OVER WR SWAP 8 RSHIFT SWAP 1+ 65535 AND WR ;
: PUSH16 ( n -- ) R.SP @ 1- 65535 AND OVER 8 RSHIFT OVER WR 1- 65535 AND DUP R.SP ! SWAP 255 AND SWAP WR ;
: POP16 ( -- n ) R.SP @ DUP RD SWAP 1+ 65535 AND DUP RD 8 LSHIFT ROT OR SWAP 1+ 65535 AND R.SP ! ;
TEXT: SIGNED ( byte -- n ) DUP 128 AND 2* -
TEXT: 1+W ( n -- n+1 ) 1+ 65535 AND
TEXT: 1-W ( n -- n-1 ) 1- 65535 AND

\ ---- Flags: S 128, Z 64, bit 5, H 16, bit 3, P/V 4, N 2, C 1. FLAGS! is for instructions that set them (Q).
TEXT: FLAGS! ( flags -- ) R.F ! R.R @ Q-AT !
CREATE SZ-FLAGS 256 ALLOT CREATE SZP-FLAGS 256 ALLOT CREATE INC-FLAGS 256 ALLOT CREATE DEC-FLAGS 256 ALLOT
CREATE ADD-FLAGS 131072 ALLOT CREATE SUB-FLAGS 131072 ALLOT \ index: carry in, A, result
: SZ ( byte -- flags ) DUP 168 AND SWAP 0= 64 AND OR ;
: EVEN? ( byte -- 4|0 ) 0 8 0 DO OVER I RSHIFT XOR LOOP NIP 1 AND 0= 4 AND ;
: ADD-FLAG ( carry a r -- flags )
 { c a r -- } r a - c - 255 AND { b -- }
 r SZ a b XOR r XOR 16 AND OR a r XOR b r XOR AND 128 AND 5 RSHIFT OR a b + c + 8 RSHIFT OR ;
: SUB-FLAG ( carry a r -- flags )
 { c a r -- } a r - c - 255 AND { b -- }
 r SZ a b XOR r XOR 16 AND OR a b XOR a r XOR AND 128 AND 5 RSHIFT OR a b - c - 0< 1 AND OR 2 OR ;
: TABLES ( -- )
 256 0 DO I SZ DUP SZ-FLAGS I + C! I EVEN? OR SZP-FLAGS I + C!
  I SZ I 15 AND 0= 16 AND OR I 128 = 4 AND OR INC-FLAGS I + C!
  I SZ I 15 AND 15 = 16 AND OR I 127 = 4 AND OR 2 OR DEC-FLAGS I + C! LOOP
 131072 0 DO
  I 16 RSHIFT I 8 RSHIFT 255 AND I 255 AND ADD-FLAG ADD-FLAGS I + C!
  I 16 RSHIFT I 8 RSHIFT 255 AND I 255 AND SUB-FLAG SUB-FLAGS I + C! LOOP ;
TABLES
TEXT: SZP ( byte -- flags ) SZP-FLAGS + C@

\ 8-bit arithmetic on A
: ADD-C ( byte carry -- ) TUCK + R.A @ + 255 AND SWAP 8 LSHIFT R.A @ OR 8 LSHIFT OVER OR ADD-FLAGS + C@ FLAGS! R.A ! ;
: SUB-C ( byte carry -- result ) TUCK + R.A @ SWAP - 255 AND SWAP 8 LSHIFT R.A @ OR 8 LSHIFT OVER OR SUB-FLAGS + C@ FLAGS! ;
: ADD-A ( byte -- ) 0 ADD-C ;
: ADC-A ( byte -- ) R.F @ 1 AND ADD-C ;
: SUB-A ( byte -- ) 0 SUB-C R.A ! ;
: SBC-A ( byte -- ) R.F @ 1 AND SUB-C R.A ! ;
: AND-A ( byte -- ) R.A @ AND DUP R.A ! SZP 16 OR FLAGS! ;
: XOR-A ( byte -- ) R.A @ XOR DUP R.A ! SZP FLAGS! ;
: OR-A ( byte -- ) R.A @ OR DUP R.A ! SZP FLAGS! ;
: CP-A ( byte -- ) DUP 0 SUB-C DROP 40 AND R.F @ 215 AND OR FLAGS! ; \ bits 5 and 3 from the operand
: INC-8 ( byte -- byte ) 1+ 255 AND DUP INC-FLAGS + C@ R.F @ 1 AND OR FLAGS! ;
: DEC-8 ( byte -- byte ) 1- 255 AND DUP DEC-FLAGS + C@ R.F @ 1 AND OR FLAGS! ;

\ Shifts of CB. Each takes the value and gives the result.
: SHIFTED ( result carry -- result ) OVER SZP OR FLAGS! ;
: RLC-V ( v -- r ) DUP 7 RSHIFT TUCK SWAP 2* OR 255 AND SWAP SHIFTED ;
: RRC-V ( v -- r ) DUP 1 AND TUCK 7 LSHIFT SWAP 1 RSHIFT OR SWAP SHIFTED ;
: RL-V ( v -- r ) DUP 7 RSHIFT SWAP 2* R.F @ 1 AND OR 255 AND SWAP SHIFTED ;
: RR-V ( v -- r ) DUP 1 AND SWAP 1 RSHIFT R.F @ 1 AND 7 LSHIFT OR SWAP SHIFTED ;
: SLA-V ( v -- r ) DUP 7 RSHIFT SWAP 2* 255 AND SWAP SHIFTED ;
: SRA-V ( v -- r ) DUP 1 AND SWAP DUP 128 AND SWAP 1 RSHIFT OR SWAP SHIFTED ;
: SLL-V ( v -- r ) DUP 7 RSHIFT SWAP 2* 1 OR 255 AND SWAP SHIFTED ;
: SRL-V ( v -- r ) DUP 1 AND SWAP 1 RSHIFT SWAP SHIFTED ;
: BIT-V ( v mask xy -- ) \ xy gives the bits 5 and 3
 40 AND >R AND ?DUP IF 128 AND ELSE 68 THEN R> OR 16 OR R.F @ 1 AND OR FLAGS! ;

\ Shifts of A: S, Z and P/V stay
: A-SHIFTED ( result carry -- ) SWAP DUP R.A ! 40 AND OR R.F @ 196 AND OR FLAGS! ;
: RLCA ( -- ) R.A @ DUP 7 RSHIFT TUCK SWAP 2* OR 255 AND SWAP A-SHIFTED ;
: RRCA ( -- ) R.A @ DUP 1 AND TUCK 7 LSHIFT SWAP 1 RSHIFT OR SWAP A-SHIFTED ;
: RLA ( -- ) R.A @ DUP 7 RSHIFT SWAP 2* R.F @ 1 AND OR 255 AND SWAP A-SHIFTED ;
: RRA ( -- ) R.A @ DUP 1 AND SWAP 1 RSHIFT R.F @ 1 AND 7 LSHIFT OR SWAP A-SHIFTED ;

: DAA ( -- )
 R.A @ R.F @ { a f } a 15 AND 9 > f 16 AND OR IF 6 ELSE 0 THEN
 a 153 > f 1 AND OR IF 96 OR 1 ELSE 0 THEN { d c }
 f 2 AND IF a d - a 15 AND 6 < f 16 AND 0<> AND ELSE a d + a 15 AND 9 > THEN 16 AND SWAP 255 AND
 DUP R.A ! SZP OR f 2 AND OR c OR FLAGS! ;
: CPL ( -- ) R.A @ 255 XOR DUP R.A ! 40 AND R.F @ 197 AND OR 18 OR FLAGS! ;
: Q-XY ( -- bits ) \ bits 5 and 3 of SCF and CCF: from A, and from F when the instruction before did not set it
 Q-AT @ R.R @ 1- = IF 0 ELSE R.F @ THEN R.A @ OR 40 AND ;
: SCF ( -- ) Q-XY R.F @ 196 AND OR 1 OR FLAGS! ;
: CCF ( -- ) Q-XY R.F @ DUP 196 AND SWAP 1 AND DUP 4 LSHIFT SWAP 1 XOR OR OR OR FLAGS! ;

\ 16-bit arithmetic
: ADD-16 ( a b -- result ) \ S, Z and P/V stay
 2DUP + >R XOR R@ XOR 8 RSHIFT 16 AND R@ 16 RSHIFT OR R@ 8 RSHIFT 40 AND OR R.F @ 196 AND OR FLAGS! R> 65535 AND ;
: FLAGS-16 ( a n r -- flags ) \ for ADC and SBC: all but N and V
 { a n r } r 65535 AND 0= 64 AND r 8 RSHIFT 168 AND OR a n XOR r XOR 8 RSHIFT 16 AND OR r 16 RSHIFT 1 AND OR ;
: ADC-HL ( n -- )
 { n } R.HL @ { a } a n + R.F @ 1 AND + { r }
 a n r FLAGS-16 a n XOR -1 XOR a r XOR AND 32768 AND 13 RSHIFT OR FLAGS! r 65535 AND R.HL ! ;
: SBC-HL ( n -- )
 { n } R.HL @ { a } a n - R.F @ 1 AND - { r }
 a n r FLAGS-16 a n XOR a r XOR AND 32768 AND 13 RSHIFT OR 2 OR FLAGS! r 65535 AND R.HL ! ;

\ ---- Interrupts. RUN compares CYCLES with one number only, STOP-AT.
\ The INT line is active from INT-FROM to just before INT-UNTIL. The CPU looks at the end of every
\ instruction, as Fuse does: one that ends inside that time is followed by the interrupt.
\ An NMI is taken at the first end of an instruction at NMI-AT or later.
1 62 LSHIFT CONSTANT NEVER
VARIABLE RUN-LIMIT VARIABLE STOP-AT
VARIABLE INT-FROM VARIABLE INT-UNTIL VARIABLE NMI-AT
VARIABLE BUS-BYTE \ what the CPU reads from the data bus when it takes an interrupt; 255 on most machines
: EVENT-AT ( -- cycle ) RUN-LIMIT @ NMI-AT @ MIN IFF1 @ IF INT-FROM @ MIN THEN ;
: STOP-UPDATE ( -- ) HALTED @ IF 0 ELSE EVENT-AT THEN STOP-AT ! ;
: INT-SET ( from until -- ) INT-UNTIL ! INT-FROM ! STOP-UPDATE ;
: NMI-SET ( cycle -- ) NMI-AT @ MIN NMI-AT ! STOP-UPDATE ;
: RUN-LIMIT! ( cycle -- ) RUN-LIMIT ! STOP-UPDATE ;

: TAKEN ( pc -- ) \ the common part of interrupts: leave HALT, push PC and go
 0 HALTED ! R.PC @ PUSH16 DUP R.PC ! R.WZ ! ;
: TAKE-INT ( -- )
 P-AT @ R.R @ = IF R.F @ 251 AND R.F ! THEN \ just after LD A,I or LD A,R, P/V reads as 0
 1 R.R +! 0 IFF1 ! 0 IFF2 ! 7 +T
 R.IM @ 2 = IF 0 HALTED ! R.PC @ PUSH16 R.I @ 8 LSHIFT BUS-BYTE @ OR RD16 DUP R.PC ! R.WZ ! EXIT THEN
 R.IM @ IF 56 ELSE BUS-BYTE @ DUP 199 AND 199 <> IF -4590 THROW THEN 56 AND THEN TAKEN ; \ IM 0: only an RST
\ The NMI: an opcode fetch at PC whose byte is not used, one more T-state, then the pushes
: TAKE-NMI ( -- ) NEVER NMI-AT ! OPCODE DROP R.PC @ 1-W R.PC ! 0 IFF1 ! 1 IR-IDLE 102 TAKEN ;
: HALT-STEPS ( until -- ) \ a halted CPU fetches at PC and does nothing, 4 T-states at a time, at least once
 R.PC @ DUP 8 RSHIFT CONTEND-PAGES + C@ IF
  SWAP >R BEGIN DUP CONTEND-XT @ EXECUTE 4 +T 1 R.R +! CYCLES @ R@ < 0= UNTIL R> 2DROP
 ELSE DROP CYCLES @ - 3 + 4 / 1 MAX DUP R.R +! 4 * +T THEN ;

\ ---- Opcode tables
CREATE MAIN-OPS 256 CELLS ALLOT CREATE CB-OPS 256 CELLS ALLOT CREATE ED-OPS 256 CELLS ALLOT
CREATE DD-OPS 256 CELLS ALLOT CREATE FD-OPS 256 CELLS ALLOT CREATE XCB-OPS 256 CELLS ALLOT
VARIABLE OPS
\ Sigma does not compile :NONAME into another word, so it is evaluated
: OP: ( opcode -- opcode xt ) S" :NONAME" EVALUATE ;
: ;OP ( opcode xt -- ) POSTPONE ; SWAP CELLS OPS @ + ! ; IMMEDIATE
: OP-TEXT ( opcode c-addr u -- ) \ an opcode from a text, from inside a word
 2>R S" :NONAME" EVALUATE 2R> EVALUATE S" ;" EVALUATE SWAP CELLS OPS @ + ! ;
: LIT, ( n -- ) POSTPONE LITERAL ;
: NOTHING ( -- ) ;
: FILL-OPS ( xt table -- ) 256 0 DO 2DUP I CELLS + ! LOOP 2DROP ;
' NOTHING ED-OPS FILL-OPS \ the opcodes of ED that do nothing take 8 T-states

\ Registers 0-7: B C D E H L (HL) A. In the passes for IX and IY, H and L are the halves of the index.
VARIABLE HL-VAR \ R.HL, R.IX or R.IY while the opcodes of that pass are made
: REG ( r -- address ) \ of the byte; not for 6
 CASE 0 OF R.BC 1+ ENDOF 1 OF R.BC ENDOF 2 OF R.DE 1+ ENDOF 3 OF R.DE ENDOF
  4 OF HL-VAR @ 1+ ENDOF 5 OF HL-VAR @ ENDOF 7 OF R.A ENDOF ENDCASE ;
: REAL-REG ( r -- address ) R.HL HL-VAR @ >R HL-VAR ! REG R> HL-VAR ! ;
: REG@, ( address -- ) LIT, POSTPONE C@ ;
: REG!, ( address -- ) LIT, POSTPONE C! ;
TEXT: [HL] ( -- address ) [ HL-VAR @ ] LITERAL
: EX-SP ( value -- old ) \ EX (SP),HL: the old value comes from the stack, the new one goes there high byte first
 R.SP @ DUP RD16 >R 1+W DUP 1 IDLE OVER 8 RSHIFT OVER WR 1-W SWAP 255 AND OVER WR 2 IDLE R> ;
\ (IX+d) of most instructions: d, then 5 T-states at its address. WZ holds the address.
TEXT: DISP ( -- address ) IMM SIGNED [HL] @ + 65535 AND DUP R.WZ ! 5 PC-IDLE

\ ---- Main opcodes
MAIN-OPS OPS !
$00 OP: ;OP
$01 OP: IMM16 R.BC ! ;OP  $11 OP: IMM16 R.DE ! ;OP  $31 OP: IMM16 R.SP ! ;OP
$02 OP: R.A @ R.BC @ 2DUP WR 1+ 255 AND SWAP 8 LSHIFT OR R.WZ ! ;OP
$12 OP: R.A @ R.DE @ 2DUP WR 1+ 255 AND SWAP 8 LSHIFT OR R.WZ ! ;OP
$0A OP: R.BC @ DUP RD R.A ! 1+W R.WZ ! ;OP  $1A OP: R.DE @ DUP RD R.A ! 1+W R.WZ ! ;OP
$03 OP: 2 IR-IDLE R.BC @ 1+W R.BC ! ;OP  $13 OP: 2 IR-IDLE R.DE @ 1+W R.DE ! ;OP  $33 OP: 2 IR-IDLE R.SP @ 1+W R.SP ! ;OP
$0B OP: 2 IR-IDLE R.BC @ 1-W R.BC ! ;OP  $1B OP: 2 IR-IDLE R.DE @ 1-W R.DE ! ;OP  $3B OP: 2 IR-IDLE R.SP @ 1-W R.SP ! ;OP
$07 OP: RLCA ;OP  $0F OP: RRCA ;OP  $17 OP: RLA ;OP  $1F OP: RRA ;OP
$27 OP: DAA ;OP  $2F OP: CPL ;OP  $37 OP: SCF ;OP  $3F OP: CCF ;OP
$08 OP: AF@ R.AF' @ AF! R.AF' ! ;OP
$D9 OP: R.BC @ R.BC' @ R.BC ! R.BC' !  R.DE @ R.DE' @ R.DE ! R.DE' !  R.HL @ R.HL' @ R.HL ! R.HL' ! ;OP
$EB OP: R.DE @ R.HL @ R.DE ! R.HL ! ;OP
$32 OP: IMM16 R.A @ OVER WR 1+ 255 AND R.A @ 8 LSHIFT OR R.WZ ! ;OP
$3A OP: IMM16 DUP RD R.A ! 1+W R.WZ ! ;OP
\ Jumps
: JR ( flag -- ) IMM SWAP IF 5 PC-IDLE SIGNED R.PC @ + 65535 AND DUP R.PC ! R.WZ ! ELSE DROP THEN ;
$10 OP: 1 IR-IDLE R.BC 1+ C@ 1- 255 AND DUP R.BC 1+ C! JR ;OP
$18 OP: TRUE JR ;OP
$20 OP: R.F @ 64 AND 0= JR ;OP  $28 OP: R.F @ 64 AND JR ;OP  $30 OP: R.F @ 1 AND 0= JR ;OP  $38 OP: R.F @ 1 AND JR ;OP
\ Conditions 0-7: NZ Z NC C PO PE P M
: CONDITION ( c -- ) \ compiles the test
 DUP 2/ CASE 0 OF 64 ENDOF 1 OF 1 ENDOF 2 OF 4 ENDOF 3 OF 128 ENDOF ENDCASE
 POSTPONE R.F POSTPONE @ LIT, POSTPONE AND 1 AND 0= IF POSTPONE 0= THEN ;
: JP ( flag -- ) IMM16 DUP R.WZ ! SWAP IF R.PC ! ELSE DROP THEN ;
: CALL ( flag -- ) IMM16 DUP R.WZ ! SWAP IF 1 PC-IDLE R.PC @ PUSH16 R.PC ! ELSE DROP THEN ;
: RET ( -- ) POP16 DUP R.PC ! R.WZ ! ;
: RET-IF ( flag -- ) 1 IR-IDLE IF RET THEN ;
: RST ( address -- ) 1 IR-IDLE R.PC @ PUSH16 DUP R.PC ! R.WZ ! ;
: MAKE-JUMPS ( -- )
 8 0 DO
  I 8 * $C2 + S" :NONAME" EVALUATE I CONDITION POSTPONE JP S" ;" EVALUATE SWAP CELLS MAIN-OPS + !
  I 8 * $C4 + S" :NONAME" EVALUATE I CONDITION POSTPONE CALL S" ;" EVALUATE SWAP CELLS MAIN-OPS + !
  I 8 * $C0 + S" :NONAME" EVALUATE I CONDITION POSTPONE RET-IF S" ;" EVALUATE SWAP CELLS MAIN-OPS + !
  I 8 * $C7 + S" :NONAME" EVALUATE I 8 * LIT, POSTPONE RST S" ;" EVALUATE SWAP CELLS MAIN-OPS + !
 LOOP ;
MAKE-JUMPS
$C3 OP: TRUE JP ;OP  $CD OP: TRUE CALL ;OP  $C9 OP: RET ;OP
$C1 OP: POP16 R.BC ! ;OP  $D1 OP: POP16 R.DE ! ;OP  $F1 OP: POP16 AF! ;OP
$C5 OP: 1 IR-IDLE R.BC @ PUSH16 ;OP  $D5 OP: 1 IR-IDLE R.DE @ PUSH16 ;OP  $F5 OP: 1 IR-IDLE AF@ PUSH16 ;OP
\ Arithmetic with a byte: ADD ADC SUB SBC AND XOR OR CP
: ALU-NAME ( n -- c-addr u )
 CASE 0 OF S" ADD-A" ENDOF 1 OF S" ADC-A" ENDOF 2 OF S" SUB-A" ENDOF 3 OF S" SBC-A" ENDOF
  4 OF S" AND-A" ENDOF 5 OF S" XOR-A" ENDOF 6 OF S" OR-A" ENDOF 7 OF S" CP-A" ENDOF ENDCASE ;
: MAKE-IMM-ALU ( -- )
 8 0 DO I 8 * $C6 + S" :NONAME" EVALUATE POSTPONE IMM I ALU-NAME EVALUATE S" ;" EVALUATE SWAP CELLS MAIN-OPS + ! LOOP ;
MAKE-IMM-ALU
\ Ports. IN A,(n) and OUT (n),A put A on the high half of the address.
$DB OP: IMM R.A @ 8 LSHIFT OR DUP PORT-IN R.A ! 1+W R.WZ ! ;OP
$D3 OP: IMM DUP R.A @ 8 LSHIFT OR R.A @ SWAP PORT-OUT 1+ 255 AND R.A @ 8 LSHIFT OR R.WZ ! ;OP
\ Interrupt state
$F3 OP: 0 IFF1 ! 0 IFF2 ! STOP-UPDATE ;OP
$FB OP: 1 IFF1 ! 1 IFF2 ! R.R @ EI-AT ! STOP-UPDATE ;OP
\ HALT: PC goes on to the next byte, and the CPU waits there
$76 OP: 1 HALTED ! 0 STOP-AT ! ;OP
\ The prefixes
$CB OP: OPCODE CELLS CB-OPS + @ EXECUTE ;OP
$ED OP: OPCODE CELLS ED-OPS + @ EXECUTE ;OP
$DD OP: OPCODE CELLS DD-OPS + @ EXECUTE ;OP
$FD OP: OPCODE CELLS FD-OPS + @ EXECUTE ;OP

\ ---- The opcodes with HL, H, L or (HL): made three times, for HL, IX and IY.
\ With DD or FD in front of any other opcode, the CPU does that opcode as it is.
VARIABLE INDEXED
: HL-TEXT ( opcode c-addr u -- ) OP-TEXT ;
: MAKE-LD-REG ( -- ) \ LD r,r' (40-7F but 76), INC r, DEC r, LD r,n, and the arithmetic with r (80-BF)
 64 0 DO I 8 /MOD { s d } I 54 <> IF
  I 64 + S" :NONAME" EVALUATE
  s 6 = IF INDEXED @ IF POSTPONE DISP POSTPONE RD ELSE POSTPONE R.HL POSTPONE @ POSTPONE RD THEN d REAL-REG REG!,
  ELSE d 6 = IF s REAL-REG REG@, INDEXED @ IF POSTPONE DISP ELSE POSTPONE R.HL POSTPONE @ THEN POSTPONE WR
  ELSE s REG REG@, d REG REG!, THEN THEN
  S" ;" EVALUATE SWAP CELLS OPS @ + ! THEN LOOP
 64 0 DO I 8 /MOD { s a }
  I 128 + S" :NONAME" EVALUATE
  s 6 = IF INDEXED @ IF POSTPONE DISP ELSE POSTPONE R.HL POSTPONE @ THEN POSTPONE RD ELSE s REG REG@, THEN
  a ALU-NAME EVALUATE S" ;" EVALUATE SWAP CELLS OPS @ + ! LOOP
 8 0 DO I 6 <> IF
  I 8 * 4 + S" :NONAME" EVALUATE I REG DUP REG@, POSTPONE INC-8 REG!, S" ;" EVALUATE SWAP CELLS OPS @ + !
  I 8 * 5 + S" :NONAME" EVALUATE I REG DUP REG@, POSTPONE DEC-8 REG!, S" ;" EVALUATE SWAP CELLS OPS @ + !
  I 8 * 6 + S" :NONAME" EVALUATE POSTPONE IMM I REG REG!, S" ;" EVALUATE SWAP CELLS OPS @ + ! THEN LOOP ;
: MAKE-HL ( table hl-variable indexed? -- )
 INDEXED ! HL-VAR ! OPS ! MAKE-LD-REG
 $21 S" IMM16 [HL] !" HL-TEXT
 $22 S" IMM16 DUP 1+W R.WZ ! [HL] @ SWAP WR16" HL-TEXT
 $2A S" IMM16 DUP 1+W R.WZ ! RD16 [HL] !" HL-TEXT
 $23 S" 2 IR-IDLE [HL] @ 1+W [HL] !" HL-TEXT
 $2B S" 2 IR-IDLE [HL] @ 1-W [HL] !" HL-TEXT
 $09 S" 7 IR-IDLE [HL] @ DUP 1+W R.WZ ! R.BC @ ADD-16 [HL] !" HL-TEXT
 $19 S" 7 IR-IDLE [HL] @ DUP 1+W R.WZ ! R.DE @ ADD-16 [HL] !" HL-TEXT
 $29 S" 7 IR-IDLE [HL] @ DUP 1+W R.WZ ! DUP ADD-16 [HL] !" HL-TEXT
 $39 S" 7 IR-IDLE [HL] @ DUP 1+W R.WZ ! R.SP @ ADD-16 [HL] !" HL-TEXT
 $E1 S" POP16 [HL] !" HL-TEXT
 $E5 S" 1 IR-IDLE [HL] @ PUSH16" HL-TEXT
 $E3 S" [HL] @ EX-SP DUP [HL] ! R.WZ !" HL-TEXT
 $E9 S" [HL] @ R.PC !" HL-TEXT
 $F9 S" 2 IR-IDLE [HL] @ R.SP !" HL-TEXT
 INDEXED @ IF
  $34 S" DISP DUP RD OVER 1 IDLE INC-8 SWAP WR" HL-TEXT
  $35 S" DISP DUP RD OVER 1 IDLE DEC-8 SWAP WR" HL-TEXT
  $36 S" IMM SIGNED [HL] @ + 65535 AND DUP R.WZ ! IMM 2 PC-IDLE SWAP WR" HL-TEXT
 ELSE
  $34 S" R.HL @ DUP RD OVER 1 IDLE INC-8 SWAP WR" HL-TEXT
  $35 S" R.HL @ DUP RD OVER 1 IDLE DEC-8 SWAP WR" HL-TEXT
  $36 S" IMM R.HL @ WR" HL-TEXT
 THEN ;
MAIN-OPS R.HL FALSE MAKE-HL
MAIN-OPS DD-OPS 256 CELLS MOVE MAIN-OPS FD-OPS 256 CELLS MOVE
DD-OPS R.IX TRUE MAKE-HL
FD-OPS R.IY TRUE MAKE-HL

\ ---- CB: shifts, BIT, RES, SET. The same for DD CB d and FD CB d (XCB-OPS), which get the address
\ (IX+d) and also copy the result into the register of the opcode, but not with BIT.
: SHIFT-NAME ( n -- c-addr u )
 CASE 0 OF S" RLC-V" ENDOF 1 OF S" RRC-V" ENDOF 2 OF S" RL-V" ENDOF 3 OF S" RR-V" ENDOF
  4 OF S" SLA-V" ENDOF 5 OF S" SRA-V" ENDOF 6 OF S" SLL-V" ENDOF 7 OF S" SRL-V" ENDOF ENDCASE ;
: CHANGE, ( op -- ) \ compiles ( v -- r ) of a shift, RES or SET
 DUP 6 RSHIFT DUP 0= IF DROP 3 RSHIFT 7 AND SHIFT-NAME EVALUATE EXIT THEN
 SWAP 3 RSHIFT 7 AND 1 SWAP LSHIFT SWAP 2 = IF 255 XOR LIT, POSTPONE AND ELSE LIT, POSTPONE OR THEN ;
: MAKE-CB ( -- )
 R.HL HL-VAR ! 256 0 DO I DUP 7 AND { op z } op 3 RSHIFT 7 AND 1 SWAP LSHIFT { mask }
  op S" :NONAME" EVALUATE
  op 6 RSHIFT 1 = IF
   z 6 = IF POSTPONE R.HL POSTPONE @ POSTPONE DUP POSTPONE RD POSTPONE SWAP 1 LIT, POSTPONE IDLE
    mask LIT, POSTPONE R.WZ POSTPONE @ 8 LIT, POSTPONE RSHIFT
   ELSE z REG REG@, POSTPONE DUP mask LIT, POSTPONE SWAP THEN POSTPONE BIT-V
  ELSE
   z 6 = IF POSTPONE R.HL POSTPONE @ POSTPONE DUP POSTPONE RD POSTPONE OVER 1 LIT, POSTPONE IDLE
    op CHANGE, POSTPONE SWAP POSTPONE WR
   ELSE z REG DUP REG@, op CHANGE, REG!, THEN
  THEN S" ;" EVALUATE SWAP CELLS CB-OPS + !
  op S" :NONAME" EVALUATE \ ( address -- )
  op 6 RSHIFT 1 = IF
   POSTPONE DUP POSTPONE RD POSTPONE SWAP 1 LIT, POSTPONE IDLE mask LIT, POSTPONE R.WZ POSTPONE @ 8 LIT, POSTPONE RSHIFT POSTPONE BIT-V
  ELSE
   POSTPONE DUP POSTPONE RD POSTPONE OVER 1 LIT, POSTPONE IDLE op CHANGE,
   z 6 <> IF POSTPONE DUP z REG REG!, THEN POSTPONE SWAP POSTPONE WR
  THEN S" ;" EVALUATE SWAP CELLS XCB-OPS + !
 LOOP ;
MAKE-CB
\ DD CB d op: d and op are read as data (op is no opcode fetch), then 2 T-states at the address of op
DD-OPS OPS ! $CB OP: IMM SIGNED R.IX @ + 65535 AND DUP R.WZ ! IMM 2 PC-IDLE CELLS XCB-OPS + @ EXECUTE ;OP
FD-OPS OPS ! $CB OP: IMM SIGNED R.IY @ + 65535 AND DUP R.WZ ! IMM 2 PC-IDLE CELLS XCB-OPS + @ EXECUTE ;OP

\ ---- ED
ED-OPS OPS !
: PAIR ( p -- address ) CASE 0 OF R.BC ENDOF 1 OF R.DE ENDOF 2 OF R.HL ENDOF 3 OF R.SP ENDOF ENDCASE ;
: IN-C ( -- byte ) R.BC @ DUP PORT-IN SWAP 1+W R.WZ ! DUP SZP R.F @ 1 AND OR FLAGS! ;
: OUT-C ( byte -- ) R.BC @ DUP 1+W R.WZ ! PORT-OUT ;
: MAKE-ED ( -- )
 R.HL HL-VAR ! 8 0 DO
  I 8 * $40 + S" :NONAME" EVALUATE POSTPONE IN-C I 6 = IF POSTPONE DROP ELSE I REG REG!, THEN S" ;" EVALUATE SWAP CELLS ED-OPS + !
  I 8 * $41 + S" :NONAME" EVALUATE I 6 = IF 0 LIT, ELSE I REG REG@, THEN POSTPONE OUT-C S" ;" EVALUATE SWAP CELLS ED-OPS + !
  I 8 * $44 + S" NEG" OP-TEXT
  I 8 * $45 + S" IFF2 @ IFF1 ! RET STOP-UPDATE" OP-TEXT \ RETN, and RETI does the same
  I 8 * $46 + S" :NONAME" EVALUATE I 3 AND 1- 0 MAX LIT, POSTPONE R.IM POSTPONE ! S" ;" EVALUATE SWAP CELLS ED-OPS + !
 LOOP
 4 0 DO
  I 16 * $42 + S" :NONAME" EVALUATE 7 LIT, POSTPONE IR-IDLE POSTPONE R.HL POSTPONE @ POSTPONE 1+W POSTPONE R.WZ POSTPONE !
   I PAIR LIT, POSTPONE @ POSTPONE SBC-HL S" ;" EVALUATE SWAP CELLS ED-OPS + !
  I 16 * $4A + S" :NONAME" EVALUATE 7 LIT, POSTPONE IR-IDLE POSTPONE R.HL POSTPONE @ POSTPONE 1+W POSTPONE R.WZ POSTPONE !
   I PAIR LIT, POSTPONE @ POSTPONE ADC-HL S" ;" EVALUATE SWAP CELLS ED-OPS + !
  I 16 * $43 + S" :NONAME" EVALUATE POSTPONE IMM16 POSTPONE DUP POSTPONE 1+W POSTPONE R.WZ POSTPONE !
   I PAIR LIT, POSTPONE @ POSTPONE SWAP POSTPONE WR16 S" ;" EVALUATE SWAP CELLS ED-OPS + !
  I 16 * $4B + S" :NONAME" EVALUATE POSTPONE IMM16 POSTPONE DUP POSTPONE 1+W POSTPONE R.WZ POSTPONE !
   POSTPONE RD16 I PAIR LIT, POSTPONE ! S" ;" EVALUATE SWAP CELLS ED-OPS + !
 LOOP ;
: NEG ( -- ) R.A @ 0 R.A ! SUB-A ;
MAKE-ED
: LD-A-IR ( byte -- ) DUP R.A ! SZ IFF2 @ 2 LSHIFT OR R.F @ 1 AND OR FLAGS! R.R @ P-AT ! ;
$47 OP: 1 IR-IDLE R.A @ R.I ! ;OP  $4F OP: 1 IR-IDLE R.A @ R-REG! ;OP
$57 OP: 1 IR-IDLE R.I @ LD-A-IR ;OP  $5F OP: 1 IR-IDLE R-REG LD-A-IR ;OP
: DIGITS ( -- address m ) R.HL @ DUP 1+W R.WZ ! DUP RD OVER 4 IDLE ;
: DIGITS-A ( a -- ) R.A @ 240 AND OR DUP R.A ! SZP R.F @ 1 AND OR FLAGS! ;
$67 OP: DIGITS DUP 15 AND >R 4 RSHIFT R.A @ 4 LSHIFT OR 255 AND SWAP WR R> DIGITS-A ;OP \ RRD
$6F OP: DIGITS DUP 4 RSHIFT >R 4 LSHIFT R.A @ 15 AND OR 255 AND SWAP WR R> DIGITS-A ;OP \ RLD

\ Block instructions. When one repeats, PC goes back to it, WZ is PC+1, the bits 5 and 3 come from
\ the high byte of PC, and the 5 T-states have the given address on the bus.
: BLOCK-AGAIN ( address -- ) 5 IDLE R.PC @ 2 - 65535 AND DUP R.PC ! DUP 1+W R.WZ ! 8 RSHIFT 40 AND R.F @ 215 AND OR FLAGS! ;
: LD-BLOCK ( step -- ) \ LDI, LDD
 R.HL @ RD R.DE @ 2DUP WR 2 IDLE
 R.A @ + DUP 8 AND SWAP 2 AND 4 LSHIFT OR R.F @ 193 AND OR R.BC @ 1-W DUP R.BC ! IF 4 OR THEN FLAGS!
 DUP R.HL @ + 65535 AND R.HL ! R.DE @ + 65535 AND R.DE ! ;
: CP-BLOCK ( step -- ) \ CPI, CPD
 R.HL @ DUP RD SWAP 5 IDLE R.A @ { v a } a v - 255 AND { r } a v XOR r XOR 16 AND { h }
 r h 4 RSHIFT - { n } r SZ 192 AND h OR n 8 AND OR n 2 AND 4 LSHIFT OR 2 OR R.F @ 1 AND OR
 R.BC @ 1-W DUP R.BC ! IF 4 OR THEN FLAGS!
 DUP R.HL @ + 65535 AND R.HL ! R.WZ @ + 65535 AND R.WZ ! ;
: IO-FLAGS ( value k -- ) \ INI, IND, OUTI, OUTD, with B already counted down
 { v k } R.BC 1+ C@ { b } b SZ v 7 RSHIFT 2* OR k 255 > 17 AND OR k 7 AND b XOR SZP 4 AND OR FLAGS! ;
: IN-BLOCK ( step -- value ) \ INI, IND
 { s } 1 IR-IDLE R.BC @ DUP PORT-IN { v } s + 65535 AND R.WZ ! R.BC 1+ C@ 1- 255 AND R.BC 1+ C!
 v R.HL @ WR R.HL @ s + 65535 AND R.HL ! v v R.BC C@ s + 255 AND + IO-FLAGS v ;
: OUT-BLOCK ( step -- value ) \ OUTI, OUTD
 { s } 1 IR-IDLE R.HL @ RD { v } R.BC 1+ C@ 1- 255 AND R.BC 1+ C!
 v R.BC @ PORT-OUT R.BC @ s + 65535 AND R.WZ ! R.HL @ s + 65535 AND R.HL ! v v R.HL C@ + IO-FLAGS v ;
: ODD ( byte -- 4|0 ) SZP 4 AND 4 XOR ;
: IO-AGAIN ( address value -- ) \ the repeat of INIR, INDR, OTIR and OTDR changes H and P/V, too
 SWAP BLOCK-AGAIN R.BC 1+ C@ { v b } R.F @ DUP 1 AND IF 239 AND
  v 128 AND IF b 1- 7 AND ODD XOR b 15 AND 0= 16 AND OR
  ELSE b 1+ 7 AND ODD XOR b 15 AND 15 = 16 AND OR THEN
 ELSE b 7 AND ODD XOR THEN FLAGS! ;
$A0 OP: 1 LD-BLOCK ;OP  $A8 OP: -1 LD-BLOCK ;OP
$B0 OP: 1 LD-BLOCK R.BC @ IF R.DE @ 1-W BLOCK-AGAIN THEN ;OP
$B8 OP: -1 LD-BLOCK R.BC @ IF R.DE @ 1+W BLOCK-AGAIN THEN ;OP
$A1 OP: 1 CP-BLOCK ;OP  $A9 OP: -1 CP-BLOCK ;OP
$B1 OP: 1 CP-BLOCK R.BC @ R.F @ 64 AND 0= AND IF R.HL @ 1-W BLOCK-AGAIN THEN ;OP
$B9 OP: -1 CP-BLOCK R.BC @ R.F @ 64 AND 0= AND IF R.HL @ 1+W BLOCK-AGAIN THEN ;OP
$A2 OP: 1 IN-BLOCK DROP ;OP  $AA OP: -1 IN-BLOCK DROP ;OP  $A3 OP: 1 OUT-BLOCK DROP ;OP  $AB OP: -1 OUT-BLOCK DROP ;OP
$B2 OP: 1 IN-BLOCK R.BC 1+ C@ IF R.HL @ 1-W SWAP IO-AGAIN ELSE DROP THEN ;OP
$BA OP: -1 IN-BLOCK R.BC 1+ C@ IF R.HL @ 1+W SWAP IO-AGAIN ELSE DROP THEN ;OP
$B3 OP: 1 OUT-BLOCK R.BC 1+ C@ IF R.BC @ SWAP IO-AGAIN ELSE DROP THEN ;OP
$BB OP: -1 OUT-BLOCK R.BC 1+ C@ IF R.BC @ SWAP IO-AGAIN ELSE DROP THEN ;OP

\ ---- Running
: BOUNDARY ( -- ) \ CYCLES has reached STOP-AT, and not yet RUN-LIMIT
 STOP-UPDATE
 NMI-AT @ CYCLES @ > 0= IF TAKE-NMI STOP-UPDATE EXIT THEN
 IFF1 @ IF INT-FROM @ CYCLES @ > 0= IF
  CYCLES @ INT-UNTIL @ < IF EI-AT @ R.R @ <> IF TAKE-INT STOP-UPDATE EXIT THEN
  ELSE NEVER INT-FROM ! STOP-UPDATE THEN THEN THEN
 HALTED @ IF EVENT-AT HALT-STEPS EXIT THEN
 CYCLES @ STOP-AT @ < 0= IF OPCODE CELLS MAIN-OPS + @ EXECUTE THEN ; \ one instruction after EI
: RUN ( cycle -- ) \ whole instructions and interrupts until CYCLES reaches the given cycle
 RUN-LIMIT!
 BEGIN
  BEGIN CYCLES @ STOP-AT @ < WHILE OPCODE CELLS MAIN-OPS + @ EXECUTE REPEAT
  CYCLES @ RUN-LIMIT @ <
 WHILE BOUNDARY REPEAT ;
: RESET ( -- ) \ the other registers stay
 0 R.PC ! 0 R.I ! 0 R-REG! 0 IFF1 ! 0 IFF2 ! 0 R.IM ! 0 HALTED ! -1 Q-AT ! -1 EI-AT ! -1 P-AT ! 0 R.WZ ! STOP-UPDATE ;
: POWER-ON ( -- )
 0 CYCLES ! 0 R.R ! 65535 AF! 65535 R.SP ! 0 R.BC ! 0 R.DE ! 0 R.HL ! 0 R.IX ! 0 R.IY !
 0 R.AF' ! 0 R.BC' ! 0 R.DE' ! 0 R.HL' ! 255 BUS-BYTE ! NEVER NMI-AT ! NEVER INT-FROM ! NEVER INT-UNTIL !
 0 RUN-LIMIT ! RESET ;
POWER-ON
