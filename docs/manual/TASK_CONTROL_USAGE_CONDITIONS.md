# Task control 06-0 (1385) — D07 conditions of use

English · [日本語](TASK_CONTROL_USAGE_CONDITIONS.ja.md) · [Index](README.md)

Created on 2026-11-24 by Roku. Final decision by Lemon.

**These are the conditions of use the user selected on 2026-11-24. They carry no performance guarantee or acceptance verdict. No measurements were taken as part of this decision. See the [acceptance summary](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.md) for subsequent measurements and acceptance results.** Lemon chose the recommended option (A) for all questions 1–8 in section 10. This work only documented the user's decisions. It involved no measurements, builds, execution, tque operations, or Git operations. The task number and name come from the request.

## 1. Decision process and rationale

Starting with the use cases in section 1 of the [detailed plan](../plans/TASK_CONTROL_DETAILED_PLAN.md), we propose workload limits, request freshness requirements, conditions for keeping input and rendering active, and finite resource limits, in that order. Section 13 of that plan covers functionality and safety, section 14 covers costs and measurement conditions, and D07 in section 15 records the item requiring user approval. Following D07 in section 6 of the [proposed method decision](../design/TASK_CONTROL_METHOD_DECISION.md), we do not derive passing thresholds by adding a margin to observed maxima or medians.

**The user adopted the following conditions on 2026-11-24. Their validity and feasibility had yet to be established at the time of the decision. See the [acceptance summary](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.md) for subsequent measurements and acceptance results.** References to proposals, recommendations, and estimates in sections 3–7 preserve the original rationale and alternatives. The answers in section 10 determine which proposals were adopted. We distinguish estimates from constants and control flow verified in the existing examples, observations in earlier reports, and capacity calculations. Earlier observations were already available, so we make no claim that the criteria were chosen without knowledge of the results. Base decisions on usage needs and freeze the approved version before taking additional measurements. If a target is missed, reconsider the approach or use case. Changing criteria to match measurements requires a new decision by the user and a documented reason.

Under user decision 1 as specified for this work, **the only mandatory condition is to keep periodic per-instruction checks out of the normal path. Assess other changes individually.** Do not add mandatory requirements for identical machine code, zero entry branches, or zero timing difference. The user decided the questions on the approach on 2026-11-24. This document follows those decisions. Finalizing and publishing the approach remain on hold. The decisions do not establish that all gates in 1357 have passed.

## 2. Workloads identified in the examples

We examined the `examples/` file list and related sources. The following figures describe source constants and loop structure. They give no execution times.

| Reference | Verified facts | Use and limits |
|---|---|---|
| MAX-SQUARES, LEVEL-NOTE$, and BOARD in [sweeper.fs](../../examples/sweeper.fs) | Maximum 28×16 = 448 squares and 90 mines. The board allocates 448 bytes at 1 byte per square. | A concrete example of small board generation. It does not implement pathfinding. |
| PLACE-MINES, SET-NUMBERS, and EACH-AROUND in the same file | Building the candidate list scans the board. Mine placement iterates over the mine count. Numbering checks 8 possible directions per square. | For 448 squares, numbering requires 448×8 = 3,584 direction checks. This gives neither a Forth Op count nor a transfer size including random number state, the dictionary, and other data. |
| POOL, WAITING, UNCOVER, and FLOOD in the same file | POOL and WAITING each hold 448 cells. The program marks uncovered squares and expands to neighbors of zero squares. | The worker needs scratch space in addition to the board copy. Count each array as 448 × cell width without assuming a fixed cell size. Do not assume the complete program, including EXECUTE, rendering, and sound, can run unchanged under the worker's permission rules. |
| Loop at the end of MAIN in the same file and the final loop in [waterworks.fs](../../examples/waterworks.fs) | Both repeat `GAME-STEP 16 FRAME`. | These examples support a use case that keeps input and game logic running periodically. The argument 16 alone cannot establish 60 Hz presentation. |

The `examples/` list did not contain a suitable example from which to establish a workload for TUI search and aggregation or an I/O and computation pipeline. The TUI and I/O conditions below propose concrete new examples based on section 1 of the detailed plan. The 256×256 pathfinding board is also a proposed extension.

## 3. Proposed conditions by use case

Capacity units are KiB = 1,024 bytes and MiB = 1,048,576 bytes. Maximum queue time runs from successful submission to the start of execution. Compute time is separate. On expiry, report a timeout or a retryable failure so the caller can observe the missed deadline. Distinguish the target for result publication after submission from the target for reclaiming owned resources.

The entire table is an **estimate** of the proposed initial scope. Frequencies refer to sustained loads the system should accept. Overload handling remains bounded.

| Use case and computation | Proposed input and result sizes | Proposed submission rate and freshness | Proposed maximum queue time and publication target | Proposed snapshot capture |
|---|---|---|---|---|
| G1 Game pathfinding on a 256×256 board, breadth-first search with 4 neighbors and each vertex finalized once | Up to 128 KiB of input including 65,536 bytes of terrain, endpoints, and version. Up to 65,536 vertices and 262,144 direction checks. At most 65,536 vertex IDs of 32 bits each give a 256 KiB path. Result limit including metadata is 512 KiB. | Up to 10 requests/s per screen. Keep 1 running request and only the newest 1 waiting. Cancel the replaced request and discard stale results. | Queue 50 ms, submission to publication 100 ms. Frames without a result use the previous path or display a calculation indicator. | Capture once when the scene code is finalized. Include movement and terrain changes in input. Avoid capture per request or frame. |
| G2 Map generation, covering mine placement and numbering on the existing 448-square board and an extension up to 256×256 | The small example uses a 448-byte board plus seed and settings. The extension uses 1 byte per square and up to 4 terrain scans. Input and result limits are each 128 KiB. Bound random retries. | 1 request per load or regeneration, sustained rate up to 1 request/s. At most 1 queued request. | Queue 100 ms, submission to publication 500 ms. Keep cancellation and progress display active during loading. | Capture before loading and reuse the snapshot across generations. |
| T1 TUI search for a fixed string and simple per-line aggregation | Up to 2 MiB of input including 1 MiB of text, search string, and version. Search string up to 256 bytes. Up to 1,000 displayed candidates × 16 bytes = 16,000 bytes. Result limit including totals and metadata is 64 KiB. Return a count and a truncation flag for remaining matches. Arbitrary regular expressions are out of scope. | Submit after 100 ms without input, up to 10 requests/s. Keep 1 running and 1 waiting, replacing older requests with the latest search string. | Queue 100 ms, submission to publication 200 ms, separate from the 100 ms input pause. Input and cursor movement continue during computation. | Capture on document open and search code changes. Update text and search string through copied input. |
| I1 I/O and computation, checksums and byte counts on chunks already read | Each chunk is 64 KiB with at most 2 scans. Input limit 128 KiB, result 4 KiB. Include chunk number and stream version to restore order. | Sustain 20 chunks/s = 1,280 KiB/s of payload. Up to 4 waiting requests. When full, throttle reads for computation while continuing to drain other I/O. | Queue 200 ms, submission to publication 250 ms. Avoid a synchronous join on the main thread. | Capture once when the connection and processing code are finalized. Reuse across chunks. |

The G1 limit on vertex finalization and G2 scan limit are proposed computational contracts. They do not measure existing example performance. The 4 scans in extended G2 process 262,144 squares. This does not specify scaling the original mine placement algorithm unchanged.

| Proposal | Rationale for users | Alternatives | Additional measurements if adopted |
|---|---|---|---|
| G1 | Favor a fresh route over a backlog of old movement requests. Provide space to transfer the full board and longest path. | Limit coverage to the existing 448 squares, partition large boards, or return only the next waypoint. | Measure submission through publication and reclamation by obstacle density, unreachable target, and longest path. Check responsiveness during request replacement in use. |
| G2 | Regeneration need not run every frame. Loading feedback and cancellation can take priority. | Split small boards into cooperative steps on the main thread without a separate VM. Allow up to 1 second for loading. | Measure small and extended examples separately. Include seed, maximum work, input copy, cold restore, and cancellation in total time. |
| T1 | Limit retained matches to what can be displayed. Drop outdated searches while typing continues. | Reduce input to 256 KiB. Process larger documents by page with a 500 ms allowance. | Measure total time and input display response with maximum matches, no matches, long lines, continuous input, and truncated results. |
| I1 | Use a small number of chunks for backpressure so pending computation cannot block draining stdout and other streams. | Use 16 KiB chunks at a lower supply rate. Limit aggregation to Zig or split it cooperatively. | Measure sustained supply, bursts, slow reclamation, waits at capacity, and simultaneous I/O draining and computation. |

There is no promise of meeting all maximum use case rates simultaneously. Initial acceptance evaluates each use case alone and fairness under mixed loads separately. Under mixed loads, preserve response, cancellation, and resource bounds. Apply backpressure or expire requests that cannot meet their publication deadlines. Keeping only the newest 1 queued game or TUI request is an application policy proposal. It leaves the general queue specification open.

## 4. Proposed concurrency and memory budget

**Estimate.** The initial recommendation is **1 concurrent worker in addition to the main VM, 4 queued requests overall, 16 registry entries, and 128 MiB of additional task memory**. Start with enough capacity for interaction on a single screen and limited I/O lookahead. The 16 entries include running, queued, and finished tasks awaiting reclamation. Completed records cannot accumulate without limit.

[Section 3A of 1356](../development/TASK_CONTROL_PROTO_1356.md) gives 75,787,344 bytes (about 75.8 MB or 72.28 MiB) for the VM's State and separately allocated Storage. The 76 MiB below is a budget that accommodates this size. It does not use measured performance to set a passing speed. This amount includes the VM's internal Forth stacks. Avoid counting them again.

| Additional storage | Proposed budget | Bounds, calculations, and accounting |
|---|---:|---|
| Worker VM | 76 MiB | 1 VM. Running, initializing, and retained because stopping failed all count against the same single slot. |
| Snapshots and capture buffers | 12 MiB | 4 MiB per version, up to 3 versions including old, current, and being captured. Count an older version still referenced. Reject submissions for dictionaries over capacity or reconsider the use case. |
| Plan, relocation, and permission check workspace | 8 MiB | Total including shared and temporary areas. Actual requirements checked on 2026-12-31 were 141,544 bytes for Plan, 174,096 bytes for image creation, and 75,776 bytes plus 5 bytes per word for permission checks (403,451 bytes for the maximum 65,535 words). Concurrent use totals about 0.69 MiB. |
| Input, results, and copies in transit | 16 MiB | Common maximum 2 MiB per input and 512 KiB per result. Also check the 16 MiB aggregate limit. The 16 entries cannot all use the individual maxima unconditionally. Count both copies while source and destination coexist. |
| Diagnostics and dedicated Writer output | 1 MiB | 16 KiB per record, 256 KiB for 16 records. The remainder covers copies in progress and fixed overhead. Return a failure on overflow and keep output off the main output stream. |
| Queue, registry, notifications, and cancellation tokens | 1 MiB | 4 queued tasks, 16 registry entries. Count input payloads only under the 16 MiB allowance above. |
| OS thread stacks and related storage | 4 MiB | Additional storage for the worker and helpers, separate from Forth stacks. Check reservation, commitment, and guards per OS. |
| Allocator metadata, rounding, and unclassified margin | 10 MiB | Classify storage after measurement. Unexplained recurring costs must not accumulate here. |
| Total | **128 MiB** | Additional budget excluding the main VM, existing images/audio, and existing host resources. |

**Estimate.** Target at most 128 MiB each for reserved and committed task memory and report resident memory separately. A low WorkingSet does not justify raising the allowance. Also report the process total including existing resources such as the main VM. If using a pool, count idle VMs against the same budget. Release the current VM before creating the next one.

If a VM cannot stop, the proposal keeps its 1 slot occupied and rejects new execution. Count the retained VM and avoid creating a succession of replacements. Neither premature release nor forced thread termination is an acceptable way to meet deadlines.

An alternative is 2 workers with an additional 256 MiB. Select it if the user requires independent requests to run concurrently. It would require 152 MiB for VMs and renewed approval of the breakdown and aggregate limits for the remaining 104 MiB. Registry and snapshot counts would not automatically double. For a smaller budget, compare a different design for VM capacities with cooperative execution or a Zig-only approach.

Further measurements need to cover reserved, committed, and resident memory after touching all pages, peak memory during snapshot turnover, simultaneous retention of maximum input and result sizes, and retention after failures, cancellation, delayed cleanup, or inability to stop. Test size boundaries and allocation failures reproducibly and separately from speed. These checks correspond to AC-09–14 and AC-21–24 in the acceptance table.

## 5. Proposed native workload and cancellation limits

**Estimate.** Use one G1 terrain map or one I1 payload chunk as the common subdivision unit. Limit **one native operation without a cancellation checkpoint to 64 KiB**. Count bytes written for FILL and ERASE and bytes transferred for MOVE. When a native operation processes multiple regions, limit the total across all regions. Also bound the maximum number of bytes examined by searches and comparisons. Define separate iteration limits for native operations that cannot be expressed in bytes. Exclude words without defined limits.

The 64 KiB limit alone cannot guarantee completion within a given time. We still need an audited allowlist, finite length checks, and an assessment of the need for internal native checkpoints. This allowance excludes synchronous OS waits and unbounded retries. The 1024 Op interval is a prototype setting. It carries no timing guarantee or final recommendation here.

| Interval | Proposed limit | Rationale |
|---|---|---|
| Request to stop | Within 10 ms for all uses | When switching to a new action, end the old computation in less than 1 cycle at 60 Hz. |
| Request to completed reclamation | Within 100 ms for all uses | Return the VM slot for the next request within the interactive update interval for games and TUIs. |
| Cancellation request while queued to publication of terminal cancellation status | On the next main loop pass and within 10 ms | Evaluate a path that can release input and snapshot references before execution starts. |

The stop point is when worker Forth/native execution has returned and will no longer access the input or related data. Reclamation ends after join, wait deregistration, processing owned buffers, registry cleanup, and release of execution-side VM and snapshot references. Account separately for a small terminal record retained by an external handle. Start timing at the beginning of the cancellation API call, including the delay before setting the token.

Alternatives include splitting native work into 16 KiB units while keeping the stop target, handling larger regions with internal native checkpoints, or relaxing the interaction requirements to allow 50 ms for stop and 500 ms for reclamation. The last choice would narrow support for frequent request replacement in games.

Additional measurements should cover pure Forth, the maximum workload for every allowed native operation, requests immediately before, during, and after native execution, first page touches, load contention, and all phases including notification, copying, and release. Diagnose inability to stop as a limit violation. Verify safe retention and cleanup of independent resources under AC-23/24. Expiry of a deadline never establishes that execution has stopped.

## 6. Proposed costs for input, rendering, submission, and reclamation

**Estimate.** Target 60 Hz (16.67 ms per cycle) in normal operation. Task management, input copying, and applying results together should occupy the main thread for **at most 1 ms per pass**. This leaves about 15.67 ms for the game itself, rendering, and existing I/O. If the cost including large copies exceeds 1 ms, split work at the boundary or reconsider the copying method or use case.

Target at most 16.67 ms from receiving input to updating state, with the change visible on screen within 2 cycles (33.34 ms). For TUIs, target an input state update within 16.67 ms and a terminal display update within 50 ms. Keep the same input target for I/O applications and continue draining other streams when the computation queue fills.

“No dropped frames” means that adding tasks should introduce no deadline misses when the baseline with the same display workload fits within the cycle. Worker computation need not finish every frame. Logical frame completion, backend rendering completion, and physical presentation occur at different times. A backend that cannot observe physical presentation cannot establish input-to-screen performance.

Capture snapshots on the loading screen, separately from normal operation. **Estimate.** Target no more than 50 ms of main thread occupancy during capture and at most 100 ms from the start of capture to readiness for submission. Readiness means the moment `TASK-SNAPSHOT` returns an ID, per Lemon's decision A on 2026-11-25 in the [1396 report](../development/TASK_CONTROL_IMPL_1396.md). Per-frame capture is outside the scope. Perform restoration, permission checks, and initialization on the worker. Count them toward the submission-to-publication targets in section 3. Retrieve published results on the next loop pass and aim to reclaim resources within 100 ms of publication.

Alternatives include 30 Hz (33.33 ms per cycle), requiring normal frame intervals even during snapshot capture, or allowing 200 ms for capture while explicitly displaying a loading pause. At 30 Hz, decide each target separately. Avoid automatically doubling input and stop allowances.

The screen check in 1394 ends at completion of backend rendering. It excludes light emission from the panel, so it cannot verify physical presentation. Also distinguish draining to a terminal writer from the terminal emulator updating its display. See sections 3 and 7 of the [1394 report](../development/TASK_CONTROL_IMPL_1394.md) for endpoints and limits of coverage.

In further checks, record timestamps for input injection, receipt, state update, draw request, completion, and presentation where observable. Record frame deadline misses, longest stall, lost input, and progress per stream. Compare a baseline without computation at identical rendering load against maximum load for each use case, continuous replacement, and a full queue. Exercise real input, displays, and terminals in addition to fake clock tests. These checks correspond to AC-02, AC-15–20, and AC-25. Omit the previously waived real-environment test for lack of DwmFlush support.

## 7. Proposed acceptable changes to the normal path

Keeping periodic per-instruction checks out of the normal path is mandatory. Show Lemon the generated artifacts and the following evidence for changes to entry branches, State layout, recovery paths, and code placement. Meeting numeric guidelines does not grant automatic approval.

**Estimate.** The following initial guidelines aim to preserve frame headroom and limit growth of distributed binaries. They were chosen independently of the timing differences in 1356 and size increases in 1355.

| Item | Recommended initial guideline | Rationale and alternatives |
|---|---|---|
| Single-VM execution time without a worker | For each workload, at most 1% increase in the median and 2% in p95. Do not average improvements and regressions across workloads. | Preserve nearly all of the main computation budget. Alternatives are to allow up to 3% or to assess generated changes individually without a numeric gate. |
| Startup to ready | At most 10 ms increase in the median and 20 ms in p95. | Limit delay before interactive use. Alternatively, defer initialization until the first task and assess the total time for its first submission. |
| Executable and code size | For the same configuration, aim for executable growth of at most 256 KiB and 10%, and .text growth of at most 128 KiB and 10%. | Account for both fixed overhead in a small CLI and relative growth in small builds. Alternatively, separate feature-enabled and disabled builds and judge growth by configuration. |

For further measurements compare baseline A and candidate B with **a control A' that has the same structure including worker support but omits the entry check at compile time**. Record the exact differences between A and A' and what was removed. Avoid attributing the entire difference from B to entry overhead. Also plan comparisons of layout effects with several link orders, padding choices, and executables. Treat CALC, XT, DEFERRED, INTERPRET, and real use separately and compare normal-path disassembly again. This corresponds to AC-29. Matching sizes alone do not establish unchanged machine code or speed.

## 8. Proposed common procedure for additional measurements

**Before seeing results**, freeze the adopted usage conditions, input fixtures, target intervals, trial counts, run order, and exclusion rules. **Estimate.** Start with 3 runs of 10 minutes per OS and interactive case, and 1,000 cancellation trials per phase for pure Forth and each native operation. For normal-path timing, define independent process repetitions and warmup in advance. If variation between A and A' precludes assessing the 1% guideline, report the result as inconclusive. Never discard unfavorable repetitions after the fact.

For the timing targets in sections 3, 5, and 6, consider accepting a case when its observed maximum over the specified trials is within the target. Also report the median, p95, raw values, and number of overruns. This gives no hard real-time guarantee. For section 7, apply that section's median and p95 guidelines and disclose the maximum too. Combine results from different trial counts or environments only with justification.

| Additional check | Distinctions to preserve | What the result can inform |
|---|---|---|
| Initialization and restoration | Test a new VM, a fully reinitialized reused VM, and restoration of a warmed VM separately. Also record cold startup, page touches, relocation, and permission checks. | The restore result in 1356 cannot represent a warmed pool. Verify prevention of residual state before considering pooling. |
| Full path | Submission start → input copy → queue → initialization/restoration/checks → computation → result copy/publication → retrieval → reclamation | Fill gaps in total time and main thread occupancy per use case and in stop-to-reclamation time. |
| Memory | Each allowance in section 4 and the whole process, reserved/committed/resident memory, all pages touched, and peak retention | Assess worker count, finite limits, and overload rejection. |
| Normal path | A/B, A/A', layout differences, startup, and actual use | Establish reproducibility of timing differences and provide evidence for individual decisions on code changes. |
| Responsiveness in actual use | Maximum inputs and results, replacement, queue saturation, continuous I/O supply, success, failure, and cancellation | Confirm progress of display, input, and draining, and check that stale results are discarded. |

Under section 14 of the detailed plan, obtain Lemon's separate approval before running timing measurements and arrange to stop other applications as required. The request covered documenting user decisions only. It did not authorize running the checks above. Ask Lemon before each additional measurement. Record OS, CPU settings, Zig version, optimization, word set configuration, source and executable SHA-256 values, inputs, warmup, repetitions, order, backend, capabilities, and all raw data. Keep results separate for Windows, Linux under WSL, and Mac hardware. Cross-builds cannot replace those runs.

Meeting timing targets cannot fill gaps in checks of functionality, ownership, or prohibited words. AC-01–29 in the [acceptance table](../validation/TASK_CONTROL_ACCEPTANCE.md) require separate checks against the corresponding contracts and implementations. Completing this document alone does not change an acceptance verdict or close a task.

## 9. Earlier observations for reference only

These figures come from existing reports. This work collected no new observations. Numerical proximity is no reason to adopt a target, and this section makes no pass/fail judgments on sections 3–7.

| Source and conditions | Reported observations | Relevance and limits |
|---|---|---|
| [1356](../development/TASK_CONTROL_PROTO_1356.md), section 3A. Windows 11, Ryzen 7 7700, Zig 0.17.1, ReleaseFast, debug=false, dedicated host | Logical VM size 75,787,344 bytes. Across 8 VM allocations, reserved and committed sizes were each 75,788,288 bytes. | Known base cost for memory budgeting. Excludes snapshots, OS stacks, copies in transit, and other storage. |
| Same report, A | Warm median for allocate + init was 94.000 µs with already_zero=true and 8,089.550 µs with false. | True assumes guaranteed zero-filled allocation and defers the first page touch cost. Arbitrary allocators cannot necessarily skip initialization. |
| Same report, B, 176,831-byte fixture | Median encode 559.400 µs, restoreFresh 317.700 µs, restore 8,295.950 µs | These figures do not cover the 4 MiB limit. Restore measures neither a warmed pool nor the total including checks, submission, and reclamation. |
| Same report, C, request to return from runAsWorker | PURE median 4.650 µs, p95 54.900 µs, maximum 91.600 µs. Dedicated 1 MiB FILL gave 919.500 / 1,722.100 / 2,031.400 µs, respectively. | Reclamation is excluded. Do not scale the 1 MiB result proportionally to predict stop time for 64 KiB. |
| Same report, D, comparison of medians for fixed executables | CALC −2.89%, XT +2.79%, DEFERRED +3.23%, INTERPRET −1.23% | Entry cost remains mixed with layout and optimization effects. Assess section 7 separately without automatically converting observations into verdicts. |
| [1355](../development/TASK_CONTROL_PROTO_1355.md), sections 4–6 | On Windows fast, executeWord changed from 2,515 to 2,729 bytes and plain runOperations from 11,295 to 10,051 bytes. State sizeof stayed constant while its internal layout changed. Periodic cancellation checks were separate from plain execution, but entry, recovery, and other code changed. | A smaller function does not establish zero overhead. Whole executable and .text budgets differ from comparisons of individual functions. Linux results are static analysis and give no hardware response times. |

## 10. User decisions (2026-11-24)

Lemon selected the recommended option (A) for all questions 1–8 on 2026-11-24. The following decisions define conditions of use. They give no performance guarantee or acceptance verdict. No measurements were taken as part of that decision.

| Question | Decision date | Answer and adopted conditions |
|---|---|---|
| 1. Workload and submission rate | 2026-11-24 | A. Adopt section 3. Test G1/G2/T1/I1 individually. There is no guarantee of all rates simultaneously. |
| 2. Queue, publication deadlines, and behavior at capacity | 2026-11-24 | A. Adopt section 3. Keep only the newest 1 queued game/TUI request. Apply backpressure at 4 waiting I/O requests. Report missed deadlines explicitly. |
| 3. Concurrency and additional memory | 2026-11-24 | A. Use 1 worker, an additional 128 MiB for tasks (section 4 breakdown), and 16 registry entries. |
| 4. Snapshots | 2026-11-24 | A. Allow 4 MiB per version and up to 3 versions (old, current, and being captured). Capture during loading and reuse during normal operation. |
| 5. Native workload and cancellation | 2026-11-24 | A. Limit native work without checkpoints to 64 KiB per call. Stop within 10 ms and complete reclamation within 100 ms of the request. For queued requests, publish terminal cancellation status on the next main loop pass and within 10 ms. |
| 6. Response and snapshot capture | 2026-11-24 | A. Normally run at 60 Hz. Limit main thread occupancy for task management to 1 ms/pass. Update state within 16.67 ms of input, the screen within 2 cycles, and the TUI terminal within 50 ms. Limit main thread occupancy for snapshot capture to 50 ms. Allow at most 100 ms from capture start to submission readiness and 100 ms from publication to reclamation. |
| 7. Normal path | 2026-11-24 | A. Prohibit periodic per-instruction checks. Lemon will judge changes individually using the section 7 guidelines and generated differences. For each single-VM workload, aim for at most 1% growth in median execution time and 2% in p95. For startup, allow 10 ms median and 20 ms p95 growth. Limit executable growth to 256 KiB and 10%, and .text growth to 128 KiB and 10%. Meeting the guidelines does not imply automatic approval. |
| Changes to 3 and 4 (Issue #17) | 2027-01-01 | Raise the snapshot limit to 16 MiB per version. If the main instance's size will not fit in the worker's 76 MiB allowance, set the worker's `m` to 16 MiB or 24 MiB. Keep the additional 128 MiB, 1 worker, and maximum of 3 snapshots unchanged. |
| Applying 5 and 6 to large dictionaries (Issue #17) | 2027-01-01 | Keep the targets. Windows 11, Ryzen 7 7700, distribution build, `-m 256M`, approximately 14.5 MiB snapshot (Apple2GSemu dictionary), 20 runs × 2 per condition. Capture occupied the main thread for 47.9–50.0 ms (limit 50 ms). Submission to result took 26–30 ms. Cancellation to termination during worker preparation peaked at 11.2 ms, about 1 ms over the 10 ms target. After execution began it took at most 0.16 ms. |
| 8. Additional measurements | 2026-11-24 | A. Adopt section 8. Freeze conditions, inputs, trial counts, order, and exclusions first. Include the A/A' control, warmed restoration, submission through reclamation, and real use response. Start with 3 × 10 minutes per OS and interactive case, and 1,000 cancellation trials per phase. Ask Lemon before each run. |
