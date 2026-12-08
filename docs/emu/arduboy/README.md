# Arduboy for Sigma

An Arduboy emulator written in Forth. It plays ordinary Arduboy games and
Arduboy FX games, with a window, sound, and saves. No games are included.

**Most games run slower than on the real device**, and the sound breaks up
while they do. See [Speed](#speed).

## Playing

The full ZIPs and the full Windows installer of Sigma hold the emulator (in
`include/emu`); the macOS package (`.pkg`) does not. With
`sigma` on the `PATH`, this works in any folder:

```sh
sigma emu/arduboy/arduboy.fs path/to/game.hex
```

From the source tree, build a fast Sigma first; it needs Zig 0.17.1 (see the
[main README](https://github.com/fukuyori/ForthSigma/blob/main/README.md)).
A plain `zig build` is much slower. Then run it from the root of the repository.
The commands below are written this way; with a released Sigma, write `sigma`
for `zig-out/bin/sigma`.

```sh
zig build -Doptimize=fast
zig-out/bin/sigma emu/arduboy/arduboy.fs path/to/game.hex
```

On Windows the program is `zig-out\bin\sigma.exe`. Sigma 0.13.1 and older cannot
run the emulator, because it uses the newer ZIP words. Give one game file: `.hex`, `.arduboy`, or `.zip`.
Packages and ZIP files need not be unpacked.

| Key | Action |
|---|---|
| Arrow keys | The direction buttons |
| Z | A button |
| X | B button |
| F5 | Reset the game |
| Esc, or closing the window | Save and quit |

### A program of its own

```sh
zig-out/bin/sigma emu/arduboy/build-app.fs
```

makes `.work/arduboy/app/arduboy` (`arduboy.exe` on Windows) in the current folder. This one file can
be copied anywhere and needs neither Sigma nor the source tree:
`arduboy game.arduboy`.

## Saves

Saves are written beside the game, under its name. For `game.hex`,
`game.arduboy`, or `game.zip`:

| File | Contents |
|---|---|
| `game.eep` | What the game saved in the Arduboy itself (EEPROM, 1024 bytes) |
| `game.fxs` | What an FX game saved in its FX memory |

- They are written when you quit with Esc or by closing the window, and only if
  the game changed something. F5 does not write them.
- If the emulator stops with an error, the latest data is not saved and a
  warning says so. The older save stays.
- Some games save only at certain places or moments. If a game starts anew, see
  how that game saves.
- When you rename or move a game, do the same with its saves.
- Games of the same name in one folder, such as `game.hex` and `game.zip`,
  share their saves.
- Do not run the same game twice at the same time.

If saving was interrupted, a file ending in `.tmp` or `.bak` may remain, and the
game does not start until you have dealt with it. Quit the emulator, then:

1. Move the `.tmp` and `.bak` files to another folder. Do not delete them.
2. If the save itself (`game.eep` or `game.fxs`) is missing, copy the `.bak`
   file back beside the game under that name. It is the older, complete save.

The `.tmp` file may hold newer data, but it may also be incomplete.

## FX games

A `.arduboy` or `.zip` file with the FX data in it works as it is. Data beside
the ZIP file is not used.

For a `.hex` file, put the data in the same folder. The first of these that
exists is used:

1. `game.bin`
2. `game-fx.bin`
3. `fxdata.bin`, with the optional `fxsave.bin` as the first save

`fxdata.bin` does not carry the name of the game, so give each such game a
folder of its own. The data files are only read, never changed.

## Which game a ZIP file holds

If the file has an `info.json` that lists programs, the first one for Arduboy
or Arduboy FX is played. Programs for Arduboy Mini are not supported. Otherwise
the ZIP file must hold exactly one `.hex` file.

## Speed

Percentages of the speed of the real device. They differ greatly from game to
game.

| Computer | Games | Speed |
|---|---|---|
| Core i7-8700K, Linux | 20 ordinary games, without a window | 22 to 106% |
| Core i7-8700K, Linux | 1943 and Bangi, with window and sound | 66%, 83% |
| Core i7-8700K, Linux | Two FX games, without a window | 20%, 24% |
| Ryzen 7 7700, Windows | 1943 and Bangi, without a window | 129%, 145% |
| Apple M5, macOS | 1943, without a window | 176% |

While you play, instruction sequences that run often are turned into Forth words
to make the game faster. There is nothing to set.

A game that is too slow runs in slow motion; nothing is skipped. A game that is
fast enough is held to the speed of the real device.

## Settings

There is no settings file. Settings are made in Forth before the game starts:

```sh
zig-out/bin/sigma emu/arduboy/arduboy.fs -e 'ALSO ARDUBOY 6 AB-SCALE ! TRUE AB-MUTE ! CHAR a 4 AB-KEY! S" path/to/game.hex" AB-PLAY BYE'
```

| Word | Meaning |
|---|---|
| `AB-SCALE` | Size of the window, 1 to 16 times 128x64; 4 at first. The window can also be resized with the mouse |
| `AB-MUTE` | `TRUE` for no sound |
| `AB-KEY!` ( key button -- ) | Key for a button: 0 up, 1 down, 2 left, 3 right, 4 A, 5 B |

## What is missing

- The LEDs are not shown.
- Gamepads, the USB connection, and saving the state in the middle of a game
  are not supported.
- A game that uses a part of the hardware that is not emulated stops with a
  message beginning with `ARDUBOY error`. This does not mean that the game file
  is broken.

Ordinary games have been played on Linux and Windows. Five FX games and two
other `.arduboy` packages ran for 30 seconds of game time without a window, with
the same results on both. One of them, an FX game in an `.arduboy` package, was
also played with the window, keys, and sound on Windows and Linux, and one FX
game in a HEX file on Linux. What was saved was read again at the next start.
The window, keys, and sound on a Mac have not been checked.

## More

- [Specification](https://github.com/fukuyori/ForthSigma/blob/main/docs/emu/arduboy/SPECIFICATION.md) and the records in `docs/emu/arduboy/` (in Japanese)
- [Sources and notices](CREDITS.md) (in Japanese), [license of the Rust emulator used as a reference](../../../emu/arduboy/LICENSE-MIT-RUST.txt)
