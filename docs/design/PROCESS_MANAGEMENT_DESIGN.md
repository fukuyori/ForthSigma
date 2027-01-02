# Detailed design for child process management (643 / 1097)

English · [日本語](PROCESS_MANAGEMENT_DESIGN.ja.md) · [Index](README.md)

2026-11-19. Build on the Windows/Linux implementations 1091, 1094, and 1095 from 639. Development can proceed without waiting for Mac hardware tests 1092 and 1096. Both remain prerequisites for final acceptance. Track Mac hardware testing for 643 separately under 1101. The Windows/Linux OS backends, public PROC words, and migration of Tcl to the shared backend are implemented. Track overall Windows/Linux acceptance under 1100 and deferred Mac hardware testing under 1101.

## Existing implementation and division of responsibilities

Before migration, host_process.zig owned one global Tcl process. The current adapter uses an internal slot in the shared registry. The old Windows/POSIX startup code has been removed. Keep the four Tcl Writer callbacks as a compatibility adapter. GUI and wish discovery, temporary script files, and the display budget remain the adapter's responsibility, outside the general PROC interface.

PROC-* belongs to EXTENSION. The core handles the optional ProcessOps interface, logical memory and stack checks, and appending Builtin entries. The host registry owns configuration strings, OS processes, jobs, PIDs, and exit results. The current host_process_table.zig holds logical state and the native_owned guard. Each backend record holds the actual OS resources. FileSlot owns pipes and receive/send workers and shares these with the FILE, WAIT, and AVAILABLE words from 639. Keep native resources out of VM State and saved images. PROC remains available with graphics=false. With files=false or extension=false, report -21.

## Public API (contract settled after review)

| Word | Stack effect | Contract |
| --- | --- | --- |
| PROC-NEW | ( -- proc ior ) | Create an empty configuration. Limit 64 entries. On failure return 0 and ior. |
| PROC-ARG | ( addr len proc -- ior ) | Copy an argument. The first is the executable, argv[0]. Later arguments may be empty strings. |
| PROC-CWD | ( addr len proc -- ior ) | Copy the working directory. Length 0 inherits the parent's cwd. |
| PROC-ENV | ( addr len proc -- ior ) | Add or replace NAME=VALUE. NAME alone removes it from the inherited environment. NAME= sets an empty value. |
| PROC-IO | ( mode which proc -- ior ) | Select stdin/stdout/stderr with 0/1/2. Modes are 0 for pipe, 1 for inherit, 2 for null, and 3 to merge stderr into stdout. Default to three independent pipes. |
| PROC-START | ( proc -- ior ) | Launch the argument vector directly without implicitly invoking a shell. |
| PROC-STDIN | ( proc -- fid ior ) | FILE ID the parent writes to. |
| PROC-STDOUT | ( proc -- fid ior ) | FILE ID the parent reads from. |
| PROC-STDERR | ( proc -- fid ior ) | FILE ID the parent reads from. Return 0 0 for a nonpipe or merged stream. |
| PROC-STATUS | ( proc -- state code ior ) | States are 0 configuring, 1 running, 2 normal exit, and 3 signal termination. Keep the exit result available after reading. |
| PROC-WAIT | ( proc ms -- state code ior ) | Poll for ms=0, wait indefinitely for a negative value, or set a monotonic deadline for a positive value. Timeout returns state=1. Ctrl+C causes -28 and leaves the child running. |
| PROC-TERM | ( proc -- ior ) | Request termination without waiting. Send SIGTERM on POSIX. Force termination of the Windows Job with exit code 143. |
| PROC-KILL | ( proc -- ior ) | Force termination without waiting. Send SIGKILL on POSIX. Terminate the Windows Job with exit code 137. |
| PROC-FREE | ( proc -- ior ) | Release a configuration or an exited process. Return EBUSY if running. Discard unread and undelivered data, close remaining streams, and collect the direct child. |

Allow configuration changes only before startup. Limit argv to 128 arguments, the environment edit log to 128 entries, and all configuration strings together to 64 KiB including terminating NULs. Apply environment edits in order. Return EINVAL for embedded NUL, invalid UTF-8, empty argv[0], and invalid environment names. Keep the previous configuration on failure. Environment names must be nonempty and exclude =. Windows matches names case-insensitively.

Search the PATH in the final environment passed to the child. Resolve relative paths and relative PATH entries in the parent against the child's effective cwd to obtain absolute paths. If PATH is unset, skip the search and return ENOENT. Skip empty PATH entries. On Windows, remove surrounding quotes from PATH entries. For names without extensions, try .exe first, then the exact name. The native Windows probe checks whether the file has a supported executable format as well as whether it exists. Windows returns EINVAL for drive-relative names such as C:tool, ordinary path components ending in a dot or space, alternate data streams (ADS), and extended namespaces. Check the resolved path too, so an alternative spelling cannot bypass rejection of batch files. Windows quoting follows CRT argv rules for whitespace, quotes, backslashes immediately preceding quotes, and trailing backslashes. Require callers to launch cmd.exe explicitly for .bat and .cmd files.

## Ownership, state, and failures

- A proc is an opaque ID increasing monotonically from 0x2000000000000000. Even when reusing a slot, never reuse its old ID. Fail on capacity or ID exhaustion without wrapping. Keep process IDs separate from FILE and directory IDs.
- Reserve the required FileSlots and OS resources before launching. Return exec/CreateProcess failures at startup. If file registration fails after the OS launches the child, terminate and collect the child before returning the error. Expose no partial IDs.
- Repeated STD* getter calls return the same ID. CLOSE-FILE closes just the pipe without waiting for the child to exit. Closing stdin can signal EOF to the child. The older OPEN-PIPE retains its contract of waiting for the child in CLOSE-PIPE.
- Validate stream references on the process side by the pair (proc owner ID, file ID). After the user closes a stream, a getter or FREE must never acquire or release an unrelated file that later reuses that FILE ID.
- Process exit and pipe EOF are independent. STATUS retains the exit result. The parent can read stdout and stderr until explicit close or FREE. Exit alone does not release the proc slot for reuse.
- Distinguish launch failure from exit code 127. Return configuration and OS failures in ior. Invalid core memory or stack operations still THROW. Missing optional host support causes -21 without consuming arguments.
- Windows passes three independent synchronous pipes to the implementation from 639. The default stdout/stderr pipes from Zig 0.17.1 std.process.spawn have asynchronous handles and cannot go directly to the ReadFile worker from 639. Restrict Windows handle inheritance to the child's three endpoints.
- On POSIX, avoid allocation and string processing after fork when workers are present. Compare a posix_spawnp chdir action with an async-signal-safe exec path prepared by the parent before selecting an approach. Prevent leaks of unwanted inherited fds. Notify the parent of launch failures so they remain distinguishable from exit code 127.
- Saved images restore neither OS resources nor configuration tables. Saving an ID as an ordinary Forth integer can preserve the numeric value, but carries no guarantee of resource restoration or validity in another execution. Always recreate processes with PROC-NEW/START after restarting.
- Ordinary THROW and QUIT leave children running. At Sigma shutdown, stop all managed processes, join workers, release FILE resources, and reap processes or call CloseHandle. Relieve pipe backpressure that could block exit before waiting. Keep ownership of resources whose cleanup fails and report the failure.

## Review decisions on ownership and termination

Keep TERM and KILL separate, with no implicit 1-second grace period. An application may choose TERM followed by WAIT for its own interval and KILL if needed. Return raw 32-bit Windows exit codes in state 2 without guessing an equivalent POSIX signal. Reserve state 3 for actual POSIX signals (1..127). Normal POSIX exit codes range from 0..255.

PROC-WAIT covers only the direct child. It returns immediately in state 0 during configuration. The exit result remains readable repeatedly. Positive wait times set monotonic deadlines. Windows waits on the process handle for at most 20 ms per interval. POSIX uses waitid(WNOHANG|WNOWAIT) and waits of up to 10 ms. Avoid installing a SIGCHLD handler or calling waitpid(-1). Ctrl+C reports -28 without stopping the child.

On POSIX, defer reaping the direct child until FREE. Observe only the result with [WNOWAIT](https://man7.org/linux/man-pages/man2/waitid.2.html), keeping the leader's PID/PGID reserved. Even after the leader exits, TERM/KILL can target the remaining process group until FREE. Compatibility with SIGCHLD=SIG_IGN/SA_NOCLDWAIT or external reaping of all children is not guaranteed. Check the signal disposition before launch and return an ior without launching in an unsupported configuration. If waitid indicates lost ownership through ECHILD or a similar condition, return an error without signaling the stale PGID. Embedding hosts and libraries must leave reaping of the PIDs in this table to Sigma. The repository survey found no independent use of ignored SIGCHLD, NOCLDWAIT, waitpid(-1), or wait() in the code examined. This finding does not cover all dynamic libraries.

FREE returns EBUSY while the process is running. For configurations and exited processes, cancel and join workers in stdin → stdout → stderr order, discard unread and undelivered data, and close the FILE streams. Ordinary CLOSE-FILE retains the delivery wait contract from 639. Applications that need to preserve output should read to EOF before calling FREE. FREE releases ownership of Job or process group descendants, reaps the direct child or calls CloseHandle, then removes the table entry. If a step fails, retain ownership for a retry.

At Sigma shutdown, send KILL to all groups and Jobs still registered, including those whose direct child has already exited. Discard stream contents, join workers and close streams, then collect the direct children within a shared 3-second wait limit before calling the existing closeAllFiles. Diagnose failures including those involving external resources. The mechanism cannot isolate descendants that detach themselves with setsid or similar calls. Descendants are outside its scope after FREE.

## OS startup paths

- Take the environment from host.environ_map, the same source as GETENV, as verified in main.zig. Apply the configuration edit log to a copy of the parent's environment and leave the original unchanged. Windows Unicode case matching in Zig 0.17.1 std.process.Environ.Map was also checked.
- On Windows, use synchronous CreatePipe and a STARTUPINFOEX inheritance allowlist of just the three endpoints. Create the child with CREATE_SUSPENDED, assign it to a Job, then resume it. If Job assignment fails, terminate and collect the child and report launch failure. Stop the Job explicitly on TERM, KILL, or shutdown. Leave KILL_ON_JOB_CLOSE off. Ordinary descendants remain in the Job. Permitted breakaway processes fall outside management. Follow [Microsoft's CRT quoting rules](https://learn.microsoft.com/en-us/cpp/c-language/parsing-c-command-line-arguments?view=msvc-170), treating argv[0] separately. Reuse the existing Io runtime.
- On Linux, prepare argv, envp, absolute paths, cwd, and pipes in the parent before fork. Restrict the child to signal setup, setpgid, chdir, dup2, close, execve, write for failure notification, and _exit. Move the original stdio fds to numbers at least 3 in the parent to avoid the dup2 same-fd/CLOEXEC problem. Set CLOEXEC on the exec error pipe too and keep it out of close_range. The chosen design calls close_range on two intervals on either side of the error fd. Where unsupported, use a close loop skipping that fd. The parent's errno handshake distinguishes exec failure from a successful launch followed by exit code 127.
- On macOS, use posix_spawn with CLOEXEC_DEFAULT/SETPGROUP/SETSIGDEF/SETSIGMASK and dup2/inherit/chdir actions. The distribution script's default minimum version is 11.0. The bundled SDK provides addchdir_np from 10.15 onward and deprecates it in 26.0. Preserve the minimum supported version by avoiding an exclusive dependency on the newer addchdir. Test waitid/WNOWAIT and native startup under 1101.
- Serialize launches on the VM thread. Apply the same startup constraints to all adapters, including Tcl. Reserve one internal slot for Tcl in the shared table in addition to the 64 public entries. Keep wish discovery, temporary script files, and the display budget in the adapter. First set up the inheritance allowlist, then move to the shared backend and remove the old launch path. Retire the old singleton.

## Review and infrastructure implementation status

Keep the [original Claude Code design review](../reviews/643-design-claude-review.md) separate from the [assessment and decisions](../reviews/643-review-response.md). Task 1098 is complete, including the configuration/result table, OS launch, FileSlot ownership, and 14 PROC words. Task 1099 was split into core work 1105, Tcl migration 1106, and documentation 1107. Implementation includes the Tcl replacement in 1106. Record Windows/Linux results under overall acceptance 1100. The [implementation record](../development/PROCESS_MANAGEMENT_IMPLEMENTATION.md) describes the scope of implementation and tests.

## Stages and verification

The sequence is specification 1097 → host/OS 1098 → core/Tcl 1099 → Windows/Linux 1100 → Mac hardware 1101. At each integration stage, run regression tests for existing Tcl discovery, temporary files, and display budget behavior. Test empty strings, whitespace, quotes, trailing backslashes, and Japanese text in argv, adding and removing environment variables and assigning empty values, cwd, a nonexistent program versus exit code 127, 64 simultaneous entries and overflow, stale IDs, and repeated reads of exit results. Send stdin while reading large volumes of stdout and stderr concurrently. Check timeout, interruption, close, reuse, and full cleanup. Distinguish execution on Windows/Linux from a Mac cross-build. Keep Mac hardware testing under 1101.

## Boundaries refined in the infrastructure review

- Call Entry.nativeAcquired before creating native resources and preserve native_owned even when rollback fails. Use started to switch to running only after launch and publication of FileSlots both succeed. After cleanup, call nativeReleased and then removePublic. Exit alone does not permit removal. Reject Tcl's internal ID in getPublic/removePublic. Table deinit also asserts that no resources remain outstanding.
- When combining POSIX path components into absolute paths, preserve .. across symlinks so the kernel retains its lookup order. Resolve ordinary Windows Win32 paths lexically according to Windows rules. Neither platform guarantees that realpath pins the file or prevents TOCTOU races.
- Interpret relative PROC-CWD values against the parent cwd at START. An omitted or empty value inherits that cwd. Before looking up the program, the native backend checks that the cwd exists, is a directory, and can be entered. A failure to change cwd at exec time, including one caused by a race, also counts as a launch failure.
- Preserve the original string supplied to PROC-ARG as argv[0] and pass the resolved absolute executable path separately. On Windows, always supply lpApplicationName. PROC-ARG returns EINVAL on Windows if argv[0] contains a quote. Callers that explicitly invoke interpreters such as cmd.exe must handle those interpreters' own argument rules.
- An OS can reject a launch even when the configuration fits in 64 KiB. At START on Windows, check the command line against 32767 UTF-16 units including NUL and return E2BIG on overflow. ARG/ENV count or string limits also give E2BIG. A full proc or FILE table gives EMFILE. Invalid text, UTF-8, or IO mode gives EINVAL. A stale or invalid proc ID gives EBADF. FREE while running or a configuration change with outstanding resources gives EBUSY. Allocation failure gives ENOMEM. OS launch errors return the equivalent of the original errno.
- STATUS returns code 0 while configuring or running. STD* getters return 0 EINVAL during configuration and 0 0 for a nonpipe after launch. With stderr merged, both child streams use the same stdout destination, whether pipe, inherit, or null. The parent receives only the stdout pipe ID. The stderr getter returns 0 0 to avoid double close.
- On Windows, convert the inherited environment to UTF-16 while preserving WTF-8 data. Sort the environment block in case-insensitive Unicode order. New configuration strings require strict UTF-8. Preserve inherited entries such as =C: and update the entry for the drive of an explicit cwd to reflect that cwd. Use the wait result on the process handle to determine whether the process is running. Exit code 259 alone is inconclusive.

When rollback after a failed START completes, keep the configuration and ID available for changes, another START, or FREE. When rollback remains incomplete, preserve native_owned. Configuration changes and another START return EBUSY. FREE retries the remaining cleanup. Check Windows namespaces even with mixed separators, and apply the ban on drive-relative paths to PATH entries as well.

The probe reports invalid executable format (ENOEXEC) and metadata I/O failure (EIO) separately from NotFound. String tests with an injected probe verified that Windows root-relative program paths inherit the drive or share of the child's cwd and preserve a UNC cwd. These tests covered string handling only. They did not access network destinations or launch an OS process.

An invalid executable format or a metadata I/O failure during PATH lookup stops the search immediately. If an .exe exists but has an invalid format, skip any fallback to the extensionless name at that location. Missing files and permission denial allow the search to continue.

## Cleanup errors clarified in implementation review

Retain ownership if a FileSlot worker cannot be joined. In contrast, fclose relinquishes ownership of FILE even on failure. Preserve that error while continuing to collect the native process. In this case, the proc ID may already be invalid even if FREE returns an error. On ECHILD, avoid signaling the stale PGID, release the known streams and metadata, and report lost ownership through ior.

Allow up to 3 seconds for rollback after a launch failure. At Sigma shutdown, all entries share one 3-second wait budget. Resources left during startup receive only the remaining time. Even if reading the clock fails, try to close or free known resources without increasing the wait. These limits do not forcibly interrupt OS operations or worker joins.

If ProcessOps itself is absent, the core preserves the arguments and throws HostUnavailable (-21). Failure to flush output before START, interruption during WAIT, and failure of a host wait scope also THROW through existing RuntimeError values. Return child launch failures and ID or state errors in ior.

## Connecting the Tcl adapter

Keep wish discovery, temporary scripts, the raw protocol, and the display budget in host_process.zig. The one reserved internal slot uses the shared native backend. The native record owns private FILE streams and keeps them out of public FileSlots. Before close, stop_internal detaches raw references. After removal, released_internal deletes the script. The adapter handles the EOF grace period for an ordinary TCL-STOP. At Sigma shutdown, shared shutdown first sends KILL to all groups and Jobs.

Report termination or cleanup failure during TCL-STOP as -265. If resources remain under ownership, retry cleanup at the next Tcl startup or Sigma shutdown. Never abandon them to start a new process. Repeated TCL-STOP calls after the core reaches running=false do not retry host cleanup. Automatic wish discovery on Windows retains the existing SearchPath/Git fallback. Explicit names follow the common PATH rules. Inherit stderr on POSIX and direct it to null on Windows.

WRITE-AVAILABLE confirms acceptance of data. Actual delivery may still be pending. If the peer sends large volumes of stdout/stderr before reading input, closing the input with CLOSE-FILE can block while waiting for delivery. Drain output concurrently before closing the input side. The public three-stream tests use this order.
