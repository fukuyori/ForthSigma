Draft. Before user approval. / 下書き。利用者の承認前。

# Native compilation of Forth words — tque 1560

English primary draft; [Japanese version](NATIVE_CODE_DESIGN.ja.md). Investigated on 2026-11-30 with local Zig 0.17.1. This document proposes choices; it does not approve implementation or replace existing plans. Every proposed policy below requires user judgment (利用者の判断が必要).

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

## 3. Choices requiring user judgment

All recommendations are proposals. Expected speed effects and implementation sizes below are hypotheses, not measured results.

| ID | Choices, advantages and disadvantages | Recommendation and reason |
| --- | --- | --- |
| D1 Generation time | JIT at definition completion: simple policy, pays for unused words and sees incomplete dependencies. Lazy first call: avoids unused work, adds first-call latency. Hot-count JIT: concentrates work but adds counters/threshold policy. SAVESYS AOT: moves work to save time but needs target/ABI/features/relocations and later definition handling. Both: flexible, largest maintenance surface. | Start with explicitly requested/lazy JIT of completed words; defer hot thresholds and SAVESYS native payloads. This isolates correctness and avoids image-format commitments. 利用者の判断が必要。 |
| D2 Compilation level | L0 subroutine threading: emit calls to existing semantic helpers plus branches/return; simple reuse, host ABI and state traffic can erase dispatch savings. L1 inline frequent literal/stack/arithmetic/control operations: fewer calls, more instruction selection and failure paths. L2 cache stack top(s) in registers across basic blocks: potentially less stack traffic, difficult joins/spills/partial failures/reentry. | Prototype L0 and a small L1 independently; defer L2 until measured bottlenecks justify it. Hypothesis: L0 may help or regress; L1 may reduce dispatch/helper cost; L2 may help arithmetic but not host-heavy code. No multiplier is established. 利用者の判断が必要。 |
| D3 CPU rollout | x86_64 first: matches Windows workload and Linux comparison; postpones macOS arm64. aarch64 first: serves macOS/Linux arm64 but does not resolve Windows workload first. Both immediately: broader coverage, doubles early backend work. | First x86_64 Windows, then Linux x86_64 ABI, then aarch64 Linux/macOS separately. Unsupported CPUs/OSes, including Cortex-M0+, use VM. CPU feature baseline follows target, not development machine. 利用者の判断が必要。 |
| D4 Safety | Preserve all checks and exact error state: higher compatibility, more emitted code. Optional unchecked mode: possible speed/code-size gain (hypothesis), changes failure behavior and can compromise memory safety. Proven redundant-check elimination: preserves behavior only with partial-state proof. | Keep checked semantics; do not add an unchecked setting in the first prototype. Whether to offer one later, its scope/default/name, requires user judgment. 利用者の判断が必要。 |
| D5 Debug/stop | Route counted/debug-observable execution to VM: simplest faithful implementation, those workloads gain no native speed. Instrument every native Op: native trace/step coverage, larger implementation and overhead. Coarse polls: lower overhead but changed observation granularity. | VM for counted execution and workers initially; ordinary debug=true native errors still map to Op. Match existing observable stop boundaries; any relaxed poll contract needs separate approval. 利用者の判断が必要。 |
| D6 Canonical form | Keep Op plus disposable native cache: portable SEE/images/fallback, extra memory. Replace Op: less duplication, redesigns SEE/images/debug and fallback. Persist both: quicker reload (hypothesis), versioning and validation burden. | Keep Op canonical, discard native cache on load. Native PC maps are derived metadata. 利用者の判断が必要。 |
| D7 Invalidation | Whole-cache epoch: simple, recompiles unaffected words. Per-word generations/dependency graph: less churn, more mutation tracking. Direct body patching: fewer indirections, difficult active frames/page permissions. | Start whole-cache invalidation plus stable indirect entry cells; defer dependency optimization and active code patching. 利用者の判断が必要。 |
| D8 Generator | Own small encoder: no new dependency, responsibility for ISA/ABI/relocations. External assembler/JIT library: reusable encoding/optimization, dependency/build/FFI/platform cost. | Own restricted encoder for a disposable prototype; production choice remains open. External library licenses, versions, transitive terms and source/binary sizes are unverified; no particular library is approved. Hypothesis for own two-backend checked implementation: 8–20k lines including platform glue/maps/tests; restricted one-platform experiment 1–3k. These are planning ranges, not a schedule or measured footprint. 利用者の判断が必要。 |
| D9 Adoption gate | Correctness-only accepts architecture feasibility but cannot establish value. Fixed speed thresholds are reviewable but may reject useful mixed results. Workload-first gate reflects emulator goal but takes longer. | Separate correctness gate and performance adoption gate; use proposed criteria in section 6 and obtain approval before measuring. 利用者の判断が必要。 |

## 4. Proposed runtime contract (D4–D7)

Use a generated-code ABI with a State pointer, explicit continuation and a tagged result (return, resume-VM, runtime-error, stop). This is an internal proposal, not Zig's unspecified error-union machine ABI. Typed Zig wrappers around semantic helpers should expose a deliberately defined callable ABI; Windows and SysV register/stack rules need separate verification. Do not make one recursive host call per Forth colon invocation: preserve bounded explicit VM call frames and use a trampoline/dispatcher for mixed VM/native transitions. Native CALL instructions to nonrecursive primitive wrappers still satisfy the L0 experiment.

Associate each body with dictionary epoch, word identity/generation, Op start/end, target/ABI/features and compiler version. Map native instruction intervals to source Op PC, continuation PC and materialization recipes. Every failure edge and VM/helper/reentry boundary spills cached stacks/locals and records the correct continuation. Preserve successful and failing helper updates, including the restored caller when CATCH's success zero overflows. Do not derive Forth backtraces from the host unwind stack. Use existing CatchContext/resume/return semantics and distinguish uncatchable control errors.

Initially reject a whole word for native entry if it contains unsupported operations; VM executes it without partly replaying effects. A later block handoff resumes at the first unexecuted Op with explicit Running, stack depths, loop/call/CATCH frames and locals. Once an Op partially executes and fails, report its error; never restart it in VM.

Keep branch target validation and overflow/wrapping/shift semantics of existing helpers; Forth memory addresses remain offsets validated by memoryAddress, never executable host addresses. Native code is not writable through Forth memory. Preserve return-stack and loop-stack checks independently of host stack alignment. Reentrant callbacks must observe fully materialized State, and their changes must not be overwritten by stale register caches.

FORGET/MARKER, code append/rollback/restore, DOES replacement and definition specialization changes advance the epoch or invalidate the affected generation before the next native entry. A cache key cannot be only a word ID or address. Initially resolve DEFER through its live action cell on each call; do not bake action, VALUE contents or mutable local contents into code. This covers DEFER writes through `!` without a store watch. DEFERS keeps its existing captured-action semantics.

Separate logical invalidation from physical reclamation. Active native frames can still reference retired allocations; retain them until no execution uses the generation. After a helper that can mutate definitions, check the epoch and resume VM before executing more stale code. Task snapshots/shared caches and simultaneous execution require ownership/lifetime design before enabling native workers; first prototype uses per-State ownership and no worker entry. Cache allocation/generation failure should leave canonical Ops intact and use VM; failure after entering generated code must not replay the word.

## 5. OS executable memory: locally verified limits

Source base is `zig env` lib_dir + `/std`, locally under `C:/Users/n_fuk/AppData/Local/Microsoft/WinGet/Packages/zig.zig_Microsoft.Winget.Source_8wekyb3d8bbwe/zig-x86_64-windows-0.17.1/lib`. Library declarations are evidence of available bindings, not complete OS contracts or runtime acceptance.

| Platform | Verified in that std tree | Unverified and proposed action |
| --- | --- | --- |
| macOS arm64 | `c.zig:8986–9000` provides the Darwin packed MAP flags with JIT; `c.zig:11102` declares mprotect. | Exact MAP_JIT permission rules, hardened-runtime entitlements/signing, pthread_jit_write_protect_np declaration/contract, per-thread write protection and sys_icache_invalidate/cache synchronization were not established from std. Treat the requested W^X/MAP_JIT/write-protection protocol as a platform design requirement pending verification, not a usable recipe. Keep VM until validated. |
| Windows | The searched std bindings did not establish VirtualAlloc, VirtualProtect or FlushInstructionCache contracts. `heap.zig:548` only comments on VirtualAlloc alignment; it is not API documentation. | Allocation/protection flags, old-protection handling, release, instruction-cache flush, CFG/unwind integration and generated-code entry constraints are unverified. Proposed abstraction: allocate writable, emit, protect executable, synchronize instructions, publish only on success; exact calls/ordering require verification. |
| Linux | `posix.zig:648–692` mmap wrapper translates errors including AccessDenied/PermissionDenied; `os/linux.zig:1577` mmap and `1613–1615` mprotect syscall wrapper; `c.zig:2009–2018` protection flags and `11102` mprotect declaration. | Exact page alignment/protection policies and architecture cache maintenance, especially aarch64, are unverified. Prototype proposes writable allocation followed by executable protection, no persistent RWX; executable-memory denial falls back to VM. |

Require a platform abstraction for allocate/write/finalize/publish/retire/free and instruction-cache synchronization. Do not infer cache synchronization from mprotect or coherent x86 data caches. Do not publish executable entry addresses before finalization; do not modify pages executing on another thread. Saved executable pages and relocations are excluded from the initial image format. Enabling a platform waits for its own evidence, not another OS's successful test. These policy choices are part of D3/D4/D6/D7 and require user judgment.

## 6. Staged proposal and experiment

1. **Contract stage:** approve D1–D11, enumerate mutation hooks, pin a stable source snapshot without disturbing concurrent work, specify internal ABI/maps and prepare differential fixtures. No production change is authorized by this document.
2. **Small prototype:** x86_64 Windows, completed colon words, literal/DUP/DROP/SWAP/+/-/*, static branches/branch_zero/EXIT; initially primitive wrappers (L0), then compare direct inline kernels (L1). Add static colon entry/return and ordinary DO/LOOP with explicit VM frames as separate increments. Unsupported words, dynamic execution, CATCH/DOES/locals/workers and counted execution remain in VM, with mixed-call boundary tests. The prototype is not full feature acceptance.
3. **Semantic completion:** memory primitives, typed locals/address-taking, dynamic xt/DEFER/synonym, all loop variants, CATCH/THROW/DOES and mutation/reentry. Extend differential coverage before broadening native eligibility; add bounded cache/reclamation and failure injection.
4. **Portability:** Linux x86_64 ABI, then aarch64 Linux and macOS with verified memory/cache protocols. Keep VM on denied/unavailable JIT and freestanding targets. Test both product profiles and debug settings.
5. **Evaluation:** only after separate authorization to measure, compare arithmetic, calls and loops kernels and emulator-like/real Forth emulator workloads. Distinguish compilation, first run, steady state, cache bytes/maps, executable size and total memory. MSX2+ practicality remains an end-to-end question.

Proposed differential harness: extend the pattern in `src/tests/fast_loop_support.zig:6–78` (Pair) to native versus native-disabled with two independently initialized States. Compare native-off/fast-loop-off as semantic reference, native-off/fast-loop-on as current optimized comparison and native-on; a proposed `--no-native-code` control is not implemented today. Assert native entries and handoffs so passing by VM-only fallback cannot masquerade as native coverage. Compare error identity, partial/unused data-stack writes, return/float/loop stacks, memory and locals, dictionary/Ops, output, failed_pc, complete backtrace/count/suppression and all restored CATCH state. Virtualized host input/output avoids comparing nondeterministic clocks or real side effects twice. Force cache allocation/protection failure, branch errors, stack/call/local capacity edges, stop, reentry, dictionary-ID reuse and mutation while active.

Proposed correctness pass: zero unexplained mismatches; every supported operation proven entered; no stale code after mutation; unsupported/denied platforms run through VM; expected errors recover so `40 2 +` succeeds afterward. Include CATCH success-zero overflow, nested exceptions, BYE, positive/negative/wrapping loops, invalid xt and source mapping. Any mismatch or stale entry fails; a correctness pass does not demonstrate speed.

Proposed performance adoption gate (requires user judgment): after a calibrated interleaved native-on/off experiment, at least 20% lower steady-state CPU time in arithmetic and at least one of calls/loops, no greater than 5% regression in each other selected kernel and emulator workload; report distributions and calibration noise, not only best samples. Provisional cache ceiling 16 MiB per State with VM fallback at budget exhaustion. If calibration cannot resolve a threshold, classify as inconclusive, not pass. First-call latency is reported separately; the user must set a latency budget for intended interactive/image workloads. Thresholds and memory ceiling are proposed values, not existing requirements. Do not cancel the approach solely because L0 fails; L1 can be assessed separately, but production adoption waits for workload evidence. No timing was performed for this draft.

## 7. Relationship to E2 and other tasks

`docs/VM_FAST_LOOP_DESIGN.md:24` explicitly leaves canonical Ops in E2 and reserves a parallel execution array for 1492. `docs/HANDOFF.md:20–26` describes 1492 as variable/VALUE direct addressing (held), refers to 1493 overlap with cell locals, and describes 1495 D option 4 as threaded dispatch. `docs/VM_DISPATCH_INVESTIGATION_1510.md:7,56–71` discusses dispatch before accumulating per-operation changes. The following titles, statuses and dependencies come from the Claude-retrieved tque list supplied by the user. Titles retain the supplied Japanese wording. Every task is incomplete (`[ ]`), independently of its progress percentage. Dependencies reproduce `blocked by`; — means no dependency was listed. This supplied list is distinct from the historical holds and associations in the local documents above; tque was not queried again for this addition.

| Task | Supplied title | Status | Progress | Blocked by |
| --- | --- | --- | --- | --- |
| 1512 | E2: 高速ループを全命令に対応させる（実行用のコードの分離・書き戻し・差分テスト） | Incomplete `[ ]` | 66% | — |
| 1492 | A: 変数と VALUE をアドレスを直接積む命令にし、@ と ! を1命令にまとめる | Incomplete `[ ]` | 0% | #1512 |
| 1493 | B: セル1つの局所変数を位置ごとの専用の命令にする | Incomplete `[ ]` | 0% | #1492 |
| 1494 | C: 定数どうしの計算をコンパイル時に済ませる | Incomplete `[ ]` | 0% | #1493 |
| 1503 | よく使われる命令の並びを、実際の出現回数から選んでまとめる | Incomplete `[ ]` | 0% | #1492 |
| 1505 | 新しい仕組みの仕様の案を作り、試作して測り、承認を得る | Incomplete `[ ]` | 0% | #1492 |
| 1513 | E3: ループの命令を種類で分け、指標を近くに置く | Incomplete `[ ]` | 0% | #1494, #1503 |
| 1495 | D: 1命令ごとの共通の費用を測って減らす | Incomplete `[ ]` | 0% | #1513 |
| 1561 | CPU エミュレーターの動的再コンパイルの共通の仕組みを設計する（AVR・Z80・6502・6809 など） | Incomplete `[ ]` | 0% | — |

`docs/VM_PERFORMANCE_PLAN.md:104–140,172–181` covers local Running, state boundaries and exception invariants. Existing gforth-linked reference material was not followed. `.work/vm-speed/e2/S7-notes.md`, `S8-notes.md` and `S9-notes.md` record generated-code investigations and differential tests; S9 also records handoffs for empty DO, short EXECUTE and CATCH, unresolved mixed-workload effects and platform/test limitations. These are prior records, not measurements or validation rerun here. E2 tuning results do not quantify native compilation benefits or prove all tuning exhausted.

| Decision D10 (利用者の判断が必要) | Advantage | Disadvantage / recommendation |
| --- | --- | --- |
| Continue E2 and 1492–1495/1503/1513 independently | Improves VM fallback and unsupported targets | Duplicated optimization and unstable shared semantics; coordinate scopes with related tasks, including 1505, using the supplied dependencies above. |
| Merge shared work into native program | Reuse semantic helpers, differential fixtures, mutation generations and mapping contracts | Coupled schedule; do not import an execution array or optimizer without evidence. **Recommended:** retain E2 as fallback/reference; coordinate shared correctness work, defer overlapping optimizations until prototype evidence. |
| Stop/suspend overlapping tuning | Concentrates effort on native feasibility | Loses improvements for fallback/MCU and native-ineligible workloads. Requires explicit task-by-task user decision; this draft changes no task. |

## 8. Relationship to tque 1561

Task 1561, “Design a common dynamic recompilation mechanism for CPU emulators (AVR, Z80, 6502, 6809, etc.),” concerns emulators written as Forth scripts that translate guest CPU code blocks into Forth words at runtime. It separates CPU-specific parts from common machinery. By user decision, CPU cores stay outside Sigma itself.

Hypothesis: if this native compiler can also compile words created at runtime through `:NONAME`, `EVALUATE` and similar mechanisms, the effects of translating guest blocks into Forth words and compiling those words into host machine code could combine. Neither eligibility nor a speed benefit has been verified.

D1 generation timing, D7 invalidation and lifetime, and D9's provisional cache ceiling therefore need to consider words created and discarded in large numbers at runtime. The following concrete requirement candidates are hypotheses, not established requirements of 1561.

| Decision D11 (requires user judgment) | Hypothetical requirement and related decisions |
| --- | --- |
| Eligibility and generation timing for runtime-created words | Hypothesis: words produced through `:NONAME`, `EVALUATE`, etc. may need native eligibility and a compilation policy that accounts for short lifetimes, generation cost and reuse. Decide alongside D1. |
| Invalidation, lifetime and reclamation | Hypothesis: frequent block replacement/disposal may require limiting recompilation of unrelated words while retaining and safely reclaiming active retired bodies. Assess D7's whole-cache invalidation proposal and decide which changes 1561 would notify. |
| Cache budget and behavior at the ceiling | Hypothesis: a budget covering short-lived native bodies, maps and allocations awaiting reclamation, plus eviction/VM fallback policy, may be needed. Assess D7/D9's provisional 16 MiB per-State ceiling and decide on an evaluation workload with repeated word creation/disposal. |

## 9. Approval and unresolved evidence

User judgment is required for D1 generation timing/AOT, D2 optimization level, D3 platform order/fallback, D4 checks/unchecked mode, D5 debug/stop/worker eligibility, D6 canonical/persisted representation, D7 invalidation/lifetime/budget, D8 generator/dependency, D9 acceptance thresholds/latency D10 task coordination and D11 support for words created and discarded in large numbers at runtime.

Unverified: full ISA/ABI contracts and code-generation correctness; OS JIT/signing/cache details above; external generator licenses/size; actual speed, first-call cost and memory footprint; real emulator throughput and MSX2+ feasibility; task state after the supplied list; concrete 1561 requirements and native eligibility of runtime-created words; multicore/task code-cache ownership; behavior on real release OS/CPU combinations. Implementation, tests and timing remain unperformed.
