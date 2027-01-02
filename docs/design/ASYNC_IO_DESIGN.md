# Detailed design for nonblocking I/O (639 / 1093)

English · [日本語](ASYNC_IO_DESIGN.ja.md) · [Index](README.md)

2026-11-19. Extend the per-slot storage for pending UTF-8 bytes from 1078 to all byte input. The new words belong to the EXTENSION word set. The core defines the optional FileOps contract and checks boundaries. The host owns OS resources and the state of incoming and outgoing data. Neither State nor saved images store native resources.

## Public API

- WAIT-FILES ( addr n ms -- index ior ) takes an array of file IDs, one per cell. It returns the first read-ready index, starting at 0. Available data, observed EOF, and read errors all count as ready. For an error, return the affected index and ior. A timeout returns -1 0. Check all IDs first so an earlier ready ID cannot mask an invalid one later in the array. Duplicate IDs are allowed. Return the first index. An ms of 0 polls, a negative value waits indefinitely, and a positive value sets a single deadline on a monotonic clock. The range of n is 1..64. Throw -24 outside that range and -9 for an invalid addr. Include stdin. A direction mismatch, such as a write-only ID, returns an ior for that ID. A missing callback causes -21 before consuming anything.
- READ-AVAILABLE ( c-addr u fid -- u2 eof? ior ) reads up to u bytes already available to the host and returns immediately if none are ready. Return u2 even if a partial read comes with an ior. Return true only after observing EOF and false while bytes remain pending. For u=0, check the ID and range without performing an OS read or advancing EOF detection. Ordinary READ-FILE keeps its contract of waiting for the requested length.
- WRITE-AVAILABLE ( c-addr u fid -- u2 ior ) permits a partial write. Distinguish a count of 0 when the file is not ready from an error reported in ior. Retain no reference to the caller's input memory after returning.
- WAIT-WRITABLE ( addr n ms -- index ior ) waits for write readiness or errors in the same way as WAIT-FILES does for reads. Use the existing SIGPIPE guard.

The design review settled the names and return values. Append the new Builtin entries to preserve existing tags. The work also covers English and Japanese HELP and word references, builds with features disabled, and ABI checks for saved images.

## Input state and ownership

The file slot owns the shared state. Consume Decoder.bytes from 1078 first, then the host receive queue, then OS input. Ordinary KEY, READ, READ-LINE, EKEY, and the new API all consume the same byte stream. Checking readiness consumes nothing. Retain EOF and ior and report them after all preceding data. Define the state transitions at open, close, close-pipe, full cleanup, successful seeks, and switches to writing. For nonseekable files, FILE-POSITION and similar operations return ESPIPE.

Integrate stdin with the existing buffers and EOF state for terminals and pipes, including raw bytes read ahead by the standard Decoder. Preserve noncharacter notifications such as native mouse and key events. Workers must never access Forth State.

## OS backends

- POSIX — Check libc read-ahead data and the slot queue first, then wait for read or write readiness with poll. Restore any changed fd flags. If restoration fails, return an ior and preserve the bytes. Never read from the raw fd and FILE concurrently.
- Windows — Use a pipe reader worker as planned. Avoid repeated short-interval PeekNamedPipe polling during normal waits. The worker updates only host-owned queues and events. Manage worker lifetime and cleanup across timeouts, Ctrl+C, failures, close, and ID reuse. Prevent concurrent reads through FILE.
- Synchronous writes to Windows anonymous pipes can block. The review will choose how to support partial writes. One option explicitly counts bytes accepted into a backend-owned send queue. The other creates pipes for overlapped I/O. Either approach must release the caller's memory before returning.

## Implementation order

The existing update-stream boundary issue in 1091 can be fixed first. Next define shared contracts for read readiness and reading available data, implement POSIX and Windows input, then add write readiness and partial writes. At each stage, have Claude Code review the changes and test data preservation, EOF, interruption, close, and ID reuse with real pipes. Keep testing on Mac hardware as a separate acceptance item. Keep 639 open while any work remains.

## Details settled during review

- WRITE-AVAILABLE counts bytes accepted into the send queue. Complete the copy before returning and retain any subsequent errors. FLUSH and close wait for delivery. For registered files and stderr, ordinary WRITE-FILE drains earlier queued data before writing directly, preserving existing EPIPE behavior. Once stdout switches to a worker, ordinary output enters the same send queue in order.
- The Windows reader transition goes in one direction (direct → reader → closed). Allocate the 64 KiB receive queue on the first wait. After the transition, existing FILE reads also use the queue, avoiding concurrent reads on the OS handle. Notify the shared host_wake after updating state. Observe, scan, then wait up to 20 ms to handle notification races and Ctrl+C.
- A probe of synchronous duplex named pipes on Windows showed that a pending ReadFile on another thread also blocks WriteFile on the same handle (.work/639/windows-duplex-result.json). The four new words therefore return EINVAL in ior for this type of pipe and leave it in direct mode. EKEY-WAIT and the existing FILE words retain the duplex support from 1078. Explicitly limiting the new words preserves existing functionality. Ordinary one-way OPEN-PIPE uses workers as planned.
- KEY-FILE on the reader path can return RuntimeError and reports interruptions as -28. READ-FILE and READ-LINE retain the existing FileOps signatures and return EINTR in ior on interruption. The four new wait and I/O words report interruptions as -28. Keep pending prefix bytes through any error or interruption that has yet to be reported.
- Pause and join the stdin reader before starting a child process. Keep its queue and resume on the next wait. After close, reuse a slot only once the worker has joined. Allow CancelSynchronousIo retries only during shutdown. Avoid short-interval PeekNamedPipe polling in normal operation.

### Final detection rules and error codes

On Windows, obtain GrantedAccess for the pipe with NtQueryObject(ObjectBasicInformation). Exclude synchronous pipes with both FILE_READ_DATA and FILE_WRITE_DATA from the new words. This includes stdin. If CompareObjectHandles shows that stdin and stdout or stderr refer to the same kernel object, keep reads in direct mode. Resolve both APIs dynamically. If either required check is unavailable, return an ior because safe operation cannot be established. Microsoft's specifications cover [NtQueryObject](https://learn.microsoft.com/en-us/windows/win32/api/winternl/nf-winternl-ntqueryobject) and [CompareObjectHandles](https://learn.microsoft.com/en-us/windows/win32/api/handleapi/nf-handleapi-compareobjecthandles). This avoids introducing a new static minimum OS requirement.

Before waiting, WAIT-FILES and WAIT-WRITABLE check that every ID is open, supports the requested direction, and meets the duplex and sharing restrictions. Return the index of any unsuitable ID and EINVAL. An earlier ready ID cannot hide a later failure. Ordinary READ-FILE, READ-LINE, and explicit close return the existing interruption ior errnoIor(4)=-516, a common value across operating systems. For the new WAIT-FILES, WAIT-WRITABLE, READ-AVAILABLE, and WRITE-AVAILABLE words, RuntimeError.UserInterrupt results in THROW -28. EKEY-WAIT consumes Decoder bytes followed by the worker queue for one-way pipes that have switched to workers. Duplex pipes still in direct mode retain the existing path from 1078.

## Shutdown and sharing contract after implementation review

- Explicit FLUSH-FILE waits for delivery. If delivery is interrupted during CLOSE-FILE or CLOSE-PIPE on Windows, return EINTR=-516 and preserve the ID and undelivered queue. The caller can retry FLUSH or CLOSE. Apply the same rule if the interruption is observed first even though delivery has finished. A delivery error is reported in ior and still permits close.
- Process shutdown via closeAllFiles is an exception. Normally drain registered files, stdout, and stderr. If an interruption or delivery error prevents completion, cancel and join the remaining workers, discard undelivered data, and exit without reporting successful delivery. Retain resources that could not be released and try to stop the other standard stream workers as well. Keep the shared Wake alive until every worker has stopped.
- The wait for child termination in _pclose/pclose remains unchanged and separate from interruption of a queue wait. Requests to stop arbitrary child processes and forced termination belong to 643/1048.
- Before SYSTEM, OPEN-PIPE, or Tcl starts a process, drain stdout and stderr and pause and join the stdin reader. The parent keeps the queued stdin bytes. The child does not inherit them. Drain stdout before existing stderr diagnostics as well. WRITE-AVAILABLE calls to independent stdout and stderr streams have no guaranteed global order. Callers that need ordering must use FLUSH.
- When Windows stdin and stdout or stderr refer to the same kernel object, the new words also reject a switch initiated by the writer. The exclusion of synchronous duplex pipes applies only to the new words. The existing FILE and EKEY-WAIT paths remain available.
- With CRT _IONBF alone, a Windows pipe once hid a byte during the switch to a worker after getc had read 1 byte. Use ReadFile for pipes before the switch and the queue afterward. Keep CRT reads out of this path. For POSIX pipes, use the raw fd for both reads and writes from the outset to avoid C direction changes on a nonseekable update stream. Ordinary files keep FILE read-ahead.
- On POSIX, use O_NONBLOCK and poll to handle lack of readiness. Even for STDIN, READ-AVAILABLE must avoid a blocking read after poll. Restore fd flags after each operation. If another process shares the open file description, it also sees temporary changes, so the caller must coordinate concurrent I/O.
- On Windows, a successful 0-byte pipe ReadFile does not establish EOF. [Microsoft's specification](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-readfile#pipes) says this can also happen when the peer issues a zero-length WriteFile. Use conditions such as a broken pipe to detect EOF.
- READ-FILE and READ-LINE preserve the count when the host returns partial data together with an ior. If a failure occurs after copying only an unconsumed Decoder prefix, retain the prefix so the next read can retrieve any unreported bytes.
- The send queue retains asynchronous delivery errors on Windows. POSIX reports each write result directly and has no undelivered queue. An empty FLUSH or CLOSE may therefore succeed after a write failure.

- The first WAIT-FILES with ms=0 uses the existing one-shot probe. This prevents a timeout when data has already reached the OS but a newly started worker has yet to notify the caller. A positive or indefinite wait switches to the reader. Subsequent zero-time polls use the same queue. Continuous waits still avoid periodic PeekNamedPipe polling.

[ASYNC_IO_IMPLEMENTATION.md](../development/ASYNC_IO_IMPLEMENTATION.md) records implementation, tests, and reviews.
