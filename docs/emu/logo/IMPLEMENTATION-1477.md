# Task 1477 implementation and test report

English · [日本語](IMPLEMENTATION-1477.ja.md) · [Index](../README.md)

Tests ran on 2026-11-28 using the existing `zig-out/bin/sigma.exe`.
The specification stayed unchanged. No Git operations or Sigma rebuild were performed.
These tests ran without opening a display or playing audio.

## Files created or changed

- Created `emu/logo/logo.fs` and `emu/logo/test-logo.fs`.
- Created `square.lg`, `spiral.lg`, `branches.lg`,
  `colours.lg`, `edges.lg` and `values.lg` in `emu/logo/examples/`. All are original examples for this task.
- Created `docs/emu/logo/README.md`, `docs/emu/logo/README.ja.md` and this report.
- Removed `DISPLAY-WINDOW` from `TT@RUN-BODY` in `emu/logo/turtle.fs`.
  `SHOW` now selects the display target. Line endings were standardized on LF.
- Left `test-turtle.fs` unchanged.
- Confined experimental sources, logs, PNGs and saved executables to `.work/1477/`.

## Final checks

| File run | Final line | Sigma exit status |
| --- | --- | ---: |
| `emu/logo/test-turtle.fs` | `passed 3415 failed 0` | 0 |
| `emu/logo/test-logo.fs` | `passed 19365 failed 0` | 0 |

The LOGO tests covered all commands and aliases, UTF-8/BOM/CRLF, whitespace and signs, precedence,
fixed inputs, forward references and mutual recursion, local, global and unassigned variables, presence or absence of return values, exits from nested constructs,
lexical REPCOUNT, value-producing IFELSE, and the range and integer nature of random numbers.
Self-tail-call tests covered swapping several inputs, calls without arguments, tail branches of IF/IFELSE,
OUTPUT in nested REPEAT and reinitialization of flags marking unassigned locals.
Self-tail loops passed examples with 5,000–6,000 iterations. This establishes no general recursion depth guarantee.

The tests generated small images from LOGO source and compared every pixel with hand-calculated arrays.
Cases included 5 white points on a 9×9 image, a square, WRAP/WINDOW/FENCE, percentage colors, half pixels for even dimensions,
arcs with small radii and the letter A in the initial ASCII font.
All 81 pixels were compared for `square.lg`. All 6 examples completed normally in LOGO-HEADLESS.

The tests repeated 120 pairs of successful and failing calls. Each call checked every search order entry, the current compilation wordlist, hexadecimal BASE,
HERE, data and floating-point stack depths, owned files and heap storage,
and reclamation of the marker and generated procedures. Images remain after success and are reclaimed after failure or cancellation.
Both final stack depths were 0 for normal calls. The 63 additional file slots and 256 image slots available
were unchanged after repetition. The test script's own input was open during file slot measurement.

The tests captured diagnostic output in a file and compared the filename, line number and category prefixes.
In addition to lexical, translation and runtime errors, a temporary immediate drawing alias forced
a compilation failure in EVALUATE, confirming forth-compile with a definition spanning lines 1–3.
The tests also checked usage for LOGO-MAIN without arguments and `?: runtime` for a missing input file.
Throwing cancellation code -4205 from a temporary drawing alias confirmed normal return, no diagnostic and image reclamation.
This test did not exercise cancellation with real keys or window controls.
The tests also checked that cleanup retains its first error and gives priority to the original error.

Re-evaluating Forth saved by the same writer as `--emit-forth` in a separate image and marker environment
produced the same 5 white and 76 black pixels as direct execution and the hand calculation.
The successful command-line path involving a display was outside these tests.

## Actual generated output for section 7.4

The translator emitted the following text. Each line ends in 1 ASCII space.
`test-logo.fs` compares the content exactly with a fixed string.

```forth
ONLY FORTH 
FORWARD LG@P0 
ALSO LOGO 
: LG@P0 { F: LG@A0 -- } 
2 LG@AT LG@POLL 2 LG@AT LG@POLL 4e 2 LG@AT LG@POLL LG@COUNT 0 ?DO LG@POLL 2 LG@AT LG@POLL 2 LG@AT LG@POLL LG@A0 2 LG@AT LG@POLL LG@FD 
2 LG@AT LG@POLL 90e 2 LG@AT LG@POLL LG@RT 
LOOP 
; 
:NONAME 
5 LG@AT LG@POLL 3e 5 LG@AT LG@POLL LG@P0 
; EXECUTE 
```

The differences from the Forth listing in the specification are as follows.

| Difference | Reason and handling |
| --- | --- |
| Added the 2 lines `ONLY FORTH` and `ALSO LOGO` | The output file itself changes the search order for the forward declaration, avoiding a call to LOGO's FORWARD on re-evaluation. The resident code sets LOGO as the compilation wordlist. |
| Repeated `LG@AT LG@POLL` for the same line number | Procedure entry, command entry, variable access and the point immediately before a potentially failing operation are recorded separately. Same-line duplicates remain. |
| Used `4e ... LG@COUNT` in place of integer constant `4` | The generator emits LOGO numbers as floating-point values and shares count truncation and upper-bound checks. It performs no constant folding. |
| Added `LG@POLL` immediately after `?DO` | Check for cancellation on every iteration, even without drawing. Checks that duplicate drawing commands' checks remain in place. |
| Added a line 5 location setting between `3e` and `LG@P0` | The shared return path from an input expression restores the caller's command position. |
| Line breaks, indentation, `;` on its own line and trailing spaces | The generator ends a line after each command and joins tokens with spaces. Spacing differs from the example. |

The example and the output share the same structure for `FORWARD LG@P0`, floating-point parameter `LG@A0`, `?DO ... LOOP`
and `:NONAME ... ; EXECUTE` after all procedure definitions are complete.
This BOX has no self-tail call, so the generator emits neither BEGIN/AGAIN nor temporary locals for updating arguments.

## Ambiguities, remaining limitations and proposed wording

### Chapter 2. Detecting the same file (open issue at the time)

The implementation rejects identical spellings and alternative spellings for which `FILE>REALPATH` returns the same normalized path.
An alternative spelling containing `./` was also rejected on the actual command line.
In an experiment with different hard link names for the same file under `.work/1477/`,
LG@SAME-FILE? returned false. FILE-METADATA in the public API we checked
returns only size and modification time, omitting the file ID. These fields cannot establish identity.
**The implementation therefore falls short if “the same file” in chapter 2 includes hard links.**
We did not run this case on the actual command line because it would open a display.
Never specify a hard link alias as the output path.

Within the current public API, the proposed wording is as follows.
“If the input and output spellings or their normalized paths from `FILE>REALPATH` match, report an error
before writing. Detecting the identity of different hard link names is outside the scope.”
Retaining the original requirement would need a separate public API to compare OS file IDs.
Neither change had been made to the specification at this point.

### Sections 5.1 and 3.3. Signs in RGB literals

Section 5.1 treats signs as unary operations, while section 3.3 restricts color components to numeric literals.
This leaves the classification of `[-1 0 0]` implicit. The implementation accepts signed literals
and reports out-of-range values as runtime error -4201. It rejects general expressions for color components.
Proposed wording. “Each component must be a numeric literal with at most 1 optional unary sign.
Expressions are disallowed. Check the 0–100 range after applying the sign.”

### Chapter 6 RANDOM, section 6.2 REPEAT and S21. Order of upper-bound checks

For fractional inputs near the limit, the specification leaves the order of truncation and bounds checking implicit.
The implementation applies the upper limit of 2147483647 to the truncated integer.
Tests passed for accepting RANDOM 2147483647.9 and executing STOP on the first iteration
of REPEAT 2147483647.9. Proposed wording. “Check finiteness, truncate in the specified direction,
clamp negative REPEAT counts to 0 and then check the integer upper bound of 2147483647.”

### Section 7.4. Exact output and inserted checks

The phrase “the following exact body,” the location settings before operations in chapter 8 and the cancellation checks at entry, commands and iterations in chapter 9
leave more than one possible rule for generating text. The implementation uses the differences documented above.
Proposed wording. “The following representative body omits repeated location settings on the same line, constant count checks and duplicate cancellation checks.
Full output may include additional checks with equivalent semantics.”
The output differs byte for byte from the printed specification. The test verified an exact match against fixed actual output.

## Sigma behavior observed in experiments

| Experiment | Observation |
| --- | --- |
| Existing turtle.fs tests | All 3415 checks passed after removing DISPLAY-WINDOW. State and pixels can be tested without a window. |
| Vocabularies and FORWARD | Normal loading prints 2 duplicate-name warnings. The search order distinguishes FORWARD in TURTLE/LOGO from forward declarations in FORTH. |
| Search order | GET-ORDER in LG@ENV returned 3 entries in priority order, LOGO, FORTH and Root. ONLY by itself produced 2 Root entries and made .S unavailable by name. A compiled test word could display the result. |
| Forward declarations and locals | Subsequent procedure definitions resolve forward declarations. Mutual recursion and 64 floating-point arguments work. Temporary update values are allocated only for procedures actually optimized. |
| CS-PICK and AGAIN | Duplicating the BEGIN control position allows a return to the self-tail loop while retaining the structure needed to close IF/IFELSE and nested REPEAT. |
| UNLOOP / EXIT | STOP and OUTPUT can unwind only the current procedure's nested loops. The caller's iteration continues. |
| CATCH and MARKER | The environment, stack depths and HERE returned to their previous state after tested translation, compilation and runtime failures. The tests assume no restoration of the entire stack contents. |
| EVALUATE | An immediate alias throwing -13 during compilation was caught, and the marker reclaimed the incomplete program. Diagnostics report the source span of the fragment without claiming an exact byte offset inside it. |
| S\" | In both interpretation and compilation, 255 bytes succeeded and 256 and 400 bytes caused OUT OF MEMORY. LABEL uses a byte area generated with CREATE/C, allowing execution of a 300-byte quoted word. |
| UTF-8 and images | BOM/CRLF, UTF-8 quoted words and LABEL containing quotes and backslashes worked. The translator checks for invalid UTF-8. Japanese glyphs were outside the visual checks. |
| MKDIR-PARENTS | An existing final directory gives -529 FILE EXISTS. The harness treats only this result as an existing directory. |
| Files and images | The 63 additional file slots and 256 image slots remained available after repetition. Reading generated output back and saving PNGs through the Forth API succeeded. |
| Paths | `FILE>REALPATH` allowed rejection of alternative spellings with ./. Different hard link names did not match. |
| NEXT-ARG | The entry point consumed the invalid command lines below and exited without treating the LOGO file as subsequent Forth input. |
| SAVESYS / APP-ENTRY! | Registering the completed LOGO-MAIN produced .work/1477/LOGO.EXE. Starting without arguments printed usage and exited with status 1 without entering the prompt. |
| PowerShell quoting | The README examples worked with the whole -e argument in single quotes, doubled apostrophes for Forth tick, headless execution, PNG saving and creation of the saved executable. Experimental output paths were redirected to .work/1477/. |

### Early exits checked on the actual command line

All of the following exited with status 1 before opening a display.

- `--unknown`
- `--emit-forth` (missing output and input)
- `--emit-forth .work/1477/out.fs` (missing input)
- `emu/logo/examples/square.lg extra`
- `--emit-forth emu/logo/examples/square.lg emu/logo/examples/square.lg`
- `--emit-forth emu/logo/examples/./square.lg emu/logo/examples/square.lg`
- `.work/1477/not-found.lg`
- `--emit-forth .work/1477/out.fs --emit-forth emu/logo/examples/square.lg`

Sigma before saving and the SAVESYS command exited with status 0.
Starting the saved executable without arguments printed `<command-line>:?: usage: invalid command line (-4202 )`
and the usage text, then exited with status 1.

## Limits of the original tests

**Update on 2026-12-08 (tque 1723). The list below describes the scope at the time of 1477.** Window checks followed in 1478 (Windows, user) and 1723 (Linux, virtual X11 display, `.work/1721/logo.py`).
Task 1723 checked pixels for all 6 examples (source and saved executable), resizing, Esc/close/Ctrl+C, speed, `--emit-forth` success and failures for a full disk, missing directory or denied permission, a saved executable with `-m 8M -l 16k`, general recursion to depth 2000 (5000 stops with -5), and Japanese `LABEL` output (`?` in the built-in font, Japanese text with `SYSTEM-FONT`).
At the user's request, checks of Mac windows and comparisons with UCBLogo are omitted.

- Actual windows, display backends, Esc, closing, speed, DPI, resizing and keeping the display open.
- Successful runs of ordinary programs with a display from source and the saved executable, and the successful
  --emit-forth path through the actual CLI. Writing and re-evaluation were tested separately without a window.
- Rejection of different hard link names. The helper experiment above showed that the check cannot reject them.
- The full range of actual resource failures, including OS permission errors, a full disk, image allocation failure and FREE failure.
  Controlled exceptions tested the precedence of cleanup errors.
- Normal drawing in the saved executable, nondefault -m/-l settings and deep general recursion after saving.
- Other hosts such as Linux and macOS, and changes to the file system during execution.
- Japanese glyphs, changed fonts, results on an actual UCBLogo installation and agreement of random sequences.
- General recursion capacity limits, performance targets and cleanup on forced termination.

The experimental logs and executables are temporary artifacts under `.work/1477/`.

## Review fix round 1: newline-aware pre-pass lookahead

Per specification 5.1, each pre-pass now tracks parenthesis/bracket depth.
The shared lookahead skips newline tokens only at positive depth. Applied to
LOCAL declaration collection, MAKE/THING global collection, LABEL index
assignment, and LABEL CREATE byte-array emission. Audited the remaining raw
lookaheads: TO headers and END line-boundary checks retain their newline rules.
The specification is unchanged.

Regression tests cover both reported LABEL examples, distinct FIRST/SECOND
byte arrays and the LG@S1 6 reference, LOCAL/MAKE/THING in brackets, THING in
parentheses, consecutive newlines, and rejected newlines at top level, in
procedure bodies, and after closing delimiters. Parentheses accept expressions;
LOCAL/MAKE/LABEL commands remain rejected there. THING-only globals translate
successfully and then raise the expected unassigned-variable runtime error.

Executed from the repository root in PowerShell using the existing Sigma,
without rebuilding Sigma or opening a display. Actual final lines and exit status:

```text
.\zig-out\bin\sigma.exe emu/logo/test-logo.fs
passed 19809 failed 0
exit status 0

.\zig-out\bin\sigma.exe emu/logo/test-turtle.fs
passed 3415 failed 0
exit status 0
```

Logs: `.work/1477/review-round1-logo.log` and
`.work/1477/review-round1-turtle.log`.

## Resolution of specification ambiguities (2026-11-28)

With the user's approval, the specification adopted the proposed wording for all 4 items in “Ambiguities, remaining limitations and proposed wording.”
Chapter 2 excludes hard link aliases from identity checks. Sections 3.3, 6, 6.2 and 7.4 specify the behavior of the current implementation.
No code changed.

## Windows check fix (task 1478)

LG@BUILTIN retained interpretation-state S" scratch addresses. SAVESYS does
not preserve those bytes, so even FD failed builtin lookup after restart.
LG@RESIDENT now copies both the spelling and target bytes into the dictionary
using HERE/ALLOT/MOVE before LG@BUILTIN stores their addresses.

Audit of logo.fs and turtle.fs: the other interpretation-state strings are
immediately consumed by LG@CHECK-CONTROL. Compiled literals reside in definitions;
PAD and pictured numeric output are copied immediately by LG@APPEND. Source,
token, variable and fragment slices belong to one invocation and are released;
LG@RESET clears resource slots before use. TURTLE-INIT already clears the saved
image handle and running flag before allocating a new canvas. No further
load-time transient addresses or host resources requiring a fix were found.
This audit concerns startup of the saved application, not a snapshot taken
during an active translation or display loop.

test-logo.fs uses SYSTEM and $? to build test-savesys.fs in a separate Sigma,
then starts .work/1478/HEADLESS.EXE and checks its exit status and success marker.
The saved APP-ENTRY calls LOGO-HEADLESS on square.lg and checks all 81 canvas
pixels. All test-logo scratch paths now use .work/1478/ to respect this task's
write boundary. colours.lg sets its background before drawing; new headless
checks confirm that the black palette stroke and orange arc remain.

Final tests from the repository root in PowerShell (existing Sigma, no rebuild,
no display):

```text
.\zig-out\bin\sigma.exe emu/logo/test-turtle.fs
passed 3415 failed 0
exit status 0

.\zig-out\bin\sigma.exe emu/logo/test-logo.fs
passed 19814 failed 0
exit status 0
```

Manual saved executable checks:

```powershell
.\zig-out\bin\sigma.exe emu/logo/logo.fs -e 'ALSO LOGO '' LOGO-MAIN APP-ENTRY! PREVIOUS SAVESYS .work/1478/LOGO.EXE BYE'
```

Build exited 0 (two `WARNING: SAME NAME WORD EXISTS` lines).

```text
.\.work\1478\LOGO.EXE
<command-line>:?: usage: invalid command line (-4202 )
Usage: LOGO [--emit-forth output.fs] input.lg
ERROR #-4202 !
BACKTRACE:
  LG@USAGE
  LG@ARGS
  LOGO-MAIN
STACK: <0>
exit status 1

.\.work\1478\HEADLESS.EXE
SAVESYS square pixels OK
exit status 0
```

The ordinary LOGO-MAIN path calls SHOW before executing the program, including
FD 1 / 0. Therefore that runtime check would open a window; it has not been run
under the no-display constraint. spiral.lg was exercised headlessly in the
source test suite, but was not passed to the ordinary LOGO.EXE.


## Task 1479: command-line failure termination (2026-11-28)

LOGO-MAIN now catches LG@ARGS, including usage errors before LG@DO. It resets
command-line diagnostic context and a diagnostic-emitted flag. LG@DIAGNOSTIC
sets that flag, so usage and LG@DO diagnostics are not repeated. An otherwise
undiagnosed failure is diagnosed at the entry boundary. Non-cancellation errors
end with QUIT (status 1), suppressing Sigma's standard uncaught-error display.
LG@DO still selects the original error ahead of cleanup errors and diagnoses
translation, forth-compile, runtime, file and cleanup failures after cleanup.
LOGO-HEADLESS retains its original re-THROW behavior. Cancellation (-4205)
remains silent and successful; successful command-line execution still returns
normally. SPECIFICATION and both READMEs describe the entry-point distinction.

All automated scratch paths, including the SAVESYS fixture, now use .work/1479/.
The fixture also saves LOGO.EXE with LOGO-MAIN as APP-ENTRY. SYSTEM regressions
check missing-file and translation failures from source startup, and saved-app
startup without arguments: $? is 1, the expected LOGO diagnostic appears once,
and neither BACKTRACE nor ERROR # appears. The existing in-process usage test
now calls LG@ARGS because LOGO-MAIN deliberately terminates on failure.

The ordinary runtime-error child case was skipped: LG@RUN calls
LG@DISPLAY-RUN -> TURTLE-RUN, whose startup calls SHOW before executing the
LOGO program (including FD 1 / 0). No window-opening run was performed.
Headless runtime, forth-compile and cleanup checks remain in the test suite.

Final verification from the repository root in PowerShell, existing Sigma,
no Sigma rebuild:

```text
.\zig-out\bin\sigma.exe emu/logo/test-turtle.fs
passed 3415 failed 0
exit status 0

.\zig-out\bin\sigma.exe emu/logo/test-logo.fs
passed 19830 failed 0
exit status 0
```

The explicitly requested manual reproduction rebuilt .work/1478/LOGO.EXE with:

```powershell
.\zig-out\bin\sigma.exe emu/logo/logo.fs -e "ALSO LOGO ' LOGO-MAIN APP-ENTRY! PREVIOUS SAVESYS .work/1478/LOGO.EXE BYE"
```

Build output was two `WARNING: SAME NAME WORD EXISTS` lines; exit status 0.
Manual run outputs (including load warnings) were:

```text
.\zig-out\bin\sigma.exe emu/logo/logo.fs .work/1478/not-found.lg
WARNING: SAME NAME WORD EXISTS
WARNING: SAME NAME WORD EXISTS
.work/1478/not-found.lg:?: runtime: Sigma or file error (-514 )
exit status 1

.\.work\1478\LOGO.EXE
<command-line>:?: usage: invalid command line (-4202 )
Usage: LOGO [--emit-forth output.fs] input.lg
exit status 1
```
