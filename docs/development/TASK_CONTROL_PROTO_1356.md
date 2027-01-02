# Task 1356 — task control 01-C5 timing measurements

English · [日本語](TASK_CONTROL_PROTO_1356.ja.md) · [Index](README.md)

Created on 2026-11-23. See order.csv in the raw data for measurement dates and end times. This document provides measurements for 1357. It leaves the approach, conditions of use, passing thresholds, and any guaranteed upper bound on cancellation time undecided.

## 1. Scope and conditions

The user authorized measurements with other applications stopped. All builds and runs proceeded sequentially. We launched no concurrent builds, WSL builds, or concurrent benchmarks. OS background activity may still have occurred.

- W1 was in `D:/tmp/forthz-1352`. We measured the uncommitted W1 prototype present at the start. Since HEAD alone cannot identify the source, we saved content hashes for all files in src and include and for build.zig, LICENSE, VERSION, and THIRD_PARTY_NOTICES.md at the root.
- The baseline was `D:/tmp/forthz-base` at HEAD `35523f676836134c4fbaed19e3d01d2a23ec2a92`. Its source remained unchanged. The measurement executable importing the baseline also went under bench-1356 in the W1 tree.
- References include section 14 of the detailed plan, PROTO_1352, PROTO_1353 in the 1353 tree, and PROTO_1354 in the 1354 tree. The constraints on state excluded from snapshots and on the allowed word set still apply.
- The system ran Windows 11 Pro x86_64, 10.0.26300/build 26300, on an AMD Ryzen 7 7700 with 8 physical cores and 16 logical cores. The power plan was Balanced. The captured CPU, OS, and power information is at the top of bench-1356.
- Zig 0.17.1, ReleaseFast (`.fast` in Zig 0.17.1), debug=false, strip=true, native target. The float/files/help/tools/image/graphics/x11/audio/extension word sets were all enabled. Settings were memory_mib=32, locals_kib=64, stack_cells=4096, max_words=65535, and names_kib=1024.
- The measurement host reserved 16 MiB of main thread stack and used `std.heap.page_allocator`. Affinity, priority, and power settings remained unchanged. The measurements did not capture actual CPU frequency, temperature, or boost state.
- A dedicated host imported the same VM sources as the standard sigma.exe built from main.zig. For D, base and W1 used the same host, build settings, and Forth input. Only the imported VM source tree differed. Timings exclude CLI startup, terminal handling, and file reading.

## 2. Method and reproduction

The new files are build.zig (`bench-1356/build.zig`), main.zig (`bench-1356/main.zig`), and run.ps1 (`bench-1356/run.ps1`). The existing VM sources, build.zig, and test root retain their behavior. CORE-MATH/FMA links with the same C sources and flags as the existing build.zig. The existing license and third-party notices remain in place.

```powershell
Set-Location D:/tmp/forthz-1352
# Caches and output stay in this worktree. run.ps1 uses synchronous calls and -j1.
./bench-1356/run.ps1
python bench-1356/analyze.py
```

The following examples build individual cases. The dedicated build.zig fixes optimization, debug, and word set settings at the values above.

```powershell
$env:ZIG_GLOBAL_CACHE_DIR = "$PWD/.zig-global-cache"
zig build --build-file bench-1356/build.zig '-Dsource=D:/tmp/forthz-1352/src' '-Dsuite=a_true' --prefix "$PWD/bench-1356/bin/a_true" -j1
zig build --build-file bench-1356/build.zig '-Dsource=D:/tmp/forthz-base/src' '-Dsuite=d' --prefix "$PWD/bench-1356/bin/base" -j1
& ./bench-1356/bin/a_true/bin/bench.exe 2> ./bench-1356/raw/a_true-0.csv
```

We timed operations with QueryPerformanceCounter, retrieved QueryPerformanceFrequency at process startup, and converted ticks to ns using integer arithmetic. QPC ran at 10 MHz, or 100 ns per tick. All 2,015 ns values in the 44 official files under raw/ are multiples of 100, including 0 in auxiliary rows. Even sub-µs values are quantized in 100 ns ticks. For example, the median state_alloc time of 600 ns for true in A is 6 ticks. Averaging the middle 2 values can yield medians in 50 ns increments without improving clock resolution. Decimal places in the tables do not guarantee precision. We neither measured empty timing interval overhead separately nor subtracted clock call overhead at the boundaries. CSV output and result checks ran outside the timed intervals.

Each condition in A–C has 105 iterations. We report iteration=0 separately as the first run, use 1–4 for additional warmup, and aggregate the 100 runs from 5–104. The first run means the first such operation in that process. It does not imply a freshly booted OS or empty CPU and page caches. B first creates an image, so even encode iteration=0 follows an earlier call to that API. In C, NATIVE runs after PURE. These conditions do not provide fully cold comparisons.

D has 20 pairs. Even pairs run base→W1 and odd pairs run W1→base, giving 40 processes in alternating order by pair. Within each process, CALC, XT, DEFERRED, and INTERPRET run in that order, with 3 warmups followed by 1 timed run each. We also saved within-pair ratios. Each workload and executable contributes 20 measurements. The order.csv file records process order including A→B→C→D, start and end times, and exit codes. The internal order is traceable through main.zig and the CSV row order.

The median is the average of the middle 2 values, p95 is the value at rank `ceil(0.95*n)` in ascending order, and the maximum is the largest observed value in that sample. An observed maximum gives no guaranteed upper bound. analyze.py (`bench-1356/analyze.py`) also checks that all 44 processes succeeded in order without overlap and that aggregate counts match.

### A. VM creation

Run Storage.allocate with default Sizes, allocate storage for State separately, and call State.init. For already_zero=true, page_allocator obtains fresh zeroed pages from the OS. With false, the measurements include Storage.allocate zeroing memory, data, return, and float storage itself. Both cases free Storage and allocate it anew on every iteration, even after warmup.

Time allocate, State allocation, and init separately. “allocate+init” sums the individual intervals and excludes State allocation. “total” is a continuous interval including State allocation. A word lookup after init verifies initialization. Record logical State/Storage allocation sizes and process WorkingSet/PrivateUsage after the first init. The latter cover the entire process. They cannot identify VM-only resident memory or virtual reservations. Logical sizes exclude OS page rounding, allocator overhead, thread stacks, and related costs.

### B. Snapshot

Input consists of 100 arithmetic definitions, 100 variables, an ENTRY word, and a 64 KiB PAYLOAD. The input is recorded in inputs.md (`bench-1356/inputs.md`) and main.zig. Set each variable to its number and fill PAYLOAD with 0x5a. After restoration verify that ENTRY yields 146.

The encodeImage measurement covers only encoding into a preallocated output buffer, excluding encodedSize and buffer allocation. Each iteration allocates fresh Storage for the target, initializes it, and calls restoreFreshImage. Timings exclude Storage allocation and init. In the same iteration overwrite PAYLOAD on that target, add an EXTRA word, call restoreImage, verify that EXTRA disappeared, and release the target. No VM is reused across iterations. Most of the target's approximately 64 MiB memory is unused. The full clear in restoreImage (memset excluding the block buffer area) therefore incurs first page faults on untouched pages. Restoration measurements include internal preflight, copying, relocation, and restoration of specialization/inlining. They exclude permission checks from 1353/1360, task submission, and transfer. The input does not cover arbitrary heaps, resources, or every relocation type.

### C. Cancellation

The calling thread runs a dedicated VM through runAsWorker. A separate requester thread waits for the start callback's atomic arrival marker, calls Sleep(2), reads QPC, and calls Cancellation.request once. The interval runs from that QPC reading to the reading immediately after runAsWorker returns TaskCancelled. It excludes the preceding Sleep, thread startup and join, and VM allocation and release. Starting the clock immediately before request includes its atomic store and the boundary overhead just before it.

PURE uses `BEGIN AGAIN`. NATIVE loops over FILL on a dedicated, preallocated 1 MiB region. The initial `1 .` only signals startup and completes before timing begins. The audit table permits FILL conditionally. Here it runs on trusted input restricted to a dedicated data area. The test does not establish general memory protection.

The current `State.worker_poll_interval` is 1024. Check the atomic flag at worker loop entry and every 1024 Ops. No check was added inside individual FILL calls. Request timing was independent of the start or end of each FILL. We did not time the check itself, the internal stop point, or reclamation separately. Verify the return value and context restoration, join the requester thread, then destroy the token. The requester thread has a 30-second hang detector. This is neither a passing threshold nor a production deadline. The monitoring thread also uses CPU during measurement.

### D. Normal entry cost

CALC performs integer calculations in a BEGIN/WHILE loop for 5 million iterations. XT runs the xt of the constant word ONE through compiled EXECUTE 2 million times. Built-in xts take a shortcut from wordInLoop to builtinInLoop, so a non-built-in constant exercises executeWord. Before execution, check that XT retains .execute and ONE is .constant. DEFERRED calls a DEFER word bound to the built-in 1+ 2 million times. Verify that INC is .deferred. INTERPRET interprets `SHORT 40 2 + DROP` 100,000 times. The entries below occur within the timed intervals, based on main.zig, handleWord, executeWord, executeColon, and wordInLoop in forth.zig, and Op dispatch.

| Workload | Entries into executeWord | Entries into executeOperations |
|---|---|---|
| CALC | Once from the host into CALC | Once for the CALC colon definition. The integer computation and loop inside it do not reenter. |
| XT | Once from the host into XT and 2 million times from EXECUTE into the constant ONE | Once for the outer XT. Executing ONE bypasses this entry. |
| DEFERRED | Once from the host into DEFERRED, 2 million times into INC, and 2 million times into its target, the built-in 1+ | Once for the outer DEFERRED. INC and 1+ bypass this entry. |
| INTERPRET | SHORT, +, and DROP on each line. The interpreter handles 40 and 2 as numbers. | Only SHORT on each line (100,000 times). The interpreted arithmetic `40 2 + DROP` bypasses this entry. |

These cases compare the normal path with worker_cancellation=null. They do not measure the worker path. Each run validates the numeric result and final stack. Any difference reflects the W1 prototype as a whole. It establishes neither the unit cost of 1 added branch nor identical instruction sequences. The measurements do not isolate State layout, code placement, or optimization decisions.

## 3. Results

The official measurements ran on 2026-11-23 from 22:58:04.992 to 22:58:37.164 JST. All 44 processes exited with code 0 and passed the ordering and non-overlap checks. Timing tables below use µs. First-run values are single observations (n=1) and cannot describe a distribution.

### A. Creation time

| already_zero | Interval | First run | Warm median | p95 | Observed maximum |
|---|---|---:|---:|---:|---:|
| true | allocate | 7.800 | 4.100 | 5.500 | 9.000 |
| true | state_alloc | 0.800 | 0.600 | 0.800 | 1.000 |
| true | init | 250.400 | 89.900 | 115.600 | 131.500 |
| true | allocate_plus_init | 258.200 | 94.000 | 121.300 | 140.500 |
| true | total | 259.000 | 94.600 | 122.000 | 141.500 |
| false | allocate | 7,596.400 | 7,989.450 | 8,723.700 | 15,674.400 |
| false | state_alloc | 3.200 | 2.500 | 4.900 | 22.100 |
| false | init | 179.800 | 90.850 | 163.600 | 261.000 |
| false | allocate_plus_init | 7,776.200 | 8,089.550 | 8,813.300 | 15,838.600 |
| false | total | 7,779.400 | 8,091.400 | 8,816.200 | 15,843.900 |

State itself occupies 6,777,936 bytes and the Storage descriptor occupies 152 bytes. Storage allocates the following areas separately.

| Region | Bytes |
|---|---:|
| State | 6,777,936 |
| memory | 67,174,400 |
| data_stack | 32,768 |
| return_stack | 32,768 |
| float_stack | 32,768 |
| loop_stack | 131,072 |
| frames | 65,536 |
| catches | 1,540,096 |
| Total allocated separately by Storage | 69,009,408 |
| Logical total of State and separate Storage allocations | 75,787,344 |

This logical total counts the slice and size information in State only once where it overlaps with the Storage descriptor. A separate untimed profile with the OS VirtualQuery API confirmed distinct allocation_base values for all 8 allocations. For both true and false the regions totaled 75,788,288 reserved bytes and 75,788,288 committed bytes. This includes page rounding and covers only the 8 VM allocations. It excludes gaps between virtual address allocations, the executable, thread stacks, images, and other resources.

The table below gives memory figures for the entire process before and after the first init. WorkingSet measures resident pages. PrivateUsage indicates private process commitment. They are distinct quantities.

| already_zero | WorkingSet before→after (bytes) | PrivateUsage before→after (bytes) |
|---|---:|---:|
| true | 3,964,928 → 4,403,200 | 622,592 → 76,558,336 |
| false | 3,964,928 → 71,671,808 | 630,784 → 76,570,624 |

The supplementary reservation and commitment data came from VirtualQuery via memory.zig (`bench-1356/memory.zig`) after the official timing run. To reproduce, run `./bench-1356/memory-run.ps1`. With true, fewer untouched pages are resident but reservation and commitment remain the same. already_zero=true defers the page fault cost until first use of each page. For true, WorkingSet grew by only 438,272 bytes (about 0.4 MB) across allocation and the first init. Do not base a worker memory budget solely on WorkingSet immediately after initialization.

### B. Snapshot

Image length was 176,831 bytes in every iteration. The figures in A exclude the output buffer and memory owned separately by the snapshot.

| Operation | First run | Warm median | p95 | Observed maximum |
|---|---:|---:|---:|---:|
| encode | 548.700 | 559.400 | 681.300 | 913.900 |
| restoreFresh | 333.200 | 317.700 | 403.200 | 473.500 |
| restore | 8,220.300 | 8,295.950 | 9,052.600 | 15,841.600 |

### C. Cancellation request to return from runAsWorker

| Workload | First run | Warm median | p95 | Observed maximum |
|---|---:|---:|---:|---:|
| PURE | 28.800 | 4.650 | 54.900 | 91.600 |
| NATIVE | 1,420.300 | 919.500 | 1,722.100 | 2,031.400 |

### D. Normal path execution time

| Workload | Executable | Median | p95 | Observed maximum |
|---|---|---:|---:|---:|
| CALC | base | 72,175.800 | 74,211.600 | 74,551.000 |
| CALC | W1 | 70,093.150 | 71,926.200 | 72,522.200 |
| XT | base | 30,932.200 | 31,795.200 | 31,883.600 |
| XT | W1 | 31,796.200 | 33,305.500 | 33,473.400 |
| DEFERRED | base | 36,735.400 | 37,865.100 | 40,534.000 |
| DEFERRED | W1 | 37,920.600 | 39,949.700 | 41,332.100 |
| INTERPRET | base | 22,518.400 | 23,243.800 | 23,642.200 |
| INTERPRET | W1 | 22,241.750 | 23,207.400 | 23,569.300 |

| Workload | W1/base change comparing medians | Median within-pair ratio | W1>base | Two-sided sign test p | 95% interval for the population median ratio |
|---|---:|---:|---:|---:|---:|
| CALC | -2.89% | 0.97017 | 3/20 | 0.002577 | 0.962398–0.984859 |
| XT | +2.79% | 1.02505 | 16/20 | 0.011818 | 1.010363–1.044294 |
| DEFERRED | +3.23% | 1.03261 | 19/20 | 0.0000401 | 1.019028–1.043417 |
| INTERPRET | -1.23% | 0.98957 | 5/20 | 0.041389 | 0.972823–0.997821 |

We paired iteration=3 from raw/base-{0..19}.csv with the same iteration from raw/d-{0..19}.csv by pair number. No pairs tied. The exact two-sided sign test assumes a null probability of 1/2 for W1>base and doubles the smaller binomial tail probability. The p-values are per workload without correction for multiple comparisons. The interval uses the 6th and 15th order statistics of the sorted ratios. It is distribution-free for the population median under independent pairs and a continuous distribution. The discrete sample count gives actual coverage of about 95.86%. None of the 4 intervals includes 1. Whether the observed minimum-to-maximum range crosses 1 is not the criterion for statistical significance.

A negative change means W1 took less time. The XT check confirms that a compiled EXECUTE Op targets ONE of kind constant. This distinguishes it from a built-in xt path that bypasses executeWord. DEFERRED checks INC's deferred kind. In INTERPRET, SHORT enters executeOperations from executeWord via executeColon, while the interpreted arithmetic words + and DROP execute built-ins through executeWord. We checked returned stack values and depth on each run.

For the impact on existing behavior in section 14 of the detailed plan, the following dedicated host executable sizes come from the saved artifact-sha256.csv. The current bin/ files were not rehashed.

| Item | base | W1 | Difference (W1−base) |
|---|---:|---:|---:|
| Executable size (bytes) | 2,369,024 | 2,381,312 | +12,288 |
| Startup time | Not measured | Not measured | Not measured |

The sizes compare bin/base/bin/bench.exe with bin/d/bin/bench.exe. Product CLI and installer sizes are outside this comparison.

### Saved data and identification

- raw/ (`bench-1356/raw/`) contains all observations for each process, including ns, iteration, and auxiliary byte counts. Only the 44 official files contribute to aggregates.
- summary.csv (`bench-1356/summary.csv`) gives n, median, p95, maximum, and minimum for first and warm runs.
- paired.csv (`bench-1356/paired.csv`) gives base and W1 times, ratios, differences, and order for 20 pairs × 4 workloads in D.
- order.csv (`bench-1356/order.csv`) records official process order, JST timestamps, and exit codes.
- memory-regions.csv (`bench-1356/memory-regions.csv`) gives supplementary OS reservation and commitment data.
- w1-source-sha256.csv and base-source-sha256.csv list source SHA-256 values by path. The post-measurement comparison is in source-verification.txt.
- artifact-sha256.csv lists SHA-256 values for executables, measurement sources, and scripts. zig-sha256.json contains the compiler hash.

The following SHA-256 values identify the saved source list CSV files themselves.

| Tree | List entries | List SHA-256 |
|---|---:|---|
| w1 | 402 | `b4b327d47e4c0bcf60fcd1a8505ccc384f7ea7deefe5ff7b3d1a58814e323705` |
| base | 401 | `908b66426c553f03a6fb9fd870f64c62c188741f06930ddddc065ca6c57de048` |

| Executable | Bytes | SHA-256 |
|---|---:|---|
| bin/a_false/bin/bench.exe | 1,252,352 | `c892656b5515a58ad3b9fd80342023c5f8069b386287dba332778fdd9339b2a6` |
| bin/a_true/bin/bench.exe | 1,252,352 | `742ecba35ac6e5db2018acf8661c40b0417f3fdcd10ed9f59c7c1aa6ae37434f` |
| bin/b/bin/bench.exe | 2,440,192 | `9b7f0d58bb9b189204e8c9c1e1aca4c5ee59cc2b65de139543777343e3b80e11` |
| bin/base/bin/bench.exe | 2,369,024 | `c7711adf68ebf3501679a13d5dea1b35900dc1fc9ea348ec2e9c454a13fd167e` |
| bin/c/bin/bench.exe | 2,381,312 | `42246936d399f46c567be3278062198d534554599af558c0a08f1b88ebc9db1c` |
| bin/d/bin/bench.exe | 2,381,312 | `a5e8d25e4ff7d087c3c72b88454a9f528ab5b69bb83143945c86dcfe1698c014` |
| bin/memory/bin/bench.exe | 1,250,304 | `f94314471ce1b3421436201507daf81aac2d376af1f73aa385fdd33f0310b363` |

## 4. Saved artifacts and verification

The raw data consist of 44 CSV files under bench-1356/raw (`bench-1356/raw/`). The ns column holds elapsed time and aux holds byte counts or check intervals. All rows, including warmups, are retained. See summary.csv (`bench-1356/summary.csv`) for aggregates, paired.csv (`bench-1356/paired.csv`) for paired comparisons in D, and order.csv (`bench-1356/order.csv`) for run order. artifact-sha256.csv (`bench-1356/artifact-sha256.csv`) contains SHA-256 values for executables and measurement sources. The w1-source-sha256.csv and base-source-sha256.csv files give SHA-256 values for individual VM source files. These conservative inventories include every file under src and include, extending beyond the files actually linked.

During preparation, builds failed over PowerShell handling of -D arguments, Writer.context, importing the embedded license, linking CORE-MATH, and Zig 0.17.1's type information API. Fixes were limited to the measurement code and dedicated build. We interrupted preliminary run D to replace a built-in xt with a non-built-in constant xt and add SHORT to the interpreted line. Data from the interrupted run remain under excluded-preflight and are excluded from the official totals.

The official run.ps1, analyze.py, verify_sources.py, and verify_data.py runs exited with code 0. Source verification matched all 402 files for W1 and all 401 for base. The baseline git status --short produced no output and HEAD remained as given above. Both zig fmt --check on the 4 new Zig files and git diff --check exited with code 0. The latter warned of CRLF conversion in existing tracked changes but reported no whitespace errors. Separate checks covered trailing whitespace, leftover placeholders, and data consistency in new files.

The only new artifacts were files under bench-1356 and this report. Existing tracked changes and prototype files remained untouched. This task involved no Git commits, branches, tags, or pushes and no tque reads or updates.

## 5. Interpretation, open questions, and evidence for 1357

PURE cancellation had a median of 4.650 µs, p95 of 54.900 µs, and an observed maximum of 91.600 µs, with substantial upper-tail variation. NATIVE gave a median of 919.500 µs, p95 of 1,722.100 µs, and an observed maximum of 2,031.400 µs. The 1024 Op interval imposes no time bound. Larger FILL inputs need not return within the same time. **Hypothesis.** Possible sources of variation include scheduling of requester and VM threads, interrupts, where the request fell in the polling cycle, and the amount of native work. We collected no ETW or similar scheduler logs, so the cause remains undetermined.

For VM creation, median allocate+init times with and without skipping explicit zeroing were 94.000 µs and 8,089.550 µs, respectively, with the same total OS reservation and commitment. already_zero=true defers the first page fault on untouched pages until first use. WorkingSet immediately after initialization alone is insufficient for a worker memory budget. For snapshots, distinguish fresh restoration at 317.700 µs from ordinary restore at 8,295.950 µs. Each ordinary restore used a target freshly created for the iteration and subjected only to image restoration and a few changes. Its cost includes first page faults across most of memory. **Hypothesis.** Full memory clearing and first writes to pages may account for much of the cost common to ordinary restore and allocation with false. We did not separately measure time per internal operation or page fault counts, so no fraction can be attributed to them. **Hypothesis.** A VM continually reused in place may have a different restore cost depending on page access and residency. For 1357, consider comparing restoration into prewarmed target memory with restoration into a new target.

Both allocation with false and ordinary restore had observed maxima about 1.9 times their medians. **Hypothesis.** Possible causes include page faults, OS memory management, interrupts, and frequency changes. No trace establishes a cause. The sample provides no guaranteed upper bound.

In D, changes between medians were CALC -2.89%, XT +2.79%, DEFERRED +3.23%, and INTERPRET -1.23%. For this fixed pair of executables the direction was consistent within each workload. Each workload's two-sided sign test showed a difference unlikely to be due to random variation alone at the 5% level. However, CALC also moved by a comparable amount, about −2.9%, despite passing through each entry only once per invocation. We cannot attribute the differences to entry checks or separate them from code and State layout changes. These results warrant neither a zero-cost claim nor a regression verdict. **Hypothesis.** Changes in layout and optimization, scheduling, boost behavior, and related factors could also contribute. Alongside the instruction sequence comparison in 1355 and real workloads, consider control experiments in 1357 to estimate a lower bound on layout effects. Candidates include an A/A' comparison with W1 compiled without the entry check and comparisons across several executables with different link orders and padding. These experiments were outside the current run.

The measurements covered serial operations on a single VM and a helper thread requesting 1 cancellation. They did not cover TaskManager, submission queues, input/result copying, notification/reclamation, concurrent worker count, or main input/rendering response. They also did not establish isolation of complete State reuse, shared state, or host resources raised in 1353/1354. At this stage the measurements excluded Linux/WSL/macOS, other CPUs and power conditions, long-running workloads, and real application loads. Other operating systems, CPUs, sustained loads, and use cases were measured later. The user chose to omit other power conditions on 2026-12-31 after the acceptance tests passed.

In 1357, define launch frequency, snapshot capture frequency and reuse, acceptable cancellation time, maximum native workload, and worker count and memory limits for each use case before proceeding. Never derive thresholds retroactively from these medians, p95 values, or observed maxima. Use this evidence to compare retaining 1024 Ops with limiting native work or adding internal cancellation checkpoints, and creating a new VM each time with moving to audited reuse. Evaluate D together with the generated code comparison in 1355.
