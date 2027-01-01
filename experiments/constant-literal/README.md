# CONSTANT as a number: prototype (4734)

`constant-literal.patch` is a prototype against the source of 0.16.0 (`c20a846`). It is not in the product. A `CONSTANT` in a
definition is compiled as its number instead of a call. Programs do not change and there are no new words. Build with
`-Dconstant-literals=false` to turn it off.

Apply it in a copy (`git apply experiments/constant-literal/constant-literal.patch`), build the source with and without it
(`-Doptimize=fast -Dcpu=baseline -Dstrip=true`), and compare from the repository root with
`python3 experiments/constant-literal/instr.py old=SIGMA new=SIGMA`.

## Results, 2027-01-01, macOS arm64 (Apple M5)

Instructions run by the CPU, new / 0.16.0. This is a count, not a time; the times are in the last section.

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

## Time, 2027-01-02, three machines (4735)

CPU time of the process, new / 0.16.0, from the medians. The method, the rounds and the records are those of
`experiments/slow-words/README.md`.

| Load | Apple M5, macOS | i7-8700K, Linux | Ryzen 7 7700, Windows |
|---|---:|---:|---:|
| ZX Spectrum 48K, 128K | 0.999, 0.998 | 1.008, 0.998 | 0.986, 0.988 |
| Z80 | 1.003 | 0.999 | 0.989 |
| NES | 0.991 | 1.012 | 0.984 |
| ARM7 | 1.006 | 1.011 | 0.971 |
| 6502 | 1.009 | 1.043 | 0.975 |
| `K +` in a loop | 0.914 | 0.688 | 0.633 |
| `: W K + ;` called in a loop | 0.352 | 0.320 | 0.258 |
| Loops without constants | 0.993 to 1.008 | 0.994 to 1.005 | 0.988 to 1.000 |

- The emulators do not gain. On the Ryzen the loads with the same instruction count (ARM7, 6502, Z80) are 1 to 3%
  shorter; the branches of those builds are not aligned.
- i7, instructions (perf): ZX 0.997 and 0.996, NES 0.987, Z80, ARM7 and 6502 1.000, `K +` 0.631.
- Kernels of `scripts/benchmark-runtime.py` on the i7: variables 0.803, constant-literal 0.757, the other 16 0.999 to 1.005.
- All tests, with it on and off, failures 0: Linux 1,846 and 1,840, Windows 1,837 and 1,831.
- **Not taken into the product** (the user, 2027-01-02): the emulators do not gain, and the table costs 128 KiB for each
  machine and task with `-Ddebug=false`. The patch stays here.
