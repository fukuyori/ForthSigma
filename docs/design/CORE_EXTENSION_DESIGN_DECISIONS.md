# 613 — Detailed design decisions

English · [日本語](CORE_EXTENSION_DESIGN_DECISIONS.ja.md) · [Index](README.md)

Created on 2026-11-19

This record distinguishes existing user decisions, new proposals and review findings. Proposals awaiting implementation carry no user approval or validation by implication.

## Existing decisions

Retain the three vocabulary groups, restrict 652 to debug builds, preserve the normal execution loop, give physical keys a separate path, keep Windows input records, allow partial writes, keep PCM independent and measure the need for sound and drawing helpers. Preserving the loop means that the normal path must have no periodic per-instruction cancellation checks. Machine code may change. Lemon will assess the entry check, State layout, recovery checks and size separately after the changes (2026-11-24). See section 1 of the detailed design, the decisions in each plan and the user decisions below.

## Where to finalize each new proposal

| Proposal | Task | Prerequisites for adoption |
|---|---|---|
| extension / REQUIRE-EXTENSION and feature selection table | 1056 | Check loading rollback and retry, excluded configurations and ABI compatibility. |
| Prefer extension for HOST-OS | 1056, 1036 | Address R06. Decide the name, return value and behavior for unknown OSes and excluded builds. Moving it into the basic vocabulary requires another word for the end-to-end test. |
| Shared RuntimeServices and signal ownership | 900, 638 | Prototype nesting and compatibility with NS, audio waits and computation entry points. |
| New handles with type, generation and epoch | 900, 1050, 1053 | Check width, limits, stale cells at startup and restore, and exhaustion. |
| Display snapshots and rational scale and refresh rates | 1038 | Prototype information availability, coordinates and identifier lifetimes on each OS. |
| Explicit frame submit/query/wait | 1043 | Preserve SHOW behavior and verify support for physical presentation and terminal outcomes for dropped frames. |
| Prefer straight RGBA8 storage with temporary premultiplication for compositing | 1046 | Address R11. Compare separate image formats and check existing RGB, pixel reads, color keys, compositing and saving. |
| Compare native-only execution, cooperative jobs, continuations, independent VMs and processes | 1049 | Address R01 and R14. Keep the choice of an independent Forth VM open. Consider compatibility of a dedicated execution loop with current policy and prototype isolation and stopping. |
| Task cancellation without debug support | 1049, 1052 | Keep this independent of 652. The normal path must avoid periodic per-instruction cancellation checks. The user will judge entry checks, State layout, recovery and size individually from the resulting changes. |
| Reject full restoration with busy while new resources are active | 900, 1053 | Check stop procedures and interaction with existing file and block persistence rules. |
| Include a minimal shared internal implementation in 900 | 900 | Address R04. Extend the specification-only completion criteria while preserving 900 as PCM's sole direct dependency. |
| Capture snapshots explicitly and specify the revision on submission | 1049, 1053 | Address R03. Do not automatically track ordinary variable changes. Check data excluded from saves, host references and relocation. |
| Check permissions on static code, inline Ops and dynamic calls | 1049, 1053 | Address follow-up F01. Audit the minimum allowed set before prototyping. Reconsider the Forth VM if 1053 cannot establish isolation. |

## Review findings

Save the Claude Code findings separately. For each item, record how the design changed, how the proposal was revised or which implementation check must pass. Finishing review alone does not establish adoption or completion.

## Details settled in 1056 and 1036 on 2026-11-19

As described in the [vocabulary design](EXTENSION_GROUP_DESIGN.md), extension defaults to true and provides REQUIRE-EXTENSION and a separate EXTENSION vocabulary. HOST-OS now returns a string `( -- c-addr u )` in place of the proposed number. Each call copies the OS family from builtin.os.tag into dedicated logical memory. Images retain their magic value. Before loading, reject added built-ins and direct built-in Ops from all excluded groups. This tightens previous audio/graphics image loading rules. Record final checks in the implementation log and review findings and responses separately. Mac hardware task 1065 remained open. At the user's direction 1056 used completed task 1064 as its prerequisite.

## User decisions on 2026-11-24

Lemon made the following decisions. Final selection and public exposure remained deferred. These decisions did not clear all checks for 1357. The later rows record the progression from option B in 1384 to final acceptance in 1386.

| Topic | Decision |
|---|---|
| Q1, D01 — Improve W1 | Choose (b). Improve W1 and reassess it in 1384 (task control 04-0 under 1052). Task 1373 (04-A cancellation) requires 1384. The original W1 was not accepted unchanged. |
| Q2 — Mandatory condition on the normal path | Choose A. The only mandatory condition is to keep periodic per-instruction cancellation checks off the normal path. Lemon will assess other changes individually, including entry checks, State layout, recovery and size. Identical machine code is unnecessary. |
| Q3, D02 — Candidate for validation | Keep the restricted independent Forth VM as first choice. Defer selection and public exposure. Check open issues S02–S05 and the S04 alternative later. Return to the comparison if these fail. Some checks for 1357 remain open. |
| Q4 — Initial permissions | Exclude dynamic execution (EXECUTE, .execute, .local_execute, DEFER, DOES>), exceptions (CATCH/THROW), counted execution on workers (652 budgets, trace, profile, step), PAD and DO-family operations whose boundaries still need validation (DO, LOOP, +LOOP, I, J, LEAVE, UNLOOP). Decide separately when to enable each. Allow the BEGIN family. |
| Q5 — New VM or reuse | Start with a new VM for each task (Storage.allocate and State.init). Defer pooling and abbreviated initialization. |
| Q6, D03 — Old Snapshot | Permit explicit submission against an older Snapshot after ordinary variable changes. After FORGET, MARKER or full restoration, reject new submissions using old revisions. Keep running revisions until completion. Capture another snapshot for current values. |
| Q7, D04 and D05 — Termination and RELEASE | Develop the proposed rules. Actual execution fixes the terminal outcome once. A request alone cannot establish cancellation. RELEASE during execution invalidates the external handle, requests cancellation and retains the execution reference. If stopping fails, retain the resources, report the problem and do not detach. |
| Q8, D06 and D08 — Vocabulary and waits | Put D06 in EXTENSION and load it explicitly alongside graphics when needed. Leave -282 out of the public contract. D08 covers input, I/O readiness, task termination and monotonic deadlines. Paint completion requires backend support. |
| Q9, D07 — Operating conditions | On 2026-11-24 Lemon chose recommendation A for questions 1–8 in [section 10](../manual/TASK_CONTROL_USAGE_CONDITIONS.md). Use 1 worker, 128 MiB extra (breakdown in section 4), 16 ledger entries and at most 64 KiB per native call without a checkpoint. Target 10 ms from request to stop, 100 ms to reclamation, 60 Hz normally and at most 1 ms of main-thread management per pass. The normal path must avoid periodic per-instruction checks. Suggested limits on increases are 1% median and 2% p95 per single-VM workload, 10 ms median and 20 ms p95 for startup, both 256 KiB and 10% for executable size, and both 128 KiB and 10% for .text. Lemon assesses each case with generated-code changes even within these guidelines. These are targets only. Additional measurements followed later. Ask Lemon before each run. |
| Follow-up D01 — Code after 1384 | On 2026-11-24 Lemon chose B, accepting the revised code for integration into the main working tree and proceeding to cancellation in 1373. See [1384 section 4.4](../development/TASK_CONTROL_IMPL_1384.md). The normal path retains a thread-local lookup on executeWord entry, TaskCancelled checks during recovery in runOperations and CatchContext, and a lookup and one comparison in error reporting. There is no periodic per-instruction check. State layout matches the baseline. Lemon reserved final acceptance for 1386 (04-0b under 1052, dependent on 1384) after timing under D07 ([sections 7 and 8](../manual/TASK_CONTROL_USAGE_CONDITIONS.md)). Compare A/A′ with the entry check removed, reporting median and p95 by workload. Rework if increases exceed +1% median or +2% p95. Ask Lemon first. No timing was performed at this step. |
| Follow-up D01 — Final acceptance in 1386 | On 2026-11-24 Lemon accepted the normal-path changes from 1384 based on the [1386 measurements](../measurements/TASK_CONTROL_MEAS_1386.md). Relative to `35523f6` without W1, the largest median increase across 4 workloads was about +0.46% (+0.462%). Startup and size also met the guidelines. Layout effects (±3–4%) obscured the cost of the entry check. The INTERPRET B/A′ median increased by +2.329% (about +2.3%). This does not isolate layout or the check itself. Preserve inconclusive statistical findings and outstanding checks separately from user acceptance. Reduce interpreter lookups under optional follow-up 1388 only if needed. |
| Follow-up — Public API in 1379 | On 2026-11-24 Lemon chose recommendation A for questions 1–10 in [section 9 of the public API decision](TASK_CONTROL_PUBLIC_API_PROPOSAL.md#9-user-responses-2026-11-24). Use opaque one-cell IDs, separate ior and THROW, dedicated ior values -300 to -314 (-282 stays private), states 1–5 with a separate cancellation flag, an entry-name and byte-string ABI, TASK-SUBMIT with profile and stream, separate nonconsuming result and diagnostic words, a per-call array for TASK-WAIT-MANY, the TASK- prefix and three worker categories in HELP and the word reference. The initial version has no dedicated word to list worker permissions. Sections 2–6 specify values, stack effects and record layouts. Implementation and tests for 1379 are complete. See the [1379 implementation record](../development/TASK_CONTROL_IMPL_1379.md) for results. |
| Follow-up — TASK-WAIT-MANY paint waits | On 2026-11-24 Lemon defined kind=5, id=0 as the host's own native window (currently one). Any other id gives TASK-E-HANDLE (-300). Set arg0 to shown (one cell) from `GFX-WINDOW-FRAMES ( -- shown painted-through )`. A nonzero arg1 gives THROW -24. Tk, absence of a native window or builds without graphics give TASK-E-NO-CAPABILITY (-311). Keep id extensible to multiple displays and reserve arg1 for a two-cell target. |
| Follow-up — HELP output and language | On 2026-11-24 Lemon kept HELP in English. The worker line uses only `worker: allowed`, `worker: conditional (...)`, `worker: forbidden` or `worker: depends on definition` and appears only with EXTENSION and task support. Colon definitions show `worker: depends on definition`. Japanese descriptions appear in `docs/word-reference/WORD_REFERENCE.ja.md`. Both user manuals now describe HELP. |

Update on 2026-12-19. Issue #9 (commit 34b5c16) lifted the Q4 restriction on DO-family operations and allowed local variables holding cells, double cells, floating-point values and characters. Other restrictions remain. See the end of section 4 in [TASK_CONTROL_AUDIT_ALLOWED_SET.md](../reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md).

Sources include the [method decision and user answers](TASK_CONTROL_METHOD_DECISION.md) and prototype reports [1352](../development/TASK_CONTROL_PROTO_1352.md), [1353](../development/TASK_CONTROL_PROTO_1353.md), [1354](../development/TASK_CONTROL_PROTO_1354.md), [1355](../development/TASK_CONTROL_PROTO_1355.md) and [1356](../development/TASK_CONTROL_PROTO_1356.md). Partial evidence from prototypes cannot establish the feasibility of the integrated implementation or satisfaction of all stopping criteria.
