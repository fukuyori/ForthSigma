\ Build a stand-alone player (1689). From the repository root, with the fast Sigma:
\   sigma emu/arduboy/build-app.fs
\ writes .work/arduboy/app/arduboy (arduboy.exe on Windows). Start it with one HEX, .arduboy or ZIP file.
INCLUDE emu/arduboy/arduboy.fs
REQUIRE-EXTENSION
:NONAME S" .work/arduboy/app" 511 MKDIR-PARENTS DUP -529 = IF DROP ELSE THROW THEN ; EXECUTE
ALSO ARDUBOY TRUE AB@PLAY-APP ! ' AB-MAIN PREVIOUS APP-ENTRY!
ALSO EXTENSION HOST-OS PREVIOUS S" windows" COMPARE 0= [IF]
SAVESYS .work/arduboy/app/arduboy.exe
[ELSE]
SAVESYS .work/arduboy/app/arduboy
[THEN]
BYE
