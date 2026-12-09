\ The player (play.fs) with a scripted clock, keyboard, window, gamepads and sound device. Run from the repository root:
\ sigma emu/nes/tests/run-play.fs   Exit code 1 when a check fails. No window is opened. It writes files nes-test.* here and deletes them.
INCLUDE emu/nes/play.fs
ALSO EXTENSION ALSO NES-APU ALSO NES-PPU ALSO M6502 ALSO NES DEFINITIONS DECIMAL
VARIABLE CHECKS VARIABLE FAILURES
: CHECK ( actual expected c-addr u -- )
 2SWAP 2DUP = IF 2DROP 2DROP ELSE 2SWAP ." FAIL " TYPE ."  expected " . ." actual " . CR 1 FAILURES +! THEN 1 CHECKS +! ;

\ ---- A cartridge. The NMI handler counts in $20, reads both controllers into $12-$13 and shows $12 as the background color.
\ The main program counts the starts in $21.
HEX
CREATE GAME 10 4000 + 2000 + ALLOT
GAME 6010 ERASE
CREATE MAIN E6 C, 21 C, A9 C, 80 C, 8D C, 00 C, 20 C, 4C C, 07 C, 80 C, \ INC 21 LDA #80 STA 2000 8007 JMP 8007
CREATE HANDLER
 E6 C, 20 C, A9 C, 01 C, 8D C, 16 C, 40 C, A9 C, 00 C, 8D C, 16 C, 40 C, A2 C, 08 C, \ INC 20, strobe, LDX #8
 AD C, 16 C, 40 C, 4A C, 66 C, 10 C, AD C, 17 C, 40 C, 4A C, 66 C, 11 C, CA C, D0 C, F1 C, \ LDA 4016 LSR ROR 10 LDA 4017 LSR ROR 11 DEX BNE
 AD C, 02 C, 20 C, A9 C, 3F C, 8D C, 06 C, 20 C, A9 C, 00 C, 8D C, 06 C, 20 C, A5 C, 10 C, 85 C, 12 C, 8D C, 07 C, 20 C, A5 C, 11 C, 85 C, 13 C, \ $12 = palette entry 0 = $10, $13 = $11
 A9 C, 00 C, 8D C, 06 C, 20 C, 8D C, 06 C, 20 C, 40 C, \ address 0, RTI
HERE HANDLER - CONSTANT HANDLER#
: GAME-MAKE ( -- )
 S" NES" GAME SWAP MOVE 1A GAME 3 + C! 1 GAME 4 + C! 1 GAME 5 + C!
 MAIN GAME 10 + 0A MOVE HANDLER GAME 110 + HANDLER# MOVE \ 8000 and 8100
 00 GAME 400A + C! 81 GAME 400B + C! 00 GAME 400C + C! 80 GAME 400D + C! 00 GAME 400E + C! 80 GAME 400F + C! ;
DECIMAL GAME-MAKE 24592 CONSTANT GAME#
: GAME-ON ( -- ) GAME GAME# CARTRIDGE! NES-POWER ;

\ ---- Files
: FILE-ERROR ( c-addr u -- n ) ['] LOAD-GAME CATCH DUP IF NIP NIP THEN ;
: GAME-ERROR ( size -- n ) GAME SWAP ['] CARTRIDGE! CATCH DUP IF NIP NIP THEN ;
: TEST-CARTRIDGE ( -- )
 GAME-ON RAM $8000 + C@ $E6 S" cartridge byte" CHECK $C000 READ $E6 S" 16 KiB twice" CHECK
 15 GAME-ERROR SHORT-FILE S" header short" CHECK GAME# 1- GAME-ERROR SHORT-FILE S" one byte short" CHECK
 $50 GAME 6 + C! GAME# GAME-ERROR OTHER-MAPPER S" mapper 5" CHECK 0 GAME 6 + C!
 4 GAME 6 + C! GAME# GAME-ERROR SHORT-FILE S" trainer missing" CHECK 0 GAME 6 + C!
 0 GAME C! GAME# GAME-ERROR NOT-INES S" not iNES" CHECK [CHAR] N GAME C!
 RAM $8000 + C@ $E6 S" old cartridge stays" CHECK GAME# GAME-ERROR 0 S" good again" CHECK ;
: TEST-MMC3 ( -- ) \ the NMI handler writes $3F00 and 0 to $2006: bit 12 of the address rises once in each picture, after its end
 $40 GAME 6 + C! GAME-ON A12-XT @ 0<> TRUE S" mapper 4 watches the address" CHECK
 5 $C000 MAPPER-WRITE 0 $C001 MAPPER-WRITE 0 $E001 MAPPER-WRITE 6 0 DO RUN-PICTURE LOOP M4.COUNT @ 1 S" reloaded to 5, then 4 counted" CHECK MAPPER-IRQ @ NEVER = TRUE S" no interrupt yet" CHECK
 RUN-PICTURE MAPPER-IRQ @ NEVER = FALSE S" interrupt at 0" CHECK
 0 $E000 MAPPER-WRITE MAPPER-IRQ @ NEVER = TRUE S" $E000 takes it back" CHECK
 0 $E001 MAPPER-WRITE 0 $C000 MAPPER-WRITE RUN-PICTURE MAPPER-IRQ @ NEVER = FALSE S" interrupt again" CHECK
 \ the search of a line done in advance, before dot 1: the slots that it does not fill read tile $FF, not what the last line left
 OAM 256 255 FILL SECOND 32 ERASE 0 P.OAMADDR ! $20 P.CTRL ! 10 LINE ! 0 DOT ! 0 SEARCH-FROM !
 SEARCH-AHEAD $FF00000000 S" empty slots, 8x16" CHECK SECOND C@ 0 S" search taken back" CHECK
 0 GAME 6 + C! GAME-ON A12-XT @ 0 S" mapper 0 does not watch" CHECK MAPPER-IRQ @ NEVER = TRUE S" no interrupt of the old cartridge" CHECK ;
VARIABLE ZIP
: ZIP-NEW ( -- ) S" nes-test.zip" ZIP-CREATE THROW ZIP ! ;
: ZIP+ ( c-addr u -- ) GAME GAME# 2SWAP ZIP @ ZIP-ADD THROW ;
: ZIP-TRY ( -- n ) ZIP @ ZIP-CLOSE THROW RAM $8000 + 32768 ERASE S" nes-test.zip" FILE-ERROR ;
: TEST-FILES ( -- )
 S" nes-test.nes" W/O BIN CREATE-FILE THROW >R GAME GAME# R@ WRITE-FILE THROW R> CLOSE-FILE THROW
 RAM $8000 + 32768 ERASE S" nes-test.nes" FILE-ERROR 0 S" file" CHECK PC@ $8000 S" file switched on" CHECK
 S" nes-test.nes" DELETE-FILE THROW S" nes-test.nes" FILE-ERROR 0<> TRUE S" no file" CHECK
 ZIP-NEW S" a.txt" ZIP+ S" d/Game.NES" ZIP+ S" d/._Game.NES" ZIP+ ZIP-TRY 0 S" zip" CHECK PC@ $8000 S" zip switched on" CHECK
 ZIP-NEW S" a.txt" ZIP+ S" nes" ZIP+ ZIP-TRY NOT-ONE-GAME S" zip without a game" CHECK
 ZIP-NEW S" a.nes" ZIP+ S" b.nes" ZIP+ ZIP-TRY NOT-ONE-GAME S" zip with two" CHECK
 [CHAR] X GAME C! ZIP-NEW S" a.nes" ZIP+ ZIP-TRY NOT-INES S" bad game in a zip" CHECK [CHAR] N GAME C!
 S" nes-test.zip" DELETE-FILE THROW ;

\ ---- The scripted host
VARIABLE T-US VARIABLE T-STEP VARIABLE T-POLLS VARIABLE T-END VARIABLE T-KEY VARIABLE T-KEY-AT VARIABLE T-CLOSES
VARIABLE T-OPENS VARIABLE T-SHUTS VARIABLE T-SHOWS VARIABLE T-FOCUS VARIABLE T-PADS VARIABLE T-ERROR VARIABLE T-JUMP-AT VARIABLE T-JUMP
VARIABLE T-CLOSE-AT VARIABLE T-GIVEN \ the key of this poll was given
CREATE T-HELD 512 ALLOT CREATE T-PAD 10 CELLS ALLOT \ x y hat buttons standard? of two pads
: S-NOW ( -- us ) T-US @ ;
: S-WAIT ( ms -- ) 1000 * T-US +! ;
: S-KEY ( -- key | -1 ) \ one poll is one picture; a picture costs T-STEP us
 T-GIVEN @ IF FALSE T-GIVEN ! -1 EXIT THEN 1 T-POLLS +! T-STEP @ T-US +! T-POLLS @ T-JUMP-AT @ = IF T-JUMP @ T-US +! THEN
 T-POLLS @ T-END @ = IF TRUE T-GIVEN ! 27 EXIT THEN T-POLLS @ T-KEY-AT @ = IF TRUE T-GIVEN ! T-KEY @ EXIT THEN -1 ;
: S-HELD? ( key -- flag ) T-HELD + C@ 0<> ;
VARIABLE T-SHIFT : S-SHIFT? ( -- flag ) T-SHIFT @ ; ' S-SHIFT? IS HOST-SHIFT?
: S-SHOW ( -- ) 1 T-SHOWS +! T-ERROR @ T-SHOWS @ 5 = AND THROW ;
: S-PAD ( n -- x y hat buttons standard? ) 5 CELLS * T-PAD + 5 0 DO DUP I CELLS + @ SWAP LOOP DROP ;
: S-FOCUS? T-FOCUS @ ; : S-CLOSES T-CLOSE-AT @ DUP IF T-POLLS @ > 0= THEN T-CLOSES @ + ; : S-OPEN 1 T-OPENS +! ; : S-SHUT 1 T-SHUTS +! ; : S-PADS T-PADS @ ;
' S-NOW IS HOST-NOW ' S-WAIT IS HOST-WAIT ' S-KEY IS HOST-KEY ' S-HELD? IS HOST-HELD? ' S-FOCUS? IS HOST-FOCUS? ' S-CLOSES IS HOST-CLOSES
' S-OPEN IS HOST-OPEN ' S-SHOW IS HOST-SHOW ' S-SHUT IS HOST-CLOSE ' S-PADS IS HOST-PADS ' S-PAD IS HOST-PAD
\ The sound device takes T-RATE samples in a second of the scripted clock, in blocks of 480.
VARIABLE D-OPEN VARIABLE D-OPENS VARIABLE D-IN VARIABLE D-OUT VARIABLE D-US VARIABLE D-FULL VARIABLE D-LOW VARIABLE D-HIGH VARIABLE D-ERROR VARIABLE T-RATE VARIABLE D-PEAK VARIABLE T-ASLEEP VARIABLE T-GULP \ us until the device starts; samples that it takes before that, T-GULP-AT us after it was opened
VARIABLE T-GULP-AT VARIABLE D-OPENED : GULP ( -- n ) T-US @ D-OPENED @ - T-GULP-AT @ < IF 0 ELSE T-GULP @ THEN ;
: D-RUN ( -- ) T-US @ D-US @ - 0 MAX T-RATE @ 1000000 */ 480 / 480 * GULP + D-IN @ MIN D-OUT @ MAX D-OUT ! ;
: S-SOUND-OPEN ( -- ) D-ERROR @ THROW D-OPEN @ IF -528 THROW THEN TRUE D-OPEN ! 1 D-OPENS +! 0 D-IN ! 0 D-OUT ! T-US @ D-OPENED ! T-US @ T-ASLEEP @ + D-US ! 99999 D-LOW ! 0 D-HIGH ! 0 D-PEAK ! ;
VARIABLE D-STUCK \ closing fails so many times
: S-SOUND-CLOSE ( -- ) D-STUCK @ IF -1 D-STUCK +! -528 THROW THEN FALSE D-OPEN ! ;
: S-SOUND-QUEUED ( -- n ) D-RUN D-IN @ D-OUT @ - D-IN @ D-OUT @ = IF T-US @ D-IN @ GULP - 0 MAX 1000000 T-RATE @ */ - D-US @ MAX D-US ! THEN ; \ an empty device starts anew
: S-SOUND-WRITE ( c-addr n -- written )
 8192 S-SOUND-QUEUED - MIN TUCK 0 ?DO DUP I 2* + W@ W>S ABS D-PEAK @ MAX D-PEAK ! LOOP DROP DUP D-IN +!
 D-IN @ D-OUT @ - DUP D-LOW @ MIN D-LOW ! D-HIGH @ MAX D-HIGH ! ;
' S-SOUND-OPEN IS HOST-SOUND-OPEN ' S-SOUND-CLOSE IS HOST-SOUND-CLOSE ' S-SOUND-QUEUED IS HOST-SOUND-QUEUED ' S-SOUND-WRITE IS HOST-SOUND-WRITE
: SCRIPT ( pictures -- ) \ stops after so many
 1+ T-END ! 5000000000 T-US ! 1000 T-STEP ! 0 T-POLLS ! 0 T-KEY-AT ! 7 T-CLOSES ! 0 T-OPENS ! 0 T-SHUTS ! 0 T-SHOWS ! TRUE T-FOCUS !
 0 T-PADS ! 0 T-ERROR ! 0 T-JUMP-AT ! 0 T-CLOSE-AT ! FALSE T-GIVEN ! 48000 T-RATE ! 0 T-ASLEEP ! 0 T-GULP ! 0 T-GULP-AT ! 0 D-ERROR ! 0 D-OPENS ! T-HELD 512 ERASE T-PAD 10 CELLS ERASE AXES-SEEN 16 ERASE GAME-ON ;
: BOTH ( -- player1 player2 ) BUTTONS-READ BUTTONS @ BUTTONS CELL+ @ ;

: TEST-KEYS ( -- )
 0 SCRIPT 8 0 DO T-HELD 512 ERASE 1 KEYS I CELLS + @ T-HELD + C! BOTH 0 S" keys: player 2" CHECK 1 I LSHIFT S" key" CHECK LOOP
 T-HELD 512 ERASE 1 T-HELD [CHAR] X + C! 1 T-HELD 13 + C! BOTH DROP 9 S" capital letter and Enter" CHECK
 TRUE T-SHIFT ! BOTH DROP 13 S" right Shift is Select" CHECK
 FALSE T-FOCUS ! BOTH DROP 0 S" no focus" CHECK TRUE T-FOCUS ! FALSE T-SHIFT !
 T-HELD 512 1 FILL BOTH DROP 15 S" opposite directions" CHECK
 T-HELD 512 ERASE [CHAR] 1 0 NES-KEY! 1 T-HELD 17 + C! BOTH DROP 0 S" only letters have two forms" CHECK KEY-DEFAULTS
 27 0 ['] NES-KEY! CATCH NIP NIP BAD-SETTING S" Esc is taken" CHECK RESET-KEY 0 ['] NES-KEY! CATCH NIP NIP BAD-SETTING S" F5 is taken" CHECK 65 8 ['] NES-KEY! CATCH NIP NIP BAD-SETTING S" button 8" CHECK ;
: PAD-SET ( x y hat buttons standard? pad -- ) 5 CELLS * T-PAD + 4 CELLS + 5 0 DO TUCK ! 1 CELLS - LOOP DROP ;
: TEST-PADS ( -- )
 0 SCRIPT 2 T-PADS ! TRUE { yes -- }
 0 0 0 1 yes 0 PAD-SET 0 0 0 8 yes 1 PAD-SET BOTH 2 S" pad 2 B" CHECK 1 S" pad 1 A" CHECK
 0 0 0 $50 yes 0 PAD-SET BOTH DROP 12 S" standard Select and Start" CHECK
 4 0 DO 0 0 0 $800 I LSHIFT yes 0 PAD-SET BOTH DROP 16 I LSHIFT S" standard cross" CHECK LOOP
 -20000 20000 0 0 yes 0 PAD-SET BOTH DROP 96 S" stick left and down" CHECK
 20000 -20000 0 0 yes 0 PAD-SET BOTH DROP 144 S" stick right and up" CHECK
 16000 -16000 0 0 yes 0 PAD-SET BOTH DROP 0 S" stick near the middle" CHECK
 -32768 -32768 0 0 FALSE 0 PAD-SET BOTH DROP 0 S" untouched unknown pad" CHECK
 100 100 0 0 FALSE 0 PAD-SET BOTH DROP 0 S" touched" CHECK -32768 -32768 0 0 FALSE 0 PAD-SET BOTH DROP 80 S" left and up after that" CHECK
 0 0 1 2 FALSE 0 PAD-SET BOTH DROP 17 S" hat up, unknown A" CHECK 0 0 2 1 FALSE 0 PAD-SET BOTH DROP 130 S" hat right, unknown B" CHECK
 0 0 4 $100 FALSE 0 PAD-SET BOTH DROP 36 S" hat down, unknown Select" CHECK 0 0 8 $200 FALSE 0 PAD-SET BOTH DROP 72 S" hat left, unknown Start" CHECK
 1 T-PADS ! BOTH 0 S" one pad" CHECK DROP 1 T-HELD 13 + C! 0 0 0 1 yes 0 PAD-SET BOTH DROP 9 S" keyboard and pad" CHECK
 1 0 yes NES-PAD! 4 0 yes NES-PAD! BOTH DROP 8 S" other choice" CHECK 3 0 yes NES-PAD! 1 4 yes ['] NES-PAD! CATCH BAD-SETTING S" pad button 4" CHECK 2DROP DROP ;

: PICTURE-SUM ( -- n ) 0 61440 0 DO 31 * PICTURE I + C@ COLORS + C@ + $FFFFFFFF AND LOOP ;
: USED ( -- us ) T-US @ 5000000000 - 77000 - ; \ the game starts after two portions of silence, 77 ms
: NEAR ( actual expected within c-addr u -- ) 2>R >R 2DUP - ABS R> > IF 2R> CHECK ELSE 2DROP TRUE TRUE 2R> CHECK THEN ;
: B-AND-LEFT ( -- ) 1 T-HELD [CHAR] z + C! 1 KEYS 6 CELLS + @ T-HELD + C! ;
: TEST-CLOCK ( -- ) GAME-ON 5000 REBASE 1789772727 CYCLES +! DUE 1000004999 S" 1000 seconds" CHECK ;
: TEST-RUN ( -- ) \ a fast computer: the time of the NES, every picture shown, the same pictures as without a window
 60 SCRIPT B-AND-LEFT NES-RUN PICTURES-RUN @ 60 S" pictures" CHECK T-SHOWS @ 61 S" shown" CHECK PICTURES-SHOWN @ 60 S" shown, counted" CHECK
 USED 60 16639 * 1500 S" time" NEAR TIMES-LATE @ 0 S" not late" CHECK CLOCK-JUMPS @ 0 S" no jump" CHECK T-OPENS @ 1 S" opened" CHECK T-SHUTS @ 1 S" closed" CHECK
 RAM $12 + C@ $42 S" the game sees B and left" CHECK RAM $13 + C@ 0 S" player 2 rests" CHECK PICTURE C@ COLORS + C@ 2 S" color" CHECK
 PICTURE-SUM CYCLES @ RAM $20 + C@ GAME-ON $42 BUTTONS ! 60 0 DO RUN-PICTURE LOOP
 RAM $20 + C@ S" NMIs as without a window" CHECK CYCLES @ S" cycles as without a window" CHECK PICTURE-SUM S" picture as without a window" CHECK ;
: TEST-SLOW ( -- )
 60 SCRIPT 25000 T-STEP ! NES-RUN PICTURES-RUN @ 60 S" slow: no picture is left out" CHECK USED 61 25000 * 3000 S" slow: no waiting" NEAR
 T-SHOWS @ 20 40 WITHIN TRUE S" slow: a third or more is shown" CHECK TIMES-LATE @ 4 7 WITHIN TRUE S" slow: delays given up" CHECK
 \ One long break is not made up by a sprint.
 60 SCRIPT 900000 T-JUMP ! 30 T-JUMP-AT ! NES-RUN TIMES-LATE @ 1 S" break" CHECK USED 900000 60 16639 * + 20000 S" time after a break" NEAR ;
: TEST-JUMP { us c-addr u -- } 60 SCRIPT us T-JUMP ! 30 T-JUMP-AT ! NES-RUN CLOCK-JUMPS @ 1 c-addr u CHECK USED us - 60 16639 * 20000 c-addr u NEAR ;
: TEST-END ( -- )
 60 SCRIPT 10 T-CLOSE-AT ! NES-RUN PICTURES-RUN @ 9 S" close button" CHECK T-SHUTS @ 1 S" close button closes" CHECK
 60 SCRIPT -77 T-ERROR ! ['] NES-RUN CATCH -77 S" error" CHECK T-SHUTS @ 1 S" closed after an error" CHECK
 SCALE @ 0 SCALE ! ['] NES-RUN CATCH BAD-SETTING S" scale 0" CHECK 9 SCALE ! ['] NES-RUN CATCH BAD-SETTING S" scale 9" CHECK SCALE ! ;
: TEST-RESET ( -- )
 60 SCRIPT RESET-KEY T-KEY ! 30 T-KEY-AT ! NES-RUN RAM $21 + C@ 2 S" F5 starts again" CHECK RAM $20 + C@ 61 S" F5 keeps the memory" CHECK \ one more: the vblank flag is still set when the game allows the NMI again

 NES-RESET P.CTRL @ 0 S" reset $2000" CHECK PC@ $8000 S" reset PC" CHECK RUN-PICTURE RAM $20 + C@ 10 0 DO RUN-PICTURE LOOP RAM $20 + C@ SWAP - 10 S" NMI after reset" CHECK ;
: NO-FILE? ( c-addr u -- flag ) FILE-STATUS NIP 0<> ;
: FILE! ( c-addr u name u2 -- ) W/O BIN CREATE-FILE THROW >R R@ WRITE-FILE THROW R> CLOSE-FILE THROW ;
: SAV@ ( n -- byte ) S" nes-test.sav" SLURP-FILE DROP DUP ROT + C@ SWAP FREE THROW ;
: SAV-SIZE ( -- n ) S" nes-test.sav" SLURP-FILE NIP ;
: GAME-PLAY ( pictures -- error ) SCRIPT S" nes-test.nes" ['] NES-PLAY CATCH DUP IF NIP NIP THEN ;
: NAME-TEST ( name u expected u2 -- ) 2SWAP SAVE-NAME! SAVE-NAME COMPARE 0 S" name of the save file" CHECK ;
: TEST-SAVE ( -- )
 S" a/b.c/game.nes" S" a/b.c/game.sav" NAME-TEST S" a/b.c/game" S" a/b.c/game.sav" NAME-TEST S" b\game.x.zip" S" b\game.x.sav" NAME-TEST S" g" S" g.sav" NAME-TEST
 GAME GAME# S" nes-test.nes" FILE! 10 GAME-PLAY 0 S" no battery" CHECK $AB RAM $6000 + C! SAVE-STORE S" nes-test.sav" NO-FILE? TRUE S" no battery, no file" CHECK
 2 GAME 6 + C! GAME GAME# S" nes-test.nes" FILE! 0 GAME 6 + C!
 10 GAME-PLAY 0 S" battery" CHECK RAM $6000 + C@ 0 S" a new cartridge is empty" CHECK S" nes-test.sav" NO-FILE? TRUE S" nothing to save" CHECK
 $AB RAM $6000 + C! S" nes-test.nes" LOAD-NES RAM $6000 + C@ 0 S" another cartridge is empty, too" CHECK S" nes-test.nes" LOAD-GAME
 $AB RAM $6000 + C! $CD RAM $7FFF + C! NES-POWER RAM $6000 + C@ $AB S" the battery keeps it" CHECK
 10 SCRIPT $77 RAM $6000 + C! NES-RUN S" nes-test.sav" NO-FILE? TRUE S" not for another cartridge" CHECK
 S" nes-test.nes" LOAD-GAME $AB RAM $6000 + C! $CD RAM $7FFF + C! SAVE-STORE SAV-SIZE 8192 S" size of the file" CHECK 0 SAV@ $AB S" first byte" CHECK 8191 SAV@ $CD S" last byte" CHECK
 S" nes-test.sav.new" NO-FILE? TRUE S" no second file stays" CHECK
 S" nes-test.nes" LOAD-GAME RAM $6000 + C@ $AB S" loaded" CHECK RAM $7FFF + C@ $CD S" loaded to the end" CHECK
 $12 RAM $6000 + C! 0 SAVE-WAIT ! 299 0 DO SAVE-SOMETIMES LOOP 0 SAV@ $AB S" not at once" CHECK 1 0 DO SAVE-SOMETIMES LOOP 0 SAV@ $12 S" after five seconds" CHECK
 10 SCRIPT S" nes-test.nes" LOAD-GAME $34 RAM $6000 + C! 0 SAVE-WAIT ! NES-RUN 0 SAV@ $34 S" at the end of the game" CHECK SAVE-WAIT @ 10 S" counted in the game" CHECK
 S" short" S" nes-test.sav" FILE! 10 GAME-PLAY BAD-SAVE S" a file of another size" CHECK $56 RAM $6000 + C! SAVE-STORE SAV-SIZE 5 S" is not overwritten" CHECK
 S" nes-test.sav" DELETE-FILE THROW S" nes-test.nes" DELETE-FILE THROW 0 SAVE-FILE# ! ;
: TEST-MIX ( -- ) \ FULL times the formulas of the wiki
 15 WHOLE * PULSE-MIX 4182 S" one pulse" CHECK 30 WHOLE * PULSE-MIX 7237 S" both pulses" CHECK 0 PULSE-MIX 0 S" no pulse" CHECK
 15 TRIANGLE-WEIGHT * 15 NOISE-WEIGHT * + 127 DMC-WEIGHT * + WHOLE * OTHER-MIX 20762 S" all others" CHECK
 FALSE STILL? ! 5000 NO-STILL 0 S" no click at the start" CHECK 6000 NO-STILL 1000 S" a step" CHECK 206 0 DO 6000 NO-STILL DROP LOOP 6000 NO-STILL 368 4 S" it fades" NEAR
 20000 0 DO 6000 NO-STILL DROP LOOP 6000 NO-STILL 0 S" to nothing" CHECK ;
: LOUD ( -- ) 1 21 CYCLES @ APU-WRITE $BF 0 CYCLES @ APU-WRITE 253 2 CYCLES @ APU-WRITE 0 3 CYCLES @ APU-WRITE ; \ pulse 1, full volume, 440 Hz
: DEVICE { rate -- } 6000 SCRIPT rate T-RATE ! LOUD NES-RUN SOUND-GAPS @ 0 S" no gap" CHECK SOUND-LOST @ 0 S" nothing lost" CHECK D-LOW @ 1200 > TRUE S" never near empty" CHECK D-HIGH @ 4000 < TRUE S" never too much" CHECK ;
: LATE-GULP { n at -- } 60 SCRIPT at 120000 + T-ASLEEP ! n T-GULP ! at T-GULP-AT ! NES-RUN D-HIGH @ 3500 < TRUE S" a device that takes much before it starts" CHECK SOUND-LOST @ 0 S" much at once: nothing lost" CHECK SOUND-GAPS @ 0 S" much at once: no gap" CHECK ;
: TEST-SOUND ( -- )
 60 SCRIPT LOUD NES-RUN D-OPENS @ 1 S" sound opened" CHECK D-OPEN @ FALSE S" sound closed" CHECK D-IN @ 60 48000 16639 1000000 */ * 1600 3 * + 200 S" samples of a second" NEAR
 D-PEAK @ 2000 4300 WITHIN TRUE S" loudness" CHECK
 60 SCRIPT NES-RUN D-PEAK @ 0 S" silence" CHECK
 48000 DEVICE 48100 DEVICE 47900 DEVICE
 600 SCRIPT 24000 T-RATE ! NES-RUN SOUND-LOST @ 0> TRUE S" lost samples are counted" CHECK D-HIGH @ 5700 < TRUE S" the sound does not stay behind" CHECK SOUND-GAPS @ 0 S" no gap while samples are left out" CHECK
 NEXT-STEP @ STEP-48K DUP 200 / - S" at most one in 200" CHECK
 60 SCRIPT 900000 T-JUMP ! 30 T-JUMP-AT ! NES-RUN SOUND-GAPS @ 1 S" one gap after a break" CHECK D-HIGH @ 4000 < TRUE S" a break leaves no delay" CHECK
 60 SCRIPT 120000 T-ASLEEP ! NES-RUN D-HIGH @ 3500 < TRUE S" a device that starts late" CHECK SOUND-LOST @ 0 S" late start: nothing lost" CHECK SOUND-GAPS @ 0 S" late start: no gap" CHECK PICTURES-RUN @ 60 S" late start: pictures" CHECK USED 120000 60 16639 * + 3000 S" late start: the game waits" NEAR
 3840 0 LATE-GULP 1920 0 LATE-GULP 3840 30000 LATE-GULP 1920 30000 LATE-GULP
 60 SCRIPT 3000000 T-ASLEEP ! NES-RUN PICTURES-RUN @ 60 S" a device that does not start" CHECK USED 923000 60 16639 * + 3000 S" is waited for one second" NEAR
 60 SCRIPT FALSE TO SOUND-ON NES-RUN D-OPENS @ 0 S" silent game" CHECK PICTURES-RUN @ 60 S" silent game runs" CHECK TRUE TO SOUND-ON
 60 SCRIPT -77 T-ERROR ! ['] NES-RUN CATCH -77 S" error with sound" CHECK D-OPEN @ FALSE S" sound closed after an error" CHECK
 60 SCRIPT -524 D-ERROR ! ['] NES-RUN CATCH -524 S" sound does not open" CHECK T-SHUTS @ 1 S" the window closes then" CHECK
 60 SCRIPT 1 D-STUCK ! ['] NES-RUN CATCH -528 S" sound does not close" CHECK T-SHUTS @ 1 S" the window closes all the same" CHECK
 60 SCRIPT ['] NES-RUN CATCH 0 S" the next game closes it" CHECK D-OPENS @ 1 S" and opens its own" CHECK D-OPEN @ FALSE S" closed at last" CHECK ;
TEST-CARTRIDGE TEST-MMC3 TEST-FILES TEST-SAVE TEST-MIX TEST-SOUND TEST-KEYS TEST-PADS TEST-CLOCK TEST-RUN TEST-SLOW 10000000 S" clock set forward" TEST-JUMP -10000000 S" clock set back" TEST-JUMP TEST-END TEST-RESET
DEPTH 0 S" stack" CHECK
CHECKS @ . .( checks, ) FAILURES @ . .( failures) CR
:NONAME FAILURES @ IF QUIT THEN ; EXECUTE
BYE
