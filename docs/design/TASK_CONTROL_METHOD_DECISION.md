# Task Control 01-D (1357) — Proposed method decision

English · [日本語](TASK_CONTROL_METHOD_DECISION.ja.md) · [Index](README.md)

Created 2026-11-23 by Roku. Final decision by Lemon.

**Status — The user made decisions on 2026-11-24.** Section 8 records the decisions. Finalizing the method and making it public remain on hold. Some 1357 criteria remain open. The stopping assessments in section 2 stand.

## 1. Decision summary and scope of evidence

Section 8 is the authoritative record of the user's 2026-11-24 response. The recommendations and options below provide background. Distinguish policies established by that response from proposals requiring subsequent definition and verification.

For D02, **retain the restricted independent Forth VM as a candidate for the next verification phase**. For D01, select **option (b), improve W1**, then reassess. The recommendation excludes unconditional acceptance of current W1 or approval to expose independent VMs. The only mandatory condition is to keep periodic per-instruction cancellation checks off the normal path. The user will assess other changes individually from the revised differences.

Partial evidence covers cancellation, limited isolation and explicit Snapshot restoration. Production integration of cancellation, permission checks, Snapshot and lifetime management was verified later. In particular, restore alone cannot support full reuse ([1352 sections 4–5](../development/TASK_CONTROL_PROTO_1352.md), `docs/development/TASK_CONTROL_PROTO_1352.md:108`–`157`, [1353 comparison with stopping criteria](../development/TASK_CONTROL_PROTO_1353.md), `:69`–`83`, [1354 state cleared or retained on reuse](../development/TASK_CONTROL_PROTO_1354.md), `:36`–`58`).

Evidence comes from current contents of the specified documents and read-only inspection of code in `D:/tmp/forthz-1352`, `1353` and `1354`. Preparing this report involved no measurements, builds or tests. All figures and test results below come from existing reports. This work neither read nor changed tque. Numbers and titles follow [detailed plan sections 12.1 and 12.3](../plans/TASK_CONTROL_DETAILED_PLAN.md) (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:328`–`413`). Recheck numbers, titles and dependencies before starting work.

### Interpreting evidence

- S01–S05 are IDs from [method comparison section 5.2](TASK_CONTROL_METHOD_COMPARISON.md) (`docs/design/TASK_CONTROL_METHOD_COMPARISON.md:101`–`111`). “Pass” means the stopping condition did not occur under the stated prototype conditions. “Fail” indicates specific evidence of failure. “Pending” means required evidence is missing.
- Document line numbers refer to the drafting date. Always distinguish prototype worktrees. Earlier source line references in reports require checking before use against current prototype code.
- This document leaves AC-01–AC-29 in [acceptance matrix section 3](../validation/TASK_CONTROL_ACCEPTANCE.md) unchanged. A partial prototype cannot pass the entire acceptance matrix (`docs/validation/TASK_CONTROL_ACCEPTANCE.md:35`–`43`). Static analysis for Linux provides no execution test evidence (`docs/development/TASK_CONTROL_PROTO_1355.md:324`–`325`).

## 2. Assessment of stopping criteria S01–S05

| ID and stopping condition | Assessment | Prototype evidence | Limits and remaining work |
|---|---|---|---|
| S01 — Cannot cancel an infinite loop with debug=false | **Pass within W1 prototype scope** | Cancellation succeeded for BEGIN AGAIN, nesting, inline/specialize and test native reentry, including debug=false and optimized builds. See 1352 sections 4–5, `docs/development/TASK_CONTROL_PROTO_1352.md:108`–`131` and `:149`. The implementation separates worker/count at `D:/tmp/forthz-1352/src/forth.zig:1919` and `:1971`–`1989`. | Stop times for arbitrary native code, TaskManager termination, notifications, collection and continued main operation were checked later. The Job in 1353 has no cancellation, so BEGIN AGAIN would prevent join from returning. Individual prototype passes cannot establish integration (1353 design choice 9, `docs/development/TASK_CONTROL_PROTO_1353.md:31`). Integrate and retest in 1373, 1375 and 1376. |
| S02 — Reentry, dynamic execution or inlining bypasses cancellation or permission checks | **Pending, checked later (limited rejection and cancellation passed)** | In 1352, dynamic execution rejection, cancellation propagation through outer CATCH, reentry and expansion tests passed (section 4, `docs/development/TASK_CONTROL_PROTO_1352.md:111`–`117`). In 1353, fixes covered missed rejection of mismatched call Ops and synonym cycles (design choices 1 and 3, `docs/development/TASK_CONTROL_PROTO_1353.md:23`–`26`). | This provides no evidence for permitting EXECUTE/CATCH in workers themselves. All operand consistency checks, runtime region permissions and integration with restored Snapshot code were checked later (1353 stopping criteria table, `:74` and `:83`). Verify both restored static traversal and worker execution boundaries in 1360 and 1373. |
| S03 — Interference with main memory, output, input, images, audio, files or signal ownership | **Pending, checked later (limited isolation passed)** | Task 1353 checked memory, variables, dedicated Writers and copied results across 2 workers and main (tests and results, `docs/development/TASK_CONTROL_PROTO_1353.md:33`–`39` and `:49`–`56`). The 1350 audit of modern_depth and restoration callbacks proposes conditional blocking (shared state audit sections 4–5, `docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md:562`–`598`). | Overlapping Forth execution in main and workers and concurrent isolation of all host resources and shared C/OS state were checked later (1353 design choice 7, `:29`, stopping criteria table `:75`). Recursive audit in 1358, permission checks in 1360, integration and physical acceptance remain necessary. |
| S04 — Release before result collection or residual state on VM reuse | **Fail for reuse through restore alone** | The 1354 test found remaining block buffer, inactive stack/frame/catch elements, random_state, source, graphics input and some Tcl state. See the 1354 reuse section and stopping criteria table, `docs/development/TASK_CONTROL_PROTO_1354.md:40`–`58` and `:101`. Examples appear at `D:/tmp/forthz-1354/src/tests/task_snapshot_proto_test.zig:140` and `:244`–`265`. | This does not establish early release. In 1353, release followed copying and join. Concurrent Snapshot references, collection after cancellation and production reuse were outside checks then. Concurrent references and collection were tested later. Reuse checks were omitted by user decision on 2026-12-31 when VM reuse was deferred (`docs/development/TASK_CONTROL_PROTO_1353.md:76`). Fresh VMs avoid this particular residual state. The full lifetime criterion still requires checks in 1361, 1362, 1367 and 1376. |
| S05 — Startup, copy or stop costs violate pre-adoption usage conditions | **Pending, checked later** | Task 1355 recorded generated code and size differences. Task 1356 recorded creation, Snapshot, return after cancellation and normal execution times (1355 sections 4–6, `docs/development/TASK_CONTROL_PROTO_1355.md:164`–`328`, 1356 section 3, `docs/development/TASK_CONTROL_PROTO_1356.md:78`–`171`). | No prior usage conditions or thresholds had been adopted. Submission, transfer, notification, collection, parallelism, UI response and startup time lack full coverage (1356 section 5, `:218`–`222`, size table `:169`). Define D07 first and evaluate with separately approved measurements. Avoid setting thresholds retrospectively from observed maxima. |

**Overall, the evidence cannot establish clearance of all stopping criteria.** Revise and retest the reuse proposal. S04 failure alone does not permanently rule out the entire approach. Passing work to follow-up tasks cannot resolve failures or missing evidence. Defer declaring 1357 complete under the prototype criteria in [detailed plan sections 4 and 12](../plans/TASK_CONTROL_DETAILED_PLAN.md) (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:116`–`127`, `:316` and `:325`–`326`).

## 3. D01 — Dedicated worker execution path

### 3.1 Existing policy and prototype differences

The [existing decision record](CORE_EXTENSION_DESIGN_DECISIONS.md) retains the policy of “leaving the normal execution loop unchanged” (`docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md:9`). The dedicated cancellation path must “avoid adding continuous checks to the normal main loop” (`:23`). [Detailed design section 11.4](CORE_EXTENSION_DETAILED_DESIGN.md) specifies “leaving the bodies of the main fast/counting loops unchanged” (`docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:818`–`822`). [Review responses R01 and R16](../reviews/CORE_EXTENSION_REVIEW_RESPONSE.md) also leave interpretation of normal loop policy, entry branches and performance evaluation open (`docs/reviews/CORE_EXTENSION_REVIEW_RESPONSE.md:14`, `:29` and `:60`).

W1 satisfies the ban on continuous checking by excluding the worker's periodic cancellation sequence and checkWorkerOp from plain. **It fails the interpretation requiring unchanged normal-path instruction sequences.** executeOperations selection, executeWord entry checks, internal State layout and the TaskCancelled recovery exclusion retained even in plain have changed. Equal sizeof values or smaller functions cannot establish unchanged instructions (1355 sections 5.2–5.5, `docs/development/TASK_CONTROL_PROTO_1355.md:203`–`301`). Source inspection also finds checks affecting normal execution at `D:/tmp/forthz-1352/src/forth.zig:1555`, `:1919`–`1921` and `:1941`.

On 2026-11-24 the user made only one condition mandatory — keep periodic per-instruction cancellation checks off the normal path. Entry checks, State layout, recovery checks and size will be assessed individually from the revised differences. Machine code identity is optional. Task 1384 will improve and reassess D01 option (b).

In 1356's fixed binary comparison, median differences were CALC −2.89%, XT +2.79%, DEFERRED +3.23% and INTERPRET −1.23%. Even CALC, which avoids repeated entry, showed a difference. Entry check costs could not be separated from layout and optimization effects. The statistical differences matter, but cannot establish either regression from the check alone or zero cost (1356 sections 3D and 5, `docs/development/TASK_CONTROL_PROTO_1356.md:140`–`162` and `:218`).

### 3.2 Options

The following compares proposed work. It gives no performance ranking for untried options. Candidates come from detailed plan section 9.1 (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:251`–`271`), improvements from 1355 section 6 item 7 (`docs/development/TASK_CONTROL_PROTO_1355.md:328`) and controlled experiments from 1356 section 5 (`docs/development/TASK_CONTROL_PROTO_1356.md:218`).

| Option | Benefits | Cost and risk | Additional work |
|---|---|---|---|
| (a) Accept current W1 | Builds on a prototype with cancellation tests and generated code and cost evidence. | Requires a user decision to relax the machine-code identity interpretation. Normal changes, workload-specific time differences and separate isolation and lifetime concerns remain. | Document acceptable changes and D07 cost criteria, then proceed to production recursive auditing and integration checks. Current differences still require approval. |
| (b) Improve W1 [Recommended] | Known sources of normal-path changes give concrete targets for reduction. | Hypothesis — moving checks or separating recovery may reduce normal-path changes. The user omitted checks for preserving State layout and optimization on 2026-12-31 because identical machine code was optional. Requires additional revisions and comparison. | Compare selection points in executeWord/executeOperations, worker rejection checks, State context storage and layout and moving TaskCancelled recovery exclusion toward workers. Require preserved propagation to outer CATCH. Repeat the 1352 tests and a generated code comparison equivalent to 1355. |
| (c1) W2 — Worker-only build configuration | Can target exclusion of the worker configuration from main. | Integration with code assuming one forth.State type remains undesigned. The user omitted feasibility checks for embedding separate configurations in one process on 2026-12-31 after choosing W1 improvements. W2 alone cannot resolve isolation. | Design module, type and ABI boundaries, shared code, Writer and allocator ownership and per-configuration artifacts. Test feasibility on a small scale and verify the actual normal build stays unchanged. |
| (c2) Move to a separate process | Proposes process termination as a boundary when stopping fails and may separate work from the parent's normal loop. | Adds startup, IPC, dictionary transfer, output draining and child collection. Existing task 643 alone cannot establish complete Forth job transfer. | Design integration with 643, inherited resources, child privileges and parent/child version, error and interruption conventions. Compare under identical usage conditions. |
| (d) Defer D01 for additional measurements | Adds evidence to narrow down timing differences. | Measurements alone cannot decide policy interpretation or change the fact that instructions differ. Hypothesis — incomplete layout control may limit attribution of check costs. | Define usage conditions first. Plan an A/A' control against W1 with entry checks compiled out, multiple binaries varying link order and padding, and real workloads. Run only after separate authorization. |

Option (b) allows evaluation of reductions in known normal-path changes before accepting the current W1 differences in (a), while keeping computation in Forth viable. Its success remains open. Return to (c) if changes remain outside acceptable limits. Option (d) can support reassessment of (b) but falls outside this work. W3 would separate State types and affect the `*forth.State` assumption of every word, making it unsuitable as the first step (detailed plan section 9.1, `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:259`).

## 4. D02 — Execution method

### 4.1 What the prototypes establish

The independent VM offers partial evidence of isolation through dedicated Storage, State, Writer and copying. Explicit Snapshot restoration recovered original values and definitions after main changes. However, 1353 lacks cancellation and 1354 uses sequential restoration. Evidence from these 3 prototypes cannot be combined into a single complete implementation (1353 design choices 7 and 9, `docs/development/TASK_CONTROL_PROTO_1353.md:29`–`35`, 1354 review items 1–3 and precautions, `docs/development/TASK_CONTROL_PROTO_1354.md:19`–`23` and `:60`–`69`).

The main cost observations below come from a dedicated host with Windows 11, Ryzen 7 7700, Zig 0.17.1, ReleaseFast, debug=false and all word groups enabled. They cannot represent the production CLI or other OSs (1356 section 1, `docs/development/TASK_CONTROL_PROTO_1356.md:12`–`15`).

| Item | Reported value | Implications and limits |
|---|---|---|
| VM logical memory | Separate State and Storage allocations total 75,787,344 bytes. OS reservation and commitment for 8 VM allocations each total 75,788,288 bytes. | Budget separately for Snapshot, results, validation workspace, thread stacks and other costs. A small initial WorkingSet cannot determine worker count (1356 section 3A, `docs/development/TASK_CONTROL_PROTO_1356.md:97`–`121`). |
| Warm median allocate + init | Skip zeroing true — 94.000 µs. False — 8,089.550 µs. | True requires guaranteed zeroed allocation and defers first page touch. Never set true for arbitrary allocators (`:86`–`95` and `:121`, shared state audit section 5.1, `docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md:594`). |
| Warm Snapshot median | For a 176,831-byte fixture, encode 559.400 µs, restoreFresh 317.700 µs and restore 8,295.950 µs. | Even restore used a fresh VM on each iteration. The figures exclude warm pools and do not cover all permission checks, transfers or arbitrary relocations (1356 sections 2B and 3B, `docs/development/TASK_CONTROL_PROTO_1356.md:55` and `:123`–`131`, section 5 `:214`). |
| Cancellation request to runAsWorker return | PURE median 4.650 µs / p95 54.900 µs / maximum 91.600 µs. Dedicated repeated 1 MiB FILL — 919.500 / 1,722.100 / 2,031.400 µs. | 1024 Ops guarantee no time bound. Individual FILL operations lack internal checkpoints. The figures exclude collection after stop (section 2C, `:57`–`63`, section 3C `:133`–`138`). |

### 4.2 Comparison with alternatives and recommendation

The alternatives below have no prototypes. Structural comparisons draw on [method comparison section 3](TASK_CONTROL_METHOD_COMPARISON.md) (`docs/design/TASK_CONTROL_METHOD_COMPARISON.md:45`–`71`) and [detailed design section 11.1](CORE_EXTENSION_DETAILED_DESIGN.md) (`docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:769`–`781`). The user omitted comparison of speed and total costs on 2026-12-31 after adoption and acceptance of the independent VM.

| Approach | Assessment based on current evidence | Recommendation |
|---|---|---|
| Restricted independent Forth VM | Partial evidence supports isolation of Forth computation, Snapshot and debug-independent cancellation. Issues include approximately 75.8 MB of logical VM memory, full clearing and restoration costs, normal-path changes and incomplete runtime region restrictions. | Retain as conditional first choice. Use a fresh VM as the safety baseline, improve D01 and reassess S02–S05. |
| Cooperative jobs | Uses the same VM without Snapshot transfer but requires application subdivision and voluntary returns. It cannot directly replace cancellation of long words or parallel execution. | Keep as a baseline for small operations. Redesign work subdivision in each use case before substituting it for an independent VM. |
| Zig jobs only | Manages checkpoints in registered Zig operations without adding worker paths to Forth loops. Excludes use cases requiring computation written in Forth. Shared references, inputs, results and collection still need auditing. | Reconsider if normal-path policy or isolation criteria fail. Adoption requires a separate decision. |
| Separate process | Changes the boundary when stopping fails. Current cancellation times and VM costs cannot estimate child startup, IPC and collection costs. | Reconsider if a stronger stop boundary is needed or same-process isolation fails. |
| Save and resume continuations | The current Snapshot omits running pc, locals, CATCH and Zig call continuations. No new evidence establishes feasibility. | Defer for the initial version. If needed, design and prototype separately from the execution boundaries up. |

The recommended initial use is explicit Snapshot capture at load time or a similar boundary, substantial computation from copied input and retrieval of copied results. Evidence does not yet cover per-frame Snapshot capture or high volumes of tiny jobs (detailed plan sections 5 and 7.1, `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:129`–`148` and `:184`–`192`, 1356 section 5, `docs/development/TASK_CONTROL_PROTO_1356.md:220`–`222`).

If isolation or stopping fails in 1358, 1360, 1362 or related tasks, halt public exposure and revisit D02. If S05 usage conditions cannot be met, compare narrowing use cases against alternatives. This proposal retains the F02 response. Choosing another candidate requires a separate decision (`docs/reviews/CORE_EXTENSION_REVIEW_RESPONSE.md:50` and `docs/design/TASK_CONTROL_METHOD_COMPARISON.md:83`).

## 5. Proposed handoff of provisional G1 and G2 items

The following recommends specifications and tasks to finalize them. Lifting initial restrictions requires individual audits and cancellation and isolation tests. Neither word presence nor a null callback alone justifies permission (allowed-set audit sections 6–7, `docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md:530`–`548`). Task mapping follows detailed plan sections 12.1 and 12.3.

| Provisional item | Basis and new evidence | Recommendation and decision tasks |
|---|---|---|
| Reject dynamic execution and exceptions | Tests reject EXECUTE/.execute/.local_execute/DEFER/DOES>/CATCH and THROW. Reject native callback words too. Builtin name checks alone are insufficient (reentry audit section 5.1, `docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md:159`–`169`, 1352 section 4, `docs/development/TASK_CONTROL_PROTO_1352.md:116`). | Keep this initial restriction. Finalize static and runtime checks after restoration and expansion in 1360 (05-C permission checks). Recheck cancellation propagation in 1373 (04-A cancellation). Include a proposal to suppress diagnostic registry callbacks. |
| Avoid counted in workers | W1 makes simultaneous worker/count selection a compile error. The 1353 validate function rejects counted conditions (`D:/tmp/forthz-1352/src/forth.zig:1971`–`1972` and `D:/tmp/forthz-1353/src/task_worker_probe.zig:135`–`136`). | Initially prohibit 652 budgets, trace, profile and step in workers. Finalize reachability conditions in 1358 (05-A recursive State audit) and 1360, then establish independence of main 652 and task cancellation in 1373. |
| Exclude PAD | PAD sits at 0x2000 inside system. The proposed system write ban conflicts with scratch buffer use. G1 considered allowing PAD while G2 excluded it (allowed-set audit section 5, `docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md:528`, 1353 provisional conditions, `docs/development/TASK_CONTROL_PROTO_1353.md:8`). | Keep PAD excluded. Finalize region permissions in 1360 and dedicated data/input/result ranges in 1361 (05-D input and result transfer). Restoring PAD requires a separate relocation or limited permission decision. |
| Per-call loop boundaries for LEAVE | The audit identifies paths where exit_pc atop loop_stack and current end_pc can belong to different definitions. G2 also excluded DO, LOOP, +LOOP, I and J until 1360 (end of allowed-set audit section 4, `docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md:506`–`508`, 1353 design choice 4, `docs/development/TASK_CONTROL_PROTO_1353.md:26`). | Prohibit DO-family words, LEAVE, UNLOOP and related paths pending boundary checks. In 1360 design per-call loop_depth floors, frame ownership boundaries, exit_pc range checks and residual checks on return. Verify State impact in 1358 and cancellation integration in 1373. Avoid a blanket ban on BEGIN-family words. |
| Residual state and restore costs on VM reuse | restore retains blocks and several State fields. The ordinary restore median of 8,295.950 µs applies to fresh targets (1354 reuse section, `docs/development/TASK_CONTROL_PROTO_1354.md:40`–`58`, 1356 section 5, `docs/development/TASK_CONTROL_PROTO_1356.md:214`). | Use fresh Storage plus State.init as the current baseline. Identify state and resources in 1358 and 1359 (05-B Snapshot implementation). Verify full clearing, reinitialization and residuals after success, failure and cancellation in 1362 (05-E VM reuse). Recheck production cancellation in 1376 (04-D reproducible collection tests). Defer pools with abbreviated initialization. |
| Initial random seed | State.init without a clock keeps the default seed. random_state=109 survived restore (shared state audit Writer table, `docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md:42`, 1354 residual table, `docs/development/TASK_CONTROL_PROTO_1354.md:49`). | Start with the default seed and, if allowing random numbers, support reproducibility via explicit job input seed. No independent streams are guaranteed across workers. Finalize saved state and initialization in 1358, 1359 and 1362, permission for random words in 1360 and seed input conventions in 1361. |
| Heavy stack use by Plan and others | Plan contains workspace, arrays and borrowed references that constrain sharing and copying. Thread stack limits were checked later (`D:/tmp/forthz-1354/src/core/image_restore_plan.zig:11`–`23`, 1354 precautions, `docs/development/TASK_CONTROL_PROTO_1354.md:66`–`67`). The dedicated 1356 host reserves 16 MiB (`docs/development/TASK_CONTROL_PROTO_1356.md:14`). | Prefer heap storage with clear ownership for State, Plan and validation arrays. Never share Plan concurrently. Finalize layout, allocator and lifetimes in 1359, 1360 and 1366 (02-D submission queue and completion area). Check collection in 1374 and 1376. The 16 MiB figure establishes neither necessary nor sufficient production worker capacity. |
| modern_depth | A process-shared non-atomic value. Block reads from input and via execution_ops/audio_scope_ops (shared state audit section 4, `docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md:564`–`574`). | Initially reject input words and withhold main ExecutionOps from both interfaces. Establish unreachability in 1358 and 1360. Before allowing input, decide whether to move it into State or a host input scope. Atomic access alone cannot resolve semantic confusion between VMs. |

## 6. Proposed revisions to starting points for D03–D08

### D03 — Snapshot entries, updates and lifetime

In 1354 even a fresh worker restored values and definitions from old bytes after main changes. It also restored an old entry after FORGET/MARKER. These tests establish no mechanism for invalidating submissions from earlier versions (1354 review item 1 and design choices, `docs/development/TASK_CONTROL_PROTO_1354.md:19` and `:34`).

Give each Snapshot a unique ID and owning reference. Resolve the entry by name within that version, including wordlist if necessary. Avoid carrying over main xt or word IDs. **Allow explicit submission of an older version** even after ordinary variable changes. Users who need the latest values recapture them. After destructive structural changes (FORGET, MARKER, full restoration), reject new submissions of old versions and retain running versions through their final use. Finalize detection epoch update sites, exhaustion and busy rules for full restoration in 1359, 1364 and 1374.

Following the user's 2026-11-24 decision, reflect this older-version rule in detailed design section 11.3 and the detailed plan. Avoid automatic monitoring of ordinary `!`. Define structural change detection and version lifetime in follow-up work.

### D04 — Termination and cancellation precedence

W1 demonstrates return with TaskCancelled. TaskManager terminal races remain to be implemented. Precedence relative to output errors is also open (1352 section 7, `docs/development/TASK_CONTROL_PROTO_1352.md:181`, 1356 section 5, `docs/development/TASK_CONTROL_PROTO_1356.md:220`).

Preserve finalized terminal states. For pending tasks, finalize exactly once from the execution outcome — TaskCancelled maps to cancelled, normal return to succeeded and other errors to failed. A request marker alone should never overwrite a completed normal result with cancellation. Document publicly that normal return before a checkpoint may still succeed despite a pending request. Finalize in 1363 (02-A state machine specification), 1366 and 1373. Test each ordering in 1367 (02-E reproducible state tests) and 1376. Also define multiple-error precedence and diagnostic retention in 1365 (02-C results and diagnostics).

### D05 — RELEASE, owner exit and reuse

Because restore leaves residual state, releasing a reference cannot authorize VM reuse by itself. Prohibit detachment and separate external references from execution references. RELEASE during execution invalidates the external handle, retains execution references and requests cancellation. Retain the VM, Snapshot and token until stopping, result copying, wait removal and collection of owned resources all finish. If stopping fails, diagnose retained items. Forced thread termination cannot count as success (1354 precautions, `docs/development/TASK_CONTROL_PROTO_1354.md:65`–`69`, detailed plan sections 8–9, `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:227`–`248`).

Finalize in 1363, 1364 (02-B ledger and handles), 1374 (04-B exit collection) and 1375 (04-C failure to stop). The user decided on 2026-11-24 to specify RELEASE during execution as external handle invalidation, a cancellation request and execution reference retention. Finalize timing of result disposal and handling of other references alongside lifetime rules.

### D06 — Membership, representation and errors

Retain EXTENSION as the starting group. When needed alongside graphics alone, explicitly enable EXTENSION too. The prototypes provided no new evidence to change membership. Distinguish internal Runtime from public word availability. Whether internal Snapshot works with image=false remains open (configuration matrix sections 1 and 4–6, `docs/validation/TASK_CONTROL_CONFIG_MATRIX.md:7`, `:50`–`62`, `:83` and `:105`–`110`).

Keep prototype -282 provisional. Distinguish internal TaskCancelled, cancelled termination, normal THROW and diagnostics (1352 error code and diagnostics, `docs/development/TASK_CONTROL_PROTO_1352.md:46`–`56`). Define widths, limits and errors in 1363–1365. Hand public words and HELP to 1379 and configuration checks to 1381. G1's configuration matrix alone cannot establish implementation.

### D07 — Limits, parallelism, deadlines and acceptance criteria

Add about 75.8 MB per VM and residual unsaved state to cost criteria. Start verification with one worker and derive multiple-worker limits from the total budget. This leaves the public limit open rather than fixing it at 1. Include State and Storage, Snapshot, Plan/validation workspace, inputs, results, diagnostics, queue, stacks and memory retained when stopping fails (1356 sections 3A and 5, `docs/development/TASK_CONTROL_PROTO_1356.md:97`–`125` and `:220`–`222`).

**Set usage conditions before additional measurements.** Cover target computation and input sizes, submission frequency and maximum queue time, Snapshot capture and reuse frequency, concurrency and memory budget, maximum permitted native work, tolerable cancellation request-to-return and request-to-collection delays, input/rendering responsiveness and acceptable normal-path changes and timing differences. Avoid deriving these thresholds retrospectively from current observations. Retain 1024 Ops as a prototype value and reconsider it in 1373 alongside native work limits or internal checkpoints. Finalize finite limits and capacity diagnostics in 1363–1366 and 1375.

Further verification must distinguish fresh VMs, reuse after full initialization and restore on warm VMs. Include permission checks, submission and result transfer, notification and collection and main responsiveness. Timing measurements are proposed here for separate work (detailed plan section 14, `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:445`–`464`, 1356 section 5, `docs/development/TASK_CONTROL_PROTO_1356.md:214`–`222`).

### D08 — Combined waits

The prototypes added no evidence on wait registration, fairness or rendering integration. Retain input, I/O, task termination and monotonic deadlines as baseline. Include paint completion only on backends with verifiable capability, target number and close termination. Independent VM candidacy alone cannot finalize D08. Hand off to 1368 (03-A wait registration design) through 1371 (03-D scheduling) and 1372 (03-E reproducible wait tests) (detailed plan sections 10 and 15, `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:273`–`290` and `:477`, acceptance matrix AC-15–AC-20, `docs/validation/TASK_CONTROL_ACCEPTANCE.md:55`–`60`).

## 7. Rejected or deferred mechanisms and proposed scope changes

Initial restrictions and deferrals follow the user decisions in section 8. Reconsider the following transitions if the method fails. Follow detailed plan section 16 for scope revisions on failure (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:490`–`493`).

| Rejection or deferral | Usage constraints | Proposed scope change |
|---|---|---|
| Initially reject dynamic execution, exceptions, PAD and DO-family words pending boundary checks | Callbacks, higher-order operations and existing DO-family computations cannot be submitted unchanged. Rewrite them with dedicated input/data and audited static computation. | State restrictions in the initial allowed table and rejection tests in 1360 and in public documentation. Keep future extensions separate from initial completion criteria. |
| Reject restore-only reuse and defer pools with abbreviated initialization | Accept creation, restoration and memory costs. Cost acceptance for small frequent jobs remains open. | First verify the baseline procedure for avoiding residual state in 1362. If pools are excluded initially, document this and retain collection after fresh VM success, failure and cancellation and production checks in 1376. |
| Defer worker debug/count features | Workers cannot use 652 budgets, trace, profile or step. Task cancellation remains separate. | Keep rejection and coexistence with main debugging checks in 1358 and 1360. Treat worker debugging as a separate permission extension. |
| Defer arbitrary continuations | Cannot transfer running main Forth to another VM mid-execution or resume midway through a Zig call. | Keep continuation saving outside initial 1048 scope. Design separately if needed. |
| If (b) fails, switch to W2 | Defer public Forth workers until separate configurations work in one process. | Reopen method selection and add type/ABI boundaries and configuration tests. Reassess applicability of existing 1358–1376. |
| Reject independent VMs and switch to Zig only | Users lose the ability to add arbitrary computation bodies in Forth. | Consider replacing VM-specific parts of 1359, 1360 and 1362 with registered-job audits, input/result ownership and cancellation points. Reassess ledger, wait and exit collection design for the new method. |
| Switch to separate processes | Parent xt, addresses and OS resources cannot transfer directly. Limit work to what IPC can express. | Add 643 integration, child protocol, dictionary transfer, output draining and abnormal exit collection. Shift from same-process auditing to process boundary auditing. |
| Switch to cooperative jobs | Users must split work and return every time. Long words cannot be automatically parallelized. | Consider removing VM Snapshot and worker loop work. Check state retention, subdivision conventions, fairness and main occupancy. |

Never narrow scope by marking outstanding AC items as passed under an alternative. After approval, map excluded use cases and AC items to replacement tests and documents. Revisit Windows, Linux under WSL and macOS acceptance and consistency of public HELP for the selected approach (detailed plan sections 12.3 and 13, `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:412`–`442`).

## 8. User responses (2026-11-24)

The following records Lemon's answers. Implementation and verification are separate.

1. **Question 1 — D01, improving W1**
   Response (2026-11-24) — Choose (b), improve W1 and reassess. Task 1384 (Task Control 04-0, parent 1052) handles improvements and is a prerequisite for 1373 (04-A cancellation implementation). Current W1 cannot be adopted unchanged.

2. **Question 2 — Mandatory normal-path condition**
   Response (2026-11-24) — Choose A. The only mandatory requirement is “keep periodic per-instruction cancellation checks off the normal path.” Lemon will assess entry checks, State layout, recovery checks, size and other changes individually from revised differences. Identical normal-path machine code is optional.

3. **Question 3 — D02, candidate for verification**
   Response (2026-11-24) — Retain the restricted independent Forth VM as first choice. Defer finalizing the method and public exposure. Verify outstanding S02–S05 issues and an alternative S04 procedure later. Return to method comparison on failure. Some 1357 criteria remain open.

4. **Question 4 — Initial permissions**
   Response (2026-11-24) — Prohibit dynamic execution (EXECUTE, .execute, .local_execute, DEFER, DOES>), exceptions (CATCH/THROW), worker counted (652 budgets, trace, profile, step), PAD and DO-family words pending boundary checks (DO, LOOP, +LOOP, I, J, LEAVE, UNLOOP). Decide separately for each feature before lifting restrictions. Allow BEGIN-family words.
   Update (2026-12-19) — Issue #9 (commit 34b5c16) allowed DO-family words and locals (cell, double-cell, floating-point and character values). Other restrictions remain unchanged. See the end of section 4 in [TASK_CONTROL_AUDIT_ALLOWED_SET.md](../reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md).

5. **Question 5 — Fresh VMs and reuse**
   Response (2026-11-24) — Initially use a fresh VM per task (Storage.allocate plus State.init) as baseline. Defer VM reuse (pooling and abbreviated initialization).

6. **Question 6 — D03, older Snapshots**
   Response (2026-11-24) — Allow submission using an explicitly selected old Snapshot even after ordinary variable changes. Reject new submissions from older versions after FORGET, MARKER or full restoration. Retain running versions to completion. Users needing current values must recapture.

7. **Question 7 — D04 and D05, termination and RELEASE**
   Response (2026-11-24) — Develop the proposal in detail. Finalize termination exactly once from execution results and preserve it thereafter. A request alone cannot finalize cancellation. RELEASE during execution invalidates the external handle, requests cancellation and retains execution references. If stopping fails, retain resources, provide diagnostics and avoid detachment.

8. **Question 8 — D06 and D08, membership and waits**
   Response (2026-11-24) — Assign D06 to EXTENSION and enable it explicitly when otherwise using graphics alone. Keep -282 provisional for public use. Base D08 on input, I/O readiness, task termination and monotonic deadlines. Limit paint completion to capable backends.

9. **Question 9 — D07, usage conditions**
   Response (2026-11-24) — Set usage conditions first. Draft them in 1385 (Task Control 06-0, parent 1054), then decide whether additional measurements are necessary.

## 9. Recording decisions

Reflect section 8 responses in the decision record, detailed design and detailed plan. Distinguish decisions, deferrals and further verification conditions. Also separate original design reviews, assessments, adoption decisions and revised design. This work excludes changes to src/, tque or git and excludes measurements. Recording user decisions alone cannot establish clearance of all 1357 criteria or implementation completion.
