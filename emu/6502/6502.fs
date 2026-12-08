\ NMOS 6502 without decimal mode (the CPU of the NES). Run from the repository root.
\ INCLUDE emu/6502/6502.fs loads the words into the vocabulary M6502.
BASE @ DECIMAL
VOCABULARY M6502
ALSO M6502 DEFINITIONS
INCLUDE emu/6502/bus.fs
INCLUDE emu/6502/cpu.fs
PREVIOUS DEFINITIONS
BASE !
