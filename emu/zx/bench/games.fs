\ Speed of the CPU, the wait states, the picture and the sound together: 600 pictures are 12 seconds of a 48K.
\ sigma emu/zx/bench/games.fs -e "600 ALL-GAMES BYE"      the 48K
\ sigma emu/zx/bench/games.fs -e "600 ALL-128 BYE"        the 128K: the same six, and the AY and paging
\ Each program starts after 150 pictures of the ROM (to the BASIC prompt), at $8000 with the ROM's interrupt in IM 1.
\ Each time is the median of five runs, in microseconds a picture.
[UNDEFINED] SPECTRUM [IF] INCLUDE emu/zx/zx.fs [THEN]
ALSO Z80 ALSO SPECTRUM DEFINITIONS HEX
CREATE PLAIN-CODE \ computes in memory without wait states: LD HL,9000 / LD A,(HL) ADD A,L LD (HL),A INC L JR
 21 C, 00 C, 90 C, 7E C, 85 C, 77 C, 2C C, 18 C, FA C,
HERE PLAIN-CODE - CONSTANT PLAIN-CODE#
CREATE SCREEN-CODE \ copies 6912 bytes to the screen again and again, from a start that moves: INC A LD L,A LD H,C0 LD DE,4000 LD BC,1B00 LDIR JR
 3C C, 6F C, 26 C, C0 C, 11 C, 00 C, 40 C, 01 C, 00 C, 1B C, ED C, B0 C, 18 C, F2 C,
HERE SCREEN-CODE - CONSTANT SCREEN-CODE#
CREATE BEEP-CODE \ a tone of about 3.5 kHz: LD A,10 / OUT (FE),A XOR 10 LD B,20 DJNZ $ JR
 3E C, 10 C, D3 C, FE C, EE C, 10 C, 06 C, 20 C, 10 C, FE C, 18 C, F6 C,
HERE BEEP-CODE - CONSTANT BEEP-CODE#
CREATE STRIPES-CODE \ the border changes about every 30 T-states: INC A AND 7 OUT (FE),A JR
 3C C, E6 C, 07 C, D3 C, FE C, 18 C, F9 C,
HERE STRIPES-CODE - CONSTANT STRIPES-CODE#
CREATE BUS-CODE \ reads the floating bus: IN A,(FF) JR
 DB C, FF C, 18 C, FC C,
HERE BUS-CODE - CONSTANT BUS-CODE#
CREATE AY-CODE \ the 128K: DI, then every 4509 T-states the 14 registers of the AY from the table at 8100, a wait of
\ 3328 T-states, the tone of channel A one higher: DI / LD HL,8100 LD D,0 / LD BC,FFFD OUT (C),D LD B,BF LD A,(HL)
\ OUT (C),A INC HL INC D LD A,D CP 0E JR NZ / LD B,0 DJNZ $ LD HL,8100 INC (HL) JR
 F3 C, 21 C, 00 C, 81 C, 16 C, 00 C, 01 C, FD C, FF C, ED C, 51 C, 06 C, BF C, 7E C, ED C, 79 C, 23 C, 14 C, 7A C,
 FE C, 0E C, 20 C, EF C, 06 C, 00 C, 10 C, FE C, 21 C, 00 C, 81 C, 34 C, 18 C, E0 C,
 100 HERE AY-CODE - - ALLOT \ the table at 8100: tones, noise, mixer, volumes (C with the envelope), envelope
 00 C, 01 C, 80 C, 01 C, 40 C, 02 C, 10 C, 30 C, 0F C, 0F C, 10 C, 00 C, 10 C, 0E C,
HERE AY-CODE - CONSTANT AY-CODE#
CREATE PAGING-CODE \ the 128K: DI, then a page and a screen of port 7FFD after the other, each for about 3400
\ T-states: DI LD SP,8000 LD BC,7FFD / INC A AND 0F OUT (C),A PUSH BC LD B,0 DJNZ $ POP BC JR
 F3 C, 31 C, 00 C, 80 C, 01 C, FD C, 7F C, 3C C, E6 C, 0F C, ED C, 79 C, C5 C, 06 C, 00 C, 10 C, FE C, C1 C, 18 C, F3 C,
HERE PAGING-CODE - CONSTANT PAGING-CODE#
DECIMAL
VARIABLE SEED
: RANDOM-BYTE ( -- byte ) SEED @ 1103515245 * 12345 + $7FFFFFFF AND DUP SEED ! 16 RSHIFT 255 AND ;
: PICTURES ( n -- ) 0 ?DO FRAME 0 SAMPLE# ! LOOP ;
: GAME ( code u -- ) \ code 0 0: the BASIC prompt
 1 SEED ! POWER 150 PICTURES
 16384 0 DO RANDOM-BYTE MEMORY $C000 + I + C! LOOP
 DUP IF MEMORY $8000 + SWAP MOVE $8000 R.PC ! ELSE 2DROP THEN ;
: TIMED ( n code u -- us ) GAME UTIME ROT PICTURES UTIME 2SWAP D- D>S ;
CREATE RUNS 5 CELLS ALLOT
: MEDIAN ( -- us ) \ of the five RUNS
 5 0 DO 5 I 1+ ?DO RUNS J CELLS + @ RUNS I CELLS + @ > IF RUNS J CELLS + @ RUNS I CELLS + @ RUNS J CELLS + ! RUNS I CELLS + ! THEN LOOP LOOP
 RUNS 2 CELLS + @ ;
: GAME-TIME ( n code u name u2 -- )
 2>R 5 0 DO 2 PICK 2 PICK 2 PICK TIMED RUNS I CELLS + ! LOOP 2DROP 2R> TYPE ."  us/picture " MEDIAN SWAP / . CR ;
: ALL-GAMES ( n -- )
 DUP 0 0 S" basic" GAME-TIME DUP PLAIN-CODE PLAIN-CODE# S" plain" GAME-TIME
 DUP SCREEN-CODE SCREEN-CODE# S" screen" GAME-TIME DUP BEEP-CODE BEEP-CODE# S" beep" GAME-TIME
 DUP STRIPES-CODE STRIPES-CODE# S" stripes" GAME-TIME BUS-CODE BUS-CODE# S" bus" GAME-TIME ;
: ALL-128 ( n -- ) \ then the 48K again
 128K DUP ALL-GAMES DUP AY-CODE AY-CODE# S" ay" GAME-TIME PAGING-CODE PAGING-CODE# S" paging" GAME-TIME 48K ;
