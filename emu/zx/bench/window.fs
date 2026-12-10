\ The time of the window beside that of the machine: programs of games.fs with every picture shown, without waiting.
\ sigma emu/zx/bench/window.fs -e "600 WINDOW-TIMES BYE"   Opens a window; leave it in front.
: NO-PLAY-START ;
INCLUDE emu/zx/play.fs
ALSO AUDIO ALSO EXTENSION ALSO GRAPHICS \ before SPECTRUM, which has a word EXTENSION of its own
INCLUDE emu/zx/bench/games.fs
DECIMAL
VARIABLE RUN-US VARIABLE SHOW-US VARIABLE POLL-US VARIABLE WORST VARIABLE WORST-AT VARIABLE LATES VARIABLE LATE-AT VARIABLE T0
: NOW-US ( -- us ) UTIME DROP ;
: LAP ( variable -- ) NOW-US DUP T0 @ - ROT +! T0 ! ;
: JUDGE ( us picture -- ) \ late: longer than the 19968 us of a picture
 OVER PICTURE-US > IF 1 LATES +! DUP LATE-AT ! THEN OVER WORST @ > IF WORST-AT ! WORST ! ELSE 2DROP THEN ;
: WINDOW-TIME ( n code u name u2 -- )
 2>R GAME 0 RUN-US ! 0 SHOW-US ! 0 POLL-US ! 0 WORST ! 0 LATES ! -1 LATE-AT ! FALSE QUITTING !
 HOST-OPEN HOST-SHOW HOST-CLOSES CLOSES-BEFORE ! NOW-US T0 !
 DUP 0 DO NOW-US POLL QUITTING @ IF HOST-CLOSE ABORT THEN POLL-US LAP FRAME 0 SAMPLE# ! RUN-US LAP HOST-SHOW SHOW-US LAP
  NOW-US SWAP - I JUDGE LOOP HOST-CLOSE
 2R> TYPE ."  us/picture: keys " POLL-US @ OVER / . ." machine " RUN-US @ OVER / . ." window " SHOW-US @ SWAP / .
 ." worst " WORST @ . ." at " WORST-AT @ . ." late " LATES @ . ." last at " LATE-AT @ . CR ;
: WINDOW-TIMES ( n -- )
 DUP 0 0 S" basic" WINDOW-TIME DUP SCREEN-CODE SCREEN-CODE# S" screen" WINDOW-TIME
 STRIPES-CODE STRIPES-CODE# S" stripes" WINDOW-TIME ;
