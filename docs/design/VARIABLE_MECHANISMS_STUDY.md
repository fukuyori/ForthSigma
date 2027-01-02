# Evaluating four new variable mechanisms (tque 1505)

English · [日本語](VARIABLE_MECHANISMS_STUDY.ja.md) · [Index](README.md)

2026-12-03. Codex drafted the specifications, built prototypes and ran measurements. Claude reviewed the work.

**User decision (2026-12-03)**. Reject all four proposals. For Arduboy task 1500, pass values on the stack only. Implementation tasks 1504 and 1506–1509 were deleted. Keep this record in case we need to revisit the designs. The draft below predates the decision, including its recommendations and open questions. See “New variable mechanisms (1505)” in [DECISIONS.md](DECISIONS.md).

The prototypes and raw measurements are in `.work/1505/` (`notes.md`, `proto/` and JSON files). Production `src/` was untouched.

## Key considerations

- Start 1500 by rewriting with ordinary stack operations. The readability gains from proposal 1 need not be a prerequisite.
- Consider proposal 1 later. It requires compile-time proof of named slot positions. We measured the low-level instructions such a compiler would emit.
- Consider proposal 2 later. It suits consecutive decode cache fields but adds implicit state and calling conventions. Compare it with ordinary stack operations.
- Consider proposal 3 later. It reduces explicit masking and instruction counts. Never read AVR registers with I/O hooks directly.
- Defer proposal 4 for this performance objective. Revisit it if there is an independent need to express initialization invariants. The hottest Arduboy variables represent mutable hardware state, unsuitable for SEAL.

## Evidence and scope of comparison

Sources examined include `docs/measurements/VM_SPEED_BASELINE.md`, `docs/design/NATIVE_CODE_DESIGN.ja.md`, `scripts/benchmark-runtime.py`, `.work/1564/real/{realbench.py,notes.md,arduboy.fs,workload.json}`, `.work/arduboy/1499/{notes.md,after-profile.stderr,profile-top15.json}`, the current CPU and peripheral code and generators, `src/core/{fast_loop,lint,task_policy,task_memory,address_registry,image_format,inline_calls,decompiler}.zig`, exception handling and image restoration.

The 1497 document includes earlier Windows measurements. We did not use those absolute times as denominators for Linux. The post-1499 profile contains 184,392,057 instructions. Adding SELF and TOTAL would double count. Since `--profile` suppresses inlining, its instruction reduction ratio does not predict elapsed time savings in normal runs. The fixed 1943 test requested 160,000 cycles after reset and executed 160,001. It may not represent a whole game with continuous rendering and input.

The fast loop keeps data depth and PC in host locals. This suits index checks in proposal 1 and immediate offsets and bounds checks in proposal 2. The native code design still applies, but all runs and measurements here used the VM. No speculative native performance gains are included.

## Applications and examples

`STACK{ ... }`, `STO`, `>A`, `A@` and `BFIELD:` illustrate possible syntax. The prototype's `P1505-*` names are outside the public naming proposal. The constant immediately before `A@` is a byte offset consumed at compile time.

### 1. CPU-DECODE / CPU-GET — strongest case for proposal 2

Current code (around `cpu.fs:258`, also used by the generator)

```forth
: AB@CPU-GET ( field -- n ) CELLS AB@CPU-SLOT @ + @ ;
: AB@CPU-DECODE
 AB-PC@ 8 * CELLS AB@CPU-CACHE + AB@CPU-SLOT !
 0 AB@CPU-GET IF
 0 AB@CPU-GET AB@CPU-XT ! 1 AB@CPU-GET AB@CPU-D !
 \ remaining fields and cache miss handling
 THEN ... ;
```

The ordinary stack version retains the row address. Current Forth supports this without callee depth declarations.

```forth
AB-PC@ 8 * CELLS AB@CPU-CACHE +
DUP @ IF
 DUP @ AB@CPU-XT ! DUP 8 + @ AB@CPU-D !
 \ remaining fields; preserve row below temporary values
THEN DROP
```

Proposal 2 uses the 64-byte row as its base.

```forth
AB-PC@ 8 * CELLS AB@CPU-CACHE + 64 >A
0 A@ IF 0 A@ AB@CPU-XT ! 8 A@ AB@CPU-D ! ... THEN
```

Calling a classifier or hook while retaining the base requires proof that the call preserves A or explicit save and restore. Our copy satisfies this by restricting A to this operation. The prototype retains the original SLOT write for a conservative comparison.

In 1499, GET ran 970,457 times with 6 SELF instructions each. Replacing an argument literal, call and 6 body instructions with one fixed read saves 7 × 970,457 = 6,793,199 instructions. Saving 7 on each of 4,576 SAVE calls removes another 32,032. Deduct setup costs for 108,337 executions. Retaining SLOT in proposal 2 adds DUP, a length literal and setup, or 3 × 108,337 = 325,011 instructions, leaving about 6.5 million net savings. Ordinary stack code also cuts the 8 instructions for argument, call and body to 4 with `DUP off + @` (fewer at offset 0). Only the incremental savings are unique to the new mechanism.

### 2. GPIO-PORT — simplify the stack before proposal 1

Current code (`peripherals/gpio.fs:46`)

```forth
DUP AB@GPIO-INDEX >R
AB@GPIO-DIRTY @ 1 R@ LSHIFT AND IF
 DUP AB@GPIO-COMPUTE AB@GPIO-CACHE R@ + C!
 AB@GPIO-DIRTY @ 1 R@ LSHIFT INVERT AND AB@GPIO-DIRTY ! THEN
DROP AB@GPIO-CACHE R> + C@
```

Ordinary stack version in the copy

```forth
DUP AB@GPIO-INDEX
DUP 1 SWAP LSHIFT AB@GPIO-DIRTY @ AND IF
 OVER AB@GPIO-COMPUTE OVER AB@GPIO-CACHE + C!
 AB@GPIO-DIRTY @ 1 2 PICK LSHIFT INVERT AND AB@GPIO-DIRTY ! THEN
NIP AB@GPIO-CACHE + C@
```

Direct substitution under proposal 1 turns `2 PICK` in the dirty check and clear operation into one read at index 2. The final ordinary stack version replaces PICK in the check with DUP/SWAP as shown above at the same instruction cost. Each other OVER already costs one instruction. Naming it gives no speedup. Conceptually, use `STACK{ port index } ... index ...` and remove both slots at the end, returning only the value.

Across 664,362 calls, the ordinary stack saves one instruction per clean path by removing >R and R> and replacing R@ with two stack operations. In the initial PICK version the dirty check ran 664,362 times and clear ran 9 times. Proposal 1 saves another 664,371 instructions over that version and 2 × 664,362 = 1,328,724 over current code. GPIO-COMPUTE ran only 10 times including direct calls, so replacing all its locals would help little. GPIO-PORT dominated the 1564 baseline, a finding that cannot be extrapolated past 1499.

### 3. EE-READY — eliminate duplicate reads with existing words

Current code

```forth
AB@EE-ACTIVE @ 0= IF EXIT THEN
AB@EE-DEADLINE @ 0= 63 AB@BUS-RAW@ 8 AND 0<> AND
AB@STATE-FLAGS 9 CELLS + !
63 AB@BUS-RAW@ 8 AND 0<> AB@STATE-MASKS 9 CELLS + !
```

Ordinary stack version (run in the copy)

```forth
AB@EE-ACTIVE @ 0= IF EXIT THEN
63 AB@BUS-RAW@ 8 AND 0<> DUP AB@EE-DEADLINE @ 0= AND
AB@STATE-FLAGS 9 CELLS + !
AB@STATE-MASKS 9 CELLS + !
```

Only active calls among the 261,547 replace the repeated `63 RAW@ 8 AND 0<>` with DUP. The literal, call, 4 SELF instructions in RAW@, 2 for masking and 1 for 0<> cost 9. Reducing this to 1 saves 8, at most 2,092,376 across all calls. Profiling again showed 219,533 active calls, saving 8 × 219,533 = 1,756,264 instructions. Proposal 3 must preserve hooks at `STATE-DATA+63`. RAW@ reads a byte. A cell BF@ would also read the adjacent 7 bytes.

### 4. TIMER-ADVANCE — readability in proposal 1 and setup cost in proposal 2

Main part of current code

```forth
>R SWAP OVER CELLS AB@TIMER-RATES + @ *
OVER 1 AB@TIMER-S @ + R>
2DUP MOD 3 PICK 1 AB@TIMER-S ! / SWAP
```

Proposal 1 turns `3 PICK` into one named read at a fixed position.

```forth
\ after binding the live timer position as t
2DUP MOD t 1 AB@TIMER-S ! / SWAP
```

The compiler must prove that the name denotes the same position across branches and prevent ordinary consumption and automatic removal from freeing the same slot twice. Only running timers save one instruction, at most 433,492 across 433,492 calls (0.24% of all instructions).

Proposal 2 starts with `t 17 * CELLS AB@TIMER-STATE + 136 >A`, uses `8 A@` and `8 A!` for the remainder and `0 A@` for the counter. TIMER-S (8 SELF instructions plus call, field literal and @) becomes one fixed read, but every timer needs setup. If TIMER-TICKS or RESCHEDULE can change the base, saving it costs extra. The 1,615,410 calls to TIMER-S include dynamic fields, address uses and other timers, so we cannot count them all as savings. This rewrite was outside the hardware comparison.

### 5. CPU-FLAGS — proposals 1 and 3 apply but have limited impact

Current code

```forth
AB@CPU-MASK ! AB@CPU-H ! AB@CPU-C ! AB@CPU-V ! AB@CPU-RESULT !
AB@CPU-RESULT @ 7 RSHIFT 1 AND AB@CPU-N !
AB@CPU-N @ 2 LSHIFT AB@CPU-RESULT @ 0= 1 AND 1 LSHIFT OR ...
```

Sketch of proposal 1

```forth
: FLAGS ( result v c h mask -- )
 STACK{ result v c h mask }
 result 7 RSHIFT 1 AND STACK-NAME n
 n 2 LSHIFT result 0= 1 AND 1 LSHIFT OR ...
 \ pass final byte through the existing SREG write hook
;
```

Sketch of proposal 3 (if RESULT remains a cell variable)

```forth
7 1 BFIELD: SIGN7
AB@CPU-RESULT SIGN7 BF@ AB@CPU-N !
```

Reducing `addr @ 7 RSHIFT 1 AND` from 6 instructions to 2 with `addr BF@` saves 41,572 across 10,393 calls. Proposal 1 or an ordinary stack can go further by eliminating storage and reloading of RESULT. Saving five arguments in temporaries takes 5 × 2 instructions. Named slots avoid initial stores but require adjusting subsequent indices, cleanup and CPU-wide use of globals. These 10 instructions alone save at most 103,930, excluding shorter references.

### Other applications

CPU-PENDING leads with 98,334 calls and 23,500,557 SELF instructions but already uses loops and the ordinary stack. One base fits the two arrays of flags and masks poorly. Account for algorithmic search improvements separately. TIMER-S, BUS-RANGE and BUS-RAW@ are already short. Proposal 1 could cover A/B/RESULT temporaries in generated ADD/SUB and similar CPU code. Keep D/R/K, caches, snapshots and hardware state shared. Proposal 4 might cover immutable generated descriptor tables and initial settings, though existing CONSTANT values can already become literals. Never seal CPU-CACHE, EEPROM, GPIO or timer state.

## Common requirements

Apply the same logical memory checks as `@ ! C@ C!`. Keep host pointers out of cells. Check signed overflow in address+offset and return -9 on failure. Use `writeCell` or equivalent to reach `address_registry.written()` on every write. Apply existing registration rules to stack writes later used as image addresses.

Initially `task_policy.checkOp` rejects the new instructions in workers with InvalidExecutionToken (-261) instead of -14. Future support must check permissions, cancellation, revocation and workload limits as `task_memory` does before and after each access as well as during setup. Register copies in snapshots cannot establish authority.

Preserve the 1491 rules for `--max-steps`, `--profile`, WATCH and single stepping. Model immediate references as the primitive sequences in the public specification, matching counts, stop PC, post-write WATCH and error precedence. Reproduce intermediate stack states if the limit expires mid-sequence. Use one instruction in the unobserved fast loop. Under observation expand the sequence or step through it with a continuation position. Counting only one step would violate these requirements.

Add an image version or feature bit for production. Older executables must reject unknown instructions. Before loading, validate tags, immediate ranges, word types, field widths, named slot bounds, corresponding cleanup and jump entry constraints. Return -264 (InvalidImage) for malformed images. Save only definitions and descriptors. Runtime state such as A starts unset after full restoration.

## Proposal 1 — named stack positions

### Candidate public syntax and effects

- `STACK{ a b }` binds the top two cells in declaration order at their current positions (`x y -- x y`). Check depth on frame entry. Leave standard `{: :}` unchanged.
- `STACK-NAME t` binds a new name to the top cell (`x -- x`). Reject duplicate names within a scope.
- `a` duplicates the slot (`... -- ... x`). Emit `stack_read n` with n immediate at that program point.
- `STO a` consumes a value and updates the slot (`... x -- ...`). Emit `stack_write n` using n after popping the value.
- `;` and `EXIT` remove live slots bound by this definition and preserve return values above them in order. Specify cleanup instruction counts and movement explicitly.

Names denote positions. SWAP exchanges values while leaving names in place. Reject ordinary pops or callee inputs that consume a live named slot at compile time. Duplicate the value by name to pass an argument. If this proves restrictive, reassess its usefulness for 1500. Depth changes alone cannot distinguish a consumed value from its replacement at the same height.

### Applicability, proof and errors

Allow only in colon definitions (-14 during interpretation). Return -259 for references before declaration, duplicate names, slot consumption, unknown effects, EXECUTE, variable effects or inconsistent depths or slot sets at joins. Analysis failures involving named references must be errors. Recursion needs an explicit verified fixed effect. Loop entry and back edges must agree on slot sets and depth.

The existing `Effect` in `lint.zig`, built-in effect table and CFG join analysis could be reused. The current analysis issues warnings, allows unknown effects and uses i16 depths, inference and user declarations. Proof requires bounded checked arithmetic, live slot sets and verification of declarations. Reject mutable targets such as DEFER or pin them to a verified generation.

At runtime check at least `n < depth` (-4 on underflow), push capacity (-3) and bounds of frame and cleanup information. Names cannot yield addresses. On THROW restore name frames alongside existing CATCH depth restoration. As with ordinary stack operations, updates to bindings outside CATCH persist. Avoid repeating normal return cleanup for frames unwound by THROW.

### Interaction with existing features

FORGET and MARKER discard definitions and debug names together. Existing restrictions govern invalidating executing definitions. Inlining preserves cleanup boundaries even for unchanged relative n and keeps caller and callee names separate. Skip inlining if proof would be lost. SEE should show original declarations, names and low-level indices. Teach lint the effects and cleanup. Native code uses immediate stack positions and synchronizes actual depth and frames when switching to or from the VM. Named register values must be recoverable in the existing state at CATCH and WATCH boundaries.

This introduces stack position declarations distinct from standard locals. Standard `PICK` consumes a runtime index. This instruction uses an immediate. No gforth syntax equivalence or compatibility is claimed. We did not consult gforth source.

## Proposal 2 — bounded base register

### Candidate public words

| Word | Stack effect and meaning |
|---|---|
| `>A` | `( addr u -- )`. Check and set a half-open range in VM memory. u=0 sets an empty range that allows no access |
| `A-OFF` | `( -- )`. Clear the register |
| `A-SAVE` | `( -- addr u flag )`. Unset returns 0 0 false. A configured empty range returns true |
| `A-RESTORE` | `( addr u flag -- )`. Recheck as for >A on true, clear on false. Require a canonical boolean |
| `off A@` / `off A!` | Compile time `( off -- )`, runtime `( -- x )` / `( x -- )`. Immediate byte offset |
| `off AC@` / `off AC!` | Same effects with byte reads and writes. Use byte operations exclusively |

Allow offsets from zero through maximum Cell. Reject negative or unrepresentable values at compile time with -259 and malformed image immediates with -264. The first version omits dynamic offsets. Return -9 for unset A, off+size out of bounds, negative length, overflow in addr+u or addr+off, or access outside memory. Use -4 for underflow, -3 for insufficient push space when saving, -24 (InvalidNumber) for noncanonical flags and -14 for compile-only violations. Failed setup preserves A until the exception reaches CATCH, where the clearing rule below takes precedence.

### Safety and lifetime

Verify the entire range lies within VM memory during setup. At runtime check `off <= len && size <= len-off` and use normal reads and writes with checked addr+off. Retain checks in production. Verifying fixed off and size at definition time cannot establish safety because A is dynamic. Reduce bounds checking to roughly one comparison (`len >= end`) only if off+size is safe to compute as a constant. Keep permission checks separate.

Each State (worker) owns A, initially unset at startup and after a full image restore. Ordinary calls use caller-save. Words that use A declare a clobber attribute separately from the stack comment and callers save it explicitly. We recommend clearing A when CATCH intercepts an exception and keeping the callee's setting on normal return. This avoids silently reviving an old range and requires user approval. Clear A on uncaught exceptions too.

Clear A when FORGET, MARKER, image replacement, freeing or shrinking memory invalidates the range. The three saved cells confer no authority. Revalidate them on restore. Ordinary @ may allow access to a freed VM address. Stronger lifetime guarantees tracking ownership or generation would require a separate design that saves a generation token.

SEE shows range operations and immediate byte offsets. In addition to stack effects, lint propagates A state (unset, set or unknown) and clobber attributes. Preserve side-effect order during inlining. A dedicated host register is optional for native code. Synchronize addr,len,valid in the same State at VM/native boundaries. Never persist converted host addresses.

Standard Forth has no A register. This narrows the range allowed by `@`. Compatibility with gforth internal registers is outside the rationale.

## Proposal 3 — bit-field variables

### Candidate public words

`lo width BFIELD: name` has definition-time effect `( lo width -- )`. Compiling the name supplies a field descriptor. `addr name BF@` has runtime effect `( addr -- u )` and `x addr name BF!` has `( x addr -- )`. Each compiles into one instruction with immediate lo,width. Never return a host pointer by executing name alone or embed arbitrary structure addresses in descriptors.

Number the least significant bit of a 64-bit cell as 0. Require 0<=lo<64 and 1<=width<=64-lo. Reject zero width or overflow with -259 at definition time and -264 in malformed images. Zero-extend reads. On writes insert only the low width bits and preserve the rest. Document truncation. Special-case full 64-bit masks to avoid shifts by 64. Defer signed extraction. Use -9 for invalid addresses, -4 for underflow and -14 for compile-only violations. Reject compilation if the descriptor cannot become an immediate. Never fall back to unchecked pointers.

Prove mask safety at definition time. Use normal cell bounds checks at runtime. BF! performs a non-atomic read-modify-write with normal write notification. Concurrent updates of one cell require separate exclusion rules. Never use cell operations on AVR byte registers. A future byte variant would need a maximum width of 8 and separate C@/C! checks.

Initially reject worker use. Future support needs separate read and write permissions and cancellation checks around accesses. SAVESYS saves only descriptors and immediates. Recompute masks and verify ranges. FORGET and MARKER discard descriptors. Treat compiled immediates independent of their original name like constants while preserving name generations for SEE. Inline only if operation order and WATCH/step expansion survive. For lint use BF@ (1--1) and BF! (2--0). Native shift/and/merge lowering must account for full width, sign extension and RMW observation boundaries.

This extension can be expressed with standard `RSHIFT AND` and `@ !`. We claim no compatibility with external bit-field words. Preserve existing I/O side effects and permissions.

## Proposal 4 — SEAL after initialization

### Candidate public words and state machine

- `SEALABLE name`, `( -- )`, creates an uninitialized cell value with a private address. Existing VARIABLEs cannot be sealed retroactively.
- `x INIT name`, `( x -- )`, updates an unsealed value and marks it initialized. Compile a dedicated store holding the word id resolved from the name.
- `SEAL name`, `( -- )`, changes initialized to sealed. Repeating the operation succeeds. Uninitialized values return -9.
- `name`, `( -- x )`, returns -9 before initialization. Use a dedicated read until sealed. References compiled after sealing may become literals.

For INIT on sealed values we propose -20, corresponding to a standard write to read-only memory. This requires adding a dedicated RuntimeError entry. Use -259 for wrong name type, the existing invalid execution token error for invalid word ids, -14 for interpretation/compilation restrictions and -4 for underflow.

Preventing writes through aliases is essential. Even if `ADDR` and `>BODY` are rejected, integer VM addresses can be guessed. The proposed production design uses dedicated VM cells. INIT goes through writeCell → address_registry.written(). SEAL registers the range in a mandatory write-protection table. All writes, including !, C!, +!, MOVE, FILL, direct host memcpy and image append, must check the table and return -20 even through aliases. Check entire bulk ranges before modifying memory. Multiple protected regions can require several comparisons, slowing existing writes. Dedicated stores also check word id, type and state every time. A host value field that skips notification would violate the common rules in 1504. Limiting the first version to integers is simplest. Sealing addresses would require separate approval including registration and image relocation.

CATCH/THROW preserves successful sealing even during exceptions, as for ordinary variable updates. Initially reject worker initialization, sealing and reads. Design future sharing around immutable value transfer. SAVESYS persists and validates initialized/sealed state and value. Reject sealed but uninitialized entries, invalid types and invalid generation references. Unlike A, this state belongs to the persistent definition.

FORGET and MARKER invalidate the word id generation and remove its write protection before reclaiming storage. Image append preserves existing sealed ranges and installs protection after copying new regions. Verify code disposal and generations so stores compiled before sealing cannot modify another value after id reuse. Earlier reads may remain dynamic. Inlined constants after sealing follow CONSTANT rules. SEE displays state, INIT and SEAL. Lint distinguishes fixed effects and immutability. Native code folds only sealed values. Keep earlier code dynamic and avoid JIT replacement or invalidation in the first version. Apply write protection to general native stores. Reject SEAL while unprotected generated code survives.

Standard VALUE/TO allows later changes. This proposal leaves existing VARIABLEs intact. It draws on neither gforth source nor proprietary features.

## Prototype scope and differences from a production implementation

`proto/` is a copy with its own build.zig. It uses a private experimental encoding combining `.local_address` with high tag `0x1505`. Only this tag branches in the fast and counting loops. Normal locals retain their semantics. Replace the encoding with dedicated OpKind and image feature version on adoption.

- Proposal 1 uses `P1505-R:n` and `P1505-W:n` with manually determined indices. No compiler for scopes, depth proofs or cleanup exists in the prototype. Results cover only these instructions.
- Proposal 2 uses `P1505-ASET`, `P1505-A@:off`, `P1505-A!:off`, `P1505-AOFF` and `P1505-A@STATE`. Cells only, offsets 0..16,777,215. The last helper saves two cells, conflating empty and unset ranges. The public proposal uses three.
- Proposal 3 uses `P1505-B@:lo:width` and `P1505-B!:lo:width` on VM cell addresses via ordinary reads and writes.
- Proposal 4 has no prototype. Ensuring immutability across general writes costs too much to justify a mock SEAL.

The prototype also rejects worker operations, validates image immediates, clears A on full restore and exceptional CATCH, displays low-level instructions in SEE and supports basic lint effects. It counts new instructions as one for profile/max-steps. Production would need the 1491 expansion for intermediate states and step counts. Measurements exclude automatic cleanup in proposal 1 and differences from standard locals. A uses ordinary VM bounds and conservative clearing on dictionary invalidation without generation tracking for freed VM ranges.

## Measurements

### Conditions and validation

Linux x86_64, Intel(R) Core(TM) i7-8700K CPU @ 3.70GHz, Zig 0.17.1, CPU 2, `-Doptimize=fast -Dcpu=baseline -Dfast-loop=on`. Defaults were native off and debug true. We used the specified local and global caches. Timings ran sequentially after builds, tests and profiles finished, without concurrent builds or validation. Child CPU time from READY to DONE excludes loading, compilation and final snapshot/hash. A1 and A2 each used one warmup and 7 runs in reversed order. A/A is `abs(A1-A2)/min(A1,A2)`, a measure of variation without a confidence interval or adoption threshold.

- Final core passed 1376, skipped 72 and failed 0 (`unit-tests-final.log`). Dedicated 1505 image and worker tests passed.
- External checks including boundaries passed all 51 cases (`checks.json`).
- Existing Arduboy suite on each of three copies reported `passed 5211619 failed 0 skipped 0`.
- Full byte comparisons matched 30,605,778 bytes each after 160,000 cycles without input and 38,209,698 bytes each after 200,000 cycles with button input (`equivalence.json`). Coverage excludes the 9-ROM set and extended gameplay.
- Five fixed values matched across all 48 real workload warmups and runs. Equivalence at stops within primitive sequences requires the missing expansion support.

### Existing 18 kernels from 1497 (unchanged)

Three million iterations, 7 runs. `baseline-1497.json` contains samples and checksums. The original driver discarded warmups. Avoid direct comparisons with documented Windows timings.

| Kernel | A1 median ms | A2 median ms | A/A % |
|---|---:|---:|---:|
| `arithmetic` | 18.667 | 18.730 | 0.339 |
| `stacks` | 41.885 | 41.911 | 0.062 |
| `calls` | 65.316 | 65.399 | 0.126 |
| `variables` | 40.899 | 41.578 | 1.661 |
| `loops` | 14.817 | 14.840 | 0.151 |
| `plus-loop` | 10.353 | 10.372 | 0.187 |
| `extended` | 24.100 | 23.971 | 0.537 |
| `float` | 17.267 | 17.298 | 0.182 |
| `empty-loop` | 5.017 | 4.984 | 0.669 |
| `execute` | 41.940 | 42.148 | 0.496 |
| `value-fetch` | 17.159 | 17.145 | 0.082 |
| `value-to` | 26.654 | 26.693 | 0.148 |
| `value-plus-to` | 26.481 | 26.356 | 0.474 |
| `locals-read` | 105.412 | 105.274 | 0.131 |
| `locals-uninitialized` | 130.550 | 130.571 | 0.016 |
| `variable-traffic` | 77.833 | 77.588 | 0.315 |
| `constant-literal` | 19.822 | 19.747 | 0.381 |
| `emulator-like` | 597.571 | 597.274 | 0.050 |

### Additional microbenchmarks

Ten million iterations each, 7 runs. The table shows A1 and A2 medians. Updates to variables and locals amortize almost all setup outside the loop. Proposal 1 omits name cleanup and proposal 2 sets the base once before the loop. Per-function setup and save costs would change the comparison.

| Kernel | Method | A1 median ms | A2 median ms | A/A % |
|---|---|---:|---:|---:|
| Extract bits | Ordinary instructions | 107.274 | 107.643 | 0.344 |
| Extract bits | Ordinary stack | 66.345 | 66.150 | 0.295 |
| Extract bits | Proposal 3 | 103.567 | 103.260 | 0.297 |
| Update | Variables | 173.975 | 173.843 | 0.076 |
| Update | Locals | 114.874 | 114.907 | 0.029 |
| Update | Ordinary stack | 30.460 | 30.436 | 0.078 |
| Update | Proposal 1 | 77.503 | 77.679 | 0.227 |
| Update | Proposal 2 | 153.886 | 154.101 | 0.140 |
| Read 4 fields | Ordinary stack (reordered) | 234.461 | 233.930 | 0.227 |
| Read 4 fields | Return stack | 193.706 | 193.989 | 0.146 |
| Read 4 fields | Variables | 276.173 | 276.230 | 0.021 |
| Read 4 fields | Locals | 225.731 | 225.921 | 0.084 |
| Read 4 fields | Ordinary stack (PICK) | 723.128 | 722.923 | 0.028 |
| Read 4 fields | Proposal 1 | 250.616 | 250.441 | 0.070 |
| Read 4 fields | Proposal 2 | 217.695 | 217.959 | 0.121 |

Proposal 1 cuts update time by about 32.5% over locals but takes about 2.54 times as long as the ordinary stack. Duplicating and replacing named values costs more than direct stack addition. On four fields proposal 2 saves about 21.2% over variables and 3.6% over locals but trails the return stack by about 12.4%. Using only the PICK-heavy baseline overstates its advantage. `micro.json` and `measure.py` also preserve the reordered and return stack versions.

Proposal 3 extraction saves only about 3.5% over a normal memory read plus shift/mask. Keeping a value on the stack is faster still but assumes the value stays constant throughout the loop, limiting applicability to mutable memory and I/O. We tested insertion for correctness only. The private tag check and subinstruction switch may differ in cost from a dedicated OpKind.

### Fixed 1943 workload with three rewritten words

We changed CPU-DECODE, GPIO-PORT and EE-READY. Proposal 3 was excluded. The final ordinary stack version removes redundant zero-offset operations and replaces frequent GPIO PICK with DUP/SWAP. Proposal 2 retains the existing SLOT write. Both allow further optimization.

| Method | A1 median ms | A2 median ms | A/A % | A1 savings vs current % |
|---|---:|---:|---:|---:|
| Current copy | 574.465 | 573.595 | 0.152 | 0.000 |
| Ordinary stack | 549.263 | 548.751 | 0.093 | 4.387 |
| Proposals 1 + 2 | 543.914 | 542.948 | 0.178 | 5.318 |

A1 time fell 4.39% with ordinary stack operations and 5.32% with new instructions. The latter saved an additional 0.97% (about 5.35 ms). For these three words the stack alone captured 82.5% of the total time saved, or 81.1% in A2. Avoid extrapolating to the whole CPU generator in 1500, which we did not test.

`real-initial.json` preserves all initial ordinary stack measurements and `emu-stack-initial/` the copy with zero-offset operations and PICK. A1 medians were 571.195 ms for current code, 551.375 for ordinary stack and 542.017 for new instructions. The main table uses only the final series with the improved baseline.

These comparisons use one prototype executable. Adding instructions can alter fast loop layout and other execution paths. The difference between 574.5 ms and about 0.63 s in 1499 cannot be attributed to these mechanisms. Production regression testing against the product binary is a separate requirement.

### Instruction savings from repeated profiling

The same fixed input reproduced 184,392,057 instructions for current code. Profiling includes the entire run through final hash/snapshot. The three changed words ran within READY to DONE, but these ratios measure instructions across the whole run. The prototype counts each new instruction once. Production profiling with 1491 observation expansion would use different accounting.

| Word | Current TOTAL | Ordinary stack TOTAL | Proposals 1 + 2 TOTAL | Stack savings | New instruction savings |
|---|---:|---:|---:|---:|---:|
| `AB@CPU-DECODE` | 13,740,258 | 9,298,441 | 7,240,038 | 4,441,817 | 6,500,220 |
| `AB@GPIO-PORT` | 13,952,904 | 13,288,551 | 12,624,180 | 664,353 | 1,328,724 |
| `AB@EE-READY` | 8,332,791 | 6,576,527 | 6,576,527 | 1,756,264 | 1,756,264 |

Overall, current code executed 184,392,057 instructions. The ordinary stack executed 177,529,623 (down 6,862,434 or 3.722%) and the new instructions 174,806,849 (down 9,585,208 or 5.198%). Ordinary stack operations captured 71.6% of the instruction savings. The three words do not call each other so we can separate their TOTAL differences. Overall totals come from the full run.

Of the additional 2,722,774 instructions saved over the ordinary stack, proposal 2 in CPU-DECODE accounts for 2,058,403 and proposal 1 in GPIO-PORT for 664,371. Avoiding PICK in ordinary stack GPIO improves timing despite identical static counts. A fixed nanosecond cost per instruction would mispredict performance.

## Recommendations before the user decision

| Proposal | Recommendation | Rationale and next steps |
|---|---|---|
| 1 | Consider later | Reduce heavy locals and PICK use and improve readability in generated and handwritten code. Minimal stack sequences still win. Proof and cleanup remain to be implemented. Conduct a dedicated safety review independently of 1500 |
| 2 | Consider later | Fixed row fields clearly save instructions but add little real workload speed. The return stack wins even in a simple microbenchmark. New conventions cover caller-save, exceptions, workers and lifetime. Require dedicated opcodes and timings including setup |
| 3 | Consider later | Safe immediate masks are convenient but extraction saves only about 3.5% and leaves major costs in hot words. Choose widths from actual needs and distinguish byte I/O from cells |
| 4 | Reject for this speed objective | Mutable state is unsuitable and CONSTANT often suffices. Alias protection across every write is expensive. Reconsider only for a separate requirement to express initialization invariants |

Proceed with 1500 using ordinary stack operations and existing safe reads and writes. Three words alone saved about 4.4%, so waiting for new core support is unnecessary. Continue to distinguish algorithmic costs such as CPU-PENDING searches and peripheral event frequency from variable mechanism effects.


## Verification required for production after approval

| Area | Prototype scope | Additional production scope |
|---|---|---|
| Memory bounds | Empty, end and out-of-range A, negative and maximum lengths, ordinary reads/writes | Last actual byte and cell, AC@/AC!, free, shrink, reuse and generation rules |
| Offset | Prototype maximum of 24 bits, outside range | Negative, maximum Cell, addr+off overflow combined with immediate validation on load |
| Named positions | Immediate position -4, reads/writes, branch execution | Liveness, unknown effects, inconsistent depths, recursion, EXIT/THROW/CATCH cleanup, full stack |
| Worker | Policy rejects all subinstructions | Verify rejection from actual task admission. Test revocation races and cancellation before and after access if enabled |
| Images | Instruction round trips, A omitted and cleared on restore, invalid operand rejected after CRC repair | Launch SAVESYS executables, ordinary/audio/graphics variants, append and relocation, incompatible feature versions |
| Dictionary lifetime | Conservative clearing of A by discardRange | FORGET/MARKER, surviving inlined code, name reuse and consistency with active frames |
| Observation | Counting each prototype instruction once works | Match 1491 expanded sequence step count, stop PC, intermediate stack and WATCH order |
| Bit fields | Extraction, insertion, full width, memory errors and image bounds | Exhaust high bits, full widths and truncation, RMW error precedence and every byte boundary if adopted |
| SEAL | Specification only | Check protection on every write, reject aliases, transitions, images, redefinition/generations and native folding |

## Questions for the user

1. Should 1500 start with ordinary stack operations independently of the proposal 1 name analyzer and the decision on proposal 2?
2. Should proposal 1 bind fixed positions, reject ordinary pops and unknown effects and clean up automatically at `;` and EXIT? How should we express retained inputs and returned results? `STACK{}`, `STACK-NAME` and `STO` are tentative.
3. Should proposal 2 use one caller-saved A cleared on caught exceptions? Always restoring A even on normal CATCH return has a different cost. Should saving use three cells including the validity flag?
4. Should proposal 3 start with cells alone? Arduboy has a strong need for bytes, requiring separate width and C@/C! rules. Are truncating, non-atomic BF! writes acceptable?
5. Is there a use for proposal 4 beyond speed? If so, can the first version use dedicated integer values with private addresses and leave existing VARIABLEs alone? May we add error -20?
6. Which real workload improvement and representative workloads should decide adoption? Should we require long rendering/input sequences and multiple ROMs in addition to the short fixed 1943 test?
7. Should the remaining items in the table, especially name proofs, 1491 observation expansion and SAVESYS startup, require separate implementation and review before adoption?

These questions leave adoption and word names open in this draft.
