\ Three more guest programs, each with an NMI in every 60 Hz frame of a 1789773 Hz CPU.
\ sigma emu/6502/bench/loads.fs -e "20 ALL-LOADS BYE"
INCLUDE emu/6502/bench/mix.fs
ALSO M6502 DEFINITIONS HEX
\ Each program starts at 8000. The NMI handler at 9000 counts in 30: INC 30, RTI.
CREATE COPY-CODE \ 4 KiB from 0800 to 1800 through pointers, without end
 A9 C, 00 C, 85 C, 20 C, 85 C, 22 C, \ LDA #0 STA 20 STA 22
 A9 C, 08 C, 85 C, 21 C,             \ LDA #8 STA 21
 A9 C, 18 C, 85 C, 23 C,             \ LDA #18 STA 23
 A2 C, 10 C, A0 C, 00 C,             \ LDX #10 LDY #0
 B1 C, 20 C, 91 C, 22 C,             \ 8012 LDA (20),Y STA (22),Y
 C8 C, D0 C, F9 C,                   \ INY BNE 8012
 E6 C, 21 C, E6 C, 23 C,             \ INC 21 INC 23
 CA C, D0 C, F2 C,                   \ DEX BNE 8012
 4C C, 00 C, 80 C,                   \ JMP 8000
HERE COPY-CODE - CONSTANT COPY-CODE#
CREATE BRANCH-CODE \ 16-bit random bits decide the branches
 A9 C, 01 C, 85 C, 10 C,             \ LDA #1 STA 10
 46 C, 11 C, 66 C, 10 C, 90 C, 06 C, \ 8004 LSR 11 ROR 10 BCC 8010
 A5 C, 11 C, 49 C, B4 C, 85 C, 11 C, \ LDA 11 EOR #B4 STA 11
 A5 C, 10 C, 30 C, 06 C,             \ 8010 LDA 10 BMI 801A
 C9 C, 40 C, 90 C, 04 C,             \ CMP #40 BCC 801C
 E8 C, EA C, C8 C, EA C,             \ INX NOP 801A INY NOP
 29 C, 04 C, F0 C, E4 C,             \ 801C AND #4 BEQ 8004
 CA C, D0 C, E1 C, 4C C, 04 C, 80 C, \ DEX BNE 8004 JMP 8004
HERE BRANCH-CODE - CONSTANT BRANCH-CODE#
CREATE WAIT-CODE \ reads an I/O register all the time, as games that wait for the picture
 2C C, 02 C, 20 C, 10 C, FB C,       \ 8000 BIT 2002 BPL 8000
 E6 C, 12 C, 4C C, 00 C, 80 C,       \ INC 12 JMP 8000
HERE WAIT-CODE - CONSTANT WAIT-CODE#
ALIGN DECIMAL
VARIABLE IO-COUNT
: WAIT-READ ( address -- byte ) DROP 1 IO-COUNT +! IO-COUNT @ 1023 AND 0= 128 AND ;
: LOAD-INIT ( c-addr u -- )
 BUS-RESET RAM 65536 ERASE 32 8 MAP-IO ['] WAIT-READ IO-READ-XT ! 0 IO-COUNT !
 RAM $8000 + $80 $80 MAP-ROM RAM $8000 + SWAP MOVE
 4096 0 DO I 13 * 5 + RAM $800 + I + C! LOOP
 $30E6 $9000 RAM + W! $40 $9002 RAM + C! $9000 $FFFA RAM + W! $8000 $FFFC RAM + W! POWER-ON ;
: FRAMES ( n -- ) 0 ?DO CYCLES @ DUP 29780 + SWAP NMI-SET RUN LOOP ;
: LOAD-TIME ( seconds c-addr u name u2 -- )
 2>R LOAD-INIT 60 * UTIME ROT FRAMES UTIME 2SWAP D- D>S 2R> TYPE ."  us " . ." cycles " CYCLES @ .
 ." NMI " RAM 48 + C@ . ." sum " MIX-SUM . CR ;
: ALL-LOADS ( seconds -- )
 DUP ." mix " MIX-TIME
 DUP COPY-CODE COPY-CODE# S" copy" LOAD-TIME
 DUP BRANCH-CODE BRANCH-CODE# S" branch" LOAD-TIME
 WAIT-CODE WAIT-CODE# S" wait" LOAD-TIME ;
PREVIOUS DEFINITIONS ALSO M6502
