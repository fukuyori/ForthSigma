\ Speed of the CPU: the program of the prototype (experiments/cpu/z80.fs) with an interrupt 50 times a
\ second, as on the ZX Spectrum (IM 1, the line active for 32 T-states). Picture and sound are not included.
\ sigma emu/z80/bench/mix.fs -e "ALSO Z80 20 MIX-TIME BYE"   twenty seconds at 3.5 MHz
INCLUDE emu/z80/z80.fs
ALSO Z80 DEFINITIONS DECIMAL
HEX
CREATE MIX-MAIN \ at 8000
 F3 C, 31 C, F0 C, 7F C, DD C, 21 C, 00 C, 41 C, ED C, 56 C, FB C, \ DI LD SP,7FF0 LD IX,4100 IM 1 EI
 21 C, 00 C, 40 C, 11 C, 00 C, 42 C, 06 C, 00 C,       \ 800B LD HL,4000 LD DE,4200 LD B,0
 7E C, 81 C, 12 C, CD C, 60 C, 80 C,                   \ 8013 LD A,(HL) ADD A,C LD (DE),A CALL 8060
 A9 C, 4F C, 23 C, 13 C, 10 C, F4 C,                   \ XOR C LD C,A INC HL INC DE DJNZ 8013
 79 C, F5 C,                                           \ LD A,C PUSH AF
 21 C, 00 C, 42 C, 11 C, 00 C, 43 C, 01 C, 40 C, 00 C, \ LD HL,4200 LD DE,4300 LD BC,0040
 ED C, B0 C, F1 C,                                     \ LDIR POP AF
 DD C, 86 C, 00 C, DD C, 86 C, 01 C, DD C, 77 C, 00 C, 4F C, \ ADD A,(IX+0) ADD A,(IX+1) LD (IX+0),A LD C,A
 11 C, 11 C, 00 C, 21 C, 34 C, 12 C, 19 C, ED C, 52 C, \ LD DE,0011 LD HL,1234 ADD HL,DE SBC HL,DE
 C3 C, 0B C, 80 C,                                     \ JP 800B
HERE MIX-MAIN - CONSTANT MIX-MAIN#
CREATE MIX-SUB \ at 8060
 E5 C, 21 C, 10 C, 41 C, 34 C, 7E C, E6 C, 0F C, FE C, 05 C, 28 C, 04 C, \ PUSH HL LD HL,4110 INC (HL) LD A,(HL) AND 0F CP 05 JR Z,8070
 CB C, 3F C, E1 C, C9 C,                               \ SRL A POP HL RET
 3E C, 07 C, CB C, 07 C, CB C, 46 C, E1 C, C9 C,       \ 8070 LD A,7 RLC A BIT 0,(HL) POP HL RET
HERE MIX-SUB - CONSTANT MIX-SUB#
CREATE MIX-INT \ at 0038: count the interrupts in 4120
 F5 C, E5 C, 21 C, 20 C, 41 C, 34 C, E1 C, F1 C, FB C, ED C, 4D C, \ PUSH AF PUSH HL LD HL,4120 INC (HL) POP HL POP AF EI RETI
HERE MIX-INT - CONSTANT MIX-INT#
ALIGN DECIMAL
69888 CONSTANT FRAME \ T-states of a frame of the 48K Spectrum, 3.5 MHz
: MIX-INIT ( -- )
 BUS-RESET PORTS-RESET RAM 65536 ERASE POWER-ON
 MIX-MAIN RAM $8000 + MIX-MAIN# MOVE MIX-SUB RAM $8060 + MIX-SUB# MOVE MIX-INT RAM $38 + MIX-INT# MOVE
 RAM 0 $40 MAP-ROM 256 0 DO I 7 * 3 + RAM $4000 + I + C! LOOP 5 RAM $4101 + C! $8000 R.PC ! ;
: MIX-FRAMES ( n -- ) 0 ?DO I FRAME * DUP 32 + INT-SET I 1+ FRAME * RUN LOOP ;
: MIX-SUM ( -- n ) 0 1024 0 DO RAM $4000 + I + C@ I 1+ * + LOOP ;
: MIX-TIME ( seconds -- ) \ 50 frames a second
 MIX-INIT 50 * UTIME 2>R MIX-FRAMES UTIME 2R> D- D>S ( us )
 ." Z80 us " DUP . ." share of real time " CYCLES @ 35 / 1000 * 100000 / / 0 <# # [CHAR] . HOLD #S #> TYPE
 ." % T-states " CYCLES @ . ." interrupts " RAM $4120 + C@ . ." sum " MIX-SUM . CR ;
PREVIOUS DEFINITIONS
