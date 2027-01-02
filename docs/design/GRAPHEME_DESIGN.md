# Detailed design for Unicode grapheme boundaries (640)

English · [日本語](GRAPHEME_DESIGN.ja.md) · [Index](README.md)

2026-11-20. Use Unicode 18.0.0 and UAX #29 revision 49. Keep the existing display width rules at 15.1.0, as agreed with Lemon.

## Adopted specification

Claude Code completed the review after reauthentication. At Lemon's direction, adopt the proposal to limit forward validation to the bytes needed for the search. See the [original review](../reviews/640-design-claude-review.md) and [assessment and decisions](../reviews/640-review-response.md). The tque tasks follow two paths. Specification 1108 leads to implementation 1109, followed by Windows/Linux testing 1110 and Mac hardware testing 1111.

Add two words to EXTENSION. Both return a length in UTF-8 bytes. Code point counts and display column counts are separate measures.

| Word | Stack effect | Description |
| --- | --- | --- |
| X-GRAPHEME | ( c-addr u -- u1 ) | Byte length of the first extended grapheme cluster in the supplied string |
| X-GRAPHEME-LAST | ( c-addr u -- u1 ) | Byte length of the last extended grapheme cluster in the supplied string |

Treat the entire supplied string as independent text with a boundary at each end. A substring may have different boundaries from the original text. Neither search direction infers the substring's position in the original. Pass the starting address and total length even when finding the last cluster. An empty string returns 0. To iterate forward, advance by the returned byte count. To iterate backward, subtract the returned byte count from the total length.

Use memoryAddress to validate the full address range and length. An invalid range or negative length gives the existing -9. Forward UTF-8 validation covers the first cluster and, when needed, the next code point to determine the boundary. Leave the rest undecoded and report malformed sequences there when a later search reaches them. Finding the last cluster validates the entire input. Invalid UTF-8 within the checked range, including overlong encodings, surrogates, out-of-range values, and incomplete sequences, causes THROW -24. Leave the stack unchanged until the operation succeeds. Use the existing InvalidNumber exception (-24) for invalid scalar values or encoding arguments. No new exception is needed. Keep the permissive decoding of existing XCHAR words.

## Algorithm

Implement the default extended grapheme cluster rules GB1–GB999 from [UAX #29 revision 49](https://www.unicode.org/reports/tr29/tr29-49.html). Apply neither locale or language tailoring nor normalization. In particular, use the 18.0.0 rule Linker Extend* × Consonant for GB9c. Earlier versions used a different rule.

Generate a single sparse range table packing three properties into one byte and retrieve them with a single binary search. During the scan, track the preceding GCB, RI parity, the state of Extended_Pictographic followed by GCB=Extend* and ZWJ, and the state of InCB Linker followed by InCB=Extend*. Use O(1) extra space without recursion or heap allocation. Let R be the table size, k the length in bytes of the first cluster, and n the input length. Finding the first cluster takes O((k+1) log R). Iterating forward through all clusters takes O(n log R). Finding the last cluster takes one forward scan in O(n log R). Document in HELP that repeatedly removing the last cluster can take O(n² log R) in total.

For the initial implementation, share the forward scan that keeps preceding context. Defer the proposed backward lookup for the final cluster. Keep the generated table faithful to the rules without special cases for ASCII or Hangul.

Set the GB9c state on InCB=Linker, retain it on InCB=Extend, and clear it otherwise. Suppress the boundary before a following InCB=Consonant. Set the GB11 state on Extended_Pictographic, retain it on GCB=Extend, and move to the state immediately after ZWJ on GCB=ZWJ. Suppress the boundary before a following Extended_Pictographic. Apply GB3–5 for CR/LF/Control first. Keep the two Extend properties distinct. U+200D has InCB=Extend while U+200C does not.

Leave widths, word boundaries, tab columns, terminal rendering, and existing line editing unchanged. The implementation needs no OS services. With extension=false, exclude the public words and execution entry points. Append the Builtin entries and let the existing image ABI signature mechanism reject old images. Add no State fields or resources to saved images.

## Data, licensing, and regeneration

Save auxiliary/GraphemeBreakProperty.txt, emoji/emoji-data.txt, DerivedCoreProperties.txt, and auxiliary/GraphemeBreakTest.txt from the fixed official URL https://www.unicode.org/Public/18.0.0/ucd/ under tests/data/unicode-18.0.0. Include Unicode License v3 and update THIRD_PARTY_NOTICES. The generator records the input versions and SHA256 digests so the table can be regenerated offline. Ship only the embedded table in the product and use the official test data during testing.

The 18.0.0 introduction page still carries a draft notice. The selected sources are the fixed revision 49, which explicitly states its approved status, and the 18.0.0 data. Avoid the moving latest URL during generation.

## Verification and completion criteria

Check every line of GraphemeBreakTest in both first- and last-cluster searches. Test all forms of malformed UTF-8, empty strings, NUL, CRLF, odd and even runs of regional indicators for flags, ZWJ, Indic conjuncts, long combining sequences, insufficient stack depth, out-of-bounds ranges, stack state on failure, feature exclusions, and saved images. Run on Windows and Linux. Distinguish Mac cross-compilation from acceptance on Mac hardware. Check English and Japanese HELP and complete word references, regeneration reproducibility, and documentation checks.

Regression tests before work began at HEAD 8f4a968 passed 23/23 steps in the normal Windows build (core/runtime cached, host 143 passed and 12 skipped). All 16 Linux native cases and 5 public-word cases passed with the POSIX fix in afac042. Logs are in .work/640/linux-{native,words}.json.
