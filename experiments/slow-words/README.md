# Words without an operation of their own: prototype (4736)

`slow-words.patch` is a prototype against `6143524` (the source of 0.16.0). It is not in the product. `0<>` `0>` `<=` `>=` `U<`
`MIN` `MAX` `ABS` `?DUP` `-ROT` in a definition are compiled as several operations that the fast loop has (`0<>` as `0= 0=`),
behind the mark that small definitions already have when they are expanded. Programs do not change and there are no new words.
Build with `-Dexpand-builtins=false` to turn it off.

Apply it in a copy, build with and without it (`-Doptimize=fast -Dcpu=baseline -Dstrip=true`), then from the repository root:
`python3 experiments/constant-literal/instr.py old=SIGMA new=SIGMA`, `python3 experiments/slow-words/words.py SIGMA`, and
`check.fs` with both.

## Results, 2027-01-01, macOS arm64 (Apple M5)

Instructions run by the CPU, new / 0.16.0. This is a count, not a time; the time is not measured yet.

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
