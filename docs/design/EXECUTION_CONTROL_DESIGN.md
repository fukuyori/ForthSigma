# 652 Detailed design for execution control

English · [日本語](EXECUTION_CONTROL_DESIGN.ja.md) · [Index](README.md)

2026-11-20. Keep the Mac hardware tests for 640/646 open. See the [initial scope](../archive/EXECUTION_CONTROL_SCOPE.md).
Lemon agreed to preserve characters even though a full raw input queue may prevent detection of a later Ctrl+C.
After comparing the [original review](../reviews/652-design-claude-review.md) with the [decisions](../reviews/652-review-response.md), implement the following design.

## API and budgets

Add `EXEC-LIMITED ( i*x xt u -- j*x ior )` to EXTENSION and expose it when both extension and debug are enabled.
Interpret the bits of u as an unsigned cell. A value of 0 sets no limit and checks only for interruptions. Normal completion returns 0. Exhausting this invocation's budget returns -280.
Before running, validate the stack depth, xt, the nesting limit of 16 invocations, and the host's begin/poll/end capabilities.
If input validation fails, preserve the arguments and THROW. Propagate ordinary THROW exceptions, -28, and the CLI StepLimit to the caller.

Keep each invocation's budget separate from CLI step_limit/steps_left. Record the index of the invocation whose budget ran out.
If the CLI limit runs out, there is no owner. As before, StepLimit bypasses ordinary CATCH. Only the invocation matching the owner converts it to -280.
If an outer budget expires first, unwind to that invocation before converting the exception to ior. For simultaneous exhaustion, give precedence to the CLI, then outer invocations, then inner ones.
First check that every level can pay for the next unit of work. Then decrement every limited budget by 1. Skip invocations that specified 0.

Charge 1 unit for dispatching the entry xt, 1 for each compiled operation, 1 for each interpreted token while EXEC is active, and 1 for each existing native checkWorkBlock call (callers generally check every 256 iterations).
These units do not measure CPU instructions, characters, or time. Native code called by the program must reach a safe checkpoint before an interruption can take effect.
OS calls run without preemption. Future operations such as large transfers should also use the shared hook.

On exhaustion, restore the stack depths as CATCH would at entry after removing xt and u, then push -280. Stack contents may have changed.
Use restoreCatchFrame for the data, return, floating-point, control, loop, and interpreter loop stacks, unfinished definitions, quotations, and related state.
Restore execution frames, calls, locals, and catch state through the existing defer in executeOperations and values saved at entry.
Restore trace, profile, and backtrace suppression through the shared CatchContext restoration path.
Side effects on memory, the dictionary, files, graphics, audio, and other resources persist. Execution cannot resume at the interruption point.

## Separation from the ordinary loop

Leave the body of runOperationsLoop(false) free of additional checks and branches. Select the counted loop on entry whenever the active budget depth is positive.
Replace existing CLI charging points in the counted loop with a shared charge operation. Connect native checkWorkBlock to the same operation.
With debug=false, omit the new word and give the budget fields in State empty types.
The existing native hook gains a check for active budgets, so measure its cost on ordinary native code separately.
Compare check intervals of 256, 1024, and 4096 in the actual VM before choosing one. The 20 ms target is a goal without a guarantee.

## Host signal ownership and nested waits

Add an optional set of ExecutionOps to Writer with begin(State), poll(State), and end(State).
An embedded configuration without a host gives -21. Tests supply an explicit fake host. The core calls no OS services.
Hold a single existing interrupt-only beginInput/endInput scope from host_wait for the lifetime of the outermost EXEC.
If EXEC is the first signal owner, use POSIX SA_RESTART.
Nested EXEC calls on the same VM increase the reference depth. Reject reentry into another VM.
Leave terminal ISIG/PROCESSED_INPUT settings alone during computation. Check OS SIGINT for cooked input and byte 3 for raw input separately.

NS, audio, and input waits within EXEC borrow the outer interrupt-only scope and share its handler.
Use the existing Runtime clock and deadlines for NS without installing a second native handler.
In raw mode, NS and audio waits call the same poll at checkpoints and append new input to the input preserved during computation. Preserve existing wait behavior outside EXEC.
Consume the interruption flag once on detection so the same flag cannot interrupt execution again after CATCH. If restoration fails, report HostFailed first and retain the recovery state in the existing Broker's process-owned scope and recover mechanism. Keep no pointer to a VM that has returned while restoration is pending.
If SYSTEM or another operation changes the terminal mode, the interrupt-only scope leaves the new mode in place.

## Proposed preservation of raw input

On POSIX, retain bytes in host_input.queued. On Windows, keep undecoded INPUT_RECORD entries in a ring.
A poll must avoid enter, nextStandardPacket, and console mode changes. Let the ordinary consumer decode Windows key releases, focus changes, and mouse events as before. Retain characters already read even when switching to cooked mode.
On Windows, allow up to 64 records and at most 256 bytes after worst-case UTF-8 expansion. On POSIX, use the existing 256-byte queue and reserve 32 bytes for DSR.
When the queue fills up, stop reading new OS input.

Background polling leaves the actual decoder and mouse/paste state untouched. Use a copy of standard.Decoder and a read-only replay source covering pending core input and the host queue. Run the existing standard.read with zero wait to check for Ctrl+C.
For an interruption immediately after reading the source, identify the latest byte. For one at the head of the buffer, derive the original position from the number of bytes supplied and the bytes remaining in the clone. Use the source tag to remove just that byte from its original queue. On Windows, place a cancelled marker at the removed position to prevent surrogate pairing across it.
Keep all preceding ordinary characters, ESC, UTF-8, mouse events, and other input. Preserve the timing of metadata updates in EKEY? and EKEY.
Keep byte 3 inside bracketed paste as ordinary input, consistent with the existing parser.
Since a full queue prevents further reads, a later Ctrl+C may go undetected. This limitation has been accepted.
Review and test mode changes, switches to byte APIs, partial escape sequences, paste boundaries, and interactions with selected-file input.

Use process-owned static workspace for replay and restrict it to the host thread. Suspend replay while the modern decoder is running.
If an ordinary THROW coincides with an interruption arriving at end, give the callee's exception priority. A nested end leaves the flag pending. If an inner invocation exhausts its own budget at the same time as an interruption, it returns -280. The outer invocation then reports -28 at its next poll or end.

## State, images, and verification

The budget stack, owner, and poll counter are process-local and excluded from images. Check that restore/append cannot invalidate an active budget and bypass the limit. Add the new internal fields to the State audit table.
Appending a Builtin entry changes the ABI signature. Regenerate old images from source.

Test 0, boundary values, and large u. Cover inner, outer, and CLI limits expiring first or simultaneously, CATCH/THROW/NO-BT, SYNONYM/EXECUTE/DEFER, the native hook, restoration of locals, return and floating-point stacks, frames, quotations, and compiled state, missing host support, failed begin/end calls, and restoration retries.
For input, test character preservation, UTF-8/ESC, paste byte 3, mouse state commits, input left pending after the queue fills, and KEY/FILE/GRAPHICS switches.
Use a dedicated Windows console and pipes and a Linux PTY and SIGINT to check nesting with NS, audio, and input waits, shutdown, and mode restoration.
Measure the ordinary and counted loops separately. Check builds without debug or extension, images, documentation, and the actual dictionary.
Distinguish Mac cross-compilation from tests on Mac hardware and keep hardware testing in a separate task.
