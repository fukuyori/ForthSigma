\ 6502 memory: 64 KiB of 256 pages of 256 bytes.
\ Each table has one cell for each page: host address of the page minus its guest address,
\ so that entry + guest address is the host address of the byte. 0 in the read or write table
\ means that the page is not plain memory, and the I/O word is called.
\ Host addresses in Sigma start above 65535, so a real entry is never 0.
CREATE RAM 65536 ALLOT RAM 65536 ERASE \ zero page and stack are always its first 512 bytes
CREATE READ-PAGES 256 CELLS ALLOT
CREATE WRITE-PAGES 256 CELLS ALLOT
CREATE CODE-PAGES 256 CELLS ALLOT

\ Code is fetched without a test. Pages without code show this page: opcode $02 is not official and stops.
CREATE NO-CODE 256 ALLOT NO-CODE 256 2 FILL

VARIABLE IO-READ-XT  \ ( address -- byte )
VARIABLE IO-WRITE-XT \ ( byte address -- )

: PAGE-ENTRY! ( host page table -- ) OVER CELLS + >R 8 LSHIFT - R> ! ;
: MAP-READ ( host page -- ) 2DUP READ-PAGES PAGE-ENTRY! CODE-PAGES PAGE-ENTRY! ;
: MAP-WRITE ( host page -- ) WRITE-PAGES PAGE-ENTRY! ;
: MAP-RAM ( host page count -- )
 0 ?DO 2DUP MAP-READ 2DUP MAP-WRITE 1+ SWAP 256 + SWAP LOOP 2DROP ;
: MAP-ROM ( host page count -- ) \ writes go to the I/O word
 0 ?DO 2DUP MAP-READ DUP CELLS WRITE-PAGES + 0 SWAP ! 1+ SWAP 256 + SWAP LOOP 2DROP ;
: MAP-IO ( page count -- )
 0 ?DO DUP CELLS READ-PAGES + 0 SWAP ! DUP CELLS WRITE-PAGES + 0 SWAP !
 NO-CODE OVER CODE-PAGES PAGE-ENTRY! 1+ LOOP DROP ;

: NO-IO-READ ( address -- byte ) DROP 0 ;
: NO-IO-WRITE ( byte address -- ) 2DROP ;
: BUS-RESET ( -- ) \ 64 KiB of RAM, no I/O
 RAM 0 256 MAP-RAM ['] NO-IO-READ IO-READ-XT ! ['] NO-IO-WRITE IO-WRITE-XT ! ;
BUS-RESET

: READ ( address -- byte ) DUP 8 RSHIFT CELLS READ-PAGES + @ DUP IF + C@ ELSE DROP IO-READ-XT @ EXECUTE THEN ;
: WRITE ( byte address -- ) DUP 8 RSHIFT CELLS WRITE-PAGES + @ DUP IF + C! ELSE DROP IO-WRITE-XT @ EXECUTE THEN ;
