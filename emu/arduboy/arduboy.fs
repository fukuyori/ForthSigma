\ Arduboy emulator. Run from the repository root: sigma emu/arduboy/arduboy.fs game.hex (or game.arduboy, game.zip)
\ Without arguments, or with -e first, it only loads the words of ARDUBOY.
BASE @ GET-CURRENT GET-ORDER
INCLUDE emu/arduboy/preflight.fs
FORTH DEFINITIONS DECIMAL
VOCABULARY ARDUBOY
ALSO ARDUBOY DEFINITIONS
VARIABLE AB@MAIN-LOAD-CURRENT VARIABLE AB@MAIN-LOAD-BASE
CREATE AB@MAIN-LOAD-ORDER 256 CELLS ALLOT VARIABLE AB@MAIN-LOAD-N
DUP AB@MAIN-LOAD-N !
: AB@MAIN-STORE-ORDER 0 ?DO AB@MAIN-LOAD-ORDER I CELLS + ! LOOP ;
AB@MAIN-STORE-ORDER AB@MAIN-LOAD-CURRENT ! AB@MAIN-LOAD-BASE !
VARIABLE AB@MAIN-LOAD-DONE
: AB@MAIN-RESTORE
 AB@MAIN-LOAD-N @ 0 ?DO AB@MAIN-LOAD-ORDER AB@MAIN-LOAD-N @ 1- I - CELLS + @ LOOP
 AB@MAIN-LOAD-N @ SET-ORDER AB@MAIN-LOAD-CURRENT @ SET-CURRENT AB@MAIN-LOAD-BASE @ BASE ! ;
: AB@MAIN-READ BEGIN REFILL WHILE SOURCE EVALUATE AB@MAIN-LOAD-DONE @ IF EXIT THEN REPEAT ;
: AB@MAIN-LOAD ['] AB@MAIN-READ CATCH AB@MAIN-RESTORE THROW ;
AB@MAIN-LOAD
INCLUDE emu/arduboy/state.fs
INCLUDE emu/arduboy/bus.fs
INCLUDE emu/arduboy/cpu.fs
INCLUDE emu/arduboy/loader.fs
INCLUDE emu/arduboy/peripherals/timers.fs
INCLUDE emu/arduboy/peripherals/pll-adc.fs
INCLUDE emu/arduboy/peripherals/spi.fs
INCLUDE emu/arduboy/peripherals/eeprom.fs
INCLUDE emu/arduboy/peripherals/irq.fs
INCLUDE emu/arduboy/fast.fs
INCLUDE emu/arduboy/ssd1306.fs
INCLUDE emu/arduboy/sound.fs
INCLUDE emu/arduboy/peripherals/fx.fs
INCLUDE emu/arduboy/peripherals/gpio.fs
' AB@GPIO-OUTPUT AB@IRQ-DEFER-OUTPUT-XT !
INCLUDE emu/arduboy/peripherals/usb.fs
INCLUDE emu/arduboy/snapshot.fs
INCLUDE emu/arduboy/save.fs
INCLUDE emu/arduboy/archive.fs
INCLUDE emu/arduboy/fxload.fs
INCLUDE emu/arduboy/fxsave.fs
\ Predicate ( -- flag ), true means stop before STEP. IRQ/wake is not an
\ instruction. No-event sleep returns the count already executed.
: AB@MAIN-RUN-INSTRUCTIONS { limit | count sleeping -- actual }
 limit 0< IF -4300 THROW THEN 0 TO count
 BEGIN count limit < WHILE
 AB@STATE-SLEEP @ TO sleeping AB@CPU-STEP DUP 0= IF DROP count EXIT THEN DROP
 sleeping 0= IF count 1+ TO count THEN REPEAT count ;
: AB@MAIN-UNTIL { budget predicate | count sleeping -- count }
 budget 0< IF -4300 THROW THEN 0 TO count
 BEGIN count budget < WHILE AB@BUS-SYNC predicate EXECUTE IF count EXIT THEN
 AB@STATE-SLEEP @ TO sleeping AB@CPU-STEP DUP 0= IF DROP count EXIT THEN DROP
 sleeping 0= IF count 1+ TO count THEN REPEAT count ;
: AB-RUN-INSTRUCTIONS AB@MAIN-RUN-INSTRUCTIONS AB@BUS-SYNC ;
: AB-RUN-UNTIL AB@MAIN-UNTIL AB@BUS-SYNC ;
: AB-SEED! DUP 0<= OVER 4294967295 > OR IF -4300 THROW THEN DUP AB@STATE-SEED ! AB@ADC-RANDOM ! ;
: AB-BUTTONS! DUP 0< OVER 63 > OR IF -4300 THROW THEN AB@BUS-SYNC AB@GPIO-BUTTONS! AB-CYCLES@ AB@GPIO-UPDATE ;
INCLUDE emu/arduboy/audio.fs
INCLUDE emu/arduboy/host.fs
INCLUDE emu/arduboy/play.fs
ALSO ARDUBOY TRUE AB@MAIN-LOAD-DONE ! PREVIOUS
ALSO ARDUBOY ' AB@PLAY-START PREVIOUS EXECUTE
