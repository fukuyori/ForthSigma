# Saved application startup — implementation and verification

English · [日本語](SAVED_APPLICATION_STARTUP_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-20. Baseline main `d9e88f2`, Zig 0.17.1, working tree with uncommitted changes. The specification (1067), implementation (1068), Windows/Linux acceptance (1123), and Mac acceptance (1124) are complete, closing acceptance task 1069 and parent task 1066. See “Acceptance on a Mac (1124)” below.

See the [adopted design](../design/SAVED_APPLICATION_STARTUP_DESIGN.md), [design review assessment](../reviews/1067-review-response.md), [implementation review assessment](../reviews/1068-review-response.md), and [measurements, configurations, and SHA256 values of executables and sources](../measurements/2026-11-20-saved-startup.json). The earlier [size and speed measurements](../measurements/SIZE_SPEED_MEASUREMENT.md) cover 789420e and predate this startup feature.

## Implemented behavior

- The image word set now includes `APP-ENTRY! ( xt -- )`, `APP-ENTRY@ ( -- xt flag )`, and `APP-ENTRY-OFF ( -- )`. Register a completed executable colon definition. Removing it clears the registration. SAVE and full restore preserve the registration. Appending a dictionary preserves the destination's registration.
- After restoration, a SAVESYS executable runs its entry word exactly once. It clears SOURCE and related input state and passes the current argv, preserving empty strings, spaces, Japanese text, and option-like strings. Saved executables without an entry word retain their previous startup behavior.
- Only a leading `--sigma` activates host controls. Use `--sigma --no-app -- -e ...` to run diagnostics without clearing the registration. Corruption in a recognized embedded image prevents fallback to normal startup.
- The footer remains SIGEND01. The new built-ins change the image ABI, so recreate older dictionary images from source. Startup requires read access to the executable itself.
- SAVESYS writes to an exclusive temporary file in the same directory and publishes it atomically after successfully completing the footer, flush, mode settings, and close. It rejects self-overwrite even via relative names or hard links, final symlinks/reparse points, non-regular files, and existing read-only destinations.

Claude Code performed read-only reviews alongside design and implementation. We revisited process-wide umask changes on POSIX, drive-relative temporary paths on Windows, and the timing of diagnostic setup around restoration. A focused follow-up review found no specific high- or medium-severity defects. The original reviews, assessments, and adopted design are stored separately.

## Results

| Target | Result |
| --- | --- |
| Windows Debug core / host | 1097 passes and 10 skips / 151 passes and 12 skips, 0 failures |
| Linux musl Debug core / host (WSL) | 1097 passes and 10 skips / 155 passes and 15 skips, 0 failures |
| Windows `zig build test` | Passed the existing build tests, including runtime and freestanding checks. |
| Windows/Linux ReleaseFast | Builds and public process tests passed for 11 configurations each, 22 in total. |
| Mac aarch64 | Cross-compilation of core-check / host-check passed. See 1124 below for hardware results. |
| Complete word reference | Checked 1805 live dictionary entries, 1591 HELP entries, 28 documentation examples, and 401 individual examples. |
| Documentation | `python scripts/check-docs.py d9e88f2` reported 0 findings. |

The 11 configurations comprise 8 combinations of graphics/audio/extension plus builds excluding debug, files, or image. The build without image support started normally and lacked all 3 words. A separate check confirmed that the same kind of host rejected an attached image with a registered entry before execution.

Public tests covered single startup of the generated executable, empty SOURCE, arguments and capacity errors, the prefix and startup bypass, formatting and logs, normal return, items left on stacks, BYE, QUIT, THROW, and legacy behavior without a registration. They also checked prevention of base duplication when resaving, rejection of relative aliases for the executable itself, hard links, and final symlinks, rejection of damaged CRC/ABI/root/footer data, and cleanup of owned temporary files. The normal build passed with Japanese destination and executable paths. Existing read-only destinations were preserved on Windows and Linux. These checks cover only a subset of possible permissions and ACLs.

Core tests covered atomic registration failure, FORGET/MARKER, ID reuse, image round trips, preservation of the destination on append, rejection of a corrupt root before apply, and empty SOURCE. Host tests injected faults at 7 stages (base, image, footer, flush, mode, close, and publish) and confirmed that the existing output remained OLD every time. Additional process tests passed for trace/profile/log on restored short calls and status 1 from CLI StepLimit.

In a dedicated hidden Windows console, Ctrl+C during NS produced USER INTERRUPT, status 1, and restoration of the console mode. The OS terminated an infinite computation with status 3221225786. In a dedicated Linux PTY the corresponding checks confirmed status 1 and termios restoration, and termination by SIGINT. No implicit VM interrupt polling was added. Cleanup cannot be guaranteed when the OS terminates an ordinary infinite computation.

This work did not include new display, audio, or gamepad hardware tests. It covered existing resource unit tests and exit paths. Task 1057 covers integration with future PCM, frame, and task resources. The implementation provides no guarantees for all ACL combinations, hostile concurrent directory changes, or power loss. It adds no fsync. Output permissions follow the umask and directory inheritance rules for a new file without copying any custom ACL from the old destination.

## Reference startup times

ReleaseFast / baseline CPU / stripped, 15 runs after 1 warmup. The application consisted of an empty MAIN. The parent Python process measured total time from launch through exit, including 2 image checks, restoration, runtime setup, and cleanup. These measurements neither compare versions nor isolate the cost of inspect. Linux ran under WSL with the executable on `/mnt/d`.

| Image | Windows median (range), ms | Linux median (range), ms |
| --- | --- | --- |
| 87,558 B | 6.363 (5.971–7.259) | 13.538 (13.087–14.361) |
| 8,476,166 B | 36.389 (35.604–37.609) | 74.442 (72.588–193.131) |

The larger image used ALLOT for 8 MiB and a saved memory size of 16M. It does not represent lookup times for images containing large amounts of code or many words. The JSON record contains the raw values and helper source for reproduction.

## Reproduction and Mac tests for 1124

Run from the repository root with Python 3 and Zig. Start with the normal configuration. Then build the 8 combinations of graphics/audio/extension and the `-Ddebug=false`, `-Dfiles=false`, and `-Dimage=false` configurations under separate prefixes.

```sh
zig build test
zig build -Doptimize=fast -Dcpu=baseline -Dstrip=true
python3 tests/scripts/verify-saved-application.py zig-out/bin/sigma
python3 scripts/word-reference.py --check --sigma zig-out/bin/sigma
python3 scripts/check-docs.py d9e88f2
```

On Windows, add `.exe` to the executable name and also run the following command.

```powershell
python tests/scripts/verify-saved-application-windows.py zig-out/bin/sigma.exe
```

On a Mac, launch the executables generated by the public test above in separate processes and check SIGINT in a dedicated PTY. As in the existing execution control tests, exclude only the kernel input state PENDIN when comparing termios. Pass `--no-debug` to the public test for the build without debug and `--no-files` for the build without files. For the build without image support, check that normal startup lacks all 3 words and that automatic startup of a registered image is rejected.

Also run the following saved executable in a real terminal and press Ctrl+C. Verify USER INTERRUPT, status 1, and normal input and echo in the shell afterward. Record the terminal name, macOS version, machine model, Zig version, commands, output, exit codes, and excluded features. Keep 1124 and 1069 open until hardware acceptance is complete.

```sh
mkdir -p .work
zig-out/bin/sigma -e ": MAIN 5000000000. NS ; ' MAIN APP-ENTRY! SAVESYS .work/mac-wait BYE"
.work/mac-wait
echo $?
```

The dedicated PTY test covers OS termination of an infinite computation. CLI acceptance alone cannot establish display/audio hardware behavior or integration with subsequent resources.

## Acceptance on a Mac (1124)

2026-11-20, macOS 27.2.1 (26B131) / Apple M5 arm64 / Zig 0.17.1, target commit `6512916` with no uncommitted changes. All steps above ran and passed on the Mac.

| Check | Result |
| --- | --- |
| `zig build test` (Debug) | 23/23 steps, 1240 passes, 26 skips, 0 failures |
| Public tests (fast/baseline/strip, normal) | 13 checks passed. Generated executables ran in separate processes. Coverage included single startup, empty SOURCE, empty strings, spaces, Japanese and option-like arguments, prefix and bypass, capacity errors, format/log, normal return, BYE/QUIT/THROW and recovery, and legacy behavior without registration. Tests also covered Japanese destination and executable paths, preservation of an existing read-only destination, resaving, rejection of relative self-aliases/hard links/final symlinks and damaged CRC/ABI/root/footer data, PTY SIGINT during NS (status 1 and termios restoration), termination of an infinite computation by SIGINT, and temporary file cleanup. |
| Public tests by configuration | All 8 graphics/audio/extension combinations passed 13 checks each. `-Ddebug=false` (`--no-debug`) passed 12 checks and `-Dfiles=false` (`--no-files`) passed 13. |
| Without image support | Build passed. APP-ENTRY!/@/-OFF and SAVESYS were absent and the normal startup banner appeared. |
| Additional checks | Trace/profile/debug-log on the restored entry word, CLI StepLimit, and pre-execution rejection of a registered image on a host without image support (INVALID IMAGE) passed. |
| Reference startup times | Medians (ranges) over 15 runs were 4.595 ms (2.967–8.450) for 87,558 B and 32.579 ms (32.330–32.919) for 8,476,166 B. The conditions and caveats above apply. |
| Physical terminal (user-operated Ghostty) | Ctrl+C during the 5-second NS wait in `.work/mac-wait` produced `USER INTERRUPT !`, BACKTRACE, and status=1. The next `echo hello` echoed the input and returned `hello`. |
| Documentation | Checked 1805 words, 1591 HELP entries, and 401 individual examples. `check-docs.py d9e88f2` reported 0 findings. |

Logs and JSON are in `.work/1124-mac/` (`public-full.json`, `cfg-*.json`, `matrix.txt`, `noimage.txt`, `supplement.json`, and `manual-results.txt`). Additional checks used `supplement-mac.py`, adapted from `supplement_helper_source` in the measurement record by changing only the paths for Mac.
A local check showed that sending the ^C character without making the PTY the child's controlling terminal delivered no SIGINT and allowed the wait to finish. This was a test setup error and provides no evidence of real terminal behavior. Display and audio hardware operations and integration with later resources fall under 1057.
