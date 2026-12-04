You are working on tque 1513, round 2, in this repository (ForthSigma, Zig 0.17.1, Linux x86_64, i7-8700K). Claude reviews and measures afterwards. Do not run any git command and do not commit. Write notes in Japanese (code excepted) to `.work/vm-speed/1513/entry-only/notes.md`. Keep all work files (builds, caches, copies, logs) under `.work/vm-speed/1513/entry-only/`.

## Background
Read `.work/vm-speed/1513/notes.md` (round 1) and `.work/vm-speed/1513/candidate.patch` first. Round 1 found that in the current source the FOR and MEM+DO / MEM-DO loop entries are treated as control ops: they leave `runHot` in `src/core/fast_loop.zig`, so the whole loop runs in the canonical loop. That makes for-next / mem-up / mem-down 3 to 5 times slower than plain gforth. Round 1's `entry-tree` handled those entries directly in the fast loop, calling the existing `words_loops.enter` with the State depths and taking the depths back on completion and on error. It got for-next to 0.27× and mem to 0.32× instructions. But it also added runtime-only OpKinds, which raised float-local, char-local and LOGO big instructions by 2 to 4%.

## Task
Make only the FOR and MEM+DO / MEM-DO entries (and anything their tails strictly need) run inside the fast loop.
- Add no new OpKind.
- Do not split LOOP by kind.
- Keep no loop-stack top in locals.
- Do not specialise `+LOOP`.
- Keep the change to `runHot` as small as possible. If a helper is needed, prefer a `noinline` out-of-line function so that the hot switch's register allocation is not disturbed.
- Check that the existing NEXT and LOOP tails already run in the fast loop once the entry is handled there. If a tail does not, handle it with the same minimal approach.
- Keep these behaviours identical to the canonical loop:
  - `LEAVE`, `UNLOOP`, `EXIT`, `CATCH`/`THROW` across the loop;
  - a zero-trip FOR;
  - an empty or invalid MEM range;
  - errors (partial pops, PCs, step counts, `--max-steps`);
  - profile counts;
  - SEE, and dictionary image save/load;
  - L1 native code (`-Dnative-code=l1`).
- Add tests to `src/tests/fast_loop_test.zig` that compare the fast loop with the canonical loop for these cases. Round 1's tests in `candidate.patch` can be reused where they apply.

## Verification
- `zig build test` (the known X11 oversized-reply 2 failures are acceptable).
- `zig build test -Dx11=false -Dnative-code=l1 -Dnative-code-limit-mib=64`.
- Product builds `-Doptimize=fast -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64`, with and without `-Dcpu=baseline`:
  - Arduboy VM and default modes, failed 0;
  - LOGO and turtle suites pass, as round 1 did.

## Measurement
Reuse round 1's `measure.py`, `entry-full.py` and `loop-probes.json`.
- Run all 40 items × 2 builds (baseline and native) against base = the current source.
- Use `--no-native-code` and CPU 2 (taskset). Take a warm-up plus 7 runs with alternating order, and report the medians of `instructions:u`, `cycles:u` and ms.
- Run the measurement serially after every build has finished.
- Acceptance: no item's instructions increase in either build. Treat ratios ≤ 1.002 as noise only if the absolute increase is under 0.01G instructions, and list them explicitly.
- If the change passes, leave it applied in `src/`. Otherwise restore `src/` byte-for-byte, save the patch as `.work/vm-speed/1513/entry-only/candidate.patch`, and say what increased and why, if you can determine it (for example by comparing `runHot` asm).
- End the notes with the result tables and a one-paragraph conclusion.
