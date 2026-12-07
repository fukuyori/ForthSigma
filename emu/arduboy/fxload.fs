\ Data files of FX games (1701). Beside game.hex: game.bin, game-fx.bin, or fxdata.bin with an optional
\ fxsave.bin (the first saved data). The files are only read. Layout as on a development cart:
\   ... erased ... | data, whole 256-byte pages | save, whole 4 KiB sectors | end of the 16 MiB
\ The pages are told to the program as a flash cart does: RETI and the page number, high byte first, in the
\ reserved vectors at 14 (data) and 18 (save). Without a save file the game uses its built-in save page.
CREATE AB@FXLOAD-NAME 4200 ALLOT VARIABLE AB@FXLOAD-N
VARIABLE AB@FXLOAD-FID VARIABLE AB@FXLOAD-DATA-PAGE VARIABLE AB@FXLOAD-SAVE-PAGE
: AB@FXLOAD-NAME$ AB@FXLOAD-NAME AB@FXLOAD-N @ ;
: AB@FXLOAD-FAIL { code a n -- } TRUE AB@BUS-DIAGNOSED !
 ." ARDUBOY error phase=fx code=" code . ." file=" AB@FXLOAD-NAME$ AB@BUS-QUOTED ." : " a n TYPE CR code THROW ;
: AB@FXLOAD-TRY { a n b m -- found } \ the name a n followed by b m
 a AB@FXLOAD-NAME n MOVE b AB@FXLOAD-NAME n + m MOVE n m + AB@FXLOAD-N !
 AB@FXLOAD-NAME$ ['] AB@SAVE-FILE? CATCH ?DUP IF S" cannot look for the file" AB@FXLOAD-FAIL THEN ;
: AB@FXLOAD-DIR { a n -- u } \ length up to and with the last separator
 BEGIN n 0> WHILE a n + 1- C@ AB@SAVE-SEPARATOR? IF n EXIT THEN n 1- TO n REPEAT 0 ;
: AB@FXLOAD-OPEN ( -- size ) \ of NAME, left open in FID
 AB@FXLOAD-NAME$ R/O OPEN-FILE ?DUP IF NIP S" cannot open the file" AB@FXLOAD-FAIL THEN AB@FXLOAD-FID !
 AB@FXLOAD-FID @ FILE-SIZE ?DUP IF NIP NIP S" cannot read the file" AB@FXLOAD-FAIL THEN
 OVER 0= OVER 0<> OR 2 PICK AB@FX-SIZE > OR IF -4301 S" the size must be 1 byte to 16 MiB" AB@FXLOAD-FAIL THEN DROP ;
: AB@FXLOAD-READ { page size -- }
 page 8 LSHIFT AB@FX-MEM @ + size AB@FXLOAD-FID @ READ-FILE ?DUP IF NIP S" cannot read the file" AB@FXLOAD-FAIL THEN
 size <> IF -4301 S" short read" AB@FXLOAD-FAIL THEN ;
: AB@FXLOAD-CLOSE AB@FXLOAD-FID @ ?DUP IF 0 AB@FXLOAD-FID ! CLOSE-FILE ?DUP IF S" cannot close the file" AB@FXLOAD-FAIL THEN THEN ;
: AB@FXLOAD-VECTOR { page at -- }
 AB@STATE-FLASH at + TO at 24 at C! 149 at 1+ C! page 8 RSHIFT at 2 + C! page 255 AND at 3 + C! ;
VARIABLE AB@FXLOAD-STEM-A VARIABLE AB@FXLOAD-STEM-N
: AB@FXLOAD-STEM$ AB@FXLOAD-STEM-A @ AB@FXLOAD-STEM-N @ ;
: AB@FXLOAD-DIR$ AB@FXLOAD-STEM-A @ AB@FXLOAD-STEM$ AB@FXLOAD-DIR ;
: AB@FXLOAD-SAVE ( -- )
 AB@FXLOAD-DIR$ S" fxsave.bin" AB@FXLOAD-TRY 0= IF EXIT THEN
 AB@FXLOAD-OPEN DUP 4095 + 12 RSHIFT 4 LSHIFT 65536 SWAP - DUP AB@FXLOAD-SAVE-PAGE !
 SWAP AB@FXLOAD-READ AB@FXLOAD-CLOSE ;
: AB@FXLOAD-DATA ( -- )
 AB@FXLOAD-OPEN DUP 255 + 8 RSHIFT AB@FXLOAD-SAVE-PAGE @ SWAP -
 DUP 0< IF -4301 S" data and save exceed 16 MiB" AB@FXLOAD-FAIL THEN DUP AB@FXLOAD-DATA-PAGE !
 SWAP AB@FXLOAD-READ AB@FXLOAD-CLOSE ;
: AB@FXLOAD-FILES ( -- )
 65536 AB@FXLOAD-SAVE-PAGE !
 AB@FXLOAD-STEM$ S" .bin" AB@FXLOAD-TRY 0= IF AB@FXLOAD-STEM$ S" -fx.bin" AB@FXLOAD-TRY 0= IF
 AB@FXLOAD-DIR$ S" fxdata.bin" AB@FXLOAD-TRY 0= IF EXIT THEN AB@FX-ATTACH AB@FXLOAD-SAVE
 AB@FXLOAD-DIR$ S" fxdata.bin" AB@FXLOAD-TRY DROP THEN THEN
 AB@FX-MEM @ 0= IF AB@FX-ATTACH THEN AB@FXLOAD-DATA
 AB@FXLOAD-DATA-PAGE @ 20 AB@FXLOAD-VECTOR
 AB@FXLOAD-SAVE-PAGE @ 65536 < IF AB@FXLOAD-SAVE-PAGE @ 24 AB@FXLOAD-VECTOR THEN AB@CPU-INVALIDATE AB-RESET ;
\ After AB-LOAD, with the path of the HEX file without its extension. No data file: no chip.
: AB@FXLOAD { a n | error -- }
 n 4096 > IF -4300 THROW THEN a AB@FXLOAD-STEM-A ! n AB@FXLOAD-STEM-N ! 0 AB@FXLOAD-FID !
 ['] AB@FXLOAD-FILES CATCH TO error
 error IF AB@FXLOAD-FID @ ?DUP IF 0 AB@FXLOAD-FID ! CLOSE-FILE DROP THEN AB@FX-DETACH error THROW THEN ;
