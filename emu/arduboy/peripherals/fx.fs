\ Serial flash of the Arduboy FX (1700): W25Q128, 16 MiB, chip select PD1, on the SPI bus of the OLED.
\ Commands and times follow the W25Q128JV datasheet, typical values. Without AB@FX-ATTACH there is no chip.
16777216 CONSTANT AB@FX-SIZE
11200 CONSTANT AB@FX-PROGRAM-CYCLES \ tPP 0.7 ms
720000 CONSTANT AB@FX-ERASE-CYCLES \ tSE 45 ms
VARIABLE AB@FX-MEM \ heap address, 0 without a chip
CREATE AB@FX-DIRTY 4096 ALLOT \ one byte for each 4 KiB sector changed by the game
VARIABLE AB@FX-UNSAVED \ true after a change that is not in the save file (fxsave.fs)
CREATE AB@FX-PAGE 256 ALLOT \ page buffer of command 02
VARIABLE AB@FX-COMMAND \ -1 before the command byte, -2 while the chip ignores the bytes
VARIABLE AB@FX-N \ complete bytes after the command byte
VARIABLE AB@FX-ADDRESS
VARIABLE AB@FX-BUSY \ cycle at which program or erase ends, 0 when idle
VARIABLE AB@FX-WEL VARIABLE AB@FX-SLEEP
: AB@FX-RESET ( -- ) \ power on; the contents stay
 -1 AB@FX-COMMAND ! 0 AB@FX-N ! 0 AB@FX-ADDRESS ! 0 AB@FX-BUSY ! 0 AB@FX-WEL ! 0 AB@FX-SLEEP !
 AB@FX-PAGE 256 255 FILL
 \ The bootloader of the Arduboy FX (Cathy3K) jumps to the game with PD1 as a high output and the
 \ chip in power-down. Games rely on it: their start-up code only adds bits to DDRD.
 AB@FX-MEM @ IF TRUE AB@FX-SLEEP !
 42 AB@STATE-DATA + DUP C@ 2 OR SWAP C! 43 AB@STATE-DATA + DUP C@ 2 OR SWAP C! THEN ;
AB@FX-RESET
: AB@FX-DETACH ( -- )
 0 AB@FX-MEM ! 0 AB@SPI-FX ! 0 AB@SPI-FX-BYTE ! AB@FX-RESET AB@FX-DIRTY 4096 ERASE FALSE AB@FX-UNSAVED ! ;
\ The area is kept after detaching: in the 32 MiB heap a small block in the space of a freed one
\ would leave no room for the next.
VARIABLE AB@FX-AREA
: AB@FX-ATTACH ( -- ) \ an erased chip
 AB@FX-DETACH AB@FX-AREA @ 0= IF AB@FX-SIZE ALLOCATE THROW AB@FX-AREA ! THEN
 AB@FX-AREA @ AB@FX-SIZE 255 FILL AB@FX-AREA @ AB@FX-MEM ! ;
\ The end of program and erase is noticed when the chip is next used; nothing can see it earlier.
: AB@FX-SETTLE ( cycle -- )
 AB@FX-BUSY @ DUP 0= IF 2DROP EXIT THEN < IF EXIT THEN 0 AB@FX-BUSY ! 0 AB@FX-WEL ! ;
: AB@FX-STATUS? ( byte -- flag ) DUP 5 = OVER 21 = OR SWAP 53 = OR ;
: AB@FX-KNOWN? ( byte -- flag )
 CASE 2 OF TRUE ENDOF 3 OF TRUE ENDOF 4 OF TRUE ENDOF 6 OF TRUE ENDOF 11 OF TRUE ENDOF 32 OF TRUE ENDOF
 159 OF TRUE ENDOF 171 OF TRUE ENDOF 185 OF TRUE ENDOF DUP AB@FX-STATUS? SWAP ENDCASE ;
: AB@FX-UNKNOWN ( byte -- ) ." ARDUBOY FX byte=" . CR -4304 AB@BUS-FAIL ;
\ A busy chip ignores most commands, but would obey suspend (75) and reset (66, 99).
: AB@FX-BEGIN ( byte -- )
 0 AB@FX-N ! 0 AB@FX-ADDRESS !
 AB@FX-BUSY @ IF DUP 117 = OVER 102 = OR OVER 153 = OR IF AB@FX-UNKNOWN THEN THEN
 AB@FX-SLEEP @ OVER 171 <> AND AB@FX-BUSY @ 0<> 2 PICK AB@FX-STATUS? 0= AND OR IF DROP -2 AB@FX-COMMAND ! EXIT THEN
 DUP AB@FX-KNOWN? 0= IF AB@FX-UNKNOWN THEN
 DUP 2 = IF AB@FX-PAGE 256 255 FILL THEN AB@FX-COMMAND ! ;
: AB@FX-NEXT ( -- byte )
 AB@FX-MEM @ AB@FX-ADDRESS @ + C@ AB@FX-ADDRESS @ 1+ AB@FX-SIZE 1- AND AB@FX-ADDRESS ! ;
: AB@FX-STORE ( byte -- ) \ the address wraps inside its page
 AB@FX-ADDRESS @ DUP 255 AND ROT OVER AB@FX-PAGE + C! 1+ 255 AND SWAP -256 AND OR AB@FX-ADDRESS ! ;
: AB@FX-ID ( n -- byte ) CASE 0 OF 239 ENDOF 1 OF 64 ENDOF 2 OF 24 ENDOF 255 SWAP ENDCASE ;
: AB@FX-STATUS ( -- byte ) AB@FX-BUSY @ 0<> 1 AND AB@FX-WEL @ 2 AND OR ;
: AB@FX-ARGUMENT { byte n | command -- miso }
 AB@FX-COMMAND @ TO command
 n 3 < command 2 = command 3 = OR command 11 = OR command 32 = OR AND IF
 AB@FX-ADDRESS @ 8 LSHIFT byte OR AB@FX-ADDRESS ! 255 EXIT THEN
 command CASE
 2 OF byte AB@FX-STORE 255 ENDOF
 3 OF AB@FX-NEXT ENDOF
 5 OF AB@FX-STATUS ENDOF
 11 OF n 3 = IF 255 ELSE AB@FX-NEXT THEN ENDOF
 21 OF 96 ENDOF 53 OF 2 ENDOF \ factory values: DRV 25%, QE set
 159 OF n AB@FX-ID ENDOF
 171 OF n 3 < IF 255 ELSE 23 THEN ENDOF
 255 SWAP ENDCASE ;
\ One complete byte, with the cycle at which its last bit is sampled. BUSY is bit 0 of the status, so it is exact.
: AB@FX-TRANSFER ( cycle byte -- miso )
 SWAP AB@FX-SETTLE AB@FX-COMMAND @ -1 = IF AB@FX-BEGIN 255 EXIT THEN
 AB@FX-N @ AB@FX-ARGUMENT 1 AB@FX-N +! ;
: AB@FX-CHANGED ( -- ) TRUE AB@FX-UNSAVED ! TRUE AB@FX-DIRTY AB@FX-ADDRESS @ 12 RSHIFT + C! ;
: AB@FX-PROGRAM { | dst old -- }
 AB@FX-MEM @ AB@FX-ADDRESS @ -256 AND + TO dst
 256 0 DO dst I + C@ TO old AB@FX-PAGE I + C@ old AND DUP old <> IF DUP dst I + C! AB@FX-CHANGED THEN DROP LOOP ;
: AB@FX-ERASE { | dst -- }
 AB@FX-MEM @ AB@FX-ADDRESS @ -4096 AND + TO dst
 4096 0 DO dst I + C@ 255 <> IF AB@FX-CHANGED THEN LOOP dst 4096 255 FILL ;
\ Commands act when the chip select rises. Program and erase need WEL and a whole number of bytes.
: AB@FX-END { cycle | cut -- }
 AB@SPI-DEADLINE @ 0<> AB@SPI-FX-BYTE @ AND TO cut
 cut AB@SPI-ARRIVED? AND IF AB@SPI-SAMPLED AB@SPI-BYTE @ AB@FX-TRANSFER AB@SPI-MISO ! FALSE TO cut THEN 0 AB@SPI-FX-BYTE !
 cycle AB@FX-SETTLE cut 0= IF AB@FX-COMMAND @ CASE
 2 OF AB@FX-N @ 3 > AB@FX-WEL @ AND IF AB@FX-PROGRAM cycle AB@FX-PROGRAM-CYCLES + AB@FX-BUSY ! THEN ENDOF
 32 OF AB@FX-N @ 3 = AB@FX-WEL @ AND IF AB@FX-ERASE cycle AB@FX-ERASE-CYCLES + AB@FX-BUSY ! THEN ENDOF
 4 OF AB@FX-N @ 0= IF 0 AB@FX-WEL ! THEN ENDOF
 6 OF AB@FX-N @ 0= IF TRUE AB@FX-WEL ! THEN ENDOF
 185 OF AB@FX-N @ 0= IF TRUE AB@FX-SLEEP ! THEN ENDOF
 ENDCASE THEN
 \ Waking up may end inside the ID. tRES1 (3 us) is not checked: the datasheet leaves that time open.
 AB@FX-COMMAND @ 171 = IF 0 AB@FX-SLEEP ! THEN -1 AB@FX-COMMAND ! ;
\ An input pin does not select: the board pulls the chip select up.
: AB@FX-PINS ( portd -- )
 AB@FX-MEM @ 0= IF DROP EXIT THEN
 INVERT 42 AB@STATE-DATA + C@ AND 2 AND 0<> DUP AB@SPI-FX @ = IF DROP EXIT THEN
 DUP AB@SPI-FX ! 0= IF AB@STATE-CYCLE @ AB@FX-END THEN ;
: AB@FX-HASH { | hash -- u32 } \ FNV-1a of the changed sectors, number and contents
 2166136261 TO hash 4096 0 DO AB@FX-DIRTY I + C@ IF
 hash I XOR 16777619 * $FFFFFFFF AND TO hash
 AB@FX-MEM @ I 12 LSHIFT + 4096 OVER + SWAP DO hash I C@ XOR 16777619 * $FFFFFFFF AND TO hash LOOP THEN LOOP hash ;
' AB@FX-TRANSFER AB@SPI-FX-XT !
' AB@FX-DETACH AB@LOAD-DETACH-XT !
