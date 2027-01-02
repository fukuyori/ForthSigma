\ The ZIP words of EXTENSION (docs/design/ZIP_DESIGN.md). Part of the extension library in builds
\ with files; CRC32, INFLATE, and DEFLATE are built in.
\
\ A zip is the address of an allocated structure. Its mark holds its own address, so that a
\ closed zip, or a number kept in a saved image, is not taken for an open one.
BEGIN-STRUCTURE (/ZIP)
   FIELD: (ZIP-MARK)
   FIELD: (ZIP-FILE)      \ the file id
   FIELD: (ZIP-WRITING)   \ true when made by ZIP-CREATE
   FIELD: (ZIP-ENTRIES)   \ how many
   FIELD: (ZIP-DIR)       \ the central directory in memory, 0 when there is none
   FIELD: (ZIP-TABLE)     \ reading: the address of each entry in it
   FIELD: (ZIP-END)       \ reading: where the central directory starts in the file
   FIELD: (ZIP-TEMP)      \ memory in use by one operation
   FIELD: (ZIP-LENGTH)    \ writing: the bytes used in the directory,
   FIELD: (ZIP-ROOM)      \   the bytes it has,
   FIELD: (ZIP-POS)       \   the bytes written to the file,
   FIELD: (ZIP-FAILED)    \   and what a write threw; nothing is written after that
   32 +FIELD (ZIP-HEADER)
END-STRUCTURE

: (ZIP-SIGN) ( zip -- x )   $5A49505369676D61 XOR ;

\ -24 for a value that is not an open zip, or not of the kind wanted.
: (ZIP-OPEN?) ( zip -- )
   DUP ['] @ CATCH IF -24 THROW THEN  SWAP (ZIP-SIGN) <> IF -24 THROW THEN ;
: (ZIP-CHECK) ( zip writing -- )
   OVER (ZIP-OPEN?)  SWAP (ZIP-WRITING) @ <> IF -24 THROW THEN ;

\ The addresses of an area, checked before anything is done: -9 as a memory word throws.
: (ZIP-AREA) ( addr u -- )
   DUP 0< IF -9 THROW THEN
   DUP IF OVER C@ DROP + 1- C@ DROP ELSE 2DROP THEN ;

\ What a word gives as its ior; anything else that was thrown (Ctrl+C, a step limit) goes on.
: (ZIP-IOR) ( x -- ior )
   DUP 0= OVER -257 = OR OVER ZIP-E-NAME ZIP-E-FORMAT 1+ WITHIN OR OVER -512 < OR
   IF EXIT THEN THROW ;

\ A step limit may end any word here at any place, so a field never holds memory that has
\ been freed: at worst some is not given back.
: (ZIP-DROP) ( field -- )   DUP @ 0 ROT ! ?DUP IF FREE DROP THEN ;

\ Closes the file and frees everything, whatever happens.
: (ZIP-RELEASE) { zip | ior -- ior }
   0 zip (ZIP-MARK) !
   zip (ZIP-FILE) @ CLOSE-FILE TO ior
   zip (ZIP-TEMP) (ZIP-DROP)  zip (ZIP-TABLE) (ZIP-DROP)  zip (ZIP-DIR) (ZIP-DROP)
   zip FREE DROP  ior ;

\ A new structure that owns the file; without memory for it the file is closed.
: (ZIP-START) { file writing | zip -- zip ior }
   (/ZIP) ALLOCATE ?DUP IF NIP file CLOSE-FILE DROP 0 SWAP EXIT THEN TO zip
   zip (/ZIP) ERASE  file zip (ZIP-FILE) !  writing zip (ZIP-WRITING) !
   zip (ZIP-SIGN) zip (ZIP-MARK) !  zip 0 ;

\ ---- Reading ---------------------------------------------------------------------------

: (ZIP-GET) { addr u pos zip -- }
   pos 0 zip (ZIP-FILE) @ REPOSITION-FILE THROW
   addr u zip (ZIP-FILE) @ READ-FILE THROW  u <> IF ZIP-E-FORMAT THROW THEN ;

\ A step limit is not caught, so the memory of an operation it ended may still be there.
: (ZIP-ALLOT) ( u field -- addr )   DUP (ZIP-DROP) >R 1 MAX ALLOCATE THROW DUP R> ! ;

\ The end record is in the last bytes of the file, before a comment whose length it holds.
: (ZIP-FIND-END) { addr u -- offset }
   u 22 - BEGIN DUP 0< 0= WHILE
      DUP addr + L@ $06054B50 = IF
         DUP addr + 20 + W@ OVER 22 + + u = IF EXIT THEN
      THEN 1-
   REPEAT ZIP-E-FORMAT THROW ;

\ Every entry of the directory is in it, and nothing is left over.
: (ZIP-INDEX) { size zip | at -- }
   zip (ZIP-ENTRIES) @ 46 * size > IF ZIP-E-FORMAT THROW THEN
   zip (ZIP-ENTRIES) @ CELLS zip (ZIP-TABLE) (ZIP-ALLOT) DROP
   zip (ZIP-ENTRIES) @ 0 ?DO
      size at - 46 < IF ZIP-E-FORMAT THROW THEN
      zip (ZIP-DIR) @ at +
      DUP L@ $02014B50 <> IF ZIP-E-FORMAT THROW THEN
      DUP zip (ZIP-TABLE) @ I CELLS + !
      DUP 28 + W@ OVER 30 + W@ + SWAP 32 + W@ + 46 + at + TO at
      at size > IF ZIP-E-FORMAT THROW THEN
   LOOP
   at size <> IF ZIP-E-FORMAT THROW THEN ;

: (ZIP-LIST) { zip | length tail end size -- }
   zip (ZIP-FILE) @ FILE-SIZE THROW IF ZIP-E-UNSUPPORTED THROW THEN TO length
   length 22 < IF ZIP-E-FORMAT THROW THEN
   length 65557 MIN TO tail
   tail zip (ZIP-TEMP) (ZIP-ALLOT) tail length tail - zip (ZIP-GET)
   zip (ZIP-TEMP) @ tail (ZIP-FIND-END) TO end
   zip (ZIP-TEMP) @ end +                                    ( record )
   length tail - end + TO end                                \ now in the file
   DUP 10 + W@ $FFFF =  OVER 12 + L@ $FFFFFFFF = OR  OVER 16 + L@ $FFFFFFFF = OR
   OVER 4 + L@ OR  OVER 8 + W@ 2 PICK 10 + W@ <> OR IF ZIP-E-UNSUPPORTED THROW THEN
   DUP 10 + W@ zip (ZIP-ENTRIES) !  DUP 12 + L@ TO size  16 + L@ zip (ZIP-END) !
   zip (ZIP-TEMP) (ZIP-DROP)
   zip (ZIP-END) @ size + end > IF ZIP-E-FORMAT THROW THEN
   size zip (ZIP-DIR) (ZIP-ALLOT) size zip (ZIP-END) @ zip (ZIP-GET)
   size zip (ZIP-INDEX) ;

: ZIP-OPEN ( c-addr u -- zip ior )
   R/O BIN OPEN-FILE ?DUP IF NIP 0 SWAP EXIT THEN
   FALSE (ZIP-START) ?DUP IF EXIT THEN
   DUP ['] (ZIP-LIST) CATCH ?DUP IF NIP SWAP (ZIP-RELEASE) DROP (ZIP-IOR) 0 SWAP ELSE 0 THEN ;

: ZIP-COUNT ( zip -- n )   DUP FALSE (ZIP-CHECK) (ZIP-ENTRIES) @ ;

: (ZIP-ENTRY) ( i zip -- entry )
   2DUP ZIP-COUNT U< 0= IF -24 THROW THEN  (ZIP-TABLE) @ SWAP CELLS + @ ;

: ZIP-NAME ( i zip -- c-addr u )   (ZIP-ENTRY) DUP 46 + SWAP 28 + W@ ;
: ZIP-SIZE ( i zip -- u )   (ZIP-ENTRY) 24 + L@ ;

: ZIP-FIND { c-addr u zip -- i true | false }
   zip ZIP-COUNT 0 ?DO
      I zip ZIP-NAME c-addr u COMPARE 0= IF I TRUE UNLOOP EXIT THEN
   LOOP FALSE ;

\ Encrypted or patched data, a method other than 0 and 8, ZIP64 sizes, and data on another
\ disk are not read.
: (ZIP-SUPPORTED) ( entry -- )
   DUP 8 + W@ $2061 AND  OVER 34 + W@ OR  OVER 10 + W@ DUP 0<> SWAP 8 <> AND OR
   OVER 20 + L@ $FFFFFFFF = OR  OVER 24 + L@ $FFFFFFFF = OR  SWAP 42 + L@ $FFFFFFFF = OR
   IF ZIP-E-UNSUPPORTED THROW THEN ;

\ Where the data of an entry starts. All of it is before the directory.
: (ZIP-PLACE) { entry zip | at -- pos }
   entry 42 + L@ TO at
   zip (ZIP-END) @ at - 30 < IF ZIP-E-FORMAT THROW THEN
   zip (ZIP-HEADER) 30 at zip (ZIP-GET)
   zip (ZIP-HEADER) L@ $04034B50 <> IF ZIP-E-FORMAT THROW THEN
   at 30 + zip (ZIP-HEADER) 26 + W@ + zip (ZIP-HEADER) 28 + W@ + TO at
   zip (ZIP-END) @ at - entry 20 + L@ < IF ZIP-E-FORMAT THROW THEN  at ;

: (ZIP-FETCH) { addr entry zip | pos packed size -- }
   entry zip (ZIP-PLACE) TO pos  entry 20 + L@ TO packed  entry 24 + L@ TO size
   entry 10 + W@ IF
      packed zip (ZIP-TEMP) (ZIP-ALLOT) packed pos zip (ZIP-GET)
      zip (ZIP-TEMP) @ packed addr size INFLATE
      \ More data than the directory says is damage too.
      DUP -546 = IF DROP ZIP-E-DATA THEN THROW
      size <> IF ZIP-E-DATA THROW THEN
   ELSE
      packed size <> IF ZIP-E-DATA THROW THEN
      addr size pos zip (ZIP-GET)
   THEN
   0 addr size CRC32 entry 16 + L@ <> IF ZIP-E-DATA THROW THEN ;

: ZIP-READ { addr u i zip | entry -- u2 ior }
   i zip (ZIP-ENTRY) TO entry  addr u (ZIP-AREA)
   entry ['] (ZIP-SUPPORTED) CATCH ?DUP IF NIP 0 SWAP EXIT THEN
   u entry 24 + L@ < IF 0 -546 EXIT THEN
   addr entry zip ['] (ZIP-FETCH) CATCH DUP IF >R 2DROP DROP R> THEN
   zip (ZIP-TEMP) (ZIP-DROP)
   (ZIP-IOR) DUP IF 0 ELSE entry 24 + L@ THEN SWAP ;

\ ---- Writing ---------------------------------------------------------------------------

: ZIP-CREATE ( c-addr u -- zip ior )
   W/O BIN CREATE-FILE ?DUP IF NIP 0 SWAP EXIT THEN  TRUE (ZIP-START) ;

: (ZIP-DOTS) ( start end -- flag )   OVER - S" .." COMPARE 0= ;

\ A relative path with / between its parts, none of them "..", in UTF-8.
: (ZIP-NAME?) { c-addr u | part -- flag }
   u 1 65536 WITHIN 0= IF FALSE EXIT THEN
   c-addr C@ [CHAR] / = IF FALSE EXIT THEN
   c-addr TO part
   u 0 DO
      c-addr I + C@ DUP 0= OVER [CHAR] \ = OR IF DROP FALSE UNLOOP EXIT THEN
      [CHAR] / = IF
         part c-addr I + (ZIP-DOTS) IF FALSE UNLOOP EXIT THEN
         c-addr I + 1+ TO part
      THEN
   LOOP
   part c-addr u + (ZIP-DOTS) IF FALSE EXIT THEN
   \ X-GRAPHEME-LAST reads all of the text and throws -24 when it is not UTF-8.
   c-addr u ['] X-GRAPHEME-LAST CATCH DUP IF
      NIP NIP DUP -24 <> IF THROW THEN DROP FALSE
   ELSE 2DROP TRUE THEN ;

: (ZIP-ASCII?) ( c-addr u -- flag )
   BOUNDS ?DO I C@ 127 > IF FALSE UNLOOP EXIT THEN LOOP TRUE ;

\ The local time as ZIP keeps it: two seconds, from 1980 to 2107.
: (ZIP-TIME) ( -- time date )
   TIME&DATE { seconds minutes hour day month year -- }
   year 1980 < IF 0 $21 EXIT THEN
   year 2107 > IF $BF7D $FF9F EXIT THEN
   hour 11 LSHIFT minutes 5 LSHIFT OR seconds 2/ 29 MIN OR
   year 1980 - 9 LSHIFT month 5 LSHIFT OR day OR ;

\ What can be refused before anything is done.
: (ZIP-REFUSED) { u c-addr u2 zip -- ior }
   c-addr u2 (ZIP-NAME?) 0= IF ZIP-E-NAME EXIT THEN
   u IF c-addr u2 + 1- C@ [CHAR] / = IF ZIP-E-NAME EXIT THEN THEN
   zip (ZIP-ENTRIES) @ 65534 < 0=
   u $FFFFFFFE > OR
   zip (ZIP-POS) @ 30 + u2 + u + $FFFFFFFE > OR
   zip (ZIP-LENGTH) @ 46 + u2 + $FFFFFFFE > OR
   IF ZIP-E-LIMIT ELSE 0 THEN ;

\ Room for one more entry of the directory.
: (ZIP-GROW) { more zip | room old -- }
   zip (ZIP-LENGTH) @ more + TO room
   room zip (ZIP-ROOM) @ > 0= IF EXIT THEN
   room zip (ZIP-ROOM) @ 2* MAX 1024 MAX TO room
   zip (ZIP-DIR) @ TO old
   room ALLOCATE THROW  old IF old OVER zip (ZIP-LENGTH) @ MOVE THEN  zip (ZIP-DIR) !
   room zip (ZIP-ROOM) !  old IF old FREE DROP THEN ;

\ Compresses, and makes the new entry of the directory after those in use. Nothing has
\ been written when it throws, and the directory is as it was.
: (ZIP-PREPARE) { addr u c-addr u2 zip | entry packed -- }
   u2 46 + zip (ZIP-GROW)
   zip (ZIP-DIR) @ zip (ZIP-LENGTH) @ + TO entry  entry 46 ERASE
   u TO packed
   u 1 > IF
      \ Only a result that is smaller fits; else the data is stored as it is.
      u 1- zip (ZIP-TEMP) (ZIP-ALLOT) >R  addr u R> u 1- DEFLATE
      DUP -546 = IF 2DROP ELSE THROW TO packed 8 entry 10 + W! THEN
   THEN
   $02014B50 entry L!  20 entry 4 + W!  20 entry 6 + W!
   c-addr u2 (ZIP-ASCII?) 0= IF $800 entry 8 + W! THEN
   (ZIP-TIME) entry 14 + W! entry 12 + W!
   0 addr u CRC32 entry 16 + L!  packed entry 20 + L!  u entry 24 + L!  u2 entry 28 + W!
   c-addr u2 + 1- C@ [CHAR] / = IF $10 entry 38 + L! THEN
   zip (ZIP-POS) @ entry 42 + L!
   c-addr entry 46 + u2 MOVE ;

: (ZIP-PUT) { addr u zip -- }
   addr u zip (ZIP-FILE) @ WRITE-FILE THROW  u zip (ZIP-POS) +! ;

\ The local header has the same fields as the entry.
: (ZIP-STORE) { addr zip | entry -- }
   zip (ZIP-DIR) @ zip (ZIP-LENGTH) @ + TO entry
   $04034B50 zip (ZIP-HEADER) L!  entry 6 + zip (ZIP-HEADER) 4 + 26 MOVE
   zip (ZIP-HEADER) 30 zip (ZIP-PUT)
   entry 46 + entry 28 + W@ zip (ZIP-PUT)
   entry 10 + W@ IF zip (ZIP-TEMP) @ ELSE addr THEN entry 20 + L@ zip (ZIP-PUT)
   entry 28 + W@ 46 + zip (ZIP-LENGTH) +!  1 zip (ZIP-ENTRIES) +! ;

\ An I/O error (EIO) is set while a write is under way, so that one a step limit ended
\ counts as failed.
: (ZIP-WRITE) ( i*x xt zip -- j*x ior )
   -517 OVER (ZIP-FAILED) !  >R CATCH DUP R> (ZIP-FAILED) ! ;

: ZIP-ADD { addr u c-addr u2 zip -- ior }
   zip TRUE (ZIP-CHECK)  addr u (ZIP-AREA)  c-addr u2 (ZIP-AREA)
   zip (ZIP-FAILED) @ ?DUP IF EXIT THEN
   u c-addr u2 zip (ZIP-REFUSED) ?DUP IF EXIT THEN
   addr u c-addr u2 zip ['] (ZIP-PREPARE) CATCH DUP IF >R 2DROP 2DROP DROP R> ELSE
      DROP addr zip ['] (ZIP-STORE) zip (ZIP-WRITE) DUP IF NIP NIP THEN
   THEN
   zip (ZIP-TEMP) (ZIP-DROP)  (ZIP-IOR) ;

: (ZIP-FINISH) { zip | start -- }
   zip (ZIP-POS) @ TO start
   zip (ZIP-DIR) @ zip (ZIP-LENGTH) @ DUP IF zip (ZIP-PUT) ELSE 2DROP THEN
   zip (ZIP-HEADER) 22 ERASE  $06054B50 zip (ZIP-HEADER) L!
   zip (ZIP-ENTRIES) @ DUP zip (ZIP-HEADER) 8 + W! zip (ZIP-HEADER) 10 + W!
   zip (ZIP-LENGTH) @ zip (ZIP-HEADER) 12 + L!  start zip (ZIP-HEADER) 16 + L!
   zip (ZIP-HEADER) 22 zip (ZIP-PUT) ;

\ ---- Both ------------------------------------------------------------------------------

: ZIP-CLOSE { zip | ior -- ior }
   zip (ZIP-OPEN?)
   zip (ZIP-WRITING) @ IF
      zip (ZIP-FAILED) @ TO ior
      ior 0= IF zip ['] (ZIP-FINISH) zip (ZIP-WRITE) DUP IF NIP THEN TO ior THEN
   THEN
   zip (ZIP-RELEASE)  ior ?DUP IF NIP THEN  (ZIP-IOR) ;

\ The strings above leave HERE anywhere; a table the program makes next must be aligned.
ALIGN
