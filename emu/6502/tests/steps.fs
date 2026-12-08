\ Runs the single instructions that compare.py writes and prints the registers after each one.
INCLUDE emu/6502/6502.fs
ALSO M6502 DEFINITIONS DECIMAL
: FILL-RAM ( -- ) 1 65536 0 DO 1103515245 * 12345 + 2147483647 AND DUP 16 RSHIFT RAM I + C! LOOP DROP ;
: CODE! ( byte offset pc -- ) + 65535 AND RAM + C! ;
\ One instruction: its three bytes, then the registers before it
: T ( b0 b1 b2 pc a x y s p -- )
 P! R.S ! R.Y ! R.X ! R.A ! DUP R.PC ! >R 2 R@ CODE! 1 R@ CODE! 0 R> CODE!
 0 CYCLES ! 0 IRQ-FROM ! 0 NMI-FROM ! ['] RUN 1 SWAP CATCH ?DUP IF ." error " . DROP THEN
 PC@ . R.A @ . R.X @ . R.Y @ . R.S @ . P@ . CYCLES @ . DEPTH . CR ;
: SAVE-RAM ( c-addr u -- ) W/O BIN CREATE-FILE THROW >R RAM 65536 R@ WRITE-FILE THROW R> CLOSE-FILE THROW ;

\ The same with I/O from page 2 to 255 that behaves like RAM; every access is printed before the registers.
: LOG ( byte address kind -- ) EMIT SPACE . . IO-CYCLE @ . ;
: LOG-READ ( address -- byte ) DUP RAM + C@ TUCK SWAP [CHAR] r LOG ;
: LOG-WRITE ( byte address -- ) 2DUP RAM + C! [CHAR] w LOG ;
: IO-MODE ( -- ) 2 254 MAP-IO ['] LOG-READ IO-READ-XT ! ['] LOG-WRITE IO-WRITE-XT ! ;

\ For public.py: bytes to set, then one instruction; CASE-RAM prints bytes afterwards.
: CASE-RUN ( byte address ... count pc a x y s p -- )
 P! R.S ! R.Y ! R.X ! R.A ! R.PC ! 0 ?DO RAM + C! LOOP
 0 CYCLES ! 0 IRQ-FROM ! 0 NMI-FROM ! 1 RUN PC@ . R.A @ . R.X @ . R.Y @ . R.S @ . P@ . CYCLES @ . ;
: CASE-RAM ( address ... count -- ) 0 ?DO RAM + C@ . LOOP DEPTH . CR ;

\ Programs with interrupts: all RAM, but a write to pages $40-$4F also clears the IRQ line,
\ to $50-$5F stops the CPU for 20 cycles, and to $60-$7F makes an NMI.
: LINE-WRITE ( byte address -- )
 TUCK RAM + C! 12 RSHIFT
 DUP 4 = IF IO-CYCLE @ IRQ-CLEAR THEN DUP 5 > IF IO-CYCLE @ NMI-SET THEN
 5 = IO-CYCLE @ CYCLES @ 1- = AND IF 20 STALL THEN ;
: LINE-MODE ( -- ) BUS-RESET RAM $4000 + $40 $40 MAP-ROM ['] LINE-WRITE IO-WRITE-XT ! ;
: TWO-RUNS ( limit part -- ) RUN RUN ; \ the same as one run
: P ( irq nmi limit part pc a x y s p -- )
 POWER-ON P! R.S ! R.Y ! R.X ! R.A ! R.PC ! 0 CYCLES ! NEVER NMI-AT ! NEVER IRQ-AT ! NMI-UPDATE IRQ-UPDATE
 2SWAP NMI-SET IRQ-SET ['] TWO-RUNS CATCH ?DUP IF ." error " . 2DROP THEN
 PC@ . R.A @ . R.X @ . R.Y @ . R.S @ . P@ . CYCLES @ . DEPTH . CR ;
CREATE OFFICIAL 151 ALLOT
: FILL-OFFICIAL ( -- ) \ only official opcodes everywhere
 0 256 0 DO OPCODES I CELLS + @ ['] UNDEFINED <> IF I OVER OFFICIAL + C! 1+ THEN LOOP DROP
 65536 0 DO RAM I + DUP C@ 151 MOD OFFICIAL + C@ SWAP C! LOOP ;
FILL-RAM
