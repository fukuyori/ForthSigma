# Task 1382 — Preparing Windows and Linux hardware acceptance

English · [日本語](TASK_CONTROL_IMPL_1382.ja.md) · [Index](README.md)

> For current fixed values and rerun procedures, see “2026-11-25 Decision B” near the end. Earlier fixed values and results below are retained as history.

Author — Roku. Baseline `6a1b387009e8af9adc27730644becc8b1b748a21`. No Git commits, branch changes, pushes or tque changes. Full speed measurements are outside this preparation.

Added instruments, maximum workloads and runner and fixed the reduced plan for 2026-11-24. Full measurements and hardware acceptance assessment were pending and completed later. Missed phases, OS memory sampling intervals and unsupported AC-29 comparisons remain limitations described below. Automated test success cannot establish hardware acceptance for every AC item.

Deliverables include the [measurement plan](../plans/TASK_CONTROL_ACCEPTANCE_PLAN.md), [English guide](../manual/TASK_CONTROL_ACCEPTANCE_MANUAL.md), [Japanese guide](../manual/TASK_CONTROL_ACCEPTANCE_MANUAL.ja.md) and [runner](../../tests/scripts/run-acceptance.py).

## 1. Classification and method by item

(a) denotes automated tests, (b) D07 measurements and (c) manual checks. Multiple categories appear where required. Run and record Windows and Linux independently. Claude handles Linux on the separate user-designated machine at `/home/fuk/source/zig/ForthSigma`. These results cannot serve as WSL evidence. Task 1383 covers macOS.

Commits in the existing evidence column identify the last updates to the relevant documents. They indicate no retesting at those points. All are included in this assignment's baseline. Section 5 lists test names.

`A` = `python tests/scripts/run-acceptance.py --only test runtime plain`. Run all tests including those in the files listed below. `E` = `--only examples` from the same runner, `C` = `--only matrix` and `D` = `--only docs`.

| AC | Category | Acceptance method and tests | Existing implementation evidence — document, section and commit |
|---|---|---|---|
| AC-01 | (a) | A — `src/tests/task_control_w1_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1373.md](TASK_CONTROL_IMPL_1373.md) “3. Test results”, `fa6b0db` |
| AC-02 | (a)+(c)+(b) | Run E as supporting evidence. Follow guide item AC-02 to check real terminals and resources. Use dedicated plan measurements for timing | [TASK_CONTROL_IMPL_1380.md](TASK_CONTROL_IMPL_1380.md) “3. Windows results”, `39e23f9` |
| AC-03 | (a) | A — `src/tests/task_control_1384_test.zig`, `task_control_w1_test.zig`, `task_permissions_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1384.md](TASK_CONTROL_IMPL_1384.md) “5. Tests and results”, `6f5d596` |
| AC-04 | (a) | A — `src/tests/task_cancel_memory_test.zig`, `task_job_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1362.md](TASK_CONTROL_IMPL_1362.md) “Tests and results”, `83987a2` |
| AC-05 | (a)+(c)+(b) | Run E as supporting evidence. Follow guide item AC-05 to check real terminals and resources. Use dedicated plan measurements for timing | [TASK_CONTROL_IMPL_1380.md](TASK_CONTROL_IMPL_1380.md) “3. Windows results”, `39e23f9` |
| AC-06 | (a) | A — `src/tests/task_permissions_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1360.md](TASK_CONTROL_IMPL_1360.md) “Tests and results”, `6f5d596` |
| AC-07 | (a)+(b) | A — `src/tests/task_snapshot_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1359.md](TASK_CONTROL_IMPL_1359.md) “Tests and results”, `6f5d596` |
| AC-08 | (a) | A — `src/tests/task_snapshot_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1359.md](TASK_CONTROL_IMPL_1359.md) “Tests and results”, `6f5d596` |
| AC-09 | (a)+(b) | A — `src/tests/task_transfer_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1361.md](TASK_CONTROL_IMPL_1361.md) “Tests and results”, `6f5d596` |
| AC-10 | (a) | A — `src/tests/task_results_test.zig`, `task_public_api_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1365.md](TASK_CONTROL_IMPL_1365.md) “Tests and results”, `83987a2` |
| AC-11 | (a) | A — `src/tests/task_state_machine_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1367.md](TASK_CONTROL_IMPL_1367.md) “Tests and results”, `fa6b0db` |
| AC-12 | (a) | A — `src/tests/task_ledger_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1364.md](TASK_CONTROL_IMPL_1364.md) “Tests and results”, `83987a2` |
| AC-13 | (a)+(b) | A — `src/tests/task_queue_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1366.md](TASK_CONTROL_IMPL_1366.md) “Tests and results”, `83987a2` |
| AC-14 | (a) | A — `src/tests/task_wait_reproduction_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1372.md](TASK_CONTROL_IMPL_1372.md) “5. Tests and results”, `cfac327` |
| AC-15 | (a) | A — `src/tests/task_wait_reproduction_host_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1372.md](TASK_CONTROL_IMPL_1372.md) “5. Tests and results”, `cfac327` |
| AC-16 | (a) | A — `src/tests/task_wait_host_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1369.md](TASK_CONTROL_IMPL_1369.md) “Tests and results”, `fa6b0db` |
| AC-17 | (a) | A — `src/tests/task_paint_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1370.md](TASK_CONTROL_IMPL_1370.md) “5. Tests and results”, `83987a2` |
| AC-18 | (a)+(c)+(b) | Run E as supporting evidence. Follow guide item AC-18 to check real terminals and resources. Use dedicated plan measurements for timing | [TASK_CONTROL_IMPL_1379.md](TASK_CONTROL_IMPL_1379.md) “5. Tests and results”, `39e23f9` |
| AC-19 | (a) | A — `src/tests/task_schedule_host_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1387.md](TASK_CONTROL_IMPL_1387.md) “Tests and results”, `fa6b0db` |
| AC-20 | (a)+(c)+(b) | Run E as supporting evidence. Follow guide item AC-20 to check real terminals and resources. Use dedicated plan measurements for timing | [TASK_CONTROL_IMPL_1380.md](TASK_CONTROL_IMPL_1380.md) “3. Windows results”, `39e23f9` |
| AC-21 | (a)+(b) | A — `src/tests/task_reap_reproduction_host_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1376.md](TASK_CONTROL_IMPL_1376.md) “Tests and results”, `abadd1b` |
| AC-22 | (a) | A — `src/tests/task_reap_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1374.md](TASK_CONTROL_IMPL_1374.md) “Tests and results”, `cfac327` |
| AC-23 | (a) | A — `src/tests/task_reap_reproduction_host_test.zig` (all tests in section 5). Recheck existing injection, ordering and state assertions on this candidate | [TASK_CONTROL_IMPL_1375.md](TASK_CONTROL_IMPL_1375.md) “Tests and results”, `cfac327` |
| AC-24 | (a)+(c)+(b) | Run E as supporting evidence. Follow guide item AC-24 to check real terminals and resources. Use dedicated plan measurements for timing | [TASK_CONTROL_IMPL_1376.md](TASK_CONTROL_IMPL_1376.md) “Tests and results”, `abadd1b` |
| AC-25 | (a)+(c)+(b) | Run E as supporting evidence. Follow guide item AC-25 to check real terminals and resources. Use dedicated plan measurements for timing | [TASK_CONTROL_IMPL_1380.md](TASK_CONTROL_IMPL_1380.md) “3. Windows results”, `39e23f9` |
| AC-26 | (a)+(b) | C — C00–C16 word registration, build and regression. Skips never count as hardware passes | [TASK_CONTROL_IMPL_1381.md](TASK_CONTROL_IMPL_1381.md) “3. Windows plan and results”, `33f37f7` |
| AC-27 | Outside scope | macOS execution belongs to 1383 | Acceptance matrix section 3 |
| AC-28 | (a) | D and C — Check the 58 public words, English/Japanese HELP, full word references and README. Outstanding hidden word/HELP items in the configuration test document were checked later | [TASK_CONTROL_IMPL_1379.md](TASK_CONTROL_IMPL_1379.md) “5. Tests and results”, `39e23f9` |
| AC-29 | (a)+(b) | Normal ReleaseFast/debug=false A/B/A′ disassembly and size comparison. See 1386 sections 2, 6 and 8. Current candidate disassembly comparison is unsupported. PE/ELF .text extraction is implemented in the size group | [TASK_CONTROL_IMPL_1373.md](TASK_CONTROL_IMPL_1373.md) “3. Test results”, `fa6b0db` |

For AC-21 distinguish consecutive execution of fresh VMs on the same Queue/worker from reuse of internal VM state. The former cannot establish performance or safety of a warm VM pool. Under AC-03, rejecting EXECUTE and similar operations satisfies the contract. These tests do not permit every path.

## 2. Fixed plan incorporating user decisions

Following the 2026-11-24 decision, set creation/execution cancellation to 25 targets × 100 trials, representative native FILL/MOVE/COMPARE/SEARCH/ROLL to 3 phases × 100 trials each, queued cancellation to 100 trials and interactive workloads to 1 run of 10 minutes per case. Record this reduced plan in the plan and results.json, distinguishing it from the formal starting point in usage conditions section 8. The plan also specifies extra checks only for items whose observed maximum exceeds 80% of target.

Before measurement the runner checks the required plan SHA-256 and saves an identical copy and hash. It rechecks equality at exit. Claude conducts full measurements on Windows and Linux. Roku recorded and evaluated no acceptance timing samples in this round.

## 3. Instruments implemented and limitations

Added `-Dtask-acceptance=true`, default false. It adds fixed-storage atomics and required clock reads on the ordinary ReleaseFast/debug=false path. Set task-trace false and run separately from the 06-H breakdown. Batch main logs after each interval.

- Capture request → runner stop, request → task resource collection, queued cancellation → publication, submission → publication and publication → collection. Collection occurs after physical handback/retirement when the ledger, input, result, execution references, VM and slot are released. The shared worker is never joined separately for each task.
- Capture one Service.poll management turn, main occupancy of the entire TASK-SNAPSHOT API and time to submission readiness. Include initial service initialization. Save captured image bytes as well.
- Capture pipe injection → marker receipt after state store. This upper bound includes transport, scheduling and output. Physical screen updates require manual checks under both language editions of the guide.
- Record Windows VirtualQueryEx/PrivateUsage/WorkingSet and Linux smaps Size/accountable mappings/Rss plus private/shared/stack/swap. Save peak differences between baseline and load, the 128MiB budget and the 80% rule to JSON. Sampling every 10ms cannot prove absolute peaks or category attribution.
- Use normal binaries for startup ready receipt and PE/ELF executable and .text sizes. Claude prepares control A with the same configuration.

Implemented G1 open/walled/serpentine 256×256 boards, G2 deterministic mine and neighbor-count generation at widths 28–256, T1 at 1MiB and I1 replenishing 64KiB chunks up to 1 running plus 4 queued. I1 initially keeps the worker busy to create 4 waiting entries, then releases it. Main I/O remains separate from worker permissions. Assert Forth result state, G1 vertex count, G2 representative cells, T1 count and I1 checksum.

Exclude cases where creation had passed the target phase at request time or native intervals could not be classified from valid timing samples for that phase. Retain raw data and missing observations. Making 100 requests cannot guarantee 100 valid phase samples. Checked 3 Snapshot generations of about 3.45MiB, short of the 4MiB limit itself. VM pools, warm restoration, A/A′/B single-VM comparisons, disassembly capture and native display/audio hardware integration were unsupported or pending. Subsequent work completed them except VM pools and warm restoration, which were deferred without measurements. No overall AC-29 or hardware pass is claimed here.

## 4. Verification during earlier preparation

The following checks used Windows PowerShell and Zig 0.17.1. Full measurements, Linux runs and manual hardware checks followed later.

| Check | Result and evidence |
|---|---|
| `zig build test --summary all` | Passed. 25/25 steps, 1655/1688 passed, 33 skipped. `.work/acceptance/test.log` |
| runner `--only runtime plain docs examples` | Passed. `.work/acceptance/20261124T091346Z-02dcd76a/results.json` |
| `zig build runtime-test --summary all` | Passed. 8/8 steps. See runtime.log from the run above |
| `zig build test -Ddebug=false --summary all` | Passed. 25/25 steps, 1580 passed and 108 skipped. plain.log |
| Normal and diagnostic ReleaseFast builds | Both passed. Separate normal-build and trace-build |
| Existing example driver | 15 groups passed. Saved in examples.log and examples-raw |
| `python scripts/check-docs.py` | Passed with 0 findings. Final check in `.work/acceptance/20261124T094206Z-44c16cbc/docs.log` |
| Cancellation smoke | 25 phases × 1 run passed. Final smoke run in `.work/acceptance/20261124T092053Z-1f8c46e8/`. No timing differences or speed statistics calculated |
| Startup/size smoke | Passed. Functional check with the same normal executable for A and B. `.work/acceptance/20261124T093125Z-c78696ab/`. ready_ns is null |
| PE/ELF sections | Format checks passed on an actual Windows PE and synthetic ELF32/64 in both byte orders. No Linux execution. Latest size smoke in `.work/acceptance/20261124T092128Z-3302bfa3/` |
| Selection by AC | Final runner expanded `--only AC-02` to examples/runtime and passed. `.work/acceptance/20261124T092048Z-6994440e/`. Manual checks remain separate |
| Python syntax and statistical boundaries | py_compile passed. Checked empty set, even-count median, nearest-rank p95 and exceedance count |
| Starting measure without prior confirmation | Argument validation exited 2 without launching the executable |
| `zig fmt --check` on modified files | No Zig files changed, so none applied. An informational run on existing build.zig detected formatting issues and exited 1. Existing files were unchanged |

All 17 native Windows configurations C00–C16 passed with fresh-cache. Results are in `.work/acceptance/20261124T091516Z-efe608b3/results.json`. Configuration details are in `matrix-raw/results.json`, commands.json and logs in that directory, with artifact hashes in `matrix-binaries.json`. Original executables remain in `.work/task-public-matrix/`.

Runtime passes/skips by configuration follow. Skips due to disabled features or omitted hardware opt-in cannot count as display, audio or terminal passes.

| Configuration | Runtime passed | Runtime skipped |
|---|---:|---:|
| C00 | 152 | 28 |
| C01 | 172 | 8 |
| C02 | 155 | 27 |
| C03 | 175 | 7 |
| C04 | 152 | 28 |
| C05 | 172 | 8 |
| C06 | 155 | 27 |
| C07 | 175 | 7 |
| C08 | 171 | 9 |
| C09 | 171 | 9 |
| C10 | 173 | 9 |
| C11 | 170 | 10 |
| C12 | 152 | 28 |
| C13 | 155 | 27 |
| C14 | 174 | 8 |
| C15 | 174 | 8 |
| C16 | 174 | 8 |

Elapsed times emitted by Zig in build logs were excluded from performance samples. No third-party code or libraries were added. All 5 new files also passed `git diff --no-index --check` without whitespace errors. External JSONL format checks used synthetic data only. Checks also verified rejection of duplicate trials and mixed diagnostic and ordinary selections.


## 5. Exact automated test names

This list comes from baseline sources. In A, test covers the whole suite, runtime explicitly reruns host integration and plain sets debug=false. The name plain has no ReleaseFast implication.

### src/tests/task_cancel_memory_test.zig

- `1373 job reads input writes result and isolates dictionary writes between jobs`
- `1373 every admitted memory builtin preflights before operand mutation`
- `1373 worker memory rejects protected regions overflow and native budget before effects`
- `1373 actual heap payload grant excludes its header free blocks and locals`
- `1373 native cancellation checks immediately before and after bounded memory work`
- `1373 memory gate covers primitive builtin call_builtin and word fallback encodings`
- `1373 default native limit accepts 64 KiB and rejects the next byte without writing`
- `1373 admitted memory builtins preserve ordinary results on granted data`
- `1373 all memory primitive Ops reject protected operands unchanged`
- `1373 copied inline body colon call and string literal cannot bypass gate`
- `1373 direct worker denies host probes and bounds variable stack work`
- `1373 variable stack preflight accepts exactly 64 KiB and rejects next cell`

### src/tests/task_control_1384_test.zig

- `1384 native executeWord reentry keeps worker mode and token`
- `1384 worker wordInLoop fallback and synonym keep restrictions`
- `1384 pending cancellation prevents native and data entry effects`
- `1384 scopes restore tokens across nested VMs and calling threads`
- `1384 worker rejects unverified DO family before operand consumption`
  (Update 2026-12-19 — Issue #9 changed this test to `1384 worker keeps compile-time loop builtins forbidden`.)

### src/tests/task_control_w1_test.zig

- `W1 cross-thread cancellation of BEGIN AGAIN without counted execution`
- `W1 worker ignores step_limit and keep_counting in debug configuration`
- `W1 cancellation survives nested colon frames and specialized operations`
- `W1 cancellation survives inline expansion inside a loop`
- `W1 native reentry retains an already active worker context`
- `W1 cancellation propagates through interpreted and compiled outer CATCH`
- `W1 pending cancellation is checked at loop entry and has a registered code`
- `W1 provisional exclusions reject dynamic execution and PAD`
- `W1 worker diagnostic registry refuses callbacks`
- `W1 rejects source interpretation and FAST-THROW at word and compiled boundaries`
- `W1 ordinary numeric minus 282 THROW remains catchable`
- `W1 successful worker entry restores ordinary VM context`

### src/tests/task_examples_test.zig

- `1380 public cancellation release and BYE reclaim every host allocation`
- `1380 public G1 replacement is accepted and expires while released runner is stop-unconfirmed`

### src/tests/task_ledger_test.zig

- `ledger capacity includes released running and unreclaimed terminal records`
- `ledger identity validation follows ResourceTable order and never wraps`
- `ledger terminal is immutable and cancellation is independent of outcome`
- `ledger RELEASE rejects external operations but preserves internal completion and refs`
- `ledger owner ending retains released and stopped-unconfirmed work`
- `default ledger has exactly sixteen slots including private reservations`
- `owner ending preserves terminal state and created rollback with outstanding refs`
- `ledger rejects invalid transitions without changing records`
- `ledger queued failure is separate from cancellation and execution completion`
- `ledger execution slots remain occupied until physical stop and submissions stay open`
- `sixteen slots count mixed states and released running records`

### src/tests/task_paint_test.zig

- `paint registration validates backend window and fixed target`
- `paint close reopen capability loss and notifications are retained`
- `paint notification failure stays observable`
- `paint lifetime generation exhaustion refuses registration`
- `POSIX drawing child pipe shares wake without consuming child input`
- `POSIX extra fd alone and cancellation after wait precheck`

### src/tests/task_permissions_test.zig

- `worker admission accepts optimized arithmetic BEGIN and recursive static calls`
- `worker admission rejects direct and indirect forbidden definitions`
- `worker admission decodes actual Op dispatch and inline bodies`
- `worker memory contract requires grants bounds write permission and native budget`
- `protected worker regions cannot be granted even for reading`
- `worker denies every non-admitted control operation in copied code`
- `worker builtin forms cannot hide forbidden implementations`
- `worker rejects protected overlaps before accepting payload grants`
- `worker admission rejects dirty state and counted settings individually`
- `worker admission covers word kinds strings malformed guards and builtin escapes`
- `worker admission checks compiled string and abort quote bodies`
- `worker gate invokes supplied checker and enforces total native budget`

### src/tests/task_public_api_test.zig

- `public Forth task lifecycle copies, short retry, nonconsuming and stale IDs`
- `public submission rejects missing and forbidden entries before acceptance`
- `public argument THROW preserves inputs and does not initialize host`
- `public handles are process unique and bound to the source VM`
- `public many wait returns duplicate clock events in index order and timeout together`
- `public failed ABI has nonconsuming diagnostics and no successful result`
- `public cancellation and release retain resources until worker handback`
- `public limits, busy capture, unavailable capability and exhausted identities`
- `public task operations reject the worker thread and missing host`
- `public many wait preserves inputs on Ctrl-C equivalent and combines IO reasons`
- `public host errors retain fixed outputs; capability absence does not register`
- `public old snapshot values survive ordinary writes and REPL recovery`
- `public allocation failure distinguishes exhausted budget from allocator failure`
- `public diagnostic adapters preserve queue expiry and stop codes without changing terminal state`
- `public VM execution exception is a diagnostic, not a failed state query`
- `public worker VM partition counts State and every Storage allocation`
- `public paint many validates arguments, backend, lifetime and simultaneous events`
- `public paint real native window wait (opt in)`
- `terminal wait releases snapshot version slot before another capture`

### src/tests/task_queue_test.zig

- `task queue bounded waiting cancellation release expiry and next sweep publication`
- `task queue deterministic host win and worker win repeated; notification recovery and join`
- `task queue deterministic cancellation before receipt and after runner entry`
- `task queue unresponsive retains worker slot and stop retains running completion`
- `task queue clock fault and per item deadlines are distinguishable`
- `task queue worker expiry and runner failure cancellation preserve diagnostics`
- `task queue failed completion notify recovers from real host Wake wait`
- `task queue private kick failure recovers and unstarted join succeeds`
- `task queue worker clock and wait faults retain cause and fail queued work`

### src/tests/task_reap_test.zig

- `reap every exit cause closes admission, releases queued records exactly once`
- `restore busy is nonmutating and retained references block collection`
- `running timeout retains storage and late handback is joined and reclaimed`
- `owner collection leaves other owners and shared worker available`
- `idle complete restore keeps host and worker open`
- `fresh VM result and shared Snapshot survive until reaper disposal`
- `main host hook handles QUIT ABORT BYE and rejects busy restoration`
- `unbound hooks and REPL typo preserve tasks`
- `finish uses real common Wake`
- `owner exit grants a fresh collection deadline and retains terminal refs`
- `terminal is published before retirement; collection and next execution wait for cleanup`

### src/tests/task_reap_reproduction_host_test.zig

- `1376 actual Execution cancellation then fresh VM successes and failure on one Queue`
- `1376 unreturned runner retains Budget Snapshot ledger and diagnostics until late return`
- `1376 production disposal matrix seals success failure cancellation RELEASE owner and BYE once`

### src/tests/task_results_test.zig

- `task results boundaries, retry and non consuming reads`
- `task results aggregate reservation and release`
- `task results failure and cancellation discard partial result and retain diagnostics`
- `task Writer exact limit, sticky overflow and cancellation precedence`
- `task results VM copy integration and allocation rollback`
- `task diagnostic boundaries and Writer shared budget failure`
- `task Writer preallocation, byte writes and successful output ownership`
- `task Writer worker handback and partial reservation lifetime`
- `task Writer empty output owns full reservation until completion destruction`

### src/tests/task_schedule_host_test.zig

- `stop deadlines retain resources and late handback restores worker`
- `shutdown preserves active storage and reports fatal exit until late return`
- `three rapid replacements survive coalesced wakes and cancelled runner handback`
- `three replacements when worker acquires the proposed waiting replacement`
- `schedule binding derives worker and dependency denial without caller flags`
- `schedule binding replaces FIFO cancels real queue and keeps failure atomic`
- `schedule binding rejects stale late success and completed results after replacement`
- `schedule binding ledger exhaustion throttles reads and collection resumes admission`
- `schedule binding stopped-unconfirmed VM accepts waiting work and expires it`
- `schedule binding bounds combined copies and gates final publication by generation`
- `schedule binding owner kind and stream isolate replacement and copying`
- `schedule queue acquisition race preserves old work when append fails`
- `schedule binding splits result diagnostic boundary within shared copy budget`
- `schedule binding rejects real worker runner outside any Forth execution scope`
- `schedule binding rejects foreign queue jobs without undefined behavior`
- `shutdown deadline ignores old stopped cancellation diagnostic`
- `handback synchronization rejects stale unresponsive mark before collection`

### src/tests/task_snapshot_test.zig

- `snapshot immutable versions resolve local entry after main changes`
- `snapshot FORGET and MARKER reject admission but keep running version alive`
- `snapshot complete restore invalidates only after successful preflight`
- `snapshot error abort and quotation abort do not change structural epoch`
- `snapshot typed and State append invalidate old versions`
- `snapshot library rollback invalidates previously captured epoch`
- `snapshot VM reference outlives external and admission owners`
- `snapshot fresh restore cannot inherit main host callbacks or runtime resources`
- `snapshot allocation failures release capture workspace plan storage and references`
- `snapshot rejects unrelated owners and fails closed on epoch exhaustion`
- `snapshot capture rejects each incomplete transaction state`
- `snapshot image byte limit accepts equality and returns reservation on failure`
- `snapshot manager counts versions through final admitted reference`
- `snapshot capture rejects open quotation and compile-only state at input boundaries`

### src/tests/task_state_machine_test.zig

- `1367 T02-T04 T06-T08 T11 T13 T18-T20 execution CANCEL RELEASE ordering matrix`
- `1367 T01 T03 T07-T10 T12 T15-T17 queue host wins expiry identity and owner exit`
- `1367 T08 T12-T14 T17-T18 worker wins owner exit retains released active and four waiting`
- `1367 T19 result limit fails before publication while destination shortage preserves success`
- `1367 T09-T11 coalesced lost repeated notifications ledger reference model and RELEASE recheck`
- `1367 T01 T17 stale admission rolls back while admitted queued snapshot executes`
- `1367 T03 T08 worker acquisition before entry cancellation release owner exit and expiry`

### src/tests/task_transfer_test.zig

- `task transfer executes byte ABI and owns input and result independently`
- `task transfer zero length including exact data limit`
- `task transfer input failures do not mutate caller bytes HERE stacks or destination`
- `task transfer distinguishes result ABI diagnostics without consuming stacks`
- `task transfer rejects forbidden regions even for empty ranges and crossing data end`
- `task transfer checks every active preflight category before installing input`
- `task transfer input and result limits are independent and static data is copied`
- `task transfer result allocation failure preserves VM for retry`
- `task transfer enforces product ceilings and stopped result state`
- `task transfer aligns odd HERE and input and invalidates overwritten address records`
- `task transfer checks borrowed and diagnostic preflight fields`

### src/tests/task_wait_host_test.zig

- `registration preserves simultaneous source deadline and cancellation, detach retains state`
- `native wait adapter instantiates and false clock deadline does not sleep`
- `task wait sleep uses absolute clock and task publication is acquired without consuming`
- `POSIX signal self pipe joins common native wait without handler calling Wake`
- `input wait peek retains events and decoder deadline`
- `borrowed common Wake survives failed native producer cleanup`
- `sleep rejects a foreign Wake and observes publication without recovery clock`
- `cancellation and user interruption remain independent`

### src/tests/task_wait_reproduction_test.zig

- `1372 W01 W02 W03 scripted publication boundaries retain readiness and paint`
- `1372 W09 sealed return excludes detach publication and next registration retains it`
- `1372 W04 W05 W06 W14 coalesced hints preserve full set and independent flags`
- `1372 W16 synthetic scheduler events retain quotas rotation and WAIT deadline`

### src/tests/task_wait_reproduction_host_test.zig

- `1372 T09 T10 production WAIT timeout interruption leave queue and ledger unchanged`
- `1372 W07 W08 real queue expiry and released publication survive absent common notify`
- `1372 W01 W04 W06 production input task clock and paint retain simultaneous state`
- `1372 T10 W08 release before terminal return reports released and reconciles cancelled`

### src/tests/task_job_test.zig

- `task job releases every allocation on success failure and requested cancellation`
- `task job results outlive final snapshot reference and jobs do not share state`
- `cancellation at every setup boundary stops before the next stage without leaks`
- `queue retirement owner releases every allocation on success failure and OOM`
- `second allocation zeroing and State initialization chunks cancel without leaks`
- `snapshot version slot is reusable with retirement destruction withheld`

## 6. Working tree when drafting the earlier version (historical)

HEAD remained `6a1b387009e8af9adc27730644becc8b1b748a21`. Existing tracked files were unchanged. Left 5 new files uncommitted. No Git commits, branch changes, pushes, tags, tque changes, Linux runs or full measurements.

```text
?? docs/manual/TASK_CONTROL_ACCEPTANCE_MANUAL.ja.md
?? docs/manual/TASK_CONTROL_ACCEPTANCE_MANUAL.md
?? docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md
?? docs/development/TASK_CONTROL_IMPL_1382.md
?? tests/scripts/run-acceptance.py
```

## 6. Review of 11 pre-measurement findings and responses (2026-11-24)

Verified the basis for all 11 findings. None was dismissed as incorrect. The current state below supersedes earlier working-tree and smoke descriptions.

| Number | Finding and correction |
|---|---|
| 1 | Computing the expected value immediately beforehand could not detect modification. The instructions below and both guides now use a fixed string. Set the plan to -text and verified an identical Git blob with core.autocrlf=true / input / no-filters. Claude will compare SHA on Linux hardware as described below |
| 2 | Waiting only for a latest match could miss it and wait nearly indefinitely. A mismatch after passing the target immediately triggers phase_missed and cancellation. The parent stops an unobserved phase at 250ms. If no valid request occurs in the first 3 trials, omit remaining trials and record missing data. Added the precheck below |
| 3 | response also used a probe build. Now produce a separate normal build and save its dedicated response executable path and SHA. Removed 1 MS from the fixture. Parent receipt still gives an upper bound including pipe and scheduler |
| 4 | Exclude creation trials if latest has passed the target when requested. Keep 100 attempts distinct from 100 valid samples. The duration table now explains missing data |
| 5 | Endpoints of 0 were silently skipped. Save reasons in missing for absent stopped/published/reclaimed, invalid starts or ends of applicable intervals, absent task rows, phase mismatches and event loss |
| 6 | Sampling every 10ms can miss short-lived VMs. For memory only, pause with Snapshot image and workspace, entry validation workspace, first occurrence of each worker phase and after result copying before grants release. Resume after parent sampling acknowledgment. Also pause for 3 Snapshot generations. Use the final BASELINE-READY sample with the same main data, initialized service and 1 Snapshot generation. Exclude startup peaks. Produce no speed statistics for pauses. I1 diagnostics showed -313 (queue expiry), so extend the queue deadline to 120 seconds for memory-only runs |
| 7 | Removed snapshot_ready_ns because it covered the same interval. Added snapshot_image_bytes (4MiB) and queue_waiting (4 entries) to LIMITS and results tables with distinct bytes/count units |
| 8 | When request and boundary timestamps coincide, record missing as unresolved-tie. Never assign to a neighboring phase |
| 9 | Added fmt for changed Zig files to AUTO |
| 10 | Open JSONL once per group and calculate fixture SHA only once per case |
| 11 | Fixed control A commit and build conditions below |

Memory pauses prevent missed retained resources but cannot prove absolute peaks of transient OS allocations or resident pages. Evaluate the strict 128MiB bound using both allocator boundary tests and OS evidence.

## 7. Refreezing the plan and final commands for Claude

The SHA-256 fixed after revising the plan to v3 is `7b341c1b6f6b12eeab2c6aa5bf31f24cde48c4e8bb555a89856744496dfc6032`.
Keep the self-hash out of the plan and use the string in this report as expected value. Never recalculate it immediately before measurement. For changes, record the reason, repeat review and freeze again before replacing the string.

Windows PowerShell、cwd `D:/tmp/forthz-1382`：

```powershell
$planHash = '7b341c1b6f6b12eeab2c6aa5bf31f24cde48c4e8bb555a89856744496dfc6032'
if ((Get-FileHash docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md -Algorithm SHA256).Hash.ToLowerInvariant() -ne $planHash) { throw 'frozen plan mismatch' }
git check-attr text -- docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md
python tests/scripts/run-acceptance.py --only fmt test runtime plain docs
python tests/scripts/run-acceptance.py --mode smoke --only reclaim --probe-cases native-roll native-fill --repetitions 3 --plan-sha256 $planHash
python tests/scripts/run-acceptance.py --mode smoke --only workloads snapshot response reclaim memory --plan-sha256 $planHash
# Claude runs full measurements below. Replace REF with Lemon's authorization reference.
python tests/scripts/run-acceptance.py --mode measure --only reclaim snapshot memory workloads response --plan-sha256 $planHash --confirmed REF
python tests/scripts/run-acceptance.py --mode measure --only startup size --baseline .work/control-A/out/bin/sigma.exe --build-manifest .work/A-build-manifest.json --plan-sha256 $planHash --confirmed REF
```

On the separate Linux machine, start at the repository root containing identical sources.

```sh
plan_hash='7b341c1b6f6b12eeab2c6aa5bf31f24cde48c4e8bb555a89856744496dfc6032'
printf '%s  %s\n' "$plan_hash" docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md | sha256sum --check || exit 1
git check-attr text -- docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md
python3 tests/scripts/run-acceptance.py --only fmt test runtime plain docs
python3 tests/scripts/run-acceptance.py --mode smoke --only reclaim --probe-cases native-roll native-fill --repetitions 3 --plan-sha256 "$plan_hash"
python3 tests/scripts/run-acceptance.py --mode smoke --only workloads snapshot response reclaim memory --plan-sha256 "$plan_hash"
# Claude runs full measurements below. Replace REF with Lemon's authorization reference.
python3 tests/scripts/run-acceptance.py --mode measure --only reclaim snapshot memory workloads response --plan-sha256 "$plan_hash" --confirmed REF
python3 tests/scripts/run-acceptance.py --mode measure --only startup size --baseline .work/control-A/out/bin/sigma --build-manifest .work/A-build-manifest.json --plan-sha256 "$plan_hash" --confirmed REF
```

Verify matching SHA and text: unset on both OSs before proceeding. Distribute the attributes file with the Linux checkout. HEAD alone omits the uncommitted changes in this source set. Compare Windows and Linux target sources through the runner's source_manifest. Roku performed no physical Linux run.

Control A uses the same pre-W1 `35523f676836134c4fbaed19e3d01d2a23ec2a92` as the [1386 record](../measurements/TASK_CONTROL_MEAS_1386.md). Extract to a separate source directory as follows without reverting files in the current worktree. These handoff steps also await execution. If that directory already exists, inspect it and use another new directory.

Windows：

```powershell
New-Item -ItemType Directory .work/control-A
 git archive --format=tar -o .work/control-A.tar 35523f676836134c4fbaed19e3d01d2a23ec2a92
 tar -xf .work/control-A.tar -C .work/control-A
 Push-Location .work/control-A
 zig build -Doptimize=ReleaseFast -Ddebug=false -Dstrip=true --prefix out -j2
 Pop-Location
 Get-FileHash .work/control-A.tar,.work/control-A/out/bin/sigma.exe -Algorithm SHA256
```

Linux：

```sh
mkdir .work/control-A
git archive --format=tar -o .work/control-A.tar 35523f676836134c4fbaed19e3d01d2a23ec2a92
tar -xf .work/control-A.tar -C .work/control-A
(cd .work/control-A && zig build -Doptimize=ReleaseFast -Ddebug=false -Dstrip=true --prefix out -j2)
sha256sum .work/control-A.tar .work/control-A/out/bin/sigma
```

Match A/B using Zig 0.17.1, native x86_64 for each OS, default word groups and default VM capacities. A lacks task-trace/task-acceptance options, so omit them. Before startup/size, record A's commit, archive and executable SHAs, Zig version and binary SHA, commands above, target, word groups and capacities in `.work/A-build-manifest.json`. A compares against pre-W1 and cannot isolate changes immediately preceding 1382. No branches, commits or pushes are needed.

The runner builds normal response and internal probe separately. When supplying an external B, run response alone with a normal build and preserve provenance using `--sigma` and `--build-manifest`. Claude also records power, CPU, background load, terminal/backend and display period and checks actual displays and terminals manually.

## 8. Revised duration estimates

Full measurements were still pending. Discard the old v2 memory estimate of a few seconds after adding pause points. Distinguish fixed plan durations from wall times of brief functional checks.

| Item | Run allocation and estimate assumptions |
|---|---|
| 25 creation phases + 15 native phases + 1 queued | In this round 1 pass of 41 cases took 0.884 seconds. Estimate — about 88 seconds for 100 passes is a preparation cost floor. Phase observation windows are separate. Run 100 attempts each. Many creation trials may have a latest mismatch at request time. Include them in the 100 and report valid counts separately. Never top up to 100 successes |
| Native observation wait | Estimate — all 1500 attempts using 250ms each take 375 seconds (6.25 minutes) plus startup, cancellation and collection. Stop phases missing the first 3 attempts after at most 0.75 seconds of observation windows plus startup and collection for those 3. Separate 120-second guard for failures after cancellation |
| Snapshot | 100 processes with 3 captures each. This 1 process took 0.048 seconds. Estimate — about 4.8 seconds for 100, excluding builds |
| OS memory, 7 workloads | 3 runs each with separate baseline and load launches. This 1 pass of 7 workloads took 12.096 seconds loaded and 0.480 seconds baseline, totaling 12.576 seconds. Estimate — about 37.7 seconds for 3 runs each excluding builds. Includes first pause per phase and parent OS sampling and acknowledgment. Exclude memory hold time from speed samples |
| 3 G1 shapes/G2/T1/I1 | 6 × 600 seconds = 60 minutes per OS. Completion handling, startup and shutdown are separate |
| Input → state | Injection and exit took 0.016 seconds this time. 600 seconds = 10 minutes per OS. Normal build and pipe receipt upper bound |
| Startup and size | A/B each have 5 warmups + 100 trials and 1 size check each. Estimate from earlier smoke — about 3 seconds for startup plus a few seconds for file reads. A build, environment logging and disassembly checks are separate |

Interactive cases alone total 70 minutes per OS. Estimate — full native observation windows add up to 6.25 minutes plus short trial startup, collection and memory hold costs. Excludes builds, prechecks, failure guards, additional trials above 80% and manual checks. Linux wall time was unavailable. Windows costs cannot represent Linux measurements.

## 9. Final verification in this round

Verification is recorded below. No full measurements, Git commits, branch changes, pushes or tque changes were made.

The following checks ran in Windows PowerShell with Zig 0.17.1.

| Check | Result and evidence |
|---|---|
| `zig build test` | Passed, 25/25 steps, 1655/1688 tests passed, 33 skipped. `.work/review-final-test.log` |
| `zig build runtime-test` | Passed, 8/8 steps. `.work/review-runtime.log` |
| `zig build -Dtask-acceptance=true` | Passed, 11/11 steps. `.work/review-build.log` |
| `python scripts/check-docs.py` | 0 findings. Verified unchanged public TASK contracts and bilingual descriptions outside instrumentation and updated source fingerprints. `.work/review-docs.log` |
| fmt for 10 modified Zig files | Passed for build.zig, runtime_base, task_memory, task_queue, task_trace, task_acceptance, task_job, task_snapshot, host_task_api and main. AUTO fmt also passed in `20261124T102928Z-77a5adc6` |
| Python syntax | py_compile passed for 3 scripts |
| Memory smoke | `20261124T102935Z-76b58a10` — 7 workloads passed. Each baseline had 2 pause points (last BASELINE-READY), each G1 shape/G2/T1 had 36, I1 had 199 and Snapshot had 4. All acknowledgment counts matched logs. No OS sampling errors. Verified 5 I1 results |
| Native precheck | `20261124T103054Z-caec7c93` — 3 trials per ROLL/FILL phase, 18 total in 0.721 seconds. The first 3 trials were recorded as missing except in the FILL execution interval. This checks reachability format only. Speed and acceptance are separate |
| Cancellation/Snapshot/maximum workload smoke | `20261124T103056Z-5d49133e` — Completed checks for 41 cancellation targets, 3 Snapshot captures and 6 workload results. Saved 11 missing native cancellation phases too. Total for 6 workloads was 0.967 seconds |
| Normal response build smoke | `20261124T103022Z-10660c75` — ReleaseFast with task-acceptance=false. Input marker observed, q exit, no management timing log, input_state_ns null |
| Cutoff after first 3 misses | `20261124T103148Z-2c38ad62` — Requested 5 trials immediately before ROLL. Only 3 ran. Verified that missing records why the remaining 2 were omitted |
| Aggregation boundaries | `.work/review-edits/check-aggregation.py` — Synthetic data check without child processes. Verified that both 0 and absent endpoint keys go to missing with reasons and equal timestamps become unresolved-tie. Separate from full measurements |
| Fixed hash and line endings | Passed an incorrect fixed SHA to smoke and verified rejection before build/probe. Plan text is unset. core.autocrlf=true, input and no-filters all yielded Git blob `6bb60e2749190c885b72722204d00e62137de1f3`. See section 7 for Linux hardware SHA comparison |
| Absence of measurement | Final smoke used internal timestamps 0, null input time and empty speed statistics. Plan SHA unchanged since refreezing |

Retained intermediate failures. `20261124T102139Z-0fe2cb14` timed out before repeated pauses in the same phase were limited to the first occurrence. I1 in `20261124T102425Z-70bec47c` hit a queue deadline due to pausing, confirmed by DIAGNOSTIC-CODE=-313 in `.work/review-I1-diagnostic/diagnostic.raw.log`. In `20261124T102703Z-0e03b1ad` unnecessary management log growth and rereading all logs caused problems. Suppressed timing logs for memory-only runs and switched to reading appended content only. Initial AUTO fmt over all src also failed on existing file line endings. Limited it to changed Zig files as requested. These failed runs remain separate from final successes and speed samples.

Full measurements, Linux execution, a fresh A build and physical display/terminal acceptance were pending and completed later. No git commits, branch changes, pushes, tags or tque changes.

## 10. Windows full measurement results and analysis

### 10.1 Scope of data and assessment

Roku analyzed saved raw data and code from Windows full measurements conducted 2026-11-24 at 19:34–20:48 JST. Evidence comes from the following 2 runs.

- Full measurements — `.work/acceptance/20261124T103616Z-d293af93/` (“main run” below). Checked `results.json`, JSON/raw.log per case and generated fixtures.
- Startup and size — `.work/acceptance/20261124T114824Z-42f4b3be/`. Excluded from internal timings in this section.
- Both runs used fixed plan v3, SHA-256 `7b341c1b6f6b12eeab2c6aa5bf31f24cde48c4e8bb555a89856744496dfc6032`. Verified that the original still matches. Before this addition, current sources matched all files in the main run's source_manifest. The full measurement executable had SHA-256 `5b38b41af15cadfc080956b8fb9961188e3c0e2241583f41a868f0fbdc6ba221`, ReleaseFast/debug=false/task-trace=false/task-acceptance=true.

Sections 7–9 recorded full measurements as pending at handoff. Use this section for current Windows status. According to Lemon, Linux was in progress on a separate machine. Linux results are excluded here. The runner's own acceptance_verdict is not-evaluated. This section also gives no overall pass. Distinguish reduced v3 trials from formal starting counts in usage conditions section 8.

Recalculation and brief investigation evidence is in `.work/windows-analysis/`. `analyze.py`/`raw-analysis.json` computed endpoint differences by case, `details.py`/`details.json` examined management turns around maximum samples, `summary.py` checked runner statistics and targets for extra trials, and `check.py` compared phases. Divide ns by 1,000,000 for ms. Median and p95 follow the plan. This investigation's figures are excluded from main run sample counts, maxima and verdicts.

### 10.2 T1 — Submission to publication for a 1 MiB search

All 1,037 cases in main run `workloads-T1-none-0000.json` exceeded 200ms. Submission → publication had median 460.6821ms, p95 473.7523ms and maximum 503.0903ms (task 252). In the maximum sample, submission → runner return took 503.0900ms and return → publication took 0.0003ms. Across all samples the maximum return → publication was only 0.0011ms. Processing immediately before publication alone cannot explain the roughly 300ms overrun.

**Recorded data limits the breakdown of the full measurements.** `task_acceptance.Storage` stores timestamps for submitted/requested/stopped/published/reclaimed and native boundaries. Creation stages record only seen/latest. Per-stage timestamp arrays belong exclusively to task-trace. The main run lacks the information needed to reconstruct the following values.

| Interval | Evidence available from the main run |
|---|---|
| Admission, host input copy and execution queue time | Included in submitted → stopped. No acquired timestamp, so no separate ms values. queue_waiting was 1 throughout. The fixture submits after the previous T1 completes and releases. This does not establish 100ms actually spent waiting |
| VM creation, initialization, Snapshot restoration and permission checks | Included in submitted → stopped. No individual timestamps |
| Input copying | 2 sites — input duplication in `Service.submit` and prepareInput into VM storage in `task_job.runWithOptions`. Both fall within submission → publication without individual timestamps |
| Forth computation | runAsWorkerWithMemory → forth_return. No individual timestamps |
| Result copying and execution reference cleanup | Included in forth_return → runner_return. Result size 8,032 bytes. No individual timestamps |
| Seal and publication | stopped → published. Median 0.0003ms, maximum 0.0011ms |

A brief investigation using the same binary alternated 3 runs each of the original 1-search entry and a diagnostic entry returning an equally sized result area without searching (`prepare.py`, `compare.py`, `comparison.json` and raw.log files). Original submission → publication times were 515.0765 / 550.5199 / 513.1212ms versus 6.0325 / 6.0502 / 7.4135ms for the diagnostic entry. The latter used fixed count metadata to satisfy validation. It establishes neither search correctness nor improved version performance. A separate diagnostic build ran concurrently, precluding direct speed comparison with the main measurements. Hypothesis — removing the search loop with the same 1MiB input and nearly identical Snapshot greatly reduced duration, suggesting Forth computation dominates and VM preparation alone cannot explain the main run.

A separate 06-H trace build ran original T1 in 3 independent processes. Evidence is in `.work/windows-analysis/trace.py`, `trace-T1.json` and `trace-T1-0/1/2.raw.log`. With task-trace=true and task-acceptance=false these results stay separate from main statistics. The same task appears in observed/host_stopped, so only observed was counted to avoid duplication.

| Diagnostic interval (ms) | Trial 0 | Trial 1 | Trial 2 |
|---|---:|---:|---:|
| acquired→vm_start (worker entry) | 0.0061 | 0.0055 | 0.0047 |
| vm_start→initialized (VM creation and initialization) | 0.1194 | 0.1510 | 0.1042 |
| initialized→restored (plan creation, validation and restoration) | 3.1326 | 3.1364 | 2.9775 |
| restored→permissions_checked (plan release, resolution, permission checks, etc.) | 0.0180 | 0.0215 | 0.0168 |
| permissions_checked→input_ready (input copy into VM) | 0.2900 | 0.3006 | 0.2806 |
| input_ready→executing (execution preparation) | 0.0053 | 0.0032 | 0.0031 |
| executing→forth_return (Forth execution) | 428.3929 | 431.0516 | 424.7783 |
| forth_return→runner_return (result copying, execution reference release, etc.) | 0.0147 | 0.0159 | 0.0158 |
| runner_return→published (seal and publication) | 0.0002 | 0.0004 | 0.0004 |
| published→observed (host observation of result) | 9.7614 | 2.6830 | 7.9093 |

In this diagnostic, Forth execution alone exceeded 200ms, confirming search computation as the main cost. These figures cannot give individual Forth times for the original 1,037 measurements. The trace also lacks the submission start, leaving host input copying and waiting unseparated. Result copying includes subsequent reference release. A complete breakdown requires adding timestamps for submission start, host input copy end, enqueue, acquired and result copy end to the same task. Diagnostic values cannot replace normal-path acceptance measurements, particularly because trace output can affect observation and collection after publication.

The entry is `tests/task/task-search-worker.fs`'s `TS-SEARCH`. For each starting position TS-I it resets TS-J to 0 and compares successive pattern bytes using C@. Worst case is O(text length × pattern length). With a 1-byte search term a, this workload makes 1,048,576 comparisons, O(n). Each Forth iteration still reads and writes variables, checks boundaries, calculates addresses and validates permitted memory access. The specification requires counting all matches, so computation continues to the end even after storing 1,000 matches. The storage cap cannot limit scanning.

Possible improvements follow. None was implemented in production code during this round.

- For a 1-byte search, scan chunks up to 64KiB with permitted SCAN/SKIP. With consecutive a bytes, SKIP can count runs together and expand only the first 1,000 stored matches. `task_permissions.zig` permits SCAN/SKIP as memory operations and `words_memory.zig` performs native byte scanning. Hypothesis — this could substantially reduce Forth iterations when all bytes match. Equivalent effects for alternating matches cannot be guaranteed.
- For longer terms, consider a linear search such as KMP with BEGIN/WHILE and private workspace. Hypothesis — it may reduce repeated comparisons on mismatches, but asymptotic complexity remains unchanged for the current 1-byte all-match case. Verify after implementation.
- Permitted SEARCH is another candidate but cannot take 1MiB at once. `task_memory.before` limits both the total of the 2 input regions and `text_length × max(1, pattern_length)` to 64KiB. Split while preserving boundary-spanning and overlapping matches. SEARCH returns the first match only, so calling again at every byte on all-match data offers no guarantee of improvement. It uses `std.mem.indexOf`, distinct from T1's handwritten nested loop.

Usage conditions section 3 specifies “1MiB text plus search term, version, etc., input limit 2MiB.” The 2MiB cap leaves text size at 1MiB. Actual input was 1,048,593 bytes (version and lengths 16 + term 1 + text 1,048,576) and result 8,032 bytes, both within limits. A 100ms input inactivity debounce precedes submission and is separate from the 200ms submission → publication target. The 100ms queue deadline falls within submission → publication and adds no extra grace. The fixed fixture waits 100ms after completion before resubmitting. It reproduces neither actual key debounce nor latest-version replacement. Thus neither “within 200ms after input stops” nor “sustained 10 jobs/second” is established.

The current workload definitively missed 200ms. Prioritize computation improvements and more detailed instrumentation. Changing text size, the requirement to return the full count or the 200ms target alters the use case. **Revising targets, workloads or usage conditions requires Lemon's decision.** Never relax them automatically to match observations.

### 10.3 Interactive publication → collection — locating 11,796 overruns

Recounted all task rows from each `workloads-<case>-none-0000.json` in the main run.

| Workload | Samples | Over 100ms | Median ms | p95 ms | Maximum ms |
|---|---:|---:|---:|---:|---:|
| G1-open | 3,140 | 3,139 | 111.7220 | 124.9577 | 139.9893 |
| G1-wall | 3,616 | 3,615 | 122.7581 | 125.6562 | 128.6635 |
| G1-snake | 3,491 | 3,490 | 115.9792 | 120.7751 | 125.5402 |
| G2 | 517 | 516 | 1,017.3548 | 1,025.8558 | 1,030.7657 |
| T1 | 1,037 | 1,036 | 117.9480 | 124.1525 | 127.1491 |
| I1 | 47,951 | 0 | 43.9849 | 55.1722 | 71.8721 |
| Total | 59,752 | 11,796 | — | — | 1,030.7657 |

**The main cause was postponing the post-release collection turn until after the workload's submission interval wait.** The fixture proceeds from termination check in AW → TASK-RESULT → result validation → TASK-RELEASE → 100 MS (1000 MS for G2) → next TASK-SUBMIT. `host_task_api` polls before each API operation. TASK-RELEASE sets valid=false after that poll, so the same pre-poll cannot collect the entry. Collection waits for the next API/poll. Service.poll need not run during MS. The final 1 entry skips that wait or is collected during subsequent Snapshot release or shutdown, consistent with overruns equaling sample count minus 1 for each sequential workload.

G1 does not perform continuous replacement. Submission follows completion, so the results cannot establish G1 latest-version replacement collection speed. I1 first creates 4 waiting entries with a busy worker, then uses FEED to check, collect and replenish 5 slots and waits 50 MS. It never continuously maintains 4 waiting entries. queue_waiting had median 2 and p95/maximum 4. I1 caused none of these 100ms overruns.

The maximum samples below separate publication to first poll, final pre-release poll to collection turn and the rest of the collection turn. These observed boundaries substitute for unavailable exact TASK-RESULT entry, release completion and VM free start/end times.

| Sample | Raw timestamps (ns) and breakdown |
|---|---|
| G1-open task1793 | Publication 262996361911600 → first poll 262996394756500 took 32.8449ms. Pre-release poll start 262996394770300 → collection turn start 262996501873500 took 107.1032ms. Collection at 262996501900900 took another 0.0274ms. Total 139.9893ms |
| G2 task167 | Publication 264646532579000 → first poll 264646547973600 took 15.3946ms. Pre-release poll start 264646548009000 → collection turn start 264647563303100 took 1,015.2941ms. Collection at 264647563344700 took another 0.0416ms. Total 1,030.7657ms |
| T1 task252 (maximum submission → publication) | Publication 265201375548000 → first poll 265201390059300 took 14.5113ms. Pre-release poll start 265201390084700 → collection turn start 265201497997700 took 107.9130ms. Collection at 265201498047200 took another 0.0497ms. Total publication → collection 122.4992ms |
| I1 task38640 | Publication 266141042351600 → first poll 266141096665500 took 54.3139ms. FEED also processed other slots. Collection turn start 266141114207000, collection 266141114223700. Total publication → collection 71.8721ms. The approximately 17.56ms after the first poll cannot be attributed solely to VM release |

Median/maximum delay from publication to first poll was 2.2510/32.8449ms for G1-open, 13.7849/16.4661ms for wall, 6.4570/15.1116ms for snake, 8.9528/15.3946ms for G2, 8.5780/16.0249ms for T1 and 41.4034/58.8008ms for I1. Measurements show AW's `1 MS` cannot guarantee 1ms granularity. Distinguish total collection time including TASK-RESULT copying to user space, logging, validation, release and next turn from poll execution time itself.

The main work shifted after publication in 06-H was physical State/Storage release. `task_job_queue.Execution.run` creates Retired and calls releaseExecutionResources (images, restoration plan and Snapshot execution references) before returning. `task_queue.workerMain` proceeds through runner_return → seal → ready publication → notification → Retired.destroy → clearing cleaning before taking another task. The host waits for cleaning to clear before collect. Physical VM release therefore moves from submission → publication into publication → collection. If release delays the next task's start, that wait also falls within the next submission → publication interval.

**The main run lacks Retired.destroy start/end times, so VM release duration cannot be isolated in ms.** The first poll and observed cleaning alone cannot identify release completion. Raw data confirms the roughly 107/1,015ms poll gaps above. There is no basis for attributing a 1-second total to 1 second of VM release. The reclaim group also follows the same release ordering. Differences from workloads cannot all be attributed to 06-H.

The reclaim maximum 91.6066ms belongs to task3 in `reclaim-cancel-return_allocated-0047.json`. Publication 262547811022900 → first post-publication poll 262547902601800 took 91.5789ms, followed by 0.0277ms to collection 262547902629500. Again the long absence of polling dominates. This cannot establish 91.6ms of VM release. Request 262547810924100 → collection took 91.7054ms, but latest at request differed from the target phase. Exclude this value from valid return_allocated request → collection samples. Publication → collection remains in runner statistics because it is phase independent.

For D07, usage conditions section 5 specifies cancellation “request → collection 100ms” and section 6 separately specifies “publication → collection 100ms.” Main run publish_reclaim_ns measures the latter interval only. It starts immediately before ready release-store and ends after confirming physical handback and releasing task ledger, results, input, name, execution references, VM and slot. Waiting for release means this endpoint includes the small external handle terminal record considered separately in usage conditions section 5. Earlier release of execution resources cannot move this endpoint forward, so it cannot strictly isolate request → owned resource collection excluding external records. Independently held public Snapshot ownership and shared worker shutdown join remain outside the interval.

Options include ensuring another management turn after release before the submission interval wait, managing at bounded intervals during waits and advancing collect safely after release. Add distinct measurement boundaries for result retrieval, release, VM free, handback and poll entry. Separate actual resources from external records. Preserve overruns in current raw data and the full planned interval. Verify G1 replacement separately. **Changing the 100ms target requires Lemon's decision.** First prioritize changes to workload and host structures that delay collection.

### 10.4 Queued cancellation — 1 case at 54.4829ms

The sample is task4 in main run `reclaim-queued-none-0026.json` / `.raw.log`. Of 100 cases, 1 exceeded 10ms. Request 262603723892300, publication 262603778375200 and collection 262603778409700. Publication → collection took 0.0345ms.

The API pre-poll handling the request ran from 262603723892400 to 262603723892800. Request timestamp to poll start took 0.0001ms. After cancellation processing, the next poll started at 262603778374700, a 54.4823ms gap from the previous poll start. Next poll start to publication took 0.0005ms and the whole next poll took 0.0020ms. A task removed from the queue never runs Forth/native, making stopped=0 normal. This single 54ms case gives no evidence of slow Forth stopping or VM release.

`task_queue.cancel` removes and seals a queued entry and publishes on the next host poll. This matches “publish on the next turn” but misses “and within 10ms.” Hypothesis — host scheduling, log flush/pipe output after the API or contention may have delayed the next turn. The timestamps establish the gap duration. Saved logs lack context switches, ready times and flush start/end timestamps, preventing attribution among candidates. Logging outside a measured interval can still delay the next turn.

Consider timestamps for cancellation API return, before and after flush, queue removal completion and next poll entry, with concurrent OS scheduler tracing if needed. Possible code changes include safe immediate publication of queued cancellation or management turn deadlines. Keep this 1 overrun even if brief reproductions show no outlier. **Changing the 10ms target or next-turn contract requires Lemon's decision.**

### 10.5 The 80% rule and additional trials

Section 6 of plan v3 requires additions “only for cases/phases/metrics whose maximum exceeds 80% of target.” Even values within target can qualify. This assignment covered cause analysis and excluded the extra acceptance trials below. Record original run, reason and fixed conditions in each new run. Keep Linux separate. More trials alone cannot turn existing overruns or missing observations into passes.

| Item | Comparison | Treatment under v3 |
|---|---|---|
| G1-open submission → publication 87.7227ms | 87.72% of 100ms. 0 overruns | Add 2 independent 10-minute runs. Wall/snake are below 80% for this metric alone but qualify separately due to publication → collection overruns |
| workloads publication → collection | All G1 shapes, G2 and T1 exceed 100ms | Rule requires 2 additional 10-minute runs per case. First address causes and measurement/collection methods. Keep changed results separate from original samples |
| reclaim publication → collection 91.6066ms | 91.61% of 100ms, 0 overruns | Add 1,000 trials each for cancel phases memory_allocated (86.6619ms), data_allocated (81.9347ms), return_allocated (91.6066ms), loops_allocated (81.6802ms) and storage_zeroed (87.0721ms). Phase mismatch remains separate |
| Queued cancellation terminal publication 54.4829ms | Over 10ms | Add 1,000 queued trials without a phase target. Retain the existing 1 overrun |
| Snapshot image 3,619,645 bytes | 86.30% of 4,194,304 bytes. 3.62MB ≈ 3.45MiB. 0 overruns | Add 1,000 snapshot processes (3 captures each). Rule covers bytes as well as time |
| Memory Snapshot image 3,619,732 bytes | 86.30% of 4MiB | Add 10 memory/snapshot trials. Aggregate separately because holding and initialization conditions differ from ordinary snapshot runs |
| workloads/I1 queue_waiting=4 | 100% of limit 4, within capacity | Add 2 I1 runs of 10 minutes. Current v3 has no exemption from the 80% rule for deliberately using full capacity |
| memory/I1 queue_waiting=4 | Same | Add 10 memory/I1 trials. Exclude from timing acceptance samples |

The 3.6MB Snapshot size comes from the fixture itself. In addition to the common AR result area of 524,288 bytes, `snapshot` specifically includes `CREATE AI 3000000 ALLOT`. It adds 1 ALLOT between each of 3 captures, increasing the image from 3,619,643 → 3,619,644 → 3,619,645 bytes. `task_snapshot.captureReserved` uses image_encoder to save the main dictionary and private data, including this 3,000,000-byte allocation. Actual G1 board fixture images were open 2,003,047, wall 2,003,351 and snake 2,003,863 bytes, separate from the 3.6MB value. This also falls short of testing the exact 4MiB boundary. The roughly 87-byte difference in the memory group reflects different fixture definitions and initialization conditions, so keep those images distinct from the main snapshot group.

Additional repetitions still check the same image bytes. Potential revisions include exempting bytes/count from the timing-based 80% rule or substituting separate functional boundary checks. **Any retrospective exemption from current rules or target revision requires Lemon's decision.**

### 10.6 Missed creation phases and native cutoff

Of 25 creation/execution phases × 100 attempts = 2,500, latest matched at request time in 859 and missed in 1,641. Rechecked target/actual in `phase_observations`. Passing a stage (seen) differs from requesting while still in that stage (latest matches). Without a barrier to stop the worker, main checks seen in TASK-STATE turns and requests cancellation. Short stages advance in between.

Examples include frames_allocated → storage_allocated 98 times, catches_allocated → storage_allocated 97, storage_zeroed → storage_allocated 97, initialized → plan_allocated 97, restore_applied → restored 96 and input_ready → prepared 54. Actual records progression to the next stage after initialization checks. Hypothesis — long polling and OS scheduling intervals relative to stage duration increase misses. Saved data cannot separate their individual contributions.

| Valid count/100 | Creation/execution target phase |
|---|---|
| 100 | storage_allocated、executing |
| 97 / 96 / 95 / 92 | plan_allocated / restore_validated / grants_ready / restored |
| 79 / 76 / 58 / 45 | resolved / permissions_checked / plan_released / input_ready |
| 15 / 2 / 2 / 1 / 1 | return_allocated / snapshot_retained / loops_allocated / float_allocated / fresh_checked |
| 0 | vm_start、state_reserved、state_allocated、memory_allocated、data_allocated、frames_allocated、catches_allocated、storage_zeroed、initialized、restore_applied |

Native phases with no valid request in their first 3 trials stopped as planned. ROLL/SEARCH had 0 valid attempts out of 3 each before, during and after execution. The remaining 97 in each were omitted. The same happened before and after FILL/MOVE/COMPARE. Only execution intervals yielded valid samples — FILL 32/100, MOVE 91/100 and COMPARE 94/100.

For ROLL native_running trial 0, before was 262622839536200, running 262622839536300 and after 262622839536800. Request 262622839574700 came 37.9µs after after. The actual 4,000-cell move within the 64KiB limit was very short. Requests arrived during Forth stack setup loops or postprocessing. SEARCH native_running trial 1 had request 262622449195700 equal to before, hence unresolved-tie. Trial 2 had request 262622495075000 before running 262622495075300, outside execution. Trial 0 appears inside based on timestamps alone but phase_missed=true excludes it. Repeated calls update before/running/after even between host seen/latest checks and fixing the request, so never reclassify a miss from the final 3 timestamps alone.

The native SEARCH fixture compares two zero-initialized 256-byte areas and can match at the first position. It need not perform the whole permitted 256×256 workload. ROLL rebuilds 4,000 cells each time. Hypothesis — these short native intervals relative to surrounding Forth work make phases hard to capture. Missing measurements establish neither inability to cancel or stop nor a phase pass.

The 1,176 request → stop samples comprise 859 creation/execution, 217 native execution and 100 preceding busy workers in queued cases. Removed waiting tasks have stopped=0. The 100 queued cancellations were excluded from stop counts to prevent duplication. The maximum was 1.6893ms in plan_allocated, within 10ms. **The total of 1,176 cannot compensate for individual phase shortages.** Even v3 specifies 100 attempts per phase without guaranteeing 100 valid samples. Acceptance of undersampled phases was checked later. These results also fall short of the formal 1,000 per phase in usage conditions section 8. Exclude phase mismatches from request → collection and distinguish its sample count from publication → collection alone.

Options include diagnostic hooks for safe phase observation, recording request timestamps together with native call numbers, OS-side request issuance records and alternative representative inputs ensuring adequate duration within permitted work. Barrier tests can verify boundary behavior but cannot replace uninterrupted cancellation latency measurements. Avoid unlimited repetitions until success. Replan before changing observation, workloads or required per-phase sample counts. **Changing required sample counts or usage conditions requires Lemon's decision.**

### 10.7 Conclusions at this stage

Full Windows measurements missed T1's 200ms, G1/G2/T1's 100ms publication → collection and 10ms for 1 queued cancellation. Workload waits and management turn structure explain much of the frequent collection overruns. Distinguish these from VM release time itself. Prioritize reducing T1's sequential Forth search cost across all matches. Snapshot 3.6MB and queue_waiting=4 remained within limits but trigger v3 extra trials. Phase gaps remain, and 1,176 total stops cannot pass every phase. Future acceptance measurements, Linux comparison and real screen/terminal checks are separate from this diagnostic reproduction.

## 11. Linux full measurement results and analysis

### 11.1 Scope and recalculation

Reread supplied `.work/acceptance-linux/20261124T104746Z-72d85108/` (full measurements) and `20261124T115919Z-67af5f0d/` (startup and size). No new full Linux measurements were run. Aggregation scripts and results are in `.work/post-measure/analyze-linux.py` and `linux-summary.json`, with maximum collection sample analysis in `detail.py`. No samples were excluded. Median averages the central 2 values and p95 uses nearest rank. Original plan SHA-256 remains `7b341c1b6f6b12eeab2c6aa5bf31f24cde48c4e8bb555a89856744496dfc6032`. Plan definitions and counts are unchanged.

| Workload | Submission → publication samples | Median ms | p95 ms | Maximum ms | Over target |
|---|---:|---:|---:|---:|---:|
| G1-open | 2,422 | 147.1180 | 148.8513 | 164.7216 | 2,422（100ms） |
| G1-wall | 3,308 | 80.7912 | 81.6600 | 90.7177 | 0（100ms） |
| G1-snake | 3,039 | 96.8086 | 97.7259 | 105.4204 | 15（100ms） |
| T1 | 576 | 941.2009 | 954.8613 | 965.9537 | 576（200ms） |

Of 8,769 G1 samples, 2,437 exceeded target. Keep separate from Windows G1 maximum 87.7227ms and 0 overruns. T1 also took longer than on Windows, but matching hardware and load apart from OS has no supporting evidence.

### 11.2 G1 intervals and board sizes

**This run lacks acquired, VM stage, executing and forth_return timestamps. Saved raw data cannot reconstruct individual Linux queue, VM creation, restoration, computation or result copy times.** Distinguish `task_acceptance` timestamps from `task_trace` stage times. Never substitute seen/latest for timestamps or subtract Windows intervals or old 06-H values from full Linux measurements.

| Interval | Evidence from the Linux main run |
|---|---|
| Submission, host input copy and execution queue time | Included in submitted → stopped. No separate acquired/enqueue/copy end timestamps. Sequential submission follows completion. This gives no evidence of spending the entire 100ms queue deadline |
| VM creation and initialization | Included in the same interval. No individual timestamps for State, each Storage array or initialization |
| Snapshot validation and restoration, permission checks and input copying into VM | Included in the same interval without separate timings |
| Forth computation | Included in the same interval without separate timings |
| Result copying and execution reference release | Included in the same interval without separate timings. Results were open 2,060 bytes, wall 16 bytes and snake 131,600 bytes |
| Publication (runner return → ready publication) | open median 0.085µs and maximum 0.448µs, wall median 0.088µs and maximum 13.150µs, snake median 0.085µs and maximum 23.489µs |

Even the maximum return → publication was under 0.024ms, so the final publication operation cannot explain the roughly 65ms open overrun.

Board checks showed open/wall/snake were **all 256×256 with 65,536 cells and 65,568 input bytes**. Full Linux measurements contain no 64×64 or 128×128 samples. A size table could therefore have only 1 row for 256. Shape differences cannot represent size differences. Median times for open and wall differed by about 66.327ms across separate processes, preventing attribution of that difference directly to computation.

Hypothesis — at equal board dimensions every open run with more search work exceeded target while wall never did, suggesting computation cost matters. VM creation and restoration were also unmeasured, so neither computation alone nor Linux allocation alone is established as the cause. Use the brief stage diagnostics below to investigate.

The earlier 06-H Linux log `docs/measurements/06h-linux-trace.log` showed about 38.6–39.3ms for vm_start → restored. This diagnostic used an older path and conditions including cancellation. It cannot provide the breakdown of successful tasks in this run. As shown in `TASK_CONTROL_INVEST_06H.md`, current stages include State allocation, individual Storage array allocations, zeroing when necessary, State initialization, Plan allocation, restoration validation, applying restoration, Plan release and permission checks. These timings include OS allocation, first page touch, actual memory writes and OS scheduling waits, which stage records alone cannot separate.

If allocation or restoration dominates, consider splitting long stages, safely reusing Snapshot validation results, reducing required capacity and checking allocation paths preserving OS guarantees for fresh zero pages. Recheck ownership and the 1361 transfer contract before deciding on capacity changes or validation reuse. Unconditional VM reuse, returning nonzeroed regions and skipping permission checks were rejected. Distinguish undefined writes and explicit zeroing with runtime safety enabled from ReleaseFast/debug=false. If OS attribution is necessary, Claude should also record page faults and scheduling.

On the computation side, `TP-SEARCH` initializes its parent array with a Forth loop over all cells. Permitted FILL in chunks of at most 65,536 bytes can preserve initialization of every cell to -1. Kept the actual workload unchanged and enabled diagnostic comparison with `diagnose-task-workloads.py --parent-fill`. Result count checks passed for widths 64/128/256 and 3 shapes. The table shows computation in 1 Windows trial each. These reference figures include environmental variation and cannot establish Linux gains or acceptance.

| Width | open original/FILL ms | wall original/FILL ms | snake original/FILL ms |
|---|---:|---:|---:|
| 64 | 4.3537 / 4.0186 | 2.2260 / 2.0720 | 2.8340 / 2.6925 |
| 128 | 17.5145 / 16.5782 | 9.3060 / 8.2769 | 11.6177 / 11.0065 |
| 256 | 71.0196 / 66.4664 | 37.8399 / 33.5437 | 47.1151 / 43.8481 |

Evidence includes fixtures, raw.log and summary.json in `.work/post-measure/stages/` and `parent-fill/`. A comparison of 1 run each guarantees no improvement. Another candidate checks visited status first to reduce board reads. Reducing parent and queue operations while preserving search order would also require checking identical paths. Kept the search algorithm unchanged before Linux stage diagnostics to avoid masking causes.

### 11.3 Publication → collection and queued cancellation

| Workload | Publication → collection samples | Over 100ms | Median ms | p95 ms | Maximum ms |
|---|---:|---:|---:|---:|---:|
| G1-open | 2,422 | 2,421 | 100.8195 | 101.3379 | 104.1223 |
| G1-wall | 3,308 | 3,307 | 100.8530 | 101.3385 | 101.6141 |
| G1-snake | 3,039 | 3,038 | 100.9063 | 101.3490 | 116.4071 |
| G2 | 472 | 471 | 1,000.8768 | 1,001.3562 | 1,001.5123 |
| T1 | 576 | 575 | 100.8692 | 101.3836 | 101.5115 |
| I1 | 52,531 | 0 | 26.3734 | 44.9566 | 51.5532 |

Total overruns were 9,812. Each sequential workload had sample count minus 1 overruns, showing the same post-release wait structure as Windows. In maximum collection samples, publication → first poll / last poll before collection turn → collection turn start / collection turn start → collection took 3.881908 / 100.183108 / 0.045703ms for G1-open task822 and 0.955935 / 1,000.193323 / 0.348821ms for G2 task44. These figures cannot establish 1 second spent freeing the VM. Exact free times remain unavailable because VM release start/end timestamps were absent.

For 100 queued cancellations, request → terminal publication had median 3.282µs, p95 3.532µs and maximum 6.166µs, within 10ms. Treat stopped=0 for a waiting task without Forth execution as valid and distinguish it from the preceding busy worker.

Both startup/size were recorded in the separate run. For 100 startup samples each, median time to parent receipt of the marker was A 0.895740ms / B 0.895050ms. This excludes isolation of internal startup time. ELF sizes were A 2,380,304 / B 2,539,424 bytes and .text sizes A 1,279,043 / B 1,386,467 bytes. These results cannot establish acceptance of disassembly, D01 or all AC-29.

## 12. Improvements after measurement

### 12.1 Main workload turns and D07

Added ATICK to `acceptance-fixtures.py`, using `TASK-WAIT-MANY` with a zero-time clock target for a management turn. APACE preserves the 100ms/1000ms (50ms for I1) supply intervals as absolute deadlines while advancing subsequent main turns. The first management turn follows release immediately before sleep. Later turns during waiting can collect even if VM cleaning remains. Avoiding a fixed 100 calls to 1 MS prevents Windows sleep granularity from stretching the interval to about 1.5 seconds. OS deadline overruns remain possible.

`tests/task/task-console.fs` also advances management at the start of TC-POLL. Even after releasing the result and setting TC-JOB=0, the next display/input turn advances collection. No new request or Snapshot is created for collection. Management can also proceed on the next turn after the existing example's 10 MS display wait.

**The workload correction measures D07's 100ms publication → collection interval accurately with unchanged endpoints.** published still denotes ready publication, and reclaimed follows physical handback and collection of owned resources, ledger and slot. Keep all costs of result retrieval, validation, release, VM freeing and the next management turn within the interval. Measuring release API time alone would change its meaning. Treatment of independent Snapshot ownership and shared worker join remains as in section 10.3. The previous workload delayed management until the end of the wait. It now follows the decision to “collect on the next main turn after publication.”

A brief Windows investigation ran 2 requests each with old and new workloads using the same normal probe executable (`.work/post-measure/check-pace.py`, `pace-comparison.json` and raw.log files). Publication → collection changed for G1-open from 114.6069/122.8411ms to 0.6140/2.8138ms, G2 from 1,016.5971/1,014.7578ms to 10.9652/9.4581ms and T1 from 111.2379/115.7082ms to 6.6695/9.1179ms. Both used the improved search implementation to isolate host waiting. Excluded from full measurement maxima and counts. These checks guarantee neither 100ms nor acceptance of all cases. Repeat full measurements with new sources.

### 12.2 T1 search

Revised TS-SEARCH in `tests/task/task-search-worker.fs` as follows. The acceptance fixture also loads this file via INCLUDED, so examples and acceptance use identical implementations.

- For 1-byte searches use SCAN to find the next candidate and SKIP to find the end of consecutive matches. Count the entire matching run but expand only the first 1,000 stored positions.
- For multibyte searches filter first-byte candidates with SCAN and use COMPARE on up to 256 bytes at a time. After a match or mismatch resume 1 byte beyond the candidate to preserve overlapping matches.
- Limit each SCAN/SKIP range to 65,536 bytes and the 2 COMPARE regions to 512 bytes total. Avoid calls bypassing SEARCH work limits. Retain the allowed set and 64KiB per native call limit.
- Preserve count, 0-based byte positions, the first 1,000 matches, truncated and generation semantics. Continue calculating total matches beyond 1,000.

Added 12 cases to `verify-task-examples.py` comparing against an independent Python scan of all positions. Cases include empty text, term longer than text, no match, overlapping and alternating matches, NUL, a boundary crossing from position 65,535, a 256-byte term, multiple chunks and over 1,000 matches. Checked total count, stored count, truncated, all stored positions, generation and result byte length. T1 acceptance now checks the first 1,000 positions and truncated alongside total count 1,048,576.

Improved T1 computation in a short Windows trace took 0.3378/0.3196ms across 2 runs (`short-trace.json`) and 0.3328ms in the size diagnostic. The earlier 424–431ms T1 diagnostic in section 10.2 used different times and conditions. This gives neither a formal speed comparison nor a Linux 200ms verdict.

### 12.3 Windows queued cancellation at 54ms

Inspected the old fixture `fixtures/reclaim/queued.fs` and calls in `AC`. The order was TASK-CANCEL → THROW → AW → first TASK-STATE. **No 100/1000 MS or 1 MS occurs between cancellation and the next management turn.** AW uses 1 MS only if the first TASK-STATE remains nonterminal. In the 54ms sample publication occurred within the first subsequent turn. This differs from publication → collection overruns caused by supply interval waits.

APIs end with `acceptance.flush()`. Between the cancellation API's pre-poll and the next API's poll lie cancellation processing, API return, logging, Forth dispatch and OS scheduling waits. Raw data lacks individual boundary timestamps and OS scheduling records, so the specific contributor to 54ms remains unknown. The evidence establishes a 54ms gap between host turns without establishing a 54ms wait by the workload.

APACE/TC-TICK leaves cancellation → first state query ordering unchanged on this queued path. Fix (1) therefore provides no evidence of improving the 54ms delay. In 1 brief trial of the new workload, queued request → publication took 0.0033ms. This cannot establish resolution of the outlier. Keep the missed sample in section 10.4 and include it in Claude's queued reruns. On recurrence record cancel API return, before/after flush, next poll start and OS execution details to identify the cause.

### 12.4 Verification and handoff to Claude for reruns

Roku ran `zig build test`, `zig build test -Ddebug=false`, `zig build runtime-test`, `python tests/scripts/verify-task-examples.py` (16 groups), `python scripts/check-docs.py` (0 findings) and, for every Zig file listed by `git diff HEAD --name-only -- '*.zig'`, `zig fmt --check`. Logs are in `.work/post-measure/`. Default caches yielded AccessDenied. Setting ZIG_GLOBAL_CACHE_DIR/ZIG_LOCAL_CACHE_DIR inside the worktree resolved it. No full measurements, commits, branch creation or changes, pushes or tque changes.

Retain earlier runs and save reruns separately. First recheck publication → collection for all G1 shapes/G2/T1/I1 and T1 submission → publication with new workloads. G1 also has Linux submission → publication misses and the 80% rule, plus Windows open's 80% rule. Retain the requirement for 2 independent additional 10-minute runs per interactive case and execute the workloads command below independently 2 times per OS. Keep original and revised samples separate as evidence of rechecking the improvement. Extra trials alone cannot erase existing overruns.

Add 1,000 Windows queued trials. Linux queued maximum was below 80%, so this event alone requires no extra trials. Additional and pending items remain for Windows cancellation phases, Snapshot and memory from section 10.5 and missing phases in 10.6. Workload changes alone cannot resolve these. Present reasons and alternatives to Lemon before revising plans. Retain current counts here.

**Claude is to run the commands below. Roku has not run them.** Replace REF with the authorization reference identifying reruns on the revised version. In Windows PowerShell use the following commands, executing workloads independently 2 times.

```powershell
$hash = '7b341c1b6f6b12eeab2c6aa5bf31f24cde48c4e8bb555a89856744496dfc6032'
python tests/scripts/run-acceptance.py --mode measure --only workloads --probe-cases G1-open G1-wall G1-snake G2 T1 I1 --plan-sha256 $hash --confirmed REF
python tests/scripts/run-acceptance.py --mode measure --only reclaim --probe-cases queued --repetitions 1000 --plan-sha256 $hash --confirmed REF
```

On Linux also run workloads independently 2 times.

```sh
hash=7b341c1b6f6b12eeab2c6aa5bf31f24cde48c4e8bb555a89856744496dfc6032
python3 tests/scripts/run-acceptance.py --mode measure --only workloads --probe-cases G1-open G1-wall G1-snake G2 T1 I1 --plan-sha256 "$hash" --confirmed REF
```

Use a separate build and run for short Linux G1 cause diagnostics. Exclude from plan samples and verdicts. Run each shape at 64/128/256 once and T1 once. Save raw timestamps and differences for creation stages, restoration, computation, result copying and related steps. Even this trace cannot isolate submit → acquired queue time from host input copying, and result copying still includes execution reference release. Further boundary records would be needed to separate them.

```sh
zig build -Doptimize=ReleaseFast -Ddebug=false -Dtask-trace=true -Dtask-acceptance=false --prefix .work/linux-post-trace-build -j2
python3 tests/scripts/diagnose-task-workloads.py --sigma .work/linux-post-trace-build/bin/sigma --out .work/linux-post-trace --only G1 T1
python3 tests/scripts/diagnose-task-workloads.py --sigma .work/linux-post-trace-build/bin/sigma --out .work/linux-post-parent-fill --only G1 --parent-fill
```

`--parent-fill` applies only to G1 workers through b7073ab with a parent array initialization loop. Later workers write parent directions on a walled working board and lack the array. The option prints an explanation and stops there.

For the equivalent Windows size diagnostics, use the following commands.

```powershell
zig build -Doptimize=ReleaseFast -Ddebug=false -Dtask-trace=true -Dtask-acceptance=false --prefix .work/windows-post-trace-build -j2
python tests/scripts/diagnose-task-workloads.py --sigma .work/windows-post-trace-build/bin/sigma.exe --out .work/windows-post-trace --only G1 T1
python tests/scripts/diagnose-task-workloads.py --sigma .work/windows-post-trace-build/bin/sigma.exe --out .work/windows-post-parent-fill --only G1 --parent-fill
```

There is currently no evidence requiring a change to full measurement intervals. Existing raw data leaves Linux stage durations, OS breakdown of VM allocation and the Windows 54ms cause unresolved. Use the diagnostics above and logs on recurrence.

## 2026-11-25 Decision B — Preparing to target cancellation phases and repeat measurements

**The current plan starts here. Fixed values and commands in earlier sections are historical measurement records.** Lemon chose “B — change the measurement method to target stages reliably and repeat measurements.” All 3 OSs missed about 70% of cancellations targeting creation phases, and native FILL, SEARCH and ROLL stopped after missing all first 3 trials. Keep previous missing observations and overruns separate from new samples.

| Current fixed plan | SHA-256 (supply this exact expected value) |
|---|---|
| [Windows/Linux v4](../plans/TASK_CONTROL_ACCEPTANCE_PLAN.md) | `f4994e515253eac7cd10a71906d628a6760a998878b44d619cd80b1be856a36e` |
| [macOS v2](../plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md) | `aefdfe0e1e411c4d20eaf5aa520ebb68072a5ac686e38a7dd51f4d68288c0e36` |

Retained `.gitattributes` settings of `-text` for both plans. Changes cover the cancellation phase measurement method and native fixtures for maximum work, with trial counts unchanged. Windows, Linux and Mac each cover 25 creation stages, 5 native operations × 3 phases and queued cancellation, totaling 41 cases × 100 trials (4,100 per OS, 12,300 total). Additional and pending items in other groups remain unchanged. This cancellation rerun does not complete other work such as the 1,000 extra Windows queued trials.

### Implementation and choice relative to Claude's proposal

`task_acceptance.Storage.hold` signals the specified stage atomically. The worker waits there until observing the cancellation token. A host TASK-STATE turn sees the notification and invokes the public TASK-CANCEL handler with the same task id. requested denotes that entry, excluding the time waiting for hold from request → stop/collection. Preserved stopped/reclaimed semantics and ordinary cancellation handling. A 5-second real-clock guard, clock failure or shutdown token releases hold. Timeouts count as missing with hold_timeout=true. Normal builds remove the mechanism at comptime.

Hold creation and native before/after at the specified positions. The old notification method would continue missing during cases, so use a **conservative alternative that holds at native entry after prechecks and runs the entire maximum-size native operation after the request**. The next ordinary checkpoint detects the token. Identify this as method=`guarded-native-entry-full-call` and avoid recording a request during actual processing. This D07 check includes all remaining native work within 10ms request → stop. It cannot prove worst-case timing for every OS schedule or input.

FILL uses 64KiB. MOVE/COMPARE use 2 regions of 32KiB each. To avoid the old 256×256 first-candidate match, SEARCH now looks for 1 byte b in 65,535 bytes of a with no match (64KiB combined). COMPARE reads all equal bytes. ROLL increases from 4,000 cells to 8,192 cells (64KiB) and only this child uses `--data-stack-size 16384`. Fixture manifests and child commands identify workload and capacity differences. These representative maximum workloads cannot establish the slowest input across every pattern.

phase_ok requires requested stage=hold_stage=request_stage and hold_timeout=false. Interpret native_running as the entry described above. For queued work verify queued=true and no execution. Even equal native boundary and requested timestamps use atomic phase verification. Keep separate from previous timestamp inference. Smoke saves phase_ok while retaining endpoints of 0 and empty speed statistics. Missing task rows, phase mismatch and timeout count as missing. Remove the first 3 trial cutoff and never top up to a successful count.

### Rerun commands for Claude (pending at this point)

Run from each OS repository root. The runner builds ReleaseFast/debug=false/strip=true/task-trace=false/task-acceptance=true. Check the fixed plan before and after, retain earlier runs and save to a new run. The confirmation reference identifies Decision B. Scaling roughly 10 seconds for 123 Windows smoke trials gives about 5 minutes per OS. **Estimate under normal conditions excluding builds and environment checks — 5–15 minutes per OS or 15–45 minutes for 3 OSs.** OS and load affect duration. If all 4,000 holds time out at 5 seconds, allow about 5.6 hours per OS plus startup and collection. The 120-second abnormal stop guard is separate.

Windows（PowerShell）:

```powershell
python tests/scripts/run-acceptance.py --mode measure --only reclaim --repetitions 100 --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md --plan-sha256 f4994e515253eac7cd10a71906d628a6760a998878b44d619cd80b1be856a36e --confirmed lemon-approved-2026-11-25-phase-hold-B
```

Linux（Python 3）:

```sh
python3 tests/scripts/run-acceptance.py --mode measure --only reclaim --repetitions 100 --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md --plan-sha256 f4994e515253eac7cd10a71906d628a6760a998878b44d619cd80b1be856a36e --confirmed lemon-approved-2026-11-25-phase-hold-B
```

Mac (use zsh -lc even over SSH)

```sh
zsh -lc 'cd ~/source/zig/ForthSigma && caffeinate -i python3 tests/scripts/run-acceptance.py --mode measure --only reclaim --repetitions 100 --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md --plan-sha256 aefdfe0e1e411c4d20eaf5aa520ebb68072a5ac686e38a7dd51f4d68288c0e36 --confirmed lemon-approved-2026-11-25-phase-hold-B'
```

### Roku's brief Windows checks

Evidence is in `.work/phase-hold/`. No full measurements were run. `zig build test`, `zig build test -Ddebug=false`, `zig build runtime-test`, `zig build -Dtask-acceptance=true`, `python tests/scripts/verify-task-examples.py` (16 groups), `python tests/scripts/test-acceptance-macos.py` (14 tests), `zig build -Dtarget=aarch64-macos -Dtask-acceptance=true` and `zig build -Dtarget=x86_64-linux -Dtask-acceptance=true` exited 0. Zig used caches within the worktree. Cross-building cannot replace execution on target hardware.

Ran `--mode smoke --only reclaim --repetitions 3 --sigma zig-out/bin/sigma.exe` with maximum workloads. In `.work/acceptance/20261124T215513Z-149d9962/`, all 41 cases × 3 attempts = 123 trials had phase_ok=true, phase_missing_count=0, no missing and empty speed statistics. Internal times were 0, so neither 10ms nor 100ms was assessed. This functional check preceded the plan revision. Full measurement under the new fixed plan remains separate. Final revision checks follow.

`python tests/scripts/test-acceptance-hold.py` checked 1 case each of the host proceeding to BYE without calling TASK-CANCEL and cancellation and collection after the 5-second guard. Both reached hold_stage=vm_start. BYE reported hold_timeout=false and timeout true. Exit code 0. Evidence is in `.work/phase-hold/guards/`.

Built normal binaries from a source copy equivalent to pre-change and current sources with identical ReleaseFast/debug=false/task-trace=false/task-acceptance=false settings. Compared every byte of PE .text. Both contained 1,532,928 bytes and matched exactly with SHA-256=`1510320cab491aa5d634347d440bfa6c09c19423fea13e76992e84ea0102f15d` (`normal-control.py`, `compare.py` and `normal-comparison.json`). The control used unchanged HEAD runtime_base/host_task_api and task_acceptance retaining preexisting changes while excluding the new hold alone. The full existing A/A′/B AC-29 and normal single-VM speed comparisons remain separate.

Again, no git commits, branch changes, pushes or tque changes were made.

The smoke run verifying final fixed plan v4 is `.work/acceptance/20261124T220109Z-86a87405/`. Reconfirmed phase_ok=true on all 41 cases × 3 attempts = 123 trials, 0 missing, empty speed statistics and runner exit code 0. Verified `python scripts/check-docs.py` (0 findings), `zig fmt --check` for all 5 changed Zig files and text attribute unset for both plans. Checked unchanged ordinary API semantics in Japanese word reference descriptions and updated source hashes and generated documents. Logs are in `.work/phase-hold/`.

## Decision B rerun results and Windows collection outliers

### Results on 3 OSs (2026-11-25)

For Windows, Roku recalculated full v4 results on main `0019f97` from 07:06–07:10 JST using `.work/acceptance/20261124T220657Z-67318d59/`, its `results.json` and all raw.log files. Linux/Mac values were supplied by Lemon after verification by Claude. Roku neither reran them on hardware nor recalculated raw data. The following pre-change full measurements remain separate from diagnostic trials below.

| OS / run | phase_ok / missing phases | Maximum request → stop | Maximum request → collection | Maximum queued cancellation | Maximum per 1 management turn |
|---|---:|---:|---:|---:|---:|
| Windows / `20261124T220657Z-67318d59` | 4,100/4,100 / 0 | 0.5537ms | 192.2701ms | 0.0138ms | 0.1905ms |
| Linux / `20261124T220656Z-69534690` | 4,100/4,100 / 0 | 0.162ms | 1.28ms | 0.016ms | 0.089ms |
| Mac / `20261124T220659Z-ecc430ed` | 4,100/4,100 / 0 | 0.020ms | 1.62ms | 0.011ms | 0.036ms |

Windows had `phase_complete=true`, `phase_missing_count=0` and no `missing`. The 41 cases × 100 repetitions = 4,100 trials yield 4,200 request → collection task samples because queued workloads cancel both waiting task and running blocker. There were 8 overruns above 100ms. Across all tasks, median request → collection was 0.26675ms and p95 was 16.0848ms. Even with per-stage medians near 0.26ms assess outliers separately. Queued cancellation denotes request → publication (`queued_cancel_publish_ns`). Supplied Linux/Mac maxima showed no 100ms overruns.

### Management turn timestamps for the original 8 cases

Recalculated using `tests/scripts/diagnose-task-reclaim.py --analyze` with output at `.work/reclaim-diagnostics/original.json`. Extracted the last turn before publication and all turns from publication through collection from ACCEPTANCE lines in each raw.log. The table shows **start–end relative to published at 0ms** in chronological order from left to right, independent of log output order. Add `reclaim-` before each trial name and `.raw.log` after it.

| Trial | Request → collection ms | Previous turn ms | All management turns within interval ms |
|---|---:|---|---|
| cancel-catches_allocated-0066 | 101.4732 | −0.0016〜−0.0014 | 101.4393〜101.4410; 101.4476〜101.4479; 101.4511〜101.4513; 101.4566〜101.4716 |
| cancel-frames_allocated-0007 | 168.2126 | −0.0030〜−0.0026 | 168.1747〜168.1762; 168.1908〜168.1910; 168.1946〜168.1948; 168.2002〜168.2097 |
| cancel-loops_allocated-0032 | 192.2701 | −0.0020〜−0.0015 | 192.2337〜192.2353; 192.2485〜192.2487; 192.2524〜192.2526; 192.2584〜192.2681 |
| cancel-loops_allocated-0035 | 109.2639 | −0.0019〜−0.0016 | 109.2339〜109.2355; 109.2427〜109.2429; 109.2463〜109.2464; 109.2519〜109.2620 |
| cancel-return_allocated-0052 | 100.4714 | −0.0021〜−0.0018 | 100.4350〜100.4363; 100.4505〜100.4507; 100.4543〜100.4545; 100.4601〜100.4694 |
| cancel-state_reserved-0016 | 172.0684 | −0.0053〜−0.0049 | 172.0296〜172.0314; 172.0441〜172.0443; 172.0480〜172.0482; 172.0534〜172.0632 |
| cancel-state_reserved-0018 | 125.8004 | −0.0148〜−0.0145 | 125.7544〜125.7554; 125.7670〜125.7673; 125.7708〜125.7710; 125.7761〜125.7857 |
| native-search-native_running-0005 | 140.7037 | −0.0177〜−0.0172 | 140.6334〜140.6357; 140.6564〜140.6568; 140.6631〜140.6633; 140.6720〜140.6860 |

All 8 cases delayed the first post-publication turn by 100–192ms. Collection took only about 0.03–0.05ms after turns resumed. Management turns themselves were short. The 7 creation cancellation fixtures waited with `BEGIN AP ... REPEAT` without `MS`. Windows Sleep resolution alone cannot explain these 7 cases. Native workload `AW` uses `1 MS`, so separate turn gaps around 16ms are possible. Section 10.3's ordinary workload analysis cannot apply directly to these cancellation fixtures.

### Release, handback, join and logging breakdown

Extra clocks are enabled only with `-Dtask-acceptance=true -Dtask-reclaim-diagnostics=true` and removed at comptime normally. `worker_retirement_ns` measures post-publication destroy start to end for the independent retirement owner, including FreshVm deinit, storage/state freeing and retirement owner release. `worker_handback_ns` covers that end until just before clearing cleaning after acquiring the queue gate. Workers write timestamps only to Jobs retained by cleaning. The host reads after synchronizing and confirming cleaning clearance. `host_destroy_ns` covers Execution deinit, input, name and Task release through slot clearing. `worker_join_ns` measures the shared worker's thread.join start to end, a shutdown cost after each task's reclaimed timestamp.

Also measured complete ACCEPTANCE formatting and file output via `acceptance_flush_ns`. Only this interval surrounds output externally and reports in the next flush. Final flush duration goes unrecorded without another output. Never add or subtract this value from collection endpoints. Only the host serializes. Workers never write the event array.

Diagnostic runner `tests/scripts/diagnose-task-reclaim.py` uses the same fixtures and holds without invoking the main runner's measure/smoke. Ran 300 trials each for 5 previously overrun creation stages and SEARCH native_running, totaling 1,800. Settings were ReleaseFast/debug=false/strip=true/task-trace=false. Raw logs, executable hashes and statistics are under each run in `.work/reclaim-diagnostics/`. Sampler on retains 10ms OS memory monitoring and off disables monitoring. All values below are ms.

| Diagnostic run | Max request → collection | Max worker release | Max post-release handback | Max host release | Max join | Max management turn | Max flush |
|---|---:|---:|---:|---:|---:|---:|---:|
| `sampler-on` (before fix) | 72.8226 | 0.2446 | 0.0007 | 0.1060 | 0.1738 | 0.1113 | 179.5307 |
| `sampler-off` (before fix) | 167.1065 | 0.3115 | 0.0013 | 0.0282 | 0.2081 | 0.0313 | 167.0608 |
| `fixed-sampler-on` (after fix) | 16.6478 | 0.3225 | 0.0011 | 0.0724 | 0.4833 | 0.0752 | 45.1991 |

In pre-fix sampler-off `catches_allocated-0090.raw.log` with request at 0, flush occupied **0.0008–167.0616ms**, worker release **0.0035–0.0240ms**, handback 0.0241ms and collection 167.1065ms. This directly places the delay inside ACCEPTANCE output outside management turns. In sampler-on `catches_allocated-0288`, flush likewise occupied 0.0012–72.7806ms of 72.8226ms request → collection. Reproduction without memory monitoring rules out VirtualQueryEx monitoring as a necessary condition.

**The confirmed cause was synchronous logging by instrumentation at each API exit after cancellation requests, delaying the next management turn.** The original 8 cases lack flush endpoints, so the same output call cannot be established as responsible for every delay. Hypothesis — the same output wait likely dominated the original 8 too. These clocks cannot distinguish Defender, other processes, filesystem or thread scheduling as the cause of delayed output. Avoid attributing it to any particular process or internal VirtualFree page handling. At least the reproduced 167ms fell outside VM release and join. The location of synchronous output can be corrected in code.

### Correction and D07 treatment

The instrumented host increments the outstanding count on first TASK-CANCEL receipt and decrements it in dump after physical task release and slot collection. Defer ACCEPTANCE flush while cancellations remain uncollected and store timestamps in the existing event array. Support multiple task cancellations and output after all are collected. Since smoke uses requested=0, register exactly 1 time using `request_recorded` independently of the timestamp. Preserve management turn times and request, stop, publication and collection endpoints. Leave release time and inter-turn waits in measurements. The existing array capacity remains 512 events. On overflow emit `lost_events` as before and let the acceptance runner mark missing data. Retention remains bounded.

Worker VM release already occurred outside management turns and took at most 0.323ms here. No evidence justified subdividing release or adding a release thread, so ordinary execution and collection remain unchanged. All 1,800 post-fix diagnostic trials matched designated phases with 0 missing, `lost_events` 0 and 0 overruns of 100ms request → collection or 1ms management turns. This does not establish full acceptance or a guarantee across OSs. The maximum around 16ms agrees with native workload `1 MS` turn intervals, though OS wait details were outside measurements.

To check normal-path impact, sequentially built the HEAD archive and the 4 revised Zig files at **the same source location**. With ReleaseFast/debug=false/strip=true/task-trace=false/task-acceptance=false, PE `.text` matched byte for byte at 1,532,928 bytes and SHA-256=`955e53b3e44a95130d83f768441e815a60dad1bf064967988316c536794c5016` (`normal-comparison-same-path.json`). Initial comparison at different locations showed differences in address-containing `.text`, prompting the same-location comparison. Identical normal instructions provide evidence against introducing a median +1%/p95 +2% speed impact. This gives no direct speed measurement and leaves overall AC-29 open.

### Verification and handoff to Claude

Logs are in `.work/reclaim-diagnostics/checks/`. Ran `zig build test`, `zig build test -Ddebug=false`, `zig build runtime-test`, `zig build -Dtask-acceptance=true`, `python tests/scripts/verify-task-examples.py` and `python tests/scripts/test-acceptance-hold.py`. Added a hold regression check that AP after cancellation before release emits no ACCEPTANCE line but a task line appears after collection, also verified in smoke with timestamps 0. Final documentation and fmt results follow below.

Claude can reproduce the investigation separately from full acceptance measurements in Windows PowerShell.

```powershell
$env:ZIG_GLOBAL_CACHE_DIR = "$PWD\.work\zig-global-cache"
zig build -Doptimize=ReleaseFast -Ddebug=false -Dstrip=true -Dtask-trace=false -Dtask-acceptance=true -Dtask-reclaim-diagnostics=true --prefix .work/reclaim-diagnostics/final-build -j2
python tests/scripts/diagnose-task-reclaim.py --sigma .work/reclaim-diagnostics/final-build/bin/sigma.exe --out .work/reclaim-diagnostics/claude-investigation --repetitions 300
```

Use `--sampler off` to disable monitoring. Set `--out` to a new directory to preserve old runs. Final source diagnostics include a guard against accessing a Job after publication without a retirement owner.

The following commands are for Claude's post-fix Windows full measurements. The runner creates a normal acceptance build without extra breakdown clocks. Fixed plan v4 and endpoints are unchanged. Preserve the earlier 8 overruns and append new results. For Linux/Mac reruns use the OS commands in the previous section and retain new source identity and new runs.

```powershell
python tests/scripts/run-acceptance.py --mode measure --only reclaim --repetitions 100 --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md --plan-sha256 f4994e515253eac7cd10a71906d628a6760a998878b44d619cd80b1be856a36e --confirmed lemon-approved-2026-11-25-phase-hold-B
```

Roku conducted no full acceptance measurements, git commits, branch changes, pushes or tque changes.

Final verification is in `.work/reclaim-diagnostics/checks-final/results.json`. The 6 commands above plus `python scripts/check-docs.py` (0 findings) and `zig fmt --check build.zig src/core/task_acceptance.zig src/core/task_queue.zig src/host_task_api.zig` all exited 0 across 8 checks. Verified unchanged normal API semantics in Japanese TASK-CANCEL/TASK-RELEASE descriptions and updated implementation source hashes. Also checked 3 trials per target and 1 queued workload with the final diagnostic build, with no missing events (`final-guard-check/`). Kept this verification outside the 1,800 trials above.

## Full cancellation phase measurements after deferring output (2026-11-25)

Main `ff7363b`, plan v4 (`f4994e51…a36e`), macOS plan v2 (`aefdfe0e…0e36`), authorization reference `lemon-approved-2026-11-25-phase-hold-B`. Claude ran all 3 OSs concurrently (07:27–07:30 JST), 41 cases × 100 trials per OS.

| OS / run | phase_ok / missing | Max request → stop | Max request → collection | Max queued cancellation | Max per 1 management turn |
|---|---|---|---|---|---|
| Windows / `20261124T222722Z-ce3f2f55` | 4,100/4,100 / 0 | 0.379ms | 16.72ms | 0.0034ms | 0.101ms |
| Linux / `20261124T222719Z-24000d52` | 4,100/4,100 / 0 | 0.167ms | 1.27ms | 0.0019ms | 0.134ms |
| Mac / `20261124T222720Z-457847ee` | 4,100/4,100 / 0 | 0.027ms | 1.60ms | 0.001ms | 0.081ms |

Across all metrics on all 3 OSs there were 0 overruns and 0 above 80% (no additional trials). The 8 Windows overruns in the previous run (`20261124T220657Z-67318d59`) attributed to synchronous instrumentation output did not recur after correction. Preserve the previous records. Across 25 creation stages, 5 native operations × 3 phases and queued cancellation, all 3 physical OS environments met D07's 10ms request → stop, 100ms request → collection and 10ms queued cancellation targets.

## Interactive reruns (2026-11-25) and G1 delay

### Full measurements on 3 OSs

Claude ran `d6fa707` at 07:31–09:32 JST. Each workload ran for 10 minutes in 2 independent trials. Recalculated Windows raw logs from `.work/acceptance/20261124T223120Z-b8d5bf52` and `20261124T233128Z-a4d24036`. The 2 Windows figures follow run order. Linux and macOS summaries came from Claude. Times are ms.

| Metric | Windows | Linux | macOS |
|---|---:|---:|---:|
| G1-open median submission → publication | 98.77 / 98.95 | 176 | 83–85 |
| Same metric over 100ms | 408/2,748, 445/2,747 | All | 1 case |
| G1-wall median submission → publication | 60.46 / 60.30 | 96 | No breakdown supplied |
| G1-snake median submission → publication | 68.50 / 68.66 | 116 (all over) | No breakdown supplied |
| T1 median submission → publication (maximum) | 6.97 / 7.01 (8.42 / 8.18) | No data supplied | No data supplied |
| I1 median publication → collection (maximum) | 36.69 / 37.16 (123.40 / 176.36) | No data supplied | No data supplied |
| Maximum I1 waiting count | 4 | 4 | 4 |

Earlier G1 maxima were Windows 87.72 and macOS 81.3. Previous Linux medians were open 147.12, wall 80.79 and snake 96.81. Combined across 3 shapes, 2,437/8,769 exceeded target with a maximum of 164.72. In addition to I1, Windows publication → collection had 1 overrun each for T1 (128.87) and G1-open (103.76).

### Isolating factors on Windows

In `acceptance-probes.py`, `run` writes stderr and stdout directly to the same file. During execution the parent samples memory with waits of about 10ms. For workloads, the parent parses logs only after child exit. `Session.read(1)` belongs to a separate `response` measurement path. G1 submissions are sequential and `APACE` runs after result retrieval, validation and release. During execution both old and new `AW` use `TASK-STATE` and `1 MS`. Windows `MS` flushes output and calls `Sleep`. Full measurement raw logs also show management turns spaced about 15–16ms apart in places. Requesting 1ms cannot imply 1,000 turns per second.

For 256×256 open, used identical binary, dictionary and input, varying only the supply wait call between `100 MS` and `100 APACE`. This short diagnostic used 10 requests per process. The following table shows 2 representative consecutive trials with the same trace + acceptance binary. Each time is the median of task intervals. Waiting includes host input preparation. VM preparation includes restoration, permission checks and input copying. The final interval includes result copying. Parent CPU is parent process CPU seconds divided by wall seconds while the child ran, with 1 core at 100%, excluding subsequent analysis.

| Supply wait | Submission → acquisition ms | Acquisition → computation start ms | Forth computation ms | Forth return → publication ms | ACCEPTANCE lines/s | bytes/s | Parent CPU |
|---|---:|---:|---:|---:|---:|---:|---:|
| 100 MS | 3.370 | 3.672 | 90.178 | 0.012 | 61 | 6,790 | 0.0% |
| 100 APACE | 3.471 | 3.686 | 90.102 | 0.012 | 97 | 10,450 | 2.1% |

Reversing the same pair yielded 91.013 / 89.797ms computation (APACE / MS). Short parent CPU readings vary with clock granularity and execution order. 0.0% reflects rounding. Even the full measurement binary without trace gave open submission → publication of APACE 98.54 and MS 98.35 without memory monitoring. Main open output was about 96 lines and 10.4kB/s in both runs. Despite increased output, parent reading or waiting alone could not reproduce the roughly 20ms or greater Windows regression.

**The difference reproduced when varying inclusion of worker native cancellation phase instrumentation.** `task_memory.zig` checks target native names around builtins. Workloads specify no target and record no native timestamps, but previous acceptance builds still contained checking code. A control removed only these observation calls from current sources while retaining APACE, monitoring and logs. Median open times were current 98.996 / 99.009ms and control 68.758 / 68.855ms (order reversed, 10 requests each). The same workload with instrumentation from `bce27b9` took 75.65 / 76.66ms. This does not recreate the exact saved first measurement executable. The difference covers **all generated code** including probes. Individual branch costs and effects of machine instruction placement were not isolated. The user omitted Linux/macOS attribution on 2026-12-31 because the question concerned measurement tools rather than product behavior.

For `workloads` added the build option `-Dtask-native-probe=false`. Normal production builds already disabled this probe. Cancellation measurements keep their existing build. The runner records the actual binary SHA and checks the child configuration line. Requesting a native phase from a binary without native observation now fails at startup. D07 timestamps, the 1ms per 1 turn target, recording of every management turn, memory monitoring and supply, publication and collection paths remain unchanged. Even with the revised formal settings, 10 requests each gave open 107.30→75.62, wall 57.05→41.42 and snake 69.61→49.68ms. Another verification build was running concurrently during this brief comparison. Exclude these figures from acceptance. Diagnostic fixtures and raw data are in `.work/g1-study/`, runner smoke for 6 workloads in `.work/acceptance/20261125T004719Z-078f76a3/`.

After other verification builds finished, reversed order on the same APACE workload — old → new → new → old. Median open submission → publication with 10 requests each was **98.96→70.02→71.38→98.71ms**. Maximum management time per 1 turn in the new version was 0.0275 / 0.0318ms. A separate short trace diagnostic gave revised open Forth computation of 55.13 / 54.25ms with MS and 54.41 / 54.68ms with APACE. Revised APACE submission → acquisition was 3.83 / 3.85ms, acquisition → computation start 3.85 / 4.21ms and return → publication 0.014 / 0.011ms. Sources are `.work/g1-study/clean*.log` and `paired-final/summary.json`.

### I1 publication → collection

I1 checks 5 slots sequentially with `FEED`, retrieves, validates and releases results, then waits with `50 APACE` until the next pass. `ATICK` advances management without returning ownership of results awaiting release. The initial 4 waiting entries match the workload design of submitting behind a running blocker.

| Windows run | Task IDs over 100ms | Count | End of one management turn → next start near the interval |
|---|---|---:|---:|
| 1 | 21125〜21127 | 3 | 118.059ms |
| 2 | 12680〜12684 | 5 | 140.451ms |
| 2 | 45070〜45074 | 5 | 106.452ms |

The 13 cases shared three long gaps between turns. In every group, management turns starting between publication and collection took at most 0.03ms each. Of the maximum 176.36ms sample, 140.45ms fell between turns, blocking the next result check and release. Raw logs lack sleep entry/exit timestamps, waits during file writing and OS thread switches. They cannot identify what occupied these three gaps. To isolate OS-level factors on recurrence, collect Windows scheduling and file I/O traces in **separate diagnostics** and match the affected child main thread using the same QPC timestamps. Preserve the 13 cases.

An additional diagnostic limited I1 to 100 requests and sampled UTIME around `1 MS` in APACE, outputting values together at exit. Across 84 calls the median was 15.600ms and maximum 16.597ms. Ordinary waits exceeded 1ms. No gap above 100ms recurred in this short test (`.work/g1-study/I1-sleep.fs` and corresponding `.log`).

### Hardware diagnostics and reruns by Claude

To compare causes on Linux and macOS first, run the following at the repository root with a new output directory. Use 10 requests per trial in MS → APACE → APACE → MS order. Keep trace timings separate from full measurements.

```sh
for probe in true false; do
  zig build -Doptimize=ReleaseFast -Ddebug=false -Dstrip=true -Dtask-trace=true -Dtask-acceptance=true -Dtask-native-probe=$probe --prefix .work/g1-diag-$probe -j2 || exit 1
  python3 tests/scripts/diagnose-g1-pacing.py --sigma .work/g1-diag-$probe/bin/sigma --out .work/g1-pacing-$probe || exit 1
done
```

Claude runs full measurements on each OS. Revision was necessary because unused cancellation phase instrumentation altered worker time for the same computation in interactive workloads. Fixed Windows/Linux at v5 and macOS at v3. Replace `REF` below with the actual authorization reference. Each command creates 2 independent runs of 6 workloads × 10 minutes each. Stop if run 1 fails.

Windows（PowerShell）

```powershell
foreach ($n in 1,2) {
    python tests/scripts/run-acceptance.py --mode measure --only workloads --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md --plan-sha256 e96ba422a56d0afa294f572443a745c7d34152adb77e984283fd5340a064a7e8 --confirmed "REF-workloads-$n"
    if ($LASTEXITCODE -ne 0) { throw "workloads run $n failed" }
}
```

Linux (repository root)

```sh
for n in 1 2; do
  python3 tests/scripts/run-acceptance.py --mode measure --only workloads --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md --plan-sha256 e96ba422a56d0afa294f572443a745c7d34152adb77e984283fd5340a064a7e8 --confirmed "REF-workloads-$n" || exit 1
done
```

macOS (Claude's default working directory)

```sh
zsh -lc 'cd ~/source/zig/ForthSigma || exit 1; for n in 1 2; do caffeinate -i python3 tests/scripts/run-acceptance.py --mode measure --only workloads --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md --plan-sha256 44622846f887091e8a2a3dfcfdda48e149438594678523ae4121eae713b683b8 --confirmed "REF-workloads-$n" || exit 1; done'
```

### Windows verification

Passed `zig build test`, `zig build test -Ddebug=false`, `zig build runtime-test`, `zig build -Dtask-acceptance=true`, `python tests/scripts/verify-task-examples.py` (16 groups), `python tests/scripts/test-acceptance-hold.py`, `python tests/scripts/test-acceptance-macos.py` (14 tests), `python scripts/check-docs.py` (0 findings) and `zig fmt --check` on 3 changed Zig files. Smoke checked the FILL execution phase with native observation. The same native selection on a binary without observation exited with `NativeProbeDisabled`. Roku performed only brief Windows diagnostics and functional tests.

## Full interactive measurements after optimizing the G1 worker (2026-11-25)

Main `0bb8a41` (G1 worker rewritten with a walled working board), plan v5 (`e96ba422…a7e8`) and macOS plan v3 (`44622846…83b8`). Claude ran all 3 OSs concurrently (12:21–14:22 JST). Each workload ran 10 minutes × 2 independent runs. Values show the range of medians across 2 runs and the maximum over the 2 runs.

| Workload (target) | Windows | Linux | Mac |
|---|---|---|---|
| G1-open submission → publication (100ms) | 34.0–34.2ms / 42.1ms | 46.8ms / 59.2ms | 46.1–46.2ms / 56.6ms |
| G1-wall（100ms） | 19.8〜19.9ms / 38.3ms | 26.6ms / 32.3ms | 44.5ms / 52.7ms |
| G1-snake（100ms） | 32.0〜32.1ms / 40.6ms | 44.0ms / 53.4ms | 45.9〜46.0ms / 55.9ms |
| G2（500ms） | 136.4〜136.7ms / 157.1ms | 221.8〜222.0ms / 239.6ms | 142.2〜142.3ms / 163.5ms |
| T1（200ms） | 7.0〜7.1ms / 11.3ms | 8.0〜8.1ms / 9.7ms | 29.9〜30.2ms / 33.2ms |
| I1 submission → publication (250ms) | 18.0–19.9ms / 45.5ms | 25.2ms / 62.3ms | 21.2–21.7ms / 65.2ms |
| Maximum per 1 management turn (1ms) | 0.592ms | 0.452ms | 0.192ms |

run：Windows `20261125T032146Z-2e4ed0af`・`20261125T042154Z-d358c634`、Linux `20261125T032136Z-45c9954c`・`20261125T042205Z-e63d6606`、Mac `20261125T032140Z-29144992`・`20261125T042150Z-34c7c910`。

- Submission → publication had 0 overruns and 0 above 80% for every workload across 3 OSs. Linux G1-open reached target after all trials exceeded it in the previous run (`b7073ab`, median 116ms).
- Linux and Mac had 0 overruns on all metrics. Only I1 queue_waiting=4 exceeded 80% because the workload intentionally maintains 4 waiting entries.
- Only Windows retained publication → collection outliers — 13 in I1 (2nd run, maximum 176.5ms) and 1 in G1-open (1st run, 117.0ms). G1-open and T1 also exceeded 80% on publication → collection. Earlier work located these cases in gaps of at least 100ms with no main thread progress. The cause remained open. Next, timestamp each phase of main turns.

## Cause of Windows publication → collection outliers

### Scope and evidence

Investigation from main `04eddb5`. No full acceptance measurements. All runs below are independent diagnostics and leave the previous section's formal samples and overrun counts unchanged. No commits, branch creation, pushes or tque changes.

Added `-Dtask-main-diagnostics=true`. The same host monotonic clock as D07 surrounds entire main task APIs (including TASK-WAIT-MANY), acceptance log flush, all of MS, Windows Sleep itself, stdout flush, standard event input and KEY?. Windows also stores GetThreadTimes differences. Coarse CPU update granularity means 0 cannot establish absence of executed instructions. Use fixed storage of 262,144 records and emit MAIN-SPAN lines only at exit. Report overwrite counts explicitly. The diagnostic runner detects missing data and incomplete exit records. Normal builds eliminate clock reads, storage and output at comptime.

`tests/scripts/diagnose-task-main.py` uses existing workloads fixtures and 10ms memory monitoring without invoking the main runner's measure/smoke. Split each workload's 10 minutes into 120 seconds × 5 processes. Aggregate stage records overlapping publication and collection, maximum time per stage and gaps of at least 100ms outside host calls. Splitting preserves full coverage within fixed storage for diagnosis. It cannot substitute for a continuous 600-second acceptance process.

### Reproduced gaps

Evidence consists of manifests, raw files, JSON and summaries in `.work/main-gap/run1/` and `.work/main-gap/run2/`. Both executables used ReleaseFast/debug=false/strip=true, task-acceptance=true, task-native-probe=false and task-trace=false. run1 recorded stage wall times. run2 added acceptance_flush breakdowns and thread CPU time.

- In run1, I1 had 47,880 tasks in 10 minutes and 0 overruns above 100ms. G1-open reproduced 1 case (task 758, 109.8201ms) in 4,020 tasks over 10 minutes. TASK-STATE ran 98.272ms from entry at 62,371,354,864,000ns to exit at 62,371,453,136,000ns. The enclosed management turn took 0.001ms. Subsequent Sleep took 11.8502ms. The long delay occurred after the management turn in TASK-STATE, outside Sleep.
- In run2, I1 reproduced 21 cases among 47,885 tasks in 10 minutes. All occurred in the last 120-second process `I1-004.raw.log`. The three gaps above 100ms fell within acceptance_flush as shown below. Both gaps over 100ms outside host calls and missing stage records numbered 0.

| acceptance_flush start → end (ns) | Wall time | Recorded thread CPU increment | Overlapping publication → collection outliers |
|---|---:|---:|---|
| 62,968,522,546,000 → 62,968,655,225,900 | 132.6799ms | 0 | task 1130〜1134（137.9962〜157.4436ms） |
| 62,999,626,755,300 → 62,999,753,504,800 | 126.7495ms | 0 | task 3601〜3605（159.8659〜181.1623ms） |
| 63,031,092,388,500 → 63,031,237,493,300 | 145.1048ms | 0 | task 6096〜6100（179.3227〜209.0329ms） |

The remaining 6 cases comprised task 4850 (103.0515ms) overlapping a 39.6195ms flush and tasks 7344–7348 (111.3158–132.4948ms) overlapping a 74.9447ms flush. Even output waits under 100ms can exceed D07 when combined with workload waits for result checks and release. Existing logs were written after the management turn ended, so short management turns alone could not reveal this.

Diagnostics also moved stderr alone to a dedicated thread, but task 960 in `.work/main-gap/fixed-run/I1-000.raw.log` took 101.9394ms. Of 103.3431ms for MS, stdout flush took 96.5619ms and Sleep 6.7789ms. Forth RESULT display also writes to the same log file, making stderr changes alone insufficient. Withdrew this proposal and left production and acceptance output code unchanged. Stopped subsequent incomplete processes when withdrawing the proposal and limited comparisons to this completed interval.

### Isolating candidate causes and correction

1. **Sleep delay** — The main reproduced gaps over 100ms occurred in acceptance_flush or stdout flush. Distinguish total MS from Sleep duration. Source contained no timeBeginPeriod call and the power plan was Balanced. Neither observation establishes causation. Product MS and OS timer settings were unchanged.
2. **Full pipe due to slow parent reads** — Old workloads connected stdout/stderr directly to one file with no output pipe. This cannot explain the earlier gaps. Stage timestamps confirmed the child spent long periods in synchronous logging.
3. **CPU contention with Python or other processes** — Recorded thread CPU time during long flushes was 0, providing no evidence of ongoing main computation. These clocks alone cannot distinguish waiting from OS scheduling delays or exclude brief CPU contention.
4. **Defender or other file scanning** — Long intervals matched log writes, but a causal relationship with scanning processes remains open. Hypothesis — file I/O waits or scanning may have contributed. Defender and OS settings were unchanged.
5. **Page faults and release** — The long reproduced gaps fell outside management turn collection and release. No OS trace can rule out page faults within log writes.

Tried `wpr -start GeneralProfile -filemode` to separate OS scheduling waits, I/O and hard faults. Startup failed with `Failed to enable the policy to profile system performance` and `0xc5585011`. Both before and after, `wpr -status` showed no recording. Neither Defender causation nor unavoidable OS behavior can be established. **The confirmed path is the instrument connecting child stdout/stderr directly to a file, where synchronous output stalls the main thread before its next management turn.** Previous official runs lack stage records, so these results cannot prove the OS-level causes of all 14 earlier cases.

For Windows workloads only, a dedicated parent thread continuously reads stdout/stderr from one pipe into memory. Write the log only after child exit, without intervening file writes during reading. Cap log contents at 128MiB. Record overflow or read errors as failures. Continue draining even after overflow so the child never blocks on a full pipe. Leave live log checking in memory/native runs and existing Linux/macOS paths unchanged.

Retained D07 published/reclaimed timestamps, individual management turn records, fixtures, supply waits, result retrieval and release and 10ms memory monitoring. Never substitute parent log receipt time for child timestamps. `test-acceptance-output.py` runs 20,000 turns (2 × 10,000) to check full line order, absence of parent log writes before child exit and draining to completion even when overflow counts as failure.

### Post-fix diagnostics and verification

Evidence is in `.work/main-gap/buffered-run/`. Used **the same executable** as run2 (SHA-256 `d6573216fc6c9ac3c4f9f2826e66d2ae815d30a64c83a87c5216ceb680d437c7`), changing only the destination and parent storage method. Ran I1 and G1-open for 120 seconds × 5 each, totaling 10 minutes apiece.

| Workload | Tasks | Publication → collection over 100ms | Max publication → collection | Max per 1 management turn |
|---|---:|---:|---:|---:|
| I1 | 47,960 | 0 | 57.5116ms | 0.4897ms |
| G1-open | 3,854 | 0 | 16.4458ms | 0.2520ms |

Across all processes there were also 0 host intervals above 100ms, gaps above 100ms outside host calls or missing stage records. The diagnostic retained D07's 1ms per 1 management turn target. Even before correction one I1 run had 0 overruns in 10 minutes, so this count alone cannot formally establish resolution. A separate regression test over 20,000 turns also confirmed elimination of log file writes during child execution. Claude handles formal reruns and acceptance assessment.

Compared normal paths by building HEAD and changed sources sequentially at the same location with ReleaseFast/debug=false/strip=true/task-acceptance=false/task-trace=false. The final version also guarded instrumentation callers with comptime conditions. PE `.text` matched byte for byte at 1,532,928 bytes and SHA-256 `955e53b3e44a95130d83f768441e815a60dad1bf064967988316c536794c5016` (`.work/main-gap/normal-comparison/guarded-comparison.json`). This supports absence of added instrumentation instructions on normal paths. Full speed measurements were separate. Even with caller comptime guards, the final diagnostics-enabled binary matched run2 and buffered-run byte for byte including SHA-256 (`.work/main-gap/diagnostic-final-comparison.json`). The table above corresponds to final instrumentation code. Verification results appear at the end of this section.

### Rerun commands for Claude

Roku has not run these steps. Use Windows PowerShell at the repository root. The runner creates a normal acceptance build. Leave task-main-diagnostics at its default false for full measurements. Plan v5 and D07 interval definitions are unchanged. Replace the confirmation reference with a name identifying this instrumentation change.

```powershell
foreach ($n in 1,2) {
    python tests/scripts/run-acceptance.py --mode measure --only workloads --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md --plan-sha256 e96ba422a56d0afa294f572443a745c7d34152adb77e984283fd5340a064a7e8 --confirmed "REF-Windows-buffered-output-$n"
    if ($LASTEXITCODE -ne 0) { throw "workloads run $n failed" }
}
```

Repeat cause diagnostics separately from full measurements. Compare `--output direct` and `--output buffered` using the same instrumented executable. Run each workload for 10 minutes and record every 120 seconds. Use fresh output destinations.

```powershell
zig build -Doptimize=ReleaseFast -Ddebug=false -Dstrip=true -Dtask-trace=false -Dtask-acceptance=true -Dtask-native-probe=false -Dtask-main-diagnostics=true --prefix .work/main-gap/recheck-build -j2
python tests/scripts/diagnose-task-main.py --sigma .work/main-gap/recheck-build/bin/sigma.exe --out .work/main-gap/recheck-direct --seconds 600 --only I1 G1-open --output direct
python tests/scripts/diagnose-task-main.py --sigma .work/main-gap/recheck-build/bin/sigma.exe --out .work/main-gap/recheck-buffered --seconds 600 --only I1 G1-open --output buffered
python tests/scripts/test-acceptance-output.py --sigma .work/main-gap/recheck-build/bin/sigma.exe
```

### Final verification (Windows)

All 11 commands in `.work/main-gap/checks-final/results.json` exited 0.

- `zig build test`
- `zig build test -Ddebug=false`
- `zig build runtime-test`
- `zig build -Dtask-acceptance=true`
- `python tests/scripts/verify-task-examples.py` (17 groups)
- `python tests/scripts/test-acceptance-hold.py`
- `python tests/scripts/test-acceptance-macos.py` (14 tests)
- `python tests/scripts/test-acceptance-output.py --sigma zig-out/bin/sigma.exe`
- `python scripts/check-docs.py`（findings: 0）
- `zig fmt --check` on 5 changed Zig files (build.zig, main, host_task_api, task_acceptance and task_main_diagnostics)
- `python tests/scripts/run-acceptance.py --mode smoke --only workloads`

Final smoke was `20261125T063740Z-e41a6347`. Verified the parent memory storage path, child exit 0 and 0 OS sampling errors on all 6 workloads. Excluded these from formal speed samples. Saved the failed documentation check before updating implementation hashes in `.work/main-gap/checks/` and final success separately in `checks-final/`. Verified unchanged semantics of Japanese TASK-STATE/TASK-RELEASE/TASK-WAIT-MANY/MS/EKEY?/KEY? descriptions and updated source implementation hashes for translation. Generated reference text was unchanged. Fixed plan SHA-256 still matched `e96ba422…a7e8` and `git diff --check` passed. Neither full measurements nor prohibited Git/tque operations were performed.

## Full Windows interactive measurements after deferring output (2026-11-25)

Main `eb45fed`, plan v5 (`e96ba422…a7e8`). Claude ran on Windows at 15:46–17:47 JST. Each workload ran for 10 minutes × 2 independent trials. Runs `20261125T064638Z-e22f81c2` and `20261125T074647Z-593d4db2`.

| Workload | Maximum submission → publication (target) | Maximum publication → collection (100ms target) |
|---|---|---|
| G1-open | 38.6ms（100ms） | 16.2ms |
| G1-wall | 22.2ms（100ms） | 14.4ms |
| G1-snake | 42.4ms（100ms） | 16.8ms |
| G2 | 144.6ms（500ms） | 15.9ms |
| T1 | 8.4ms（200ms） | 11.7ms |
| I1 | 34.9ms（250ms） | 60.6ms |

The 2 runs had 0 overruns across all workloads and metrics. Maximum management time per 1 turn was 0.517ms. Only I1 queue_waiting=4 exceeded 80% by workload design. Earlier publication → collection outliers specific to Windows (I1 maximum 176.5ms) came from synchronous instrumentation log writes. They did not recur after the parent switched to reading output into memory. Preserve earlier run records.

## Full measurements of remaining items with latest sources (2026-11-25)

Main `3a80b26`, plan v5 (`e96ba422…a7e8`), macOS plan v3 (`44622846…83b8`), confirmation reference `lemon-approved-2026-11-25-final-rest`. Claude ran concurrently on 3 OSs at 17:48–18:01 JST. Control A was `35523f6` (Windows `D:/tmp/forthz-1382/.work/control-A`, Linux `.work/control-A`, Mac `.work/1383/control-a-build`).

| Item (target) | Windows | Linux | Mac |
|---|---|---|---|
| Run (Snapshot, memory and input reflection) | `20261125T084814Z-8d7094e2` | `20261125T084806Z-4269e6d6` | `20261125T084809Z-72cea647` |
| Max Snapshot capture (50ms) | 12.8ms | 15.7ms | 31.0ms |
| Max Snapshot size (4MiB) | 3,620,330 B (over 80%) | 3,620,338 B (over 80%) | 3,620,338 B (over 80%) |
| Additional memory (128MiB) | Max committed difference 77.1MB | Max committed difference 77.0MB | Max phys_footprint difference 68.9MB |
| Max input → state update (16.67ms) | 0.617ms | 1.349ms | 0.565ms |
| Startup median and p95 increases (10ms and 20ms) | +0.024ms and −0.068ms | −0.022ms and −0.022ms | See below |
| Total executable increase (256KiB and 10%) | +155,136 B and +6.72% | +160,080 B and +6.73% | +131,456 B and +6.44% |
| Code (.text or __text) increase (128KiB and 10%) | +107,536 B and +7.54% | +107,424 B and +8.40% | +88,636 B and +8.84% |

- D07 section 7 targets startup median increase at most 10ms and p95 increase at most 20ms. Mac startup measurements comprised 3 runs of 100 trials. `20261125T085914Z-93419dc0` had median +0.033ms (+1.61%) and p95 +0.052ms (+2.23%), `20261125T090056Z-b099dab4` −0.007ms and −0.063ms, and `20261125T090057Z-24bac77a` +0.008ms and −0.004ms. All 3 were within target. The 1st run's percentage increases exceeded single-VM runtime targets (+1% and +2%), prompting 1,000 new trials below. Preserve all 3 records.
- Memory `missing 3` reflects absent task rows in the Snapshot workload as before. queue_waiting=4 follows I1 workload design.
- The additional 1,000 Windows queued cancellation trials (`20261125T090001Z-7edefb21`) gave maximum request → publication 0.0063ms, request → stop 0.649ms and request → collection 17.2ms. There were 0 overruns. The original 1 case of 54ms did not recur.
- D07 section 7 targets executable growth within both 256KiB and 10% and .text growth within both 128KiB and 10%. All 3 OSs met these. Values above 80% were relative .text increases on Linux (84%) and Mac (88%) and absolute .text increases on Windows (82%) and Linux (82%). Section 7 requires Lemon to assess generated differences individually even within target.
- This runner omitted D07 section 7 single-VM execution times (per workload median increase at most 1% and p95 increase at most 2%, comparing A/A′/B). Keep this pending.

**Mac startup rerun (user decision B, 2026-11-25)** — Since the 1st percentage increases exceeded +1% and +2%, increase startup trials from 100 to 1,000, rerun exactly 1 time and use that result for assessment. This avoids choosing a favorable aggregation method after seeing results. Retain the previous 3 runs.

**Mac startup measurement with 1,000 trials (2026-11-25)** — Run `20261125T090233Z-49332dc5` (Mac worktree `3a80b26`, macOS plan v3). A and B each used 1,000 trials. Median A 1.952ms, B 1.964ms (+0.012ms, +0.62%). p95 A 2.096ms, B 2.102ms (+0.006ms, +0.27%). Met D07 startup targets (10ms and 20ms) and remained within +1% and +2%. Under Decision B, Mac startup passes on this result.

## Breakdown of code size increase (2026-11-25, user decision B)

D07 section 7 requires an individual decision alongside generated differences even when size meets targets. On Linux (main `ac01151`), built control A (`35523f6`) and new B with `-Doptimize=ReleaseFast -Ddebug=false -Dstrip=false` (B also used `-Dtask-trace=false -Dtask-acceptance=false`), then compared function sizes (t/T) using `nm -S`. Removed build-dependent generic function number suffixes (`__func_N` and `__anon_N`) before summing. Function totals changed from A 1,274,526 B → B 1,381,044 B (+106,518 B), close to the measured .text increase (+107,424 B).

| Category | Increase | Main contributors |
|---|---|---|
| Task services and core (new) | +77,588 B | host_task_api +29,883, task_job_queue +13,704, task_schedule_host +9,935, host_task_wait +5,546, task_reap +5,033 and others |
| Forth VM | +15,713 B | 2nd runOperationsLoop instance for workers +11,112, executeWordMode +4,464, executeBuiltin +2,077, executeWord −2,524 |
| Snapshot image | +8,648 B | image_restore +4,741, image_encoder +2,504, image_restore_plan +1,403. Moved from core.dictionary_image −8,233 for a net difference near 0 |
| Zig standard library | +2,352 B | Thread +2,116 and others |
| Other | +2,217 B | error_reporting +5,169 and main.reportDiagnostic −5,029 (relocation), main.run +1,894, words_help +1,185 and others |

Most Forth VM growth comes from the approved method of generating 2 loop variants at compile time to keep cancellation checks only in the worker execution loop. The normal execution loop lacks these checks. Raw comparison data is in `.work/sizediff/report2.txt` on the Linux machine.

**Code size increase approval (user decision A, 2026-11-25)** — Based on this breakdown, Lemon approved executable and code increases on all 3 OSs.

## Additional measurements under the 80% rule (2026-11-25, user decision B)

Snapshot size and I1 queue_waiting are determined by workload construction and repeat identically. To avoid interpreting the fixed rule away after seeing results, increased trial counts as specified (Lemon's decision B). Main `f5dcd15`, plan v5, macOS plan v3, confirmation reference `lemon-approved-2026-11-25-extension-80pct`, 18:26–18:29 JST.

| Item (limit) | Windows | Linux | Mac |
|---|---|---|---|
| Run (Snapshot 1,000 processes × 3 generations) | `20261125T092612Z-992f9968` | `20261125T092605Z-7b4c10ee` | `20261125T092608Z-3fa3a22b` |
| Max Snapshot size (4MiB) | 3,620,330 B | 3,620,338 B | 3,620,338 B |
| Max Snapshot capture (50ms) | 13.2ms | 16.5ms | 32.2ms |
| Run (memory 7 workloads × 10 trials) | `20261125T092700Z-552b637a` | `20261125T092712Z-c36d1684` | `20261125T092650Z-40ebbe5b` |
| Max additional memory (128MiB) | committed difference 77.1MB | committed difference 77.0MB | phys_footprint difference 68.9MB |
| Max queue_waiting (4) | 4 | 4 | 4 |

All 3 OSs had 0 overruns. Snapshot size repeats because the workload places approximately 3,000,000 bytes of data in the Snapshot. I1 intentionally maintains 4 waiting entries, yielding queue_waiting=4 without defects such as rejection at capacity. Interactive I1 ran independently 2 times on each OS under the rule (previous sections). Memory `missing 10` again reflects absent task rows in the Snapshot workload.

## 2026-11-25 Overall acceptance assessment

The [Japanese acceptance summary](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.ja.md) and [Acceptance summary (English)](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.md) record AC and OS assessments from the latest runs, replacement of earlier runs, user decisions and methods and owners for outstanding checks. Preparation-stage “pending” statements and earlier runs in this report are historical. Consult the summaries for the current overall assessment.
