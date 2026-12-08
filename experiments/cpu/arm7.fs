\ A part of an ARM7TDMI (the CPU of the Game Boy Advance), to measure the speed only (task 1769).
\ ARM and Thumb instructions that compiled C uses, with exact results and flags; no modes, interrupts or exact wait states.
\ Not as on the real chip: stores of R15 (they give + 8, not + 12), block moves with the base in the list or an empty list, programs that
\ run over the end of a memory region, and N and Z both set by a program. Compiled C does none of this.
BASE @ DECIMAL
VOCABULARY ARM7 ALSO ARM7 DEFINITIONS
VARIABLE CYCLES VARIABLE STOP-AT VARIABLE RUN-LIMIT
CREATE REGS 16 CELLS ALLOT REGS 16 CELLS ERASE \ unsigned 32-bit values; while an instruction runs, R15 is its address + 8, or + 4 in Thumb
VARIABLE OP VARIABLE NEXT-PC VARIABLE THUMB
VARIABLE F.C    \ 0 or 1
VARIABLE F.NZ   \ last result: Z when bits 0-31 are 0, N is bit 31
VARIABLE F.VD   \ last sum or difference of signed values: V when the bits 31 and 32 differ
: TEXT: ( "name" "text" -- ) CREATE IMMEDIATE 0 PARSE DUP , HERE SWAP DUP ALLOT MOVE ALIGN DOES> DUP CELL+ SWAP @ EVALUATE ;
TEXT: M32 ( n -- u ) $FFFFFFFF AND

\ ---- Memory: for each value of the address bits 24-31 a host address, a mask for the mirrors, and cycles of an access
CREATE PLACES 256 CELLS ALLOT CREATE MASKS 256 CELLS ALLOT CREATE COSTS 256 CELLS ALLOT
VARIABLE IO-READ-XT  \ ( address size -- value )
VARIABLE IO-WRITE-XT \ ( value address size -- )
VARIABLE CODE-OFFSET \ host address minus guest address where the program runs; a jump sets it
VARIABLE CODE-COST
: PLACE! ( host mask cycles region -- ) CELLS DUP >R COSTS + ! MASKS R@ + ! PLACES R> + ! ;
: NO-MEMORY ( -- ) 256 0 DO 0 0 1 I PLACE! LOOP ; NO-MEMORY
TEXT: HOST ( address -- host | address 0 ) DUP 24 RSHIFT CELLS DUP COSTS + @ CYCLES +! DUP PLACES + @ DUP IF >R MASKS + @ AND R> + ELSE NIP THEN
\ HOST leaves one value for memory, two for I/O; the top is 0 only for I/O
: READ-32 ( address -- u )
 DUP 3 AND IF DUP 3 INVERT AND RECURSE SWAP 3 AND 8 * LROR EXIT THEN HOST DUP IF L@ ELSE DROP 4 IO-READ-XT @ EXECUTE THEN ;
: READ-16 ( address -- u )
 DUP 1 AND IF 1- RECURSE 8 LROR EXIT THEN HOST DUP IF W@ ELSE DROP 2 IO-READ-XT @ EXECUTE THEN ;
: READ-8 ( address -- u ) HOST DUP IF C@ ELSE DROP 1 IO-READ-XT @ EXECUTE THEN ;
: WRITE-32 ( u address -- ) 3 INVERT AND HOST DUP IF L! ELSE DROP 4 IO-WRITE-XT @ EXECUTE THEN ;
: WRITE-16 ( u address -- ) 1 INVERT AND HOST DUP IF W! ELSE DROP 2 IO-WRITE-XT @ EXECUTE THEN ;
: WRITE-8 ( u address -- ) HOST DUP IF C! ELSE DROP 1 IO-WRITE-XT @ EXECUTE THEN ;
: READ-S16 ( address -- u ) DUP 1 AND IF 1- READ-16 8 RSHIFT DUP 128 AND 2* ELSE READ-16 DUP 32768 AND 2* THEN - M32 ;
: READ-S8 ( address -- u ) READ-8 DUP 128 AND 2* - M32 ;
: JUMP ( address -- ) \ the pipeline is filled again: two more fetches
 THUMB @ IF 1 ELSE 3 THEN INVERT AND DUP NEXT-PC !
 DUP 24 RSHIFT CELLS DUP COSTS + @ DUP CODE-COST ! 2* CYCLES +!
 DUP PLACES + @ >R MASKS + @ OVER AND R> + SWAP - CODE-OFFSET ! ;

\ ---- Flags
TEXT: Z? ( -- flag ) F.NZ @ M32 0=
TEXT: N? ( -- n ) F.NZ @ $80000000 AND
TEXT: V? ( -- n ) F.VD @ DUP 1 RSHIFT XOR $80000000 AND
TEXT: LESS? ( -- n ) F.VD @ DUP 1 RSHIFT XOR F.NZ @ XOR $80000000 AND
: ALWAYS ( -- flag ) TRUE ;
: C-EQ Z? ; : C-NE Z? 0= ; : C-CS F.C @ ; : C-CC F.C @ 0= ; : C-MI N? ; : C-PL N? 0= ; : C-VS V? ; : C-VC V? 0= ;
: C-HI F.C @ IF Z? 0= ELSE FALSE THEN ; : C-LS C-HI 0= ; : C-GE LESS? 0= ; : C-LT LESS? ;
: C-GT LESS? IF FALSE ELSE Z? 0= THEN ; : C-LE LESS? IF TRUE ELSE Z? THEN ; : C-NV FALSE ;
CREATE CONDITIONS ' C-EQ , ' C-NE , ' C-CS , ' C-CC , ' C-MI , ' C-PL , ' C-VS , ' C-VC , ' C-HI , ' C-LS , ' C-GE , ' C-LT , ' C-GT , ' C-LE , ' ALWAYS , ' C-NV ,
: FLAGS@ ( -- nzcv ) N? IF 8 ELSE 0 THEN Z? 4 AND OR F.C @ 2* OR V? 0<> 1 AND OR ;
: FLAGS! ( nzcv -- ) DUP 1 AND IF $80000000 ELSE 0 THEN F.VD ! DUP 2/ 1 AND F.C ! 2/ 2/ DUP 2 AND IF $80000000 ELSE 0 THEN SWAP 1 AND 0= 1 AND OR F.NZ ! ; \ N with Z is not kept

\ ---- Operations on two 32-bit values; the ones with a star set the flags
TEXT: >NZ ( u -- u ) DUP F.NZ !
TEXT: SIGNED-2 ( a b -- a b ) L>S SWAP L>S SWAP
TEXT: >NZV ( n -- u ) DUP F.NZ ! DUP F.VD ! M32
TEXT: ADD ( a b -- u ) + M32
TEXT: ADD* ( a b -- u ) 2DUP + 32 RSHIFT F.C ! SIGNED-2 + >NZV
TEXT: SUB ( a b -- u ) - M32
TEXT: SUB* ( a b -- u ) 2DUP < 1+ F.C ! SIGNED-2 - >NZV
TEXT: RSB ( a b -- u ) SWAP - M32
TEXT: RSB* ( a b -- u ) SWAP SUB*
TEXT: ADC ( a b -- u ) + F.C @ + M32
TEXT: ADC* ( a b -- u ) F.C @ >R 2DUP + R@ + 32 RSHIFT F.C ! SIGNED-2 + R> + >NZV
TEXT: SBC ( a b -- u ) - F.C @ + 1- M32
TEXT: SBC* ( a b -- u ) F.C @ 1- >R 2DUP - R@ + 0< 1+ F.C ! SIGNED-2 - R> + >NZV
TEXT: RSC ( a b -- u ) SWAP SBC
TEXT: RSC* ( a b -- u ) SWAP SBC*
TEXT: ANDS ( a b -- u ) AND
TEXT: EOR ( a b -- u ) XOR
TEXT: ORR ( a b -- u ) OR
TEXT: BIC ( a b -- u ) INVERT AND
TEXT: MOV ( a b -- u ) NIP
TEXT: MVN ( a b -- u ) NIP INVERT M32

\ ---- ARM. Register numbers come from OP; the shift by 3 for cells is part of the field extraction.
TEXT: RN@ ( -- u ) OP @ 13 RSHIFT 120 AND REGS + @
TEXT: RN! ( u -- ) OP @ 13 RSHIFT 120 AND REGS + !
TEXT: RM@ ( -- u ) OP @ 15 AND CELLS REGS + @
TEXT: RD@ ( -- u ) OP @ 9 RSHIFT 120 AND REGS + @
TEXT: RD! ( u -- ) OP @ 9 RSHIFT 120 AND DUP 120 = IF DROP JUMP ELSE REGS + ! THEN
TEXT: AMOUNT ( -- 0-31 ) OP @ 7 RSHIFT 31 AND
TEXT: AMOUNT-32 ( -- 1-32 ) AMOUNT 1- 31 AND 1+
\ The second operand, and the same with the carry of the shifter
TEXT: I-IMM ( -- u ) OP @ 255 AND OP @ 7 RSHIFT 30 AND LROR
TEXT: I-LSL ( -- u ) RM@ AMOUNT LSHIFT M32
TEXT: I-LSR ( -- u ) RM@ AMOUNT-32 RSHIFT
TEXT: I-ASR ( -- u ) RM@ L>S AMOUNT-32 ARSHIFT M32
TEXT: I-ROR ( -- u ) AMOUNT ?DUP IF RM@ SWAP LROR ELSE RM@ 1 RSHIFT F.C @ 31 LSHIFT OR THEN
TEXT: I-IMM* ( -- u ) I-IMM OP @ $F00 AND IF DUP 31 RSHIFT F.C ! THEN
TEXT: I-LSL* ( -- u ) RM@ AMOUNT ?DUP IF LSHIFT DUP 32 RSHIFT 1 AND F.C ! M32 THEN
TEXT: I-LSR* ( -- u ) RM@ AMOUNT-32 1- RSHIFT DUP 1 AND F.C ! 1 RSHIFT
TEXT: I-ASR* ( -- u ) RM@ L>S AMOUNT-32 1- ARSHIFT DUP 1 AND F.C ! 2/ M32
TEXT: I-ROR* ( -- u ) AMOUNT ?DUP IF RM@ SWAP LROR DUP 31 RSHIFT F.C ! ELSE RM@ DUP 1 RSHIFT F.C @ 31 LSHIFT OR SWAP 1 AND F.C ! THEN

CREATE ARM-OPS 4096 CELLS ALLOT CREATE THUMB-OPS 1024 CELLS ALLOT
: NOT-THERE ( -- ) -4500 THROW ;
: NO-OPS ( table count -- ) 0 DO ['] NOT-THERE OVER I CELLS + ! LOOP DROP ;
ARM-OPS 4096 NO-OPS THUMB-OPS 1024 NO-OPS

\ Words are made from texts that are put together in LINE-TEXT
CREATE LINE-TEXT 512 ALLOT VARIABLE LINE#
: +T ( c-addr u -- ) TUCK LINE-TEXT LINE# @ + SWAP MOVE LINE# +! BL LINE-TEXT LINE# @ + C! 1 LINE# +! ;
: NEW ( -- ) 0 LINE# ! S" :NONAME" +T ;
: MADE ( -- xt ) S" ;" +T LINE-TEXT LINE# @ EVALUATE ;
: NAME ( n c-addr width -- c-addr u ) ROT OVER * ROT + SWAP -TRAILING ; \ the n-th name in a table
: NAMES ( -- c-addr ) S" ANDSEOR SUB RSB ADD ADC SBC RSC ANDSEOR SUB ADD ORR MOV BIC MVN " DROP ;
: SHIFTS ( -- c-addr ) S" I-LSLI-LSRI-ASRI-RORI-IMM" DROP ;
: ARITHMETIC? ( operation -- flag ) DUP 2 8 WITHIN SWAP 10 12 WITHIN OR ;
: STAR ( -- ) -1 LINE# +! S" *" +T ;
: DATA-WORD { operation s form -- xt } \ form: LSL LSR ASR ROR immediate
 operation 8 12 WITHIN { compare? -- } operation ARITHMETIC? { sum? -- }
 NEW operation 13 AND 13 = IF S" 0" ELSE S" RN@" THEN +T form SHIFTS 5 NAME +T s sum? 0= AND IF STAR THEN
 operation NAMES 4 NAME +T s IF sum? IF STAR ELSE S" >NZ" +T THEN THEN compare? IF S" DROP" ELSE S" RD!" THEN +T MADE ;
: DATA-OPS ( -- )
 16 0 DO 2 0 DO J 8 12 WITHIN I 0= AND 0= IF 5 0 DO
  K J 0<> I DATA-WORD K 2* J + 4 LSHIFT I 4 = IF $200 OR 16 0 DO 2DUP I OR CELLS ARM-OPS + ! LOOP
  ELSE I 2* OR 2DUP CELLS ARM-OPS + ! 8 OR 2DUP CELLS ARM-OPS + ! THEN 2DROP LOOP THEN LOOP LOOP ;
DATA-OPS

\ LDR STR LDRB STRB: register or immediate, up or down, after / before / before with write-back. LDRH STRH LDRSB LDRSH in the same way.
TEXT: O-IMM ( -- u ) OP @ 4095 AND
TEXT: O-IMM8 ( -- u ) OP @ 15 AND OP @ 4 RSHIFT 240 AND OR
\ A load writes the base first, so that the loaded value wins
: MOVE-WORD { offset u up? before? back? load? access u2 -- xt }
 NEW load? 0= IF S" RD@" +T THEN S" RN@" +T
 before? IF offset u +T up? IF S" + M32" ELSE S" - M32" THEN +T back? IF S" DUP RN!" +T THEN
 ELSE S" DUP" +T offset u +T up? IF S" + M32 RN!" ELSE S" - M32 RN!" THEN +T THEN
 access u2 +T load? IF S" 1 CYCLES +! RD!" +T THEN MADE ;
: ACCESS ( load? byte? -- c-addr u ) IF IF S" READ-8" ELSE S" WRITE-8" THEN ELSE IF S" READ-32" ELSE S" WRITE-32" THEN THEN ;
: BITS { n -- up? before? back? load? } n 8 AND 0<> n 16 AND 0<> n 2 AND 0<> n 1 AND 0<> ; \ P 16, U 8, B 4, W 2, L 1
: MODE? ( n -- flag ) 18 AND 2 <> ; \ no user-mode forms
: MOVE-OPS ( -- )
 32 0 DO I MODE? IF
  S" O-IMM" I BITS I 1 AND I 4 AND ACCESS MOVE-WORD 16 0 DO DUP J $40 OR 4 LSHIFT I OR CELLS ARM-OPS + ! LOOP DROP
  4 0 DO I SHIFTS 5 NAME J BITS J 1 AND J 4 AND ACCESS MOVE-WORD J $60 OR 4 LSHIFT I 2* OR CELLS ARM-OPS + 2DUP ! 64 + ! LOOP
 THEN LOOP ;
MOVE-OPS
: HALF-WORD { n access u low -- } \ bit 4 of n chooses the immediate form
 n 4 AND IF S" O-IMM8" ELSE S" RM@" THEN n BITS access u MOVE-WORD n 4 LSHIFT low OR CELLS ARM-OPS + ! ;
: HALF-OPS ( -- )
 32 0 DO I MODE? IF I 1 AND IF I S" READ-16" 11 HALF-WORD I S" READ-S8" 13 HALF-WORD I S" READ-S16" 15 HALF-WORD ELSE I S" WRITE-16" 11 HALF-WORD THEN THEN LOOP ;
HALF-OPS

\ LDM and STM: the lowest register is at the lowest address
: ONES ( u -- n ) 0 SWAP BEGIN DUP WHILE DUP 1- AND SWAP 1+ SWAP REPEAT DROP ;
: LOAD-LIST ( list address -- ) 3 INVERT AND { list at -- } 1 CYCLES +! \ not turned as by LDR
 BEGIN list WHILE at READ-32 list CTZ DUP 15 = IF DROP JUMP ELSE CELLS REGS + ! THEN at 4 + TO at list DUP 1- AND TO list REPEAT ;
: STORE-LIST { list at -- } BEGIN list WHILE list CTZ CELLS REGS + @ at WRITE-32 at 4 + TO at list DUP 1- AND TO list REPEAT ;
: LIST-ARM ( -- )
 OP @ 65535 AND DUP ONES 4 * RN@ { list size base -- }
 OP @ $800000 AND IF base OP @ $1000000 AND IF 4 + THEN base size + ELSE base size - OP @ $1000000 AND 0= IF 4 + THEN base size - THEN M32 { at after -- }
 OP @ $100000 AND IF OP @ $200000 AND IF after RN! THEN list at LOAD-LIST ELSE list at STORE-LIST OP @ $200000 AND IF after RN! THEN THEN ;
: MANY ( xt first count step -- ) { xt first count step -- } count 0 DO xt first I step * + CELLS ARM-OPS + ! LOOP ;
' LIST-ARM $800 512 1 MANY
TEXT: OFFSET-24 ( -- n ) OP @ 40 LSHIFT 38 ARSHIFT
: B-ARM ( -- ) OFFSET-24 [ REGS 15 CELLS + ] LITERAL @ + M32 JUMP ; ' B-ARM $A00 256 1 MANY
: BL-ARM ( -- ) NEXT-PC @ [ REGS 14 CELLS + ] LITERAL ! B-ARM ; ' BL-ARM $B00 256 1 MANY
: TO-MODE ( address -- ) DUP 1 AND DUP THUMB @ <> IF 0 STOP-AT ! THEN THUMB ! JUMP ;
: BX-ARM ( -- ) RM@ TO-MODE ; ' BX-ARM $121 1 1 MANY
\ RN is the target of MUL, RD the number to add, and the other factor is in the bits 8-11
TEXT: RS@ ( -- u ) OP @ 5 RSHIFT 120 AND REGS + @
: MUL-TIME ( u -- ) \ one cycle for each byte of the factor that is not only sign
 L>S DUP 0< XOR DUP 256 < IF DROP 1 ELSE DUP 65536 < IF DROP 2 ELSE $1000000 < IF 3 ELSE 4 THEN THEN THEN CYCLES +! ;
: MUL-ARM ( -- ) RS@ DUP MUL-TIME RM@ * M32 RN! ; ' MUL-ARM $009 1 1 MANY
: MULS-ARM ( -- ) RS@ DUP MUL-TIME RM@ * M32 >NZ RN! ; ' MULS-ARM $019 1 1 MANY
: MLA-ARM ( -- ) RS@ DUP MUL-TIME 1 CYCLES +! RM@ * RD@ + M32 RN! ; ' MLA-ARM $029 1 1 MANY

: ARM-LOOP ( -- )
 BEGIN CYCLES @ STOP-AT @ < WHILE
  NEXT-PC @ DUP 8 + [ REGS 15 CELLS + ] LITERAL ! DUP 4 + NEXT-PC ! CODE-OFFSET @ + L@ CODE-COST @ CYCLES +! DUP OP !
  DUP 28 RSHIFT DUP 14 = IF DROP TRUE ELSE CELLS CONDITIONS + @ EXECUTE THEN
  IF DUP 16 RSHIFT $FF0 AND SWAP 4 RSHIFT 15 AND OR CELLS ARM-OPS + @ EXECUTE ELSE DROP THEN
 REPEAT ;

\ ---- Thumb. A: bits 0-2, B: 3-5, C: 6-8, D: 8-10
TEXT: RA ( -- address ) OP @ 7 AND CELLS REGS +
TEXT: RB@ ( -- u ) OP @ 56 AND REGS + @
TEXT: RC@ ( -- u ) OP @ 3 RSHIFT 56 AND REGS + @
TEXT: RD ( -- address ) OP @ 5 RSHIFT 56 AND REGS +
TEXT: IMM5 ( -- 0-31 ) OP @ 6 RSHIFT 31 AND
TEXT: IMM5-32 ( -- 1-32 ) IMM5 1- 31 AND 1+
TEXT: IMM3 ( -- 0-7 ) OP @ 6 RSHIFT 7 AND
TEXT: IMM8 ( -- 0-255 ) OP @ 255 AND
TEXT: SP ( -- address ) [ REGS 13 CELLS + ] LITERAL
TEXT: LR ( -- address ) [ REGS 14 CELLS + ] LITERAL
TEXT: PC ( -- address ) [ REGS 15 CELLS + ] LITERAL
: T-OP ( xt first count -- ) OVER + SWAP DO DUP I CELLS THUMB-OPS + ! LOOP DROP ; \ numbers are the bits 6-15
: T: ( -- xt ) S" :NONAME" EVALUATE ;
T: RB@ IMM5 ?DUP IF LSHIFT DUP 32 RSHIFT 1 AND F.C ! M32 THEN >NZ RA ! ; 0 32 T-OP
T: RB@ IMM5-32 1- RSHIFT DUP 1 AND F.C ! 1 RSHIFT >NZ RA ! ; 32 32 T-OP
T: RB@ L>S IMM5-32 1- ARSHIFT DUP 1 AND F.C ! 2/ M32 >NZ RA ! ; 64 32 T-OP
T: RB@ RC@ ADD* RA ! ; 96 8 T-OP   T: RB@ RC@ SUB* RA ! ; 104 8 T-OP   T: RB@ IMM3 ADD* RA ! ; 112 8 T-OP   T: RB@ IMM3 SUB* RA ! ; 120 8 T-OP
T: IMM8 >NZ RD ! ; 128 32 T-OP   T: RD @ IMM8 SUB* DROP ; 160 32 T-OP   T: RD DUP @ IMM8 ADD* SWAP ! ; 192 32 T-OP   T: RD DUP @ IMM8 SUB* SWAP ! ; 224 32 T-OP
\ Shifts by a register: 0 changes nothing, 32 and more shift everything out
: LSL-R ( u n -- u ) 255 AND ?DUP IF 33 MIN LSHIFT DUP 32 RSHIFT 1 AND F.C ! M32 THEN ;
: LSR-R ( u n -- u ) 255 AND ?DUP IF 33 MIN 1- RSHIFT DUP 1 AND F.C ! 1 RSHIFT THEN ;
: ASR-R ( u n -- u ) 255 AND ?DUP IF 32 MIN 1- SWAP L>S SWAP ARSHIFT DUP 1 AND F.C ! 2/ M32 THEN ;
: ROR-R ( u n -- u ) 255 AND ?DUP IF 31 AND LROR DUP 31 RSHIFT F.C ! THEN ;
T: RA DUP @ RB@ AND >NZ SWAP ! ; 256 1 T-OP        T: RA DUP @ RB@ XOR >NZ SWAP ! ; 257 1 T-OP
T: RA DUP @ RB@ LSL-R >NZ SWAP ! 1 CYCLES +! ; 258 1 T-OP  T: RA DUP @ RB@ LSR-R >NZ SWAP ! 1 CYCLES +! ; 259 1 T-OP
T: RA DUP @ RB@ ASR-R >NZ SWAP ! 1 CYCLES +! ; 260 1 T-OP  T: RA DUP @ RB@ ADC* SWAP ! ; 261 1 T-OP
T: RA DUP @ RB@ SBC* SWAP ! ; 262 1 T-OP           T: RA DUP @ RB@ ROR-R >NZ SWAP ! 1 CYCLES +! ; 263 1 T-OP
T: RA @ RB@ AND >NZ DROP ; 264 1 T-OP              T: 0 RB@ SUB* RA ! ; 265 1 T-OP
T: RA @ RB@ SUB* DROP ; 266 1 T-OP                 T: RA @ RB@ ADD* DROP ; 267 1 T-OP
T: RA DUP @ RB@ OR >NZ SWAP ! ; 268 1 T-OP         T: RA DUP @ DUP MUL-TIME RB@ * M32 >NZ SWAP ! ; 269 1 T-OP
T: RA DUP @ RB@ INVERT AND >NZ SWAP ! ; 270 1 T-OP T: RB@ INVERT M32 >NZ RA ! ; 271 1 T-OP
TEXT: RH@ ( -- u ) OP @ 120 AND REGS + @
TEXT: RL# ( -- 0-15 ) OP @ 7 AND OP @ 4 RSHIFT 8 AND OR
: RL! ( u -- ) RL# DUP 15 = IF DROP JUMP ELSE CELLS REGS + ! THEN ;
T: RL# CELLS REGS + @ RH@ ADD RL! ; 272 4 T-OP     T: RL# CELLS REGS + @ RH@ SUB* DROP ; 276 4 T-OP
T: RH@ RL! ; 280 4 T-OP                            T: RH@ TO-MODE ; 284 4 T-OP
TEXT: LOADED ( u address -- ) ! 1 CYCLES +!
T: PC @ 3 INVERT AND IMM8 4 * + READ-32 RD LOADED ; 288 32 T-OP
TEXT: B+C ( -- address ) RB@ RC@ + M32
T: RA @ B+C WRITE-32 ; 320 8 T-OP   T: RA @ B+C WRITE-16 ; 328 8 T-OP   T: RA @ B+C WRITE-8 ; 336 8 T-OP     T: B+C READ-S8 RA LOADED ; 344 8 T-OP
T: B+C READ-32 RA LOADED ; 352 8 T-OP  T: B+C READ-16 RA LOADED ; 360 8 T-OP  T: B+C READ-8 RA LOADED ; 368 8 T-OP  T: B+C READ-S16 RA LOADED ; 376 8 T-OP
T: RA @ RB@ IMM5 4 * + M32 WRITE-32 ; 384 32 T-OP  T: RB@ IMM5 4 * + M32 READ-32 RA LOADED ; 416 32 T-OP
T: RA @ RB@ IMM5 + M32 WRITE-8 ; 448 32 T-OP       T: RB@ IMM5 + M32 READ-8 RA LOADED ; 480 32 T-OP
T: RA @ RB@ IMM5 2* + M32 WRITE-16 ; 512 32 T-OP   T: RB@ IMM5 2* + M32 READ-16 RA LOADED ; 544 32 T-OP
T: RD @ SP @ IMM8 4 * + M32 WRITE-32 ; 576 32 T-OP T: SP @ IMM8 4 * + M32 READ-32 RD LOADED ; 608 32 T-OP
T: PC @ 3 INVERT AND IMM8 4 * + M32 RD ! ; 640 32 T-OP  T: SP @ IMM8 4 * + M32 RD ! ; 672 32 T-OP
T: OP @ 127 AND 4 * OP @ 128 AND IF NEGATE THEN SP @ + M32 SP ! ; 704 4 T-OP
: PUSH-T ( -- ) OP @ 255 AND OP @ 256 AND 6 LSHIFT OR DUP ONES 4 * SP @ SWAP - M32 DUP SP ! STORE-LIST ; ' PUSH-T 720 8 T-OP
: POP-T ( -- ) OP @ 255 AND OP @ 256 AND 7 LSHIFT OR DUP ONES 4 * SP @ TUCK + M32 SP ! LOAD-LIST ; ' POP-T 752 8 T-OP
T: IMM8 DUP ONES 4 * RD @ TUCK + M32 >R STORE-LIST R> RD ! ; 768 32 T-OP  T: IMM8 DUP ONES 4 * RD @ TUCK + M32 RD ! LOAD-LIST ; 800 32 T-OP
TEXT: SIGNED-8 ( -- n ) OP @ 56 LSHIFT 55 ARSHIFT
TEXT: SIGNED-11 ( -- n ) OP @ 53 LSHIFT 52 ARSHIFT
: BRANCHES ( -- ) \ one word for each condition
 14 0 DO NEW S" C-EQC-NEC-CSC-CCC-MIC-PLC-VSC-VCC-HIC-LSC-GEC-LTC-GTC-LE" DROP I 4 * + 4 +T
  S" IF SIGNED-8 PC @ + M32 JUMP THEN" +T MADE I 4 * 832 + 4 T-OP LOOP ; BRANCHES
T: SIGNED-11 PC @ + M32 JUMP ; 896 32 T-OP
T: SIGNED-11 11 LSHIFT PC @ + M32 LR ! ; 960 32 T-OP
T: LR @ OP @ 2047 AND 2* + M32 NEXT-PC @ 1 OR LR ! JUMP ; 992 32 T-OP

: THUMB-LOOP ( -- )
 BEGIN CYCLES @ STOP-AT @ < WHILE
  NEXT-PC @ DUP 4 + PC ! DUP 2 + NEXT-PC ! CODE-OFFSET @ + W@ CODE-COST @ CYCLES +! DUP OP ! 6 RSHIFT CELLS THUMB-OPS + @ EXECUTE
 REPEAT ;
: RUN ( cycle -- ) RUN-LIMIT ! BEGIN CYCLES @ RUN-LIMIT @ < WHILE RUN-LIMIT @ STOP-AT ! THUMB @ IF THUMB-LOOP ELSE ARM-LOOP THEN REPEAT ;
PREVIOUS DEFINITIONS ALSO ARM7
BASE !
