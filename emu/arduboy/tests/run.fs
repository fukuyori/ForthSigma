\ Run from repository root. CPU, loader, timers and SPI. No graphics/audio initialization.
\ run.fs, run-devices.fs and run-host.fs together are the test suite: in one program they exceed
\ the 65535 operations of compiled code that Sigma can hold.
INCLUDE emu/arduboy/tests/common.fs
INCLUDE emu/arduboy/tests/test-trace.fs
INCLUDE emu/arduboy/tests/test-cpu.fs
INCLUDE emu/arduboy/tests/test-flag-equivalence.fs
INCLUDE emu/arduboy/tests/test-loader.fs
INCLUDE emu/arduboy/tests/test-peripherals.fs
INCLUDE emu/arduboy/tests/test-timer-oracle.fs
INCLUDE emu/arduboy/tests/finish.fs
