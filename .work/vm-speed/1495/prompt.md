You are working on tque 1495 ("D: reduce the per-instruction common cost") in this repository (ForthSigma, Zig 0.17.1, Linux x86_64, i7-8700K). This round is ANALYSIS ONLY: do not modify anything under `src/` or `build.zig` permanently; experiments go in copies under `.work/vm-speed/1495/`. Do not run git commands. Notes in Japanese (except code) to `.work/vm-speed/1495/notes.md`.

## Context (read first)
- `docs/HANDOFF.md`, top section.
- `.work/vm-speed/1513/notes.md` and `.work/vm-speed/1513/entry-only/notes.md`: adding any path to `runHot` in `src/core/fast_loop.zig` changed register allocation; e.g. the normal LOOP iteration gained an rsi spill/restore. Instructions rose 1–4% on unrelated items.
- `tque show 1495` lists the original ideas:
  - halted check;
  - end-position check;
  - error return values;
  - stack range checks (must stay; only reduce how often they run);
  - Op size (1-byte kind + 1 cell);
  - threaded dispatch with labeled switch continue.

  Note that `runHot` already uses `continue :dispatch` and only checks `halted` at external boundaries, so some of these are already done.

## Goal
Find out where the per-op instructions in `runHot` go today, and rank concrete changes by expected gain.

## Steps
1. Build the products: `-Doptimize=fast -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64`, both with `-Dcpu=baseline` and without it.
   - Also make `-Dstrip=false` copies for analysis.
   - Emit asm by temporarily adding `b.getInstallStep().dependOn(&b.addInstallFile(exe.getEmittedAsm(), "sigma.s").step);` in a copied tree's `build.zig`. The label is `.Lcore.fast_loop.runHot:`.
2. Annotate the dispatch sequence and the handlers of the hottest ops. Count the instructions for:
   - the common prologue/epilogue per op: fetch, index, jump;
   - stack bound checks;
   - spills and reloads;
   - State field loads and stores (`data_depth`, `float_depth`, etc.).
3. Use `perf record -e instructions:u` (and cycles) with `--no-native-code`, `taskset -c 2`, on these items:
   - `scripts/benchmark-runtime.py` items empty-loop, loops, locals-read, float-local, char-local, emulator-like;
   - LOGO big and Arduboy long. Find the commands in `.work/vm-speed/1513/entry-full.py` or `measure.py`.
   
   Attribute the samples to handler blocks in `runHot`.
4. From this, list candidate changes with an estimated instruction saving per item, a risk, and whether each is likely to disturb register allocation. Examples to evaluate (not limited to):
   - keep the data-stack depth or pointer in a register rather than in State;
   - drop a redundant bounds check by checking once per basic block or per superinstruction;
   - shrink Op;
   - split cold handlers out of `runHot` (`noinline`, or `@branchHint(.cold)`) to relieve register pressure;
   - reorder the State fields used by hot ops.
5. For at most 2 of the most promising candidates, you may make quick prototypes in copies and measure the instructions over all 40 items × 2 builds. Use `.work/vm-speed/1513/entry-full.py`: warm-up plus 7 runs, alternating order, medians. Report these as evidence only.

## Deliverable
`notes.md` with:
- the asm findings;
- the per-item attribution tables;
- the ranked candidate list;
- the results of any prototypes;
- a clear recommendation for what to implement next.

`src/` must be byte-identical to the starting state at the end (record SHA-256 before and after).
