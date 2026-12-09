\ 6502 instructions. One word for each opcode, put together from texts while this file loads.
VARIABLE R.A VARIABLE R.X VARIABLE R.Y VARIABLE R.S
VARIABLE R.PC       \ may be 65536 or a little more inside a run; PC@ gives 16 bits
VARIABLE F.C VARIABLE F.V VARIABLE F.I VARIABLE F.D \ 0 or 1
VARIABLE F.NZ       \ last result: Z when bits 0-7 are 0, N when bit 7 or 8 is set
CREATE OPCODES 256 CELLS ALLOT

: PC@ ( -- address ) R.PC @ 65535 AND ;

\ TEXT: name text   defines a word that compiles the text in place, without a call.
: TEXT: ( "name" "text" -- )
 CREATE IMMEDIATE 0 PARSE DUP , HERE SWAP DUP ALLOT MOVE ALIGN DOES> DUP CELL+ SWAP @ EVALUATE ;

\ Bytes of the instruction. The number after ELSE DROP gives the cycle when the byte comes from I/O.
\ Not done: the reads of instruction bytes that the CPU discards (the byte after a one-byte
\ instruction, after a taken branch, in RTS and at an interrupt). Only code inside I/O pages could notice.
TEXT: NEXT-BYTE ( -- address entry entry ) R.PC @ DUP 1+ R.PC ! 65535 AND DUP 8 RSHIFT CELLS READ-PAGES + @ DUP
TEXT: FETCH-OPCODE ( -- byte ) NEXT-BYTE IF + C@ ELSE DROP 0 IO-READ THEN
TEXT: FETCH ( -- byte ) NEXT-BYTE IF + C@ ELSE DROP -1 IO-READ THEN
TEXT: FETCH-2 ( -- byte ) NEXT-BYTE IF + C@ ELSE DROP -2 IO-READ THEN
TEXT: FETCH-5 ( -- byte ) NEXT-BYTE IF + C@ ELSE DROP -5 IO-READ THEN
TEXT: +CY ( n -- ) CYCLES +!
TEXT: PUSH ( byte -- ) R.S @ RAM 256 + + C! R.S @ 1- 255 AND R.S !
TEXT: PULL ( -- byte ) R.S @ 1+ 255 AND DUP R.S ! RAM 256 + + C@

\ Addresses. Zero page addresses are host addresses in RAM; the others go through the words of bus.fs.
TEXT: A-ZP ( -- host ) FETCH RAM +
TEXT: A-ZPX ( -- host ) FETCH R.X @ + 255 AND RAM +
TEXT: A-ZPY ( -- host ) FETCH R.Y @ + 255 AND RAM +
TEXT: A-ABS ( -- address ) FETCH FETCH-2 8 LSHIFT OR
TEXT: POINTER ( zp -- low high ) DUP RAM + C@ SWAP 1+ 255 AND RAM + C@
TEXT: A-INDX ( -- address ) FETCH R.X @ + 255 AND POINTER 8 LSHIFT OR
TEXT: I-ABSX ( -- low high ) FETCH R.X @ + FETCH-2 8 LSHIFT
TEXT: I-ABSY ( -- low high ) FETCH R.Y @ + FETCH-2 8 LSHIFT
TEXT: I-INDY ( -- low high ) FETCH DUP RAM + C@ R.Y @ + SWAP 1+ 255 AND RAM + C@ 8 LSHIFT

\ Values read. The cycles are added before the access, see bus.fs.
TEXT: READ-INDEXED ( low high -- byte ) OVER 255 > IF CROSSED THEN + 65535 AND READ
TEXT: R-IMM ( -- byte ) FETCH 2 +CY
TEXT: R-ZP ( -- byte ) A-ZP C@ 3 +CY
TEXT: R-ZPX ( -- byte ) A-ZPX C@ 4 +CY
TEXT: R-ZPY ( -- byte ) A-ZPY C@ 4 +CY
TEXT: R-ABS ( -- byte ) A-ABS 4 +CY READ
TEXT: R-ABSX ( -- byte ) I-ABSX 4 +CY READ-INDEXED
TEXT: R-ABSY ( -- byte ) I-ABSY 4 +CY READ-INDEXED
TEXT: R-INDX ( -- byte ) A-INDX 6 +CY READ
TEXT: R-INDY ( -- byte ) I-INDY 5 +CY READ-INDEXED

\ Values written
TEXT: W-ZP ( byte -- ) A-ZP C! 3 +CY
TEXT: W-ZPX ( byte -- ) A-ZPX C! 4 +CY
TEXT: W-ZPY ( byte -- ) A-ZPY C! 4 +CY
TEXT: W-ABS ( byte -- ) A-ABS 4 +CY WRITE
TEXT: W-ABSX ( byte -- ) I-ABSX 5 +CY WRITE-INDEXED
TEXT: W-ABSY ( byte -- ) I-ABSY 5 +CY WRITE-INDEXED
TEXT: W-INDX ( byte -- ) A-INDX 6 +CY WRITE
TEXT: W-INDY ( byte -- ) I-INDY 6 +CY WRITE-INDEXED

\ Flags and registers
TEXT: >NZ ( byte -- ) F.NZ !
TEXT: >A ( byte -- ) DUP R.A ! >NZ
TEXT: >X ( byte -- ) DUP R.X ! >NZ
TEXT: >Y ( byte -- ) DUP R.Y ! >NZ
TEXT: Z? ( -- flag ) F.NZ @ 255 AND 0=
TEXT: N? ( -- n ) F.NZ @ 384 AND
: P@ ( -- byte ) \ bit 5 is always 1; bit 4 (B) exists only in the byte that PHP and BRK push
 F.C @ Z? 2 AND OR F.I @ 2 LSHIFT OR F.D @ 3 LSHIFT OR 32 OR F.V @ 6 LSHIFT OR N? IF 128 OR THEN ;
: P! ( byte -- )
 DUP 1 AND F.C ! DUP 2 RSHIFT 1 AND F.I ! DUP 3 RSHIFT 1 AND F.D ! DUP 6 RSHIFT 1 AND F.V !
 DUP 128 AND 2* SWAP 2 AND 0= 1 AND OR F.NZ ! ;

\ Operations that take a value
TEXT: ORA ( byte -- ) R.A @ OR >A
TEXT: AND-A ( byte -- ) R.A @ AND >A
TEXT: EOR ( byte -- ) R.A @ XOR >A
TEXT: ADC ( byte -- ) DUP R.A @ + F.C @ + DUP 8 RSHIFT F.C ! DUP >R XOR R.A @ R@ XOR AND 7 RSHIFT 1 AND F.V ! R> 255 AND >A
TEXT: SBC ( byte -- ) 255 XOR ADC
TEXT: COMPARE-WITH ( byte register -- ) SWAP - DUP 0< 1+ F.C ! 255 AND >NZ
TEXT: CMP ( byte -- ) R.A @ COMPARE-WITH
TEXT: CPX ( byte -- ) R.X @ COMPARE-WITH
TEXT: CPY ( byte -- ) R.Y @ COMPARE-WITH
TEXT: BIT ( byte -- ) DUP 6 RSHIFT 1 AND F.V ! DUP 128 AND 2* SWAP R.A @ AND OR >NZ

\ Operations that change a value
TEXT: ASL ( byte -- byte ) DUP 7 RSHIFT F.C ! 2* 255 AND
TEXT: ROL-C ( byte -- byte ) 2* F.C @ OR DUP 8 RSHIFT F.C ! 255 AND
TEXT: LSR ( byte -- byte ) DUP 1 AND F.C ! 1 RSHIFT
TEXT: ROR-C ( byte -- byte ) F.C @ 8 LSHIFT OR DUP 1 AND F.C ! 1 RSHIFT
TEXT: INC-M ( byte -- byte ) 1+ 255 AND
TEXT: DEC-M ( byte -- byte ) 1- 255 AND

TEXT: PUSH-PC ( address -- ) DUP 8 RSHIFT PUSH PUSH
TEXT: PULL-PC ( -- address ) PULL PULL 8 LSHIFT OR

\ Interrupts. The CPU looks at the lines in the cycle before the last one of an instruction, so a line
\ that becomes active in cycle t is served after the first instruction that ends at t+2 or later.
\ NMI-DUE and IRQ-DUE hold that end. RUN compares CYCLES with one number only, STOP-AT.
\ Devices set an interrupt in advance, or from their I/O word with IO-CYCLE. IRQ-CLEAR works at once.
1 62 LSHIFT CONSTANT NEVER
VARIABLE RUN-LIMIT VARIABLE STOP-AT
VARIABLE NMI-AT    \ cycle of the edge that is not served yet, or NEVER
VARIABLE IRQ-AT    \ the line is active from this cycle, or NEVER
VARIABLE NMI-DUE VARIABLE IRQ-DUE \ 0 in IRQ-DUE: seen before a STALL, nothing takes it back
VARIABLE NMI-FROM VARIABLE IRQ-FROM \ not served before this end of an instruction
: STOP-UPDATE ( -- ) RUN-LIMIT @ NMI-DUE @ MIN IRQ-DUE @ MIN STOP-AT ! ;
: NMI-UPDATE ( -- ) NMI-AT @ 2 + NMI-FROM @ MAX NMI-DUE ! STOP-UPDATE ;
: IRQ-UPDATE ( -- ) F.I @ IF NEVER ELSE IRQ-AT @ 2 + IRQ-FROM @ MAX THEN IRQ-DUE ! STOP-UPDATE ;
: NMI-SET ( cycle -- ) NMI-AT @ MIN NMI-AT ! NMI-UPDATE ; \ one edge at a time: the next after this one is served
: NMI-CANCEL ( cycle -- ) NMI-AT @ > 0= IF NEVER NMI-AT ! NMI-UPDATE THEN ; \ drops an edge at or after this cycle
: IRQ-SET ( cycle -- ) IRQ-AT @ MIN IRQ-AT ! IRQ-DUE @ CYCLES @ > IF IRQ-UPDATE THEN ; \ one that is due stays
: IRQ-CLEAR ( cycle -- ) \ inactive from this cycle; too late for an instruction that has looked before it
 \ For data accesses and between runs, not for an I/O read that fetches an instruction byte.
 NEVER IRQ-AT ! IRQ-DUE @ 0= IF DROP EXIT THEN
 CYCLES @ 1- < IRQ-DUE @ CYCLES @ > OR IF NEVER IRQ-DUE ! STOP-UPDATE THEN ;
: RUN-LIMIT! ( cycle -- ) RUN-LIMIT ! STOP-UPDATE ; \ a device may shorten the run

\ The CPU stands still after the instruction that is running, as for the sprite DMA of the NES. It has
\ looked at the lines before, so what comes meanwhile waits for one more instruction.
\ Call it from the I/O word of the last access, where IO-CYCLE is CYCLES - 1.
: STALL ( cycles -- )
 CYCLES @ SWAP CYCLES +!
 DUP NMI-DUE @ < IF CYCLES @ 1+ NMI-FROM ! NMI-UPDATE THEN
 IRQ-DUE @ < IF CYCLES @ 1+ IRQ-FROM ! IRQ-UPDATE ELSE 0 IRQ-DUE ! STOP-UPDATE THEN ;

\ CLI, SEI and PLP change I after the CPU has looked: the old I counts once more.
: I-LATE! ( 0|1 -- )
 DUP F.I @ = IF DROP EXIT THEN DUP F.I !
 IF IRQ-DUE @ CYCLES @ > IF NEVER IRQ-DUE ! STOP-UPDATE THEN ELSE CYCLES @ 1+ IRQ-FROM ! IRQ-UPDATE THEN ;

\ BRK, IRQ and NMI after their 7 cycles were added. An NMI in the first four cycles takes the vector
\ of any of them. The CPU does not look at the lines here, so one instruction of the handler runs first.
: INTERRUPT ( p -- )
 R.PC @ PUSH-PC PUSH 1 F.I ! IRQ-UPDATE
 NMI-AT @ CYCLES @ 4 - > IF 65534 ELSE NEVER NMI-AT ! 65530 THEN
 CYCLES @ 1+ NMI-FROM ! NMI-UPDATE
 DUP 2 READ-BACK SWAP 1+ READ 8 LSHIFT OR R.PC ! ;
: RESET ( -- ) \ A, X, Y, the other flags and the IRQ line stay; an NMI edge is forgotten
 R.S @ 3 - 255 AND R.S ! 1 F.I ! 7 +CY 0 NMI-FROM ! NEVER NMI-AT ! NMI-UPDATE IRQ-UPDATE
 65532 2 READ-BACK 65533 READ 8 LSHIFT OR R.PC ! ;
: POWER-ON ( -- ) 0 R.A ! 0 R.X ! 0 R.Y ! 0 R.S ! 32 P! 0 CYCLES ! 0 IRQ-FROM ! NEVER IRQ-AT ! RESET ;

\ A taken branch inside a page looks at the lines one cycle earlier than other instructions.
: BRANCH-LATE ( -- )
 NMI-DUE @ CYCLES @ = IF CYCLES @ 1+ NMI-FROM ! NMI-UPDATE THEN
 IRQ-DUE @ CYCLES @ = IF CYCLES @ 1+ IRQ-FROM ! IRQ-UPDATE THEN ;
: BRANCH ( flag -- ) \ two cycles, three when taken, four when taken to another page
 FETCH SWAP IF
  DUP 128 AND 2* - R.PC @ TUCK + DUP R.PC ! XOR 256 AND
  IF 4 +CY ELSE 3 +CY CYCLES @ STOP-AT @ < 0= IF BRANCH-LATE THEN THEN
 ELSE DROP 2 +CY THEN ;

\ Anything without a definition: PC stays at the opcode.
-4500 CONSTANT BAD-OPCODE
: UNDEFINED ( -- ) R.PC @ 1- 65535 AND R.PC ! BAD-OPCODE THROW ;
: NO-OPCODES ( -- ) 256 0 DO ['] UNDEFINED OPCODES I CELLS + ! LOOP ;
NO-OPCODES

\ Sigma does not compile :NONAME into another word, so it is evaluated
: OP: ( opcode -- opcode xt ) S" :NONAME" EVALUATE ;
: ;OP ( opcode xt -- ) POSTPONE ; SWAP CELLS OPCODES + ! ; IMMEDIATE

\ Groups: one operation in all its address modes. OPERATION stands for the name after the group word.
VARIABLE GROUP-BASE CREATE GROUP-NAME 32 ALLOT
: OPERATION ( -- ) GROUP-NAME COUNT EVALUATE ; IMMEDIATE
: GROUP ( base "name" -- ) GROUP-BASE ! PARSE-NAME DUP GROUP-NAME C! GROUP-NAME 1+ SWAP MOVE ;
: +OP: ( offset -- opcode xt ) GROUP-BASE @ + OP: ;
: READ-GROUP ( base "name" -- ) GROUP
 S" $01 +OP: R-INDX OPERATION ;OP  $05 +OP: R-ZP OPERATION ;OP" EVALUATE
 S" $09 +OP: R-IMM OPERATION ;OP   $0D +OP: R-ABS OPERATION ;OP" EVALUATE
 S" $11 +OP: R-INDY OPERATION ;OP  $15 +OP: R-ZPX OPERATION ;OP" EVALUATE
 S" $19 +OP: R-ABSY OPERATION ;OP  $1D +OP: R-ABSX OPERATION ;OP" EVALUATE ;
: CHANGE-GROUP ( base "name" -- ) GROUP
 S" $06 +OP: A-ZP DUP C@ OPERATION DUP >NZ SWAP C! 5 +CY ;OP" EVALUATE
 S" $16 +OP: A-ZPX DUP C@ OPERATION DUP >NZ SWAP C! 6 +CY ;OP" EVALUATE
 S" $0E +OP: A-ABS 6 +CY DUP READ-CHANGE OPERATION DUP >NZ SWAP WRITE ;OP" EVALUATE
 S" $1E +OP: I-ABSX 7 +CY CHANGE-INDEXED DUP READ-CHANGE OPERATION DUP >NZ SWAP WRITE ;OP" EVALUATE ;

$00 READ-GROUP ORA    $20 READ-GROUP AND-A  $40 READ-GROUP EOR  $60 READ-GROUP ADC
$A0 READ-GROUP >A     $C0 READ-GROUP CMP    $E0 READ-GROUP SBC \ >A is LDA
$00 CHANGE-GROUP ASL  $20 CHANGE-GROUP ROL-C  $40 CHANGE-GROUP LSR  $60 CHANGE-GROUP ROR-C
$C0 CHANGE-GROUP DEC-M  $E0 CHANGE-GROUP INC-M

\ Shifts of A
$0A OP: R.A @ ASL >A 2 +CY ;OP  $2A OP: R.A @ ROL-C >A 2 +CY ;OP
$4A OP: R.A @ LSR >A 2 +CY ;OP  $6A OP: R.A @ ROR-C >A 2 +CY ;OP

\ STA, STX, STY
$81 OP: R.A @ W-INDX ;OP  $85 OP: R.A @ W-ZP ;OP    $8D OP: R.A @ W-ABS ;OP   $91 OP: R.A @ W-INDY ;OP
$95 OP: R.A @ W-ZPX ;OP   $99 OP: R.A @ W-ABSY ;OP  $9D OP: R.A @ W-ABSX ;OP
$86 OP: R.X @ W-ZP ;OP    $96 OP: R.X @ W-ZPY ;OP   $8E OP: R.X @ W-ABS ;OP
$84 OP: R.Y @ W-ZP ;OP    $94 OP: R.Y @ W-ZPX ;OP   $8C OP: R.Y @ W-ABS ;OP

\ LDX, LDY, CPX, CPY, BIT
$A2 OP: R-IMM >X ;OP  $A6 OP: R-ZP >X ;OP  $B6 OP: R-ZPY >X ;OP  $AE OP: R-ABS >X ;OP  $BE OP: R-ABSY >X ;OP
$A0 OP: R-IMM >Y ;OP  $A4 OP: R-ZP >Y ;OP  $B4 OP: R-ZPX >Y ;OP  $AC OP: R-ABS >Y ;OP  $BC OP: R-ABSX >Y ;OP
$E0 OP: R-IMM CPX ;OP  $E4 OP: R-ZP CPX ;OP  $EC OP: R-ABS CPX ;OP
$C0 OP: R-IMM CPY ;OP  $C4 OP: R-ZP CPY ;OP  $CC OP: R-ABS CPY ;OP
$24 OP: R-ZP BIT ;OP   $2C OP: R-ABS BIT ;OP

\ Registers: TAX TAY TXA TYA TSX TXS INX INY DEX DEY
$AA OP: R.A @ >X 2 +CY ;OP  $A8 OP: R.A @ >Y 2 +CY ;OP  $8A OP: R.X @ >A 2 +CY ;OP  $98 OP: R.Y @ >A 2 +CY ;OP
$BA OP: R.S @ >X 2 +CY ;OP  $9A OP: R.X @ R.S ! 2 +CY ;OP
$E8 OP: R.X @ INC-M >X 2 +CY ;OP  $C8 OP: R.Y @ INC-M >Y 2 +CY ;OP
$CA OP: R.X @ DEC-M >X 2 +CY ;OP  $88 OP: R.Y @ DEC-M >Y 2 +CY ;OP

\ Flags: CLC SEC CLI SEI CLV CLD SED, and NOP
$18 OP: 0 F.C ! 2 +CY ;OP  $38 OP: 1 F.C ! 2 +CY ;OP  $58 OP: 2 +CY 0 I-LATE! ;OP  $78 OP: 2 +CY 1 I-LATE! ;OP
$B8 OP: 0 F.V ! 2 +CY ;OP  $D8 OP: 0 F.D ! 2 +CY ;OP  $F8 OP: 1 F.D ! 2 +CY ;OP  $EA OP: 2 +CY ;OP

\ Branches: BPL BMI BVC BVS BCC BCS BNE BEQ
$10 OP: N? 0= BRANCH ;OP    $30 OP: N? BRANCH ;OP     $50 OP: F.V @ 0= BRANCH ;OP  $70 OP: F.V @ BRANCH ;OP
$90 OP: F.C @ 0= BRANCH ;OP  $B0 OP: F.C @ BRANCH ;OP  $D0 OP: Z? 0= BRANCH ;OP     $F0 OP: Z? BRANCH ;OP

\ P! changes I at once; PLP puts the old I back first
: PLP ( byte -- ) F.I @ SWAP P! F.I @ SWAP F.I ! I-LATE! ;
\ Stack: PHA PLA PHP PLP
$48 OP: R.A @ PUSH 3 +CY ;OP  $68 OP: PULL >A 4 +CY ;OP  $08 OP: P@ 16 OR PUSH 3 +CY ;OP  $28 OP: PULL 4 +CY PLP ;OP

\ Jumps. JSR reads the high byte after the pushes. JMP (a) does not carry into the high byte of a.
$4C OP: A-ABS R.PC ! 3 +CY ;OP
$6C OP: A-ABS 5 +CY DUP 2 READ-BACK SWAP DUP 1+ 255 AND SWAP 65280 AND OR READ 8 LSHIFT OR R.PC ! ;OP
$20 OP: FETCH R.PC @ PUSH-PC FETCH-5 8 LSHIFT OR R.PC ! 6 +CY ;OP
$60 OP: PULL-PC 1+ R.PC ! 6 +CY ;OP
$40 OP: PULL P! PULL-PC R.PC ! 6 +CY 0 IRQ-FROM ! IRQ-UPDATE ;OP \ the new I counts at once
$00 OP: 1 R.PC +! 7 +CY P@ 16 OR INTERRUPT ;OP

\ ---- Unofficial opcodes that games use. The 12 that stop the CPU (02, 12, ... F2) stay undefined.
\ The unstable ones behave as in the public data SingleStepTests/65x02 (nes6502): the constant of XAA and LXA is $EE.
\ Read, then change memory, then an operation with A: the flags come from that operation.
: COMBO-GROUP ( base "name" -- ) GROUP
 S" $07 +OP: A-ZP DUP C@ OPERATION SWAP C! 5 +CY ;OP  $17 +OP: A-ZPX DUP C@ OPERATION SWAP C! 6 +CY ;OP" EVALUATE
 S" $0F +OP: A-ABS 6 +CY DUP READ-CHANGE OPERATION SWAP WRITE ;OP" EVALUATE
 S" $1F +OP: I-ABSX 7 +CY CHANGE-INDEXED DUP READ-CHANGE OPERATION SWAP WRITE ;OP" EVALUATE
 S" $1B +OP: I-ABSY 7 +CY CHANGE-INDEXED DUP READ-CHANGE OPERATION SWAP WRITE ;OP" EVALUATE
 S" $03 +OP: A-INDX 8 +CY DUP READ-CHANGE OPERATION SWAP WRITE ;OP" EVALUATE
 S" $13 +OP: I-INDY 8 +CY CHANGE-INDEXED DUP READ-CHANGE OPERATION SWAP WRITE ;OP" EVALUATE ;
TEXT: SLO ( byte -- byte ) ASL DUP ORA
TEXT: RLA ( byte -- byte ) ROL-C DUP AND-A
TEXT: SRE ( byte -- byte ) LSR DUP EOR
TEXT: RRA ( byte -- byte ) ROR-C DUP ADC
TEXT: DCP ( byte -- byte ) DEC-M DUP CMP
TEXT: ISC ( byte -- byte ) INC-M DUP SBC
$00 COMBO-GROUP SLO  $20 COMBO-GROUP RLA  $40 COMBO-GROUP SRE  $60 COMBO-GROUP RRA  $C0 COMBO-GROUP DCP  $E0 COMBO-GROUP ISC

\ LAX and SAX
TEXT: LAX ( byte -- ) DUP R.X ! >A
$A7 OP: R-ZP LAX ;OP  $B7 OP: R-ZPY LAX ;OP  $AF OP: R-ABS LAX ;OP  $BF OP: R-ABSY LAX ;OP  $A3 OP: R-INDX LAX ;OP  $B3 OP: R-INDY LAX ;OP
$87 OP: R.A @ R.X @ AND W-ZP ;OP  $97 OP: R.A @ R.X @ AND W-ZPY ;OP  $8F OP: R.A @ R.X @ AND W-ABS ;OP  $83 OP: R.A @ R.X @ AND W-INDX ;OP

\ With an immediate value: SBC, ANC, ALR, ARR, AXS, XAA, LXA
$EB OP: R-IMM SBC ;OP
$0B OP: R-IMM AND-A R.A @ 7 RSHIFT F.C ! ;OP  $2B OP: R-IMM AND-A R.A @ 7 RSHIFT F.C ! ;OP
$4B OP: R-IMM R.A @ AND LSR >A ;OP
$6B OP: R-IMM R.A @ AND ROR-C >A R.A @ DUP 6 RSHIFT 1 AND F.C ! DUP 6 RSHIFT SWAP 5 RSHIFT XOR 1 AND F.V ! ;OP
$CB OP: R-IMM R.A @ R.X @ AND SWAP - DUP 0< 1+ F.C ! 255 AND >X ;OP
$8B OP: R-IMM R.A @ $EE OR R.X @ AND AND >A ;OP
$AB OP: R-IMM R.A @ $EE OR AND LAX ;OP

\ LAS, and the stores that AND the value with the high byte of the address plus 1. When the index carries, that value is the high byte.
$BB OP: R-ABSY R.S @ AND DUP R.S ! LAX ;OP
: SH-STORE ( register low high -- )
 { r low high } r high 8 RSHIFT 1+ AND 255 AND { v }
 low 255 > IF low high NO-CARRY 2 DISCARD-READ 2DROP v v 8 LSHIFT low 255 AND OR WRITE ELSE v low high WRITE-INDEXED THEN ;
$9C OP: R.Y @ I-ABSX 5 +CY SH-STORE ;OP  $9E OP: R.X @ I-ABSY 5 +CY SH-STORE ;OP
$9F OP: R.A @ R.X @ AND I-ABSY 5 +CY SH-STORE ;OP  $93 OP: R.A @ R.X @ AND I-INDY 6 +CY SH-STORE ;OP
$9B OP: R.A @ R.X @ AND DUP R.S ! I-ABSY 5 +CY SH-STORE ;OP

\ NOPs: they read like the instructions in their column
$1A OP: 2 +CY ;OP  $3A OP: 2 +CY ;OP  $5A OP: 2 +CY ;OP  $7A OP: 2 +CY ;OP  $DA OP: 2 +CY ;OP  $FA OP: 2 +CY ;OP
$80 OP: R-IMM DROP ;OP  $82 OP: R-IMM DROP ;OP  $89 OP: R-IMM DROP ;OP  $C2 OP: R-IMM DROP ;OP  $E2 OP: R-IMM DROP ;OP
$04 OP: R-ZP DROP ;OP  $44 OP: R-ZP DROP ;OP  $64 OP: R-ZP DROP ;OP  $0C OP: R-ABS DROP ;OP
$14 OP: R-ZPX DROP ;OP  $34 OP: R-ZPX DROP ;OP  $54 OP: R-ZPX DROP ;OP  $74 OP: R-ZPX DROP ;OP  $D4 OP: R-ZPX DROP ;OP  $F4 OP: R-ZPX DROP ;OP
$1C OP: R-ABSX DROP ;OP  $3C OP: R-ABSX DROP ;OP  $5C OP: R-ABSX DROP ;OP  $7C OP: R-ABSX DROP ;OP  $DC OP: R-ABSX DROP ;OP  $FC OP: R-ABSX DROP ;OP

: RUN ( cycle -- ) \ whole instructions and interrupts until CYCLES reaches the given cycle
 RUN-LIMIT!
 BEGIN
  BEGIN CYCLES @ STOP-AT @ < WHILE FETCH-OPCODE CELLS OPCODES + @ EXECUTE REPEAT
  CYCLES @ RUN-LIMIT @ <
 WHILE 7 +CY P@ INTERRUPT REPEAT ;
POWER-ON
