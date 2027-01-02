# P03 memory and data layout implementation record

English · [日本語](P03_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-13. Implementation and validation covered the 44 words of P03a (560), the 15 words, type and lifetime tracking, and new-format save, restore and append operations of P03b (561), and the 6 words of P03c (562). The historical notes below preserve temporary limitations. The next section takes precedence for the integrated state.

## Integrated state (630, pushed as bcf625f)

Public SAVE/SAVESYS, State.encodeImage/restoreImage/restoreFreshImage/appendImage and LOAD-DICTIONARY use SIGIMG45/46/47. They reject SIGIMG44 and earlier. Explicit registrations and reachable heap objects survive, and appending twice creates separate heaps. The temporary blanket rejection of typed references has been removed.

Buffer allocation and encoding finish before opening the destination. For compatibility, saving still discards Tcl messages, after rejecting any typed references into buffers they own. Ordinary restore keeps block buffers. Fresh restore skips unnecessary zeroing of all memory.

Internal image_append appends bytes directly. Public State.appendImage appends from a State restored by the host. Regression tests cover both. Standard and all-feature-groups-disabled zig build test runs and the standard build succeeded. Tasks 630/628/626/624/620/617 and P03b parent 561 were closed with automatic progress. CLI tests verified new-format saving, appending twice, rejection of old formats and preservation of existing files when SAVE/SAVESYS encounter corrupt references.

Logs are .zig-cache/p03b-public-test.log, p03b-public-minimal.log and p03b-public-build.log. CLI results and Gforth comparisons are under .work/p03b-public-check/. Comparisons with the designated Gforth passed for 1,376 P03a cases, 288 layout cases and 18 address cases. Windows and Linux hardware checks followed separately under 607.


## P03a widths and stack representations

src/core/words_width.zig adds 44 words at the end of the existing built-in enum to preserve its values. Byte-count operations such as `FLOAT`, `FLOAT/`, `DFLOAT/` and `SFLOAT/` work with float disabled.

|Words|Behavior|
|---|---|
|/W /L /X FLOAT|Return byte counts 2 / 4 / 8 / 8.|
|CELL/ FLOAT/ DFLOAT/ SFLOAT/|Divide by 8 / 8 / 8 / 4 with rounding toward negative infinity. This matches arithmetic right shift even for negative inputs.|
|CHAR-|Subtract one byte with cell-width wraparound.|
|C>S W>S L>S X>S|Sign-extend the low 8 / 16 / 32 / 64 bits to a cell.|
|W@ L@ X@ / W! L! X!|Use 16 / 32 / 64 bits. Loads zero-extend and stores use only the low bits.|
|XD@ XD!|The memory width is **64 bits (8 bytes)**. XD@ zero-extends to two cells. XD! stores only the low 64 bits of its two-cell input.|
|XD>S|**One input cell and two output cells.** Sign-extend a 64-bit cell like S>D. The user accepted the recommendation to follow observed behavior on the designated 64-bit Gforth.|
|WBE LBE XBE XDBE|Reverse the bytes in the low 16 / 32 / 64 / 64 bits. XDBE consumes a double-cell input and zero-extends the reversed 64-bit result.|
|WLE LLE XLE XDLE|Identity operations because Sigma logical memory is always little-endian. XDLE retains the double-cell value.|
|TH TH@ TH!|Compute an address, load a cell or store a cell at base + index*8. Address arithmetic wraps at cell width. Memory access checks bounds.|
|!@ +!@|Return the previous cell and replace it or add with wraparound. These operations provide no concurrency atomicity.|

Gforth's xd/ud types in the XD family do not imply a 128-bit memory width. On the designated Gforth, XD! left the byte eight bytes ahead unchanged, XD@ returned a zero high cell and XD>S sign-extended the top cell.

Stores check the entire range first. Unaligned accesses are valid. Logical address 0 works as it does with Sigma's @. Sigma does not emulate Gforth's -9 for a host NULL access. Negative addresses and accesses spanning the end of memory give InvalidAddress (-9).

## Alignment

W/L/X align to 2/4/8 bytes and MAXALIGNED to 8. *ALIGNED rounds up to a specified nonzero power of two. *ALIGN aligns HERE. Zero and non-powers of two give ResultOutOfRange (-11).

ALIGNED-family calculations wrap at 64 bits and defer validity checks to memory access. ALIGN-family words preflight the entire increment with reserveData and leave HERE intact on capacity failure. Padding bytes have no initialization guarantee.

## Validation

- src/tests/p03a_test.zig covers unaligned access, raw byte order, truncated stores, zero/sign extension, adjacent bytes, negative addresses, exact-end and one-byte-overrun cases, prevention of partial stores, alignment and insufficient space, exchange and indexing, stack underflow, compilation, dictionary restore and append.
- verify-p03a.py found agreement between Sigma and the designated Gforth in all 1,376 cases, including 44 saved examples and 1,332 boundary, compilation and other cases. The reference implementation was never given invalid host pointers.
- zig build test passed in standard and all-feature-groups-disabled configurations. Logs are .zig-cache/p03a-test.log and p03a-minimal.log.

```sh
ZIG_GLOBAL_CACHE_DIR="$PWD/.zig-global-cache" zig build test --cache-dir .zig-cache
ZIG_GLOBAL_CACHE_DIR="$PWD/.zig-global-cache" zig build test \
  -Dfloat=false -Dgraphics=false -Daudio=false -Dfiles=false \
  -Dimage=false -Dhelp=false -Dtools=false -Ddebug=false --cache-dir .zig-cache
ZIG_GLOBAL_CACHE_DIR="$PWD/.zig-global-cache" zig build --cache-dir .zig-cache
python3 tests/scripts/verify-p03a.py zig-out/bin/sigma --gforth-build .work/gforth-audit/gforth-build --report .work/p03a-check/results.json
```

The reference was the same working Gforth 1.0.1 arm64 as P00. Omitting --gforth-build checks only Sigma. No GPL code was reused. Windows/Linux checks were assigned to 607 in a separate environment. This step involved no version bump or packaging.

## P03b data layout foundations (12 words, child 615)

The implementation is in src/core/words_data.zig. Parent 561 was still open at this point. Child 616 added A,/ACONSTANT/AVARIABLE and tracking as described below.

|Word|Specification|
|---|---|
|W, / L, / X,|Store the low 16/32/64 bits at HERE in little-endian order without automatic alignment. Reserve the entire width first.|
|XD,|Consume a double-cell input and store only its low 64 bits in 8 bytes. By comparison, 2, stores 16 bytes.|
|WFIELD: / LFIELD: / XFIELD:|Align the offset to 2/4/8 bytes and add width 2/4/8. The defined word adds the field offset to the input address.|
|2FIELD:|An 8-byte-aligned field of size 16.|
|MAXALIGN|Align HERE to 8 bytes and preserve it on capacity failure.|
|MEM,|Reserve the requested bytes at HERE and copy with overlap handling and no automatic alignment.|
|SAVE-MEM-DICT|Allocate and copy as with MEM, then return the new address and length.|
|->HERE|Set HERE within existing data space. Outside it, raise MemoryExhausted. Keep dictionary entries.|

Width-specific comma words, MEM,/SAVE-MEM-DICT and ->HERE check input count, bounds and capacity before changing state. Failure preserves HERE and inputs. Failures before the write also preserve stored data. Raw copied cells carry no inferred address type. Tests verified that field offsets survive restore and append and that raw numbers stored by X, do not relocate automatically.

Do not use ->HERE to reclaim storage used by named words. Use FORGET/MARKER for that purpose. Child 616 connected typed-reference lifetime tracking.

Standard and all-feature-groups-disabled zig build test runs passed. src/tests/p03b_data_test.zig checked storage order, capacity failure, preserved inputs, overlapping copies, fields, dictionary restore and append. verify-p03b-data.py passed with Sigma and the designated Gforth in all 288 cases (12 basic and 276 boundary, compilation and other cases).

```sh
python3 tests/scripts/verify-p03b-data.py zig-out/bin/sigma --gforth-build .work/gforth-audit/gforth-build --report .work/p03b-data-check/results.json
```

Logs are .zig-cache/p03b-data-test.log and p03b-data-minimal.log. JSON is under .work/p03b-data-check/. P03a was pushed as 737b660 and the 12 data layout words as ad34fef.

## P03b typed address registration and lifetime tracking (3 words, child 616)

src/core/address_registry.zig never infers a type from a raw number.

- `A, ( addr -- )` stores eight bytes at HERE and explicitly registers the cell as an address.
- `ACONSTANT ( addr "name" -- )` registers the value of the constant's dictionary entry.
- `AVARIABLE ( "name" -- )` creates a zero-initialized eight-byte variable and registers its value cell. The existing defining mechanism reads the name and supports multiple lines and compiled defining words.

The per-VM registry holds up to 2,048 records. It distinguishes storage location (memory or dictionary entry), value, target region and status (valid, partially corrupt or invalid). This runtime table is separate from P00's 32-byte disk records. A full table raises MemoryExhausted. A, and MOVE, among others, check capacity before changing data and never discard type information to continue.

References distinguish NULL, fixed system regions, dictionary data and live heap allocations. References to input buffers, local frames or out-of-bounds memory are invalid. A reference to HERE can be registered before the next allocation. A valid registration also requires storage in a persistent region.

Full-cell writes with !, X!, XD!, F!/DF! and similar words preserve the type of an existing typed cell and revalidate its value. Any partial write marks the cell corrupt even if it writes identical bytes. A full-cell update repairs it. Ordinary comma operations create untyped cells. COPY propagates only explicit registrations.

MOVE/CMOVE/CMOVE> retain a snapshot of registrations before copying and duplicate types for whole registered cells. Copying part of a cell or a corrupt source never produces a valid reference. Overlapping CMOVE also marks a cell corrupt if its actual value differs from the original registered value. Validation rejects overlapping storage cells. Copies without registrations avoid the large temporary buffer.

FREE and shrinking RESIZE remove registrations for discarded locations and invalidate remaining references to discarded targets. Reusing an address does not revive an invalid reference. After a moving RESIZE, the caller must write the returned address back into the typed cell. Tracking covers FORGET/MARKER, negative ALLOT, ->HERE and rollback after compilation failure.

The registry receives notifications from memory and width-specific accessors, strings, partial character and floating-point stores, ACCEPT, file reads, formatting and other writes. Checks also detect mismatches between cached values and actual cells.

### Temporary persistence restriction

**Before integration with the new format, any registered typed address temporarily prevented dictionary SAVE/SAVESYS/LOAD-DICTIONARY and direct encode/restore/append.** Valid registrations gave InvalidImage (-264). Partially corrupt references and references to freed storage gave InvalidAddress (-9). Existing dictionaries without type information retained their save and restore behavior.

The Forth save and load paths checked before host processing, Tcl resource release or file changes. CLI checks confirmed that SAVE/SAVESYS preserved existing files. Until 617 introduced new-format validation and saving, the old format could not silently drop type information.

### Validation

- The 11 regressions in src/tests/p03b_address_test.zig cover explicit types versus raw cells, partial corruption and repair, overlapping and directional copies, address reuse after release, shrinking, MARKER/HERE rollback, cleanup of failed definitions, failure before mutation on exhaustion, non-revival of types copied to unallocated regions, rejection of legacy saves, and multiline and compiled defining words.
- verify-p03b-address.py matched the designated Gforth in 18 cases (3 basic and 15 execution, definition and copy cases). The Zig regressions and CLI covered Sigma-specific types, lifetimes and persistence.
- Standard and all-feature-groups-disabled zig build test runs passed. The current executable also passed the 1,376 P03a and 288 data layout cases again.
- CLI checks confirmed -264 for SAVE/SAVESYS, -9 for SAVE with partial corruption and preservation of existing files.

```sh
python3 tests/scripts/verify-p03b-address.py zig-out/bin/sigma --gforth-build .work/gforth-audit/gforth-build --report .work/p03b-address-check/results.json
```

The logs are .zig-cache/p03b-address-test.log and p03b-address-minimal.log. JSON is under .work/p03b-address-check/ including legacy-guard.json. Child 616 was pushed as 16862f1.

## P03b new-format codec and structural validation (child 618)

src/core/image_format.zig gained readers and writers for SIGIMG45/46/47 and a structural parser that leaves State intact. See the [format record](../spec/IMAGE_FORMAT45.md). The codec handles a 112-byte header, 32-byte relocations, 24-byte heap object headers and CRC. It zeroes Word/Op padding and checks native ABI sizes, layout and byte order.

It checks lengths, counts, reserved regions, enum values, ranges, overlapping cells, matching reference values and heap reachability through explicit registrations. Rooted cycles are valid. Isolated objects are rejected. Raw numbers never imply types.

The 10 tests in src/tests/image_format_test.zig covered three magic values, corrupt headers, records and code, boundary references, cycles, duplicates, canonical bytes and 128 bit mutations. Standard and all-feature-groups-disabled zig build test runs passed. Logs are .zig-cache/p03b-format-test.log and p03b-format-minimal.log. freestanding_check covered compilation only. Windows and Linux hardware checks were separate.

This component borrows its input and Workspace without installing a dictionary. Tasks 619/620 handle comparison against the built-in list, collection from State, capacity allocation, saving, restoration and appending. Public SAVE/LOAD still used SIGIMG42/43/44 with temporary rejection of typed registrations. Child 618 was pushed as b01ec43.

## P03b reachable heap collection (621 under 619)

src/core/image_graph.zig gained a collector driven by explicit registrations. Without changing State, it traces heap registrations from system, data and user constant roots. It deduplicates shared objects and cycles and sorts by original payload address. Result objects borrow their contents from State.memory. Leave State unchanged while consuming them. The collector converts relocations to the format from 618.

The collector skips unreachable blocks, raw numbers and registrations in isolated regions, including damaged registrations. For collected records, it checks actual values, lifetimes, ranges and overlap. Factoring out address_registry.validateRecord preserved the existing check of all records.

Three tests in src/tests/image_graph_test.zig covered rooted cycles, sharing, interior pointers, exclusion of isolated corrupt registrations and raw cells, NULL/fixed/data/constant roots, rejection of freed, partially corrupt and input-region references, and preservation of State. Standard and all-feature-groups-disabled zig build test runs passed. Logs are .zig-cache/p03b-graph-test.log and p03b-graph-minimal.log. The collector was pushed as 753f259.

Task 619 was split into collection (621) and integration with internal pointer creation and updates (622). Task 622 added automatic registration for dynamic strings and checks for exclusions as described below. SAVE/LOAD integration came later.

## P03b internal pointer registration (622 under 619)

Dynamic string operations $!/$INIT and setStringLength (the common path for growth, insertion, concatenation and file reads) explicitly register the owning cell. String arrays register both the outer owner and each initialized element's owner. A moving RESIZE uses existing type copying and repairs the reference by updating the owner. Existing lifetime tracking removes registrations on FREE and shrinkage.

In words_tools.zig the REPLACES list registers its fixed root and each node's next pointer. Temporary string slots for $SUBSTITUTE/$UNESCAPE and similar words are registered too. Check registry capacity for new owners and REPLACES before heap allocation.

The review covered heapAllocate/heapResize call sites. Interpreted S" in text_input.zig and allocations in words_defining.zig/words_memory.zig return raw addresses and create no automatic roots. Host execution state within State owns Tcl receive buffers. They remain unregistered and are excluded if unreachable. Temporary owners in input and local regions are also excluded from persistence. Never infer a pointer from a host number. Explicit user registrations pointing into excluded regions fail before saving.

Four regressions in src/tests/internal_pointer_test.zig cover string movement, replacement and release, array movement, shrinking and release, input owner exclusion, local and out-of-range address classification, failure before allocation when the registry is full, replacement list updates and temporary slot reachability. Standard and all-feature-groups-disabled zig build test runs passed. Logs are .zig-cache/p03b-internal-test.log and p03b-internal-minimal.log. Task 622 and parent 619 were closed with automatic progress. Task 622 was pushed as 5bf62a3.

The extra typed registrations temporarily prevented saving dynamic strings and replacement lists in the old format. Two existing round-trip regressions switched to checking rejection and retention of runtime contents. Task 620 would restore round-trip checks in the new format. Raw heap strings kept the legacy memory-section tests working. Public SAVE/LOAD integration remained with 620.

## P03b encoding State into the new format (623 under 620)

src/core/image_encoder.zig adds measure/encode and caller-provided Workspace. Collect the reachable graph to compute the exact length. Reject short output buffers before modifying bytes. Collection checks for damaged typed references. Write Word/Op using the normalized writer from 618. Convert inlining, call_colon and primitive specializations back to call/branch/call_builtin for storage. Leave running code intact.

Add the relocation table and reachable heap to names, system memory, live data and the source table. Append a CRC and check the result with the structural parser. State and output require separate storage. The graph in the Workspace used by measure borrows State.memory. Each encode collects the graph again.

Three regressions in src/tests/image_encoder_test.zig covered real State definitions, dynamic strings, address constants, deterministic output, preservation of running code and short output buffers, rejection of corrupt references, shared cycles, interior pointers, exclusion of isolated blocks and the three magic values. Standard and all-feature-groups-disabled zig build test runs passed. Logs are .zig-cache/p03b-encoder-test.log and p03b-encoder-minimal.log. Task 623 was closed with automatic progress and pushed as 033e335.

Public SAVE/LOAD and State.encodeImage still used the old implementation. This stage established no new-format restore capability. Temporary rejection remained in place until 624 integrated built-in checks, capacity allocation, restore, append and host saving. Tasks 620 and parents 617/561/546 remained open.

## P03b full restore preflight without mutation (625 under 624)

src/core/image_restore_plan.zig adds prepare and a caller-provided Plan. After structural parsing, compare memory configuration m/l, built-in count, kind and builtin numbers with the target State. Check capacity for names, words and code. Compute user name positions while retaining the target build's built-in names under the existing policy.

Plan a compact layout starting at the beginning of the target heap. Compute each object's new address, heap_top and new storage locations and target values of typed cells. Preserve interior pointers and cycles and resolve NULL, fixed and data references under their respective rules. Leave target registrations and resources untouched.

Plan borrows the input and its own Workspace. Do not copy it. Use it only after prepare succeeds, keep the target State unchanged until application and discard the contents on failure.

Two regressions in src/tests/image_restore_plan_test.zig checked heap layout after dropping an isolated prefix, new addresses for interior pointers and cycles, rejection of built-in mismatches, bad CRCs and insufficient name space, and preservation of the target dictionary, HERE and stack. Standard and all-feature-groups-disabled zig build test runs passed. Logs are .zig-cache/p03b-restore-plan-test.log and p03b-restore-plan-minimal.log. Task 625 was closed with automatic progress and pushed as 8bbdb29.

This step covered validation and layout planning only. Task 626 would apply the plan, append images and integrate the public paths. SAVE/LOAD still used the earlier implementation and the temporary rejection of typed registrations remained in effect.

## P03b applying full restore in the new format (627 under 626)

src/core/image_restore.zig adds restore for the new format. Once prepare succeeds, apply the dictionary, code, names and saved memory and construct management headers and payloads in the compacted heap. Write reference values to the new locations in the plan and restore typed registrations. The private application step leaves no fallible work after validation.

Remove the target's previous registrations and rebuild word indexes, code specializations, inlining, debug locations, stacks and other runtime state as in the previous full restore. Preserve block buffers and host bookkeeping. Release graphics image resources and old Tcl heap references. Allocate the input image separately from State storage.

Three regressions in src/tests/image_restore_typed_test.zig covered round trips of dynamic strings, string arrays, address constants and executable code, updates after restore, another save and restore, compacted cycles and interior references, preservation of typed dictionaries and stacks on corruption, system-rooted substitution lists, temporary strings and block buffer retention. Standard and all-feature-groups-disabled zig build test runs passed. Logs are .zig-cache/p03b-typed-restore-test.log and p03b-typed-restore-minimal.log. Task 627 was closed with automatic progress and pushed as 649ec19.

This internal restore was called directly. State.restoreImage and public SAVE/LOAD still followed the old path. Task 628 would integrate append and public entry points and switch the two temporary rejection tests back to new-format round trips.

## P03b planning an append without mutation (629 under 628)

src/core/image_append_plan.zig adds prepare. Reuse full restore's structural and built-in checks and check destination capacity for words, code, names, data, registrations, word lists and the heap tail. Map registered word values to appended word IDs, data storage and references to appended data, and heap storage and references to new blocks at the destination heap tail. Never reuse existing free blocks.

The user chose InvalidImage for full or partial overlap of an incoming fixed system cell with existing typed registrations. Preserve existing references. Planning may use unregistered locations. The P00 specification now records this rule.

Two regressions in src/tests/image_append_plan_test.zig checked new word, data and heap addresses, preservation of the existing dictionary, HERE, heap and stack, and rejection of system registration conflicts and insufficient tail capacity before mutation. Plan borrows input and its own Workspace. Do not copy it. Modifying the target State after success invalidates the plan. Standard and all-feature-groups-disabled zig build test runs passed. Logs are .zig-cache/p03b-append-plan-test.log and p03b-append-plan-minimal.log. Task 629 was closed with automatic progress and pushed as bcf4459.

Task 630 would apply the append and connect public save and load. Parents 628/626/624/620/617/561 remained open pending application of words, code, source files and word lists, double append of the same image, resaving and validation before opening files. Public entry points still used the old implementation.

## P03b transforming appended words and code (630 in progress)

image_append_plan.zig adds relocatedWord/relocatedOperation/relocatedWordlist. The plan maps new name locations, HERE at definition start, word IDs, colon/DOES code ranges, branch targets, dictionary addresses of strings and user word lists. Address constants use explicitly registered relocation values. Do not guess at relocation for raw constants or numeric literals. Built-in IDs stay fixed. Reject out-of-range word and Op indexes.

One new regression in image_append_plan_test.zig and two existing regressions covered append layout, conflicts, insufficient capacity and word/code transformation. The subsequent source-table merge would map source_file separately. MARKER information, DEFER actions and library load state still awaited integration.

Standard and all-feature-groups-disabled zig build test runs passed. Logs are .zig-cache/p03b-append-transform-test.log and p03b-append-transform-minimal.log. Task 630 remained open with automatic progress. Applying changes and switching public SAVE/LOAD remained pending. Word and code transformation was pushed as 8a24e1c.

## P03b applying a new-format append (630 in progress)

src/core/image_append.zig adds append. Once planning succeeds without mutation, apply new data, heap objects, words, code, names and typed registrations. Retain the existing heap and allocate appended objects at the end. Use the transformed words and code and rebuild the word index and runtime specializations.

Compute the source file mapping in advance. Reuse existing names and place new names in free entries. When the table fills, keep allowing dictionary append with source location ID 0 as before. Merge loaded flags, remap DEFER actions and MARKER load history and word lists, and retain graphics, audio, GUI and game library state under the existing recognition rules.

Three regressions in image_append_typed_test.zig covered independent heaps after two appends, execution with strings, constants and code, resaving and restoration, source locations, DEFER, MARKER, preservation of dictionary and stack on corruption and prevention of duplicate graphics vocabulary registration. Standard and all-feature-groups-disabled zig build test runs passed. Logs are .zig-cache/p03b-typed-append-test.log and p03b-typed-append-minimal.log. The application step had yet to be committed at this point.

Task 630 remained open. Internal append supported the new format while public State.appendImage/SAVE/LOAD retained the old implementation. Next steps were switching public entry points, reserving the required capacity, preflight before opening host files, rejecting old formats and updating existing regressions. Parent tasks remained open.

## Subsequent P03b / P03c work

Child 617 depended on 616 for new images, append and preflight checks. The existing formats were SIGIMG42/43/44. Task 618 implemented the structural codec. The plan assigned reachable heap collection and internal pointer registration to 619 and integration with save, restore and append to 620.

Task 617 explicitly registers existing internal pointers such as dynamic strings and checks exclusions for host resources, input and locals at save time. At this stage requireLegacyImage in words_system.zig and dictionary_image.zig enforced temporary rejection. When switching to typed images, verify validation and capacity allocation before opening the file, including the ordering with Tcl resource release.

Keep parent 561 open until tests cover appending with and without existing data, appending one image twice, resaving, NULL/fixed/data/heap cross-references, corrupt tables, insufficient capacity, partial writes, MOVE, FREE and FORGET/MARKER together. Work on P03c (562) had yet to start.

## P03c heap and growable buffers (562, 6 words)

src/core/words_buffers.zig adds six words at the end to preserve existing built-in IDs. Gforth served only as a behavioral reference. No implementation code was reused.

|Word|Stack effect and behavior|
|---|---|
|SAVE-MEM|( addr1 u -- addr2 u ) Copy into new heap storage. The caller must FREE the result.|
|EXTEND-MEM|( addr1 u1 u -- addr addr2 u2 ) Grow by u. addr=addr2+u1 and u2=u1+u. Use the returned address because storage may move.|
|FREE-MEM-VAR|( descriptor -- ) Free the region described by the first two cells (length and address) and zero both. A NULL address leaves both unchanged.|
|BUFFER%|( -- alignment size ) Return 8 and 24.|
|INIT-BUFFER|( descriptor -- ) Zero a new three-cell descriptor and register its address cell explicitly. This does not free existing storage.|
|ADJUST-BUFFER|( u descriptor -- ) Set length. Reallocate only when capacity is exceeded. Shrinking retains address and capacity.|

BUFFER% stores length, address and capacity in that order. Temporary input and local descriptors do not serve as persistence roots. INIT-BUFFER and ADJUST-BUFFER explicitly register the address cell to track movement, saving and restoration. SAVE-MEM copies the type of every complete registered cell. EXTEND-MEM does not automatically update the external owner with the returned address. FREE-MEM-VAR leaves capacity unchanged, so use INIT-BUFFER before reusing a three-cell buffer.

Checks cover length overflow, heap exhaustion, invalid ranges and a full registry. Keep inputs until success. Reallocation failure preserves the original region and descriptor. Allocation and release failures THROW the same IOR values as the existing ALLOCATE family.

Six regressions in p03c_test.zig checked copies and growth, forced relocation, shrinking, save and restore, input preservation at limits and on real heap exhaustion, release with NULL and invalid addresses, release of typed copies and unchanged state with a full registry. Standard and all-feature-groups-disabled zig build test runs and the standard build passed. All 60 verify-p03c.py cases matched the designated Gforth.

Logs are .zig-cache/p03c-test.log, p03c-minimal.log and p03c-build.log. Comparison results are in .work/p03c-check/results.json. P03c was pushed as 98be4f8. This step did not include Windows or Linux checks.

## P03 Claude Code review

P03c was pushed as 98be4f8, then Claude Code reviewed all P03 changes. Findings were corrected and the final read-only review found no new concrete defect. See [P03 review](../reviews/P03_REVIEW.md). Ten review regressions, normal/minimal tests, the normal build, 1,742 designated-Gforth comparison cases and targeted CLI checks passed. Review fixes were committed/pushed as a6ab243; task 631 is complete with auto progress.
