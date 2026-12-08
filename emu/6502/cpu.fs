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
TEXT: A-ZP ( -- host ) FETCH RAM +
TEXT: A-ABS ( -- address ) FETCH FETCH 8 LSHIFT OR
TEXT: A-ABSX ( -- address ) A-ABS R.X @ + 65535 AND

\ Values read. +PAGE takes the low byte plus the index, and adds n cycles and one more for a carry.
TEXT: +PAGE ( low n -- low ) OVER 8 RSHIFT + +CY
TEXT: R-IMM ( -- byte ) FETCH 2 +CY
TEXT: R-ZP ( -- byte ) A-ZP C@ 3 +CY
TEXT: R-ABSX ( -- byte ) FETCH R.X @ + 4 +PAGE FETCH 8 LSHIFT + 65535 AND READ
TEXT: R-INDY ( -- byte ) FETCH DUP RAM + C@ R.Y @ + 5 +PAGE SWAP 1+ 255 AND RAM + C@ 8 LSHIFT + 65535 AND READ

\ Values written
TEXT: W-ZP ( byte -- ) A-ZP C! 3 +CY
TEXT: W-ABSX ( byte -- ) A-ABSX 5 +CY WRITE

\ Operations on a value
TEXT: >NZ ( byte -- ) F.NZ !
TEXT: >A ( byte -- ) DUP R.A ! >NZ
TEXT: >X ( byte -- ) DUP R.X ! >NZ
TEXT: >Y ( byte -- ) DUP R.Y ! >NZ
TEXT: ADC ( byte -- ) DUP R.A @ + F.C @ + DUP 8 RSHIFT F.C ! DUP >R XOR R.A @ R@ XOR AND 7 RSHIFT 1 AND F.V ! R> 255 AND >A
TEXT: COMPARE-WITH ( byte register -- ) SWAP - DUP 0< 1+ F.C ! 255 AND >NZ
TEXT: ASL ( byte -- byte ) DUP 7 RSHIFT F.C ! 2* 255 AND

: BRANCH ( flag -- ) \ two cycles, three when taken, four when taken to another page
 FETCH SWAP IF DUP 128 AND 2* - R.PC @ TUCK + DUP R.PC ! XOR 256 AND IF 4 ELSE 3 THEN ELSE DROP 2 THEN +CY ;
TEXT: Z? ( -- flag ) F.NZ @ 255 AND 0=

\ Anything without a definition: PC stays at the opcode.
-4500 CONSTANT BAD-OPCODE
: UNDEFINED ( -- ) R.PC @ 1- 65535 AND R.PC ! BAD-OPCODE THROW ;
: NO-OPCODES ( -- ) 256 0 DO ['] UNDEFINED OPCODES I CELLS + ! LOOP ;
NO-OPCODES

\ Sigma does not compile :NONAME into another word, so it is evaluated
: OP: ( opcode -- opcode xt ) S" :NONAME" EVALUATE ;
: ;OP ( opcode xt -- ) POSTPONE ; SWAP CELLS OPCODES + ! ; IMMEDIATE

$0A OP: R.A @ ASL >A 2 +CY ;OP
$18 OP: 0 F.C ! 2 +CY ;OP
\ JSR reads the high byte after the pushes
$20 OP: FETCH R.PC @ DUP 8 RSHIFT PUSH PUSH FETCH 8 LSHIFT OR R.PC ! 6 +CY ;OP
$29 OP: R-IMM R.A @ AND >A ;OP
$45 OP: R-ZP R.A @ XOR >A ;OP
$48 OP: R.A @ PUSH 3 +CY ;OP
$4C OP: A-ABS R.PC ! 3 +CY ;OP
$60 OP: PULL PULL 8 LSHIFT OR 1+ R.PC ! 6 +CY ;OP
$65 OP: R-ZP ADC ;OP
$68 OP: PULL >A 4 +CY ;OP
$85 OP: R.A @ W-ZP ;OP
$9D OP: R.A @ W-ABSX ;OP
$A2 OP: R-IMM >X ;OP
$A4 OP: R-ZP >Y ;OP
$A5 OP: R-ZP >A ;OP
$A9 OP: R-IMM >A ;OP
$B1 OP: R-INDY >A ;OP
$BD OP: R-ABSX >A ;OP
$C0 OP: R-IMM R.Y @ COMPARE-WITH ;OP
$C6 OP: A-ZP DUP C@ 1- 255 AND DUP >NZ SWAP C! 5 +CY ;OP
$D0 OP: Z? 0= BRANCH ;OP
$E6 OP: A-ZP DUP C@ 1+ 255 AND DUP >NZ SWAP C! 5 +CY ;OP
$E8 OP: R.X @ 1+ 255 AND >X 2 +CY ;OP
$F0 OP: Z? BRANCH ;OP

: RUN ( cycle -- ) \ whole instructions until CYCLES reaches the given cycle
 RUN-LIMIT ! BEGIN CYCLES @ RUN-LIMIT @ < WHILE FETCH CELLS OPCODES + @ EXECUTE REPEAT ;
