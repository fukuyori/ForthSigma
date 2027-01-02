# Gforth support, P00 specification

English · [日本語](GFORTH_P00_SPEC.ja.md) · [Index](README.md)

The scope covers 380 missing word names and adding dictionary entries for the existing syntax IS, ACTION-OF, TO and +TO. For implementation phases, word sources and classification, see [GFORTH_WORD_PHASES.md](../plans/GFORTH_WORD_PHASES.md) and the [inventory](../plans/gforth-word-plan.tsv). P00 defines the specification and comparison cases. Implementation of the words belongs to later phases.

## Compatibility decisions confirmed by the user

- Rename dictionary image loading to LOAD-DICTIONARY. Use LOAD for Forth 2012 block execution. Update references to dictionary loading in existing examples, HELP and manuals.
- Compatibility with old saved dictionary images is unnecessary. Update the saved format as required without adding a migration loader.
- Preserve the values of existing GRAPHICS key constants. Keep constants for standard EKEY events in a separate vocabulary. Never mix representations on the assumption that their numeric values coincide.
- Exclude assembler words from this scope. Task 582 covers the separate policy review.

## Block operation specification and comparison cases

Use the Blocks section of Gforth's `doc/gforth.texi.in` as the reference. A block holds 1024 bytes. LIST displays 16 lines of 64 characters. BLOCK retrieves existing contents. The standard does not require BUFFER to read existing contents, but Sigma follows Gforth and reads them. UPDATE marks the current buffer as modified. SAVE-BUFFERS writes back changes. FLUSH writes back changes and releases the buffers. EMPTY-BUFFERS discards buffers without writing back.

Comparison cases include retrieving the same number again, switching between several numbers, reusing buffers before and after UPDATE, reading again after saving, write failures, blank blocks, changes to BLK/SCR, nested LOAD/THRU and restoration of input after THROW. Treat a block as continuous input. A backslash comment runs to the next 64-character line boundary. When comparing file selection, initial creation, automatic extension and saving on exit, distinguish standard word requirements from Gforth extensions.

## Special key specification and comparison cases

Use Gforth's `ekey.fs` as the reference. Its modifier masks are 0x10000000 for SHIFT, 0x20000000 for ALT and 0x40000000 for CTRL. Combine the standard base key with the masks and test with `EKEY>FKEY`. Leave the existing GRAPHICS event representation unchanged.

Comparison cases include ordinary characters, UTF-8, function keys, individual modifiers, combined modifiers, fragmented terminal input, standalone Esc, non-key events, end of input, redirected input and switching between KEY/ACCEPT and line editing. Verify the same public behavior with Windows console events and POSIX terminal input.

## Numbers and memory

Use the existing Cell=i64, UCell=u64, Double=i128, UDouble=u128, Float=f64 and logical addresses. Check the width, sign extension, endianness, alignment and stack order of each public word against its description in the designated Gforth revision. Preserve Sigma's memory bounds checks. Out-of-range access must never corrupt host memory.

`F*+` computes `r1+r2*r3`. The reference `prim` explicitly allows rounding to vary by platform. Bitwise equality with Gforth on every platform is therefore unnecessary. Compare ordinary values, NaNs, infinities, signed zeros and inputs sensitive to rounding of the product and sum separately.

For random numbers, compare the range of RANDOM and reproducibility after passing identical seeds to SEED!. The user chose to allow sequences that differ from Gforth's particular sequence.

`A,` and defining words that store addresses affect dictionary image relocation. Even with the saved format change approved, test the displacement of logical addresses in the append destination separately. Following the user's decision, record relocation information for values stored by `A,` and address-specific defining words. Leave numeric values saved by ordinary `,` unchanged.

## Interpretation and compilation

Task 457 precedes P07. Distinguish ordinary name input, execution tokens, interpretation semantics and compilation semantics. Share action selection between POSTPONE and `NAME>COMPILE`. Compare TO, IS and +TO with Gforth's `kernel/comp.fs`. Check ordinary assignment, compiled assignment and EXECUTE of interpretation semantics during compilation separately.

Test existing VALUE/FVALUE/2VALUE, DEFER, typed locals, SYNONYM, redefinition and search order. This work assumes neither an extension of `[: ;]` to closures with captures nor an implementation of the recognizers in D.

## Ownership and restoration after exceptions

The caller must FREE the string returned by `>STRING-EXECUTE`. Use Gforth's `str-exec.fs` as the reference. For INFILE-EXECUTE/OUTFILE-EXECUTE, use `stuff.fs` and restore the original input/output destinations on success, THROW and nested calls. For other words returning storage, verify ownership and lifetime individually against each word's documentation.

For files, directories and pipes, compare successful completion, exceptions during processing, and failures during creation, reading, writing and close. Record OS-specific errno and shell syntax differences as differences in observable results. For timing, verify units and distinguish wall time, CPU time and monotonic time.

## Completion criteria

Complete P00 after all 380 new words and 4 existing words have specifications covering stack effects, vocabulary, ownership, exceptions, interpretation and compilation semantics, and comparison cases for boundaries and failures. Resolve all matters requiring user decisions and address Claude Code's review findings.

## Normative specifications and comparison cases by word

Use the [stack effects and comparison cases for 384 words](gforth-p00-spec-cases.tsv) as the index to the normative specification. Each stack_source gives a relative path and line number within the designated Gforth repository. The description at that location defines the baseline for comparing public behavior. Retain F: and R: stack annotations and compile-time and runtime notes. Follow the referenced descriptions for argument types and ownership. The comparison case column groups boundary, failure and state restoration conditions shared by related implementation units. Apply the relevant conditions to each word.

For standard words, cross-check the Forth 2012 word set and section number in `gforth-word-plan.tsv`. Keep Gforth-specific extensions separate from standard requirements. Avoid inventing behavior absent from the documentation. Map Sigma-specific errors for invalid inputs to its existing runtime error system.

Check data stack underflow, capacity overflow and invalid logical addresses where applicable. Verify lifetimes and state restoration for words retaining returned storage, I/O destinations, name tokens or dictionary positions. For compilation words, check failure partway through a definition and rollback. Measure comparison results for each implementation unit. P00 establishes the specification, and subsequent phases determine whether the implementation passes.

## Claude Code review results

The read-only review by Sonnet found P00 incomplete. The original report is in `.work/p00-review/result.txt`. Corrections cover an erroneous reference to a benchmark definition of RANDOM, references to disabled definitions of RND and SEED!, name input for `$VALUE` and the descriptions of interpretation and compilation for TO, IS and +TO.

The first review judged the work incomplete. The following concrete examples, list of standard keys, block input specification, relocation design and handling of name collisions address the findings. Shared conditions for an implementation unit alone do not count as individual cases.

The user reconfirmed LOAD-DICTIONARY as the name for dictionary loading. The existing GRAPHICS word LOAD-IMAGE stays unchanged. The earlier proposal to use LOAD-IMAGE for dictionary loading is withdrawn.

## Measurements of concrete comparison cases

All 470 cases recorded in the [runtime case table](gforth-p00-runtime-cases.tsv) matched expected values in the reference environment. Concrete cases cover all 384 words, including the 380 missing names and 4 existing syntax words. Related existing words such as LOAD, EKEY, KEY, EVALUATE, REFILL, SAVE-INPUT and RESTORE-INPUT were also tested. These results establish the comparison baseline. Sigma implementation acceptance is a separate step.

The [rerun instructions](../../tests/scripts/gforth-p00/README.md) and case generation scripts were saved. They reproduce public words' data and floating-point stack effects, string and file fixtures, standard input, successes and failures. A CONTAINS check tests a specified substring of displayed output and checks the stack. It allows other output to vary.

## Exposing standard keys

Follow the user-approved search order by placing standard key constants in the EKEYS vocabulary. At startup, insert EKEYS after the existing FORTH vocabulary and before ROOT. When ALSO GRAPHICS places GRAPHICS first, its existing constants take precedence. After ONLY restricts the search order, ALSO EKEYS restores EKEYS explicitly. Register EKEYS in the builtin dictionary for use at startup and preserve its identity and search order in the new image format.

Include the [standard K-* constants and values measured in Gforth](gforth-p00-key-constants.tsv) in S01. A word of the same name in GRAPHICS alone does not establish standard EKEY support. Mapping existing names to the standard event representation is separate from the 380 missing names. The standard event versions of K-ENTER, K-TAB and similar words in P06c also belong to EKEYS. GRAPHICS values remain unchanged.

Like Gforth, EKEY returns ordinary characters as code points decoded from UTF-8. Keep KEY's byte input semantics. Connect `EKEY>CHAR`, `EKEY>XCHAR` and `EKEY>FKEY` to the same event representation, distinguishing ASCII, non-ASCII and special keys. Use the standard key values in the measurements above and the masks specified earlier.

## Behavior observed in block comparisons

In the designated Gforth environment, 19 measured cases covered the standard words and their effects on existing input words. Together with 44 basic word cases, all 63 cases matched expectations. USE selected a dedicated test file for block measurements. This was part of setting up the reference environment. The deferred word USE remains outside the implementation scope.

Gforth's BUFFER calls BLOCK internally and reads existing contents. The standard leaves initial contents unspecified. Sigma uses Gforth's retrieval behavior as the comparison baseline. FLUSH writes buffers back and marks them unassigned, leaving the heap allocation itself intact. LOAD of block 0 and BLOCK at or above the upper limit return -35. During block execution, SOURCE-ID is 2, the SOURCE length is 1024 and BLK is the executing block number. Restore the original input source and BLK after THROW.

LIST displays a header with the screen number and modification status, followed by line numbers 0–15 and 64 characters per line. Internal dirty state enables the same display without exposing Gforth's UPDATED? extension. As in Gforth, use `blocks.fb` as the default file and 32 buffers, mapping each block by its number modulo 32. BYE writes back modified buffers. Normal batch termination and normal exit from a SAVESYS executable follow the same shutdown path. Abnormal termination may lose unwritten changes.

## Agreed address relocation policy

The user chose automatic relocation for values stored with address-specific words and no relocation for raw cells saved with ordinary comma. Never convert a value automatically just because it falls within a plausible address range.

The new format records the storage location separately from the target. A storage location is the value field of a dictionary entry or a cell in logical memory. A target consists of a region and an offset within it. On append, compute the displacement of each region, place data and dictionary entries, then update the affected cells. Keep ordinary integers, the existing relocation of word IDs and relocation of logical memory addresses distinct.

Comparison cases cover an empty destination dictionary, a destination with existing words and data, appending the same image twice, several addresses referring to the same target, saving and loading again, and removal of a reference source or target by FORGET/MARKER. A control case saves the same number with ordinary comma and checks that its numeric value stays unchanged. Reject older formats safely with the existing InvalidImage error, without a compatibility loader.

The design in the next section defines implementation requirements for heap references, overwrites, partial writes, MOVE, invalid references and corrupt tables.

Additional memory operation comparisons showed that the generated manual listed the BUFFER% stack effect in reverse order. It was corrected to `-- alignment size` following the definition in `stuff.fs:730`. A total of 157 cases covering basic words, standard words, integers and memory were measured. All 62 memory cases also checked a final data stack depth of 0.

## Implementation requirements for the relocation table and loading

This design is specific to Sigma. It is independent of Gforth's raw memory image format.

- Replace the 3 existing magic values SIGIMG42/43/44 with SIGIMG45/46/47. Extend the header with relocation and heap object counts and the byte length of each section. Include the relocation table in the CRC. Reject old formats with InvalidImage.
- Each relocation record occupies 32 bytes. Store the storage region kind (u8), target region kind (u8), reserved zero (u16), dictionary entry ID (u32), storage offset (u64), target offset (u64) and cell width (u64) in little-endian order. Only width 8 is valid. Use storage offset 0 for dictionary entry value fields. Distinguish the fixed system area, dictionary data, heap and NULL. Never persist host pointers.
- `A,` registers a memory cell. ACONSTANT registers the value of a dictionary entry. AVARIABLE and AVALUE register their value cells. ADDR and ADDRESSABLE: expose a value's storage location. Saving the returned address with ordinary comma does not create a typed registration.
- Include only active heap blocks reachable from registered addresses, recording object number, size and contents. Place them as new blocks at the end of the destination's existing heap on append. Use an old-to-new block map to relocate interior offsets. Preserve NULL as 0 and fixed system addresses at their original locations. Exclude unused blocks, freed regions, input buffers, local frames and host resources as reference targets.
- On append, if a typed storage cell in the fixed system area overlaps an existing destination registration in whole or in part, reject the image with InvalidImage before applying changes. Preserve existing references (confirmed by the user on 2026-11-13).
- Explicitly register the internal pointer locations of existing built-in data structures that store addresses, such as dynamic strings. Never infer pointer types from raw numbers stored with ordinary VARIABLE and `!`. User code requiring automatic relocation must use address-specific storage words.
- A full-cell `!` or TO to a registered cell preserves the type and updates the value and target. A partial write marks the registration damaged. Reject SAVE until a full-cell update revalidates it. MOVE, CMOVE and `CMOVE>` copy the registration along with a complete registered cell. If the destination is an input area or local variable, copy only the value and create no registration (2026-12-31). Apply the same damage rule to partial cells. For overlapping copies, use the registrations in effect before copying. Ordinary comma creates no registration at the new storage location.
- If FREE, FORGET or MARKER removes the source of a reference, remove its registration. If the target disappears, invalidate any remaining registrations that point to it. Reusing a region at the same numeric address must never restore validity automatically. Reject SAVE with InvalidAddress if invalid references remain.
- Before loading, validate the CRC, section lengths and counts, reserved values, cell width, overlapping storage locations, dictionary entry IDs, storage and target bounds, and correspondence to active heap blocks. Check for overflow in size calculations. Keep the current dictionary unchanged until validation and capacity allocation succeed. Calculate the total heap space required for placement at the end before appending. Reject insufficient capacity with MemoryExhausted before append. Report corrupt tables as InvalidImage.

Comparison cases include data→data, data→heap, heap→data, heap→heap, NULL, the fixed system area, multiple references to one target, references into the middle of a region, append with existing data, appending twice, a full-cell overwrite, partial writes, overlapping MOVE, behavior after FREE and FORGET, corrupt tables and insufficient capacity. Compare values and aliasing across a save and verify that failures preserve the existing dictionary. Sigma's append design differs from Gforth's. Use this specification for expected results without requiring equality with Gforth machine addresses.

## Additional behavior choices and comparison environment

- For EKEY, treat a standalone Esc as an Esc character after the same 50 ms wait used by existing terminal input processing. Combine recognized escape sequences arriving within that interval into a single event. Fall back to ordinary characters for incomplete sequences without discarding input. This defines Sigma's public behavior independently of when Gforth classifies asynchronous input.
- `F*+` performs f64 fused multiply-add, rounding the product and sum once. Gforth permits platform-dependent fusion. For inputs that produce rounding differences, check this specification without requiring bitwise agreement with Gforth. NaN payloads may differ.
- Initialize the random seed from host time at startup. Use 0 on test hosts without a clock. After SEED!, reproduce identical results from the same seed and call sequence. These random numbers are unsuitable for cryptographic use.
- For editor support tests, set `EDITOR=true` in the process environment to avoid launching a real editor. Substitute NOOP for the interactive after-l in display tests. Separately test that FANCY-AFTER-L itself exits on newline input. Keep test substitutions separate from the actual public specification.
- WHEREG succeeded when reading a name from a real file. When invoked from a synthetic `-e` input source, the reference Gforth reported Invalid memory address. The recorded backtrace runs from `absolute-file?` in `kernel/paths.fs` through the sourceview display. Sigma must avoid opening nonexistent synthetic input sources as files and distinguish displayable locations from unavailable ones. Reproducing this Gforth failure is unnecessary.
- In the reference gforth-ditc, CATCH applied to division by 0 returned 0 for many integer words and -10 for UD/MOD. Sigma keeps its existing division-by-zero error -10. Hardware and Gforth check settings may vary across targets, but Sigma's behavior must remain defined. An invalid TO target produced -21 in this Gforth environment. Record the difference from Sigma's existing InvalidDefinition in the compatibility table.

## Name collisions and updates to existing documentation

User definitions with the same names as new builtins retain priority under existing redefinition and search order rules. Include `VARIABLE BLOCK` in tests and RND, DONE, BW and NT in examples in the P10 regression checks. Verify that user-defined RND calls never switch inadvertently to the Gforth-compatible RND that takes no arguments.

Retain the 2026-11-10 deferral in `DECISIONS.md` as history. Append the subsequent decisions to prioritize standard words, consider assembler support separately and drop compatibility with old images. During each implementation phase, update LOAD-DICTIONARY references in COMPATIBILITY, HELP, USER_MANUAL and examples, along with EKEYS search order and the saved format.

## Additional ownership and vocabulary rules

- S+, SAVE-MEM, SLURP-FID and `>STRING-EXECUTE` return storage that the caller must FREE. APPEND requires the first input string to reside on the heap. The caller owns the returned storage after reallocation.
- In Gforth, SH-GET returns a borrowed result held in sh$ and replaced by the next SH-GET. The caller must never FREE it. Copy it with SAVE-MEM or a similar word for longer use.
- SAVE-MEM-DICT, `MEM,`, `STRING,` and width-specific comma words extend dictionary data. Their storage lasts until dictionary space is discarded by FORGET, MARKER or similar operations. Do not use FREE on it.
- CAPSSEARCH, SAFE/STRING, SCAN-BACK, BASENAME, DIRNAME and similar words return slices of the original storage. Comparison cases confirmed that DIRNAME includes the trailing separator.
- Close handles returned by OPEN-DIR and OPEN-PIPE with CLOSE-DIR and CLOSE-PIPE respectively. INFILE-EXECUTE and OUTFILE-EXECUTE restore I/O destinations without closing borrowed handles. Following `kernel/input.fs:239-250`, EXECUTE-PARSING-FILE closes the supplied file at completion and restores the input source. READ-CSV field strings are borrowed for the duration of the callback.
- In stack effects, r denotes the floating-point stack, d/ud denote double cells, and R: denotes the return stack. For the XD family, verify the distinction between fixed 64-bit transfers and double-cell inputs and outputs using the definitions in `prim` and `stuff.fs` and actual measurements. In the designated source, `XD>S` is defined for 64-bit cells as an alias of `S>D`.

Generally, put additional words belonging to the traditional Forth vocabulary in FORTH and standard key constants including K-ENTER and K-TAB in EKEYS. Existing GRAPHICS words with the same names remain in GRAPHICS. Local syntax and compilation semantics follow their point of declaration. EKEYS supports standard keys whose names already exist with different meanings. It leaves the count of 380 missing names unchanged.

## Completion record after the second review

Claude Code Sonnet's second review concluded that P00 could be closed and identified no specific blocking defects. The initial review records an earlier stage of specification work. The original follow-up report is in `.work/p00-review/followup.txt`.

To address minor findings, the BUFFER specification states both the standard minimum requirements and the Gforth read behavior adopted by Sigma together. The strengthened test verifies that the first character of an existing file can be read. Counting records with csv.DictReader confirmed 470 cases. A count check was added to `run.py`. Quoted input fields contain newlines, so physical line counts cannot determine the number of cases.

Include only active heap blocks reached from registered dictionary and data addresses by following registered cells in the heap. A visited object table ensures that cycles and shared references are captured only once. Exclude unreachable blocks and relocation records found only inside them to avoid adding unowned storage to the destination. Never infer reachability from numbers saved only with ordinary comma or an untyped `!`.

Valid block numbers start at 0 for BLOCK/BUFFER and at 1 for LOAD, with an exclusive upper bound of 0x200000 in both cases. Add RuntimeError.InvalidBlockNumber for invalid numbers and map it to exception -35. Negative numbers interpreted as unsigned also fall outside the range. Use existing errno/ior conversion for block I/O failures.

P00 finalizes the implementation specification and comparison baseline. Implementing new words, saving and loading the new format, and testing on Windows and Linux remain completion criteria for the respective implementation phases and P10.

### Existing rules clarified in the P03 review (2026-11-13)

- The default registration limit remains 2,048 across the entire VM. Large string arrays share this limit. A moving RESIZE transfers registrations directly without temporarily doubling them through duplication.
- Moving unregistered bytes with MOVE over a complete existing typed cell preserves the destination's explicit type and rechecks the value, as a complete `!` would. This never infers a new type from an unregistered source.
- Reject explicit registrations containing invalid values at save time. Keep registration-time acceptance rules unchanged. LOAD-DICTIONARY checks every entry in the existing table it retains. SAVE checks only reachable entries.
- An allocation of size 0 reserves an ownable region of at least 1 cell and permits explicit registration of its returned address.
- Raw heap addresses have no guarantee of validity across SAVE or SAVESYS. Avoid scanning raw cells to guess addresses or reverting to a save mechanism requiring fixed original addresses.

### XC@+? empty input (user confirmation, 2026-11-13)

XC@+? shares Sigma X@+/STRING decoding. For an empty valid span, it reads no memory, returns U+FFFD, advances one byte and returns remaining length -1. This retains existing Sigma behavior and intentionally differs from designated Gforth code point 0. Input validation and extra output capacity are checked before operands are consumed.
