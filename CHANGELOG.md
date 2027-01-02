# Changelog

## [0.16.1] - 2027-01-02

### Added

- EXTENSION: `INLINE-OFF ( -- )` and `INLINE-ON ( -- )`. After `INLINE-OFF`, the calls in new definitions are compiled as calls, so the code area fills more slowly; `INLINE-ON` ends it. Save dictionary images again, as there are new words.

### Changed

- `0<>` `0>` `<=` `>=` `U<` `MIN` `MAX` `ABS` `?DUP` `-ROT` in a definition are compiled as several operations of the fast loop instead of a call of the built-in word. Loops with them take 40 to 60% of the time (`U<` about 90%); the ZX Spectrum emulator takes 2 to 10% less on three machines. `SEE`, the debugger and the backtrace show the word itself. Build with `-Dexpand-builtins=false` to leave it out.
- With that, a definition uses more of the code area (0.2 to 3.2% in six programs). `MIN` and `MAX` need two free places on the data stack, and `U<` `0>` `ABS` `?DUP` one (`?DUP` of 0 needed none before); without them they give STACK OVER FLOW. After STACK UNDER FLOW in one of these words, the stack shown with the error can have one item more.

## [0.16.0] - 2027-01-01

### Added

- AUDIO: `S-STEPS ( flag -- )` has the envelope of MML's `S` go through the levels of `VOLUME-STEPS`, each for the same time. Save dictionary images again, as there is a new word.
- EXTENSION: `THREAD-CPU-NS ( -- ns )` gives the CPU time used by the calling thread alone, in nanoseconds; `CPUTIME` counts all threads of the process (Issue #13).
- The Debian packages put Sigma in the desktop's list of applications, with its icon: "FORTH Sigma" and "FORTH Sigma 2012", which open in a terminal (Issue #16).

### Changed

- EXTENSION: tasks can be used with a large memory and a large dictionary. `TASK-SUBMIT` always returned -305 from `-m 34M` on, because the worker had the memory size of the main program; it now gets 16 or 24 MiB when the main program's size does not fit. A snapshot can be 16 MiB instead of 4 MiB. The budget of 128 MiB for all tasks is as before (Issue #17).

### Fixed

- On Windows, an empty entry in the `PATH` (`;;`, or a `;` at its start) made a program that uses Tk run a `wish.exe` lying in the current directory. Empty entries are now left out of the search.
- After `MOVE`, `CMOVE`, or `CMOVE>` had copied a string variable or another typed address to a local variable, `SAVE`, `SAVESYS`, and `LOAD-DICTIONARY` failed with `INVALID MEMORY ADDRESS !` for the rest of the session.
- On Windows, a `TASK-WAIT-MANY` for terminal input that came before any other use of the keyboard did not wake for a key: it returned only at its time limit, or never without one.
- On Linux before 5.9, which has no `close_range`, `PROC-START` and the other words that start a program did not come to an end when the hard limit of open files was very large (about 2^30). Only the descriptors that are open are now closed.
- On Windows, `MKDIR-PARENTS` always failed with -525 for a path that starts with a drive and a slash, such as `C:/a/b`, because it tried to create `C:` itself. The drive is now left out (Issue #18). It also failed for a path on a shared folder, such as `//server/share/a/b`, where the server and the share are now left out.
- AUDIO, `msx-sound.fs`: the envelope of `SOUND` (registers 11 to 13) fell too fast and was silent after about four fifths of its time. Each of the AY's 16 levels now has the same time, as on the PSG, and a shape that rises starts at 0 also when it is written while the voice sounds.
- On macOS, a program that opened a window of its own showed the system's general icon for a command in the Dock. It now shows Sigma's icon, also when `SAVESYS` made the program (Issue #16).
- On Linux, Sigma's own window gave the window manager no icon. It now has Sigma's icon, in 16, 32, 48, and 256 pixels, also when `SAVESYS` made the program. GNOME does not use the window's icon; there the Dock shows Sigma's when the Debian package is installed (Issue #16).
- AUDIO: with `MSX-SOUND` and `ST-SOUND`, the envelope of MML's `S` and `M` fell too fast and rose too late. It now goes through the chip's levels, each for the same time (`S-STEPS`); the standard sound and the other chips are as before.
- GRAPHICS, Tk window on Windows: a window that opened in fullscreen showed its first image as large as `WINDOW-SIZE` (or the image itself) until the next `SHOW`. It now fills the screen from the start.

## [0.15.10] - 2026-12-27

### Added

- GRAPHICS: `WINDOW-TITLE ( addr u -- )` sets the text of the window's title bar, UTF-8 of at most 255 bytes, for the open window and those opened later; an empty text gives back "FORTH/Sigma graphics". It holds for Sigma's own window on Windows, macOS, and Linux under X, and for the Tk window. The dictionary has new built-in words, so dictionary images saved before need to be made again.

### Fixed

- macOS: a `SHOW` right after the user closed the window could leave no window open, because the image went to the window that was ending.

## [0.15.9] - 2026-12-27

### Added

- GRAPHICS, capture of the mouse (Issue #15): `MOUSE-CAPTURE ( flag -- )` has Sigma's own window take the mouse, with the cursor hidden and kept in the window, and `MOUSE-CAPTURE?` tells whether it has it. `MOUSE-DELTA ( -- dx dy )` gives how far the mouse moved since it was read last, in pixels of the image, without stopping at the window's edges; `MOUSE-EVENT-DELTA` gives how far it moved before the event `MOUSE-EVENT` gave last, so moves and clicks keep their order. The window lets the mouse go when it loses the focus, is minimized or closed, or the program ends with an error. It works in Sigma's own window on Windows, macOS, and Linux (X and XWayland); in the terminal and in the Tk window `MOUSE-CAPTURE?` stays false. The added built-in words change the dictionary ABI; recreate older saved images.

### Fixed

- macOS, Intel Macs: the window received points and sizes from AppKit in the way meant for larger values, which could end the window's process when the mouse was used or the window opened. The released packages are for Apple silicon and are not affected.

## [0.15.8] - 2026-12-26

### Fixed

- Windows: Alt pressed with a character key in the window (Alt+6, for one) no longer beeps (Issue #14). Windows took the key for a menu, which the window does not have. The window now keeps such keys, and Alt pressed alone, from the menu handling; `KEY-EVENT` and `SCAN-HELD?` tell them as before. Alt+Space still opens the window's own menu, and Alt+F4 and Alt+Enter work as before.

## [0.15.7] - 2026-12-22

### Added

- AUDIO, sound chip words (Issue #12): fifteen `SND-CHIP-*` words compute a YM2203 or a YM2608 with the ymfm library (BSD-3-Clause, linked statically; the executable stays a single file). The build option `-Dymfm` is on by default wherever audio is included; `-Dymfm=false` leaves out the words and the library. Time is the absolute tick of the chip's input clock. A chip makes its internal samples from tick 0, right after creation and `SND-CHIP-RESET`, each 12 ticks for the YM2203 and each 24 ticks for the YM2608, so the FM engine is clocked at tick 0 and at even intervals with each prescaler, and Timer B's first expiry follows from it. `SND-CHIP-WRITE`, `SND-CHIP-READ` and `SND-CHIP-INPUT` act at a tick, `SND-CHIP-RUN` applies a batch of timed operations and returns PCM, and a run split into parts gives the same PCM and state as one run. `SND-CHIP-STATE`, `SND-CHIP-TIME` and `SND-CHIP-DEADLINE` read the status, the IRQ line, the time and the next timer expiry. `SND-CHIP-PARTS32` gives the FM and SSG parts before mixing. `SND-CHIP-ROM` loads the YM2608 rhythm ROM, which is not included; the rhythm section is silent until one is loaded. Chips live until `SND-CHIP-DESTROY` or exit, and are not saved in images. See "Sound chips" in `docs/manual/GRAPHICS_AND_SOUND.md`.
- Examples: `examples/ym2203.fs` and `examples/ym2608.fs` play the two chips through a PCM stream.

### Fixed

- Windows audio output (Issue #12): blocks of silence, 5 ms or a multiple long, were put into the sound, mostly in the first 0.3 second after the first audio word and sometimes each 50 ms for as long as the sound went on, though the PCM was accepted whole and `SND-PCM-UNDERRUNS` stayed 0. waveOut was given 40 ms of sound ahead (eight 5 ms buffers, since 0.13.0), which is too little for it. It is given 80 ms again (eight 10 ms buffers), and starts playing when all eight are queued. The sound comes out 40 ms later than before.
- Audio output on Windows, on macOS, and on Linux with PulseAudio or ALSA: the end of the sound was cut when the program ended right after it, because the device was closed with sound still queued: by up to 80 ms on Windows (40 ms before the change above), by about 60 ms on macOS, by about 31 ms with ALSA, and by about 11 ms with PulseAudio. At exit the audio thread now waits until the device has played what it was given (0.4 second at most on Windows, 0.3 second on macOS); a program that used audio ends about 0.16 second later on Windows, 0.14 second on macOS, 0.05 second with ALSA, and 0.03 second with PulseAudio. On Linux with ALSA and with the commands `pacat`, `pw-play` and `aplay` (the static Linux builds), music that played up to the moment the program ended also lost its last 10 ms, because the audio thread gave up the block it was writing when the stop came; the block is now written whole. A command that does not end by itself after its input is closed is given 0.5 second, not 0.1, before it is stopped.
- Windows audio output (Issue #12): about once in ten starts of the device, 8 ms after the sound began, a gap of 0.2 to 2 ms was put into it, and the sound after it came that much later. The device now starts with 20 ms of silence, where the gap falls unheard: none in 38 recorded starts, 5 in 50 before. The first sound after the device starts comes 20 ms later; nothing changes after that.
- Linux audio output through `pw-play` (the static builds, where `pacat` is not installed; Issue #12): every sound lost its first 21 ms (1024 frames), also PCM streams. `pw-play` of PipeWire 1.6.2 leaves out the first frames that come after its input ran empty, and Sigma wrote nothing for the 0.1 second in which it sees whether the command stays alive. It now writes silence in that time. Sound through `pw-play` comes about 60 ms later than before.

## [0.15.6] - 2026-12-21

### Fixed

- Windows: F10 reaches `INKEY` and `KEY-HELD?` in the window, as `K-F10`, also with Shift or Ctrl. Windows sends F10 as a system key, which the window did not queue, and after it the window waited for a menu key, so the next key (F11, for one) did not arrive either. Alt+F10 is left to Windows as before.

## [0.15.5] - 2026-12-19

### Added

- EXTENSION: `STDOUT-BINARY` drains stdout before selecting binary/text output; `DIAGNOSTICS-TO-STDERR` directs interpreter diagnostics to stderr without changing program output.

- GitHub Actions: the Release workflow makes the Debian packages with `scripts/build-deb.sh`, for amd64 and arm64, and a version tag publishes the two amd64 packages and their SHA256 files with the Linux x86_64 ZIPs. The arm64 packages remain run artifacts.

### Changed

- `scripts/build-zip.sh` and `scripts/sign-and-notarize-macos.sh` no longer compile: they package the executables `scripts/build-release.sh` builds into `dist/build`, so each is compiled once. They stop when a build is missing, is for another target, or is older than the sources. `build-release.sh` has `--platform`. The macOS ZIP and `dist/release` are now built for macOS 11.0 or later, as the package and the CI build are.
- macOS package: for arm64 only by default (`sigma-<version>-macos-arm64.pkg`). `--arch universal` still makes the universal one, after `build-release.sh --platform macos-x86_64`.

## [0.15.4] - 2026-12-19

### Added

- `scripts/build-deb.sh` makes Debian packages on Linux, for amd64 and arm64: `sigma_<version>_<arch>.deb` (the full version, with the executable and `include` in `/usr/lib/sigma`, `/usr/bin/sigma` as a symbolic link to it, and the documents and examples in `/usr/share/doc/sigma`) and `sigma-forth2012_<version>_<arch>.deb` (the Forth 2012 profile, `/usr/bin/sigma-forth2012`). It checks that the packaged command runs, gives the version of `VERSION`, and loads a library from another directory.
- Tasks: a worker entry and the words it calls can use local variables that hold a cell, a double, a float or a character, and the counted loops (`DO`, `?DO`, `+DO` and its family, `FOR`, `MEM+DO`, `MEM-DO`, with `LOOP`, `+LOOP`, `-LOOP`, `NEXT`, `I`, `J`, `K`, `I'`, `DELTA-I`, `LEAVE`, `?LEAVE`, `UNLOOP`, `DONE`). `TASK-SUBMIT` gave TASK-E-DENIED (-304) for them. Locals that give their address or hold an execution token, `EXECUTE`, `CATCH`, `THROW`, `VALUE`, `DEFER` and `DOES>` words stay forbidden. An example is in the extension guide.
- Tasks: `TASK-DENIED ( addr capacity -- needed ior )` copies the reason of the most recent submission that `TASK-SUBMIT` refused with TASK-E-DENIED: the definition, the word or operation that is forbidden in it, its position in the compiled code, and the entry it was reached from (`HELPER: EXECUTE at 1 (reached from BAD-ENTRY)`).

### Fixed

- macOS package: the full version holds the libraries (`include/*.fs`) and the emulators (`include/emu`), as the full ZIPs and the Windows installer do. It held neither, and `FPATH` named `/usr/local/bin/include`, which the package did not make, so `REQUIRE msx-sound.fs` and `sigma emu/nes/play.fs` gave `NO SUCH FILE OR DIRECTORY`. The executable and `include` are now in `/usr/local/lib/sigma`, and `/usr/local/bin/sigma` is a symbolic link to the executable; `scripts/sign-and-notarize-macos.sh` checks that the packaged command loads a library from another directory.

## [0.15.3] - 2026-12-14

### Fixed

- macOS package: gamepads work again. The hardened runtime refused the SDL3 of Homebrew or MacPorts, which another team signed, so `GAMEPAD-POLL` gave -1; `scripts/sign-and-notarize-macos.sh` now signs the full version with the entitlement `com.apple.security.cs.disable-library-validation`, and checks that the signed binary loads SDL3 when the Mac has it.
- Windows: a SAVESYS executable signed with Authenticode runs its saved image and its APP-ENTRY, and can SAVESYS again. SAVESYS writes an unsigned executable: it leaves out the certificate of a signed source and clears the certificate entry and the checksum, so the new file can be signed. An executable saved from a signed Sigma by 0.15.2 or earlier is saved again once before it is signed (see the user manual, Saved application autostart).

## [0.15.2] - 2026-12-12

### Fixed

- macOS gamepads: select the HID USB configuration of device 0583:a021, disable SDL's MFi path, and find SDL3 in standard Homebrew and MacPorts locations.

## [0.15.1] - 2026-12-11

### Added

- A ZX Spectrum 48K and 128K emulator written in Forth (`emu/zx`, with the Z80 CPU in `emu/z80`): snapshots (`.sna`, `.z80`) and tapes (`.tap`, `.tzx`), or a `.zip` that holds them (a name after it chooses one when there are several), with a window, keys, a Kempston joystick on a gamepad (or, with `--sinclair`, the arrows and the gamepad as Sinclair joystick 1), the beeper and, on the 128K, the AY sound chip. A snapshot runs on its own machine; a tape runs on the 48K, or with `--128` on the 128K. A tape gets LOAD "" typed for it (on the 128K, Tape Loader chosen in the menu) and loads at once. The ROMs are included, with the permission of Amstrad. The CPU passes Patrik Rak's z80test, on the 48K and on the 128K, and the wait states and the floating bus of the 48K pass the timing tests of Richard Butler. The full ZIPs and the full Windows installer hold it in `include/emu`: `sigma emu/zx/play.fs game.tap`. Patrik Rak's z80test (MIT License) is included in `emu/zx/examples/z80test` to try it; no games are included; its manual is in `docs/emu/zx` on GitHub.

### Changed

- `include/zx-spectrum-audio.fs`: the AY takes the steps between two samples at once, so short periods (as all registers at 0) no longer cost much time; the samples are the same.

### Fixed

- NES emulator: timing details found with the public test ROMs of blargg and others. The sound unit at power-on and on the reset button is as on a real NES: the frame interrupt is on at power-on, so a program that never switches it off stops, as on a real NES. Halt flags and length loads in a cycle that clocks the length counters, the dot at which MMC3 sees pattern addresses, the dot skipped in odd frames, and the cycles a DMC fetch costs next to and inside a sprite DMA. Its manual gives the results of the test ROM collection nes-test-roms.

## [0.15.0] - 2026-12-09

### Added

- An NES (Famicom) emulator written in Forth (`emu/nes`, with the 6502 CPU in `emu/6502`): NTSC games from `.nes` files or a `.zip` that holds one, with a window, keys, gamepads, sound, and saves for games with a battery. Cartridges of mappers 0 to 4 (NROM, MMC1, UxROM, CNROM, MMC3). The CPU has the official and the unofficial opcodes, except the 12 that stop it. The full ZIPs and the full Windows installer hold it in `include/emu`: `sigma emu/nes/play.fs game.nes`. No games are included; its manual is in `docs/emu/nes` on GitHub.

### Changed

- The Windows ZIP and installer of the full version hold `SDL3.dll` (SDL 3.4.20) and its license, so that gamepads work without installing it.

## [0.14.0] - 2026-12-08

This release also holds the changes of 0.13.1, which was not released by itself.

### Added

- An Arduboy emulator written in Forth (`emu/arduboy`): Arduboy and Arduboy FX games from `.hex`, `.arduboy`, and `.zip` files, with a window, keys, sound, and saves. `emu/arduboy/build-app.fs` makes a stand-alone player. Often executed instruction sequences are turned into Forth words while a game runs. Many games still run slower than on the device; see its README for speeds and limits.
- A CHIP-8 interpreter (`emu/chip8`) and a LOGO with turtle graphics (`emu/logo`), written in Forth.
- The full ZIPs and the full Windows installer hold these three programs in `include/emu`, so `sigma emu/arduboy/arduboy.fs game.hex` works from any directory. No games are included. Their manuals are in `docs/emu` on GitHub.
- Words in EXTENSION that read and make ZIP files: `ZIP-OPEN`, `ZIP-COUNT`, `ZIP-NAME`, `ZIP-SIZE`, `ZIP-FIND`, `ZIP-READ`, `ZIP-CREATE`, `ZIP-ADD`, and `ZIP-CLOSE`, with the errors `ZIP-E-FORMAT`, `ZIP-E-UNSUPPORTED`, `ZIP-E-DATA`, `ZIP-E-LIMIT`, and `ZIP-E-NAME` (-320 to -324). ZIP64 and encryption are not supported. Builds without files leave the nine words out.
- `CRC32`, `INFLATE`, and `DEFLATE` in EXTENSION, for data in memory. The added built-in words change the dictionary ABI; recreate older saved images.

### Changed

- README.md is the only manual in the packages: the Windows installers and the macOS packages no longer hold USER_MANUAL.md, which is read on GitHub like the other manuals.
- Programs run in the fast operation loop by default (`-Dfast-loop` now defaults to on); `--no-fast-loop` runs the existing loop.
- Reading and writing variables, `VALUE`s, and local variables, `CASE`, float and character locals, and calls take fewer operations or less time each. The 18 small kernels of `scripts/benchmark-runtime.py` run 2.1 times (Windows) and 1.8 times (Linux under WSL2) as fast as with 0.13.0 on average on a Ryzen 7 7700, and 1.7 times on a Core i7-8700K (Linux). `EXECUTE` is slower on Linux, by 23% and 27%.

### Development

- A prototype that compiles words to machine code on x86_64 Windows and Linux (`-Dnative-code`, off by default). Released executables do not contain it; they accept its options `--no-native-code` and `--native-code-proof-report`, which then change nothing. Work on it has stopped.

## [0.13.1] - 2026-11-28

### Security

- On Windows, the wish for the Tk window is looked up in the directories of the `PATH` only (then Git for Windows's). It was also taken from the current directory, before the `PATH`, so a `wish.exe` lying in the directory Sigma was started in was run when a program used Tk. When no wish is found, none is started.
- The release workflow names its actions by commit, not by a tag that can be moved.

## [0.13.0] - 2026-11-28

### Added

- An icon: `sigma.exe` on Windows carries it, so it shows in Explorer and on the taskbar, and Sigma's own window shows it in its title bar. The pictures are in `assets/icon/` (16 by 16 pixels, enlarged without smoothing).
- Tk state queries for `WINDOW-OPEN?`, `WINDOW-FOCUSED?`, `WINDOW-MINIMIZED?`, and `WINDOW-CLOSES`, without starting wish. Received Tk close counts survive TCL-STOP and restart; Linux X11 checks WM_STATE when XWayland leaves Tk's cache stale. An added internal builtin changes the dictionary-image ABI; recreate older saved images.

- On Linux under X, `WINDOW-PIXELS` and `WINDOW-IMAGE-RECT` also tell the size and image rectangle of the Tk window.
- `GFX-RGB ( addr w h stride x y key -- )` draws colors from memory on the image drawn on, four bytes a pixel as `L!` stores `$RRGGBB`, with rows `stride` bytes apart (0 for w × 4), a color left out, and what falls outside left out: for pictures with more than 256 colors in a row, which `GFX-INDEXED` cannot draw at once.
- `DISPLAYS ( -- n )` takes the displays of the machine, and `DISPLAY-RECT`, `DISPLAY-WORK`, `DISPLAY-SCALE`, `DISPLAY-HZ`, `DISPLAY-PRIMARY`, and `WINDOW-DISPLAY` tell of them: place and size in physical pixels (negative left of or above the primary display), the work area, the scale and the refresh rate as fractions (a denominator of 0 when not known), the primary display, and the display Sigma's window is on. Windows tells them, and Linux under X (below); on macOS `DISPLAYS` is 0 for now.
- `WINDOW-PIXELS ( -- w h )` gives the size the host's own window has now, in physical pixels (after the user resized it, in fullscreen, or on a display of another scale), and `WINDOW-CHANGES ( -- n )` a count that goes up when that size, the window's scale, its display, or the displays change, so that a program reads the state again only then. Windows's own window tells them, and Linux's under X (below).
- `DISPLAYS` and the `DISPLAY-` words tell of the displays on Linux too, where the X server has RandR 1.5: places, sizes, refresh rates, and the primary one; the scale is not told there.
- `WINDOW-PIXELS`, `WINDOW-CHANGES`, `WINDOW-DISPLAY`, `WINDOW-OPEN?`, `WINDOW-FOCUSED?`, `WINDOW-MINIMIZED?`, `WINDOW-CLOSES`, and `WINDOW-IMAGE-RECT` tell of Sigma's own window on Linux under X too, and `WINDOW-FIT` and `WINDOW-SMOOTH` lay out and draw the image there as on Windows.
- `WINDOW-OPEN?`, `WINDOW-FOCUSED?`, and `WINDOW-MINIMIZED?` tell whether the host's own window is there, has the keyboard, and is minimized, and `WINDOW-CLOSES` counts the times the user closed it, so that a program can pause, leave out its drawing, or end; closing the window works as before. Windows's own window tells them, and Linux's under X (below).
- `WINDOW-KEEP-OPEN ( flag -- )` lets the program decide whether its window closes: the user's closing is counted by `WINDOW-CLOSES` and the window stays, and `WINDOW-CLOSE ( -- )` closes it. When the user asks again and the program has not read `WINDOW-CLOSES` since, the window closes, so a program that does not look cannot hold it open. Windows's own window does it, and Linux's under X.
- `WINDOW-FIT ( n -- )` lays the image out in the host's own window by its proportions (0, as before), by whole-number factors so that every pixel is as large as every other (1), or over the whole window (2), and `WINDOW-IMAGE-RECT ( -- x y w h )` gives the rectangle in which it is shown. Windows's own window does it, and Linux's under X; `WINDOW-IMAGE-RECT` tells of the Tk window too, which lays the image out by whole factors. `FIT-ASPECT`, `FIT-INTEGER`, and `FIT-STRETCH` name the numbers of `WINDOW-FIT`, and `MODE-COPY`, `MODE-XOR`, `MODE-ADD`, `MODE-BLEND`, `MODE-SOURCE-OVER`, and `MODE-SOURCE-OVER-FADE` those of `IMAGE-MODE`.
- `WINDOW-SMOOTH ( flag -- )` makes the host's own window show an image larger or smaller than it is with each pixel the mean of the part of the image it covers: by a factor that is not a whole number every pixel of the image is as large as every other, and an image made smaller loses no row or column. It is off at first, and slower. Windows's own window does it, and Linux's under X.
- `WINDOW-FRAMES ( -- shown painted-through )` tells how many images `SHOW` gave the host's own window and how many it had been given when it last drew, `WINDOW-PAINT-WAIT ( ms -- flag )` waits until the window has drawn the latest, and `VSYNC-WAIT ( -- flag )` waits for the display's next refresh, so that a loop runs at the display's pace. `SHOW` itself is as before. Windows's own window does them, and Linux's under X but for `VSYNC-WAIT`.
- `CLIP! ( x y w h -- )` keeps the drawing words inside a rectangle of the image drawn on (points, lines, shapes, `PAINT`, `CLS`, text, copies, `GFX-RGB`, and the game words), each image with its own; `CLIP@ ( -- x y w h )` gives the part that may be drawn in, and `NO-CLIP` takes the limit away.
- Alpha in the pixels of an image: `IMAGE-KEEP-ALPHA ( flag -- )` makes `LOAD-IMAGE` keep a file's alpha, `IMAGE-MODE` 4 puts each pixel over the one there by its own alpha and 5 by that times `IMAGE-ALPHA`, and `GFX-ALPHA-PSET ( x y a -- )`, `GFX-ALPHA-CLS ( a -- )`, and `GFX-IMAGE-ALPHA@ ( img x y -- a | -1 )` set and read it. The screen stays opaque, and what there was (the modes 0 to 3, the colors read, the transparent color, the files saved) is as before.
- `COPY-ROTATED-RECT ( src sx sy w h cx cy angle100 xscale1000 yscale1000 -- )` and `PUT-ROTATED ( src cx cy angle100 scale1000 -- )` put a rectangle of an image, or a whole image, on the image drawn on turned by any angle (hundredths of a degree) and made larger or smaller (thousandths), in whole numbers only, so that every machine draws the same pixels; `IMAGE-SMOOTH ( flag -- )` mixes the four pixels around each place for smoother edges.
- AUDIO standard sound: 16 voices with no chip's limits (`PLAY` 1 to 8, `SFX` and `PLAY-TONE` 9 to 12, a module 13 to 16), in Hz, milliseconds, ratios of 0 to 65535, and cents. New instrument words `ENVELOPE`, `NOISE-LFSR`, `NOISE-RATE`, `NOISE-MIX`, `PITCH-SWEEP`, `PITCH-SWEEP-LIMIT`, `PORTAMENTO`, `VIBRATO`, `PITCH-MOD`, `VOLUME-MOD`, `MOD-ONLY`, `PHASE-RESET`, `NOTE-LIMIT`, `INSTRUMENT-PAN`, and `REVERB-SEND`; `REVERB`, `REVERB-FIR`, `MASTER-FILTER`, `TONE-CONTROL`, and `MASTER-VOLUME` for all the voices; `VOICE-HOLD`; the voices' state (`VOICE-OSC`, `VOICE-ENV`, `VOICE-POS`, `VOICE-ENDS`, `VOICE-ON?`); `PLAY-TONE`; and `MOD-FILTER`. Windows listening and load measurements are recorded; Linux and Mac acceptance remain pending.
- MML commands for a note at a time, beside MSX BASIC's: `Pleft,right` (the voice's left and right levels, -100 to 100 percent), `Ydepth,speed` (vibrato), `K` (cents added to the pitch), `Q` (eighths of its length a note sounds), and after a note `&` (tie or slur) and `_` (slide to the next note). `P`, `Y`, `K`, and `Q` stay from one `PLAY` to the next. `examples/pastoral.fs` and `fur-elise.fs` put their eight voices left, right, right, left with `P`.
- The steps of a chip as words of the standard sound (`PITCH-PERIOD`, `PITCH-STEP`, `VOLUME-STEPS`, `V-STEPS`, `DUTY-STEPS`, `INTERPOLATION`, `VOICE-LIMIT`, `MIXER`, `OUTPUT-BITS`), and Forth libraries in `include/` written with them: `msx-sound.fs` (with MSX BASIC's `SOUND`), `st-sound.fs`, `nes-sound.fs`, `c64-sound.fs`, `scc-sound.fs`, `amiga-sound.fs`, and `chips.fs` (`STYLE`). The register-level models moved from `examples/` to `include/` as well.
- `FPATH` at start-up is the current directory and the `include` folder beside the executable, so `REQUIRE msx-sound.fs` works from any directory; the ZIPs and the installer carry `include`. A `SAVESYS` executable keeps the `FPATH` of its image.
- On Windows, Sigma started through a symbolic link to its executable takes the directory the link points into as the executable's, as on Linux and macOS, so `include` beside the executable is found.
- `scripts/build-release.sh` and `scripts/build-zip.sh` run from WSL on a repository in a Windows folder: Zig's local cache goes to the Linux file system there, where it could not be kept (`AccessDenied`), and the shell scripts are checked out with LF line ends (`.gitattributes`). The packaging scripts no longer take a version: it is always `VERSION`'s, as the executable's is.
- `VOICE-HOLD` with the instrument a voice already holds takes the instrument's settings as they are now (the wave, the duty, the filter, and the others, but not the envelope) while the note and its envelope go on, so a program can change a sounding note: a pulse width or a filter that moves, a duty that changes on the way, a wave that is rewritten.
- `MASTER-FILTER ( mode hz stage -- )` has two stages, one after the other, and one-pole filters (modes 11 and 13) beside the two-pole ones; it took `( mode hz -- )` before. `FILTER` and `MOD-FILTER` take modes 5 to 7, which add the filter's outputs as the SID's mode bits do. `MIXER 1` takes voice 5 as the NES's DMC.
- Chip libraries: `NES-SOUND` has five voices and the output's two filters, with `NES-SHORT-NOISE` and `NES-DMC`; `C64-FILTER` sets the SID's filter from its registers' values; `STE-SOUND`, `STE-STEPS`, `STE-LEFT`, and `STE-RIGHT` give the STE's sample channels; `AMIGA-SOUND` puts the A500's one-pole low-pass first and `AMIGA-FILTER`'s LED filter after it, with periods from 123.
- `VOICE-PAN ( left right voice -- )` sets the left and right levels of a voice, whatever it plays; the instrument's levels, which had this name, are `INSTRUMENT-PAN ( left right -- )`. `AMIGA-SOUND` puts voices 1 to 4 left, right, right, left with it.
- `PLAY-RESET ( -- )` stops the music as `0 PLAYS` does and puts the voices' MML settings back as at start, without a sound; SFX and a module go on.

- Forth YM2149/ST register model with timestamped writes/reads, virtual I/O latches/pins and ST select/data bus helpers. Independent master-clock/state/PCM validation and workload measurements; no physical peripheral or TOS compatibility claim. Mac acceptance remains pending.

- NES Forth DMC sample reader, byte buffer, delta DAC, loop and IRQ with an owned32KiB sample map and wide-integer nonlinear mixing. Zero DMA-delay model; hardware bus races remain excluded. Five-voice and streaming8kHz DAC validation/measurements are recorded separately.

- Forth Paula stereo register model with declared DMA/manual/IRQ/attachment timing and independent Python verification. Agnus bus arbitration, analog filters and ROM compatibility are excluded; Mac acceptance remains pending. No built-in changes.
- Forth C64 SID three-voice register model with declared TEST/SYNC/RING/ADSR behavior and an integer filter proxy; independent Python verification and workload measurements. Actual 6581/8580 analog fidelity and combined waveforms remain excluded. No built-in changes.
- Forth NTSC NES APU register model (pulse/triangle/noise/DMC, envelope/length/sweep/linear, frame IRQ and scheduled writes), independently checked against a Python per-cycle model. Batched rendering preserves the defined zero-DMA subset; CPU/PPU bus-level compatibility remains excluded. No built-in words are added.

- Forth-only four-voice synthesis workload and explicit PCM streaming example, with independent vector tests and Windows/Linux timing. This is an original synthetic workload, not chip emulation; loading does not play audio.

- AUDIO PCM-OPEN/WRITE/QUEUED/WAIT/STOP/CLOSE/UNDERRUNS: bounded s16LE mono/stereo input, partial writes, rate conversion, State ownership, cancellable waits and retryable close. Audio worker shutdown joins before freeing storage. Live streams are not serialized; new Builtin tags require rebuilding older images. Windows/Linux automated validation and Mac device/hearing acceptance passed; Windows hearing and Linux hardware remain pending.

- Saved-application entry registration with APP-ENTRY!, APP-ENTRY@ and APP-ENTRY-OFF, explicit --sigma host options and --no-app diagnostic startup, embedded-image failure termination and atomic SAVESYS publication.

- Debug EXTENSION `EXEC-LIMITED` provides nested cooperative execution budgets and Ctrl+C checks. Enclosing budgets are charged; CLI limits and ordinary exceptions propagate. Raw input is retained, including pasted byte 3; a full queue can delay Ctrl+C detection. No continuation or side-effect rollback.

- EXTENSION filesystem utilities: `COMPACT-FILENAME`, `FILE>REALPATH`, `FILE-METADATA` and `SYNC-FILE`, separating lexical compaction, existing-path resolution, regular-file size/UTC modification time, and OS synchronization. Windows/Linux and optimized Windows fixtures pass; Mac runtime acceptance remains separate.
- EXTENSION `X-GRAPHEME` and `X-GRAPHEME-LAST` return default extended grapheme cluster byte lengths using Unicode 18.0.0 / UAX #29 revision 49. Forward scanning validates only the cluster and one lookahead scalar; backward queries scan the full supplied text. Display-width tables remain at Unicode 15.1.0.
- GRAPHICS physical-key input: `SCAN-INPUT?`, `SCAN-SUPPORTED?`, `SCAN-HELD?`, `KEY-EVENT`, `KEY-RESYNC` and USB HID keyboard `SC-*` constants, with an independent256-event queue, explicit overflow resynchronization, focus-loss releases and native Windows/macOS/X11 adapters. Windows/Linux synthetic native-window acceptance passed; physical keyboard checks and Mac runtime acceptance remain pending.

### Changed

- Sigma is built with Zig 0.17.1, also in the release workflow (it was 0.17.0).
- The installers come in both profiles. `scripts/build-installer.ps1` makes the Windows installer of the full version and that of the FORTH 2012 profile (`-Variant Both`, the default), which is a program of its own (`FORTH Sigma 2012`, executable `sigma-forth2012.exe`), so both can be installed. Each Windows installer adds its folder to the system `PATH` (a choice on by default) and the uninstaller takes it out; the list of installed apps and the setup program show Sigma's icon. `scripts/sign-and-notarize-macos.sh` makes the macOS packages of both (`--variant full`, `forth2012` or `both`, the default); the FORTH 2012 package installs `/usr/local/bin/sigma-forth2012`. The macOS package without the floating-point words (`--variant nofloat`) is gone.
- `examples/` holds only demonstrations. The scripts made for tests moved out of it: the acceptance scripts of `examples/integration/` to `tests/integration/`; the setups and players of the sound-chip models (`*-demo.fs`, `*-play.fs`) and `pcm-synth.fs` and `pcm-synth-play.fs` to `tests/audio/`; the computation-task examples (`task-*.fs` and `TASK_EXAMPLES.md`) to `tests/task/`; and `gamepad.fs` to `tests/scripts/`. The Windows ZIP no longer carries them. `examples/demo.fs`, two lines that only showed how to run a file, is removed; the README and the user manual use a file `square.fs` of the reader's own instead.
- The core has no sound chip any more. `MSX-SOUND`, `ST-SOUND`, `NES-SOUND`, `C64-SOUND`, `SCC-SOUND`, `AMIGA-SOUND`, `STYLE`, the constants `MSX` to `AMIGA`, `SOUND`, `SCC-WAVE`, and `AMIGA-FILTER` are defined by the libraries of `include/` (`REQUIRE chips.fs`); they set the instruments' steps and no longer stop the music or reset the voices' MML settings (`0 PLAYS` stops the music). `CHIPS` is removed: give instruments their chips with `STYLE`. Without a library, `PLAY` and `BEEP` sound with the standard square, not the MSX's PSG. `SND-SOUND`, `SND-CHIP`, `SND-CHIPS`, `SND-STYLE`, and `SND-AMIGA-FILTER` throw -21.
- Units of the instrument words: `DUTY` takes a ratio of 0 to 65535 (was a percentage), `ADSR` milliseconds and a sustain of 0 to 65535 (was the SID's 0 to 15), `FILTER` a cutoff in Hz and a resonance of 0 to 65535 with a notch mode, and `RING` and `SYNC` the source voice 1 to 16 (was a flag). MML's `V` is 3 dB a step from `V15` unless the instrument has `V-STEPS`. On the NES's noise the note sets the period (16 shifts a cycle) instead of choosing one of 16 sounds. `SFX` and modules play through the same 16 voices.
- A note that starts on a voice still sounding begins its envelope at the level the voice has, not at 0, which was heard as a click at the start of each note of a row without rests.
- `examples/music.fs`, `fur-elise.fs`, `pastoral.fs`, `hopper.fs`, `shmup.fs`, `shmup-c64.fs`, and `shmup-amiga.fs` are rewritten for the standard sound and the libraries. The envelopes, filters, and the NES's drums are converted from the old values and have not been compared by ear with the old sound.

- Audio workers now stop and join during host shutdown, roll back partial device initialization, and retain shared storage on incomplete shutdown. Linux player pipes are nonblocking and their owned children are reaped.

- Read/write C file streams now flush output before switching to any of the four input paths, preventing NUL corruption observed on Windows when writing, reading and then syncing. SYNC preserves pending input and semantic EOF; FLUSH-FILE retains its existing contract.
- The new builtin tags change the dictionary-image ABI signature. Existing saved images must be recreated with the current executable; physical held state and event history are never saved.

### Fixed

- On Linux under X, restoring a minimized window redraws the latest image even when the compositor sends no expose or map event, so `WINDOW-PAINT-WAIT` can finish for an image submitted while minimized.
- Native YM2149 fixed-volume zero now mutes the PSG source used for rests/stops, while preserving nonzero fixed levels, envelope level1 and the existing coupling-filter decay.

## [0.12.0] - 2026-11-18

### Added

- Linux has a native graphics window on local X11/XWayland, enabled by default; `-Dx11=false` omits it. It supports keyboard and mouse input and XIM text conversion. Direct Wayland and native TCP/SSH connections are unsupported.
- Static Linux musl builds read raw gamepad state through evdev, subject to device permissions. These devices are not mapped: `GAMEPAD-MAP` is unsupported and they do not drive GUI navigation.
- Added `examples/boing-hd.fs` (960 by 600) and `examples/boing-hfr.fs` (1920 by 1200, with a 120 fps pacing target), with synthesized impacts and elapsed-time motion in HFR.
- macOS has a graphics window of its own (AppKit), as Windows has: `SHOW` uses it when nothing else is chosen, and `DISPLAY-WINDOW` chooses it. It needs no Tcl/Tk. The window can be moved, resized, and closed while the program waits for input or computes; a closed window is opened again by the next `SHOW`. The first `SHOW` brings the window to the front and gives it the keys; later ones do not.
- `DISPLAY-AUTO` returns `SHOW` to choosing by itself: Sigma's own window where the host has one, else the Tk window on a desktop, else the terminal. The first that works is kept while the program runs, and a saved dictionary keeps only that the choice is automatic. A window that cannot start falls through to the next; `DISPLAY-WINDOW` and `DISPLAY-TK` do not fall back.
- On macOS, the input method (IME) works in a `GUI-FIELD` of Sigma's own window as in the Tk window: the text being converted shows underlined at the cursor, the candidate window follows the cursor, and only the committed text is taken.
- `FULLSCREEN ( flag -- )` makes Sigma's own window cover its screen without changing the screen's mode, and `FULLSCREEN?` tells whether it is wanted; the user leaves it with Alt+Enter. `MOUSE-CURSOR ( flag -- )` shows or hides the mouse cursor over the window. The windows of Windows, macOS (a fullscreen Space; Control+Command+F leaves it) and Linux (EWMH fullscreen) do them, and the Tk window supports `FULLSCREEN`, `FULLSCREEN?`, and `MOUSE-CURSOR`.
- On Windows too, the IME works in a `GUI-FIELD` of Sigma's own window in the same way. Outside a focused field, the IME shows its own composition window as before. The window keeps up to 1024 characters typed or committed and not yet read.

- `0 PLAYS` stops MML and resets its chip voices without interrupting `SFX` or `PLAY-MOD`. Samples, instruments, selected chips and MML settings are kept, and the stop has taken effect when the word returns.

### Changed

- The Windows graphics window is aware of each monitor's DPI: `WINDOW-SIZE` and the window's sizes are the screen's pixels, and Windows no longer stretches (and blurs) the image. On a monitor scaled above 100%, a window of the same `WINDOW-SIZE` therefore looks smaller than it did before this change; give a larger `WINDOW-SIZE` for the old look. A window moved to a monitor of another DPI keeps its client area in proportion (640 by 400 at 100% becomes 960 by 600 at 150%) and lays the image out again; `WINDOW-SIZE` is not restored. Before Windows 10 1703 the window stays unaware of DPI, as before. On every Windows, with `0 0` the window also fits the work area of its monitor (the screen without the taskbar), and a window sized for a new image is moved into the work area as far as it fits.
- On Windows, `SHOW` waits at most 5 seconds for its window to be made (before, it waited without end). When the time runs out, a window made later is closed at once, and the window is not tried again until Sigma ends. Automatic display choosing for the first time then goes on to the Tk window or the terminal in the same `SHOW`; when it had already chosen the window, that `SHOW` gives `HOST FUNCTION ERROR` (-265) and the next one goes on. With `DISPLAY-WINDOW`, `SHOW` gives -265.
- In the Windows window, the mouse buttons held are released when the window loses the focus or the mouse (`MOUSE` gives 0 for them and `MOUSE-EVENT` a release), and when the window is closed `MOUSE` gives -1 -1 with no buttons, as on macOS and Linux.
- The Windows window queues each character typed whole: when the queue is full, a character is dropped with all its UTF-8 bytes rather than in part. Ctrl+C is not queued with the keys; it is told first, also when the queue is full.
- The Windows window draws the image by the rule of the native windows' common contract, as the Linux window does: Sigma scales it itself, a band of rows at a time, to the largest whole rectangle with its proportions, each pixel shown taken from the image pixel at floor(position × image size / shown size), instead of leaving the stretching to GDI; `MOUSE` maps back by the same rule.
- On Windows, automatic display's first search tries the window and the Tk window within 5 seconds in all, as on Linux: the window has at most 2 of them, and Tk's start, what Sigma writes to it, and its first answer are waited for only until the time runs out.
- The macOS window lays the image out by the same rule as the Windows and Linux windows: the side that limits it is chosen as the contract says (an image 100 by 101 in an area 100 by 100 is shown 99 by 100, not 100 by 100), and an odd spare pixel goes below the image rather than above it.
- On Linux too, `WINDOW-SIZE 0 0` fits the window into the work area of the current desktop (`_NET_WORKAREA`, or the screen when the window manager does not give one), less the frame the window manager gives the window once it is shown (`_NET_FRAME_EXTENTS`; the first window does not know it yet).
- On macOS too, `WINDOW-SIZE 0 0` fits the window into the visible frame of its screen (without the menu bar and the Dock), less the window's title bar and frame.
- Built-in words are added for the above (`GFX-AUTO-DISPLAY`, `GFX-AUTO-DISPLAY!`, `GFX-IME-PREEDIT`, `GFX-IME-CARET`, `GFX-FULLSCREEN`, `GFX-FULLSCREEN?`, `GFX-MOUSE-CURSOR`). Added built-in words change the dictionary ABI; recreate dictionary images.

### Fixed

- On Linux, accented letters in C059 and similar fonts no longer lose their tops when rendered by `SYSTEM-FONT`; the correction keeps ordinary Latin and CJK fonts at their existing size.
- Linux and macOS native windows preserve their previous size and position when leaving fullscreen. Linux automatic sizing uses the current monitor's work area; macOS automatic sizing also keeps the resulting window within its visible screen area.

## [0.11.2] - 2026-11-17

### Changed

- `HELP GFX-TCL` and the manual tell when `GFX-TCL` throws: an error of the script gives a true flag and the message, and `HOST FUNCTION ERROR !` (-265) comes when the Tcl program cannot be started or has ended. The behavior is unchanged.
- Updated the product version and startup examples to 0.11.2.

## [0.11.1] - 2026-11-17

### Added

- `SYSTEM-FONT` works on Linux too: Sigma reads the system's TrueType and OpenType font files itself (with stb_truetype) and finds a font by its name under the usual font folders, or takes the path of a font file. No font is part of Sigma, and only the Linux executables grow (about 31 KB).
- `SYSTEM-FONT` works on macOS too: Core Text draws the fonts of the system (such as `Hiragino Sans` or `ヒラギノ角ゴシック`), loaded when first used, so the macOS builds made on Linux need no SDK.
- On macOS, the input method (IME) works in a `GUI-FIELD` of the Tk window: Japanese can be typed and converted in place there (the text being converted shows underlined at the cursor), and only the committed text is taken.

### Fixed

- `FALSE PLAY-MOD` plays the ending of a module whose last row breaks (`Dxx`) to rows of the first position that have not been played yet. The song used to stop as soon as it passed its last position, which cut such an ending (16 rows in `dyna-km2.mod`); it now stops when it comes to a row it has played, as libopenmpt does.

### Changed

- `DO` follows Forth 2012 when the start value equals the limit: the index wraps through every cell value before the loop ends, as in gforth. Earlier versions ran the body once and left the loop. Programs that relied on that must use `?DO` (no iteration for an empty range) or guard the loop. `?DO`, `LOOP`, `+LOOP` and `LEAVE` are unchanged.
- Differences from Forth 2012 that the standard test suite found are removed. These change the behavior of existing programs:
  - The name of a colon definition is not found until `;` ends it. `: X X 1+ ;` now calls the earlier `X`; a definition that calls itself by name needs `RECURSE` or `RECURSIVE`.
  - `CHAR` in a definition reads its word when the definition runs. `[CHAR]` compiles a literal, as before.
  - A `DOES>` replaces the action of a created word that already has one.
  - `ELSE` takes the branch of an earlier `ELSE` or of a `WHILE` whose loop is closed, so `IF ... ELSE ... ELSE ... THEN` and `BEGIN ... WHILE ... WHILE ... REPEAT ... ELSE ... THEN` compile.
  - `BUFFER:` gives an aligned address.
  - In a file, a `(` comment goes on over lines.
  - `>FLOAT` takes an exponent written with `D` or with its sign alone (`1D`, `1+1`).
  - `(` and `CHAR` have dictionary entries, so `'`, `FIND`, and `SEARCH-WORDLIST` find them. Added built-in words change the dictionary ABI; recreate dictionary images.
- The examples use `?DO` where the range of a loop is decided at run time and could be empty (144 loops in 13 files), so that they keep ending with the new `DO`. Their checked output is unchanged.
- Updated the product version and startup examples to 0.11.1.
- The README lists the Forth 2012 words that are available (446 of the 450 glossary entries; `docs/spec/forth2012-word-status.tsv`), the results of the Forth 2012 test suite, and the known differences from gforth.

## [0.11.0] - 2026-11-15

### Added

- Implemented the standard-first word plan: 380 previously unsupported words and dictionary entries for four existing assignment forms, covering numeric and memory operations, strings, files, host I/O, compilation, dictionary definitions, and diagnostics. The implementation and comparison records are in `docs/plans/GFORTH_WORD_PHASES.md`.
- Added the complete English and Japanese word reference, with 1,503 entries including syntax, usage examples, and cautions.
- Completed P10 integration checks on Windows, WSL, native Linux, and native macOS, including eight individually excluded feature configurations and cross-configuration dictionary loading (312 integration cases per environment).

- Interactive input on macOS and Linux has in-memory history (Up/Down, latest 128 lines), cursor movement (Left/Right, Home/End, Ctrl+A/E), insertion, Delete, Ctrl+K and horizontal scrolling of long lines. History lasts only for the process and excludes files, pipes and `ACCEPT` answers; Windows keeps its native console editing.
- `scripts/build-release.sh` and `scripts/build-zip.sh` make the release build and the ZIPs on Linux and macOS, as `build-release.ps1` and `build-zip.ps1` do on Windows: the version with the floating-point words and the one without, for this machine or for the target `--target` or `--platform` names.
- Added `examples/fur-elise.fs`, which plays the theme, the first episode, and the theme again of Beethoven's Für Elise (bars 1 to 58) on the Amiga's Paula, with a piano of samples that the program makes itself, and `examples/fur-elise-simple.fs`, a short program that plays the theme alone on two voices with `PLAY2`.
- Added `examples/pastoral.fs`, which plays the exposition of the first movement of Beethoven's Symphony No. 6 (bars 1 to 138) on the 8 voices of the Amiga's Paula, with waves for the strings and the winds that the program makes itself.
- Added `examples/graphs.fs`, a demonstration that draws eight graphs one after another, each growing into place: a bar chart, a line chart, a pie chart, a scatter plot with its least-squares line, a histogram, the graph of a function, a Lissajous figure, and a rose in polar coordinates.
- Added `examples/graphs-tk.fs`, the same eight graphs drawn on a Tk canvas as its lines, rectangles, arcs, ovals, and text.

### Fixed

- EKEY now decodes non-ASCII UTF-8 correctly in Zig 0.17.0 fast builds. Event bytes are narrowed through an unsigned cell to avoid an incorrect signed no-wrap assumption; readiness polling, malformed-input recovery and KEY byte preservation remain covered by regression tests.

- Terminal `SHOW` no longer rewinds over intervening direct STDOUT file writes or external command/editor output. Silent or failing external callbacks also separate frames conservatively; private captures and ordinary file output retain frame reuse.

- The macOS PKG script now uses `-e` for its signed-binary execution check, checks the exit status, and skips execution when building only for another architecture. It reports missing option values, selects only a working notary profile, and removes temporary package contents on failure.
- Deep recursion through `CATCH` could exhaust the native stack before reaching Sigma's return-stack limit, particularly in Debug builds. Compiled catches of colon definitions and `DOES>` words now keep their continuations in Sigma's call stack and return the caught error normally at the limit.
- On Linux, a program built with `-Doptimize=fast` (or `safe` or `small`) against glibc and started from a terminal got keys from `INKEY` that nobody pressed (`0 150 0 0`), so a game that reads the keys before its first `SHOW`, such as `examples/hopper.fs`, never opened its window. Reading the terminal's settings wrote 16 bytes past the place for them, over the keys waiting for `INKEY`. The ZIPs of the releases, which do not use glibc, were not affected.

### Changed

- Updated the product version and startup examples to 0.11.0. Added built-in words change the dictionary ABI; recreate dictionary images from earlier releases. Current image formats are SIGIMG45/46/47.

- A build that leaves out a group of words (`-Dfloat=false` and the like, but for `-Dhelp=false` and `-Ddebug=false`) is 50 to 78 KB smaller: its executable held the table of the `HELP` texts twice, once for `HELP` without the words left out and once whole for `--lint`. `--lint` now reads the table `HELP` uses. The build with every group is as it was.

## [0.10.0] - 2026-11-11

### Added

- An error in compiled code that no `CATCH` caught is followed by a backtrace and the stack: the definitions that were running, innermost first, each with the file and line it was at when it was compiled from a file, then the data stack as the error left it (and the floating-point stack when it holds something). Short definitions copied into their callers are marked `(INLINE)`, and a recursion is one line with the number of times.
- `--max-steps N`, among the options at the start of the command line, ends a program after its compiled code has run `N` operations for an argument or a line, with the new error `STEP LIMIT !` (-280) and its backtrace; `CATCH` does not catch it. It is for finding where a program that does not end is running.
- `--trace` shows on standard error each colon definition as it starts and ends, with the data stack, indented by the nesting; `--trace-limit N` ends the trace after `N` lines.
- `--profile` shows on standard error, when the program ends, how often each colon definition was called and how many operations it ran, by itself and with the words it called.
- A debugging guide, `docs/manual/DEBUGGING.md` (and `DEBUGGING.ja.md`), ordered by what one wants to find out, with notes for agents.
- `--lint` checks the definitions of the files after loading them: redefined and unused words, unreachable code, paths that meet with different stack depths, the return stack, and stack comments `( a b -- c )` that the code does not keep to. The exit status is 2 with findings.
- `--format` sets the indentation of source files by their colon definitions and control structures and removes the blanks at the ends of lines, without running them; `--format-check` only says how many lines would change (exit status 2), and `--format-indent N` sets the blanks of a step (3).
- `--coverage` counts how often each block of the code runs, for gforth's coverage words `.COVER-RAW`, `COV%`, and `.COVERAGE`; the places and counts are those of gforth.
- `--debug-log FILE` writes the errors (with the backtrace and the stacks), the trace, and the profile to a file as JSON Lines, for programs to read.
- The single-step debugger of gforth: `DBG name` runs a colon definition one operation at a time (Enter next, `n` into the called word, `u` out, `d` run the rest, `s` stop), and `BREAK:` and `BREAK" text"` start the steps inside a definition. The keys are read as `KEY` reads them, so they can come from a pipe.
- The debugging words of gforth `~~BT`, `~~1BT`, `ONCE`, `~~VALUE`, `~~VARIABLE`, `+LTRACE`, and `-LTRACE`.
- `WATCH ( a-addr -- )` shows each change of a cell, with the definition and the place of the word that made it, however the change is made; `UNWATCH` ends it. Up to eight cells.
- The build option `-Ddebug=false` leaves out the debugging features (the backtrace, `--max-steps`, the trace, the profile, the log, the checks of `--lint`, `--format`, `--coverage`, and the debugging words above).

### Changed

- The ZIP of the version with the floating-point words holds the example programs, in a folder `examples` (`sigma examples/demo.fs`); the `-nofloat` ZIP does not, since some of them need those words.
- The new built-in words change the numbers of the words after them, so a dictionary image saved by an earlier version is refused with `INVALID IMAGE`.
- `EXECUTE` of a colon definition and a `DEFER` whose action is one are called as other definitions are, without a loop of their own: they take about 0.7 times the time they took in 0.9.0. A recursion through a `DEFER` now uses one level of the return stack for each call, as other calls do, where it used two.
- `examples/pinball.fs` is now Ninth Inning, a pinball table of a ballpark on painted wood, laid out after a picture of an old table: ABCD lanes that raise the bonus multiplier and move with the flippers, a BASE bank of drop targets, three targets, a dugout hole and a kickout hole, an extra ball, runners on a diamond who score runs, and outlanes that lead under the flippers to the drain. Wyrm's Delve, the table of a dungeon that was there before, is removed.

## [0.9.0] - 2026-11-10

### Added

- `STYLE ( chip -- )` makes an instrument sound like a chip (`MSX`, `ST`, `NES`, `C64`, `SCC`, `AMIGA`, or 0 for the voice's chip) on whichever voice plays it, so that one `PLAY` can use every chip with no chip chosen; `examples/music.fs` shows it.
- Added `examples/shmup-c64.fs` and `examples/shmup-amiga.fs`, Sigma Storm in the style of the Commodore 64 (320 by 200, its 16 colors, pictures drawn dot by dot, raster bars, music on the SID) and of the Amiga (640 by 512, colors of 4 bits a channel, pictures drawn with shaded polygons, a copper gradient, copper bars and a scroller, sampled music on Paula). The rules are those of `examples/shmup.fs`.
- Added `examples/klondike.fs`, the Klondike patience game played with the mouse: dragging cards and runs, draw 1 or 3, undo, hints, moving cards to the foundations automatically, and cards painted by the program itself.
- Added `examples/waterworks.fs`, a game of laying pipe ahead of the water on a blueprint: 8 stages with rocks, tanks, pumps, tunnels, and drains, played with the mouse or the keys.
- Added `examples/sweeper.fs` (Sonar Sweep), a game of finding mines on the sea bed from numbers: three sea areas, a safe first square, buoys, opening around a number, and best times, played with the mouse or the keys.
- Added `examples/pinball.fs` (Wyrm's Delve), a pinball table of a dungeon: monsters as bumpers with hit points and rolled damage, a d20 shrine, a RUNE bank and a chest, a spinner, an orbit with a one-way gate, a ramp, a kickback, a dragon that wakes when the monsters are slain, levels and floors, and a character sheet beside the table.

- The startup options of gforth choose the sizes of the memory and the stacks: `-m` (`--dictionary-size`), `-d` (`--data-stack-size`), `-r` (`--return-stack-size`), `-f` (`--fp-stack-size`), and `-l` (`--locals-stack-size`), with gforth's units (`e`, `b`, `k`, `M`, `G`, `T`). They come before the other arguments, and `--` ends them. The build options `-Dmemory-mib`, `-Dlocals-kib`, and `-Dstack-cells` change the defaults, and `-Dwords` and `-Dnames-kib` the size of the dictionary.

- Images besides the screen, as the pages of the MSX2 and the blitter of the Amiga: `NEW-IMAGE`, `FREE-IMAGE`, `IMAGE-SIZE`, `SCREEN`, `DRAW-TO` and `DRAWING` (the drawing words, `GFX-WIDTH`, `GFX-HEIGHT`, and the `SAVE-` words use the image drawn on; `SHOW` shows the screen), `COPY-RECT` and `PUT-IMAGE` with `TRANSPARENT` and `IMAGE-FLIP`. At most 256 images and 1 GiB in all; a handle that names no image gives the new error `INVALID IMAGE HANDLE` (-278).
- `LOAD-IMAGE ( c-addr u -- img )` reads a PNG (every color type and bit depth, also interlaced), BMP (1 to 32 bits, not RLE), or PPM/PGM (binary and plain) file into a new image; pixels more than half transparent get the `TRANSPARENT` color. A file it cannot read gives the new error `IMAGE FORMAT ERROR` (-279). PNG data is inflated with the decompressor of Zig's standard library; no C library was added.
- `REQUIRE-GAME` loads small Forth words for games into the `GAME` vocabulary: sprites (`SPRITE:`, `INIT-SPRITE`, `PUT-SPRITE`, `SPRITE-ANIM`, `ANIMATE`, `DRAW-SPRITE`) with their tests of overlap (`HIT?`, `PIXEL-HIT?`), and tile maps of bytes (`TILEMAP:`, `TILE@`, `TILE!`, `>TILE`, `DRAW-TILEMAP`), which draw only the part a view shows and can be drawn over one another. Sprites and maps are structures in the dictionary that the program makes; its own loop moves, draws, and tests them. Two GFX- words come under them: `GFX-PIXEL` and `GFX-TILEMAP`.
- What the GUI keeps from frame to frame is in variables the program may read and set: `GUI-FOCUSED`, `GUI-ACTIVE`, `GUI-MENU-OPEN`, and `GUI-MENU-ITEM`. `GUI-LIST-XT` and `GUI-CHOOSE-XT` take their items from a word ( i -- c-addr u ), so the items can be in any data of the program and may hold `|`.
- `examples/pinball.fs`, `examples/sweeper.fs`, and `examples/waterworks.fs` keep each sprite in an image (`NEW-IMAGE`) and draw it with `GFX-COPY`, instead of as lists of horizontal lines; every sprite draws the same pixels as before, faster. `README` and the user manual name the GUI and game words and the image files.
- `examples/shmup.fs`, `examples/shmup-c64.fs`, and `examples/shmup-amiga.fs` are drawn with the game words: their pictures are sprites on a sheet, drawn as before pixel for pixel; a shot hits an enemy where their pixels meet (`PIXEL-HIT?`); the backgrounds are pictures of color numbers (the Amiga's copper as a palette for each band of lines), whose water colors turn on the ocean; clouds are half seen, explosions, lasers, and shots glow, and a bomb or a boss blowing up ripples the rows. Drawing takes less time. The bosses are weaker: about a quarter less hit points (750, 950, and 1100), and they, their cannons, and their orbiters fire about half as often, with about half the shots in each fan and burst.
- The game words also have palettes of 256 colors (`PALETTE:`, `PALETTE!`, `PALETTE@`, `ROTATE-PALETTE`) for pictures of color numbers (`INDEXED:`, `INDEX@`, `INDEX!`, `DRAW-INDEXED`), effects on each row of a rectangle after it is drawn (`RASTER-SCROLL`, `RASTER-COLOR`), and `DRAW-SPRITES`, which shows only as many sprites on a row as the program says. Under them are `GFX-INDEXED`, `GFX-ROW-SHIFT`, and `GFX-ROW-COLOR`.
- `REQUIRE-GUI` loads a GUI written in Forth into the `GUI` vocabulary: buttons, check boxes, one-line text fields, lists, a menu bar with pull-down menus, a function key bar, panels (also from 9 tiles of an image), and dialogs, drawn each frame between `GUI-BEGIN` and `GUI-END`, and `GUI-ASK`, `GUI-MESSAGE`, and `GUI-CHOOSE`, which wait for the answer. The mouse, the keys (Tab moves the focus), and the first gamepad work them. The look is flat; every color is a role `GUI-COLOR!` sets, and the line widths are `GUI-BORDER-WIDTH` and `GUI-FOCUS-WIDTH`.
- `MOUSE-EVENT ( -- x y button kind true | false )` gives each press, release, and notch of the wheel in order, from the terminal, the window, and the Tk window, so that a click between two reads is not lost as it is with `MOUSE`. The oldest of 64 are dropped when more come. The window and the Windows console now report the wheel.
- `IMAGE-MODE` puts the pixels of `COPY-RECT` and `PUT-IMAGE` over, XORed, added, or mixed by `IMAGE-ALPHA` with those there, and `IMAGE-SCALE` draws them 1 to 16 times as large.
- The rest of the gforth words chosen in #417: text substitution (`SUBSTITUTE`, `REPLACES`, `UNESCAPE`, `$SUBSTITUTE`, `$UNESCAPE`), the tools for names and debugging (`LATEST`, `LATESTXT`, `>NAME`, `ID.`, `.NAME`, `ALIAS`, `~~`, `ASSERT(`), `EMIT?`, and `(LOCAL)`. They behave as in gforth 0.7.9; `EMIT?`, which gforth lacks, follows the standard.

### Fixed

- The games in `examples` (`shmup.fs`, `hopper.fs`, `runner.fs`, and `paddle.fs`) left their window open when they ended; they now end Sigma, which closes it. Run from the interactive prompt with `INCLUDE`, they end Sigma too.

### Changed

- `'`, `[']`, `NAME>INT`, and `NAME>COMPILE` of a `SYNONYM` word give the execution token of the original word, as in gforth.
- `PLAY` now always has 8 voices: `PLAYS` takes 1 to 8 and `PLAY?` takes 0 to 8 on any chip, and the voices after a chip's own sound like the last chip chosen. `CHIPS` takes any chips, also both `MSX` and `ST` and chips with more than 8 voices (the ones past the 8th are not played). A program that does not use these sounds the same as before, sample for sample.
- Larger limits: by default the dictionary has 32 MiB (before, 1 MiB) and the `ALLOCATE` heap 32 MiB (before, 896 KiB), each stack holds 4096 entries (before, 1024), and the dictionary holds 65535 words (before, 8192) with 1 MiB for their names (before, 256 KiB). An image may be 16384 pixels a side and 1 GiB (before, 8192 and 64 MiB), a font 64 MiB (before, 16 MiB), and the pool of samples is 64 MiB (before, 16 MiB). Physical memory is used only as a program fills the memory.
- Words are found through a hash table of their names: defining 60,000 words takes about 0.06 seconds instead of about 8 seconds. Which word a name finds is unchanged.
- Dictionary images are now `SIGIMG42` (`SIGIMG43` with the graphics words, `SIGIMG44` with the audio words) and record the `-m` and `-l` sizes they were saved with, since the input area moved in front of the dictionary. Images saved by 0.8.0 and earlier can no longer be loaded. `LOAD` reads an image saved with other sizes. An executable made by `SAVESYS` starts with the sizes it was saved with; `-m` and `-l` give it an error.

## [0.8.0] - 2026-11-09

### Added

- Sound on macOS: the audio words now play through an AudioQueue of AudioToolbox on the default output device (48 kHz 16-bit stereo, about 80 ms ahead), the framework loaded when the program runs, so that the macOS builds made on Linux need no SDK. Before, the music went on without sound there.
- The xchar words of gforth for UTF-8: `XC-SIZE`, `X-SIZE`, `XC@+`, `XC@`, `XC!+`, `XC!+?`, `XC,`, `XCHAR+`, `XCHAR-`, `XEMIT`, `XKEY`, `XKEY?`, `X-WIDTH`, `XC-WIDTH`, `+X/STRING`, `X\STRING-`, `-TRAILING-GARBAGE`, `XHOLD`, `EKEY>XCHAR`, and `X@+/STRING`. The widths of `XC-WIDTH` come from the Unicode Character Database 15.1.0 (`scripts/make-width-table.py`).
- Numbers in the forms gforth reads: `0x` for hexadecimal (`0xFF`, `-0x10`, `0x-5`), and the character literals `'a` (without the closing quote), `-'a`, and `''`.
- `ARGC`, `ARGV`, `ARG`, `SHIFT-ARGS`, and `NEXT-ARG`, as in gforth: a program sees the command-line arguments that have not been processed yet, and the ones it takes with `NEXT-ARG` are not processed as files (`sigma greet.fs world`).
- `scripts/sign-and-notarize-macos.sh` builds a universal (arm64 and x86_64) macOS installer package that puts `sigma` in `/usr/local/bin`, signs it with Developer ID certificates, has Apple notarize it, and staples the ticket.
- Added `examples/shmup.fs` (Sigma Storm), a vertical scrolling shooter: three stages with their waves, a carrier half way, and bosses in parts; a weapon of five levels, bombs, grazing, and a chain that multiplies the score; tunes and sound effects of its own. It takes the keys and a mapped gamepad, keeps its speed on a slow display by advancing in fixed steps, and plays silently in a build without the audio words.

### Changed

- Updated the product version and startup examples to 0.8.0.
- The command line now follows gforth, also in an executable made by `SAVESYS`: each argument names a file to include, in order (`sigma examples/hopper.fs`), and `-e text` (or `--evaluate text`) interprets `text`. After the last argument the banner and the interactive prompt follow, unless `BYE` ended the program; an error in an argument ends it with exit status 1. Before, the arguments were joined into one line of Forth input, run once, and the program exited, so `sigma "12 DUP * ."` is now written `sigma -e "12 DUP * . BYE"`.
- Dictionary images are now `SIGIMG36` (`SIGIMG37` with the graphics words, `SIGIMG38` with the audio words), since the argument words and the xchar words moved the numbers of the user's words. Images saved by 0.7.0 and earlier can no longer be loaded with `LOAD`, and 0.7.0 and earlier cannot load the new ones. An executable made by `SAVESYS` of 0.7.0 still runs, since it carries its own 0.7.0 runtime (with the old command line).
- `CHAR`, `[CHAR]`, and character literals give the code point of a UTF-8 character, as in gforth: `CHAR 日` is 26085 (before, 230, its first byte), and `'日'` is a character literal.
- On Windows, a console shows and reads UTF-8 while Sigma runs (the code page is put back at the end, also after Ctrl+C or Ctrl+Break, and for the programs `SYSTEM` starts). Before, UTF-8 text came out garbled in a Japanese console (code page 932), and the keys typed came as Shift_JIS.
- On Linux and macOS, `SHOW` with no display chosen now uses the Tk window when Sigma runs on a desktop (`DISPLAY`, `WAYLAND_DISPLAY`, or macOS's `__CFBundleIdentifier` is set) and `wish` starts; otherwise it uses the terminal as before. The games in `examples` now open a window there without `DISPLAY-TK`.

### Fixed

- In the MOD player, a row with a sample number and no note now takes the new sample's loop when the sound comes to its end or goes round its loop, at once if the sound has already ended, and silence if the new sample has no loop, as ProTracker's replayer does (checked against the source of pt2-clone). Before, the sound went on with the old sample, or stayed silent after it ended. A module tagged `FLT4` (Startrekker) keeps the old behavior.
- `FALSE PLAY-MOD` played a song that jumps back with `Bxx` for ever, so `MOD?` never became false; the song now ends where it would go round again. A pattern loop (`E6x`) still plays its rows again, and `TRUE PLAY-MOD` goes on as before.
- In the MOD player: a note delayed by `EDx` now sounds at its own period on the tick it starts (it kept the old period, or no sound, for that tick); `9xx` past the end of a sample with a loop plays the loop instead of nothing; `E9x` on a row without a note retriggers on the row's first tick too; `300` no longer slides back to a note the tone portamento already reached, after another note; `Bxx` goes to row 0 also after a `Dxx` on an earlier channel of the row; and a tempo set by `Fxx` counts from the next tick. These were found by comparing the player with libopenmpt, tick by tick.
- `examples/hopper.fs` ran at about half speed on macOS, since showing its window at four times the image's size through Tk took about 37 ms a frame and the game advances once a frame. Its window is now three times the image's size on every system.
- On a terminal on Linux and macOS, a key held down and released went on counting as held by `KEY-HELD?` for 0.6 s; once the key is repeating it now counts as held for 0.12 s after its last repeat. A key pressed once still counts for 0.6 s.
- On a terminal on Linux and macOS, `KEY-HELD?` went on counting a cursor key as held for 0.6 s after another cursor key was pressed, so a game could keep going the old way; a new cursor key now ends the one before it.
- In `examples/runner.fs`, holding P down no longer turns the pause on and off again and again.
- On a terminal on Linux and macOS, Backspace over a full-width character (Japanese, for example) moved the cursor back one column only, leaving half of the character on the screen, since the terminal's line input knows nothing of widths. Sigma now edits the lines of the interactive prompt and of `ACCEPT` itself: Backspace takes back as many columns as the character is wide, and Ctrl+U, Ctrl+W, Ctrl+D, Ctrl+C, Ctrl+\, and Ctrl+Z work as in the terminal. Cursor keys are now dropped instead of being put in the line as escape sequences.
- On Windows, file names and `SYSTEM` commands other than ASCII failed (`ERROR #-554 !`, `HOST FUNCTION ERROR !`), since the C library took them in the ANSI code page; they are now UTF-8, passed on as UTF-16. This also lets SAVESYS and an executable it made work from a folder with such a name.
- On Linux and macOS, an executable made by `SAVESYS` had no permission to run (`-rw-r--r--`); it now gets every permission the umask lets through (usually `-rwxr-xr-x`).
- On macOS, the TCL words, `DISPLAY-TK`, and `examples/calculator.fs` failed with `HOST FUNCTION ERROR`, because the system's `/usr/bin/wish` (Tcl/Tk 8.5) is killed as it starts on recent macOS. Sigma now passes over it and uses another `wish` on the `PATH`, else Homebrew's or MacPorts's; install Tcl/Tk with `brew install tcl-tk`.
- `examples/calculator.fs` showed nothing in its display in the dark mode of macOS: the display had a white background but the system's text color, which is white there. Its text is now black. On macOS its window could also open partly undrawn (black), since it was shown before its widgets were in place; it is now shown once they all are.
- An animation on the terminal could show half-drawn frames, which looked like noise (in Ghostty, for one): each picture of `SHOW` on a terminal is now sent as one frame of synchronized output (DEC mode 2026), which terminals that do not know it ignore.
- The Linux release builds were silent with PipeWire 1.x, whose `pw-play` reads its input as a sound file unless `--raw` is given; Sigma now passes `--raw`, and falls back to the old form for older PipeWire. `pw-play` also gets `--latency=40ms`, as `pacat` does, so that sounds no longer come about 0.2 s late, and `aplay` gets a 40 ms buffer (`-B 40000`) instead of about 0.5 s.

## [0.7.0] - 2026-11-07

### Added

- Added sound, an extension of this port: `REQUIRE-AUDIO` loads the `AUDIO` vocabulary, the `SND-` words, and an audio library written in Forth. The sound is made by an audio thread, so the program goes on while the music plays.
- Added MSX BASIC's `PLAY`, `PLAY2`, `PLAY3`, `PLAY?`, `SOUND`, and `BEEP` with its music macro language (the MSX1 ROM's, as the MSX Red Book describes it), on an AY-3-8910 by its registers. An invalid string throws the new error `INVALID MML` (-274).
- Added the sound chips of the Atari ST (YM2149), the NES, the C64 (SID, with ring modulation, sync, and its filter), Konami's SCC, and the Amiga (Paula), chosen with `MSX-SOUND`, `ST-SOUND`, `NES-SOUND`, `C64-SOUND`, `SCC-SOUND`, and `AMIGA-SOUND`, or several together with `CHIPS` (up to 8 voices); `PLAYS` plays up to 8 voices.
- Added instruments, which MML's `@n` chooses: `INSTRUMENT`, `SQUARE`, `PULSE`, `TRIANGLE`, `SAW`, `NOISE`, `DUTY`, `ADSR`, `RING`, `SYNC`, `FILTER`, and `SCC-WAVE`.
- Added recorded sound: `LOAD-SAMPLE` (WAV files of 8- or 16-bit PCM; the new error `SAMPLE ERROR`, -276), `SAMPLE`, `LOOP-SAMPLE`, `SAMPLE-INSTRUMENT`, `SFX` for sound effects beside the music, `FREE-SAMPLES`, and `AMIGA-FILTER`.
- Added ProTracker modules: `LOAD-MOD` (four channels; the new error `MOD ERROR`, -277), `PLAY-MOD`, `STOP-MOD`, and `MOD?`.
- Added the audio output: waveOut on Windows; on Linux, PulseAudio or ALSA in builds that can load libraries, and otherwise the commands `pacat`, `pw-play`, or `aplay` (the release builds). Without an audio device, and on macOS, the words work without sound; `AUDIO?` tells which.
- Added the build option `-Daudio=false`, which leaves the sound out; `REQUIRE-AUDIO` then throws the new error `AUDIO UNAVAILABLE` (-275).
- Added `examples/music.fs`, which plays a tune on each chip and a sound effect.
- Added the graphics and sound manual (`docs/manual/GRAPHICS_AND_SOUND.md`, and `.ja.md` in Japanese): the Graphics chapter moved there from the user manual, and a new Sound chapter.
- Added `examples/hopper.fs` (Sky Hopper), a side-scrolling platform game with sound effects and a tune of its own for each course; `examples/paddle.fs` and `examples/runner.fs` got sound effects. The games play silently in a build without the audio words.

### Changed

- Updated the product version and startup examples to 0.7.0.
- A dictionary that has loaded the audio words is saved as `SIGIMG35`, which versions up to 0.6.1 cannot load.
- The release ZIPs hold the executable, LICENSE, THIRD_PARTY_NOTICES.md, and README.md; the README's links lead to the manuals and the other documents on GitHub.
- `S"` and `S\"` outside a definition keep each string in the heap, as gforth does, instead of four buffers used in turn: a fifth string no longer overwrites the first, and strings made interactively stay valid. The heap they take is not freed.

## [0.6.1] - 2026-11-06

### Added

- Added generic SDL3 gamepad input for graphics programs. The API reports connected devices, raw axes, buttons, hats, mapped controls, names, and GUIDs; SDL mapping strings can be applied at runtime.
- Added the `GAMEPAD-*` Forth words and `examples/gamepad.fs`, a device inspection example.
- Added `scripts/install-gamepad-runtime.ps1` to install the optional SDL3 runtime.

### Changed

- Updated the product version and startup examples to 0.6.1.
- Added an optional SDL3 host backend. Builds can still run when SDL3 is unavailable; gamepad polling then reports that the backend is unavailable.

[0.13.1]: https://github.com/fukuyori/ForthSigma/commit/5623f47
[0.16.0]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.16.0
[0.16.1]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.16.1
[0.15.10]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.10
[0.15.9]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.9
[0.15.8]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.8
[0.15.7]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.7
[0.15.6]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.6
[0.15.5]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.5
[0.15.4]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.4
[0.15.3]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.3
[0.15.2]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.2
[0.15.1]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.1
[0.15.0]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.15.0
[0.14.0]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.14.0
[0.13.0]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.13.0
[0.12.0]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.12.0
[0.11.2]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.11.2
[0.11.1]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.11.1
[0.11.0]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.11.0
[0.10.0]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.10.0
[0.9.0]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.9.0
[0.8.0]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.8.0
[0.7.0]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.7.0
[0.6.1]: https://github.com/fukuyori/ForthSigma/releases/tag/v0.6.1
