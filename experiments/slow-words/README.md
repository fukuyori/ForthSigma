# Words without an operation of their own: prototype (4736)

**Taken into the source of Sigma on 2027-01-02** (4739), with the words `INLINE-OFF` and `INLINE-ON` of EXTENSION, which stop it for the
definitions that follow. The rest of this file is the record of the prototype.

`slow-words.patch` is a prototype against `6143524` (the source of 0.16.0). It is not in the product. `0<>` `0>` `<=` `>=` `U<`
`MIN` `MAX` `ABS` `?DUP` `-ROT` in a definition are compiled as several operations that the fast loop has (`0<>` as `0= 0=`),
behind the mark that small definitions already have when they are expanded. Programs do not change and there are no new words.
Build with `-Dexpand-builtins=false` to turn it off.

Apply it in a copy, build with and without it (`-Doptimize=fast -Dcpu=baseline -Dstrip=true`), then from the repository root:
`python3 experiments/constant-literal/instr.py old=SIGMA new=SIGMA`, `python3 experiments/slow-words/words.py SIGMA`, and
`check.fs` with both.

## Results, 2027-01-01, macOS arm64 (Apple M5)

Instructions run by the CPU, new / 0.16.0. This is a count, not a time; the times are in the next section.

| Load | Ratio | | One turn of a loop | 0.16.0 | New |
|---|---:|---|---|---:|---:|
| ZX Spectrum 48K, 128K | 0.898, 0.898 | | `I 0<> DROP` | 241 | 94 |
| Z80 | 0.910 | | `I ?DUP IF DROP THEN` | 257 | 128 |
| NES | 0.945 | | `I 5 <= DROP`, `>=` | 256 | 110 |
| ARM7 | 0.998 | | `I 5 MIN DROP`, `MAX` | 257 | 152, 141 |
| 6502 | 1.000 | | `I 5 U< DROP` | 257 | 166 |
| 11 kernels without these words | 0.997 to 1.000 | | `I 5 9 -ROT 2DROP DROP` | 361 | 223 |

- `runHot` is the same as in 0.16.0. All tests pass with it on (1,831) and off (1,828). `check.fs` gives the same results.
- Images of 0.16.0 can be loaded, and 0.16.0 can load its images. `SEE` and the backtrace show the word itself.
- `WITHIN` needs 11 operations and gained 3% only, so it is left out.

## What changes

- **The code area fills faster**: by 0.2 to 3.2% in six programs (Arduboy 24,553 to 25,331 operations).
- `MIN` and `MAX` need two free places on the data stack, `U<` `0>` `ABS` one, and `?DUP` of 0 one. With a stack that is
  full but for that, they now give STACK OVER FLOW.
- After STACK UNDER FLOW in one of them, the stack shown with the error can have an item more.

## Time, 2027-01-02, three machines (4737)

CPU time of the process (user and system), new / 0.16.0, from the medians. The three builds (0.16.0, this one, the
constant one of 4734) ran in turn, one at a time, in an order that changes each round. The output was the same.

| Load | Apple M5, macOS | i7-8700K, Linux | Ryzen 7 7700, Windows |
|---|---:|---:|---:|
| ZX Spectrum 48K, 128K | 0.935, 0.940 | 0.904, 0.913 | 0.981, 0.972 |
| Z80 | 0.898 | 0.885 | 0.994 |
| NES | 0.981 | 0.989 | 0.984 |
| ARM7 | 1.002 | 1.005 | 0.989 |
| 6502 | 0.997 | 1.037 | 0.995 |
| `I 0<> DROP`, `I 0> DROP` | 0.400, - | 0.446, 0.452 | 0.430, 0.405 |
| `I 5 <= DROP`, `>=` | 0.428, 0.422 | 0.495, 0.482 | 0.429, 0.434 |
| `I ?DUP IF DROP THEN`, `I ABS DROP` | 0.544, - | 0.560, 0.531 | 0.542, 0.494 |
| `I 5 MIN DROP`, `MAX` | 0.595, 0.563 | 0.644, 0.628 | 0.619, 0.583 |
| `I 5 U< DROP` | 0.880 | 0.925 | 0.952 |
| `I 5 9 -ROT 2DROP DROP` | 0.595 | 0.797 | 0.598 |
| Loops without these words | 0.994 to 1.010 | 0.995 to 1.002 | 1.000 |

- M5: 9 rounds. i7: builds with the branches aligned (the method of 1492), CPU 2, 3 rounds for the emulators and 5
  for the loops. Ryzen: on Windows, CPU 2, 7 rounds, more turns for each load because the CPU time has steps of 15.625 ms;
  the branches are not aligned.
- i7, instructions (perf, new / 0.16.0): ZX 0.926 and 0.923, Z80 0.926, NES 0.955, ARM7 0.999, 6502 1.000, `U<` 0.681.
  The 6502 load has the same instructions and branches as 0.16.0 and is 3.7% slower; the constant build is 4.3% slower in
  the same way. The cause was not looked for.
- The 18 kernels of `scripts/benchmark-runtime.py` on the i7: 0.997 to 1.005.
- All tests, with it on and off, failures 0: Linux 1,843 and 1,840 (Zig 0.17.1), Windows 1,834 and 1,831. `check.fs`
  gives the same output as 0.16.0 on both.
- The records are in `.work/4737-mac`, `.work/4737` (Linux) and `.work/4737-win` of each machine, outside Git.
