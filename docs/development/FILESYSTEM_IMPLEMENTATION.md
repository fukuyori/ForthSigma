# 646 Filesystem extensions — implementation and verification

English · [日本語](FILESYSTEM_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-20. Baseline main `8f4a968`, Zig 0.17.1, Windows PowerShell / WSL Linux.
Work preserved the changes from 640. Both sets of changes were uncommitted at the time of writing. See the [adopted design](../design/FILESYSTEM_DESIGN.md),
[review assessment](../reviews/646-review-response.md), and [Mac acceptance](../validation/FILESYSTEM_MAC_ACCEPTANCE.md).

## Scope

EXTENSION now includes COMPACT-FILENAME, FILE>REALPATH, FILE-METADATA, and SYNC-FILE.
The adopted design and the English and Japanese HELP and manuals define their stack effects and failure behavior.

- COMPACT factors the existing lexical normalization into a shared compactInto. It works in private heap storage as long as the input before
  updating the original region. The public word has no new 1024-byte limit. FPATH retains its existing internal Buffer limit.
  We compared the existing algorithm with observed output without porting Gforth's GPL code. Insufficient heap gives -257 and leaves the input unchanged.
- For a real path, the host allocates the complete result. The core checks cap, copies it, and frees it within the same call.
  The code handles aliased input and output, short buffers, and errors. Failure leaves output intact. The new callback and release operation must be supplied together.
- Metadata consists of regular file size (ud), signed Unix seconds, and nanoseconds. Windows FILETIME is split using a formula equivalent to floor division.
  C code handles the POSIX stat layout and the Mac st_mtimespec difference. Actual OS precision and atomicity with later operations are outside the guarantee.
- SYNC uses the existing FileSlot in main. It checks standard streams, invalid or closed IDs, pipes/processes, non-regular files, then read-only files, in that order.
  It rejects non-regular files before C/OS synchronization and keeps the fileid open even on failure. Mac uses fsync without F_FULLFSYNC.
- On Windows, reject device and NT prefixes, UNC pipe shares, and paths the OS treats as reserved names before opening.
  Supported extended paths include drive paths and UNC. Volume GUID syntax gives EINVAL. The 4095-byte input limit remains.
- Appending built-ins changes the image ABI signature. No new State fields or OS resources in saved images are needed.
  Recreate older images from source. The normal VM loop has no additional checks.

## Direction switching issue found during testing

On Windows, writing `ZZ` over the start of `changed`, reading 1 byte, and calling SYNC produced
`ZZ\0nged` instead of the expected `ZZanged`. Positioning only during SYNC failed to meet the C rules for switching from writing to reading.
prepareFileRead now flushes update stream output before input on 4 paths, LineSource, READ-FILE, KEY-FILE,
and filePollByte. A failed read on a write-only file does not set last_read.
Positioning during SYNC preserves pending input and slot EOF. The revised tests checked the byte read, position, and contents.

## Results

| Target | Result |
| --- | --- |
| Normal Windows | 23/23 steps passed. The latest run reused cached core and runtime passes. Host had 144 passes and 12 skips. |
| Linux musl/WSL | Core had 1085 passes and 10 skips, host had 149 passes and 14 skips, and runtime had 15 passes. |
| Windows without extension | 23/23 steps passed. Core had 1067 passes and 28 skips, host had 144 passes and 12 skips. |
| Windows without files/graphics/audio | 13/13 steps passed. Core had 718 passes and 377 skips, host had 134 passes and 18 skips. COMPACT worked without a host. |
| Public word integration | Each of normal Windows, fast Windows, and Linux ran 9 groups covering 1,010 COMPACT examples, 8,003 bytes, cap=0, short buffers, aliasing, metadata, synchronization direction changes and rejection, and links. |
| Repeated native resource use | Over 1,000 iterations on Windows, handles stayed at 126→126. Over 1,000 iterations on Linux, file descriptors stayed at 5→5. The loops exercised real paths, metadata, and failure paths. |
| Rejection before open | A counter available only in the test shared library showed EINVAL before open for all 10 calls (5 names × 2 APIs). A regular file increased the counter by 1 in the positive control. |
| mtime | Windows matched 1700000000 s + 123456700 ns and the negative time -1 s + 900000000 ns. The actual stat result in the WSL workspace gave ns=0 and still gave 0 after setting a negative time. This does not establish a passing Linux hardware test for negative time. |
| SYNC input | Unit and public word tests covered a pending byte after CR lookahead, logical position, and rereading after EOF. A write followed by any of the 4 input paths and SYNC introduced no NUL. |
| Core contract and images | Missing callbacks, negative lengths, and insufficient stack failed before the call and preserved arguments. Tests passed for release on short buffers, aliasing, and OS failures, maximum u64 size, signed seconds, and image restoration of compiled words. |
| Existing process regression | 4 public PROC cases passed on Windows and 5 on Linux. High-volume transfers on 3 streams still worked. |
| Mac cross-compilation | All 14/14 core/host/runtime compilation steps passed for aarch64-macos with graphics/audio/float disabled. Mac acceptance passed in 1116 below. |
| Documentation | Checked 1801 words, 1587 HELP entries, 28 documentation examples, 397 standalone examples, and 35 standard keys against the live dictionary. check-docs reported 0 findings. |

Pass counts exclude skips. A Windows junction was created in a directory under our control, resolved, and removed.
Linux symlinks, dangling links, and devices were checked. The initial tests did not cover a real network UNC share, a physical serial device,
Volume GUID paths, or durability under power loss or media failure. On 2027-01-01, `FILE>REALPATH` and `FILE-METADATA` both rejected Volume GUID paths with -534. A share on the local machine passed. The user chose to omit testing a share on a separate machine on 2027-01-01 (tque 4686) and excluded power loss on 2026-12-08. Explicit device rejection tests never open the devices.

## Evidence and reproduction

The following files are stored locally in `.work/646/`. They do not transfer automatically to other environments.

- windows-final-tests.log, excluded-final-tests.log, minimal-final-tests.log
- linux-{core,host,runtime}.log, macos-compile.log
- {windows,linux,fast}-public.json, {windows,linux}-native.json
- windows-device-name-probe.json, {windows,linux}-process.json
- reference-check.log, docs.log, and frozen copies, requests, and JSON results for each review

```powershell
zig build test --summary all
zig build
python tests/scripts/verify-filesystem.py --sigma zig-out/bin/sigma.exe
zig cc -shared -DSIGMA_FS_TESTING src/host_filesystem_native.c -o .work/646/filesystem-native.dll
python tests/scripts/verify-filesystem-native.py --library .work/646/filesystem-native.dll
python scripts/word-reference.py --check --sigma zig-out/bin/sigma.exe
python scripts/check-docs.py
```

## Acceptance on a Mac (1116)

2026-11-20, macOS 27.2.1 (26B131) / Apple M5 arm64 / Zig 0.17.1, target commit `789420e` with no uncommitted changes.
All steps of the [hardware procedure](../validation/FILESYSTEM_MAC_ACCEPTANCE.md) passed on the Mac.

| Check | Result |
| --- | --- |
| `zig build test` (normal) | 23/23 steps, 1248 passes, 26 skips, 0 failures |
| `zig build test -Dextension=false` | 23/23 steps, 1208 passes, 51 skips, 0 failures |
| `zig build test -Dfiles=false -Dgraphics=false -Daudio=false` | 13/13 steps, 855 passes, 399 skips, 0 failures |
| Public words (`verify-filesystem.py`) | 9 groups passed, including 1,010 Gforth COMPACT examples, COMPACT over 1024 bytes, real path cap=0, short buffers, aliasing, missing directories, symlinks, dangling links, devices, SYNC direction switching, position, read-only and closed files, and pipe rejection. |
| mtime | Observed exactly 1700000000 s + 123456700 ns as set. For a requested -0.1 s, stat reported -1 s + 900000000 ns with no rounding on APFS. |
| Native resources (`verify-filesystem-native.py`) | File descriptors stayed at 4→4 over 1,000 iterations. |
| Manual comparison | A symlink through `/tmp` resolved to a real path under `/private/tmp/...`. FILE-METADATA size and seconds matched stat. A directory and `/dev/null` returned EINVAL (-534). |
| Documentation | `word-reference.py --check` passed for all 1802 words, 1588 HELP entries, and 398 individual executable examples. check-docs had 0 findings. |

As designed, Mac synchronization uses fsync without F_FULLFSYNC. Logs, JSON, and source fingerprints are in `.work/646/` under
`mac-public.json`, `mac-native.json`, `mac-manual.txt`, `test-*.txt`, and `mac-source-fingerprints.json`.

## Status and remaining work

Specification (1112), host (1113), core and documentation (1114), Windows/Linux (1115), and Mac acceptance (1116) are all complete.
No distribution packages were built.
