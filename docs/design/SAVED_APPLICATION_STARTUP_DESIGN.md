# Saved application startup — detailed design proposal for 1067

English · [日本語](SAVED_APPLICATION_STARTUP_DESIGN.ja.md) · [Index](README.md)

2026-11-20. Baseline main d9e88f2. This proposal covers the design in 1067. Implementation and acceptance in 1068/1069 are separate tasks. Preserve the existing changes to the measurement documents.

## Public API and registration

Add APP-ENTRY! `( xt -- )`, APP-ENTRY@ `( -- xt flag )`, and APP-ENTRY-OFF `( -- )` to the core image word set (image=true). These words have no dependency on audio, graphics, extension, debug, or files. With image=false, exclude all three from the dictionary and HELP.

The first version accepts only completed colon definitions, including :NONAME. Check the range with wordId, require kind==colon and compile_only=false, reject a word currently being defined, and verify that the code range is valid. Built-ins, DEFER, SYNONYM, CREATE/DOES, forward definitions, and vocabularies give -261 InvalidExecutionToken. Applications using these can register a colon wrapper such as `: MAIN HOOK ;`. The entry point's execution effect is `( -- )`. The setter and clear operation explicitly remove old address registry slot records that overlap the cell. The usual write notification registry.written does not delete records, so it cannot do this alone. The setter pops the argument only after all checks pass. An invalid xt leaves the current setting and argument intact. Registration during a definition gives -259 InvalidDefinition.

A numeric wordId of 0 is valid, so assigning 0 does not clear the entry. A query with no registration returns `0 false`. A registered entry returns `xt true`. A separate word clears it. If @ detects a corrupt registration, report -261 without returning a value.

Store word-id+1 in a new private system cell at 0x0dd0, between host_os_buffer_address+8 and timezone_buffer_address at 0x0e00. Zero represents no registration. The range of registered values is builtin_count+1..word_count. Add a compile-time check for overlap in the system area. The cell is a dedicated word-token root, distinct from an address root. On save and restore, check the range 1..word_count and verify that the target is a complete colon definition. Reject any address registry record overlapping the cell. Keep persistent fields directly on State unchanged.

Clear the registration in State.dropWordsFrom. Reset the root to 0 before removing the registered word during FORGET, MARKER, word set rollback, or cancellation of a definition or quotation. Distinguish word removal from a change to HERE alone. MARKER invalidates references to removed words without taking a snapshot of the setting. Reuse of the same ID by a new word cannot revive the registration. Removing later words while retaining the target preserves the setting. Redefining a word under the same name leaves the registration unchanged. Attributes can change after registration, for instance through COMPILE-ONLY. Use a common target check on query, on the source of a save or append, during restore preflight, and immediately before startup. Existing VM rules govern removal during application execution. The startup host obtains the ID once at launch.

## Saving, full restoration, and appending

SAVE and SAVESYS preserve the registration in the system memory area of SIGIMG45/46/47 using the existing mechanism. The header size and typed address relocation format stay the same. The new built-ins change the ABI signature. Continue to reject images with an older ABI. A full restore of an image with a registration root preserves existing word IDs, so there is no numeric relocation. Validate the root during shared preflight. On failure, leave the dictionary, setting, and OS resources unchanged.

LOAD-DICTIONARY/appendImage only adds dictionary contents. Never inherit the source's APP registration. Preserve the target's registration, including the absence of a registration. Validate the structure of the source registration. Relocate and append the source entry word itself as usual. If needed, explicitly register the added word afterward. An append neither replaces the setting implicitly nor launches the application. Test full restore, append, and SAVESYS process startup as separate operations.

Use a common root validation function in image_graph.collect, image_restore_plan.prepare, and append preflight. Keep all potentially failing validation before apply. Retain the existing rules that exclude runtime-only input and resources from the copy-on-save image area.

## Executable footer and fail-closed behavior (option B from the comparative review)

Keep the 20-byte SIGEND01 footer. The private root in the image is the sole registration record. There is no new SIGEND02 footer or APP bit. See the [comparative review](../reviews/1067-metadata-claude-review.md). The [original review proposal](../reviews/1067-design-proposal.md) preserves the initial design.

host_saved_image.read distinguishes Absent, Present (owned bytes), and Failed. Startup requires permission to read the executable. An open, seek, or ftell failure gives Failed. For a file of at least 20 bytes, read the last 20 bytes and look for SIGEND01 at the start of the footer (end-20..end-12). A missing marker gives Absent. A read failure gives Failed. Once the marker is present, treat any overflow in base_len + image_len + 20, invalid base or image range, mismatch with the file end, allocation failure, or read failure as an error. Arbitrary damage that destroys the marker itself may be indistinguishable from an ordinary executable.

host_saved_image.inspect(bytes) allocates image_format.Workspace on the heap and calls format.parse to validate CRC, ABI, and structure. It checks the system cell, the target colon definition, and overlapping relocations with the common checks in core/app_entry. Return only the m/l and entry values and release Workspace. Keep the typed View internal. Allocate using @sizeOf to avoid hard-coded size estimates. Use the existing image_features code to check word and code features at this stage as well. With image=false, reject a nonzero APP root as InvalidImage. Keep the existing internal restore capability for unregistered images separate.

Complete these steps before parsing host options. Use the presence of a root to select the APP or legacy grammar. The subsequent restore preflight checks the built-in table, capacity, typed relocations, and related constraints against the current State. Parsing twice avoids redesigning the entire image codec to share a View. In 1069, record the extra validation cost in startup times for small and large images.

If full restore fails, emit the existing diagnostic and exit with status 1. Never fall through to the REPL or file arguments. Also check that the restored root agrees with the entry from inspect. Even --format, --lint, and --no-app on a saved executable must pass the full restore checks. Some host option errors may therefore appear before a built-in mismatch. Only after all checks pass may the host execute Forth arguments, start the application, or write formatted files.

When SAVESYS saves an executable again, use the same footer version. If a marker exists, validate base_len, image_len, and end before stripping the old image and footer. Never truncate based solely on base_len from an invalid footer. Retaining the footer version does not permit an older ABI image after adding the new built-ins.

## Application arguments and host options

By default, a SAVESYS executable with an APP registration passes all of argv[1..] to the application. Preserve -m, -l, -d, -e, --format, --trace, --, Japanese text, empty strings, and strings containing spaces. Never automatically execute them as Forth source or files. Use the existing ARGC, ARGV, ARG, NEXT-ARG, and SHIFT-ARGS contracts. argv[0] names the executable launched in this invocation. Discard arguments from earlier runs.

At application startup, Sigma options are active only when the first argument is the special sentinel `--sigma`. The syntax is `app --sigma HOST-OPTIONS -- APP-ARGS...`. Pass the remaining application arguments after removing the sentinel, host options, and separator. The final -- after HOST-OPTIONS may be omitted only if there are no APP-ARGS. Recognize the existing size and stack settings, --max-steps, --trace, --trace-limit, --profile, --coverage, --debug-log, --lint, --format, --format-check, --format-indent, and the new --no-app. An unknown host option gives status 1 and never reaches the application. Reject debug-only options when debug=false.

Inside --sigma on an APP executable, reject explicit -m and -l settings, even if set to 0. The legacy grammar with no entry continues to ignore a 0 setting according to parseStartOptions. Use the saved m/l layout. Data, return, and floating-point stack sizes remain subject to the existing permissions and capacity checks. In an ordinary build without automatic startup, omitting the sentinel leaves parseStartOptions and normal file, -e, and REPL behavior unchanged. An explicit --sigma prefix on the ordinary build uses the same host grammar.

`--sigma --no-app -- -e '...'` bypasses the entry for this process only, leaves it registered, and passes the remainder to the legacy file, -e, or REPL path. `--sigma -- --sigma` passes a literal --sigma as the first application argument. Keep --no-app independent of debug.

On an APP executable with root!=0, --format and --format-check require --no-app. After restoration and registration checks, format the files and exit without executing source. Likewise, --lint requires --no-app and enters the existing check mode. This prevents diagnostic options from accidentally launching the application or treating its arguments as files to format.

## Startup sequence and exit (updated after the overall review)

0. The private internal Mac child protocol keeps its existing highest priority.
1. Retain argv as before and obtain the executable path.
2. Check the footer and inspect the image, including CRC, ABI, structure, root, and features.
3. Parse host options with the APP or legacy grammar and determine sizes from the saved layout. For Absent with a format option, handle formatting early without State as before.
4. Prepare Storage, Runtime, State, the host, and existing deferred cleanup.
5. Set step_limit, tracing, trace_limit, plain_calls, and cover_blocks before restoration.
6. For Present, perform a full restore and compare the root with the inspect result. Except when formatting, prepare logging, lint, profiling, and their deferred cleanup before restoration as before, so restoration failures can also be logged.
7. For formatting, process the files here after the full restore checks and return without creating logging, lint, or profiling state.
8. Call setArguments with the current arguments from the new vector.
9. For APP without no-app, call resetSteps, revalidate the root, and call executeWord exactly once. Otherwise enter the existing argument loop or REPL.

Keep the timing of plain_calls unchanged. Delaying it until after image restoration would specialize short definitions and hide them from tracing, profiling, and coverage. Always prepare cleanup before restoration so the existing deferred actions also run on restore failure.

The recommended execution effect of APP is `( -- )`. Normal return and BYE introduce no new error for items left on the data, floating-point, or return stacks. Reuse finishBlocks to check for unfinished definitions, quotations, and postponing and to save dirty blocks. Success gives status 0 and failures in finishing or cleanup give status 1. As in existing -e processing, QUIT returns status 1 without a diagnostic, skips finishBlocks, and runs only the existing deferred cleanup. Ordinary THROW, UserInterrupt, and StepLimit use the existing reportDiagnostic and status 1. CATCH inside the application behaves as before. No new word for custom exit codes or Forth callback at exit is needed.

Keep the existing diagnostic paths instead of adding special stderr messages. For image failures before initialization, use terminalWrite with INVALID IMAGE !. After initialization, use reportDiagnostic(error.InvalidImage). Keep option diagnostics consistent with the existing stdout path. The reader itself returns errors and has no UI.

APP startup adds no polling or signal scopes to the normal VM. Existing interrupts during waits and a cooperative -28 from explicit application use of EXEC-LIMITED (debug+extension only) give status 1 and shared cleanup if they reach the host. Ctrl+C during computation without checkpoints and forced OS termination follow the OS defaults. Exit status and cleanup are not guaranteed in those cases. Distinguish these two categories in acceptance tests as well. Leave the cancellation-specific VM loop and continuations to task 1048.

Changing or clearing the APP registration or using LOAD cannot trigger another host dispatch. argv0 comes from the current argument_list[0], independently of executable_path. Allow up to 256 entries including argv0. Each text.len+1 must fit in the string area. Distinguish an empty string from an out-of-range index. Exceeding a limit gives StringTooLong and prevents the entry from running.

## Atomicity of SAVESYS output on failure

The current direct fopen(wb) on the destination can leave an executable without a footer if saving fails midway. A failed APP save could then leave a destination that runs as the normal executable. In 1068, create an exclusive temporary file in the same directory. Write the base executable, image, and footer. Publish by atomic replacement on the same filesystem only after flushing, closing, and applying the existing output permissions successfully. Compare the executable and destination by file ID to reject self-overwrite even with relative paths or hard links. Reject a final symlink, Windows reparse point, or non-regular file. On POSIX, create the empty exclusive file with the kernel applying the umask, read the final mode, and restrict it to 0600 before writing. After flushing the complete footer, restore the final mode on the same file descriptor and close it. Leave the process-wide umask unchanged. On intermediate failure, clean up only the temporary file created by this operation and preserve the existing destination. Never delete the destination first. In 1068, verify the actual Windows and POSIX APIs, permissions, Japanese paths, and existing destinations. Durability across arbitrary power loss is outside this guarantee.

## Feature exclusions and reserved arguments

With image=false, exclude the three words and reject automatic startup from a nonzero root. Even with files=false, the existing ARGC, ARGV, ARG, and SHIFT-ARGS contracts remain available. Application startup has no required dependency on audio, graphics, or extension.

With debug=false, the --sigma prefix permits only the existing size options (-d, -r, -f, and their long names, rejecting -m and -l on saved executables), --no-app, and the -- separator. Formatting, lint, and format-indent depend on debug and are rejected along with tracing, profiling, coverage, logging, and max-steps.

On macOS, the existing private protocol takes precedence when the reserved internal child argument is the only argument. In this case, argv[1] is --sigma-internal-window-child-v1. The value cannot be used directly as the sole APP argument. Document this reservation separately from public host options.

## Implementation breakdown and acceptance

Divide 1068 into core registration, root checks, and removal, image codec preflight and append policy, and host reading, inspection, CLI, startup, and exit. In 1069, launch actual generated executables in separate processes and check output, exit behavior, and resources. Review this design (1067) and settle the adopted specification before coding the API.

Required cases include registration of ID 0 and rejection of invalid entries, unfinished definitions, DEFER, and similar targets. Cover query, clear, redefinition, FORGET, MARKER, ID reuse, SAVE, full restore, LOAD with the setting preserved, and resaving. Test no arguments, empty strings, spaces, Japanese text, -e, -m, --format, --trace, --, a literal --sigma, diagnostic no-app mode, unknown or missing host options, and damaged ABI, CRC, flags, and lengths. Check one-time APP execution, normal return, items left on stacks, unfinished definitions, BYE, QUIT, THROW, Ctrl+C, and cleanup failure. Separate the 8 combinations of audio/graphics/extension, exclusions of image/files/debug, Windows/Linux automation, and testing on a Mac. The tests do not require a LOGO implementation.

After replacement by SAVESYS, the new executable's mode and ACL follow the kernel's umask and directory inheritance rules. Do not copy custom ACLs from the old destination. Reject a read-only existing destination. Atomic publication on ordinary failures is separate from fsync and power-loss guarantees, which are outside this change.
