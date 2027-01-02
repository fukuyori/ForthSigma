# P10 implementation record

English · [日本語](P10_IMPLEMENTATION.ja.md) · [Index](README.md)

Updated 2026-11-15. This record covers completed work and outstanding items for tque 742. Additional checks 749–751 have also been run and documented.

## Additional checks (749–751)

On both Windows and WSL, all 37 default configuration cases, 268 integration cases across 8 configurations with one feature disabled, and 7 cases loading images from the default build into a reduced build passed. That makes 312 cases per platform. Every JSON report had `complete: true`. The final default builds succeeded for Windows and Linux. The Linux executable was tested in WSL. We reused the earlier successful unit tests and builds for the reduced configurations and reran the additional cases.

| Disabled feature | Windows integration passes | WSL integration passes |
| --- | ---: | ---: |
| float | 36 | 36 |
| files | 30 | 30 |
| help | 37 | 37 |
| tools | 37 | 37 |
| image | 24 | 24 |
| graphics | 34 | 34 |
| audio | 34 | 34 |
| debug | 36 | 36 |

Rerun results are recorded in `.work/p10-refresh.log`, the updated `matrix.json` files for both platforms, `no-*-integration.json` for each configuration, `windows-default.json`, `linux-default.json` and `cross-build.json` for both platforms. The final build logs are `.work/p10-windows-final-build.log` and `.work/p10-linux-final-build.log`. We aligned the description of closed-pipe errors in HELP, the English and Japanese manuals and the compatibility list. `DECISIONS.md` records the scope of validation. The documentation check in `.work/p10-docs-final.log` reported 0 findings, and `git diff --check` passed. Testing saved images in SIGIMG45/46/47 format leaves actual graphics and audio device operation outside the scope. The tests covered 8 single-feature exclusions out of the 256 possible feature configurations.

## Work before the additional checks

- We wrote `tests/scripts/verify-p10.py` to exercise combinations of macros, anonymous definitions, search order, typed references, exceptions, FORGET/MARKER, save/restore and rejection of corrupt images. The default Windows build passed 37 cases. The default WSL build passed the original 25 cases before the additions. The reports `.work/p10/windows-default.json` and `.work/p10/linux-default.json` both had `complete: true`.
- We wrote `tests/scripts/verify-feature-matrix.py`. For all 8 single-feature exclusions below, Windows builds and unit tests, Linux builds and unit tests in WSL, and integration tests for each configuration passed. We cross-compiled the Linux test executables on Windows and ran them in WSL. These runs did not use the Linux Zig build runner.

| Disabled feature | Windows integration passes | WSL integration passes |
| --- | ---: | ---: |
| float | 30 | 30 |
| files | 24 | 24 |
| help | 31 | 31 |
| tools | 31 | 31 |
| image | 24 | 24 |
| graphics | 31 | 31 |
| audio | 31 | 31 |
| debug | 30 | 36 |

The table above shows pass counts before the additional checks. The platform directories contain `no-*-tests.log` and `no-*-build.log` for unit tests and builds. WSL execution logs are `no-*-native-test-0.log` and `no-*-native-test-1.log`. The integration JSON files and matrix now reflect the rerun. See the additional check results at the top for the updated counts.

- We wrote `tests/scripts/verify-p10-cross-build.py`. All 7 cases loading an image saved by the default Windows build into 7 reduced builds passed. Executing a saved floating-point word in the build without float returned -261, rejecting the excluded operation. See `.work/p10/windows/cross-build.json`. The build without image support was excluded because it has no loader.
- We corrected the registered word indexes in both manuals, omissions in the compatibility list, outdated descriptions of missing features and the Japanese P07/P08 tables. We changed `scripts/check-docs.py` to handle escaped vertical bars in Markdown and check all 950 builtins, including existing words. `python scripts/check-docs.py` reported 0 findings. See `.work/p10-docs.log`.
- The HELP entry for BROKEN-PIPE-ERROR now describes when the Windows CRT can return EINVAL.

Run `python tests/scripts/verify-feature-matrix.py --platform windows` or the same command with `--platform linux`. Use `python tests/scripts/verify-p10.py --sigma <executable> --output <JSON>` for the default configuration and `python tests/scripts/verify-p10-cross-build.py --default <default-build> --matrix <reduced-build-directory>` for cross-build loading.

## Checks on macOS hardware (2026-11-15, tque #752)

On macOS arm64 with Zig 0.17.1, builds, unit tests, P10 integration and cross-build save/load tests passed for the default configuration and 8 single-feature exclusions. The total was 312 cases, comprising 37 default, 268 reduced and 7 cross-build cases. The default unit tests had 1062 passes and 7 skips. All 13 runtime cases passed, the documentation check reported 0 findings, and the runtime dictionary and usage examples matched. See the [environment, counts, evidence and rerun instructions](../validation/MACOS_P10_VALIDATION.md). Use `--platform macos` to run the matrix.

P10 checks now cover Windows, WSL, native Linux and macOS. We closed tque tasks 752, 742, 553 and 542 in that order, working up from the children. A command-line query confirmed done status and auto progress of 100% for all tasks under 542. The scope remains 8 single-feature exclusions. It excludes exhaustive testing of all 256 configurations and actual display and audio devices.

## Additional native Linux checks (2026-11-15, tque #754)

Separately from the WSL checks run through Windows, the native Linux Zig build runner successfully built and unit-tested the default configuration and the 8 single-feature exclusions. All 312 P10 integration and cross-build save/load cases passed. Additional checks passed for 482 boundary cases, 24 PTY/FIFO cases, 10 POSIX integration cases, 13 runtime cases and documentation. See the [environment, evidence and results](../validation/LINUX_P10_VALIDATION.md). This work is tracked separately from the macOS hardware checks in #752.
