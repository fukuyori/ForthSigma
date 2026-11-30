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
