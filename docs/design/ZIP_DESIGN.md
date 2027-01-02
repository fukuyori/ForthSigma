# 1704 Design of the words for reading and writing ZIP archives

English · [日本語](ZIP_DESIGN.ja.md) · [Index](README.md)

2026-12-07. The user decided that Sigma should provide words for both reading and creating ZIP archives.
The first use is the Arduboy emulator's support for `.arduboy` files (1696). The work is tracked in tque 1705–1709.

## Division of responsibilities

- Add just three words to the Zig core, all operating on buffers in memory. They are `CRC32`, `INFLATE`, and `DEFLATE`.
  Compression and decompression use Zig's standard `std.compress.flate`, which the PNG reader already uses. This adds no external dependencies.
- Implement the ZIP container format in the built-in Forth library `src/extension/zip.fs`.
  Use standard words such as `OPEN-FILE` for files and `ALLOCATE` for memory. Keep State and the host interface unchanged.
- All the words belong to the EXTENSION word set. With `-Dfiles=false`, Sigma skips `zip.fs`, leaving only the three core words.
- Append the new entries to Builtin. This changes the ABI signature, so users must rebuild images previously saved with `SAVE`.

The design rules out `std.zip` because it assumes a host `File.Reader`, which is incompatible with Sigma's FileOps.

## The three core words

| Word | Stack effect | Description |
| --- | --- | --- |
| `CRC32` | ( crc1 c-addr u -- crc2 ) | Compute CRC-32 (IEEE, as in ZIP and PNG). Start with 0. Pass the previous result to continue. |
| `INFLATE` | ( src u1 dst u2 -- u3 ior ) | Decompress a raw deflate stream. u3 is the number of bytes written. |
| `DEFLATE` | ( src u1 dst u2 -- u3 ior ) | Compress to a raw deflate stream. u3 is the number of bytes written. |

- An out-of-bounds memory range or a negative length causes `THROW` with -9 and leaves the arguments intact. The words allocate workspace on the Forth heap and throw -257 if it is too small.
- If `src` and `dst` overlap, return u3=0 and ior=EINVAL (-534) without writing anything.
- If the output buffer is too small, return u3=0 and ior=ERANGE (-546). The caller does not receive the required size.
- If the input to `INFLATE` is corrupt, truncated, or has trailing bytes after the end of the stream, return u3=0 and ior=`ZIP-E-DATA`.
- On ERANGE or `ZIP-E-DATA`, the contents of the u2 bytes at `dst` are unspecified. Writes always stay within that range.
- `DEFLATE` uses the default compression level of 6. The standard library's Compress requires at least 9 bytes of output space and may write past its current position. To avoid passing `dst` directly, use a small internal output buffer and check the accumulated byte count against u2 while copying. Even u2=0 returns ERANGE.
- `INFLATE` also uses an internal buffer, a 64 KiB window as in the PNG reader. After receiving u2 bytes, try to read one more byte. If that succeeds, return ERANGE.
- Throw -9 if any caller buffer overlaps the workspace allocated from the free heap, including the headers on either side. Report only the actual number of bytes written to the typed address registry.

## ZIP words

`zip` is a handle to one ZIP archive open for reading or writing. `i` is a zero-based entry index in central directory order.

| Word | Stack effect | Description |
| --- | --- | --- |
| `ZIP-OPEN` | ( c-addr u -- zip ior ) | Open for reading, then read and validate the central directory. |
| `ZIP-COUNT` | ( zip -- n ) | Return the entry count. |
| `ZIP-NAME` | ( i zip -- c-addr u ) | Return the name as the exact bytes stored in the file. The borrowed buffer remains valid until `ZIP-CLOSE`. |
| `ZIP-SIZE` | ( i zip -- u ) | Return the uncompressed size in bytes. |
| `ZIP-FIND` | ( c-addr u zip -- i true \| false ) | Find the first entry whose name matches exactly. |
| `ZIP-READ` | ( addr u1 i zip -- u2 ior ) | Extract the entry to addr and verify its length and CRC-32. |
| `ZIP-CREATE` | ( c-addr u -- zip ior ) | Open for creation. As with `CREATE-FILE`, an existing file of the same name is truncated. |
| `ZIP-ADD` | ( addr u1 c-addr u2 zip -- ior ) | Add the data at addr u1 under the name c-addr u2. |
| `ZIP-CLOSE` | ( zip -- ior ) | Close the file and release memory. For writers, first finish the archive by writing the central directory. |

An entry whose name ends in `/` is a directory. `ZIP-ADD` can create one with zero bytes of data. Nonempty data causes `ZIP-E-NAME`.
The library provides no word for extraction to disk. Document in the manual that programs creating files from entry names must reject `..` and absolute paths themselves.

### Errors

| Constant | Value | Meaning |
| --- | --- | --- |
| `ZIP-E-FORMAT` | -320 | Invalid ZIP archive, corrupt central directory, or corrupt header |
| `ZIP-E-UNSUPPORTED` | -321 | ZIP64, split archive, encryption, or a compression method other than 0 or 8 |
| `ZIP-E-DATA` | -322 | Corrupt compressed data, length mismatch, or CRC-32 mismatch |
| `ZIP-E-LIMIT` | -323 | Output would exceed the limits of ZIP without ZIP64 |
| `ZIP-E-NAME` | -324 | Invalid name passed to `ZIP-ADD` |

File operations and `ALLOCATE` return their own ior on failure. If `ZIP-OPEN` or `ZIP-CREATE` fails, it closes any file it opened and releases any memory it allocated before returning zip=0.
A handle opened in the wrong mode, a closed handle, or an out-of-range `i` causes `THROW` with -24. Detection of closed handles is limited to what the header marker can identify.

### Reading rules

- Search the last 65557 bytes for the end of central directory record (EOCD). Accept a candidate only if its declared comment ends exactly at the end of the file.
- Validate the EOCD disk numbers, entry counts, and central directory offset and size. The entire central directory must precede the EOCD, and its entry count and size must match exactly.
  The values 65535 and 0xFFFFFFFF are ZIP64 markers and cause `ZIP-E-UNSUPPORTED`. Archives with prepended data, such as self-extracting archives, are unsupported.
- Read the whole central directory into a single buffer and build a table of entry offsets. Read compressed data only on `ZIP-READ`.
- Defer rejection of encryption and unsupported methods until `ZIP-READ` processes the affected entry. This lets `ZIP-OPEN` succeed and keeps other entries readable.
- `ZIP-READ` reads the local header signature, filename length, and extra field length to locate the data. Before each read, use subtraction to check that the fixed 30-byte header, filename, extra field, and all compressed data fit before the central directory. Return `ZIP-E-FORMAT` if any part falls outside that range.
  For method 0, also check that the compressed and uncompressed sizes match before copying. A mismatch causes `ZIP-E-DATA`.
  Take the sizes and CRC from the central directory so entries with a data descriptor are readable.
- If u1 is smaller than `ZIP-SIZE`, return u2=0 and ior=ERANGE without writing to addr. Limit decompression output to `ZIP-SIZE` bytes so even a false size in the archive cannot cause a buffer overrun.
- On failure, u2=0. On `ZIP-E-DATA`, the contents at addr are unspecified. Other entries remain readable after a failure.

### Creation rules

- Compute CRC-32 for each entry. Write it using method 8 if `DEFLATE` reduces its size, or method 0 otherwise. The sizes are known in advance, so no data descriptor is needed.
- Get the creation date and time from `TIME&DATE`. Clamp years outside 1980–2107 to the nearer endpoint.
- Names must be 1–65535 bytes long. An empty name, a NUL byte, a backslash (`\`), a leading `/`, or a path component consisting solely of `..` causes `ZIP-E-NAME`. If a name contains non-ASCII bytes, set the UTF-8 flag (bit 11). Reject invalid UTF-8 with `ZIP-E-NAME`.
  The writer does not check for duplicate names. `ZIP-FIND` returns the first match.
- Allow up to 65534 entries. Limit offsets, sizes, and the central directory size to 0xFFFFFFFE. If a limit would be exceeded, return `ZIP-E-LIMIT` before writing.
- A name or limit error leaves the file untouched and the writer usable. After a write failure, save its ior and return it from every subsequent `ZIP-ADD` and `ZIP-CLOSE`. In that case, `ZIP-CLOSE` skips the central directory, closes the file, and releases memory.
- Leave a partially written file in place on failure. Programs that need to replace a file safely should first create the archive under a different name and then use `RENAME-FILE`.

- Allocate all space for the new central directory entry and compression before writing to the file. If allocation fails, release temporary storage and return the allocation ior without writing anything. The writer remains usable.

### Memory and cleanup

- The `ZIP-*` words catch internal exceptions such as -257, release temporary storage, and return the exception code as ior. Check for invalid arguments (-9, -24) and throw before allocating memory.
- The execution limit (-280) and task cancellation (-282) bypass `CATCH`, so the Forth library cannot perform cleanup at that point. The next operation or `ZIP-CLOSE` releases temporary storage used by `ZIP-READ` or `ZIP-ADD`. An interruption during `ZIP-OPEN` or `ZIP-CREATE` leaves the file open and memory allocated. Document this in HELP.
- `zip` is the address of a structure allocated with `ALLOCATE` that holds a file ID. Like a file ID, **an open ZIP handle cannot be used after restoring an image saved with `SAVE`**.
  Incorporate the structure's own address into its marker and clear the marker on close. After restoration, a stale handle stored as an ordinary number fails the marker check and causes -24. Saving the structure in an image through typed address registration is unsupported.

## Memory requirements

Reading requires space for the central directory and the compressed data of the entry being extracted. Writing requires space for the central directory, compression output up to the original input size, and compression workspace (about 0.3 MiB).
If the compressed output cannot fit in a buffer the size of the input, use method 0 because compression would save no space. The default heap size is 32 MiB (`-m`). The library provides no streaming interface.

## Tests

- Core words — Check known CRC values and incremental computation. Test empty inputs, 1 byte, sizes just below and above 64 KiB, round trips with repetitive and random data, interoperability with Python's zlib, input truncated one byte at a time, input modified one bit at a time, output buffers of the exact size and 1 byte short, overlapping buffers, negative lengths, and heap exhaustion.
- Reading — Use archives created by Python's zipfile and `zip`, covering methods 0 and 8, empty archives, comments, Japanese names, and data descriptors. Test truncation, changes to individual fields, ZIP64, encryption, and unsupported methods.
- Writing — Check the results with Python's `zipfile.testzip` and `unzip -t`, then read them with Sigma's `ZIP-OPEN`. Test write and close failures, names, and limits.
- Test builds with features disabled (extension, files), image saving and restoration, and consistency between HELP and the complete word reference.
- Linux and Windows (2026-12-08, `f627987`, tque 1728) — `verify-zip.py` passed on both. On Windows, `zig build test` reported 0 failures in all three configurations, with 1768 passed and 99 skipped by default, 1536 passed and 329 skipped with `-Dfiles=false`, and 1716 passed and 151 skipped with `-Dextension=false`. The disk-full test using `/dev/full` does not run on Windows (tque 1736 requests a decision on how to handle this). Mac testing is tracked in tque 1731.
