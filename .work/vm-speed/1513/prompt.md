You are working on tque 1513 (VM speed: split the loop ops by kind inside the fast loop and keep the loop-stack top close) in this repository (ForthSigma, Zig 0.17.1, Linux x86_64, i7-8700K). Claude reviews and measures afterwards. Do not run any git command and do not commit. Notes in Japanese except code, to `.work/vm-speed/1513/notes.md`; all work files (builds, caches, copies, logs) under `.work/vm-speed/1513/` (the sandbox cannot write outside the work tree). Read `docs/HANDOFF.md` (top two sections) first; recent VM work: 1492 (direct VARIABLE/VALUE ops), 1493 (runtime-only specialized local OpKinds created after compilation, canonical ops kept for images/SEE, Op stays 16 bytes), 1610 (typed locals), 1611 (runHot keeps the PC as an Op address `ip`; State PCs stay Op indices). Reuse the measurement scripts of `.work/vm-speed/1611/` and `.work/vm-speed/1611/round2/` (measure.py etc.) where possible.

## Task (from the tque note)
- `LOOP` checks `Loop.mode` (normal, countdown, memory_up, memory_down) every iteration although the mode is known at compile time. Give DO's LOOP, FOR's NEXT and MEM+DO's LOOP separate runtime ops (runtime-only OpKinds in the 1493 style if they must not appear in images/SEE).
- `+LOOP` with a positive literal step: an op that decides the end with one unsigned compare.
- Keep the loop-stack top in fast-loop locals so `I` reads it without a depth check; design `I` outside DO (LoopMismatch) separately for the compile-time-known case and the runtime case (EXECUTE etc.).
- Put `index` and `limit` first in `defs.Loop`.
- The empty loop is already as fast as gforth, so the effect may be small. Each item is separate and measurable; drop any item without a gain.

## Rules
- Behaviour identical: results, errors (LoopMismatch, LEAVE, UNLOOP, EXIT inside loops, CATCH/THROW across loops, ?DO skipping, +LOOP boundary crossing incl. negative/overflow steps, FOR/NEXT, MEM+DO), SEE output, SAVE/LOAD images, profiling/counting loops, native code L1 (`src/core/native_l1.zig` reads loop_stack and Loop.mode; keep it correct and its offsets in sync if Loop changes).
- Add tests comparing the fast loop with the canonical loop for all loop kinds and edge cases (src/tests/fast_loop_test.zig patterns).

## Verify
`zig build test` in standard and `-Dx11=false -Dnative-code=l1 -Dnative-code-limit-mib=64` (known X11 oversized-reply failures listed separately); Arduboy `emu/arduboy/tests/run.fs` failed 0 VM and default with the product build; LOGO `emu/logo/test-logo.fs` 19830 and `test-turtle.fs` 3415 (they spawn `zig-out/bin/sigma`; point it at your product); SEE/image/profile compatibility as in 1611.

## Measure
Products: `-Doptimize=fast -Dcpu=baseline -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64` and the same without `-Dcpu=baseline` (native). base = unmodified HEAD copy. `--no-native-code`, CPU 2, perf instructions:u and cycles:u between BENCH-READY and BENCH-DONE, warmup 1 + 7, alternating. Items: all `scripts/benchmark-runtime.py` cases, `.work/1611/float-probe.py` cases, loop probes you write (DO LOOP, ?DO, +LOOP literal/variable/negative, FOR NEXT, MEM+DO, nested loops with I J, LEAVE), `.work/vm-speed/1610/{float-local,float-address,char-local}.fs`, LOGO big (`.work/vm-speed/1610/logo-big.fs` + `drawing-big.lg`, checksum 3249829163), Arduboy main workload (`.work/arduboy/1609/long.fs`, feed `xxx`, BENCH-STATE `6891 583833198 189034 2809268015`). Ablation per item. Acceptance (Claude decides): no item's instruction count above base in either build; report time too (i7 layout moves single items ±10-20%, so instruction counts decide here; Claude will get cross-machine timings). Compare loop probes with plain gforth (`/usr/local/bin/gforth`).

## Report
`.work/vm-speed/1513/notes.md`: design per item, changed files/functions, ablation table, full tables (baseline/native; base/new; gforth), verification, open questions (do not decide them). Leave the final candidate applied in `src/` only if every item meets the acceptance; otherwise restore `src/` and keep the candidate as a patch. If no item pays, say so with numbers.
