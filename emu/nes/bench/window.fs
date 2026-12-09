\ The time of the window beside that of the machine: the programs of games.fs with every picture shown, without waiting.
\ sigma emu/nes/bench/window.fs -e "600 WINDOW-TIMES BYE"   Opens a window; leave it in front.
INCLUDE emu/nes/bench/games.fs
INCLUDE emu/nes/play.fs
ALSO NES-PPU ALSO M6502 ALSO NES DEFINITIONS DECIMAL
VARIABLE RUN-US VARIABLE SHOW-US VARIABLE POLL-US VARIABLE WORST VARIABLE T0
: NOW-US ( -- us ) UTIME DROP ;
: LAP ( variable -- ) NOW-US DUP T0 @ - ROT +! T0 ! ;
: WINDOW-TIME ( n code u name u2 -- )
 2>R GAME 0 RUN-US ! 0 SHOW-US ! 0 POLL-US ! 0 WORST ! FALSE QUITTING ! HOST-OPEN HOST-SHOW HOST-CLOSES CLOSES-BEFORE ! NOW-US T0 !
 DUP 0 DO NOW-US POLL QUITTING @ IF HOST-CLOSE ABORT THEN POLL-US LAP RUN-PICTURE RUN-US LAP HOST-SHOW SHOW-US LAP NOW-US SWAP - WORST @ MAX WORST ! LOOP HOST-CLOSE
 2R> TYPE ."  us/picture: keys " POLL-US @ OVER / . ." machine " RUN-US @ OVER / . ." window " SHOW-US @ SWAP / . ." worst " WORST @ . CR ;
: WINDOW-TIMES ( n -- )
 DUP PLAIN-CODE PLAIN-CODE# S" plain" WINDOW-TIME DUP SPLIT-CODE SPLIT-CODE# S" split" WINDOW-TIME
 DUP LINES-CODE LINES-CODE# S" lines" WINDOW-TIME HEAVY-CODE HEAVY-CODE# S" heavy" WINDOW-TIME ;
