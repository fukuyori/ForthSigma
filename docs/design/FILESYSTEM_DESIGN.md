# 646 Detailed design for filesystem extensions

English · [日本語](FILESYSTEM_DESIGN.ja.md) · [Index](README.md)

2026-11-20. Include OS synchronization at Lemon's request. See the [initial scope](../archive/FILESYSTEM_SCOPE.md).
Following the [design review](../reviews/646-design-claude-review.md), adopt the refinements in the [assessment and decisions](../reviews/646-review-response.md). Keep Mac hardware tests 1111 for 640 and 1116 for this work as separate tasks.

## Public API

All four words belong to EXTENSION. COMPACT-FILENAME needs no host support. The other three words require files to be enabled and the corresponding optional FileOps callbacks to be present. If either requirement is unmet, throw -21 and preserve the arguments.

| Word | Stack effect | Description |
| --- | --- | --- |
| COMPACT-FILENAME | ( c-addr u -- c-addr u2 ) | Apply Gforth's string-only path cleanup in place. |
| FILE>REALPATH | ( name u buffer capacity -- needed ior ) | Follow links and copy the resolved path of an existing object into the buffer. |
| FILE-METADATA | ( name u -- ud-size mtime-sec mtime-nsec ior ) | Obtain the size and last modification time of a regular file in one query. |
| SYNC-FILE | ( fileid -- ior ) | Request synchronization of both C and OS buffers for a writable regular file. |

COMPACT recognizes only `/` as a separator. Match the observed behavior of Gforth 1.0.2 for empty strings, trailing `.` or `..` components, and paths that go above the root. If removing a trailing separator exposes a final `.` or `..`, leave that component in place. Treat drive and UNC syntax as text without applying Windows path semantics. Both `\` and NUL are ordinary bytes. This string operation does not check whether the path exists.
Share the existing normalize algorithm. Avoid porting Gforth's GPL code.

REALPATH permits overlapping input and output. Copy the input into host-private memory before passing it to the OS.
The result is a sequence of bytes without a terminating NUL. If capacity is too small, return the required byte count in needed and ior=errnoIor(ERANGE), leaving the buffer intact. A caller can use cap=0 to query the length. Other OS failures return needed=0 and leave the buffer intact.
Use realpath on Linux and macOS and CreateFileW with GetFinalPathNameByHandleW on Windows.
On Windows, convert to UTF-8 while preserving the API's `\\?\` prefix and backslashes.
Dangling links and missing final components cause failure. Directories are allowed. An empty name or a name containing NUL causes EINVAL.
The existing host input limit of 4095 bytes still applies to names. Use the OS result length for output without adding another fixed limit.
Resolving the path requires the OS. Merely making a path absolute, expanding ~, searching FPATH, and removing .. lexically are outside the scope of this word.

METADATA follows links and returns EINVAL for anything other than a regular file. Return ud-size as a nonnegative byte count in two cells, as in standard FILE-SIZE. The signed mtime-sec counts seconds from 1970-01-01T00:00:00Z, and mtime-nsec ranges from 0..999999999. Use floor division for negative times (-0.1 seconds becomes -1 second and 900000000 ns).
Convert Windows FILETIME ticks of 100 ns into this representation. On POSIX, use the seconds and nanoseconds from stat.
The filesystem determines the actual resolution regardless of the number of digits returned. On failure, return 0 for all numeric results along with the ior.
The word provides no guarantee of detecting every change, no protection against TOCTOU races with later operations, and no file identifier.

SYNC checks the existing FileSlot. Invalid IDs give EBADF, stdin/out/err, pipes, devices, and directories give EINVAL, and read-only files give EACCES. Reject nonregular files before fflush to avoid waiting for pipe delivery.
Preserve pending input bytes, EOF, and position. If the last operation was a read, synchronize the C stream with seek64(file,0,SEEK_CUR) and preserve FileSlot's input.length and EOF. For writes, require fflush to succeed before calling POSIX fsync or Windows FlushFileBuffers. Keep the fileid and its ownership even on failure.
OS synchronization runs synchronously without a guaranteed deadline or cancellation. Syncing a file alone does not guarantee durability of a rename or parent directory, or protection against power loss. Leave FLUSH-FILE and RENAME-FILE unchanged.

Windows integration tests reproduced inserted NUL bytes during synchronization after a write followed by a read. Tracking the last direction alone is therefore insufficient. Before reading an update stream, require fflush to succeed in prepareFileRead. Handle this direction change on all four paths, including LineSource, READ-FILE, KEY-FILE, and event probes. Test this together with the seek in SYNC.

SYNC checks for rejection in this order — standard IDs (EINVAL), invalid or closed IDs (EBADF), pipe/proc (EINVAL), the OS regular-file test (EINVAL or another error), then read-only access (EACCES). Existing workers do not handle regular files. Revisit SYNC if that changes. On Mac, use fsync and leave F_FULLFSYNC out.

For Windows path opens, use access=0, share=READ|WRITE|DELETE, OPEN_EXISTING, and BACKUP_SEMANTICS. Reject explicit device namespaces and UNC pipe shares before opening. A resolved UTF-8 path may exceed 4095 bytes. Keep the existing OPEN-FILE input limit. Recognize UNC and extended prefixes in the absolute-path check only on Windows.

Before opening, reject reserved Windows device names by checking whether GetFullPathNameW converts them to device syntax. Check raw NT prefixes explicitly. Support only drive and UNC forms of extended paths. Volume GUID forms give EINVAL. Within this scope, preserve each OS's ordinary filename semantics.

Convert FILETIME with sec=t/10000000-11644473600 and nsec=(t%10000000)*100. This is equivalent to floor division of the difference from the epoch. Return FILETIME=0 as a date in 1601 without promising to distinguish it from an unrecorded timestamp. Handle the difference between Linux st_mtim and Mac st_mtimespec in C.

## Core, host, and failures

Check all input and output ranges and stack capacity before calling the host. An out-of-bounds range or negative length gives -9. Insufficient stack space raises the existing exception and preserves arguments. Return OS errors through errnoIor.
COMPACT computes the result in private heap space the size of the input and commits the result in one step with a registry notification. Add no fixed limit of 1024. Share the linear compactInto routine with normalize and regression-test FPATH.
The REALPATH callback returns host-allocated owned bytes and an ior. The required matching release callback frees the bytes within the same call. The core compares cap before copying, then calls registry.written only for the number of bytes successfully written. Add no callback that writes directly into Forth memory.
Append new Builtin entries. Keep OS resources out of State and saved images. The existing mechanism updates the image ABI signature.

core/words_filesystem.zig handles stack and memory checks and callback dispatch. host_filesystem.zig converts names to C strings and translates results. host_filesystem_native.c handles the C stat layout and Windows/POSIX APIs.
Add optional callbacks to the existing FileOps for path resolution, release of the result, metadata, and sync. Check SYNC ownership and access in main using the existing FileSlot.
Leave the callbacks absent on unsupported operating systems. Always release host-private allocations and handles within each call.

## Verification

Run differential comparisons with Gforth 1.0.2 on at least 18 cases. Check changes to the input buffer, preservation of its address, resulting lengths for trailing components, and long paths.
For REALPATH, cover Japanese names, relative paths, .., symlinks, dangling links, Windows junctions and UNC syntax, empty names, NUL, insufficient buffers, cap=0, aliasing, and unchanged buffers on failure.
For METADATA, cover empty files, files after writes, known modification times, negative time conversion, large sizes, symlinks, and nonregular files.
For SYNC, check flush order, regular file contents, position and pending input, rejection of read-only files, closed IDs and pipes, and retained ownership after failure.
Use fake callbacks to test stack and memory on exceptions. Test absent callbacks, builds without files or extension, and image save and restore.
Run on Windows and Linux, test representative feature exclusions, and cross-compile for Mac. Reserve tests on Mac hardware for a separate task.
Update English and Japanese HELP, manuals, complete word references, license information, and handoff notes.

## Official references

- [GetFinalPathNameByHandleW](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-getfinalpathnamebyhandlew)
- [GetFileInformationByHandle](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-getfileinformationbyhandle)
- [FlushFileBuffers](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-flushfilebuffers)
- [realpath](https://man7.org/linux/man-pages/man3/realpath.3.html), [stat](https://man7.org/linux/man-pages/man2/stat.2.html), [fsync](https://man7.org/linux/man-pages/man2/fsync.2.html)
