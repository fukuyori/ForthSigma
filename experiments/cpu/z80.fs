\ A small part of a Z80, to measure the speed only (task 1769): the forms that the program at the end uses, with exact flags
\ except the bits 5 and 3 after BIT 0,(HL) and LDIR.
\ sigma experiments/cpu/z80.fs -e "10 Z80-TIME BYE"     ten seconds at 3.58 MHz
BASE @ DECIMAL
VOCABULARY Z80 ALSO Z80 DEFINITIONS
INCLUDE emu/6502/bus.fs \ the memory of the 6502 fits without a change

\ Pairs are cells; their halves are the two low bytes (little endian)
VARIABLE R.BC VARIABLE R.DE VARIABLE R.HL VARIABLE R.IX VARIABLE R.SP VARIABLE R.PC
VARIABLE R.A VARIABLE R.F VARIABLE R.R \ R.R counts all opcode bytes; the register R is its low 7 bits
VARIABLE STOP-AT
0 R.BC ! 0 R.DE ! 0 R.HL ! 0 R.IX ! 0 R.SP ! 0 R.PC ! 0 R.A ! 0 R.F ! 0 R.R !
: TEXT: ( "name" "text" -- ) CREATE IMMEDIATE 0 PARSE DUP , HERE SWAP DUP ALLOT MOVE ALIGN DOES> DUP CELL+ SWAP @ EVALUATE ;

\ ---- Flags from tables: S 128, Z 64, bit 5, H 16, bit 3, P/V 4, N 2, C 1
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
  I SZ I 15 AND 0= 16 AND OR I 128 = 4 AND OR INC-FLAGS I + C! I SZ I 15 AND 15 = 16 AND OR I 127 = 4 AND OR 2 OR DEC-FLAGS I + C! LOOP
 131072 0 DO I 16 RSHIFT I 8 RSHIFT 255 AND I 255 AND ADD-FLAG ADD-FLAGS I + C! I 16 RSHIFT I 8 RSHIFT 255 AND I 255 AND SUB-FLAG SUB-FLAGS I + C! LOOP ;
TABLES

\ ---- Parts of instructions
TEXT: +T ( n -- ) CYCLES +!
TEXT: FETCH ( -- byte ) R.PC @ DUP 1+ 65535 AND R.PC ! DUP 8 RSHIFT CELLS READ-PAGES + @ DUP IF + C@ ELSE DROP 0 IO-READ THEN
TEXT: FETCH-16 ( -- n ) FETCH FETCH 8 LSHIFT OR
TEXT: B@ ( -- byte ) [ R.BC 1+ ] LITERAL C@
TEXT: C-REG@ ( -- byte ) R.BC C@
TEXT: B! ( byte -- ) [ R.BC 1+ ] LITERAL C!
TEXT: C-REG! ( byte -- ) R.BC C!
TEXT: READ-16 ( address -- n ) DUP READ SWAP 1+ 65535 AND READ 8 LSHIFT OR
TEXT: PUSH-16 ( n -- ) R.SP @ 1- 65535 AND DUP >R OVER 8 RSHIFT SWAP WRITE R> 1- 65535 AND DUP R.SP ! WRITE
TEXT: POP-16 ( -- n ) R.SP @ READ-16 R.SP @ 2 + 65535 AND R.SP !
TEXT: SIGNED ( byte -- n ) DUP 128 AND 2* -
TEXT: IX+D ( -- address ) FETCH SIGNED R.IX @ + 65535 AND
TEXT: ADD-C ( byte carry -- ) TUCK + R.A @ + 255 AND SWAP 8 LSHIFT R.A @ OR 8 LSHIFT OVER OR ADD-FLAGS + C@ R.F ! R.A !
TEXT: ADD-A ( byte -- ) R.A @ TUCK + 255 AND DUP R.A ! SWAP 8 LSHIFT OR ADD-FLAGS + C@ R.F !
TEXT: SUB-R ( byte -- result ) R.A @ TUCK SWAP - 255 AND TUCK SWAP 8 LSHIFT OR SUB-FLAGS + C@ R.F !
TEXT: CP-A ( byte -- ) DUP SUB-R DROP 40 AND R.F @ 215 AND OR R.F !
TEXT: LOGIC ( result halfcarry -- ) OVER SZP-FLAGS + C@ OR R.F ! R.A !
TEXT: INC-8 ( byte -- byte ) 1+ 255 AND DUP INC-FLAGS + C@ R.F @ 1 AND OR R.F !
TEXT: DEC-8 ( byte -- byte ) 1- 255 AND DUP DEC-FLAGS + C@ R.F @ 1 AND OR R.F !
: ADD-16 ( a b -- result ) \ S, Z and P/V stay
 2DUP + >R XOR R@ XOR 8 RSHIFT 16 AND R@ 16 RSHIFT OR R@ 8 RSHIFT 40 AND OR R.F @ 196 AND OR R.F ! R> 65535 AND ;
: SBC-HL ( n -- )
 { n -- } R.HL @ n - R.F @ 1 AND - { r -- }
 r 65535 AND 0= 64 AND r 8 RSHIFT 168 AND OR R.HL @ n XOR r XOR 8 RSHIFT 16 AND OR
 R.HL @ n XOR R.HL @ r XOR AND 32768 AND 13 RSHIFT OR 2 OR r 0< 1 AND OR R.F ! r 65535 AND R.HL ! ;
TEXT: SHIFTED ( result carry -- ) OVER SZP-FLAGS + C@ OR R.F ! R.A !
TEXT: JR ( flag -- ) FETCH SWAP IF SIGNED R.PC @ + 65535 AND R.PC ! 12 +T ELSE DROP 7 +T THEN

\ ---- Opcodes
CREATE MAIN-OPS 256 CELLS ALLOT CREATE CB-OPS 256 CELLS ALLOT CREATE ED-OPS 256 CELLS ALLOT CREATE DD-OPS 256 CELLS ALLOT
VARIABLE OPS
: NOT-THERE ( -- ) -4500 THROW ;
: NO-OPS ( table -- ) 256 0 DO ['] NOT-THERE OVER I CELLS + ! LOOP DROP ;
MAIN-OPS NO-OPS CB-OPS NO-OPS ED-OPS NO-OPS DD-OPS NO-OPS
: OP: ( opcode -- opcode xt ) S" :NONAME" EVALUATE ;
: ;OP ( opcode xt -- ) POSTPONE ; SWAP CELLS OPS @ + ! ; IMMEDIATE
: SECOND-BYTE ( table -- ) 1 R.R +! FETCH CELLS + @ EXECUTE ;

MAIN-OPS OPS !
$01 OP: FETCH-16 R.BC ! 10 +T ;OP   $11 OP: FETCH-16 R.DE ! 10 +T ;OP   $21 OP: FETCH-16 R.HL ! 10 +T ;OP   $31 OP: FETCH-16 R.SP ! 10 +T ;OP
$06 OP: FETCH B! 7 +T ;OP           $0E OP: FETCH C-REG! 7 +T ;OP       $3E OP: FETCH R.A ! 7 +T ;OP
$7E OP: 7 +T R.HL @ READ R.A ! ;OP  $77 OP: 7 +T R.A @ R.HL @ WRITE ;OP  $1A OP: 7 +T R.DE @ READ R.A ! ;OP  $12 OP: 7 +T R.A @ R.DE @ WRITE ;OP
$78 OP: B@ R.A ! 4 +T ;OP           $79 OP: C-REG@ R.A ! 4 +T ;OP       $47 OP: R.A @ B! 4 +T ;OP           $4F OP: R.A @ C-REG! 4 +T ;OP
$80 OP: B@ ADD-A 4 +T ;OP           $81 OP: C-REG@ ADD-A 4 +T ;OP       $86 OP: 7 +T R.HL @ READ ADD-A ;OP  $8E OP: 7 +T R.HL @ READ R.F @ 1 AND ADD-C ;OP
$D6 OP: FETCH SUB-R R.A ! 7 +T ;OP  $FE OP: FETCH CP-A 7 +T ;OP         $BE OP: 7 +T R.HL @ READ CP-A ;OP
$A9 OP: C-REG@ R.A @ XOR 0 LOGIC 4 +T ;OP  $AF OP: 0 0 LOGIC 4 +T ;OP   $B1 OP: C-REG@ R.A @ OR 0 LOGIC 4 +T ;OP  $E6 OP: FETCH R.A @ AND 16 LOGIC 7 +T ;OP
$0C OP: C-REG@ INC-8 C-REG! 4 +T ;OP  $3C OP: R.A @ INC-8 R.A ! 4 +T ;OP  $05 OP: B@ DEC-8 B! 4 +T ;OP      $0D OP: C-REG@ DEC-8 C-REG! 4 +T ;OP
$34 OP: 11 +T R.HL @ DUP READ INC-8 SWAP WRITE ;OP
$23 OP: R.HL @ 1+ 65535 AND R.HL ! 6 +T ;OP  $13 OP: R.DE @ 1+ 65535 AND R.DE ! 6 +T ;OP  $0B OP: R.BC @ 1- 65535 AND R.BC ! 6 +T ;OP
$09 OP: R.HL @ R.BC @ ADD-16 R.HL ! 11 +T ;OP  $19 OP: R.HL @ R.DE @ ADD-16 R.HL ! 11 +T ;OP
$10 OP: B@ 1- 255 AND DUP B! 1 +T JR ;OP
$18 OP: TRUE JR ;OP  $20 OP: R.F @ 64 AND 0= JR ;OP  $28 OP: R.F @ 64 AND JR ;OP  $30 OP: R.F @ 1 AND 0= JR ;OP  $38 OP: R.F @ 1 AND JR ;OP
$C3 OP: FETCH-16 R.PC ! 10 +T ;OP  $CD OP: FETCH-16 R.PC @ SWAP R.PC ! 17 +T PUSH-16 ;OP  $C9 OP: 10 +T POP-16 R.PC ! ;OP
$C5 OP: 11 +T R.BC @ PUSH-16 ;OP  $E5 OP: 11 +T R.HL @ PUSH-16 ;OP  $F5 OP: 11 +T R.A @ 8 LSHIFT R.F @ OR PUSH-16 ;OP
$C1 OP: 10 +T POP-16 R.BC ! ;OP   $E1 OP: 10 +T POP-16 R.HL ! ;OP   $F1 OP: 10 +T POP-16 DUP 255 AND R.F ! 8 RSHIFT R.A ! ;OP
$EB OP: R.DE @ R.HL @ R.DE ! R.HL ! 4 +T ;OP
$CB OP: CB-OPS SECOND-BYTE ;OP  $ED OP: ED-OPS SECOND-BYTE ;OP  $DD OP: DD-OPS SECOND-BYTE ;OP
CB-OPS OPS !
$07 OP: R.A @ DUP 7 RSHIFT TUCK SWAP 2* OR 255 AND SWAP SHIFTED 8 +T ;OP  $27 OP: R.A @ DUP 2* 255 AND SWAP 7 RSHIFT SHIFTED 8 +T ;OP
$3F OP: R.A @ DUP 1 RSHIFT SWAP 1 AND SHIFTED 8 +T ;OP
$46 OP: 12 +T R.HL @ READ 1 AND IF 16 ELSE 84 THEN R.F @ 1 AND OR R.F ! ;OP \ BIT 0,(HL); the bits 5 and 3 are not right
ED-OPS OPS !
$B0 OP: \ LDIR; the bits 5 and 3 are right at the last byte only
 16 +T R.HL @ READ DUP R.DE @ WRITE R.A @ + DUP 8 AND SWAP 2 AND 4 LSHIFT OR R.F @ 193 AND OR
 R.HL @ 1+ 65535 AND R.HL ! R.DE @ 1+ 65535 AND R.DE ! R.BC @ 1- 65535 AND DUP R.BC !
 IF 4 OR R.PC @ 2 - 65535 AND R.PC ! 5 +T THEN R.F ! ;OP
$52 OP: R.DE @ SBC-HL 15 +T ;OP
DD-OPS OPS !
$21 OP: FETCH-16 R.IX ! 14 +T ;OP  $23 OP: R.IX @ 1+ 65535 AND R.IX ! 10 +T ;OP  $19 OP: R.IX @ R.DE @ ADD-16 R.IX ! 15 +T ;OP
$7E OP: IX+D 19 +T READ R.A ! ;OP  $77 OP: IX+D 19 +T R.A @ SWAP WRITE ;OP  $86 OP: IX+D 19 +T READ ADD-A ;OP

: RUN ( t-state -- ) STOP-AT ! BEGIN CYCLES @ STOP-AT @ < WHILE 1 R.R +! FETCH CELLS MAIN-OPS + @ EXECUTE REPEAT ;

\ ---- The program: array sum, subroutine, indexed memory, block copy, 16-bit sums
HEX
CREATE Z80-MAIN \ at 8000
 31 C, F0 C, 7F C, DD C, 21 C, 00 C, 41 C,             \ LD SP,7FF0 LD IX,4100
 21 C, 00 C, 40 C, 11 C, 00 C, 42 C, 06 C, 00 C,       \ 8007 LD HL,4000 LD DE,4200 LD B,0
 7E C, 81 C, 12 C, CD C, 60 C, 80 C,                   \ 800F LD A,(HL) ADD A,C LD (DE),A CALL 8060
 A9 C, 4F C, 23 C, 13 C, 10 C, F4 C,                   \ XOR C LD C,A INC HL INC DE DJNZ 800F
 79 C, F5 C,                                           \ 801B LD A,C PUSH AF
 21 C, 00 C, 42 C, 11 C, 00 C, 43 C, 01 C, 40 C, 00 C, \ LD HL,4200 LD DE,4300 LD BC,0040
 ED C, B0 C, F1 C,                                     \ LDIR POP AF
 DD C, 86 C, 00 C, DD C, 86 C, 01 C, DD C, 77 C, 00 C, 4F C, \ ADD A,(IX+0) ADD A,(IX+1) LD (IX+0),A LD C,A
 11 C, 11 C, 00 C, 21 C, 34 C, 12 C, 19 C, ED C, 52 C, \ LD DE,0011 LD HL,1234 ADD HL,DE SBC HL,DE
 C3 C, 07 C, 80 C,                                     \ JP 8007
HERE Z80-MAIN - CONSTANT Z80-MAIN#
CREATE Z80-SUB \ at 8060
 E5 C, 21 C, 10 C, 41 C, 34 C, 7E C, E6 C, 0F C, FE C, 05 C, 28 C, 04 C, \ PUSH HL LD HL,4110 INC (HL) LD A,(HL) AND 0F CP 05 JR Z,8070
 CB C, 3F C, E1 C, C9 C,                               \ SRL A POP HL RET
 3E C, 07 C, CB C, 07 C, CB C, 46 C, E1 C, C9 C,       \ 8070 LD A,7 RLC A BIT 0,(HL) POP HL RET
HERE Z80-SUB - CONSTANT Z80-SUB#
ALIGN DECIMAL
: Z80-INIT ( -- )
 BUS-RESET RAM 65536 ERASE RAM $8000 + $80 $80 MAP-ROM Z80-MAIN RAM $8000 + Z80-MAIN# MOVE Z80-SUB RAM $8060 + Z80-SUB# MOVE
 256 0 DO I 7 * 3 + RAM $4000 + I + C! LOOP 5 RAM $4101 + C! $8000 R.PC ! 0 R.BC ! 0 R.A ! 0 R.F ! 0 R.R ! 0 CYCLES ! ;
: Z80-SUM ( -- n ) 0 1024 0 DO RAM $4000 + I + C@ I 1+ * + LOOP ;
VARIABLE COUNTED
: Z80-COUNT ( t-state -- ) \ instructions up to there, one by one
 Z80-INIT 0 COUNTED ! BEGIN CYCLES @ OVER < WHILE CYCLES @ 1+ RUN 1 COUNTED +! REPEAT DROP ;
: Z80-TIME ( seconds -- ) \ the time for so many seconds of a 3579545 Hz CPU
 DUP Z80-INIT 3579545 * UTIME 2>R RUN UTIME 2R> D- D>S ( seconds us )
 ." Z80 us " DUP . ." share of real time " OVER 1000 * / 0 <# # [CHAR] . HOLD #S #> TYPE ." % T-states " CYCLES @ . ." sum " Z80-SUM . DROP CR ;
PREVIOUS DEFINITIONS ALSO Z80
BASE !
