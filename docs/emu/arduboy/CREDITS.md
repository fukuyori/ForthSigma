# Sources and porting notices

English · [日本語](CREDITS.ja.md) · [Index](../README.md)

Created on 2026-11-28

## Rust version

The reference project was the user's arduboy-emu at `D:/home/source/rust/arduboy-emu`. Of the two licenses offered, MIT and Apache-2.0, we chose MIT for the translation and port to `emu/arduboy`.

Copyright (c) 2025 arduboy-emu contributors

[LICENSE-MIT-RUST.txt](../../../emu/arduboy/LICENSE-MIT-RUST.txt) contains the full license.

This stage produced `docs/emu/arduboy/SPECIFICATION.md`. We consulted the files below for opcode classes and masks, CPU state and operations, the bus and peripheral registers, button wiring and supported HEX record types. We did not include Rust source, dependencies or game ROMs in an implementation. The specification separately defines how to stop on unsupported operations, parse HEX strictly, time SPI and EEPROM events, generate mono sound, transform the OLED display and save data. For discrepancies involving the Rust Timer4 vector and speaker wiring on standard hardware, primary sources took precedence.

If later implementations translate or port code or tests, identify the source path, the choice of MIT and the changes at the top of each destination file. Record the source-to-destination mapping and changes here too. Check rights to dependencies and ROMs individually.

SHA256 digests identify the files read on 2026-11-28 without using Git.

| Source file | SHA256 |
| --- | --- |
| `crates/core/src/opcodes.rs` | `f0890d8e292c7b256f5b4043616c3c2d8048dcffb73bc96e3b0f2f1ad2b14a7e` |
| `crates/core/src/cpu.rs` | `ac54f9054cf5b9483e93926f5d6d22521794d3448fee49f0e92b954c50e7df1c` |
| `crates/core/src/memory.rs` | `dd12097c00eee2c7f7be12a65a0102c30147b0c1bab5d727440173d73f67a373` |
| `crates/core/src/lib.rs` | `ada6b45b855fa83b5c429194a947f720f49f610a8d48e408c2233844deba5683` |
| `crates/core/src/hex.rs` | `82082bd7cfa4776061fe7cb247c4b305cf6e1254f39cc86b6da2e4a9412bf64b` |
| `crates/core/src/display.rs` | `35194479e489ace55beb85126272f4e28fb93fe6dd9be81a5eb4cb9bfd96dbcc` |
| `crates/core/src/peripherals/mod.rs` | `153719e045a28a2b68324d633714bdc59b501e907fdb6b4a6a000738821fe125` |
| `crates/core/src/peripherals/timer8.rs` | `6dcac4aadf37bf88ef20ac7da4835c015580a9a57772f5207aec7dce4596eaf4` |
| `crates/core/src/peripherals/timer16.rs` | `28892bf19178ad8f8033a3c3004867ebfa16f356fa2c0411c84d2a17d48e2559` |
| `crates/core/src/peripherals/timer4.rs` | `d252e56afcc59a2e4a9b148e3e7912806c3f3db9b2129278e6844d4318e03527` |
| `crates/core/src/peripherals/adc.rs` | `e71653f458d5262147048a8c6d48f9a53e3367554b6681776c14190165aaffcc` |
| `crates/core/src/peripherals/pll.rs` | `695b3c0fb3ff2a88b31abac0fb8cbea1578f77f0cce33f1d4f85b7a2cbaeafa4` |
| `crates/core/src/peripherals/spi.rs` | `bf7409dea1090ab653146f3e254dbf81858053264b230b3c8e63414110a05ad6` |
| `crates/core/src/peripherals/eeprom.rs` | `4678c594419c3c3b1c6c84dfa900acde52eb045de4ebcefd62d40ad32879a07d` |
| `LICENSE-MIT` | `ff1c5ae4ce74fb0b21d500da47f0e143623c335b3845e4bcf7b6b8c1dbc127ac` |

## Checks against primary sources

- [avr-libc iom32u4.h](https://github.com/avrdudes/avr-libc/blob/main/include/avr/iom32u4.h) — Verified the Timer4 vector, register locations and bit definitions. We did not copy the header.
- [Arduboy2Core.h](https://github.com/MLXXXp/Arduboy2/blob/master/src/Arduboy2Core.h) — Checked the buttons, OLED, PC6/PC7 speaker wiring and active-low RGB signals on a standard ARDUBOY_10. We did not incorporate the library.

We consulted these sources on 2026-11-28. The main and master branches can change. The specification records what we consulted and what we found. Pin the revision and retain the full license separately if code is incorporated later.

## Forth implementation for 1484 (2026-11-28)

We wrote `state.fs`, `bus.fs`, `cpu.fs`, `loader.fs`, `arduboy.fs` and the tests from this repository's SPECIFICATION.md and the Forth optimization prototype for 1483. We did not reread or copy Rust source, Rust tests, dependency crates or external game ROMs. Retain the notices above and LICENSE-MIT-RUST.txt for the sources behind the existing specification, including opcode classification. The test ROM is an original hand-assembled program described in `tests/roms/sum.md`.

## Forth implementation for 1486 (2026-11-28)

We independently implemented GPIO, SSD1306, PCM, snapshots and their tests from the bundled SPECIFICATION.md. This task used no external code, game ROMs or library source and involved no consultation of GitHub, other websites or other repositories. Wiring and commands follow the sources and design choices already recorded in the specification. See `tests/roms/devices.fs` and `tests/roms/display-sound.md` for the original ROM and manual calculations.

## Task 1487

The Forth implementation of `peripherals/usb.fs`, the USB/WDT regression tests and the game runner follow section 6.6 of the specification. USB ready values implement the approved approximation for startup. They do not perform USB enumeration.

On 2026-11-28 we read [avr-libc iom32u4.h](https://github.com/avrdudes/avr-libc/blob/main/include/avr/iom32u4.h) on GitHub to check the WDTCSR address, WDE/WDCE/WDIE bit numbers, SE/SM bits in SMCR, TWCR=BC and PWM4A/COM4A bits in TCCR4A. We did not incorporate the header, consult other web sources in that step or run the Rust emulator. Record each game's license as listed in its user-provided game.ini. Do not copy ROMs, embed them in tests or redistribute them.

For the register names and bit fields in 1487, we also consulted the [GitHub mirror of Atmel ATDF](https://github.com/avr-rust/avr-mcu/blob/40d15c1c56c34926f0ee3a00cff2ceda491d8389/packs/atmega/ATmega32U4.atdf) without incorporating its contents.
