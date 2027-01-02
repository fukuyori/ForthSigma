# VM design lessons from the Gforth implementation

English · [日本語](GFORTH_VM_REFERENCE.ja.md) · [Index](README.md)

2026-11-15. Supplement to Sigma's [performance improvement plan](../plans/VM_PERFORMANCE_PLAN.md). This review uses Gforth commit `c479e1eec66dd57a2441c3020177267ba70d3bdc`. The installed Gforth 1.0.2 used for timing comparisons may have a different build or source revision.

## Source files reviewed

| File | Scope and findings | Application to Sigma |
| --- | --- | --- |
| [engine/engine.c](https://github.com/forthy42/gforth/blob/c479e1eec66dd57a2441c3020177267ba70d3bdc/engine/engine.c#L516) | `gforth_engine` declares ip, sp, fp, lp and other variables locally, using `register` and target-specific macros. Some configurations also cache TOS. | Compare this with the proposal to keep Running local. Register allocation in Zig needs separate verification. |
| [engine/threaded.h](https://github.com/forthy42/gforth/blob/c479e1eec66dd57a2441c3020177267ba70d3bdc/engine/threaded.h#L100) | Defines dispatch by configuration. The path reviewed uses jumps to computed labels and NEXT. | Investigate common per-instruction costs and call boundaries. Porting computed goto or a threading scheme to Sigma is outside the proposal. |
| [prim, lines 500–620](https://github.com/forthy42/gforth/blob/c479e1eec66dd57a2441c3020177267ba70d3bdc/prim#L564) | `(try)` saves VM stack positions and other state. `uncatch` restores the previous handler. `fast-throw` restores the saved VM state and continuation target. | Identify the state saved and restored at exception boundaries. Check the correspondence with Sigma's CatchContinuation and CatchContext. |
| [except.fs](https://github.com/forthy42/gforth/blob/c479e1eec66dd57a2441c3020177267ba70d3bdc/except.fs#L70) | The high-level CATCH uses TRY, EXECUTE, UNCATCH and related words. Other words handle backtraces and suppression. | Study the separation of normal instruction processing from exception handling. No TRY syntax will be added. |

We retrieved the pinned files from GitHub and recorded each blob SHA and the ranges examined in `.work/gforth-vm-reference/manifest.json`. The original files reside only in that directory. None were copied into Sigma's src tree. We verified the GPL-3.0-or-later notice and will reuse neither code nor macros.

## Implications for the plan

1. **Identify who owns the execution state.** Treat the values in the loop as authoritative during execution. Tabulate what must be saved and restored at exception, dynamic call and host reentry boundaries. Gforth's variable declarations alone cannot establish that sharing pointers in Sigma is slow.
2. **Keep exception frames in VM state.** Preserve Sigma's avoidance of host recursion and its ability to recover from reaching the configured call limit. Keep Gforth's raw return stack layout and machine code addresses out of Sigma's logical memory.
3. **Check boundaries in generated code.** Inspect whether local state stays in registers, whether more spills and reloads occur around helper calls, and what remains in normal dispatch. The effects of C's `register` and computed goto cannot be assumed to carry over to Zig's `switch`.
4. **Treat caching the whole stack as a separate major change.** Making sp/fp or TOS local would require additional handling for Sigma's capacity checks, public State, callbacks and partial stack effects on exceptions. Keep that work separate from the present proposal, which covers only Running.
5. **Avoid inferring implementation causes from performance ratios.** The comparison with Gforth-fast spans differences in engines, generation steps, compilers and target settings. A claim of a 10-fold improvement from one technique would require measuring its contribution.
6. **Use generated code to decide where rare operations belong.** agy suggested checking for excessive inlining of exception helpers across multiple branches. Only if this proves problematic should we test disabling inlining and marking paths cold, one at a time. This investigation is now part of A2. The effect of Gforth's division of work on Sigma remains to be measured. A cold hint and a directive preventing inlining are independent controls.
7. **Preserve differences in exception word preconditions.** Gforth's `fast-throw` primitive in this revision assumes a nonzero input and a valid handler. Sigma's `words_diagnostics.zig` treats 0 as a no-op and forwards a nonzero input as a RuntimeError to the existing propagation and uncaught error reporting paths. Copying an internal Gforth primitive must never remove Sigma's checks or alter its behavior.

## Scope of this review

This static source review covers neither full reproduction of the Gforth build settings nor verification of generated code or speed for the candidate changes. The plan still preserves Sigma's OpKind, Builtin IDs, saved format and existing features. Measure the current and candidate versions under identical conditions to determine the actual benefit.
