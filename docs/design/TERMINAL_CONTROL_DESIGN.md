# 637 Terminal control design and implementation

English · [日本語](TERMINAL_CONTROL_DESIGN.ja.md) · [Index](README.md)

2026-11-19. Task 637 was split into design (1070), implementation (1071), Windows/Linux acceptance (1072), and testing on a Mac (1073). Tasks 1070–1073 and 637 are complete. The [implementation record](../development/CORE_EXTENSION_IMPLEMENTATION.md) gives the environment, results, and limits of the tests for 1073.

## Public words and placement

Register the new words in EXTENSION. FORM and the GRAPHICS words MOUSE-ON and MOUSE-OFF remain in their existing word sets. The new words do not require the audio or graphics word sets, debug, or files.

| Word | Stack | Behavior |
|---|---|---|
| TERM-MODE! | `( mask -- ior )` | Replace the entire request. Return 0 on success, -24 for an invalid mask, -21 for an unsupported host or terminal, and -265 if a host operation fails. |
| TERM-MODE@ | `( -- mask )` | Return the accepted request. Exclude unsupported bits and bits whose state is uncertain pending restoration. Raw mode and temporary suspension leave the value unchanged. Throw -21 if the host has no getter. |
| COLS / ROWS | `( -- u )` each | Return the column or row count using the same rules as FORM for the output destination, capture, and defaults. |
| TERM-ALT-SCREEN | `( -- mask )` | 1, alternate screen |
| TERM-PASTE | `( -- mask )` | 2, request bracketed paste in raw mode |
| TERM-HIDE-CURSOR | `( -- mask )` | 4, hide the cursor |
| TERM-MOUSE | `( -- mask )` | 8, mouse reporting in raw mode |

Reject a negative mask or a mask above 15 with -24 before calling the host. The MOUSE bit updates the same request as MOUSE-ON and MOUSE-OFF. A successful TERM-MODE! with bit 8 clear also cancels a request from MOUSE-ON. On success, update `gfx_input.mouse_on` in the VM as well.

COLS and ROWS share FORM's size calculation. Normally they report the actual terminal size. The default is 24 rows by 80 columns when the size is unavailable or output goes to a file. During capture, ROWS is 1 and COLS is the largest positive cell value. We checked the stack effects against [Gforth's original kernel/termsize.fs](https://github.com/forthy42/gforth/blob/master/kernel/termsize.fs) and verified that ROWS returns the row count from FORM and COLS returns its column count. This comparison did not include running an external Gforth executable. Sigma reuses its existing FORM code without copying the GPL implementation.

## Accepted requests, applied settings, and pending restoration

`host_terminal.Manager` holds `wanted` (the accepted request), `applied` (the values successfully sent or set), `dirty` (bits whose status is uncertain), `raw`, and the nesting depth of temporary suspensions. Operate on the manager from the host thread and avoid copying it by value while it is shared.

The alternate screen and cursor settings can take effect before raw input begins. The manager retains paste and mouse requests but enables reporting only in raw mode. The getter returns the accepted request, so transitions into and out of raw mode by KEY, INKEY, DSR, and similar operations do not change its value. The API does not check whether the terminal acknowledged a request or actually supports the feature.

Commit a request only after the change succeeds. If a write fails partway through, try to restore the previous request and keep the bits whose status is uncertain. During restoration, send explicit disable commands for dirty bits as well, and report failures. Disabling a setting is idempotent. If one cleanup operation fails, try the remaining ones.

When standard output itself is a terminal, TERM-MODE! sends control sequences directly from the host. This keeps control sequences out of VM capture and OUTFILE. Flush normal output to preserve ordering and invalidate the cursor position cache.

## Support requirements and Windows behavior

The normal setter requires both stdin and stdout to be terminals. On POSIX, return -21 if TERM is unset, empty, or `dumb`. Windows requires a console and successful activation of VT processing. The host does not probe whether the terminal ignores control sequences. For cleanup, setting the mask to 0 and querying a state with no settings applied are available even without a terminal.

Windows continues to use ReadConsoleInputW and leaves VT input disabled. PASTE is the sole request that Windows ignores while reporting success. The getter leaves bit 2 clear, in accordance with the user's earlier decision. Set mouse reporting in the raw console input mode and check the result. Preserve the existing behavior of MOUSE-ON when only the input console is a terminal and output is redirected.

On POSIX, TERM-PASTE only sends the mode 2004 request to the terminal. Task 638 covers paste events separately. At this stage, callers cannot assume EKEY or INKEY will interpret paste boundaries as events. Keep reporting markers out of cooked input.

## I/O and exit behavior

| Path | Behavior |
|---|---|
| Raw input such as EKEY and INKEY | Apply paste and mouse settings as requested. Preserve existing pending bytes and Windows input records. |
| KEY/KEY?/ACCEPT | Keep the alternate screen and cursor settings. Disable paste and mouse reports on entering cooked mode. While a display request is active, use the existing signal broker's interrupt-only scope for input. |
| KEY-FILE and similar words on stdin | Keep the existing raw byte path. The word name alone does not justify suspending settings for cooked input. |
| REPL | Read input and display the prompt on the normal screen. Restore the request only while executing a line. |
| SYSTEM/editor | Suspend display settings for the entire external operation and restore the accepted request afterward. Support nested suspensions. |
| THROW caught by CATCH | Keep the settings. |
| Uncaught error | Restore signal handling, clear display settings, leave raw mode, and then print diagnostics on the normal screen. Reset the request to 0. |
| BYE, EOF, or normal exit | Clear display settings even if raw input was never used. Restore the terminal before printing profiling results or other exit output. |

The scope that catches SIGINT during KEY and ACCEPT uses the process ownership gate in `host_wait` and the existing stable `NativeScope`. Nested input operations share one ticket, which the outermost scope releases. Check for interrupts before retrying after EINTR. Within this scope, POSIX cooked reads use a 20 ms poll to recheck interrupts. This prevents a signal arriving just before a read from leaving the process waiting indefinitely. Pass errors from legacy nullable input callbacks to the core through `Writer.input_error_fn` so that the core can distinguish them from EOF.

Windows cooked input keeps a dedicated CONIN$ handle open between reads of a normal long line. During an input scope, Ctrl+C calls CancelSynchronousIo only for the registered reader thread. After an interruption, unregister the reader first and then close the dedicated handle. This prevents a regression in which a read left pending in conhost consumed the next line. Leave the standard input handle open. If ReadConsoleW returns zero characters or fails, allow for the handler running before or after the read by waiting up to 100 iterations of Sleep(1) (about 1.5 seconds with the default Windows timer). Treat an unexplained zero-character result as HostFailed. Within an input scope, only Ctrl+Z establishes persistent EOF. Pending interrupts and host failures leave `stdin_eof` unchanged. If the handler runs later than this limit, the process exits with code 0xC000013A, leaving the alternate screen active and the cursor hidden. We reproduced this on 2026-12-31 by delaying the handler. Protect the handle and generation number with a lock to prevent a stale handler from cancelling the next read. If closing the handle fails, retain ownership and do not read from that handle again until retrying the close.

This feature does not catch SIGINT, Ctrl+Break, SIGTERM, or SIGHUP outside the existing input and wait scopes, for example in the normal VM loop or during MS. Default termination does not guarantee display restoration. The restoration checks on the KEY/ACCEPT and NS UserInterrupt paths do not establish support for all signals.

Call `host_input.before_mode_change` first to avoid conflicts with terminal restoration pending in NS. If native raw mode restoration fails, retain ownership and retry. Do not reapply old raw mouse settings to a console already restored to cooked mode.

Dictionary images exclude display requests and OS resources. A new process starts with a request of 0. Restoring or adding a dictionary within the same process does not by itself send new display settings. These new words change the Builtin ABI signature, so rebuild older images. Full cleanup cannot be guaranteed if the OS forcibly terminates the process or if the underlying OS API cannot restore the state.

## Verification and remaining work

- Use a replaceable Backend to check display settings before raw mode, reporting limited to raw mode, nesting, rollback after partial failure, retention of dirty bits when recovery fails, and idempotent cleanup.
- Use core tests to check mask validation, absence of a host, stack limits, shared MOUSE state, agreement with FORM, and propagation of input errors.
- `verify-terminal-modes.py` uses a POSIX PTY to check KEY, ACCEPT, SYSTEM, caught and uncaught exceptions, SIGINT in raw and cooked modes, profiling, and restoration on exit.
- `verify-terminal-modes-windows.py` uses a separate hidden console to check Windows paste exclusion, raw mouse input, and restoration of input mode and cursor state, among other things. Acceptance with physical keys is a separate test.
- `verify-terminal-modes-conpty.py` sends Ctrl+C through the input pipe of a separate ConPTY and checks interruption of cooked input and the next KEY. Physical keyboard input requires a separate test.
- Check the normal build, a build without extension, builds without audio/graphics/debug/files, existing Windows console and Linux NS/PTY regressions, Cortex-M0+, and compilation for Mac. Record the results in the [implementation record](../development/CORE_EXTENSION_IMPLEMENTATION.md).
- For 1073, run the full and feature-exclusion tests and the POSIX PTY tests on a Mac using the same code. Record OS and Zig versions and results. Completion of the earlier task 1065 does not establish that 637 ran on a Mac.

The implementation is in `host_terminal.zig`, `host_input.zig`, `host_wait.zig`, `main.zig`, and the core Writer, extension, and input code. Keep OS services out of the core. Include the new Writer host interfaces in the recursive audit in 1053 before any future worker uses them. Do not pass these interfaces directly to workers.

## Resuming testing on a Mac for 1073

Transfer the same code to a Mac. Record `zig version`, `sw_vers`, the target commit, and working tree changes. Run `zig build test --summary all`, `zig build --prefix .work/637-native --summary all`, `python3 tests/scripts/verify-terminal-modes.py --sigma .work/637-native/bin/sigma`, `python3 tests/scripts/verify-p05b-ns.py --sigma .work/637-native/bin/sigma --sigma-only`, and `python3 tests/scripts/verify-extension-matrix.py`. For the full build, also run `python3 scripts/word-reference.py --check --sigma .work/637-native/bin/sigma` and `python3 scripts/check-docs.py`. Append the log locations and counts of successful and skipped tests to the implementation record. Close 1073 and 637 according to the scope that passed. Signing and packaging are unnecessary.

## Review materials

- [Original design review](../reviews/637-design-claude-review.md)
- [Original implementation review](../reviews/637-implementation-claude-review.md)
- [Review of the Windows input resumption investigation](../reviews/637-windows-investigation-claude-review.md)
- [Original final review](../reviews/637-final-claude-review.md)
- [Original follow-up review of additional fixes](../reviews/637-followup-claude-review.md)
- [Assessment of findings and decisions](../reviews/637-review-response.md)
