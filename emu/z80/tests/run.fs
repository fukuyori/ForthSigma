\ Run from the repository root: sigma emu/z80/tests/run.fs   Exit code 1 when a check fails.
\ What the public data of single instructions does not cover: interrupts, HALT, the run loop and wait states.
\ The expected values are worked out by hand in the comments.
INCLUDE emu/z80/z80.fs
ALSO Z80 DEFINITIONS DECIMAL
VARIABLE CHECKS VARIABLE FAILURES
: CHECK ( actual expected c-addr u -- )
 2SWAP 2DUP = IF 2DROP 2DROP ELSE 2SWAP ." FAIL " TYPE ."  expected " . ." actual " . CR 1 FAILURES +! THEN 1 CHECKS +! ;
: FRESH ( -- ) \ NOPs everywhere, PC 8000, SP 9000, IM 1, interrupts enabled
 BUS-RESET PORTS-RESET RAM 65536 ERASE POWER-ON $8000 R.PC ! $9000 R.SP ! 0 AF! 1 R.IM ! 1 IFF1 ! 1 IFF2 ! ;
: POKE ( byte address -- ) RAM + C! ;
: PEEK16 ( address -- n ) DUP RAM + C@ SWAP 1+ RAM + C@ 8 LSHIFT OR ;

: TEST-IM1 ( -- )
 \ NOPs end at 4, 8, 12; the line is active from 10, so the CPU takes it at 12: 13 T-states, to 25.
 \ Then NOPs from 38 to the first end at 50 or later: 53, PC 3F. R: 3 NOPs, the interrupt, 7 NOPs.
 FRESH 10 42 INT-SET 50 RUN
 CYCLES @ 53 S" IM1 cycles" CHECK R.PC @ $3F S" IM1 PC" CHECK R.SP @ $8FFE S" IM1 SP" CHECK
 $8FFE PEEK16 $8003 S" IM1 return" CHECK IFF1 @ 0 S" IM1 IFF1" CHECK IFF2 @ 0 S" IM1 IFF2" CHECK
 R-REG 11 S" IM1 R" CHECK R.WZ @ $38 S" IM1 WZ" CHECK ;
: TEST-EI ( -- )
 \ EI from 0 to 4 with the line active: the next instruction runs first, to 8; the interrupt to 21.
 FRESH 0 IFF1 ! 0 IFF2 ! $FB $8000 POKE 0 32 INT-SET 21 RUN
 CYCLES @ 21 S" EI cycles" CHECK R.PC @ $38 S" EI PC" CHECK $8FFE PEEK16 $8002 S" EI return" CHECK
 \ EI EI NOP: after each EI one more instruction; the interrupt comes after the NOP at 12
 FRESH 0 IFF1 ! $FB $8000 POKE $FB $8001 POKE 0 100 INT-SET 25 RUN
 CYCLES @ 25 S" EI EI cycles" CHECK $8FFE PEEK16 $8003 S" EI EI return" CHECK ;
: TEST-MISSED ( -- )
 \ 8 NOPs to 32, EI to 36: the line was active until 31 only. NOPs to 60, PC 800F.
 FRESH 0 IFF1 ! $FB $8008 POKE 0 32 INT-SET 60 RUN
 CYCLES @ 60 S" missed cycles" CHECK R.PC @ $800F S" missed PC" CHECK R.SP @ $9000 S" missed SP" CHECK
 INT-FROM @ NEVER S" missed line" CHECK IFF1 @ 1 S" missed IFF1" CHECK
 \ DI before the line: nothing happens
 FRESH $F3 $8000 POKE 4 32 INT-SET 40 RUN R.PC @ $800A S" DI PC" CHECK R.SP @ $9000 S" DI SP" CHECK ;
: TEST-IM2 ( -- )
 \ At once at 0: 7, the pushes 6 and the vector at I*256+bus byte 6: 19
 FRESH 2 R.IM ! $80 R.I ! $FE BUS-BYTE ! $34 $80FE POKE $12 $80FF POKE 0 32 INT-SET 1 RUN
 CYCLES @ 19 S" IM2 cycles" CHECK R.PC @ $1234 S" IM2 PC" CHECK $8FFE PEEK16 $8000 S" IM2 return" CHECK
 R.WZ @ $1234 S" IM2 WZ" CHECK
 \ IM 0 runs the byte on the bus; RST 28 is EF
 FRESH 0 R.IM ! $EF BUS-BYTE ! 0 32 INT-SET 1 RUN R.PC @ $28 S" IM0 PC" CHECK CYCLES @ 13 S" IM0 cycles" CHECK
 \ Other bytes are not run: the run stops with -4590
 FRESH 0 R.IM ! 0 BUS-BYTE ! 0 32 INT-SET 1 ['] RUN CATCH NIP -4590 S" IM0 not RST" CHECK ;
: TEST-HALT ( -- )
 \ HALT to 4, then 24 empty fetches to 100, where the line comes: 113. NOPs from 38 to 201.
 \ R: HALT 1, 24, the interrupt 1, 22 NOPs = 48. The return address is the byte after HALT.
 FRESH $76 $8000 POKE 100 132 INT-SET 200 RUN
 CYCLES @ 201 S" HALT cycles" CHECK R.PC @ $4E S" HALT PC" CHECK $8FFE PEEK16 $8001 S" HALT return" CHECK
 R-REG 48 S" HALT R" CHECK HALTED @ 0 S" HALT left" CHECK
 \ Without interrupts the CPU stays: PC after HALT, the run ends at the first 4 T-states at or after 99
 FRESH 0 IFF1 ! $76 $8000 POKE 99 RUN
 CYCLES @ 100 S" halted cycles" CHECK R.PC @ $8001 S" halted PC" CHECK HALTED @ 1 S" halted" CHECK R-REG 25 S" halted R" CHECK
 \ A second run goes on waiting
 120 RUN CYCLES @ 120 S" halted again" CHECK HALTED @ 1 S" still halted" CHECK ;
: TEST-NMI ( -- )
 \ The edge at 6: NOPs to 4 and 8, the NMI to 19 (a fetch 4, 1, 2 writes); IFF2 stays. RETN at 66 to 33.
 FRESH 6 NMI-SET $ED $66 POKE $45 $67 POKE 25 RUN
 CYCLES @ 33 S" NMI cycles" CHECK R.PC @ $8002 S" NMI back" CHECK IFF1 @ 1 S" RETN IFF1" CHECK
 FRESH 6 NMI-SET 20 RUN R.PC @ $67 S" NMI PC" CHECK IFF1 @ 0 S" NMI IFF1" CHECK IFF2 @ 1 S" NMI IFF2" CHECK
 NMI-AT @ NEVER S" NMI once" CHECK ;
: TEST-LD-A-I ( -- )
 \ The interrupt just after LD A,I (0 to 9) sees P/V 0; without one it is IFF2. A run to 9 would end before it.
 FRESH $ED $8000 POKE $57 $8001 POKE 5 32 INT-SET 10 RUN R.F @ 4 AND 0 S" LD A,I then INT" CHECK R.PC @ $38 S" LD A,I INT PC" CHECK
 FRESH $ED $8000 POKE $57 $8001 POKE 9 RUN R.F @ 4 AND 4 S" LD A,I P/V" CHECK ;
: WAIT-2 ( address -- ) DROP 2 CYCLES +! ;
: TEST-CONTEND ( -- )
 \ Page 80 gives 2 more T-states at each cycle there. NOP: 2+4. LD A,(HL) with HL in page 81: 2+4+3.
 \ INC BC with I 80: the 2 cycles after the fetch have IR on the bus, 2+4 and 2*(2+1).
 FRESH ['] WAIT-2 CONTEND-XT ! 1 CONTEND-PAGES $80 + C! $7E $8001 POKE $03 $8002 POKE $8100 R.HL ! $80 R.I ! 0 IFF1 !
 1 RUN CYCLES @ 6 S" contended NOP" CHECK 7 RUN CYCLES @ 15 S" contended fetch, free read" CHECK
 16 RUN CYCLES @ 27 S" contended INC BC" CHECK
 \ A halted CPU in a contended page waits there too: HALT 2+4, then 4 fetches of 6 to 30
 FRESH ['] WAIT-2 CONTEND-XT ! 1 CONTEND-PAGES $80 + C! $76 $8000 POKE 0 IFF1 ! 25 RUN CYCLES @ 30 S" contended HALT" CHECK
 \ The NMI fetches at PC first: the NOP to 6 (the edge), then 2+4 at 8001, 1 at IR (page 0), the writes 6: 19
 FRESH ['] WAIT-2 CONTEND-XT ! 1 CONTEND-PAGES $80 + C! 0 IFF1 ! 6 NMI-SET 13 RUN
 CYCLES @ 19 S" contended NMI" CHECK R.PC @ $66 S" contended NMI PC" CHECK $8FFE PEEK16 $8001 S" contended NMI return" CHECK ;
: TEST-RUN ( -- )
 \ A run ends after the instruction that reaches the limit; LD BC,nn takes 10
 FRESH $01 $8000 POKE 5 RUN CYCLES @ 10 S" run end" CHECK 10 RUN CYCLES @ 10 S" no more" CHECK
 \ DD in front of an instruction without HL: 4 more T-states, R 2
 FRESH $DD $8000 POKE $01 $8001 POKE $34 $8002 POKE $12 $8003 POKE 1 RUN
 CYCLES @ 14 S" DD LD BC" CHECK R.BC @ $1234 S" DD LD BC value" CHECK R-REG 2 S" DD R" CHECK ;

: TEST-ALL ( -- ) TEST-IM1 TEST-EI TEST-MISSED TEST-IM2 TEST-HALT TEST-NMI TEST-LD-A-I TEST-CONTEND TEST-RUN
 DEPTH 0 S" data stack" CHECK CHECKS @ . ." checks, " FAILURES @ . ." failures" CR ;
TEST-ALL FAILURES @ [IF] -4599 THROW [THEN] BYE
