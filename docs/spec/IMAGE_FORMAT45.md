# SIGIMG45/46/47 structural codec

English · [日本語](IMAGE_FORMAT45.ja.md) · [Index](README.md)

2026-11-13. P03b uses this format for public SAVE, SAVESYS, restore and append operations. See the [P00 specification](GFORTH_P00_SPEC.md) and [P03 implementation notes](../development/P03_IMPLEMENTATION.md). The codec resides in `image_format.zig`, encoding in `image_encoder.zig`, full restoration in `image_restore.zig` and placement planning for append in `image_append_plan.zig`. The codec rejects SIGIMG44 and earlier formats.

The file contains a header followed by the Word array, Op array, names, logical memory, relocation table, heap object sequence and CRC32, in that order. Framing integers are little-endian. Only Word and Op use the native ABI. The writer zeros their padding.

| Offset | Bytes | Contents |
|---|---:|---|
| 0 | 8 | SIGIMG45 (normal) / 46 (graphics) / 47 (audio) |
| 8/12/16/20 | 4 each | Word count, Op count, HERE, names length |
| 24/28 | 4 each | Memory configuration m/l |
| 32 | 2 | Header length 112 |
| 34/35 | 1 each | Cell width 8, ABI byte order (1 LE / 2 BE) |
| 36 | 4 | Reserved, 0 |
| 40/44 | 4 each | Relocation count, object count |
| 48/56/64/72/80/88 | 8 each | Section lengths for Words, Ops, names, memory, relocations and heap |
| 96 | 4 | Builtin count |
| 100/102 | 2 each | Sizes of Word and Op |
| 104 | 8 | ABI layout signature |

The ABI layout signature uses FNV-1a to combine the sizes and alignments of Word and Op, the offset and size of every field in Word, the offsets of kind and value in Op, and the field names and tag values of WordKind, OpKind and Builtin. It checks the native layout. The signature alone cannot guarantee compatible builtin semantics or IDs. The loader must check the builtin list.

The memory section holds the fixed system area, the data from data_start to HERE, the source file table and load flags. It excludes the full heap.

Each relocation record occupies 32 bytes. Offset 0 holds the storage region as u8 (system=1/data=2/heap=3/word=4), 1 the target region as u8 (NULL=0/system=1/data=2/heap=3), 2 a reserved u16=0, 4 the u32 word ID, 8 the u64 storage position, 16 the u64 target position, and 24 the u64 cell width of 8. Storage outside word requires word ID 0. For word, the storage position is 0 and only the value field of a user constant is eligible. System positions are logical addresses. Data positions are relative to data_start, and heap positions to m at save time. NULL requires target position 0. A system target at 0 is invalid.

Each heap item has a 24-byte header followed by its payload. Offset 0 holds a sequential u32 ID, 4 a reserved u32=0, 8 the u64 payload offset from m at save time, and 16 the u64 size. Size and position must be aligned to 8 bytes. Regions including the original 16-byte management headers must appear in ascending order without overlap and fit within heap_top at save time. The limits are 2,048 relocations and 2,048 objects.

The last 4 bytes hold the CRC32 of all preceding bytes. The parser checks section length consistency, overflow, ABI, enum values, word/code/data bounds, reserved areas, duplicate relocations and agreement with the actual values. It follows only explicitly registered references and accepts only objects reachable from a non-heap root. Rooted cycles are valid. Isolated cycles are invalid. The parser never guesses which raw cells are addresses.

`parse` borrows its input and the caller's Workspace, leaving State unchanged. The returned View depends on the lifetime of both. Structural validation alone does not restore an executable dictionary. Task 621 under 619 added collection of reachable heap objects from State to `image_graph.zig`. Task 622 connected internal pointer creation and updates. Tasks 620–630 integrated capacity allocation, builtin checks, saving, restoring and appending into the public paths.

The ABI signature includes the complete builtin enum. Adding builtin tags may invalidate older files using the same magic. Startup builtin count and tag matching are also strict. Stable execution-token numbers alone do not guarantee acceptance across implementation revisions.

A string_value WordKind has an eight-byte data-space owner field. Its memory relocation is mandatory. A non-NULL pointer must name the start of a reachable heap payload whose first eight bytes contain a length no larger than the remaining payload. This validates known ownership without guessing pointer types from raw cells.

Macro words use the fixed case-sensitive namespace ID 255, distinct from regular wordlists 1 through wordlist_count (at most 64). Word and vocabulary validation permits that fixed ID. Both append paths preserve it. REPLACES now uses string_value data owners as roots in place of a fixed system replacement-list head. Private in-progress capture buffers and capture targets are never persisted. Older builtin tables and ABI signatures remain incompatible even with the same image magic.

P07a adds the Word compile_only boolean to the serialized fields and ABI layout signature. The byte must be 0 or 1 before decoding a Word. Full restore and both append routes retain user restrictions. Earlier builtin and Word ABI signatures are rejected even though the framing magic remains SIGIMG45/46/47.

P07b adds Word.quotation for nested anonymous compiler entries. The byte must be 0 or 1 and may be true only for unnamed colon words. The field and new helpers change the ABI signature. Completed bodies and macros persist. Image graph collection rejects active quotation and postponing state. Full restore resets that state. Earlier ABIs remain unsupported under the same framing magic.

P07c adds eleven loop operation tags and eighteen builtin tags. DONE marks bit 32 on an entry's exit target. Validation permits the known flag and an in-range code destination. Append relocates the destination while retaining the flag. Inlining, lint and SEE understand the marker. Runtime Loop mode, stride and cleanup fields are omitted from the image. OpKind and Builtin changes invalidate earlier ABIs under the same framing magic.

## P07d forward references

P07d adds WordKind.forward. A value of -1 means unresolved. Any other value is the ID of a user-defined colon word in the same wordlist. Restore validates the range, kind and wordlist before any lookahead reads an unchecked record as a typed value. Dictionary append relocates positive target IDs. FORGET returns references to a forgotten target to the unresolved state. Adding 8 Builtins and a WordKind changes the ABI signature. The SIGIMG45/46/47 framing remains unchanged, but images from the earlier ABI must be recreated.

## P08a vocabulary policy

System addresses 0x0d70 and 0x0d78 hold 64-bit masks for case sensitivity and TABLE warning suppression (bit=wid-1). The fixed Forth/Root/EKEYS bits are 0. Macros remains separate. Before restoring, the loader rejects bits for unassigned or fixed vocabularies and a silent setting without a case setting. Both dictionary append paths relocate bits according to user vocabulary IDs and preserve destination settings. Word.value in vocabulary definitions is relocated as before. The loader never guesses which ordinary cells or constants contain raw wids to convert. A pending NEXTNAME name is runtime state. It is omitted from the image and cleared on full restore. The 23 added Builtins and Root entries change the ABI and builtin count. Framing remains SIGIMG45/46/47, and the loader rejects the older ABI. See [validation](../development/P08_IMPLEMENTATION.md).

## P08b values and deferred words

AVALUE adds the VALUE storage cell to the existing typed memory registry. The registry tracks data and heap references and roots. Full-cell writes update the tracking information. Broken or invalidated references are rejected before saving. ADDR uses a typed xt and `>BODY`. Locals use local_address. Neither adds speculative relocation of raw addresses. Execution tokens captured by PRESERVE and DEFER actions from completed `:IS` definitions use existing word ID relocation. An uninitialized -1 remains a raw literal. An incomplete `:IS` prevents saving and importing. Protection nodes of an active WRAP-XT are omitted from the image. Live scopes are invalidated before applying a successful full restore and remain intact on prevalidation failure. The Word and Op layouts and framing are unchanged. The 7 additional Builtins change the ABI and builtin count, so images from the earlier ABI must be recreated. See the [implementation notes](../development/P08_IMPLEMENTATION.md).

## P08 review corrections

Advance the runtime dictionary generation only when applying a successful full restore. This prevents restoration of a temporary CURRENT from overwriting the new setting with a stale wid. Failed prevalidation leaves the generation unchanged. MAP-VOCS and WRAP-XT guards monitor the lifetime of the target word and captured action. Neither the guards nor the generation value persist. If a library fails, roll back the allocation count and case/TABLE masks to the same point. There are no further changes to Word, Op, dictionary entries or the wire ABI. See the [review](../reviews/P08_REVIEW.md).

## P09a exception records

The P09a builtin additions and `exception_entry` WordKind change the ABI fingerprint. Recreate prior images. System cells 0x0d80/0x0d88/0x0d90 store WARNINGS, ASSERT-LEVEL and the next exception code. An anonymous exception dictionary entry points into data space. Its body contains first-code, count, callback-xt (-1 for a copied message) and byte-length in four 64-bit cells, followed by message bytes. Validators check code and counter bounds, nonoverlap, message bounds and callback IDs. Full restore restores the settings and counter. Both append paths relocate the body and group callback, preserve destination warning and assertion settings, merge next-code by minimum and reject overlapping code ranges before mutation. No native function pointer is serialized.

## P09b/c source diagnostics and return extensions

The additional 35 public builtins change the ABI fingerprint. Recreate images from earlier and intermediate commits. Fixed 64-bit cells 0x0d98/0x0da0/0x0da8/0x0db0/0x0db8 hold MAXDEPTH-.S, F.S-PRECISION, BEFORE-LOCATE, AFTER-LOCATE and WHERE style (0 short, 1 expanded, 2 prepend). The shared mapping checks fixed builtin VALUE addresses. Saving and parsing reject WHERE style outside 0..2. Full restore copies settings. Append retains destination settings.

Cursor paths and windows, WHERE/BROWSE snapshots, saved exception locations, editor destination modes, editor callbacks and inspection captures are runtime state and do not serve as image roots. Full restore invalidates views by generation. An editor callback restoring a heap cannot free a previous capture at a reused address. Compiled return extension words use builtin IDs. No host or native return pointers are serialized. Existing image paths continue to omit stacks and recorded-use history.

## 2026-11-19 feature checks by word group

EXTENSION keeps the existing magic. Adding the HOST-OS Builtin updates the ABI signature. The structural codec works independently of the feature configuration. SAVE also performs structural validation. Actual restore and byte sequence append use `image_restore_plan`, while State append uses `dictionary_image`. All invoke the shared checks in `image_features`. If the destination excludes an additional builtin word outside the reserved startup slots or a direct builtin Op, loading fails with InvalidImage before modifying the destination. This restriction includes audio and graphics and tightens the previous loading rules.

Ordinary calls to reserved base dictionary slots can still be loaded. Executing an excluded word raises InvalidExecutionToken. For example, a direct floating-point FLITERAL Op is rejected in advance, but the check for an ordinary call to F+ occurs at runtime. Runtime safeguards also remain in force for raw execution tokens saved as data. For details see the [word group infrastructure design](../design/EXTENSION_GROUP_DESIGN.md).
