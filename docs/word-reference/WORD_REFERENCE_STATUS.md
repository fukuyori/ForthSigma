# Coverage and validation of the complete word reference

English · [日本語](WORD_REFERENCE_STATUS.ja.md) · [Index](README.md)

2026-11-15. The task “Document every word” is complete. At the time of this query, tque listed it as 753 under parent 542. A second query confirmed status done, progress_mode auto and effective_progress 100. Display numbers may be reassigned, so check the task name and parent-child relationships when resuming.

Update on 2026-11-17 (#913/#922). We added `DISPLAY-AUTO` and the internal words for automatic display to HELP and both editions of the complete word reference. We then added Japanese descriptions of the 3 internal IME words for `GUI-FIELD` (`GFX-IME-PREEDIT`, `GFX-IME-CARET` and `(IME-DISPLAY)`) and aligned the descriptions of `(IME-SEND)`, `(PRE)` and `(PREEDIT)` with the native window. The list generated from the registration sources at that point had 1,527 entries and 1,313 HELP descriptions. Before updating the source fingerprints, we compared with the previous release and verified that, apart from line numbers, the only translation sources that changed were these words, `SHOW` and the automatic display words. On a default macOS build, `python3 scripts/word-reference.py --check --sigma zig-out/bin/sigma` passed, including the runtime dictionary check, 28 examples with expected output and 133 standalone examples.

## Coverage

- [Complete word reference in Japanese](WORD_REFERENCE.ja.md) and [English edition](WORD_REFERENCE.md). Each entry includes the stack effect, a description of behavior, a usage example, notes, registration type and source. Entries also list immediate and compile-only attributes of builtins, how to load extra vocabularies and links to related manuals. The Japanese edition includes Japanese descriptions and collapsible English descriptions based on HELP and the implementation for comparison.
- [Reading guide and examples in Japanese](WORD_REFERENCE_GUIDE.ja.md) and [English edition](WORD_REFERENCE_GUIDE.md). The guide covers stack notation, search order, memory ownership, exceptions and build configuration considerations, with 28 verified examples.
- All 1,503 entries are identified by name and vocabulary. They cover public words, standard EKEYS constants, internal helpers, input syntax and local declaration forms. Arbitrary user-defined names and unimplemented words are outside the scope.
- The primary sources for individual descriptions were the 1,308 HELP entries at the time. Corresponding registration sources and embedded Forth definitions supplied additional information on standard EKEYS values, vocabulary selection, local declaration forms and internal helpers. For operations that share short HELP descriptions, such as division, alignment, unit sizes and fixed-width writes, we added details after checking the implementation.

| Namespace | Entries |
| --- | ---: |
| FORTH | 955 |
| Root | 14 |
| EKEYS | 35 |
| GRAPHICS | 207 |
| GUI | 120 |
| GAME | 59 |
| AUDIO | 73 |
| Syntax | 40 |

K-LEFT in GRAPHICS and K-LEFT in standard EKEYS have separate entries. Running the examples confirmed values of 258 and 2147483648 respectively. Keep entries with identical names distinct.

## Validation

`zig build` succeeded on Windows. With `--sigma`, the generator retrieved names from the dictionaries of 7 vocabularies in the default executable and compared every name with the documented list for its vocabulary. Among the 1,463 entries, including internal helpers, there were no omissions, extras or duplicate names. The 40 Syntax entries are checked against the registration tables, input processing and local declaration sources. They do not appear in WORDS output.

The runtime values of all 35 EKEYS constants matched their registration sources. Each of the guide's 28 examples ran in a fresh process with the expected output and exit status. Another 132 standalone examples also exited normally in fresh processes. These examples involve no interactive input, file saves, shell launches, screen display or audio playback. Examples reading STDIN receive empty standard input. `zig build test` also passed.

Each word's example is either a standalone example as described above or a sourced excerpt from an existing test or library. Read excerpts alongside the setup in their linked sources. Some inputs deliberately test exceptions. Examples for internal operations use the public syntax that compiles those operations. Validation did not include running every example in isolation or testing every physical device.

The full documentation consistency check returned 0 findings and `git diff --check` passed. Removing the original descriptions of DROP (an existing word) and `F>R` (an added word) in memory produced a missing-description finding in each case. Source files remained unchanged. Runtime checks and example results are in `.work/word-reference-validation.log`. The documentation consistency log is `.work/word-reference-docs.log`.

To repeat the checks, run the following commands.

```powershell
zig build
python scripts/word-reference.py
python scripts/word-reference.py --check --sigma zig-out/bin/sigma.exe
python scripts/check-docs.py
git diff --check
```

The generator reads the registration lists, original HELP text, Forth libraries and `docs/word-reference/`. The Japanese description catalog is `translations.ja.tsv`. Individual standalone examples are in `usage-overrides.json`. Regular forms such as constants and local declarations use Japanese templates based on registered values. Ordinary words without translations have no fallback to English or generic text. `--check` detects missing descriptions, missing examples and outdated generated documents without writing files. `scripts/check-docs.py` also checks all words, both existing and newly added. Supply an up-to-date default build for the runtime dictionary check.

## Checks during updates

`translation-sources.json` stores fingerprints of the source descriptions, stack effects, attributes, definitions and implementation sources. When the original changes, review the Japanese description, make any necessary corrections and run `python scripts/word-reference.py --record-reviewed-sources`. Normal generation and `--check` leave fingerprints unchanged.

We verified that all 1,503 entries have a Japanese description, a nonempty usage example and notes, and that each example's cited source line exists. Changing the translation source for the existing DROP word in memory triggered a stale translation failure. Removing the Japanese description or the usage example for new syntax also triggered the appropriate failure. These negative tests left the source files unchanged.

This work is separate from P10 validation on macOS. Completion here does not close parent 542 or P10 as a whole. Check Git history and the remote to determine publication status. Tagging and packaging are outside this task.

## Corrections after implementation checks and review

The initial structural checks alone missed semantic errors and examples referring to the wrong word. After checking the implementation and addressing findings from the requested Claude Code review, we corrected 66 HELP entries, 65 Japanese descriptions and the generation rules for XT:. The specific purposes of internal variables and constants are now recorded in `private-storage.json`, avoiding reuse of the preceding public word's description. Each EKEYS entry includes an individual event description as well as its standard value.

Example selection distinguishes strings, comments, CHAR arguments, definition names, local names and user definitions of the same name. The reference separately identifies inputs intended to raise exceptions, examples that catch them, indirect use through public syntax and displays of internal definitions. Excerpts still depend on the setup at the link destination. Some cannot run on their own.

`python tests/scripts/test-word-reference.py --sigma zig-out/bin/sigma.exe` passed 5 regression checks of selection rules and fingerprints and 19 runtime behavior checks. These covered XT: execution, the 1-cell result of KEY-IOR, which item UNDER+ adds to, display settings, the block storage format and REFILL, a trailing CSV delimiter, search path bypass and the spacing differences between FE./FS. and FP. CSV and block tests create dedicated files in temporary directories under .work and remove them on completion.

Fingerprints support change detection and human review. They cannot establish the semantics of every word or the behavior of every OS and physical device. Normal generation and `--check` never update reviewed fingerprints automatically. See the [correction and review record](../reviews/WORD_REFERENCE_REVIEW.md) for details.
