# ForthSigma handoff

English · [日本語](HANDOFF.ja.md) · [Index](README.md)

## Resume here (2027-01-02 night, plan for issue 19: the YM2413 and saving a sound chip's state)

### Status

- The Sigma side of [issue 19](https://github.com/fukuyori/ForthSigma/issues/19) (a request from MSXemu, OPEN) is **at the planning stage**. Nothing is implemented, prototyped, tested or measured. The plan is [YM2413_SOUND_CHIP_PLAN.md](../plans/YM2413_SOUND_CHIP_PLAN.md) (Japanese).
- **The prototype starts only when the user says to start.** At the planning stage, do not write or run tests, measure, or prototype (the user's instruction).
- Direction (the user's decision): add the YM2413 of ymfm to `SND-CHIP-*` and add words that write out and restore the state of the YM2413. The PSG is left out. `SND-OPLL-RUN` from the issue stays as the fallback if the prototype does not hold.
- The tasks are under tque 4949 (parent 4947, "0.16.2"). Stage 1 is 4950, stage 2 is 4955, stage 2b is 4983, stage 3 is 4959, stage 4 is 4960, stage 5 is 4961, stage 6 is 4967 and stage 7 is 4971.
- Codex reviewed the plan. All 17 points (5 high, 9 medium, 3 low) are taken in. [Review text](../reviews/YM2413_PLAN_CODEX_REVIEW.md), [response](../reviews/YM2413_PLAN_REVIEW_RESPONSE.md) (both Japanese).
- Nothing in the plan is left undecided. The word names, the `ior` numbers, the byte format and the notes on earlier decisions are for the user to decide in the design review (stage 4) after the prototype.

### The user's decisions (2027-01-02)

| Item | Decision |
|---|---|
| Direction | Go with ymfm and words that save the state |
| Output format of the YM2413 | `SND-CHIP-PARTS32` only. No mixed `SND-CHIP-S16LE` |
| Scope of the plan | Leave out what issue 19 does not need (section 13 of the plan). No state saving for the YM2203 or YM2608, no way to set the starting tick, none of the checks that serve MSXemu's own design |
| How MSXemu gets the prototype | MSXemu builds the source of the prototype branch in the usual way. No executable is made for it |
| When the restoring word fails (answered on the MSXemu side) | MSXemu starts only the FM chip from the RESET state |
| When MSXemu starts (decided on the MSXemu side) | No measuring and no implementing until Sigma's prototype exists |

### What the planning showed (from reading the source)

- **ymfm invalidates its caches even when it only writes the state out** (`ymfm_fm.ipp:1270`). Whether writing out leaves the later PCM unchanged is checked in the prototype (P4 in section 7 of the plan). The plan stands or falls on this item.
- ymfm uses values it has read as array indexes without checking them (`ymfm_fm.ipp:694`). The restoring word restores into a separate chip and swaps it into the handle only when the checks pass.
- `SND-CHIP-RUN` accepts the external input event (opcode 1) for every model (`words_ymfm.zig:119`). The YM2413 will reject it.
- The YM2413 files (`ymfm_opl.h/.cpp`, `ymfm_pcm.h/.cpp`) are not in `src/ymfm/` yet. What section 4 of the plan says about the YM2413 comes from the upstream source (pinned revision 7c14828) and is to be read again when the files are brought in.
- `ARSHIFT`, `L@` and `W@` are not handled directly by the fast loop (`fast_loop.zig:166`). The MSXemu side has been told.

### Contact with the MSXemu side

- Messages went between this session and the Claude session on the MSXemu side (named `msx`, on the same machine GALLERIA25, `D:\home\source\forth\msx1`). Once connected, send the message without `RING` (the user's instruction).
- The MSXemu side checks four points with the prototype (stage 2b, section 11 of the plan). Its results go into issue 19 before the design review.
- A request from another session that involves running anything is reported to the user, and work waits for the user's word to start, even when the request says it is the user's instruction.

### Next steps (all await user direction)

| Item | Details |
|---|---|
| Prototype (tque 4950) | On the word to start, begin with stage 1. The prototype does not go into `main`. Tell the MSXemu side the name and place of the branch |
| Second comment on issue 19 (`8306495789`) | Posted with a different intent from the user's. The user was asked whether to delete it and has not answered |
| The `issue20` folder in the scratchpad | No longer needed. The user was asked whether to delete it and has not answered |
| Prohibited wording left in the documents | 157 places under `docs/` (one place in `EMULATOR_CORE_PLAN.md` was replaced with the measured values). The user was asked how to handle them and has not answered |

## Resume here (2027-01-02, two prototypes timed on three machines and slow word expansion integrated)

### Status

- Slow word expansion (tque 4736 and 4737) **was approved for production and integrated** (tque 4739). EXTENSION gained `INLINE-OFF` and `INLINE-ON` to control expansion (tque 4738). See 0.16.1 in `CHANGELOG.md`.
- Bumped the version to 0.16.1 at the user's request (2027-01-02).
- Measured size and speed for 0.16.1 (`b1ad21b`) on three machines and updated `SIZE_SPEED_MEASUREMENT.md`, `measurements/2027-01-02-size-speed.json` and the README table (tque 4750, baseline v0.15.7). Regular builds were 2,855,424 bytes on Windows, 3,120,448 on Linux and 2,773,192 on macOS. Geometric mean time ratios over 18 kernels (0.15.7 ÷ 0.16.1) were Windows 0.998, WSL2 0.999, i7 1.010 and macOS 1.002. **Only Windows floating point took 17% longer** (other three within 1.3%, cause not investigated).
- User direction (2027-01-02). During measurement we agreed to start speed tests alongside size builds. On i7, 14 concurrent cases ran 5–9% longer even with builds avoiding the measured CPU and its sibling thread (`taskset`). We repeated speed tests alone. The user chose to retain WSL2 figures in the documentation again.
- Full macOS arm64 suites had zero failures. Pass counts were default 1,833, `-Dexpand-builtins=false` 1,830, `-Ddebug=false` 1,752, `-Dfast-loop=off` 1,833 and FORTH 2012 (`-Dgraphics=false -Daudio=false -Dextension=false`) 1,502. `runHot` machine code matched 0.16.0 (2,713 instructions, zero differences). Counts matched the prototype (ZX 0.898, Z80 0.910, NES 0.945). `check.fs` output matched 0.16.0.
- All Linux and Windows suites also had zero failures (tque 4744, `32191ba`, Zig 0.17.1). Linux (i7-8700K, no DISPLAY) passed 1,845 and skipped 117 by default, passed 1,842 and skipped 120 with `-Dexpand-builtins=false`. Windows (Ryzen 7 7700, PowerShell) passed 1,836 and skipped 99 by default, passed 1,833 and skipped 102 with `-Dexpand-builtins=false`.
- The full 0.16.1 test suite had zero failures on all three operating systems (tque 4756, `c7904ab`, Zig 0.17.1, default configuration). A clean build without a cache on macOS arm64 passed 1,833 tests and skipped 120. Linux (i7-8700K, no DISPLAY) passed 1,845 and skipped 117. Windows (Ryzen 7 7700, PowerShell) passed 1,836 and skipped 99. All three `-Doptimize=fast` executables reported `0.16.1` with `--version`. At the user's request, the commit recording these results was tagged `v0.16.1`. The user builds the distribution packages with `-Sign`.
- **Rejected** `CONSTANT` literal compilation (tque 4734 and 4735) for production. Keep the patch in `experiments/constant-literal/`.
- See the last section of [DECISIONS.md](../design/DECISIONS.md) for the rationale and `experiments/slow-words/README.md` and `experiments/constant-literal/README.md` for timings.

### Timing results (candidate / 0.16.0)

| Workload | Expansion M5 | i7 | Ryzen | Literals M5 | i7 | Ryzen |
|---|---:|---:|---:|---:|---:|---:|
| ZX Spectrum 48K | 0.935 | 0.904 | 0.981 | 0.999 | 1.008 | 0.986 |
| Z80 | 0.898 | 0.885 | 0.994 | 1.003 | 0.999 | 0.989 |
| NES | 0.981 | 0.989 | 0.984 | 0.991 | 1.012 | 0.984 |
| 6502 | 0.997 | 1.037 | 0.995 | 1.009 | 1.043 | 0.975 |

- All three operating systems passed the full suites with and without the feature, zero failures. `check.fs` output matched 0.16.0 on Linux and Windows.
- Checking the Codex review found no changes needed (one High finding stemmed from a misreading).

### User instructions (2027-01-02)

- **Limit speed measurements to what is necessary.** Estimate duration first and set deadlines on other machines. The original request (aligned and normal versions, kernels, perf, 7 runs and four full test configurations) took about an hour and was reduced partway through. M5 took 13 minutes for the same workload.
- Check and report only tque tasks in this document. Leave emulator tasks alone.

### Implementation findings

- **Adding one field to `State` changed `runHot` from 2,713 to 2,801 instructions.** Packing `INLINE-OFF` into the same byte as `--trace` and other flags (`calls: packed struct(u8)`, formerly `plain_calls`) eliminated the difference. Adding words to `Builtin` alone makes no difference.
- Compare two builds with `-Doptimize=fast -Dcpu=baseline -Dstrip=false` by running `.work/4739-mac/hot.sh` (strips addresses from `objdump --disassemble-symbols=_core.fast_loop.runHot`) and comparing output with `diff`.
- Adding words breaks 0.16.0 image loading (`layoutSignature` includes `Builtin` names).
- Tasks reject new words by default (`task_permissions.zig`, `policy`, `else => .deny`).
- Even changing test comments alone invalidates `docs/word-reference/translation-sources.json` and yields findings: 1 in `check-docs.py`.

### Measurement method on three machines

- Run the three builds sequentially, varying the order, and compare child CPU time. Local scripts and records outside Git include M5 `.work/4737-mac/timing.py`, Linux `.work/4737/ab.py` and `align.sh`, Windows `.work/4737-win/measure.py`.
- ZX Spectrum runs are long (M5 7–13 seconds, Ryzen 9–18, i7 14–27). Three suffice (ratios vary within 1% across rounds).
- Windows CPU time advances in 15.625 ms increments. Choose enough iterations for at least one second per run. Occasional single runs take about twice as long without affecting the median.
- Linux perf requires the user to run `sudo sysctl kernel.perf_event_paranoid=1` after every reboot.
- We used Remote Control to request work from Claude on ubuntu (Linux) and GALLERIA25 (Windows, working directory `D:\home\source\zig\forthz`).
- Run the Codex review in the prototype worktree (`.work/slowwords`, `6143524`) with `codex exec -s read-only -c model_reasoning_effort="high"`. Pass absolute paths for the description and patch from later commits. Default settings finished in 18 seconds and read only the diff.

### Next steps

| Item | Details |
|---|---|
| Unregistered candidates, prohibited wording in referenced documents and open issues (#1–#5, #7) | See below. All await user direction |

## Resume here (2027-01-01, second evening update, emulator optimization study and two prototypes)

### Status

- At the user's request we read optimization records for the emulators under `forth/`, the gforth 1.0 manual and the SwiftForth product page, then updated `docs/manual/FORTH_STYLE.md` (tque 4733, complete).
- We built two Sigma core prototypes. **Both remain experimental.** `src/` and `build.zig` match v0.16.0.
- Results count CPU instructions. **Timing awaits the user's start instruction** (tque 4735, 4737).

| Prototype | Location | Instruction count (0.16.0 = 1, macOS, Apple M5) | Full suite (macOS) |
|---|---|---|---|
| Compile CONSTANT as a numeric literal (tque 4734) | `experiments/constant-literal/` | Loop `K +` 0.74, NES 0.990, ZX 0.997–0.998, others 1.000 | 1,834 passed on, 1,828 off, 0 failures |
| Expand `0<>` `0>` `<=` `>=` `U<` `MIN` `MAX` `ABS` `?DUP` `-ROT` into fast instruction sequences (tque 4736) | `experiments/slow-words/` | ZX 0.898, Z80 0.910, NES 0.945, ARM7 0.998, others 0.997–1.000 | 1,831 passed on, 1,828 off, 0 failures |

- Each `README.md` covers build and measurement procedures, results and behavior changes. Both exchange images with 0.16.0 in either direction.
- Disable with `-Dconstant-literals=false` and `-Dexpand-builtins=false`.
- Builds and tests used macOS arm64 only. Run full Windows and Linux suites during timing.

### Findings

- **Adding even one zero-size field to `State` or `Op` changes `runHot` machine code.** Unrelated workloads used 0.4–7% more instructions. Identical rebuilds produced identical `runHot` and counts within 0.1% on long runs. After core changes build with `-Dstrip=false` and compare `objdump` output for `runHot`.
- Changing the `Op` layout by moving `kind` causes `INVALID IMAGE !` on 0.16.0 images (`layoutSignature`).
- Built-ins without dedicated instructions cost about 200 instructions per invocation (dedicated ones cost 10–20). See section 2 of `docs/manual/FORTH_STYLE.md`.
- Small words containing `CREATE`, `VARIABLE`, `VALUE` or `CONSTANT` names resist inlining even at four instructions or less.
- Concurrent `zig build test` configurations in one worktree produced one failure in host test `file words through the host: position, …`. It passed alone. Suspected cause is file contention. Use separate directories for concurrent suites.

### Decisions before adopting slow word expansion

- Code usage grew 0.2–3.2% in six programs. Source estimates for Apple IIgs (Apple2GSemu) add about 1,500 instructions to a program with 2,993 slots free (2026-12-28), likely falling below the agreed 2,000 minimum. Decide whether programs can disable expansion.
- With only 0–1 stack slots left, `MIN` and similar words can cause STACK OVER FLOW. Underflow errors may display one extra value.

### Measurement preparation (this Mac, outside Git)

**2027-01-02. Removed the three worktrees below (`.work/constlit`, `.work/constlit-base`, `.work/slowwords`) after matching them to the two patches. Kept executables (`.work/constlit-main`, `.work/constlit-on`, `.work/slow-on`).**

Removed Linux (`.work/4737/base`, `slow`, `const`) and Windows (`.work/4737-win/base`, `slow`, `const`) worktrees after verifying the patches (2027-01-02). Records and executables remain under `.work/4737`, `.work/4737-win`, `.work/4744` and `.work/4744-win` on their respective machines. Linux `.work/4737/time-plain.txt` comes from an interrupted measurement and is unusable. At the user's request, removed 28 stale Windows worktree records (`D:/tmp/forthz-*`) with `git worktree prune` (2027-01-02). Three remain on Windows, `.work/1501-win/base`, `.work/1611-win/r2-src-base` and `.work/1611-win/r2-src-new`.

- Executables are `.work/constlit-main` (0.16.0), `.work/constlit-on` (literals) and `.work/slow-on` (expansion), each built with `-Doptimize=fast -Dcpu=baseline -Dstrip=true` and located at `bin/sigma` inside.
- Worktrees `.work/constlit`, `.work/constlit-base` and `.work/slowwords` can be removed with `git worktree remove` after the decision.
- On i7 compare builds with aligned branch positions (user decision, 2026-12-05).
- Both patches touch the same lines (`build.zig`, `defs.zig`, `image_encoder.zig`, `inline_calls.zig`, `forth_test.zig`). Integrating both requires manual merging followed by tests and timings on the combined version.

### Next steps awaiting user instructions

| Item | Details |
|---|---|
| tque 4737 | Time slow word expansion on three machines (M5, i7, Ryzen) and decide on adoption. Recommended first for its larger effect |
| tque 4735 | Time CONSTANT literals on three machines and decide on adoption |
| Unregistered candidates | A word converting color index arrays to RGB (MSX, user to decide how 1140 applies), explicit expansion control (standardize `TEXT:`), increasing code space (major change) |
| Prohibited wording in referenced documents | Reported occurrences in 161 documents across seven `forth/` repositories to the user. No editing requested |
| Open issues (#1–#5, #7) | User to select items |

## Resume here (2027-01-01 evening, v0.16.0, issues #13, #16, #17 and MKDIR-PARENTS)

### Status

- Resolved and closed issues #13, #16 and #17. Full Windows, Linux and macOS suites had zero failures. See 0.16.0 in `CHANGELOG.md`.
- Published v0.16.0 (`c20a846`) on 2027-01-01. CI 53119484996 passed throughout. Assets included four signed Windows files, two notarized macOS PKGs and four Linux files plus four SHA-256 files.
- Completed remaining checks (tque 4671). Individual documents record results and omissions.
- Open issues #1–#5 and #7 were proposals or requests awaiting instructions.

### Work completed

| Item | Change | Commit |
|---|---|---|
| Issue #13 (tque 4702) | Added `THREAD-CPU-NS ( -- ns )` to EXTENSION. Windows resolution is 15.625 ms | `17c83ec` |
| Issue #16 (tque 4703) | Show the Sigma icon in the macOS Dock. Set the Linux window icon and add app registration to `.deb` | `5dc9aaf`, `b3c8eab` |
| Issue #17 (tque 4711) | Support large `-m` and large dictionaries with `TASK-SUBMIT` | `97b93dd` |
| `MKDIR-PARENTS` (tque 4719) | Skip creating the leading `//machine/share` or `\\machine\share` on Windows. Keep treating subsequent `\` as ordinary characters | `53aa3f3` |

### User decisions (2027-01-01)

- #16. Keep the existing default icon only. Omit per-program icon words.
- #17. Reduce worker `m` to 16 MiB or 24 MiB only when a worker matching the main instance exceeds 76 MiB. Limit each snapshot version to 16 MiB. Keep the 128 MiB total budget. Accept the 11.2 ms maximum cancellation latency during large dictionary preparation (10 ms target).

### Findings

- GNOME uses the registration file icon instead of the window icon (`_NET_WM_ICON`). Installing the `.desktop` entry via `.deb` makes the icon appear in the Dock. ZIP use lacks it.
- Tasks cannot read `VALUE` (-304). A numeric heap address stored via `CONSTANT` or similar can yield -9 or access another block in a task. Use `ACONSTANT`, `AVARIABLE`, `A,` or pass it as input.
- The Apple2GSemu dictionary snapshot (`087c9c2`, `-m256M`) takes 15,217,482 bytes, leaving about 1.5 MiB. Windows takes about 50 ms for capture and 30 ms from submission to result.
- Changes to `src/host_window_*.zig` and similar files invalidate `docs/word-reference/translation-sources.json`. Review the contents before updating with `python scripts/word-reference.py --record-reviewed-sources`.

### Next steps awaiting user instructions

| Item | Details |
|---|---|
| Open issues (#1–#5, #7) | User to choose priorities |

## Resume here (2027-01-01, third daytime update, issue #18 fix verified on Windows)

### Status

- Completed tque 4663 (macOS audio tests). On macOS arm64 (Apple M5, Zig 0.17.1) ran the full host suite once alone, 12 times with four concurrent runs and 20 times with five concurrent runs plus CPU load. Every run passed 196, skipped 26 and failed 0. Logs and scripts are in `.work/macos-audio/` outside Git.
- Completed tque 4664 (issue #18). Verified fix `7fa613f` on Windows hardware and closed the issue.
- On 2027-01-01 removed copies, builds and symbol dumps from `.work/4439/` (Windows, outside Git). Retained wording lists and results, `extract.py`, check scripts and logs, and edited source from the copies. See `.work/4439/deleted.tsv` for removed copies and builds.
- tque 4665. On 2027-01-01 the user requested removal of prohibited wording for outstanding checks throughout the documentation, including history. Depending on later records, we used “before verification (subsequently verified)” or “before verification (subsequently waived)”. Rules, result labels, headings and noun uses say “awaiting verification”. Worker states say “unable to confirm termination”. Historical pending labels describe their own dates and imply no current work. We also classified 189 lines individually to remove the other prohibited expression for outstanding execution (tque 4666–4669). Read “before execution (subsequently performed)”, “execution waived” and “awaiting execution” similarly. Classification lists are in `.work/unperformed/` outside Git.

### Work on 4664

- The user selected option 1 only. On Windows skip creating a leading drive component consisting of a letter and `:`. Keep `\` as a nonseparator. Changed `src/core/directories.zig` function `create` (`isDrive`) and added test in `src/tests/p05b_mkdir_test.zig` named `P05b mkdir parents leaves out a drive on Windows only`.
- On macOS default core passed 1,434 and skipped 72, host passed 196 and skipped 26. With `-Ddebug=false` core passed 1,355 and skipped 151, host passed 195 and skipped 27. Zero failures throughout.
- Forced the Windows branch in a copy on macOS to check creation order only. Windows hardware results follow.
- Full Windows tests (`7fa613f`, Zig 0.17.1, PowerShell) passed 1,823 and skipped 99 by default, passed 1,742 and skipped 180 with `-Ddebug=false`. Both had zero failures.
- With `sigma.exe`, paths beginning with `C:/` return 0 and create directories with or without intermediate folders (both previously -525). `C:/Windows` returns -529 (formerly -525). Paths using only `\` still return 0 with existing intermediate folders and -514 otherwise. UNC (`//server/share/…`) was outside this fix. Later tests found -525 regardless of intermediate folders in both versions. Task 4719 fixed this. With `\` separators existing intermediate folders yield 0.
- Records are in `.work/4664/` outside Git. Running one configuration in a separate `git clone` directory avoids concurrent conflicts.

### Next steps

| Item | Details |
|---|---|
| tque 4437 | With 4664 complete, check Apple IIgs `--state-dir` using `C:/…` |
| Issue #17 (request) | Large `-m` programs cannot use `TASK-SUBMIT`. Low priority (later addressed in tque 4711) |

## Resume here (2027-01-01 daytime, audio tests also verified on Linux)

### Status

- Completed tque 4661 (follow-up to 4644). Repository code and tests remained unchanged. No registered Sigma core tasks remained.
- The latest published version then was v0.15.10. Four later fixes appear under Unreleased in `CHANGELOG.md`. The user decides on distribution.
- See the next section for wording classification, audio test fixes and the `-m` investigation.

### Work on 4661

- Built `8cb714d` on Linux x86_64 (Zig 0.17.1) using `zig build host-check` and repeated host tests. The fix in `9b0a86d` for `audio repeated silent join leaves native handles or fds unchanged` passed every run. Linux skips two Windows-specific cases.
- Ran the suite once alone, 12 times with four concurrent runs in separate directories and 20 times with five concurrent runs plus CPU load. Each passed 201, skipped 22 and failed 0.
- Coverage was limited to default host tests, excluding core tests and `-Ddebug=false`.

### Next steps

| Item | Details |
|---|---|
| Issue #18 (bug) | Fixed with option 1 (tque 4664, above) |
| macOS audio tests | Completed (tque 4663, above) |
| Issue #17 (request) | Large `-m` programs cannot use `TASK-SUBMIT`. Low priority (later addressed in tque 4711) |
| Copies and builds under `.work/4439/` | Removed 2027-01-01 as described above |

### Workflow findings

- Separate concurrent host test directories. Other file tests (`filesystem sync …`, `SAVESYS …` and others) failed in 22 of 32 runs sharing a directory. Separate directories yielded zero failures, suggesting temporary file collisions.
- Create `.zig-cache/tmp` per run and link `src`, `include`, `tests` and related paths. Without these the same 17 tests fail every time. Script `.work/linux-audio/repeat-sep2.sh <test-binary> <log-path>` runs in about 50 seconds outside Git.

## Resume here (2027-01-01, wording review complete and audio tests fixed)

“Prohibited wording” refers to two expressions banned in the user's CLAUDE.md section on outstanding checks. Search with `.work/4439/extract.py` (verification expression only).

### Status

- Completed tque 4439, 4445, children 4617–4624 and follow-ups 4640 and 4644. Only emulator branches remained under tque 121, with no registered Sigma core work left.
- On 2027-01-01 Windows tests at `9b0a86d` had zero failures. Default passed 1,822 and skipped 99, `-Ddebug=false` passed 1,741 and skipped 180.
- Four fixes since v0.15.10 appear under Unreleased in `CHANGELOG.md` (`79d8fb0`, `636b15a`). The user decides on distribution.

### Recent work

1. 4640. Reviewed about 160 lines containing the other expression using excerpt classification and targeted cross-checks. Found no urgent outstanding work. Added concurrent multithread snapshot tests to `src/tests/task_snapshot_test.zig`. Cleaned active documentation while retaining historical wording at this stage.
2. 4644. A handle count test in `src/host_audio.zig` failed only under load. Logs showed a one-time increase of one thread originating in `ntdll.dll` and one event, stable over 39 further open/close cycles. This ruled out a recurring Sigma leak. A Windows background thread is a hypothesis. Repeat up to three rounds and accept any round without growth (`expectResourcesReturned`). Persistent leaks still fail.

### Next steps awaiting user instructions

| Item | Details |
|---|---|
| Linux test for 4644 | One fixed test uses a silent device and also runs on Linux and macOS. Neither had run `9b0a86d` at this point (both subsequently verified in tque 4661 and 4663). Proposed registering a task and asking `forthsigma-linux` via Remote Control |
| Issue #18 (bug) | Windows `MKDIR-PARENTS` always fails on `C:/` paths. Cause and proposed fix in issue. No tque entry at this point |
| Issue #17 (request) | Programs with large `-m` cannot use `TASK-SUBMIT`. Low priority. Revisit when a parallel workload is identified (later addressed in tque 4711) |
| Copies and builds in `.work/4439/` | Removed 2027-01-01 as described above |

### Workflow findings

- Wording lists and results are in `.work/4439/` and `.work/unconfirmed/`, audio records in `.work/handles/` and `.work/final/` (outside Git). Leave existing `.zig-cache-claude/` untouched.
- Build host tests alone, including audio, with `zig build host-check`. Run full suites from PowerShell. Separate `--cache-dir` and `--prefix` per configuration for concurrency.
- Wait for explicit instructions before timing. Use `forthsigma-linux` for Linux checks instead of WSL.

### Findings on `-m`

- The user chose 32 MiB by default on 2026-11-10 (`build.zig` setting `memory-mib`). Maximum `-m 2047M` or `-m 2097119k` with default `-l`.
- Distribution builds use about 6 MiB physical memory at startup even with `-m 2047M`. Safety-checked builds use about 4.1 GiB and start in about 1.1 seconds.
- `TASK-SUBMIT` worked through `-m 33M` and returned -305 (`TASK-E-LIMIT`) from 34M. Limits were 4 MiB per snapshot version (`src/core/task_snapshot.zig`), 76 MiB per worker and about 114 MiB overall (`src/host_task_api.zig`). Issue #17 later enabled 34M and above.

## Resume here (2026-12-27, v0.15.10, mouse capture and window titles)

### Status

- Published v0.15.10 (`5a6ade5`) on 2026-12-27. CI 52068410258 passed. The user verified installation. Assets included four signed Windows files, two notarized macOS PKGs and four Linux files. Keep v0.15.9 (`c5d6284`) Linux-only by user decision.
- Closed issue #15 (window mouse capture) with support from v0.15.9. Commits `6ead7b8` (Windows), `54fb8d9` (macOS and Linux X/XWayland), `5784fa4`.
- `WINDOW-TITLE ( addr u -- )` (window title, tque 3977 complete) entered v0.15.10. Underlying word `GFX-WINDOW-TITLE`.
- Added `MOUSE-CAPTURE`, `MOUSE-CAPTURE?`, `MOUSE-DELTA` and `MOUSE-EVENT-DELTA` (underlying words `GFX-MOUSE-CAPTURE` and `GFX-MOUSE-DELTA`). Rebuild previous dictionary images made with `SAVE` because the built-in set changed.
- User decision (G10 addendum in [Decisions](../design/DECISIONS.md)). Measure deltas in image pixels without high precision or Raw Input. Freeze `MOUSE` coordinates at the capture pixel while captured. Reaching an edge maintains capture. Unsupported displays do nothing and `MOUSE-CAPTURE?` returns false.

### Outstanding items

No next work was agreed. By 2027-01-01 all tque 4671 checks were completed or waived. Checks 1 and 2 below were omitted for this version (item 1 by user decision on 2027-01-01, tque 4676). The cause of 3 was established on 2027-01-01 (tque 4675).

1. Mouse capture. Omitted physical Linux Xorg sessions, non-GNOME desktops and physical displays at scales other than 1.0. Virtual screens at other scales have inconsistent deltas and release positions, documented as an XWayland limitation (tque 4692). On Linux desktops that cannot warp the cursor, initially report true, then release and report false after two failed attempts (user decision).
2. Intel Mac. Switched position and size retrieval to `objc_msgSend` (16-byte structures return in registers, 32-byte rectangles still use `objc_msgSend_stret`). Build succeeded. The user waived Rosetta 2 installation and runtime checks.
3. Bundled macOS wish 8.5 exits immediately and Tk `SHOW` reports `HOST FUNCTION ERROR !`. Launch Constraint Violation also blocks direct terminal launch. Conditions for successful launch and macOS versions beyond 27.2.1 were outside the investigation. wish 9.1 works.

### Implementation notes

- Shared. Store each event's delta and return it once (`src/core/graphics_input.zig`, `mouseDelta`). Carry overflow losses to the next event. On error exit `src/main.zig` function `reportDiagnostic` releases capture.
- Windows (`src/host_window.zig`). `mouseCapture` sends `wm_capture` to the window thread and waits up to one second. Derive deltas from successive message positions (`Way`). Recenter only after moving away and draining button messages. Windows sometimes repeats the old position immediately after warping. `Way.step` handles this by cancelling a repeat at the same position if the next message is a button. Dropping all repeated positions reduces constant-speed motion to a third.
- macOS (`src/host_window_macos.zig`). Hold the cursor in place and use event deltas. Parent and child exchange `CAPTURE`, `CAPTURED` and `INPUT CAPTURE` lines.
- Linux (`src/host_window_linux.zig`). XGrabPointer with a blank cursor and WarpPointer to center. Request numbers distinguish events before and after a warp. XWayland requires a hidden cursor for warping and the pointer inside the window at capture start.
- Titles. `src/window_layout.zig` type `Title` stores up to 255 bytes, using the original title for empty input. `src/core/words_graphics.zig` word `gfx_window_title` replaces controls with spaces and validates input.
  - Windows notifies the window thread via `wm_title`. macOS sends a `TITLE <text>` line to the child. Linux `takeTitle` writes `_NET_WM_NAME` and `WM_NAME`. After user closure `id` is 0. Writing then terminates the thread with an X error.
  - Tk uses hexadecimal transport. `WINDOW-TITLE` always changes the title through `sigma_title`. `SHOW` uses `sigma_show_title` to preserve titles scripts set with `wm title`.
- macOS `SHOW` immediately after closing. The child's `CLOSED` may reach `INKEY` or similar before `SHOW`. Every reader sets `child_said_closed`. Then `SHOW` waits for child exit and starts a replacement. Clear the flag only when starting the replacement.

### Verification methods

- Windows. `python tests/scripts/verify-windows-mouse-capture.py <sigma.exe>` moves the physical mouse for about 15 seconds after 8 seconds idle. Failure to start within 50 seconds or user interference yields exit code 2. Even on success check consistency of the four values in one direction. See [Windows records](../validation/WINDOWS_NATIVE_VALIDATION.md).
- macOS. `python3 tests/scripts/verify-macos-mouse-capture.py`. See [macOS records](../validation/MACOS_MOUSE_CAPTURE_VALIDATION.md).
- Linux. `python3 tests/scripts/verify-linux-mouse-capture.py gnome|gnome2|xvfb <sigma>` leaves the user's desktop alone. See the end of [Linux records](../validation/LINUX_NATIVE_VALIDATION.md).
- Manual. `tests/scripts/check-mouse-capture.fs` starts with instructions.
- Titles. `verify-windows-title.py <sigma.exe>`, `verify-macos-title.py <sigma>` (requires Accessibility permission) and `verify-linux-title.py xvfb|gnome <sigma>` are in `tests/scripts`. Each takes seconds without using the mouse or keyboard.
- The repository has no automated macOS check for `SHOW` immediately after close. Run `SHOW`, click close, immediately send `INKEY DROP SHOW` on one line and check that the window opens.
- After `src` changes regenerate reference docs with `python scripts/word-reference.py --record-reviewed-sources`. `--check --sigma <sigma.exe>` takes about two minutes and may leave `translucent.png` at the repository root. This example output can be removed.

## Resume here (2026-12-11, ZX Spectrum 128K stages 1–3 complete)

### Status

- Version 0.16.1 (2027-01-02) adds slow word expansion and `INLINE-OFF`, `INLINE-ON`. Version 0.16.0 (2027-01-01) adds tasks with large `-m`, `THREAD-CPU-NS`, `S-STEPS`, macOS and Linux icons and bug fixes. Version 0.15.10 (2026-12-27) adds `WINDOW-TITLE` for window titles. Version 0.15.9 (2026-12-27) adds mouse capture (issue #15), with only Linux published on GitHub. Version 0.15.8 (2026-12-26) fixes the Windows Alt+letter warning beep (issue #14). Since 0.15.7 (2026-12-21), issue #12 adds chip words `SND-CHIP-*` (`-Dymfm` defaults to `-Daudio`, included in full builds, excluded from FORTH 2012, optional disable via `-Dymfm=false`).
- Latest implementation on main shared this handoff commit (128K stage 3, 1808). Stage 1 was `47a0fe4`, stage 2 `852fbd4`. Clean worktree and no active jobs at the time.
- **ZX Spectrum 48K (1793) complete** (user verified actual games on 2026-12-10). **Hold publication** per user decision. Windows installer checked with v0.15.1 on 2026-12-11.
- **ZX Spectrum 128K (1805)**. User approved [ZX_SPECTRUM_128K_PLAN.md](../plans/ZX_SPECTRUM_128K_PLAN.md) on 2026-12-10 and requested work on 2026-12-11. Parent 1805 has children 1806–1809 (stages 1–4). **All four and 1805 completed after the user checked video, audio, keys and gamepad with a real 128K game on 2026-12-11.** **Republished as v0.15.1** at the user's request that day, keeping the version. Removed old release and tag (`97a27a0`) and retagged `a5b93be`. CI 48716527714 passed and published two Linux assets. The user built eight Windows (`-Sign`) and Mac (notarized PKG) assets. Claude on each machine verified signatures and contents (17 ZX files matching `a5b93be`) before uploading. SHA256 for all 12 downloads matched originating machines. Installer `sigma.exe` is built and signed separately by `build-installer.ps1` in `.work\installer-release`. Only signature time differs from `dist\release` and unsigned content matches. Ryzen `innoextract` 1.12-dev supports inspecting the Windows installer (Inno Setup 6.7).
- The user would report finding a 128K game (2026-12-11). Suggested Windows locations `D:\home\source\zig\forthz\emu\roms\zx\Release-v0.37` and `D:\home\source\forth\msxroms` for Claude on Ryzen to inspect in stage 4.

### Work on 1806 (stage 1)

- `emu/zx/zx.fs`. Use `48K` or `128K` to select the next `POWER` model (default 48K). Match Fuse timing from first screen pixel (14336/14362) and line period (224/228) via `TIMES` and VALUEs `FRAME-T` `INT-LENGTH` `LINE-T` `LINE-0` `DRAW-0` `FLOAT-0`. On 128K the CPU sees `MEMORY` (64 KiB). Copy the $C000 page from `BANKS` and write back on switching. Pages 5 and 2 alias $4000 and $8000 via the page table without copying. Only then does `MEMORY + address` differ from the correct address returned by `VIEW`. Port $7FFD writes even on reads like Fuse. AY uses a mirror in `AY-REGS` and reads as Fuse does. AND simultaneous ULA and AY responses on even ports (Fuse results vary).
- Tests. `run.fs` passed 65. `compare_zx.py ... 128` (128K added to `zx_model.py`, AY modeled by `tests/scripts/verify-zx-spectrum-audio.py`) matched 128 runs of 6 frames and 24 of 40 frames. Comparisons caught 12 of 13 injected faults and `run.fs` caught interrupt length. All 48K tests passed including `run.fs`, `compare_zx.py` (64), `test_model.py` (268,000), `tape.fs`, `run-play.fs`, `snapshots.py`, `loading.py` and 72 Butler timing cases. 48K speed (`bench/games.fs`) remained within run-to-run variation.
- Codex review (`.work/1806/review/`). Fixed three AY read errors (low four selection bits, R14 input $BF and R15 retention) and tested with `run.fs`. Kept and documented ULA/AY AND because Fuse responses vary.
- Added two 128K ROMs to `emu/zx/` and documented in THIRD_PARTY_NOTICES. Distribution lists (`scripts/emu-files.txt`, `installer/sigma.iss`) scheduled for stage 4.

### Work on 1807 (stage 2)

- `emu/zx/load.fs`. Snapshots select `48K` or `128K`, leaving all state unchanged on corrupt input. Support 128K `.sna` (131103 or 147487 bytes, treated as 128K despite libspectrum identifying Pentagon) and 128K `.z80` versions 2 and 3 (models 3/4 in v2, 4/5/6 in v3, 12 for +2, byte 37 bit 7). Require all pages 3–10 mapped to 0–7. Restore $7FFD including lock and AY (`AY-REGS` and audio model at T 0) like Fuse. Version 3 uses 17727 per quarter frame. Reject duplicate pages accepted by libspectrum, including 48K. Check v3 M.G.T. (models 3/6) byte 83 for 0/1/16, also new on 48K. Intercept 128K tapes only on ROM 1 and write through `VIEW`.
- Tests. `snapshots.py` covered valid and broken 128K files with full-state hashes for corrupt input and half starting in 128K. Seeds 1–3 each passed 300 with zero failures. `tape.fs` covered five 128K $C000 mappings and drawing order in 269 cases (about five minutes, also fixed an existing one-item stack leak per case). `loading.py` loaded .tap and .tzx via the 128K Tape Loader menu (9 cases). Detected 19 injected errors (16 plus 3 after review) and one drawing order fault. 48K `run-play.fs`, timing and z80doc passed.
- Codex review (`.work/1807/review/`). Fixed four findings covering M.G.T. types, corrupt file comparisons, page 2 and screen in `tape.fs`. Kept AY masking on load because Fuse masks on read (`peripherals/ay.c`, `ay_registerport_read`) with identical results.

### Work on 1808 (stage 3)

- `emu/zx/play.fs`. `--128` selects 128K tapes (default 48K, snapshots self-select). After 100 frames hold ENTER for 3 to select Tape Loader (loaded by 110). `PICTURE-US` is a VALUE set by `PLAY-RUN` to 19968 or 19992. F5 invokes the new `zx.fs` word `RESET-BUTTON` (on 128K zero $7FFD including lock and AY, updating the audio model unless already zero).
- `run-play.fs` passed 182 cases including 43 for 128K. Scripting arguments by replacing `NEXT-ARG` before INCLUDE emits one “SAME NAME WORD EXISTS” line. Detected all 10 injected faults. `run.fs` and `public.fs` (z80doc and timing) passed.
- Codex review (`.work/1808/review/`). Fixed audio queue overflow from repeated F5 while paused and an AY model check reading before writing. Documented that the model keeps AY counters running unlike Fuse, inaudible at volume 0.

### Stage 4 (1809, complete)

- All six z80test programs passed on 128K (`public.fs --128`). Batched AY steps between samples in `include/zx-spectrum-audio.fs` (`cbaf642`). Single stepping at register zero caused the slowdown. Validation scripts and random comparisons against the single-clock path matched. Documented timings on i7 4.1–8.9 ms, Ryzen 2.7–4.4 ms and M5 1.8–3.4 ms. Updated distribution list for 128K ROMs and CHANGELOG. Fixed one Codex finding on AY benchmark intervals.
- Public 128K tests (user approval 2026-12-11, `.work/1809/dl` outside Git). Butler 128K timing tests (converted by `emu/zx/tests/szx2z80.py` to `.z80`) gave the same five failures as physical Toastrack early timing, including matching R, loop and SP. Delaying by 1 T yielded zero failures like +2. Woodmass FloatFFD (GPL 2) matched the included hardware photo. Float128K starts at 14364 like Fuse (no published comparison). Fixed two Codex findings.
- Game (Ryzen, `D:\home\source\zig\forthz\emu\roms\zx128` outside Git). Ran headless with `emu/zx/tests/try.fs` before user gameplay. Unexpected arrow directions came from reading Sinclair joystick 1 as on hardware. Added `play.fs --sinclair` (`18ef34d`, `run-play.fs` 208 cases, all four injected faults detected, no Codex findings). User reported no problems with `--sinclair` on 2026-12-11. Closed 1809 and 1805.

### Resources

- Executable `.work/1794/sigma/bin/sigma` (ReleaseFast, `-Dcpu=native`, adjacent `include`). Preserve this layout when rebuilding with `zig build`.
- References are Fuse 1.6.0 source `.work/1795/rom/fuse/fuse-1.6.0` and libspectrum 1.5.0 source `.work/1796/libspectrum/libspectrum-1.5.0` (`sna.c`, `z80.c`). **Read only. Building and execution are unauthorized.**
- 48K tests include `tests/run.fs`, `tests/tape.fs`, `tests/run-play.fs` (139), `tests/compare_zx.py`, `tests/test_model.py` (data in `.work/1794/data`), `tests/snapshots.py`, `tests/loading.py` and `tests/public.fs` (z80test in `emu/zx/examples/z80test`, timing tests in `.work/1799/dl/timing`). Benchmark with `bench/games.fs` and `bench/window.fs`.
- For three-machine timings request Ryzen (Windows) and M5 (Mac) through SendMessage to each Claude Remote Control session (`galleria25-wobbly-bird` and `macintosh25-local-tender-pie` for 48K).

## Earlier handoff (2026-12-08)

### Status

- Latest main implementation `6822110`, followed by ZIP documentation (1709) and emulator work 1696–1699. Clean tree and no active work then. See the next section for Arduboy (1480).
- **ZIP read/write words (1704)**. On 2026-12-07 the user chose both reading and creation in Sigma EXTENSION. Completed 1705–1708, then documentation 1709 and parent 1704 after user verification on 2026-12-08.
  - Three core words `CRC32`, `INFLATE` and `DEFLATE` in `src/core/words_compress.zig` with tests in `src/tests/compress_test.zig`.
  - Nine ZIP words `ZIP-OPEN`, `ZIP-COUNT`, `ZIP-NAME`, `ZIP-SIZE`, `ZIP-FIND`, `ZIP-READ`, `ZIP-CREATE`, `ZIP-ADD` and `ZIP-CLOSE` in `src/extension/zip.fs`, excluded with `-Dfiles=false`. Error constants `ZIP-E-*` (-320 to -324) in `src/extension/extension.fs`.
  - Design and decisions in `docs/design/ZIP_DESIGN.md`. English HELP complete.
  - Linux passed `zig build test` and `python3 tests/scripts/verify-zip.py` (Python zipfile, `zip` and `unzip` interoperability, about 4,900 damaged ZIPs, 26,012 interruption points and full disk). On 2026-12-08 `-Dfiles=false`, `-Dextension=false` and full-feature `zig build test` passed (changed `help_test.zig` expectation for `HERE` alignment to “unchanged” with `-Dfiles=false`).
  - New built-ins require rebuilding earlier images made with `SAVE`.
- **`.arduboy` and ZIP (1696)**. `emu/arduboy/archive.fs` also reads FX data from ZIP. See `IMPLEMENTATION-1489.md`. All 536 local cases matched extracted files. Actual `.arduboy` files in `emu/roms/Arduboy/` were provided by the user outside Git. Complete after user verification on 2026-12-08.
- **LED (1697)**. Omit display by user decision on 2026-12-08. Complete.
- **Manual (1698) and wrap-up (1699)**. See `docs/emu/arduboy/README.md`, `README.ja.md` and end of `IMPLEMENTATION-1489.md`. Complete.
- **Use fast binary `.work/arduboy/sigma-fast/bin/sigma`** (`zig build -Doptimize=ReleaseFast -Dcpu=native --prefix .work/arduboy/sigma-fast`). Older `sigma-u8-native` below lacks ZIP support.
- **FX (1695)**. Completed 1700–1703 on Linux (`5c1c9bd`). Four local games work at 12–21% hardware speed headless. Task 1710 also verified Windows, window and audio, and FX save writes and reads in actual games. Split Windows checks into 1710 and closed 1700–1703, 1695 and 1489 on 2026-12-08.
- User authorized Windows tests (1710) on 2026-12-08, superseding the earlier hold below.

### Next steps in order

1. Windows verification 1710 (1711–1716) completed with user approval on 2026-12-08. See end of `IMPLEMENTATION-1489.md`.
1. **1717 Check all outstanding items** (user instruction 2026-12-08). Child tasks list evidence locations. Order was automated Linux, Windows, Mac and user checks. Completed 1719, 1720, 1721, 1723, 1724, 1727, 1728 and 1737–1740. See end of `IMPLEMENTATION-1489.md` for games with buttons.
   - **User decision (2026-12-08). Exclude the following nine checks.** Do not register again. 1722 (per-game CHIP-8 settings), 1725 (forced termination and terminal restoration failure), 1726 (special displays), 1729 (Windows window failure, resolution changes, logout, EDIT etc.), 1730 (Windows native unwind), 1732 (Mac display, keys and audio), 1733 (listening again), 1734 (physical gamepad, PrintScreen and IME switching), 1736 (older Windows, power loss, disk full on Windows etc.). Closed tque status includes waived checks.
   - Completed 1718, 1735 and Mac automation 1731. **1717 complete.**
   - Results for 1731 (2026-12-08, macOS 27.2.1, Apple M5, zig 0.17.1, `eec271d` and `d008b1e`). `zig build test` passed 1765, skipped 115 and failed 0. `verify-zip.py` passed without skips. Ten SNES audio cases matched between Forth, `--native` and Linux. Four Arduboy and two LOGO suites matched Linux counts. Task control C06 and C17 passed. CHIP-8 passed 3255 and failed 0. Two lacked game files. A custom program `.work/1731-chip8.py` matched Linux on loading and 300 steps.
   - Checked all 115 skips by name. Core 72 matched Linux. Others were OS-specific, deliberately excluded on Mac or conditional. Two runnable Mac cases passed with prerequisites, POSIX acceptance input (`-Dtask-acceptance=true`) and virtual gamepad (`SIGMA_SDL3`). The ten “failed command” lines annotate steps writing stderr, also on Linux, and indicate no test failure.
2. **1745 Production optimization complete**. `emu/arduboy/fast.fs`, SPECIFICATION.md 4.4 and end of `IMPLEMENTATION-1488.md`. 1943 improved from 54 to 129% on Windows (Ryzen 7 7700) and 31 to 67% on Linux (i7-8700K). Adding `run-fast.fs` brought tests to four.
3. **Closed native code work (1559, 1564, 1576, 1577, 1599) without proceeding** by user decision 2026-12-08. See end of DECISIONS.md for reasons and restart conditions. Earlier “next 1573” directions are obsolete.
4. **Deleted 1561 (common CPU emulator design)** by user decision 2026-12-08. Registered replacement plan under 1759 as directed (item 6 below). Earlier notes in `.work/1561/note-before-removal.txt`.
5. **0.14.0 release preparation (1752)** (user request and version choice 2026-12-08). Updated manuals (`check-docs.py` findings: 0). **Include three emulators as `include/emu` in full ZIP and Windows installer** by user decision. List contents in `scripts/emu-files.txt` and mirror in `installer/sigma.iss`. Verified all three Linux ZIP window launches from another folder (`.work/1752/zip-play.py`). macOS PKG already excluded `include`. See `SIZE_SPEED_MEASUREMENT.md` and README for size and speed. CI for `a2a2b66` (manual run 48022672182) passed four OS tests. **User builds Windows assets with `-Sign`. Claude must avoid even unsigned trial packages** per Windows CLAUDE.md. **Moved emulator docs to `docs/emu/` and excluded `docs/` from packaging** by user instruction. Only root `README.md` ships. Removed `USER_MANUAL.md` from installer and PKG too. Stopped initial tag (`354dc26`) CI 48028885470 before publication. **Published 2026-12-08** after retagging `70e5beb` and successful CI 48036106295. Downloaded and checked all SHA256 values for ten Linux, Windows and Mac packages and two Linux SHA256 files. Linux EXECUTE slowed 20–30% versus v0.13.0. Investigation in `SIZE_SPEED_MEASUREMENT.md` found table-based calls faster.
6. **CPU emulator foundation (1759, starting with 6502 and NES)**. User approved [EMULATOR_CPU_PLAN.md](../plans/EMULATOR_CPU_PLAN.md) and registration under 1759 on 2026-12-08, children 1760–1771. Stage 1 EXECUTE investigation complete. 1760 implemented 24 instructions in `emu/6502`, using 5.5% of the i7 time budget (prototype 5.0%). Fixed one Codex finding on operand bytes in I/O pages. 1761 implemented all 151 official instructions. `python3 emu/6502/tests/compare.py SIGMA 1000 seed` matched a Python model over 604,000 instructions at 5.6% of budget, no Codex findings. 1762 added interrupts, I/O timing and extra accesses. Model matched, `tests/run.fs` passed 66, time 5.6%, all findings addressed. **Limitation**. Discarded instruction byte reads are omitted, affecting instructions on I/O pages only. 1763 matched 1.51 million public cases (SingleStepTests/65x02 nes6502, MIT, `2f6980a`, `.work/1763/data`) via `tests/public.py`. Interrupt timing absent from public data was compared with Python only. Public ROM tests planned for display work 1768. 1764 used 5.2–7.6% across four i7 workloads (target within one third, gate 1 passed, display prototype next). Manual `docs/emu/6502`. Fixed two Codex findings. Ryzen (Windows 0.14.0) used 3.9–6.2% on 2026-12-09. 1764 complete. 1765 dot-level reference model `emu/nes/tests/ppu_model.py` matched independent direct calculations for all pixels, collisions and flag timing in 500 scenes (`test_model.py`). File header lists omissions. 1766 implemented background, scrolling and registers in `emu/nes/ppu.fs`. `tests/compare_ppu.py` matched all pixels, reads and state in 4,000 scenes. i7 took 1.04 ms/frame (about 6%), or 5.6 ms (34%) with eight changes per scanline. No Codex findings. 1767 added sprites, collisions, NMI scheduling and CPU integration (`emu/nes/nes.fs`, fixed cartridges only). `tests/compare_ppu.py` matched 5,000 scenes across seeds. `tests/compare_rom.py SIGMA random` matched every frame and CPU state against Python for 500 random programs (about 53 million instructions). Seven user ROMs matched for 300 frames each (keep ROMs and frames outside Git). Detected all injected errors and fixed three review findings. 1768 optimized mid-scanline changes and timed combined CPU and video on three machines (`emu/nes/bench/games.fs`). Of 16.6 ms/frame, ordinary scenes used 19% on i7, 12% on Ryzen and 8% on M5. Heavy scenes with seven or more changes per line used 70%, 33% and 23%, excluding audio and display. Public AccuracyCoin ROM (MIT, `a4807f1`, `.work/1768/accuracy`) revealed a one-dot error in NMI visibility. Corrected both Forth and model. All seven NMI and vblank cases passed. See `docs/emu/nes` for 81 scored cases and limitations. Addressed Codex findings. Installed Mac 0.14.0 differed from published pkg by signing time but matched arm64 `__text` disassembly. 1769 built small Z80 and ARM7 (GBA CPU) prototypes in `experiments/cpu`, compared public data and timed on three machines. Z80 used 5.0% on i7. Interpreted ARM7 exceeded budget at 169–193%. See [EMULATOR_CPU_RESULTS.md](../measurements/EMULATOR_CPU_RESULTS.md). Fixed or documented eight findings. 1770 prototyped fusing common instruction sequences (`experiments/fusion`, experimental only). Emulator workloads averaged 12–22% faster across three machines, but some of 18 existing cases exceeded the 3% slowdown limit. Fixed one of two findings and documented the native prototype limitation. 1771 added next steps to the top of EMULATOR_CPU_RESULTS.md. **User decision 2026-12-09. Make NES playable.** Approved [NES_PLAN.md](../plans/NES_PLAN.md), tque 1772 with children 1773–1779. 1773 window and keys in `emu/nes/play.fs`, tested by `emu/nes/tests/run-play.fs` (98 cases). Display per frame took 0.2 ms on i7 (Xvfb), 0.1 ms on Ryzen and 0.3 ms on M5. M5 lagged one or two frames in the first eight. One 200.8 ms frame at unknown position in the first measurement never recurred in 12 repeats. Use alternating ratios for Ryzen due to time-dependent variation. Select uses Tab. We later found `SCAN-HELD?` for Shift alone. User verified a physical Windows gamepad after installing `SDL3.dll` (2026-12-09). 1774 audio circuitry in `emu/nes/apu.fs` with model `tests/apu_model.py` raised public ROM passes from 34 to 48. All 41 local mapper 0 titles matched. 1775 audio output in `emu/nes/sound.fs`. i7 music example took 3.9 ms/frame (computation, audio and window, 23% of budget), zero interruptions over 20 seconds. Test via `bench/window.fs` word `SOUND-TRY` (sends silence). **Static sigma outputs via `pw-play` to actual speakers. For recording set PATH solely to `.work/1775/fakebin`.** Ryzen used about 15% and M5 11%, zero interruptions in 30 seconds. Devices buffer audio before starting (macOS 80 ms, Windows 40 ms). `DEVICE-WAIT` waits for two consecutive real-time reductions in queued silence. 1780 added right Shift as Select, verified on Windows too. 1776 mappers 1, 2 and 3 and saves in `emu/nes/cartridge.fs` and `save.fs`. Copy decoded tiles in 1 KiB units to `PATTERNS` only when switching, preserving render speed (8 KiB switch 0.02 ms on i7). Model `nes_model.py` class `Cartridge` matched 200 random programs and 12 local mapper 1 and 3 titles. 1777 mapper 4 (MMC3) in `emu/nes/mmc3.fs`. For scanline interrupts derive pattern address bit 12 timing from registers, count ahead with the same word, pass time to CPU then restore state. The dot-level model checks bit 12 each dot. About 1,100 random programs and local `dropoff7.zip` (300 frames) matched. Detected all injected errors except five without observable effect. i7 dropoff7 took 6.0 ms/frame (36%, including 0.3 ms address tracking), unchanged speed for mappers 0–3. Of three findings fixed stale schedules after reset and documented A12 at 7–9 dots and `$A001` (incompatible with MMC6). Omitted blargg MMC3 test ROMs lacking license terms. 1778 unofficial instructions. Added 93 excluding 12 CPU halts to `emu/6502/cpu.fs` and Python. Both matched 2.44 million public cases across 244 instructions (SingleStepTests/65x02, all 256 in `.work/1763/data`), excluding P bit 4. Matched unstable instructions to the data (constant `$EE`). Detected all 20 injected faults. AccuracyCoin passed 115 of 147 and 61 of 66 unofficial cases. Five SH failures involved DMA immediately before writes, documented as a limitation. No local games halted the old CPU. On i7 mix and copy slowed about 2%, branch and wait unchanged (within 3%). No Codex findings. 1779 added to `scripts/emu-files.txt` and `installer/sigma.iss` the patterns `emu/6502/*.fs` and `emu/nes/*.fs` and added NES rows to both root READMEs. Copying listed files alone to `include` beside the executable supported loading from another directory without building packages. No findings. User built packages, checked Windows and Mac contents (2026-12-09, v0.15.0) and verified gameplay. 1787 ran public nes-test-roms (`emu/roms/tests` outside Git) via `emu/nes/tests/test_roms.py`. Automatically judge results written to $6000 and save final PNGs otherwise. Selected fixes 1788–1792. 1788 reset. Enable frame IRQ on power-up like hardware (user decision 2026-12-09, nesmas halts like hardware). Reset via `APU-RESET`. Six apu_reset cases and reset_timing passed, model matched, no findings. 1789 length counters. Added rules for halt and length writes on the counting cycle in Forth and model (`HALF-NOW?`, `.DONE`). All 11 blargg audio tests passed. Added to `compare_apu.py` a targeted `clock` scene. No findings. 1790 MMC3 scanline 0. Delayed pattern address output one dot to 8k+5 through 8k+8 in Forth and model. mmc3_test 1–5 passed (6 correctly fails for MMC6/old variants). Model comparison detects old timing. No findings. 1791 odd frame dot. Use rendering settings at start of dot 339 to decide skipping (`SKIP-NEXT`, also in model). All ppu_vbl_nmi cases passed. Fixed one finding on MMC3 prediction ignoring the decision with `SKIP-AHEAD?`. 1792 overlapping DMA. Matched DMC CPU stalls to sprdma_and_dmc_dma expectations from nesdev forum and other emulator fixes citing it (`FETCH-WAIT`, model `cost`). Both passed, old rules detected by model comparison, no findings. 1787 reran all nes-test-roms. Of 114 reporting via `$6000`, 105 passed (three with `FRAMES=9000`). Remaining cases and limitations in manual test section. Like nesmas, StarsSE halts on power-up frame IRQ as on hardware (CLI without $4017/$4015). `test_roms.py` includes uppercase extensions. Changed version to 0.15.1 at user request on 2026-12-09 (core unchanged apart from display examples). Removed 1788 and 1789 features (power-up frame IRQ and writes on length count cycle) from the omissions list atop `apu_model.py`.
7. **ZX Spectrum 48K emulator (1793)**. User approved [ZX_SPECTRUM_EMULATOR_PLAN.md](../plans/ZX_SPECTRUM_EMULATOR_PLAN.md) on 2026-12-09, taking recommendations on eight open items. Stages 1–5 are 1794–1798. Bundle ROM with Amstrad permission (1999). Dropped Apple II because ROM distribution was unavailable, deferred Commodore 64. Exclude copy protection. 1794 Z80 CPU in `emu/z80/cpu.fs` (loaded by `emu/z80/z80.fs`). Manual `docs/emu/z80`. Public SingleStepTests/z80 data (MIT, `ebe1875`, `.work/1794/data`) matched 1,604,000 cases via `tests/public.py` including registers (WZ and Q), memory and bus on every T-state. `tests/run.fs` passed 61 hand-calculated cases. zexdoc and zexall (GPL 2, `.work/1794/zex` outside Git) via `tests/cpm.fs` passed all 67 each (about 22 minutes each). `bench/mix.fs` used 9.9% real time on i7 (prototype 5.1%), about 13,000 ops of code space. Fixed four of five findings covering NMI discarded read, IM 0 non-RST (stop with -4590), CPU refresh addresses for public data and mix.fs example. Documented declining a one-instruction delay after RETN because Fuse and MAME omit it. 1795 48K system `emu/zx/zx.fs` (SPECTRUM vocabulary), ROM from Debian spectrum-roms at `emu/zx/48.rom` (SHA256 matches Fuse 1.6.0, Amstrad notice in THIRD_PARTY_NOTICES.md). Fuse 48K timing (source `.work/1795/rom/fuse`). Manual `docs/emu/zx`. `tests/run.fs` passed 36. Independent reference `tests/zx_model.py` matched 268 instructions against 268,000 public cases per T-state (`test_model.py`). `tests/compare_zx.py` matched all dots, samples, IN values, registers and RAM for 400 random programs over 6 frames and 48 over 40 frames. Detected 15 injected faults. BASIC idle 3.0 ms/frame (i7, 15%). Fixed two findings on samples from writes spanning frames and reading past the wait table. Check audio model path `include/zx-spectrum-audio.fs` in distribution layout under 1798 (tque note). 1796 loading via `emu/zx/load.fs` (also includes zx.fs). Supports .sna, .z80 v1–3 48K, .tap and .tzx (ID $10, skip text and similar blocks, otherwise -4594). Trap LD-BYTES at RET NZ $056B and resume $05E2 like Fuse. Registers match actual ROM reading standard signals except C set to 1 and DE≥$FF00 behavior. libspectrum 1.5.0 source `.work/1796/libspectrum` read only (building and execution unauthorized). `tests/tape.fs` matched ROM for 74 cases. `tests/snapshots.py` passed 600 valid and 300 broken files. `tests/loading.py` loaded .tap and .tzx by entering LOAD "" in ROM. Detected 29 injected faults. Fixed acceptance of truncated .z80 and file left open on failure. Added EAR input (DEFER EAR) to zx.fs. 1797 play via `emu/zx/play.fs` (`sigma emu/zx/play.fs game.tap`, ZIP supported). Window uses physical key positions, Shift=CAPS, Ctrl/Alt=SYMBOL, Backspace=DELETE, arrows=CAPS+5–8, gamepad=Kempston ($1F), F2 pause, F5 reset. Type LOAD "" after 100 frames for tapes. Pace by audio or clock without a device. `tests/run-play.fs` passed 123 scripted clock, key, window, gamepad and audio cases. Detected 24 injected errors and fixed all six findings. Organized load.fs around KIND and LOAD-BYTES for ZIP. User to test real window, sound and gamepad. 1798 checks and documentation, children 1799–1802. 1799 used `tests/public.fs` to pass all z80test 1.2a (MIT, six variants) and Richard Butler 48K timing 1.0 tests (72 including floating bus), programs in `.work/1799/dl` outside Git. 1801 added emu/z80, emu/zx and 48.rom to full ZIP and installer lists and ran a build-zip.sh layout from another directory. 1800 `bench/games.fs` and `bench/window.fs` measured i7 2.7–4.4 ms/frame (14–22%), Ryzen 1.9–2.8 ms (9–14%), M5 1.3–2.0 ms (6–10%). Display cost i7 (Xvfb) 0.1 ms, Ryzen 0.04 ms and M5 0.3–0.6 ms. One delayed frame during window opening (M5 frame 9–11). 1802 CHANGELOG and manuals. 1798 complete. User to test real games with display, audio, keys and gamepad. User deferred publication on 2026-12-10 because core unchanged. Windows installer check awaited publication instructions then. 1803 added seven z80test 1.2a (MIT) .tap examples with readme and license to `emu/zx/examples/z80test`, distribution lists and THIRD_PARTY_NOTICES. z80doc passed in distribution layout. Fixed one finding on including folder paths in examples. 1804 selects among multiple ZIP programs via `play.fs game.zip NAME` (library `ZIP-CHOOSE`). Match archive names case-insensitively with or without directories. Missing selection lists entries and stops. `run-play.fs` passed 139, caught nine injected errors. Fixed rejection of leading hyphens and signed length comparison. User verified operation and actual game video, sound, keys and gamepad on 2026-12-10. Closed 1793.
8. **ZX Spectrum 128K emulator (1805, complete 2026-12-11)**. User approved [ZX_SPECTRUM_128K_PLAN.md](../plans/ZX_SPECTRUM_128K_PLAN.md) on 2026-12-10. Stages 1–4 correspond to 1806–1809. User verified with an actual game.

### Workflow (user instructions)

- Always communicate concisely in Japanese with minimal jargon. Present decisions one at a time in plain language, starting with what changes (the `.arduboy` question was hard to understand).
- Direct commit and push to main after each verified stage were authorized at the time. Close tque immediately after work and verification, leaving only items needing user checks (2026-12-08, superseding the earlier approval rule). Keep progress auto. Register remaining work upfront.
- **Select minimal tests (user direction 2026-12-08).** After fixes run automated tests, failed cases and a few related checks. Explain reasons and duration before any necessary full run.
- **Never abandon work awaiting checks.** Verify or register it in tque and tell the user before closing.
- Obtain a read-only Codex review per block. Requests and results in `.work/arduboy/1487/review/` (ZIP `zip1` through `zip6` outside Git).
- Changing `src` invalidates `scripts/word-reference.py --check`. Review Japanese explanations before recording with `--record-reviewed-sources`.
- Apply `zig fmt` only to changed files. Formatting all of `src/core` affects 15 unrelated files.

## Resume here (2026-12-07 evening, 1487, 1488 and 1490 complete, next 1489)

### Status

- Play Arduboy (1480) with `sigma emu/arduboy/arduboy.fs game.hex` or the standalone executable built by `build-app.fs`. Saves use `.eep` beside the game.
- Completed 1487 (compatibility), 1488 (saves, window, audio, startup, speed and Windows checks) and 1490 (Rust comparison).
- User verified Windows display, keys, audio and saves. All worked. 1943 ran slowly.
- Headless speed (hardware = 100%) was 11–67% on i7-8700K, 22–120% on Ryzen 7 7700 (three at least 100%) and 81% on Apple M5 for 1943 alone. User accepted lower speeds on 2026-11-28.
- Records in `docs/emu/arduboy/` include `IMPLEMENTATION-1487.md`, `IMPLEMENTATION-1488.md` and `IMPLEMENTATION-1490.md`.
- Run all three starting with `run.fs`. `tests/run.fs` passed 75764086, `tests/run-devices.fs` passed 5050900 and `tests/run-host.fs` passed 133280, all failed 0. Normal builds use the same VM with `--no-native-code` so one run suffices.
- Linux Xvfb window integration `tools/check-play.py`. Speed `tools/run-play-bench.py`. Median arduboy-long about 1.29 seconds, baseline line `BENCH-STATE 4729 583833198 189038 1023269999`.

### Workspace and tools (`.work/arduboy/1487/` outside Git)

- Worktree `wt/` (detached HEAD). Since `emu/roms` is a symlink avoid `git add -A` and use `git add -u`. Push with `git push origin HEAD:main` then fetch and `merge --ff-only` from original tree.
- Binary `sigma-u8-native/bin/sigma`.
- `run_survey_wt.py OUTDIR 48000000 12` runs 317 titles for 3 seconds each in about 19 minutes. Latest results `dtov-3s/`.
- `run_survey_1670.py` runs 410 FX collection and NoIntro titles for 3 seconds each in about 24 minutes. Results `new-3s/`. Keep ROM copies `roms1670/` out of commits.
- `run_core_wt.py OUTDIR 12` runs the core set for 10 seconds each in about 8 minutes. Results `core-final/`.
- Generate `timers.fs`, `spi.fs`, `irq.fs`, `cpu.fs` and `test-timer-oracle.fs` with generators under `emu/arduboy/tools/`. Run `preflight.py` after adding words.

### Next steps

- Completed 1488 including 1685–1693 with user verification 2026-12-07. CPU emulation dominates and no Windows-specific slowdown emerged (`IMPLEMENTATION-1488.md`, 1693).
- Next 1489 (records `IMPLEMENTATION-1489.md`). Approved FX support (1695) split into 1700–1703. Implemented 1700 memory, 1701 data loading and 1702 saves. Completed 1703 four-game checks on Linux. **Hold Windows test requests until user instruction.** Other children 1696–1699 (current schedule above).
- Optimization prototype 1694 follows 1489 (user decision 2026-12-07).
- Enter `/remote-control` in both conversations to request Windows and Mac Claude assistance. Mac `emu/roms/` contains only 1943. Twenty representative titles are in `.work/arduboy/core-roms.zip` outside Git.
- User tque directions. Progress auto, one child per block. **Register all remaining work upfront** and report the remaining count.

## Resume here (2026-12-05 second evening update, 1487 through Timer4)

### Status

- Latest main commit excluding this handoff was Timer4 support `f2ac93b` for 1487. Tree clean except .work.
- Closed 1614 and parent 1491 (core execution speed review). Working on 1487 (actual game ROM compatibility and missing features under 1480), 40% complete. No running jobs.
- ROMs in `emu/roms/` outside Git also exist on this Linux machine. Never commit ROMs. For unclear licenses record only title and source.
- See `docs/emu/arduboy/IMPLEMENTATION-1487.md` section “2026-12-05 Full Linux survey and Timer4 support”.

### Findings and work for 1487 (2026-12-05)

- Core optimization reduced 0.1 simulated seconds of 1943 from 44.1 seconds (11/28 Windows) to 0.49 seconds. Three simulated seconds take 14 seconds.
- Full survey of 317 ArduboyCollection titles for 3 seconds without input completed 304 without stopping (0 on 11/28).
  - Binary `.work/arduboy/1487/sigma-u8-native/` (copy of main `303171c` fast build).
  - Run Linux runner `.work/arduboy/1487/run_survey.py OUTDIR CYCLES [JOBS]` from repository root, six concurrent processes, one per title. Select subsets with `ONLY=number,…` and limit seconds per title with `RUN_TIMEOUT`. Results `survey-3s/`.
  - Five Tiny titles finish but take about 820 seconds per 3 simulated seconds due to timer synchronization (AB@TIMER-ADVANCE and AB@IRQ-SYNC almost every instruction).
- Timer4 support (`f2ac93b`). Downloaded the Microchip ATmega16U4/32U4 datasheet with user permission and read it via pdftotext.
  - COM4A=01 with PWM4A gives OC4A (PC7) the COM4A=10 waveform and /OC4A (PC6) its inverse for ArduboyTones loud output.
  - ENHC4 compares the written value shifted right 1 bit, omitting half-clock delay.
  - PWM4X inverts both PWM outputs.
  - Changed `tools/generate-peripherals.py` (generates timers.fs) and `peripherals/gpio.fs`. Updated specification 6.1.
  - Added tests, passed 75992706 failed 0 (default and `--no-native-code`). arduboy-long instructions +0.008%.
  - Evade 2, BiriBiriBeat, abSynth FM, Sensitive and Ardletics completed three seconds with sound.

### Next steps awaiting user decision

- Proposed acceptance for 1487. Run 20 core titles (`emu/arduboy/tools/core-set.json`) for 10 seconds each without input and with A at 3 seconds, B at 5 and Right at 7, each held 0.5 seconds. Inspect final screen differences and PNGs visually (about 40 minutes). Use AB@GAME-INPUT in game-runner.fs and `tools/framebuffer-png.py` for PNGs.
- Eight titles still stop in four pairs. Establish causes and decide specifications.
  - TCCR1B=10/12 (Timer1 PWM TOP=ICR1 zero) HP35boy and CyberHack
  - Stop immediately after SPSR (suspected pin check during SPI transfer) TTyGO and Little Rook Chess
  - SPI mode3 (SPCR=5C) Starduino and Starduino Turbo. SSD1306 likely samples rising edges in both mode0 and mode3, pending datasheet review at the time
  - Data out of range (above 0x0AFF) Ardynia and Arduminer
- Decide whether to accelerate timer synchronization for Tiny titles.
- FX collection and NoIntro runs were pending.

## Resume here (2026-12-05 evening, 1614 complete, U6 and U8 adopted)

- Latest main commit then was 1614 U8 `303171c`.
- Completed 1614 (fast loop handoff to slow instructions). Changing runHot's slow branch itself or MOVE risked disrupting register allocation for little return.
  - **Adopted U8**. REQUIRE-GRAPHICS appends GFX-WIDTH, GFX-HEIGHT, GFX-PSET and GFX-TARGET beyond builtin_count (about 16 million LOGO calls via wordInLoop). Execute these directly in wordInLoop bypassing executeBuiltin. Only LOGO counts changed, 0.989/0.987. Times versus U6 were i7 0.998 (LOGO 0.950), Ryzen about 1.00 and M5 0.998 (LOGO 0.981). Adding them to U6's shortcut table (U7) raised Arduboy and leave counts and was rejected.
  - Instrumentation found slow transfers in LOGO for floating-point built-ins (S>F, F=, F!, F@ etc.), MIN and MAX, in Arduboy for U<, ?DUP, <=, MOVE, MIN and WITHIN, and in emulator-like for OVER, = and DROP embedded by OF. A slow built-in costs about 230 instructions (dedicated about 5), including roughly 150 in runHot's slow branch.
  - **Adopted U6**. Pass embedded OF, ENDCASE and ?DUP-0=-IF through specializeCall for dedicated instructions. Execute small integer and floating-point words directly in fastSlowOperation bypassing executeBuiltin. Unchanged runHot. Counts emulator-like 0.68, LOGO 0.94, Arduboy 0.95 and leave 0.86, no increases. Times were i7 (aligned branches) 0.978, Ryzen 0.986/0.981 and M5 0.985.
  - Rejected shortcuts in runHot's slow branch (U2–U4). Even extracting them disrupted allocation and added 1–12% elsewhere.
  - Remaining costs include the slow branch and non-colon path in runHot (about 150 instructions, sensitive allocation) and MOVE.
  - Records `.work/vm-speed/1614/notes.md`. Kit for other machines `.work/vm-speed/1614/peer-u6/`.

## Resume here (2026-12-05 late afternoon, 1613 complete without adopting a remedy)

### Status

- Main src unchanged since 1612 P1e `65f22ed`. Clean except .work.
- Completed 1613 (runHot register allocation sensitivity). Identified the cause and declined mitigations.
  - LLVM allocates registers for the giant runHot switch as a single function, shuffling registers at handler entry and exit (10 of about 40 instructions even in original +LOOP). One edit shifts allocation throughout.
  - Adding `@branchHint(.cold)` on error paths produced an identical binary because Zig already treats them as unlikely.
  - Tail-calling separate handlers (`.work/vm-speed/1613/mk-t6.py` generates from main fast_loop.zig, preserve_none on x86_64 and aarch64, LLVM only) isolates allocation. Changing EXIT affected only nine call-heavy cases. However, instruction counts rose 10–12% and times worsened everywhere, i7 aligned 1.098, Ryzen baseline 1.023 and native 1.040, M5 1.062. Dispatch adds one lookup instruction because many arguments prevent folding memory into jmp, plus copying ip each time.
  - Omitting frame pointers gave mixed results (baseline 0.975, native 1.033). Rejected.
  - Assume allocation will shift after runHot changes. Keep screening counts for 40 cases on both baseline and native.
- Records `.work/vm-speed/1613/notes.md`. Kit for other machines `.work/vm-speed/1613/peer-t6/`. Added logo-big input `.work/vm-speed/1610/drawing-big.lg` to Git for cross-machine timings.
- Running `zig build test` in an extracted tree under `.work/` fails 16 file tests even with identical main src. Running at repository root passes.

### Next steps

- Choose remaining work under 1491 with the user. Candidates include slow dispatch (about 27% LOGO and 21% Arduboy per 1495), production branch padding and remaining Arduboy work.

## Resume here (2026-12-05 afternoon, 1495 and 1612 complete, cause of i7 timing variation)

### Status

- Latest main was 1612 P1e `65f22ed` plus this handoff. Clean except .work.
- Completed 1495 with C3 (`f75a879` skips registry notification for cell writes above all typed slots). Instruction ratios variable-traffic 0.66, emulator-like 0.86 and Arduboy 0.93. Records `.work/vm-speed/1495/notes.md`.
- Completed 1612 (fast loop calls and EXIT). Adopted P1e (copy frame as two u64s in enterColon). Ratios calls 0.975, LOGO 0.991 and Arduboy 0.989. Rejected equivalent EXIT change because moving +LOOP depth from r9 to r11 raised baseline plus-loop, leave and other counts by about 1%. Rejected P5 noinline EXIT (+5–12% overall). Remaining caller costs are small (eligible about nine instructions, native_published one byte read). Records `.work/vm-speed/1612/notes.md`.

### Why layout affects i7 timing (key finding)

- The main cause of ±10–20% i7-8700K time changes at fixed instruction count was the JCC erratum. Branches crossing 32-byte boundaries miss the μop cache. Front-end perf counters showed fewer DSB and more MITE μops in slow builds. P1e avoided slowdown on Ryzen 7 7700 and M5 (0.988 and 0.996).
- Use `.work/vm-speed/1612/layout/build.sh variant` to emit assembly alone from the Zig build command (`-femit-asm -fno-emit-bin`, emitting machine code simultaneously changes output). Reassemble via clang 21 with `-mbranches-within-32B-boundaries` and link with zig. Reassembly alone matches Zig instruction counts.
- Comparing aligned builds yields P1e/base 1.000 (0.967–1.035), largely eliminating variation. Aligned time versus Zig on i7 is 0.907 (instructions +3.6%).
- **User decision. Compare branch-aligned builds for i7 adoption timings.** Keep using Zig builds for the no-increase rule across 40 cases on baseline and native.
- Production padding remains undecided (requires clang 21, +3.6% instructions, Ryzen effect still to measure).
- Measurement kit for other machines `.work/vm-speed/1612/peer-p1e/` (run.py and README). At this point logo-big input `.work/vm-speed/1610/drawing-big.lg` was outside Git, preventing remote measurement.

### Next steps

- New task 1613 under 1491 investigates why local runHot edits affect unrelated handlers (1513, 1495, 1612). Solving this could reduce EXIT (about 75 instructions). Await user direction before starting.
- Use `.work/vm-speed/1612/measure.py` for Zig instruction counts and `measure-lay.py` plus `layout/build.sh` for i7 timings.
- Evaluate branch padding in production (requires a new task).

## Resume here (early 2026-12-05, 1513 complete and rejected, 1495 started then suspended)

### Status

- Latest main was 1513 record `d572cb2` and this handoff. `src/` unchanged since 1611 `1edb2ab`. Clean except .work.
- **Waiting for user direction on 1495.** Started 2026-12-04, stopped Codex analysis midway at user request. `.work/vm-speed/1495/` holds prompt.md and intermediate files without analysis results.

### 1513 (complete, rejected)

Neither loop optimization attempt met the condition of no instruction increases in all 40 baseline and native cases. Left src unchanged.

| Attempt | Change | Loop instruction ratios | Other cases |
| --- | --- | --- | --- |
| First `7375586` | Split into four runtime-only OpKinds, one unsigned comparison for positive constant +LOOP, local loop stack top and fast loop FOR/MEM entry | FOR/NEXT 0.27, MEM+DO 0.32, DO LOOP 0.71 | float-local and char-local +3–4%, LOGO big +3.5% baseline and +2.3% native |
| Second `d572cb2` | Only FOR/MEM entry and end via noinline helpers within the fast loop, no new OpKinds | FOR/NEXT 0.94 (time 0.61), MEM+DO 1.06 (time 0.69) | Baseline increased in 67 of 80 pairs (LOGO big +1.2%, locals +3–4%) |

- **Finding**. One additional runHot branch shifts register allocation, adding unrelated instructions such as saving and restoring rsi every ordinary LOOP iteration. Extracting noinline helpers cannot prevent it.
- Current FOR/NEXT and MEM+DO leave the fast loop on entry, taking 3–5 times as long as plain gforth. Limited impact on LOGO and Arduboy due to rare use.
- Isolated effects. Splitting kinds worsens nearly all cases. Positive constant +LOOP and keeping the top local avoid native increases but raise baseline LOGO big by 0.9% among others.
- `Loop` already starts with index and limit. No change needed.
- Records `.work/vm-speed/1513/notes.md` and `candidate.patch`, `.work/vm-speed/1513/entry-only/notes.md` and `candidate.patch`.

### 1495 (started, suspended)

- Option 4 (dispatch directly via labeled switch `continue`) and avoiding per-instruction halted checks are already implemented in the fast loop (runHot in `src/core/fast_loop.zig`).
- Remaining questions include runHot register pressure (1513), State depth reads and writes, stack bounds check frequency, error returns and Op size.
- The interrupted request (`.work/vm-speed/1495/prompt.md`) covered analysis only. Inspect runHot machine code, use perf to attribute key instruction counts and rank candidates (at most two prototypes, leave src unchanged).

### Next steps

- Ask whether to resume 1495 or switch to remaining Arduboy work (post-1609 profile, new task) or fast loop support after CATCH, `XT:` locals and `F^`/`D:` (remaining 1610 work, new task).
- Follow measurement notes in the 2026-12-04 evening section below. Scripts from 1513 (`.work/vm-speed/1513/measure.py`, `entry-full.py`, `loop-probes.json`) can compare 40 cases across two builds.

## Resume here (2026-12-04 evening, 1609–1611, 1501 and 1502 complete)

### Status

- Latest main was 1611 `1edb2ab` and this handoff. Clean except .work.
- **Waiting for user choice of next task.** Remaining under 1491 are 1513 (split loop instructions by type) and 1495 (per-instruction overhead, depends on 1513).

### Completed 2026-12-04 afternoon and evening

| Task | Change | Result (i7-8700K, `--no-native-code`) |
| --- | --- | --- |
| 1609 `8043096` | Arduboy inlined decode into execution loop, cached next PC in cell 11, inlined IRQ-POLL entry | 4 million cycles 21.77G→18.11G instructions (−16.8%), about 1757→1460 ms. Since before 1607, 32.69G→18.11G (−45%) |
| 1610 `1bfc657` | VM keeps `F:` and `C:` locals in fast loop. `F^` and `D:` transfer to slow loop on first operation (cheaper F@/F! there). writeFloat checks overlap to skip notifications | LOGO big (`.work/vm-speed/1610/logo-big.fs` plus `drawing-big.lg`, checksum 3249829163) 146.97G→128.40G instructions, 14.66→11.10 seconds. Other counts unchanged |
| 1611 `1edb2ab` | VM runHot holds PC as byte address of Op, State still receives Op index | All 29 counts flat or lower (arithmetic −15%, loops −12%, float −13–15%, emulator-like −5%, Arduboy −5%). Geometric mean of 18 timings i7 0.989/0.966, Windows Ryzen 0.934/0.953, WSL 0.966/0.905, M5 0.985 (baseline/native) |

- **Cause in 1611**. Float slowdown (Windows 3.1×, Mac 1.37×) occurred only in host-targeted builds without explicit CPU. Windows build 1501 omitted `-Dcpu=baseline`. Reading and writing float depth in State each time combines with 4K aliasing (identical low 12 bits at data, float and loop stack bases), making speed sensitive to allocation and layout. WSL native processes cluster near 1.41 or 1.86 seconds. PC changes restored Mac float to 0.739 (1492 speed). Slow i7 native float and WSL runs may persist, absent in distributed baseline builds.
- Rejected in 1611 were local float depth (higher EXECUTE and LOGO counts) and offsetting float stack allocation. Records `.work/vm-speed/1611/notes-round1.md` and `round2/notes.md`.
- **Other machines**. Cumulative Arduboy 1606–1609 (`.work/arduboy/ryzen-1606-1609/ab.py`) new/base ratios i7 0.51–0.52, Ryzen 0.52–0.54, M5 0.54. Completed 1501 Linux and 1502 Mac after passing all 1492 and 1493 tests and matching Windows emu results.
- Layout shifts some timings ±7–17% per machine (after 1611 i7 baseline execute 1.17, M5 locals-read 1.07). Decisions used counts and geometric means across machines.

### Measurement notes

- **Use consistent `-Dcpu=baseline` when comparing VMs across machines.** Native builds are layout-sensitive.
- For other worktrees create `.zig-cache` and provide `zig-out/bin/sigma` for LOGO tests to avoid exit 127.
- Multiple flags in a single zsh variable become one argument. Pass separately.
- Avoid giving `tque add` the option `-p 0`. It locks progress in manual mode as happened in 1611.
- Windows Claude works at `D:\home\source\zig\forthz` (WSL `/mnt/d/...`, WSL builds `~/work-1611/`). Line endings can prevent applying checked-out .patch files. Use `git show <commit>:<path> | git apply`.

### Next steps

- Ask user to choose 1513 then 1495 (remaining 1491), post-1609 Arduboy profile work (new task) or fast loop support after CATCH, `XT:` locals and `F^`/`D:` (remaining 1610, new task).

## Resume here (2026-12-04 midday, Arduboy 1606–1608 complete)

### Status

- Latest main was second 1608 `81f6219` (first `49e2819`, 1607 `be774da`, 1606 `5ae2126`) and this handoff. Clean except .work.
- **Waiting for user choice.** See candidates under next steps.

### Revised main Arduboy workload

- Previous fixed workload `.work/1564/real/arduboy.fs` (1943, 160,000 cycles) covers less than one frame, spending about 40% waiting for startup EEPROM. **Primary workload now runs 1943 for 4,000,000 cycles** with `.work/arduboy/1607/long.fs` (also `.work/arduboy/1608/long.fs`). Expected BENCH-STATE `6891 583833198 189034 2809268015`. Keep 160,000 for continuity (`13349 521235909 189034 896960056`).
- Both wait for keys three times. Pipe `xxx` into stdin. Claude compares a reference copy (place `.work/arduboy/<task>/reference/arduboy` under `emu/arduboy` in a temporary directory and link `emu/roms`) against main with the same binary, `--no-native-code`, `taskset -c 2` and `perf stat -e instructions:u,task-clock`, three ABBA runs each.

### Completed 2026-12-04

| Task | Change | Instructions over 4 million cycles | Time |
| --- | --- | ---: | ---: |
| 1606 `5ae2126` | Disable bus tracing by default (`AB-TRACE-ON`/`AB-TRACE-OFF`, dumps explain when disabled) | 160,000 cycles 1.999G→1.749G | 160,000 cycles about 152→135 ms |
| 1607 `be774da` | Common processing per instruction. One CATCH per execution loop, immediate return without pending interrupts, deduplicated bounds checks, nine-cell decode cache, stack FLAGS and more | 32.69G→25.90G | About 2553→2058 ms |
| 1608 `49e2819` | Cache instruction word in cell 10 to avoid flash reads on warm decode. Use one unsigned bounds comparison | 25.90G→24.10G | About 2068→1945 ms |
| 1608 `81f6219` | Expand `AB-PC@`, `AB-CYCLES@`, `AB@BUS-RAW@` and `AB-SREG@` to direct references during generation (7.0%), separate awake path, fixed mask FLAGS and remove TIMER-ADVANCE PICK | 24.10G→21.77G | About 1923→1760 ms |

- Cumulative since before 1607, 32.69G→21.77G (−33%), about 2553→1760 ms. Forth instructions per AVR instruction about 361→254. Decode cache grew 256 KiB across 1607 and 1608.
- Rejected in 1608 were combined IRQ-POLL checks (0.13%), direct cache row operands (8.9% slower) and full stack ADD/SUB (0.6% slower).
- Each time compared bytes against the reference with the same binary (25 ROMs, dense and irregular intervals, IRQ and I/O traces, 24 forced errors and trace dumps). Tests now total 75,992,597 (about 70 million in `tests/test-flag-equivalence.fs` comparing all flag inputs), both modes failed 0. See notes.md under `.work/arduboy/1606/`, `1607/` and `1608/` (second round `1608/round2/`).
- Main remaining costs per instruction after 1608 are DECODE about 48, IRQ-POLL 24, CPU-INSTRUCTION 20 and BUS-RANGE 13.

### Rejected VM experiments

- **1494 (deleted)**. Use spare bytes by making Op an extern struct. constant-literal reached 0.66 but Arduboy counts rose 0.25%. Patch `.work/vm-speed/1494/1494.patch`.
- **1503 (deleted)**. Instruction fusion. Counts (`.work/vm-speed/1503/tree/.work/1503/notes.md`) showed even top candidate `OVER ! CELL+` saves 4.96% of dispatches, mostly from `AB@BUS-TRACE!` (default off since 1606). LOGO runs 98% outside the fast loop.

### Claude communication on other machines (Remote Control)

- Enable `/remote-control` in both sessions for ListAgents visibility and two-way SendMessage (verified 2026-12-04). Names change on reconnection.
- **Windows**. Ryzen 7 7700 with WSL. Add Ryzen kit under .work via `git add -f`, push and request pull and execution of `run.sh`.
- **Mac**. Apple M5 (arm64), `/Users/fuk/source/zig/ForthSigma`. Request a source build since x86_64 binaries cannot run.
- Replies provide information only. User approval remains separate. Always request **appending** tque notes (Windows Claude once erased 1492 notes).

### Next steps

- Ask user to choose further Arduboy DECODE/IRQ-POLL reduction (new task), LOGO (98% outside fast loop), 1513 (loop instructions, likely small effect), 1495 or 1501/1502 (hardware checks, Mac Claude can handle 1502).
- Follow the 2026-12-03 workflow below.

## Resume here (2026-12-04 morning, 1493 complete)

### Status

- Latest main included implementation 1493 `55d2bd0`, Ryzen kit `68106a8` and this handoff.
- **1492 complete (user verification 2026-12-03).** Ryzen 7 7700 (WSL, `.work/vm-speed/1492-linux/full-bundle/`, Windows table `table.txt`) full/base ratios variables 0.781, value-fetch 0.797, variable-traffic 0.710, emulator-like 0.841, fixed Arduboy 96.5→82.3 ms (0.853). Cases without variables ranged 0.99–1.04 except arithmetic 1.126. Attributed arithmetic to layout since i7-8700K perf showed identical instructions and branches (22.60G and 4.60G), DSB 14.6G→3.2G and MITE 5.6G→17.0G.
- **1493 complete (user verification 2026-12-04).** **Awaiting user choice** between 1494 compile-time constant folding and 1503 instruction fusion.

#### 1493 (single-cell locals) `55d2bd0`

- Investigation (Codex, `.work/vm-speed/1493/tree/.work/1493/notes.md`). Costs came from local_frame word lookup and external memset each time, `address_registry.written` per local write (unsuccessful binary search) and per-instruction type branches. Handoff and EXIT contributed little.
- At definition end rewrite to `local_cell_store`, `local_cell_fetch` and `local_frame_cells` (frame size and leading bytes covered by immediate stores). Store canonical images and execute original instructions in other loops. Zero only bytes the following stores leave uncovered, or the whole frame as before on missing arguments. Fast loop cell writes skip `written` if a valid index proves no registered overlap (`address_registry.mayOverlap`). Option 2 (dedicated array) proved unnecessary.
- Main passed `zig build test` (default and native). Product passed 5,213,688 Arduboy cases in both modes with zero failures.
- i7-8700K measurements relative to 61afaf7 (`.work/vm-speed/1493/claude/intel-out/`, aligned binaries `.work/vm-speed/1493/aligned-bins/`)

| Case | Unaligned | Aligned |
| --- | ---: | ---: |
| locals-read | 0.694 | 0.668 |
| locals-uninitialized | 0.637 | 0.620 |
| calls | 0.895 | 0.896 |
| execute | 0.845 | 0.929 |
| emulator-like | 0.901 | 0.939 |
| value-plus-to | 0.939 | 0.961 |
| constant-literal | 0.917 | 0.967 |
| Other 11 cases | 0.82–1.03 | 0.97–1.04 |
| Fixed Arduboy | 137.9→127.1 ms (0.922) | 127.1→123.1 ms (0.968) |

- perf instructions:u for locals (20 million iterations) 12.54G→8.54G and calls 38.1G→35.5G. Skipping registration checks benefits other writes too, reducing calls. Locals still take about four times as long as plain gforth.
- Ryzen 7 7700 measurements (2026-12-04, Claude on Windows WSL from `/mnt/d/home/source/zig/forthz` running `run.sh` on CPU 2 for about one minute. Windows table `.work/vm-speed/1493/bundle/table.txt` and adjacent logs `out/`)

| Case | new/base |
| --- | ---: |
| locals-read | 0.725 |
| locals-uninitialized | 0.684 |
| value-fetch | 0.902 |
| execute | 0.909 |
| calls | 0.944 |
| empty-loop | 0.951 |
| Other 12 cases | 0.981–1.037 (highest value-plus-to) |
| Fixed Arduboy | 81.5→80.7 ms (0.99) |

- Next candidate 1503 (instruction fusion after recounting real programs). 1513 awaits 1494 and 1503. 1495 awaits 1513.

- Method established in 1492. Layout shifts i7-8700K timings ±20%. Compare aligned versions per `tree/.work/1492-linux/phase2/align-build.sh`, check perf instruction counts for layout effects and verify with the Ryzen kit. Transfer via `git add -f` because `.work` is ignored. Windows needs the push to run it.
- Windows Claude Code once overwrote 1492 notes and erased history, since recovered from Linux Claude's copy. `tque edit -n` and `--note-file` **replace** notes. On every machine read existing notes with `tque show`, append and submit the full text.
- Completed Ryzen 7 7700 branch alignment timing 2026-12-03 (see Ryzen results below). **User decision 2026-12-03. Keep alignment out of the build** (see DECISIONS.md on branch alignment).
- User required **measurements on other CPUs before integration**. If Ryzen all/base stayed near or below 1.0, the plan was to create a Codex integration task for Linux and Windows x86_64 builds, excluding Apple M5 arm64.

### Completed 2026-12-03

- Arduboy optimization (fixed 1943 workload, VM) 6.78 s → 0.161 s (about 42×).
  - 1500 stack rewrite `de6affa` (0.571 s), 1603 interrupt bits `3b3dc8b` (0.533 s), 1604 skip synchronization until deadline `abb09d6` (0.315 s), 1605 selective EEPROM read synchronization, minimum deadline cache, bulk decode copy and more `42c38dd` (0.161 s).
  - Compare reference and changes byte-for-byte with the same binary and `--no-native-code` (25 ROMs, dense and irregular intervals, IRQ and I/O logs). Claude used `.work/arduboy/<task>/claude/multi.py` (eight additional ROMs) and 13-cycle intervals. ABBA timings (`.work/arduboy/<task>/timing.py`).
- Rejected all four 1505 variable proposals (`docs/design/VARIABLE_MECHANISMS_STUDY.md` and DECISIONS.md). Forth style document `docs/manual/FORTH_STYLE.md` (`b86a089`).
- Native code. Remeasuring 1601 showed native Arduboy words (`.work/1564/s1601-wip/`) taking 5.5 times the VM time (`.work/1601-remeasure/measure.json`). Deleted 1601, 1602 and deferred 1573–1575 (D14, D16, D17). Retained 1576 without dependencies.
- Resumed planning for VM tasks 1493, 1503, 1513 and 1495, pending selection based on alignment results below.

### 1492 and branch alignment (key finding)

- Resumed 1492 (direct variable and VALUE addresses and @ ! +! fusion). Stage 1 (Codex, `.work/vm-speed/1492-linux/notes-phase1.md`) found adding one never-executed instruction to the current fast loop slowed calls by 1.27×. An instruction containing `unreachable` sped many cases by 8–21%. Layout alone shifted results ±20–30%, as with D19 VM timings carried over from 2026-12-02.
- Counters (`perf`, user set `kernel.perf_event_paranoid=1` until reboot) showed negligible mispredictions. The balance between decoded instruction cache DSB and slower decoder MITE changed. Suspected Skylake-family JCC erratum mitigation excluding branches crossing 32-byte boundaries from DSB.
- Experiment (Claude, `.work/vm-speed/1492-linux/tree/.work/1492-linux/jcc/`). Take build-exe from `zig build --verbose` and add `-femit-asm=… -fno-emit-bin` to emit assembly. Assemble with `clang -c -mllvm -x86-align-branch-boundary=32 -mllvm -x86-align-branch=fused+jcc+jmp+indirect+call+ret` and link .o with the same build-exe omitting `--dep` and `-M…`. `zig cc` accepts `-mllvm` too (verified 2026-12-31, Zig 0.17.1 `zig cc` aligns branches with the same instruction sequence as clang 23.1.7. Some `nop` positions differ. No timing comparison).
  - i7-8700K all/base ratios emulator-like 0.81, constant 0.83, value-fetch 0.85, variables 0.86, calls 0.95, stacks 1.01 (only regression). Fixed Arduboy 160.5→145.9 ms. Both Arduboy modes failed 0.
  - Reject aligning only jcc+jmp+fused because calls slows by 1.19×.
  - Adding an instruction after alignment shifted results ±2–6% (unaligned ±20–30%).
- Worktree `.work/vm-speed/1492-linux/tree` (detached, source restored to baseline). Products, caches and measurements under `.work/1492-linux/` inside. Claude timings `.work/vm-speed/1492-linux/claude/` and `perf/`.

### Ryzen results (2026-12-03, AMD Ryzen 7 7700, Windows WSL Ubuntu, pinned CPU 2)

- Retrieved kit `ryzen-bundle.tar.gz` from Linux and ran in WSL `~/work-1492/ryzen-bundle/` via `run.sh` (about two minutes). SHA-256 for `bin/base` and `bin/all` matched i7-8700K `tree/.work/1492-linux/base/bin/sigma` and `jcc/sigma-all`.
- Records reside only on the **Windows machine** under `.work/vm-speed/1492-linux/ryzen-bundle-out/` (`out/`, `cpu.txt`, `run-output.txt` and Arduboy `ab.py`, `ab.log` and `arduboy-ab.json`).
- Benchmark all/base for 16 of 18 cases fell within 0.977–1.018. Regressions were emulator-like 1.054 and value-fetch 1.044. Gains seen on i7-8700K (emulator-like 0.81 etc.) disappeared.
- Layout variation (a/base) mostly ±3–6% except arithmetic 1.135. Ryzen avoided i7-8700K swings of ±20–30%. Consistent with JCC hypothesis, though Ryzen counters were outside testing.
- Fixed Arduboy (1943, 160,000 cycles, `--no-native-code`) followed i7-8700K procedure (base→all→all→base, six each dropping first, all checksums matched). Medians base 95.0 ms and all 100.7 ms gave **all/base 1.06 (regression)**. Ranges 94.6–97.5 and 99.0–112.4 were disjoint.
- Alignment was about 9% faster on Intel Skylake and 6% slower on Ryzen Zen 4. Claude judged the Ryzen condition (no substantial excess over 1.0) unmet.
- Claude recommended against integration since distribution uses `-Dcpu=baseline` without CPU selection. Continue stage 2 of 1492 unaligned, measuring on Ryzen where layout appears less variable (hypothesis). Alternatives include a default-off option or Intel-only measurement procedure.

### 1492 stage 2 and production implementation (2026-12-03 evening)

- Stage 2 prototype (Codex, `.work/vm-speed/1492-linux/tree/.work/1492-linux/phase2/notes.md`). First attempt added an Op field, repeated checks and dictionary validation per execution, slowing all cases by 21–67% (`round1.patch`). Revision (`round2.patch`) kept Op at 16 bytes and generated new instructions in `specializeCall`.
- Production `abb589d` (Codex, records `tree/.work/1492-linux/full/notes.md`)
  - New instructions `variable_address`, `value_fetch`, `variable_fetch`, `variable_store` and `variable_add_store` retain word ids like `call_colon`. Save as canonical `call` and regenerate after restore or append.
  - Fuse in one pass at definition end (`endDefinition`). Exclude branch destinations, loop entries, positions after DOES> and word entries. Retain `@ ! +!` in code. Only the fast loop advances pc by 2, preserving PC, counts, SEE and other loops.
  - When a directly referenced CREATE word later gains DOES>, revert references to `call`. Per-word flags avoid scanning ordinary DOES> cases.
  - Native L1 still runs words containing variables on the VM without regression. Excludes TO, +TO, CONSTANT and multi-cell or floating-point VALUE.
- Main passed `zig build test` (default and `-Dx11=false -Dnative-code=l1 -Dnative-code-limit-mib=64`). Product Arduboy tests ran 5,213,688 cases in both modes with zero failures.
- i7-8700K (`.work/vm-speed/1492-linux/claude/full/`, `claude/full-intel-out/`, full/base = abb589d/42c38dd, unaligned/aligned) ratios variables 0.694/0.831, variable-traffic 0.675/0.719, value-fetch 0.817/0.790, emulator-like 0.789/0.856 and fixed Arduboy 160.8→137.2 ms (0.853) / 146.0→127.4 ms (0.873).
- Unaligned production-style builds show 1.11–1.22× times for arithmetic, loops, calls and others. perf shows constant loops instructions 17.41G with DSB 10.0G→5.8G and MITE 5.6G→9.8G, indicating layout effects. Aligned ratios 1.00–1.06 reflect alignment nops. Real i7-8700K product slowdowns vary by build layout.
- Worktree `.work/vm-speed/1492-linux/tree` (detached 42c38dd) retains uncommitted changes equivalent to abb589d. Remove if unnecessary. See `tree/.work/1492-linux/phase2/align-build.sh` for aligned builds.

### Next steps

1. Completed 1493.
2. Ask user what to do next (candidate 1503, count sequences in real programs before selecting).

### Workflow (user decisions verified 2026-12-03)

- Ask one question at a time in prose with a recommendation. Avoid dialogs and repeated decisions.
- Compare speed with ordinary gforth (`/usr/local/bin/gforth`), excluding gforth-fast.
- Stop tasks without speed gains. Ask before closing or deleting tque tasks.
- Codex sandbox restricts writes to the worktree. Keep build caches inside it.

## Resume here (2026-12-02 evening, completed through 1572)

### Status

- Latest main `7061943` (1572) matched origin with a clean tree.
- Completed 1570, 1571 and 1572 under 1564 (full native correctness, Linux x86_64). Next 1573 D14 quotation, then 1574 D16 → 1575 D17 → 1576 D11 → 1577 milestone validation.
- Completed work
  - 1570 (D13 dictionary generation) `7d21b21`. Run words containing EXECUTE and callers of DEFER words in the VM (Lemon's decision B, `fd8f0de`). Retain native optimization under 1599.
  - 1571 (D12 FORWARD) `47dde3c`. Generated code checks mutable calls against current Op and jumps directly on matches. Callers defined before resolution use VM. Limit cleanup on native exit to used frames (D13 handoff 4.36→1.99 µs).
  - 1572 (D15 CATCH and THROW) `7061943`. Support native execution inside CATCH and generate THROW. Words containing CATCH use VM. Avoid native entry while halted.

### Workflow

- Codex implements (`codex exec -s workspace-write -C <repo> - < request` without Git). Claude reviews, verifies and measures. Requests and records in `.work/1564/linux/codex-*.md` and `.work/1564/s15xx-notes.md`.
- Claude verification via `.work/1563/verify-linux.sh` (five representative configurations and comparisons of four product emulator tests in both modes, cache `.work/1563/cache-claude`). About 20 minutes.
- **Always include the 64 MiB limit configuration (t5).** Default limit 0 suppresses native generation in normal tests, so only t5 may expose VM differences (one case in 1572). Include in Codex test matrix too.
- Commit and push authorized after validation then. Ask Lemon about tque closure and scope. Announce estimated finish for long work.

### Carryover for 1577 decision

- VM comparator (`--no-native-code`) speed for D19 varies 20–30% with binary layout. Native times match across 47dde3c and 7061943 but `--no-native-code` changed arithmetic 1096→993 ms, loops 955→760 and empty-loop 263→231. Product `-Dnative-code=off` (1128, 986, 297 ms) was slower than both. Current method misses targets with arithmetic 0.81, loops 0.81 and empty-loop 1.145. Against the off build ratios are 0.72, 0.62 and 0.89. Lemon chooses baseline. Records `.work/1564/linux/d19-1572-*.json` and `d19-cmp-*.json`.
- 1572 resolved about 4% overhead on three THROW cases.
- Many LOGO procedures use unsupported locals and floating-point instructions and remain VM-only outside 1564.

## Resume here (2026-12-02, development moves to Linux)

### Status verified 2026-12-02

- Continue on Linux x86_64 per Lemon, tracking tasks under tque 1559.
- Native prototype 1563 completed 2026-12-01. D19 L1 arithmetic 0.60 passed, loops 0.80 missed target (recorded and stopped tuning by Lemon's decision). Summary on Windows in `.work/1563/results.md`.
- Renamed 1564 (full correctness) to specify Linux x86_64. Committed 1570 (D13 dictionary generation) as `7d21b21`. D19 timings on EXECUTE-heavy kernels remain.
- Completed 1598 (Linux x86_64 port, `9c6d7ca`). Linux D21 verification `.work/1563/d21-linux/notes.md`, Codex records `.work/1563/linux-port-notes.md`.
- Much of `.work/1563/` and `.work/1564/` (`plan.md`, `results.md`, `handoff.md` and measurements) resides only on Windows.

### Linux adaptations

- Native code runs on Windows and Linux x86_64. Helper arguments use rcx, rdx, r8, r9 on Windows and rdi, rsi, rdx, rcx on Linux SysV (`src/core/native_abi.zig`). Linux skips unwind registration.
- Pin D19 to CPU 2 (`scripts/benchmark-runtime.py --cpu 2`, same as Linux E2). Retain seven runs, two independent series, δ≤2% and thresholds 0.70× and 1.05×.
- Leave Windows-specific checks (unwind registration, `RtlVirtualUnwind` test and `RtlCaptureStackBackTrace`) for Windows.
- Claude verifies with `.work/1563/cache-claude` on Linux. Procedure `.work/1563/verify-linux.sh` covers five configurations and four emulator comparisons in both product modes. Split zsh arguments with `${=a}`.
- Two X11 tests fail inside the Codex sandbox and pass outside.

### Next steps

1. Finish 1570 by timing EXECUTE-heavy D19 kernels on Linux CPU 2.
2. Continue from 1571 (D12 FORWARD) on Linux.

## Resume here (2026-11-30, fast loop adoption and native prototype)

### Status verified during the 22:00 hour on 2026-11-30

- Latest main commit `d4e8385` (native prototype stage 4) pushed and matched origin.
- **Uncommitted work**. Codex implemented stage 5 of native prototype 1563 (D22 colon call and return). Changed `src/core/native_code.zig`, `native_codegen.zig`, `native_helpers.zig`, `src/forth.zig`, `src/forth_test.zig`, `src/tests/native_code_support.zig`, `native_code_test.zig` and `native_codegen_test.zig`. Added `src/tests/native_calls_test.zig`. Codex records `.work/1563/stage5-notes.md`.
- User stopped Claude's stage 5 validation partway through. Fresh cache `.work/1563/cache-claude-s5` passed three `-Dnative-code=off` configurations (debug=true on and off 1737/1796, debug=false on 1659/1796). Remaining cases were subsequently run (one off, four l0, proof, float=false, core-check and emulator comparisons).
- `zig-out` still contains prototype build `-Dnative-code=l0 -Dnative-code-limit-mib=64`. Rebuild before normal use.

### Resumption procedure

Follow the time-saving workflow below.

1. Check representative stage 5 configurations with fixed cache `.work/1563/cache-claude`. Use `-Dnative-code=l0` debug=true fast-loop=on, same plus proof, `-Dnative-code=off` debug=false fast-loop=off and four emulator tests in product `-Dnative-code=l0 -Dnative-code-limit-mib=64` (native output must match `--no-native-code`).
2. Commit upon success.
3. Request stages 6 (mixed VM and native execution and invalidation) and 7 (L1) together from Codex. Include the review carryover in `native_helpers.zig` function `leaveColon`, currently `returnToCaller(...) catch unreachable`. Return errors via `pending_error` to the error exit. Currently unreachable because `catch_depth==0`, an assumption invalidated by CATCH in 1564.
4. Request stages 8 and 9 (switching and comprehensive differences) together from Codex. Run all configurations before Claude times D19. Implementation plan `.work/1563/plan.md`.

### Decisions on 2026-11-30 (details in DECISIONS.md)

- **Fast loop E2**. Adopted stage 9 (`605b735`) and closed E2 (1512). Made real programs (Arduboy) primary acceptance criteria. Accept and record EXECUTE, CATCH families and empty-loop above limits. Recorded Windows, Linux and indicative macOS results in [VM_FAST_LOOP_DESIGN.md](../design/VM_FAST_LOOP_DESIGN.md) section 16. Arduboy gains Windows +33.7–36.6%, Linux +35.7%, macOS +40.2–43.1%.
- Defaulted `-Dfast-loop` to on (`0f09bd4`). Documented `--no-fast-loop` in both USER_MANUAL editions and CHANGELOG `[Unreleased]` (`4241295`). Sigma lacks `--help`.
- **Native compilation (1559)**. Approved D1–D22 ([Native code design](../design/NATIVE_CODE_DESIGN.md)). Key points follow.
  - Generate at `;`. Generate quotations at outermost `;`.
  - Target L1 and build L0 for comparison.
  - Implement Windows x86_64 → Linux x86_64 → aarch64. Other platforms use VM.
  - Retain every check and match VM errors.
  - Treat Op as authoritative. Exclude machine code from images.
  - Direct jumps for colon calls (D22, continuations in State without host call/ret).
  - Check generation only on return from potentially dictionary-changing operations.
  - Prototype acceptance requires arithmetic and loops at most 0.70× fast loop time, kernels with unsupported instructions at most 1.05× and δ≤2% in both series.
- **Existing optimization tasks**. Defer 1492, 1493, 1495, 1503 and 1513 until native prototype results. Retain all tasks. Continue 1494. Make 1505 wait for 1560.

### Native prototype 1563 progress

| Stage | Work | Commit |
| --- | --- | --- |
| D21 | Windows prerequisites (`.work/1563/d21-notes.md`, `d21-probe/`). CFG disabled, RW→RX→synchronize→execute succeeded, registered unwind supports stack walking | Records only |
| 1 | OS layer (allocate, protect, free, `-Dnative-code`) | `1c94ffe` |
| 2 | x86_64 encoder and fixed host entry | `0c69a00` |
| 3 | Eligibility, L0 and location map (`-Dnative-code-limit-mib`, default 0 disables generation, prototype timing only) | `9c26c60` |
| 4 | L0 execution, VM entry, error exit, `--no-native-code` and proof counters | `d4e8385` |
| 5 | D22 colon calls and returns | **Uncommitted at this point (above)** |

- Prototype disables further native use in the State after rewind, FORWARD resolution, rollback or image load until generation tracking in 1564.
- Decision on documenting `--no-native-code` for users awaits prototype results.

### Open questions

- Windows stage 9 absolute times were 6–8% slower than stage 8 (emulator-like and Arduboy off). Cannot distinguish align(64) from machine conditions because the latter cannot be reproduced.
- Arduboy currently reaches about 40,000 cycles/s (0.25% of 16 MHz). Cannot determine why DECISIONS.md prototypes 1481 and 1483 reached 31–38% because measurement conditions cannot be recreated (1561 notes).
- `RtlCaptureStackBackTrace` stops after two frames even following unwind registration. Cause investigation later waived.
- Design 1561 for shared CPU emulator dynamic recompilation had yet to begin.
- User to choose production native memory limit after measuring prototype usage.

### Time-saving workflow (user instructions 2026-11-30, effective next task)

1. **Reuse verification caches**. Retain a fixed Claude cache such as `.work/1563/cache-claude` across stages. Separate from Codex cache `.work/1563/cache`. Never report Codex results (`cached`) as Claude runs.
2. **Narrow stage validation**. Check three or four representative configurations and emulator comparisons per stage, including `-Dnative-code=l0` debug=true fast-loop=on, same plus proof and `-Dnative-code=off` debug=false fast-loop=off. Run all 13 only at 1563 milestones before timing and at completion.
3. **Combine stages**. Request remaining 1563 work from Codex in two batches, 6+7 and 8+9, accepting larger reviews.
4. **Claude edits small documentation changes directly**. Avoid starting Codex for a few lines. Codex continues implementation and Claude reviews.

User response 2026-12-01. Ask related decisions separately, one at a time. Retain D19 timing conditions (seven runs in both series).

### Workflow notes

- Select the most specific appropriate tque parent. Split cross-machine checks into children per machine. Avoid child dependencies on the parent.
- Claude verifies native stages with a fresh cache independently of Codex results (exclude `cached`).
- Use PowerShell ssh for Linux and Mac. From Git Bash use `/c/Windows/System32/OpenSSH/ssh.exe`. Remote `pgrep -f <name>` also matches the invoking shell.
## Resume here (2026-11-29, core execution speed and Arduboy)

### Status verified during the 09:00 hour on 2026-11-29

- Main `3fc587e` matched origin. Clean tree.
- Codex implements and Claude reviews. In Codex sandbox (`-s workspace-write`), `zig build` fails at `manifest_create AccessDenied`, so Claude handles builds, `zig build test`, emulator tests and timings outside the sandbox and returns results to Codex. Claude Code automatic review rejected running Codex with `-s danger-full-access`.

### Arduboy（tque 1480）

- Completed 1481–1486 and 1498. User chose to keep CPU cores outside Sigma and implement emulators in Forth scripts alone, accepting lower speed if real time is unattainable.
- Actual games reached about 30,000 cycles/s (about 0.2% of hardware 16 MHz). `--profile` attributed about 71% of operations to pin calculations (`AB@GPIO-PORT`, recomputing every port each instruction) and about 83% to `AB@GPIO-UPDATE` and callees.
- User stopped Codex speed work (second 1487 attempt). Saved changes as patch `.work/arduboy/1498-stash/`, verified restoration outside the repository and restored the worktree. Patch documentation reports a preliminary 930,000 cycles/s in 1943 without separate validation. Decide whether to use it in 1496.
- Order is core review (1491) → GPIO cleanup (1496) → timers (1499) → generated code (1500) → real game compatibility (1487).

### Core execution speed (tque 1491)

- Completed 1497 baseline measurements (`3fc587e`). See [VM_SPEED_BASELINE.md](../measurements/VM_SPEED_BASELINE.md). Windows CPU time advances in 15.625 ms steps, so use 150 million iterations. Times relative to gforth-fast were 24× for locals, 19× for variable traffic and 23× for emulator-like.
- **Deferred** 1492 (A, direct variable and VALUE addresses). Codex tried four implementations. All tests passed but almost all timings were 1.12–1.49× baseline. Saved patch `.work/vm-speed/1492-stash/` (19 files, verified restoration).
- 1510 (execution machine code investigation) in progress. Findings follow.
  - Adding just one nonempty case to executor `runOperationsLoop` in its `switch` slows calls about 35% and variables about 25% even if never executed. An `unreachable` case avoids this slowdown.
  - Disassembling a symbol build (`-Doptimize=fast -Dstrip=false`) showed changed register allocation. Variant A (`.work/vm-speed/1510-variant-a/`) reduced live values across the loop, passed tests and ran slower.
  - Unprivileged instruction pointer sampling (`.work/vm-speed/1510-sampling/ripsample.py`) located nearly all added time around the single central indirect jump (40% baseline → 55%). More frequent branch mispredictions were suspected from sample patterns.
- **Question then pending** (later resolved by implementing option 4 in the fast loop). Move 1495 (D) option 4 directly after 1510? Threaded dispatch fetches and jumps indirectly to the next instruction at the end of each case via Zig labeled switch `continue`. Claude recommended moving it forward.
- **Related work verified**. [VM_SPEED_HANDOFF_2026-11-17.md](../archive/VM_SPEED_HANDOFF_2026-11-17.md) had already tried and deferred VALUE paths and cell locals on 2026-11-17. Planning for 1491 overlooked that document. Cross-checked overlap on 2026-11-29. Tasks 1492 (`abb589d`) and 1493 (`55d2bd0`) reimplemented and adopted both on the E2 fast loop.

### Measurement and workflow notes

- Alternate baseline and candidate within the same measurement (give `scripts/benchmark-runtime.py` two `--sigma` options). See `.work/vm-speed/1510-sampling/qb.fs` for short 50M runs.
- Emulator tests emit screen-clearing control codes. Save output to a file and extract `passed ... failed ...` lines with Python. LOGO `test-savesys.fs` runs as a child of `test-logo.fs`.
- Check patches with `git apply` outside the repository (inside, it can finish without applying). Given `core.autocrlf=true`, extract `git archive` with `-c core.autocrlf=false`.
- WPR requires administrator rights. Linux test machine 192.168.12.12 was unreachable via ssh on 2026-11-29 (Linux perf setting `kernel.perf_event_paranoid=2`).
- Pending question then. May Codex read official Microchip and SSD1306 PDF datasheets for Arduboy SPI mode 3 and Timer4?

## Resume here (2026-11-28, version 0.13.1)

- Published 0.13.0 under tag `v0.13.0` (commit `6fb2477`). CI uses Zig 0.17.1. Installer and macOS packages have full and FORTH 2012 variants. Windows installs separate products, adds to PATH and names the FORTH 2012 executable `sigma-forth2012`.
- Later fixed Windows wish lookup to exclude the current directory, pinned workflow actions and updated `VERSION` to 0.13.1 at user request.
- Kept only demos in `examples/`. Moved test scripts to `tests/integration/`, `tests/audio/`, `tests/task/` and `tests/scripts/`. Icons in `assets/icon/`.
- Planned investigation of Windows slowdown and growth in the constants/variables kernel (tque 1467).

## Resume here (2026-11-28, integration acceptance 1057 complete, version 0.13.0)

- Integration acceptance 1057 for all of 613 **passed on 2026-11-28 by Lemon's decision A**. See end of [results ledger](../validation/INTEGRATION_ACCEPTANCE_1057_RESULTS.md) (1,405 passed, 0 failed, 0 pending, 539 inapplicable. Lemon waived 59 supplementary cells and items outside the table). Closed tque 1057, 1415 and 1447.
- Set `VERSION` to 0.13.0 at user request and aligned display examples and CHANGELOG (0.13.0, 2026-11-28). Tag creation, push and packaging followed later.

## Resume here (2026-11-26, task control 1048 complete)

- Task control acceptance **passed on 2026-11-26 by Lemon's option 1**. See [acceptance summary](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.md) sections 2 and 3a for each AC and evidence. Closed tque 1048, 1054 and children 1388–1409 (1388 closed with rationale without implementation).
- Records by platform include [1397](TASK_CONTROL_IMPL_1397.md) and [1407](TASK_CONTROL_IMPL_1407.md) (Windows), [1398](TASK_CONTROL_IMPL_1398.md) (Linux), [1399](TASK_CONTROL_IMPL_1399.md) (macOS) and [1391](TASK_CONTROL_IMPL_1391.md) (single VM). Interim fixes include [1401](TASK_CONTROL_IMPL_1401.md) (embedded line endings), [1406](TASK_CONTROL_IMPL_1406.md) (Linux rendering speed), [1408](TASK_CONTROL_IMPL_1408.md) (submission entry check cache) and 1404/1405 (manual procedure, baseline and loaded pairs).
- Plans Windows/Linux v8 (`377be53a…`) and macOS v6 (`ae2fabd1…`). Judge 60 Hz deadlines from request to completion for each frame (Lemon's option 1).
- Concurrent Windows work such as PDB analysis sometimes pushed I1 publication-to-collection past 100 ms. Repeating with other apps stopped gave a maximum of 72 ms.
- Mac (192.168.12.16) can disappear from the network during sleep. Linux has Xvfb and `kernel.perf_event_paranoid=2` set by Lemon. Mac eslogger requires Terminal Full Disk Access.

## Resume here (2026-11-25, follow-up to task control 1054)

### Status verified during the 21:00 hour on 2026-11-25

- Main `8ad71bb` matched origin. Linux and Mac trees were also `8ad71bb`.
- Completed 1382 and 1383 hardware acceptance runs. Overall acceptance remained pending. See [TASK_CONTROL_ACCEPTANCE_SUMMARY.ja.md](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.md) for AC and OS records. Every then-pending check had a follow-up task and was subsequently verified.
- Completed 1395 (actual composite wait sources and same-process fairness), 1396 (queue endpoints, decision A defines snapshot readiness when `TASK-SNAPSHOT` returns an ID) and 1400 (extension=false exclusion).
- Running at handoff
  - **1390** (single VM A/A′/B framework). Linux Codex was working in the Linux tree without commit authority. On completion read `/tmp/fz-t1390-out.txt`, run `git add -N` on Linux, capture and review the diff and integrate on Windows.
  - **1394** (native display workload and render timing, exit with audio and window open). Windows Codex working in `D:/home/source/zig/forthz` with build.zig, forth.zig, runtime_base.zig and single-vm-ab.py excluded.
- Queued 1391–1393 (single VM timings per OS), 1397–1399 (additional workloads on hardware per OS) and 1401 (embedded library line endings changing executables).
- Apparent worktree changes in `src/host_audio.zig` and `docs/development/IMPLEMENTATION.md` are line endings only. Content matches HEAD. Exclude from commits.

### Workflow (user decisions and guidance)

- Use Codex and Claude Code on each PC where efficient (2026-11-25). See memory `remote-agents-on-test-machines` for invocation, caches and sandbox restrictions. Use PowerShell ssh because Git Bash ssh uses a rejected key. Remote Codex must avoid commits.
- Record pending checks and propose verification methods. Register proposals in tque as required by the procedure.
- Confirm timing schedule with the user before measuring 1396 queue residence, 1391–1393 or 1397–1399.
- Manual checks use `tests/scripts/manual-acceptance-tty.py` (automated by ConPTY/pty). Cleanup targets only the Job Object or dedicated session. An earlier parent-PID-only check stopped an unrelated Brother process. Review every cleanup change and check unrelated process survival before and after runs.
- Manual macOS checks remain pending because descendant process outcomes cannot be fully established. Use native fork/exit tracing in 1399.
- Compare ordinary build .text within one checkout. Different embedded library line endings can change output across checkouts (1401).

### Next steps

1. Review 1390 and 1394, pass tests on three operating systems, commit and close tque items.
2. Check pinned plan hashes (v7, macOS v5 etc.) and agree timing with the user before measuring 1396 residence, 1391–1393 and 1397–1399. Ask user to inspect windows and listen. For Linux display tests log into the desktop and supply `DISPLAY=:0` and Xwayland `XAUTHORITY` (`/run/user/1000/.mutter-Xwaylandauth.*`).
3. Update [acceptance summary](../validation/TASK_CONTROL_ACCEPTANCE_SUMMARY.md) and assess closure of parents 1054 and 1048.
4. Proceed with 1401.

## Resuming work (2026-11-24, task control 1382 hardware acceptance. 1382 and 1383 completed on 2026-11-25)

### Status

- 1382 (parents 1054 → 1048) is todo. No tque update yet. G1 through 06-H (through 1381) are complete, committed and pushed to main (`6a1b387`).
- The 28 changed files for 1382, including this handoff, are **uncommitted** in worktree `D:/tmp/forthz-1382` (detached HEAD `6a1b387`). They are absent from main.
- The Linux machine (`ssh fuk@192.168.12.12`, `/home/fuk/source/zig/ForthSigma`) remains clean at `6a1b387` with the changes removed. Apply the patch for measurement and remove it afterwards with `git apply -R`.
- The user interrupted the post-fix remeasurement that started during the 21:00 hour on 2026-11-24. Neither machine has measurement processes left. Discard the interrupted run from analysis because it is incomplete.

### Workflow decided by the user

- codex implements and fixes changes. Claude reviews them. Send requests to codex using `codex exec -s workspace-write -C D:/tmp/forthz-1382` with a quoted heredoc prompt. Claude handles all git and Linux machine operations. codex performs no git operations.
- Use reduced trial plan A. Run cancellation 100 times per phase, 5 native operations × 3 phases, 1 interactive run of 10 minutes and 3 memory runs. Add trials when the maximum exceeds 80% of the target (plan v3 §6).
- Plan `docs/plans/TASK_CONTROL_ACCEPTANCE_PLAN.md` is frozen at v3, SHA-256 `7b341c1b6f6b12eeab2c6aa5bf31f24cde48c4e8bb555a89856744496dfc6032`. `.gitattributes` sets `-text`. Windows and Linux hashes matched. Changes require another review before freezing again.
- Stop other Windows applications for measurement. Ask the user when to resume. Ask one question at a time in plain text.

### Completed work

- Created instrumentation (`-Dtask-acceptance`, off by default and omitted from normal builds), workloads, runner and English/Japanese instructions. codex addressed all 11 premeasurement review findings.
- Completed full measurements with the original source before fixes on Windows and Linux. Results are in `.work/acceptance/20261124T103616Z-d293af93` and `20261124T114824Z-42f4b3be` (Windows), `.work/acceptance-linux/20261124T104746Z-72d85108` and `20261124T115919Z-67af5f0d` (Linux). See sections 10 and 11 of `docs/development/TASK_CONTROL_IMPL_1382.md` for analysis.
  - Within target were request → stop (maximum Win 1.69ms/Linux 1.23ms), request → collection (72ms/1.46ms), management turn (0.48ms/0.45ms), input → state (0.59ms/0.29ms), Snapshot capture, G2 and I1 submission → publication, startup time and size.
  - Over target were T1 submission → publication (all samples, maximum Win 503ms/Linux 966ms, target 200ms), interactive publication → collection (Win 11,796 and Linux 9,812 samples, maximum about 1 second, target 100ms), Linux G1 submission → publication (2,437 samples, maximum 165ms, target 100ms) and 1 queued cancellation on Windows (54ms, target 10ms).
  - Above 80% and requiring more trials were Windows G1 (87.7ms), publication → collection in collection measurements (91.6ms), Snapshot size 3.6MB and queue_waiting=4.
  - Many creation phases lacked samples. Native ROLL and SEARCH stopped early as infeasible to measure.
- codex made post-measurement improvements (section 12). **Claude has yet to review them.**
  - Workloads now collect in the next main turn after publication (ATICK/APACE and TC-POLL in task-console.fs). Measured intervals remain unchanged.
  - T1 search uses SCAN/SKIP/COMPARE in chunks of up to 64KiB. Added 12 correctness tests.
  - The cause of the 54ms result remains unclear. The improvements leave this case alone for remeasurement.

### Next steps in order

1. Claude reviews the section 12 changes by codex. Main changes are in `tests/scripts/acceptance-fixtures.py`, `tests/task/task-search-worker.fs`, `tests/task/task-console.fs`, `tests/scripts/verify-task-examples.py` and `tests/scripts/diagnose-task-workloads.py`. codex fixes any findings. Claude then runs `zig build test`, `zig build runtime-test`, `verify-task-examples.py` and `check-docs.py`.
2. Confirm when to resume with the user, then repeat measurements. Commands appear in section 12.4 of `docs/development/TASK_CONTROL_IMPL_1382.md`.
   - Both systems run workloads independently 2 times.
   - Windows runs queued 1000 times.
   - Linux runs G1 and T1 diagnostics. Exclude those values from assessment.
   - Generate the Linux patch with `git -C D:/tmp/forthz-1382 add -A -N . && git diff HEAD --binary -- . ':!.work' …`, copy it with scp and run with nohup. Allow about 2.5 hours per OS.
3. Compare results with targets and ask the user these 2 questions separately.
   - Should we change the code or revise targets for remaining overruns?
   - Should we keep missing phases and ROLL/SEARCH pending or change the plan?
4. Give the user one set of manual instructions at a time for real terminal, display, key input and Ctrl+C checks.
5. Integrate into main, test on Windows and Linux, commit and push (authorized at the checkpoint), and complete 1382 in tque. Continue to 1383 (macOS, requires the user's Mac), 1388 (optional) and parents 1054 and 1048.

## Resuming work (2026-11-23, 1037)

- 1037 is at 93%. Physical Linux hotplug 1336, display selection 1345 and common acceptance 1047 are complete. Windows is the remaining runtime environment.
- Split 1342 into children by OS. Linux 1346 inherited the existing 23 successful steps and is done/auto100%. Windows 1347 is todo/auto0%. Parent 1342 remains open at auto50%. No rerun took place during the split.

| Next item | Description | Progress and procedure |
|---|---|---|
| 1347 (parent 1342) | Windows Tk key release regression | 0%. After a normal Windows build, verify all 23 steps of `python tests/scripts/verify-windows-tk-state.py --output <result-JSON>`. Covers minimization after Unmap handling, key release, restore, wish restart and saved apps |
| 1344 (parent 1039) | Windows WINDOW-ON hardware checks | 50%. Check selection before creation, movement while visible, different DPIs, fullscreen movement and disconnecting the target display. See section 1039 of the [detailed design](../design/CORE_EXTENSION_DETAILED_DESIGN.md) |
| 1276 (parent 1043) | Windows frame presentation hardware checks | 0%. Check minimization, immediately after closing, closing while waiting, displays with different refresh rates in Hz and unavailable DwmFlush |

Windows hardware checks require more than Linux results or cross-compilation. After 1347, query completion conditions for parents 1342 and 1042 again and check dependencies for 1043.

This Linux fix addresses WINDOW-CHANGES failing to increment when the RandR update follows the window movement notification. Subscribe to RandR and root work area notifications and discard unrelated root properties before key repeat processing. Normal build succeeded. Host results were 186 passes including 3 new regressions and 17 skips (other tests cached). All 38 display selection steps, synthetic notifications and physical hotplug passed. See [fix and review](../reviews/1037-linux-randr-changes-review-response.md).

Stored the 1361 raw hardware samples in gzip format and linked them by SHA-256 to the operator's subsequent report. A readable summary is separate. See the [final hardware record](../validation/LINUX_DISPLAY_HOTPLUG_VALIDATION.md#最終実機確認完了). Keep code, verification records and this handoff in the same commit.

## Linux physical hotplug complete (1336, 1345 and 1047, 2026-11-23)

- The same final Sigma passed all checks. It moved to the primary display and stayed alive after DP-3 disconnected, closed/reopened while the display was absent, reconnected with the same EDID, stayed on the primary for 10 seconds and moved to the center of the secondary on explicit WINDOW-ON. Size stayed at 320×200. The change count progressed from 2 → 4 after disconnect → 6 after restart → 8/14 after reconnect → 20 after explicit movement.
- Linked the user's subsequent reports “nuita” (unplugged) and “plugged in” to the original JSON SHA-256. The immutable gzip contains 1361 original samples. Readable derived summary and confirmation JSON are separate. See [record and procedure](../validation/LINUX_DISPLAY_HOTPLUG_VALIDATION.md#最終実機確認完了). Original JSON status remains unchanged.
- Updated 1336 and 1345 to done/auto. Rechecked completion of common acceptance 1333–1336 and marked parent 1047 done. 1037 reached 93%. Open leaves are Windows 1344 (display selection), 1347 (Tk key release, parent 1342) and 1276 (frame presentation).
- See the following sections and related documents for the RandR notification fix, 3 regression tests, 38 normal steps, synthetic notification checks and Claude Code review. Include the fix and final hardware records in the same commit as this handoff.

## Missing WINDOW-CHANGES detected on physical Linux disconnect (1336 and 1345, 2026-11-23)

- Observed DRM disconnected, EDID disappearance, 2 → 1 displays and the window surviving on the primary. WINDOW-CHANGES stayed at 2, failing the check. See [record and timeline](../validation/LINUX_DISPLAY_HOTPLUG_VALIDATION.md). This product defect is separate from the earlier intentional failure test.
- When RandR updates its list after ConfigureNotify, the cache becomes stale. Subscribed to RandR screen/CRTC/output/resource changes and root work area/desktop changes, added a fresh query and updated the change count. The 3 regressions and normal build passed, with 186 host passes and 17 skips. Other tests were cached. Synthetic RandR notifications increased the count with dimensions unchanged. The 38 normal display selection steps also passed.
- After the fix, no new disconnect occurred within 300 seconds and the run ended incomplete. Physical acceptance still required the operator's subsequent report. Keep 1336 and 1345 open for now (both subsequently completed). See [review and verification](../reviews/1037-linux-randr-changes-review-response.md).

## Preparing physical Linux hotplug recording (1336 and 1345, 2026-11-23)

- Added `verify-linux-display-hotplug.py`. It compares rectangles, work areas and window position/size between the same Sigma and an independent X connection, observing disconnect/reconnect via DRM status and EDID. It records survival on disconnect, close/reopen without the target, 10 seconds on the primary after reconnect and centering after explicit selection. See [procedure and limits](../validation/LINUX_DISPLAY_HOTPLUG_VALIDATION.md).
- All 6 cases passed, covering preflight, incomplete without action, intentional Sigma nonresponse failure and child cleanup, and rejection of confirmation for preflight/incomplete/optimized mode. Fixed 6 medium findings from Claude Code's review of recording and 3 from the follow-up. Final review found no actual bugs of medium or higher severity. See [response](../reviews/1037-linux-hotplug-review-response.md).
- No physical disconnect detected yet. An explicit operator report after the action is also necessary to distinguish power loss and similar events. Store confirmation separately linked to the original SHA-256. Preserve the original record. Leave 1336 at 50%, 1345 at 90% and 1037 at 92%. Keep physical verification open. Next time, leave the primary connected and follow prompts to unplug and reconnect the secondary DP-3 video cable.

## Claude Code review and additional Linux checks (1037, 2026-11-23)

- At the user's request, commissioned 3 static reviews from Claude Code and fixed findings on deadlines, cancellation, shrinking normal size, repeated requests during transitions, distinguishing ordinary WM restoration and the restoration process. See [response and original reviews](../reviews/1037-linux-window-on-review-response.md). Review 3 found no new medium or higher issues. Also addressed later low-severity findings and an internal flag condition found in runtime checks with a pending WINDOW-ON.
- All 38 steps passed on normal dual displays and all 38 at mixed 1× + 2× scaling. Verified recovery from rejected and pending WM requests and SHOW during movement. After scale changes, wait for both RandR and the later work area update. See [placement](../validation/LINUX_WINDOW_ON_VALIDATION.md) and [mixed scaling and restoration](../validation/LINUX_MIXED_SCALE_VALIDATION.md).
- Linux DISPLAY-RECT and related words use X pixels. With mixed scaling the physical 2560×1440 primary reported 5120×2880 and DISPLAY-SCALE was 0/0. Updated HELP, English/Japanese guides and full word references.
- Repeated 23 Tk state steps, 17 close steps and 6 unsupported frame contract steps successfully with the final executable. Keep raw script JSON output without adding commit information afterwards.
- Rechecked tque. 1037 is at 92%, 1345 at 90% and 1336 at 50%. 1037 remains open. Linux 1345 and 1336 physical disconnect/reconnect and Windows 1276, 1344 and 1342 remain. Normal build and zig build test passed.

## Linux display selection (1345, 2026-11-23)

- Passed 13 steps on the current 2 displays covering WINDOW-ON selection before startup, moving while visible, moving during fullscreen and leaving fullscreen, -1 and invalid numbers. See [verification](../validation/LINUX_WINDOW_ON_VALIDATION.md). Keep the display configuration unchanged.
- Fixed drift to the upper left on leaving fullscreen. Compute the center from normal size and frame thickness. Re-entering fullscreen preserves the stored normal rectangle. The WM still determines restored size. Normal build and zig build test passed.
- 1345 remains open pending physical disconnect/reconnect and other checks. Also outstanding are 1336 scale differences and physical connection changes, and Windows 1276, 1344 and 1342.

## Additional Linux Tk checks (1337, 1303 and 1342, 2026-11-23)

- After a normal build, ran 23 state notification steps, 17 close control steps and 6 frame contract steps sequentially on Linux x86_64/XWayland. All passed. See [verification and results](../validation/LINUX_TK_DISPLAY_VALIDATION.md). No implementation changes.
- Completed 1337. Verified all children of 1267 were complete and closed parent 1267.
- Completed 1303 by verifying the same unsupported behavior on hardware as Windows 1300 and macOS 1304 (Tk reports 0/0 frames and false for waiting, with no native values mixed in). Tk drawing completion notifications remain unimplemented. Verified all children of 1277 and completed parent 1277.
- 1342 is at 50% with Linux complete and Windows remaining. 1037 remains open. Outstanding items are Windows 1276, 1344 and 1342 and Linux 1345 and 1336. Linux display selection 1345 needs WINDOW-ON checks across the current displays and physical disconnection. 1336 needs different scales and physical connection changes.

## macOS GFX-RGB verification (1294, 2026-11-23)

- The `zig build test` test “GFX-RGB draws colors of four bytes each from memory” passed on macOS. Extracted the 1001 background prototype from `sources` in the recorded JSON to `.work/1001/` (SHA-256 matched) and verified it successfully with `measure.py` without `--measure`. All 6 check values matched Windows records. No timing measurements. See [record](../measurements/2026-11-23-background-prototype-macos.json).
- Completed 1294. Parent 1255 reached 100% (still awaiting completion mark). Nearly all work possible on this Mac is done. Remaining work needs Linux (1336, 1303, 1337, 1345, 1342) and Windows (1276, 1344, 1342) machines.

## Display selection with WINDOW-ON (1039, 2026-11-23)

- The user decided the specification and requested support for all 3 systems. Use `WINDOW-ON ( i -- )` (-1 clears selection). Before opening, this selects the display for the next `SHOW`. An open window moves immediately to the work area center. The word returns no success flag. Check `WINDOW-DISPLAY`. For fullscreen, exit fullscreen, move and re-enter. Let the system handle a disconnected display and leave the window in place upon reconnection. Details are in design section 1039.
- Added primitive `GFX-WINDOW-ON` at the end of Builtin. Rebuild older saved applications and dictionary images.
- macOS (1343, complete) passed all scenarios on hardware. AppKit restores the original frame just after leaving fullscreen, so wait 0.4 seconds before moving.
- Windows (1344) and Linux (1345) have code, cross-builds and compiled tests. Hardware checks remain (50% each).
- Accidentally emptied `src/host_window_linux.zig` while working. Restored from HEAD and reapplied changes (diff only +67 lines).
- 1039 is at 66%.

## Common acceptance on macOS (1335, 2026-11-23)

- Ported Linux common checks to `tests/scripts/verify-macos-display-contract.py`. Normal and graphics-disabled executables passed 6 groups (terminal, Tk support matrix, errors, display switching, saved apps and graphics disabled). See [verification](../validation/MACOS_DISPLAY_CONTRACT_VALIDATION.md). Excluded the no-X11 group because macOS has no corresponding build.
- 1335 is complete. 1047 is at 75% (1336 Linux physical configuration remains), 1037 at 80%.
- Almost all display support work possible on this Mac is done. Remaining tasks need Windows and Linux machines (1336, 1342, 1276, 1303, 1337), except 1294 (GFX-RGB background prototype verification) on macOS.

## macOS Tk verification (1288, 1299, 1304 and 1338, 2026-11-23)

- Ported Windows scripts to `tests/scripts/verify-macos-tk-*.py` (`macos_display_test_support.py` manages ownership via process groups). Using Homebrew wish (Tk 9.1.0), verified 23 state steps, 17 close steps, 6 frame steps, 9 viewport cases and interpolation. See [verification](../validation/MACOS_TK_DISPLAY_VALIDATION.md) and records in `docs/measurements/2026-11-23-macos-tk-*.json`. Actions were synthesized from Tcl.
- Fixed stuck keys on minimization. Aqua Tk omits `<FocusOut>` and sends only `<Unmap>`. In `sigma_tk.tcl`, the `.` binding for `<Unmap>` now also calls `sigma_keys_released`. Windows and Linux reruns are task 1342 (under 1042).
- On macOS Tk, `WINDOW-PIXELS` and `WINDOW-IMAGE-RECT` return 0 (Aqua `winfo id` is distinct from the macOS window number).
- Completed these 4 tasks and 1040, 1270 and 1274. 1042 is at 95%, 1037 at 80%.

## macOS WINDOW-FRAMES and WINDOW-PAINT-WAIT (1302, 2026-11-23)

- The parent counts accepted images. The child sends `INPUT PAINTED seq` once after drawing a new image. As on Linux, `WINDOW-PAINT-WAIT` keeps reading while waiting. `VSYNC-WAIT` still returns false (`CVDisplayLink` deprecated in macOS 15, and a child display link requires a pipe round trip per wait. See design rationale).
- Automated hardware test after 50 consecutive SHOW calls reported 51 32 → 51 51 after waiting. SHOW plus wait took about 16.7 ms (60 Hz). Waiting returned false after close. macOS continues drawing while minimized, so waiting returns true (difference from Linux documented in both guides).
- Completed 1302. 1277 is at 66%, 1043 at 55%. Individual native macOS tasks are complete. Remaining work covers macOS Tk (1288, 1299, 1304, 1338) and common acceptance 1335.

## macOS WINDOW-KEEP-OPEN and WINDOW-CLOSE (1328, 2026-11-23)

- The AppKit child keeps atomic flags for deferral and unread deferred requests, decides whether to close in `windowShouldClose:` and sends `INPUT CLOSE-ASKED 1/0`. The parent sends `KEEP-OPEN 0/1` (also at startup) and, when reading `WINDOW-CLOSES`, sends `CLOSES-SEEN`. `WINDOW-CLOSE` uses the existing `close` and does not increment the count.
- Hardware checks by the user showed that deferring and reading prevents closure, `WINDOW-CLOSE` leaves the count unchanged, an unread request allows closure on the 2nd attempt, and without deferral 1 attempt closes the window. Counts went 2→2→4→5.
- Completed 1328. 1267 is at 71% (1337 Linux Tk and 1338 macOS Tk remain), 1042 at 84%.

## 4 macOS state words (1297, 2026-11-23)

- The AppKit child sends `INPUT STATE f m` (`isKeyWindow` and `isMiniaturized`) and uses `windowShouldClose:`, called only for a user close, to send `INPUT CLOSE-ASKED`. Parent `WindowSize` stores open/closed state, keyboard focus, minimization and close count. Close deferral is 1328.
- Hardware checks covered focus entering/leaving and close, reopen and close again with count 1→2. Verified minimization with Stage Manager off (true, unchanged size, false after restore). With Stage Manager on, the minimize button does not minimize. Both macOS and `WINDOW-MINIMIZED?` report false (documented in guide). Corrected the 1266 minimization record in the design because Stage Manager had been active.
- Completed 1297. 1270 is at 83%, 1042 at 80%. Recommended next task is 1328.

## macOS WINDOW-SMOOTH (1320, 2026-11-23)

- The parent sends `SMOOTH 0/1` to the child, including at startup. Child `scaleImage` uses `window_layout.smoothRows` (average over covered area as on Windows and Linux) for noninteger scaling with interpolation. Integer scaling and low memory use nearest neighbor. Added unit tests (173 host passes).
- Hardware check by the user confirmed that shrinking a 1-pixel checkerboard yielded stripes and uneven patches without interpolation and uniform gray with it. No speed measurements.
- Completed 1320 and 1290. 1040 is at 95% (1288 macOS Tk and the remainder of 1272 outstanding).

## macOS WINDOW-FIT and WINDOW-IMAGE-RECT (1286, 2026-11-23)

- Unified AppKit child placement calculations for drawing, mouse and IME candidates using `window_layout.placeFit`. The parent sends `FIT n`, including at startup. The parent computes `WINDOW-IMAGE-RECT` from the 1266 size, image from the last `SHOW` and `WINDOW-FIT`. Added `host_window.fit_available`.
- Hardware checks for 200×120 in 700×500 yielded guide example values for 0/1/2. The user checked appearance visually (this terminal lacks Screen Recording permission and cannot capture windows). Clicks reported 102 61 on the white dot, 1 0 at top left and 7 -12 in the margin.
- Completed 1286. 1040 is at 92%, 1274 at 80% (1288 macOS Tk remains). macOS `WINDOW-SMOOTH` is task 1320.

## macOS WINDOW-PIXELS and WINDOW-CHANGES (1266, 2026-11-23)

- The AppKit child sends content view size in backing pixels via `INPUT WINDOW w h c`. Parent `WindowSize` stores size and change count. Updates occur immediately after startup, on resize, backing scale changes, movement across screens and display configuration changes. macOS `window_state_fn` handles only size and count. The 4 state words, `WINDOW-IMAGE-RECT` and `WINDOW-FRAMES` still return false/0 (1297, 1286, 1302). Added `host_window.state_size_available`.
- Hardware checks covered opening, `WINDOW-SIZE`, fullscreen, mode changes, movement to an external 1× display (320 240), dragging the frame, returning to the primary, minimizing/restoring and the close button. Both guides explain that 1 change can count multiple times (3–5 for mode changes). See design details.
- Completed 1266 and 1041. Added unit tests (171 host passes). Cross-builds for Windows, Linux and x86 macOS, graphics=false tests and document and word reference checks passed.
- Caution — cross-builds overwrite `zig-out/bin/sigma`. Run native `zig build` again before hardware checks.

## macOS drawing test records and decision against additions (2026-11-23)

- 1308, 1313 and 1317 ran staged test executables directly on macOS 27.2.1 (arm64) at `592e5a3`. Core had 1193 passes and 10 skips, host 170 passes and 21 skips, 0 failures. No skips in CLIP!, alpha or rotation tests. Parent 1279 also complete.
- For 1340 (interpolation for scaled copies), 1341 (alpha drawing words) and 1330 (averaging for reduction), the user accepted the recommendation to make no additions. Tested alternatives and documented them in both guides (angle 0 `COPY-ROTATED-RECT` with `IMAGE-SMOOTH`, drawing onto a transparent image and compositing with `IMAGE-MODE` 5, preparing downscaled images in advance). Also completed 1309, 1281, 1283, 1044, 1045 and 1046. 1037 is auto74%.
- 1038 also complete. Next candidate is 1266 (macOS `WINDOW-PIXELS`/`WINDOW-CHANGES`).

## macOS display information hardware checks (1259, 2026-11-23)

- 1259 is done. Implementation spans `8968a66` through `7e660b5` plus the display ID checks in this section. See “Hardware verification of connection and layout changes on macOS” in the [design](../design/CORE_EXTENSION_DETAILED_DESIGN.md) for values and the `DISPLAY-` paragraphs in the [English](../manual/GRAPHICS_AND_SOUND.md) and [Japanese](../manual/GRAPHICS_AND_SOUND.ja.md) guides for users.
- Method. In 1 Sigma process with a native window, logged `DISPLAYS`, `DISPLAY-RECT`, `DISPLAY-WORK`, `DISPLAY-SCALE`, `DISPLAY-HZ`, `DISPLAY-PRIMARY` and `WINDOW-DISPLAY` every 1 second. Compared with a separate Swift process logging CG (`CGGetOnlineDisplayList`, `CGDisplayBounds`, mirroring and mode) and NSScreen (`frame`, `visibleFrame` and `backingScaleFactor`) every 1 second. Recording scripts stayed in a temporary directory outside the repository.
- Configuration. Built-in (CG ID 1, 2×) and external JH-105TF on the left (ID 3, 1×). Every change appeared in `DISPLAYS` within the next 1 second. All values matched the reference.
  - Nonzero edge offset at mixed scales. Moved external display up by -562 pt → `DISPLAY-RECT` y=-1124 (parent 2×). At 1× primary scale, -562.
  - Resolution changes (1280×854, 1600×1066) and backing scale changes at runtime (external 960×640@2x, primary 1920×1200@1x. Used `CGConfigureDisplayWithDisplayMode` with `.forSession` to switch and restore).
  - Mirroring counts as 1 display as in NSScreen. Unplugging leaves 1 display (macOS changes built-in to 1710×1112 pt). Reconnecting restores the same ID and index.
  - Unplugging the external display containing the window made macOS move it and set `WINDOW-DISPLAY`=0. Reconnection restored it to 1. CG and NSScreen differed for about 1 second after disconnection, but Sigma recorded no mixed state.
- Display ID reuse. macOS can assign a disconnected monitor's CG ID to another monitor. The stored display name now combines CG ID and a vendor/model/serial digest (`displayKey` shared by probe and AppKit children). For another monitor `WINDOW-DISPLAY` returns -1. Unit tests passed and hardware checks confirmed stable matching across reconnects of the same monitor. No different monitor was available for hardware checks. 2 identical models without serials are indistinguishable.
- Tests for `host_display_macos.zig` were missing from `zig build test`. Added them to the `main.zig` test list. Existing layout and protocol tests also ran and passed.
- Parent 1038 remains open at auto100%. macOS common acceptance 1335, Tk state words 1299 and close 1338 remain.
- Checks passed. `scripts/check-docs.py` reported 0 findings. `scripts/word-reference.py --check`, `tests/scripts/test-word-reference.py` and `git diff --check` passed. `zig build test` (170 host passes, 21 skips), `-Dgraphics=false` tests (1186 passes, 199 skips), x86_64-macos cross-build and normal build passed.

## Saving PNG with alpha (1339, 2026-11-23)

- The user approved the addition and requested commit and push. SAVE-PNG stays RGB. Added SAVE-PNG-ALPHA and GFX-SAVE-PNG-ALPHA. See [specification and verification](PNG_ALPHA_SAVE.md). Checked every RGBA8 pixel, preservation of transparent RGB, screen opacity, ignoring clip/display color count, CRC/zlib/block boundaries and Sigma reload at 5 sizes each in normal and files-disabled builds. Normal tests had 1373 passes and 25 skips, graphics-disabled 1201 passes and 193 skips, documentation 0 findings. [Review](../reviews/2026-11-23-png-alpha-response.md) found no High/Medium issues.
- 1339 is done(auto100%). 1309 is todo/auto33%, 1037 todo/auto66%. Split 1309 into 1339 for save implementation and verification, 1340 for deciding on alpha interpolation when enlarging, and 1341 for deciding on alpha drawing words. 1309 remains open. Rebuild older saved apps and dictionary images for the new Builtin.
- Windows display support, speed and visual alpha records below used the executable before RGBA saving. Keep those hashes and scope separate from PNG save records using the new executable.

## Continuing Windows display support (2026-11-23, 1295, 1300, 1306, 1310, 1314, 1318, 1326 and 1334)

- Lemon requested Claude Code review and as much uninterrupted progress on 1037 as possible. Explicit permission for speed measurements without further confirmation. No commit, tag or push requested.
- Strengthened [common Windows checks](../validation/WINDOWS_DISPLAY_CONTRACT_VALIDATION.md) to 9 items following review. Use different Tk and native sizes to verify data origin and record scaling, small windows and working_tree. Centralized process cleanup in a dedicated job, checking the KEY gate, KILL_ON_JOB_CLOSE, 0 children on success and time-limited reads.
- [Additional Tk verification](../validation/WINDOWS_TK_DISPLAY_VALIDATION.md) covers 23 state notification steps for 1295 and 17 close deferral steps for 1326. In shared code WINDOW-CLOSE withdraws Tk when selected, and KEEP-OPEN sets both backends. Only WINDOW-CLOSES acknowledges a pending request. A second request before acknowledgment closes the window. Preserve TCL results. Rebuild older saved apps and dictionary images after the Builtin addition.
- Marked 1300 unsupported because the current Tcl protocol lacks drawing completion notifications. With Tk selected, public frame words return 0/0 and false even when native windows coexist. They never reuse native values. Actual Tk drawing completion remains unimplemented. 1318 also documented unsupported Tk WINDOW-SMOOTH by comparing pixels.
- [Speed measurements](../validation/DRAWING_SPEED_VALIDATION.md) compared equal work with/without clipping and rotation at 3 scales × 2 interpolation settings, using independent processes with 1 warmup and 7 measured runs. Checksums matched throughout. These comparisons cover current paths only. They do not measure regressions against earlier code or whole-game speed.
- [Alpha smoke and edge checks](../validation/ALPHA_VISUAL_VALIDATION.md) compared all 614,400 composited bytes from Windows Sigma against independent expectations and checked smoke overlap and edges in generated PNGs (1310). Actual on-screen presentation is separate.
- See [review response](../reviews/2026-11-23-windows-display-response.md) for Claude Code's original findings and decisions. An additional review during work flagged mismatches between intermediate source and older JSON. Repeat verification and regenerate records with the same final executable.
- Final state. 1295, 1300, 1306, 1310, 1314, 1318 and 1326 are done(auto100%). Rechecked all 9 items for 1334. 1037 is todo/auto66%. Normal tests had 1371 passes and 25 skips, graphics-disabled 1201 passes and 191 skips. Actual dictionary comparison, 28 + 424 examples and documentation checks reported 0 findings. Final additional review found no High/Medium issues.
- Registered Linux/macOS Tk close runtime checks as 1337 and 1338. Retain 1303 and 1304, existing Mac-specific tasks, physical display connection changes, undecided 1309 and 1330 and display selection 1039. Included this section's changes in the planned commit for RGBA saving.

## Rechecking outstanding 1303 and 1336 (2026-11-23)

- This section records investigation before continuing on Windows. Display support 1037 remains open. 1303 still requires Tk drawing completion implementation and hardware acceptance. 1336 requires measurements at different scales and physical connection/disconnection. Completing state notifications in 1298 does not close these tasks.
- Reproduced the implementation gap for 1303 with `verify-linux-tk-frame-gap.py`. After 30 Tk SHOW calls and Tcl `update idletasks`, counts stay 0/0 and waiting returns false. Opening native alongside Tk yields native 1/1 and true even with Tk selected. Closing native leaves Tk open and waiting returns false again. This diagnostic script documents a gap. Tk acceptance remains open. Replace expectations upon implementation. See [record](../measurements/2026-11-23-linux-tk-frame-gap.json).
- Preflight for 1336. Both current Mutter displays use scale 1. Verified a proposed scale of 2 for the secondary with `ApplyMonitorsConfig` method 0 (verify only). Left display configuration unchanged. Reproduce with `inspect-linux-monitor-config.py --verify-secondary-scale 2`. In logical layout-mode 1, reducing secondary width from 1920 to 960 also moves primary x from 1920 to 960 to keep them adjacent. See [record](../measurements/2026-11-23-linux-monitor-preflight.json).
- Before applying a temporary configuration for actual measurements, save and validate the original configuration and prepare independent restoration that survives termination of the parent. Record software disabling separately from physical cable hotplug. This verification alone cannot establish acceptance for mixed scaling or disconnect.

- See [Opus 5.5 review response](../reviews/2026-11-23-linux-remaining-response.md). Investigation alone does not approve implementation completion.

## Starting Tk state notifications on Linux (1298, 2026-11-23)

- Started shared Tk implementation on Linux while awaiting Windows 1295 hardware checks. The 4 public words query Tk when selected and native otherwise. Queries alone never start wish.
- Close still withdraws. Absolute-count W control and internal state responses use fixed buffers. Verified heap exhaustion, partial SAVE/restore and lifetime of user TCL results. Received counts survive stop/restart and start at 0 in a new State or saved app. Stop records only bounded W messages without consuming normal input. Cleanup failures retry next time.
- Reproduced stale Tk minimization cache on XWayland hardware. Added a hook preferring ancestor WM_STATE for X11 builds with fallback to Tk values. Each X connection has an overall 2-second timeout and 32-ancestor limit.
- `verify-linux-tk-state.py` passed 23 steps and actual SAVESYS initialization, including a full normal event queue, IME focus, minimize/restore, fullscreen close/reopen and backend switching. Synthetic actions exclude physical buttons and real IME conversion (checks omitted by user decision, 2026-12-31).
- WINDOW-CLOSE/KEEP-OPEN, CHANGES and FRAMES/PAINT-WAIT remain native. Windows 1295 and macOS 1299 hardware checks, Tk close control 1326 and frames 1303 remain. Rebuild older saved images after adding the internal Builtin.
- Final checks. Normal, no-X11 and no-graphics regressions passed (25/25, 24/24 and 22/22 steps), documentation 0 findings. Verified 23 normal GUI steps on hardware. Windows x86_64 GNU and macOS arm64 cross-builds passed. Execution checks are separate.
- See [verification record](../measurements/2026-11-23-linux-tk-state.json) and [review response](../reviews/2026-11-23-tk-state-response.md). This section's changes remain uncommitted.

## Common Linux display support acceptance (1333, 2026-11-23)

- Split the common Linux checks under 1047 into 1333 and verified 3 executables (normal, no X11 and no graphics). `verify-linux-display-contract.py` covers 10 groups including support matrix, errors, backend switching, real SAVESYS fresh startup and positive/negative graphics exclusion controls. Terminate and reap children and wish through owned process groups.
- Added tests in `graphics_test.zig` verifying that restore during execution preserves current fit/smooth/keep-open and display list, clears images and clipping and skips host query/set/close callbacks. For a new State, `restoreFreshImage` confirmed that runtime settings do not carry over from the image and only dictionary library variables retain saved values.
- Verified movement between 2 physical displays with `verify-linux-monitor-moves.py`. Compared the offset between primary-relative DISPLAY-RECT and X root coordinates (currently x=1920) and moved only owned windows. Display ownership, preserved size and increasing change count matched. Kept configuration, scaling and refresh rates unchanged.
- Keep 1047 open. Added common acceptance Windows 1334, macOS 1335 and Linux physical mixed scaling/connection changes 1336. Retain existing tasks for display selection 1039, Tk state notifications and frame presentation and macOS implementation.
- Normal, no-graphics and no-X11 `zig build test` passed (25/25, 22/22 and 24/24 steps. Subtest counts vary with caching). Follow-up resolved initial Opus 5.5 findings. Fixed 2 additional deadline and exit output findings and reran.
- See [verification record](../measurements/2026-11-23-linux-display-contract.json) and [review response](../reviews/2026-11-23-linux-display-contract-response.md). Changes committed in `d63b1cd`.

## Linux paint wait fix and Opus 5.5 review (2026-11-23)

- Completed 1332. Fixed timeouts when restoring after drawing while minimized without counting completion and Mutter/XWayland sending neither MapNotify nor Expose. Request repaint on both public minimized → normal transitions and renderer `paint_deferred`. Reset deferral on recreation.
- Hardware checks with `verify-linux-window-restore.py` covered 2 cases with and without explicitly waiting for initial paint, deferring the 2nd image while minimized, 2/2 after restore and false on close requests while waiting. The test cannot guarantee minimization before initial paint. Added an X-server-independent unit test for restoration before publication.
- The user specified Claude Code **Opus 5.5**. Requested separate read-only reviews of 80aa871 and the initial 1332 draft and rechecked after fixes. “No concrete bugs requiring fixes remain.” Recorded the remaining 0.5-second test wait and scale 1 requirement as limitations. See [original](../reviews/2026-11-23-linux-window-opus55.md).
- Strengthened Tk checks with GetWindowAttributes rejection of pixmap IDs, independent integer scale and centering expectations and verification after destroy/update of a dedicated toplevel. Both guides and full word references explain that XWayland uses X server pixels, potentially different from physical pixels. Documented per-call connections and maximum wait. No connection caching or performance measurements.
- Final checks. `zig build` passed. `zig build test` passed 25/25 steps (182 host passes and 17 skips including the new pre-publication restore test, core cached). `check-docs.py` reported 0 findings. The 2 hardware scripts passed with the final build.
- See [restore check](../measurements/2026-11-23-linux-window-restore.json) and [record including Tk follow-up](../measurements/2026-11-23-linux-window-acceptance.json). Implementation and reviews committed in `8b3160f`.

## Linux display support hardware checks (2026-11-23)

- Physical Ubuntu machine, Linux 7.0.0-43-generic / x86_64, XWayland `:0` under Wayland/Mutter, Zig 0.17.1. Baseline `23b00de`. Implementation and verification records committed in `80aa871`. No timing measurements.
- Completed 1331. Requested minimization and restoration with ICCCM `WM_CHANGE_STATE` (IconicState) and `_NET_ACTIVE_WINDOW`. Verified `WINDOW-MINIMIZED?` changed 0→-1→0 while `WINDOW-OPEN?` stayed -1. No physical button tests.
- Completed 1287. Tk `WINDOW-PIXELS` and `WINDOW-IMAGE-RECT` returned 0, so implemented X geometry queries in Linux `window_size_fn` using `GetGeometry`. Separate connection with 2-second timeout, 0 0 for invalid or destroyed IDs. `verify-linux-tk-window.py` checked 9 cases (3 sizes × 3 settings), before SHOW, during withdraw, invalid IDs and after destruction. Tk integer placement is independent of `WINDOW-FIT`. Physical display scaling and MOUSE were outside scope (checks omitted by user decision, 2026-12-31).
- Normal build passed. Before changes `zig build test` yielded 1357 passes and 27 skips. Afterwards 25/25 steps passed (181 host passes, 17 skips, core cached). `-Dx11=false` build also passed 12/12.
- Added follow-up 1332. In native window minimize/restore checks, `WINDOW-FRAMES` stayed 1 0 and `2000 WINDOW-PAINT-WAIT` returned false. Cause unresolved between environmental conditions such as occlusion and implementation issues. This run cannot establish frame wait acceptance.
- See [results and reproduction source](../measurements/2026-11-23-linux-window-acceptance.json). Rerun Tk with `python3 tests/scripts/verify-linux-tk-window.py`. Keep state notifications 1298 and frame presentation 1303 open pending Tk implementation.

## Comparing standard sound with machines, checking default FPATH and revising distribution scripts (2026-11-22)

### Status

- This section goes in the commit after `2546d43`. The preceding 2 commits (`24415dd` `9582bcb`) and `2546d43` cover that day's work on 1239.
- Commit and push only when Lemon requests it (rule since 2026-11-21).
- `zig build test` passed after the 1243 fix (`src/main.zig`). Subsequent changes involved only scripts and documents. `word-reference.py --check` and `check-docs.py` (0 findings) passed immediately before this section was written.
- Lemon is keeping the current version for now. `VERSION` remains unchanged.

### Work completed that day

- 1239 compares standard sound with machine capabilities. See section 11 of [SOUND_CORE_DESIGN_STUDY.md](../design/SOUND_CORE_DESIGN_STUDY.md) for results and treatment, and “Comparing standard sound with machines (1239)” in [DECISIONS.md](../design/DECISIONS.md) for decisions.
  - A. With `VOICE-HOLD`, specifying the same instrument for an active voice applies current instrument settings while continuing the envelope (pulse width, filter and waveform changes during playback).
  - B. Combined waveforms stay outside standard sound. Play them with `WAVETABLE`. Compressed format decoding belongs to 1188.
  - C. Changed `MASTER-FILTER ( mode hz stage -- )` to 2 serial stages and added 1-pole options (11, 13). The stack effect changed.
  - D. PSG shared envelopes and noise and envelopes shorter than 1 ms remain unsupported.
  - E. Use `VOICE-PAN ( left right voice -- )` for per-voice left/right. Renamed per-instrument left/right to `INSTRUMENT-PAN ( left right -- )`. `AMIGA-SOUND` places voices 1–4 left, right, right, left.
  - F. `FILTER` modes 5–7, `MIXER 1` voice 5 (DMC), library words `NES-SHORT-NOISE` `NES-DMC` `C64-FILTER` `STE-SOUND` `STE-STEPS` `STE-LEFT` `STE-RIGHT` and Amiga minimum period 123.
  - Added listening cases 33–40 to `tests/scripts/listen-standard-sound.py` and repeated the old/new comparison ([measurements](../measurements/2026-11-22-chip-libraries-compare.json)).
- Split 1194 (default `FPATH` checks per OS) into OS-specific tasks. See section 4 of [SOUND_CORE_DESIGN_STUDY.md](../design/SOUND_CORE_DESIGN_STUDY.md).
  - Windows (1244) complete. Checked launch via absolute path, junction and UNC share, plus Lemon's ZIP and installer (including installation directory).
  - 1243. Windows launches via symlink to an executable now use `include` beside the target (in `src/main.zig`, function `windowsLinkTarget`).
  - Linux (1245). Completed 6 WSL launch methods (1249) and Lemon's WSL ZIP (1251). Hardware (1250) also complete. Extracted the ZIP from `build-zip.sh` on Ubuntu 26.04.1 LTS (kernel 7.0.0-43-generic, x86_64). All 6 `verify-default-fpath.sh` cases passed ([measurement record](../measurements/2026-11-22-linux-zip-acceptance.json), ZIP and logs in `.work/1250-linux/`). This completed 1194 on all 3 systems.
  - macOS (1246) complete on hardware (macOS 27.2.1 / arm64 / Zig 0.17.1). `zig build`, `zig build test` (1321 passes, 31 skips), 6 launch methods and library loading passed. Evidence in `.work/1252-macos/`. Fixed relative path calculation in the verification script to account for macOS temporary directory symlinks.
  - macOS packages (1253). Created standard and no-floating-point ZIPs. Verified 22 libraries in each. Both extracted executables passed all 6 launches from another folder and loaded 2 libraries. See [measurements](../measurements/2026-11-22-macos-zip-acceptance.json) for details and SHA256, `.work/1253-macos/` for ZIPs and execution logs.
  - For physical Linux and Mac checks use `tests/scripts/verify-default-fpath.sh` with the path to `sigma`.
- Distribution scripts
  - Removed the version argument from `build-zip.ps1`, `build-installer.ps1` and `build-zip.sh`. Package names always use `VERSION`.
  - At the user's request on 2026-11-22, changed CI and Windows/Linux/macOS ZIPs to 2 variants, full and FORTH 2012 profile. The profile retains standard word sets including floating point and disables graphics/audio/extension. Append `-forth2012` to profile ZIP names. Only full ZIPs include Sigma-specific `include/` and `examples/`. On macOS 27.2.1 / arm64 / Zig 0.17.1 all 4 `zig build test` configurations passed (full 1321/1352 with 31 skips, no float 1240/1311 with 71 skips, new profile 1100/1334 with 234 skips, further reduced 792/1305 with 513 skips). Generated both Mac ZIPs and checked arithmetic and enabled/disabled feature groups after extraction. Both profiles cross-built for Windows x86_64 and Linux x86_64/arm64. Linux arm32 produced a 64-bit atomic error with Zig 0.17.1. Removed it from CI and ZIP targets at the user's request. Artifacts in `.work/profile-validation/`. GitHub Actions and Windows/Linux ZIP generation were pending (subsequently verified). The installer and standalone macOS PKG `-nofloat` option are outside scope.
  - Created `.gitattributes` to check out `*.sh` with LF consistently because `#!` startup failed from WSL.
  - In WSL with the repository in a Windows folder, `build-release.sh` places the Zig cache in `~/.cache/forth-sigma/zig-cache` because renaming inside `.zig-cache` produces `AccessDenied`.
  - Installed Zig 0.17.1 in Lemon's WSL (`~/.local/zig-0.17.1`, linked from `~/.local/bin/zig`. Kept Ubuntu 0.14.1 at `/usr/bin/zig`).
- Documented SNES acceptance in the last section of [SNES_DSP_AUDIO_FORTH.md](SNES_DSP_AUDIO_FORTH.md). Consolidated listening and Ctrl+C checks in `tests/scripts/accept-snes-dsp-audio.py` (no arguments, `--play`, `--interrupt`).

### Pending checks and remaining work

- Listening (2026-11-22, physical Linux). Completed 1240 (cases 33 and 34) and 1241 (cases 28, 36–38 and 40) after Lemon confirmed “as described.” Completed 1242 with Lemon's “OK” for cases 35 and 39, `fur-elise`, `pastoral`, `music` and music from `shmup-amiga` (about 13 seconds of music only without starting the game). For 1237, `music`, `fur-elise` and `pastoral` had “no problems.” Music from `hopper`, `shmup`, `shmup-c64` and `shmup-amiga` (about 13 seconds each without starting the games) received “OK.” Lemon excluded mario under `try/` (stopping BGM and effects) from 1237 on 2026-11-22. Completed 1237 with 7 programs from `examples/`. Listening to mario remains under the Mario port (958 and related tasks). In-game effects were outside the listening checks. See [record](../measurements/2026-11-22-listening-linux.json).
- Comparing old and new, the NES triangle wave frequency derived from zero crossings changed from 220.2 Hz to 281.8 Hz. Since only a linear filter was added, this may reflect the measurement method. The waveform still needs inspection. Listen to the bass pitch in case 25 to check.
- Ran `accept-snes-dsp-audio.py` on Mac with `--play` and `--interrupt` through physical output outside the sandbox. No listening with this script on Windows/Linux (equivalent content already checked in 1175 and 1176).
- Completed 1238 (reset voice MML settings silently) by adding `PLAY-RESET ( -- )` (commit after `3d34d8c`). It stops music and restores startup MML settings for 8 voices, leaving effects and modules running. The primitive uses `SND-GLOBAL` key 10. No listening required because the word produces no sound.
- 1177 (SNES Mac acceptance) completed 2026-11-22 on macOS 27.2.1 / arm64 / Zig 0.17.1. Successful checks included 4 build configurations, 16 configuration comparisons, 6 Forth/native workload comparisons, left/right physical output, Ctrl+C stop and replay and native timings for 6 workloads × 7 runs. The user confirmed audible final playback (“sound came out”). Isolated execution hid the output device and produced silence, so hardware audio tests ran again outside the sandbox. Also fixed a false positive in `src/host_audio.zig` where `AUDIO?` returned true without default output. Minimum speed was 28.04× real time. See [SNES_DSP_AUDIO_FORTH.md](SNES_DSP_AUDIO_FORTH.md), measurement and hardware logs `docs/measurements/2026-11-22-snes-dsp-macos-{timing,acceptance}.json` and `2026-11-22-snes-dsp-macos-final-play.json`.
- 1205 (Mac standard sound hardware playback and 16-voice load). macOS 27.2.1 / arm64. Played 21 standard sound cases sequentially through hardware. Lemon confirmed “no problems.” All 21 silent-mode cases also exited 0 without stderr. Timed the engine alone for 480,000 frames each × 7 runs with 16 voices, reaching square16 129.5×, full16 50.9× and table16 105.8× real time. All 16 voices active in every case, with non-silent, unclipped output. Completed tque #1205. See [load JSON](../measurements/2026-11-22-standard-sound-load-macos.json) and [case records](../measurements/2026-11-22-standard-sound-listen-macos.json).
- Python scripts now always check out with LF (user decision, 2026-11-22. Added to `.gitattributes` the rule `*.py text eol=lf`). Converted 139 CRLF or mixed files in this working folder to LF. Repository contents remain unchanged. Verified direct `#!` startup from WSL with `tests/scripts/verify-debug-outputs.py --help`.
- 1188 (replacing `SNES-FRAMES`). Completed 2026-11-22 when Lemon decided to **keep `SNES-FRAMES` in the core**. Profiled the Forth SNES model on physical Linux and rewrote the frame generator for a 2–3.7× speedup (identical results in all checks. 8 voices at 1.4–1.5× real time, highest-pitch workload 0.74×. With `SNES-FRAMES`, 11–16×). Even adding 3 small core components (decoding, interpolation and FIR) would yield an estimated 2× for 8 voices and 0.9–1.0× at highest pitch. Dropped replacement. Components remained estimates only. See section 12 of [SOUND_CORE_DESIGN_STUDY.md](../design/SOUND_CORE_DESIGN_STUDY.md). Added `tests/scripts/profile-snes-dsp-audio.py`. The rewritten model passed all checks in the standard Windows configuration too. PCM and ARAM for 6 workloads matched Linux and Mac records (2026-12-31, 0.15.10).
  - During `zig build test`, the `host_resize` test (restoring SIGWINCH settings) failed 1 time and passed the next 2 runs without Zig source changes. It compared all 128 bytes of the `sigaction` mask. Output from 3 consecutive WSL failures on 2026-11-22 confirmed differences only from byte 105 onward (outside the kernel-managed region, where the C library leaves existing memory values). Changed the Linux test to compare only the kernel's 8 bytes. Passed 3 consecutive WSL runs.
- 1182 (Apple II Mac acceptance) completed 2026-11-22. macOS 27.2.1 / arm64 / Apple M5 / Zig 0.17.1. 20 independent comparison groups passed with identical results across 4 ReleaseFast configurations. All 19 playback wrapper tests passed in the 3 audio configurations. Timings for 6 workloads × 7 runs ranged from 77.66× real time (speaker) to 7.49× (8 kHz bus writes to card). User confirmed “no problems” with hardware playback and stopping/replaying after Ctrl+C. 0 underruns, 0 handles and no residual processes. See [results and measurements](../measurements/2026-11-22-apple2-audio-macos-acceptance.json). Logs in `.work/1182-macos/`.
- 1180 (Apple II Windows acceptance) completed 2026-11-22. Windows 11 Pro 10.0.26300 (AMD Ryzen 7 7700), Zig 0.17.1, 4 ReleaseFast configurations at `a12b41e`. All 20 comparison groups and 19 playback wrapper tests (3 audio configurations) passed. Results matched across configurations and with Linux (1181). After Lemon stopped other applications, median timings for 6 workloads × 7 runs ranged from 54.30× real time (speaker) to 5.82× (8 kHz bus writes to card). Lemon confirmed “ok” for 3 sounds and Ctrl+C stop/replay (`CATCH=-28`, 0 handles, 0 underruns, no residual processes). Tested Ctrl+C by launching `python` directly from Command Prompt. In a PowerShell script window piping output, Ctrl+C terminated the entire pipeline, invalidating the test (cause not investigated). See “Windows acceptance” in [APPLE2_AUDIO_FORTH.md](APPLE2_AUDIO_FORTH.md) and [measurements](../measurements/2026-11-22-apple2-audio-windows-acceptance.json). Working files in `.work/1180-windows/`. Apple II (1178) is complete on all 3 systems.
- 1181 (Apple II Linux acceptance) completed 2026-11-22. Physical Linux (Ubuntu 26.04.1 LTS, PipeWire via `pw-play`). All 20 comparison groups passed with identical results across 4 ReleaseFast configurations (normal, no debug, no float, no audio). All 19 playback wrapper tests passed in the 3 audio configurations. After Lemon stopped other applications, median timings for 6 workloads × 7 runs ranged from 28.5× real time (speaker) to 2.74× (8 kHz bus writes to card). Lemon confirmed 3 sounds were “as described” and Ctrl+C stop/replay was “OK” (CATCH=-28, 0 handles, 0 underruns, no residual processes). See “Linux acceptance” in [APPLE2_AUDIO_FORTH.md](APPLE2_AUDIO_FORTH.md) and [measurements](../measurements/2026-11-22-apple2-audio-linux-acceptance.json). Added `tests/scripts/measure-apple2-audio.py` and `tests/scripts/accept-apple2-audio.py` for reuse in 1180 and 1182.
- 1179 (Apple II specification, Forth implementation and independent verification) completed 2026-11-22. Lemon chose the “Apple II/II+ (NTSC) internal speaker and Mockingboard (2 AY-3-8910 chips via 6522).” Model in `include/apple2-audio.fs` (prefix `A2-`, 48 kHz stereo, left = speaker + 1st AY, right = speaker + 2nd AY). On physical Linux (Ubuntu 26.04.1 LTS), the `zig build` executable passed 20 independent model comparison groups, 19 playback wrapper tests and 42 shared word checks. A separate Claude review found no High issues, 1 Medium (AY advanced during pin reset, fixed) and 11 Low (10 addressed, 1 retained for consistency with existing wrappers). See [APPLE2_AUDIO_FORTH.md](APPLE2_AUDIO_FORTH.md) for specification, sources consulted and decisions, [measurement JSON](../measurements/2026-11-22-apple2-audio.json) and [review response](../reviews/1179-review-response.md).
  - Lemon accepted the recommendations to keep current behavior (2026-11-22, specification “Decisions”). These cover 6522 timers and interrupts (omitted, so Mockingboard detection and interrupt-driven playback programs cannot run on this model alone), speaker waveform (cycle average without coupling capacitor), stereo balance and volume ratios.
  - Indicative speed only (other apps still running). ReleaseFast card demo reached about 3–4.5× real time. Default `zig build` (Debug) fell short of real time with underruns while sending silence. Formal timing in 1180 and 1181 follows Lemon's approval.
  - Windows (1180), Linux (1181) and Mac (1182) acceptance complete. Procedures use `tests/scripts/accept-apple2-audio.py` (no arguments, `--play`, `--interrupt`) and `measure-apple2-audio.py`.
- 1204 (Linux standard sound hardware playback and 16-voice load) completed 2026-11-22. Ubuntu 26.04.1 LTS (kernel 7.0.0-43-generic, x86_64, Intel Core i7-8700K). Played 21 standard sound cases sequentially through hardware. Lemon confirmed “no problems.” All 21 silent-mode cases exited 0 without stderr. After Lemon stopped other applications, timed the engine alone for 480,000 frames each × 7 runs with 16 voices. Results were square16 63.2×, full16 17.5× and table16 53.2× real time. All 16 voices active in every case, with non-silent, unclipped output. Completed 1201 on all 3 systems. See [load JSON](../measurements/2026-11-22-standard-sound-load-linux.json) and [case records](../measurements/2026-11-22-standard-sound-listen-linux.json). Execution logs in `.work/1204-linux/`.

### Next candidates

1. Completed 1140 (final sound target decisions) on 2026-11-22 and closed parent 999 (core 10, sound chip register writes). Lemon made 3 decisions. Finalize the 8 targets using each document's declared model, defer previously excluded variants and add no machine-independent core components (retain `SNES-FRAMES`). See “Final decisions” in [AUDIO_TARGET_AUDIT.md](../reviews/AUDIO_TARGET_AUDIT.md) for the table and deferred items and “Final sound target decisions (1140)” in [DECISIONS.md](../design/DECISIONS.md). Updated the `SNES-FRAMES` row in the same table to reflect the 1188 decision to retain it in core.
2. Completed 1000 (core 11, direct color pixel transfer) on 2026-11-22. Added `GFX-RGB ( addr w h stride x y key -- )` to core (4 bytes per 1 pixel in `$RRGGBB`, `stride` is row spacing with 0 meaning w×4, color key supported, no flipping or enlargement. Lemon's decision). Windows passed `zig build test`, `-Dgraphics=false` variant of `zig build test`, `-Dfloat=false` variant of `zig build`, `word-reference.py --check` and `check-docs.py` (0 findings). No Linux or macOS runs or timing measurements. See “Implementation” in section 11 of [EMULATOR_CORE_PLAN.md](../plans/EMULATOR_CORE_PLAN.md) and “Direct color pixel transfer (1000)” in [DECISIONS.md](../design/DECISIONS.md). Check files in `.work/1000/`.
3. 1001 (core 12, drawing support) completed 2026-11-22 (Lemon decided the measured cases needed no core operations. Add tasks if gaps emerge). This also completed 1003 (emulator extensions). Registered Linux/macOS checks of `GFX-RGB` as 1255 (child of 1057). The prototype resides in `.work/` outside Git. On other machines extract it from `sources` in the measurement JSON. Next candidates are the remaining parts of 613 (core extensions, 50%), namely 1037 (game display support starting with display information 1038) and 1048 (task control starting with method comparison 1049), or Mario port 381. Measurements used 1 NES-like background screen prototyped in Forth on Windows (2026-11-22, after Lemon stopped other applications). Decoding 1 pixel at a time took 4277 µs (about 26% of 1 frame at 60 Hz), packing 8 pixels in 1 cell took 691 µs (about 4%), converting color indices to 32 bits took 1969 µs (about 12%) and transferring to images took about 25 µs for both `GFX-INDEXED` and `GFX-RGB`. No core operation emerged for this background. Measurements excluded sprites, priority and 4 or more bitplanes. See section 12 of [EMULATOR_CORE_PLAN.md](../plans/EMULATOR_CORE_PLAN.md) and [measurements](../measurements/2026-11-22-background-prototype-windows.json) (including prototype source). Prototype in `.work/1001/` (`bg.fs`, `measure.py`).
4. 1038 (display information). Windows implementation complete (2026-11-22, commit after `d337c97`). Words are `DISPLAYS ( -- n )` `DISPLAY-RECT` `DISPLAY-WORK` `DISPLAY-SCALE` `DISPLAY-HZ` `DISPLAY-PRIMARY` `WINDOW-DISPLAY` (Lemon chose 1 stored set with a word per value, physical pixels, denominator 0 for unavailable values, Windows first). Passed `zig build test`, `-Dgraphics=false` variant of `zig build test`, `-Dfloat=false` variant of `zig build`, Linux and macOS cross-builds, `word-reference.py --check` and `check-docs.py` (0 findings). Checked values on this machine's 4 displays (all 100%). Mixed scaling (1257) complete. With Lemon setting 1 display to 150%, `DISPLAY-RECT` returned physical pixels (1920×1080), `DISPLAY-SCALE` returned 3 2 and dragging changed `WINDOW-DISPLAY` from 0→2→0→1→0. Checked connection changes (1261) 1 time. Removing 1 display (number 3) changed `DISPLAYS` to 3. Remaining numbers stayed unchanged and positions changed. Reconnection restored the original state. Disconnecting the window's display or the primary remained for display selection 1039 (window's display later checked in 1344, primary checked 2027-01-01, tque 4681). Lemon closed 1261. Tk (1260) complete. Tk provides only primary display and desktop dimensions, and mixed scales make its coordinates differ from physical pixels. Pass Tk's window ID (`winfo id .`) to the host and ask Windows for the owning display (`GFX-WINDOW-DISPLAY ( id -- i )`). Lemon dragged a Tk window and confirmed `WINDOW-DISPLAY` changed 0→2→0→1. This machine's `wish` is `C:\msys64\ucrt64\bin\wish.exe`, absent from PATH and `SIGMA_WISH`. Specify it with `TCL-PROGRAM`. Remaining tque children of 1038 are Linux (1258) and macOS (1259), each including Tk. See section 9.1 of [CORE_EXTENSION_DETAILED_DESIGN.md](../design/CORE_EXTENSION_DETAILED_DESIGN.md). Prototype and verification files in `.work/1038/`.

5. 1041 (actual size and change notifications). Windows implementation complete (2026-11-22, commit after `18b1e4f`). Words are `WINDOW-PIXELS ( -- w h )` and `WINDOW-CHANGES ( -- n )` (Lemon chose count and current values without a queue, no scale word and native windows on Windows first). The executable showed size changes and count increments of 1 on opening, `WINDOW-SIZE`, fullscreen and restore. Remaining checks include dragging the frame, moving to a differently scaled display, configuration changes, minimization and close. See tque children of 1041 (Tk, Linux, macOS, remaining Windows checks) and section 9.2 of [CORE_EXTENSION_DETAILED_DESIGN.md](../design/CORE_EXTENSION_DETAILED_DESIGN.md).
6. Codex review (2026-11-22, requested by Lemon). Read-only review of `d337c97` `a704778` `18b1e4f` found no High, 2 Medium and 2 Low issues. Marked scaling unknown on DPI context switch failure, read host window display ownership from values stored by the window thread, aligned documentation with conditions for `DISPLAYS` returning 0 and added large stride and extreme coordinate tests for `GFX-RGB`. Remaining tests cover `GFX-RGB` execution limits, Tk paths and Win32 structure sizes. Further review of 1041 found no High, 2 Medium and 1 Low issue. Made `WINDOW-PIXELS` width and height simultaneous (primitive `GFX-WINDOW-STATE ( -- w h n )`), delayed the first `SHOW` return until display and fullscreen application and documented size units on older Windows. Use the request form in “Commands to use” (`codex exec -s read-only … < /dev/null`).

7. 1042 (window state notifications). Windows implementation complete (2026-11-22, commit after `c33017c`). Words are `WINDOW-OPEN?` `WINDOW-FOCUSED?` `WINDOW-MINIMIZED?` `WINDOW-CLOSES` as decided by Lemon (2026-11-22). Close behavior unchanged. Completed remaining 1041 checks (1263) with external window control script `.work/1042/drive.ps1`, including resize, movement across 4 displays (size increased 1.5× on the 150% display), minimize, maximize, close and reopen. Addressed Codex review (no High, 1 Medium, 2 Low). Initial `SHOW` succeeds only after display and fullscreen application (timeout fails and discards late windows), corrected fullscreen focus documentation and added Windows tests. Also implemented actual Tk window size (1264). During Tk display `WINDOW-PIXELS` returns physical pixels (Tk 640×400 yields 800×500 on a 125% display). `WINDOW-CHANGES` excludes Tk window changes. Addressed Codex review (no High, 3 Medium, 2 Low). Avoid starting Tk before display (`GFX-TCL?`), return no size if switching fails and remove the claim of never missing changes. Values of `MOUSE` (1273) matched calculations for all 3 placements in 3 cases (primary, 125% display, fullscreen). Display configuration changes (1268) increased `WINDOW-CHANGES` on all 4 occasions covering removal and restoration of 1 display and changing another display's scale (on restoration the increase lagged the list change by about 0.25 seconds). No resolution change test (outside scope by user decision, 2026-12-08). Remaining items are close deferral (1267), Tk, Linux and macOS.

8. 1040 (viewport and scaling). Windows implementation complete (2026-11-22, commit after `743dbdd`). Words are `WINDOW-FIT ( n -- )` (0 preserves aspect ratio, 1 integer scaling, 2 fill) and `WINDOW-IMAGE-RECT ( -- x y w h )` as decided by Lemon (2026-11-22). Read screen pixels with `.work/1040/look.ps1` to verify all 3 placements. Remaining items are 1:1 placement, margin color and interpolation (1272), hardware checks of `MOUSE` pixels, Tk, Linux and macOS.

9. 1043 (frame presentation). Windows implementation complete (2026-11-22, commit after `2fe8292`). Words are `WINDOW-FRAMES ( -- shown painted-through )` `WINDOW-PAINT-WAIT ( ms -- flag )` `VSYNC-WAIT ( -- flag )`. `SHOW` unchanged. Lemon decided word interfaces (2026-11-22). The executable confirmed painting lagged behind consecutive nonwaiting `SHOW` calls, caught up with `WINDOW-PAINT-WAIT` and took about 2 seconds for 120 calls of `VSYNC-WAIT` (60 Hz). Addressed Codex findings for 1040 (mouse pixels and IME position after placement changes). Also addressed Codex review (1 High, 4 Medium, 1 Low). `VSYNC-WAIT` calls `DwmFlush` in a dedicated thread and waits up to 0.1 seconds. Advance paint count only after drawing the entire image. The host owns the `WINDOW-PAINT-WAIT` deadline. Destruction wakes waits. Load system DLLs from the system folder. Checked `WINDOW-PAINT-WAIT` while minimized, after restoration and after close using `.work/1043/drive.ps1`. Remaining tque children of 1043 cover closing during waits, different refresh rates, Tk, Linux and macOS.

10. 1044 (clipping). Implementation complete (2026-11-22, commit after `74a47eb`). Words are `CLIP! ( x y w h -- )` `CLIP@ ( -- x y w h )` `NO-CLIP`. Added clipping to all 9 pixel-writing core primitives. `PAINT` stops at the drawable boundary. OS-independent with no host changes. Lemon decided the interfaces (2026-11-22). Addressed Codex review (no High, 1 Medium, 2 Low). Used 128-bit arithmetic for scaled copy start, added copy and `CLIP!` tests and corrected `CLS` documentation. Remaining checks cover combinations with GUI words and performance impact (ask Lemon before measuring).

11. 1046 (per-pixel alpha). Implementation complete (2026-11-22, same next commit as 1044). Words are `IMAGE-KEEP-ALPHA ( flag -- )`, modes 4 and 5 of `IMAGE-MODE`, `GFX-ALPHA-PSET ( x y a -- )` `GFX-ALPHA-CLS ( a -- )` `GFX-IMAGE-ALPHA@ ( img x y -- a | -1 )`. Internal format unchanged and screen always opaque. Existing tests pass unchanged. OS-independent with no host changes. Lemon decided the interfaces (2026-11-22). Addressed Codex review (no High, 1 Medium, 4 Low). Separated alpha-preserving load into primitive `GFX-IMAGE-LOAD-ALPHA` to preserve `GFX-IMAGE-LOAD` argument semantics, fixed 3 documentation passages and added tests. Sprites, GUI, `PIXEL-HIT?` and text still ignore alpha. Remaining (1281) are saving PNG with alpha, deciding on alpha support in existing words, visual checks with actual images and a BMP alpha mask fixture.

12. 1045 (rotation and arbitrary scaling). Implementation complete (2026-11-22, same next commit as 1044 and 1046). Words are `COPY-ROTATED-RECT` `PUT-ROTATED` `IMAGE-SMOOTH`. Angles use 1/100 degree and scales 1/1000 units, with integer arithmetic throughout (`src/core/graphics_rotate.zig`). Lemon decided the interfaces (2026-11-22). Saved and inspected pictures with `.work/1045/picture.fs`. Addressed Codex review (no High, 3 Medium). Broadened the scan range (edges clipped at 64×), advanced positions using quotient and remainder to prevent accumulated error and matched noninterpolated pixel placement to `COPY-RECT`. Remaining work includes timing (ask Lemon before measuring) and Linux and macOS tests. This completes Windows and shared implementation of display support 1037 features (1038–1046). OS hosts (Linux, macOS, Tk) and 1047 (common specification and acceptance checks) remain.

22. 1285 and 1319 (`WINDOW-FIT` and `WINDOW-SMOOTH` in Linux windows). Implemented with the Windows calculations (`window_layout`) (2026-11-22, same commit as 1265). On WSL verified by reading window pixels from X (`.work/x11ctl.py` command `row`). Added Linux close deferral (1327), obtaining the same values with the Windows procedure. Added Linux frame presentation (1301, `WINDOW-FRAMES` and `WINDOW-PAINT-WAIT`. `VSYNC-WAIT` remains false). Remaining Linux work covers Tk.

21. 1265 and 1296 (Linux window state). Added `WINDOW-PIXELS` `WINDOW-CHANGES` `WINDOW-DISPLAY` `WINDOW-OPEN?` `WINDOW-FOCUSED?` `WINDOW-MINIMIZED?` `WINDOW-CLOSES` `WINDOW-IMAGE-RECT` for Linux X windows (2026-11-22, commit after `8154b8e`). Verified resize, movement between monitors, close and reopen in WSL. Minimization remains unresolved in WSL (1331). **WSL verification notes**. Since `/tmp` disappears when WSL sleeps, build in `~/.cache/sigma` (`.work/wsl-test.sh`). Manipulate windows with `.work/x11ctl.py` (Python controlling X directly via `move` `size` `iconify` `map` `delete` `where`). Tools such as xdotool are absent. Windows `SetWindowPos` and WM_CLOSE had no effect on WSL windows.

20. 1258 (Linux display information). Implemented `DISPLAYS` with X RandR 1.5 (2026-11-22, commit after `1a00c60`). On Ubuntu in WSL (WSLg), it returned 4 displays matching `xrandr` and Windows. Scaling is unavailable because the X server lacks this information. Response parsing in `src/display_randr.zig`, queries in `src/host_display_linux.zig`. With no windows open, WSLg sometimes reports 1 display at 640×480 (opened a window before comparison). Linux window words such as `WINDOW-DISPLAY` were implemented in 1265 and 1296 (21).

19. 1323 (visual rotation/scaling of large images). Rotated a 640×480 image and inspected the PNG (2026-11-22). At 1.3× it looked correct with smoother lines under interpolation. At 0.45× thin lines break without interpolation, and even with interpolation intensity varies because only 4 surrounding pixels are read. Lemon must decide whether to average over the covered area when shrinking (1330).

18. 1322 (BMP alpha). An existing test file already had a BMP alpha mask. Added only a loading test with `IMAGE-KEEP-ALPHA` (2026-11-22, same commit as 1321). No implementation changes.

17. 1321 (clipping with other libraries). Added tests and documentation without code changes (2026-11-22, commit after `1a00c60`). `DRAW-SPRITES` counts per row independently of `CLIP!`. Clipping affects only drawing for GUI words. Mouse-sensitive regions stay unchanged. `zig build test` also passed on Linux in WSL.

16. 1267 (close deferral). Lemon decided each item individually. Implemented in windows on Windows (2026-11-22, commit after `95a34c6`). Setting `WINDOW-KEEP-OPEN ( flag -- )` true keeps the window open on a user close and increments `WINDOW-CLOSES`. Programs close it with `WINDOW-CLOSE ( -- )`. Another close attempt before the program reads `WINDOW-CLOSES` closes the window. Verified by sending `WM_CLOSE` externally. Registered Tk, Linux and macOS children. Split tque tasks per machine and type of work (Lemon's instruction. Work possible together on Windows and WSL Linux can share 1 task. WSL has Zig 0.17.1, WSLg and wish). Following Codex review (1 Medium, 1 Low), read and acknowledge the count atomically under the same lock (primitive `GFX-WINDOW-CLOSES ( -- n )`). On WSL Linux (Ubuntu, Zig 0.17.1), `zig build test` passed 3 times (launch with `bash -l` to avoid old Zig 0.14.1. Cache and output in `/tmp`. See `.work/wsl-test.sh`). Linux `GFX-RGB` checks (1324) also complete. In WSL `zig build test` passed, and background prototype comparison (`python3 .work/1001/measure.py /tmp/sigma-out/bin/sigma` without timing) matched expectations for all 6 operations (executable SHA-256 `1165154d4a33c0b3781711f9ee20c62660aad79b6716914fb63adead3f0eded7`, procedure `.work/wsl-rgb.sh`). macOS remains under 1294. Lemon also operated the real close button, Alt+F4 and fullscreen (1329), confirming expected behavior.

15. 1272 (remaining viewport items). Lemon decided each item separately (2026-11-22, commit after `d48d2e2`). No words for 1:1 placement, margin color or coordinate conversion. Added `WINDOW-SMOOTH ( flag -- )` for interpolation when enlarging or shrinking into the window (default false, windows on Windows). Rotation `IMAGE-SMOOTH` unchanged. We chose area averaging and Lemon approved it on 2027-01-01. Checked display pixels. Measured rendering time (1289) in release builds. Averages over 200 frames were 1.5–6 ms true and 0.2–0.8 ms false (same at integer scales). See `docs/measurements/2026-11-22-window-smooth-windows.json`. Reducing divisions (1292) brought true to 0.9–4.3 ms (median of 200-frame means with identical pixels, record `docs/measurements/2026-11-22-window-smooth-faster-windows.json`).

14. 1284 (Tk window viewport). `WINDOW-IMAGE-RECT` now returns physical pixel rectangles for Tk windows too (2026-11-22, commit after `b5c7ddf`). `WINDOW-FIT` has no effect in Tk. Tk supports only integer scaling of images, so placement continues to preserve aspect ratio at integer scales. Lemon approved our recommendation on 2027-01-01. Split 1274 into 1284–1288 (1285 Linux, 1286 macOS, 1287 Tk Linux, 1288 Tk macOS).

13. 1047 (common specification and acceptance checks). Documented support matrix and common conventions (2026-11-22, commit after `862d925`). Added “Availability of display and window words” to both user guides. Section 10.4 of [CORE_EXTENSION_DETAILED_DESIGN.md](../design/CORE_EXTENSION_DETAILED_DESIGN.md) covers capability queries and errors, state ownership and dictionary images, acceptance status and words awaiting Lemon's approval (all later approved on 2027-01-01). Verified Windows table values with `.work/1047/table.fs` (without the host's own window open). Following Codex review (no High, 3 Medium, 2 Low), revised table conditions, errors for `DISPLAY-` words and state retained during restore into a running Sigma. Keep 1047 open until Linux and macOS hardware checks finish. With Codex feedback Lemon decided word names and stacks individually, renaming 8 words and adding 9 constants (DECISIONS.md “Display support word names” and last table in design section 10.4). Removed previous names. Decide the `IMAGE-SMOOTH` name alongside 1272. Lemon approved 1264 (Tk `WINDOW-PIXELS` units) on 2027-01-01.

## Sound redesign — standard sound and machine libraries complete, V-STEPS uncommitted (2026-11-21)

### Status

- Latest commit `58bc7ba` (`git status -sb` shows `## main...origin/main`). At the time of writing, tque 1206 changes for `V-STEPS` remain uncommitted (core, 7 libraries under `include/`, tests, HELP, translations, design, DECISIONS.md, word list, comparison script `tests/scripts/compare-chip-libraries.py`, `tests/data/chip-compare/` and `docs/measurements/2026-11-21-chip-libraries-compare.json`). Await Lemon's instruction to commit and push.
- On 2026-11-21 Lemon said “Do not commit or push without instructions.” This revokes the previous “commit and push after each task.” Continue Codex reviews and commit only on request.
- Immediately before writing this section, `zig build test`, builds with `-Daudio=false`, `-Dfloat=false` and `freestanding`, `word-reference.py --check` and `check-docs.py` (0 findings) passed.

### Work completed that day

- 1189 (core standard sound). 16 voices (`PLAY` uses voices 1–8, `SFX` uses 9–12, MOD uses 13–16), instrument words, global effects (including `REVERB`) and voice state words (including `VOICE-OSC`). Removed machine settings and machine-name words from core (old primitives retain names and positions and return -21). Commits `e90b6f6` `e40574c` `5473ad3`.
- 1201/1203 (Windows listening and 16-voice load). Lemon approved 21 listening cases. Engine-only load with all features and 16 voices ran at 32.5× real time ([measurements](../measurements/2026-11-21-standard-sound-load.json)). 1202. Output saturates with 16 voices at `V12`. Leave as is by user decision.
- 1190 (effect interfaces and machine sound libraries). Added to core `PITCH-PERIOD` `PITCH-STEP` `VOLUME-STEPS` `DUTY-STEPS` `INTERPOLATION` `VOICE-LIMIT` `MIXER` `OUTPUT-BITS`, plus for `SOUND` the word `VOICE-HOLD` (primitive `SND-HOLD` appended to Builtin) and `NOISE-RATE`. Added to `include/` the files `chip-sound.fs` (`STANDARD-SOUND`), `msx-sound.fs` (`MSX-SOUND` `SOUND`), `st-sound.fs`, `nes-sound.fs`, `c64-sound.fs`, `scc-sound.fs` (`SCC-WAVE`), `amiga-sound.fs` (`AMIGA-FILTER`) and `chips.fs` (`STYLE` and constants `MSX` through `AMIGA`). Commit `9e5860a`.
- Corrected MML `S` and `M` timing to 256×M÷1789773 seconds for 1 rise or fall (previously 16× too long, user decision A).
- 1207 (library listening). Lemon approved cases 3 and 22–32 on Windows.
- 1206 (comparison with machine settings before removal). Pitch, waveforms and harmonics mostly matched. Differences in `V` response prompted addition of `V-STEPS ( addr n -- )` (user decision A). Each library now sets the old table (uncommitted). Rechecking cases varying `V` showed only a constant gain difference per machine. Leave overall gain unmatched.
- See the “Core sound redesign” table in [DECISIONS.md](../design/DECISIONS.md) for decisions, section 3.10 and the end of section 4 of [SOUND_CORE_DESIGN_STUDY.md](../design/SOUND_CORE_DESIGN_STUDY.md) for details.
- Committed `docs/plans/LITERATE_PROGRAMMING_CONCEPT.md` (Lemon's concept) in `58bc7ba`.

### Pending checks and remaining work

- `V-STEPS` changed machine library `V` levels (e.g. MSX `V12` is louder). Listening cases 22–28 have yet to be repeated after this change.
- MSX O7 A. Old period 31 (truncated, 3608 Hz), new period 32 (nearest, 3496 Hz). MSX BASIC also rounds to period 32 (verified 2026-12-31 against MSX BASIC 1.0 and 2.0 ROM disassembly references).
- Library gaps (design section 4) include 4 NES duty cycles and the noise period table, Amiga per-voice stereo placement, PSG envelope (1 ms resolution) and noise shared across 3 voices, the C64 filter, SID 8-bit noise and the SID 16-bit limit.
- Open tasks include 1204 and 1205 (Linux and Mac listening and load), 1237 (listening to programs rewritten in 1192), 1238 (whether to add an MML reset word), 1239 (comparing standard sound to machine capabilities), 1188 (replacing `SNES-FRAMES`, confirm before measuring), 1194 (default `FPATH` checks on each OS), 1179–1182 (Apple II) and 1140.
- Recommended next task is 1192 (fix broken programs).

### Commands to use

- Listen with `python tests/scripts/listen-standard-sound.py zig-out/bin/sigma.exe [--case N] [--list] [--silent]`. 32 cases (1–21 standard sound, 22–32 machine libraries). `--silent` checks operation alone at volume 0.
- Load tests use `zig build sound-load-check -Doptimize=ReleaseFast` followed by `python tests/scripts/measure-standard-sound-load.py zig-out/audio-check/x86_64-windows/sound-load.exe`. Use `--measure` only after Lemon stops other applications.
- Compare with `python tests/scripts/compare-chip-libraries.py [--new COMMIT|WORKTREE]`. Creates and removes its own worktree in `.work/1206/run-*`. The new settings are rewritten in `new_probe.zig` without reading `include/` (update `new_probe.zig` and corresponding `audio_test` checks when changing libraries).
- Run Codex review with `codex exec -s read-only -C . -o <scratchpad>/codex-<task>-final.txt "<request>" < /dev/null` in the background.

### Working notes

- Bash heredocs collapse `\\` to `\`. Write Zig strings or Python scripts to files with the Write tool before running or fix them with Edit.
- Combining `check-docs.py` output with other command output in one file erases earlier lines. Run and check separately.
- Forth locals are case-insensitive. Avoid collisions with word names (e.g. `noise` and `NOISE`). This left 1 extra stack item in `msx-sound.fs`.
- For the word list run `python scripts/word-reference.py --record-reviewed-sources`, generate with `--sigma zig-out/bin/sigma.exe` and verify with `--check --sigma ...`. Register new words in `words_audio.zig` under `library_words`. Without a valid example line in tests, “usage examples missing” appears.


## SNES Windows and Linux complete, Mac 1177 remaining, confirm Apple II scope next (2026-11-20)

For Linux 1176 Lemon confirmed low left → high right and physical Ctrl+C stop/low tone replay. CATCH=-28/handle0/accepted155136, replay98304/underrun0/stack0/code0/no timeout. Recorded Linux speed and size for 4 configurations and 6 normal workloads. Completed 1176 within the established Ubuntu26.04.1/WSL2→pacat/PulseAudio/WSLg scope. Physical Linux/direct ALSA remain outside this pass. See [specification and results](SNES_DSP_AUDIO_FORTH.md), [full results](../measurements/2026-11-20-snes-dsp-os-acceptance.json) and [follow-up review](../reviews/1176-linux-followup-claude-review.md).

Reproduced the missing LEFT line in the first supplementary silent log as a capture loss from mixing readline and communicate on POSIX. Preserved the original log. A silent functional rerun collecting complete files confirmed both labels, AUDIO?=-1 before and after and all statistics. Recorded Sigma as pacat's parent. Only the recording helper changed. Sound engine and executable stayed unchanged. Added Linux launcher hashes before/after execution and the snapshot hash. Unified latest status. Follow-up review found no blocking High/Medium issues after these changes (status update conditions met).

No Sigma/pacat processes remained. Sent SIGTERM to the owned WSL sleep1800 after matching PID310 and cmdline. Confirmed Windows controller29088 exited. No additional persistent keepalive process started. Distinguish the older actual-run helper snapshot from the later metadata correction.

1174/1183/1175/1176 complete. Mac 1177 and parent 1173 remain open, parent auto80%. Retain the initial Windows continuous test failure and limitations of virtual default output and unidentified physical device. Before 1179 agree on target model/additional sound hardware with the user. Proposed starting with the original Apple II (NTSC) built-in speaker and treating Mockingboard and IIgs DOC separately. Apple II implementation has yet to start and the proposal awaits approval. Checked cached Redbook C030/PEEK toggle references and current tasks 1178/1179. Changes were uncommitted when recording verification. The user requested commit/push. Verify publication via Git HEAD/origin. Temporary helpers in .work. Historical entries follow.


## SNES Linux stereo confirmed, awaiting permission to start physical Ctrl+C (2026-11-20)

Linux/WSL low left → high right completed with 98304 frames/handle0/underrun0/stack0/code0 each. Recorded Lemon's OK as human confirmation. After approval, use .work/1175-1176/launch-linux-interrupt.ps1 to open a new SNES Linux Ctrl+C test window. Listen to the high tone for about 1 second and press Ctrl+C once in that window. Verify about 3 seconds of low tone after 500ms, CATCH=-28/handle0 and replay98304/underrun0/stack0/code0.

Linux-specific full PCM/state/ARAM for both tones, simulated RAM controls on both systems, all source/silent checks and --check-ready passed. Actual WSL physical signal testing remains pending. Shared supervisor reviewed. Saved the Windows actual-run snapshot separately from the later version supporting Linux tone-proof selection. See [full record](../measurements/2026-11-20-snes-dsp-os-acceptance.json). Windows 1175 complete. Linux 1176, Mac 1177 and parent 1173 (auto60%) remain open. Verify identity and reap owned WSL sleep1800 after Linux. No additional timing, commit or push. Historical entries follow.


## SNES Windows 1175 complete, awaiting permission to begin Linux 1176 listening (2026-11-20)

Windows physical Ctrl+C yielded CATCH=-28/handle0/accepted81856. Low tone after 500ms yielded 98304 frames and handle0/underrun0/stack0/code0. Lemon approved. No Sigma process remained. Final Claude review found High0/Medium3. Corrected status wording and completed 1175 following the recommendation to close the declared Windows scope with the limitations below. See [results and scope](SNES_DSP_AUDIO_FORTH.md), [review](../reviews/1175-windows-final-claude-review.md) and [full record](../measurements/2026-11-20-snes-dsp-os-acceptance.json).

Checks used the default waveOut route on a physical Windows host. The post-test default was CABLE Input (VB-Audio Virtual Cable). The downstream physical device and endpoint of the open handle during playback remain unidentified. Preserve the initial continuous stereo failure without claiming a later continuous pass. Confirmed the right tone initially, the original left tone in isolation, raw reference and physical stop/replay separately. No claim of identifying the cause or permanently resolving it with core/configuration changes.

On Linux recorded initial Pulse connection refusal and absent socket. While holding an owned WSL connection, confirmed socket creation and successful RDPSink connection. Additional silent output in the same process yielded AUDIO?=-1 before and after, 2 stages of 98304 frames/underrun0/handle0/stack0/code0. Recorded actual pacat sink input and identified Ubuntu26.04.1/WSL2→PulseAudio17/RDPSink. Generated Linux tones and physical Ctrl+C were pending (subsequently completed). After approval use `wsl --exec python3 .work/1175-1176/acceptance.py linux --play` to verify low left → high right, about 3 seconds each. Both gates passed. Recorded owned sleep1800 PID for identity check and cleanup after Linux. 1176/1177 and parent 1173 (auto60%) remain open. No further timing, commit or push. Temporary helpers in .work. Historical entries follow.


## SNES low left recheck passed, preparing physical Windows Ctrl+C (2026-11-20)

Lemon approved the isolated retest of the original SNES low left tone after successful technical checks. Preserve the initial “I only heard the right side” failure. No claim of identified cause or resolution through code/settings. Record the right tone as confirmed initially and the left in isolation.

After approval open a visible SNES Ctrl+C test window via .work/1175-1176/launch-windows-interrupt.ps1. Listen to the high tone for about 1 second, then press Ctrl+C once. Check CATCH=-28/handle0, about 3 seconds of low tone after 500ms and playback handle0/underrun0/98304 frames/stack0/code0. High tone ends after at most 30 seconds (1875 blocks). Verified all source/silent test gates, full PCM/state/ARAM for both tones and simulated RAM interruption/replay. Physical testing was pending (later completed). See listening_preparation.physical_interrupt_preparation in [full preparation record](../measurements/2026-11-20-snes-dsp-os-acceptance.json). Claude review found no High and 1 Medium issue, addressed. Required both tones and RAM verification to match before launch. --check-ready passed. Added a 45-second parent deadline, accepted-frame display, actual Python.exe resolution and PowerShell parser checks. 1175/1176/1177 and parent 1173 remain open. Historical entries follow.


## SNES raw stereo confirmed, original low left awaiting isolated retest (2026-11-20)

All technical checks passed for raw 440Hz left → right → both (2 seconds each). Recorded Lemon's OK as listening confirmation. Retain the original report of inaudible SNES low left. Cause remains unknown.

Next play only the original left low tone (451/16/0, 192 blocks/98304 frames, same volume) for about 3 seconds after 1 second of notice. Matched the original full PCM/state/ARAM proof against the transmitted RAM capture hash. Silent hardware results were handle0/underrun0/98304 frames, stack0/code0. New helper .work/1175-1176/left-recheck.py. Run --play only after approval. See windows_left_channel_investigation in [full record](../measurements/2026-11-20-snes-dsp-os-acceptance.json). Generated tone recheck was pending (subsequently completed). No configuration/core/executable changes. 1175/1176/1177 and parent 1173 remain open. Historical entries follow.


## SNES Windows left listening check failed, isolating with identical frequencies (2026-11-20)

Lemon reported “I only heard the right side.” Left Windows 1175 open and recorded unsuccessful stereo listening. Technical handle0/underrun0/code0 results cannot establish successful human confirmation.

Captured all 98304 frames passed by SD-SEND to PCM-WRITE using a RAM callback. Every byte matched independent Python PCM. Left tone had 98231 nonzero samples/peak849 on the left and all zeros on the right. Right tone had all zeros on the left and 98245 nonzero samples/peak849 on the right. This capture precedes physical output, so the cause remains unknown. To separate pitch from channel, prepared a test using identical 440Hz/peak849 raw PCM bypassing S-DSP synthesis, playing left → right → both for 2 seconds each. Verified every input byte, S-DSP frame0 and 3 stages of zeros to actual hardware with handle0/underrun0/64000 frames, stack0/code0. --check-ready passed. See windows_left_channel_investigation in [full record](../measurements/2026-11-20-snes-dsp-os-acceptance.json).

Run `python .work/1175-1176/channel-check.py --play` only after approval. Diagnostic tones await playback. No production code, settings or executable changes and no further timing. Requested a focused Claude check. 1175/1176/1177 and parent 1173 remain open. Historical entries follow.


## SNES Windows listening ready (2026-11-20)

Next check left-only low tone → 500ms gap → right-only high tone, each 98304 frames (about 3.072 seconds). Compared common setup and native PCM/266state/queue2/fullARAM against independent Python on both operating systems, including all zeros on the opposite channel. On both systems sent only FALSE output from the same fixture to actual devices, each handle0/underrun0/98304 frames, DEPTH0/code0. Generated tones still await listening. See listening_preparation in [preparation source and full record](../measurements/2026-11-20-snes-dsp-os-acceptance.json).

Temporary helpers in .work/1175-1176. Run `python .work/1175-1176/acceptance.py windows --play` after approval. Physical Ctrl+C testing is only prepared. Simulated THROW cleanup/replay checks in RAM on both systems cannot establish a physical pass. Plan to press Ctrl+C once after about 1 second in a separate visible test window and verify low tone playback. 1175/1176/1177 and parent 1173 remain open. No further timing, commit or push. Historical entries follow.


Addressed the 3 Medium findings from Claude's preparation review (pin all sources, require silent execution, display sequentially). --check-ready passed on both systems. peak<=2048. Recorded original review separately from our fix verification.

## SNES native timing complete, OS listening and physical interruption next (2026-11-20)

After renewed approval from Lemon, measured the verified normal version on Windows then WSL/Linux for 6 workloads of 16384 frames × 7 runs each. Verified all PCM/266state/queue2/fullARAM, initial ARAM reset, prior state and A5 for every run and agreement with Forth. Recomputed medians of the 7 values. See native_candidate_timings in [all values and decision](../measurements/2026-11-20-snes-dsp-os-acceptance.json) and [results table](SNES_DSP_AUDIO_FORTH.md).

All 6 workloads met real time, minimum margins Windows 28.69×/Linux 30.34× (dense8kHz). Previously slow BRR/filter3/maxpitch reached 36.21/36.94×, or 72.96/66.41× ARSHIFT Forth speed. Use the native candidate for subsequent playback acceptance and retain reference Forth as default. Results exclude SPC700, ROM and physical output.

1183 complete. 1175/1176 have recorded speed/size, with listening and physical Ctrl+C stop/replay remaining. Mac 1177 and parent 1173 (auto40%) also remain open. No generated sound playback on devices, commit/push or additional builds this time. Keep temporary scripts in .work. Historical entries follow.



## SNES native 1183 complete, awaiting timing start confirmation (2026-11-20)

Pulled main ff-only to 0f33455 to incorporate Mac acceptance completion records for YM2149/CHIP-8/ZX Spectrum. Resolved EMULATOR_CORE_PLAN conflict by keeping both sides and retained SNES work in progress. No commit or push. Temporary scripts in .work/1183.

After ARSHIFT the heaviest BRR still fell short of real time at Windows 0.496×/Linux 0.556×. Per existing policy implemented synchronous native frame kernel 1183 using borrowed buffers. See [new measurements and decision](../measurements/2026-11-20-snes-dsp-os-acceptance.json), [all 36 native reports, sources, fingerprints and binaries](../measurements/2026-11-20-snes-dsp-native.json), [design](../design/SNES_DSP_NATIVE_DESIGN.md) and [review assessment](../reviews/1183-review-response.md). Final Claude review found no High/Medium issues.

Checked 19 reference Forth model groups across 8 configurations, plus 23 native groups and 19 RAM groups per backend across 6 audio-enabled configurations. Native also passed BRR256×16×3, 317ENV, Gauss256×4, FIR8tap and nontrivial feedback/MVOL boundaries. Checked batch frames/DIV/switch/reset/SAVESYS across 6 configurations. In 2 normal configurations verified k-frame after EXEC-LIMITED interruption against Python full state/ARAM and queue/retry. For 6 workloads per OS, untimed full PCM/266state/queue2/fullARAM checks passed on both backends. No-audio builds leave the word undefined. Both systems rejected old ABI and native-dependent images. core1130/host162 passed (skip10/15). Verified actual binary/source hashes against every report.

Normal version sizes were Windows 2161664 (+15872 over old)/Linux 2371680 (+15328) bytes. HERE rose on both systems from 122880→218640 (increase 95760, logical space only). Kept Forth queue and owned ARAM. Reference version remains default and native requires an explicit adapter. Rebuild older images for the new executable because ABI signatures differ.

1183 complete. 1175/1176/1177 and parent 1173 remain open, parent auto40%. Only after renewed start confirmation, run normal version `measure-snes-dsp-audio.py PATH --native --measure` on Windows then WSL/Linux. Native speed awaits measurement. Real-time adoption, listening, physical interruption/replay and Mac acceptance remain open. Historical entries follow.


## CHIP-8/ZX Spectrum Mac acceptance 1167/1172 (2026-11-20)

Use this section as the latest status. Baseline main `c205820`. On macOS 27.2.1 / Apple M5, 1167 (CHIP-8) and 1172 (ZX Spectrum) passed. Completed tque 1167 and 1172 and parents 1163 and 1168. All checks matched Windows records. Normal configuration had more speed margin than Windows/Linux across all workloads (heaviest CHIP-8 50.59×, heaviest ZX 5.34×). Verified listening and Ctrl+C interruption/replay in Ghostty. Results in opening sections of [CHIP-8](CHIP8_AUDIO_FORTH.md) and [ZX Spectrum](ZX_SPECTRUM_AUDIO_FORTH.md).

## YM2149 Mac hardware acceptance 1154 (2026-11-20)

Use this section as the latest status. Baseline main `53ebe81`. Created a new build with the fixed volume 0 correction on macOS 27.2.1 / Apple M5. Native regressions and core1126/host152 passed. All YM2149 checks in 3 configurations matched Windows. Verified listening and Ctrl+C interruption/replay in Ghostty. Completed 1154 and parent 1138. See [YM2149 record](YM2149_FORTH.md#mac-hardware-acceptance-1154-2026-11-20).

## Initial SNES timing below real time, ARSHIFT candidate verified (2026-11-20)

After Lemon approved starting, timed Windows then WSL/Linux with 6 workloads of 16384 frames × 7 processes each. Compared PCM/266state/queue2/fullARAM, prior state/ARAM reset/A5 for every run. Heaviest filter3/maxpitch reached Windows 0.425×/Linux 0.503× real time. Windows echo also fell short at 0.983×. The initial version cannot sustain real time across all declared workloads. See [all 7 values, previous source and candidate verification](../measurements/2026-11-20-snes-dsp-os-acceptance.json) and [results and decision](SNES_DSP_AUDIO_FORTH.md).

First created a candidate replacing Forth SD-ASR floor via FM/MOD with an alias for existing ARSHIFT. Native/ABI/API/harness unchanged. Directly compared old helper, candidate and independent Python for 115 boundary vectors across shifts 1/4/5/6/7/10/11 on both systems. Passed 8 configurations × 20 model groups (including 1344 new helper vectors) and 6 configurations × 19 RAM groups. Untimed checks of 6 workloads also matched the initial version exactly for all PCM/ARAM hashes and state/queue. Verified unchanged oracle brr/Model/demo AST. HERE increase stayed 95752 bytes. Actual hashes for 332 native sources and 8 binaries unchanged. [Candidate review](../reviews/1175-1176-arshift-claude-review.md) recommends evaluation based on equivalence within the usage range. Speed improvement awaits measurement.

After renewed timing approval, run the same measurement script with --measure on Windows then Linux. Record 7 candidate values and ratios to the previous version separately. Preserve earlier values. If still insufficient, detail the decision on moving to core. Generated sound listening was pending (subsequently completed). 1174 complete. 1175/1176/1177 and parent 1173 remain open. Keep Mac 1177 under the corresponding feature. No commit or push this time. Historical entries follow.


## SNES 1174 complete, waiting for Windows/Linux timing start confirmation (2026-11-20)

Implemented approved standard S-DSP 8 voices/BRR/Gauss/ADSR/GAIN/noise/PMON/stereo/echoFIR in Forth and completed 1174. See [specification, limitations and results](SNES_DSP_AUDIO_FORTH.md), [14 reports, all sources, fingerprints and provenance](../measurements/2026-11-20-snes-dsp-audio.json) and [original review and assessment](../reviews/1174-review-response.md). Passed 8 configurations × 19 model groups and 6 audio-enabled configurations × 19 stereo RAM cases. Checked all PCM/266state/full ARAM for 10 integrated cases, batch/split, BRR/Gauss/rate/317ENV/all registers/ARAM/manual calculations/error boundaries. Independently extracted Gauss from saved HTML for all 8 configurations and compared it. Final Claude review found no High/Medium issues. Additional Low checks passed in all configurations.

Sent only FALSE zeros for 8192 frames each through both actual OS PCM paths, AUDIO?=-1/handle0/underrun0/stack0/code0. Preserved initial Linux AUDIO?=0 run for reference and verified actual route after holding connection. No remaining Sigma/pacat, owned keepalive sleep120 also exited. Windows HERE rose 122880→218632 (logical increase 95752 bytes, separate from RSS). Playback buffer separate. Reused 8 verified binaries with 332 native sources unchanged. The specification states deviations explicitly, with no claim of complete CPU/ROM or hardware slot-level compatibility.

Parent 1173 remains open at auto25%, Windows 1175/Linux 1176/Mac 1177 open. 999 remains open at auto75%. Next 1175/1176 harness covers 6 workloads of 16384 frames each. Without timing, compared full PCM/266state/queue2/fullARAM and prior state/full ARAM reset on both systems. See [preparation record](../measurements/2026-11-20-snes-dsp-os-preparation.json) and [plan review](../reviews/1175-1176-review-response.md), no High/Medium findings. Reject -O at entry and mark untimed rounds explicitly. Speed, adoption and listening were pending (subsequently completed).

After Lemon responds to the timing request, measure Windows then WSL/Linux 7 times each with `python tests/scripts/measure-snes-dsp-audio.py PATH_TO_SIGMA --measure`. Start confirmation required. Timeouts and functional checks cannot substitute for timing. Keep Mac 1177 and parent 1173 open through completion. No commit or push this time. Historical entries follow.


## ZX Windows 1170 and Linux 1171 complete, confirm SNES 1174 scope next (2026-11-20)

Lemon confirmed stop → low tone playback in the Linux physical retest. Completed 1171 after final follow-up review found no High/Medium issues. Windows 1170 also complete. See [specification and results](ZX_SPECTRUM_AUDIO_FORTH.md), [all values, logs and sources](../measurements/2026-11-20-zx-spectrum-os-acceptance.json) and [final review assessment](../reviews/1170-1171-review-response.md).

Of 2 physical Linux attempts, the 2nd succeeded after changing inaudible B/C/noise periods in the test. Preserve the initial exit=-2 and lack of cleanup verification (initial cleanup cannot be verified because the process ended and cannot be reproduced). Exclude programmatic SIGINT diagnostics from physical acceptance. Retain the limitation that Ctrl+C outside NativeScope can terminate the process. No residual Sigma/pacat on Linux. Stopped the owned keepalive after checking cmdline. The playback wrapper fix supplying up to 4096 initial frames passed 6 configurations × 19 RAM checks. Pure core/native unchanged, no retiming.

1169/1170/1171 complete. Mac 1172 open, so parent 1168 remains open at auto75% and 999 at auto68%. Next is SNES 1174. Lemon approved covering standard S-DSP 8 voices/BRR, envelope/noise, pitch modulation and echo/8-tap FIR, handling SPC700 CPU separately. Checked the DSP register table and BRR chapter in existing `.work/1139/snes.pdf/.txt`. Design interpolation, boundaries, timing and model scope using references and Claude review without copying SDK, ROM or other implementation code. SNES implementation has yet to start. Received request to commit and push this scope. Verify publication from Git status. Historical entries follow.


## First Linux physical Ctrl+C failed, preparing diagnostics and retest (2026-11-20)

Initial SIGINT after READY gave exit=-2 without CATCH/replay. 1171 remains open. Saved failing source and JSON. See [full record](../measurements/2026-11-20-zx-spectrum-os-acceptance.json) and [diagnostic review and assessment](../reviews/1170-1171-review-response.md). Silent controlled diagnostics checked SigCgt, froze execution with SIGSTOP and injected SIGINT/SIGCONT. Without a handler exit-2, with a handler CATCH=-28/handle0→replay underrun0/DEPTH0/code0. Physical acceptance requires a separate check. The original failing instruction location cannot be determined.

Changed only the Linux retest helper to inaudible B/C period4095 and noise31. Compared full PCM/39 state values for 49152 frames each of AY high/low tones against independent Python. Hashes also matched original listening PCM. Silent 192/288-block output yielded underrun0/handle0. Native/core/wrapper unchanged, no additional timing. Successful physical signal handling remains uncertain.

After approval open `.work/1170-1171/launch-linux-interrupt.ps1` (arguments linux linux-r2). Keep new results separately under linux-r2-interrupt. Generated sounds await playback. Windows 1170 complete, Linux 1171/Mac 1172 and parent 1168 open. After Linux completion verify identity and stop owned WSL keepalive sleep1800. No commit or push. Historical entries follow.


## Linux 128K listening complete, preparing physical Ctrl+C (2026-11-20)

Lemon confirmed Linux 128K high tone → low tone → low tone + intermittent beeper. All stages underrun0/handle0/49152 frames/stack0/code0. Linux 48K listening also complete. See [full record](../measurements/2026-11-20-zx-spectrum-os-acceptance.json).

After approval use `.work/1170-1171/launch-linux-interrupt.ps1` from visible PowerShell to run interrupt.py linux with WSL/python3. Listen to the continuous tone at about 440Hz for about 1 second, then press Ctrl+C once in that test window. After stopping and a 500ms gap, a lower tone around 220Hz plays for about 3 seconds. Check CATCH=-28/handle0, replay handle0/underrun0 and DEPTH0/code0. Launch still pending. Use EncodedCommand for the title to avoid Windows quoting problems.

Windows 1170 complete, Linux 1171/Mac 1172 and parent 1168 open. After Linux completion verify identity and stop owned WSL keepalive sleep1800. No commit or push. Historical entries follow.


## Linux 48K listening complete, 128K ready (2026-11-20)

Lemon confirmed about 1 second of Linux 48K buzzer → about 1 second of silence. underrun0/handle0/98304 frames/stack0/code0. See [full record](../measurements/2026-11-20-zx-spectrum-os-acceptance.json). All 3 Linux 128K stages (AY about 440Hz → about 220Hz → low tone + intermittent beeper, 1.024 seconds each) gave underrun0/handle0 through the silent real PCM path. Full PCM and state for each matched independent expectations on Linux. Generated sounds await playback.

After approval run `.work/1170-1171/linux-128k.fs` with the normal WSL/Linux binary. Follow with physical Ctrl+C. Windows 1170 complete, Linux 1171/Mac 1172 and parent 1168 open. WSL keepalive sleep1800 is owned. Check keepalive.pid and cmdline before stopping it after Linux completion. No commit or push. Historical entries follow.


## Windows 1170 complete, preparing Linux 48K listening (2026-11-20)

Lemon also confirmed low tone playback after stopping with physical Ctrl+C. Completed Windows 1170 with 48K/128K listening, CATCH=-28/handle0 and replay underrun0/DEPTH0/code0. See [full record](../measurements/2026-11-20-zx-spectrum-os-acceptance.json). Parent 1168 open at auto50%, Linux 1171/Mac 1172 open.

Initial WSLg Pulse connection refused. Confirmed pactl info and AUDIO?=-1 after holding WSL with owned sleep1800. RDPSink/44100Hz stereo, model input 48000Hz mono. Silent version of Linux 48K buzzer at about 440Hz → silence yielded underrun0/handle0/98304 frames/code0. Generated sounds await playback. After approval run `.work/1170-1171/linux-48k.fs` with the normal Linux binary in WSL. Identify owned keepalive by keepalive.pid and verify identity before stopping after Linux acceptance. Only PowerShell remains in the Windows test window after Sigma exited. Leave it open unless instructed. No commit or push. Historical entries follow.


## Windows physical Ctrl+C/replay logs passed, awaiting listening details (2026-11-20)

Visible test confirmed CATCH=-28/handle0, REPLAY-OK handle0/underrun0 and DEPTH0/code0. Lemon said “sound played” and supplied logs. 1170 remains open until explicit listening confirmation of the sequence with a low tone for about 3 seconds after stopping. Sigma process exited. See [full record](../measurements/2026-11-20-zx-spectrum-os-acceptance.json).

Initial ZX command-not-found resulted from lost quotes setting the title with Start-Process -Command. Reproduced using silent label assignment alone. EncodedCommand produced the complete string and stderr0. Fixed `.work/1170-1171/launch-windows-interrupt.ps1` for next time without rerunning the audio test. 1170/1171/1172 and parent 1168 open. No commit or push. Historical entries follow.


## Windows 128K listening confirmed, preparing physical Ctrl+C (2026-11-20)

Lemon confirmed 3 stages of AY high tone → low tone → low tone + intermittent beeper. All stages underrun0/handle0/49152 frames/stack0/code0. Saved in [record](../measurements/2026-11-20-zx-spectrum-os-acceptance.json). Corrected Windows 48K also heard.

Next is physical Windows Ctrl+C. Run `.work/1170-1171/interrupt.py windows` from visible PowerShell and press Ctrl+C once after about 1 second of continuous sound around 440Hz. Stop with CATCH=-28/handle0, then after 500ms play about 220Hz for 3.072 seconds. Check replay handle0/underrun0, DEPTH0 and code0. Only supervising Python intercepts SIGINT so physical input reaches Sigma. Launch pending. Pre-interruption stream underruns cannot be queried after close, so leave them unspecified instead of recording 0.

1170/1171/1172 and parent 1168 open. No commit or push. Historical entries follow.


## Corrected Windows 48K listening confirmed, 128K ready (2026-11-20)

Lemon confirmed about 1 second of corrected buzzer around 440Hz → about 1 second of silence. underrun0/handle0/98304 frames/stack0/code0. Saved in [record](../measurements/2026-11-20-zx-spectrum-os-acceptance.json).

Next Windows 128K covers 3 stages of AY high tone around 440Hz → low tone around 220Hz → low tone with intermittent beeper (96 blocks=1.024 seconds each). Silent real PCM gave underrun0/handle0/49152 frames/code0 at every stage. Full PCM/39 state values/queue for each stage matched independent Python. Generated sounds await playback. 1170/1171/1172 and parent 1168 open. After approval for 128K listening run `.work/1170-1171/windows-128k.fs` with the normal Windows binary. No commit or push. Historical entries follow.


## Fixed initial ZX supply shortfall, silent verification complete (2026-11-20)

Lemon confirmed hearing the initial Windows 48K buzzer → silence. Reproduced underrun when the path supplied only 512 initial frames for Windows rendering 8×480 frames consecutively. Changed only the first ZX wrapper submission to publish up to 4096 frames together. Comparing only 1 block versus 8 blocks gave control 1/1/1, corrected 48K 0/0/0 and 128K 0/0/0. Passed 6 configurations × 19 RAM checks and Claude review (no High/Medium). See [results, logs and sources](../measurements/2026-11-20-zx-spectrum-os-acceptance.json) and [assessment](../reviews/1170-1171-review-response.md). Native/core and timing source unchanged, no retiming.

No further generated sound playback. Next recheck the same Windows 48K buzzer → silence with the fix, then proceed to 128K and physical Ctrl+C. Windows 1170/Linux 1171/Mac 1172 and parent 1168 remain open. No commit or push this time. Historical entries follow.


## Underrun detected during ZX Spectrum Windows listening (2026-11-20)

After Lemon approved, played about 440 Hz for about one second followed by about one second of silence once on Windows. Code 0, handle 0, 98304 frames, ULA 0 and stack 0, but two underruns and pending listening feedback kept acceptance on hold. No additional tones played. Three silent runs had 0/1/1 underruns. Synthesizing 2048 silent frames in advance still gave 2/1/2. Cause unknown. The first affected example increased at blocks 4/5. Saved [logs and executed source](../measurements/2026-11-20-zx-spectrum-os-acceptance.json). 1170/1171/1172 and parent 1168 remain open. Next obtain listening feedback and investigate initial submission and consumer logs. Speed measurements were not repeated. Entries below reflect their respective dates.


## ZX Spectrum Windows/Linux speed and size (2026-11-20)

With Lemon's approval, measured six standard workloads of 32768 frames in seven processes each, first on Windows then WSL/Linux. Compared PCM, state, queue and RESET/A5 on every run. Median real-time multiples were 78.81×/91.59× for the 48K beeper and 3.59×/4.14× for the slowest 128K period 0 case. See [values and fingerprints](../measurements/2026-11-20-zx-spectrum-os-acceptance.json) and [results and decision](ZX_SPECTRUM_AUDIO_FORTH.md). Keep the measured sound sources in Forth. This gives no guarantee for the entire CPU/ROM, arbitrary traces or device playback.

Native size stayed at 2145792 bytes on Windows and 2356352 on Linux. Logical dictionary growth was 25160 bytes. Windows 1170/Linux 1171 await listening tests and stop/replay after physical Ctrl+C. Mac 1172 remains open, as do parent 1168 (auto 25%) and 999 (auto 61%). Next listen on Windows to about one second of 48K beeper followed by about one second of silence. No commit or push. Entries below reflect their respective dates.


## ZX Spectrum implementation 1169 complete (2026-11-20)

Lemon approved the 48K beeper and 128K beeper + AY. Saved [specification and results](ZX_SPECTRUM_AUDIO_FORTH.md), [all test data and source fingerprints](../measurements/2026-11-20-zx-spectrum-audio.json) and [review response](../reviews/1169-review-response.md). Checked all port/register bytes, 16 handwritten envelope sequences, independent CPU ticks, all PCM and state, queue, errors and time limits across eight configurations. All six audio-enabled configurations passed 11 RAM submission checks each. Actual silent PCM passed for 8192 frames on each OS. Final Claude review found no High or Medium issues. All 332 native sources unchanged. HERE grew by 25160 logical bytes, independent of RSS.

1169 complete. Parent 1168 (auto 25%) and 999 (auto 61%) remain open. Windows 1170/Linux 1171/Mac 1172 still need size, speed, adoption decision and listening checks. Speed measurements are ready pending start approval. Keep Mac checks in the relevant feature subtasks. Changes remain uncommitted and unpushed. The six-workload 32768-frame harness for 1170/1171 passed untimed full PCM and state verification on both systems. Saved [preparation record](../measurements/2026-11-20-zx-spectrum-os-preparation.json) and [plan review](../reviews/1170-1171-review-response.md). Awaiting timing approval. Entries below reflect their respective dates.

## CHIP-8 Windows/Linux acceptance 1165/1166 complete (2026-11-20)

With Lemon's approval, repeated formal measurements of six 32768-frame workloads in seven processes each on Windows then WSL/Linux. The heaviest workload, 8 kHz pattern/pitch updates, ran at 33.78× real time on Windows and 38.23× on Linux. Checked all PCM, state, A5/RESET, queue counts and stack 0. Listening tests on both systems confirmed classic timer stop, XO high/low switching and stop/replay after physical Ctrl+C. Handle 0, underrun 0, code 0. Retain Forth for the declared sound sources. Full CPU/ROM performance lies outside this claim. See [results and decision](CHIP8_AUDIO_FORTH.md), [all data](../measurements/2026-11-20-chip8-os-acceptance.json) and [review](../reviews/1165-1166-review-response.md).

1164/1165/1166 complete. Mac 1167 keeps parent 1163 open (auto 75%). YM Mac 1154 is todo. 999 remains open (auto 59%). Next settle ZX Spectrum 1169 model and sound scope and proceed to specification and implementation. Kept speeds collected without prior approval separately for reference. Changes remain uncommitted. Pending measurements below reflect their respective dates.

## CHIP-8 Windows/Linux listening complete, formal measurements pending (2026-11-20)

Lemon confirmed classic timer stop, XO one-octave switching and stop/replay after physical Ctrl+C on both systems. All runs had code 0, handle 0 and underrun 0. Recorded sizes for eight configurations. Revised the harness following Claude feedback and checked A5 buffer, initial state, all PCM, state, queue counts and order rotation. Without prior user approval, retained speeds as low-confidence reference data and deferred formal measurement and adoption. See [full record](../measurements/2026-11-20-chip8-os-acceptance.json) and [review assessment](../reviews/1165-1166-review-response.md). 1165/1166 await reruns and Mac 1167 remains open. On resumption, ask Lemon before starting so other apps can be stopped, then repeat on Windows and WSL/Linux in sequence (about 15 seconds). No commit or push.

## CHIP-8/XO sound implementation 1164 complete (2026-11-20)

Lemon approved original/SUPER-CHIP buzzers and XO-CHIP pattern/pitch. Saved [specification and results](CHIP8_AUDIO_FORTH.md), [raw data, source fingerprints and text](../measurements/2026-11-20-chip8-audio.json) and [review assessment](../reviews/1164-review-response.md). Added modern timer > 0 gating, fixed 440 Hz buzzer, owned 16-byte copy, Q32 pitch/phase, 60 Hz boundaries and a timestamped queue in Forth. CPU/ROM and electrical properties of the original speaker are outside scope. Native code, Builtin and ABI unchanged.

Across eight standard and reduced configurations on Windows/Linux, 13 model test groups passed per configuration. Six audio-enabled builds passed 11 RAM submission/cleanup checks each. Compared all 256 pitches over 65536 frames, reclamation of 512 pending patterns and 2730 events, same-tick order and phase across 250 boundaries against independent models and hand calculations. Actual silent PCM passed on both systems. Final Claude review had no High or Medium findings. The 43120-byte dictionary HERE increase measures logical space separately from RSS. Performance and listening checks followed later.

Closed 1164. Windows 1165/Linux 1166/Mac 1167 remain open, as do parent 1163 (auto 25%) and 999 (auto 55%). Next cover size, speed, adoption and listening in 1165/1166. YM Mac 1154 is todo. Audit 1139 and these changes remain uncommitted. No commit or push.

## Preliminary comparison of eight sound targets 1139 complete (2026-11-20)

Saved the [eight-target sound audit](../reviews/AUDIO_TARGET_AUDIT.md) and [reference and source fingerprints and task output](../measurements/2026-11-20-audio-target-audit.json). CHIP-8, ZX Spectrum, SNES and Apple II lacked machine-specific state, timing or PCM generation. Added parents 1163/1168/1173/1178 under 999. Each has implementation/specification, Windows, Linux and Mac children so Mac checks stay with each machine. 1140 also depends on these four and will finalize model and variant coverage and reasons for deferral. The user had already chosen Forth first. No final adoption decision here. The [review assessment](../reviews/1139-review-response.md) ended with no High or Medium findings.

1139 complete. Work on the four new machines has yet to start. YM2149 Mac 1154 is todo. 1138 remains open (auto 80%) and 999 open (auto 52%, lower due to four new branches, independent of effort). 1140 awaits dependencies. Next start CHIP-8 specification and implementation 1164 by agreeing on variants, waveforms and timer boundaries. Audit changes remain uncommitted.

## Five Linux listening checks complete (2026-11-20)

Installed pulseaudio-utils on WSL Ubuntu 26.04.1. Using the Linux static musl build → pacat → WSLg PulseAudio RDPSink → Windows output, Lemon confirmed 20 cases covering all eight PCM items, NES four voices/DMC alone/mix, SID three voices, Paula four-voice stereo/channel isolation and YM2149 demo/noise/envelope. Stop and replay after physical Ctrl+C gave CATCH=-28, handle=0 and REPLAY-OK handle=0 for each source. PCM gave close 0 and accepted hello. Every process exited with code 0. All recorded underruns were 0. No Pulse sink-input or pacat process remained. See [environment, commands, listening results and source](../measurements/2026-11-20-linux-audio-listening.json). Physical Linux ALSA devices require separate checks.

Closed 1149/1151/1158/1156/1162 and parents 1133/998/1132/1136/1137. 1138 is todo (auto 80%), Mac 1154 todo and 999 open (auto 68%). Linux records remain uncommitted. Subsequent references to pending Linux tests or AUDIO?=0 are historical.

## Linux PCM listening 1149 and parent 998 complete (2026-11-20)

Installed pulseaudio-utils and dependencies on WSL Ubuntu 26.04.1. Sent static musl Sigma output through a pacat pipe to WSLg PulseAudio RDPSink. Verified AUDIO?=-1. Lemon approved all eight listening items covering mono, stereo left/right, MML/SFX mixing, discard and restart, stop after drain, saved application and stop with hello input after physical Ctrl+C. Cases 1–7 had zero underruns. Case 8 gave CATCH=-28/CLOSE=0. Every process exited with code 0. Closed 1149, 1133 and 998. See [environment, commands and listening record](../measurements/2026-11-20-linux-audio-listening.json). This verifies WSL/Linux output via PulseAudio. Physical Linux ALSA devices require separate checks. Later references to pending Linux tests and AUDIO?=0 are historical.

## Scope of this commit (2026-11-20)

Includes the YM2149 Forth model, native fixed-volume zero fix, validation and measurements, PCM exclusion rechecks 1159/1160 and Windows listening acceptance records 1148/1150/1157/1155/1161. Linux listening 1149/1151/1158/1156/1162 and YM2149 Mac 1154 remain open under their features. Later entries describe historical states including outstanding commits.

## Windows Paula/YM2149 listening 1155 and 1161 complete (2026-11-20)

Lemon listened to Paula four-voice stereo and isolated left/right channels, YM2149 demo, noise alone and envelope volume changes. Both examples stopped and replayed after physical Ctrl+C. Recorded CATCH=-28, handle=0, REPLAY-OK handle=0, code 0 and zero recorded underruns. Closed 1155/1161. See [Paula](PAULA_FORTH.md), [YM2149](YM2149_FORTH.md) and [raw data](../measurements/2026-11-20-paula-ym-windows-listening.json). Linux 1156/1162 and YM Mac 1154 remain open. Parents 1137 (auto 80%), 1138 (auto 60%) and 999 (auto 57%) remain open. No commit or push.

## Add YM2149 listening tasks by OS (2026-11-20)

Added Windows 1161 and Linux 1162 under 1138, both depending on 1153. Both open at 0%. Listen to three voices, noise and envelope. Verify stop, replay and handle release after Ctrl+C and record OS, version and device. Keep Mac 1154. Parent 1138 remains open (auto 40%). See [scope](YM2149_FORTH.md). Keep these checks with the feature instead of moving them to final integration.

## Windows NES/SID listening 1150 and 1157 complete (2026-11-20)

Lemon heard NES four voices, DMC alone, four voices + DMC and SID three voices and confirmed stop and replay after physical Ctrl+C in both examples. Recorded CATCH=-28, handle=0, REPLAY-OK handle=0, underrun 0 and code 0. Closed 1150/1157. See [NES record](NES_DMC_FORTH.md), [SID record](SID_FORTH.md) and [raw data](../measurements/2026-11-20-nes-sid-windows-listening.json). Linux listening 1151/1158 keeps parents 1132/1136 open (auto 80% each). 999 remains open (auto 55%). Keep checks with each feature. No commit or push.

## Windows listening acceptance 1148 complete (2026-11-20)

Lemon heard eight items in sequence on physical Windows hardware and approved each with ok. Checked 48000 Hz mono, 22050 Hz stereo left/right, MML/SFX mixing, discard and reopen, stop after drain and two tones from a SAVESYS application. Finally pressed physical Ctrl+C in foreground PowerShell, recorded CATCH=-28/CLOSE=0, ACCEPT of hello and code 0, and separately confirmed that sound stopped on interruption. UNDERRUNS were 0 in cases 1–7. Windows 11 Pro 10.0.26300, default waveOut output (individual endpoint display name unavailable). See [full execution record and user confirmation](../measurements/2026-11-20-pcm-windows-listening.json).

Closed 1148. Linux 1149 remains open at 0%, 1133 at auto 50% and 998 at auto 94%. Current WSL reports AUDIO?=0, so Linux listening acceptance remains open. Later references to pending Windows listening predate acceptance.

## PCM 998 recheck and listening preparation (2026-11-20)

Completed word-set exclusion rechecks Windows 1159/Linux 1160. 998 remains open (auto 88%). Withdrew the earlier use of [DEFINED] returning 0 0 as evidence of exclusion. Executed REQUIRE-AUDIO under CATCH and verified -275 in disabled builds and PCM words in AUDIO in enabled builds. All 16 original configurations and four new binaries passed. Listening checks 1148/1149 remain under 1133. See [current checks](PCM_PUBLIC_IMPLEMENTATION.md) and [listening procedure and eight items](../validation/PCM_LISTENING_ACCEPTANCE.md). The script defaults to silence. Current WSL lacks an audio client library and reports AUDIO?=0, so listening acceptance remains open. Preserve uncommitted YM2149 changes.

## Current status of Atari ST YM2149 implementation and Windows/Linux validation (2026-11-20)

Baseline main cf080b4 (pushed through Paula). YM2149 changes remain uncommitted. Closed 1152 (audit and implementation) and 1153 (Windows/Linux verification and measurement). Mac 1154 remains under 1138. 1138 is open (auto 66%) and 999 at auto 49%. Paula Mac 1147 complete. Windows listening 1155/Linux listening 1156 keep Paula 1137 at todo (auto 60%). Keep parent tasks open until Mac checks finish. This section takes precedence over historical entries below.

See [YM2149 contract, references and results](YM2149_FORTH.md), [review assessment](../reviews/1138-review-response.md) and [all measurements and source](../measurements/2026-11-20-ym2149.json). Added three voices, noise, all 16 envelopes, timed events, raw reads, two I/O latches and FF8800/FF8802 byte bus in Forth. Fixed faint output at fixed volume 0 in native YM. Added regression checks preserving nonzero fixed volume, envelope level 1 and filter tails after stop. No Builtin or ABI additions.

On both systems, six builds (standard, without debug/graphics/extension and additionally without float) each passed 11 test groups and 12 supplementary checks. Both builds without audio matched all 512 frames and state. Rebuilt all eight binaries after the native fix. Full native Windows tests passed. Linux core passed 1126 with 10 skips and host passed 167 with 17 skips, zero failures. Normal workloads ran at 9.532× real time on Windows and 11.431× on Linux. All-period-1 ran at 3.212×/3.834×. Compared all PCM and state for six 32768-frame workloads and 37 final state values from each of seven timings against independent Python. Dictionary HERE grew by 25152 bytes. Standard binaries grew by 512 bytes on Windows and 48 on Linux versus the saved PCM 1128 version. Final Claude review had no High or Medium findings.

Mac 1154 should check native fixed-zero regression and core/host tests in a new build, standard and reduced Forth configurations, size, speed, listening, interruption and resource recovery. Windows/Linux fixtures cannot establish listening results. Next compare existing sound paths and gaps across eight targets in 1139. Record why additions are unnecessary or create the required machine-specific tasks. Keep final adoption 1140 open until all dependencies including per-feature Mac checks finish.

## Latest addition for Paula Mac hardware acceptance 1147 (2026-11-20)

Treat this section as current. Baseline main `cf080b4`. Passed 1147 on macOS 27.2.1 / Apple M5 and closed it in tque. Moving Windows/Linux listening under each feature (NES 1150/1151 → 1132, SID 1157/1158 → 1136, Paula 1155/1156 → 1137) left parents 1132/1136/1137 open. Reverted and documented a change to catch Ctrl+C during synthesis using EXEC-LIMITED because synthesis took about 2.8 times as long. All checks in three configurations matched Windows. In Ghostty, listening confirmed four-voice stereo, channel isolation, Ctrl+C interruption and replay. See [Paula results](PAULA_FORTH.md#mac-hardware-acceptance-1147).

## Current status after integrating Mac acceptance results (2026-11-20)

Main is at 9baef92 including NES/DMC and SID Mac acceptance records. 1144/1143 and parents 1132/1136 complete. Paula 1145/1146 complete. Mac 1147 and parent 1137 remain open (auto 66%). 999 at auto 52%. Preserved uncommitted Paula implementation, measurements and task organization documents. Later sections are historical. This status and individual Mac acceptance sections supersede pending Mac checks and earlier progress figures.

## Latest addition for NES/SID sound example Mac hardware acceptance 1144/1143 (2026-11-20)

Treat this section as current. Baseline main `1f1a67c`. Passed 1144 (NES APU/DMC) and 1143 (SID) on macOS 27.2.1 / Apple M5. Closed 1144 and 1143 in tque (parents 1132 and 1136 later reopened when listening subtasks moved). All checks matched Windows/Linux records. Ghostty listening confirmed playback, Ctrl+C interruption and replay. See [NES](NES_DMC_FORTH.md#mac-hardware-acceptance-1144) and [SID](SID_FORTH.md#mac-hardware-acceptance-1143). Ctrl+C during synthesis causes OS termination under existing rules (7 of 20 trials). Windows/Linux listening for NES 1150/1151 and SID 1157/1158 followed later.

## Latest addition for Paula implementation and Windows/Linux checks, Mac pending (2026-11-20)

At the time of the Paula implementation, main was at 1f1a67c (pushed through SID). The Paula changes and documentation correcting task placement were pending commit. We completed the register model in 1145 and Windows/Linux verification and measurement in 1146. Mac acceptance 1147 remains open under 1137, leaving parent 1137 open at auto 66%. Keep the overall task open until the Mac checks finish. Task 999 is at auto 42% (equally weighted child tasks).

See the [contract, references, checks and measurements](PAULA_FORTH.md), [review assessment and original review](../reviews/1137-review-response.md) and [raw data, commands and source text](../measurements/2026-11-20-paula.json). We added 4-voice stereo, 1-word buffering for DMA/manual DAT, IRQ, attach and scheduled writes in Forth. The model excludes Agnus slot/CPU/Copper contention, the IRQ pipeline, analog/LED filtering and hardware/ROM compatibility. Existing AMIGA-SOUND and Builtin remain unchanged.

All 10 test groups per configuration and 10 supplementary checks passed across 6 Windows/Linux configurations (standard, excluding debug/graphics/extension and additionally excluding float). We compared all 256 attach masks, all 128 volume values, the full 512 KiB of memory, fixed PCM and all 32768 frames for each of 6 workloads. A fixture that never opens a physical device verified the 4-byte offset and copying of every byte of nonzero data for partial stereo writes. Manual calculations and a negative control also covered phase reset for odd LEN 3. The final Claude review found no High or Medium issues. These tests do not establish successful listening.

The standard batched version ran at about 9.44× real time on Windows and 10.46× on Linux, and the modulation workload at about 5.52×/6.44×. The decision to keep the declared standalone audio model in Forth applies only to that scope. These measurements do not describe overall Amiga performance. The dictionary grew by 549616 bytes, mostly for 512 KiB of memory and a 24 KiB queue. The core executable grew by 0 bytes. On resumption, cross-check Git, tque and the LF-normalized fingerprints in the JSON.

For Mac task 1147, run verify-paula.py/verify-paula-stream.py on standard and reduced builds, compare all PCM, measure size and speed, listen to generated stereo audio and check interruption and cleanup. Record the OS, CPU, version and results. This is separate from completed Mac PCM task 1130. Keep PCM listening under 998 → 1133 → Windows 1148/Linux 1149 and Mac SID/NES under 1136 → 1143/1132 → 1144. Next, audit coverage and gaps in the existing Atari ST register path for 1138. The following entries are historical snapshots.

We split PCM listening task 1133 into Windows 1148 and Linux 1149. Both remain open at 0%. Record physical device checks and listening results for each OS and keep parent 1133 open until both finish.

## Latest update: Moving hardware checks under each feature (2026-11-20)

Following the user's instruction to avoid grouping checks at the end, we moved the pending checks previously collected at the end of 1057. Track 1133 (Windows/Linux PCM listening) under PCM 998, 1143 (Mac SID) under SID 1136 and 1144 (Mac NES APU/DMC) under NES 1132. We reopened parents 998/1136/1132 with outstanding checks and kept completed implementation and verification children closed. We redirected dependencies to completed implementation and acceptance items to avoid circular dependencies from children to parents.

Current progress is 998 = auto 85%, 1136 = auto 66%, 1132 = auto 66% and 999 = auto 33%. These equally weighted averages reflect task placement. All implementations remain intact. All 3 checks can start independently of implementation for other machines. Work on the next implementation can proceed while Mac checks remain open under their respective features. The entries below showing 1136/1132/998 complete or 999 at 42% predate this reassignment.

## Latest update: Deterministic SID model, measurements and decision complete for 1136 (2026-11-20)

Main was at 8eff166 (pushed through NES/DMC and scope corrections). The current SID changes were pending commit. We completed 1141/1142/1136, bringing 999 to auto 42% across 7 equally weighted branches. Analog reproduction of the 6581/8580 and ROM compatibility remain outside this result. Keep the declared register, ADSR, waveform and scheduling behavior and the custom Q16 filter in Forth, leaving C64-SOUND and Builtin unchanged.

See the [SID contract, limitations and measurements](SID_FORTH.md), [review assessment and original review](../reviews/1136-review-response.md) and [all measurements and source text](../measurements/2026-11-20-sid.json). All 12 test groups passed in each of 6 Windows/Linux configurations (standard, excluding debug/graphics/extension and additionally excluding float). For all 5 workloads we compared all PCM across 32768 frames and the final state against Python and measured 7 processes each. The final Claude review found no High or Medium issues. Windows reached about 2.53× real time normally and about 1.03× under a heavy mixed workload. The standalone sound source has little margin, so these measurements cannot establish real-time performance for an entire C64. The dictionary grew by 41688 bytes and the core executable by 0 bytes.

At this point the SID example on Mac, listening to generated waveforms and comparison against hardware/ROMs were still pending. Execution and listening were later verified. The user chose to omit hardware/ROM comparison on 2026-12-31 and accept the declared model as final. Existing Mac PCM task 1130 is complete. Next, compare the Amiga Paula 1137 scope and DMA/IRQ contract against the references, examine the existing approximation and prototype in Forth. Atari ST 1138, preliminary scope comparison 1139 and final decision 1140 with dependencies remain open. References below to 28% and SID work yet to start are historical snapshots.

## Latest update: DMC, 5-voice model and decisions complete for 1135/1132 (2026-11-20)

Main was at 816129a (pushed through the generic prototype). The current 4-voice/DMC work and scope corrections were pending commit. We added the DMC reader, buffer, DAC, loop and IRQ, a dedicated 32 KB map, nonlinear 5-voice mixing and an 8 kHz direct DAC in Forth. We completed modeling, measurement and decisions for 1135 and NES 1132. Keep the defined standalone APU with zero DMA delay in Forth. CPU/PPU operation, actual DMA/bus contention and ROM compatibility remain outside this result.

See the [current 5-voice contract and results](NES_DMC_FORTH.md), [review decisions](../reviews/1135-review-response.md) and [all measurements and source fingerprints](../measurements/2026-11-20-nes-dmc.json). The 12 regression and 8 DMC test groups passed across 4 standard/reduced Windows/Linux configurations. The final Claude review found no High or Medium issues. We retained the original 1134 raw data unchanged and preserved the source text from that time and the SHA of the fixed output. Running the new NES example on Mac and listening to generated waveforms were pending then and later verified. Existing Mac PCM task 1130 is complete.

Task 999 is at auto 28% across 7 branches. Shared task 1131 and NES 1132 are at 100, with SID 1136/Paula 1137/ST 1138/preliminary comparison 1139/final decision 1140 at 0. These figures do not measure effort. Final decision 1140 depends on per-machine work and comparison. Add any gaps as child tasks and dependencies of 1140. Next, finalize the references and scope for SID 1136 and implement and measure it, or proceed with preliminary comparison 1139. References below to 21%/25% and DMC work yet to start are historical snapshots.

## Latest update: DMC implementation and scope completion criteria (2026-11-20, in progress)

Implementation and verification of NES DMC 1135 are in progress. See the [NES DMC record](NES_DMC_FORTH.md) for the current 5-voice contract. Preserve the earlier 4-voice rejection rules and measurements with the source text as the historical record for 1134.

We separated preliminary comparison 1139 from final decision 1140. Task 1140 depends on NES 1132/SID 1136/Paula 1137/ST 1138/comparison 1139 and cannot finish first. Add gaps as machine-specific tasks and dependencies of 1140. Increasing the denominator may lower the displayed equally weighted average. Task 999 is currently at auto 21% across 7 branches and the DMC stage remains open. The 25% and 6 branches below predate the addition of 1140.

## Latest update: Correcting sound source coverage and progress (2026-11-20)

The instruction to start with NES left other machines in scope. We added C64 SID 1136, Amiga Paula 1137, Atari ST YM2149 coverage and gap audit 1138 and comparison with the 8 machines in the parent plan 1139 to task 999. Register-level Forth implementation and measurements for SID/Paula have yet to start. Atari ST already has a YM2149 register path through ST-SOUND/SOUND. Audit gaps and implement the necessary parts. See the [scope table in the plan](../plans/EMULATOR_CORE_PLAN.md#音源の対象と現在状態999) for the machine list.

Task 999 is at auto 25%. The display equally weights 6 branches, with shared prototype 1131 = 100, NES 1132 = 50 and SID 1136/Paula 1137/ST 1138/scope comparison 1139 = 0. It measures neither effort nor the proportion of supported machines. The earlier 75% predates registration of SID and other tasks and is obsolete. Decide whether to move other machines' work into the core independently of NES measurements. The stage records below are historical snapshots.

## Latest update: NES APU 4-voice Forth prototype 1134 (2026-11-20)

Main was at 816129a (committed and pushed through generic synthesis 1131). The user chose NES APU as the first machine. We added an NTSC 4-voice register model, scheduled writes, frame IRQ and batched processing in Forth. These changes were pending commit. Task 1134 is complete and 1132 is at 50%. After correcting omitted targets, 999 is at 25% (equally weighted child tasks). Next, implement DMC under 1135 and remeasure the remaining compatibility and workload cases. Existing Mac PCM task 1130 was completed at dde0547. Running the NES example on Mac was pending then and later verified.

See the [specification, references, measurements and decision](NES_APU_FORTH.md), [review decisions](../reviews/1134-review-response.md) and [raw data](../measurements/2026-11-20-nes-apu.json). All 12 test groups passed in each of 4 configurations. We compared output and state across the single-clock version, batched version and Python. We corrected the scheduler's lifetime limit of 1024 entries to allow 1024 pending entries with space reclamation. We incorporated Claude's follow-up reviews of implementation and documentation. No High or Medium findings remain.

Keep the defined NTSC 4-voice scope in Forth without adding to the core. At this point the work excluded implementation and verification of DMC/DMA, CPU/PPU execution and bus contention, hardware/ROM compatibility, listening to generated waveforms and analog filtering. DMC and listening were later verified. The user chose to omit the remaining checks on 2026-12-31 and accept the declared model as final. These results cannot establish real-time performance for the entire NES. On resumption, cross-check Git, tque and the source fingerprints in the JSON. The following entries are historical snapshots.

## Latest update: PCM acceptance on Mac hardware, task 1130 (2026-11-20)

Use this section as the latest status. The baseline was main `9d1c528`. PCM06 (1130) passed on macOS 27.2.1 / Apple M5. We closed tque task 1130 and parent 998. We verified 1124 passing core tests, 152 passing host tests, 11 configurations, a dedicated PTY, 1000 open/close cycles on an actual AudioQueue device (unchanged fd/thread counts), 50 exits during playback, listening in Ghostty (standalone, left/right, mixed, discard and resume, drain, saved application) and Ctrl+C interruption. See the [implementation record](PCM_PUBLIC_IMPLEMENTATION.md#acceptance-on-a-mac-1130) for results. Statements below that “Mac hardware task 1130 remains open” reflect the situation at the time. Actual Linux PulseAudio/ALSA devices and Windows listening remain pending (tque 1133).

## Preliminary Forth audio prototype 1131 (2026-11-20, record before integrating Mac acceptance)

Main was at 9d1c528 (committed and pushed through public PCM words, host lifetime and Windows/Linux checks). We then added a custom 4-voice Forth synthesis and PCM output example with verification and measurements as preliminary child 1131 of 999. These changes were pending commit. Keep Mac hardware task 1130 open.

Task 1131 is complete and 999 is at 50%. Next, implement machine-specific Forth audio sources under 1132, measure them and decide whether to retain them. The generic prototype establishes neither NES/SID/Paula reproduction nor whether moving work into the core will be unnecessary. See the [prototype specification and results](PCM_SYNTH_PROTOTYPE.md), [Claude review decisions](../reviews/1131-review-response.md) and [raw data](../measurements/2026-11-20-pcm-synth.json). All 18 test groups passed in each standard/reduced Windows/Linux configuration. We strengthened tests for 2 Medium findings from Claude. The follow-up review marked them resolved with no new High or Medium findings. This work did not include listening tests.

To follow the user's instruction to proceed while leaving Mac work open, we changed the prerequisites for starting 999 to 1064 and completed task 1129. Overall task 998 and task 1130 remain open. On resumption, cross-check Git, tque and the source fingerprints in the JSON. The following entries are historical snapshots.

## Public PCM words and automated Windows/Linux checks (2026-11-20)

Use this section as the latest status. The baseline was main 416caf9 (pushed through PCM design and internals). We then implemented 1127, 1128 and 1129 and ran automated verification. These changes were pending commit. Tasks 1128/1129 are complete in tque and parent 998 is at 83%. Keep Mac hardware task 1130 open. We integrated Mac acceptance for saved applications (1124/1069/1066) at c822e53.

See the [public PCM word implementation and verification record](PCM_PUBLIC_IMPLEMENTATION.md), [Claude review decisions](../reviews/1128-review-response.md) and [primary measurement data](../measurements/2026-11-20-pcm-public.json). We implemented 7 public words, State ownership, retry after interrupted CLOSE, busy handling for full restore, retention across dictionary append and English/Japanese HELP. Claude's final static review found no High or Medium issues. The checks passed across 22 Windows/Linux configurations, including input preservation in a dedicated console/PTY, 1124 core tests each, 162/167 host tests, zig build test and comparison with all reference books. Listening, actual Linux audio devices and Mac hardware were pending at the time and later verified.

On resumption, cross-check Git, tque and the source fingerprints in the latest JSON. Statements below such as “not yet implemented” and “1128 is next” are historical snapshots. Before proceeding with Mac acceptance, recheck the title of 1130 and its parent 998.

Added 2026-11-20. We committed and pushed PCM design and internals at 416caf9. We then completed audio host shutdown and cleanup 1127. Next are public words and ownership management in 1128. The host changes were pending commit. Mac 1130 was pending then and later verified. See the [latest handoff](../archive/CORE_EXTENSION_HANDOFF_2026-11-19.md) and [1127 results](PCM_HOST_LIFETIME_IMPLEMENTATION.md).

Integration update, 2026-11-20. We integrated saved application Mac acceptance from c822e53 (1124/1069/1066 complete). PCM design 1125 and internals 1126 are complete. Host lifetime 1127 is next. Mac PCM 1130 was pending then and later completed. The entries below reflect their respective dates.

Added 2026-11-20. We committed and pushed saved applications at 6512916. Leaving Mac 1124 open, we proceeded to PCM 998 design and internal ring buffer tasks 1125/1126. Host lifetime 1127 is next. See the [latest handoff](../archive/CORE_EXTENSION_HANDOFF_2026-11-19.md) and [PCM implementation scope](PCM_STREAM_IMPLEMENTATION.md). Public PCM words and host cleanup still awaited implementation. The PCM changes were pending commit.

Added 2026-11-20. We completed design, implementation and Windows/Linux acceptance for saved application startup, leaving Mac hardware acceptance open. See the [latest handoff](../archive/CORE_EXTENSION_HANDOFF_2026-11-19.md) and [implementation and Mac procedure](SAVED_APPLICATION_STARTUP_IMPLEMENTATION.md). The size/speed records and startup feature were pending commit.

Added 2026-11-19. See the [613 handoff](../archive/CORE_EXTENSION_HANDOFF_2026-11-19.md) for the latest state of core extension 613, implementation awaiting commit and next steps. The following sections reflect their respective dates.

Updated 2026-11-18. Refer to this document for current status and to the phase records and Git history for implementation history. Since tque display numbers can change, cross-check task names and parent-child relationships when resuming.

## Preparing for release 0.12.0 (2026-11-18)

- At the user's request, we updated `VERSION` to 0.12.0 and aligned display examples in the README, user manual, debugging documentation and source comments.
- We grouped pending CHANGELOG entries under 0.12.0 (2026-11-18).
- Retain the records below for pending hardware checks. Committing, tagging, pushing and preparing distribution packages were pending at the time and later completed.

## Common native window behavior on 3 operating systems and fullscreen support (#1005 / #1013 / #1014, 2026-11-18)

### Current status

- We aligned native windows on Windows with the shared contract for 3 operating systems ([G3 decisions](../design/DECISIONS.md), [study section 10.10](../design/NATIVE_WINDOW_STUDY.md)). This covers per-monitor DPI and moving between displays with different DPI, fitting `WINDOW-SIZE 0 0` within the work area, a 5-second creation timeout, nearest-neighbor rendering, input one character at a time with priority for Ctrl+C, mouse release on focus loss or closure, IME support in `GUI-FIELD` and a combined 5-second search limit for automatic display selection including Tk. See the [Windows acceptance record](../validation/WINDOWS_NATIVE_VALIDATION.md) for results. The user also completed physical keyboard and mouse checks.
- We added work area fitting for `WINDOW-SIZE 0 0` on macOS (`visibleFrame`) and Linux (`_NET_WORKAREA`). All 3 operating systems share the calculation in `src/window_layout.zig`. The macOS drawing rectangle now follows the same rules.
- For fullscreen support ([G10 decisions](../design/DECISIONS.md)), we implemented `FULLSCREEN`, `FULLSCREEN?` and `MOUSE-CURSOR` in Windows, Linux (EWMH), macOS (fullscreen Space) and Tk windows. The user verified Windows with an actual Alt+Enter keystroke. Linux was verified on WSLg XWayland (end of the [Linux record](../validation/LINUX_NATIVE_VALIDATION.md)). **The macOS version had never run on a Mac at this point** (cross-build and Codex review only).
- Adding the built-ins `GFX-FULLSCREEN`, `GFX-FULLSCREEN?` and `GFX-MOUSE-CURSOR` causes dictionary images saved earlier with `SAVE` to be rejected with `INVALID IMAGE`. Rebuild and save them from source.
- Each change was committed after Codex review and correction of the findings.

### Mac work (unavailable on this Windows machine)

Prepare with `zig build` at repository root.

1. **Fullscreen (tque macOS fullscreen acceptance under #1019)**
   - Sigma window `zig-out/bin/sigma tests/scripts/check-fullscreen.fs`
   - Tk window `zig-out/bin/sigma -e "REQUIRE-GRAPHICS ALSO GRAPHICS DISPLAY-TK" tests/scripts/check-fullscreen.fs`
   - Expect a fullscreen Space at startup and `fullscreen: 1` in terminal. Control+Command+F restores the window with `fullscreen: 0` and no `key ...` line. `F` restores fullscreen, `W` returns to window, Enter alone stays fullscreen (`key 13`), `C` hides the image cursor except over title bar and toggles it back, `Q` quits.
   - Check that entering and leaving via green button changes `fullscreen:`, closing in fullscreen reopens fullscreen on next image, and Command+Tab and Dock switching work.
   - Possible issues (checks waived 2026-12-31 when user excluded Mac display and keys) include briefly showing a normal window before fullscreen, system interception of Control+Command+F and visible transparent cursor.
2. **`WINDOW-SIZE 0 0` work area (tque macOS 0 0 work area limits under #1023)**
   - `zig-out/bin/sigma tests/scripts/check-auto-size.fs`
   - Expect 320×200, 1600×1200 and 4000×1000 images for four seconds each. Each window including title and borders should fit outside menu bar and Dock. Circles should remain round.
3. Record results in [macOS acceptance](../validation/MACOS_P10_VALIDATION.md) or a new record with macOS version, model, display size and scale, then close tque.

### Linux #907 review fixes (2026-11-18)

Limited `WINDOW-SIZE 0 0` to the intersection of the current Xinerama monitor and `_NET_WORKAREA`. Use pointer monitor before display and fall back to whole desktop if unavailable. See end of [Linux records](../validation/LINUX_NATIVE_VALIDATION.md) for regression and limits. User verification and coordinate logs passed for three images on Linux hardware, closing #1035. Fixed native position restoration and Tk cursor switching from #1032. Automated desktop retest and user physical retest passed, closing #1032 too. Same record contains results.

### Linux hardware verification (#1032 and #1035 completed 2026-11-18)

Procedures below ran on Ubuntu 26.04.1 LTS, GNOME Shell 50.1 and XWayland only. Results and limits at end of [Linux records](../validation/LINUX_NATIVE_VALIDATION.md).

Prepare with `zig build` at repository root (X11 windows enabled by default). Use an actual desktop with a window manager.

1. **Fullscreen (Linux acceptance under #1019)**. See physical keyboard procedure in [Linux records](../validation/LINUX_NATIVE_VALIDATION.md). Exit with Alt+Enter. Test both Sigma and Tk windows.
2. **`WINDOW-SIZE 0 0` work area (Linux 0 0 work area limits under #1023)**. Run `zig-out/bin/sigma tests/scripts/check-auto-size.fs`. Window including borders should fit around panels. WSLg lacks `_NET_WORKAREA` so only simulated values were possible (later user verified actual GNOME, [Linux records](../validation/LINUX_NATIVE_VALIDATION.md)). Record possible first-window overhang by frame size since decorations are initially unknown.
3. Record distribution and version, X11 or XWayland, window manager or desktop name and version in [Linux records](../validation/LINUX_NATIVE_VALIDATION.md), then close tque.

### Outstanding checks outside registered tasks

- Windows hardware fallback to Tk or terminal when Sigma window cannot open. Normal environments do not reproduce creation failure. Proposed a failure injection switch to the user. User later excluded the check on 2026-12-08.

## macOS AppKit window and IME (#917 / #975 / #922, 2026-11-17)

### Status

- Completed #975 GUI-FIELD physical IME check and #922 macOS AppKit acceptance. Verified all children and closed parent #917 macOS on 2026-11-17. See [study 10.13, additional #922 checks](../design/NATIVE_WINDOW_STUDY.md#1013-macos-work-plan-912-913-922) for eight section 6 results.
- Fixed three bugs in `src/host_window_macos.zig` during #922. Child and window survived parent signal exit, closure overlapping `SHOW` yielded -265 and later `wish` inherited window pipes. Added parent-side key release and mouse `-1 -1` on child exit and changed title to “FORTH/Sigma graphics”. In addition to synthetic clicks testing the close/`SHOW` race, user confirmed reopening after closing during computation in final build.
- After Codex review ([original](../reviews/MACOS_WINDOW_CODEX_REVIEW.md), [response](../reviews/MACOS_WINDOW_REVIEW_RESPONSE.md)) fixed key release and mouse button loss on full queues and pipes. User verified IME, wheel events and reopening after closure during computation again on revised build.
- User decision 2026-11-17. Accept macOS bringing the window forward and taking key focus on first `SHOW` (G3 addendum).
- Moved `GFX-AUTO-DISPLAY` and `GFX-AUTO-DISPLAY!` near end of `definitions` before two IME words. Previous release graphics dictionaries return `INVALID IMAGE`. Rebuild from source.
- Updated CHANGELOG `[Unreleased]` with native macOS windows, `DISPLAY-AUTO` and IME for `GUI-FIELD`. Version unchanged.
- After fixes passed `zig build`, `zig build test`, `-Dgraphics=false`, `-Dfiles=false`, x86_64 macOS and Linux musl cross-builds, `python3 scripts/word-reference.py --check --sigma zig-out/bin/sigma`, `python3 scripts/check-docs.py` (zero findings) and `git diff --check`.
- Added `tests/scripts/check-window.fs` for user checks of physical mouse, moving, resizing and closing during input waits and calculations.

### Exclusions

- Unavailable locally and excluded by user on 2026-11-17 were external and mixed-scale monitor transitions and automatic selection via SSH without GUI. Avoid registering them as pending tque checks.
- No x86_64 Mac available. Cross-build succeeded. Continue excluding runtime checks.
- Performance measurements recorded without pass judgments.

### Known results

- User operation and terminal logs showed trackpad momentum delivered as ordinary wheel events.
- Diagnostic build sustained 30 draws/s through 5120×2880 and about 25 at 6400×3600. Drawing capped at 60/s. See study 10.13 actual drawing counts.
- IME #975 passed inline display, candidate position, committed UTF-8, cancellation and input after empty composition or focus loss.
- Terminal logs confirmed physical left and right button presses and releases and both wheel directions.
- Graphics dictionary created by `SAVE` in 0.11.2 (`SIGIMG46`) returns `INVALID IMAGE` with current build because four new built-ins changed ABI signature. Regenerating from source works.
- Excluded signing and notarization from #922. Skip installer creation, signing, notarization and Gatekeeper assessment.
- See [native window study 10.13](../design/NATIVE_WINDOW_STUDY.md#1013-macos-work-plan-912-913-922) for specification and acceptance and [10.9–10.12](../design/NATIVE_WINDOW_STUDY.md#109-recommended-common-specification-2026-11-17-tque-909) for IME history.

## Fix for optimized EKEY failure in GitHub Actions (2026-11-15)

The `v0.11.0` [release run](https://github.com/fukuyori/ForthSigma/actions/runs/43675216095) failed two cases, P06a input switching and EKEY UTF-8, with `-Dcpu=baseline -Doptimize=fast` on Windows and Ubuntu. This occurred at commit `4802167` before moving test scripts.

Downloaded official Zig 0.17.0 to `.work/ekey-ci/` and checked SHA256 against official index. Reproduced both on macOS arm64. Diagnostic logs showed correct bytes such as `{195,169}` but decoded 195 instead of 233. Minimal UTF-8 decoding with direct `@intCast` from signed i64 to u8 failed on 0.17.0 and passed on 0.17.1. Linux x86_64 LLVM IR from 0.17.0 used `trunc nuw nsw` before the unsigned-cell workaround and `trunc nuw` afterward.

Changed event-to-byte conversion in `src/core/event_input.zig` to a common helper via unsigned cells. Retained checked-build range validation. Added regressions for 1–4-byte EKEY? boundaries, invalid or partial UTF-8 and preservation of subsequent KEY bytes. Semantics unchanged. Regenerated EKEY? example from new regression, verified both language references and updated source fingerprints.

Zig 0.17.0 fast tests after fix passed 1063, skipped 7 (core 1001/5, host 62/2). Linux x86_64 EKEY cross-compilation succeeded. Ordinary Zig 0.17.0 tests also passed 1063 and skipped 7. Fast executable build, EKEY pipe, POSIX PTY and 37 P10 integration cases passed. Zero documentation findings. Cross-compilation excludes actual Windows/Linux runtime verification. Evidence in `.work/ekey-ci/` includes `before-0170-fast.log`, `diagnostic.log`, `cast-{before,after}.log`, `cast-0171.log`, `after-0170-fast.log`, `ir-cast-comparison.txt` and generated IR. User explicitly requested removing existing `v0.11.0` tag, committing fix, recreating same tag and pushing. Include EKEY fix in CHANGELOG 0.11.0. Check Git history and remote for published commit and tag. Verify later Actions outcome separately.

## Test script relocation (2026-11-15)

Moved 99 files matching `test-*`, `verify-*`, `probe-*` and `gforth-p00/` into `tests/scripts/`. Continue running from repository root. Updated callers, documentation, test root resolution and imports. Keep generators, builds, distribution, benchmarks and documentation checks under `scripts/`. See [examples and categories](../../tests/scripts/README.md). Preserve hashed paths in measurement JSON and external reviews as historical records.

After relocation verified Python syntax for 97 files, five reference regressions and 19 behavior cases, nine signing mocks, 18 line editing cases, 37 P10 integrations, 13 runtime cases and 36 unit/build/integration cases in debug exclusion matrix. Documentation findings zero. Linux-only benchmark tests checked for import only. Gforth comparisons and Windows-only tests were outside this rerun. Evidence `.work/script-move/`.

## Version update (2026-11-15)

User requested 0.11.0. Updated checklist display and log examples, changelog and development records. Preserved old measurements. Created no packages or tags.

On 2026-11-17 updated to 0.11.1 at user request and revised same locations. Preserved per-platform debug output records (`tests/scripts/debug-outputs`) captured on 0.11.0.

Same day updated to 0.11.2 at user request in same places. Since 0.11.1 only `GFX-TCL` description changed, leaving behavior and dictionary ABI unchanged.

## macOS P10 validation and plan 542 completion (2026-11-15)

On macOS 27.2 arm64 with Zig 0.17.1, `16945a5` passed 312 build, unit, P10 integration and cross-configuration save/load cases for normal and eight individual feature exclusion builds. Normal unit passed 1062 and skipped 7. Passed 13 runtime cases, runtime dictionary comparison, 35 standard keys, 28 output examples and 132 usage examples with zero documentation findings. [macOS P10 validation](../validation/MACOS_P10_VALIDATION.md) records environment, counts and commands. Evidence `.work/p10/macos/`.

- Extended `verify-feature-matrix.py` with `--platform macos` without application or version changes. Queried tque and checked child completion before marking done in order 752 → 742 → 553 → 542. Rechecked all descendants of 542 done and auto 100% (`tasks-before.json` and `tasks-after.json`). No commit, tag or push at this point.

Remaining P10 work complete. VM optimization was in planning and review, with prototypes following later. Await user instructions before further implementation. This section supersedes older status records below.

## Additional native Linux checks and integration into original worktree (2026-11-15)

At user's request for Linux #553, tested in a separate worktree based on `9d26340`. Linux Zig build runner for normal and eight individual exclusion variants, 312 P10 cases, 482 boundary cases, 24 PTY/FIFO, 10 POSIX integrations, 13 runtime checks and documentation passed. See [Linux P10 validation](../validation/LINUX_P10_VALIDATION.md) for details and evidence. tque #754 done auto 100%. Mac hardware #752 still pending then, leaving #742, #553 and #542 open.

Following user integration instructions, fast-forwarded original `/home/fuk/source/zig/ForthSigma` to `9d26340` and integrated Linux fixes, docs and `.work/p10` artifacts. Saved prior uncommitted CATCH changes in stash “Preserve pre-integration CATCH changes 2026-11-15” and `/tmp/ForthSigma-catch-before-integration.patch`. Since main included another CATCH recursion fix, retained regression tests for deep recursion, SYNONYM/EXECUTE/DEFER, limit catching and local restoration without overlaying old core changes.

Added direct Linux execution to `verify-feature-matrix.py` and excluded comparisons of indeterminate glibc signal mask reserved bytes. Reviewed Japanese explanations for impact and updated source fingerprints. Changes include validation infrastructure, regressions and records. After integration passed 1063 with 6 skips, normal build and 37 P10 cases, zero documentation findings. Updated reference lines. Preserved separate worktree changes and evidence in original folder before removing the separate worktree. See Linux P10 records.

## VM performance plan and review

At user request prepared a [performance plan](../plans/VM_PERFORMANCE_PLAN.md), requested Claude Code review, checked findings against source, revised and completed limited follow-up. Saved [decisions and results](../reviews/VM_PERFORMANCE_REVIEW.md), [original review](../reviews/VM_PERFORMANCE_CLAUDE_REVIEW.md) and [follow-up](../reviews/VM_PERFORMANCE_CLAUDE_FOLLOWUP.md) separately. Displayed model claude-sonnet-5-5. Actual Read/Grep calls totaled 10 initially and five on follow-up, without commands or edits. Follow-up reported no major remaining issues and a conditionally safe experiment plan, without guaranteeing gains.

After identical-binary A/A checks and generated code inspection, first try passing Running by value and keeping it local. Remove unconditional outer writeback and preserve failure PC, helper updates and CATCH restoration. Move stop checks only after identifying every side-effect boundary. Avoid automatic expansion to boundary exits, VM duplication, feature cuts, JIT or assembly. Include dedicated CATCH timing, size changes within 1% each and unchanged memory capacity.

At user direction also requested agy CLI 1.5.9 review and summarized engine, threaded, prim and except from pinned Gforth c479e1e in [reference study](../design/GFORTH_VM_REFERENCE.md). Saved [agy report](../reviews/VM_PERFORMANCE_AGY_REVIEW.md) and [disposition](../reviews/VM_PERFORMANCE_REVIEW.md). History showed SUCCESS with 14 read_file calls on 13 files. Model unspecified. No command or editing calls. Verified source hashes. CLI warned plan conflicted with slash prohibition and actually used request-review, so plan enforcement cannot be claimed.

Incorporated agy findings on failure PC/backtrace when CATCH success 0 lacks capacity without outer CATCH, releasing all continuations on BYE, outer/inner resumeCatch handoff and fixed δ_i denominators. Added A2 to try noinline and cold exception helpers only if generated code shows excessive expansion. Draw on Gforth local state and exception boundaries without GPL code reuse, raw stack mixing, computed goto or full TOS caching. Gains remain uncertain and further additions lacked full rereview.

Saved [diagnostic evidence](../measurements/2026-11-15-vm-diagnosis.json) for sharing. Reproduced integer arithmetic +59.0% and LOOP +37.9% for f1140c7 overall without isolating responsible generated instructions. Prototypes, A/A calibration and new code inspection were pending then. Tque registration and completion followed later. Record measurements, plans, reviews and evidence alongside measurement test fixes.

## Latest measurements

On 2026-11-17 repeated [size and speed measurements](../measurements/SIZE_SPEED_MEASUREMENT.md) under matching conditions by user request and saved [raw data](../measurements/2026-11-17-size-speed.json). Target Sigma 0.11.0 implementation `f1d641c`. Twelve configurations passed builds, startup and exclusion checks across both OSes. Normal Windows 1,809,408 bytes, Linux musl 1,891,456 (+2,560 and +3,456). Without graphics and floating point Windows 1,110,528, Linux 1,139,040 bytes. On WSL2 CPU0 timed eight kernels over 100 million iterations each seven times. All checksums matched. Geometric means of median CPU time ratios were Sigma 2.59× normal Gforth 1.0.2 and 7.46× fast. All eight Sigma times fell by 15.8–34.9%, geometric mean 25.7%. Whole-executable comparison cannot isolate individual changes. Actual display, audio playback and Windows timing were checked later. Previous record follows.

On 2026-11-15 measured [size and speed](../measurements/SIZE_SPEED_MEASUREMENT.md) by user request and saved [raw data](../measurements/2026-11-15-size-speed.json). Target implementation `50e661e`. Zig 0.17.0 fast, baseline CPU and strip built and launched 12 Windows/Linux configurations covering normal, float off, graphics and float off, graphics only off, sound only off and minimal. Normal Windows 1,806,848 bytes, Linux musl 1,888,000. User-requested graphics=false plus float=false Windows 1,107,968, Linux 1,135,488 bytes. Verified extra configurations and feature exclusion. Graphics alone excluded Windows 1,554,944 bytes, Linux 1,646,240. Sound alone excluded Windows 1,724,416 bytes, Linux 1,791,576. Both individual exclusions retained floating point. Sound exclusion generated images. Float-only exclusion passed four integer drawing and pixel readback cases across both OSes. Display and audio playback verified later.

WSL2 CPU0 timings used eight kernels at 100 million iterations, discarding one warmup and retaining seven runs. All checksums matched. Excluding startup and compilation, geometric means of median CPU time ratios were Sigma 3.50× normal Gforth 1.0.2 and 10.06× fast. Limited kernel data cannot establish general performance or regression against older tables. Excluded Gforth 0.7.9 because missing libgfdisasm2.la prevented startup. Left installation and environment unchanged.

Measurement tests passed unsupported -e to Python. Fixed test invocation in `tests/scripts/test-benchmark-runtime.py` and passed three cases without changing measurement or application logic. Record report, raw JSON, improvement plan, reviews and decisions, index, implementation notes, handoff and tests. Executables, build logs and early trials in `.work/measure-20261115/`.

## Recent deferrals and publication record

User's final guidance was to skip changes that would make the system too large. Deferred 582 (eight assembler words), 583 (five TRY words) and 584 (nine Gforth-specific block extensions). Completed assessments only. At user request recorded decisions in titles and rechecked all three done auto 100%. Discard the initial 584→583 implementation proposal. Resume only with a concrete use and new instructions.

Committed and pushed word reference, implementation checks and Claude Code review fixes as `7b9e4dd` and deferral records for 582–584 as `50e661e`. Verified origin/main tip `50e661e9758cf41234da84946204930bb09a09af` after measurements. The following four documents were tracked publication records.

| File | Change at publication | Content |
| --- | --- | --- |
| `docs/reviews/GFORTH_ASSEMBLER_REVIEW.md` | Added | Reasons for deferring eight words in 582 and effects on VM, ABI, persistence and lifetime |
| `docs/reviews/GFORTH_DEFERRED_WORDS_REVIEW.md` | Added | Assessment of 583 and 584, final deferral and assessment completion |
| `docs/plans/GFORTH_WORD_PHASES.md` | Updated | Decisions for 582–584 and study references |
| `docs/development/HANDOFF.md` | Updated | This handoff |

Publication included both studies.

Next implementation plan check was macOS hardware P10 (752). Query then showed 742 todo auto 90%, parent 553 todo auto 95%, plan 542 todo auto 99%, 752 todo auto 0%. Task 753 to document all words was done auto 100%. Assessments 582–584 sit outside 542 and their completion leaves P10 and 542 separate.

Deferral review included static study, documentation changes and tque updates and queries without repeating builds or runtime tests. Subsequent size and speed measurements appear above. Platform counts and all-word checks below record earlier implementation and validation work.

## Status at the time

- Deferred all eight words in 582 to control size given native execution, CPU/OS ABI, persistence and lifetime effects. Recorded in [assembler study](../reviews/GFORTH_ASSEMBLER_REVIEW.md) and tque title by user request. Rechecked assessment done auto 100%. Implementation unchanged.

- Deferred full support in 583 and 584 under the user's size condition. Recorded conclusions in tque titles as requested and verified both assessments done auto 100%. See [support study](../reviews/GFORTH_DEFERRED_WORDS_REVIEW.md) for VM exception continuation and block file effects. Original order gives no authority to resume implementation.

- Documentation task 753 complete auto 100%. Created [complete word reference](../word-reference/WORD_REFERENCE.md) and [reading guide and examples](../word-reference/WORD_REFERENCE_GUIDE.md) in English and Japanese. All 1,503 entries include Japanese explanations, examples and cautions. Checked all 1,463 runtime entries across seven vocabularies plus 40 syntax and local declarations. No omissions. Passed 132 standalone examples, 28 output checks, 35 standard key values and `zig build test`. Added checks for changed translation sources and missing descriptions or examples. Addressed implementation and Claude Code findings and passed 19 behavior regressions and five selection/fingerprint regressions. See [coverage and validation](../word-reference/WORD_REFERENCE_STATUS.md) and [fixes and review](../reviews/WORD_REFERENCE_REVIEW.md) for limits.

- P10 task 742 was in progress. Windows and WSL checks 749–751 each passed 312 cases (37 normal, 268 across eight individual exclusions and seven cross-configuration image loads). Final normal build and HELP and document consistency complete, zero documentation findings. [P10 record](P10_IMPLEMENTATION.md). Mac 752 completed too (above).

- Windows verification complete. Passed 1058 with 10 skips normal and 582 with 457 skips minimal. Normal and freestanding builds, 24 integrations, 378 boundary cases, 36 console cases and 13 existing block/EKEY/runtime cases passed. User reported “ok” for IME, full-width and emoji editing and display. Closed tque 537–540, 718, 719 and Windows checks on auto. [Windows validation](../validation/WINDOWS_VALIDATION.md).
- Further Windows fixes preserve existing CRT attributes and restore console mode after SYSTEM. Completed WSL-specific 728–741 on auto, rechecked children and closed 607. P10 and 542 integration remained. [Task map](../reviews/PLATFORM_TASK_AUDIT.md).
- WSL2 Ubuntu on latest source passed normal 1062 with six skips, minimal 586 with 453 skips, 482 boundaries, 24 PTY/FIFO cases, 15,371 P01–P03 matrix cases, nine CLI, EKEY pipe/PTY, 20 SHOW PTY and 10 POSIX integrations among others. Preserved prior 18 line editing passes. CLI, runtime and saved executable integration passed with initial stack 1 MiB. Compiled for Linux on Windows and ran under WSL. Excludes specified Gforth comparisons and Linux Zig build runner. [WSL validation](../validation/WSL_VALIDATION.md).
- Completed P00, S01, P01–P09 and requested reviews. All 50 P09 words complete, tque 576, 577, 578, 552 and 701 closed on auto. Pushed P09 review fixes `a76d000` and examples and docs `7ce9a4f`. [Implementation](P09_IMPLEMENTATION.md) and [review](../reviews/P09_REVIEW.md).
- Completed 698 investigation, fixes and validation on auto. Fixed SHOW overwriting text after explicit STDOUT writes and SYSTEM/SH/editor execution. See Git history for fixes and handoff. [Fix record](OUTPUT_ACTIVITY_FIX.md).
- macOS 698 checks passed normal 1061 (six skips), minimal 585 (453 skips), freestanding, ordinary build, 20 half-block/Sixel macOS PTY cases, P09b comparisons, editor and save/restore. Evidence `.work/698-*`. Excludes Windows/Linux hardware.
- Tque hierarchy 121 → 415 → 542 → 553 (P10) → 742. Verified 742, 553 and 542 done auto 100%, 743–754 also done. Completed Windows/Linux baseline 607 and quoted EDITOR 702.
- Committed `docs/design/NATIVE_WINDOW_STUDY.md`, `examples/graphs.fs`, `graphs-tk.fs` and related documents. Deferred native window implementation study.

## Next steps and workflow

- Word documentation complete. For additions and fixes update Japanese explanations and examples and check all via `python scripts/word-reference.py --check --sigma zig-out/bin/sigma.exe`. If translation sources change, review Japanese before updating fingerprints via `--record-reviewed-sources`. Example excerpts depend on preparation and expected errors in referenced contexts.

1. Mac P10 validation 752 and plan 542 complete. Recheck via [macOS validation](../validation/MACOS_P10_VALIDATION.md) and `--platform macos`. VM performance prototyping awaited user direction.
2. Windows and WSL checks 749–751 complete. Avoid repeating full configuration runs, WSL cross-configuration image loading or build and documentation checks after HELP changes. See [P10 record](P10_IMPLEMENTATION.md) for coverage and evidence.
3. Record evidence and mark relevant tque tasks done at completion. Keep names limited to work without status labels such as completed, pending or remaining. Use completion flag and auto progress. Verified criteria for 752, 742, 553 and 542 and closed them at auto 100%.
4. Rebuild old images due to ABI changes from P09 built-ins. Fix 698 adds no ABI changes. Limit HANDOFF to status, next work and constraints. Keep details in validation records.

## Artifacts and commands for resumption

- At measurement and planning start HEAD and origin/main were `50e661e`. Published complete word reference and HELP fixes `7b9e4dd`, Windows/WSL changes `eaf0fe1` and 582–584 deferral records `50e661e`. See above for artifacts. Recheck `git status --short --branch` and actual remote tip when resuming. Preserve existing changes.
- P10 scripts `tests/scripts/verify-p10.py` (normal and excluded integrations), `tests/scripts/verify-feature-matrix.py` (eight builds, unit and integration), `tests/scripts/verify-p10-cross-build.py` (loading normal images in excluded builds).
- Existing exclusion binaries `.work/p10/windows/no-<機能>/bin/sigma.exe` and `.work/p10/linux/no-<機能>/bin/sigma`. Features `float files help tools image graphics audio debug`. Check source and build date before rerunning.
- Integration via `python tests/scripts/verify-p10.py --sigma <実行体> --disabled <除外機能> --output <JSON>`. Omit `--disabled` for normal builds. Specify Linux executable using Linux path from WSL.
- Cross-configuration loading via `python tests/scripts/verify-p10-cross-build.py --default <通常版実行体> --matrix <.work/p10/windows または linux>`. On WSL use WSL Python.
- Evidence `.work/p10/windows-default.json`, `linux-default.json`, both OSes' `matrix.json` and configuration logs, Windows `cross-build.json` and `.work/p10-docs.log`. Check `complete: true`, counts and actual logs together.
- Additional execution checks complete. `.work/p10-refresh.log` and updated JSON contain latest Windows and WSL results. Final builds `.work/p10-windows-final-build.log` and `.work/p10-linux-final-build.log`, final document check `.work/p10-docs-final.log`.

## Constraints

- Commit, tag or push only on explicit request. Continuing ordinary implementation alone does not authorize them.
- Manage Windows/Linux checks separately under 607, pipes/SH-GET in 695 and P06c in 696. See above for Windows scope. Freestanding build verification excludes hardware execution.
- Clarify ambiguous specifications or intent before implementation in ordinary chat without queued follow-ups or dedicated question tools. Avoid reproducing invalid access or undefined behavior specific to comparison Gforth. Never reuse GPL implementation code.
- Distinguish standard EKEYS (fixed wid3) from GRAPHICS key values and search order. Terminal EKEY/EKEY?/KEY-IOR Ctrl+C interrupts (-28). File/pipe byte 3 remains character 3. Approved EKEY EOF change uses K-EOF (KEY -262, KEY-IOR -512).
- Dictionary images use SIGIMG45/46/47. Reject older formats and mismatched ABIs. Relocate addresses through explicit typed registration without guessing from raw cells.
- Restrict package creation to script checks. Follow [update checklist](../version-update-checklist.md) for version changes.
- Follow user permissions for external files and data. Previous sessions allowed specified Gforth, tque, Git remote and requested Claude Code/agy reviews. This session explicitly allowed tque commands only. Avoid extending that permission to other external access.
- `.work/`, `.zig-cache/` and `.zig-global-cache/` are validation artifacts outside Git. Preserve them across clean/reset and exclude from commits.

## Validation and references

Ordinary checks use `zig build test` and `zig build`. Select minimal builds and additional tests according to changes. Serialize tests sharing verification files. Build executables before comparisons.

Specified Gforth commit `c479e1eec66dd57a2441c3020177267ba70d3bdc` at `.work/gforth-audit/gforth-build/` (Gforth 1.0.1 rebuilt with GCC16). Missing local artifacts cannot establish earlier measurements.

- [Base specification and comparison](../spec/GFORTH_P00_SPEC.md), [phase table](../plans/GFORTH_WORD_PHASES.md), [decisions](../design/DECISIONS.md)
- [S01 review](../reviews/S01_REVIEW.md), [P01 review](../reviews/P01_REVIEW.md), [P02 record](P02_IMPLEMENTATION.md), [P03 record](P03_IMPLEMENTATION.md), [P04 record](P04_IMPLEMENTATION.md)
- [P05 record](P05_IMPLEMENTATION.md) and [review](../reviews/P05_REVIEW.md), [P06 record](P06_IMPLEMENTATION.md) and [review](../reviews/P06_REVIEW.md), [P07 record](P07_IMPLEMENTATION.md), [image format](../spec/IMAGE_FORMAT45.md)
