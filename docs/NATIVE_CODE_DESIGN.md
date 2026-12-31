Approved by the user on 2026-11-30 (D1–D22).

**Stopped as a prototype on 2026-12-08 (user decision).** The product does not use it: `-Dnative-code` is off by default. See the last section of [DECISIONS.md](DECISIONS.md).

# Native compilation of Forth words — tque 1560

English primary design; [Japanese version](NATIVE_CODE_DESIGN.ja.md). D1–D22 are user decisions approved on 2026-11-30. Implementation proposals and unverified evidence remain distinct from those decisions.

## 1. Goal and evidence boundary

Compile Forth definitions into native instructions while keeping emulator CPU cores in Forth. MSX2+ (Z80 3.58 MHz) is a workload goal, not a promised throughput. The approximately 40,000 AVR cycles/s on Windows and AVR 16 MHz reference are supplied background, not measurements reproduced here. Guest cycles, host instructions, dispatches and wall time are different quantities; their ratio cannot predict native speedup.

Only repository files and the installed Zig standard library were inspected. The original inspection used no git, tque, network, gforth source, build, execution test or timing. Section 4A.10 now also summarizes the recorded independent experiments; this documentation update did not rerun them. Source line references describe the inspected working files, not a pinned revision; concurrent source edits can move them.

## 2. Current execution model

### Operations and execution state

Representation — `src/core/defs.zig:1383–1506`: `Op { kind: OpKind, value: Cell = 0 }`; a compile-time assertion keeps the tag one byte. This is not a claim that the whole Op is packed or one byte. `Word` holds u16 code bounds, DOES bounds and locals size (`1351–1375`).

Operation families — `defs.zig:1383–1473`: call/compile_call/builtin/call_builtin/call_colon; literal/float_literal/execution_token; store_value/add_value; branch/branch_zero; DO/?DO/LOOP/+LOOP/LEAVE and signed, unsigned, inclusive, FOR/NEXT and memory loop variants; print/string/counted/abort strings; DOES/EXIT; local_frame/store/fetch/address/execute. Primitive tags cover stack manipulation, integer arithmetic/comparisons/bit operations, return stack, cell/byte memory, I/J, address arithmetic/shifts, float arithmetic/stack and EXECUTE. `1484–1488` maps hot builtins to tags, others to call_builtin.

| Area | Observed implementation and evidence |
| --- | --- |
| Colon calls | `src/forth.zig:1681–1685`, `1716–1733`, `2141–2264`: bounded call depth, explicit VM CallFrame/Running with continuation PC, end, defining word and locals frame; ordinary and specialized calls enter code ranges. The Forth return stack is separate from these VM frames. |
| Return | `forth.zig:1897–1912`, `2409–2418`: returnToCaller frees the current local frame, restores the saved caller and decrements call depth. CATCH success consumes its continuation and pushes zero; that push can itself fail after caller restoration. Range-end return also uses this path (`2118–2130`). |
| Loops | `forth.zig:2324–2367`: DO consumes start then limit and checks loop capacity; ?DO handles equal bounds and keep-frame flag. LOOP wraps its index, +LOOP uses loopCrossed; extended modes delegate to `src/core/words_loops.zig`. LEAVE uses the frame exit PC and keep rule. These are separate loop frames, not native call frames. |
| Locals | `forth.zig:2421–2453`, `defs.zig:1378–1379,1495–1503`: zeroed frame in logical memory, capacity check, low 32-bit offset plus LocalKind, typed load/store, address-taking and local xt execution. Native register caching must respect exposed local addresses. |
| EXECUTE | `forth.zig:1711–1713,1789–1884,2448`: xt is a validated dictionary ID, not a host pointer. EXECUTE enters word dispatch, including dynamic/non-colon kinds. |
| DEFER | `forth.zig:1644–1657,1789–1884`; `src/core/words_defining.zig:44–66,181–185`: actions are cells in logical memory; calls resolve them dynamically and preserve depth accounting. DEFER! writes that cell; DEFERS compiles the current action. |
| DOES> | `forth.zig:1633–1641,2390–2406`: a created/variable word pushes its data address and runs its DOES range. Executing DOES replaces last_created_word's DOES bounds and flag, then returns. This runtime action changes Word metadata; it is not an arbitrary rewrite of every Op. Compilation also produces the `.does` operation. |
| CATCH/THROW | `forth.zig:1735–1842,1887–1894,1990–2072`; `src/core/words_system.zig:89–139`: continuations retain frame depth, call depth, locals_top and CatchContext. CatchFrame (`defs.zig:1330–1347`) records data/float/return/loop/control/interpret-loop depths, pending/compile/definition/local/name/quotation state. Context adds trace/profile depth and backtrace suppression. handleError restores and pushes a throw code, but Quit, StepLimit and TaskCancelled escape. THROW is therefore not equivalent to a native return. |

THROW itself (`src/core/words_system.zig:275–285`) pops the code: zero returns normally, -1 raises Aborted, mapped interpreter codes raise their corresponding errors, and other codes set throw_code and raise Thrown. EXECUTE dispatch is explicit at `src/forth.zig:2239–2255`.

### Safety, diagnostics and observation

`forth.zig:2706–2750` checks data and float stack underflow/overflow, loop nesting and logical memory ranges (negative addresses and length beyond the remaining memory). Call/frame limits are checked on colon and dynamic entry (`1682,1802,1822,2145–2150`); local capacity at `2423`. Native accesses must preserve partial consumption on failure, not merely final successful results. A combined precheck that leaves both operands intact can differ from sequential pop semantics.

`forth.zig:1915–1946,1987–2001,2087–2089,2136–2140`: debug-enabled errors record failed_pc using the current continuation PC; operation fetch advances PC, and backtrace converts PC to the operation with saturating subtraction of one. Boundary helpers may replace Running before failing. Restoring that Running must precede recording failed_pc. Backtrace suppression, truncation count and CATCH-NOBT/FAST-THROW behavior must also survive.

`forth.zig:2093–2112` polls worker cancellation at its interval and observes halted at the loop head, including CATCH resumption and success zero. `src/core/fast_loop.zig:18–20,151–171,534,574` documents that direct kernels cannot halt/reenter and checks halted at external boundaries. This does not justify omitting polls in arbitrary generated code.

`forth.zig:1950–1959,1974–2041,2114–2140`: debug support selects counted execution for limits, trace/profile, stepping and watches. traceRunning handles word entry/leave, profile and step nesting; operation charge/count/watch ordering is observable. debug=true does not mean that every ordinary execution is counted. Fast-loop eligibility and counted handoff must remain distinct.

### Op remains meaningful outside dispatch

* SEE reconstructs definitions from Op ranges: `src/core/decompiler.zig:147–212,250–254`.
* Image encoding writes Words and canonicalized Ops: `src/core/image_encoder.zig:24–52`. Inline spans, call_colon and primitive specializations are normalized. SAVESYS uses the host callback after preparation (`src/core/words_system.zig:9–40,218–224`); it is not currently a native compiler.
* FORGET truncates/reclaims dictionary-related state and invalidates references (`forth.zig:1190–1255`); MARKER reads its snapshot before forgetting and restores it (`1661–1667`). Reused IDs/PCs cannot identify an old native body safely.
* DOES changes executable range ownership as above. DEFER can change through ordinary logical-memory writes, so intercepting DEFER! alone is insufficient.

### Build and target coverage

`scripts/build-release.ps1:1–16,60–80` accepts an optional target; otherwise it requests baseline CPU. `scripts/build-release.sh:13–18,87–130` accepts a target and defaults Linux x86_64/aarch64 to musl, elsewhere host baseline. Both build full and Forth2012 profiles; neither script alone defines an exhaustive supported CPU/OS matrix. The checked release matrix (`.github/workflows/release.yml:56–59`) lists Windows x86_64, Linux x86_64, Linux aarch64 and macOS aarch64. Windows aarch64 and macOS x86_64 are not listed there; accepting a target argument is not proof of release validation.

`build.zig:214–229` compiles a thumb/freestanding/eabi Cortex-M0+ object and includes that check in tests. This establishes a compile check, not an executable-memory service or native compiler for that MCU.

## 3. User decisions D1–D11 (as interpreted by D12–D22)

| Item | Decision (2026-11-30) |
| --- | --- |
| D1 Generation timing | Generate native code when a definition is completed (`;`). For quotations, inner completion stages work and the outermost `;` (or outermost quotation close in interpretation state) generates the unit (D14). This matches Forth compilation, avoids building per-call entry checks, and suits 1561 words executed immediately after creation. Measure generation time in the first prototype; if loading is too slow, the user will reconsider first-execution generation. Consider SAVESYS pre-generation later. |
| D2 Compilation level | Target L1: inline frequent operations and call existing handlers for the rest. Prototype both L0 (all calls) and L1 to compare direct expansion. Decide on L2 (register-cached stack tops) after L1 results. |
| D3 CPU and OS order | Windows x86_64 → Linux x86_64 → aarch64 (Linux → macOS). Use the current VM (fast loop) on unsupported environments, including Linux arm32 and Cortex-M0+, and when executable memory is denied. |
| D4 Safety checks | Retain all checks and match VM error identity, failed_pc, backtrace and partially popped state. Combine provably redundant checks within a word only when error state also matches, verified by differential tests. No unchecked setting now; reconsider its need after L1 measurement. |
| D5 Debug, stop and workers | Follow fast-loop eligibility: counted execution (trace, profile, step, WATCH and execution limits) and workers use VM. Other execution uses native code even with debug=true; map native positions to Op positions for VM-equivalent failed_pc and backtraces. Check halted at the same fast-loop boundaries. Reconsider native workers after cancellation checks and cache sharing are decided. |
| D6 Canonical form and persistence | Keep Op canonical; native code and position maps are disposable derivatives. SAVESYS stores only Op as today; generate native code after loading. Images remain CPU/OS independent. Decide native image payloads later together with SAVESYS pre-generation. Include post-load generation time in D1 measurements. |
| D7 Invalidation, lifetime and limit | Append native code in dictionary order; discard back to the corresponding position on FORGET, MARKER and image restoration. Use statically bound direct jumps between colon words with State-frame continuations, without host `call`/`ret` (D22), except mutable FORWARD sites resolved from current Op under D12. Check mutating returns and hand changed continuations to VM under D13. Read DEFER, EXECUTE, VALUE and DOES> destinations at runtime on every use; never embed them. Keep executing bodies until they return. Execution eligibility is withdrawn immediately; memory release waits until safe, with active code defined by D15 (D14). Limit native-code memory; definitions after the limit use VM. Lemon sets the limit after prototype memory measurements. |
| D8 Generator | Write a small Zig encoder restricted to needed instructions; use no external generator, preserving one Zig-only executable without added dependencies, licenses or size. Verify emitted bytes by disassembly (for example llvm-objdump) in the prototype. |
| D9 Acceptance | Compare against the fast loop in the same executable, using a native-disabled switch provisionally named `--no-native-code`. At every stage: zero unexplained differential mismatches, proof that target operations ran natively (VM-only success does not pass), and zero routes into stale native code after FORGET/MARKER. Under D13, this means zero new calls or Forth operations in invalidated code; a return solely for VM handoff is permitted and counted separately. Prototype L1 must reduce CPU time by at least 30% in both arithmetic and loops; kernels using unsupported operations must not regress by more than 5% (including EXECUTE, CATCH and THROW; D18). Record L0 only. Record generation time and memory; Lemon sets limits from results. The user approved 30% and 5%; 30% has no empirical basis. If missed, Lemon decides between L2 and another approach. Production adoption primarily requires Arduboy faster than the fast loop; Lemon sets the required percentage after the prototype. Inherit only E2 measurement methods and priority for real programs; E2 numerical exceptions apply only to fast-loop on versus `--no-fast-loop`, never native versus fast loop (D18). |
| D10 Existing tasks | Hold 1492, 1493, 1495, 1503 and 1513 without deleting them: alternative plan if D9 fails; decide deletion per task after a successful prototype. Continue 1494 and remove its 1493 dependency. Make 1505 wait for 1560. Remove 1495 dependencies from 1496, 1501 and 1502. Recorded in task notes, according to the user-supplied record. |
| D11 Runtime-created disposable words | Add no dedicated mechanism now; apply D1 and D7 like other words. Measure generation time and memory per small emulator-block-sized word in the prototype. Reflect requirements for individual disposal, delayed generation or other dedicated mechanisms after 1561 establishes them. |

Considered but not selected: the D1 draft recommended first-execution generation; retain it only as an alternative if generation time is unacceptable. The D7 draft recommended whole-cache invalidation and indirect entry cells; reject this approach to avoid fixed overhead on every call.

## 4. Runtime contract (D1, D4–D7)

D1/D7 decisions: generate at `;`, use direct jumps with State-frame continuations under D22 between statically bound colon words except D12 mutable FORWARD sites, and append native code in dictionary order. FORGET, MARKER and image restoration discard to the corresponding position, retaining executing bodies until return. For quotations, inner completion stages work and the outermost `;` (or outermost quotation close in interpretation state) generates the unit (D14). Execution eligibility is withdrawn immediately; memory release waits until safe, with active code defined by D15 (D14). Read DEFER, EXECUTE, VALUE and DOES> destinations at runtime on every use. Definitions beyond the memory limit use VM. Whole-cache epoch checks and indirect entry cells are not the ordinary call contract.

D4–D6 decisions: preserve all checks and exact VM error state. Counted execution and workers use VM; other execution uses native code even with debug=true, mapping positions for failed_pc and backtraces. Keep halted observation boundaries unchanged. Op remains canonical, including persistence.

D13–D15 define State ownership, explicit continuations, mutation handoff and quotation completion/lifetime. Concrete ABI details beyond these decisions remain implementation proposals, including distinct return, resume-VM, error and stop results. Verify Windows and SysV conventions separately. Direct calls must preserve VM call-depth/frame/locals and CATCH/THROW semantics; D22 fixes colon calls as jumps using State-frame continuations, while helper/reentry ABI and host-stack bounds still require validation. Map native positions to Op/continuation PCs and materialize state at helper, reentry and VM boundaries. Never replay a partially failed Op in VM. Forth addresses remain logical-memory offsets; do not expose generated code as writable Forth memory. Differentially test unsupported-word handoff, allocation failure, dictionary rollback and retention of active bodies.

## 4A. Execution agreements (supplement to D7)

**The user approved D12–D22 on 2026-11-30.** These are execution agreements added after review. Approval does not establish implementation or validation. The original review used inspected repository sources without external API verification or timing; section 4A.10 additionally records the later independent experiments from the repository notes.

### 4A.1 Mutable FORWARD calls — D12 (review 1)

**Problem and evidence.** `src/core/words_parsing.zig:31–51` sets a FORWARD word's value and rewrites `.call`/`.compile_call` operands on resolution; forgetting also rewrites `.call_colon` to `.call`. Resolution occurs at `src/core/definers.zig:138–145` (the current resolve call is line 144). `src/tests/p07d_test.zig:123–128` expects 7, -259, 8 across resolution, removal and replacement. The rewrite on removal matches every call to the target, not just calls originally compiled through that FORWARD. Original provenance alone is insufficient. An unresolved FORWARD raises InvalidDefinition (`src/forth.zig:1622–1624`); `.compile_call` requires compilation and compiles a call rather than executing the target (`2288–2290`).

**Options.** Patch native call sites; regenerate affected callers and their address dependencies; or use runtime resolution for the mutable call class, retaining ordinary static direct calls.

**Decision: D12.** Classify potentially rewritten calls at generation time: unresolved FORWARD calls and calls to words that are FORWARD targets. Only at those sites, read the current Op on every execution and resolve the destination using VM dispatch and error semantics. Other colon calls remain direct under D7.

### 4A.2 Dictionary changes during execution — D13 (review 2)

**Problem and evidence.** `src/tests/inline_calls_test.zig:59–84` removes the active caller and a later callee through EVALUATE/FORGET or MARKER, then expects InvalidExecutionToken, stack `{10}`, no output and zero call/frame depths. VM checks are at `src/forth.zig:1711–1713,2142–2155`; rollback is at `1218–1254`. The existing saturating `task_structure_epoch` increment at `1219` is not by itself a complete native-code generation protocol.

**Options.** Guard every direct call; retain and run all removed dependencies; or guard only returns from operations capable of dictionary mutation and hand changed continuations to VM.

**Decision: D13.** Use a native dictionary generation counter, advanced on rollback, FORWARD resolution, image loading and compile-abort rollback. Save it before operations that may change the dictionary (FORGET, MARKER, EVALUATE/INCLUDE, arbitrary EXECUTE and host callbacks), and compare once on return. If changed, execute no further instructions in old native code; hand off to VM at the next Op. Add no check to direct calls proven nonmutating. D9 “zero routes into stale native code” means zero routes executing new calls or Forth operations in invalidated code; a return solely for handoff is permitted and counted separately. Whether a mid-execution VM resume adapter can be built remains unverified and must be established in the prototype.

### 4A.3 Quotation completion and allocation — D14 (review 3)

**Problem and evidence.** `src/core/quotations.zig:61–104` inserts a branch in the outer definition, allocates an anonymous colon, completes it using endDefinition, restores the outer compiler and patches the branch. Completion order differs from dictionary order and outer/inner Op ranges overlap. `28–45` rolls back the unfinished tree.

**Options.** Emit on every inner close and repair ordering; reserve separate slots; or stage the whole definition tree and publish one allocation group.

**Decision: D14.** Inner completion only stages work. At the outer `;`, generate the outer definition and nested quotations as one unit. For interpretation-state quotations, generate the whole unit when the outermost quotation closes. Compile abort discards staging and publishes nothing. Generation failure uses VM. A FORGET inside a unit invalidates only entries related to the removed portion; surviving words use VM. Retain memory until no references use it. For quotations, D1 means the outermost `;`; D7 tail discard has two phases: immediate withdrawal of execution eligibility and physical release delayed until safe.

### 4A.4 State ownership and active code instances — D15 (review 4)

**Problem and evidence.** Running and CatchContinuation are explicit (`src/forth.zig:1716–1733`); return/CATCH restoration changes caller state before a possibly failing success push (`1887–1912`). Execution entry restores frame/call depths and locals on exit (`1978–2016`); errors use the CATCH driver (`2044–2059`). DOES executes a range with null defining_word (`1634–1640`), and TRAVERSE-WORDLIST can reenter execution (`src/core/words_dictionary.zig:45–58`).

**Options.** Keep state implicitly on the host stack; duplicate VM state in a separate runtime; or use explicit VM-compatible continuations and a single authoritative State.

**Decision: D15.** Keep State as the single authoritative state and use VM-compatible continuations in native execution. Stack payloads, locals and CATCH records stay in State; L0/L1 write every depth change to State. Only Running may be held temporarily in native code. Colon caller continuations, including Op positions and native return addresses, are stored in State frames and transferred by jumps under D22. Ownership and writeback at transitions follow the table below. D7 “executing” includes code reachable from the current native position, saved callers, CATCH continuations and suspended host calls. Identify code by a serial for each generation, never by word ID or PC. Validate table details with prototype differential tests.

S denotes State, N the current native activation, and V the VM driver. Depths include data, float, Forth return, loop, control and interpretation-loop depths; frame_depth, call_depth, locals_top and catch_depth are specified per transition.

| Transition | Running and depths | Frames, locals and CATCH | Publication and code retention |
| --- | --- | --- | --- |
| Host/reentrant entry | Entry driver saves entry frame/call depths, locals_top, catch depth and suppression; initializes Running. N or V owns current Running, S owns all depths. | Preserve suspended outer invocation; use its own entry bounds/debug sentinel as VM does. | Pin exact code instance before entry; keep suspended outer pins. |
| Colon call | N saves caller's next-PC Running before entering callee; checks target validity and call capacity in VM order, updates S depths once. | Caller Running and native return address go into S.frames; native entry uses a direct jump under D22; callee owns its Running/locals frame; locals bytes remain in S; CATCH records unchanged unless entering CATCH. | Pin callee before transfer; caller remains pinned. Direct calls do not bypass capacity checks. |
| Normal return / EXIT / range end | N or V restores caller Running and decrements depths as returnToCaller does; native return retrieves the saved native address and jumps under D22. | Release callee locals; on CATCH success restore continuation/suppression and push zero after caller restoration. | Release callee pin only after leaving its code; preserve restored caller pin, even if zero push fails. |
| N to V / helper / host callback | N writes full next-PC Running before transfer; S depths include all partial effects. | Transfer explicit frame/locals/CATCH state, without creating duplicate Forth calls. Reentrant execution has separate entry snapshots. | Pin suspended native continuations; failed Ops are never replayed. D13 applies at mutating returns. |
| V to N / VM callee return | V supplies current Running and S depths; adapter transfers ownership once. | Resume existing continuation rather than rebuilding locals or CATCH. | New entry requires a valid current instance. Resume native only if continuation instance and generation remain eligible; otherwise stay in V. |
| Error, including helper error | Reflect helper-updated Running before failed_pc/backtrace; S retains partial pops and writes. | V error driver owns handling; restore entry frame/call depths, locals_top and catch depth on escaping exit as existing defers do; do not restore all data depths on uncaught errors. | Release abandoned pins exactly once after diagnostics; keep pins needed by catch/outer continuations. |
| halted | Write Running at existing D5 observation boundaries; pass to V stop handling. | Match `forth.zig:2100–2112`: complete at entry CATCH depth, otherwise resumeCatch then push zero; ordinary return/entry cleanup still applies. | Drop pins for discarded activations, retain remaining outer continuations. |
| THROW / failed CATCH | Materialize failing state; V resumeCatch restores Running, frame/call depths and locals_top; CatchContext restores its saved depths/compiler state. | Preserve VM handleError ordering, suppression and a failing throw-code push; Quit/StepLimit/TaskCancelled still escape. THROW 0 uses normal continuation. | Release every unwound activation, including skipped host returns; never rely only on native return destructors. |
| CATCH continuation after handling | V owns restored caller until handling succeeds, then may transfer an eligible continuation to N. | Keep exact CatchContext and frame association; successful CATCH uses normal-return row. | A retained but invalidated continuation stays in V; no stale native resumption. |

### 4A.5 DOES range identity — D16 (review 5)

**Problem and evidence.** `src/forth.zig:2390–2406` attaches the current tail range to last_created_word. Rollback at `1190–1255` does not clear every surviving DOES range. Execution reads saved bounds and runs with null defining_word (`1634–1640`). A retained created-word ID does not establish ownership or validity of its DOES native body.

**Options.** Infer ownership from dictionary order; clear saved DOES metadata and add errors; or keep separate range-to-instance validity and a VM route.

**Decision: D16.** Record the originating range and its revision for native DOES> bodies separately from CREATE words. Read the current range on every use and enter native code only when it matches the record. Overwrite, removal or PC reuse invalidates the mapping even if the CREATE word survives. On a miss, follow the existing VM behavior: push the data address and execute the saved range. Add no new error.

### 4A.6 Generation, invalidation and collection events — D17 (review 6)

**Problem and evidence.** Full restore specializes then restores inline spans (`src/core/image_restore.zig:81–96`); append relocates then specializes added Ops (`src/core/image_append.zig:109–128`) but does not call inline restore there. Inline restoration rewrites Ops (`src/core/inline_calls.zig:72–113`). Error cleanup and CATCH rollback truncate definitions (`src/core/error_reporting.zig:49–62,286–302`); quotation abort does likewise (`src/core/quotations.zig:28–45`).

**Options.** Generate at every raw insertion; defer everything to first execution (would reopen D1); or add explicit post-finalization and rollback hooks.

**Decision: D17.** Follow the event table below. Generate completed definitions, including quotations, together after all Op transformations. FORWARD resolution and forgetTargets advance the generation without regeneration. FORGET/MARKER invalidate removed portions and release active code only when safe. Successful full image replacement generates in dictionary order after transformations and invalidates all old native code. Append generates after transformations and invalidates only affected portions. Compile abort/rollback discards staging and invalidates removed entries. A limit, allocation failure or protection failure uses VM. Failure to produce native code must not undo a Forth definition.

| Event | Generation/publication | Invalidation and collection |
| --- | --- | --- |
| Completed colon / quotation tree | After final Op transformations, resolution and D14 completion, generate transactionally. | Failed native generation publishes nothing; completed Op stays usable in VM. |
| FORWARD resolve / forgetTargets | Update mutable-site metadata atomically with canonical Ops; no regeneration for D12 sites. | Advance D13 generation; remove deleted targets from new-entry lookup. |
| FORGET / MARKER | Later completed definitions may generate new instances. | Invalidate removed suffix and affected range/dependency entries before reuse; retain pins and group dependencies, collect when safe. |
| Full image replacement | After successful canonical installation, relocation, specialization and inline restoration, rebuild maps and generate in dictionary order. | At replacement commit invalidate all previous instances/maps and advance generation; retire pinned bodies until safe. Never publish from a partly installed image. |
| Image append | Generate added entries only after append relocation/specialization and all applicable finishing passes; rebuild relevant FORWARD/DOES metadata. | Preserve unaffected old entries; invalidate any actually changed dependencies; advance generation at commit. |
| Compile abort / quotation abort / CATCH rollback | Discard unpublished staging; generate nothing from abandoned definitions. | Invalidate removed entries and reused Op ranges even when forgetFrom was bypassed; advance generation, collect with D14/D15 rules. |
| Native limit / allocation / protection / finalization failure | Keep canonical definitions in VM; no half-published entries or addresses. | Release staging and failed allocations through verified OS cleanup; pinned retired bytes still count toward cap. |

### 4A.7 D9 versus E2 exceptions — D18 (review 7)

**Problem and evidence.** D9 combines a 5% cap with inherited E2 policy. `docs/VM_FAST_LOOP_DESIGN.md:235–242,330–347` distinguishes calibration, the same-executable comparison, and the later accepted exceptions: EXECUTE/CATCH families and empty-loop may exceed limits; other E2 cases use 3%, THROW families 10%. These are recorded E2 on/off decisions, not native measurements.

**Options.** Automatically inherit those numerical exceptions for native versus fast loop; or apply D9's native-specific thresholds independently and inherit E2's reporting/calibration and real-workload priority.

**Decision: D18.** Apply D9 thresholds to native versus fast loop without E2 exceptions: arithmetic and loops require `T_native <= 0.70 * T_fast`; each kernel using unsupported operations, including EXECUTE, CATCH and THROW, requires `T_native <= 1.05 * T_fast`. Keep E2 exceptions for fast-loop on versus `--no-fast-loop` only. Inherit only E2 measurement methods and priority for real programs. Arduboy remains the main production-adoption criterion (D9).

| Comparison / kernel | Judgment |
| --- | --- |
| L1 native versus fast loop: arithmetic, loops | Each must satisfy `T_native <= 0.70 * T_fast`. |
| Native versus fast loop: each kernel using unsupported operations | Each must satisfy `T_native <= 1.05 * T_fast`, including EXECUTE, CATCH, THROW and empty-loop when in this class; E2 exceptions do not apply. |
| Native versus fast loop: other fully supported diagnostics | Record individually; no additional numerical cap is invented here. Empty-loop is not automatically “unsupported”; classify from the frozen L1 support list. |
| E2 on versus --no-fast-loop | Keep E2's own accepted exceptions and limits for that comparison only. |
| L0 / Arduboy | Record L0, no L1 speed requirement; production adoption follows D9's Arduboy priority and user-set percentage later. |

### 4A.8 Reproducible D9 measurement protocol — D19 (review 8)

**Problem and evidence.** `scripts/benchmark-runtime.py:86–106` defines CASES; `190–215,237` measures child process CPU between readiness and completion. `.work/vm-speed/e2/bench/e2bench.py:17–34,42–84` adds CATCH cases, iteration counts, warmup exclusion, reversed order, medians and A/A calibration. `src/tests/fast_loop_support.zig:75–76` proves fast-loop entry only, not native operation execution.

**Options.** Select kernels/intervals after results; or freeze a manifest and compare identical workloads and intervals before making a judgment.

**Decision: D19.** Freeze source text/hashes for all CASES above, plus all nine CATCH entries in e2bench.py. Arithmetic and loops are the two 30% gates; calls is diagnostic. Classify every other case individually from the actual L1 supported-Op manifest; every case containing an unsupported Op belongs to the 5% table, not an average. If none represents a required unsupported path, add a separately identified diagnostic before measurement, rather than claiming coverage from all-VM arithmetic.

Use one debug=true product executable with identical optimization, baseline CPU and features; native enabled versus provisional `--no-native-code`, keeping fast loop enabled on both. Record executable hash, options, source hashes, OS/CPU, affinity and complete samples. Pin both modes to the same available logical CPU (Windows uses CPU 4); failure to pin is not a silently equivalent run. Separate each OS's results. Start with 150,000,000 BENCH-ITERATIONS for CASES; use each CATCH entry's specified count. Calibrate before comparison; if duration/noise is inadequate, revise counts equally for both modes and repeat calibration, recording the frozen counts.

Follow the runner's interval exactly: after BENCH-READY take process user+kernel CPU start, release KEY, receive BENCH-DONE plus checksum, then take CPU end. This includes release/output protocol CPU; it is not an assertion of timing only arithmetic instructions. Exclude process startup, source compilation and native generation before readiness; measure those separately, including image-load generation and per-small-word costs. No subtraction of guessed overhead. Check checksums and semantic differential results separately; numerical tolerance never excuses an observable semantic difference under D4.

Use two independent series, each with four interleaved copies N1/F1/N2/F2, one excluded warmup per copy and seven measured samples per copy. Reverse starting order in series 2 and alternate order per round. For each kernel/series let `T_native = median(N1)` and `T_fast = median(F1)`; retain N2/F2 for A/A checks. Define `delta = max(100*abs(median(N1)-median(N2))/min(median(N1),median(N2)), 100*abs(median(F1)-median(F2))/min(median(F1),median(F2)))`. Require delta <= 2% in both series before judging; otherwise recalibrate. Apply `T_native <= 0.70 * T_fast` and, where applicable, `T_native <= 1.05 * T_fast` in each independent series. Do not pool a failing series into a passing median.

Add test-only counters for native target-Op executions, VM handoffs (reason and next PC), VM-to-native returns, and retired landing-pad returns. Count executed operations, not merely entry or generated bytes; avoid double counting on handoff and never count VM execution as native. Assert nonzero native target counts and expected transfers in dedicated proof runs like fast_loop_test_entries; do not enable per-Op counters in performance samples. These counters are to be added; they are not existing fields. Report generation time, live/retired bytes, maps, group/page slack separately; no timing is performed in this document edit.

### 4A.9 Scope of tque 1563 — D20 (review 9)

**Problem and evidence.** Section 6's small emitter cannot establish all D9 correctness conditions; FORWARD replacement (`src/tests/p07d_test.zig:123–128`), running rollback (`src/tests/inline_calls_test.zig:59–84`), quotation trees and DOES/CATCH ownership above exceed its minimal instruction set.

**Options.** Make 1563 include the whole correctness matrix; or complete a bounded prototype and provisional speed evaluation, with full correctness acceptance assigned next.

**Decision: D20.** Complete 1563 with D21 Windows prerequisites, minimal L0/L1 and mixed VM execution, zero differential mismatches and proof of native execution for the implemented subset, provisional arithmetic/loops speed evaluation under D19, and generation-time/memory records including small words. No unexplained difference is allowed within 1563. Disable unvalidated paths or send them to VM. A speed miss requires Lemon’s decision under D9. Full correctness coverage (FORWARD, running rollback, quotations, DOES>, CATCH/THROW, VM round trips after the cap, failures and image loading) belongs to tque 1564 after 1563.

### 4A.10 Before the first Windows native instruction — D21 (review 10)

**Problem and evidence.** Section 5 lists unverified OS contracts, while section 6's ordering could put verification after prototype execution. The repository call-depth checks and explicit VM frames (`src/forth.zig:1681–1685,1716–1733,1978–1997`) do not prove a generated host call chain is safe. Existing Windows declarations such as `src/main.zig:121–125` use `.winapi`, but do not specify a native-to-Zig helper ABI or generated-code memory protocol.

**Options.** Attempt execution before platform validation; or make a small platform/ABI validation gate the first prototype work.

**Decision: D21.** As the first work of 1563, before executing even one native instruction, verify the seven prerequisites below: memory allocation/protection/release, instruction-cache synchronization and publication order, Windows x64 and Zig helper calling conventions, host-stack and Forth call limits, unwind requirements, CFG, and separation of writable and executing pages. If any prerequisite cannot be met, use VM without native execution. If Microsoft official API documentation is needed, ask Lemon for permission at that point. See the recorded experiment results below for the verified subset and remaining conditions.

| Prerequisite to verify | Required evidence / failure behavior |
| --- | --- |
| Page allocation, protection, release | Verify page granularity/alignment, VirtualAlloc/VirtualProtect/release contracts, old-protection handling, all failures and cleanup; failed native preparation leaves VM usable. |
| Instruction cache and publication | Verify FlushInstructionCache requirements and exact order; proposed lifecycle is writable staging, complete emission/relocation/maps, executable finalization, required instruction synchronization/registrations, then publish atomically. Nothing callable is exposed on any failed step. Verify the order rather than treating it as proven. |
| Windows x64 calls | Verify arguments/results, shadow space, stack alignment at every helper call, nonvolatile integer/vector registers and return paths. Use explicitly declared helper conventions and verify Zig-emitted helper code; do not assume Zig's default convention equals the generated ABI. |
| Host stack versus Forth limits | Establish maximum native stack cost per level and available stack, including helpers/reentry/CATCH; preserve VM call-capacity/error ordering. Colon calls use State-frame continuations and jumps without host `call`/`ret` (D22); validate helper/reentry stack bounds. Do not lower the Forth limit or allow host overflow. |
| Unwind, exceptions and stack walking | Determine whether the emitted prologue/calls require unwind metadata for supported exception/stack-walk behavior; verify registration/lifetime/unregistration, including whether RtlAddFunctionTable is needed. Do not claim metadata unnecessary without evidence; do not equate Forth THROW with Windows unwinding. Retain required metadata with pinned code. |
| CFG and execution policy | Establish whether CFG is enabled in the actual build/process and what indirect native/helper entries require; validate enabled configurations. If a required entry cannot be made executable under policy, select VM. No assumption that CFG is either enabled or absent. |
| Appending versus executing pages | Prefer separate writable staging pages and sealed executable pages, so append never toggles an executing page writable. Verify publication/reclamation with suspended continuations; if shared-page toggling is necessary, first prove no executing or pinned continuation can enter it. Account for page slack in D7/D11 memory. |

**Recorded experiment results (2026-11-30).** The appended independent-program experiments in [.work/1563/d21-notes.md](../.work/1563/d21-notes.md) confirmed RW→RX→instruction-cache synchronization→execution→release, the tested integer/State-pointer helper ABI and specified nonvolatile registers, and separate RW/RX allocations. Dynamic unwind registration restored the generated frame’s caller RIP/RSP with RtlVirtualUnwind and enabled Zig std.debug to reach host callers; RtlCaptureStackBackTrace still stopped at two entries. The tested process had CFG disabled; enabled CFG and FlushInstructionCache failure injection were not checked (skipped by the user's decision of 2026-12-31, since native code stops at the prototype). The 64-byte frame would require 8 GiB at `2^27` levels versus a 16 MiB reservation (calculation only). Product lifetime/reentry and D15 differential validation remain outstanding; these results do not complete D21 or 1563 or enable unvalidated colon paths.

### 4A.11 Colon continuations without host recursion — D22

**Decision (2026-11-30): D22.** Do not use host `call`/`ret` for colon-word calls. Save the caller continuation (Op position and native return address) in a State frame, jump directly to the callee native entry, and have EXIT retrieve the return address from the frame and jump to it. D7 “direct call” means a destination known at compile time with no indirect entry, not a host `call` instruction. This follows D15’s authoritative State.

**Reason.** The D21 experiment in tque 1563 recorded a 64-byte generated frame: at the configurable Forth call-depth limit of `2^27`, a host call chain would require 8 GiB against a 16 MiB host-stack reservation. This is arithmetic, not a deep-recursion measurement. Evidence: [.work/1563/d21-notes.md](../.work/1563/d21-notes.md), appended experiments 2 and 4. The continuation implementation and differential validation remain outstanding; unvalidated paths use VM.

### 4A.12 Approved execution agreements

Approved by the user on 2026-11-30; implementation and validation remain outstanding.

| ID | Decision |
| --- | --- |
| D12 | Classify potentially rewritten calls at generation time: unresolved FORWARD calls and calls to words that are FORWARD targets. Only at those sites, read the current Op on every execution and resolve the destination using VM dispatch and error semantics. Other colon calls remain direct under D7. |
| D13 | Use a native dictionary generation counter, advanced on rollback, FORWARD resolution, image loading and compile-abort rollback. Save it before operations that may change the dictionary (FORGET, MARKER, EVALUATE/INCLUDE, arbitrary EXECUTE and host callbacks), and compare once on return. If changed, execute no further instructions in old native code; hand off to VM at the next Op. Add no check to direct calls proven nonmutating. D9 “zero routes into stale native code” means zero routes executing new calls or Forth operations in invalidated code; a return solely for handoff is permitted and counted separately. Whether a mid-execution VM resume adapter can be built remains unverified and must be established in the prototype. |
| D14 | Inner completion only stages work. At the outer `;`, generate the outer definition and nested quotations as one unit. For interpretation-state quotations, generate the whole unit when the outermost quotation closes. Compile abort discards staging and publishes nothing. Generation failure uses VM. A FORGET inside a unit invalidates only entries related to the removed portion; surviving words use VM. Retain memory until no references use it. For quotations, D1 means the outermost `;`; D7 tail discard has two phases: immediate withdrawal of execution eligibility and physical release delayed until safe. |
| D15 | Keep State as the single authoritative state and use VM-compatible continuations in native execution. Stack payloads, locals and CATCH records stay in State; L0/L1 write every depth change to State. Only Running may be held temporarily in native code. Colon caller continuations, including Op positions and native return addresses, are stored in State frames and transferred by jumps under D22. Ownership and writeback at transitions follow the table below. D7 “executing” includes code reachable from the current native position, saved callers, CATCH continuations and suspended host calls. Identify code by a serial for each generation, never by word ID or PC. Validate table details with prototype differential tests. |
| D16 | Record the originating range and its revision for native DOES> bodies separately from CREATE words. Read the current range on every use and enter native code only when it matches the record. Overwrite, removal or PC reuse invalidates the mapping even if the CREATE word survives. On a miss, follow the existing VM behavior: push the data address and execute the saved range. Add no new error. |
| D17 | Follow the event table below. Generate completed definitions, including quotations, together after all Op transformations. FORWARD resolution and forgetTargets advance the generation without regeneration. FORGET/MARKER invalidate removed portions and release active code only when safe. Successful full image replacement generates in dictionary order after transformations and invalidates all old native code. Append generates after transformations and invalidates only affected portions. Compile abort/rollback discards staging and invalidates removed entries. A limit, allocation failure or protection failure uses VM. Failure to produce native code must not undo a Forth definition. |
| D18 | Apply D9 thresholds to native versus fast loop without E2 exceptions: arithmetic and loops require `T_native <= 0.70 * T_fast`; each kernel using unsupported operations, including EXECUTE, CATCH and THROW, requires `T_native <= 1.05 * T_fast`. Keep E2 exceptions for fast-loop on versus `--no-fast-loop` only. Inherit only E2 measurement methods and priority for real programs. Arduboy remains the main production-adoption criterion (D9). |
| D19 | Measurement follows section 4A.8: all CASES and nine CATCH cases, Windows CPU 4, two independent seven-sample series, delta <= 2%, and separate proof-run counters. |
| D20 | Complete 1563 with D21 Windows prerequisites, minimal L0/L1 and mixed VM execution, zero differential mismatches and proof of native execution for the implemented subset, provisional arithmetic/loops speed evaluation under D19, and generation-time/memory records including small words. No unexplained difference is allowed within 1563. Disable unvalidated paths or send them to VM. A speed miss requires Lemon’s decision under D9. Full correctness coverage (FORWARD, running rollback, quotations, DOES>, CATCH/THROW, VM round trips after the cap, failures and image loading) belongs to tque 1564 after 1563. |
| D21 | As the first work of 1563, before executing even one native instruction, verify the seven prerequisites below: memory allocation/protection/release, instruction-cache synchronization and publication order, Windows x64 and Zig helper calling conventions, host-stack and Forth call limits, unwind requirements, CFG, and separation of writable and executing pages. If any prerequisite cannot be met, use VM without native execution. If Microsoft official API documentation is needed, ask Lemon for permission at that point. See the recorded experiment results below for the verified subset and remaining conditions. |
| D22 | Do not use host `call`/`ret` for colon-word calls. Save the caller continuation (Op position and native return address) in a State frame, jump directly to the callee native entry, and have EXIT retrieve the return address from the frame and jump to it. D7 “direct call” means a destination known at compile time with no indirect entry, not a host `call` instruction. This follows D15’s authoritative State. |

## 5. OS executable memory: locally verified limits

Source base is `zig env` lib_dir + `/std`, locally under `C:/Users/n_fuk/AppData/Local/Microsoft/WinGet/Packages/zig.zig_Microsoft.Winget.Source_8wekyb3d8bbwe/zig-x86_64-windows-0.17.1/lib`. Library declarations are evidence of available bindings, not complete OS contracts or runtime acceptance.

| Platform | Verified in that std tree | Unverified and proposed action |
| --- | --- | --- |
| macOS arm64 | `c.zig:8986–9000` provides the Darwin packed MAP flags with JIT; `c.zig:11102` declares mprotect. | Exact MAP_JIT permission rules, hardened-runtime entitlements/signing, pthread_jit_write_protect_np declaration/contract, per-thread write protection and sys_icache_invalidate/cache synchronization were not established from std (this check was skipped by the user's decision of 2026-12-31, since native code stops at the prototype). Treat the requested W^X/MAP_JIT/write-protection protocol as a platform design requirement pending verification, not a usable recipe. Keep VM until validated. |
| Windows | The searched std bindings did not establish VirtualAlloc, VirtualProtect or FlushInstructionCache contracts. `heap.zig:548` only comments on VirtualAlloc alignment; it is not API documentation. | Allocation/protection flags, old-protection handling, release, instruction-cache flush, CFG/unwind integration and generated-code entry constraints were not checked at this time (D21 later confirmed allocation, protection and synchronization; the rest was skipped by the user's decision of 2026-12-31, since native code stops at the prototype). Proposed abstraction: allocate writable, emit, protect executable, synchronize instructions, publish only on success; exact calls/ordering require verification. |
| Linux | `posix.zig:648–692` mmap wrapper translates errors including AccessDenied/PermissionDenied; `os/linux.zig:1577` mmap and `1613–1615` mprotect syscall wrapper; `c.zig:2009–2018` protection flags and `11102` mprotect declaration. | Exact page alignment/protection policies and architecture cache maintenance, especially aarch64, were not checked (skipped by the user's decision of 2026-12-31, since native code stops at the prototype). Prototype proposes writable allocation followed by executable protection, no persistent RWX; executable-memory denial falls back to VM. |

Require a platform abstraction for allocate/write/finalize/publish/retire/free and instruction-cache synchronization. Do not infer cache synchronization from mprotect or coherent x86 data caches. Do not publish executable entry addresses before finalization; do not modify pages executing on another thread. Saved executable pages and relocations are excluded from the initial image format. Enabling a platform waits for its own evidence, not another OS's successful test. D3/D4/D6/D7 are decided above; the platform API details remain implementation proposals requiring verification.

## 6. Stages, prototype and acceptance

D1–D22 are approved. D20 bounds 1563 completion; full correctness coverage belongs to tque 1564. Details beyond those decisions remain implementation proposals.

1. As the first work of 1563, verify all seven D21 Windows prerequisites before any native instruction executes. Specify ABI, position maps, mixed execution, dictionary rollback and active-body retention under D13–D15 and D22.
2. Build a small Windows x86_64 prototype with both L0 and L1, generating at the D14 completion boundary. Complete 1563 with proof for the implemented subset, provisional D19 arithmetic/loops speed evaluation, and generation-time/memory records including small words. Unvalidated paths stay disabled or use VM. Incrementally cover literals, stack operations, arithmetic, branches, EXIT, direct colon-to-colon jumps with State-frame continuations (D22) and DO/LOOP; unsupported execution uses VM.
3. In tque 1564, expand differential coverage to memory, locals, dynamic destinations, CATCH/THROW/DOES> and reentry. Verify D7 lifetime rules without substituting whole-cache invalidation or indirect entry cells.
4. After the initial Windows D21 gate, verify each remaining platform ABI, executable-memory and instruction-cache protocol in D3 order.

D9 decision: compare with the fast loop in the same executable. The native-disabled switch is provisionally named `--no-native-code`, not an existing option. At every stage require zero unexplained differential mismatches, proof of native execution of target operations (VM-only fallback does not pass), and zero routes into stale native code after FORGET/MARKER. Under D13, this means zero new calls or Forth operations in invalidated code; a return solely for VM handoff is permitted and counted separately.

D18 judgment applies under the D19 measurement protocol (all CASES and nine CATCH cases, Windows CPU 4, two independent seven-sample series, delta <= 2%, separate native proof runs):

| Comparison | Judgment |
| --- | --- |
| L1 native versus fast loop: arithmetic and loops | Each `T_native <= 0.70 * T_fast`. |
| Native versus fast loop: each kernel using unsupported operations, including EXECUTE/CATCH/THROW | Each `T_native <= 1.05 * T_fast`; no E2 exceptions. |
| Fast-loop on versus `--no-fast-loop` | Keep E2 exceptions for this comparison only. |

Compare arithmetic, calls and loops in the prototype. L1 must reduce CPU time by at least 30% in both arithmetic and loops; kernels using unsupported operations must not regress by more than 5% (including EXECUTE, CATCH and THROW; D18). The user approved 30% and 5%; 30% is an approved proposal without empirical grounding. L0 is recorded only. If the target is missed, Lemon decides between L2 and another approach. Record generation time at definition completion and after image loading, memory use, and generation time/memory per small emulator-block-sized word. Lemon sets the memory limit after the prototype.

Production adoption primarily requires Arduboy faster than the fast loop. Lemon sets the required percentage after prototype results; Inherit only E2 measurement methods and priority for real programs; E2 numerical exceptions apply only to fast-loop on versus `--no-fast-loop`, never native versus fast loop (D18).

Differential harness proposal: compare independently initialized States following Pair in `src/tests/fast_loop_support.zig`. Check error identity, partially popped state, all stacks, memory, locals, dictionary/Ops, output, failed_pc, backtraces and CATCH restoration. Include allocation/protection failure, capacity boundaries, stop, reentry, ID reuse and rollback during execution.

## 7. E2 and existing tasks (D10 decision)

Hold 1492, 1493, 1495, 1503 and 1513 without deleting them: alternative plan if D9 fails; decide deletion per task after a successful prototype. Continue 1494 and remove its 1493 dependency. Make 1505 wait for 1560. Remove 1495 dependencies from 1496, 1501 and 1502. Recorded in task notes, according to the user-supplied record.

This records the user-supplied decision; tque was not run for this edit. E2 is the fast-loop comparison baseline; its measurements were not reverified here.

## 8. Relationship to tque 1561 (D11 decision)

1561 concerns common machinery for Forth emulators translating guest CPU blocks into Forth words at runtime.

Add no dedicated mechanism now; apply D1 and D7 like other words. Measure generation time and memory per small emulator-block-sized word in the prototype. Reflect requirements for individual disposal, delayed generation or other dedicated mechanisms after 1561 establishes them.

Generation follows D1 with the D14 quotation completion boundary; storage and disposal follow D7 dictionary order and rollback, separating immediate invalidation from safe delayed release under D14/D15, with VM beyond the limit. The need for a dedicated mechanism is not established.

## 9. Approval and unresolved evidence

The user approved D1–D22 on 2026-11-30. Remaining decisions are those explicitly deferred: reconsidering D1 if generation is too slow; L2 and unchecked settings after L1; workers; SAVESYS pre-generation/native persistence; memory limits; production speed percentage; per-task deletion; and dedicated 1561 mechanisms.

Not checked at this time: ISA/ABI, OS executable-memory/signing/instruction-cache protocols, encoder correctness, speed, generation time, memory use, real emulator performance and real OS/CPU behavior (the prototyped parts were confirmed later; the rest was skipped by the user's decision of 2026-12-31, since native code stops at the prototype). Design approval does not establish implementation or performance validation. No implementation, tests or timing were performed for this edit.
