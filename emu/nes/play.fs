\ Playing NES games in a window with sound. From the command line: sigma emu/nes/play.fs game.nes (or a .zip with one game)
\ INCLUDE emu/nes/play.fs only loads the words: S" game.nes" NES-PLAY
[UNDEFINED] NES [IF] INCLUDE emu/nes/nes.fs [THEN]
REQUIRE-GRAPHICS REQUIRE-EXTENSION REQUIRE-AUDIO
BASE @ DECIMAL
ALSO AUDIO ALSO NES-APU ALSO NES-PPU ALSO M6502 ALSO EXTENSION ALSO GRAPHICS ALSO NES DEFINITIONS
INCLUDE emu/nes/colors.fs

INCLUDE emu/nes/save.fs
DEFER STATE-GAME! ( c-addr u -- ) :NONAME 2DROP ; IS STATE-GAME!

\ ---- Files: an .nes file, or a ZIP file with exactly one. Nothing is unpacked to the disk.
-4604 CONSTANT NOT-ONE-GAME
-4605 CONSTANT BAD-SETTING
$400000 CONSTANT GAME-LIMIT \ bytes of one game in a ZIP file
: LETTER= ( char char -- flag ) OVER - DUP 0= SWAP ABS 32 = ROT 32 OR [CHAR] a [CHAR] z 1+ WITHIN AND OR ;
: NES-NAME? { a n | from -- flag } \ ends with .nes, and is not one of the ._ files that macOS adds
 n 4 < IF FALSE EXIT THEN
 4 0 DO a n + 4 - I + C@ S" .nes" DROP I + C@ LETTER= 0= IF FALSE UNLOOP EXIT THEN LOOP
 n 0 DO a I + C@ [CHAR] / = IF I 1+ TO from THEN LOOP
 a from + 2 S" ._" COMPARE 0<> ;
: ZIP-TAKE { bytes size i zip -- } bytes size i zip ZIP-READ THROW bytes SWAP CARTRIDGE! ;
: ZIP-GAME { zip | found count -- } \ the bytes of the game to CARTRIDGE!
 zip ZIP-COUNT 0 ?DO I zip ZIP-NAME NES-NAME? IF I TO found count 1+ TO count THEN LOOP
 count 1 <> IF NOT-ONE-GAME THROW THEN
 found zip ZIP-SIZE DUP GAME-LIMIT > IF OTHER-MAPPER THROW THEN
 1 MAX DUP ALLOCATE THROW { size bytes -- }
 bytes size found zip ['] ZIP-TAKE CATCH bytes FREE DROP THROW ; \ also after Ctrl+C
: ZIP-FILE? ( c-addr u -- flag ) \ by its first bytes
 R/O BIN OPEN-FILE THROW >R PAD 4 R@ READ-FILE R> CLOSE-FILE DROP THROW 4 = PAD 4 S\" PK\x03\x04" COMPARE 0= AND ;
: LOAD-ZIP ( c-addr u -- ) ZIP-OPEN THROW >R R@ ['] ZIP-GAME CATCH DUP IF NIP THEN R> ZIP-CLOSE DROP THROW NES-POWER ;
: LOAD-GAME ( c-addr u -- ) \ with its save file, if it has one
 2DUP 2DUP ZIP-FILE? IF LOAD-ZIP ELSE LOAD-NES THEN 2DUP SAVE-LOAD STATE-GAME! ;

\ ---- The host. The tests replace these words by a scripted clock, keyboard and window.
DEFER HOST-NOW ( -- us ) DEFER HOST-WAIT ( ms -- ) DEFER HOST-KEY ( -- key | -1 ) DEFER HOST-HELD? ( key -- flag )
DEFER HOST-SHIFT? ( -- flag ) \ the right Shift key alone
DEFER HOST-FOCUS? ( -- flag ) DEFER HOST-CLOSES ( -- n )
DEFER HOST-OPEN ( -- ) DEFER HOST-SHOW ( -- ) DEFER HOST-CLOSE ( -- )
DEFER HOST-PADS ( -- n ) \ reads the gamepads: how many
DEFER HOST-PAD ( n -- x y hat buttons standard? ) \ x and y -32768..32767

INCLUDE emu/nes/sound.fs

VARIABLE SCALE 3 SCALE ! \ window size
CREATE TINTS 256 CELLS ALLOT \ the color numbers of PICTURE as red, green and blue
: TINTS-UPDATE ( -- ) 256 0 DO COLORS I + C@ CELLS NES-RGB + @ TINTS I CELLS + ! LOOP ;
: DRAW-PICTURE ( -- ) TINTS-UPDATE PICTURE 256 240 TINTS 0 0 -1 GFX-INDEXED ;
VARIABLE OLD-TARGET VARIABLE WINDOW? \ a picture in a terminal has no focus to lose
: REAL-NOW ( -- us ) UTIME DROP ;
: REAL-OPEN ( -- )
 GFX-TARGET@ OLD-TARGET ! SCREEN DRAW-TO 256 240 GFX-INIT 256 SCALE @ * 240 SCALE @ * WINDOW-SIZE
 0 WINDOW-FIT FALSE WINDOW-SMOOTH TRUE WINDOW-KEEP-OPEN ;
: REAL-SHOW ( -- ) DRAW-PICTURE SHOW WINDOW-OPEN? WINDOW? ! ;
: REAL-FOCUS? ( -- flag ) WINDOW? @ 0= WINDOW-FOCUSED? OR ;
: REAL-CLOSE ( -- ) FALSE WINDOW-KEEP-OPEN WINDOW-CLOSE FALSE WINDOW? ! OLD-TARGET @ DRAW-TO ;
VARIABLE PADS-GONE \ no way to read gamepads here: do not try again
: REAL-PADS ( -- n ) PADS-GONE @ IF 0 EXIT THEN GAMEPAD-POLL DUP 0< IF DROP 0 TRUE PADS-GONE ! THEN ;
: REAL-PAD { n -- x y hat buttons standard? }
 0 n GAMEPAD-AXIS 1 n GAMEPAD-AXIS 0 n GAMEPAD-HAT n GAMEPAD-BUTTONS n GAMEPAD-MAPPED? ;
: REAL-SHIFT? ( -- flag ) SC-RSHIFT SCAN-HELD? ; \ false where only characters can be read, as in a terminal
: HOST-REAL ( -- )
 ['] REAL-NOW IS HOST-NOW ['] MS IS HOST-WAIT ['] INKEY IS HOST-KEY ['] KEY-HELD? IS HOST-HELD? ['] REAL-SHIFT? IS HOST-SHIFT?
 ['] REAL-FOCUS? IS HOST-FOCUS? ['] WINDOW-CLOSES IS HOST-CLOSES
 ['] REAL-OPEN IS HOST-OPEN ['] REAL-SHOW IS HOST-SHOW ['] REAL-CLOSE IS HOST-CLOSE
 ['] REAL-PADS IS HOST-PADS ['] REAL-PAD IS HOST-PAD
 ['] REAL-SOUND-OPEN IS HOST-SOUND-OPEN ['] REAL-SOUND-CLOSE IS HOST-SOUND-CLOSE
 ['] REAL-SOUND-WRITE IS HOST-SOUND-WRITE ['] REAL-SOUND-QUEUED IS HOST-SOUND-QUEUED ;
HOST-REAL

\ ---- Buttons, in the order of the NES: 0 A, 1 B, 2 Select, 3 Start, 4 up, 5 down, 6 left, 7 right
27 CONSTANT QUIT-KEY K-F5 CONSTANT RESET-KEY
K-F3 CONSTANT STATE-SAVE-KEY K-F4 CONSTANT STATE-LOAD-KEY
CREATE KEYS 8 CELLS ALLOT
: NES-KEY! ( key button -- )
 DUP 0 8 WITHIN 0= 2 PICK 1 512 WITHIN 0= OR 2 PICK QUIT-KEY = OR 2 PICK RESET-KEY = OR
 2 PICK STATE-SAVE-KEY = OR 2 PICK STATE-LOAD-KEY = OR IF BAD-SETTING THROW THEN
 CELLS KEYS + ! ;
: KEY-DEFAULTS ( -- )
 [CHAR] x 0 NES-KEY! [CHAR] z 1 NES-KEY! 9 2 NES-KEY! 13 3 NES-KEY!
 K-UP 4 NES-KEY! K-DOWN 5 NES-KEY! K-LEFT 6 NES-KEY! K-RIGHT 7 NES-KEY! ;
KEY-DEFAULTS
: HELD? ( key -- flag ) \ a letter counts with and without Shift
 DUP HOST-HELD? IF DROP TRUE EXIT THEN
 DUP 32 OR [CHAR] a [CHAR] z 1+ WITHIN OVER 128 < AND IF 32 XOR HOST-HELD? ELSE DROP FALSE THEN ;
: KEY-BUTTONS ( -- mask ) HOST-SHIFT? 4 AND 8 0 DO KEYS I CELLS + @ HELD? IF 1 I LSHIFT OR THEN LOOP ;

\ Gamepad buttons that count as A, B, Select and Start: bit masks, first for pads of unknown layout, then for the standard one.
\ Standard: A is the lower or right button, B the left or upper one. Unknown pads differ; NES-PAD! changes the choice.
CREATE PAD-MASKS %0110 , %1001 , $500 , $A00 , %0011 , %1100 , $10 , $40 ,
: NES-PAD! ( mask button standard? -- )
 OVER 0 4 WITHIN 0= IF BAD-SETTING THROW THEN 0<> 4 AND + CELLS PAD-MASKS + ! ;
CREATE AXES-SEEN 16 ALLOT \ an unknown pad gives -32768 until it is touched
: AXIS ( value axis pad standard? -- value )
 IF 2DROP EXIT THEN 2* + AXES-SEEN + OVER -32768 <> IF 1 OVER C! THEN C@ 0= IF DROP 0 THEN ;
: PAD-BUTTONS { pad | x y hat bits standard -- mask }
 pad HOST-PAD TO standard TO bits TO hat TO y TO x
 x 0 pad standard AXIS TO x y 1 pad standard AXIS TO y
 0 4 0 DO standard 0<> 4 AND I + CELLS PAD-MASKS + @ bits AND IF 1 I LSHIFT OR THEN LOOP
 y -16384 < hat 1 AND OR IF 16 OR THEN y 16384 > hat 4 AND OR IF 32 OR THEN
 x -16384 < hat 8 AND OR IF 64 OR THEN x 16384 > hat 2 AND OR IF 128 OR THEN
 standard IF bits 11 RSHIFT 15 AND 4 LSHIFT OR THEN ;
: NO-OPPOSITES ( mask -- mask ) \ a real cross cannot be pressed on both sides, and some games fail then
 DUP 48 AND 48 = IF 48 INVERT AND THEN DUP 192 AND 192 = IF 192 INVERT AND THEN ;
: BUTTONS-READ ( -- ) \ the keyboard and the first gamepad are player 1, the second gamepad is player 2
 HOST-PADS { pads -- } HOST-FOCUS? 0= IF 0 0 BUTTONS 2! EXIT THEN
 KEY-BUTTONS pads 0> IF 0 PAD-BUTTONS OR THEN NO-OPPOSITES BUTTONS !
 pads 1 > IF 1 PAD-BUTTONS NO-OPPOSITES ELSE 0 THEN BUTTONS CELL+ ! ;

\ ---- Time. The CPU makes 39375000 / 22 cycles in a second, so a cycle lasts 176 / 315 us and there are 60.1 pictures a second.
VARIABLE QUITTING VARIABLE CLOSES-BEFORE VARIABLE START-US VARIABLE START-CYCLE VARIABLE LAST-US VARIABLE SKIPPED
VARIABLE PICTURES-RUN VARIABLE PICTURES-SHOWN VARIABLE TIMES-LATE VARIABLE CLOCK-JUMPS \ of the last game
: REBASE ( us -- ) DUP LAST-US ! START-US ! CYCLES @ START-CYCLE ! ;
: DUE ( -- us ) CYCLES @ START-CYCLE @ - 176 315 */ START-US @ + ;
: CLOCK ( -- us ) \ the clock of the computer may be set while a game runs
 HOST-NOW DUP LAST-US @ - 0 1000001 WITHIN IF DUP LAST-US ! EXIT THEN 1 CLOCK-JUMPS +! DUP REBASE ;
: PACE ( -- late-us ) \ waits for the time of this picture
 BEGIN CLOCK DUE - DUP -1000 < WHILE DROP 1 HOST-WAIT REPEAT
 DUP 100000 > IF 1 TIMES-LATE +! LAST-US @ REBASE THEN ; \ too slow: the delay is not made up later
: SHOW-PICTURE ( late-us -- ) \ a slow computer shows at least every third picture
 16000 > SKIPPED @ 2 < AND IF 1 SKIPPED +! EXIT THEN 0 SKIPPED ! HOST-SHOW 1 PICTURES-SHOWN +! ;
INCLUDE emu/nes/state.fs
VARIABLE STATE-SAVE-DOWN VARIABLE STATE-LOAD-DOWN
: POLL { | reset quick-save quick-load -- }
 STATE-SAVE-KEY HOST-HELD? 0= IF FALSE STATE-SAVE-DOWN ! THEN
 STATE-LOAD-KEY HOST-HELD? 0= IF FALSE STATE-LOAD-DOWN ! THEN
 BEGIN HOST-KEY DUP -1 <> WHILE
  DUP QUIT-KEY = IF TRUE QUITTING ! THEN
  DUP STATE-SAVE-KEY = IF STATE-SAVE-DOWN @ 0= IF TRUE TO quick-save TRUE STATE-SAVE-DOWN ! THEN THEN
  DUP STATE-LOAD-KEY = IF STATE-LOAD-DOWN @ 0= IF TRUE TO quick-load TRUE STATE-LOAD-DOWN ! THEN THEN
  RESET-KEY = IF TRUE TO reset THEN
 REPEAT DROP
 HOST-CLOSES CLOSES-BEFORE @ <> IF TRUE QUITTING ! THEN reset IF NES-RESET THEN BUTTONS-READ
 quick-save IF STATE-SAVE-QUICK THEN quick-load IF STATE-LOAD-QUICK THEN ;
: GAME-LOOP ( -- )
 HOST-OPEN HOST-SHOW HOST-CLOSES CLOSES-BEFORE !
 STATE-RESTORED @ IF STATE-SOUND-START ELSE SOUND-START THEN HOST-NOW REBASE
 BEGIN POLL QUITTING @ 0= WHILE RUN-PICTURE 1 PICTURES-RUN +! SOUND-SEND SAVE-SOMETIMES PACE SHOW-PICTURE REPEAT ;
: AFTER ( error xt -- error ) CATCH OVER IF DROP ELSE NIP THEN ; \ the first error counts
: NES-RUN ( -- ) \ until Esc or the close button; the machine keeps its state
 SCALE @ 1 9 WITHIN 0= IF BAD-SETTING THROW THEN
 FALSE QUITTING ! 0 SKIPPED ! 0 PICTURES-RUN ! 0 PICTURES-SHOWN ! 0 TIMES-LATE ! 0 CLOCK-JUMPS ! AXES-SEEN 16 ERASE
 FALSE STATE-SAVE-DOWN ! FALSE STATE-LOAD-DOWN !
 ['] GAME-LOOP CATCH ['] SAVE-STORE AFTER ['] SOUND-STOP AFTER ['] HOST-CLOSE AFTER THROW ;
: NES-PLAY ( c-addr u -- ) LOAD-GAME NES-RUN ;

\ ---- The command line
: ERROR-TEXT ( n -- )
 CASE
 NOT-INES OF ." this is not an .nes file" ENDOF
 OTHER-MAPPER OF ." this kind of cartridge is not supported yet (only mappers 0 to 4)" ENDOF
 SHORT-FILE OF ." the file is shorter than its header says" ENDOF
 NOT-ONE-GAME OF ." the ZIP file must hold exactly one .nes file: unpack it and choose one" ENDOF
 BAD-OPCODE OF ." the game used an instruction that stops the CPU, $" R.PC @ READ BASE @ HEX SWAP 0 <# # # #> TYPE ."  at $" PC@ 0 <# # # # # #> TYPE BASE ! ENDOF
 BAD-SAVE OF ." the save file (.sav beside the game) cannot be written, or its size is not 8192 bytes" ENDOF
 BAD-STATE OF ." invalid state file or output path" ENDOF
 OTHER-STATE OF ." the state is for a different ROM or state format" ENDOF
 BAD-SETTING OF ." invalid option or setting; use --help" ENDOF
 DUP -1024 -511 WITHIN IF ." cannot read or write a file, " THEN DUP ." error " . ENDCASE ;
: USAGE ( -- ) ." Usage: sigma emu/nes/play.fs game.nes [--state FILE] [--load-state FILE]" CR
 ." A ZIP with exactly one .nes game is also accepted." CR
 ." Keys: arrows, X = A, Z = B, Enter = Start, right Shift or Tab = Select, F5 = reset, Esc = quit" CR
 ." F3 = save machine state, F4 = restore; default: game.nss beside the ROM or ZIP." CR
 ." --state FILE       use FILE for F3/F4 instead of game.nss" CR
 ." --load-state FILE  load this state after the ROM; use it for F3/F4 unless --state is given" CR
 ." --help             show this help. Battery-backed game.sav is separate." CR ;
CREATE COMMAND-GAME 1024 ALLOT VARIABLE COMMAND-GAME#
CREATE COMMAND-STATE 1024 ALLOT VARIABLE COMMAND-STATE#
: COMMAND-STATE! ( -- )
 NEXT-ARG DUP 1 1001 WITHIN 0= IF 2DROP BAD-SETTING THROW THEN
 DUP COMMAND-STATE# ! COMMAND-STATE SWAP MOVE ;
: COMMAND-OPTION ( a n -- )
 2DUP S" --state" COMPARE 0= IF 2DROP NEXT-ARG NES-STATE! EXIT THEN
 2DUP S" --load-state" COMPARE 0= IF 2DROP COMMAND-STATE! EXIT THEN
 ." Unknown option: " TYPE CR BAD-SETTING THROW ;
: COMMAND-PLAY ( -- )
 0 COMMAND-GAME# ! 0 COMMAND-STATE# !
 NEXT-ARG 2DUP S" --help" COMPARE 0= IF 2DROP USAGE EXIT THEN
 DUP 1 1001 WITHIN 0= IF 2DROP BAD-SETTING THROW THEN
 OVER C@ [CHAR] - = IF 2DROP BAD-SETTING THROW THEN
 DUP COMMAND-GAME# ! COMMAND-GAME SWAP MOVE
 BEGIN NEXT-ARG DUP WHILE COMMAND-OPTION REPEAT 2DROP
 COMMAND-STATE# @ STATE-CUSTOM @ 0= AND IF COMMAND-STATE COMMAND-STATE# @ NES-STATE! THEN
 COMMAND-GAME COMMAND-GAME# @ LOAD-GAME
 COMMAND-STATE# @ IF COMMAND-STATE COMMAND-STATE# @ NES-STATE-LOAD ." NES state restored: " COMMAND-STATE COMMAND-STATE# @ TYPE CR THEN
 NES-RUN ;
: PLAY-ARGUMENT ( -- )
 ['] COMMAND-PLAY CATCH ?DUP IF ." NES: " ERROR-TEXT CR QUIT THEN ;
\ As a library: no argument, or -e first.
: PLAY-START ( -- ) 1 ARG DUP 0= IF 2DROP EXIT THEN S" -e" COMPARE 0= IF EXIT THEN PLAY-ARGUMENT BYE ;
PREVIOUS PREVIOUS PREVIOUS PREVIOUS PREVIOUS PREVIOUS PREVIOUS DEFINITIONS
BASE !
ALSO NES ' PLAY-START PREVIOUS EXECUTE
