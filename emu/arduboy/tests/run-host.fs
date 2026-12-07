\ Run from repository root. Saves, window, keys and pacing with a scripted host;
\ no real window or sound device is opened. Needs the fixtures of run.fs.
INCLUDE emu/arduboy/tests/common.fs
\ common.fs cuts off the pins and the sound; a host needs them.
AB@GPIO-INSTALL AB-RESET
INCLUDE emu/arduboy/tests/test-save.fs
INCLUDE emu/arduboy/tests/test-host.fs
INCLUDE emu/arduboy/tests/finish.fs
