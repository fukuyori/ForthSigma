\ The time of the window beside that of the machine: the programs of games.fs with every picture shown, without waiting.
\ sigma emu/nes/bench/window.fs -e "600 WINDOW-TIMES BYE"   Opens a window; leave it in front.
REQUIRE-GRAPHICS REQUIRE-EXTENSION REQUIRE-AUDIO
INCLUDE emu/nes/bench/games.fs
INCLUDE emu/nes/play.fs
ALSO AUDIO ALSO GRAPHICS ALSO NES-APU ALSO NES-PPU ALSO M6502 ALSO NES DEFINITIONS DECIMAL
VARIABLE RUN-US VARIABLE SHOW-US VARIABLE POLL-US VARIABLE WORST VARIABLE WORST-AT VARIABLE LATES VARIABLE LATE-AT VARIABLE T0
: NOW-US ( -- us ) UTIME DROP ;
: LAP ( variable -- ) NOW-US DUP T0 @ - ROT +! T0 ! ;
: JUDGE ( us picture -- ) \ late: longer than the 16639 us of a picture
 OVER 16639 > IF 1 LATES +! DUP LATE-AT ! THEN OVER WORST @ > IF WORST-AT ! WORST ! ELSE 2DROP THEN ;
: WINDOW-TIME ( n code u name u2 -- )
 2>R GAME 0 RUN-US ! 0 SHOW-US ! 0 POLL-US ! 0 WORST ! 0 LATES ! -1 LATE-AT ! FALSE QUITTING ! HOST-OPEN HOST-SHOW HOST-CLOSES CLOSES-BEFORE ! NOW-US T0 !
 DUP 0 DO NOW-US POLL QUITTING @ IF HOST-CLOSE ABORT THEN POLL-US LAP RUN-PICTURE RUN-US LAP HOST-SHOW SHOW-US LAP NOW-US SWAP - I JUDGE LOOP HOST-CLOSE
 2R> TYPE ."  us/picture: keys " POLL-US @ OVER / . ." machine " RUN-US @ OVER / . ." window " SHOW-US @ SWAP / . ." worst " WORST @ . ." at " WORST-AT @ . ." late " LATES @ . ." last at " LATE-AT @ . CR ;
: WINDOW-TIMES ( n -- )
 DUP PLAIN-CODE PLAIN-CODE# S" plain" WINDOW-TIME DUP SPLIT-CODE SPLIT-CODE# S" split" WINDOW-TIME
 DUP LINES-CODE LINES-CODE# S" lines" WINDOW-TIME HEAVY-CODE HEAVY-CODE# S" heavy" WINDOW-TIME ;

\ Does the sound go on without gaps? Plays the program PLAIN with music for some seconds, with the window, the clock and the
\ sound device of a real game. The device gets silence of the same length, unless LOUDLY is true.
\ sigma emu/nes/bench/window.fs -e "30 SOUND-TRY BYE"
VARIABLE LOUDLY VARIABLE KEYS-ASKED VARIABLE LEAST VARIABLE MOST
CREATE NOTHING 8192 2* ALLOT NOTHING 8192 2* ERASE
: QUIET-WRITE ( c-addr n -- written ) LOUDLY @ 0= IF NIP NOTHING SWAP THEN REAL-SOUND-WRITE REAL-SOUND-QUEUED DUP MOST @ MAX MOST ! LEAST @ MIN LEAST ! ;
: ESC-LATER ( -- key | -1 ) -1 KEYS-ASKED +! KEYS-ASKED @ 0< IF QUIT-KEY 1000000 KEYS-ASKED ! ELSE INKEY THEN ;
: SOUND-TRY ( seconds -- )
 60 * KEYS-ASKED ! 0 MOST ! 99999 LEAST ! PLAIN-CODE PLAIN-CODE# GAME MUSIC-SOUND MUSIC-SOUND# REGISTERS!
 ['] ESC-LATER IS HOST-KEY ['] QUIET-WRITE IS HOST-SOUND-WRITE NES-RUN HOST-REAL
 ." device " AUDIO? . ." pictures " PICTURES-RUN @ . ." shown " PICTURES-SHOWN @ . ." late " TIMES-LATE @ . ." gaps " SOUND-GAPS @ . ." lost " SOUND-LOST @ .
 ." queue " LEAST @ . ." to " MOST @ . CR ;
: MIX-TIME ( -- ) \ opens nothing
 PLAIN-CODE PLAIN-CODE# GAME MUSIC-SOUND MUSIC-SOUND# REGISTERS! 10 PICTURES NOW-US 3000 0 DO SAMPLES-MIX LOOP NOW-US SWAP - ." mix us/picture " 3000 / . CR ;
