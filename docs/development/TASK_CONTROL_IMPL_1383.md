# 1383 Task Control 06-G — Preparing macOS hardware acceptance

English · [日本語](TASK_CONTROL_IMPL_1383.ja.md) · [Index](README.md)

> For current fixed values and rerun procedures, see “2026-11-25 Decision B” near the end. Earlier fixed values and results below are retained as history.

2026-11-25, Roku. Target main, HEAD fe2f81206448c8fb62df5c7b86a3bffdc2129b1f at the start of preparation.
Preparation covered code and documentation only. Results of Claude's subsequent Mac hardware prechecks appear below. Full measurements and overall hardware acceptance assessment were pending and completed later. No git commits, branch changes, pushes or tque changes.

## Fixed plan

Fixed SHA-256 for [macOS plan v1](../plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md)

```text
ffb8e936ddda6df8cec2a5b3c789b3664155a365eccb1d9a6e15d715ab44a18b
```

The 1382 plan remains unchanged with the same fixed value
`7b341c1b6f6b12eeab2c6aa5bf31f24cde48c4e8bb555a89856744496dfc6032`。
The reduced counts for 1383 (100 per cancellation phase, 5 native operations × 3 phases, 1 interactive run of 10 minutes and 3 memory runs) are initial proposals. **Before measurement confirm with the user whether to use the same counts for 1383.** Claude records confirmation. For changes revise the plan first and freeze the SHA again.

**Count confirmation (2026-11-25)** — Lemon chose the same reduced counts as 1382 for 1383 (recommended). Since counts are unchanged, keep the plan file and SHA-256 unchanged. For full measurements set `--confirmed` to confirmation reference `lemon-approved-2026-11-25-1383-reduced-counts`.

## Changes and rationale

- The runner selects the macOS plan on Darwin and accepts explicit --plan. Retain byte comparisons before start and at exit and an evidence copy. Use --baseline-build-manifest to copy A build provenance into evidence. Also specified strip=true for the normal build.
- For Mach-O parse __TEXT,__text from 64-bit arm64 LC_SEGMENT_64/section_64. Explicitly reject fat binaries and validate CPU, command, section and file ranges. Retain PE/ELF paths.
- macOS memory calls libproc via ctypes. Store resident memory, phys_footprint and virtual size separately under their own names without relabeling them as Windows committed. Compare the baseline/load difference in phys_footprint against 128 MiB. The plan explicitly marks this choice as a hypothesis. Virtual and resident figures are for reference. Private reservation and commitment limit compliance remains unproven.
- SDK references are Apple's public [resource.h](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/sys/resource.h) for rusage_info_v4, [proc_info.h](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/sys/proc_info.h) for proc_taskinfo and [libproc.h](https://github.com/apple-oss-distributions/xnu/blob/main/libsyscall/wrappers/libproc/libproc.h). Defined ctypes independently from declarations and layouts without copying implementation code. Check actual SDK layout on Mac with the C check below.
- Zig's internal clock uses existing host_clock.now → clock_gettime(CLOCK_MONOTONIC). Added host_clock.resolutionNs to record clock_getres resolution at probe startup (on Windows round up to ns from QPC frequency). Python saves existing perf_counter[_ns] and get_clock_info and checks monotonicity. Never subtract parent and child values.
- The child is one process including threads. The common POSIX path for Python Popen/kill/wait, background pipe readers and sampler stop/join also applies to macOS. Allow ProcessLookupError when native observation deadline kill races with natural exit. Keep real input without a terminal in Mac smoke.
- host_task_api's freshZeroPages optimization is limited to Linux/Windows. macOS retains explicit initialization without extending a zero-page guarantee lacking verification there. This leaves functionality available.

After checking sources, added collection details to English HELP sources, the bilingual TSV and both language editions of examples.
[src/host_task_api.zig:195](../../src/host_task_api.zig#L195) checks handback and related conditions before collecting resources for invalid IDs.
[Line 377](../../src/host_task_api.zig#L377) calls Service.poll for ordinary task words,
and [line 668](../../src/host_task_api.zig#L668) calls it for TASK-WAIT-MANY.
MS, EKEY? and rendering never call this Service.poll. TASK-RELEASE invalidates the external ID after the turn's pre-poll, requiring a task word call on a later turn.
Included an example repeatedly calling `TASK-WAIT-MANY` every turn with a clock target and deadline 0.
Used `scripts/word-reference.py --record-reviewed-sources` to regenerate source records for translations and both WORD_REFERENCE editions.

## Mac hardware prechecks (2026-11-25)

Lemon shared the following Claude hardware results. Keep them separate from Roku's Windows reruns and full measurements.

- Environment — arm64, macOS 27.2.1, Zig 0.17.1, Python 3.15.2 and Xcode MacOSX.sdk.
- The C ABI check, `test-acceptance-macos.py` (14 checks), `zig fmt --check`, `zig build test` (normal and `-Ddebug=false`), `runtime-test`, the `-Dtask-acceptance=true` build, `verify-task-examples.py` (16 groups) and `check-docs.py` (0 findings) all exited 0.
- Smoke (workloads, snapshot, response, reclaim and memory) and native prechecks also exited 0. Plan SHA-256 matched `ffb8e936…a18b` above and text was unset.
- Child clock `CLOCK_MONOTONIC` with `resolution_ns=1000` (1µs). Parent `mach_absolute_time()` at about 41.7ns. Never subtract clock values across parent and child.
- In a real process `darwin_memory`, writing 64MiB increased `phys_footprint` from 11,436,536 to 78,610,984 bytes, confirming retrieval. This alone cannot establish overall memory budget compliance.
- Native testing stopped 5 phases including ROLL after missing all first 3 trials. This matches Windows. Exit 0 cannot establish success for missing phases or cancellation responsiveness.

1µs equals 1/10,000 (0.01%) of 10ms and 1/100,000 (0.001%) of 100ms. **Clock resolution is sufficient to measure the 10ms and 100ms targets.** Resolution guarantees neither accuracy nor response time. Runtime scheduling, observation overhead and missing phases need separate evaluation. These prechecks cannot decide full measurement acceptance.

## Claude's hardware procedure

The instructions below were prepared for Claude. See precheck results above for completed coverage. Pass each zsh -lc as an SSH remote command using Claude's existing host and connection settings. Run automated checks and smoke without TTY, manual checks on a foreground physical terminal. Commands need no writes outside the repository. Put /opt/homebrew/bin first in PATH.

### 1. Automated checks

```sh
zsh -lc '
set -eu
export PATH=/opt/homebrew/bin:$PATH
cd ~/source/zig/ForthSigma
mkdir -p .work/1383
export ZIG_GLOBAL_CACHE_DIR=$PWD/.work/1383/global
export ZIG_LOCAL_CACHE_DIR=$PWD/.work/1383/local
{
  git status --short
  git rev-parse HEAD
  uname -a
  uname -m
  sw_vers
  command -v zig python3
  zig version
  python3 --version
  xcrun --show-sdk-path
  shasum -a 256 "$(command -v zig)" "$(command -v python3)"
} > .work/1383/environment.txt
sdk=$(xcrun --show-sdk-path)
shasum -a 256 "$sdk/usr/include/sys/resource.h" "$sdk/usr/include/sys/proc_info.h" "$sdk/usr/include/libproc.h" > .work/1383/sdk-headers.sha256
xcrun clang -std=c11 -Wall -Wextra -Werror tests/scripts/acceptance-macos-abi.c -o .work/1383/macos-abi
.work/1383/macos-abi > .work/1383/macos-abi.log
python3 tests/scripts/test-acceptance-macos.py > .work/1383/python-tests.log 2>&1
zig fmt --check src/host_clock.zig src/core/task_acceptance.zig src/core/help_text.zig
zig build test > .work/1383/test.log 2>&1
zig build test -Ddebug=false > .work/1383/test-plain.log 2>&1
zig build runtime-test > .work/1383/runtime.log 2>&1
zig build -Dtask-acceptance=true > .work/1383/probe-build.log 2>&1
python3 tests/scripts/verify-task-examples.py > .work/1383/examples.log 2>&1
python3 scripts/check-docs.py > .work/1383/docs.log 2>&1
'
```

On error preserve the log and stop. If Apple Silicon arm64, Zig, Python or other settings differ from the approved values, record the difference and verify configuration. Windows simulations and cross-builds cannot replace hardware ABI checks.

### 2. Prechecks (smoke)

```sh
zsh -lc '
set -eu
export PATH=/opt/homebrew/bin:$PATH
cd ~/source/zig/ForthSigma
expected=ffb8e936ddda6df8cec2a5b3c789b3664155a365eccb1d9a6e15d715ab44a18b
actual=$(shasum -a 256 docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md)
test "${actual%% *}" = "$expected"
git check-attr text -- docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md
python3 tests/scripts/run-acceptance.py --mode smoke --only workloads snapshot response reclaim memory --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md --plan-sha256 "$expected"
python3 tests/scripts/run-acceptance.py --mode smoke --only reclaim --probe-cases native-roll native-fill --repetitions 3 --plan-sha256 "$expected"
'
```

Verify that text is unset (-text). Read results.json and each raw.log/JSON. Check child CLOCK_MONOTONIC/resolution_ns, parent monotonic/resolution, exit on q input, BASELINE-READY/ACCEPTANCE-MEMORY-HOLD sampling and acknowledgments and absence of OS sampling errors. Smoke uses 0/null times with no speed statistics. Never count missing phases as passes. Record manual checks separately under plan section 7 and the bilingual manuals.

### 3. Full measurements (Claude runs after user confirmation)

Claude must first set the environment variable below to a reference identifying Lemon's confirmation. The command stops when unset. The variable's presence alone cannot establish authorization.

```sh
zsh -lc '
set -eu
export PATH=/opt/homebrew/bin:$PATH
cd ~/source/zig/ForthSigma
: "${ACCEPTANCE_1383_CONFIRMATION:?record the user confirmation first}"
python3 tests/scripts/run-acceptance.py --mode measure --only reclaim snapshot memory workloads response --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md --plan-sha256 ffb8e936ddda6df8cec2a5b3c789b3664155a365eccb1d9a6e15d715ab44a18b --confirmed "$ACCEPTANCE_1383_CONFIRMATION"
'
```

For additions above 80%, limit cases/phases per plan section 3 and save to a new run. Use --repetitions 1000 for cancellation/Snapshot and 10 for memory. Run interactive measure independently 2 times for the relevant case only. Select with --probe-cases and use --probe-stages for cancellation phases. Inspect missing/extend_required before deciding acceptance.

### 4. Building control A

Building A on Mac was verified later. Use fresh source/output locations below. Stop if they exist to protect saved evidence. git archive leaves branch/commit unchanged. If the referenced commit is absent locally, record that and have Claude check the source retrieval scope.

```sh
zsh -lc '
set -eu
export PATH=/opt/homebrew/bin:$PATH
cd ~/source/zig/ForthSigma
root=$PWD
mkdir -p .work/1383
mkdir .work/1383/control-a-source
mkdir .work/1383/control-a-build
export ZIG_GLOBAL_CACHE_DIR=$root/.work/1383/a-global
export ZIG_LOCAL_CACHE_DIR=$root/.work/1383/a-local
{
  echo 35523f676836134c4fbaed19e3d01d2a23ec2a92
  zig version
  command -v zig
  uname -m
  xcrun --show-sdk-path
  shasum -a 256 "$(command -v zig)"
  echo "zig build -Doptimize=ReleaseFast -Ddebug=false -Dstrip=true --prefix $root/.work/1383/control-a-build -j2"
} > .work/1383/control-a-provenance.txt
git archive --format=tar --output=.work/1383/control-a.tar 35523f676836134c4fbaed19e3d01d2a23ec2a92
shasum -a 256 .work/1383/control-a.tar >> .work/1383/control-a-provenance.txt
tar -xf .work/1383/control-a.tar -C .work/1383/control-a-source
cd .work/1383/control-a-source
if zig build -Doptimize=ReleaseFast -Ddebug=false -Dstrip=true --prefix "$root/.work/1383/control-a-build" -j2 > "$root/.work/1383/control-a-build.log" 2>&1; then
  shasum -a 256 "$root/.work/1383/control-a-build/bin/sigma" >> "$root/.work/1383/control-a-provenance.txt"
else
  echo "A build failed; startup/size comparison unverified" >> "$root/.work/1383/control-a-provenance.txt"
  exit 1
fi
'
```

If A fails, skip the following comparison and leave startup and size A/B pending. Never substitute patches to A, another SHA or another architecture.

### 5. startup・size

After building A, first verify startup marker and Mach-O parsing in untimed smoke. The runner creates B with normal configuration. Run full measurements only after confirmation.

```sh
zsh -lc '
set -eu
export PATH=/opt/homebrew/bin:$PATH
cd ~/source/zig/ForthSigma
python3 tests/scripts/run-acceptance.py --mode smoke --only startup size --baseline .work/1383/control-a-build/bin/sigma --baseline-build-manifest .work/1383/control-a-provenance.txt --plan-sha256 ffb8e936ddda6df8cec2a5b3c789b3664155a365eccb1d9a6e15d715ab44a18b
'

zsh -lc '
set -eu
export PATH=/opt/homebrew/bin:$PATH
cd ~/source/zig/ForthSigma
: "${ACCEPTANCE_1383_CONFIRMATION:?record the user confirmation first}"
python3 tests/scripts/run-acceptance.py --mode measure --only startup size --baseline .work/1383/control-a-build/bin/sigma --baseline-build-manifest .work/1383/control-a-provenance.txt --plan-sha256 ffb8e936ddda6df8cec2a5b3c789b3664155a365eccb1d9a6e15d715ab44a18b --confirmed "$ACCEPTANCE_1383_CONFIRMATION"
'
```

A/B startup ends at the parent's receipt of the ready marker, including pipe and scheduler costs. Separate full executable size from __TEXT,__text. The runner lacks A/A′/B disassembly and normal single-VM comparison support. Overall AC-29 remains open.

## Initial time allocation

Interactive 7 cases × 600 seconds = 70 minutes. Native observation windows total at most 375 seconds. Estimate — allow about 2–3.5 hours including 20–60 minutes for automated checks, builds and smoke, 10–30 minutes for short measurement groups and A build/comparison and 15–30 minutes for manual checks. This estimate predates Mac measurements. Additional trials, failure investigation and abnormal guards require separate time.

## Windows verification

Used Windows PowerShell, Zig 0.17.1 and Python 3.14 with separate caches under .work/1383/ inside the repository. Every check below exited 0. Keep separate from Mac execution with designated Python 3.15.2.

| Check | Result and log |
|---|---|
| `zig build test` | Passed, `.work/1383/test.log` |
| `zig build test -Ddebug=false` | Passed, `.work/1383/test-plain.log` |
| `zig build runtime-test` | Passed, `.work/1383/runtime.log` |
| `zig build -Dtask-acceptance=true` | Passed, `.work/1383/probe-build.log` |
| `python tests/scripts/verify-task-examples.py` | 16 groups passed, `.work/1383/examples.log` |
| `python scripts/check-docs.py` | findings: 0、`.work/1383/docs.log` |
| `zig fmt --check` on 3 changed Zig files | Passed (host_clock, task_acceptance and help_text) |
| `zig build -Dtarget=aarch64-macos -Dtask-acceptance=true --prefix .work/1383/macos` | Passed, `.work/1383/cross.log`. Also verified that the new parser reads the generated Mach-O |
| `python tests/scripts/test-acceptance-macos.py` | 14 checks passed, `.work/1383/python-tests.log` |
| Untimed Windows runner smoke (Snapshot and memory Snapshot) | Passed, `.work/1383/runner-smoke.log`, run below |

Python checks include synthetic thin arm64 Mach-O, rejection of 4 fat formats, other CPU/section/segment, truncated header/command/section, out-of-range and zero-fill rejection, expected SDK sizeof/offset, decoding raw bytes from simulated libproc responses, API failure/short read and OS-specific plan/budget selection. A real Python child also verified nonterminal pipe hold sampling → newline response → exit and b input → marker → q exit. These checks used no real libproc.

Windows smoke passed the fixed value above to `--mode smoke --only snapshot memory --probe-cases snapshot --sigma zig-out/bin/sigma.exe --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md --plan-sha256`. Evidence is in `.work/acceptance/20261124T200715Z-12003e70/`. Verified the fixed plan copy, monotonic parent clock, child QPC resolution, all hold acknowledgments, absence of OS sampling errors, endpoints 0 and empty speed statistics. This checks macOS plan selection and format only. Windows values remain outside macOS acceptance samples.

Also checked unchanged 1382 plan SHA, unset text attributes for both plans and `git diff --check`. Passing checks cannot cover manual items on each OS or skipped targets.

Cross-building cannot replace physical Mac execution. The shared results above confirm macOS libproc calls and actual SDK ABI prechecks. Terminal/display/audio/power behavior, A build and full measurements remained pending. No full measurements, Git commits, branch changes, pushes or tque changes.

## Windows recheck after Claude review (2026-11-25)

Removed the internal name Service.poll from TASK-RELEASE and TASK-WAIT-MANY HELP. Briefly explained that collection advances only during task word calls and never through MS, EKEY? or rendering. Updated Japanese translations, both WORD_REFERENCE editions and source fingerprints.

In Windows PowerShell `zig build test`, `zig build test -Ddebug=false`, `python scripts/check-docs.py` (0 findings) and `zig fmt --check src/core/help_text.zig src/core/task_acceptance.zig src/host_clock.zig` all exited 0. `git diff --check` also passed. macOS plan SHA-256 matched the fixed value above and text remained unset. No plan changes, full measurements, git commits, branch changes, pushes or tque changes.

## Full Mac hardware measurement results (2026-11-25)

Roku verified Claude's full Mac hardware measurements from 2026-11-25 at 05:26–06:39 JST against saved raw data on Windows. Lemon supplied timing, AC power and `caffeinate -i` details. No new measurements were taken.

Evidence includes `.work/acceptance-macos/20261124T202712Z-124f2aa8/` (full measurements), `20261124T213907Z-52d883a0/` (startup and size) and `control-a-provenance.txt` in the same parent directory. Both runs used macOS plan v1, SHA-256 `ffb8e936…a18b` above and confirmation reference `lemon-approved-2026-11-25-1383-reduced-counts`. The current original plan SHA also matched. Earlier “full measurements and A build pending” statements reflect preparation. Current results follow this section. The fixed plan was unchanged.

Environment was arm64, macOS 27.2.1, Zig 0.17.1 and Python 3.15.2. HEAD was `fe2f81206448c8fb62df5c7b86a3bffdc2129b1f` with uncommitted changes, so HEAD alone cannot identify measured sources. Identify each run by source_manifest, fixture_manifest and executable SHA. The probe executable SHA-256 was `4ec9a048023862f3847a06ade043c04ccab2f90d977f97c11467fe0e911f9fe9`. Settings were ReleaseFast/debug=false/strip=true/task-trace=false/task-acceptance=true. Response, startup and size used a separate task-acceptance=false executable. Parent used mach_absolute_time and child CLOCK_MONOTONIC (1µs resolution). TTY was false on stdin/stdout/stderr, separate from physical terminal checks.

Recalculated all 303 metrics from saved JSONL (n, median averaging the central pair for even counts, nearest-rank p95, maximum, target exceedances and 80% applicability), matching results.json. Read 2,988 JSON/raw.log pairs including each trial and memory baselines. Verified matching probe ACCEPTANCE lines, child exit 0, no timeouts and no OS sampling errors. Response had error=null in parent records and INPUT-APPLIED=113 after q in raw.log. Recounted 100 A and B samples each from 210 startup.jsonl lines including warmup and confirmed agreement. Verification script `.work/report-macos-1383.py`. These checks cannot fill missing samples. Runner acceptance_verdict also remains not-evaluated, so **overall 1383 assessment remains pending**.

### Source differences and cross-OS comparisons

Full Mac measurements include the improved sources in [1382 report section 12](TASK_CONTROL_IMPL_1382.md#12-improvements-after-measurement). Workload ATICK advances TASK-WAIT-MANY management turns. APACE manages after release and while waiting, preserving absolute supply deadlines. Improved T1 counts matching runs with SCAN/SKIP and narrows multibyte candidates using SCAN/COMPARE. Total count, first 1,000 matches, overlap semantics and 64KiB/native limit are unchanged. acceptance-fixtures.py matched the run manifest byte for byte. task-search-worker.fs matched the run SHA after normalizing Windows CRLF to LF.

Windows and Linux 1382 main runs used sources before these improvements. Smaller Mac T1 and publication → collection figures cannot establish an OS-only difference, same-source improvement or resolution of Windows/Linux overruns. Sources, CPU/architecture, OS, clocks, memory definitions and workload management turns differ. Keep previous and improved runs and OS samples separate and retain overruns recorded in 1382.

### Complete metric tables and comparison with D07

Every case/phase/metric is included below. `_ns` metrics display in **ms** (original ns divided by 1,000,000), `snapshot_image_bytes` in bytes and `queue_waiting` in entries. Targets follow sections 3–7 of [D07 usage conditions](../manual/TASK_CONTROL_USAGE_CONDITIONS.md) and the fixed plan. Median 0 or difference 0 means observations within the same 1µs tick without guaranteeing zero cost. n counts valid samples of the metric, separately from request count. Each process supplies multiple management turns.

“Pass (samples)” means only that observed maximum met target. “Pending — additional” denotes required additions above 80%. “Pending — missing” indicates missing cancellation phase samples. **There were 0 target overruns across all valid samples**, which cannot establish passes for missing samples or pending checks. Capacity follows the same 80% rule as timing.

#### Maximum interactive load (1 run of 10 minutes each)

| case | Phase | Metric | n | Median | p95 | Maximum | Target | Overruns | Over 80% | Assessment |
|---|---|---|---|---|---|---|---|---|---|---|
| G1-open | — | management_turn_ns | 396918 | 0 | 0.001 | 0.04 | 1 | 0 | — | Pass (samples) |
| G1-open | — | snapshot_image_bytes | 1 | 2,003,740 | 2,003,740 | 2,003,740 | 4,194,304 | 0 | — | Pass (samples) |
| G1-open | — | snapshot_main_ns | 1 | 7.005 | 7.005 | 7.005 | 50 | 0 | — | Pass (samples) |
| G1-open | — | queue_waiting | 3421 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| G1-open | — | publish_reclaim_ns | 3421 | 1.093 | 1.75 | 44.162 | 100 | 0 | — | Pass (samples) |
| G1-open | — | G1_submit_publish_ns | 3421 | 73.579 | 76.187 | 81.278 | 100 | 0 | Yes | Pending — additional |
| G1-wall | — | management_turn_ns | 396907 | 0 | 0.001 | 0.031 | 1 | 0 | — | Pass (samples) |
| G1-wall | — | snapshot_image_bytes | 1 | 2,004,044 | 2,004,044 | 2,004,044 | 4,194,304 | 0 | — | Pass (samples) |
| G1-wall | — | snapshot_main_ns | 1 | 6.97 | 6.97 | 6.97 | 50 | 0 | — | Pass (samples) |
| G1-wall | — | queue_waiting | 4026 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| G1-wall | — | publish_reclaim_ns | 4026 | 1.205 | 1.736 | 2.058 | 100 | 0 | — | Pass (samples) |
| G1-wall | — | G1_submit_publish_ns | 4026 | 47.067 | 48.748 | 66.008 | 100 | 0 | — | Pass (samples) |
| G1-snake | — | management_turn_ns | 396722 | 0 | 0.001 | 0.033 | 1 | 0 | — | Pass (samples) |
| G1-snake | — | snapshot_image_bytes | 1 | 2,004,556 | 2,004,556 | 2,004,556 | 4,194,304 | 0 | — | Pass (samples) |
| G1-snake | — | snapshot_main_ns | 1 | 6.982 | 6.982 | 6.982 | 50 | 0 | — | Pass (samples) |
| G1-snake | — | queue_waiting | 3863 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| G1-snake | — | publish_reclaim_ns | 3863 | 1.135 | 1.738 | 1.959 | 100 | 0 | — | Pass (samples) |
| G1-snake | — | G1_submit_publish_ns | 3863 | 53.449 | 54.883 | 58.331 | 100 | 0 | — | Pass (samples) |
| G2 | — | management_turn_ns | 445102 | 0 | 0.001 | 0.053 | 1 | 0 | — | Pass (samples) |
| G2 | — | snapshot_image_bytes | 1 | 690,665 | 690,665 | 690,665 | 4,194,304 | 0 | — | Pass (samples) |
| G2 | — | snapshot_main_ns | 1 | 2.42 | 2.42 | 2.42 | 50 | 0 | — | Pass (samples) |
| G2 | — | queue_waiting | 521 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| G2 | — | publish_reclaim_ns | 521 | 1.525 | 2.154 | 2.755 | 100 | 0 | — | Pass (samples) |
| G2 | — | G2_submit_publish_ns | 521 | 152.659 | 155.323 | 158.825 | 500 | 0 | — | Pass (samples) |
| T1 | — | management_turn_ns | 381567 | 0.001 | 0.001 | 0.799 | 1 | 0 | — | Pass (samples) |
| T1 | — | snapshot_image_bytes | 1 | 1,682,558 | 1,682,558 | 1,682,558 | 4,194,304 | 0 | — | Pass (samples) |
| T1 | — | snapshot_main_ns | 1 | 5.828 | 5.828 | 5.828 | 50 | 0 | — | Pass (samples) |
| T1 | — | queue_waiting | 4565 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| T1 | — | publish_reclaim_ns | 4565 | 2.542 | 3.444 | 4.005 | 100 | 0 | — | Pass (samples) |
| T1 | — | T1_submit_publish_ns | 4565 | 29.875 | 31.775 | 33.426 | 200 | 0 | — | Pass (samples) |
| I1 | — | management_turn_ns | 569239 | 0 | 0.007 | 0.064 | 1 | 0 | — | Pass (samples) |
| I1 | — | snapshot_image_bytes | 1 | 690,281 | 690,281 | 690,281 | 4,194,304 | 0 | — | Pass (samples) |
| I1 | — | snapshot_main_ns | 1 | 2.444 | 2.444 | 2.444 | 50 | 0 | — | Pass (samples) |
| I1 | — | queue_waiting | 52706 | 2 | 4 | 4 | 4 | 0 | Yes | Pending — additional |
| I1 | — | publish_reclaim_ns | 52706 | 34.623 | 47.744 | 49.482 | 100 | 0 | — | Pass (samples) |
| I1 | — | I1_submit_publish_ns | 52705 | 22.306 | 35.575 | 40.37 | 250 | 0 | — | Pass (samples) |

#### Input → state (1 run of 10 minutes, pipe injection → parent receives marker)

| case | Phase | Metric | n | Median | p95 | Maximum | Target | Overruns | Over 80% | Assessment |
|---|---|---|---|---|---|---|---|---|---|---|
| response | — | input_state_ns | 5631 | 0.026584 | 0.039291 | 0.464708 | 16.67 | 0 | — | Pass (samples) |

#### Snapshot (100 independent processes × 3 generations)

| case | Phase | Metric | n | Median | p95 | Maximum | Target | Overruns | Over 80% | Assessment |
|---|---|---|---|---|---|---|---|---|---|---|
| snapshot | — | management_turn_ns | 600 | 0 | 0.001 | 0.001 | 1 | 0 | — | Pass (samples) |
| snapshot | — | snapshot_image_bytes | 300 | 3,620,337 | 3,620,338 | 3,620,338 | 4,194,304 | 0 | Yes | Pending — additional |
| snapshot | — | snapshot_main_ns | 300 | 12.625 | 12.893 | 13.111 | 50 | 0 | — | Pass (samples) |

#### Cancellation, creation/execution, native operations and waits

| case | Phase | Metric | n | Median | p95 | Maximum | Target | Overruns | Over 80% | Assessment |
|---|---|---|---|---|---|---|---|---|---|---|
| cancel | vm_start | management_turn_ns | 750 | 0 | 0.003 | 0.011 | 1 | 0 | — | Pass (samples) |
| cancel | vm_start | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | vm_start | snapshot_main_ns | 100 | 2.2065 | 2.786 | 6.869 | 50 | 0 | — | Pass (samples) |
| cancel | vm_start | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | vm_start | publish_reclaim_ns | 100 | 0.02 | 0.031 | 0.09 | 100 | 0 | — | Pass (samples) |
| cancel | snapshot_retained | management_turn_ns | 756 | 0 | 0.003 | 0.007 | 1 | 0 | — | Pass (samples) |
| cancel | snapshot_retained | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | snapshot_retained | snapshot_main_ns | 100 | 2.21 | 2.252 | 2.265 | 50 | 0 | — | Pass (samples) |
| cancel | snapshot_retained | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | snapshot_retained | publish_reclaim_ns | 100 | 0.02 | 0.031 | 0.034 | 100 | 0 | — | Pass (samples) |
| cancel | snapshot_retained | request_stop_ns | 21 | 0.001 | 0.002 | 0.002 | 10 | 0 | — | Pending — missing |
| cancel | snapshot_retained | request_reclaim_ns | 21 | 0.021 | 0.023 | 0.024 | 100 | 0 | — | Pending — missing |
| cancel | state_reserved | management_turn_ns | 780 | 0 | 0.003 | 0.006 | 1 | 0 | — | Pass (samples) |
| cancel | state_reserved | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | state_reserved | snapshot_main_ns | 100 | 2.218 | 2.262 | 2.343 | 50 | 0 | — | Pass (samples) |
| cancel | state_reserved | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | state_reserved | publish_reclaim_ns | 100 | 0.02 | 0.03 | 0.034 | 100 | 0 | — | Pass (samples) |
| cancel | state_allocated | management_turn_ns | 774 | 0 | 0.003 | 0.007 | 1 | 0 | — | Pass (samples) |
| cancel | state_allocated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | state_allocated | snapshot_main_ns | 100 | 2.197 | 2.252 | 2.261 | 50 | 0 | — | Pass (samples) |
| cancel | state_allocated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | state_allocated | publish_reclaim_ns | 100 | 0.02 | 0.031 | 0.032 | 100 | 0 | — | Pass (samples) |
| cancel | state_allocated | request_stop_ns | 15 | 0 | 0.001 | 0.001 | 10 | 0 | — | Pending — missing |
| cancel | state_allocated | request_reclaim_ns | 15 | 0.021 | 0.026 | 0.026 | 100 | 0 | — | Pending — missing |
| cancel | memory_allocated | management_turn_ns | 796 | 0 | 0.003 | 0.006 | 1 | 0 | — | Pass (samples) |
| cancel | memory_allocated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | memory_allocated | snapshot_main_ns | 100 | 2.2135 | 2.256 | 2.27 | 50 | 0 | — | Pass (samples) |
| cancel | memory_allocated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | memory_allocated | publish_reclaim_ns | 100 | 0.019 | 0.03 | 0.033 | 100 | 0 | — | Pass (samples) |
| cancel | memory_allocated | request_stop_ns | 4 | 0.001 | 0.001 | 0.001 | 10 | 0 | — | Pending — missing |
| cancel | memory_allocated | request_reclaim_ns | 4 | 0.021 | 0.021 | 0.021 | 100 | 0 | — | Pending — missing |
| cancel | data_allocated | management_turn_ns | 802 | 0 | 0.003 | 0.004 | 1 | 0 | — | Pass (samples) |
| cancel | data_allocated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | data_allocated | snapshot_main_ns | 100 | 2.226 | 2.247 | 2.266 | 50 | 0 | — | Pass (samples) |
| cancel | data_allocated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | data_allocated | publish_reclaim_ns | 100 | 0.019 | 0.031 | 0.032 | 100 | 0 | — | Pass (samples) |
| cancel | data_allocated | request_stop_ns | 3 | 0 | 0.001 | 0.001 | 10 | 0 | — | Pending — missing |
| cancel | data_allocated | request_reclaim_ns | 3 | 0.022 | 0.023 | 0.023 | 100 | 0 | — | Pending — missing |
| cancel | return_allocated | management_turn_ns | 802 | 0 | 0.003 | 0.007 | 1 | 0 | — | Pass (samples) |
| cancel | return_allocated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | return_allocated | snapshot_main_ns | 100 | 2.2255 | 2.259 | 2.362 | 50 | 0 | — | Pass (samples) |
| cancel | return_allocated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | return_allocated | publish_reclaim_ns | 100 | 0.019 | 0.031 | 0.032 | 100 | 0 | — | Pass (samples) |
| cancel | return_allocated | request_stop_ns | 1 | 0 | 0 | 0 | 10 | 0 | — | Pending — missing |
| cancel | return_allocated | request_reclaim_ns | 1 | 0.022 | 0.022 | 0.022 | 100 | 0 | — | Pending — missing |
| cancel | float_allocated | management_turn_ns | 783 | 0 | 0.003 | 0.005 | 1 | 0 | — | Pass (samples) |
| cancel | float_allocated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | float_allocated | snapshot_main_ns | 100 | 2.2335 | 2.314 | 2.535 | 50 | 0 | — | Pass (samples) |
| cancel | float_allocated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | float_allocated | publish_reclaim_ns | 100 | 0.02 | 0.032 | 0.035 | 100 | 0 | — | Pass (samples) |
| cancel | float_allocated | request_stop_ns | 4 | 0.0005 | 0.001 | 0.001 | 10 | 0 | — | Pending — missing |
| cancel | float_allocated | request_reclaim_ns | 4 | 0.024 | 0.031 | 0.031 | 100 | 0 | — | Pending — missing |
| cancel | loops_allocated | management_turn_ns | 799 | 0 | 0.003 | 0.005 | 1 | 0 | — | Pass (samples) |
| cancel | loops_allocated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | loops_allocated | snapshot_main_ns | 100 | 2.235 | 2.276 | 2.3 | 50 | 0 | — | Pass (samples) |
| cancel | loops_allocated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | loops_allocated | publish_reclaim_ns | 100 | 0.019 | 0.032 | 0.035 | 100 | 0 | — | Pass (samples) |
| cancel | frames_allocated | management_turn_ns | 793 | 0 | 0.003 | 0.005 | 1 | 0 | — | Pass (samples) |
| cancel | frames_allocated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | frames_allocated | snapshot_main_ns | 100 | 2.23 | 2.253 | 2.534 | 50 | 0 | — | Pass (samples) |
| cancel | frames_allocated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | frames_allocated | publish_reclaim_ns | 100 | 0.019 | 0.031 | 0.032 | 100 | 0 | — | Pass (samples) |
| cancel | catches_allocated | management_turn_ns | 797 | 0 | 0.003 | 0.004 | 1 | 0 | — | Pass (samples) |
| cancel | catches_allocated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | catches_allocated | snapshot_main_ns | 100 | 2.2295 | 2.253 | 2.346 | 50 | 0 | — | Pass (samples) |
| cancel | catches_allocated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | catches_allocated | request_stop_ns | 88 | 0.001 | 0.003 | 0.005 | 10 | 0 | — | Pending — missing |
| cancel | catches_allocated | request_reclaim_ns | 88 | 0.021 | 0.034 | 0.037 | 100 | 0 | — | Pending — missing |
| cancel | catches_allocated | publish_reclaim_ns | 100 | 0.019 | 0.031 | 0.034 | 100 | 0 | — | Pass (samples) |
| cancel | storage_zeroed | management_turn_ns | 105084 | 0 | 0.001 | 0.01 | 1 | 0 | — | Pass (samples) |
| cancel | storage_zeroed | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | storage_zeroed | snapshot_main_ns | 100 | 2.235 | 2.256 | 2.268 | 50 | 0 | — | Pass (samples) |
| cancel | storage_zeroed | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | storage_zeroed | publish_reclaim_ns | 100 | 0.273 | 0.301 | 0.344 | 100 | 0 | — | Pass (samples) |
| cancel | storage_allocated | management_turn_ns | 104546 | 0 | 0.001 | 0.001 | 1 | 0 | — | Pass (samples) |
| cancel | storage_allocated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | storage_allocated | snapshot_main_ns | 100 | 2.2385 | 2.261 | 2.341 | 50 | 0 | — | Pass (samples) |
| cancel | storage_allocated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | storage_allocated | request_stop_ns | 99 | 0.044 | 0.05 | 0.052 | 10 | 0 | — | Pending — missing |
| cancel | storage_allocated | request_reclaim_ns | 99 | 0.319 | 0.352 | 0.399 | 100 | 0 | — | Pending — missing |
| cancel | storage_allocated | publish_reclaim_ns | 100 | 0.2755 | 0.303 | 0.355 | 100 | 0 | — | Pass (samples) |
| cancel | initialized | management_turn_ns | 135400 | 0 | 0.001 | 0.008 | 1 | 0 | — | Pass (samples) |
| cancel | initialized | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | initialized | snapshot_main_ns | 100 | 2.2395 | 2.261 | 2.266 | 50 | 0 | — | Pass (samples) |
| cancel | initialized | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | initialized | publish_reclaim_ns | 100 | 0.2825 | 0.31 | 1.539 | 100 | 0 | — | Pass (samples) |
| cancel | initialized | request_stop_ns | 16 | 0.002 | 1.104 | 1.104 | 10 | 0 | — | Pending — missing |
| cancel | initialized | request_reclaim_ns | 16 | 0.288 | 1.395 | 1.395 | 100 | 0 | — | Pending — missing |
| cancel | plan_allocated | management_turn_ns | 140372 | 0 | 0.001 | 0.006 | 1 | 0 | — | Pass (samples) |
| cancel | plan_allocated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | plan_allocated | snapshot_main_ns | 100 | 2.242 | 2.261 | 2.33 | 50 | 0 | — | Pass (samples) |
| cancel | plan_allocated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | plan_allocated | request_stop_ns | 100 | 1.097 | 1.115 | 1.216 | 10 | 0 | — | Pass (samples) |
| cancel | plan_allocated | request_reclaim_ns | 100 | 1.381 | 1.414 | 1.547 | 100 | 0 | — | Pass (samples) |
| cancel | plan_allocated | publish_reclaim_ns | 100 | 0.282 | 0.309 | 0.332 | 100 | 0 | — | Pass (samples) |
| cancel | restore_validated | management_turn_ns | 141024 | 0 | 0.001 | 0.007 | 1 | 0 | — | Pass (samples) |
| cancel | restore_validated | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | restore_validated | snapshot_main_ns | 100 | 2.241 | 2.256 | 2.271 | 50 | 0 | — | Pass (samples) |
| cancel | restore_validated | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | restore_validated | publish_reclaim_ns | 100 | 0.286 | 0.305 | 0.357 | 100 | 0 | — | Pass (samples) |
| cancel | restore_validated | request_stop_ns | 99 | 0.02 | 0.024 | 0.026 | 10 | 0 | — | Pending — missing |
| cancel | restore_validated | request_reclaim_ns | 99 | 0.306 | 0.333 | 0.38 | 100 | 0 | — | Pending — missing |
| cancel | restore_applied | management_turn_ns | 141496 | 0 | 0.001 | 0.011 | 1 | 0 | — | Pass (samples) |
| cancel | restore_applied | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | restore_applied | snapshot_main_ns | 100 | 2.2405 | 2.259 | 2.323 | 50 | 0 | — | Pass (samples) |
| cancel | restore_applied | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | restore_applied | publish_reclaim_ns | 100 | 0.284 | 0.317 | 0.356 | 100 | 0 | — | Pass (samples) |
| cancel | restored | management_turn_ns | 143730 | 0 | 0.001 | 0.006 | 1 | 0 | — | Pass (samples) |
| cancel | restored | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | restored | snapshot_main_ns | 100 | 2.239 | 2.261 | 2.294 | 50 | 0 | — | Pass (samples) |
| cancel | restored | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | restored | request_stop_ns | 61 | 0.001 | 0.004 | 0.005 | 10 | 0 | — | Pending — missing |
| cancel | restored | request_reclaim_ns | 61 | 0.291 | 0.307 | 0.322 | 100 | 0 | — | Pending — missing |
| cancel | restored | publish_reclaim_ns | 100 | 0.29 | 0.321 | 0.357 | 100 | 0 | — | Pass (samples) |
| cancel | plan_released | management_turn_ns | 142775 | 0 | 0.001 | 0.008 | 1 | 0 | — | Pass (samples) |
| cancel | plan_released | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | plan_released | snapshot_main_ns | 100 | 2.241 | 2.261 | 2.267 | 50 | 0 | — | Pass (samples) |
| cancel | plan_released | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | plan_released | publish_reclaim_ns | 100 | 0.286 | 0.318 | 0.365 | 100 | 0 | — | Pass (samples) |
| cancel | plan_released | request_stop_ns | 3 | 0.001 | 0.004 | 0.004 | 10 | 0 | — | Pending — missing |
| cancel | plan_released | request_reclaim_ns | 3 | 0.283 | 0.296 | 0.296 | 100 | 0 | — | Pending — missing |
| cancel | fresh_checked | management_turn_ns | 142437 | 0 | 0.001 | 0.008 | 1 | 0 | — | Pass (samples) |
| cancel | fresh_checked | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | fresh_checked | snapshot_main_ns | 100 | 2.24 | 2.262 | 2.337 | 50 | 0 | — | Pass (samples) |
| cancel | fresh_checked | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | fresh_checked | publish_reclaim_ns | 100 | 0.2865 | 0.313 | 0.385 | 100 | 0 | — | Pass (samples) |
| cancel | fresh_checked | request_stop_ns | 2 | 0.0025 | 0.003 | 0.003 | 10 | 0 | — | Pending — missing |
| cancel | fresh_checked | request_reclaim_ns | 2 | 0.2985 | 0.3 | 0.3 | 100 | 0 | — | Pending — missing |
| cancel | resolved | management_turn_ns | 143164 | 0 | 0.001 | 0.01 | 1 | 0 | — | Pass (samples) |
| cancel | resolved | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | resolved | snapshot_main_ns | 100 | 2.243 | 2.261 | 2.272 | 50 | 0 | — | Pass (samples) |
| cancel | resolved | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | resolved | request_stop_ns | 35 | 0.002 | 0.005 | 0.005 | 10 | 0 | — | Pending — missing |
| cancel | resolved | request_reclaim_ns | 35 | 0.289 | 0.304 | 0.317 | 100 | 0 | — | Pending — missing |
| cancel | resolved | publish_reclaim_ns | 100 | 0.2865 | 0.315 | 0.346 | 100 | 0 | — | Pass (samples) |
| cancel | grants_ready | management_turn_ns | 144006 | 0 | 0.001 | 0.012 | 1 | 0 | — | Pass (samples) |
| cancel | grants_ready | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | grants_ready | snapshot_main_ns | 100 | 2.243 | 2.266 | 2.363 | 50 | 0 | — | Pass (samples) |
| cancel | grants_ready | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | grants_ready | request_stop_ns | 94 | 0.003 | 0.007 | 0.008 | 10 | 0 | — | Pending — missing |
| cancel | grants_ready | request_reclaim_ns | 94 | 0.291 | 0.318 | 0.34 | 100 | 0 | — | Pending — missing |
| cancel | grants_ready | publish_reclaim_ns | 100 | 0.288 | 0.322 | 0.359 | 100 | 0 | — | Pass (samples) |
| cancel | permissions_checked | management_turn_ns | 143834 | 0 | 0.001 | 0.007 | 1 | 0 | — | Pass (samples) |
| cancel | permissions_checked | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | permissions_checked | snapshot_main_ns | 100 | 2.244 | 2.263 | 2.326 | 50 | 0 | — | Pass (samples) |
| cancel | permissions_checked | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | permissions_checked | request_stop_ns | 4 | 0.0025 | 0.003 | 0.003 | 10 | 0 | — | Pending — missing |
| cancel | permissions_checked | request_reclaim_ns | 4 | 0.288 | 0.289 | 0.289 | 100 | 0 | — | Pending — missing |
| cancel | permissions_checked | publish_reclaim_ns | 100 | 0.2865 | 0.316 | 0.362 | 100 | 0 | — | Pass (samples) |
| cancel | input_ready | management_turn_ns | 142642 | 0 | 0.001 | 0.01 | 1 | 0 | — | Pass (samples) |
| cancel | input_ready | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | input_ready | snapshot_main_ns | 100 | 2.243 | 2.263 | 2.279 | 50 | 0 | — | Pass (samples) |
| cancel | input_ready | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | input_ready | publish_reclaim_ns | 100 | 0.273 | 0.303 | 0.35 | 100 | 0 | — | Pass (samples) |
| cancel | input_ready | request_stop_ns | 32 | 0.002 | 0.004 | 0.004 | 10 | 0 | — | Pending — missing |
| cancel | input_ready | request_reclaim_ns | 32 | 0.276 | 0.308 | 0.337 | 100 | 0 | — | Pending — missing |
| cancel | executing | management_turn_ns | 140003 | 0 | 0.001 | 0.01 | 1 | 0 | — | Pass (samples) |
| cancel | executing | snapshot_image_bytes | 100 | 620,399 | 620,399 | 620,399 | 4,194,304 | 0 | — | Pass (samples) |
| cancel | executing | snapshot_main_ns | 100 | 2.243 | 2.265 | 2.324 | 50 | 0 | — | Pass (samples) |
| cancel | executing | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| cancel | executing | request_stop_ns | 100 | 0.002 | 0.003 | 0.005 | 10 | 0 | — | Pass (samples) |
| cancel | executing | request_reclaim_ns | 100 | 0.258 | 0.288 | 0.339 | 100 | 0 | — | Pass (samples) |
| cancel | executing | publish_reclaim_ns | 100 | 0.256 | 0.286 | 0.336 | 100 | 0 | — | Pass (samples) |
| queued | — | management_turn_ns | 1300 | 0 | 0.005 | 0.011 | 1 | 0 | — | Pass (samples) |
| queued | — | snapshot_image_bytes | 100 | 620,574 | 620,574 | 620,574 | 4,194,304 | 0 | — | Pass (samples) |
| queued | — | snapshot_main_ns | 100 | 2.247 | 2.266 | 2.278 | 50 | 0 | — | Pass (samples) |
| queued | — | queue_waiting | 200 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| queued | — | request_reclaim_ns | 200 | 0.07 | 0.133 | 0.146 | 100 | 0 | — | Pass (samples) |
| queued | — | publish_reclaim_ns | 200 | 0.065 | 0.125 | 0.138 | 100 | 0 | — | Pass (samples) |
| queued | — | queued_cancel_publish_ns | 100 | 0.005 | 0.005 | 0.012 | 10 | 0 | — | Pass (samples) |
| queued | — | request_stop_ns | 100 | 0.007 | 0.011 | 0.013 | 10 | 0 | — | Pass (samples) |
| native-fill | native_before | management_turn_ns | 30 | 0 | 0.005 | 0.01 | 1 | 0 | — | Pass (samples) |
| native-fill | native_before | snapshot_image_bytes | 3 | 685,939 | 685,939 | 685,939 | 4,194,304 | 0 | — | Pass (samples) |
| native-fill | native_before | snapshot_main_ns | 3 | 2.481 | 2.483 | 2.483 | 50 | 0 | — | Pass (samples) |
| native-fill | native_before | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-fill | native_before | publish_reclaim_ns | 3 | 1.535 | 1.588 | 1.588 | 100 | 0 | — | Pass (samples) |
| native-fill | native_running | management_turn_ns | 30 | 0 | 0.009 | 0.011 | 1 | 0 | — | Pass (samples) |
| native-fill | native_running | snapshot_image_bytes | 3 | 685,939 | 685,939 | 685,939 | 4,194,304 | 0 | — | Pass (samples) |
| native-fill | native_running | snapshot_main_ns | 3 | 2.459 | 2.465 | 2.465 | 50 | 0 | — | Pass (samples) |
| native-fill | native_running | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-fill | native_running | publish_reclaim_ns | 3 | 1.579 | 1.585 | 1.585 | 100 | 0 | — | Pass (samples) |
| native-fill | native_after | management_turn_ns | 30 | 0 | 0.012 | 0.013 | 1 | 0 | — | Pass (samples) |
| native-fill | native_after | snapshot_image_bytes | 3 | 685,939 | 685,939 | 685,939 | 4,194,304 | 0 | — | Pass (samples) |
| native-fill | native_after | snapshot_main_ns | 3 | 2.477 | 2.478 | 2.478 | 50 | 0 | — | Pass (samples) |
| native-fill | native_after | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-fill | native_after | publish_reclaim_ns | 3 | 1.588 | 1.591 | 1.591 | 100 | 0 | — | Pass (samples) |
| native-move | native_before | management_turn_ns | 30 | 0 | 0.013 | 0.013 | 1 | 0 | — | Pass (samples) |
| native-move | native_before | snapshot_image_bytes | 3 | 685,971 | 685,971 | 685,971 | 4,194,304 | 0 | — | Pass (samples) |
| native-move | native_before | snapshot_main_ns | 3 | 2.462 | 2.473 | 2.473 | 50 | 0 | — | Pass (samples) |
| native-move | native_before | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-move | native_before | publish_reclaim_ns | 3 | 1.583 | 1.588 | 1.588 | 100 | 0 | — | Pass (samples) |
| native-move | native_running | management_turn_ns | 1000 | 0 | 0.011 | 0.021 | 1 | 0 | — | Pass (samples) |
| native-move | native_running | snapshot_image_bytes | 100 | 685,971 | 685,971 | 685,971 | 4,194,304 | 0 | — | Pass (samples) |
| native-move | native_running | snapshot_main_ns | 100 | 2.4795 | 2.501 | 2.548 | 50 | 0 | — | Pass (samples) |
| native-move | native_running | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-move | native_running | request_stop_ns | 92 | 0.006 | 0.009 | 0.01 | 10 | 0 | — | Pending — missing |
| native-move | native_running | request_reclaim_ns | 92 | 1.585 | 1.594 | 1.616 | 100 | 0 | — | Pending — missing |
| native-move | native_running | publish_reclaim_ns | 100 | 1.579 | 1.589 | 1.605 | 100 | 0 | — | Pass (samples) |
| native-move | native_after | management_turn_ns | 30 | 0 | 0.01 | 0.01 | 1 | 0 | — | Pass (samples) |
| native-move | native_after | snapshot_image_bytes | 3 | 685,971 | 685,971 | 685,971 | 4,194,304 | 0 | — | Pass (samples) |
| native-move | native_after | snapshot_main_ns | 3 | 2.412 | 2.493 | 2.493 | 50 | 0 | — | Pass (samples) |
| native-move | native_after | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-move | native_after | publish_reclaim_ns | 3 | 1.579 | 1.579 | 1.579 | 100 | 0 | — | Pass (samples) |
| native-compare | native_before | management_turn_ns | 30 | 0 | 0.011 | 0.012 | 1 | 0 | — | Pass (samples) |
| native-compare | native_before | snapshot_image_bytes | 3 | 686,003 | 686,003 | 686,003 | 4,194,304 | 0 | — | Pass (samples) |
| native-compare | native_before | snapshot_main_ns | 3 | 2.461 | 2.473 | 2.473 | 50 | 0 | — | Pass (samples) |
| native-compare | native_before | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-compare | native_before | publish_reclaim_ns | 3 | 1.578 | 1.584 | 1.584 | 100 | 0 | — | Pass (samples) |
| native-compare | native_running | management_turn_ns | 1000 | 0 | 0.011 | 0.022 | 1 | 0 | — | Pass (samples) |
| native-compare | native_running | snapshot_image_bytes | 100 | 686,003 | 686,003 | 686,003 | 4,194,304 | 0 | — | Pass (samples) |
| native-compare | native_running | snapshot_main_ns | 100 | 2.477 | 2.501 | 2.553 | 50 | 0 | — | Pass (samples) |
| native-compare | native_running | queue_waiting | 100 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-compare | native_running | publish_reclaim_ns | 100 | 1.579 | 1.588 | 1.6 | 100 | 0 | — | Pass (samples) |
| native-compare | native_running | request_stop_ns | 92 | 0.006 | 0.011 | 0.013 | 10 | 0 | — | Pending — missing |
| native-compare | native_running | request_reclaim_ns | 92 | 1.585 | 1.594 | 1.602 | 100 | 0 | — | Pending — missing |
| native-compare | native_after | management_turn_ns | 30 | 0 | 0.011 | 0.013 | 1 | 0 | — | Pass (samples) |
| native-compare | native_after | snapshot_image_bytes | 3 | 686,003 | 686,003 | 686,003 | 4,194,304 | 0 | — | Pass (samples) |
| native-compare | native_after | snapshot_main_ns | 3 | 2.466 | 2.498 | 2.498 | 50 | 0 | — | Pass (samples) |
| native-compare | native_after | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-compare | native_after | publish_reclaim_ns | 3 | 1.575 | 1.579 | 1.579 | 100 | 0 | — | Pass (samples) |
| native-search | native_before | management_turn_ns | 30 | 0 | 0.01 | 0.012 | 1 | 0 | — | Pass (samples) |
| native-search | native_before | snapshot_image_bytes | 3 | 686,019 | 686,019 | 686,019 | 4,194,304 | 0 | — | Pass (samples) |
| native-search | native_before | snapshot_main_ns | 3 | 2.473 | 2.481 | 2.481 | 50 | 0 | — | Pass (samples) |
| native-search | native_before | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-search | native_before | publish_reclaim_ns | 3 | 1.583 | 1.585 | 1.585 | 100 | 0 | — | Pass (samples) |
| native-search | native_running | management_turn_ns | 30 | 0 | 0.006 | 0.012 | 1 | 0 | — | Pass (samples) |
| native-search | native_running | snapshot_image_bytes | 3 | 686,019 | 686,019 | 686,019 | 4,194,304 | 0 | — | Pass (samples) |
| native-search | native_running | snapshot_main_ns | 3 | 2.475 | 2.484 | 2.484 | 50 | 0 | — | Pass (samples) |
| native-search | native_running | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-search | native_running | publish_reclaim_ns | 3 | 1.538 | 1.583 | 1.583 | 100 | 0 | — | Pass (samples) |
| native-search | native_after | management_turn_ns | 30 | 0 | 0.011 | 0.012 | 1 | 0 | — | Pass (samples) |
| native-search | native_after | snapshot_image_bytes | 3 | 686,019 | 686,019 | 686,019 | 4,194,304 | 0 | — | Pass (samples) |
| native-search | native_after | snapshot_main_ns | 3 | 2.479 | 2.482 | 2.482 | 50 | 0 | — | Pass (samples) |
| native-search | native_after | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-search | native_after | publish_reclaim_ns | 3 | 1.584 | 1.587 | 1.587 | 100 | 0 | — | Pass (samples) |
| native-roll | native_before | management_turn_ns | 30 | 0.001 | 0.012 | 0.012 | 1 | 0 | — | Pass (samples) |
| native-roll | native_before | snapshot_image_bytes | 3 | 686,195 | 686,195 | 686,195 | 4,194,304 | 0 | — | Pass (samples) |
| native-roll | native_before | snapshot_main_ns | 3 | 2.488 | 2.513 | 2.513 | 50 | 0 | — | Pass (samples) |
| native-roll | native_before | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-roll | native_before | publish_reclaim_ns | 3 | 1.59 | 1.596 | 1.596 | 100 | 0 | — | Pass (samples) |
| native-roll | native_running | management_turn_ns | 30 | 0 | 0.01 | 0.01 | 1 | 0 | — | Pass (samples) |
| native-roll | native_running | snapshot_image_bytes | 3 | 686,195 | 686,195 | 686,195 | 4,194,304 | 0 | — | Pass (samples) |
| native-roll | native_running | snapshot_main_ns | 3 | 2.484 | 2.5 | 2.5 | 50 | 0 | — | Pass (samples) |
| native-roll | native_running | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-roll | native_running | publish_reclaim_ns | 3 | 1.576 | 1.584 | 1.584 | 100 | 0 | — | Pass (samples) |
| native-roll | native_after | management_turn_ns | 30 | 0 | 0.012 | 0.013 | 1 | 0 | — | Pass (samples) |
| native-roll | native_after | snapshot_image_bytes | 3 | 686,195 | 686,195 | 686,195 | 4,194,304 | 0 | — | Pass (samples) |
| native-roll | native_after | snapshot_main_ns | 3 | 2.481 | 2.483 | 2.483 | 50 | 0 | — | Pass (samples) |
| native-roll | native_after | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| native-roll | native_after | publish_reclaim_ns | 3 | 1.584 | 1.585 | 1.585 | 100 | 0 | — | Pass (samples) |

#### Capacity metrics in memory-only runs (excluded from timing samples)

| case | Phase | Metric | n | Median | p95 | Maximum | Target | Overruns | Over 80% | Assessment |
|---|---|---|---|---|---|---|---|---|---|---|
| G1-open | — | snapshot_image_bytes | 3 | 2,003,596 | 2,003,596 | 2,003,596 | 4,194,304 | 0 | — | Pass (samples) |
| G1-open | — | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| G1-wall | — | snapshot_image_bytes | 3 | 2,003,900 | 2,003,900 | 2,003,900 | 4,194,304 | 0 | — | Pass (samples) |
| G1-wall | — | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| G1-snake | — | snapshot_image_bytes | 3 | 2,004,412 | 2,004,412 | 2,004,412 | 4,194,304 | 0 | — | Pass (samples) |
| G1-snake | — | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| G2 | — | snapshot_image_bytes | 3 | 690,521 | 690,521 | 690,521 | 4,194,304 | 0 | — | Pass (samples) |
| G2 | — | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| T1 | — | snapshot_image_bytes | 3 | 1,682,414 | 1,682,414 | 1,682,414 | 4,194,304 | 0 | — | Pass (samples) |
| T1 | — | queue_waiting | 3 | 1 | 1 | 1 | 4 | 0 | — | Pass (samples) |
| I1 | — | snapshot_image_bytes | 3 | 689,881 | 689,881 | 689,881 | 4,194,304 | 0 | — | Pass (samples) |
| I1 | — | queue_waiting | 18 | 2.5 | 4 | 4 | 4 | 0 | Yes | Pending — additional |
| snapshot | — | snapshot_image_bytes | 9 | 3,620,424 | 3,620,425 | 3,620,425 | 4,194,304 | 0 | Yes | Pending — additional |

#### Memory — peak phys_footprint under load minus baseline (7 workloads × 3 runs)

The baseline is the last BASELINE-READY with the same main data and either 1 Snapshot generation or the initialized service. Load peaks come from 10ms sampling and hold points. The table gives differences in bytes with MiB in parentheses. With 3 runs, nearest-rank p95 equals the maximum.

| Workload | n | Run 1 | Run 2 | Run 3 | Median bytes | p95 bytes | Maximum bytes | Target | Overruns | Over 80% | Limited assessment |
|---|---|---|---|---|---|---|---|---|---|---|---|
| G1-open | 3 | 67,944,520 (64.797) | 67,944,520 (64.797) | 67,911,704 (64.766) | 67,944,520 | 67944520 | 67944520 | 134,217,728 (128MiB) | 0 | — | Pass (observed footprint difference) |
| G1-wall | 3 | 67,928,112 (64.781) | 67,944,520 (64.797) | 67,928,112 (64.781) | 67,928,112 | 67944520 | 67944520 | 134,217,728 (128MiB) | 0 | — | Pass (observed footprint difference) |
| G1-snake | 3 | 68,059,208 (64.906) | 68,042,800 (64.891) | 68,059,208 (64.906) | 68,059,208 | 68059208 | 68059208 | 134,217,728 (128MiB) | 0 | — | Pass (observed footprint difference) |
| G2 | 3 | 67,928,136 (64.781) | 67,928,136 (64.781) | 67,928,136 (64.781) | 67,928,136 | 67928136 | 67928136 | 134,217,728 (128MiB) | 0 | — | Pass (observed footprint difference) |
| T1 | 3 | 68,911,176 (65.719) | 68,911,176 (65.719) | 68,911,176 (65.719) | 68,911,176 | 68911176 | 68911176 | 134,217,728 (128MiB) | 0 | — | Pass (observed footprint difference) |
| I1 | 3 | 68,403,296 (65.234) | 68,403,296 (65.234) | 68,403,296 (65.234) | 68,403,296 | 68403296 | 68403296 | 134,217,728 (128MiB) | 0 | — | Pass (observed footprint difference) |
| snapshot | 3 | 7,372,824 (7.031) | 7,356,416 (7.016) | 7,372,824 (7.031) | 7,372,824 | 7372824 | 7372824 | 134,217,728 (128MiB) | 0 | — | Pass (observed footprint difference) |

All 21 runs had complete hold points and no OS sampling errors. The largest footprint difference was 68,911,176 bytes (65.719MiB, 51.34% of 128MiB), triggering no additional runs under the 80% rule. Assumption — section 5 of the plan uses footprint difference as an estimate of extra cost. Private reservations and commitments have different definitions. **This measurement did not verify the full 128MiB reservation and commitment limit.** Measurements on 2027-01-01 showed maximum growth since startup of 92.1 MiB in reservations and 87.3 MiB in DIRTY+SWAP, both within 128 MiB (1 running and 4 waiting, `vmmap`, tque 4685. macOS has no exact equivalent to Windows commit size. Measurements omitted brief peaks between stages and the case of maximum result data). Sampling at 10ms and hold points cannot establish every transient allocation peak. Category budgets, touching all pages and allocator limits also need separate functional checks. The 3 memory/snapshot task row absent records remain as described below.

#### Startup control A/B (5 warmups + 100 runs each, alternating AB/BA)

| Subject | n | Median ms | p95 ms | Maximum ms | Comparison target | Overruns |
|---|---|---|---|---|---|---|
| A | 100 | 1.987229 | 2.132375 | 2.183125 | B−A median ≤10ms, p95 ≤20ms | — (compare distributions) |
| B | 100 | 1.991542 | 2.129667 | 2.18575 | B−A median ≤10ms, p95 ≤20ms | — (compare distributions) |

| Comparison | Increase ms | Relative change | Target | Assessment |
|---|---|---|---|---|
| median | 0.004313 | +0.2170% | Up to +10ms | Pass (within target, individual decision pending) |
| p95 | -0.002708 | -0.1270% | Up to +20ms | Pass (within target, individual decision pending) |

A is `35523f676836134c4fbaed19e3d01d2a23ec2a92` from before W1. Its provenance lists Zig 0.17.1, arm64, SDK, ReleaseFast/debug=false/strip=true command, archive SHA and executable SHA. A built successfully. The provenance file SHA matches the startup run record. The executable SHAs are `b4aaf68bbf3d3616c104179f29388cd9c5944a6b92918996e7318448cd68113e` for A and `da8c8736921123b4c636f55bd5fa593458a9c0bc8206f6f639fe57f089612ed7` for B. Startup measures receipt of ready by the parent, including the pipe and scheduler. It differs from the internal ready time. The targets apply to absolute increases. Neither 10% nor 20% serves as a relative threshold.

| size | n (per artifact) | A bytes | B bytes | Increase bytes | Relative change | Target | Overruns | Assessment |
|---|---|---|---|---|---|---|---|---|
| Whole executable | 1 | 2,040,328 | 2,171,784 | +131,456 | +6.4429% | Up to +262,144 bytes and +10% | 0 | Pass (within target, individual decision pending) |
| __TEXT,__text | 1 | 1,002,396 | 1,091,032 | +88,636 | +8.8424% | Up to +131,072 bytes and +10% | 0 | Pass (within target, individual decision pending) |

For thin Mach-O64 arm64 __TEXT,__text, logical_bytes=file_bytes. This is distinct from total size. Size is a static value for 1 of each artifact, so repeated statistics such as median/p95/maximum do not apply. Increases in startup and total executable size are at most 80% of their targets. The relative increase of 8.8424% in __text reaches 88.424% of the 10% target, exceeding 80% (the absolute increase of 88,636 bytes is 67.624% of 128KiB). The fixed plan specifies no additional count for size. Lemon will decide how to proceed independently of the counts for other groups. Under D07 section 7, even values within target require an individual decision by Lemon alongside the generated code differences. Single-VM execution time for A/A′/B (median +1%/p95 +2%), disassembly and layout effects were pending (measured later. Timing was inconclusive and identical machine code qualified for a pass. See [record](TASK_CONTROL_IMPL_1391.md)). This does not establish an overall AC-29 pass.

### Missing samples and decisions required

As in 1382, requests outside the intended phase, simultaneous boundaries, observations missing within 250ms and absent endpoints do not count as successful samples for that phase. A phase mismatch can leave valid intervals such as publication → collection in the table, but they cannot establish a cancellation response pass. Missing counts overlap by reason and metric. Do not sum the table to obtain trial counts.

| Category and reason | Records | Treatment |
|---|---|---|
| Phase mismatch during creation cancellation | 1,719 / 2,500 requests | 781 valid requests. Both of the 2 metrics (stop/collection) lack samples. See next table by phase |
| Native phase mismatch, equal timestamps or missing observation | 55 / 239 requests made | 8 each during MOVE/COMPARE, 3 each for 13 discontinued phases. 184 valid requests |
| phase mismatch or equal timestamps | 3,548 metric rows | (1,719+55)×2 stop/collection metrics. Overlaps phase_missing_count=1,774 |
| phase passed before request or not observed within 250ms | 33 trials | Native phase unobserved. Included in the 55 above |
| request phase differs from target | 7 trials | Native request phase mismatch. Adds no independent trials |
| Native phase discontinued after no valid requests in first 3 attempts | 13 phases, 1,261 requests skipped | Skipped 97 per phase. Establishes neither inability to cancel nor a pass |
| task endpoint absent or zero | 100 rows | queued stopped=0. A waiting task that never ran cannot count as a successful execution stop |
| invalid or missing endpoints: requested=…, stopped=0 | 100 rows | Same queued request → stop. Separately, 100 valid waiting cancellation → publication samples |
| memory/snapshot task row absent | 3 trials | The Snapshot retention test submits no task by design. All 21 footprint samples exist. Retain runner status=incomplete |
| Missing endpoints in snapshot group | 0 | Capacity and occupancy endpoints exist for 100 processes × 3 captures |
| OS sampling errors, missing hold points, hang guard, event overflow | 0 | Complete sampling alone cannot establish all allocation peaks or functional success |

| case | Target phase | Requests made | Valid | Missing phase | Skipped after discontinuation | Phase assessment |
|---|---|---|---|---|---|---|
| cancel | vm_start | 100 | 0 | 100 | 0 | Pending (subsequently verified) |
| cancel | snapshot_retained | 100 | 21 | 79 | 0 | Pending (subsequently verified) |
| cancel | state_reserved | 100 | 0 | 100 | 0 | Pending (subsequently verified) |
| cancel | state_allocated | 100 | 15 | 85 | 0 | Pending (subsequently verified) |
| cancel | memory_allocated | 100 | 4 | 96 | 0 | Pending (subsequently verified) |
| cancel | data_allocated | 100 | 3 | 97 | 0 | Pending (subsequently verified) |
| cancel | return_allocated | 100 | 1 | 99 | 0 | Pending (subsequently verified) |
| cancel | float_allocated | 100 | 4 | 96 | 0 | Pending (subsequently verified) |
| cancel | loops_allocated | 100 | 0 | 100 | 0 | Pending (subsequently verified) |
| cancel | frames_allocated | 100 | 0 | 100 | 0 | Pending (subsequently verified) |
| cancel | catches_allocated | 100 | 88 | 12 | 0 | Pending (subsequently verified) |
| cancel | storage_zeroed | 100 | 0 | 100 | 0 | Pending (subsequently verified) |
| cancel | storage_allocated | 100 | 99 | 1 | 0 | Pending (subsequently verified) |
| cancel | initialized | 100 | 16 | 84 | 0 | Pending (subsequently verified) |
| cancel | plan_allocated | 100 | 100 | 0 | 0 | Pass (phase samples) |
| cancel | restore_validated | 100 | 99 | 1 | 0 | Pending (subsequently verified) |
| cancel | restore_applied | 100 | 0 | 100 | 0 | Pending (subsequently verified) |
| cancel | restored | 100 | 61 | 39 | 0 | Pending (subsequently verified) |
| cancel | plan_released | 100 | 3 | 97 | 0 | Pending (subsequently verified) |
| cancel | fresh_checked | 100 | 2 | 98 | 0 | Pending (subsequently verified) |
| cancel | resolved | 100 | 35 | 65 | 0 | Pending (subsequently verified) |
| cancel | grants_ready | 100 | 94 | 6 | 0 | Pending (subsequently verified) |
| cancel | permissions_checked | 100 | 4 | 96 | 0 | Pending (subsequently verified) |
| cancel | input_ready | 100 | 32 | 68 | 0 | Pending (subsequently verified) |
| cancel | executing | 100 | 100 | 0 | 0 | Pass (phase samples) |
| native-fill | native_before | 3 | 0 | 3 | 97 | Pending (subsequently verified) |
| native-fill | native_running | 3 | 0 | 3 | 97 | Pending (later verified by pausing at entry and requesting cancellation) |
| native-fill | native_after | 3 | 0 | 3 | 97 | Pending (subsequently verified) |
| native-move | native_before | 3 | 0 | 3 | 97 | Pending (subsequently verified) |
| native-move | native_running | 100 | 92 | 8 | 0 | Pending (later verified by pausing at entry and requesting cancellation) |
| native-move | native_after | 3 | 0 | 3 | 97 | Pending (subsequently verified) |
| native-compare | native_before | 3 | 0 | 3 | 97 | Pending (subsequently verified) |
| native-compare | native_running | 100 | 92 | 8 | 0 | Pending (later verified by pausing at entry and requesting cancellation) |
| native-compare | native_after | 3 | 0 | 3 | 97 | Pending (subsequently verified) |
| native-search | native_before | 3 | 0 | 3 | 97 | Pending (subsequently verified) |
| native-search | native_running | 3 | 0 | 3 | 97 | Pending (later verified by pausing at entry and requesting cancellation) |
| native-search | native_after | 3 | 0 | 3 | 97 | Pending (subsequently verified) |
| native-roll | native_before | 3 | 0 | 3 | 97 | Pending (subsequently verified) |
| native-roll | native_running | 3 | 0 | 3 | 97 | Pending (later verified by pausing at entry and requesting cancellation) |
| native-roll | native_after | 3 | 0 | 3 | 97 | Pending (subsequently verified) |

FILL, SEARCH and ROLL stopped early in all 3 phases (immediately before, during and immediately after). MOVE and COMPARE stopped early immediately before and after. During execution, MOVE/COMPARE each yielded 92 valid and 8 missing samples, leaving the full set of native phases short of a pass. Creation cancellation targets 25 phases. Only plan_allocated and executing had all 100 valid requests. Do not reassign missed boundaries to the actual phase afterwards to inflate success counts.

The queued case records both the waiting task and the blocker running ahead of it. In the table, queued/request_stop_ns n=100 counts blocker stops. It cannot count 100 successful stops of a waiting task with stopped=0. Only the actual waiting task contributes to queued_cancel_publish_ns n=100. Both tasks contribute to request_reclaim_ns and publish_reclaim_ns. Distinguish these totals from counts for the waiting task alone.

Lemon must decide which missing phases should keep acceptance pending, where to revise observations or workloads for another plan, how to verify memory reservations and commitment, and which missing combined fixtures to add. Revise and freeze the plan in advance of any changes to counts, phase identification or targets. More runs alone cannot erase missing samples or previous overruns. Excluding missing samples, relaxing targets or exempting queue_waiting=4 or Snapshot capacity from the 80% rule requires a decision. No such decisions or additional runs took place here.

### Additional runs under the 80% rule and commands awaiting execution

| Subject | Observed maximum and ratio to target | Planned additions |
|---|---|---|
| workloads/G1-open submission → publication | 81.278ms / 100ms = 81.278% | 2 independent 10-minute runs of the same case |
| snapshot/snapshot image | 3,620,338 / 4,194,304 bytes = 86.316% | 1,000 independent processes with 3 captures each |
| memory/snapshot image | 3,620,425 / 4,194,304 bytes = 86.318% | 10 more runs of the same case (footprint difference within limit) |
| workloads/I1 queue_waiting | 4 / 4 = 100%, 0 overruns | 2 independent 10-minute runs of the same case |
| memory/I1 queue_waiting | 4 / 4 = 100%, 0 overruns | 10 more runs of the same case |
| Relative increase in size/__TEXT,__text | +8.8424% / +10% = 88.424%, 0 target overruns | Plan specifies no additional count for size. Lemon decides on additional checks and evaluation of generated code differences |

Valid timing samples for G1-wall/snake, G2, T1, response and cancellation are at or below 80%. Missing samples still need separate attention. The fixed rule grants no exception for Snapshot capacity or 4 waiting tasks even within design limits. The runner's extend_required flag applies per metric in the table. We also inspected capacities beyond footprint.

The **additional steps below have yet to run**. Obtain confirmation from Lemon before each measurement and record its reference. Keep the original run and include its ID and the reason for extension in the new run. Execute the following in zsh -lc on Mac using the same AC power, other app shutdown and caffeinate conditions. Obtain new confirmation before starting additional measurements. Do not reuse old references.

```sh
zsh -lc '
set -eu
export PATH=/opt/homebrew/bin:$PATH
cd ~/source/zig/ForthSigma
: "${ACCEPTANCE_1383_EXTENSION_CONFIRMATION:?record the new user confirmation first}"
expected=ffb8e936ddda6df8cec2a5b3c789b3664155a365eccb1d9a6e15d715ab44a18b
actual=$(shasum -a 256 docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md)
test "${actual%% *}" = "$expected"
# G1-open submission → publication at 81.278%, I1 waiting at 4/4. Run each case independently twice for 10 minutes (2 runs).
for repeat in 1 2; do
  caffeinate -i python3 tests/scripts/run-acceptance.py --mode measure --only workloads --probe-cases G1-open I1 --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md --plan-sha256 "$expected" --confirmed "$ACCEPTANCE_1383_EXTENSION_CONFIRMATION"
done
# Snapshot capacity at 86.316%. Add 1,000 processes (3 captures each).
caffeinate -i python3 tests/scripts/run-acceptance.py --mode measure --only snapshot --probe-cases snapshot --repetitions 1000 --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md --plan-sha256 "$expected" --confirmed "$ACCEPTANCE_1383_EXTENSION_CONFIRMATION"
# For memory, target Snapshot capacity and 4 waiting tasks in I1. Add 10 runs each.
caffeinate -i python3 tests/scripts/run-acceptance.py --mode measure --only memory --probe-cases snapshot I1 --repetitions 10 --plan docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md --plan-sha256 "$expected" --confirmed "$ACCEPTANCE_1383_EXTENSION_CONFIRMATION"
'
```

Record confirmation for each command and associate each new run ID with its reason. No valid cancellation timing samples exceeded 80%, so the 80% rule adds no cancellation commands. To recheck missing phases, first decide on an observation method, then narrow the selection with `--only reclaim --probe-cases cancel --probe-stages <target-phase>`. For native operations use options such as `--probe-cases native-fill` with `--probe-stages native_before native_running native_after`. This does not authorize remeasurement or prescribe filling missing samples with 1,000 runs to achieve a pass. If ratios above 80%, missing samples or overruns persist, investigate the cause and revise the plan.

### Outstanding manual checks on Mac and pending D07 items

The table lists outstanding items from section 7 of the fixed plan and the [English manual](../manual/TASK_CONTROL_ACCEPTANCE_MANUAL.md) and [Japanese manual](../manual/TASK_CONTROL_ACCEPTANCE_MANUAL.ja.md). Neither of the 2 shared runs included manual results from a real foreground terminal. All these Mac checks were therefore pending (subsequently verified). Automated examples and SSH pipe successes cannot substitute for them.

| Item | Remaining actions and observations on Mac | Remaining limitations |
|---|---|---|
| AC-02 | In task-path.fs press n and unrelated keys, then q during calculation. Check input/frame/generation progress and that old generations cannot overwrite the latest display | A terminal example alone cannot establish a native display pass |
| AC-05 | In check-task-console.fs press r in active, c in replaced and b in bye-active. Check I/O progress, cancelled/released, temporary files and owned resources | Missing fixture for simultaneous ownership of multiple tasks, audio and display |
| AC-18 | Record input/end/I/O/output progress, Enter requirements and backend capabilities in G1, search and checksum | Missing fixture for real I/O readiness, paint/close and simultaneous events in one combined wait |
| Supplementary native paint check | Run runtime-test with FORTHZ_PAINT_SMOKE=1 on an available backend. Verify OK instead of skip for that test and opening/closing of a 128×128 window | This supplementary test alone cannot establish a pass for combined waits across all sources |
| AC-20 | Repeat search a/b and run checksum in a separate session. Observe progress, output stalls and generations, then exit with q | Separate sessions cannot establish fairness within one host. Missing mixed-host fixture |
| AC-24 | Exit G1/search/checksum with q during processing and Ctrl+C on fresh launches. Compare PID/thread/child in ps before and after. Check echo, cursor, input and a new sigma launch | Exit during very short operations was pending (subsequently verified). Missing combined fixture for children, audio, display and a host that cannot stop |
| AC-25 | Use nnn in G1, ba in T1 and q. Check latest generation, 95 vertices for G1 generation 4, T1 a=1,048,576 matches/1,000 stored and b=0, previous display and collection on failure | Missing fixture for replacement and failure in G2, maximum load and mixed I/O |
| Manual maximum load | Check result counts, main turns, continued supply and resource collection after q in G1 open/wall/snake, G2, T1 and I1. Check b/q and real terminal changes in response.fs | Automated maximum-load success cannot establish real key, display or audio results |
| AC-27 | Record each check with Mac OS/terminal/backend, keys, expected/actual, exit code, screen/log and source/binary SHA | Keep checks pending where capabilities are insufficient |

Against D07, valid samples met targets for submission → publication (G1 100ms/G2 500ms/T1 200ms/I1 250ms), publication → collection 100ms, management 1ms/turn, Snapshot occupancy 50ms and pipe input → state 16.67ms. All 100 samples for waiting cancellation → publication met 10ms. Maximum residence for each use case (50/100/100/200ms) lacked acquired timestamps and awaited independent verification (subsequently verified). These timings left actual 60Hz presentation, screen response 33.34ms, terminal refresh 50ms, additional frame deadline misses relative to the rendering baseline, input loss, mixed I/O draining and fairness pending (later checked through completion of rendering for the screen and completion of writes for the terminal, excluding physical presentation). Snapshot capture start → ready for submission 100ms lacks an independently stored ready endpoint. snapshot_main_ns alone cannot establish a pass. The Snapshot limit of 4MiB itself, peak across all work for 3 generations totaling 12MiB, full memory breakdown, normal single-VM timing and generated code differences remain pending.

Adding this section involved no changes to the plan, code or tque, no git commit, branch or push and no new measurements. Documentation checks follow.

In Windows PowerShell, `python scripts/check-docs.py` returned exit code 0 with `findings: 0`. We also verified `git diff --check` and a matching SHA-256 for the fixed plan.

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

## Full cancellation phase measurement results (2026-11-25)

On Mac, the cancellation phase run (decision B) after fixing output buffering, `20261124T222720Z-457847ee` (main `ff7363b`, macOS plan v2 `aefdfe0e…0e36`), recorded 4,100/4,100 phase_ok, 0 missing, maximum request → stop 0.027ms, maximum request → collection 1.60ms, maximum queued cancellation 0.001ms and maximum management turn 0.081ms. Every metric had 0 overruns and 0 above 80%. See the table for all 3 operating systems in the [1382 report](TASK_CONTROL_IMPL_1382.md#full-cancellation-phase-measurements-after-deferring-output-2026-11-25).

## 2026-11-25 Interactive remeasurement

The fixed SHA-256 for macOS v3 is `44622846f887091e8a2a3dfcfdda48e149438594678523ae4121eae713b683b8`. For the revision rationale and Claude's commands, see [Remeasuring interactive scenarios (2026-11-25) and G1 delays in the 1382 implementation report](TASK_CONTROL_IMPL_1382.md).

## Configurations C00–C16 on physical Mac hardware (2026-11-25)

In 1381 Mac coverage was limited to cross-builds. Claude ran `python3 tests/scripts/verify-task-public-matrix.py --fresh-cache` on a physical Mac (arm64, macOS 27.2.1, Zig 0.17.1). All 17 configurations C00–C16 passed (main `adcc38b`, exit code 0, logs in `.work/task-public-matrix/` on the Mac). C00–C16 have now passed on physical machines running all 3 systems, Windows, Linux and Mac.

## 2026-11-25 Overall acceptance decision

The [Japanese acceptance summary](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.ja.md) and [Acceptance summary (English)](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.md) record results by AC and OS using the latest runs, superseded runs, user decisions and verification methods and owners for pending items. References to outstanding work and earlier runs from the preparation of this report remain as history. See the summary for the current overall decision.
