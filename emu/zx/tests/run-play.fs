\ The player (play.fs) with a scripted clock, keyboard, window, gamepads and sound device. Run from the repository root:
\ sigma emu/zx/tests/run-play.fs   Exit code 1 when a check fails. No window is opened. It writes files zx-test.* here and
\ deletes them.
\ The command line of play.fs reads its arguments from T-ARGV here.
CREATE T-ARGV 4 2* CELLS ALLOT VARIABLE T-ARGC VARIABLE T-ARG#
: NEXT-ARG ( -- c-addr u ) T-ARG# @ T-ARGC @ < IF T-ARGV T-ARG# @ 2* CELLS + 2@ 1 T-ARG# +! ELSE 0 0 THEN ;
INCLUDE emu/zx/play.fs
ALSO AUDIO ALSO EXTENSION ALSO GRAPHICS ALSO Z80 ALSO SPECTRUM DEFINITIONS DECIMAL
VARIABLE CHECKS VARIABLE FAILURES
: CHECK ( actual expected c-addr u -- )
 2SWAP 2DUP = IF 2DROP 2DROP ELSE 2SWAP ." FAIL " TYPE ."  expected " . ." actual " . CR 1 FAILURES +! THEN 1 CHECKS +! ;
: NEAR ( actual expected within c-addr u -- ) 2>R >R 2DUP - ABS R> > IF 2R> CHECK ELSE 2DROP TRUE TRUE 2R> CHECK THEN ;

\ ---- The scripted host. One poll of the keys is one picture, and costs T-STEP us.
VARIABLE T-US VARIABLE T-STEP VARIABLE T-POLLS VARIABLE T-END VARIABLE T-CLOSES VARIABLE T-CLOSE-AT
VARIABLE T-OPENS VARIABLE T-SHUTS VARIABLE T-SHOWS VARIABLE T-FOCUS VARIABLE T-PADS VARIABLE T-ERROR VARIABLE T-CHAR
CREATE T-EVENTS 8 2* CELLS ALLOT VARIABLE T-EVENTS# \ poll and key
CREATE T-SCAN 256 ALLOT CREATE T-PAD 5 CELLS ALLOT VARIABLE T-GIVEN VARIABLE T-SCANS VARIABLE T-JUMP VARIABLE T-JUMP-AT VARIABLE T-JUMPING
: EVENT ( key poll -- ) T-EVENTS T-EVENTS# @ 2* CELLS + 2! 1 T-EVENTS# +! ;
: S-NOW ( -- us ) T-US @ ;
: S-WAIT ( ms -- ) 1000 * T-US +! T-JUMPING @ IF FALSE T-JUMPING ! T-JUMP @ T-US +! THEN ; \ the clock is set while waiting
: S-KEY ( -- key | -1 )
 T-GIVEN @ IF FALSE T-GIVEN ! -1 EXIT THEN 1 T-POLLS +! T-STEP @ T-US +! T-POLLS @ T-JUMP-AT @ = T-JUMPING !
 T-POLLS @ T-END @ = IF TRUE T-GIVEN ! 27 EXIT THEN
 T-EVENTS# @ 0 ?DO T-EVENTS I 2* CELLS + 2@ T-POLLS @ = IF TRUE T-GIVEN ! UNLOOP EXIT THEN DROP LOOP -1 ;
: S-HELD? ( key -- flag ) T-CHAR @ = ;
: S-SCANS? ( -- flag ) T-SCANS @ ;
: S-SCAN? ( scancode -- flag ) DUP 256 U< IF T-SCAN + C@ 0<> ELSE DROP FALSE THEN ;
: S-SHOW ( -- ) 1 T-SHOWS +! T-ERROR @ T-SHOWS @ 5 = AND THROW ;
: S-PAD ( n -- x y hat buttons standard? ) DROP 5 0 DO T-PAD I CELLS + @ LOOP ;
: S-FOCUS? T-FOCUS @ ; : S-CLOSES T-CLOSE-AT @ DUP IF T-POLLS @ > 0= THEN T-CLOSES @ + ;
: S-OPEN 1 T-OPENS +! ; : S-SHUT 1 T-SHUTS +! ; : S-PADS T-PADS @ ;
' S-NOW IS HOST-NOW ' S-WAIT IS HOST-WAIT ' S-KEY IS HOST-KEY ' S-HELD? IS HOST-HELD? ' S-SCAN? IS HOST-SCAN? ' S-SCANS? IS HOST-SCANS?
' S-FOCUS? IS HOST-FOCUS? ' S-CLOSES IS HOST-CLOSES ' S-OPEN IS HOST-OPEN ' S-SHOW IS HOST-SHOW ' S-SHUT IS HOST-CLOSE
' S-PADS IS HOST-PADS ' S-PAD IS HOST-PAD
\ The sound device plays T-RATE samples a second of the scripted clock, from T-ASLEEP us after it was opened. It holds
\ 8192; when it runs empty it waits for more.
VARIABLE T-RATE VARIABLE T-ASLEEP VARIABLE D-OPEN VARIABLE D-OPENS VARIABLE D-IN VARIABLE D-START VARIABLE D-HIGH VARIABLE D-LOW
VARIABLE D-ERROR VARIABLE D-STUCK VARIABLE D-BASE \ samples played before D-START
: PLAYED ( -- n ) T-US @ D-START @ - 0 MAX T-RATE @ 1000000 */ D-BASE @ + ;
: S-SOUND-QUEUED ( -- n ) \ empty: it waits for more from now
 PLAYED D-IN @ < 0= IF D-IN @ D-BASE ! T-US @ D-START @ MAX D-START ! THEN D-IN @ PLAYED - ;
: S-SOUND-WRITE ( c-addr n -- written )
 NIP 8192 S-SOUND-QUEUED - MIN DUP D-IN +! S-SOUND-QUEUED DUP D-HIGH @ MAX D-HIGH ! D-LOW @ MIN D-LOW ! ;
: S-SOUND-OPEN ( -- ) D-ERROR @ THROW D-OPEN @ IF -528 THROW THEN TRUE D-OPEN ! 1 D-OPENS +! 0 D-IN ! 0 D-BASE ! T-US @ T-ASLEEP @ + D-START ! 0 D-HIGH ! 99999 D-LOW ! ;
: S-SOUND-CLOSE ( -- ) D-STUCK @ IF -1 D-STUCK +! -528 THROW THEN FALSE D-OPEN ! ; \ fails D-STUCK times
' S-SOUND-OPEN IS HOST-SOUND-OPEN ' S-SOUND-CLOSE IS HOST-SOUND-CLOSE ' S-SOUND-QUEUED IS HOST-SOUND-QUEUED
' S-SOUND-WRITE IS HOST-SOUND-WRITE
: SCRIPT ( pictures -- ) \ Esc after so many
 1+ T-END ! 5000000000 T-US ! 3000 T-STEP ! 0 T-POLLS ! 7 T-CLOSES ! 0 T-CLOSE-AT ! 0 T-OPENS ! 0 T-SHUTS ! 0 T-SHOWS !
 TRUE T-FOCUS ! TRUE T-SCANS ! 0 T-JUMP-AT ! 0 T-JUMP ! FALSE T-JUMPING ! 0 T-PADS ! 0 T-ERROR ! 0 T-CHAR ! 0 T-EVENTS# ! T-SCAN 256 ERASE T-PAD 5 CELLS ERASE FALSE T-GIVEN !
 48000 T-RATE ! 0 T-ASLEEP ! 0 D-ERROR ! 0 D-OPENS ! TRUE TO SOUND-ON -1 TYPING ! ;
: USED ( -- us ) T-US @ 5000000000 - ;

\ ---- Keys
: KEYS-DOWN ( -- n ) 0 8 0 DO 8 LSHIFT KEY-ROWS 7 I - + C@ 31 XOR OR LOOP ; \ the keys down, bit row * 8 + bit
: BIT ( row bit -- n ) SWAP 8 * + 1 SWAP LSHIFT ;
: SCAN-KEY ( scancode -- rows ) T-SCAN 256 ERASE 1 SWAP T-SCAN + C! KEYS-READ KEYS-DOWN ;
: TEST-KEYS ( -- )
 0 SCRIPT
 SC-A SCAN-KEY 1 0 BIT S" A" CHECK SC-Z SCAN-KEY 0 1 BIT S" Z" CHECK SC-V SCAN-KEY 0 4 BIT S" V" CHECK SC-P SCAN-KEY 5 0 BIT S" P" CHECK
 SC-Y SCAN-KEY 5 4 BIT S" Y" CHECK SC-H SCAN-KEY 6 4 BIT S" H" CHECK SC-B SCAN-KEY 7 4 BIT S" B" CHECK SC-M SCAN-KEY 7 2 BIT S" M" CHECK
 SC-1 SCAN-KEY 3 0 BIT S" 1" CHECK SC-5 SCAN-KEY 3 4 BIT S" 5" CHECK SC-6 SCAN-KEY 4 4 BIT S" 6" CHECK SC-0 SCAN-KEY 4 0 BIT S" 0" CHECK
 SC-RETURN SCAN-KEY 6 0 BIT S" ENTER" CHECK SC-SPACE SCAN-KEY 7 0 BIT S" SPACE" CHECK
 SC-LSHIFT SCAN-KEY 0 0 BIT S" CAPS SHIFT" CHECK SC-RSHIFT SCAN-KEY 0 0 BIT S" right Shift" CHECK
 SC-LCTRL SCAN-KEY 7 1 BIT S" SYMBOL SHIFT" CHECK SC-RALT SCAN-KEY 7 1 BIT S" right Alt" CHECK
 SC-BACKSPACE SCAN-KEY 0 0 BIT 4 0 BIT OR S" DELETE" CHECK SC-LEFT SCAN-KEY 0 0 BIT 3 4 BIT OR S" left" CHECK
 SC-DOWN SCAN-KEY 0 0 BIT 4 4 BIT OR S" down" CHECK SC-UP SCAN-KEY 0 0 BIT 4 3 BIT OR S" up" CHECK
 SC-RIGHT SCAN-KEY 0 0 BIT 4 2 BIT OR S" right" CHECK
 \ each of the 36 letters and digits gives a key of its own
 0 26 0 DO SC-A I + SCAN-KEY OR LOOP 10 0 DO SC-1 I + SCAN-KEY OR LOOP
 0 64 0 DO OVER I RSHIFT 1 AND + LOOP NIP 36 S" 36 keys" CHECK
 [CHAR] q T-CHAR ! SC-A SCAN-KEY 1 0 BIT S" in a window the place counts, not the character" CHECK
 FALSE T-SCANS ! T-SCAN 256 ERASE KEYS-READ KEYS-DOWN 2 0 BIT S" q as a character" CHECK
 [CHAR] Q T-CHAR ! KEYS-READ KEYS-DOWN 2 0 BIT S" Q as a character" CHECK
 [CHAR] 7 T-CHAR ! KEYS-READ KEYS-DOWN 4 3 BIT S" 7 as a character" CHECK
 K-LEFT T-CHAR ! KEYS-READ KEYS-DOWN 0 0 BIT 3 4 BIT OR S" left as a character" CHECK
 SC-A T-SCAN + 1 SWAP C! [CHAR] 7 T-CHAR ! KEYS-READ KEYS-DOWN 4 3 BIT S" in a terminal the character counts" CHECK
 FALSE T-FOCUS ! KEYS-READ KEYS-DOWN 0 S" no focus" CHECK 0 T-CHAR ! TRUE T-FOCUS ! TRUE T-SCANS ! ;

\ ---- Kempston
: STICK ( x y hat buttons standard? -- byte ) 1 T-PADS ! 0 4 DO T-PAD I CELLS + ! -1 +LOOP PAD-READ $1F PORT-READ ;
: TEST-KEMPSTON ( -- )
 0 SCRIPT MACHINE-START AXES-SEEN 2 ERASE PAD-READ $1F PORT-READ 0 S" no pad" CHECK
 0 0 0 1 TRUE STICK 16 S" fire" CHECK 0 0 0 8 TRUE STICK 16 S" fire, fourth button" CHECK
 0 0 0 $800 TRUE STICK 8 S" cross up" CHECK 0 0 0 $1000 TRUE STICK 4 S" cross down" CHECK
 0 0 0 $2000 TRUE STICK 2 S" cross left" CHECK 0 0 0 $4000 TRUE STICK 1 S" cross right" CHECK
 20000 -20000 0 0 TRUE STICK 9 S" stick right and up" CHECK -20000 20000 0 0 TRUE STICK 6 S" stick left and down" CHECK
 16000 0 0 0 TRUE STICK 0 S" stick near the middle" CHECK
 0 0 1 0 FALSE STICK 8 S" hat up" CHECK 0 0 2 0 FALSE STICK 1 S" hat right" CHECK 0 0 4 0 FALSE STICK 4 S" hat down" CHECK
 0 0 8 0 FALSE STICK 2 S" hat left" CHECK 0 0 10 0 FALSE STICK 0 S" both sides" CHECK
 AXES-SEEN 2 ERASE -32768 -32768 0 0 FALSE STICK 0 S" untouched unknown pad" CHECK 0 0 0 0 FALSE STICK DROP -32768 0 0 0 FALSE STICK 2 S" touched" CHECK
 0 0 0 1 TRUE STICK DROP $FF1F PORT-READ 16 S" any high byte" CHECK $3F PORT-READ 255 S" port $3F floats" CHECK
 FALSE T-FOCUS ! 0 0 0 1 TRUE STICK 0 S" no focus" CHECK TRUE T-FOCUS ! ;

\ ---- Sinclair joystick 1 (--sinclair): 6 left, 7 right, 8 down, 9 up, 0 fire, from the arrows and the gamepad
: SPAD ( x y hat buttons standard? -- rows kempston )
 1 T-PADS ! 0 4 DO T-PAD I CELLS + ! -1 +LOOP T-SCAN 256 ERASE 0 T-CHAR ! KEYS-READ PAD-READ KEYS-DOWN KEMPSTON @ ;
: TEST-SINCLAIR ( -- )
 0 SCRIPT TRUE SINCLAIR ! AXES-SEEN 2 ERASE
 SC-LEFT SCAN-KEY 4 4 BIT S" Sinclair: left is 6" CHECK SC-RIGHT SCAN-KEY 4 3 BIT S" Sinclair: right is 7" CHECK
 SC-DOWN SCAN-KEY 4 2 BIT S" Sinclair: down is 8" CHECK SC-UP SCAN-KEY 4 1 BIT S" Sinclair: up is 9" CHECK
 SC-A SCAN-KEY 1 0 BIT S" Sinclair: A is still A" CHECK SC-BACKSPACE SCAN-KEY 0 0 BIT 4 0 BIT OR S" Sinclair: DELETE" CHECK
 FALSE T-SCANS ! T-SCAN 256 ERASE K-LEFT T-CHAR ! KEYS-READ KEYS-DOWN 4 4 BIT S" Sinclair: left as a character" CHECK
 K-UP T-CHAR ! KEYS-READ KEYS-DOWN 4 1 BIT S" Sinclair: up as a character" CHECK TRUE T-SCANS ! 0 T-CHAR !
 0 0 0 $4000 TRUE SPAD 0 S" Sinclair pad: no Kempston" CHECK 4 3 BIT S" Sinclair pad: cross right" CHECK
 0 0 0 1 TRUE SPAD DROP 4 0 BIT S" Sinclair pad: fire is 0" CHECK
 -20000 -20000 0 0 TRUE SPAD DROP 4 1 BIT 4 4 BIT OR S" Sinclair pad: up and left" CHECK
 0 0 4 0 FALSE SPAD DROP 4 2 BIT S" Sinclair pad: hat down" CHECK
 FALSE SINCLAIR ! SC-LEFT SCAN-KEY 0 0 BIT 3 4 BIT OR S" not Sinclair: left is CAPS SHIFT and 5 again" CHECK
 0 0 0 1 TRUE SPAD 16 S" not Sinclair: Kempston fire" CHECK 0 S" not Sinclair: no key" CHECK 0 T-PADS ! ;

\ ---- Files: a tape of a BASIC program that loads code, which writes 42 to $9000; a snapshot
CREATE OUT 49179 ALLOT VARIABLE OUT# VARIABLE BLOCK-AT VARIABLE PARITY
: B, ( byte -- ) OUT OUT# @ + C! 1 OUT# +! ;
: BYTE ( byte -- ) DUP PARITY @ XOR PARITY ! B, ;
: BYTES ( c-addr u -- ) 0 ?DO DUP I + C@ BYTE LOOP DROP ;
: WORD16 ( n -- ) DUP 255 AND BYTE 8 RSHIFT BYTE ;
: BLOCK{ ( flag -- ) OUT# @ BLOCK-AT ! 0 B, 0 B, 0 PARITY ! BYTE ;
: }BLOCK ( -- ) PARITY @ B, OUT# @ BLOCK-AT @ - 2 - DUP OUT BLOCK-AT @ + C! 8 RSHIFT OUT BLOCK-AT @ + 1+ C! ;
CREATE PROGRAM 0 C, 10 C, 19 C, 0 C, $EF C, $22 C, $22 C, $AF C, $3A C, $F9 C, $C0 C,
 CHAR 3 C, CHAR 2 C, CHAR 7 C, CHAR 6 C, CHAR 8 C, $0E C, 0 C, 0 C, 0 C, $80 C, 0 C, $0D C,
CREATE CODE $3E C, 42 C, $32 C, $00 C, $90 C, $3E C, 2 C, $D3 C, $FE C, $C9 C,
: HEADER ( type c-addr u length param1 -- )
 0 BLOCK{ 2>R 2>R BYTE 2R> TUCK BYTES 10 SWAP - 0 ?DO 32 BYTE LOOP 2R> SWAP DUP WORD16 SWAP WORD16 WORD16 }BLOCK ;
: TAPE-MAKE ( -- ) 0 OUT# !
 0 S" loader" 23 10 HEADER 255 BLOCK{ PROGRAM 23 BYTES }BLOCK 3 S" code" 10 32768 HEADER 255 BLOCK{ CODE 10 BYTES }BLOCK ;
: SNA-MAKE ( -- ) \ SP $8000, IM 1, border 2; the PC $1234 on the stack
 OUT 49179 ERASE 49179 OUT# ! $00 OUT 23 + C! $80 OUT 24 + C! 1 OUT 25 + C! 2 OUT 26 + C! $34 OUT 27 + $4000 + C! $12 OUT 28 + $4000 + C! ;
: FILE! ( c-addr u -- ) W/O BIN CREATE-FILE THROW >R OUT OUT# @ R@ WRITE-FILE THROW R> CLOSE-FILE THROW ;
VARIABLE ZIP
: ZIP-NEW ( -- ) S" zx-test.zip" ZIP-CREATE THROW ZIP ! ;
: ZIP+ ( c-addr u -- ) OUT OUT# @ 2SWAP ZIP @ ZIP-ADD THROW ;
: ZIP-DONE ( -- ) ZIP @ ZIP-CLOSE THROW ;
: TRY-PLAY ( pictures c-addr u -- error ) ROT SCRIPT ['] ZX-PLAY CATCH DUP IF NIP NIP THEN ;
: MARK ( -- byte ) MEMORY $9000 + C@ ;
: TEST-FILES ( -- )
 TAPE-MAKE S" zx-test.tap" FILE!
 300 S" zx-test.tap" TRY-PLAY 0 S" tape" CHECK MARK 42 S" the tape was loaded and its code ran" CHECK BLOCK# @ 4 S" all four blocks" CHECK
 BORDER @ 2 S" border of the code" CHECK TYPING @ -1 S" typing done" CHECK
 140 S" zx-test.tap" TRY-PLAY DROP MARK 0 S" not yet loaded at 140" CHECK
 ZIP-NEW S" notes.txt" ZIP+ S" d/._game.tap" ZIP+ S" d/GAME.TAP" ZIP+ ZIP-DONE
 300 S" zx-test.zip" TRY-PLAY 0 S" zip" CHECK MARK 42 S" the tape in the zip was loaded" CHECK
 ZIP-NEW S" notes.txt" ZIP+ ZIP-DONE 10 S" zx-test.zip" TRY-PLAY NO-PROGRAM S" zip without a program" CHECK
 ZIP-NEW S" a.tap" ZIP+ S" notes.txt" ZIP+ S" b.z80" ZIP+ ZIP-DONE 10 S" zx-test.zip" TRY-PLAY NOT-ONE-PROGRAM S" zip with two" CHECK
 FOUND-NAMES FOUND-NAMES# @ S\" a.tap\nb.z80\n" COMPARE 0 S" their names" CHECK
 S" B.Z80" ZIP-CHOOSE 10 S" zx-test.zip" TRY-PLAY -4593 S" the chosen one, case ignored (the tape as a .z80)" CHECK
 0 MEMORY $9000 + C! S" a.tap" ZIP-CHOOSE 300 S" zx-test.zip" TRY-PLAY 0 S" a chosen tape" CHECK MARK 42 S" the chosen tape was loaded" CHECK
 S" c.tap" ZIP-CHOOSE 10 S" zx-test.zip" TRY-PLAY NO-PROGRAM S" no program of that name" CHECK
 S" notes.txt" ZIP-CHOOSE 10 S" zx-test.zip" TRY-PLAY NO-PROGRAM S" a chosen file that is not a program" CHECK
 ZIP-NEW S" x/game.tap" ZIP+ S" y/game.tap" ZIP+ ZIP-DONE
 S" game.tap" ZIP-CHOOSE 10 S" zx-test.zip" TRY-PLAY NOT-ONE-PROGRAM S" the same name in two folders" CHECK
 FOUND-NAMES FOUND-NAMES# @ S\" x/game.tap\ny/game.tap\n" COMPARE 0 S" both listed" CHECK
 0 MEMORY $9000 + C! S" Y/GAME.TAP" ZIP-CHOOSE 300 S" zx-test.zip" TRY-PLAY 0 S" chosen with its folder" CHECK MARK 42 S" and loaded" CHECK
 S" a.tap" ZIP-CHOOSE 10 S" zx-test.tap" TRY-PLAY BAD-SETTING S" a name for a file that is not a ZIP file" CHECK
 PAD 256 ['] ZIP-CHOOSE CATCH DUP IF NIP NIP THEN BAD-SETTING S" a name too long" CHECK
 PAD -1 ['] ZIP-CHOOSE CATCH DUP IF NIP NIP THEN BAD-SETTING S" a length with the top bit" CHECK
 PAD 255 ['] ZIP-CHOOSE CATCH 0 S" a name of 255" CHECK 0 0 ZIP-CHOOSE
 0 MEMORY $9000 + C! 300 S" zx-test.tap" TRY-PLAY 0 S" no name chosen again" CHECK MARK 42 S" the tape again" CHECK
 500 SCRIPT PAUSE-KEY 50 EVENT PAUSE-KEY 220 EVENT S" zx-test.tap" ['] ZX-PLAY CATCH 0 S" paused while typing" CHECK
 MARK 42 S" a pause does not eat the typing" CHECK
 ZIP-NEW S" game.tap" ZIP+ ZIP-DONE ROM-NAME# @ 3 ROM-NAME# ! 10 S" zx-test.zip" TRY-PLAY 0<> TRUE S" no ROM" CHECK ROM-NAME# !
 SNA-MAKE ZIP-NEW S" game.sna" ZIP+ ZIP-DONE 0 S" zx-test.zip" TRY-PLAY 0 S" snapshot in a zip" CHECK
 R.PC @ $1234 S" its PC" CHECK R.SP @ $8002 S" its SP" CHECK BORDER @ 2 S" its border" CHECK TYPING @ -1 S" no typing" CHECK
 100 OUT# ! ZIP-NEW S" game.sna" ZIP+ ZIP-DONE 0 S" zx-test.zip" TRY-PLAY -4593 S" broken snapshot in a zip" CHECK
 SNA-MAKE S" zx-test.sna" FILE! 0 S" zx-test.sna" TRY-PLAY 0 S" snapshot" CHECK R.PC @ $1234 S" its PC again" CHECK
 S" zx-test.txt" FILE! 0 S" zx-test.txt" TRY-PLAY -4595 S" other file" CHECK
 S" zx-test.tap" DELETE-FILE THROW S" zx-test.zip" DELETE-FILE THROW S" zx-test.sna" DELETE-FILE THROW
 S" zx-test.txt" DELETE-FILE THROW ;

\ ---- Running: time, sound, pause, reset, the end
: GO ( pictures -- ) SCRIPT POWER PLAY-RUN ;
: TEST-SOUND ( -- )
 500 GO PICTURES-RUN @ 500 S" pictures" CHECK USED 500 19968 * 15000 S" time of a real Spectrum" NEAR
 SOUND-GAPS @ 0 S" no gap" CHECK SOUND-LOST @ 0 S" nothing lost" CHECK D-LOW @ 1000 > TRUE S" never near empty" CHECK
 D-HIGH @ 4000 < TRUE S" never too much" CHECK D-OPENS @ 1 S" opened" CHECK D-OPEN @ FALSE S" closed" CHECK
 T-OPENS @ 1 S" window opened" CHECK T-SHUTS @ 1 S" window closed" CHECK T-SHOWS @ 501 S" every picture shown" CHECK
 500 SCRIPT 47900 T-RATE ! POWER PLAY-RUN USED 500 19968 * 48000 47900 */ 15000 S" the sound sets the speed" NEAR
 SOUND-GAPS @ 0 S" slow device: no gap" CHECK
 500 SCRIPT 48100 T-RATE ! POWER PLAY-RUN USED 500 19968 * 48000 48100 */ 15000 S" fast device" NEAR SOUND-GAPS @ 0 S" fast device: no gap" CHECK
 100 SCRIPT 200000 T-ASLEEP ! POWER PLAY-RUN PICTURES-RUN @ 100 S" a device that starts late" CHECK SOUND-LOST @ 0 S" late: nothing lost" CHECK
 100 SCRIPT 50000000 T-ASLEEP ! POWER PLAY-RUN PICTURES-RUN @ 100 S" a device that does not start" CHECK
 USED 100 40000 3000 + * 150000 S" waits two pictures at most" NEAR
 100 SCRIPT FALSE TO SOUND-ON POWER PLAY-RUN D-OPENS @ 0 S" silent" CHECK USED 100 19968 * 5000 S" silent: the clock" NEAR
 100 SCRIPT 30000 T-STEP ! FALSE TO SOUND-ON POWER PLAY-RUN PICTURES-RUN @ 100 S" slow computer: all pictures" CHECK
 USED 101 30000 * 3000 S" slow computer: no waiting" NEAR T-SHOWS @ 30 60 WITHIN TRUE S" slow computer: a third or more shown" CHECK
 100 SCRIPT 50000000 T-ASLEEP ! -1000000 T-JUMP ! 30 T-JUMP-AT ! POWER PLAY-RUN
 USED 100 40000 3000 + * 1000000 - 150000 S" a clock set back does not make the waits longer" NEAR
 100 SCRIPT -524 D-ERROR ! POWER ['] PLAY-RUN CATCH 0 S" no sound device" CHECK PICTURES-RUN @ 100 S" no sound device: it runs" CHECK
 SOUND-ERROR @ -524 S" no sound device: why" CHECK USED 100 19968 * 5000 S" no sound device: the clock" NEAR
 100 SCRIPT 1 D-STUCK ! POWER ['] PLAY-RUN CATCH -528 S" sound does not close" CHECK T-SHUTS @ 1 S" the window closes all the same" CHECK
 100 SCRIPT POWER ['] PLAY-RUN CATCH 0 S" the next run closes it" CHECK SOUND-ERROR @ 0 S" and opens its own" CHECK
 D-OPEN @ FALSE S" closed at last" CHECK ;
: BEEPING ( -- ) \ a program that beeps: OUT ($FE) with 16 and 0 in turn
 $3E MEMORY $8000 + C! $10 MEMORY $8001 + C! $D3 MEMORY $8002 + C! $FE MEMORY $8003 + C! $EE MEMORY $8004 + C!
 $10 MEMORY $8005 + C! $18 MEMORY $8006 + C! $FA MEMORY $8007 + C! $8000 R.PC ! 0 IFF1 ! ;
: TEST-BEEPING ( -- )
 100 SCRIPT POWER BEEPING PLAY-RUN D-IN @ 100 958 * 2400 + 200 S" samples sent" NEAR SOUND-GAPS @ 0 S" beeping: no gap" CHECK ;
: TEST-PAUSE ( -- )
 200 SCRIPT PAUSE-KEY 50 EVENT PAUSE-KEY 100 EVENT POWER PLAY-RUN PICTURES-RUN @ 150 S" no pictures while paused" CHECK
 SOUND-GAPS @ 0 S" a pause is no gap" CHECK PAUSED @ FALSE S" going on" CHECK ;
: TEST-RESET ( -- )
 300 SCRIPT RESET-KEY 200 EVENT POWER PLAY-RUN $5C78 MEMORY + C@ $5C79 MEMORY + C@ 8 LSHIFT OR 100 < TRUE S" F5 starts the ROM again" CHECK
 300 SCRIPT POWER PLAY-RUN $5C78 MEMORY + C@ $5C79 MEMORY + C@ 8 LSHIFT OR 200 > TRUE S" without F5 it counts on" CHECK
 PICTURES-RUN @ 300 S" reset: pictures" CHECK ;
: TEST-END ( -- )
 100 SCRIPT 10 T-CLOSE-AT ! POWER PLAY-RUN PICTURES-RUN @ 9 S" close button" CHECK T-SHUTS @ 1 S" close button closes" CHECK
 100 SCRIPT -77 T-ERROR ! POWER ['] PLAY-RUN CATCH -77 S" error" CHECK T-SHUTS @ 1 S" closed after an error" CHECK
 D-OPEN @ FALSE S" sound closed after an error" CHECK
 SCALE @ 0 SCALE ! ['] PLAY-RUN CATCH BAD-SETTING S" scale 0" CHECK 9 SCALE ! ['] PLAY-RUN CATCH BAD-SETTING S" scale 9" CHECK SCALE ! ;

\ ---- The 128K
: NO-ARGS ( -- ) 0 T-ARGC ! 0 T-ARG# ! ; : ARG+ ( c-addr u -- ) T-ARGV T-ARGC @ 2* CELLS + 2! 1 T-ARGC +! ;
: COMMAND-TRY ( pictures -- error ) SCRIPT ['] COMMAND-PLAY CATCH ;
: ON-128K ( -- flag ) IS-128K @ 0<> ;
: TEST-128 ( -- )
 TAPE-MAKE S" zx-test.tap" FILE! 0 MEMORY $9000 + C!
 128K 300 S" zx-test.tap" TRY-PLAY 0 S" 128K: tape" CHECK ON-128K TRUE S" 128K: the machine" CHECK
 MARK 42 S" 128K: loaded from Tape Loader, its code ran" CHECK TYPING @ -1 S" 128K: typing done" CHECK
 0 MEMORY $9000 + C! 128K 100 S" zx-test.tap" TRY-PLAY DROP MARK 0 S" 128K: not yet loaded at 100" CHECK
 0 MEMORY $9000 + C! 128K 120 S" zx-test.tap" TRY-PLAY DROP MARK 42 S" 128K: only ENTER, so loaded by 120" CHECK
 \ the command line
 0 MEMORY $9000 + C! NO-ARGS S" --128" ARG+ S" zx-test.tap" ARG+ 48K 300 COMMAND-TRY 0 S" --128 FILE" CHECK
 ON-128K TRUE S" --128: the 128K" CHECK MARK 42 S" --128: the tape ran" CHECK
 0 MEMORY $9000 + C! NO-ARGS S" zx-test.tap" ARG+ 128K 300 COMMAND-TRY 0 S" FILE" CHECK
 ON-128K FALSE S" without --128: the 48K" CHECK MARK 42 S" without --128: the tape ran" CHECK
 NO-ARGS S" --128" ARG+ 10 COMMAND-TRY BAD-SETTING S" --128 without a file" CHECK
 NO-ARGS S" --128" ARG+ S" --128" ARG+ 10 COMMAND-TRY BAD-SETTING S" --128 twice" CHECK
 NO-ARGS S" --sinclair" ARG+ S" --128" ARG+ S" zx-test.tap" ARG+ 10 COMMAND-TRY 0 S" --sinclair --128 FILE" CHECK
 SINCLAIR @ TRUE S" --sinclair: on" CHECK ON-128K TRUE S" --sinclair --128: the 128K" CHECK
 NO-ARGS S" --128" ARG+ S" --sinclair" ARG+ S" zx-test.tap" ARG+ 10 COMMAND-TRY 0 S" --128 --sinclair FILE" CHECK
 SINCLAIR @ TRUE S" --sinclair second: on" CHECK ON-128K TRUE S" --128 first: the 128K" CHECK
 NO-ARGS S" zx-test.tap" ARG+ 10 COMMAND-TRY 0 S" FILE again" CHECK SINCLAIR @ FALSE S" without --sinclair: off" CHECK
 NO-ARGS S" --sinclair" ARG+ 10 COMMAND-TRY BAD-SETTING S" --sinclair without a file" CHECK
 NO-ARGS S" --joystick" ARG+ S" zx-test.tap" ARG+ 10 COMMAND-TRY BAD-SETTING S" an unknown option" CHECK
 SNA-MAKE S" zx-test.sna" FILE! NO-ARGS S" --128" ARG+ S" zx-test.sna" ARG+ 0 COMMAND-TRY 0 S" --128 with a 48K snapshot" CHECK
 ON-128K FALSE S" the snapshot chooses the 48K" CHECK R.PC @ $1234 S" the snapshot's PC" CHECK
 \ time and sound
 500 SCRIPT 128K POWER PLAY-RUN PICTURE-US 19992 S" 128K: a picture" CHECK USED 500 19992 * 15000 S" 128K: time" NEAR
 SOUND-GAPS @ 0 S" 128K: no gap" CHECK D-LOW @ 1000 > TRUE S" 128K: never near empty" CHECK
 D-HIGH @ 4000 < TRUE S" 128K: never too much" CHECK
 100 SCRIPT FALSE TO SOUND-ON 128K POWER PLAY-RUN USED 100 19992 * 5000 S" 128K silent: the clock" NEAR
 100 SCRIPT 128K POWER BEEPING PLAY-RUN D-IN @ 100 70908 48000 3546900 */ * 2400 + 200 S" 128K: samples sent" NEAR
 SOUND-GAPS @ 0 S" 128K beeping: no gap" CHECK
 100 SCRIPT 48K POWER PLAY-RUN PICTURE-US 19968 S" 48K again: a picture" CHECK
 \ the reset button
 128K POWER $6000 R.PC ! 99 7 BANK-HOST C! $37 PAGING 7 $FFFD AY-WRITE 9 $BFFD AY-WRITE
 200 CYCLES +! NOW SOUND-TO 7 ZX-R@ 9 S" before the reset: AY in the sound" CHECK
 RESET-BUTTON 200 CYCLES +! NOW SOUND-TO R.PC @ 0 S" reset: PC" CHECK PAGED @ 0 S" reset: page 0" CHECK ROM# @ 0 S" reset: ROM 0" CHECK
 SHOWN @ 5 S" reset: screen 5" CHECK LOCKED @ 0 S" reset: unlocked" CHECK 7 BANK-HOST C@ 99 S" reset: page 7 kept" CHECK
 7 AY-REGS + C@ 0 S" reset: AY register" CHECK AY-CHOSEN @ 0 S" reset: AY choice" CHECK 7 ZX-R@ 0 S" reset: AY in the sound" CHECK
 ZX-EVENT-COUNT @ ZX-EVENT-INDEX @ - 0 S" reset: all written" CHECK
 100 0 DO RESET-BUTTON LOOP ZX-EVENT-COUNT @ ZX-EVENT-INDEX @ - 0 S" 100 resets while nothing runs: nothing queued" CHECK
 8 $FFFD AY-WRITE 15 $BFFD AY-WRITE RESET-BUTTON 200 CYCLES +! NOW SOUND-TO 8 ZX-R@ 0 S" a register written again is reset" CHECK
 5 $FFFD AY-WRITE RESET-BUTTON AY-CHOSEN @ 0 S" only a choice: reset" CHECK
 300 SCRIPT RESET-KEY 200 EVENT 128K POWER $30 PAGING PLAY-RUN LOCKED @ 0 S" F5 on the 128K: unlocked" CHECK
 $5C78 MEMORY + C@ $5C79 MEMORY + C@ 8 LSHIFT OR 100 < TRUE S" F5 on the 128K: starts again" CHECK
 300 SCRIPT 128K POWER $30 PAGING PLAY-RUN LOCKED @ 0<> TRUE S" without F5: still locked" CHECK
 48K S" zx-test.tap" DELETE-FILE THROW S" zx-test.sna" DELETE-FILE THROW ;
TEST-KEYS TEST-KEMPSTON TEST-SINCLAIR TEST-FILES TEST-SOUND TEST-BEEPING TEST-PAUSE TEST-RESET TEST-END TEST-128
DEPTH 0 S" stack" CHECK
CHECKS @ . .( checks, ) FAILURES @ . .( failures) CR
:NONAME FAILURES @ IF -4599 THROW THEN ; EXECUTE
BYE
