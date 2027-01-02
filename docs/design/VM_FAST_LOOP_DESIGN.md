# Fast loop design (E2-1 / tque 1514)

English · [日本語](VM_FAST_LOOP_DESIGN.ja.md) · [Index](README.md)

2026-11-29. This document proposes a design. It makes no claim that implementation, tests or speed measurements are complete. The user approved E1 and the move to E2. Numerical values and choices at the end are recommendations awaiting approval as product specifications.

## 1. Goals and invariants

Execute canonical `self.code` directly using canonical PCs, keeping pc, data stack depth and loop depth in locals. Start with E1 variant A, which dispatches from the end of each instruction in a labeled switch. Cover all instructions by executing frequent ones directly and handing the rest to existing implementations. Retain existing built-in words.

`docs/measurements/VM_DISPATCH_INVESTIGATION_1510.md:5–58` records speed changes after minor changes to central dispatch in `runOperationsLoop`. Branch prediction is a **hypothesis** without performance-counter confirmation. See `.work/vm-speed/e1/E1-notes.md:19–33,65–74` for E1 entry restrictions and local copying, and `.work/vm-speed/e1/tree/src/core/fast_loop.zig:20–50` for the copying implementation.

The request supplied E1 results of 2.11–2.38× for loops, 1.98–2.06× for arithmetic, 1.36–1.43× for variables, 2.05–2.11× for constant-literal and 0.90× for float outside the target set. Variant B was slower than A. This design uses those measurements as supplied. Do not extrapolate them to production builds with debug=true or to all applications.

- Use the existing counted loop for `--max-steps`, `--profile`, WATCH, stepping and tracing. Use the existing worker loop for workers. Retain instruction charging and PC counting from `src/forth.zig:2060–2069`.
- SEE, WATCH, lint, task permission checks and saved images operate on canonical code and existing OpKind values. Add no fast tags to OpKind. Keep worker instruction checks at `src/forth.zig:2061–2064`. Compatibility with old images is optional, but preserve save and load semantics.
- Exclude machine code generation, emulator-specific branches, removal of semantically required checks such as stack and address checks, TOS caching and instruction fusion.
- **Use the fast path even with the product default debug=true** (`build.zig:20`). Zig optimization settings and debug feature availability are independent.

We consulted the authorized background document `D:\home\source\forth\gforth\docs\GFORTH-PERFORMANCE.ja.md:750–797` (8.4 items 1–3) only for separation from canonical code, local state and tail dispatch. We consulted no gforth source. The implementation rests solely on this repository and E1.

## 2. Direct execution of canonical code (option D)

### 2.1 Selected structure

**E2 creates no execution array. Task 1492 introduces a parallel array mapped one-to-one to canonical code at identical indices.** E2 fetches `self.code[pc]` like the existing loop. It needs no PC translation table, branch retargeting, sentinel, range cache, generation tracking or capacity budget. Variables, constants and VALUE consult current word metadata and memory at runtime. Omit E1 literal conversion. Design and test update rules for the 1492 parallel array separately, without making them a prerequisite for E2.

**We found no unavoidable obstacle to option D. Checking for a final exit alone cannot justify skipping end checks for every range.** Hand naturally terminating ranges and branches to end_pc to the existing path. These findings come from static inspection. They still need validation in a running fast loop.

### 2.2 Termination and branch findings

| Subject | Evidence in code | Handling in option D |
| --- | --- | --- |
| Ordinary `;` and :NONAME | `src/core/definers.zig:133–149` appends exit before finalizing code_end. Anonymization at `src/forth.zig:1082–1085,1102–1105` only changes the name | Consider completed ranges after checking for a final exit |
| DOES> body | `src/forth.zig:2319–2335` saves the PC following the instruction and current end_pc, then returns immediately. The containing definition supplies the end position. No separate DOES> exit is added, including on reassignment | Apply the same nonempty range and final exit conditions. Preserve the existing return behavior of does |
| `[: ;]` | `src/core/quotations.zig:64–75,85–104` calls endDefinition. The enclosing branch skips past the quotation body's exit and may then place an xt | Distinguish quotation and enclosing end_pc values. The outer branch may legitimately skip the quotation's exit |
| Explicit EXIT, ?EXIT and execute_exit | `src/core/words_compiling.zig:102–113` and `src/core/words_compilation_tokens.zig:31–35` also emit exit within a body. ?EXIT branches just past it | The first exit does not define end_pc. Returns can precede the ordinary `;` exit |
| THEN and loop endings | `src/core/control_flow.zig:71–78,126–137` patches to the current code_count. A later `;` emits exit, making the final branch target end_pc−1 in ordinary completed definitions | Avoid assuming this for code under compilation or restored code |
| Inlined bodies | `src/core/inline_calls.zig:26–44,47–60` copies all but the final exit. The guard at `src/forth.zig:2072–2080` advances without creating a frame | Keep the copy within the caller's range. It flows into the remainder of the caller and its final exit, so avoid relying on a separate end_pc check for the expansion |
| Images | `src/core/image_format.zig:314–315,342–352` permits empty ranges and branches to global code_count without requiring final exit. `src/core/image_restore.zig:57,95–96` restores, specializes and reconstructs expansions | Successful loading alone does not qualify code. Use the existing path for empty ranges or missing exit. Handle branches to end_pc separately even with a final exit |
| Actual natural termination | `src/tests/catch_test.zig:250–287` replaces a final exit with a literal and checks natural termination at the u16 limit and return to the caller. Existing handling is at `src/forth.zig:2047–2058` | Retain this path. Reject fast entry and hand off to existing natural termination handling |
| Code under evaluation or incomplete | The DOES> body and colon callers at `src/forth.zig:1635,1680` pass execution ranges to `executeOperationsMode`. There is no dedicated temporary execution array at this entry. Compilation emits and patches at `src/forth.zig:1484–1579` | Check the current range during evaluation and reentry without assuming completion. Hand incomplete or uncertain ranges to the existing path without raising a new execution error |

Image validation permits code to jump over a final exit directly to end_pc. Natural termination cannot universally be treated as exit. Distinguish the compiler's final exit guarantee for ordinary output from guarantees for all accepted code.

### 2.3 Conditions for omitting per-instruction end_pc checks

At initial entry, actual call targets, returns via EXIT/DOES>, after resumeCatch and on return from host or slow paths, check that the PC is in range, the range is nonempty, its end is at most the current code_count and `code[end_pc - 1].kind == .exit`. Otherwise pass the same Running to the existing loop. Do likewise on return if pc is at least end_pc. Keep the saved Running end_pc even if the latest dictionary value differs. Set eligibility metadata such as the start position at entry and return. Never use it for PC translation.

For ordinary sequential instructions followed by a final exit, execution handles exit before the next PC reaches end_pc. **For branches, perform existing checks, pops and loop updates to determine the actual next PC, then hand off to the existing loop if that PC is outside the current range.** Include branch/branch_zero, DO and LOOP families and loop_stack.exit_pc for LEAVE. Use the existing target separation for DO's done_flag and preserve the canonical operand. Out-of-range includes end_pc itself. Route unsupported control instructions to the boundary. This moves end checks from every instruction to branches, frame transitions and external boundaries. No entry-time scan of all instructions or eligibility cache is needed.

On fallback, pass the PC after executing the branch to avoid consuming conditions or updating loops twice. For PC at or beyond end_pc, the existing loop calls returnToCaller without fetching an instruction. Use existing failure PC rules there too.

### 2.4 Changes to canonical code during execution

The existing loop fetches Op by value from canonical code each time at `src/forth.zig:2060`. FORGET truncates code_count while retaining current Running/end_pc and residual array contents (`1213–1227`). MARKER performs forgetFrom and restoration (`1656–1662`). DOES> rewrites word ranges (`2319–2325`). The fast path must fetch the next instruction from canonical code without retaining dictionary metadata or instruction pointers across external boundaries.

Recheck eligibility after FORGET/MARKER, compilation and patching, image restoration or host reentry. The initial version may conservatively hand all remaining execution to the existing loop after any boundary that might change canonical code or the dictionary. Leave PC/end_pc in deleted frames unchanged and introduce no new error for exceeding code_count. If remaining instructions are reused or overwritten, read what the existing loop would read at that time. Reading the same array alone cannot justify omitting end checks. Combine it with boundary checks or fallback.

Audit direct instructions and their helpers as in section 7 to ensure they neither change canonical code nor call the host. Keep uncertain instructions at the boundary. This eliminates stale execution array references during reentry. Reloading local stack depths and handling replacement of Running remain necessary.

## 3. Instructions executed directly in the fast loop

The following **limits the candidates for direct execution by the end of E2**. Names are OpKind values in `src/core/defs.zig:1383–1472`. Add them in the stages below and preserve all other semantics through the slow path.

| Category | Actual OpKind names | Rationale |
| --- | --- | --- |
| E1 core | literal, add, mul, bit_and, index, do_loop, loop, fetch, store, add_store, exit | E1 scope and supplied measurements. Initially delegate modes other than ordinary LOOP to helpers |
| Calls and control | call, call_colon, execute, branch, branch_zero, execution_token | E1 data words plus colon calls. EXECUTE maintains control consistency. Delegate infrequent dynamic targets to helpers |
| Cell stack and arithmetic | dup, drop, swap, over, rot, nip, tuck, two_dup, two_drop, sub, equal, not_equal, less, greater, zero_equal, zero_less, bit_or, bit_xor, bit_complement, negate, one_plus, one_minus, cells, cell_plus, two_star, two_slash, lshift, rshift | Existing arithmetic and stack kernels and examples. Evaluate these cell operations in stages without assuming every tag is frequent |
| Loop extensions | q_do_loop, plus_loop, leave, index_2 | Existing LOOP and +LOOP tests and kernel coverage. Control consistency matters alongside frequency |
| Locals | local_frame, local_fetch, local_store, local_address | Examples use cell local_fetch/store. Initially execute only cells directly and delegate other types to the existing implementation |

Even for direct tags, checks, special modes and dynamic targets may use the slow path. Treat call_builtin, builtin, local_execute and does as state transfer boundaries from the start. Direct handling is optional for to_r/from_r/r_fetch, floating point, special DO variants and similar cases.

Frequency evidence comes from the saved Profile in `docs/measurements/2026-11-16-workload-operation-profile.json:1–14,24–65`. Summing per-PC counts by kind for the first pinball-logic record gives the following counts across 21,332,706 instructions.

| Instruction | Count | Instruction | Count |
| --- | ---: | --- | ---: |
| fetch | 2,984,372 | call | 2,602,070 |
| local_fetch | 2,281,221 | add | 2,008,661 |
| cells | 1,895,340 | literal | 1,869,179 |
| bit_and | 1,084,268 | local_store | 967,251 |
| greater | 743,814 | less | 688,900 |
| mul | 619,982 | branch_zero | 571,624 |
| call_colon | 518,051 | exit | 516,019 |
| local_frame | 480,054 | index | 424,433 |
| loop | 403,365 | call_builtin | 285,944 |

These historical counts describe limited inputs. They do not measure current time distribution across applications. `docs/measurements/VM_LOCAL_CALL_INVESTIGATION.md:36–43` distinguishes cell locals in 9 cases, 279,724 colon-frame and 24,508 inline-marker operations in klondike-logic and 9,464,534 VALUE operations in pinball-bake. Keep counted timing separate from fast-path timing. Check frequencies on the same inputs before adding candidates whose tags have no counts.

## 4. Slow path and state ownership

### 4.1 What to synchronize and what remains in State

pc belongs to Running (`src/forth.zig:1712–1721`). Writing back to State does not require introducing a nonexistent self.pc field. Commit the current frame to a boundary Running and save it in frames when necessary.

| State | Owner between fast instructions | Boundary and error rules with existing locations |
| --- | --- | --- |
| pc/end_pc | Local canonical PC | Commit the post-fetch canonical PC and end_pc to Running. `src/forth.zig:1996–2017,2066` |
| defining_word/locals_frame | Local current frame | Pass in Running. Reload both after helper changes. `1712–1717,2350–2377` |
| data_depth/loop_depth | Locals | Save to State before calls, on normal exit and on every error. Reload from State on return. Existing fields `222,263` and operations `2252–2296,2575–2585` |
| Stack contents, loop_stack, memory | State storage | Share values directly without copying State. Reacquire slices and capacities after reentry to avoid stale references |
| frames/frame_depth/call_depth | Always State | No local cache. Preserve the order of frame saves and depth changes. Never restore pre-call values after return. `2156–2162,2185–2191` |
| locals_top | Always State | Preserve existing allocation, return and CATCH restoration rules. `1836–1858,2350–2356` |
| return_depth/float_depth/control_depth etc. | Always State | Omit caching initially. Ensure up-to-date values when CatchContext reads them. `src/core/words_system.zig:95–118` |
| catch_depth/catches/suppression state | Always State | Leave CATCH creation, release and error recovery to the existing driver. `src/forth.zig:1732–1858,1961–1988` |
| outer_pc | State | With debug=true set the next canonical PC just before external or dynamic calls. Retain existing assignment sites `2103,2127,2142,2172,2196,2222,2368` |
| failed_pc | State | On error record the current frame's canonical PC after helper changes. No per-instruction save needed. `2016–2018` |
| halted/output_error/dictionary | Always State | Never overwrite with stale local values. After return check halt, counting mode and section 2 eligibility. `2029–2041,2389–2393` |

### 4.2 Handoff procedure

1. Fetch the instruction and determine the next canonical PC. Commit data and loop depths and the boundary Running. Avoid preemptive pops.
2. For potentially reentrant calls set outer_pc at the existing point. Keep only the necessary current instruction by value. After return fetch the next instruction anew from canonical code.
3. Pass builtin/call_builtin to `builtinInLoop` and ordinary words to `wordInLoop`. Preserve CATCH handling instead of simply calling executeBuiltin (`src/forth.zig:1794–1832`). Send ordinary primitives to their existing owner modules and special Ops to the corresponding single-instruction logic from the existing switch.
4. Reload Running and data_depth/loop_depth **on both success and error** before propagating errors. Follow the existing order of boundary_running and defer (e.g. `src/forth.zig:2105–2112`). Reclaim ownership by reloading so outer defer cannot resave stale depths.
5. On successful return check halted, counting features and eligibility per section 2. Use Running as modified by CATCH. If ineligible, hand off at the current position to the existing loop.

The existing runOperationsLoop cannot execute just one instruction. It continues through definitions and callees (`src/forth.zig:2003–2384`). E2 must extract a single-instruction helper for special Ops or reproduce equivalent control at the boundary. We recommend extraction, fetching from canonical code with Running as input and output. Differentially test helper extraction against the existing loop. At compile time classify every OpKind tag for direct execution or boundary handling. Never ignore unknown tags.

Retain readCell/writeCell and address checks. Preserve address_registry.written in writeCell (`src/forth.zig:2614–2653`). Maintain pop/push order, partial consumption before failure and check order. As `docs/measurements/VM_STACK_CHECK_INVESTIGATION.md:7–17` notes, avoid changing NIP and 2DUP semantics through a single upfront check.

## 5. Calls and returns

- **Ordinary colon calls and recursion.** In the fast loop preserve the order of wordId validation, call_depth capacity check, depth increment, saving caller Running in frames and setting up the callee (`src/forth.zig:2082–2084,2156–2162`). Avoid a recursive host function call each time. Keep depth checks on every recursive call. For callees failing section 2 conditions, hand the same Running and frames to the existing loop.
- **Inlined call_colon.** Check `inline_calls.isInline` first. Validate the original word number before checking depth. The guard advances to the copied body without increasing frames (`src/forth.zig:2072–2079`). See `src/core/inline_calls.zig:6–24` for packing and `27–64` for expansion conditions and copying. Keep the guard and avoid expanding the body again.
- **Locals.** Retain local_frame zero initialization, capacity checks and locals_top updates. Interpret the base, operand type and offset of local_fetch/store/address as before (`src/forth.zig:2350–2377`). Synchronize and call fetchLocal/storeLocal for non-cell types. Treat local_execute as a potentially reentrant boundary.
- **DEFER.** Preserve the existing in-loop call for direct colon targets. For uninitialized, non-colon, chained and CATCH targets use existing wordInLoop handling and depth calculation (`src/forth.zig:2099–2117,1804–1832`). Never cache the action value.
- **EXECUTE.** Preserve pop → wordId → synonymTarget order. Use the same fast frame operations for colon targets and the boundary for other kinds (`src/forth.zig:2168–2192`). On invalid xt failure leave the consumed cell off the stack.
- **CATCH/THROW.** If enterCatch replaces Running, resume the fast path there. Save depths and return errors to the common driver. Preserve contexts outside entry_catches. Never catch Quit/StepLimit/TaskCancelled. Recover using resumeCatch and CatchContext.handleError (`src/forth.zig:1732–1791,1836–1843,1973–1988`). Keep deep CATCH off the host recursion stack.
- **DOES>.** When executing created/variable words, push the data address before entering the DOES> body as before (`src/forth.zig:1626–1635`). Initially use wordInLoop. The DOES> instruction itself records the canonical range in the word and follows EXIT return handling (`2319–2335`).
- **EXIT and natural termination.** Restore locals, pop frames and decrement call_depth in the same order as shared returnToCaller. Match the push of 0 on normal CATCH completion, including capacity errors (`src/forth.zig:1848–1859,2338–2347`). Leave top-level locals cleanup to defer in executeOperationsMode.
- **Callees containing unsupported instructions.** Keep the definition eligible. Synchronize and hand just the instruction to the existing implementation. Early stages may hand off the entire remainder at an unsupported control boundary without repeating any completed instructions.

## 6. Errors, debug=true and backtraces

On fast loop error exit, commit local depths, account for Running changes made at the boundary and then set failed_pc. Only then let the common driver recover CATCH or executeOperationsMode errdefer call recordBacktrace. Preserve this order per `src/forth.zig:1933–1950,1973–1988,2016–2018`.

Normally failed_pc is the canonical PC following the failing instruction. recordBacktrace records the position using saturating subtraction of 1 and reads frames likewise (`src/forth.zig:1877–1894`). No PC translation is required. Delegate natural termination to the existing loop without fabricating the PC after an unfetched EXIT. If pushing the CATCH success value 0 fails, use the caller PC that returnToCaller popped.

Even with debug=true, fast instructions need no per-instruction update of outer_pc or failed_pc. Keep outer_pc immediately before external calls and failed_pc at error exit. Retain existing entry handling of the end_pc=0 pseudo-frame for ~~BT, loop_frames and entry_call_depth (`src/forth.zig:1941–1950`). Use the same frames format. Share handling of CATCH-NOBT, throw_nobt, backtrace_suppression and backtrace_level (`1737–1740,1854–1858,1883–1894,1962–1965`).

Test debug=true and false separately. For false, require only available diagnostics. For true, match failed_pc, each backtrace PC, ordering, suppression and ~~BT output. Test both inlining and plain_calls.

## 7. Conditions for limiting halted checks to boundaries

Direct instructions and the checking helpers they call must leave halted unchanged, make no host calls and face no concurrent writes to the same State. Audit callees whenever moving an instruction to direct execution. Its name alone cannot establish safety. Keep instructions without evidence on the slow path. Workers remain outside scope. Preserve task cancellation polling.

Current assignments occur in BYE (`src/core/words_system.zig:155–157`) and exception message restoration (`src/core/exception_registry.zig:103–132`). External Writer reentry means an assignment search alone cannot prove the invariant. See `docs/plans/VM_PERFORMANCE_PLAN.md:144–148` for option A0 conditions.

| Boundary | Observation and action | Differential test |
| --- | --- | --- |
| Entry | Check before eligibility and first instruction | With halted=true a side-effecting first instruction never executes |
| BYE, builtin, call_builtin | Check immediately after the slow path before the next instruction or return processing | No memory updates or output after BYE via direct execution, colon, DEFER and EXECUTE |
| Output and host operations | Check on return from every external call, including print_string, string handling, I/O and time | executeWord invokes BYE inside a callback. The outer invocation skips the next instruction. Test normal and error returns |
| Nested VM, DOES>, local_execute | Check after synchronization and reload, before fetching at the return position | Exercise inner BYE and inner CATCH recovery during reentry with live locals, frames and call depth |
| Halt inside CATCH | Run resumeCatch to entry_catches and push 0 at each level. Skip ordinary caller instructions while halted | Compare BYE in nested CATCH with and without an outer CATCH and with insufficient room for 0 |
| Exception message formatter | Keep halted restored by message handling. Avoid overwriting with stale fast-path state | Combine BYE, re-THROW and CATCH-NOBT in the formatter with outer halt states |
| Task built-ins | Check every return to main State. Workers use the existing path | Main continuation after task completion or cancellation, independent parent/child halted flags and permission errors |
| WATCH/TRACE/PROFILE/step | Keep off the fast path. Transfer to counted at the return boundary after activation | Activate in a callback and match existing counting and stop positions from the next instruction |

The existing halted branch includes CATCH unwinding at `src/forth.zig:2029–2041`. Share this logic with the fast path. Failure to push 0 here goes to normal error exit. Restrict checks to entry, slow boundary returns and CATCH recovery only after completing the table above and auditing callees. Stage 1 may keep per-instruction checks.

## 8. Entry and the existing driver

Preserve executeOperationsMode's entry_frames/call_depth/locals_top saves, ~~BT frame and errdefer (`src/forth.zig:1933–1950`). Extend only the final selection in the existing order of worker (line 1954), counted conditions (1955) and non-counted (1956). **Do not require !debug_enabled for fast selection.** A debug=true build remains eligible when counting features are inactive.

Call the fast or existing loop from the shared runOperations CATCH driver (`src/forth.zig:1959–1991`). Pass the same entry_frames/entry_catches on startup, recovery and mode changes. Preserve today's non-inlined call separation (`1951–1956`) by keeping the fast switch outside the large executeOperationsMode body.

For mid-execution fallback we recommend returning an internal continuation result to the common driver, distinct from an error, to resume the existing loop at the current Running. Reentering executeOperationsMode would change entry_catches and pseudo-frames. The PC in Running remains canonical throughout, allowing direct transfer.

If DBG/WATCH or similar features become active during execution, check current conditions at the boundary and select counted. Beyond calling a counted=true function, compare in_counted, traceRunning entry and exit and stepEnter/Leave balancing with existing semantics (`src/forth.zig:1899–1907,1966–1971`). Until this transition is implemented, conservatively hand off to the existing driver after boundaries that could activate such features.

## 9. Differential test design

Create 2 independent State instances from identical settings, canonical code and initial memory. Force one into the existing non-counted loop and the other into the fast loop, bypassing normal entry selection. The test preparation and fixes section of `.work/vm-speed/e1/E1-notes.md` describes unintended acceleration of the reference in E1. Provide explicit non-counted selection because a counted reference changes charging and observations.

Uninitialized areas and pointers make raw State byte comparisons unsuitable. On success or error compare the following logically.

- Depths and live contents of data/return/float stacks, all active loop_stack fields, locals and their positions, frame/call/catch depths and restoration results.
- Initialized VM memory, changes to dictionary and canonical code, output bytes and consumption of output errors. Compare PCs and symbol names in the same canonical coordinates.
- Success or failure, RuntimeError, throw_code, halted and, with debug=true, failed_pc and backtrace. Start from identical failed_pc values when comparing unchanged fields after success.
- For relevant tests explicitly compare writes by existing instructions into unused stack areas before failure. A final depth restored by CATCH can hide differences in partial consumption.

Supply identical event streams for input, clocks, randomness and output callbacks. Reenter at identical times. Include writers returning errors and writers changing counting features after reentry. Use test instrumentation to confirm direct canonical execution and coverage of direct execution, slow handling, entry rejection and mid-execution handoff.

Add dedicated termination cases covering missing final exit, empty ranges, ranges continuing past an intermediate exit, branches over final exit to or beyond end_pc, out-of-range exit_pc in LEAVE, the u16 limit and return after the callee overwrites the caller's final instruction. Combine quotations with enclosing code and inlined bodies with callers. For entry rejection and post-branch handoff compare side effects and failure PC with the existing path.

For every instruction cover valid inputs, depth 0/1/below requirement, capacity 0/1 free/below requirement, integer extremes, invalid addresses, pending output errors and exception precedence. Combine recursion limits, DEFER chains, uninitialized DEFER, IS changes, ID reuse after FORGET, deletion during MARKER, DOES> reassignment, inline guard failures, typed locals, deep CATCH, insufficient space for success 0, BYE and reentry.

Test counted/worker exclusion from fast selection separately. Compare existing --max-steps stop positions, --profile counts by PC and word, WATCH change detection, tracing, stepping, task permissions and cancellation results. After fast execution save with SAVESYS and restore into a fresh State. Check SEE, lint, canonical code and results for equality.

## 10. Implementation stages and criteria

This design does not report execution of the following plan. During implementation, **after every change run zig build test from PowerShell, the existing Arduboy, LOGO and CHIP-8 suites and fast build measurements**. Record logs, executable conditions and pending work. Use debug=true as the main fast measurement and false as supplementary, comparing with off under matched feature options. Separate tests from timing runs.

| Stage | Changes | Specific tests and measurements |
| --- | --- | --- |
| 1 | E1 instructions plus ordinary colon calls and returns. Support debug=true, preserve canonical PCs and hand off mid-execution through the common driver. Use the existing loop for the remainder at unknown boundaries | 4 E1 kernels, short calls, recursion, failed_pc/~~BT and unsupported instructions in callees. Read canonical code directly from the start and check entry rejection and mid-execution handoff |
| 2 | Complete section 2 termination, branch and return handling | Missing exit, empty ranges, end_pc branches, quotations, DOES>, inlined bodies, restored code, FORGET/MARKER and overwrites during reentry. Verify elimination of end checks on sequential instructions and measure branch and boundary costs |
| 3 | Single-instruction slow path, DEFER/EXECUTE/CATCH/THROW/DOES>/local_execute and counting mode transitions. Cover semantics of every OpKind | Deep CATCH, host reentry, insufficient space for 0, halt boundaries and mixed definitions. Also rerun existing boundary regressions |
| 4 | Add direct cell operations, stack instructions, branches, ordinary loop extensions and cell locals in small groups | Differential tests per group and all kernels. Special modes and other types use existing handling. Mix in tags without direct execution |
| 5 | Remove per-instruction halted checks after the audit | Check every section 7 boundary and generated code. Measure this change alone against the preceding stage to isolate the effect |
| 6 | Evaluate adoption per OS and configuration | Windows/Linux/macOS, debug true/false, float disabled, minimal configuration and freestanding compilation. Compare executable size, resident memory, standard kernels and real applications |

Limit direct additions per stage. Compare against a matched production configuration with the existing loop. Report measurement noise and all regressions instead of automatically requiring E1 speedups. Reuse option A adoption criteria and boundary regressions from `docs/measurements/VM_PERFORMANCE_A_EXPERIMENT.md` and boundary candidates from `docs/plans/VM_PERFORMANCE_PLAN.md:150–183`. Earlier passes do not count as E2 results.

## 11. Risks and open questions

Major risks include missing reloads on slow-path failure, overlooking Running replacement by CATCH and missing end condition rechecks after canonical code changes. Audit defer execution order and test depth saving separately from failed_pc recording. Keeping frames/call_depth/locals_top outside locals reduces these risks.

When an outer execution frame survives FORGET/MARKER, relying on entry-time end conditions can change behavior. Resume existing processing at the current canonical position without imposing new lifetime guarantees. At implementation start, audit every site modifying canonical code and every host boundary capable of changing State again.

The cause of float at 0.90× remains open. **Hypotheses include entry check overhead and changes to function layout, code size or register allocation.** First calibrate off/A under identical conditions. Collect fast loop uses by float, entry rejections, boundary handoffs, disassembly and samples. Compare entry separation, branch check costs and retaining non-inlined boundaries separately. Avoid assuming direct float execution is the solution. Resolve unexplained reproducible regressions before making the fast path the product default.

Adding direct instructions may increase executable size and instruction cache pressure (**hypothesis**). Measure sizes with matching strip and CPU settings. If needed inspect a symbol-enabled build for merged indirect branches at instruction tails. Labeled switch syntax alone cannot guarantee replicated branches in machine code. Section 12 proposes an executable growth limit of 1%.

Linux and macOS E2 speed and execution checks were pending at the time (completed later). Successful cross-compilation alone cannot establish hardware success. Branch layout may affect x86_64 and arm64 differently. Calibrate A/A and compare off/A per OS. Identify platforms without test coverage explicitly. Retain A as the selected approach and avoid automatically reviving tail-call variant B, slower in E1.

## 12. Decisions for the user

Only the following items require additional decisions. The request already specifies debug=true support, preservation of counted/worker and unchanged canonical code.

| Decision | Options | Recommendation and rationale |
| --- | --- | --- |
| Direct execution scope | Stage section 3 candidates or reimplement all OpKind values | Treat section 3 as the candidate ceiling. Keep existing handling elsewhere. Use frequencies and differential tests to decide additions |
| Conditions for product default | Adopt for partial gains, after resolving regressions outside scope, or selectively per OS | Evaluate the production default debug=true under the proposal below. The figures are recommendations awaiting approval and demonstration |
| OS acceptance | Windows first, wait for hardware tests on 3 OSs, or enable per OS | Decide per tested OS. Exclude untested Linux and macOS from any all-platform pass |

### Proposed numerical criteria for the product default

Retain the adoption criteria and A/A calibration in `docs/plans/VM_PERFORMANCE_PLAN.md:185–206`. We propose extending individual regression checks from the usual 8 items to 18 kernels. Use CASES from `scripts/benchmark-runtime.py:80–100` (arithmetic, stacks, calls, variables, loops, plus-loop, extended, float, empty-loop, execute, value-fetch, value-to, value-plus-to, locals-read, locals-uninitialized, variable-traffic, constant-literal and emulator-like). Fix targeted and non-targeted classifications, inputs and iteration counts before comparing candidates. Exclude nothing based on the results. Measure dedicated CATCH cases separately. Report individual regressions even when the geometric mean improves.

| Item | Recommended thresholds and method |
| --- | --- |
| Product conditions | Compare off/D in debug=true production builds with identical optimization, CPU, features and strip settings. Supplementary debug=false results cannot offset failures with true |
| A/A calibration | Use 2 independent series alternating the same executable as A1/A2. Each series has 7 trials after excluding warmup. Define δ_i as the larger of the 2 series' values for 100×absolute median difference÷smaller median. Require δ_i ≤ 2% per item before comparing candidates. If exceeded, review the environment and iteration count and recalibrate |
| Minimum improvement | Require at least 10% time reduction and more than 2δ_i for both integer arithmetic (arithmetic) and LOOP (loops) in both independent series. E1's roughly 2× speedup is optional |
| Individual regressions across 18 kernels | Target no more than max(3%, 2δ_i) time increase per item including non-targeted float. With δ_i ≤ 2%, the allowance is 3–4%. Recheck each excess in 2 independent series and reject if both exceed the limit. Apply the same test to targeted kernels. Separate results are required beyond a non-targeted average |
| CATCH | Allow up to 5% extra time for success, deep nesting and dynamic CATCH and 10% for THROW/FAST-THROW. Calibrate each dedicated item and check 2 independent series. Apply the stricter limit for overlaps with the 18 items |
| Executable and memory | Limit executable growth to 1% each in matched standard Windows/Linux builds. Propose the same limit for macOS if adopted. Keep State/CallFrame sizes, existing stack capacities and heap allocations from increasing. Report non-counted loop instruction and byte counts too |
| Real Arduboy game | Use the same ROM, input and cycle count as `.work/vm-speed/measure-arduboy.py`. Verify at least 10% more emulated cycles per second and a gain exceeding 2δ_i in 2 independent series. Match display and audio snapshots. The emulator currently runs at about 0.2% of hardware speed (`docs/development/HANDOFF.md`, 2026-11-29 section), so set no frame time target (60 fps) |
| Real workload regressions | Use the same 2 series and a max(3%, 2δ_i) time increase limit for another Arduboy game and fixed LOGO/CHIP-8 examples. Separate startup and asset generation from steady execution. Avoid relying on fps including frame waits alone |

The 10% real-game criterion is a new proposal awaiting approval and measurement. Decide pass/fail only after fixing the game, measurement interval and host environment. Record CPU time A/A and frame time distributions separately. Evaluate Windows, Linux and macOS individually after testing each OS. Count only demonstrated passes.

**Lemon's decision on 2026-11-29 approved the proposed numerical criteria above as the E2-3 pass/fail criteria.** Claude will proceed with the method (section 2 option D) and stages (section 10) as described here.

**Lemon's decision on 2026-11-29 (option A).** Assess regressions by comparing on and off in the same executable containing the fast loop, disabling it at runtime with `--no-fast-loop`. Apply the individual limits for 18 kernels and CATCH above to this comparison. Record comparisons with builds lacking the fast loop separately, outside pass/fail decisions. Float, which bypasses the fast loop, varied from 1.19× to 0.89× solely across builds (`.work/vm-speed/e2/s1-150m.json`, `s1b-150m.json`). This avoids unstable judgments due to possible build-dependent code layout variation (hypothesis). Assess the 10% arithmetic and loops improvement and Arduboy conditions using on and off in the same executable too. Decide separately whether to retain `--no-fast-loop` in the product or document it for users.

Approval covers the criteria only. E2-3 measurements determine product adoption. At this point we had only inspected code statically and revised the document. Builds, differential tests and speed measurements followed later.


## 13. Stage 7. Lightweight instructions and call boundaries

Leave the existing `runOperationsLoop` switch unchanged. This audit covers only `runHot` and explains why it may omit rechecking `halted`, counted state, code range and stack slices after execution. Entry still excludes counted/worker. Preserve each operation's existing checks and order of partial consumption. On failure use `finish` to synchronize depths and next PC, then delegate `failed_pc` and backtracing to the existing path.

| Op | Reads | Writes | Why synchronization and rechecks can be omitted |
| --- | --- | --- | --- |
| `to_r` | Data top, return capacity | Data/return depths and return element | Synchronize only data_depth. Check return capacity after pop as before. No host call |
| `from_r` | Return depth and top, data capacity | Return/data depths and data element | Synchronize only data_depth. Continue consuming return first |
| `r_fetch` | Return top, data capacity | Data depth and element | Synchronize only data_depth. Frames, code and slice unchanged |
| `cfetch` | Data top, logical memory range and 1 byte | Data depth and element | Synchronize only data_depth. Run existing memoryAddress |
| `cstore` | Data address/value, memory range | Data depth, 1 byte and address registry metadata | Synchronize only data_depth. Registry notification updates metadata only and makes no host calls |
| `f_add` | Top 2 floats | Float depth and element | Call fastPrimitive directly. No synchronization outside floats. Preserve pop order and partial consumption on underflow |
| `f_sub` | Top 2 floats | Float depth and element | Same as above |
| `f_mul` | Top 2 floats | Float depth and element | Same as above |
| `f_div` | Top 2 floats | Float depth and element | Same as above. Retain existing floating-point division behavior |
| `f_dup` | Float top and capacity | Float depth and element | Preserve fpeek/fpush checks. Other state unchanged |
| `f_drop` | Float depth | Float depth | Preserve fpop checks. Other state unchanged |
| `f_swap` | Float depth and top 2 floats | Float elements | Preserve requireFloatDepth. Other state unchanged |
| `f_over` | Float depth, second item from top and capacity | Float depth and element | Preserve fpeek/fpush checks. Other state unchanged |
| `float_literal` | Op bits, float capacity | Float depth and element | Execute bitsFloat and fpush directly. No data_depth synchronization |
| `execution_token` | Op.value, data capacity | Data depth and element | Synchronize only data_depth. An ordinary cell push already requires no extra xt validation |
| `counted_string` | Op.value, data capacity | Data depth and element | Synchronize only data_depth. The original operation has no extra string address validation |
| `string_literal` | Length byte, memory range and data capacity | Data depth and elements | Synchronize only data_depth. Check address, push address and push length in that order |
| `store_value` | wordId/word, typed stack, address/capacity | Typed depths, memory, address registry and string heap metadata | Synchronize only data_depth. Use existing excluded built-in checks. Storing string_value updates heap and registry metadata without changing words/code, Running, stack slice, counted settings or halted. No host calls |
| `add_value` | wordId/word, existing value and typed stack | Typed depths, memory, registry and string heap metadata | Synchronize only data_depth. Use addToValue to preserve type, range and exclusion checks. The same applies to string_value as above. Allow throw_code updates on failure and immediately return to the failure path |

The audit covered `State.fastPrimitive`, `State.fastSlowOperation`, `words_stack`, `words_memory`, `words_float`, `string_values`, `dynamic_strings`, `heap_memory` and `address_registry`. These instructions never write `halted`, countedActive inputs, code/words, Running or the data_stack slice. Written memory is separate from the State code array. Repeat the audit when introducing host calls.

### Calls, VALUE and CATCH

`enterColon` constructs the saved frame from values before writing PC to Running, then passes the callee's Running value directly to eligible. `leaveColon` inlines the existing returnToCaller against local values and validates the returned values before restoring Running. After reading locals_frame, returnToCaller replaces the entire Running with the caller's, so it need not read the full old Running.

For VALUE in `.call`, check wordId and use readCell to validate the range before pushing. FVALUE uses readFloat → fpush and FCONSTANT uses bitsFloat → fpush in existing executeWordMode order. Preserve feature exclusion checks for built-in numbers matching CSV-QUOTE/CSV-SEPARATOR. Dedicated cases handle every lightweight primitive, so the remaining generic path calls fastSlowOperation directly, eliminating primitive redispatch in the old slowOperation.

Both loops use the same enterCatch. CatchContext saves CatchFrame by value including the next_name array, requiring a large copy. The supplied memcpy samples alone cannot attribute a fast-loop-specific delay to this shared cost. Extra fast loop work includes synchronizing data/loop depths and PC at entry, reloading Running, data/loop depths and slices on every return from generic handling, checking halted/counted/eligible and recomputing the range, plus calling leaveColon at callee EXIT.

Only for CATCH/CATCH-NOBT with a direct colon xt and sufficient call capacity, call the existing fastSlowOperation → enterCatch and receive the callee in a local Running. No host calls or dictionary changes occur here. Skip rechecking loop depth, stack slices and halted/counted but retain eligible. Use the existing generic path for deferred, non-colon or invalid xts and insufficient capacity. Share CatchContext, the return push of 0 and THROW handling. Contributions to the measured regression remain uncertain and no speed improvement is established.

### DO/LOOP and Linux

Ordinary DO fallthrough and LOOP completion stay in the same range because entry established a final EXIT. Remove redundant range checks on these fallthroughs while retaining checks on actual jumps. Tests can rewrite canonical code, so preserve backward LOOP jump checks. Retain handoff for special loop frame modes.

Linux empty-loop retains the backward jump check on ordinary LOOP iterations. Windows disassembly cannot establish Linux branch placement or register allocation. Calls are affected by call boundary changes, but the existing direct push path for variables has no generic return handling to remove. Causes of +24%/+6.4%/+8.0% on Linux remain open pending Claude's measurements after the changes.


## 14. Stage 8. Common colon and CATCH paths

Leave the `runOperationsLoop` switch unchanged. Inline `enterColon` and `leaveColon` in the fast loop. Calls preserve the underlying code array, so reuse its slice across callees. Update per-word start/end for validating branch targets. Route out-of-range PCs, definitions without final EXIT and capacity failures to existing error or handoff paths.

Normal returns release locals and restore frame/call depths and Running in `returnToCaller` order while keeping data/loop depths local to dispatch. CATCH returns also remove the continuation, restore backtrace suppression and call depth and push 0 with a capacity check against local data depth. On push failure pass restored Running and unincremented data depth to finish. Normal return leaves halted/counted unchanged.

For direct colon xts, CATCH/CATCH-NOBT calls shared `enterCatch` directly, bypassing `fastSlowOperation`. Retain existing handling for dynamic xts, insufficient capacity and similar cases. Colon words entered through those paths also use the inline normal return above. For direct colon targets with capacity, shared `enterCatch` constructs CatchContext directly in continuation storage. Save the entire next_name array including elements beyond the active length. This removes a copy from local context to continuation in both loops. Other xts and capacity errors use existing context and error handling.

Keep float depth local during binary float operations. Preserve checks for both pops and the push, writing depth back once at the end on success. If the second pop underflows, leave the first element consumed. Inline the existing capacity-checked fpush for float_literal. Use readCell → local pop → writeCell for cell VALUE add_value, and existing addToValue for other types. Preserve excluded built-in, wordId and memory range checks and write notifications.

Preserve DO/LOOP target validation, loop mode checks and fetch/store logical memory validation. Disassembly alone cannot determine whether Linux code placement or register allocation caused the measured regressions. Record Stage 8 generated code, differential tests and validation logs in `.work/vm-speed/e2/S8-notes.md`. Evaluate speed separately.

## 15. Stage 9. Exhaustive dispatch and boundary selection

The final else in runHot handled remaining OpKind values. On Linux x86_64 this left a tag upper-bound comparison, conditional jump and 7-bit mask at each instruction tail. Explicitly enumerating all remaining valid tags made the switch exhaustive and eliminated that overhead. Preserve canonical OpKind, tag numbers and image format. Compile-time exhaustiveness checks catch omissions on adding new tags. Retain separate branch PC validation and stack/memory checks.

Cell store_value validates wordId and built-in exclusion, then performs local pop → writeCell. Typed and string VALUE use existing helpers. execution_token uses the same capacity-checked push as literal, without adding xt validity checks to the push.

Combine checks for depth 0/1 errors in binary float operations. In either case the existing 2 pops leave depth 0 and write no elements. Express that result explicitly and return FloatStackUnderflow. At depth 2 or more use identical a/b ordering and expressions, write the result and save final depth once. Preserve partial consumption and excluded built-in check order.

We considered handing off empty DO/?DO bodies, colon EXECUTE of length 1–2 and all CATCH/CATCH-NOBT entries to the existing loop. We rejected this because `use_fast = false;` in `src/forth.zig` prevents returning to the fast loop for the rest of execution, forfeiting its benefits for later real program code.

Use the same paths as Stage ⑧. Add no special admission test for empty DO/?DO. Short colon EXECUTE uses ordinary fast colon calls and returns. At direct CATCH/CATCH-NOBT entries (builtin/call_builtin), when the xt is colon and call capacity suffices, use the Stage ⑧ test and call enterCatch(false, ...) directly without fastSlowOperation. Hand ineligible cases to hotHandoff and update range on continuation. Other entries, including call/EXECUTE/SYNONYM/DEFER, use existing common handling and continue inside the fast loop. Leave shared enterCatch and CatchContext unchanged. Retain boundary checks for errors, halts and out-of-range PCs.

Primary acceptance requires faster execution on real programs such as Arduboy games. EXECUTE and CATCH microbenchmarks may exceed previous limits. S9 differential tests continue comparing state and errors against the existing loop and check for 0 handoffs where applicable. Preserve BYE halt behavior.

Align runHot/runOperationsLoop entry points to 64-byte boundaries. The latter is a shared placement change leaving the existing loop body unchanged. Record machine code, individual prototype decisions, tests and abbreviated timings in `.work/vm-speed/e2/S9-notes.md`. At this point we had neither attributed contributions to individual CPU mechanisms nor determined formal acceptance. Formal acceptance came later. Attribution is impossible because the machine state at the time cannot be reproduced. Keep abbreviated comparisons separate from formal measurements.

## 16. E2-3 measurement results and adoption

### Method and scope of the record

We compared normal execution (on) with `--no-fast-loop` (off) in the same executable (`-Doptimize=fast -Dcpu=baseline -Dfast-loop=on`). We used medians of 7 runs in each of 2 independent series, pinned to CPU 4 on Windows and CPU 2 on Linux. Tools were `.work/vm-speed/e2/bench/e2bench.py` and `arduboy-bench.py` (outside Git). Windows CPU time has 15.6 ms granularity.

This section records measurements and tests checked by Claude and user decisions from 2026-11-29 through 30. We performed no new tests or timing runs for this addition. See `.work/vm-speed/e2/S7-notes.md`, `S8-notes.md` and `S9-notes.md` for the work history. Distinguish the initial Stage ⑨ version from the adopted revision (`605b735`) that restored the previous handoff policy.

### Adoption criteria and decisions

| Date | User decision |
| --- | --- |
| 2026-11-29 (option A) | As in section 12, assess on and off in the same executable. Keep cross-build comparisons for the record only |
| 2026-11-30 | Prioritize real programs. On must beat off in actual Arduboy games. Allow EXECUTE and CATCH family microbenchmarks to exceed limits and record their values. Other limits are normally +3% and +10% for the THROW family |
| 2026-11-30 | Also allow empty-loop to exceed the limit and record its value |
| 2026-11-30 | Adopt Stage ⑨ (`605b735`). Both Windows and Linux pass the above criteria |

Stages ⑦–⑨ could not directly eliminate fixed EXECUTE and CATCH costs. The first Stage ⑨ version met the limits by handing empty DO, short EXECUTE and CATCH to the existing loop. But `use_fast = false` in `src/forth.zig` prevents returning to the fast loop after handoff until execution ends. We rejected this version because real programs would lose fast execution. Empty DO LOOP rarely dominates real programs and the primary Arduboy workload gained +34–37% on both Windows and Linux, so empty-loop also received an exception.

### Full Stage ⑨ measurements

Microbenchmark on/off values are median CPU time (ms). Time changes reproduce `change` in the logs. Negative values indicate reductions and positive values indicate regressions. δ is `delta` and the old limit is `limit` from the logs. The current decision uses updated criteria. All items with exceptions remain in the tables.

#### Windows, Stage ⑨

Source log `.work/vm-speed/e2/bench/win-s9-run.log`.

Series 1

| Item | on ms | off ms | Time change | δ | Old limit |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 625.0 | 2093.8 | -70.15% | 0.75% | 3.00% |
| stacks | 1312.5 | 2578.1 | -49.09% | 0.00% | 3.00% |
| calls | 2437.5 | 3046.9 | -20.00% | 0.65% | 3.00% |
| variables | 1281.2 | 1375.0 | -6.82% | 0.00% | 3.00% |
| loops | 484.4 | 1375.0 | -64.77% | 3.23% | 6.45% |
| plus-loop | 328.1 | 812.5 | -59.62% | 1.92% | 3.85% |
| extended | 750.0 | 2609.4 | -71.26% | 0.00% | 3.00% |
| float | 750.0 | 1296.9 | -42.17% | 0.00% | 3.00% |
| empty-loop | 187.5 | 187.5 | +0.00% | 8.33% | 16.67% |
| execute | 1437.5 | 1328.1 | +8.24% | 0.00% | 3.00% |
| value-fetch | 546.9 | 1187.5 | -53.95% | 1.33% | 3.00% |
| value-to | 968.8 | 1156.2 | -16.22% | 1.37% | 3.00% |
| value-plus-to | 921.9 | 1281.2 | -28.05% | 0.00% | 3.00% |
| locals-read | 3515.6 | 5078.1 | -30.77% | 0.31% | 3.00% |
| locals-uninitialized | 4343.8 | 6453.1 | -32.69% | 0.36% | 3.00% |
| variable-traffic | 2328.1 | 3140.6 | -25.87% | 0.67% | 3.00% |
| constant-literal | 609.4 | 1343.8 | -54.65% | 0.00% | 3.00% |
| emulator-like | 19343.8 | 24171.9 | -19.97% | 0.40% | 3.00% |
| catch-success | 1328.1 | 1078.1 | +23.19% | 2.41% | 5.00% |
| catch-nested-64 | 968.8 | 781.2 | +24.00% | 0.00% | 5.00% |
| catch-nested-256 | 1375.0 | 1109.4 | +23.94% | 0.00% | 5.00% |
| catch-execute | 2546.9 | 2296.9 | +10.88% | 1.23% | 5.00% |
| catch-defer | 1687.5 | 1421.9 | +18.68% | 1.10% | 5.00% |
| catch-synonym | 968.8 | 843.8 | +14.81% | 1.64% | 5.00% |
| catch-throw | 1218.8 | 1218.8 | +0.00% | 1.28% | 10.00% |
| catch-fast-throw | 1156.2 | 1156.2 | +0.00% | 1.35% | 10.00% |
| catch-nobt-throw | 2890.6 | 2828.1 | +2.21% | 4.52% | 10.00% |

Series 2

| Item | on ms | off ms | Time change | δ | Old limit |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 625.0 | 2015.6 | -68.99% | 2.56% | 5.13% |
| stacks | 1281.2 | 2500.0 | -48.75% | 1.22% | 3.00% |
| calls | 2453.1 | 3078.1 | -20.30% | 0.64% | 3.00% |
| variables | 1312.5 | 1390.6 | -5.62% | 0.00% | 3.00% |
| loops | 500.0 | 1406.2 | -64.44% | 1.12% | 3.00% |
| plus-loop | 328.1 | 812.5 | -59.62% | 1.92% | 3.85% |
| extended | 765.6 | 2640.6 | -71.01% | 0.00% | 3.00% |
| float | 750.0 | 1328.1 | -43.53% | 2.41% | 4.82% |
| empty-loop | 203.1 | 203.1 | +0.00% | 0.00% | 3.00% |
| execute | 1437.5 | 1328.1 | +8.24% | 1.09% | 3.00% |
| value-fetch | 546.9 | 1171.9 | -53.33% | 0.00% | 3.00% |
| value-to | 968.8 | 1156.2 | -16.22% | 1.61% | 3.23% |
| value-plus-to | 921.9 | 1281.2 | -28.05% | 1.22% | 3.00% |
| locals-read | 3500.0 | 5093.8 | -31.29% | 0.31% | 3.00% |
| locals-uninitialized | 4328.1 | 6468.8 | -33.09% | 0.24% | 3.00% |
| variable-traffic | 2343.8 | 3140.6 | -25.37% | 0.50% | 3.00% |
| constant-literal | 625.0 | 1359.4 | -54.02% | 0.00% | 3.00% |
| emulator-like | 19390.6 | 24125.0 | -19.62% | 0.24% | 3.00% |
| catch-success | 1312.5 | 1062.5 | +23.53% | 1.47% | 5.00% |
| catch-nested-64 | 953.1 | 765.6 | +24.49% | 2.04% | 5.00% |
| catch-nested-256 | 1359.4 | 1109.4 | +22.54% | 0.00% | 5.00% |
| catch-execute | 2562.5 | 2265.6 | +13.10% | 1.23% | 5.00% |
| catch-defer | 1671.9 | 1437.5 | +16.30% | 0.00% | 5.00% |
| catch-synonym | 953.1 | 843.8 | +12.96% | 0.00% | 5.00% |
| catch-throw | 1203.1 | 1203.1 | +0.00% | 0.00% | 10.00% |
| catch-fast-throw | 1250.0 | 1156.2 | +8.11% | 8.11% | 10.00% |
| catch-nobt-throw | 2859.4 | 2812.5 | +1.67% | 0.00% | 10.00% |

| Arduboy series | on c/s | off c/s | Speed gain | δ | Final state |
| --- | ---: | ---: | ---: | ---: | --- |
| 1 | 39881 | 29200 | +36.58% | 0.23% | Match |
| 2 | 37797 | 28266 | +33.72% | 0.13% | Match |

#### Linux, Stage ⑨

Source log `.work/vm-speed/e2/bench/linux-s9-run.log`.

Series 1

| Item | on ms | off ms | Time change | δ | Old limit |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 1093.7 | 2181.5 | -49.86% | 0.10% | 3.00% |
| stacks | 2102.4 | 3263.7 | -35.58% | 0.04% | 3.00% |
| calls | 3900.7 | 4193.6 | -6.98% | 0.04% | 3.00% |
| variables | 1988.9 | 2200.5 | -9.62% | 0.38% | 3.00% |
| loops | 961.3 | 1527.5 | -37.07% | 0.10% | 3.00% |
| plus-loop | 581.6 | 959.9 | -39.41% | 0.04% | 3.00% |
| extended | 1417.2 | 2997.6 | -52.72% | 0.07% | 3.00% |
| float | 871.5 | 1515.2 | -42.48% | 0.05% | 3.00% |
| empty-loop | 289.0 | 236.5 | +22.20% | 0.11% | 3.00% |
| execute | 2182.6 | 1641.4 | +32.97% | 0.06% | 3.00% |
| value-fetch | 1090.1 | 1918.1 | -43.17% | 0.16% | 3.00% |
| value-to | 1518.4 | 1727.6 | -12.11% | 0.56% | 3.00% |
| value-plus-to | 1254.1 | 1979.1 | -36.63% | 0.08% | 3.00% |
| locals-read | 5638.8 | 7048.7 | -20.00% | 0.10% | 3.00% |
| locals-uninitialized | 7036.0 | 9057.1 | -22.31% | 0.05% | 3.00% |
| variable-traffic | 3507.7 | 4503.9 | -22.12% | 0.08% | 3.00% |
| constant-literal | 1155.6 | 1512.8 | -23.61% | 0.02% | 3.00% |
| emulator-like | 26803.6 | 34215.6 | -21.66% | 0.02% | 3.00% |
| catch-success | 1756.1 | 1570.2 | +11.84% | 0.68% | 5.00% |
| catch-nested-64 | 1456.1 | 1129.4 | +28.92% | 0.81% | 5.00% |
| catch-nested-256 | 2199.4 | 1643.3 | +33.84% | 0.74% | 5.00% |
| catch-execute | 3662.4 | 3372.9 | +8.58% | 0.13% | 5.00% |
| catch-defer | 2282.9 | 2031.3 | +12.39% | 0.15% | 5.00% |
| catch-synonym | 1354.0 | 1254.3 | +7.95% | 0.28% | 5.00% |
| catch-throw | 1698.4 | 1693.9 | +0.27% | 0.27% | 10.00% |
| catch-fast-throw | 1627.5 | 1631.3 | -0.23% | 0.07% | 10.00% |
| catch-nobt-throw | 4029.6 | 3994.3 | +0.89% | 1.61% | 10.00% |

Series 2

| Item | on ms | off ms | Time change | δ | Old limit |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 1094.2 | 2182.0 | -49.85% | 0.04% | 3.00% |
| stacks | 2102.6 | 3264.6 | -35.59% | 0.04% | 3.00% |
| calls | 3901.3 | 4189.9 | -6.89% | 0.03% | 3.00% |
| variables | 1989.6 | 2211.1 | -10.02% | 0.39% | 3.00% |
| loops | 963.2 | 1529.0 | -37.00% | 0.03% | 3.00% |
| plus-loop | 581.3 | 960.2 | -39.46% | 0.13% | 3.00% |
| extended | 1417.3 | 2999.7 | -52.75% | 0.01% | 3.00% |
| float | 871.5 | 1515.5 | -42.49% | 0.08% | 3.00% |
| empty-loop | 289.1 | 236.4 | +22.27% | 0.07% | 3.00% |
| execute | 2185.3 | 1641.4 | +33.14% | 0.21% | 3.00% |
| value-fetch | 1090.6 | 1917.0 | -43.11% | 0.16% | 3.00% |
| value-to | 1514.6 | 1719.9 | -11.94% | 0.23% | 3.00% |
| value-plus-to | 1254.6 | 1980.0 | -36.64% | 0.19% | 3.00% |
| locals-read | 5640.6 | 7042.7 | -19.91% | 0.22% | 3.00% |
| locals-uninitialized | 7045.4 | 9062.7 | -22.26% | 0.02% | 3.00% |
| variable-traffic | 3506.1 | 4507.2 | -22.21% | 0.08% | 3.00% |
| constant-literal | 1155.3 | 1513.1 | -23.65% | 0.03% | 3.00% |
| emulator-like | 26800.9 | 34231.4 | -21.71% | 0.05% | 3.00% |
| catch-success | 1755.1 | 1642.8 | +6.84% | 4.64% | 5.00% |
| catch-nested-64 | 1468.7 | 1126.0 | +30.44% | 0.35% | 5.00% |
| catch-nested-256 | 2204.1 | 1640.9 | +34.32% | 0.95% | 5.00% |
| catch-execute | 3664.2 | 3399.1 | +7.80% | 0.37% | 5.00% |
| catch-defer | 2268.8 | 2031.9 | +11.66% | 1.11% | 5.00% |
| catch-synonym | 1353.0 | 1253.2 | +7.97% | 0.11% | 5.00% |
| catch-throw | 1696.1 | 1696.8 | -0.04% | 2.92% | 10.00% |
| catch-fast-throw | 1629.3 | 1634.3 | -0.31% | 0.29% | 10.00% |
| catch-nobt-throw | 3994.6 | 3966.2 | +0.72% | 0.96% | 10.00% |

| Arduboy series | on c/s | off c/s | Speed gain | δ | Final state |
| --- | ---: | ---: | ---: | ---: | --- |
| 1 | 25385 | 18705 | +35.71% | 0.04% | Match |
| 2 | 25382 | 18710 | +35.66% | 0.03% | Match |

We measured Arduboy with the 1943 ROM for 160,001 cycles. Final states matched across all series. Gains were +36.58% / +33.72% on Windows and +35.71% / +35.66% on Linux. Absolute speed on Windows was about 40,000 cycles/s, roughly 0.25% of 16 MHz.

Exceptions covered Windows execute (+8.24%) and successful CATCH cases (+10.9–24.5%), and Linux execute (about +33%), empty-loop (about +22.2%) and successful CATCH cases (+6.8–34.3%). The THROW family remained within +10%, ranging from 0 to +8.11% on Windows and −0.3 to +0.9% on Linux. Emulator-like measured −19.97% / −19.62% on Windows and −21.66% / −21.71% on Linux.

### Stages ⑦ and ⑧ for comparison only

Units, signs, δ and old limits follow the Stage ⑨ tables. Linux Stage ⑧ stopped after 12 kernels. No measurements exist for the remaining kernels, CATCH or Arduboy in that run.

#### Windows, Stage ⑦

Source log `.work/vm-speed/e2/bench/win-s7-run.log`.

Series 1

| Item | on ms | off ms | Time change | δ | Old limit |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 937.5 | 1984.4 | -52.76% | 0.00% | 3.00% |
| stacks | 1468.8 | 2546.9 | -42.33% | 0.62% | 3.00% |
| calls | 2812.5 | 3000.0 | -6.25% | 0.52% | 3.00% |
| variables | 1296.9 | 1437.5 | -9.78% | 0.00% | 3.00% |
| loops | 578.1 | 1265.6 | -54.32% | 0.00% | 3.00% |
| plus-loop | 390.6 | 765.6 | -48.98% | 0.00% | 3.00% |
| extended | 984.4 | 2437.5 | -59.62% | 1.59% | 3.17% |
| float | 750.0 | 1328.1 | -43.53% | 2.13% | 4.26% |
| empty-loop | 203.1 | 218.8 | -7.14% | 7.14% | 14.29% |
| execute | 1828.1 | 1265.6 | +44.44% | 6.17% | 12.35% |
| value-fetch | 562.5 | 1218.8 | -53.85% | 0.00% | 3.00% |
| value-to | 1140.6 | 1218.8 | -6.41% | 1.30% | 3.00% |
| value-plus-to | 1281.2 | 1375.0 | -6.82% | 0.00% | 3.00% |
| locals-read | 3968.8 | 5328.1 | -25.51% | 0.29% | 3.00% |
| locals-uninitialized | 4859.4 | 6640.6 | -26.82% | 0.47% | 3.00% |
| variable-traffic | 2390.6 | 3046.9 | -21.54% | 0.51% | 3.00% |
| constant-literal | 703.1 | 1312.5 | -46.43% | 2.22% | 4.44% |
| emulator-like | 20062.5 | 23656.2 | -15.19% | 0.86% | 3.00% |
| catch-success | 2015.6 | 1609.4 | +25.24% | 4.04% | 5.00% |
| catch-nested-64 | 1296.9 | 1015.6 | +27.69% | 1.54% | 5.00% |
| catch-nested-256 | 1859.4 | 1468.8 | +26.60% | 6.72% | 5.00% |
| catch-execute | 3875.0 | 3312.5 | +16.98% | 6.00% | 5.00% |
| catch-defer | 2328.1 | 1937.5 | +20.16% | 1.36% | 5.00% |
| catch-synonym | 1406.2 | 1171.9 | +20.00% | 3.45% | 5.00% |
| catch-throw | 1406.2 | 1390.6 | +1.12% | 2.22% | 10.00% |
| catch-fast-throw | 1312.5 | 1296.9 | +1.20% | 1.20% | 10.00% |
| catch-nobt-throw | 3296.9 | 3171.9 | +3.94% | 3.43% | 10.00% |

Series 2

| Item | on ms | off ms | Time change | δ | Old limit |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 906.2 | 1718.8 | -47.27% | 1.82% | 3.64% |
| stacks | 1406.2 | 2421.9 | -41.94% | 0.00% | 3.00% |
| calls | 2671.9 | 2875.0 | -7.07% | 0.59% | 3.00% |
| variables | 1218.8 | 1375.0 | -11.36% | 0.00% | 3.00% |
| loops | 546.9 | 1218.8 | -55.13% | 1.30% | 3.00% |
| plus-loop | 359.4 | 734.4 | -51.06% | 4.35% | 8.70% |
| extended | 937.5 | 2250.0 | -58.33% | 0.00% | 3.00% |
| float | 703.1 | 1281.2 | -45.12% | 1.23% | 3.00% |
| empty-loop | 203.1 | 203.1 | +0.00% | 8.33% | 16.67% |
| execute | 1828.1 | 1265.6 | +44.44% | 1.25% | 3.00% |
| value-fetch | 515.6 | 1125.0 | -54.17% | 3.03% | 6.06% |
| value-to | 1078.1 | 1125.0 | -4.17% | 0.00% | 3.00% |
| value-plus-to | 1203.1 | 1281.2 | -6.10% | 0.00% | 3.00% |
| locals-read | 3718.8 | 4968.8 | -25.16% | 0.42% | 3.00% |
| locals-uninitialized | 4562.5 | 6296.9 | -27.54% | 0.75% | 3.00% |
| variable-traffic | 2265.6 | 2890.6 | -21.62% | 0.00% | 3.00% |
| constant-literal | 671.9 | 1250.0 | -46.25% | 0.00% | 3.00% |
| emulator-like | 18125.0 | 22484.4 | -19.39% | 0.35% | 3.00% |
| catch-success | 2062.5 | 1484.4 | +38.95% | 8.20% | 5.00% |
| catch-nested-64 | 1234.4 | 1000.0 | +23.44% | 2.53% | 5.00% |
| catch-nested-256 | 1734.4 | 1390.6 | +24.72% | 4.49% | 5.00% |
| catch-execute | 3593.8 | 3140.6 | +14.43% | 11.30% | 5.00% |
| catch-defer | 2234.4 | 1828.1 | +22.22% | 2.14% | 5.00% |
| catch-synonym | 1281.2 | 1109.4 | +15.49% | 3.66% | 5.00% |
| catch-throw | 1421.9 | 1343.8 | +5.81% | 4.60% | 10.00% |
| catch-fast-throw | 1296.9 | 1312.5 | -1.19% | 1.22% | 10.00% |
| catch-nobt-throw | 3203.1 | 3234.4 | -0.97% | 3.50% | 10.00% |

| Arduboy series | on c/s | off c/s | Speed gain | δ | Final state |
| --- | ---: | ---: | ---: | ---: | --- |
| 1 | 37148 | 30157 | +23.18% | 0.46% | Match |
| 2 | 38019 | 30453 | +24.84% | 0.68% | Match |

#### Windows, Stage ⑧

Source log `.work/vm-speed/e2/bench/win-s8-run.log`.

Series 1

| Item | on ms | off ms | Time change | δ | Old limit |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 875.0 | 1906.2 | -54.10% | 1.82% | 3.64% |
| stacks | 1390.6 | 2421.9 | -42.58% | 0.00% | 3.00% |
| calls | 2203.1 | 2859.4 | -22.95% | 1.64% | 3.28% |
| variables | 1234.4 | 1375.0 | -10.23% | 1.28% | 3.00% |
| loops | 546.9 | 1218.8 | -55.13% | 0.00% | 3.00% |
| plus-loop | 375.0 | 734.4 | -48.94% | 0.00% | 3.00% |
| extended | 937.5 | 2375.0 | -60.53% | 0.66% | 3.00% |
| float | 718.8 | 1281.2 | -43.90% | 0.00% | 3.00% |
| empty-loop | 203.1 | 218.8 | -7.14% | 0.00% | 3.00% |
| execute | 1312.5 | 1250.0 | +5.00% | 1.25% | 3.00% |
| value-fetch | 531.2 | 1140.6 | -53.42% | 0.00% | 3.00% |
| value-to | 1078.1 | 1125.0 | -4.17% | 0.00% | 3.00% |
| value-plus-to | 875.0 | 1281.2 | -31.71% | 0.00% | 3.00% |
| locals-read | 3296.9 | 5031.2 | -34.47% | 0.31% | 3.00% |
| locals-uninitialized | 4125.0 | 6234.4 | -33.83% | 0.25% | 3.00% |
| variable-traffic | 2281.2 | 2890.6 | -21.08% | 0.68% | 3.00% |
| constant-literal | 671.9 | 1250.0 | -46.25% | 0.00% | 3.00% |
| emulator-like | 17984.4 | 22671.9 | -20.68% | 0.09% | 3.00% |
| catch-success | 1250.0 | 1031.2 | +21.21% | 1.25% | 5.00% |
| catch-nested-64 | 921.9 | 750.0 | +22.92% | 1.72% | 5.00% |
| catch-nested-256 | 1312.5 | 1078.1 | +21.74% | 1.47% | 5.00% |
| catch-execute | 2578.1 | 2218.8 | +16.20% | 0.00% | 5.00% |
| catch-defer | 1625.0 | 1390.6 | +16.85% | 0.00% | 5.00% |
| catch-synonym | 921.9 | 812.5 | +13.46% | 1.69% | 5.00% |
| catch-throw | 1187.5 | 1171.9 | +1.33% | 1.33% | 10.00% |
| catch-fast-throw | 1140.6 | 1125.0 | +1.39% | 1.39% | 10.00% |
| catch-nobt-throw | 2765.6 | 2781.2 | -0.56% | 0.56% | 10.00% |

Series 2

| Item | on ms | off ms | Time change | δ | Old limit |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 859.4 | 1890.6 | -54.55% | 0.83% | 3.00% |
| stacks | 1390.6 | 2421.9 | -42.58% | 0.65% | 3.00% |
| calls | 2203.1 | 2828.1 | -22.10% | 1.10% | 3.00% |
| variables | 1234.4 | 1375.0 | -10.23% | 1.28% | 3.00% |
| loops | 546.9 | 1218.8 | -55.13% | 2.94% | 5.88% |
| plus-loop | 375.0 | 734.4 | -48.94% | 0.00% | 3.00% |
| extended | 937.5 | 2359.4 | -60.26% | 0.67% | 3.00% |
| float | 718.8 | 1281.2 | -43.90% | 1.23% | 3.00% |
| empty-loop | 203.1 | 218.8 | -7.14% | 0.00% | 3.00% |
| execute | 1296.9 | 1250.0 | +3.75% | 0.00% | 3.00% |
| value-fetch | 531.2 | 1140.6 | -53.42% | 0.00% | 3.00% |
| value-to | 1078.1 | 1125.0 | -4.17% | 1.47% | 3.00% |
| value-plus-to | 875.0 | 1281.2 | -31.71% | 0.00% | 3.00% |
| locals-read | 3296.9 | 5062.5 | -34.88% | 1.57% | 3.13% |
| locals-uninitialized | 4125.0 | 6218.8 | -33.67% | 0.25% | 3.00% |
| variable-traffic | 2281.2 | 2890.6 | -21.08% | 0.00% | 3.00% |
| constant-literal | 671.9 | 1250.0 | -46.25% | 0.00% | 3.00% |
| emulator-like | 17906.2 | 22593.8 | -20.75% | 0.09% | 3.00% |
| catch-success | 1265.6 | 1046.9 | +20.90% | 1.25% | 5.00% |
| catch-nested-64 | 937.5 | 750.0 | +25.00% | 1.69% | 5.00% |
| catch-nested-256 | 1312.5 | 1078.1 | +21.74% | 1.47% | 5.00% |
| catch-execute | 2578.1 | 2203.1 | +17.02% | 0.61% | 5.00% |
| catch-defer | 1609.4 | 1406.2 | +14.44% | 1.12% | 5.00% |
| catch-synonym | 937.5 | 828.1 | +13.21% | 1.69% | 5.00% |
| catch-throw | 1171.9 | 1187.5 | -1.32% | 1.33% | 10.00% |
| catch-fast-throw | 1125.0 | 1125.0 | +0.00% | 0.00% | 10.00% |
| catch-nobt-throw | 2781.2 | 2812.5 | -1.11% | 0.56% | 10.00% |

| Arduboy series | on c/s | off c/s | Speed gain | δ | Final state |
| --- | ---: | ---: | ---: | ---: | --- |
| 1 | 40133 | 30305 | +32.43% | 0.16% | Match |
| 2 | 40154 | 30313 | +32.46% | 0.15% | Match |

#### Linux, Stage ⑧ (partial)

Source log `.work/vm-speed/e2/bench/linux-s8-run.log`.

Series 1

| Item | on ms | off ms | Time change | δ | Old limit |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 1415.8 | 2329.7 | -39.23% | 0.02% | 3.00% |
| stacks | 2510.8 | 3471.5 | -27.67% | 0.04% | 3.00% |
| calls | 3869.8 | 4264.7 | -9.26% | 0.05% | 3.00% |
| variables | 2135.0 | 2093.5 | +1.98% | 0.06% | 3.00% |
| loops | 1127.4 | 1571.4 | -28.26% | 0.02% | 3.00% |
| plus-loop | 706.7 | 1012.9 | -30.23% | 0.03% | 3.00% |
| extended | 1757.7 | 3008.2 | -41.57% | 0.02% | 3.00% |
| float | 1030.4 | 1578.5 | -34.72% | 0.04% | 3.00% |
| empty-loop | 289.2 | 236.7 | +22.22% | 0.06% | 3.00% |
| execute | 2152.9 | 1696.0 | +26.94% | 0.21% | 3.00% |
| value-fetch | 1007.9 | 1901.6 | -47.00% | 0.34% | 3.00% |
| value-to | 2005.8 | 1739.2 | +15.33% | 0.10% | 3.00% |

### Executable sizes and absolute values across builds

The following sizes are for production builds used in the measurements.

| OS | Stage ⑧ | Stage ⑨ |
| --- | ---: | ---: |
| Windows | No record | 2,494,976 bytes |
| Linux | 2,635,448 bytes | 2,634,376 bytes |

Arduboy gained about +32.4% on Windows in Stage ⑧. Absolute measurements across builds include slower Stage ⑨ results. Emulator-like went from 17.98 to 19.39 seconds on and 22.67 to 24.13 seconds off. Arduboy off fell from 30,305 to 28,266–29,200 c/s. We excluded this comparison from acceptance. The cause cannot be verified because the machine's state during measurement cannot be reproduced. Hypotheses include layout changes due to `align(64)` and the machine's state during measurement. Neither is established.

### Functional tests and outstanding items

All 4 `zig build test` configurations (`debug=true` and `false` × `fast-loop=on` and `off`) passed on Windows, Linux and macOS. Arduboy, LOGO, turtle and CHIP-8 tests reported failed 0 both on and with `--no-fast-loop`. Outputs matched byte for byte between modes on Linux and macOS.

At the user's direction (2026-11-30), we measured macOS (arm64) without CPU pinning for reference only, outside the acceptance criteria. The run used `18a7497` (fast loop code identical to `605b735`), `-Doptimize=fast -Dcpu=baseline -Dfast-loop=on`, a 2,303,704-byte executable and Python 3.15.2 on 2026-11-30 from 13:31 to 14:19. See `.work/vm-speed/e2/bench/mac-s9-run.log`.

- Arduboy gained +43.12% (59,551 / 41,610 c/s, δ 3.52%) and +40.17% (57,878 / 41,292 c/s, δ 1.22%). Final states matched in both series.
- Only execute (+7.42% / +11.63%), an allowed exception, exceeded the ordinary +3% limit. Empty-loop showed +1.48% / +1.57%.
- Successful CATCH cases ranged from +6.35 to 23.77% (allowed exception) and the THROW family from −1.01 to +0.31%.
- Without CPU pinning, some δ values were large, including locals-read 10.33% and emulator-like 8.28%.

| Kernel | Series 1 on ms | Series 1 off ms | Series 1 change | Series 2 on ms | Series 2 off ms | Series 2 change |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 463.1 | 769.6 | -39.83% | 469.5 | 774.4 | -39.38% |
| stacks | 1143.1 | 1727.4 | -33.82% | 1149.2 | 1728.9 | -33.53% |
| calls | 1391.5 | 1798.1 | -22.61% | 1435.7 | 1890.5 | -24.06% |
| variables | 786.5 | 829.8 | -5.21% | 808.5 | 866.6 | -6.70% |
| loops | 329.4 | 557.4 | -40.90% | 344.4 | 581.9 | -40.82% |
| plus-loop | 207.9 | 339.7 | -38.78% | 220.3 | 353.1 | -37.63% |
| extended | 562.7 | 998.3 | -43.64% | 592.2 | 1022.8 | -42.09% |
| float | 421.1 | 583.4 | -27.82% | 440.4 | 628.5 | -29.92% |
| empty-loop | 247.4 | 243.8 | +1.48% | 247.6 | 243.7 | +1.57% |
| execute | 855.5 | 796.4 | +7.42% | 871.4 | 780.6 | +11.63% |
| value-fetch | 352.4 | 797.6 | -55.82% | 363.4 | 829.0 | -56.16% |
| value-to | 592.0 | 699.7 | -15.40% | 608.0 | 718.8 | -15.41% |
| value-plus-to | 575.5 | 765.8 | -24.85% | 601.7 | 799.8 | -24.77% |
| locals-read | 2232.3 | 2872.2 | -22.28% | 2342.0 | 3052.0 | -23.26% |
| locals-uninitialized | 2793.3 | 3758.2 | -25.67% | 2934.0 | 3946.4 | -25.65% |
| variable-traffic | 1565.2 | 1765.2 | -11.33% | 1605.5 | 1865.9 | -13.96% |
| constant-literal | 414.5 | 621.3 | -33.28% | 432.5 | 621.0 | -30.36% |
| emulator-like | 12645.6 | 14620.3 | -13.51% | 12939.5 | 14514.6 | -10.85% |
| catch-success | 835.4 | 747.1 | +11.82% | 848.5 | 750.4 | +13.07% |
| catch-nested-64 | 658.6 | 542.6 | +21.37% | 679.8 | 549.2 | +23.77% |
| catch-nested-256 | 930.8 | 770.5 | +20.80% | 960.9 | 776.8 | +23.70% |
| catch-execute | 1738.0 | 1612.9 | +7.75% | 1758.2 | 1653.3 | +6.35% |
| catch-defer | 1066.8 | 956.5 | +11.53% | 1090.5 | 971.9 | +12.21% |
| catch-synonym | 649.0 | 584.0 | +11.13% | 659.3 | 598.5 | +10.16% |
| catch-throw | 833.4 | 834.6 | -0.14% | 836.8 | 845.4 | -1.01% |
| catch-fast-throw | 804.0 | 805.5 | -0.18% | 810.0 | 812.0 | -0.25% |
| catch-nobt-throw | 1949.7 | 1952.8 | -0.16% | 1991.0 | 1984.8 | +0.31% |

By user decision on 2026-11-30, `-Dfast-loop` defaults to on. At runtime `--no-fast-loop` restores the existing loop (absent from `--help` at the time).

### Next optimization

With diminishing returns from fine-tuning, the user decided on 2026-11-30 to proceed to compiling Forth words into machine code (tque 1559). See draft [NATIVE_CODE_DESIGN.md](NATIVE_CODE_DESIGN.md).
