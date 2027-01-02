# 1056 Word set infrastructure and 1036 OS identification

English · [日本語](EXTENSION_GROUP_DESIGN.ja.md) · [Index](README.md)

2026-11-19. Adopted specification and implementation for 1056 and 1036. Both tque items are complete after execution tests in 12 Windows configurations and in Linux builds with default options and with extension disabled. Mac hardware testing remains under 1065. Keep the original design review separate from the decisions and append verification results to the implementation record.

## Conditions for proceeding

The user asked to leave the Mac work open and move on. The prerequisite for 1056 therefore changed from all of 900 to the completed 1064. Keep 1065, 1063, and 900 open. Develop the next infrastructure on Windows and Linux while Mac hardware testing remains pending. Test 1036 alongside 1056 as the first small word to use the new infrastructure.

## Adopted public contract

- Make `audio`, `graphics`, and `extension` independent build options. The new `-Dextension` defaults to true.
- Use `REQUIRE-EXTENSION` at interpretation time to register built-in words and bundled Forth libraries in the EXTENSION vocabulary on first use only. Use ALSO EXTENSION to access the words and PREVIOUS to restore the previous search order. This requires no dynamic loading of DLLs or similar libraries.
- Register through the existing library_loading mechanism. Preserve the search order, CURRENT, BASE, and names defined only once. If registration fails, roll back the dictionary entries added by the attempt and allow a retry. The word set requires no prerequisite word sets.
- Place new public words for clocks, terminals, events, Unicode, task management, and OS identification in extension. New file features additionally require files. Execution limits in 652 additionally require debug. Keep existing standard, graphics, and audio words in place.
- Internal Runtime, clock, and Wake components remain shared parts of the core. Audio and graphics can use them even when the public extension words are excluded.
- The first word, `HOST-OS`, has stack effect `( -- c-addr u )`. It returns lowercase ASCII `windows`, `linux` (including WSL and Android), `macos`, or `unknown` for other targets. Copy the string to logical Forth memory and keep host pointers private. Read `builtin.os.tag` to report the compilation target's OS family without inferring it from environment variables or the terminal. This requires no host services or extra Writer callbacks. The result is borrowed until the next HOST-OS call or image restoration. Callers must leave it unchanged. The string result replaces the earlier proposal for numeric values and OS constants.
- With extension disabled, REQUIRE-EXTENSION and its HELP lookup produce the ordinary undefined-word error UnknownWord (-13). Enable the parser branch only when the feature is available. When disabled, users can call their own definition of the same name as usual. Leave EXTENSION and HOST-OS unregistered.

## Images and tests

Append Builtin entries and update the ABI signature. Compatibility with old images is outside the requirements. Use the existing SIGIMG45/46/47 content checks to reject excluded features without adding a new magic value or kind. Updating the ABI for new Builtin enum members is separate from checking which features are enabled. Except for unnamed slots at startup, apply `defs.isExcludedBuiltin` to added built-in words and direct builtin Ops. This changes behavior for some images previously readable by executables without audio or graphics. Reject them with InvalidImage (-264) before loading. Static checks cannot recognize a raw xt stored as integer data, so retain the InvalidExecutionToken guard at runtime. Verify word set recognition and idempotent reloading after full restore, append from State, and append from bytes.

On Windows, run all 8 combinations of the three word sets, plus representative configurations excluding files/debug and float/image/x11. Unit-test rollback after failure, retry, FORGET/MARKER, rejection inside a definition, HELP, and image recognition. Save and load images across different extension settings and verify that the existing dictionary remains usable after rejection. Report Linux execution and Mac compilation results separately from Windows results.

## Implementation layout

Use `extension_vocabulary_address=0x0dc0` and `host_os_buffer_address=0x0dc8` (8 bytes). Check at comptime that they fit between the existing where-style and timezone regions. Keep clear of the 0x0300 range used by $TMP. Rewrite the borrowed string on every call to avoid returning another OS's value left in an image. Set image_address to null. If forgetting removes the words, no dedicated magic value needs to survive.

Collect the word set list in `src/core/library_groups.zig` so append from State and append from bytes use the same list and array length. Use the shared table in defs for feature exclusions and the same extension condition for bundled Forth libraries. Check HELP and the complete word reference against the registration table. Leave specific public clock names, the task model, and future files/debug conditions to their respective work items.

See the [original design review](../reviews/1056-design.md) and [decisions and responses](../reviews/1056-response.md).

Image feature checks cover added built-in words and direct builtin Ops. Ordinary calls to basic dictionary slots reserved at startup still load as before. Attempting to execute an excluded word then gives INVALID EXECUTION TOKEN. This limitation is separate from saving a raw xt as data.

HOST-OS reports the executable's target OS family, so a Windows build under Wine returns windows. Future versions may add values. Callers should treat unrecognized strings like unknown. Library rollback covers the dictionary entries added during that attempt and the search settings. Side effects of arbitrary Forth execution on the stack and memory can persist.

The wire codec (image_format) retains structural checks independent of the feature configuration. Actual restoration and append from bytes go through image_restore_plan to the shared checks in image_features. Append from State uses the same check function. A writer can handle the structure of fixtures for excluded features. The loader still rejects added words that it cannot execute.

With float excluded, the checks also reject direct builtin Ops generated, for example, by FLITERAL or +TO on floating-point locals before loading. Ordinary calls to reserved slots such as F+ fail at runtime. SAVE checks only the wire format. Feature compatibility is determined when loading.
