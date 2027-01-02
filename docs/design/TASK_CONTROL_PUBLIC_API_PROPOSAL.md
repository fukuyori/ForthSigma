# Task Control 06-C — Public API decisions (1379)

English · [日本語](TASK_CONTROL_PUBLIC_API_PROPOSAL.ja.md) · [Index](README.md)

Created 2026-11-24 by Roku. Final decision by Lemon.

## 1. Purpose and basis

Status — The user decided this public API on 2026-11-24. Lemon selected recommendation (A) for all questions 1–10 in section 9. The word names, values, cell representations and stack effects below form the approved contract. Task 1379 completed implementation, HELP registration, reference generation and tests. See the [implementation record](../development/TASK_CONTROL_IMPL_1379.md) for results. This document update involved no reruns of tests or measurements. Recommendations compare designs and make no claims about unmeasured speed or achievable performance.

The basis is [detailed plan section 11](../plans/TASK_CONTROL_DETAILED_PLAN.md#11-公開apiの検討単位), the [state machine](../spec/TASK_CONTROL_STATE_MACHINE.md), [wait registration](TASK_CONTROL_WAIT_REGISTRATION.md), approved [usage conditions](../manual/TASK_CONTROL_USAGE_CONDITIONS.md) and [decisions D03–D08](CORE_EXTENSION_DESIGN_DECISIONS.md#user-decisions-on-2026-11-24). D06 membership in EXTENSION, explicit use alongside graphics alone and keeping -282 provisional for public use remain settled.

The evidence table describes design-time findings. See the [1379 implementation record](../development/TASK_CONTROL_IMPL_1379.md) for implementation of the public mapping table, wrappers and related components.

| Source reviewed | Findings and relationship to the public API |
|---|---|
| `src/core/task_snapshot.zig` | Manager.capture, Snapshot.admit/release and FreshVm.resolve. Resolve the entry name in the restored version's search order. Public Snapshot IDs were absent at design time |
| `src/core/task_transfer.zig`, `task_job.zig` and `task_job_queue.zig` | Owned input copies, fresh VM, entry execution and result depth/range checks. The internal byte ABI forms the basis of the public API |
| `src/core/task_permissions.zig`, `task_policy.zig`, `task_memory.zig` and `task_context.zig` | allow/memory/deny, static reachability checks, runtime access checks and rejection of submission on worker threads. HELP classification alone cannot guarantee permission |
| `src/core/task_ledger.zig`, `task_results.zig`, `task_queue.zig` and `task_cancel.zig` | External validity and internal references, immutable termination, nonconsuming copies, queue deadlines and separation of cancellation requests from actual stop |
| `src/core/task_schedule.zig` and `task_schedule_host.zig` | Replacement and backpressure by use case and stream, owner checks, rejection of result dependencies and staged result publication. Public wrappers need use case information |
| `src/core/task_wait.zig`, `task_paint.zig` and `src/host_task_wait.zig` | Full set of satisfied conditions, one deadline, generations and target lifetimes, and paint conditions separate from input/I/O/task/clock. Zig enum ordinals remain internal |
| `src/core/task_reap.zig`, `src/host_task_reap.zig` and `src/host_task_stop.zig` | Owner exit, QUIT/BYE, restoration and retention and diagnostics when stop cannot be confirmed. RELEASE never performs a synchronous join |
| `src/core/runtime_base.zig` | Internal Handle uses u64 for each of epoch and serial. Section 2.1 defines the approved public cell representation |
| `src/core/help_text.zig`, `words_process.zig`, `words_files.zig`, `memory_map.zig` and `defs.zig` | PROC-STATUS/WAIT/FREE naming and ior, logical addresses, errno-derived ior and the existing THROW table |
| [Full word reference](../word-reference/WORD_REFERENCE.md), [Japanese edition](../word-reference/WORD_REFERENCE.ja.md) and [notation guide](../word-reference/WORD_REFERENCE_GUIDE.md) | Stack bottom at left, 8 bytes per 1 cell and addr u for byte strings. The full registration list retains earlier entries and distinguishes public words from internal helpers |

Standard references are Forth 2012 [9.3.1 THROW values](https://forth-standard.org/standard/exception) and [11 File-Access](https://forth-standard.org/standard/file). Standard THROW values range from -255 to -1. System values range from -4095 to -256. Task words are forthz-specific extensions and carry no standard designation. String and identifier notation follows these references. [Gforth exception handling](https://www.complang.tuwien.ac.at/forth/gforth/Docs-html/Exception-Handling.html) describes the convention of checking ior or passing it to THROW. This document claims no Gforth task compatibility and reproduces no code or implementation examples.

## 2. Common representations and failure policy

### 2.1 Handles, states and flags

Represent a Snapshot as `snap` and a task as `task`, each an opaque positive 1-cell ID. Value 0 is invalid. A main-owned mapping table maps IDs to internal Handles or Snapshot references and checks kind, owner and generation. Keep internal pointers and array indices private. Never reuse IDs within a process. Reject creation after exhausting positive signed cell values. The contract excludes saving IDs in dictionary images or transferring them across VMs or launches. Use a common process-wide issuer and check ownership so matching numbers across VMs alone never suffice. A 1-cell integer alone cannot reliably identify an ID from a different launch. Preventing accidental matches across restarts requires prior agreement on a different representation and issuance scheme with launch identity. Even internal Handles lack a cross-launch uniqueness contract. These requirements apply to the additional public mapping table and go beyond existing internal API functionality.

The alternative uses 2 cells `( epoch serial )`. It faithfully represents internal task Handles but requires typed Snapshot mapping too and lengthens each stack effect. Splitting epoch/serial into bit fields within 1 cell introduces additional exhaustion conditions and is discouraged. DUP on an ID adds no owning reference. RELEASE invalidates all copies at once.

| Public state | Value | Constant | Meaning |
|---|---|---|---|
| Invalid output placeholder | 0 | No constant needed | Used only for nonzero ior. Represents neither created nor released |
| Queued | 1 | TASK-QUEUED | Accepted and waiting for execution |
| Running | 2 | TASK-RUNNING | Executor handles pre-start checks, execution and completion sealing |
| Succeeded | 3 | TASK-SUCCEEDED | Success including required result copies is final |
| Failed | 4 | TASK-FAILED | Execution or another failure is final |
| Cancelled | 5 | TASK-CANCELLED | Exclusive cancellation before execution or a dedicated cancellation return is final |

Constants have stack effect `( -- state )`. Explicit values keep them independent of Zig enums. Do not add states for created, wait registration, ongoing collection, inability to confirm stop or RELEASE. A separate `flag` reports cancellation requests (false 0, true -1).

### 2.2 ior and THROW

Ordinary API failures return a trailing `ior`. Success is 0. Failures use the negative values below, which callers may pass to THROW. Queue saturation and insufficient capacity can be handled without exceptions. Distinguish call failure, wait expiry and failure or cancellation of the target task. A successful query of a failed task returns ior 0.

Insufficient caller stack uses existing stack exceptions. Invalid logical memory ranges use THROW -9, invalid numeric arguments THROW -24, missing interfaces for excluded features THROW -21 and real-terminal Ctrl+C THROW -28. Preserve input arguments and prevent side effects or partial copies before THROW. Even Ctrl+C leaves the target uncancelled and removes combined wait registrations.

| ior | Symbol | Use |
|---|---|---|
| -300 | TASK-E-HANDLE | 0, stale ID, wrong owner or wrong kind |
| -301 | TASK-E-FULL | Full ledger, queue or Snapshot capacity, or backpressure |
| -302 | TASK-E-STALE | New submission with an old Snapshot following a dictionary structural change |
| -303 | TASK-E-ENTRY | Entry name absent from the restored version |
| -304 | TASK-E-DENIED | Outside the allowed set, operation from a worker or prohibited result dependency |
| -305 | TASK-E-LIMIT | Input, result, Snapshot or aggregate limit |
| -306 | TASK-E-NOT-READY | RESULT or diagnostic query before termination |
| -307 | TASK-E-SHORT | Insufficient output capacity. Returns required size and leaves destination unchanged |
| -308 | TASK-E-ABI | Diagnostic for violations of result depth, range, length or related conventions |
| -309 | TASK-E-BUSY | Snapshot capture during incomplete compilation or similar cases |
| -310 | TASK-E-EXHAUSTED | Exhausted IDs, generations or reference counts |
| -311 | TASK-E-NO-CAPABILITY | Missing paint wait capability or required target |
| -312 | TASK-E-HOST | Clock, notification, OS operation or unregistration failure |
| -313 | TASK-E-QUEUE-EXPIRED | Diagnostic for excessive time in the queue |
| -314 | TASK-E-STOP-UNCONFIRMED | Collection diagnostic when stop cannot be confirmed |

Each symbolic constant has stack effect `( -- ior )`. Runtime ABI violations, limit overruns and queue expiry produce failed termination and a primary diagnostic. A later successful STATE query still returns 0. Cancellation itself has no public numeric exception.

Collision checks covered the current checkout's `defs.zig` THROW table, `memory_map.zig` ior conversions and searches for candidate numbers in src. Existing custom THROW values span -256 to -282. errno-derived ior uses `-512 - errno` (at most -512 for nonnegative errno). Approved values -300 through -314 occupy the system range without overlapping these or the standard reservation -255 through -1. Coincidental floating-point test matches do not count as assignments. Internal TaskCancelled retains -282 in its table, but `task_policy.numeric_throw_codes` excludes it and public cancellation never reuses it. Allocation failure uses existing -257. Other VM execution errors use existing public THROW values for diagnostics. Never expose raw internal Zig error numbers.

Alternatives were using existing errno values or immediately THROWing all failures. The former risks losing the distinction between stale Snapshots and permission denials. The latter complicates backpressure and retries. Dedicated ior values were chosen. Recheck the exception table, messages and allocation range at future registration. This document performs no range reservation.

## 3. Public operations and stack effects

The first word in each row was adopted. Alternative names document the comparison only and require no registration. Call all operations from main. Section 2.1 governs handles and states and section 2.2 governs failures. Ordinary ior returns consume inputs and return fixed output counts. Nonzero ior normally zero-fills outputs. Exceptions below include needed on short capacity and preserved ready sets and flags during waits.

| Operation | Word (adopted / alternatives considered) | Stack effect | Success and ordinary failures |
|---|---|---|---|
| Capture Snapshot | TASK-SNAPSHOT / TASK-SNAPSHOT-NEW / TASK-CAPTURE | `( -- snap ior )` | Capture an explicit version. FULL/LIMIT/BUSY/EXHAUSTED/-257 |
| Release Snapshot | TASK-SNAPSHOT-RELEASE / TASK-SNAPSHOT-FREE | `( snap -- ior )` | Invalidate external reference. Retain internal references during execution. HANDLE |
| Submit | TASK-SUBMIT / TASK-START / TASK-RUN | `( snap name-addr name-u input-addr input-u profile stream -- task ior )` | Copy input and return an ID only after acceptance. HANDLE/STALE/ENTRY/DENIED/FULL/LIMIT/EXHAUSTED/-257 |
| Query state | TASK-STATE / TASK-STATUS | `( task -- state requested result-u diag-u ior )` | Nonconsuming. Sizes are 0 before completion. HANDLE/HOST. result-u is successful result size and diag-u is primary diagnostic text size |
| Cancel | TASK-CANCEL / TASK-REQUEST-CANCEL | `( task -- ior )` | Accept request. Return 0 without change if already terminal. HANDLE/HOST |
| Single wait | TASK-WAIT / WAIT-TASK | `( task ms -- state wait-flags ior )` | Return at termination or expiry. Expiry alone returns current state, deadline bit and ior=0. HANDLE/HOST |
| Retrieve result | TASK-RESULT / TASK-RESULT-COPY / TASK-READ-RESULT | `( task addr capacity -- needed state ior )` | Copy entire successful terminal result. SHORT returns needed and state. Nonterminal returns NOT-READY. Failure or cancellation returns needed=0, state and ior=0 without copying |
| Retrieve diagnostic | TASK-DIAGNOSTIC / TASK-ERROR / TASK-DIAG | `( task which addr capacity -- needed code ior )` | which=0 primary, 1 secondary, 2 Writer failure, 3 collection diagnostic. Nonterminal returns NOT-READY except available collection diagnostics. No diagnostic gives needed=code=0. SHORT preserves needed/code |
| Release task | TASK-RELEASE / TASK-FREE | `( task -- ior )` | Invalidate external ID and request cancellation if nonterminal. No synchronous join. HANDLE. On notification failure after invalidation, return HOST, prevent reuse and continue internal collection |
| Combined wait | TASK-WAIT-MANY / WAIT-EVENTS / WAIT-SET | `( targets count events capacity ms -- n wait-flags ior )` | Return the set in section 5. HANDLE/FULL/NO-CAPABILITY/HOST. Require capacity at least equal to target count up front. Otherwise return SHORT with n=required record count and no registration |

Validation failures before release acceptance have no side effects. RELEASE HELP must state this boundary to prevent callers interpreting notification failure after acceptance as evidence of a still-valid ID. Snapshot release drops a reference while preserving running versions. No operation creates resources by duplicating IDs or adding to their values.

Diagnostic strings are UTF-8 bytes without a trailing NUL. Code 0 means no diagnostic. State 5 identifies cancellation even when its primary diagnostic code=0. Retain state and code even if diagnostic buffer allocation fails. When result-u is 0, state distinguishes successful empty results from incomplete work or failure. Keep internal Writer output separate from result bytes. Since the initial allowed set prohibits output words, this version has no general-purpose output retrieval word.

## 4. Entry, input and results

Supply the entry through `name-addr name-u` without parsing a name from source. Restore the saved Snapshot into a fresh VM and use `FreshVm.resolve` with that version's search order and existing name matching rules. Empty names are invalid. No trailing NUL is required. Borrow neither name nor input after SUBMIT returns. Never pass main xt, logical addresses or host pointers directly to workers. An xt alternative would need additional mapping and invalidation rules for restored versions. Initial scope excludes EVALUATE of arbitrary source strings.

The entry ABI is `( input-addr input-u -- result-addr result-u )`. Both addresses refer to the worker's own logical memory. Copy input into the fresh VM's data area. After stop, copy the result from a range within that area to management. On return require exactly 2 data stack cells, an empty floating-point stack and execution, return and other state satisfying `task_transfer.resultBytes`. Exclude heap, locals, system and block areas as result locations. Even empty results require a valid data-area address. Never relocate numbers in inputs or results automatically as main VM references.

Approved limits are 2 MiB per 1 input, 512 KiB per 1 result, 16 MiB total owned input and result copies, 16 KiB per 1 diagnostic and 1 MiB total, 4 MiB per 1 Snapshot version with 3 live versions, 16 ledger entries, 1 worker and 128 MiB additional memory. Apply smaller limits for specific uses under usage conditions section 3. Include simultaneous copies and resources still internally referenced after release in totals. Native processing without checkpoints is limited to 64 KiB total per call. A single MOVE or similar operation cannot process a 2 MiB input at once.

`profile` constants map 0=G1, 1=G2, 2=T1 and 3=I1 (such as `TASK-G1`, `( -- profile )`). Queue deadlines are respectively 50/100/100/200 ms, independent of WAIT's ms. `stream` is a nonnegative 1-cell computation series ID supplied by the caller. For G1/G2 game and T1 tui, replace older requests matching owner, kind and stream. For I1 it identifies an ordered series. Use distinct streams to retain G1 and G2 concurrently within the same game kind. An explicit profile permits use case checks that a fixed default would hide. Public wrappers must convert to internal Request kind/stream/milliseconds.

Failed submission preserves previous requests and input ownership. Even after success, the caller retains ownership and may freely change input. Retrieval is nonconsuming and TASK-RESULT can be repeated. Short capacity returns the required size without partial copying. A zero-capacity size query returns SHORT for nonempty results and 0 for empty results. Initial submission and waits provide no implicit dependency on another task's incomplete result.

Ordinary variable changes allow explicit use of an old Snapshot. After FORGET, MARKER or full restoration, reject new submissions using older versions but retain running versions. Explicitly recapture for current values. Released tasks no longer allow result retrieval.

## 5. Combined wait contract

Register arrays per call. Without adding permanent public WaitSet handles, `TASK-WAIT-MANY` validates, retains, registers, requeries every target, waits through a common mechanism, requeries and unregisters. Complete removal on both return and THROW paths. A persistent set with NEW/ADD/REMOVE/FREE could avoid repeated registration but would add ownership, removal and memory budget contracts, so it is deferred. This document makes no registration cost assessment.

Target records use 5 cells `( kind id arg0 arg1 tag )` and result records use 4 cells `( index tag reason detail )`. Arrays occupy cell-aligned logical memory. Counts refer to records, independent of byte size. Public size constants `TASK-WAIT-TARGET-CELLS` and `TASK-WAIT-EVENT-CELLS` each have effect `( -- u )` and return 5 and 4 respectively. Never copy raw Zig struct layouts. Reject overlap between targets and output. Validate every range, count and capacity before side effects. Allow 1–64 targets and require output capacity at least equal to the target count. Keep unused output unchanged. Charge internal temporary registration and result storage against the additional 128 MiB and reject concurrent nested registration. The public limit of 64 matches internal task_wait.capacity and is separate from the approved D07 ledger capacity of 16 tasks.

| kind | id | arg0 / arg1 | Ready condition |
|---|---|---|---|
| 1 Input | 0 (current main input) | 0 / 0 | Semantic input, EOF or failure. Leaves input unconsumed |
| 2 I/O | Existing fileid | Interest mask (read 1, write 2) / 0 | Readiness, EOF, failure or close. Never interpret fileid as a task ID |
| 3 Task | task | 0 / 0 | Success, failure, cancelled termination or external release after registration |
| 4 Clock | 0 | Relative ms (nonnegative) / 0 | Individual deadline derived once from monotonic time at call start |
| 5 Paint | 0 (host's own native window) | shown (1 cell) / 0 | Backend paint completion at or above the target in the registered generation, release or capability loss |

Use the TASK- prefix for kind constants as in `TASK-WAIT-INPUT`. Each returns a value from 1 to 5 with stack effect `( -- kind )`.

On 2026-11-24 Lemon decided the following kind=5 contract. id=0 identifies the host's own native window, currently limited to 1. Any id≠0 yields TASK-E-HANDLE (-300). Set arg0 to shown (1 cell) from `GFX-WINDOW-FRAMES ( -- shown painted-through )`. Only 0 is valid for arg1. Nonzero yields THROW -24. Tk, no native window and builds excluding graphics yield TASK-E-NO-CAPABILITY (-311). Timers cannot substitute for paint completion. If multiple displays become available, extend id semantics. Reserve arg1 for a future 2-cell target. With files excluded also reject kind=2 using TASK-E-NO-CAPABILITY.

`tag` is any user-supplied 1-cell value returned unchanged. `index` is a 0-based target array index. Together index/tag identify the original target even without returning the ID. Multiple reasons on one target form a reason bit set, so 1 record per 1 target suffices. Return all simultaneously ready targets in index order without limiting the result to the first 1. Readiness reserves neither input nor result retrieval and guarantees no successful I/O.

Assign reason bits as follows — input 1, readable 2, writable 4, EOF 8, I/O or other failure 16, close 32, success 64, failure 128, cancellation 256, target release 512, individual clock expiry 1024, paint completion 2048 and capability loss 4096. Provide `TASK-EVENT-*` constants (`( -- mask )`). detail is normally 0 and holds a public diagnostic code on failure. Convert only required information by kind without truncating internal i128 detail or absolute time to 1 cell.

Overall `wait-flags` uses independent bits for expiry 1, waiter cancellation 2, interruption 4 and host failure 8. Provide constants such as `TASK-WAIT-EXPIRED` (`( -- mask )`). Real Ctrl+C during an OS wait takes precedence with -28. Unregister before THROW. Adapters that can return normally for internal waiter interruption set the interruption bit. Host failure also returns HOST as ior and preserves n safely stored records and flags. Ready targets and overall expiry can return together. Single WAIT uses the same flags. Distinguish a task's requested marker from waiter cancellation.

ms=0 polls all targets once, ms<0 means no overall deadline, and ms>0 establishes a single deadline from call start. Internal retries never extend it. Individual clock deadlines are separate targets. Expiry does not cancel a task. Target release or close after registration returns an event for that target. Invalid targets before registration reject the entire call with HANDLE or equivalent. Preserve duplicate targets at distinct indices and report the same readiness for each. If removal fails, retain references and collection responsibility and diagnose with HOST.

## 6. Presenting the initial worker allowed set

Display the worker field in HELP in English as specified in section 8. Put Japanese explanations of allowed, conditional and forbidden in the Japanese full word reference. For conditional words describe logical regions, write permissions and total native work limits. Generate the list of allowed words from `task_permissions.policy` mapped to builtin names, reflecting excluded groups. Classification is a prerequisite. It cannot guarantee static reachability validation from the entry, optimized Op checks or runtime boundary checks will pass. Unregistered and future words default to forbidden.

Start with arithmetic, comparisons, stack operations and BEGIN-family words. Restrict memory operations to audited ranges. Initially prohibit dynamic execution (EXECUTE, DEFER, DOES> and related words), CATCH/THROW, worker 652 budgets, trace/profile/step, PAD, unauthorized DO-family words, interpretation, compilation, dictionary changes, input, display, audio, files, SYSTEM, task submission and inter-task waits. Lifting restrictions requires a separate user decision per feature. Avoid claiming that every Forth computation word is available.

Update 2026-12-19 — Issue #9 (commit 34b5c16) allowed locals (cell, double-cell, floating-point and character values) and counted loops (DO, ?DO, +DO family, FOR, MEM+DO, MEM-DO, LOOP, +LOOP, -LOOP, NEXT, I, J, K, I', DELTA-I, LEAVE, ?LEAVE, UNLOOP and DONE) in workers. Address-returning locals (local_address), xt locals (local_execute), dynamic execution, exceptions, PAD, counted, VALUE, DEFER and DOES> remain prohibited. Current permissions follow `src/core/task_permissions.zig` and “Limits, Snapshots and words available in workers” in [EXTENSION.ja.md](../manual/EXTENSION.md).

Before public exposure verify the same permission table in both languages and include representative allowed and rejected entries in examples. A dedicated word displaying permissions can be considered later. Initially present permissions through documentation and HELP alone.

## 7. Word group and configuration

Follow approved EXTENSION membership. Put approved words and constants in EXTENSION and show users how to load it and set search order with `REQUIRE-EXTENSION` and `ALSO EXTENSION`. A graphics-only configuration requires explicit extension enablement. Neither graphics nor audio enables it automatically.

When extension is excluded, omit registration of public task words and constants and reject images containing them under existing excluded builtin checks. Other groups may use internal Runtime types independently of enabling public tasks. Excluding help removes only HELP display and preserves task semantics. Without graphics reject only paint targets. Without files reject only I/O targets. Keep computation tasks and input and clock waits available. Task 1381 and related work after 1379 verify configuration behavior.

## 8. HELP and full word references in English and Japanese

On 2026-11-24 Lemon decided to keep HELP English-only. The worker line also uses English only — `worker: allowed` / `worker: conditional (...)` / `worker: forbidden` / `worker: depends on definition`. Display it only in task-enabled configurations (EXTENSION enabled). For colon definitions show `worker: depends on definition`. Japanese explanations belong in `docs/word-reference/WORD_REFERENCE.ja.md`. Both user manuals already have updated HELP explanations. Align word names, stack fields, values, units and success conditions across HELP and both full word references. Use plain declarative style in Japanese. For each word document membership, main-only status, copying and borrowing, release conditions, consumption, ior and THROW, distinctions between incomplete, failed and cancelled, limits and excluded configurations. Briefly state that RELEASE cannot confirm completed stop and WAIT never requests cancellation.

Sample descriptions follow. Use the English text in HELP and the English full word reference. The Japanese edition carries the corresponding Japanese explanations, translated here for comparison.

- TASK-CANCEL (English) — Request cancellation without waiting for termination. A successful request does not establish a cancelled outcome.
- TASK-CANCEL (Japanese edition, translated) — Request cancellation without waiting for completion. Acceptance of the request alone cannot finalize cancellation.
- TASK-RESULT (English) — Copy the retained successful result without consuming it. A short buffer returns the required byte count and leaves the destination unchanged.
- TASK-RESULT (Japanese edition, translated) — Copy the stored successful result without consuming it. If capacity is insufficient, return the required byte count and leave the destination unchanged.

Follow existing generation sources and review procedures for the full word reference. Retain all words including old and new registrations, constants and internal helpers. Keep public/internal classification identical across languages. Generate new entries after implementation. API decisions alone cannot add words to the implementation list. Show Snapshot capture → submission → state/wait → result → release of both handles. Also cover empty results, retries after SHORT, races between cancellation and normal return and simultaneous combined wait readiness. Both READMEs should contain a minimal example, key restrictions and links to details. Label cleanup examples using CATCH or similar words as main-only.

## 9. User responses (2026-11-24)

On 2026-11-24 Lemon chose recommendation (A) for all questions 1–10. The comparison rationale for each follows. These answers establish the public API. Implementation, registration and verification require separate evidence.

1. Should handles be opaque 1-cell IDs? Recommend 1 cell for convenience consistent with existing PROC words. The mapping table checks internal epoch/serial. The alternative uses 2 cells. Guarantees apply within a single launch. Revisit representation if old numbers from previous launches must be identifiable. **Response (2026-11-24) — Adopt recommendation (A).**
2. Use ior for ordinary failures and section 2.2 THROW for arguments, memory, features and Ctrl+C? Recommend this combination to distinguish retries from programming errors while allowing ior to pass to THROW as needed. **Response (2026-11-24) — Adopt recommendation (A).**
3. Assign dedicated ior values from -300 through -314? Recommend the table range to avoid overlap with standard, existing custom and errno-derived values while keeping -282 private. **Response (2026-11-24) — Adopt recommendation (A).**
4. Use fixed states 1–5 with a separate cancellation request flag? Recommend section 2.1 to distinguish termination from requests and external release from internal collection. **Response (2026-11-24) — Adopt recommendation (A).**
5. Use the entry name string and byte ABI from section 4? Recommend name resolution and copying to identify the Snapshot version explicitly without transferring main xt or addresses. **Response (2026-11-24) — Adopt recommendation (A).**
6. Specify profile and stream explicitly in SUBMIT? Recommend section 4 to map approved use case limits, queue deadlines and replacement rules to internal scheduling. The alternative configuration record was considered and rejected. **Response (2026-11-24) — Adopt recommendation (A).**
7. Use separate nonconsuming result and diagnostic words with no copying on insufficient capacity? Recommend section 3 to support retries and separate successful results from primary, secondary and collection diagnostics. **Response (2026-11-24) — Adopt recommendation (A).**
8. Register combined wait arrays per call and return all ready targets? Recommend section 5 to preserve simultaneous readiness, deadlines and failures without adding persistent handle lifetimes. Record widths and kind/reason/flags values also follow that section. **Response (2026-11-24) — Adopt recommendation (A).**
9. Use the first operation name candidate in each row of section 3? Recommend the TASK- prefix to identify Snapshot, state, wait and release membership and avoid confusion with general STATE or FREE. Constants use the same prefix. **Response (2026-11-24) — Adopt recommendation (A).**
10. Show worker restrictions through three HELP categories and the full word list? Recommend section 6 so individual restrictions appear alongside checks for the entire entry. Section 8's explanation and example policy was also adopted. HELP language follows the additional decision in that section. **Response (2026-11-24) — Adopt recommendation (A).**

Task 1379 completed public wrappers, registration, error reporting and consistent updates to English HELP, both full word references and READMEs. See the [1379 implementation record](../development/TASK_CONTROL_IMPL_1379.md) for results. Track these separately from 1380–1383 integration, configuration and hardware checks.
