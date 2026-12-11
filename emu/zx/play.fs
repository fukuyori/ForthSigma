\ Playing ZX Spectrum 48K and 128K programs in a window with sound. From the command line: sigma emu/zx/play.fs game.tap
\ (.sna, .z80, .tap, .tzx, or a .zip with them: game.zip NAME chooses one; --128 first: a tape on the 128K; a snapshot
\ chooses its machine). INCLUDE emu/zx/play.fs only loads the words: S" game.tap" ZX-PLAY (a tape on the machine
\ chosen by 48K or 128K)
[UNDEFINED] SPECTRUM [IF] INCLUDE emu/zx/load.fs [THEN]
REQUIRE-GRAPHICS REQUIRE-EXTENSION REQUIRE-AUDIO
BASE @ DECIMAL
ALSO AUDIO ALSO EXTENSION ALSO GRAPHICS ALSO Z80 ALSO SPECTRUM DEFINITIONS

\ ---- Files: one of the four, or a ZIP file with them. Nothing is unpacked to the disk. When a ZIP file holds more
\ than one, ZIP-CHOOSE names the one to load: its name in the ZIP file, with or without the folders, case ignored.
-4596 CONSTANT NOT-ONE-PROGRAM \ several programs in a ZIP file, and none chosen (FOUND-NAMES lists them)
-4597 CONSTANT BAD-SETTING
-4598 CONSTANT TOO-BIG
-4589 CONSTANT NO-PROGRAM \ no program in a ZIP file, or none of the chosen name
$400000 CONSTANT FILE-LIMIT \ bytes of one file in a ZIP file
: BASE-NAME { a n | from -- a' n' } \ without the folders
 n 0 ?DO a I + C@ [CHAR] / = IF I 1+ TO from THEN LOOP a from + n from - ;
: PROGRAM-NAME? ( a n -- flag ) \ a known extension, and not one of the ._ files that macOS adds
 2DUP KIND OTHER-FILE = IF 2DROP FALSE EXIT THEN
 BASE-NAME DUP 2 < IF 2DROP TRUE EXIT THEN DROP 2 S" ._" COMPARE 0<> ;
: UPPER ( char -- char ) DUP [CHAR] a [CHAR] z 1+ WITHIN IF 32 - THEN ;
: SAME-NAME? { a n b m -- flag } \ case ignored
 n m <> IF FALSE EXIT THEN n 0 ?DO a I + C@ UPPER b I + C@ UPPER <> IF FALSE UNLOOP EXIT THEN LOOP TRUE ;
CREATE ZIP-CHOICE 256 ALLOT VARIABLE ZIP-CHOICE# \ 0: none chosen
: ZIP-CHOOSE ( c-addr u -- ) \ 0 0 ZIP-CHOOSE: none
 DUP 255 U> IF 2DROP BAD-SETTING THROW THEN DUP ZIP-CHOICE# ! ZIP-CHOICE SWAP MOVE ;
: CHOSEN? ( a n -- flag ) \ a program, and the chosen one if one is chosen
 2DUP PROGRAM-NAME? 0= IF 2DROP FALSE EXIT THEN ZIP-CHOICE# @ 0= IF 2DROP TRUE EXIT THEN
 2DUP ZIP-CHOICE ZIP-CHOICE# @ SAME-NAME? IF 2DROP TRUE EXIT THEN
 BASE-NAME ZIP-CHOICE ZIP-CHOICE# @ SAME-NAME? ;
CREATE FOUND-NAMES 2048 ALLOT VARIABLE FOUND-NAMES# \ the programs of the last ZIP file, one in a line
: FOUND+ ( a n -- ) \ what does not fit is left out
 DUP 1+ FOUND-NAMES# @ + 2048 > IF 2DROP EXIT THEN
 TUCK FOUND-NAMES FOUND-NAMES# @ + SWAP MOVE FOUND-NAMES# +! 10 FOUND-NAMES FOUND-NAMES# @ + C! 1 FOUND-NAMES# +! ;
: ZIP-PROGRAM { zip | found count -- addr len kind } \ in memory from ALLOCATE
 0 FOUND-NAMES# !
 zip ZIP-COUNT 0 ?DO I zip ZIP-NAME 2DUP CHOSEN? IF FOUND+ I TO found count 1+ TO count ELSE 2DROP THEN LOOP
 count 0= IF NO-PROGRAM THROW THEN count 1 <> IF NOT-ONE-PROGRAM THROW THEN
 found zip ZIP-SIZE DUP FILE-LIMIT > IF TOO-BIG THROW THEN
 1 MAX DUP ALLOCATE THROW { size bytes -- }
 bytes size found zip ZIP-READ ?DUP IF NIP bytes FREE DROP THROW THEN
 bytes SWAP found zip ZIP-NAME KIND ;
: ZIP-FILE? ( c-addr u -- flag ) \ by its first bytes
 R/O BIN OPEN-FILE THROW >R PAD 4 R@ READ-FILE R> CLOSE-FILE DROP THROW 4 = PAD 4 S\" PK\x03\x04" COMPARE 0= AND ;
VARIABLE LOADED-KIND \ of the last program
: LOAD-ZIP ( c-addr u -- )
 ZIP-OPEN THROW >R R@ ['] ZIP-PROGRAM CATCH DUP IF NIP THEN R> ZIP-CLOSE DROP THROW
 DUP LOADED-KIND ! LOAD-BYTES ;
: LOAD-PROGRAM ( c-addr u -- ) \ a name chosen for a file that is not a ZIP file: BAD-SETTING
 2DUP ZIP-FILE? IF LOAD-ZIP EXIT THEN ZIP-CHOICE# @ IF 2DROP BAD-SETTING THROW THEN 2DUP KIND LOADED-KIND ! LOAD-FILE ;

\ ---- The host. The tests replace these words by a scripted clock, keyboard, window, gamepads and sound device.
DEFER HOST-NOW ( -- us ) DEFER HOST-WAIT ( ms -- ) DEFER HOST-KEY ( -- key | -1 )
DEFER HOST-HELD? ( key -- flag ) DEFER HOST-SCAN? ( scancode -- flag )
DEFER HOST-SCANS? ( -- flag ) \ keys can be read where they are (a window), not only as characters (a terminal)
DEFER HOST-FOCUS? ( -- flag ) DEFER HOST-CLOSES ( -- n )
DEFER HOST-OPEN ( -- ) DEFER HOST-SHOW ( -- ) DEFER HOST-CLOSE ( -- )
DEFER HOST-PADS ( -- n ) \ reads the gamepads: how many
DEFER HOST-PAD ( n -- x y hat buttons standard? ) \ x and y -32768..32767
DEFER HOST-SOUND-OPEN ( -- ) DEFER HOST-SOUND-CLOSE ( -- )
DEFER HOST-SOUND-WRITE ( c-addr n -- written ) DEFER HOST-SOUND-QUEUED ( -- n )

VARIABLE SCALE 3 SCALE ! \ window size
CREATE COLOURS \ red, green and blue of the 16 colours; 8-15 bright
 $000000 , $0000D7 , $D70000 , $D700D7 , $00D700 , $00D7D7 , $D7D700 , $D7D7D7 ,
 $000000 , $0000FF , $FF0000 , $FF00FF , $00FF00 , $00FFFF , $FFFF00 , $FFFFFF ,
: DRAW-PICTURE ( -- ) PIXELS 320 240 COLOURS 0 0 -1 GFX-INDEXED ;
VARIABLE OLD-TARGET VARIABLE WINDOW? \ a picture in a terminal has no focus to lose
: REAL-NOW ( -- us ) UTIME DROP ;
: REAL-OPEN ( -- )
 GFX-TARGET@ OLD-TARGET ! SCREEN DRAW-TO 320 240 GFX-INIT 320 SCALE @ * 240 SCALE @ * WINDOW-SIZE
 0 WINDOW-FIT FALSE WINDOW-SMOOTH TRUE WINDOW-KEEP-OPEN ;
: REAL-SHOW ( -- ) DRAW-PICTURE SHOW WINDOW-OPEN? WINDOW? ! ;
: REAL-FOCUS? ( -- flag ) WINDOW? @ 0= WINDOW-FOCUSED? OR ;
: REAL-CLOSE ( -- ) FALSE WINDOW-KEEP-OPEN WINDOW-CLOSE FALSE WINDOW? ! OLD-TARGET @ DRAW-TO ;
VARIABLE PADS-GONE \ no way to read gamepads here: do not try again
: REAL-PADS ( -- n ) PADS-GONE @ IF 0 EXIT THEN GAMEPAD-POLL DUP 0< IF DROP 0 TRUE PADS-GONE ! THEN ;
: REAL-PAD { n -- x y hat buttons standard? }
 0 n GAMEPAD-AXIS 1 n GAMEPAD-AXIS 0 n GAMEPAD-HAT n GAMEPAD-BUTTONS n GAMEPAD-MAPPED? ;
VARIABLE PCM
: REAL-SOUND-OPEN ( -- ) 48000 1 8192 PCM-OPEN THROW PCM ! ;
: REAL-SOUND-WRITE ( c-addr n -- written ) PCM @ PCM-WRITE THROW ;
: REAL-SOUND-QUEUED ( -- n ) PCM @ PCM-QUEUED THROW ;
: REAL-SOUND-CLOSE ( -- ) PCM @ IF PCM @ PCM-CLOSE THROW 0 PCM ! THEN ; \ kept for another try when it fails
: REAL-SCANS? ( -- flag ) WINDOW? @ ;
: HOST-REAL ( -- )
 ['] REAL-NOW IS HOST-NOW ['] MS IS HOST-WAIT ['] INKEY IS HOST-KEY ['] KEY-HELD? IS HOST-HELD? ['] SCAN-HELD? IS HOST-SCAN? ['] REAL-SCANS? IS HOST-SCANS?
 ['] REAL-FOCUS? IS HOST-FOCUS? ['] WINDOW-CLOSES IS HOST-CLOSES
 ['] REAL-OPEN IS HOST-OPEN ['] REAL-SHOW IS HOST-SHOW ['] REAL-CLOSE IS HOST-CLOSE
 ['] REAL-PADS IS HOST-PADS ['] REAL-PAD IS HOST-PAD
 ['] REAL-SOUND-OPEN IS HOST-SOUND-OPEN ['] REAL-SOUND-CLOSE IS HOST-SOUND-CLOSE
 ['] REAL-SOUND-WRITE IS HOST-SOUND-WRITE ['] REAL-SOUND-QUEUED IS HOST-SOUND-QUEUED ;
HOST-REAL

\ ---- The keyboard. Each key of the PC: its scancode (the key where it is, read in a window), its character (read in a
\ terminal, which gives only characters; 0 none) and one or two keys of the Spectrum as row * 8 + bit (-1 none).
27 CONSTANT QUIT-KEY K-F5 CONSTANT RESET-KEY K-F2 CONSTANT PAUSE-KEY
0 CONSTANT CAPS-SHIFT 57 CONSTANT SYMBOL-SHIFT
CREATE KEYMAP 80 4 * CELLS ALLOT VARIABLE KEYMAP#
: KEY, ( scancode char key1 key2 -- ) KEYMAP KEYMAP# @ 4 * CELLS + >R R@ 3 CELLS + ! R@ 2 CELLS + ! R@ CELL+ ! R> ! 1 KEYMAP# +! ;
: SC-OF ( char -- scancode ) \ letters and digits, as USB numbers them
 DUP [CHAR] A [CHAR] Z 1+ WITHIN IF [CHAR] A - SC-A + EXIT THEN
 DUP [CHAR] 0 = IF DROP SC-0 EXIT THEN [CHAR] 1 - SC-1 + ;
: ROW, ( row c-addr u -- ) \ the five keys of a half-row, the outer one first; letters and digits only
 0 ?DO OVER 8 * I + OVER I + C@ DUP [CHAR] A [CHAR] Z 1+ WITHIN OVER [CHAR] 0 [CHAR] 9 1+ WITHIN OR IF
  DUP SC-OF SWAP DUP [CHAR] A [CHAR] Z 1+ WITHIN 32 AND OR ROT -1 KEY, ELSE 2DROP THEN LOOP 2DROP ;
:NONAME
 0 S" .ZXCV" ROW, 1 S" ASDFG" ROW, 2 S" QWERT" ROW, 3 S" 12345" ROW, 4 S" 09876" ROW, 5 S" POIUY" ROW, 6 S" .LKJH" ROW,
 7 S" ..MNB" ROW,
 SC-RETURN 13 48 -1 KEY, SC-SPACE 32 56 -1 KEY,
 SC-LSHIFT 0 CAPS-SHIFT -1 KEY, SC-RSHIFT 0 CAPS-SHIFT -1 KEY,
 SC-LCTRL 0 SYMBOL-SHIFT -1 KEY, SC-RCTRL 0 SYMBOL-SHIFT -1 KEY, SC-LALT 0 SYMBOL-SHIFT -1 KEY, SC-RALT 0 SYMBOL-SHIFT -1 KEY,
 SC-BACKSPACE K-BACKSPACE CAPS-SHIFT 32 KEY, \ DELETE: CAPS SHIFT and 0
 SC-LEFT K-LEFT CAPS-SHIFT 28 KEY, SC-DOWN K-DOWN CAPS-SHIFT 36 KEY, SC-UP K-UP CAPS-SHIFT 35 KEY, SC-RIGHT K-RIGHT CAPS-SHIFT 34 KEY,
 ; EXECUTE
: SPECTRUM-KEY ( key -- ) \ pressed
 DUP 0< IF DROP EXIT THEN DUP 3 RSHIFT KEY-ROWS + DUP C@ ROT 7 AND 1 SWAP LSHIFT INVERT AND SWAP C! ;
: CHAR-HELD? ( char -- flag ) \ a letter counts with and without Shift
 DUP 0= IF EXIT THEN DUP HOST-HELD? IF DROP TRUE EXIT THEN
 DUP [CHAR] a [CHAR] z 1+ WITHIN IF 32 XOR HOST-HELD? ELSE DROP FALSE THEN ;
VARIABLE SINCLAIR \ TRUE: the arrows and the gamepad are Sinclair joystick 1, as many 128K games of the +2 want it: the
\ keys 6 left, 7 right, 8 down, 9 up and 0 fire. FALSE (at first): the arrows are the cursor keys, the gamepad Kempston.
: SINCLAIR-KEY ( scancode -- key | -1 ) \ for an arrow
 CASE SC-LEFT OF 36 ENDOF SC-RIGHT OF 35 ENDOF SC-DOWN OF 34 ENDOF SC-UP OF 33 ENDOF -1 SWAP ENDCASE ;
: KEYS-READ ( -- ) \ into KEY-ROWS
 KEYS-UP HOST-FOCUS? 0= IF EXIT THEN HOST-SCANS? { scans }
 KEYMAP# @ 0 ?DO KEYMAP I 4 * CELLS + DUP scans IF @ HOST-SCAN? ELSE CELL+ @ CHAR-HELD? THEN IF
  DUP @ SINCLAIR @ IF SINCLAIR-KEY ELSE DROP -1 THEN
  DUP 0< IF DROP DUP 2 CELLS + @ SPECTRUM-KEY DUP 3 CELLS + @ SPECTRUM-KEY ELSE SPECTRUM-KEY THEN THEN DROP LOOP ;

\ ---- The Kempston joystick at the odd ports whose bits 5-7 are 0, as in Fuse: 1 right, 2 left, 4 down, 8 up, 16 fire.
\ It is the first gamepad: the stick, the cross or the hat, and fire on any of the four buttons on the face.
VARIABLE KEMPSTON
: KEMPSTON-PORT ( port -- byte ) DUP $E0 AND IF DROP FLOATING ELSE DROP KEMPSTON @ THEN ;
' KEMPSTON-PORT IS ODD-PORT
CREATE AXES-SEEN 2 ALLOT \ an unknown pad gives -32768 until it is touched
: AXIS ( value axis standard? -- value )
 IF DROP EXIT THEN AXES-SEEN + OVER -32768 <> IF 1 OVER C! THEN C@ 0= IF DROP 0 THEN ;
: PAD-BITS { | x y hat bits standard -- byte }
 0 HOST-PAD TO standard TO bits TO hat TO y TO x x 0 standard AXIS TO x y 1 standard AXIS TO y
 bits 15 AND IF 16 ELSE 0 THEN
 x 16384 > hat 2 AND OR IF 1 OR THEN x -16384 < hat 8 AND OR IF 2 OR THEN
 y 16384 > hat 4 AND OR IF 4 OR THEN y -16384 < hat 1 AND OR IF 8 OR THEN
 standard IF bits 11 RSHIFT 1 AND 8 * OR bits 12 RSHIFT 1 AND 4 * OR bits 13 RSHIFT 1 AND 2 * OR bits 14 RSHIFT 1 AND OR THEN
 DUP 3 AND 3 = IF 3 INVERT AND THEN DUP 12 AND 12 = IF 12 INVERT AND THEN ; \ not both sides at once
: SINCLAIR-PAD ( bits -- ) \ the Kempston bits as the keys of Sinclair joystick 1
 DUP 1 AND IF 35 SPECTRUM-KEY THEN DUP 2 AND IF 36 SPECTRUM-KEY THEN DUP 4 AND IF 34 SPECTRUM-KEY THEN
 DUP 8 AND IF 33 SPECTRUM-KEY THEN 16 AND IF 32 SPECTRUM-KEY THEN ;
: PAD-READ ( -- ) \ after KEYS-READ
 HOST-PADS 0> HOST-FOCUS? AND IF PAD-BITS ELSE 0 THEN SINCLAIR @ IF SINCLAIR-PAD 0 THEN KEMPSTON ! ;

\ ---- LOAD "" typed for a tape: J, SYMBOL SHIFT with P twice, ENTER; each key down for 3 pictures, then up for 12,
\ from TYPE-AT pictures after the start, when the ROM waits for a key. On the 128K ENTER, which chooses Tape Loader, the
\ first line of its menu.
100 CONSTANT TYPE-AT
VARIABLE TYPING \ pictures since the start while typing, or -1
: TYPED ( -- ) \ after KEYS-READ
 TYPING @ DUP 0< IF DROP EXIT THEN 1 TYPING +! TYPE-AT - DUP 0< IF DROP EXIT THEN
 IS-128K @ IF DUP 3 < IF 48 SPECTRUM-KEY THEN 15 < 0= IF -1 TYPING ! THEN EXIT THEN
 DUP 60 > IF DROP -1 TYPING ! EXIT THEN 15 /MOD SWAP 3 < IF
  CASE 0 OF 51 SPECTRUM-KEY ENDOF 1 OF SYMBOL-SHIFT SPECTRUM-KEY 40 SPECTRUM-KEY ENDOF
   2 OF SYMBOL-SHIFT SPECTRUM-KEY 40 SPECTRUM-KEY ENDOF 3 OF 48 SPECTRUM-KEY ENDOF ENDCASE
 ELSE DROP THEN ;

\ ---- Sound: the samples of each picture, 48000 a second, to one PCM stream. The stream sets the speed.
TRUE VALUE SOUND-ON           \ FALSE TO SOUND-ON: the next program is silent
VARIABLE SOUND-OPEN?
2400 CONSTANT SOUND-GOAL      \ samples in the stream after each picture: 50 ms
VARIABLE SOUND-GAPS VARIABLE SOUND-LOST \ of the last run: how often the stream was empty; samples that were left out
VARIABLE SOUND-ERROR          \ of the last run: why the stream did not open, or 0
VARIABLE RESUMED              \ after a pause the stream is empty, which is no gap
CREATE FILLING SOUND-GOAL 2* ALLOT
: SOUND-PUT ( c-addr n -- ) TUCK HOST-SOUND-WRITE - SOUND-LOST +! ;
: LEVEL ( -- n ) SAMPLE# @ IF SAMPLES SAMPLE# @ 1- 2* + W@ ELSE 0 THEN ; \ the last sample
: SOUND-FILL ( -- ) \ the level that the beeper holds, so that there is no click
 LEVEL SOUND-GOAL 0 DO DUP FILLING I 2* + W! LOOP DROP FILLING SOUND-GOAL SOUND-PUT ;
: SOUND-STOP ( -- ) SOUND-OPEN? @ IF HOST-SOUND-CLOSE FALSE SOUND-OPEN? ! THEN ; \ after an error the next run tries again
: SOUND-START ( -- ) \ without a sound device the game goes on silent, at the speed of the clock
 SOUND-STOP 0 SOUND-GAPS ! 0 SOUND-LOST ! FALSE RESUMED ! 0 SOUND-ERROR !
 SOUND-ON IF ['] HOST-SOUND-OPEN CATCH ?DUP IF SOUND-ERROR ! EXIT THEN TRUE SOUND-OPEN? ! 0 SAMPLE# ! SOUND-FILL THEN ;
: SOUND-SEND ( -- ) \ after each picture
 SOUND-OPEN? @ 0= IF EXIT THEN
 HOST-SOUND-QUEUED 0= IF RESUMED @ 0= IF 1 SOUND-GAPS +! THEN SOUND-FILL THEN FALSE RESUMED !
 SAMPLES SAMPLE# @ SOUND-PUT ;

\ ---- Time. A picture lasts 69888 T-states of 3.5 MHz: 19968 us; on the 128K 70908 of 3.5469 MHz: 19992 us. With sound,
\ the game waits while the stream holds more than SOUND-GOAL samples, but never more than 40 waits of 1 ms (two
\ pictures); without sound it keeps to the clock.
19968 VALUE PICTURE-US \ set by PLAY-RUN for the machine
VARIABLE QUITTING VARIABLE PAUSED VARIABLE CLOSES-BEFORE VARIABLE START-US VARIABLE LAST-US VARIABLE SKIPPED
VARIABLE PICTURES-RUN VARIABLE PICTURES-SHOWN VARIABLE TIMES-LATE VARIABLE CLOCK-JUMPS VARIABLE SINCE-START \ of the last run
: REBASE ( us -- ) DUP LAST-US ! START-US ! 0 SINCE-START ! ;
: DUE ( -- us ) SINCE-START @ PICTURE-US * START-US @ + ;
: CLOCK ( -- us ) \ the clock of the computer may be set while a game runs
 HOST-NOW DUP LAST-US @ - 0 1000001 WITHIN IF DUP LAST-US ! EXIT THEN 1 CLOCK-JUMPS +! DUP REBASE ;
: SOUND-PACE ( -- late-us )
 0 BEGIN HOST-SOUND-QUEUED SOUND-GOAL > OVER 40 < AND WHILE 1 HOST-WAIT 1+ REPEAT DROP
 HOST-SOUND-QUEUED SOUND-GOAL 2/ < IF PICTURE-US ELSE 0 THEN CLOCK REBASE ; \ little in the stream: behind
: CLOCK-PACE ( -- late-us )
 1 SINCE-START +! BEGIN CLOCK DUE - DUP -1000 < WHILE DROP 1 HOST-WAIT REPEAT
 DUP 100000 > IF 1 TIMES-LATE +! LAST-US @ REBASE THEN ; \ too slow: the delay is not made up later
: PACE ( -- late-us ) SOUND-OPEN? @ IF SOUND-PACE ELSE CLOCK-PACE THEN ;
: SHOW-PICTURE ( late-us -- ) \ a slow computer shows at least every third picture
 16000 > SKIPPED @ 2 < AND IF 1 SKIPPED +! EXIT THEN 0 SKIPPED ! HOST-SHOW 1 PICTURES-SHOWN +! ;
: POLL { | resetting pausing -- }
 BEGIN HOST-KEY DUP -1 <> WHILE
  DUP QUIT-KEY = IF TRUE QUITTING ! THEN DUP RESET-KEY = IF TRUE TO resetting THEN PAUSE-KEY = IF TRUE TO pausing THEN
 REPEAT DROP
 HOST-CLOSES CLOSES-BEFORE @ <> IF TRUE QUITTING ! THEN
 pausing IF PAUSED @ 0= PAUSED ! TRUE RESUMED ! THEN
 resetting IF RESET-BUTTON -1 TYPING ! THEN KEYS-READ PAD-READ ;
: GAME-LOOP ( -- )
 HOST-OPEN HOST-SHOW HOST-CLOSES CLOSES-BEFORE ! SOUND-START HOST-NOW REBASE
 BEGIN POLL QUITTING @ 0= WHILE
  PAUSED @ IF 20 HOST-WAIT HOST-SHOW HOST-NOW REBASE
  ELSE TYPED FRAME 1 PICTURES-RUN +! SOUND-SEND PACE SHOW-PICTURE THEN \ no typing while paused
 REPEAT ;
: AFTER ( error xt -- error ) CATCH OVER IF DROP ELSE NIP THEN ; \ the first error counts
: PLAY-RUN ( -- ) \ until Esc or the close button; the machine keeps its state
 SCALE @ 1 9 WITHIN 0= IF BAD-SETTING THROW THEN IS-128K @ IF 19992 ELSE 19968 THEN TO PICTURE-US
 FALSE QUITTING ! FALSE PAUSED ! 0 SKIPPED ! 0 PICTURES-RUN ! 0 PICTURES-SHOWN ! 0 TIMES-LATE ! 0 CLOCK-JUMPS !
 AXES-SEEN 2 ERASE ['] GAME-LOOP CATCH ['] SOUND-STOP AFTER ['] HOST-CLOSE AFTER KEYS-UP 0 KEMPSTON ! THROW ;
: ZX-PLAY ( c-addr u -- ) \ a tape gets LOAD "" typed, or on the 128K Tape Loader chosen
 LOAD-PROGRAM LOADED-KIND @ TAPE-FILE = IF 0 ELSE -1 THEN TYPING ! PLAY-RUN ;

\ ---- The command line
: ERROR-TEXT ( n -- )
 CASE
 -4590 OF ." the program used IM 0 with a byte on the bus that is not RST" ENDOF
 -4591 OF ." the ROM files emu/zx/48.rom, 128-0.rom and 128-1.rom must be 16384 bytes" ENDOF
 -4593 OF ." this is not a 48K or 128K snapshot, or it is broken" ENDOF
 -4594 OF ." this tape cannot be read: only standard speed blocks are supported" ENDOF
 -4595 OF ." the file must be .sna, .z80, .tap, .tzx or .zip" ENDOF
 NOT-ONE-PROGRAM OF ." the ZIP file holds more than one program; add the name of one after the file:" CR
  FOUND-NAMES FOUND-NAMES# @ 1- 0 MAX TYPE ENDOF
 NO-PROGRAM OF ZIP-CHOICE# @ IF ." the ZIP file has no program " ZIP-CHOICE ZIP-CHOICE# @ TYPE
  ELSE ." the ZIP file holds no .sna, .z80, .tap or .tzx file" THEN ENDOF
 TOO-BIG OF ." the file in the ZIP file is too big" ENDOF
 BAD-SETTING OF ." invalid option or setting; use --help" ENDOF
 DUP -1024 -511 WITHIN IF ." cannot read a file, " THEN DUP ." error " . ENDCASE ;
: USAGE ( -- ) ." Usage: sigma emu/zx/play.fs [--128] [--sinclair] FILE [NAME]   (.sna, .z80, .tap, .tzx, or a ZIP)" CR
 ." NAME chooses the program in a ZIP file that holds more than one." CR
 ." A tape runs on the 48K, with --128 on the 128K; a snapshot chooses its machine." CR
 ." A tape gets LOAD " [CHAR] " DUP EMIT EMIT ."  typed for it, or on the 128K Tape Loader chosen." CR
 ." Keys: as on the Spectrum; Shift = CAPS SHIFT, Ctrl or Alt = SYMBOL SHIFT, Backspace = DELETE, arrows" CR
 ." = CAPS SHIFT and 5 to 8. A gamepad is a Kempston joystick. F2 = pause, F5 = reset, Esc = quit." CR
 ." --sinclair: the arrows and the gamepad are Sinclair joystick 1 (6 left, 7 right, 8 down, 9 up, 0 fire)." CR ;
: OPTION? ( c-addr u -- flag ) \ an option, taken
 2DUP S" --128" COMPARE 0= IF 2DROP 128K TRUE EXIT THEN
 S" --sinclair" COMPARE 0= IF TRUE SINCLAIR ! TRUE EXIT THEN FALSE ;
CREATE COMMAND-FILE 1024 ALLOT
: COMMAND-PLAY ( -- )
 NEXT-ARG 2DUP S" --help" COMPARE 0= IF 2DROP USAGE EXIT THEN
 48K FALSE SINCLAIR ! BEGIN 2DUP OPTION? WHILE 2DROP NEXT-ARG REPEAT
 DUP 1 1001 WITHIN 0= IF 2DROP BAD-SETTING THROW THEN OVER C@ [CHAR] - = IF 2DROP BAD-SETTING THROW THEN
 NEXT-ARG ZIP-CHOOSE \ any name, also one that starts with -
 NEXT-ARG NIP IF 2DROP BAD-SETTING THROW THEN
 TUCK COMMAND-FILE SWAP MOVE COMMAND-FILE SWAP ZX-PLAY ;
: PLAY-ARGUMENT ( -- ) ['] COMMAND-PLAY CATCH ?DUP IF ." ZX Spectrum: " ERROR-TEXT CR QUIT THEN ;
\ As a library: no argument, or -e first.
: PLAY-START ( -- ) 1 ARG DUP 0= IF 2DROP EXIT THEN S" -e" COMPARE 0= IF EXIT THEN PLAY-ARGUMENT BYE ;
PREVIOUS PREVIOUS PREVIOUS PREVIOUS PREVIOUS DEFINITIONS
BASE !
\ A script that loads play.fs for its words, with arguments of its own, defines NO-PLAY-START first
[UNDEFINED] NO-PLAY-START [IF] ALSO SPECTRUM ' PLAY-START PREVIOUS EXECUTE [THEN]
