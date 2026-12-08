\ Playing a game and the command line (1688), SPECIFICATION.md 7.2 and 8.2.
\ The save file name is the real path of the game with .eep.
: AB@PLAY-LOAD ( addr u -- ) 2DUP AB-LOAD AB@SAVE-ATTACH AB@SAVE-EEP$ 4 - 2DUP AB@FXLOAD AB@FXS-ATTACH ;
: AB@PLAY-UNSAVED ( -- )
 AB@FX-UNSAVED @ IF
 ." ARDUBOY warning phase=fx file=" AB@FXS-SAVE$ AB@BUS-QUOTED ." : the game stopped with an error, its latest data was not saved" CR THEN
 AB@STATE-SAVE @ AB@STATE-DIRTY @ AND IF
 ." ARDUBOY warning phase=eeprom file=" AB@SAVE-EEP$ AB@BUS-QUOTED ." : the game stopped with an error, its latest data was not saved" CR THEN ;
\ Errors of the window, the sound and the like have printed nothing yet.
: AB@PLAY-DIAG ( error -- )
 AB@BUS-DIAGNOSED @ IF DROP EXIT THEN TRUE AB@BUS-DIAGNOSED !
 ." ARDUBOY error phase=host code=" . ." file=" AB@BUS-FILENAME ." : window, sound or system error" CR ;
\ The save follows every normal end, even when closing the window or the sound failed.
\ Both saves are tried; the first error is thrown.
: AB@PLAY-SAVE ( -- ) ['] AB@SAVE-FINISH CATCH ['] AB@FXS-FINISH CATCH OVER IF DROP ELSE NIP THEN THROW ;
: AB-PLAY { a n | error second -- }
 FALSE AB@BUS-DIAGNOSED ! a n AB@PLAY-LOAD FALSE AB@HOST-ENDED !
 AB-FAST-ON ['] AB-RUN CATCH TO error AB-FAST-OFF error IF error AB@PLAY-DIAG THEN \ before a second error can follow
 AB@HOST-ENDED @ IF ['] AB@PLAY-SAVE CATCH TO second error 0= IF second TO error THEN
 ELSE AB@PLAY-UNSAVED THEN error THROW ;
VARIABLE AB@PLAY-APP \ true in the stand-alone player (build-app.fs)
: AB@PLAY-USAGE ( -- )
 ." ARDUBOY error phase=usage code=-4300: expected one game file" CR
 ." Usage: " AB@PLAY-APP @ IF ." arduboy" ELSE ." sigma emu/arduboy/arduboy.fs" THEN ."  game.hex (or .arduboy, .zip)" CR
 ." Keys: arrows, Z = A, X = B, F5 = reset, Esc = quit" CR
 TRUE AB@BUS-DIAGNOSED ! -4300 THROW ;
: AB@PLAY-ARGS { | a n -- }
 NEXT-ARG TO n TO a n 0= IF AB@PLAY-USAGE THEN a C@ 45 = IF AB@PLAY-USAGE THEN
 NEXT-ARG NIP IF AB@PLAY-USAGE THEN a n AB-PLAY ;
\ One diagnostic, then QUIT: exit status 1 without Sigma's own error report.
: AB-MAIN ( -- )
 FALSE AB@BUS-DIAGNOSED ! ['] AB@PLAY-ARGS CATCH ?DUP IF
 AB@PLAY-DIAG QUIT THEN ;
\ Loading as a library: no argument, or -e first.
: AB@PLAY-START ( -- )
 1 ARG DUP 0= IF 2DROP EXIT THEN S" -e" COMPARE 0= IF EXIT THEN AB-MAIN BYE ;
