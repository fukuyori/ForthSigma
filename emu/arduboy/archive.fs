\ Games in a ZIP file: .arduboy packages and plain ZIPs (1696). Nothing is unpacked to the disk.
\ With info.json: the first of its "binaries" for the device Arduboy or ArduboyFX (or without a device), with its
\ "filename", "flashdata" and "flashsave". Without binaries there: the only HEX file, and beside it in the ZIP
\ the data files that fxload.fs knows. Saves go beside the ZIP, under its name.
REQUIRE-EXTENSION ALSO EXTENSION
VARIABLE AB@ARC-ZIP \ while it is open
\ Names of the chosen entries: 0 HEX, 1 FX data, 2 FX save. Length 0: none.
CREATE AB@ARC-NAMES 768 ALLOT CREATE AB@ARC-LENGTHS 3 CELLS ALLOT
: AB@ARC-NAME$ ( i -- a n ) DUP 256 * AB@ARC-NAMES + SWAP CELLS AB@ARC-LENGTHS + @ ;
: AB@ARC-NAME+ { a n i -- } \ appends to a name
 i AB@ARC-NAME$ n + 255 > IF DROP S" a name in the ZIP file is too long" AB@LOAD-BAD THEN DROP
 a i AB@ARC-NAME$ + n MOVE n i CELLS AB@ARC-LENGTHS + +! ;
: AB@ARC-NAME! ( a n i -- ) 0 OVER CELLS AB@ARC-LENGTHS + ! AB@ARC-NAME+ ;
\ What an ior of the ZIP words means, for a diagnostic.
: AB@ARC-WHY ( ior -- code a n ) CASE
 ZIP-E-FORMAT OF -4301 S" not a ZIP file, or a damaged one" ENDOF
 ZIP-E-UNSUPPORTED OF -4301 S" unsupported kind of ZIP file (encrypted, ZIP64, split or another compression)" ENDOF
 ZIP-E-DATA OF -4301 S" damaged data in the ZIP file" ENDOF
 DUP S" cannot read the ZIP file" ROT ENDCASE ;
: AB@ARC-CHECK ( ior -- ) ?DUP IF AB@ARC-WHY 2 PICK -4301 = IF AB@LOAD-BAD THEN 2DROP THROW THEN ;
: AB@ARC-CLOSE ( -- ior ) AB@ARC-ZIP @ DUP IF 0 AB@ARC-ZIP ! ZIP-CLOSE THEN ;
: AB@ARC-FIND ( a n -- i true | false ) AB@ARC-ZIP @ ZIP-FIND ;
: AB@ARC-TEXT { i | size -- } \ the entry into TEXT and SIZE
 AB@LOAD-FREE i AB@ARC-ZIP @ ZIP-SIZE TO size
 size 1048576 > IF S" a text in the ZIP file exceeds 1MiB" AB@LOAD-BAD THEN
 size 1+ ALLOCATE THROW AB@LOAD-TEXT !
 AB@LOAD-TEXT @ size i AB@ARC-ZIP @ ZIP-READ AB@ARC-CHECK AB@LOAD-SIZE ! ;

\ ---- info.json: JSON, read once from AT to END. Strings are decoded where they stand. Made by hand, so what
\ does not matter for the choice is not checked: raw line ends in a string, the spelling of numbers, text after the end.
VARIABLE AB@ARC-AT VARIABLE AB@ARC-END
: AB@ARC-BAD S" info.json in the ZIP file is not valid" AB@LOAD-BAD ;
: AB@ARC-NEXT ( -- char ) AB@ARC-AT @ AB@ARC-END @ U< 0= IF AB@ARC-BAD THEN AB@ARC-AT @ C@ 1 AB@ARC-AT +! ;
: AB@ARC-PEEK ( -- char ) \ the next one that is not white space, which stays; 0 at the end
 BEGIN AB@ARC-AT @ AB@ARC-END @ U< 0= IF 0 EXIT THEN AB@ARC-AT @ C@
 DUP 32 = OVER 9 = OR OVER 10 = OR OVER 13 = OR WHILE DROP 1 AB@ARC-AT +! REPEAT ;
: AB@ARC-EXPECT ( char -- ) AB@ARC-PEEK DROP AB@ARC-NEXT <> IF AB@ARC-BAD THEN ;
: AB@ARC-NIBBLE ( char -- n ) DUP 48 58 WITHIN IF 48 - EXIT THEN 32 OR DUP 97 103 WITHIN IF 87 - EXIT THEN AB@ARC-BAD ;
: AB@ARC-UNIT ( -- u ) 0 4 0 DO 4 LSHIFT AB@ARC-NEXT AB@ARC-NIBBLE OR LOOP ;
: AB@ARC-UNICODE { | high low -- xchar } \ after \u
 AB@ARC-UNIT TO high high 55296 57344 WITHIN 0= IF high EXIT THEN
 high 56320 < AB@ARC-NEXT 92 = AND AB@ARC-NEXT 117 = AND 0= IF AB@ARC-BAD THEN
 AB@ARC-UNIT TO low low 56320 57344 WITHIN 0= IF AB@ARC-BAD THEN
 high 55296 - 10 LSHIFT low 56320 - OR 65536 + ;
: AB@ARC-ESCAPE ( addr -- addr ) \ never longer than what it replaces
 AB@ARC-NEXT DUP 117 = IF DROP AB@ARC-UNICODE SWAP XC!+ EXIT THEN
 CASE 34 OF 34 ENDOF 92 OF 92 ENDOF 47 OF 47 ENDOF 98 OF 8 ENDOF 102 OF 12 ENDOF
 110 OF 10 ENDOF 114 OF 13 ENDOF 116 OF 9 ENDOF AB@ARC-BAD ENDCASE OVER C! 1+ ;
: AB@ARC-STRING { | start out -- a n }
 34 AB@ARC-EXPECT AB@ARC-AT @ DUP TO start TO out
 BEGIN AB@ARC-NEXT DUP 34 <> WHILE
 DUP 92 = IF DROP out AB@ARC-ESCAPE TO out ELSE out C! out 1+ TO out THEN REPEAT DROP start out start - ;
\ xt ( a n depth -- ) gets the key and must read the value. A comma may stand before the end.
: AB@ARC-OBJECT { xt depth -- }
 123 AB@ARC-EXPECT BEGIN AB@ARC-PEEK 125 <> WHILE
 AB@ARC-STRING 58 AB@ARC-EXPECT depth xt EXECUTE
 AB@ARC-PEEK 125 <> IF 44 AB@ARC-EXPECT THEN REPEAT AB@ARC-NEXT DROP ;
: AB@ARC-ARRAY { xt depth -- } \ xt ( depth -- ) must read the value
 91 AB@ARC-EXPECT BEGIN AB@ARC-PEEK 93 <> WHILE
 depth xt EXECUTE AB@ARC-PEEK 93 <> IF 44 AB@ARC-EXPECT THEN REPEAT AB@ARC-NEXT DROP ;
: AB@ARC-SCALAR { | start -- } \ a number, true, false or null
 AB@ARC-PEEK DROP AB@ARC-AT @ TO start
 BEGIN AB@ARC-AT @ AB@ARC-END @ U< IF AB@ARC-AT @ C@ ELSE 0 THEN DUP 43 = OVER 45 47 WITHIN OR OVER 48 58 WITHIN OR SWAP 32 OR 97 123 WITHIN OR WHILE 1 AB@ARC-AT +! REPEAT
 AB@ARC-AT @ start = IF AB@ARC-BAD THEN ;
VARIABLE AB@ARC-SKIP-XT
: AB@ARC-SKIP ( depth -- ) AB@ARC-SKIP-XT @ EXECUTE ;
: AB@ARC-SKIP-MEMBER ( a n depth -- ) NIP NIP AB@ARC-SKIP ;
: AB@ARC-SKIP-VALUE { depth -- }
 depth 32 > IF AB@ARC-BAD THEN AB@ARC-PEEK
 DUP 34 = IF DROP AB@ARC-STRING 2DROP EXIT THEN
 DUP 123 = IF DROP ['] AB@ARC-SKIP-MEMBER depth 1+ AB@ARC-OBJECT EXIT THEN
 91 = IF ['] AB@ARC-SKIP depth 1+ AB@ARC-ARRAY EXIT THEN AB@ARC-SCALAR ;
' AB@ARC-SKIP-VALUE AB@ARC-SKIP-XT !
\ One of the binaries: the strings filename, flashdata, flashsave and device.
CREATE AB@ARC-FIELDS 8 CELLS ALLOT VARIABLE AB@ARC-BINARIES
: AB@ARC-FIELD$ ( i -- a n ) 2* CELLS AB@ARC-FIELDS + 2@ ;
: AB@ARC-FIELD { a n -- i } \ -1 for other keys
 a n S" filename" COMPARE 0= IF 0 EXIT THEN a n S" flashdata" COMPARE 0= IF 1 EXIT THEN
 a n S" flashsave" COMPARE 0= IF 2 EXIT THEN a n S" device" COMPARE 0= IF 3 EXIT THEN -1 ;
: AB@ARC-BINARY-MEMBER { a n depth | i -- }
 a n AB@ARC-FIELD TO i i 0< AB@ARC-PEEK 110 = OR IF depth AB@ARC-SKIP EXIT THEN \ null is as if absent
 AB@ARC-STRING i 2* CELLS AB@ARC-FIELDS + 2! ;
: AB@ARC-DEVICE? ( -- flag ) 3 AB@ARC-FIELD$ DUP 0= IF 2DROP TRUE EXIT THEN
 2DUP S" Arduboy" AB@SAVE-SAME? >R S" ArduboyFX" AB@SAVE-SAME? R> OR ;
: AB@ARC-BINARY ( depth -- )
 AB@ARC-PEEK 123 <> IF AB@ARC-SKIP EXIT THEN
 1 AB@ARC-BINARIES +! AB@ARC-FIELDS 8 CELLS ERASE ['] AB@ARC-BINARY-MEMBER SWAP 1+ AB@ARC-OBJECT
 0 AB@ARC-NAME$ NIP 0 AB@ARC-FIELD$ NIP 0= OR AB@ARC-DEVICE? 0= OR IF EXIT THEN
 3 0 DO I AB@ARC-FIELD$ I AB@ARC-NAME! LOOP ;
: AB@ARC-TOP-MEMBER { a n depth -- }
 a n S" binaries" COMPARE 0= AB@ARC-PEEK 91 = AND
 IF ['] AB@ARC-BINARY depth 1+ AB@ARC-ARRAY ELSE depth AB@ARC-SKIP THEN ;
: AB@ARC-INFO ( i -- )
 AB@ARC-TEXT AB@LOAD-TEXT @ DUP AB@ARC-AT ! AB@LOAD-SIZE @ + AB@ARC-END !
 AB@LOAD-TEXT @ AB@LOAD-SIZE @ 3 MIN S\" \xEF\xBB\xBF" COMPARE 0= IF 3 AB@ARC-AT +! THEN
 ['] AB@ARC-TOP-MEMBER 0 AB@ARC-OBJECT
 AB@ARC-BINARIES @ IF 0 AB@ARC-NAME$ NIP 0= IF S" the package has no program for the Arduboy or Arduboy FX" AB@LOAD-BAD THEN THEN ;

\ ---- Without binaries in info.json
: AB@ARC-BASE { a n -- u } \ where the last part of the name starts
 BEGIN n 0> WHILE a n + 1- C@ 47 = IF n EXIT THEN n 1- TO n REPEAT 0 ;
: AB@ARC-HEX? { a n -- flag } \ not the ._ files that macOS adds
 n 4 < IF FALSE EXIT THEN a n + 4 - 4 S" .hex" AB@SAVE-SAME? 0= IF FALSE EXIT THEN
 a n 2DUP AB@ARC-BASE /STRING 2 MIN S" ._" COMPARE 0<> ;
: AB@ARC-DATA? { u a n -- flag } \ the first u characters of the HEX name, then a n
 0 AB@ARC-NAME$ DROP u 1 AB@ARC-NAME! a n 1 AB@ARC-NAME+
 1 AB@ARC-NAME$ AB@ARC-FIND DUP IF NIP ELSE 0 AB@ARC-LENGTHS CELL+ ! THEN ;
: AB@ARC-DATA { | stem dir -- }
 0 AB@ARC-NAME$ 4 - TO stem DROP 0 AB@ARC-NAME$ AB@ARC-BASE TO dir
 stem S" .bin" AB@ARC-DATA? IF EXIT THEN stem S" -fx.bin" AB@ARC-DATA? IF EXIT THEN
 dir S" fxdata.bin" AB@ARC-DATA? 0= IF EXIT THEN
 0 AB@ARC-NAME$ DROP dir 2 AB@ARC-NAME! S" fxsave.bin" 2 AB@ARC-NAME+
 2 AB@ARC-NAME$ AB@ARC-FIND IF DROP ELSE 0 AB@ARC-LENGTHS 2 CELLS + ! THEN ;
: AB@ARC-ONLY { | count -- }
 AB@ARC-ZIP @ ZIP-COUNT 0 ?DO I AB@ARC-ZIP @ ZIP-NAME 2DUP AB@ARC-HEX?
 IF 0 AB@ARC-NAME! count 1+ TO count ELSE 2DROP THEN LOOP
 count 0= IF S" no HEX file in the ZIP file" AB@LOAD-BAD THEN
 count 1 > IF S" several HEX files in the ZIP file: unpack it and choose one" AB@LOAD-BAD THEN AB@ARC-DATA ;

: AB@ARC-SELECT ( -- )
 AB@ARC-LENGTHS 3 CELLS ERASE 0 AB@ARC-BINARIES !
 S" info.json" AB@ARC-FIND IF AB@ARC-INFO THEN 0 AB@ARC-NAME$ NIP 0= IF AB@ARC-ONLY THEN
 3 0 DO I AB@ARC-NAME$ DUP IF AB@ARC-FIND 0= IF S" a file named in info.json is not in the ZIP file" AB@LOAD-BAD THEN DROP
 ELSE 2DROP THEN LOOP
 0 AB@ARC-NAME$ AB@ARC-FIND DROP AB@ARC-TEXT ;
: AB@ARC-LOAD ( a n -- )
 ZIP-OPEN AB@ARC-CHECK AB@ARC-ZIP ! ['] AB@ARC-SELECT CATCH AB@ARC-CLOSE OVER IF DROP ELSE NIP THEN THROW ;
' AB@ARC-LOAD AB@LOAD-ZIP-XT !
PREVIOUS
