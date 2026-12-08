\ 6502 instructions. One word for each opcode, put together from texts while this file loads.
VARIABLE R.A VARIABLE R.X VARIABLE R.Y VARIABLE R.S
VARIABLE R.PC       \ may be 65536 or a little more inside a run; PC@ gives 16 bits
VARIABLE F.C VARIABLE F.V VARIABLE F.I VARIABLE F.D \ 0 or 1
VARIABLE F.NZ       \ last result: Z when bits 0-7 are 0, N when bit 7 or 8 is set
VARIABLE CYCLES     \ cycles since the start
VARIABLE RUN-LIMIT  \ RUN returns at the first instruction end at or after this cycle
CREATE OPCODES 256 CELLS ALLOT

: PC@ ( -- address ) R.PC @ 65535 AND ;

\ TEXT: name text   defines a word that compiles the text in place, without a call.
: TEXT: ( "name" "text" -- )
 CREATE IMMEDIATE 0 PARSE DUP , HERE SWAP DUP ALLOT MOVE ALIGN DOES> DUP CELL+ SWAP @ EVALUATE ;

TEXT: FETCH ( -- byte ) R.PC @ DUP 1+ R.PC ! 65535 AND DUP 8 RSHIFT CELLS READ-PAGES + @ DUP IF + C@ ELSE DROP IO-READ-XT @ EXECUTE THEN
TEXT: +CY ( n -- ) CYCLES +!
TEXT: PUSH ( byte -- ) R.S @ RAM 256 + + C! R.S @ 1- 255 AND R.S !
TEXT: PULL ( -- byte ) R.S @ 1+ 255 AND DUP R.S ! RAM 256 + + C@

\ Addresses. The cycles of an instruction are added before its last access, so an I/O word
\ finds in CYCLES the end of the instruction, and the access is in the cycle before.
\ Zero page addresses are host addresses in RAM; the others go through READ and WRITE.
TEXT: A-ZP ( -- host ) FETCH RAM +
TEXT: A-ZPX ( -- host ) FETCH R.X @ + 255 AND RAM +
TEXT: A-ZPY ( -- host ) FETCH R.Y @ + 255 AND RAM +
TEXT: A-ABS ( -- address ) FETCH FETCH 8 LSHIFT OR
TEXT: A-ABSX ( -- address ) A-ABS R.X @ + 65535 AND
TEXT: A-ABSY ( -- address ) A-ABS R.Y @ + 65535 AND
TEXT: POINTER ( zp -- low high ) DUP RAM + C@ SWAP 1+ 255 AND RAM + C@
TEXT: A-INDX ( -- address ) FETCH R.X @ + 255 AND POINTER 8 LSHIFT OR
TEXT: A-INDY ( -- address ) FETCH POINTER 8 LSHIFT OR R.Y @ + 65535 AND

\ Values read. +PAGE takes the low byte plus the index, and adds n cycles and one more for a carry.
TEXT: +PAGE ( low n -- low ) OVER 8 RSHIFT + +CY
TEXT: R-IMM ( -- byte ) FETCH 2 +CY
TEXT: R-ZP ( -- byte ) A-ZP C@ 3 +CY
TEXT: R-ZPX ( -- byte ) A-ZPX C@ 4 +CY
TEXT: R-ZPY ( -- byte ) A-ZPY C@ 4 +CY
TEXT: R-ABS ( -- byte ) A-ABS 4 +CY READ
TEXT: R-ABSX ( -- byte ) FETCH R.X @ + 4 +PAGE FETCH 8 LSHIFT + 65535 AND READ
TEXT: R-ABSY ( -- byte ) FETCH R.Y @ + 4 +PAGE FETCH 8 LSHIFT + 65535 AND READ
TEXT: R-INDX ( -- byte ) A-INDX 6 +CY READ
TEXT: R-INDY ( -- byte ) FETCH DUP RAM + C@ R.Y @ + 5 +PAGE SWAP 1+ 255 AND RAM + C@ 8 LSHIFT + 65535 AND READ

\ Values written
TEXT: W-ZP ( byte -- ) A-ZP C! 3 +CY
TEXT: W-ZPX ( byte -- ) A-ZPX C! 4 +CY
TEXT: W-ZPY ( byte -- ) A-ZPY C! 4 +CY
TEXT: W-ABS ( byte -- ) A-ABS 4 +CY WRITE
TEXT: W-ABSX ( byte -- ) A-ABSX 5 +CY WRITE
TEXT: W-ABSY ( byte -- ) A-ABSY 5 +CY WRITE
TEXT: W-INDX ( byte -- ) A-INDX 6 +CY WRITE
TEXT: W-INDY ( byte -- ) A-INDY 6 +CY WRITE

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

: BRANCH ( flag -- ) \ two cycles, three when taken, four when taken to another page
 FETCH SWAP IF DUP 128 AND 2* - R.PC @ TUCK + DUP R.PC ! XOR 256 AND IF 4 ELSE 3 THEN ELSE DROP 2 THEN +CY ;
TEXT: PUSH-PC ( address -- ) DUP 8 RSHIFT PUSH PUSH
TEXT: PULL-PC ( -- address ) PULL PULL 8 LSHIFT OR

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
 S" $0E +OP: A-ABS 6 +CY DUP READ OPERATION DUP >NZ SWAP WRITE ;OP" EVALUATE
 S" $1E +OP: A-ABSX 7 +CY DUP READ OPERATION DUP >NZ SWAP WRITE ;OP" EVALUATE ;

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
$18 OP: 0 F.C ! 2 +CY ;OP  $38 OP: 1 F.C ! 2 +CY ;OP  $58 OP: 0 F.I ! 2 +CY ;OP  $78 OP: 1 F.I ! 2 +CY ;OP
$B8 OP: 0 F.V ! 2 +CY ;OP  $D8 OP: 0 F.D ! 2 +CY ;OP  $F8 OP: 1 F.D ! 2 +CY ;OP  $EA OP: 2 +CY ;OP

\ Branches: BPL BMI BVC BVS BCC BCS BNE BEQ
$10 OP: N? 0= BRANCH ;OP    $30 OP: N? BRANCH ;OP     $50 OP: F.V @ 0= BRANCH ;OP  $70 OP: F.V @ BRANCH ;OP
$90 OP: F.C @ 0= BRANCH ;OP  $B0 OP: F.C @ BRANCH ;OP  $D0 OP: Z? 0= BRANCH ;OP     $F0 OP: Z? BRANCH ;OP

\ Stack: PHA PLA PHP PLP
$48 OP: R.A @ PUSH 3 +CY ;OP  $68 OP: PULL >A 4 +CY ;OP  $08 OP: P@ 16 OR PUSH 3 +CY ;OP  $28 OP: PULL P! 4 +CY ;OP

\ Jumps. JSR reads the high byte after the pushes. JMP (a) does not carry into the high byte of a.
$4C OP: A-ABS R.PC ! 3 +CY ;OP
$6C OP: A-ABS DUP READ SWAP DUP 1+ 255 AND SWAP 65280 AND OR 5 +CY READ 8 LSHIFT OR R.PC ! ;OP
$20 OP: FETCH R.PC @ PUSH-PC FETCH 8 LSHIFT OR R.PC ! 6 +CY ;OP
$60 OP: PULL-PC 1+ R.PC ! 6 +CY ;OP
$40 OP: PULL P! PULL-PC R.PC ! 6 +CY ;OP
$00 OP: R.PC @ 1+ PUSH-PC P@ 16 OR PUSH 1 F.I ! 65534 READ 7 +CY 65535 READ 8 LSHIFT OR R.PC ! ;OP

: RUN ( cycle -- ) \ whole instructions until CYCLES reaches the given cycle
 RUN-LIMIT ! BEGIN CYCLES @ RUN-LIMIT @ < WHILE FETCH CELLS OPCODES + @ EXECUTE REPEAT ;
