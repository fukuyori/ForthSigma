\ Game saves (1685): 1024-byte game.eep beside game.hex, SPECIFICATION.md 7.2.
\ AB-LOAD never touches the disk; AB@SAVE-ATTACH is called by AB-PLAY only.
REQUIRE-EXTENSION ALSO EXTENSION
4096 CONSTANT AB@SAVE-MAX
CREATE AB@SAVE-EEP AB@SAVE-MAX ALLOT VARIABLE AB@SAVE-EEP-N
CREATE AB@SAVE-TMP AB@SAVE-MAX ALLOT VARIABLE AB@SAVE-TMP-N
CREATE AB@SAVE-BAK AB@SAVE-MAX ALLOT VARIABLE AB@SAVE-BAK-N
\ KNOWN is the file as last read or written by us, DISK the file as it is now.
CREATE AB@SAVE-KNOWN 1024 ALLOT VARIABLE AB@SAVE-EXISTS
CREATE AB@SAVE-DISK 1024 ALLOT
VARIABLE AB@SAVE-FID
\ True while a complete .tmp written by this process is left after a failed rename.
VARIABLE AB@SAVE-OWN-TMP CREATE AB@SAVE-LEFT 1024 ALLOT \ its contents
\ True while the .bak made by this process could not be deleted.
VARIABLE AB@SAVE-OWN-BAK CREATE AB@SAVE-OLD 1024 ALLOT
\ Host operations go through these cells so that tests can make each one fail.
VARIABLE AB@SAVE-CREATE-XT VARIABLE AB@SAVE-WRITE-XT VARIABLE AB@SAVE-FLUSH-XT
VARIABLE AB@SAVE-CLOSE-XT VARIABLE AB@SAVE-RENAME-XT VARIABLE AB@SAVE-DELETE-XT
: AB@SAVE-HOST ( -- )
 ['] CREATE-FILE AB@SAVE-CREATE-XT ! ['] WRITE-FILE AB@SAVE-WRITE-XT !
 ['] FLUSH-FILE AB@SAVE-FLUSH-XT ! ['] CLOSE-FILE AB@SAVE-CLOSE-XT !
 ['] RENAME-FILE AB@SAVE-RENAME-XT ! ['] DELETE-FILE AB@SAVE-DELETE-XT ! ;
AB@SAVE-HOST
: AB@SAVE-EEP$ AB@SAVE-EEP AB@SAVE-EEP-N @ ;
: AB@SAVE-TMP$ AB@SAVE-TMP AB@SAVE-TMP-N @ ;
: AB@SAVE-BAK$ AB@SAVE-BAK AB@SAVE-BAK-N @ ;
: AB@SAVE-FILE? ( addr u -- flag ) FILE-STATUS NIP DUP -514 = IF DROP FALSE EXIT THEN THROW TRUE ;
\ For diagnostics: an unreadable state counts as present and never throws.
: AB@SAVE-SEEN? ( addr u -- flag ) FILE-STATUS NIP -514 <> ;
: AB@SAVE-FAIL { code a n -- } TRUE AB@BUS-DIAGNOSED !
 ." ARDUBOY error phase=eeprom code=" code . ." file=" AB@SAVE-EEP$ AB@BUS-QUOTED
 AB@SAVE-TMP-N @ IF AB@SAVE-TMP$ AB@SAVE-SEEN? IF ."  tmp=" AB@SAVE-TMP$ AB@BUS-QUOTED THEN THEN
 AB@SAVE-BAK-N @ IF AB@SAVE-BAK$ AB@SAVE-SEEN? IF ."  bak=" AB@SAVE-BAK$ AB@BUS-QUOTED THEN THEN
 ." : " a n TYPE CR code THROW ;
: AB@SAVE-SEPARATOR? ( char -- flag )
 DUP 47 = SWAP 92 = HOST-OS S" windows" COMPARE 0= AND OR ;
\ Length without the last extension of the last path component.
: AB@SAVE-STEM { a n | i -- u }
 n TO i BEGIN i 0> WHILE i 1- TO i
 a i + C@ AB@SAVE-SEPARATOR? IF n EXIT THEN
 a i + C@ 46 = IF
 i 0= IF n EXIT THEN a i + 1- C@ AB@SAVE-SEPARATOR? IF n EXIT THEN i EXIT THEN
 REPEAT n ;
: AB@SAVE-SUFFIX { a n buffer size -- } \ appends to the counted buffer
 a buffer size @ + n MOVE n size +! ;
: AB@SAVE-LOWER ( char -- char ) DUP 65 91 WITHIN IF 32 + THEN ;
: AB@SAVE-SAME? { a n b m -- flag } n m <> IF FALSE EXIT THEN
 n 0 ?DO a I + C@ AB@SAVE-LOWER b I + C@ AB@SAVE-LOWER <> IF FALSE UNLOOP EXIT THEN LOOP TRUE ;
: AB@SAVE-PATHS { a n | used error stem -- }
 a AB@SAVE-EEP n MOVE n AB@SAVE-EEP-N ! 0 AB@SAVE-TMP-N ! 0 AB@SAVE-BAK-N !
 a n AB@SAVE-DISK 0 FILE>REALPATH TO error TO used
 error IF error -546 <> IF error S" cannot resolve the ROM path" AB@SAVE-FAIL THEN THEN
 used AB@SAVE-MAX 9 - > IF -4306 S" path too long" AB@SAVE-FAIL THEN
 a n AB@SAVE-TMP AB@SAVE-MAX FILE>REALPATH TO error TO used
 error IF error S" cannot resolve the ROM path" AB@SAVE-FAIL THEN
 AB@SAVE-TMP used AB@SAVE-STEM TO stem
 AB@SAVE-TMP AB@SAVE-EEP stem MOVE stem AB@SAVE-EEP-N !
 S" .eep" AB@SAVE-EEP AB@SAVE-EEP-N AB@SAVE-SUFFIX
 AB@SAVE-TMP used AB@SAVE-EEP$ AB@SAVE-SAME? IF -4306 S" the ROM has the name of the save file" AB@SAVE-FAIL THEN
 AB@SAVE-EEP$ AB@SAVE-TMP SWAP MOVE AB@SAVE-EEP-N @ AB@SAVE-TMP-N ! S" .tmp" AB@SAVE-TMP AB@SAVE-TMP-N AB@SAVE-SUFFIX
 AB@SAVE-EEP$ AB@SAVE-BAK SWAP MOVE AB@SAVE-EEP-N @ AB@SAVE-BAK-N ! S" .bak" AB@SAVE-BAK AB@SAVE-BAK-N AB@SAVE-SUFFIX ;
: AB@SAVE-READ-OPEN ( -- )
 AB@SAVE-FID @ FILE-SIZE THROW 1024. D<> IF -4306 THROW THEN
 AB@SAVE-DISK 1024 AB@SAVE-FID @ READ-FILE THROW 1024 <> IF -4306 THROW THEN ;
\ A failed close may leave the file open: try once more, report the first error.
: AB@SAVE-CLOSE { | fid error -- ior } AB@SAVE-FID @ TO fid 0 AB@SAVE-FID ! fid 0= IF 0 EXIT THEN
 fid AB@SAVE-CLOSE-XT @ EXECUTE TO error error IF fid AB@SAVE-CLOSE-XT @ EXECUTE DROP THEN error ;
: AB@SAVE-READ-FILE ( addr u -- exists ) \ throws; contents in DISK
 2DUP AB@SAVE-FILE? 0= IF 2DROP FALSE EXIT THEN
 R/O OPEN-FILE THROW AB@SAVE-FID !
 ['] AB@SAVE-READ-OPEN CATCH AB@SAVE-CLOSE OVER IF DROP ELSE NIP THEN THROW TRUE ;
: AB@SAVE-READ AB@SAVE-EEP$ AB@SAVE-READ-FILE ;
: AB@SAVE-OURS? { a n image -- flag } \ the file still holds what this process wrote
 a n ['] AB@SAVE-READ-FILE CATCH IF 2DROP FALSE EXIT THEN
 IF AB@SAVE-DISK 1024 image 1024 COMPARE 0= ELSE FALSE THEN ;
: AB@SAVE-LEFTOVER ( -- )
 AB@SAVE-BAK$ AB@SAVE-SEEN? AB@SAVE-TMP$ AB@SAVE-SEEN? AB@SAVE-OWN-TMP @ 0= AND OR
 IF -4306 S" files of an unfinished save remain; check them and move or delete them" AB@SAVE-FAIL THEN ;
: AB@SAVE-ATTACH { a n | exists error -- } \ after AB-LOAD of the same ROM
 FALSE AB@STATE-SAVE ! FALSE AB@SAVE-OWN-TMP ! FALSE AB@SAVE-OWN-BAK !
 n 1 AB@SAVE-MAX WITHIN 0= IF -4300 THROW THEN
 a n AB@SAVE-PATHS AB@SAVE-LEFTOVER
 ['] AB@SAVE-READ CATCH TO error
 error IF error error -4306 = IF S" the save file must be 1024 bytes" ELSE S" cannot read the save file" THEN AB@SAVE-FAIL THEN
 TO exists exists 0= IF AB@SAVE-DISK 1024 255 FILL THEN
 AB@SAVE-DISK AB@SAVE-KNOWN 1024 MOVE exists AB@SAVE-EXISTS !
 AB@SAVE-DISK AB@STATE-EEPROM 1024 MOVE FALSE AB@STATE-DIRTY ! TRUE AB@STATE-SAVE ! ;
: AB@SAVE-UNCHANGED ( -- )
 ['] AB@SAVE-READ CATCH ?DUP IF DUP -4306 <> IF S" cannot read the save file" AB@SAVE-FAIL THEN
 DROP TRUE AB@SAVE-EXISTS @ 0= ELSE
 DUP AB@SAVE-EXISTS @ <> SWAP IF AB@SAVE-DISK 1024 AB@SAVE-KNOWN 1024 COMPARE 0<> ELSE FALSE THEN THEN
 OR IF -4306 S" the save file was changed by something else; not overwritten" AB@SAVE-FAIL THEN ;
: AB@SAVE-FILL ( -- )
 AB@STATE-EEPROM 1024 AB@SAVE-FID @ AB@SAVE-WRITE-XT @ EXECUTE THROW
 AB@SAVE-FID @ AB@SAVE-FLUSH-XT @ EXECUTE THROW ;
: AB@SAVE-WRITE-TMP { | error closed -- }
 AB@SAVE-TMP$ W/O AB@SAVE-CREATE-XT @ EXECUTE TO error TO closed
 error IF error S" cannot create the temporary save file" AB@SAVE-FAIL THEN
 closed AB@SAVE-FID !
 ['] AB@SAVE-FILL CATCH TO error AB@SAVE-CLOSE TO closed
 error 0= IF closed TO error THEN
 error IF AB@SAVE-TMP$ AB@SAVE-DELETE-XT @ EXECUTE DROP
 error S" cannot write the temporary save file; the old save is kept" AB@SAVE-FAIL THEN
 AB@STATE-EEPROM AB@SAVE-LEFT 1024 MOVE TRUE AB@SAVE-OWN-TMP ! ;
: AB@SAVE-REPLACE { | error -- }
 AB@SAVE-EXISTS @ IF AB@SAVE-EEP$ AB@SAVE-BAK$ AB@SAVE-RENAME-XT @ EXECUTE TO error
 error IF error S" cannot set the old save aside; the new save is in tmp" AB@SAVE-FAIL THEN THEN
 AB@SAVE-TMP$ AB@SAVE-EEP$ AB@SAVE-RENAME-XT @ EXECUTE TO error
 error IF AB@SAVE-EXISTS @ IF AB@SAVE-BAK$ AB@SAVE-EEP$ AB@SAVE-RENAME-XT @ EXECUTE
 IF error S" cannot replace the save file; the old save is in bak, the new one in tmp" AB@SAVE-FAIL THEN THEN
 error S" cannot replace the save file; the new save is in tmp" AB@SAVE-FAIL THEN
 FALSE AB@SAVE-OWN-TMP ! ;
: AB@SAVE-DROP-BAK ( -- ) \ deletes the old save that this process set aside
 AB@SAVE-OWN-BAK @ 0= IF EXIT THEN
 AB@SAVE-BAK$ AB@SAVE-SEEN? 0= IF FALSE AB@SAVE-OWN-BAK ! EXIT THEN
 AB@SAVE-BAK$ AB@SAVE-OLD AB@SAVE-OURS? 0= IF AB@SAVE-LEFTOVER THEN
 AB@SAVE-BAK$ AB@SAVE-DELETE-XT @ EXECUTE ?DUP IF
 S" saved, but the old save could not be deleted" AB@SAVE-FAIL THEN FALSE AB@SAVE-OWN-BAK ! ;
: AB@SAVE-COMMIT ( -- ) \ LEFT, complete in tmp, becomes the save file
 AB@SAVE-REPLACE AB@SAVE-KNOWN AB@SAVE-OLD 1024 MOVE AB@SAVE-LEFT AB@SAVE-KNOWN 1024 MOVE
 AB@SAVE-EXISTS @ AB@SAVE-OWN-BAK ! TRUE AB@SAVE-EXISTS !
 AB@STATE-EEPROM 1024 AB@SAVE-KNOWN 1024 COMPARE 0<> AB@STATE-DIRTY ! AB@SAVE-DROP-BAK ;
\ A retry first finishes what is left of the failed save, so that a complete
\ tmp is never truncated; only then is a newer EEPROM image written.
: AB-SAVE-EEPROM ( -- )
 AB@STATE-SAVE @ 0= IF -4300 THROW THEN AB@BUS-SYNC AB@SAVE-DROP-BAK
 AB@STATE-DIRTY @ 0= IF EXIT THEN
 AB@SAVE-OWN-TMP @ IF AB@SAVE-TMP$ AB@SAVE-LEFT AB@SAVE-OURS? AB@SAVE-OWN-TMP ! THEN
 AB@SAVE-LEFTOVER AB@SAVE-UNCHANGED
 AB@SAVE-OWN-TMP @ IF AB@SAVE-COMMIT AB@STATE-DIRTY @ 0= IF EXIT THEN THEN
 AB@SAVE-WRITE-TMP AB@SAVE-COMMIT ;
\ Normal end: let a write in progress complete without running the CPU, then save.
: AB@SAVE-FINISH ( -- )
 AB@STATE-SAVE @ 0= IF EXIT THEN AB@BUS-SYNC
 AB@EE-DEADLINE @ ?DUP IF AB@STATE-CYCLE @ - AB@BUS-ADVANCE THEN AB-SAVE-EEPROM ;
PREVIOUS
