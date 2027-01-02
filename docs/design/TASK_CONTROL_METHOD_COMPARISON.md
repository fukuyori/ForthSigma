# Task Control 01-A — Comparison of approaches and adoption criteria

English · [日本語](TASK_CONTROL_METHOD_COMPARISON.ja.md) · [Index](README.md)

Created 2026-11-23 for 1348 (1049-A) under 1048.
Status — This document supports method selection. It does not record adoption, prototype acceptance or implementation completion.

Based on sections 2 and 5–13 of the [detailed plan](../plans/TASK_CONTROL_DETAILED_PLAN.md), this document compares approaches, tracks earlier reviews and identifies adoption conditions and follow-up decisions. Only this document was edited. The work covered source reading and static document checks, excluding execution tests, builds, speed and time measurements and changes to tque or Git. Task numbers and assignments follow detailed plan section 12.3. Live tque status was checked later.

## 1. Use cases and non-goals

The goal is for the main VM to submit computations and collect results, failures and completed cancellations while continuing to control input, rendering, I/O and sound. The following scenarios and acceptance conditions are proposals awaiting execution evidence (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:14` and `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:18`).

| Use case | Continuing main work | Work passed to the job | Evaluation criteria |
|---|---|---|---|
| Game pathfinding and map generation | Input, rendering and request replacement | Compute from copied terrain, starting position and other data | Never apply stale results to a new screen. Main continues after cancellation requests |
| TUI search and aggregation | Input, list display and result retrieval | Search and aggregate an input buffer | Bound large results and allow status and result retrieval again even after notification loss |
| Coordinating I/O and computation | I/O from 639, output draining and input processing | Permitted computation on data already read | Keep draining I/O while awaiting computation. Distinguish I/O completion from task termination |

Proposed non-goals for the initial version follow (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:24`, `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:129` and “Conditions to address in design” in `docs/plans/TASK_CONTROL_PLAN.md`).

- Safely running arbitrary existing Forth programs in parallel unchanged.
- Moving, saving and resuming continuations from arbitrary positions in the main VM. Continuations remain an option for comparison without being mandatory.
- A security boundary against hostile code, preemptive switching or hard real-time guarantees.
- Guaranteed interruption of arbitrary synchronous OS calls within a deadline.
- Worker access to input, UI, audio, main files, SYSTEM, synchronous OS waits, compilation, dictionary changes, task submission or synchronous waits between tasks.
- Direct transfer of main VM addresses, execution tokens or resource IDs, or automatic synchronization of variable changes.

The proposed initial scope for a restricted independent VM copies input bytes to a predefined entry, computes there and collects validated result bytes by copying. The candidate entry ABI `( input-addr input-len -- output-addr output-len )` is internal to workers. Public TASK word stack effects are a separate question. The scope excludes an API for REPL-like interpretation of arbitrary source (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:131` and `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:145`).

## 2. Boundaries evident in the current implementation

| Observation | Evidence | Implication |
|---|---|---|
| Debug conditions select the counting path. The normal path uses `counted=false` | `src/forth.zig:1877` and `src/forth.zig:1878`. The 652 `charge` function is also conditional on debug (`src/core/execution_control.zig:26`) | Do not substitute 652 for cancellation or continuation resumption in normal builds |
| Local variables also hold execution position | `runOperations` uses `running` (`src/forth.zig:1882`). The loop uses `pc` and `end_pc` (`src/forth.zig:1932` and `src/forth.zig:1933`) | Saving State stacks alone cannot capture a continuation at an arbitrary position |
| `halted` is Boolean and the loop contains code that restores CATCH and pushes 0 | `src/forth.zig:286`, `src/forth.zig:1940`, `src/forth.zig:1949` and `src/forth.zig:1951` | Never reuse it as a shared cancellation marker |
| Some sites exclude Quit and StepLimit from CATCH | `src/forth.zig:1898` and `src/core/words_system.zig:124` | Adding a cancellation error requires auditing both paths and reentry |
| Storage holds slices for memory, stacks, frames and more. State.init installs supplied regions | `src/forth.zig:147` and `src/forth.zig:483` | Copying State by value provides no isolation. Construct it afresh with dedicated Storage and Writer |
| preflight checks matching m/l and builtin_count, builtin correspondence and dictionary, code and heap capacities | `src/core/image_restore_plan.zig:35`, `src/core/image_restore_plan.zig:36`, `src/core/image_restore_plan.zig:46` and `src/core/image_restore_plan.zig:50` | Larger Storage alone cannot restore an existing image |
| Restoration performs specialization and inlining and reconstructs relocation records | `src/core/image_restore.zig:86`, `src/core/image_restore.zig:87` and `src/core/image_restore.zig:107` | Permission checks must cover restored and expanded code |
| restoreFresh takes a path that skips clearing | `src/core/image_restore.zig:23` and `src/core/image_restore.zig:51` | Requires newly zero-initialized Storage. Never use directly on previously used regions |
| Restoration reaches image release, physical key reset and Tcl reference disposal | `src/core/image_restore.zig:103`, `src/core/image_restore.zig:104`, `src/core/image_restore.zig:105` and `src/core/image_restore.zig:106` | Audit safety in workers including dedicated Writer and fresh State |

A table of immediate State fields cannot establish the safety of internal pointers, host references or module variables. The existing audit table proposes initialization policy. Recursive auditing is separate (`docs/reviews/CORE_EXTENSION_WORKER_STATE_AUDIT.md:4` and `docs/reviews/CORE_EXTENSION_WORKER_STATE_AUDIT.md:6`). This document does not recount totals from detailed plan sections 2.2 and 2.3 or quote them as current counts.

## 3. Comparing approaches

This design comparison follows section 4 of the detailed plan and section 11.1 of the detailed design. Responsiveness, costs and ability to stop were open at this stage. (The independent VM was verified later. The user omitted checks for other approaches on 2026-12-31 after adopting the independent VM and passing acceptance tests.) Pre-prototype expectations carry no performance guarantee. For comparison the author places cooperative jobs and continuations on the main execution thread and Zig jobs and independent VMs on separate worker threads. Neither section 4 of the detailed plan nor section 11.1 of the detailed design fully specifies this placement (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:110`–`119` and `docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:773`–`779`). At this stage it was a comparison assumption with adoption and feasibility still open.

### 3.1 Responsiveness, stopping and isolation

| Approach | Requirements for responsiveness | Effect of blocking | Stopping method | Isolation |
|---|---|---|---|---|
| Zig jobs only | Separate job bodies from main and bound submission and collection work | Avoiding synchronous main waits can confine blocking to the job. It might still occupy a worker slot or shared lock (hypothesis) | Cancel at checkpoints in the job and collect after safe return. Native code without checkpoints has no stop guarantee | Only main executes Forth. Copy inputs and results and audit shared Zig references. No OS isolation boundary |
| Cooperative jobs | The application divides work into small units that return to main each time | Long computations or synchronous I/O prevent return and stall input and rendering | Skip the next unit. The running unit must return voluntarily | Share VM and dictionary. The application manages job state and resource ownership |
| Save and resume continuations | Yield at a savable boundary and return waiting to the host | Native calls that cannot yield and synchronous OS waits stall main | Define cancellation and cleanup for saved continuations. Return to a safe boundary during execution | Per-continuation stacks alone are insufficient. Shared dictionaries, logical memory, exceptions and resources need explicit boundaries |
| Restricted independent Forth VM | Execute on a dedicated worker and bound main submission, result retrieval and Snapshot capture | Reject unauthorized synchronous I/O. Permitting native code without checkpoints can prevent worker stop and collection | A dedicated debug-independent execution path checks a task-specific cancellation marker. Bypass CATCH and collect only after stop completes | Requires dedicated State/Storage/Writer, word permission checks and a shared-state reachability audit. Same-process execution offers no security boundary |
| Separate process | Send computation to a child and handle IPC sends, receives, draining and collection asynchronously in main | Synchronous IPC or an undrained full pipe may also stall main (hypothesis). Distinguish child stop from end of output | Design termination requests, forced process termination when necessary and collection of exit status and streams. Integration checks with 643 were omitted by user decision on 2026-12-31 after the independent VM was adopted and passed acceptance | Separate address spaces are proposed. Inherited handles, files and child privileges still need safeguards |

Sources include `docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:773`–`777`, `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:110`–`119` and `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:234`–`249`. Specific implementation effects in this and the next table are design estimates. The user omitted verification on 2026-12-31 after the independent VM was adopted and passed acceptance.

### 3.2 Initialization, transfer costs and implementation scope

| Approach | Estimating initialization and transfer costs (no measurements yet) | Scope expressible in Forth | Proposed impact on existing code (verification omitted) |
|---|---|---|---|
| Zig jobs only | List job records, queues and owned input/result buffers. Calculate allocation and copy bytes. Later measure submission, cancellation checks, stopping and collection separately | Forth handles submission and collection. Computation is limited to registered Zig jobs | May avoid changing the Forth loop. Add job registration, queues, notifications, cancellation points and limits |
| Cooperative jobs | Calculate intermediate application state and queue storage. The proposal avoids Snapshot transfer. Later check occupancy and fairness for each work unit size | Forth computations with explicit return points and intermediate state. No automatic splitting of arbitrary long words | Add a scheduler, job state and calling convention. Avoids saving VM continuations but requires application-level subdivision |
| Save and resume continuations | List stacks, execution position, CATCH, locals and native boundaries. Calculate saved, copied and retained resources. Later measure saving, restoration and switching separately | Computation that waits and resumes at defined savable boundaries. The user omitted verification of arbitrary saves across Zig calls on 2026-12-31 after adoption and acceptance of the independent VM | Affects execution loops, exception recovery, native call contracts and consistency with dictionary changes. Saving State alone is insufficient |
| Restricted independent Forth VM | Calculate State and Storage, Snapshot, input, results, diagnostics and restoration workspace separately. Record saved bytes, relocation work and expanded code size. Later measure capture, initialization, restoration, permission checks, transfer and collection separately | Audited arithmetic, comparisons, branches, loops, stack operations and worker-local memory. The first prototype may reject EXECUTE/CATCH/THROW | Proposes W1's dedicated comptime path, entry selection, cancellation bypass, permission checks, Snapshot and dedicated Writer. Whether generated main code remained unchanged was checked later |
| Separate process | Separate executable, dictionary image, input, result, IPC buffers and child memory to calculate transfer and retention. Later measure child startup, loading, IPC, stopping, output draining and collection separately | Forth defined by the dictionary and API available to the child. Parent VM xt and addresses are inaccessible directly. Permitted child words and privileges remain open | Determine reusable parts of 643 and add child startup conventions, dictionary transfer format, IPC and abnormal exit and collection contracts. May isolate changes from the parent's normal Forth loop |

Cost criteria come from section 14 of the detailed plan. Assign size comparisons without timing to 1355 and speed and timing measurements after user confirmation to 1356. This document measures neither and gives no size or speed ranking. Establish common usage conditions and acceptance thresholds before seeing results. Separate Snapshot capture from normal operation. Record OS, Zig version, optimization, inputs, executable and source identity, cold and reuse conditions, repetitions and raw data. Observed maxima imply no guaranteed upper bound (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:445`–`464`).

## 4. Original reviews and responses

R numbers appear in the original first review headings. F numbers are tracking IDs added in the response record and absent from the original follow-up (`docs/reviews/CORE_EXTENSION_REVIEW_RESPONSE.md:45`). The table identifies sources and summarizes findings. Keep originals, assessments, decisions and design changes distinct. Documentation changes alone cannot establish implementation acceptance (`:56` and `docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md:31`).

| ID and severity | Source and summary | Response and design changes | Remaining evidence and owner |
|---|---|---|---|
| R01 — Critical | `docs/reviews/CORE_EXTENSION_CLAUDE_REVIEW.md:55`–`70`. Forth workers without debug lack cancellation. Reusing halted is inappropriate | `docs/reviews/CORE_EXTENSION_REVIEW_RESPONSE.md:14`. Detailed design 11.4 and detailed plan sections 9 and 9.1 compare dedicated paths and alternatives. Documentation addressed. Adoption and verification followed later | Check reentry and failure propagation in 1349, W1 cancellation in 1352, generated code in 1355 and cost in 1356. The user decides normal loop policy in 1357. Implementation belongs to 1373 and 1375 |
| R02 — Critical | `docs/reviews/CORE_EXTENSION_CLAUDE_REVIEW.md:72`–`94`. Separate State/Storage alone cannot isolate host references and shared variables | `docs/reviews/CORE_EXTENSION_REVIEW_RESPONSE.md:15`. Audit table `:6` and `:14` propose fresh construction and a dedicated Writer, reflected in detailed plan sections 6 and 7. Recursive audit and isolation verification followed later | Audit prototype reachability in 1350 and 1351. Check minimal isolation in 1353, recursive audit in 1358, permissions in 1360 and reuse after success, failure and cancellation in 1362 |
| R03 — High | `docs/reviews/CORE_EXTENSION_CLAUDE_REVIEW.md:96`–`111`. Dictionary generation misses ordinary variable updates. Snapshot semantics and cost remain open | `docs/reviews/CORE_EXTENSION_REVIEW_RESPONSE.md:16`, decision record `:26` and detailed plan section 7 propose explicit capture and retention of the submitted version. No duplication of all logical memory or continuations | Check saved range, entry and restoration in 1354, costs in 1356 and method selection in 1357. Specify Snapshot and transfer in 1359 and 1361. Finalize invalidation after dictionary changes in D03 |
| F01 — High | `docs/reviews/CORE_EXTENSION_CLAUDE_FOLLOWUP.md:22`–`31`. Checking only entry and dynamic calls misses static calls, direct builtin Ops and inlining | See `docs/reviews/CORE_EXTENSION_REVIEW_RESPONSE.md:49` for ID mapping. Detailed design `:804`, audit table `:196` and detailed plan section 7.2 propose reachability traversal and dedicated runtime checks. Bypass prevention remains unproven | Check expanded Ops and the minimal allowed set in 1351, dynamic reentry in 1349, rejection tests in 1353 and full validation in 1360. Null callbacks alone cannot establish prohibition |
| F02 — Supplement to adoption criteria | `docs/reviews/CORE_EXTENSION_CLAUDE_FOLLOWUP.md:40`. Proposes a minimal reachability audit before the 1049 prototype and recording conditions for returning to native jobs (a) if the subsequent 1053 audit fails | See `docs/reviews/CORE_EXTENSION_REVIEW_RESPONSE.md:50` for ID mapping. Detailed design `:781` explicitly requires halting Forth VM exposure if 1053 isolation or stop tests fail, returning to native jobs only or a separate process and revisiting the 1049 decision. Detailed plan `:325`–`326` also specifies pre-prototype audit and reassessment | Require 1349–1351 before prototyping and record a conditional decision in 1357. If isolation or stopping fails in 1358, 1360, 1362 or related tasks, halt Forth VM exposure, return to native jobs only or a separate process and reconsider the 1049 choice. No automatic adoption of alternatives |
| F03 — Medium | `docs/reviews/CORE_EXTENSION_CLAUDE_FOLLOWUP.md:54`–`57`. addresses is reconstructed. Check Storage capacity and preflight validation | See `docs/reviews/CORE_EXTENSION_REVIEW_RESPONSE.md:51` for ID mapping. Reflected in audit table `:15` and `:51` and detailed design `:810`. Current sources also show m/l and builtin matching, heap capacity and addresses reconstruction (section 2) | Worker restoration, mismatch rejection and reuse were open at this stage. Restoration and mismatch rejection were tested later. Reuse checks were omitted by user decision on 2026-12-31 when VM reuse was deferred. Verify in 1354, 1359 and 1362, including restoreFresh's requirement for fresh storage |

Detailed design section 11.3 proposes using only a recaptured version for new submissions after variable updates (`docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:812`). Detailed plan section 7.1 proposes ignoring ordinary variable changes after capture (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:184`–`187`). The conditions for continued use of older versions need resolution. Explicit capture alone does not make the specifications equivalent. Under D03, tasks 1357 and 1359 must distinguish mandatory recapture, detectable structural dictionary changes and explicit version choice by the application.

## 5. Adoption and stopping criteria

### 5.1 Decision sequence

1. Before adoption specify use cases, input and result sizes, parallelism, tolerable Snapshot capture conditions and response, cancellation and collection thresholds. Values remain open.
2. Audit minimal allowed words, static and dynamic targets, Writer and shared module state in 1349–1351. Audit every path before running it concurrently.
3. Prototype cancellation, minimal isolation and Snapshot in 1352–1354. Verify rejection even in phases where dynamic calls are forbidden.
4. Show generated code and size differences in 1355. W1 may preserve the normal loop body, but entry branches and executable size may change. Measurements in 1356 require separate user confirmation.
5. In 1357 list alternatives, lost use cases, pending checks and conditions for revoking adoption. Record the user's decision and review responses.
6. Complete the main audit in 1053, implementation in 1050–1052 and integration, configuration and OS checks in 1054. Method selection alone cannot complete 1048.

Sources include `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:261`–`271`, `:314`–`326`, `:403`–`406` and `:479`–`491`. Method selection remains with 1357.

### 5.2 Stopping criteria in detailed plan section 4.1

Halt adoption of the restricted independent Forth VM if any condition below applies. Outstanding conditions cannot count as passes. The criteria come from `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:121`–`127`.

| ID | Condition stopping adoption | Evidence required | Main tasks |
|---|---|---|---|
| S01 | Cannot cancel an infinite loop with debug=false | Stop BEGIN AGAIN and collect after distinguishing the request from completed stop | 1352, 1373, 1375 |
| S02 | Nested EXECUTE/CATCH or inlining can escape to the normal path and bypass cancellation or permission checks | Check reentry context, failure propagation, direct Ops and expanded Ops. Reliably reject prohibited features | 1349, 1351–1353, 1360 |
| S03 | Interference with main memory, output, input, images, audio, files or signal ownership | Verify dedicated State/Storage/Writer, inaccessibility of shared state and isolation during modification and failure | 1350, 1351, 1353, 1358, 1360 |
| S04 | Referents are freed before result collection or VM reuse retains previous state | Retain VM and Snapshot until result copying finishes. Verify consecutive execution after success, failure and cancellation | 1353, 1354, 1361, 1362, 1367, 1376 |
| S05 | Startup, copying or stopping costs violate pre-adoption usage conditions | Compare size, transfer and timing evidence against prior thresholds. Observations provide no guaranteed upper bounds | 1355, 1356, 1357 (D07) |

If isolation or cancellation fails, reassess native jobs only and separate processes and revisit which use cases a cooperative approach can meet. Apply equivalent ownership, collection and response requirements to alternatives. Rejecting the independent VM alone cannot qualify another method (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:117`–`119`).

### 5.3 Common conditions before public exposure

- Treat state and results as authoritative and recover from coalesced, lost or failed notifications. Finalize termination exactly once and reject full capacity, stale IDs, different owners and generation exhaustion.
- Only the owning host thread updates the ledger. Workers must never modify the existing ResourceTable directly. Define lifetimes for inputs, results, diagnostics, Snapshot and cancellation markers.
- When stopping fails, retain shared referents. Forced thread termination cannot count as success. Separate cleanup and diagnostics for independent children, audio and terminals.
- Test combined waits before and after registration, during removal and with simultaneous readiness. Prevent any input, I/O or completion source from monopolizing processing. Distinguish rendering completion, physical presentation and unsupported backends.
- Check builds without debug, word group exclusions, representative combinations and existing single-VM behavior. Separate reproducible fake-clock and fake-wake tests from real OS tests. Cross-compilation alone cannot pass hardware acceptance.

These requirements come from detailed plan sections 6, 8, 10 and 13. This work supplies no acceptance results (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:165`, `:215`–`230`, `:275`–`290` and `:425`–`443`). For the earlier review's note on failure to stop, see `docs/reviews/CORE_EXTENSION_REVIEW_RESPONSE.md:52`.

## 6. Open decisions and responsible tasks

IDs follow detailed plan section 15. Task mapping follows section 12.3. Parentheses identify tasks supplying evidence. Their start and completion status at drafting was checked later.

| ID | Open question | Decision tasks | Evidence needed |
|---|---|---|---|
| D01 | Dedicated execution path and meaning of “leave the normal loop unchanged” | 1357 (1049, user decision) | Reentry audit in 1349, W1 in 1352, generated code in 1355 and cost in 1356. Explain coexistence with debug features and rejection rules |
| D02 | Approach, initial phase and conditions for reverting to alternatives | 1357 (1049) | This comparison, prototypes, stopping criteria, use case coverage and review assessment. Include whether Forth computation is required |
| D03 | Snapshot scope, entry resolution, invalidation on dictionary changes and version retention during execution | 1357, 1359 (1049, 1053) | Restoration and relocation checks in 1354. Define old-version reuse and mandatory recapture without automatic tracking of ordinary variables |
| D04 | Precedence in races between completion, failure and cancellation | 1363, 1373 (1050, 1052) | Exactly-once termination and reproducible race tests. Verify implementation in 1367 and 1376 |
| D05 | RELEASE, owner exit, execution references, cancellation and collection responsibilities | 1363, 1364, 1374, 1375 (1050, 1052) | Release during execution, result disposal, detachment and retention on failure to stop. Lifetime checks in 1362 and 1376 |
| D06 | Word group, handle width, records, public words, errors and ABI | 1357, 1363–1365, 1379 (1049, 1050, 1054) | EXTENSION proposal, need for standalone graphics, limits and representation width, English/Japanese HELP and full word reference. Configuration checks in 1378 and 1381 |
| D07 | Worker count, limits for ledger, queue, input, results, diagnostics and Snapshot, cancellation deadline and acceptance thresholds | 1357, 1363–1366, 1375 (1049, 1050, 1052) | Define usage conditions first, then evaluate evidence from 1355 and 1356. Include diagnostics for capacity, backpressure and inability to collect |
| D08 | Initial combined wait targets, rendering capability and fairness | 1368–1371 (1051) | Start with input, I/O, task termination and deadlines. Define rendering target numbers, capabilities and close termination. Check races in 1372 |

After method selection, work remains on recursive auditing in 1358, permission checks in 1360, reuse in 1362, state, waits and collection in 1050–1052, and documentation, integration, configuration and OS checks in 1379–1383. Windows and Linux (WSL) hardware checks belong to 1382 and macOS hardware checks to 1383. This document preparation excluded those checks (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:407`–`414`).

No third-party implementation code was imported. For later adoption, check primary sources and licenses and record provenance (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:481`).

## Appendix A. Inspection and counting commands

PowerShell ran from the repository root without consulting external data or other repositories. The commands below retrieved original document line numbers. Section 2 separately lists current source locations, preserving historical source line numbers in the original reviews.

```powershell
$p = 'docs/reviews/CORE_EXTENSION_CLAUDE_REVIEW.md'
$a = Get-Content $p
for ($i = 55; $i -le 111; $i++) { "${p}:${i}:$($a[$i-1])" }
rg -n 'executeOperations|fn runOperations|StepLimit|halted|pub const Storage|pub fn init' src/forth.zig
rg -n 'Quit|StepLimit|handleError' src/core/words_system.zig
rg -n 'restoreFresh|preflight|addresses|image_generation' src/core/image_restore.zig
rg -n 'addresses|間接呼出し' docs/reviews/CORE_EXTENSION_WORKER_STATE_AUDIT.md
```

The following commands counted rows in the method, review, stopping criteria and open decision tables of the Japanese original. They limit the search to text before the appendix to exclude code strings in the appendix.

```powershell
$body = (Get-Content docs/design/TASK_CONTROL_METHOD_COMPARISON.md -Raw) -split '## 付録A\.' | Select-Object -First 1
[ordered]@{
    MethodRows = ([regex]::Matches($body, '(?m)^\| (Zigジョブ限定|協調ジョブ|継続の保存再開|制限付き独立Forth VM|独立プロセス) \|')).Count
    ReviewRows = ([regex]::Matches($body, '(?m)^\| (R0[1-3]|F0[1-3])・')).Count
    StopRows = ([regex]::Matches($body, '(?m)^\| S0[1-5] \|')).Count
    DecisionRows = ([regex]::Matches($body, '(?m)^\| D0[1-8] \|')).Count
}
```

The results were MethodRows = 10 (5 approaches divided between 2 tables by comparison dimension), ReviewRows = 6, StopRows = 5 and DecisionRows = 8. This count excludes State, Writer, module variables and reentry sites and cannot substitute for their audit.
