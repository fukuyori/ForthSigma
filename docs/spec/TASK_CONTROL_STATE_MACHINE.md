# Task Control 02-A — State machine specification (1363)

English · [日本語](TASK_CONTROL_STATE_MACHINE.ja.md) · [Index](README.md)

Created 2026-11-24 by Roku for 1363 under 1048.

## 1. Purpose and basis

This specification guides subsequent implementation following D04 and D05 in question 7. The user decided to finalize termination exactly once from the execution result and keep it immutable. A request alone cannot establish cancellation. RELEASE during execution invalidates the external handle, requests cancellation and retains execution references. Failure to stop requires retention and diagnostics. Detachment is prohibited (`docs/design/TASK_CONTROL_METHOD_DECISION.md:186`–`187` and `docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md:49`). Method selection, public exposure and implementation verification remain separate (`docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md:39` and `:45`).

Requirements here specify task 1363 behavior. References identify existing implementation details separately from planned behavior. SUBMIT, STATE, CANCEL, WAIT, RESULT and RELEASE name operations. Public word names with `TASK-` prefixes are candidates. Public names, numeric representation, stack effects and handle representation in Forth cells remain open. Existing API proposals also describe candidates (`docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:787`–`796` and `src/core/runtime_base.zig:63`–`66`).

### Scope of evidence

| Source | Requirements carried forward and limits of evidence |
|---|---|
| Detailed plan | Assumes a host-owned ledger, copied inputs, result ownership and wake after completion publication (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:167`–`179`). The starting points for state, cancellation and lifetime appear at `:213`–`245` |
| Allowed-set audit | Submission conditions outside the state machine include rejection of dynamic execution and exceptions and runtime safeguards required even after static validation (`docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md:510`–`536`) |
| Reentry audit | Normal error recovery must never absorb cancellation (`docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md:105`–`118`) |
| Shared state audit | Ledger state alone cannot guarantee isolation during callbacks, restoration or initialization (`docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md:562`–`598`) |
| 1352 | Partial evidence of dedicated cancellation. TaskManager, transfer and resource ownership remain incomplete. Retain token lifetime requirements and limits on native stop bounds (`docs/development/TASK_CONTROL_PROTO_1352.md:17`–`18` and `:38`–`44`) |
| 1353 | Prototype frees the VM after result copying and join. Production collection after cancellation was verified later in implementation tests (`src/tests/task_job_test.zig` and `src/tests/task_reap_reproduction_host_test.zig`) rather than this prototype (`docs/development/TASK_CONTROL_PROTO_1353.md:33` and `:76`–`83`) |
| 1354 | restore alone cannot remove residual state. Retain the prohibition on release before stop and result copying and the lifetime rules for Snapshot and Plan (`docs/development/TASK_CONTROL_PROTO_1354.md:58` and `:65`–`69`) |
| 1355 | Normal-path instruction identity remains unproven. Worker periodic checks occupy a separate instance. This specification grants no approval for normal-path changes (`docs/development/TASK_CONTROL_PROTO_1355.md:7`–`9`) |
| 1356 | Measurements exclude TaskManager, queues, transfer, notification and collection. The check interval guarantees no stop time (`docs/development/TASK_CONTROL_PROTO_1356.md:63` and `:220`–`222`) |
| State audit and detailed design section 11 | Retain fresh Storage, State.init, a dedicated Writer and the ban on copying State by value. A direct field table alone cannot complete recursive auditing (`docs/reviews/CORE_EXTENSION_WORKER_STATE_AUDIT.md:4`–`8` and `docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:802`–`812`) |

References use line numbers at drafting. Source locations in prototype reports document those prototypes and supply no evidence of execution in the current checkout. This work consulted only repository sources and documents, with no tque operations, source or Git changes, builds, tests or measurements. Task mapping follows 1363 and 1367 in the detailed plan (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:403`–`405`).

## 2. States and separate management information

The initial version defines the following states for computation tasks. Starting from the existing created, runnable/queued, running and waiting proposal, keep created internal and omit waiting from public execution states (original proposal `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:215`–`217` and `docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:785`). WAIT registers a caller's wait without changing the target task to waiting.

| Internal state | Meaning | Public state through a valid external handle |
|---|---|---|
| created | Preparing input copying, validation and reservations in the ledger and queue | Hidden. SUBMIT has yet to succeed |
| queued | Submission accepted, awaiting handoff to execution | Queued |
| running | Executor has acquired the job and handles pre-start validation, execution and sealing of completion data | Running |
| succeeded | Normal return and required result copying have been finalized as successful | Succeeded |
| failed | An execution failure other than cancellation has been finalized | Failed |
| cancelled | The host exclusively removed an unstarted waiting item or the executor returned a dedicated cancellation result | Cancelled |

Terminal states are succeeded, failed and cancelled. Invalid handle after RELEASE, collection in progress, collected and unable to stop are separate conditions. Distinguish terminal state from physical stop and completed collection.

Maintain the following information independently of state.

- `cancel_requested` — Store it in a task-specific atomic cancellation token shared with the worker and keep a copy in the host ledger. Workers never read the ledger copy. As in current Cancellation, requests use release store and checks use acquire load (`src/core/runtime_base.zig:52`–`60`). Latch only from false to true. Never reset during execution or share this marker with Runtime-wide shutdown (ownership rationale `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:174`–`175`).
- External handle validity, owner, internal task identifier, Snapshot version and owning references to inputs, results and diagnostics.
- Internal references held by the queue, executor, completion area, wait registrations and copies in progress, plus stop confirmation and collection progress.
- Sealed execution result and acknowledgment of receipt. Never infer execution results from request markers or notification counts.

In the initial version, copying a handle value creates no independent external owning reference. RELEASE invalidates all subsequent external operations on that ID. This specification introduces no operation to create multiple external owning references. Manage internal wait and execution references separately.

## 3. State transitions and terminal finalization

| From | Event or condition | To | Required work |
|---|---|---|---|
| Absent | SUBMIT starts | created | Make an owned input copy. Check entry, Snapshot and permissions |
| created | Ledger and queue registration both succeed | queued | Publish at one acceptance boundary. Return a handle only after success |
| created | Validation, allocation or registration fails, or owner exits | Discard without publication | Roll back partial acquisitions. Leave caller input ownership unchanged. Create no failed public task |
| queued | Executor acquires the job | running | Atomically transfer the queue reference to the executor, mutually exclusive with host removal. Check pending requests before entry execution |
| queued | Host successfully removes a waiting item due to CANCEL, RELEASE or owner exit | cancelled | Latch the request, seal unstarted cancellation data and finalize once. Release the corresponding input and Snapshot references |
| running | CANCEL, nonterminal RELEASE or owner exit (including worker acquisition winning the race) | Unchanged | Set the atomic request marker and wake as necessary. Create no terminal state here |
| running | Normal return and successful required result copying | succeeded | Owning host accepts the sealed success report and finalizes once |
| running | Dedicated cancellation result | cancelled | Owning host accepts the sealed cancellation report and finalizes once |
| running | Other execution error | failed | Owning host accepts the sealed failure report and finalizes once |
| Terminal | CANCEL, RELEASE, duplicate completion notification or collection | Same terminal state | Never change the result to another terminal state. Update only external validity and collection progress |

While queued, host removal and worker acquisition compete atomically for exclusive ownership. If the host wins, it knows execution never began and can finalize cancelled without replacing an actual result on a request marker alone. Publish termination on the next main turn and within 10 ms of the request. Release the corresponding input and Snapshot references without waiting for execution to start. Owner exit and RELEASE while queued use the same path. If the worker wins, follow running request rules and the actual return result. Removing an item from the queue alone is insufficient. Verify removal, finalize termination and release references ([usage conditions sections 5 and 10 question 5](../manual/TASK_CONTROL_USAGE_CONDITIONS.md#5-proposed-native-workload-and-cancellation-limits), [decision record questions 7 and 9](../design/CORE_EXTENSION_DESIGN_DECISIONS.md#user-decisions-on-2026-11-24)).

Current `runtime_base.zig` lacks a task queue and TaskManager. The acquisition race and terminal publication above specify follow-up implementation. Existing Cancellation and ResourceTable contracts provide no evidence of an implemented queue.

Task 1366 must define transitions on queue expiry and the terminal representation of expiry or retryable failure. Following usage conditions section 3 and section 10 question 2, enforce maximum queue times of 50 ms for G1, 100 ms for G2 and T1 and 200 ms for I1. Never leave tasks silently waiting indefinitely. Task 1366 also specifies acquisition mutually exclusive with worker receipt and deadline storage, checks and publication. Keep these deadlines separate from WAIT's own deadline and make expiry identifiable through public state and diagnostics ([usage conditions section 3](../manual/TASK_CONTROL_USAGE_CONDITIONS.md#3-proposed-conditions-by-use-case)).

The following procedure finalizes tasks acquired by the executor. For unstarted tasks removed by the host, also seal content before visibility and notification and finalize once on the host.

1. The executor retains the VM return result and moves results and diagnostics into owned buffers. If copying or output checks required for success fail, prepare a failure report before publishing any success.
2. Seal completion data as immutable, then release-store the publication marker in the shared completion area. The owning host must acquire-load that marker and confirm publication before reading contents. Wake only after publication. This specification establishes the order now, leaving no decision for 1366. Use a marker separate from the cancellation token. Current Cancellation release/acquire synchronizes cancellation requests only (`src/core/runtime_base.zig:52`–`60`). Notification alone cannot establish completion. The existing plan also requires wake after publication (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:177`–`179` and `:223`).
3. The owning host checks the internal identifier and report association and finalizes state, result and diagnostics together only if still nonterminal. Workers never update ResourceTable directly (`src/core/runtime_base.zig:70` and `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:169`).
4. Normal return means success, a dedicated cancellation result means cancellation and any other result means failure. Even a true request marker at finalization cannot change a normal return to cancellation. Normal return before a checkpoint succeeds.
5. Repeated reports or notifications after finalization never overwrite the result. Identical notifications only prompt rechecking. Diagnose conflicting completion reports as internal inconsistencies.

Use the single result returned from the execution boundary to determine precedence between failure and cancellation. Request timing does not decide it. A request following return with another error cannot change that failure. Retain cleanup errors after cancellation as collection diagnostics without changing cancelled termination. Task 1365 selects primary and secondary diagnostics for multiple execution errors (handoff basis `docs/design/TASK_CONTROL_METHOD_DECISION.md:121`).

## 4. Operation contracts by state

These meanings apply after passing owner, kind and generation checks. Reject failed checks without side effects regardless of state. SUBMIT creates a task without targeting an existing ID. It cannot resubmit an existing task.

| Operation | created (internal only) | queued | running | Terminal |
|---|---|---|---|---|
| SUBMIT | Continue preparation. Prevent duplicate acceptance | Cannot resubmit an existing task | Same | Same. Rerun with a new SUBMIT |
| STATE | Externally inaccessible | Return queued and request marker without consumption | Return running and request marker without consumption | Return final state, request marker, result size and related data without consumption |
| CANCEL | Externally inaccessible | Latch request and finalize cancellation by host removal. Apply running rules if worker acquisition wins | Latch request and wake | Accept as already terminal and leave state, request marker and result unchanged |
| WAIT | Externally inaccessible | Register a wait for termination | Register a wait for termination | Return finalized termination immediately |
| RESULT | Externally inaccessible | Return incomplete without copying | Return incomplete without copying | Copy available results. For failure or cancellation distinguish terminal kind and diagnostics from successful results |
| RELEASE | Abort preparation via internal rollback | Invalidate external ID and request cancellation. On host removal finalize cancellation and release corresponding references. If the worker wins retain execution references | Invalidate external ID, request cancellation and retain execution references | Invalidate external ID. Keep termination unchanged and discard only after references are gone and collection conditions hold |
| Owner exit | Roll back unpublished work | Stop new submissions and invalidate external IDs. Cancel and collect through host removal or follow running rules if the worker wins | Stop new submissions and handle external ID invalidation, requests and collection. Retain responsibility through stop confirmation | Preserve terminal state and collect waits, results and owned resources |

Repeated cancellation requests are idempotent. Successful CANCEL means acceptance of the request. Stop completion requires separate confirmation. Reject repeated RELEASE of the same ID as stale.

WAIT expiry is a caller wait result and never fails or cancels the task. Interrupting the waiter is also distinct from cancelling the target. Registration including combined waits and UI responsiveness passes to 1368 and later tasks (existing contract `docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:792` and `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:348`).

RESULT is nonconsuming and repeatable with a valid handle. For a short caller buffer return the required size, avoid committing partial copies and retain the stored result. Failure of a RESULT call cannot change the terminal state to failed. Distinguish this from internal result buffer overflow (starting point `docs/plans/TASK_CONTROL_DETAILED_PLAN.md:222` and `docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:793`).

## 5. RELEASE, owner exit and failure to stop

### 5.1 External invalidation and internal lifetime

Reject subsequent external operations at the RELEASE acceptance boundary. Serialize external operations on the same host thread around this point. Accept worker completion reports only through the internal path. With 1 host thread, remaining WAIT operations at this point are limited to nonblocking or combined wait registrations. Report “target external reference released” to registered WAIT operations and remove their registrations. This leaves the target task's cancellation outcome open. If WAIT already received termination, preserve its returned result.

Keep an internal reference until any result copy already underway completes. Reject new RESULT calls after RELEASE but retain the source buffer for ongoing copies. Preserve this acceptance boundary and reference protection if future external APIs allow multiple threads.

During execution, RELEASE invalidates the external handle while retaining TaskRecord, VM, Snapshot, input, cancellation token and completion area. Keep execution and collection references until confirming stop, required owned copies of results and diagnostics, wait removal, cleanup of owned resources and completion of ongoing copies. Provide neither detachment nor ownerless execution (user decision `docs/design/TASK_CONTROL_METHOD_DECISION.md:187`).

Even results without external references must first be safely owned as completion reports. Management receives termination and collection diagnostics. Results can then be discarded once no internal references for copying, waiting, execution or completion receipt remain. RELEASE never immediately discards result storage while a worker is writing. Drop only the task's Snapshot reference and retain versions still referenced by other tasks or users.

ResourceTable remove returns the payload and removes metadata without stopping or destroying the payload (`src/core/runtime_base.zig:110`–`116`). The existing contract requires stopping users before removing metadata (`:71`). RELEASE during execution therefore starts rejecting operations through an external validity marker while retaining an internal collection record. Never lose running resources by relying on remove alone. Task 1364 defines public slots and the internal collection ledger. Internal collection records count toward the same 16-entry ledger with no additional allowance ([usage conditions section 4 and section 10 question 3](../manual/TASK_CONTROL_USAGE_CONDITIONS.md#4-proposed-concurrency-and-memory-budget)).

### 5.2 Owner responsibilities at exit

The owner stops accepting new tasks, rolls back unpublished created entries, sends requests to accepted nonterminal tasks and invalidates external IDs. Include tasks with remaining internal execution even after RELEASE. Scanning only visible owner handles is insufficient.

Owner responsibilities extend through draining completion reports, removing wait registrations, confirming stop, copying results and diagnostics, joining or equivalently confirming execution references are gone, and releasing resources. Shared workers require a distinction between task completion and worker thread exit. Tasks 1366 and 1374 define join granularity. Never join while holding locks needed for ledger or completion processing (existing shutdown design `docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:834`–`843`).

### 5.3 Failure to stop

Neither a cancellation request nor deadline expiry alone establishes stop, cancelled termination or successful collection. A task acquired by the executor remains nonterminal until a return result arrives. For unstarted tasks exclusively removed by the host, follow section 3. If collection stalls after a terminal report, preserve termination and separately indicate incomplete collection.

Retain potentially referenced Storage, State, Snapshot, ledger, tokens, completion areas and related resources. Diagnose owner, internal ID, request status, last state, where stop cannot be confirmed, retained resources and collection attempts and failures. Never unconditionally reuse capacity while work cannot be stopped. Forced thread termination, detachment and early release cannot establish successful collection. Task 1375 covers cleanup of independent resources at final host exit, deadlines and OS exit paths. Exceeding 10 ms from request to stop or 100 ms from request to collection requires a “cannot stop / limit exceeded” diagnostic. Expiry alone cannot establish stop. Reject new execution while an unresponsive VM occupies the 1 worker slot. The ledger's 16 entries include running, queued, uncollected terminal and released but still running internal records. See [usage conditions section 5](../manual/TASK_CONTROL_USAGE_CONDITIONS.md#5-proposed-native-workload-and-cancellation-limits) for overrun handling and [section 4 and section 10 question 3](../manual/TASK_CONTROL_USAGE_CONDITIONS.md#4-proposed-concurrency-and-memory-budget) for capacity. Finite-time stop remains unguaranteed (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:243`–`245`, `docs/design/CORE_EXTENSION_DETAILED_DESIGN.md:835` and `:843`).

Approved usage conditions are 16 ledger entries, 4 queued overall, 1 worker, 128 MiB additional memory, at most 64 KiB per native call without checkpoints, at most 10 ms from request to stop and at most 100 ms from request to collection. See [usage conditions sections 3–7 and 10](../manual/TASK_CONTROL_USAGE_CONDITIONS.md#10-user-decisions-2026-11-24) and [decision record question 9](../design/CORE_EXTENSION_DESIGN_DECISIONS.md#user-decisions-on-2026-11-24) for breakdowns, costs and response conditions. These are user decisions from 2026-11-24. They guarantee neither achievement nor acceptance. Even 64 KiB cannot guarantee completion within a fixed interval (usage conditions section 5).

## 6. Handle validation and error classification

Current Handle consists of `epoch: u64` and `serial: u64`. The epoch denotes a ledger generation, distinct from a mere process number. The implementation has no per-slot generation field (`src/core/runtime_base.zig:63`–`66`).

Task operations query ResourceTable with `kind = .task`. Current validation first rejects epoch mismatch or serial=0, looks up the same serial, then checks kind and owner. Removed serials cannot be found and yield InvalidHandle (`src/core/runtime_base.zig:97`–`108`). Also check the external validity defined here before operations to prevent requests, queries, waits or collection through released IDs.

After issuing the maximum serial, set the next value to 0 to mark exhaustion without wrapping. Capacity exhaustion yields ResourceFull. The host allocates epoch and owner ID without reuse within a process (`src/core/runtime_base.zig:64` and `:85`–`95`). Snapshot dictionary generation and handle epoch/serial are separate lifetime checks. Dictionary version invalidation alone cannot discard running task handles or retained versions (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:205`–`209`).

| Logical error category | Condition and effect | Relation to existing infrastructure |
|---|---|---|
| Ledger full | Insufficient slots for tasks or retained collection records. Reject SUBMIT and roll back partial acquisitions | ResourceFull exists. Distinguish queue full (`src/core/runtime_base.zig:95`) |
| Queue full | No acceptance queue slot available. Reject SUBMIT | ResourceTable has no queue. Task 1366 treats this as a separate cause |
| Execution rejected because a VM cannot stop | Reject new execution while an unresponsive VM occupies the 1 worker slot. Distinguish full ledger and full queue | ResourceTable alone cannot detect this. Under usage conditions section 4 and section 10 question 3, never omit the retained VM from accounting to create a replacement |
| Insufficient buffer | Insufficient owned storage for input or similar data, result/diagnostic limit exceeded during execution, or short RESULT destination | Distinguish phase and required capacity. Separate rejection, execution failure and retryable retrieval errors |
| Generation or identifier exhausted | Cannot issue serial, epoch, owner or another ID without reuse | IdentityExhausted. Distinct from full capacity. Never wrap to recover (`src/core/runtime_base.zig:68` and `:87`–`91`) |
| Wrong kind | A valid ID for another resource kind is passed to a task operation | WrongKind. Avoid asserting a kind for IDs with expired kind information (`src/core/runtime_base.zig:101`) |
| Stale or invalid ID | Generation mismatch, serial=0, removed or released | InvalidHandle or rejection by external validity check. Never apply to a new task |
| Different owner | Valid task ID with mismatched caller owner | WrongOwner (`src/core/runtime_base.zig:102`) |
| Incomplete or invalid operation | RESULT before termination, resubmission of an existing ID, etc. | Distinguish through operation results and preserve existing task state |
| Submission condition or execution failure | Rejected new submission using an old Snapshot, forbidden entry, startup failure or execution error | Distinguish rejection before acceptance from failed after acceptance |

Preserve existing handle check order when conditions overlap. Tasks 1364–1366 define SUBMIT resource check order and primary cause reporting priority. Keep each cause identifiable in diagnostics. Failed insert takes no payload ownership, so the preparation side reclaims partial acquisitions (`src/core/runtime_base.zig:72`).

Public error values, state numbers and diagnostic formats remain open. Internal TaskCancelled, cancelled termination, ordinary THROW, WAIT expiry and wait removal due to RELEASE are distinct. **Do not finalize prototype -282 as a public value** (`docs/design/TASK_CONTROL_METHOD_DECISION.md:133`, `:189`–`190` and `docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md:50`).

## 7. Final states under races

“Return” in this table means the execution result to seal, including result copying. “Internal termination” means the finalized state retained for collection even after RELEASE. CANCEL and RELEASE call order alone cannot determine termination.

| Race | Order or condition to reproduce | Final internal termination and observations |
|---|---|---|
| Completion and cancellation | Normal return → request → finalization, or finalized success → request | succeeded. A request cannot change success |
| Completion and cancellation | Request → normal return before checkpoint | succeeded. A true request marker can coexist with success |
| Completion and cancellation | Request → observed at safe boundary → dedicated cancellation return | cancelled. No normal return is reported on this path |
| Failure and cancellation | Other error return → request, or request → other error return without checking | failed. Request timing cannot turn an error into cancellation |
| Failure and cancellation | Request observed → cancellation return → cleanup failure | cancelled plus collection diagnostic. Terminal state remains unchanged |
| Completion and RELEASE | Finalized success → RELEASE | Remains succeeded with invalid external ID. Discard after collection conditions hold |
| Completion and RELEASE | Normal return → RELEASE → finalized success | succeeded. Accept the internal report even with an invalid external ID |
| Completion and RELEASE | RELEASE → normal return before request check | succeeded. External ID invalid. Result receipt and collection remain required |
| Completion and RELEASE | RELEASE → request observed → cancellation return | cancelled. External ID invalid. Retain until stop confirmation |
| Failure and RELEASE | RELEASE and other error return in either order | failed. External ID invalid. Diagnostic and collection duties remain |
| Cancellation and RELEASE | CANCEL → RELEASE | cancelled if host removed the waiting item. If executor acquired it, cancellation returns cancelled, normal return succeeded and other errors failed. External ID invalid |
| Cancellation and RELEASE | RELEASE → CANCEL with same ID | Reject CANCEL as stale. Preserve RELEASE's own request. Successful host removal yields cancelled. If executor acquired it, finalize according to return |
| Final cancellation and RELEASE | Finalized cancelled → RELEASE | Remains cancelled with invalid external ID |
| Host removal for cancellation versus worker acquisition | Exclusive atomic acquisition of a queued item | Exactly one winner. Host wins yield cancelled. Worker wins enter running and follow execution result |
| RELEASE while queued and worker acquisition (T08) | Worker attempts acquisition after RELEASE | Host removal first means cancelled and unavailable. Worker acquisition first means check the request at entry and follow the return result. External ID invalid either way |
| Owner exit while queued | Shutdown attempts removal in queued state | Host wins yield cancelled and release corresponding references. If worker wins, request cancellation and retain responsibility through result receipt and collection |
| Owner exit during execution | Request and external ID invalidation while running | Finalize according to return. If unable to stop, retain as nonterminal and diagnose |
| WAIT, STATE or RESULT after RELEASE | Same ID used after RELEASE acceptance | Reject all as stale without side effects. Preserve internal termination and retained results |
| WAIT and termination | Finalization and notification before or after registration | Recheck and return finalized termination. Lost notification cannot cause permanent waiting |
| WAIT and RELEASE | RELEASE accepted before returning termination | End wait with target released. Finalize internal termination by host removal or execution result under section 3 |
| RESULT and RELEASE | Copy starts → RELEASE | Retain source and finish the started copy. Reject subsequent retrieval as stale |
| Owner exit and completion | Completion report during shutdown | Accept termination according to return. Shutdown retains responsibility through collection |
| Owner exit and RELEASE | Transfer internal references and collection responsibility in either order | Preserve internal collection targets. Host removal while queued yields cancelled. After executor acquisition follow return |
| Failure to stop with RELEASE or exit | No return after request | Never manufacture termination. Retain and diagnose as nonterminal with stop unconfirmed |
| Duplicate completion notification and cancellation | Both arrive after finalization | Preserve first finalized terminal state and result |

## 8. Reproduction tests for 1367

These test specifications were outside this task's execution scope. Establish ordering through explicit synchronization and implementation pause points. Avoid relying solely on timing-dependent races. Task 1367 requires 1362 and 1364–1366 (`docs/plans/TASK_CONTROL_DETAILED_PLAN.md:405`). Recheck integration with production cancellation and shutdown collection in 1373–1376.

- T01 — Separately inject created preparation failure, full ledger and full queue. Verify no published handle, unchanged input ownership and reclamation of reservations and partial allocations.
- T02 — Check queued → running → each terminal state, hidden created and waiting and nonconsuming STATE.
- T03 — Check repeated CANCEL, requests while queued, checks before entry and independence of task-specific tokens from Runtime-wide markers.
- T04 — Request just before and after normal return, after sealing but before host receipt and after finalized success. Verify success for normal return before a checkpoint and immutable termination.
- T05 — Place requests before and after other error returns and verify failed. For cleanup failure after cancellation return, verify cancelled alongside collection diagnostics.
- T06 — Reproduce section 7 orderings of completion, failure and cancellation with RELEASE. Check external ID invalidation, internal report receipt and immutable termination.
- T07 — Reproduce CANCEL → RELEASE, RELEASE → CANCEL and repeated RELEASE. Check request idempotence and side-effect-free rejection of stale IDs.
- T08 — Order RELEASE while queued before and after executor acquisition. Check cancelled and blocked subsequent acquisition when host removal wins and termination following the execution result when worker acquisition wins. Distinguish release of input and Snapshot references from retention of execution and completion area references.
- T09 — Reproduce both orderings of WAIT registration and terminal notification, duplicate and missing notifications, expiry and waiter interruption. Check unchanged target state and requery.
- T10 — Order WAIT and RELEASE both ways. Distinguish returning termination from removal due to target release and verify reclamation of registration references.
- T11 — Check repeated RESULT, short destination and required capacity, failure and cancellation results and RELEASE during copying. Verify immutable stored results and source retention.
- T12 — Order owner exit before and after SUBMIT acceptance, completion and RELEASE. Verify collection even for internal tasks already released.
- T13 — Individually delay stop, result copying, wait removal and collection of owned resources. Verify retention of VM, Snapshot, token and completion area before each boundary.
- T14 — Use a controlled reversible simulation of failure to stop. Check nonterminal retention, collection diagnostics, retained capacity and absence of detachment or forced termination. Disable the simulation and collect at test end.
- T15 — Separately supply mismatched epoch, serial=0, removed, released, wrong kind and wrong owner IDs. Check ResourceTable validation order and absence of target side effects.
- T16 — Reproduce issuance and exhaustion near maximum identifiers and reuse of the same slot. Verify stale IDs never regain validity and distinguish full capacity from exhaustion.
- T17 — Keep another task referencing the same Snapshot and verify that releasing one task preserves the version. Distinguish rejection of new submissions after dictionary version invalidation from retention of running references.
- T18 — Inject duplicate completion receipt, conflicting reports and notification failure. Verify exactly-once termination, immutable results, internal inconsistency diagnostics and complete collection.
- T19 — Distinguish runtime result overflow from a short RESULT destination. Verify failed before success publication in the former case and unchanged termination in the latter.
- T20 — Check repeated creation and collection across success, failure and cancellation. Initially use a fresh VM every time. Acceptance must never assume pool reuse through restore alone (user decision on fresh VMs `docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md:47`).

Assess each test from logs of internal state, request marker, external validity, sealed results, reference holders and collection progress. Track releases and verify ordering without basing acceptance on elapsed time or performance measurements. Never turn provisional public number -282 into a contract.

## 9. Outstanding checks at this stage and decision owners

| Item | Status and owner |
|---|---|
| Ledger, external validity, internal references and identifier limits | This document defines semantics. Internal collection records count toward the 16-entry ledger by decision. Specify layout and exhaustion handling in 1364 and verify in 1367 |
| Results and diagnostics | Assume owned copies and nonconsuming retrieval. Apply limits from usage conditions section 4. Define primary and secondary diagnostics and binary format in 1361 and 1365 |
| Queue and completion area | This specification sets 4 queued items, exclusive atomic acquisition and release/acquire ordering for cancellation tokens and completion publication. Task 1366 defines synchronization, terminal representation and transitions on queue expiry, startup failure reports and draining on notification failure |
| WAIT | Distinguish target release from termination. Specify registration removal, deadlines and UI responsiveness in 1368 and later tasks |
| Cancellation and collection | Race rules remained open at this stage. Integrate with production in 1373, 1374 and 1376 (later verified in `src/tests/task_state_machine_test.zig` and the [acceptance summary](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.md)) |
| Failure to stop | Retention and diagnostics are decided, as are 10 ms from request to stop, 100 ms from request to collection and overrun diagnostics. Task 1375 specifies reporting of retained resources and final host shutdown paths |
| User decisions | Public word names, stack effects, public errors and state representation require decisions before exposure. Finite limits, deadlines and acceptable costs were decided on 2026-11-24. Follow [usage conditions section 10](../manual/TASK_CONTROL_USAGE_CONDITIONS.md#10-user-decisions-2026-11-24) and [decision record question 9](../design/CORE_EXTENSION_DESIGN_DECISIONS.md#user-decisions-on-2026-11-24) |
| Method and public exposure | The restricted independent VM remains a verification candidate. Adoption and public exposure are on hold. Partial prototypes cannot establish integrated acceptance (`docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md:45`) |

## Appendix A. Counting method

This document does not recount source items or performance figures. Use the following command to count reproduction test items T01–T20. Only match items at the start of a line to exclude the code block itself.

```powershell
@(Select-String -Path docs/spec/TASK_CONTROL_STATE_MACHINE.md -Pattern '^- T\d{2}：').Count
```

The command returned 20. This counts planned test items, independent of how many tests ran.
