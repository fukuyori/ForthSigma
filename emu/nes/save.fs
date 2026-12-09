\ Games with a battery: the 8 KiB at $6000 are kept in a file beside the game, game.sav for game.nes or game.zip.
\ The file holds just these bytes. It is loaded into the vocabulary NES.
-4606 CONSTANT BAD-SAVE -514 CONSTANT NO-FILE \ of OPEN-FILE
8192 CONSTANT SAVE-SIZE
: SAVE-RAM ( -- address ) RAM $6000 + ;
CREATE SAVED-RAM SAVE-SIZE ALLOT          \ what is in the file
CREATE SAVE-FILE 1024 ALLOT VARIABLE SAVE-FILE# 0 SAVE-FILE# ! \ its name, 0 for none
VARIABLE SAVE-CARTRIDGE            \ the one that it belongs to: CARTRIDGES
CREATE NEW-FILE 1024 ALLOT
: NAME-END { a n -- n2 } \ without the ending, if there is one
 n BEGIN DUP 0> WHILE 1- a OVER + C@ DUP [CHAR] / = OVER [CHAR] \ = OR IF 2DROP n EXIT THEN [CHAR] . = IF EXIT THEN REPEAT DROP n ;
: SAVE-NAME! ( c-addr u -- ) \ of the game
 OVER SWAP NAME-END DUP 1000 > IF BAD-SAVE THROW THEN TUCK SAVE-FILE SWAP MOVE
 S" .sav" 2 PICK SAVE-FILE + SWAP MOVE 4 + SAVE-FILE# ! ;
: SAVE-NAME ( -- c-addr u ) SAVE-FILE SAVE-FILE# @ ;
: SAVE-BYTES ( file -- ) \ a file of another size is not ours
 >R R@ FILE-SIZE THROW SAVE-SIZE S>D D= 0= IF BAD-SAVE THROW THEN SAVED-RAM SAVE-SIZE R> READ-FILE THROW SAVE-SIZE <> IF BAD-SAVE THROW THEN ;
: SAVE-READ ( -- ) \ after an error the game does not start, and the file stays as it is
 SAVE-NAME R/O BIN OPEN-FILE DUP NO-FILE = IF 2DROP EXIT THEN THROW
 DUP >R ['] SAVE-BYTES CATCH DUP IF NIP THEN R> CLOSE-FILE DROP THROW SAVED-RAM SAVE-RAM SAVE-SIZE MOVE ;
: SAVE-LOAD ( c-addr u -- ) \ the name of the game, after NES-POWER
 0 SAVE-FILE# ! BATTERY? @ 0= IF 2DROP EXIT THEN SAVED-RAM SAVE-SIZE ERASE SAVE-NAME! CARTRIDGES @ SAVE-CARTRIDGE !
 ['] SAVE-READ CATCH ?DUP IF 0 SAVE-FILE# ! THROW THEN ;
: SAVE-WRITE ( -- ) \ first a new file, then its name: the old one is whole until the new one is on the disk
 SAVE-NAME NEW-FILE SWAP MOVE S" .new" NEW-FILE SAVE-FILE# @ + SWAP MOVE NEW-FILE SAVE-FILE# @ 4 + { a n -- }
 a n W/O BIN CREATE-FILE THROW >R SAVE-RAM SAVE-SIZE R@ WRITE-FILE R@ SYNC-FILE OR R> CLOSE-FILE OR IF a n DELETE-FILE DROP BAD-SAVE THROW THEN
 a n SAVE-NAME RENAME-FILE THROW SAVE-RAM SAVED-RAM SAVE-SIZE MOVE ;
: SAVE-STORE ( -- ) \ when something has changed
 SAVE-FILE# @ 0<> SAVE-CARTRIDGE @ CARTRIDGES @ = AND IF SAVE-RAM SAVE-SIZE SAVED-RAM SAVE-SIZE COMPARE IF SAVE-WRITE THEN THEN ;
VARIABLE SAVE-WAIT
: SAVE-SOMETIMES ( -- ) \ after each picture: every five seconds, so that little is lost if the computer stops. Errors count at the end of the game
 1 SAVE-WAIT +! SAVE-WAIT @ 300 < IF EXIT THEN 0 SAVE-WAIT ! ['] SAVE-STORE CATCH DUP -28 = AND THROW ; \ but Ctrl+C ends it
