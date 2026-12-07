\ Run from repository root. FX flash, saves, window, keys and pacing with a scripted host;
\ no real window or sound device is opened. Needs the fixtures of run.fs. See there.
INCLUDE emu/arduboy/tests/common.fs
INCLUDE emu/arduboy/tests/test-lazy-sync.fs
INCLUDE emu/arduboy/tests/test-access-cost.fs
\ common.fs and some suites cut off the pins and the sound; a host needs them.
AB@IRQ-CONNECT AB@GPIO-INSTALL AB-RESET
INCLUDE emu/arduboy/tests/test-fx.fs
INCLUDE emu/arduboy/tests/test-save.fs
INCLUDE emu/arduboy/tests/test-fxload.fs
INCLUDE emu/arduboy/tests/test-fxsave.fs
INCLUDE emu/arduboy/tests/test-archive.fs
INCLUDE emu/arduboy/tests/test-host.fs
INCLUDE emu/arduboy/tests/finish.fs
