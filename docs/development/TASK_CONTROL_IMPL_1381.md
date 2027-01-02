# Task Control 06-E — Configuration Tests (1381)

English · [日本語](TASK_CONTROL_IMPL_1381.ja.md) · [Index](README.md)

Created 2026-11-24 by Roku. The target was `D:/tmp/forthz-1381`, starting at `29f3d03` (detached HEAD).

## 1. Scope and specification

Verify C00–C16 from section 5 of the [1378 configuration plan](../validation/TASK_CONTROL_CONFIG_MATRIX.md) against the [approved public API](../design/TASK_CONTROL_PUBLIC_API_PROPOSAL.md). The plan's “pending D06” status is historical. All 58 public TASK- words belong to EXTENSION. Neither graphics nor audio automatically enables extension. EXEC-LIMITED from 652 is public only with both debug and extension enabled. DBG follows debug independently of extension. Section 6 of the public API prohibits 652 inside workers.

In C00/C02/C04/C06, the plan's statement that “652 remains” is separate from the availability of public EXEC-LIMITED. The word belongs to `words_extension.zig` and `defs.zig` excludes it if either extension or debug is excluded. Thus E=0 hides it even with debug=true. This follows the existing word group boundaries. This work made no specification change. DBG and existing core tests separately verify that the debug infrastructure is active.

Passing these tests alone does not establish that the timing and capacity targets in the [usage conditions](../manual/TASK_CONTROL_USAGE_CONDITIONS.md) have been met or that every row of the [acceptance matrix](../validation/TASK_CONTROL_ACCEPTANCE.md) is complete. Using a deadline as a test bound is distinct from measuring elapsed time. This work takes no speed, time or resource measurements.

## 2. Changes

- `tests/scripts/verify-task-public-matrix.py` — Added C02/C03/C04/C05/C10/C12 to the existing 11 configurations for a total of 17. Checks the 58 words for count and duplicates, independent debug word selection, the main execution budget and capability rejection for excluded features. Runs runtime tests directly to record results separately from the build execution cache. Added a cross-compilation-only option, command logging and caches inside the working tree.
- `tests/scripts/check-task-public.fs` — Added infinite loop cancellation, terminal result collection, release of both IDs and subsequent main computation. Runs the same tests with debug=false. Cancellation may take effect before execution starts, so this Forth test alone does not cover every checkpoint during execution. Existing controlled runtime tests also check cancellation during execution.
- User instructions are available in the primary English [TASK_CONTROL_CONFIG_TESTING.md](../validation/TASK_CONTROL_CONFIG_TESTING.md) and the [Japanese version](../validation/TASK_CONTROL_CONFIG_TESTING.ja.md).

No changes were made to production interpreter code or modules outside the assignment. No third-party code or libraries were added.

## 3. Windows plan and results

A/G/E stand for audio/graphics/extension. Unspecified Boolean options default to true. Before review, `python tests/scripts/verify-task-public-matrix.py` ran from PowerShell. A build/test pass in the table indicates a cached run with exit code 0. Section 4 separately records the fresh-cache check. `zig version` returned 0.17.1. The script runs `zig build test -j2` as a child of Python launched from PowerShell, without Git Bash.

| Plan ID | A/G/E | debug | Additional false options | build/test | Public words | Runtime passed/skipped/failed | DBG/EXEC-LIMITED | Capability rejected |
|---|---|---|---|---|---|---|---|---|
| C00 | 000 | 1 | None | Pass | 0 | 148/25/0 | Yes/No | N/A |
| C01 | 001 | 1 | None | Pass | 58 | 165/8/0 | Yes/Yes | graphics |
| C02 | 010 | 1 | None | Pass | 0 | 151/24/0 | Yes/No | N/A |
| C03 | 011 | 1 | None | Pass | 58 | 168/7/0 | Yes/Yes | N/A |
| C04 | 100 | 1 | None | Pass | 0 | 148/25/0 | Yes/No | N/A |
| C05 | 101 | 1 | None | Pass | 58 | 165/8/0 | Yes/Yes | graphics |
| C06 | 110 | 1 | None | Pass | 0 | 151/24/0 | Yes/No | N/A |
| C07 | 111 | 1 | None | Pass | 58 | 168/7/0 | Yes/Yes | N/A |
| C08 | 001 | 0 | None | Pass | 58 | 164/9/0 | No/No | graphics |
| C09 | 001 | 1 | files | Pass | 58 | 164/9/0 | Yes/Yes | files,graphics |
| C10 | 111 | 0 | files | Pass | 58 | 166/9/0 | No/No | files |
| C11 | 001 | 0 | files,float,image,x11 | Pass | 58 | 163/10/0 | No/No | files,graphics |
| C12 | 000 | 0 | None | Pass | 0 | 148/25/0 | No/No | N/A |
| C13 | 010 | 0 | None | Pass | 0 | 151/24/0 | No/No | N/A |
| C14 | 111 | 0 | help | Pass | 58 | 167/8/0 | No/No | N/A |
| C15 | 111 | 0 | tools | Pass | 58 | 167/8/0 | No/No | N/A |
| C16 | 011 | 0 | x11 | Pass | 58 | 167/8/0 | No/No | N/A |

All configurations ran on Windows. The capability column indicates that the executable returned the expected -311 for the disabled feature. The script required OK for 7 specified internal Runtime tests in every configuration. The pass/skip figures cover direct runtime runs only and exclude core and host tests.

The 7 skips for C07 comprise 2 optional real-window tests and 5 POSIX-only tests. Excluding graphics, debug or files or setting E=0 also skips corresponding public API, permitted-word and related tests. Each configuration's runtime log names all skipped tests.

Common checks include build, `zig build test`, presence or absence of the 58 words and DBG/EXEC-LIMITED, and direct runtime execution. E=1 adds cancellation and public Forth ABI checks (submission, success, result copying, retry after SHORT, nonconsumption, expired IDs, release and combined clock waits). With debug=true and E=1, an infinite loop with budget 20 returns -280, worker cancellation in the same process yields state 5 and the next computation with budget 0 returns 42 with ior=0. Both kind=2 with files=false and kind=5 with graphics=false must return `-311 0 0`.

Each configuration runs the existing internal Runtime tests imported by `src/runtime_test.zig` for Clock/Deadline, Wake, Cancellation, ResourceTable and owner termination. E=0 legitimately skips public API tests. A source check confirms that the infrastructure tests in `src/tests/runtime_base_test.zig` and `host_runtime.zig` have no EXTENSION-dependent skips. The absence of public words alone cannot establish how much internal code remains in the executable.

## 4. Evidence and additional checks

Per-configuration stdout and stderr go to `.work/task-public-matrix/Cxx-*.log`, completed configurations to `results.json` and commands to `commands.json`. Before review the build/test logs were 0 bytes. Success then meant a cached exit code of 0, which cannot demonstrate fresh compilation or execution. The revised script records `--summary all`. Check the JSON alongside process exit codes. For directly executed runtime tests, check `Cxx-runtime.log` for passes, skips and failures.

| Check | Result |
|---|---|
| Windows matrix before review | Exit code 0 for all 17 configurations. Build/test used the cache |
| Python syntax check | Passed |
| `python scripts/check-docs.py` | Passed with 0 findings |
| git diff --check | Passed |
| macOS cross-compilation | All 17 configurations C00–C16 compiled for aarch64-macos with exit code 0. No execution on the target OS |

The macOS command below compiled the executable, core/host/runtime test binaries and freestanding boundary with the same features as all 17 Windows rows. Every planned configuration compiled. Records are in `.work/task-public-matrix/aarch64-macos/results.json`, `commands.json`, `Cxx-compile.log` and `Cxx-build.log`.

```powershell
python tests/scripts/verify-task-public-matrix.py --build-only --target aarch64-macos
```

The initial documentation check detected 2 mismatches in heading and code block counts between the English and Japanese guides. Aligning the English examples with the Japanese structure brought the count to 0 on recheck. These tests found no product defects.


### Review follow-up

All 6 comments were considered valid. The E=0 check retained its scope. Section 5 and both language editions of the guide now specify that it checks only for absent words in the default search order and list the outstanding checks for HELP, saved images and related items.

Added `--fresh-cache` to select new `.work/fresh-*/.zig-global-cache` and `.zig-cache` directories on each invocation. `ZIG_GLOBAL_CACHE_DIR` sets the global cache and `--cache-dir` sets the local one. All 17 configurations in 1 run share initially empty caches. Common dependencies or identical test artifacts may be reused within the run, so some steps in individual rows may still use cached results. Recording `--summary all` and command exit codes distinguishes compilation and execution from cached steps. No speed or duration totals or comparisons were made.

The first fresh-cache run exited with code 1 at the start of the C00 build because Zig 0.17.1 rejected `--global-cache-dir`. After switching to an environment variable, all configurations ran again with another fresh cache.

Each results.json row now includes platform.platform(), OS, arch, zig version output, Python version, DISPLAY/WAYLAND_DISPLAY/TERM, isatty() for the parent process's stdin/stdout/stderr and cache paths. TTY status cannot establish whether a child process passed real-terminal tests. The script parses `N passed; M skipped; K failed` from runtime logs, records each count and rejects missing results and failures. Build-only rows use null runtime counts to distinguish them from outstanding runs.

For kind=2 with files enabled, `public many wait preserves inputs on Ctrl-C equivalent and combines IO reasons` must report OK. For kind=5 with graphics enabled and native backend support, `public paint many validates arguments, backend, lifetime and simultaneous events` must report OK. The first checks acceptance and combined readable/writable results using injected I/O. The second checks acceptance, pending and completion using synthetic paint state. Real files and windows require separate integration tests. The second test's acceptance branch requires graphics and `host_window.available`, so its acceptance count excludes Linux C16. All E=1 configurations also require kind=5 without a window to return `-311 0 0`. This requires rejection of unsupported paint in Linux C16 as well. Linux results were pending handoff at that point.

Aligned prerequisites, instructions for saving stderr and exit codes, and explanations of full results.json replacement in both languages. Corrected the path to `src/tests/runtime_base_test.zig` as well.


All 17 configurations C00–C16 passed the fresh-cache rerun with script exit code 0. The following command ran from PowerShell.

```powershell
python tests/scripts/verify-task-public-matrix.py --fresh-cache > .work/task-public-windows-fresh.log 2>&1
$LASTEXITCODE
```

The environment was Windows-11-10.0.26300-SP0, AMD64, Zig 0.17.1 and Python 3.14.3. DISPLAY/WAYLAND_DISPLAY were unset, TERM was dumb, and isatty was false for the parent process's stdin/stdout/stderr. The fresh caches were under `.work/fresh-3da6b62271094a87aac982aeb779c417/` in `.zig-global-cache` and `.zig-cache`. All 17 completed rows and 132 recorded commands had exit code 0. Runtime counts matched the logs for every row. The C00 test log recorded successful compile and run steps for core, host and runtime, providing evidence missing from the empty pre-review logs. No evaluation or aggregation used Zig's automatic duration or MaxRSS figures.

| Configuration | Runtime passed/skipped/failed (fresh-cache rerun) |
|---|---|
| C00 | 148/25/0 |
| C01 | 165/8/0 |
| C02 | 151/24/0 |
| C03 | 168/7/0 |
| C04 | 148/25/0 |
| C05 | 165/8/0 |
| C06 | 151/24/0 |
| C07 | 168/7/0 |
| C08 | 164/9/0 |
| C09 | 164/9/0 |
| C10 | 166/9/0 |
| C11 | 163/10/0 |
| C12 | 148/25/0 |
| C13 | 151/24/0 |
| C14 | 167/8/0 |
| C15 | 167/8/0 |
| C16 | 167/8/0 |

Runtime counts on the fresh-cache run matched the pre-review table in section 3. Every test/build log includes a Build Summary. All 11 E=1 configurations rejected paint without a window. The controlled enabled-I/O test passed in C01/C03/C05/C07/C08/C14/C15/C16 and controlled paint acceptance passed in C03/C07/C10/C14/C15/C16. Windows C16 results apply only to Windows. The macOS cross-compilation result stands from before review. The revised script was not rerun for that target.

Python syntax checks, `python scripts/check-docs.py` (0 findings) and `git diff --check` also passed. Added `--fresh-cache` to the Linux handoff command.

## 5. Outstanding work and plan limitations

- Linux execution was pending at this stage and was completed later. At the user's request, hand off to Claude on another machine. Windows results apply only to Windows.
- Task 1383 covers physical macOS hardware. This task covers cross-compilation only.
- This matrix left several integration checks for acceptance. These cover simultaneous real input, I/O and paint in C03/C07/C10, real audio with cancellation and termination in C05/C07/C10, physical displays in C02/C06/C13, and terminal/display integration with the Linux backend without X11 in C16. (On 2027-01-01, the user's visual and listening checks passed on 7 macOS configurations excluding C16 and 8 Linux configurations including C16. C16 used a Tk window. On Windows the user successfully tested sound and task cancellation and termination in C05, simultaneous waits of 5 kinds and shutdown with audio, display and tasks still active in C07, paint and tasks in C10, display in C13 and the bouncing ball in C06. The user chose to omit repeated operations covering all of C02 and C03, display in C06, audio and tasks in C07 and audio in C10. See tque 4683.) Existing simulated or controlled tests and successful builds cannot substitute for these checks. The configurations themselves ran. These were outstanding hardware integration items within the planned rows.
- Real-terminal Ctrl+C, physical display presentation and system-wide checks for remaining threads, devices and child processes were pending and later completed. Optional real-window tests were disabled, so their skips do not count as passes.
- Acceptance of deadlines for maximum queue time, result publication, cancellation, collection and related operations was pending and later completed. The procedure fixes configuration, use case and input conditions, records submission, start, termination and collection times, then compares them with the usage criteria. Timing measurements were prohibited in this task and reserved for separately authorized acceptance work.
- In 1381, the E=0 check covered only `[DEFINED]` in the default search order. Task 1400 added checks for the dictionary table independent of search order, TASK-specific HELP entries, exclusion of additional builtins and direct Ops in saved images, and dictionary preservation on rejection. See [TASK_CONTROL_CONFIG_MATRIX.md](../validation/TASK_CONTROL_CONFIG_MATRIX.md) for configuration conditions and the [1400 record](TASK_CONTROL_IMPL_1400.md) for results and limits. This provides no blanket guarantee of compatibility for saved images. Task 1390 checked generated code size for normal loops. Performance and measurement of the additional 128 MiB also fall outside this test.

## 6. Linux x86_64 handoff

Supply the same script as in both language editions of the guide. Prepare Zig 0.17.1, Python 3 and sources including the 1381 changes, then run from the Linux repository root.

```sh
zig version
python3 --version
uname -sm
mkdir -p .work
python3 tests/scripts/verify-task-public-matrix.py --fresh-cache > .work/task-public-linux.log 2>&1
printf '%s\n' "$?"
cat .work/task-public-linux.log
cat .work/task-public-matrix/results.json
```

Check for exit code 0, 17 rows C00–C16, successful tests/builds in each row, presence or absence of public words, runtime infrastructure tests and the breakdown of skips. On failure report the affected row and the log referenced by `commands.json`. A sample retry is `python3 tests/scripts/verify-task-public-matrix.py --configs C08 C11 C12 C16`. Preserve the complete run's logs and JSON before rerunning. Each invocation resets results.json to an empty array, so a --configs retry leaves only selected completed rows. Record the initial failure separately from the successful run after correction.

C16 sets x11=false and gives no guarantee of a usable physical display. Document the available environment for separate Linux backend and terminal integration tests. Collect logs, JSON, environment details and reasons for skipped and pending checks, then update the Linux section here. The added check requires `-311 0 0` for windowless kind=5 on Linux C16. Linux execution was pending and later completed. Linux timing measurements are also outside this assignment.

### 6.1 Linux x86_64 results (2026-11-24)

Ran `verify-task-public-matrix.py --fresh-cache` from the procedure above on the Linux machine (`ssh fuk@192.168.12.12`, repository `/home/fuk/source/zig/ForthSigma`) against sources with the 1380 and 1381 changes. All 17 configurations C00–C16 passed with exit code 0. This run included the C16 windowless kind=5 check.

| Item | Value |
|---|---|
| platform | Linux-7.0.0-43-generic-x86_64-with-glibc2.43 |
| Zig / Python | 0.17.1 / 3.14.4 |
| DISPLAY, WAYLAND_DISPLAY, TERM | Unset (noninteractive execution over ssh) |
| Caches | Fresh .zig-global-cache and .zig-cache (fresh_cache=true) |
| results.json | 17 rows, all passed |

The same machine also passed `zig build runtime-test`, `zig build test`, `zig build test -Ddebug=false`, `zig build`, `tests/scripts/verify-task-examples.py` (15 groups) and `tests/scripts/check-task-public.fs`. Checks involving a terminal and display were outside this run.

## 7. Working tree

No commits, tags, branch creation, pushes or tque changes were made. All artifacts and caches are inside the working tree.

The final `git status --short` output follows.

```text
 M tests/scripts/check-task-public.fs
 M tests/scripts/verify-task-public-matrix.py
?? docs/validation/TASK_CONTROL_CONFIG_TESTING.ja.md
?? docs/validation/TASK_CONTROL_CONFIG_TESTING.md
?? docs/development/TASK_CONTROL_IMPL_1381.md
```

HEAD remained detached at `29f3d03`.
