\ Run from repository root. No graphics/audio initialization.
\ The machine. Its last suites, the FX flash, saves and the window are in run-host.fs: together they exceed
\ the 65535 operations of compiled code that Sigma can hold.
INCLUDE emu/arduboy/tests/common.fs
INCLUDE emu/arduboy/tests/test-trace.fs
INCLUDE emu/arduboy/tests/test-cpu.fs
INCLUDE emu/arduboy/tests/test-flag-equivalence.fs
INCLUDE emu/arduboy/tests/test-loader.fs
INCLUDE emu/arduboy/tests/test-peripherals.fs
INCLUDE emu/arduboy/tests/test-timer-oracle.fs
INCLUDE emu/arduboy/tests/test-timer-deadlines.fs
INCLUDE emu/arduboy/tests/test-devices.fs
INCLUDE emu/arduboy/tests/test-snapshot.fs
INCLUDE emu/arduboy/tests/test-usb.fs
INCLUDE emu/arduboy/tests/finish.fs
