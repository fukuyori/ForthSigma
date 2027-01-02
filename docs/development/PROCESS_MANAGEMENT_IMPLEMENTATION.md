# Child process management implementation record (643)

English · [日本語](PROCESS_MANAGEMENT_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-19. See the [adopted design](../design/PROCESS_MANAGEMENT_DESIGN.md), [design review](../reviews/643-design-claude-review.md), [original native review](../reviews/643-native-claude-review.md), [original registry/core review](../reviews/643-registry-claude-review.md), and [assessment and changes](../reviews/643-review-response.md).

## Current scope

The specification (1097), pre-launch infrastructure (1102), Windows backend (1103), POSIX backend (1104), and parent task 1098 are complete. Task 1099 is also complete, covering core integration (1105), Tcl migration (1106), and documentation (1107). Public PROC words and Tcl share the OS backend. Full Windows/Linux acceptance (1100) and Mac acceptance (1101) passed, completing 643.

## Dispatch and ownership

- Core provides optional ProcessOps, registers 14 PROC words in EXTENSION, checks the stack and logical memory before execution, and places results. Append built-ins at the end. Keep OS resources out of VM State and saved images. Disabled files/extension support or a missing host gives -21. Graphics is independent.
- host_process_table.zig owns 64 public slots, 1 internal Tcl slot, monotonically increasing IDs that are never reused, configuration strings, native_owned/native_lost, and exit results. Keep table entries until the actual resources have been released.
- host_process_spec.zig/quote.zig handle environment edits, PATH/cwd searches, Windows CRT quoting, and executable preparation. Complete the required Zig allocations before creating the child.
- host_process_native.c/.h/.zig provide 3 synchronous Windows pipes, an inheritance allowlist of 3 endpoints, suspended launch followed by Job assignment and resume, and raw 32-bit exit values. Linux uses a fork/exec error handshake and manages CLOEXEC, file descriptors, and signals. POSIX retains the root process with WNOWAIT and separates group termination requests from final reaping. The Mac cross-build uses posix_spawn and retains the minimum version of 11.0.
- host_process_registry.zig/main.zig serialize launches on the VM thread. Transfer FILE ownership to FileSlot only after successful publication. Check reuse using the pair (proc ID, FILE ID). Use the same readers and writers as the waits in 639, ordinary FILE, and AVAILABLE. Handle startup failure, join/close failures, and cleanup at exit.

Tcl uses the reserved internal slot in the shared table. We removed the old Windows/POSIX launch, wait, and cleanup paths from host_process.zig. The adapter retains only wish discovery, temporary scripts, the synchronization protocol, and the display budget. The native record owns private FILE streams. stop_internal removes raw references and released_internal deletes the script. This slot is separate from the 64 public slots and consumes no public FILE ID. POSIX inherits stderr and Windows uses null as before. During Sigma shutdown, Tcl participates in the initial KILL and uses the shared deadline.

The [original migration review](../reviews/643-tcl-claude-review.md) and follow-up review confirmed retention of the resolved full path and cleanup of descendants on exit. The design and English and Japanese HELP specify that TCL-STOP reports cleanup errors as -265 even after resources have been reclaimed, and that a new launch must wait while ownership of unreclaimed resources remains.

## Checks performed

| Target | Result and scope |
| --- | --- |
| Normal Windows | Core had 1077 passes and 8 skips, host had 143 passes and 12 skips. All 23/23 steps passed, including runtime, freestanding, and execution tests. Core and host were recompiled from the final sources. |
| Linux musl/WSL | Core had 1077 passes and 8 skips, host had 148 passes and 14 skips, runtime had 15 passes. Recompiled from the final sources and ran in WSL. |
| files=false/graphics=false/audio=false | Windows core had 711 passes and 374 skips, host had 133 passes and 18 skips. All 13/13 steps passed. Pass counts exclude disabled features. |
| Mac arm64 | Core had 1077 passes and 8 skips, host had 136 passes and 15 skips. All 23/23 steps passed, including runtime and freestanding. Native, PROC word, and Tcl acceptance also passed on hardware. |
| Native C backend | 14 Windows, 16 Linux, and 16 Mac cases covered argv, Japanese environment values, cwd, concurrent processing of 131072 stdin bytes and 200000 bytes each on stdout/stderr, EOF half-close, distinguishing exit values 127/259 from launch ENOENT, TERM/KILL, multiple launches, and merge/null. |
| Fault injection | Launch failure rollback covered 8 stages on Windows and 5 on Linux. Across 24 failed launches, Windows handles stayed at 133→133 and Linux descriptors at 5→5. Linux tests also covered rejecting automatic reaping dispositions and reclaiming known streams after external reaping and ECHILD. |
| FileSlot integration | Tests on Windows and Linux verified that reusing a closed FILE ID did not cause a getter or FREE to close another file. After rollback at 3 publication failure points the same configuration launched again. An injected error equivalent to fclose consuming a stream still allowed root reaping and process removal while reporting the error. |
| Public PROC words | 4 cases each on Windows and Linux ran in Sigma. They covered stdin→EOF→stdout/stderr, repeated state queries, stale IDs, 0 and positive timeouts, refusal of FREE while running, null output, KILL→WAIT→FREE, and configuration retention after launch failure. READ/WRITE-AVAILABLE sent 131072 bytes on stdin while checking all 331072 stdout and 200000 stderr bytes. |
| Capacity and reuse | Windows and Linux ran 64 real processes concurrently. All reported state=1, the 65th returned EMFILE, and slots were reusable after KILL/WAIT/FREE on all processes. |
| Interruption | A dedicated hidden Windows console and Linux SIGINT interrupted indefinite PROC-WAIT. After -28 the child still reported state=1. The tests then explicitly called KILL/WAIT/FREE. |
| Inheritance and descendants | Verified that the parent's inheritable Event on Windows or fd on Linux did not leak to the child. Killed descendants through Job/PGID after root exit. |
| Tcl | On Windows and Linux, Tcl launched 3 times in the private slot with all 64 public slots full. Tests checked root reaping and script deletion after TCL-STOP, restart, and BYE. Tcl descendants also stopped on Sigma exit. |
| Tcl display budget | Reran the existing 8 cases on Linux x11, covering no response, a stalled large write, SIGSTOP, trickling events/partial data, normal operation, explicit TCL after timeout, and search retry. Failed children were reaped while Sigma remained alive. The native socket collision case was skipped because there was no local X11 socket directory. |
| Additional exclusion builds | The public PROC words also ran with graphics=false/audio=false. PROC-NEW gave -21 with files=false/graphics=false/audio=false. Normal tests with extension=false had 1063 core passes and 22 skips, 143 host passes and 12 skips, and 23/23 steps passed. |
| Core boundaries | A mock host verified argument and result order, absence of side effects on invalid memory or stack overflow, stack preservation on interrupted START/WAIT, and behavior with no host. |
| HELP and complete word reference | 1795 English and Japanese entries and 1581 HELP entries. Live dictionary comparison, 28 documentation examples, 391 individual usage examples, and 5 generator regressions passed. |

On Windows a direct Zig-to-native driver also checked empty strings, spaces, quotes, trailing backslashes, Japanese text, metacharacters, environment additions/removals/empty values, working directories with spaces and Japanese characters, and stdin. The C backend ctypes tests alone could not establish correct quoting and preparation in Zig. In the Linux descendant test, only a dedicated Python helper temporarily acted as a subreaper, reaped its own descendants, and restored the setting.

cmd.exe parses arguments differently from the CRT. The integration tests launched hostname.exe on Windows and /bin/echo on Linux directly, avoiding cmd command strings. Under the adopted contract, users who explicitly invoke a shell handle that shell's own rules.

## Main reproduction steps

```powershell
zig build test --summary all
zig build -p .work/643/windows
python tests/scripts/verify-process-words.py --sigma .work/643/windows/bin/sigma.exe
zig cc -shared -DSIGMA_PROC_TESTING src/host_process_native.c -o .work/643/process-native.dll
python tests/scripts/verify-process-native.py --library .work/643/process-native.dll
zig build core-check host-check runtime-check -Dtarget=x86_64-linux-musl -p .work/643/linux
zig build core-check host-check runtime-check -Dtarget=aarch64-macos -p .work/643/macos
```

The staged Linux tests each ran in WSL. Only the shared library for Python ctypes was built for Linux GNU to match WSL Python. Product executables and host tests used musl. Logs and JSON are in .work/643 and Mac results are in .work/1101/mac. Original reviews and decisions are in docs/reviews.

## Acceptance on a Mac (1101)

2026-11-19, macOS 27.2.1 arm64 / Zig 0.17.1. We created the normal build under `.work/1101/mac` and the build without graphics/audio/float under `.work/1101/mac-excluded`. Both configurations passed `zig build test --summary all`. The normal build passed the PROC fixtures. With files=false, PROC-NEW threw -21 as expected.

- `verify-process-native.py` checked argv/env/cwd and Japanese text, 3 streams of 200000 bytes each and 131072 bytes on stdin, exits 127/259, TERM/KILL, multiple launches, merge/null, prevention of fd inheritance, killing descendants after root exit, 4 stages of posix_spawn rollback, retention of 4 descriptors after 24 launch failures, rejection of SIGCHLD automatic reaping, and external reaping. Results are in `.work/1101/mac/process-native.json`.
- `verify-process-words.py` checked half-close and repeated state reads, child survival and KILL during a timeout, concurrent collection of 331072 bytes on stdout and 200000 on stderr while sending stdin, configuration retention after launch failure, and repeated reads of state and exit code (3) for POSIX exit 259. Both the normal build and the build without graphics/audio/float passed.
- `verify-process-capacity.py` verified 64 simultaneous launches, EMFILE on the 65th, and reuse after killing, waiting for, and freeing all children.
- `verify-process-interrupt.py` confirmed that SIGINT during PROC-WAIT returned -28 and left the child running without implicit termination.
- `verify-process-tcl.py` checked the internal Tcl slot with all 64 public slots full, 3 restarts, script deletion, and descendant termination at exit. A controlled fixture exercised the protocol and OS ownership. The test did not display an actual wish/Tk window.
- The initial hardware run exposed macOS `waitid(WNOWAIT)` returning `si_status=259` and a rollback path where SIGKILL to a process group gave EPERM. We normalized ordinary POSIX exit values to 0..255 and added a fallback to the owned child PID when a group signal returns EPERM. Both cases passed on rerun.
- The Tcl/native verification scripts previously assumed Linux. We restricted `/proc` and `prctl` use to Linux and changed the Mac checks to use `kill(pid, 0)` for liveness and `/dev/fd` for resource counts.

Structured results are in `.work/1101/mac/` and `.work/1101/mac-excluded-process-words.json`. The existing Linux display budget test skipped the native socket case because the required directory was absent.

Saved images contain neither the process table nor native payloads. Core tests including ordinary image and relocation tests passed. Saving a running PROC and restoring the same OS resources remains unsupported. As designed, recreate the process with PROC-NEW/START after restarting.

Additional reproduction scripts are tests/scripts/verify-process-{words,native,capacity,tcl,interrupt}.py. Use zig cc to build tests/process_wish_fixture.c for the controlled capacity and Tcl tests. Record the test results and source fingerprints in .work/643/final-validation.json. This task excludes commit and push.
