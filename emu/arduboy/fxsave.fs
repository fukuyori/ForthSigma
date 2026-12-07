\ Saves of FX games (1702): game.fxs beside game.hex holds the 4 KiB sectors that the game changed.
\ The data files are never written. Little-endian: 16 bytes "ARDUBOY FX SAVE1", data page, save page,
\ FNV-1a of the first 64 KiB of the loaded data, number of sectors; then for each its number and 4096 bytes.
\ Files are replaced in the order of save.fs: complete tmp, old save to bak, tmp to save, bak deleted.
CREATE AB@FXS-SAVE 4200 ALLOT VARIABLE AB@FXS-SAVE-N
CREATE AB@FXS-TMP 4200 ALLOT VARIABLE AB@FXS-TMP-N
CREATE AB@FXS-BAK 4200 ALLOT VARIABLE AB@FXS-BAK-N
VARIABLE AB@FXS-ON \ true while a save file is attached
VARIABLE AB@FXS-IDENTITY VARIABLE AB@FXS-HASH
\ The file as last read or written by us.
VARIABLE AB@FXS-EXISTS VARIABLE AB@FXS-KNOWN
CREATE AB@FXS-HEAD 32 ALLOT CREATE AB@FXS-RECORD 4100 ALLOT
: AB@FXS-SAVE$ AB@FXS-SAVE AB@FXS-SAVE-N @ ;
: AB@FXS-TMP$ AB@FXS-TMP AB@FXS-TMP-N @ ;
: AB@FXS-BAK$ AB@FXS-BAK AB@FXS-BAK-N @ ;
: AB@FXS-FAIL { code a n -- } TRUE AB@BUS-DIAGNOSED !
 ." ARDUBOY error phase=fx code=" code . ." file=" AB@FXS-SAVE$ AB@BUS-QUOTED
 AB@FXS-TMP$ AB@SAVE-SEEN? IF ."  tmp=" AB@FXS-TMP$ AB@BUS-QUOTED THEN
 AB@FXS-BAK$ AB@SAVE-SEEN? IF ."  bak=" AB@FXS-BAK$ AB@BUS-QUOTED THEN
 ." : " a n TYPE CR code THROW ;
: AB@FXS-NAME { a n b m buffer size -- } 0 size ! a n buffer size AB@SAVE-SUFFIX b m buffer size AB@SAVE-SUFFIX ;
: AB@FXS-MIX { a n | hash -- } AB@FXS-HASH @ TO hash
 a n OVER + SWAP ?DO hash I C@ XOR 16777619 * $FFFFFFFF AND TO hash LOOP hash AB@FXS-HASH ! ;
: AB@FXS-START 2166136261 AB@FXS-HASH ! ;
: AB@FXS-N! { value a -- } 4 0 DO value 255 AND a I + C! value 8 RSHIFT TO value LOOP ;
: AB@FXS-N@ { a -- value } a C@ a 1+ C@ 8 LSHIFT OR a 2 + C@ 16 LSHIFT OR a 3 + C@ 24 LSHIFT OR ;
: AB@FXS-HEADER ( sectors -- )
 S" ARDUBOY FX SAVE1" AB@FXS-HEAD SWAP MOVE AB@FXLOAD-DATA-PAGE @ AB@FXS-HEAD 16 + AB@FXS-N!
 AB@FXLOAD-SAVE-PAGE @ AB@FXS-HEAD 20 + AB@FXS-N! AB@FXS-IDENTITY @ AB@FXS-HEAD 24 + AB@FXS-N! AB@FXS-HEAD 28 + AB@FXS-N! ;
: AB@FXS-GET { a n -- } a n AB@SAVE-FID @ READ-FILE THROW n <> IF -4306 THROW THEN a n AB@FXS-MIX ;
: AB@FXS-PUT { a n -- } a n AB@SAVE-FID @ AB@SAVE-WRITE-XT @ EXECUTE THROW a n AB@FXS-MIX ;
\ Reads the open file; every length and number must fit. With apply the sectors go into the chip.
: AB@FXS-SCAN { apply | count last sector -- }
 AB@FXS-START AB@FXS-RECORD 32 AB@FXS-GET AB@FXS-RECORD 28 + AB@FXS-N@ TO count
 count AB@FXS-HEADER AB@FXS-RECORD 32 AB@FXS-HEAD 32 COMPARE count 1 4097 WITHIN 0= OR IF -4306 THROW THEN
 AB@SAVE-FID @ FILE-SIZE THROW count 4100 * 32 + 0 D<> IF -4306 THROW THEN
 -1 TO last count 0 DO
 AB@FXS-RECORD 4100 AB@FXS-GET AB@FXS-RECORD AB@FXS-N@ TO sector
 sector last > sector 4096 < AND 0= IF -4306 THROW THEN sector TO last
 apply IF AB@FXS-RECORD 4 + AB@FX-MEM @ sector 12 LSHIFT + 4096 MOVE TRUE AB@FX-DIRTY sector + C! THEN LOOP ;
: AB@FXS-READ { apply -- exists }
 AB@FXS-SAVE$ AB@SAVE-FILE? 0= IF FALSE EXIT THEN
 AB@FXS-SAVE$ R/O OPEN-FILE THROW AB@SAVE-FID !
 apply ['] AB@FXS-SCAN CATCH DUP IF NIP THEN AB@SAVE-CLOSE OVER IF DROP ELSE NIP THEN THROW TRUE ;
: AB@FXS-LEFTOVER ( -- )
 AB@FXS-TMP$ AB@SAVE-SEEN? AB@FXS-BAK$ AB@SAVE-SEEN? OR
 IF -4306 S" files of an unfinished save remain; check them and move or delete them" AB@FXS-FAIL THEN ;
\ After AB@FXLOAD with the same stem; without a chip there is nothing to save.
: AB@FXS-OPEN { a n | error -- }
 a n S" .fxs" AB@FXS-SAVE AB@FXS-SAVE-N AB@FXS-NAME a n S" .fxs.tmp" AB@FXS-TMP AB@FXS-TMP-N AB@FXS-NAME
 a n S" .fxs.bak" AB@FXS-BAK AB@FXS-BAK-N AB@FXS-NAME AB@FXS-LEFTOVER
 AB@FXS-START AB@FXLOAD-DATA-PAGE @ 8 LSHIFT AB@FX-MEM @ OVER + AB@FX-SIZE ROT - 65536 MIN AB@FXS-MIX AB@FXS-HASH @ AB@FXS-IDENTITY !
 TRUE ['] AB@FXS-READ CATCH TO error
 error IF DROP error error -4306 = IF S" not a save of this game and these data files" ELSE S" cannot read the save file" THEN AB@FXS-FAIL THEN
 AB@FXS-EXISTS ! AB@FXS-HASH @ AB@FXS-KNOWN ! FALSE AB@FX-UNSAVED ! TRUE AB@FXS-ON ! ;
: AB@FXS-ATTACH ( addr u -- )
 FALSE AB@FXS-ON ! AB@FX-MEM @ 0= IF 2DROP EXIT THEN
 ['] AB@FXS-OPEN CATCH ?DUP IF NIP NIP AB@FX-DETACH THROW THEN ;
: AB@FXS-UNCHANGED { | error -- }
 FALSE ['] AB@FXS-READ CATCH TO error
 error IF DROP error -4306 <> IF error S" cannot read the save file" AB@FXS-FAIL THEN TRUE
 ELSE DUP AB@FXS-EXISTS @ <> SWAP AB@FXS-HASH @ AB@FXS-KNOWN @ <> AND OR THEN
 IF -4306 S" the save file was changed by something else; not overwritten" AB@FXS-FAIL THEN ;
: AB@FXS-COUNT ( -- n ) 0 4096 0 DO AB@FX-DIRTY I + C@ IF 1+ THEN LOOP ;
: AB@FXS-FILL ( -- )
 AB@FXS-START AB@FXS-COUNT AB@FXS-HEADER AB@FXS-HEAD 32 AB@FXS-PUT
 4096 0 DO AB@FX-DIRTY I + C@ IF I AB@FXS-RECORD AB@FXS-N!
 AB@FX-MEM @ I 12 LSHIFT + AB@FXS-RECORD 4 + 4096 MOVE AB@FXS-RECORD 4100 AB@FXS-PUT THEN LOOP
 AB@SAVE-FID @ AB@SAVE-FLUSH-XT @ EXECUTE THROW ;
: AB@FXS-WRITE-TMP { | error closed -- }
 AB@FXS-TMP$ W/O AB@SAVE-CREATE-XT @ EXECUTE TO error TO closed
 error IF error S" cannot create the temporary save file" AB@FXS-FAIL THEN closed AB@SAVE-FID !
 ['] AB@FXS-FILL CATCH TO error AB@SAVE-CLOSE TO closed error 0= IF closed TO error THEN
 error IF AB@FXS-TMP$ AB@SAVE-DELETE-XT @ EXECUTE DROP
 error S" cannot write the temporary save file; the old save is kept" AB@FXS-FAIL THEN ;
: AB@FXS-REPLACE { | error -- }
 AB@FXS-EXISTS @ IF AB@FXS-SAVE$ AB@FXS-BAK$ AB@SAVE-RENAME-XT @ EXECUTE TO error
 error IF error S" cannot set the old save aside; the new save is in tmp" AB@FXS-FAIL THEN THEN
 AB@FXS-TMP$ AB@FXS-SAVE$ AB@SAVE-RENAME-XT @ EXECUTE TO error
 error IF AB@FXS-EXISTS @ IF AB@FXS-BAK$ AB@FXS-SAVE$ AB@SAVE-RENAME-XT @ EXECUTE
 IF error S" cannot replace the save file; the old save is in bak, the new one in tmp" AB@FXS-FAIL THEN THEN
 error S" cannot replace the save file; the new save is in tmp" AB@FXS-FAIL THEN ;
\ Any file left by a failed save stops the next try, so that nothing complete is overwritten.
: AB-SAVE-FX { | old -- }
 AB@FXS-ON @ AB@FX-MEM @ 0<> AND 0= IF -4300 THROW THEN AB@BUS-SYNC
 AB@FX-UNSAVED @ 0= IF EXIT THEN
 AB@FXS-LEFTOVER AB@FXS-UNCHANGED AB@FXS-WRITE-TMP AB@FXS-REPLACE
 AB@FXS-EXISTS @ TO old TRUE AB@FXS-EXISTS ! AB@FXS-HASH @ AB@FXS-KNOWN ! FALSE AB@FX-UNSAVED !
 old IF AB@FXS-BAK$ AB@SAVE-DELETE-XT @ EXECUTE ?DUP IF S" saved, but the old save could not be deleted" AB@FXS-FAIL THEN THEN ;
: AB@FXS-FINISH ( -- ) AB@FXS-ON @ AB@FX-MEM @ 0<> AND IF AB-SAVE-FX THEN ;
