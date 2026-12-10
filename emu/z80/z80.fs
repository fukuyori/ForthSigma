\ Z80 (NMOS). Run from the repository root.
\ INCLUDE emu/z80/z80.fs loads the words into the vocabulary Z80.
BASE @ DECIMAL
VOCABULARY Z80
ALSO Z80 DEFINITIONS
INCLUDE emu/6502/bus.fs
INCLUDE emu/z80/cpu.fs
PREVIOUS DEFINITIONS
BASE !
