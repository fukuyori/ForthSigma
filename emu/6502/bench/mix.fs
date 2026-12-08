\ Guest program of the first prototype: array sum, indirect load, subroutine and branches; 3.55 cycles an instruction.
\ sigma emu/6502/bench/mix.fs -e "20 MIX-TIME BYE"
INCLUDE emu/6502/6502.fs
ALSO M6502 DEFINITIONS HEX
CREATE MIX-MAIN \ at 8000
 A2 C, 00 C,         \ LDX #0
 BD C, 00 C, 02 C,   \ 8002 LDA 0200,X
 18 C, 65 C, 10 C,   \ CLC ADC 10
 9D C, 00 C, 03 C,   \ STA 0300,X
 20 C, 40 C, 80 C,   \ JSR 8040
 B1 C, 20 C,         \ LDA (20),Y
 45 C, 13 C, 85 C, 13 C, \ EOR 13 STA 13
 E8 C, D0 C, EB C,   \ INX BNE 8002
 C6 C, 11 C, A5 C, 11 C, \ DEC 11 LDA 11
 29 C, 0F C, 85 C, 10 C, \ AND #0F STA 10
 4C C, 00 C, 80 C,   \ JMP 8000
HERE MIX-MAIN - CONSTANT MIX-MAIN#
CREATE MIX-SUB \ at 8040
 A4 C, 12 C, C0 C, 05 C, F0 C, 03 C, \ LDY 12 CPY #5 BEQ 8049
 E6 C, 12 C, 60 C,                   \ INC 12 RTS
 A9 C, 00 C, 85 C, 12 C,             \ 8049 LDA #0 STA 12
 48 C, 0A C, 68 C, 60 C,             \ PHA ASL A PLA RTS
HERE MIX-SUB - CONSTANT MIX-SUB#
ALIGN DECIMAL
: MIX-INIT ( -- ) \ RAM 0000-1FFF, I/O 2000-27FF, ROM 8000-FFFF, as in the prototype
 BUS-RESET 32 8 MAP-IO RAM 32768 + 128 128 MAP-ROM RAM 65536 ERASE
 MIX-MAIN RAM 32768 + MIX-MAIN# MOVE MIX-SUB RAM 32832 + MIX-SUB# MOVE
 256 0 DO I 7 * 3 + RAM 512 + I + C! LOOP 2 RAM 33 + C!
 0 R.A ! 0 R.X ! 0 R.Y ! 253 R.S ! 32768 R.PC ! 0 F.C ! 0 F.V ! 0 F.NZ ! 0 CYCLES ! ;
: MIX-SUM ( -- n ) 0 2048 0 DO RAM I + C@ I 1+ * + LOOP ;
: MIX-TIME ( seconds -- ) \ time for so many seconds of a 1789773 Hz CPU
 MIX-INIT 1789773 * UTIME 2>R RUN UTIME 2R> D- ." us " D. CR ;
PREVIOUS DEFINITIONS ALSO M6502
