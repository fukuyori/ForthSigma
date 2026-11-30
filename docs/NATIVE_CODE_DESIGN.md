Approved by the user on 2026-11-30 (D1–D11).

# Native compilation of Forth words — tque 1560

English primary design; [Japanese version](NATIVE_CODE_DESIGN.ja.md). D1–D11 are user decisions approved on 2026-11-30. Implementation proposals and unverified evidence remain distinct from those decisions.

## 1. Goal and evidence boundary

Compile Forth definitions into native instructions while keeping emulator CPU cores in Forth. MSX2+ (Z80 3.58 MHz) is a workload goal, not a promised throughput. The approximately 40,000 AVR cycles/s on Windows and AVR 16 MHz reference are supplied background, not measurements reproduced here. Guest cycles, host instructions, dispatches and wall time are different quantities; their ratio cannot predict native speedup.

Only repository files and the installed Zig standard library were inspected. No git, tque, network, gforth source, build, execution test or timing was used. Source line references describe the inspected working files, not a pinned revision; concurrent source edits can move them.

## 2. Current execution model

| Area | Observed implementation and evidence |
| --- | --- |
| Representation | `src/core/defs.zig:1383–1506`: `Op { kind: OpKind, value: Cell = 0 }`; a compile-time assertion keeps the tag one byte. This is not a claim that the whole Op is packed or one byte. `Word` holds u16 code bounds, DOES bounds and locals size (`1351–1375`). |
| Operation families | `defs.zig:1383–1473`: call/compile_call/builtin/call_builtin/call_colon; literal/float_literal/execution_token; store_value/add_value; branch/branch_zero; DO/?DO/LOOP/+LOOP/LEAVE and signed, unsigned, inclusive, FOR/NEXT and memory loop variants; print/string/counted/abort strings; DOES/EXIT; local_frame/store/fetch/address/execute. Primitive tags cover stack manipulation, integer arithmetic/comparisons/bit operations, return stack, cell/byte memory, I/J, address arithmetic/shifts, float arithmetic/stack and EXECUTE. `1484–1488` maps hot builtins to tags, others to call_builtin. |
| Colon calls | `src/forth.zig:1681–1685`, `1716–1733`, `2141–2264`: bounded call depth, explicit VM CallFrame/Running with continuation PC, end, defining word and locals frame; ordinary and specialized calls enter code ranges. The Forth return stack is separate from these VM frames. |
| Return | `forth.zig:1897–1912`, `2409–2418`: returnToCaller frees the current local frame, restores the saved caller and decrements call depth. CATCH success consumes its continuation and pushes zero; that push can itself fail after caller restoration. Range-end return also uses this path (`2118–2130`). |
| Loops | `forth.zig:2324–2367`: DO consumes start then limit and checks loop capacity; ?DO handles equal bounds and keep-frame flag. LOOP wraps its index, +LOOP uses loopCrossed; extended modes delegate to `src/core/words_loops.zig`. LEAVE uses the frame exit PC and keep rule. These are separate loop frames, not native call frames. |
| Locals | `forth.zig:2421–2453`, `defs.zig:1378–1379,1495–1503`: zeroed frame in logical memory, capacity check, low 32-bit offset plus LocalKind, typed load/store, address-taking and local xt execution. Native register caching must respect exposed local addresses. |
| EXECUTE and DEFER | `forth.zig:1711–1713,1789–1884,2448`; `src/core/words_defining.zig:44–66,181–185`: xt is a validated dictionary ID, not a host pointer. DEFER actions are cells in logical memory; calls resolve them dynamically and preserve depth accounting. DEFER! writes that cell; DEFERS compiles the current action. EXECUTE enters word dispatch, including dynamic/non-colon kinds. |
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

## 3. User decisions D1–D11

| Item | Decision (2026-11-30) |
| --- | --- |
| D1 Generation timing | Generate native code when a definition is completed (`;`). This matches Forth compilation, avoids building per-call entry checks, and suits 1561 words executed immediately after creation. Measure generation time in the first prototype; if loading is too slow, the user will reconsider first-execution generation. Consider SAVESYS pre-generation later. |
| D2 Compilation level | Target L1: inline frequent operations and call existing handlers for the rest. Prototype both L0 (all calls) and L1 to compare direct expansion. Decide on L2 (register-cached stack tops) after L1 results. |
| D3 CPU and OS order | Windows x86_64 → Linux x86_64 → aarch64 (Linux → macOS). Use the current VM (fast loop) on unsupported environments, including Linux arm32 and Cortex-M0+, and when executable memory is denied. |
| D4 Safety checks | Retain all checks and match VM error identity, failed_pc, backtrace and partially popped state. Combine provably redundant checks within a word only when error state also matches, verified by differential tests. No unchecked setting now; reconsider its need after L1 measurement. |
| D5 Debug, stop and workers | Follow fast-loop eligibility: counted execution (trace, profile, step, WATCH and execution limits) and workers use VM. Other execution uses native code even with debug=true; map native positions to Op positions for VM-equivalent failed_pc and backtraces. Check halted at the same fast-loop boundaries. Reconsider native workers after cancellation checks and cache sharing are decided. |
| D6 Canonical form and persistence | Keep Op canonical; native code and position maps are disposable derivatives. SAVESYS stores only Op as today; generate native code after loading. Images remain CPU/OS independent. Decide native image payloads later together with SAVESYS pre-generation. Include post-load generation time in D1 measurements. |
| D7 Invalidation, lifetime and limit | Append native code in dictionary order; discard back to the corresponding position on FORGET, MARKER and image restoration. Use direct native calls between colon words (Forth static binding). Read DEFER, EXECUTE, VALUE and DOES> destinations at runtime on every use; never embed them. Keep executing bodies until they return. Limit native-code memory; definitions after the limit use VM. Lemon sets the limit after prototype memory measurements. |
| D8 Generator | Write a small Zig encoder restricted to needed instructions; use no external generator, preserving one Zig-only executable without added dependencies, licenses or size. Verify emitted bytes by disassembly (for example llvm-objdump) in the prototype. |
| D9 Acceptance | Compare against the fast loop in the same executable, using a native-disabled switch provisionally named `--no-native-code`. At every stage: zero unexplained differential mismatches, proof that target operations ran natively (VM-only success does not pass), and zero routes into stale native code after FORGET/MARKER. Prototype L1 must reduce CPU time by at least 30% in both arithmetic and loops; kernels using unsupported operations must not regress by more than 5%. Record L0 only. Record generation time and memory; Lemon sets limits from results. The user approved 30% and 5%; 30% has no empirical basis. If missed, Lemon decides between L2 and another approach. Production adoption primarily requires Arduboy faster than the fast loop; Lemon sets the required percentage after the prototype. Inherit E2 policy for microbenchmarks. |
| D10 Existing tasks | Hold 1492, 1493, 1495, 1503 and 1513 without deleting them: alternative plan if D9 fails; decide deletion per task after a successful prototype. Continue 1494 and remove its 1493 dependency. Make 1505 wait for 1560. Remove 1495 dependencies from 1496, 1501 and 1502. Recorded in task notes, according to the user-supplied record. |
| D11 Runtime-created disposable words | Add no dedicated mechanism now; apply D1 and D7 like other words. Measure generation time and memory per small emulator-block-sized word in the prototype. Reflect requirements for individual disposal, delayed generation or other dedicated mechanisms after 1561 establishes them. |

Considered but not selected: the D1 draft recommended first-execution generation; retain it only as an alternative if generation time is unacceptable. The D7 draft recommended whole-cache invalidation and indirect entry cells; reject this approach to avoid fixed overhead on every call.

## 4. Runtime contract (D1, D4–D7)

D1/D7 decisions: generate at `;`, use direct calls between statically bound colon words, and append native code in dictionary order. FORGET, MARKER and image restoration discard to the corresponding position, retaining executing bodies until return. Read DEFER, EXECUTE, VALUE and DOES> destinations at runtime on every use. Definitions beyond the memory limit use VM. Whole-cache epoch checks and indirect entry cells are not the ordinary call contract.

D4–D6 decisions: preserve all checks and exact VM error state. Counted execution and workers use VM; other execution uses native code even with debug=true, mapping positions for failed_pc and backtraces. Keep halted observation boundaries unchanged. Op remains canonical, including persistence.

The following are implementation proposals, not additional user decisions. Consider an internal ABI with State, explicit continuations and distinct return, resume-VM, error and stop results. Verify Windows and SysV conventions separately. Direct calls must preserve VM call-depth/frame/locals and CATCH/THROW semantics; the concrete ABI and host-stack handling remain unresolved. Map native positions to Op/continuation PCs and materialize state at helper, reentry and VM boundaries. Never replay a partially failed Op in VM. Forth addresses remain logical-memory offsets; do not expose generated code as writable Forth memory. Differentially test unsupported-word handoff, allocation failure, dictionary rollback and retention of active bodies.

## 4A. Execution agreements (supplement to D7)

**D12 and later in this section are proposals awaiting user approval.** They do not amend approved D1–D11. Each recommendation below is a proposed contract, not an implemented or tested property. Evidence is limited to repository sources inspected for review items 1–10; no external API verification or measurement was performed. References in sections 5–6 retain their existing numbering.

### 4A.1 Mutable FORWARD calls — D12 (review 1)

**Problem and evidence.** `src/core/words_parsing.zig:31–51` sets a FORWARD word's value and rewrites `.call`/`.compile_call` operands on resolution; forgetting also rewrites `.call_colon` to `.call`. Resolution occurs at `src/core/definers.zig:138–145` (the current resolve call is line 144). `src/tests/p07d_test.zig:123–128` expects 7, -259, 8 across resolution, removal and replacement. The rewrite on removal matches every call to the target, not just calls originally compiled through that FORWARD. Original provenance alone is insufficient. An unresolved FORWARD raises InvalidDefinition (`src/forth.zig:1622–1624`); `.compile_call` requires compilation and compiles a call rather than executing the target (`2288–2290`).

**Options.** Patch native call sites; regenerate affected callers and their address dependencies; or use runtime resolution for the mutable call class, retaining ordinary static direct calls.

**Recommendation: D12.** Choose runtime resolution, with a mutable-site descriptor keyed by code-instance identity and Op position. Classify unresolved FORWARD operands and resolved targets having FORWARD aliases, including directly written calls to such targets. Build this classification after resolution/specialization and before publication. Mutation hooks must mirror the actual rewrite predicates and order, including multiple aliases, instead of guessing original provenance. At a mutable site read the current canonical Op; when its operand identifies a FORWARD, read that word's current value and use existing dispatch/error semantics. When the Op already contains the resolved target, use that current target. Preserve `.compile_call` as compilation, never substitute execution. Compare canonical kind/operand with descriptor interpretation after every resolve/forget mutation in tests; native-position maps continue to identify the same Op site. This supplements the simple value-reading proposal because value alone cannot reproduce the current rewrites. No machine-code regeneration is required for these sites. Ordinary immutable colon calls remain direct (D7); resolve/forget mutation boundaries follow D13. Loaded images reconstruct classification from canonical Ops and current aliases; no host pointer or provenance is persisted (D6).

Packed inline operands must be decoded before classification. If a restored inline span could hide a mutable FORWARD call, do not lower its copied body as immutable native instructions: use a VM path preserving the canonical inline guard/span semantics, or prove an equivalent mutable-site lowering first (`src/core/inline_calls.zig:93–110`; `src/forth.zig:2142–2151`). Compilation-time source spelling is not sufficient evidence of immutability.

### 4A.2 Dictionary changes during execution — D13 (review 2)

**Problem and evidence.** `src/tests/inline_calls_test.zig:59–84` removes the active caller and a later callee through EVALUATE/FORGET or MARKER, then expects InvalidExecutionToken, stack `{10}`, no output and zero call/frame depths. VM checks are at `src/forth.zig:1711–1713,2142–2155`; rollback is at `1218–1254`. The existing saturating `task_structure_epoch` increment at `1219` is not by itself a complete native-code generation protocol.

**Options.** Guard every direct call; retain and run all removed dependencies; or guard only returns from operations capable of dictionary mutation and hand changed continuations to VM.

**Recommendation: D13.** Use a native dictionary generation with no identity reuse or silent saturation; on exhaustion disable native publication and drain safely. Change it on every semantic dictionary/Op mutation relevant to native assumptions, including rollback, resolution, image replacement/append and abort cleanup. Before a potentially mutating operation, materialize the continuation and save the generation. On return from FORGET, MARKER, interpretation via EVALUATE/INCLUDE, arbitrary EXECUTE, host callbacks or an unproven helper, compare once at that boundary. Nested/reentrant invocations each own their boundary. Transitively mutating colon callees report that property to their callers; unclassified operations are conservatively mutating. A normal proven nonmutating direct call gets no generation check.

On change, the retained old native frame may return only to its pinned boundary landing pad, which transfers the remaining execution to VM at the saved next Op; it must execute no further compiled Forth operation or new native call. The same rule applies while unwinding to older native callers. Existing frames preserve the VM's saved PC/end/locals even if their defining word was removed; do not reject that continuation just because its word ID vanished. New calls use current VM wordId/inline guards and current dictionary contents: the test above must still push 10 and fail at the removed A with InvalidExecutionToken. Do not turn it into an early caller error or keep A runnable. Reused IDs resolve as the VM currently resolves them, never to old code. Resume reads current Op storage, including VM behavior after PC reuse; do not invent an immutable Op snapshot. This requires a resumable VM adapter and differential validation, not a claim that the current private loop API already supplies it.

**Relation to D9.** Proposed meaning of “zero routes into stale native code”: zero new entries, calls or resumed Forth operations in invalidated code. A return solely into a retained landing pad for handoff/cleanup is permitted and counted separately. This is an interpretation requiring approval, not a relaxation silently applied to D9. Invalidation removes new-entry eligibility immediately; retention only postpones physical reclamation (D7).

### 4A.3 Quotation completion and allocation — D14 (review 3)

**Problem and evidence.** `src/core/quotations.zig:61–104` inserts a branch in the outer definition, allocates an anonymous colon, completes it using endDefinition, restores the outer compiler and patches the branch. Completion order differs from dictionary order and outer/inner Op ranges overlap. `28–45` rolls back the unfinished tree.

**Options.** Emit on every inner close and repair ordering; reserve separate slots; or stage the whole definition tree and publish one allocation group.

**Recommendation: D14.** At the outer `;`, finalize all nested quotations, then generate the outer word and its inner words as one transaction, with entry metadata in dictionary-ID order and explicit per-entry Op maps, not assumptions about disjoint Op ranges. An interpretation-state quotation has no outer colon: its outermost quotation close is the completion boundary for that tree; nested closes only stage work. On abort discard staging and publish nothing. On native generation/protection failure leave the completed Forth definitions usable in VM and free unpublished native allocations.

On partial FORGET within a group, invalidate removed members and any surviving entry whose native body depends on removed/rewritten Op ranges. Keep affected surviving words on VM; never remove extra dictionary words. Trim physical storage only where no surviving member, active continuation or other valid direct reference needs it; otherwise retain the group until those references end, counting the retained space against D7's cap. The compiler must verify each direct dependency remains valid under a dictionary suffix removal; group layout is not proof of validity. Propagate invalidation through incoming direct-call dependencies before accepting any new entry, so a still-valid caller cannot enter an invalidated callee. Active callers switch to VM by D13. Retaining bytes never restores execution eligibility.

**Relation to D1/D7.** Inner completion calls endDefinition before outer `;`; treating it as staging and treating dictionary-order discard as logical invalidation with group-delayed physical reclamation need user agreement. These are the precise tensions with literal per-word immediate generation/tail truncation; D1/D7 remain unchanged here. If that interpretation is rejected, reservation/layout design must be settled before implementation, rather than silently changing either decision.

### 4A.4 State ownership and active code instances — D15 (review 4)

**Problem and evidence.** Running and CatchContinuation are explicit (`src/forth.zig:1716–1733`); return/CATCH restoration changes caller state before a possibly failing success push (`1887–1912`). Execution entry restores frame/call depths and locals on exit (`1978–2016`); errors use the CATCH driver (`2044–2059`). DOES executes a range with null defining_word (`1634–1640`), and TRAVERSE-WORDLIST can reenter execution (`src/core/words_dictionary.zig:45–58`).

**Options.** Keep state implicitly on the host stack; duplicate VM state in a separate runtime; or use explicit VM-compatible continuations and a single authoritative State.

**Recommendation: D15.** Use explicit continuations. The following proposed ownership table is part of the internal ABI. S denotes State; N denotes the currently executing native activation; V denotes the VM driver. Stack payloads, logical locals and CATCH records stay in S. “Depths” includes data, float, Forth return, loop, control and interpretation-loop depths; frame_depth, call_depth, locals_top and catch_depth are listed separately by their behavior below. Native L0/L1 write depths to S after each observable update; Running alone may be local between boundaries. Future caching requires D4-equivalent writeback.

| Transition | Running and depths | Frames, locals and CATCH | Publication and code retention |
| --- | --- | --- | --- |
| Host/reentrant entry | Entry driver saves entry frame/call depths, locals_top, catch depth and suppression; initializes Running. N or V owns current Running, S owns all depths. | Preserve suspended outer invocation; use its own entry bounds/debug sentinel as VM does. | Pin exact code instance before entry; keep suspended outer pins. |
| Colon call | N saves caller's next-PC Running before entering callee; checks target validity and call capacity in VM order, updates S depths once. | Caller goes into S.frames; callee owns its Running/locals frame; locals bytes remain in S; CATCH records unchanged unless entering CATCH. | Pin callee before transfer; caller remains pinned. Direct calls do not bypass capacity checks. |
| Normal return / EXIT / range end | N or V restores caller Running and decrements depths as returnToCaller does. | Release callee locals; on CATCH success restore continuation/suppression and push zero after caller restoration. | Release callee pin only after leaving its code; preserve restored caller pin, even if zero push fails. |
| N to V / helper / host callback | N writes full next-PC Running before transfer; S depths include all partial effects. | Transfer explicit frame/locals/CATCH state, without creating duplicate Forth calls. Reentrant execution has separate entry snapshots. | Pin suspended native continuations; failed Ops are never replayed. D13 applies at mutating returns. |
| V to N / VM callee return | V supplies current Running and S depths; adapter transfers ownership once. | Resume existing continuation rather than rebuilding locals or CATCH. | New entry requires a valid current instance. Resume native only if continuation instance and generation remain eligible; otherwise stay in V. |
| Error, including helper error | Reflect helper-updated Running before failed_pc/backtrace; S retains partial pops and writes. | V error driver owns handling; restore entry frame/call depths, locals_top and catch depth on escaping exit as existing defers do; do not restore all data depths on uncaught errors. | Release abandoned pins exactly once after diagnostics; keep pins needed by catch/outer continuations. |
| halted | Write Running at existing D5 observation boundaries; pass to V stop handling. | Match `forth.zig:2100–2112`: complete at entry CATCH depth, otherwise resumeCatch then push zero; ordinary return/entry cleanup still applies. | Drop pins for discarded activations, retain remaining outer continuations. |
| THROW / failed CATCH | Materialize failing state; V resumeCatch restores Running, frame/call depths and locals_top; CatchContext restores its saved depths/compiler state. | Preserve VM handleError ordering, suppression and a failing throw-code push; Quit/StepLimit/TaskCancelled still escape. THROW 0 uses normal continuation. | Release every unwound activation, including skipped host returns; never rely only on native return destructors. |
| CATCH continuation after handling | V owns restored caller until handling succeeds, then may transfer an eligible continuation to N. | Keep exact CatchContext and frame association; successful CATCH uses normal-return row. | A retained but invalidated continuation stays in V; no stale native resumption. |

Define D7 “executing” as every code instance reachable from current native PC, saved caller/VM continuation, CATCH continuation, or a suspended host/reentrant invocation in this table. Identify an instance by allocation identity plus a nonreused serial and entry/range identity, never Word ID or PC alone. A pin retains its instruction bytes, position maps and required allocation metadata. Reclamation waits for all pins and valid direct-reference owners; allocation groups may contain several instances. Release on normal return, handoff, error, halted and THROW; report retired pinned bytes, group/page slack and maps in memory use (D11). This does not add a dedicated disposable-word mechanism.

### 4A.5 DOES range identity — D16 (review 5)

**Problem and evidence.** `src/forth.zig:2390–2406` attaches the current tail range to last_created_word. Rollback at `1190–1255` does not clear every surviving DOES range. Execution reads saved bounds and runs with null defining_word (`1634–1640`). A retained created-word ID does not establish ownership or validity of its DOES native body.

**Options.** Infer ownership from dictionary order; clear saved DOES metadata and add errors; or keep separate range-to-instance validity and a VM route.

**Recommendation: D16.** Record the generating allocation/instance and range revision for each native DOES entry separately from the created word. Read current DOES bounds on every use (D7); accept native execution only when the range-to-instance mapping is still live and matches the current range revision. On overwrite, removal or range/PC reuse invalidate the mapping, even if the created word survives. On a miss push the data address and run the current saved range through the existing VM path with null defining_word and identical depth accounting. Do not add a native-only stale-range error, clear VM metadata, or promise InvalidExecutionToken for this case: the existing VM range behavior is the oracle. Reattach native mappings only after generating the matching range; pin active instances by D15.

### 4A.6 Generation, invalidation and collection events — D17 (review 6)

**Problem and evidence.** Full restore specializes then restores inline spans (`src/core/image_restore.zig:81–96`); append relocates then specializes added Ops (`src/core/image_append.zig:109–128`) but does not call inline restore there. Inline restoration rewrites Ops (`src/core/inline_calls.zig:72–113`). Error cleanup and CATCH rollback truncate definitions (`src/core/error_reporting.zig:49–62,286–302`); quotation abort does likewise (`src/core/quotations.zig:28–45`).

**Options.** Generate at every raw insertion; defer everything to first execution (would reopen D1); or add explicit post-finalization and rollback hooks.

**Recommendation: D17.** Use these hooks, after all applicable relocation, specialization and inline restoration. Do not assert append currently restores inline spans or add such a pass merely for native generation.

| Event | Generation/publication | Invalidation and collection |
| --- | --- | --- |
| Completed colon / quotation tree | After final Op transformations, resolution and D14 completion, generate transactionally. | Failed native generation publishes nothing; completed Op stays usable in VM. |
| FORWARD resolve / forgetTargets | Update mutable-site metadata atomically with canonical Ops; no regeneration for D12 sites. | Advance D13 generation; remove deleted targets from new-entry lookup. |
| FORGET / MARKER | Later completed definitions may generate new instances. | Invalidate removed suffix and affected range/dependency entries before reuse; retain pins and group dependencies, collect when safe. |
| Full image replacement | After successful canonical installation, relocation, specialization and inline restoration, rebuild maps and generate in dictionary order. | At replacement commit invalidate all previous instances/maps and advance generation; retire pinned bodies until safe. Never publish from a partly installed image. |
| Image append | Generate added entries only after append relocation/specialization and all applicable finishing passes; rebuild relevant FORWARD/DOES metadata. | Preserve unaffected old entries; invalidate any actually changed dependencies; advance generation at commit. |
| Compile abort / quotation abort / CATCH rollback | Discard unpublished staging; generate nothing from abandoned definitions. | Invalidate removed entries and reused Op ranges even when forgetFrom was bypassed; advance generation, collect with D14/D15 rules. |
| Native limit / allocation / protection / finalization failure | Keep canonical definitions in VM; no half-published entries or addresses. | Release staging and failed allocations through verified OS cleanup; pinned retired bytes still count toward cap. |

D6 still saves canonical Op only. Native publication failure must not roll back a successfully completed Forth definition; canonical compilation errors continue existing cleanup behavior.

### 4A.7 D9 versus E2 exceptions — D18 (review 7)

**Problem and evidence.** D9 combines a 5% cap with inherited E2 policy. `docs/VM_FAST_LOOP_DESIGN.md:235–242,330–347` distinguishes calibration, the same-executable comparison, and the later accepted exceptions: EXECUTE/CATCH families and empty-loop may exceed limits; other E2 cases use 3%, THROW families 10%. These are recorded E2 on/off decisions, not native measurements.

**Options.** Automatically inherit those numerical exceptions for native versus fast loop; or apply D9's native-specific thresholds independently and inherit E2's reporting/calibration and real-workload priority.

**Recommendation: D18.** Choose the latter interpretation, pending approval. Do not change the approved 30%/5% values or silently enlarge 5% by calibration noise.

| Comparison / kernel | Proposed judgment |
| --- | --- |
| L1 native versus fast loop: arithmetic, loops | Each must satisfy `T_native <= 0.70 * T_fast`. |
| Native versus fast loop: each kernel using unsupported operations | Each must satisfy `T_native <= 1.05 * T_fast`, including EXECUTE, CATCH, THROW and empty-loop when in this class; E2 exceptions do not transfer automatically. |
| Native versus fast loop: other fully supported diagnostics | Record individually; no additional numerical cap is invented here. Empty-loop is not automatically “unsupported”; classify from the frozen L1 support list. |
| E2 on versus --no-fast-loop | Keep E2's own accepted exceptions and limits for that comparison only. |
| L0 / Arduboy | Record L0, no L1 speed requirement; production adoption follows D9's Arduboy priority and user-set percentage later. |

**Relation to D9.** “Inherit E2 policy” and “5%” need this scope decision. If the user chooses inheritance of native exceptions instead, record explicit affected kernels and precedence first; do not mark this recommendation approved.

### 4A.8 Reproducible D9 measurement protocol — D19 (review 8)

**Problem and evidence.** `scripts/benchmark-runtime.py:86–106` defines CASES; `190–215,237` measures child process CPU between readiness and completion. `.work/vm-speed/e2/bench/e2bench.py:17–34,42–84` adds CATCH cases, iteration counts, warmup exclusion, reversed order, medians and A/A calibration. `src/tests/fast_loop_support.zig:75–76` proves fast-loop entry only, not native operation execution.

**Options.** Select kernels/intervals after results; or freeze a manifest and compare identical workloads and intervals before making a judgment.

**Recommendation: D19.** Freeze source text/hashes for all CASES above, plus all nine CATCH entries in e2bench.py. Arithmetic and loops are the two 30% gates; calls is diagnostic. Classify every other case individually from the actual L1 supported-Op manifest; every case containing an unsupported Op belongs to the 5% table, not an average. If none represents a required unsupported path, add a separately identified diagnostic before measurement, rather than claiming coverage from all-VM arithmetic.

Use one debug=true product executable with identical optimization, baseline CPU and features; native enabled versus provisional `--no-native-code`, keeping fast loop enabled on both. Record executable hash, options, source hashes, OS/CPU, affinity and complete samples. Pin both modes to the same available logical CPU (propose Windows CPU 4 if available; otherwise record the chosen CPU); failure to pin is not a silently equivalent run. Separate each OS's results. Start with 150,000,000 BENCH-ITERATIONS for CASES; use each CATCH entry's specified count. Calibrate before comparison; if duration/noise is inadequate, revise counts equally for both modes and repeat calibration, recording the frozen counts.

Follow the runner's interval exactly: after BENCH-READY take process user+kernel CPU start, release KEY, receive BENCH-DONE plus checksum, then take CPU end. This includes release/output protocol CPU; it is not an assertion of timing only arithmetic instructions. Exclude process startup, source compilation and native generation before readiness; measure those separately, including image-load generation and per-small-word costs. No subtraction of guessed overhead. Check checksums and semantic differential results separately; numerical tolerance never excuses an observable semantic difference under D4.

Use two independent series, each with four interleaved copies N1/F1/N2/F2, one excluded warmup per copy and seven measured samples per copy. Reverse starting order in series 2 and alternate order per round. For each kernel/series let `T_native = median(N1)` and `T_fast = median(F1)`; retain N2/F2 for A/A checks. Define `delta = max(100*abs(median(N1)-median(N2))/min(median(N1),median(N2)), 100*abs(median(F1)-median(F2))/min(median(F1),median(F2)))`. Require delta <= 2% in both series before judging; otherwise recalibrate. Apply `T_native <= 0.70 * T_fast` and, where applicable, `T_native <= 1.05 * T_fast` in each independent series. Do not pool a failing series into a passing median.

Add test-only counters for native target-Op executions, VM handoffs (reason and next PC), VM-to-native returns, and retired landing-pad returns. Count executed operations, not merely entry or generated bytes; avoid double counting on handoff and never count VM execution as native. Assert nonzero native target counts and expected transfers in dedicated proof runs like fast_loop_test_entries; do not enable per-Op counters in performance samples. These are proposed instruments, not existing fields. Report generation time, live/retired bytes, maps, group/page slack separately; no timing is performed in this document edit.

### 4A.9 Scope of tque 1563 — D20 (review 9)

**Problem and evidence.** Section 6's small emitter cannot establish all D9 correctness conditions; FORWARD replacement (`src/tests/p07d_test.zig:123–128`), running rollback (`src/tests/inline_calls_test.zig:59–84`), quotation trees and DOES/CATCH ownership above exceed its minimal instruction set.

**Options.** Make 1563 include the whole correctness matrix; or complete a bounded prototype and provisional speed evaluation, with full correctness acceptance assigned next.

**Recommendation: D20.** Limit 1563 completion to the Windows prerequisites in D21, minimal L0/L1 emission and mixed VM execution, differential proof for its implemented subset, native execution counters, provisional arithmetic/loops speed evaluation under D19, and generation/memory records including small words. A speed miss is a reported result requiring the D9 user decision, not permission to report the speed gate passed. Unsupported unvalidated scenarios must stay on a proven VM route or remain disabled; do not execute unsafe lifetime paths to obtain numbers.

The next task's full correctness matrix must cover FORWARD resolve/unresolve/compile_call; running FORGET/MARKER and interpretation/callback reentry; nested and interpretation quotations, partial deletion and abort; DOES reattachment/range reuse; CATCH/THROW/error/halted continuations; EXECUTE and ID/PC reuse; repeated VM/native round trips after the cap; allocation/emission/protection/cache/publication failures; replacement/append post-load generation; and repeated small-word generation/collection. Require D4-equivalent errors, stacks, frames/locals/CATCH, memory/dictionary/Ops/output and diagnostics, plus D9's zero stale-code paths. No unexplained mismatch is waived in 1563's tested subset; untested full-matrix conditions are explicitly unproven. This separates task completion from full D9 acceptance, without rewriting D9 or claiming production readiness. Task assignment is a proposal; no tque operation is performed.

### 4A.10 Before the first Windows native instruction — D21 (review 10)

**Problem and evidence.** Section 5 lists unverified OS contracts, while section 6's ordering could put verification after prototype execution. The repository call-depth checks and explicit VM frames (`src/forth.zig:1681–1685,1716–1733,1978–1997`) do not prove a generated host call chain is safe. Existing Windows declarations such as `src/main.zig:121–125` use `.winapi`, but do not specify a native-to-Zig helper ABI or generated-code memory protocol.

**Options.** Attempt execution before platform validation; or make a small platform/ABI validation gate the first prototype work.

**Recommendation: D21.** Choose a validation gate before the first native instruction, as the first work of 1563 and before section 6 stage 2 execution. All items below are **unverified** here. API names identify investigation targets, not confirmed recipes or API contracts.

| Prerequisite to verify | Required evidence / proposed failure behavior |
| --- | --- |
| Page allocation, protection, release | Verify page granularity/alignment, VirtualAlloc/VirtualProtect/release contracts, old-protection handling, all failures and cleanup; failed native preparation leaves VM usable. |
| Instruction cache and publication | Verify FlushInstructionCache requirements and exact order; proposed lifecycle is writable staging, complete emission/relocation/maps, executable finalization, required instruction synchronization/registrations, then publish atomically. Nothing callable is exposed on any failed step. Verify the order rather than treating it as proven. |
| Windows x64 calls | Verify arguments/results, shadow space, stack alignment at every helper call, nonvolatile integer/vector registers and return paths. Use explicitly declared helper conventions and verify Zig-emitted helper code; do not assume Zig's default convention equals the generated ABI. |
| Host stack versus Forth limits | Establish maximum native stack cost per level and available stack, including helpers/reentry/CATCH; preserve VM call-capacity/error ordering. If recursive host calls cannot safely reach the existing Forth limit, use explicit continuations/trampolines or VM fallback before exhaustion, not a lower Forth limit or host overflow. |
| Unwind, exceptions and stack walking | Determine whether the emitted prologue/calls require unwind metadata for supported exception/stack-walk behavior; verify registration/lifetime/unregistration, including whether RtlAddFunctionTable is needed. Do not claim metadata unnecessary without evidence; do not equate Forth THROW with Windows unwinding. Retain required metadata with pinned code. |
| CFG and execution policy | Establish whether CFG is enabled in the actual build/process and what indirect native/helper entries require; validate enabled configurations. If a required entry cannot be made executable under policy, select VM. No assumption that CFG is either enabled or absent. |
| Appending versus executing pages | Prefer separate writable staging pages and sealed executable pages, so append never toggles an executing page writable. Verify publication/reclamation with suspended continuations; if shared-page toggling is necessary, first prove no executing or pinned continuation can enter it. Account for page slack in D7/D11 memory. |

Failure of this gate keeps native execution disabled and uses D3's VM fallback. Exact API contracts, helper ABI, unwind/CFG status and real execution remain unverified; no network, external files, build or execution was used to fill these gaps. Later Linux/macOS platform gates in section 6 remain separate.

### 4A.11 Pending user decisions

All rows remain unapproved; D1–D11 retain their approved text.

| ID | Recommendation awaiting approval |
| --- | --- |
| D12 | Resolve mutable FORWARD sites at runtime from current Ops/value, tracking all actual rewrites; keep immutable colon calls direct. |
| D13 | Check generation only at potentially mutating return boundaries; changed continuations stay in VM, permitting pinned cleanup-only landing-pad returns. |
| D14 | Publish an outer definition/quotation tree as one dictionary-ordered group; separate logical invalidation from safe physical group reclamation. |
| D15 | Use explicit VM-compatible ownership/continuations and pin distinct generated code instances across every exit path. |
| D16 | Validate DOES by range-to-instance revision and use the unchanged VM range path on a native miss. |
| D17 | Generate after applicable final transformations; hook replacement, append and abort into invalidation/collection. |
| D18 | Apply D9's 30%/5% native-versus-fast thresholds independently of E2 on/off exceptions. |
| D19 | Freeze kernels and CPU interval; use pinned CPU, two independent seven-sample series, calibration and separate native execution proof counters. |
| D20 | Complete 1563 with a safe minimal prototype and provisional speed evaluation; assign full correctness acceptance to the next task. |
| D21 | Validate Windows memory, ABI, stack, unwind and CFG prerequisites before executing any generated instruction. |

## 5. OS executable memory: locally verified limits

Source base is `zig env` lib_dir + `/std`, locally under `C:/Users/n_fuk/AppData/Local/Microsoft/WinGet/Packages/zig.zig_Microsoft.Winget.Source_8wekyb3d8bbwe/zig-x86_64-windows-0.17.1/lib`. Library declarations are evidence of available bindings, not complete OS contracts or runtime acceptance.

| Platform | Verified in that std tree | Unverified and proposed action |
| --- | --- | --- |
| macOS arm64 | `c.zig:8986–9000` provides the Darwin packed MAP flags with JIT; `c.zig:11102` declares mprotect. | Exact MAP_JIT permission rules, hardened-runtime entitlements/signing, pthread_jit_write_protect_np declaration/contract, per-thread write protection and sys_icache_invalidate/cache synchronization were not established from std. Treat the requested W^X/MAP_JIT/write-protection protocol as a platform design requirement pending verification, not a usable recipe. Keep VM until validated. |
| Windows | The searched std bindings did not establish VirtualAlloc, VirtualProtect or FlushInstructionCache contracts. `heap.zig:548` only comments on VirtualAlloc alignment; it is not API documentation. | Allocation/protection flags, old-protection handling, release, instruction-cache flush, CFG/unwind integration and generated-code entry constraints are unverified. Proposed abstraction: allocate writable, emit, protect executable, synchronize instructions, publish only on success; exact calls/ordering require verification. |
| Linux | `posix.zig:648–692` mmap wrapper translates errors including AccessDenied/PermissionDenied; `os/linux.zig:1577` mmap and `1613–1615` mprotect syscall wrapper; `c.zig:2009–2018` protection flags and `11102` mprotect declaration. | Exact page alignment/protection policies and architecture cache maintenance, especially aarch64, are unverified. Prototype proposes writable allocation followed by executable protection, no persistent RWX; executable-memory denial falls back to VM. |

Require a platform abstraction for allocate/write/finalize/publish/retire/free and instruction-cache synchronization. Do not infer cache synchronization from mprotect or coherent x86 data caches. Do not publish executable entry addresses before finalization; do not modify pages executing on another thread. Saved executable pages and relocations are excluded from the initial image format. Enabling a platform waits for its own evidence, not another OS's successful test. D3/D4/D6/D7 are decided above; the platform API details remain implementation proposals requiring verification.

## 6. Stages, prototype and acceptance

D1–D11 are approved. Detailed sequencing and test methods below are implementation proposals, not additional decisions.

1. Specify ABI, position maps, mixed execution, dictionary rollback and active-body retention.
2. Build a small Windows x86_64 prototype with both L0 and L1, generating at `;`. Incrementally cover literals, stack operations, arithmetic, branches, EXIT, direct colon-to-colon calls and DO/LOOP; unsupported execution uses VM.
3. Expand differential coverage to memory, locals, dynamic destinations, CATCH/THROW/DOES> and reentry. Verify D7 lifetime rules without substituting whole-cache invalidation or indirect entry cells.
4. Verify each platform ABI, executable-memory and instruction-cache protocol in D3 order.

D9 decision: compare with the fast loop in the same executable. The native-disabled switch is provisionally named `--no-native-code`, not an existing option. At every stage require zero unexplained differential mismatches, proof of native execution of target operations (VM-only fallback does not pass), and zero routes into stale native code after FORGET/MARKER.

Compare arithmetic, calls and loops in the prototype. L1 must reduce CPU time by at least 30% in both arithmetic and loops; kernels using unsupported operations must not regress by more than 5%. The user approved 30% and 5%; 30% is an approved proposal without empirical grounding. L0 is recorded only. If the target is missed, Lemon decides between L2 and another approach. Record generation time at definition completion and after image loading, memory use, and generation time/memory per small emulator-block-sized word. Lemon sets the memory limit after the prototype.

Production adoption primarily requires Arduboy faster than the fast loop. Lemon sets the required percentage after prototype results; microbenchmarks inherit E2 policy.

Differential harness proposal: compare independently initialized States following Pair in `src/tests/fast_loop_support.zig`. Check error identity, partially popped state, all stacks, memory, locals, dictionary/Ops, output, failed_pc, backtraces and CATCH restoration. Include allocation/protection failure, capacity boundaries, stop, reentry, ID reuse and rollback during execution.

## 7. E2 and existing tasks (D10 decision)

Hold 1492, 1493, 1495, 1503 and 1513 without deleting them: alternative plan if D9 fails; decide deletion per task after a successful prototype. Continue 1494 and remove its 1493 dependency. Make 1505 wait for 1560. Remove 1495 dependencies from 1496, 1501 and 1502. Recorded in task notes, according to the user-supplied record.

This records the user-supplied decision; tque was not run for this edit. E2 is the fast-loop comparison baseline; its measurements were not reverified here.

## 8. Relationship to tque 1561 (D11 decision)

1561 concerns common machinery for Forth emulators translating guest CPU blocks into Forth words at runtime.

Add no dedicated mechanism now; apply D1 and D7 like other words. Measure generation time and memory per small emulator-block-sized word in the prototype. Reflect requirements for individual disposal, delayed generation or other dedicated mechanisms after 1561 establishes them.

Generation follows D1 at `;`; storage and disposal follow D7 dictionary order and rollback, with VM beyond the limit. The need for a dedicated mechanism is not established.

## 9. Approval and unresolved evidence

The user approved D1–D11 on 2026-11-30. Remaining decisions are those explicitly deferred: reconsidering D1 if generation is too slow; L2 and unchecked settings after L1; workers; SAVESYS pre-generation/native persistence; memory limits; production speed percentage; per-task deletion; and dedicated 1561 mechanisms.

Unverified: ISA/ABI, OS executable-memory/signing/instruction-cache protocols, encoder correctness, speed, generation time, memory use, real emulator performance and real OS/CPU behavior. Design approval does not establish implementation or performance validation. No implementation, tests or timing were performed for this edit.
