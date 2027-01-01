# CONSTANT as a number: prototype (4734)

`constant-literal.patch` is a prototype against the source of 0.16.0 (`c20a846`). It is not in the product. A `CONSTANT` in a
definition is compiled as its number instead of a call. Programs do not change and there are no new words. Build with
`-Dconstant-literals=false` to turn it off.

Apply it in a copy (`git apply experiments/constant-literal/constant-literal.patch`), build the source with and without it
(`-Doptimize=fast -Dcpu=baseline -Dstrip=true`), and compare from the repository root with
`python3 experiments/constant-literal/instr.py old=SIGMA new=SIGMA`.

## Results, 2027-01-01, macOS arm64 (Apple M5)

Instructions run by the CPU, new / 0.16.0. This is a count, not a time; the time is not measured yet.

| Load | Ratio |
|---|---:|
| `K +` in a loop | 0.736 |
| `: W K + ;` called in a loop | 0.369 |
| NES | 0.990 |
| ZX Spectrum 48K, 128K | 0.998, 0.997 |
| 6502, Z80, ARM7 | 1.000 |
| 9 other kernels (calls, locals, `+LOOP`, `EXECUTE`, `VALUE`, stack, float, `MIN MAX`, variable) | 0.999 to 1.000 |

- The emulators gain at most 1%: their inner words already have the numbers written out, or tables.
- A short word with a constant can now be expanded (`src/core/inline_calls.zig`). The code area used by six programs did not change.
- All tests pass with it on (1,834) and off (1,828). Images of 0.16.0 can be loaded, and 0.16.0 can load its images.
- `SEE`, the debugger and images still have the name. A definition that forgets its own constant while it runs still gets the error.

## What to keep in mind

- **Do not add a field to `Op` or `State` for this.** Either one changed the code of `runHot`, also with the feature off: 0.4 to
  7% more instructions in loads without constants. A field before `kind` also made the images of 0.16.0 `INVALID IMAGE !`.
  The patch keeps the word id in `code_columns`, which only `--coverage` used; `runHot` is then the same as in 0.16.0.
- With `-Ddebug=false` the table is there only for this, 128 KiB for each machine, also for each task.
