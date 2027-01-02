# 638 Detailed design of the event queue

English · [日本語](EVENT_QUEUE_DESIGN.ja.md) · [Index](README.md)

2026-11-19. Adopted design. Work proceeded from specification (1074) to implementation (1075), Windows/Linux (1076), and testing on a Mac (1077). The design and implementation reviews have been incorporated. Tasks 1074–1077 and 638 are complete. The [implementation record](../development/CORE_EXTENSION_IMPLEMENTATION.md) gives the test environment, results, and limits of the Mac tests for 1077.

## Placement and public API

The core owns no OS resources. It keeps the incremental decoder for standard input, temporary pending input, and the most recently retrieved mouse data in `State`. A new replaceable host interface distinguishes a byte, a standard event cell, an event with mouse data, a timeout, EOF, and an `ior`. Timing uses the `Clock` and `Deadline` from task 900. The existing `event_key_fn` and `monotonic_ms_fn` remain available for compatibility with older embedding hosts.

Register the following in EXTENSION. They do not require audio, graphics, debug, or files. EKEY and EKEY? stay in their existing word sets.

- `EKEY-WAIT ( ms -- event flag ior )` always returns three cells. A received event gives `event true 0`, a timeout gives `0 false 0`, EOF gives `K-EOF true 0`, and a read error on the input source gives `0 false ior`. The word uses THROW for Ctrl+C (-28), an unavailable feature (-21), or a clock or host infrastructure failure (-265). A negative value waits indefinitely. Zero polls. A positive value sets one monotonic deadline for the entire call. Check for space for all three result cells before consuming input.
- `EKEY-MOUSE ( -- column row buttons wheel )` returns the data for the last K-MOUSE event retrieved by EKEY or EKEY-WAIT. All fields are initially zero. Lookahead, other events, and GRAPHICS operations leave them unchanged. Coordinates start at zero. The button bits are 1 for left, 2 for right, and 4 for middle. The wheel value is +1 for up, -1 for down, or 0.
- `K-MOUSE` = 0x80000022, `K-PASTE-BEGIN` = 0x80000023, and `K-PASTE-END` = 0x80000024. Add these constants to EXTENSION and retain the existing 35 constants. EKEY>FKEY returns true for these non-character events. Event name display also handles them.

When the new host interface is available, EKEY reads through the shared decoder without a timeout, returns K-EOF at EOF, and uses THROW for input errors as before. Older embedding hosts without this interface keep the previous EKEY path. EKEY-WAIT throws -21 on those hosts. The normal Sigma host always supplies the new interface. On this path, EKEY? looks ahead for complete events only and returns false at EOF. Raw bytes read ahead remain available to KEY for compatibility.

## Deadlines and pending input

The decoder holds at most 32 bytes in its incremental buffer and one native event that arrived after an incomplete byte sequence. It reads only enough host input to complete one event. A 0 ms poll processes at most 64 input items per call, so a stream of ignored notifications cannot keep it running indefinitely. On Windows, `native.next` processes at most 32 records per call, and the outer loop makes at most 32 calls. Stop reading when the buffer fills. For unknown or overlong sequences, return the initial ESC and keep the rest for the next call. Leaving unread input in the terminal or pipe provides backpressure without an external asynchronous queue. Tasks 1041/1042 cover recovery from lost events in the window queue.

Allow 50 ms from the first ESC to resolve an ambiguous escape sequence. If the call deadline comes first, report a timeout and retain the partial sequence intact. The next call does not extend the original 50 ms interval. Keep incomplete UTF-8 across timeouts, interrupts, and input errors. Invalid UTF-8 follows the existing U+FFFD rules. At EOF, finish decoding any pending UTF-8 before returning EOF. If a complete native event arrives partway through an ESC or UTF-8 sequence, return that event first and preserve the raw bytes and the ESC timestamp. Resume the sequence on the next call. This keeps a resize from splitting an arrow key or a similar sequence.

Use `runtime_base.Deadline` for time arithmetic. The host waits at most the interval given by `remaining`. Return an already complete pending event, or one completed by a host call started within the remaining time, before reporting a timeout. Check the deadline before the next host call. OS waits and scheduling can still cause elapsed time to exceed the requested interval. Propagate clock failures instead of converting them to a timeout or a timestamp of zero.

## Mouse input and paste

Convert POSIX SGR `ESC[<b;x;yM/m` reports and Windows console mouse records to the same standard event format. Keep the values and queue of MOUSE-EVENT in GRAPHICS unchanged. The `buttons` field gives the set of buttons down after the event. The SGR decoder tracks this set itself. Combine the existing Shift, Alt, and Ctrl modifier masks with K-MOUSE using OR. Return motion reports from mode 1003. Consume horizontal wheel reports and extended buttons (8–11) without exposing them as standard events. This protocol exclusion also applies to EKEY?. KEY cannot retrieve those reports afterward. The decoder does not interpret X10 format.

Map the bracketed paste markers 200~ and 201~ to begin and end events. During a paste, pass ESC sequences other than the end marker through as characters. Even a value of 3 does not cause an interrupt. Preserve CR, LF, and TAB and decode UTF-8 into characters. A timeout preserves paste mode. EOF terminates the paste and returns K-EOF without synthesizing END. As decided in 637, Windows sends no paste request. Clear paste mode when TERM-MODE! disables paste, when a notification signals reentry into raw input, at EOF, or when switching to another input API. A 201~ marker outside a paste still produces an END event.

## Interaction with existing input and restoration

KEY and XKEY can consume the raw bytes read ahead by the standard decoder first. Native non-character events such as mouse events remain with the standard decoder. For example, if EKEY? looks ahead at an arrow key and ACCEPT then reads a line, the arrow event remains available to the next EKEY. When switching to GRAPHICS, pass pending raw bytes to its existing decoder first. Each word set has its own queue of complete events. There is no guarantee of a total order across events read ahead by different word sets. Switching to KEY, XKEY, KEY-IOR, ACCEPT, REFILL on standard input, or GRAPHICS clears paste mode. The selected API then follows its existing input rules. For terminal line input, push bytes back in reverse order with `unread_fn`. GRAPHICS receives the raw bytes directly before further input. On embedding hosts without `unread_fn`, KEY takes the bytes directly, and ACCEPT reads the rest through `key_fn` and appends it to the pending prefix. If the host also lacks `key_fn`, retain the input and report -21.

At the time of 638, EKEY-WAIT supported only stdin. Task 1078 extended it to selected files on the normal host (see the [file input wait design](FILE_INPUT_WAIT_DESIGN.md)). On an embedding host without the file wait interface, throw -21 without touching non-stdin input or any pending data. Selecting the ID of stdin uses the existing path. EKEY and EKEY? on a selected file keep their previous behavior. They decode UTF-8 only, treat ESC as a character, and throw the original file `ior`. A native EKEY read failure still gives -265.

Task 1078 under 639 covers timed waits on selected files. It handles pending input per file ID together with READ-FILE, KEY-FILE, file position, close, and ID reuse, without relying on multiple bytes of `ungetc` pushback. Keeping pending data only for the lifetime of the scope in 638 would lose input on exit, so that approach was rejected.

Keep a single standard input decoder in `State`. Its storage stays in place while INFILE-EXECUTE selects a file. KEY, EKEY, and ACCEPT on that file leave the decoder alone. A nested selection of stdin reuses it. Switching from stdin to a file and back preserves lookahead and input order. Initialize both the old and new transient input state in `State.init` and on image restoration. SAVE excludes terminal events, clocks, and host pointers. Update the worker `State` audit and image restoration path accordingly.

## Verification

Use a replaceable clock and input source to check the deadline across the whole call, split UTF-8 and ESC sequences, events retained after the deadline, EOF, timeout, input errors, interrupts, lookahead and mouse data, ESC and Ctrl+C during paste, overlong sequences, input switching, and stack limits. Check mouse reports and deadlines in a separate Windows console, split writes and paste on a Linux PTY, existing NS and 637 input regressions, full builds and builds with features disabled, the English and Japanese references for all words, Cortex-M0+, and compilation for Mac. Task 1077 covers testing on a Mac.

## Implementation structure and compatibility

The new path connects `standard_event.zig` (the pure Decoder, Packet, Source, and Result types), `modern`, `sourceRead`, and `beforeBytes` in `event_input.zig`, and the host functions `terminalStandardEvent` and `nextStandardPacket`. Result distinguishes an event, timeout, EOF, an input error, and an internal notification that raw input has restarted. The new interfaces are `Writer.standard_event_fn`, `standard_clock`, `standard_interrupts`, and `unread_byte_fn`. Workers must not borrow the Clock context directly either.

The existing `pending_key`, `pending_event_bytes`, and `pending_standard_event` fields remain in place for compatibility with older embedding hosts and existing tests. The input side of the new decoder consumes these fields first. It makes no attempt to infer EOF or timeout from a null result on the old interface.

- [Original design review](../reviews/638-design-claude-review.md)
- [Review assessment and decisions](../reviews/638-review-response.md)

- [Original implementation review](../reviews/638-implementation-claude-review.md)
- [Reassessment of the schedule for file support](../reviews/638-file-scope-claude-review.md)

KEY? queries pending bytes directly and leaves paste mode and the ESC timestamp unchanged. After a CR, the line input fallback checks for LF only if pending data or `key_ready_fn` indicates that a read can proceed. Explicitly disabling mouse reports or restarting raw input resets the tracked set of pressed buttons but preserves the last mouse data retrieved.

## Host pushback and EOF contract

`unread_byte_fn` is atomic. An error means the host did not accept the byte. The old void interface guarantees acceptance. The native host provides checked pushback for up to 65 bytes (one lookahead byte plus an array of 64). If a transfer fails partway through, the core keeps the prefix and the host keeps the suffix in the original order. An embedding host with the new interface needs checked pushback to pass legacy pending data to file APIs that explicitly select STDIN. Without it, retain the input and report -21.

EOF is a persistent end-of-stream condition. The host delivers bytes pushed back first and reports EOF again once those bytes run out. Each successful byte transfer clears the core's cached EOF so that EOF cannot precede the rest of the bytes returned to the host. If no bytes are transferred, the core retains an EOF seen during lookahead until it is consumed. Ctrl+D and Ctrl+Z on a raw terminal are characters. This API does not use a one-time canonical EOF notification as the host contract.

KEY-FILE, READ-FILE, READ-LINE, SLURP, and INCLUDE with explicit STDIN also return the decoder's raw bytes and legacy pending input to the host first. KEY?-FILE and FILE-EOF? query pending input. Legacy pending input also uses a transient stdin-only cache shared across nested calls. This preserves raw byte order across changes of word set or input API.

Keep the internal decoder and host support used by the existing EKEY in the shared code. The extension feature controls the new public words and constants. Adding built-ins changes the ABI signature. Rebuild older dictionary images and SAVESYS executables with this build.

## Procedure for testing on a Mac (1077)

The [implementation record](../development/CORE_EXTENSION_IMPLEMENTATION.md) contains the Mac acceptance results for 1077. To repeat the tests, use the same code and record the OS and Zig versions, commit, and working tree changes. Run `zig build test --summary all`, `zig build --prefix .work/638-native --summary all`, `python3 tests/scripts/verify-event-queue.py .work/638-native/bin/sigma`, `verify-terminal-modes.py --sigma .work/638-native/bin/sigma` from 637, and `verify-p05b-ns.py --sigma .work/638-native/bin/sigma --sigma-only` from NS. Also run `verify-extension-matrix.py`, `scripts/word-reference.py --check --sigma .work/638-native/bin/sigma`, and `scripts/check-docs.py`. Cross-compilation alone does not complete the Mac tests.

- [Final review](../reviews/638-final-claude-review.md)
- [Follow-up review of the final findings](../reviews/638-followup-claude-review.md)
- [Pushback review](../reviews/638-pushback-claude-review.md)
- [Review of the frozen snapshot](../reviews/638-frozen-claude-review.md)
- [Assessment of the EOF fix](../reviews/638-eof-claude-review.md)
