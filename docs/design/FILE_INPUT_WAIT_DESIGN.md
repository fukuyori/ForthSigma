# Waiting for file input with a deadline (1078)

English · [日本語](FILE_INPUT_WAIT_DESIGN.ja.md) · [Index](README.md)

2026-11-19. This prerequisite for 639 extends EKEY-WAIT from 638, previously limited to stdin, to the selected file. Keep the existing public words and Builtin numbers. Later work under 639 covers WAIT-FILES/READ-AVAILABLE, partial writes, and the general Windows reader worker.

## Contract

- Apply EKEY-WAIT ( ms -- event flag ior ) to non-stdin files selected with INFILE-EXECUTE. A value of 0 polls, a negative value waits indefinitely, and a positive value sets a monotonic deadline for the entire call. Return complete UTF-8 characters. Treat ESC as character 27 and byte 3 as character 3. Skip mouse, paste, and terminal escape decoding.
- A timeout returns 0 false 0, EOF returns K-EOF true 0, and a file error returns 0 false ior. Preserve incomplete UTF-8 across timeouts, clock failures, and interruptions. Use the existing standard_event rules to decode malformed input or a sequence cut short by EOF.
- Add an optional event_wait(context,fid,ms) callback to FileOps. If an older embedding host lacks it, report -21 without consuming input. Check for space for the three result cells on the stack before consuming input. Keep the existing stdin path unchanged.
- The host owns a Decoder for each of the existing 64 file slots. Keep these out of State and dictionary images. Preserve them across scope entry, scope exit, and THROW. A single VM owns them. Concurrent reads on the same FILE are outside the scope of this design.

## Byte APIs and lifetime

- KEY-FILE, READ-FILE, READ-LINE, the selected file's KEY/XKEY/EKEY, and INCLUDE/SLURP all read the same pending host bytes first. EKEY? still queries byte readiness without consuming pending bytes.
- When bytes are pending, FILE-EOF? returns false and KEY?-FILE returns true. A zero-length READ-FILE only validates its arguments and leaves pending bytes unchanged.
- FILE-POSITION subtracts the number of unconsumed Decoder bytes from the C stream's logical position. Preserve the Decoder across internal seeks by FILE-SIZE. Clear pending bytes and EOF only when REPOSITION-FILE succeeds. Preserve both on failure.
- When WRITE-FILE targets an update stream with pending bytes, seek to the logical position and clear those bytes only after successful positioning. If the seek fails, return an ior and keep the bytes pending. RESIZE and FLUSH preserve pending bytes.
- Initialize the slot on successful OPEN, CREATE, or OPEN-PIPE. Discard its state at CLOSE, CLOSE-PIPE, or cleanup of all files. A reused ID must never inherit bytes from its previous use.

## Host waits

- Use the existing C stream. On POSIX, temporarily set O_NONBLOCK, call getc, and restore the flags. Honor libc read-ahead data. Treat EAGAIN and EINTR as transient. Distinguish EOF from an error reported in ior.
- On Windows, support disk files and existing unbuffered pipes. Check pipe readability and disconnection with PeekNamedPipe. For unsupported handles such as consoles, return an ior without entering an indefinite getc.
- Use Clock/Deadline for waits and sleep for up to 1 ms at a time while input is unavailable. Polling skips sleep. OS scheduling and disk processing times have no strict upper bound. This design creates no background threads or new OS resources.

## Verification and review

Test a timeout during a split UTF-8 sequence followed by scope exit and KEY-FILE/READ-FILE, reentry with the same fid, use of another fid, EOF/ior, position, size, seek failures, close and ID reuse, zero-length reads, byte 3 and ESC, older FileOps, and a full stack. Test delayed writes and EOF in the middle of a sequence with real pipes on Windows and Linux. Record results separately for full builds, builds with features excluded, and Mac compilation. Have Claude Code review both design and implementation. Test execution on a Mac separately when a suitable environment is available.

## Design review decisions

Adopt Claude Code findings B1–B5. Return pushed-back bytes and readiness probe read-ahead to the front of the same Decoder. Avoid ungetc outside stdin. Give pending bytes priority over EOF. Use beginInput/endInput to catch Ctrl+C throughout the operation. Peek at the read result, complete cleanup successfully, then consume the result. Preserve the bytes even if cleanup fails. Centralize slot initialization in one function.

The callback takes ms as i64, matching Cell. Use the existing i128 Deadline arithmetic. Adding an i64 millisecond interval to the current time needs no saturation. Arithmetic overflow uses the existing error. Check for a net stack increase of 2 cells. An absent feature causes THROW -21 without returning an ior.

Keep the shared Decoder instead of the proposed dedicated 8-byte version. Reuse both decoding and pending-byte operations, with storage confined to the host's fixed 64 slots. Record the size in the verification results. State and saved images stay the same size. If a general unread operation finds a full buffer, return the Decoder's existing HostFailed error without losing bytes.

After RESIZE, preserve pending bytes in the same way as libc read-ahead. Temporary O_NONBLOCK on POSIX may affect other users of the same open file description. Concurrent use of the same stream is unsupported. Track the existing positioning issue when switching from reading to writing on an update stream with no pending bytes as a separate task.

## Corrections after implementation review

Ordinary EKEY keeps the existing fileKey path. Use the new wait path only for EKEY-WAIT to preserve EKEY behavior on Windows character devices. READ-FILE copies pending bytes first without consuming them, then reads the remainder with the existing fread. Consume the prefix only on success or EOF and keep it pending on read error. Preserve the existing contract of reading up to the requested length, waiting as necessary. Use test-only fault injection to verify the commit boundary after interruption cleanup and byte ordering after flag restoration fails. Distinguish these tests from actual OS failures.

The short-read behavior flagged in the final review was withdrawn because it conflicts with the Forth 2012 contract for [READ-FILE](https://forth-standard.org/standard/file/READ-FILE). Apply transactional handling only to the pending prefix.

The update-stream boundary in 1091 was implemented later. Synchronize the position after a read even without pending bytes and handle an EOF probe that clears CRT EOF. Native pipes switch direction without seeking. POSIX now consistently uses raw fds as well. [ASYNC_IO_IMPLEMENTATION.md](../development/ASYNC_IO_IMPLEMENTATION.md) records verification and review.
