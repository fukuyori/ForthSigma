\ Runs single instructions for public.py and prints every bus access, then the registers.
INCLUDE emu/z80/z80.fs
ALSO Z80 DEFINITIONS DECIMAL
\ All memory is I/O that behaves like RAM, and all pages are contended, so that each access and each
\ cycle without memory is seen: c T address, r address byte cycle, w address byte cycle,
\ i port byte T, o port byte T.
VARIABLE PORT-VALUE
: LOG-READ ( address -- byte ) DUP RAM + C@ ." r " OVER . DUP . IO-CYCLE @ . IR . NIP ; \ IR: the refresh after a fetch
: LOG-WRITE ( byte address -- ) 2DUP RAM + C! ." w " . . IO-CYCLE @ . ;
: LOG-CONTEND ( address -- ) ." c " CYCLES @ . . ;
: LOG-IN ( port -- byte ) ." i " . PORT-VALUE @ DUP . CYCLES @ . ;
: LOG-OUT ( byte port -- ) ." o " . . CYCLES @ . ;
: LOG-MODE ( -- )
 0 256 MAP-IO ['] LOG-READ IO-READ-XT ! ['] LOG-WRITE IO-WRITE-XT ! CONTEND-PAGES 256 1 FILL
 ['] LOG-CONTEND CONTEND-XT ! ['] LOG-IN PORT-IN-XT ! ['] LOG-OUT PORT-OUT-XT ! ;
LOG-MODE
: FLAG-AT ( flag -- n ) IF R.R @ ELSE -1 THEN ;
: REGS ( pc sp a f bc de hl ix iy -- ) R.IY ! R.IX ! R.HL ! R.DE ! R.BC ! R.F ! R.A ! R.SP ! R.PC ! ;
: MORE ( af' bc' de' hl' i r im iff1 iff2 wz ei p q port -- )
 PORT-VALUE ! 0 CYCLES ! 0 R.R ! FLAG-AT Q-AT ! FLAG-AT P-AT ! FLAG-AT EI-AT ! R.WZ ! IFF2 ! IFF1 ! R.IM !
 R-REG! R.I ! R.HL' ! R.DE' ! R.BC' ! R.AF' ! 0 HALTED ! NEVER NMI-AT ! NEVER INT-FROM ! NEVER INT-UNTIL ! ;
: M ( byte ... address ... count -- ) 0 ?DO RAM + C! LOOP ;
: GO ( -- ) \ one instruction, then the registers
 1 RUN ." = " R.PC @ . R.SP @ . R.A @ . R.F @ . R.BC @ . R.DE @ . R.HL @ . R.IX @ . R.IY @ .
 R.AF' @ . R.BC' @ . R.DE' @ . R.HL' @ . R.I @ . R-REG . R.IM @ . IFF1 @ . IFF2 @ . R.WZ @ .
 EI-AT @ R.R @ = 1 AND . P-AT @ R.R @ = 1 AND . Q@ . CYCLES @ . ;
: M? ( address ... count -- ) 0 ?DO RAM + C@ . LOOP DEPTH . CR ;
