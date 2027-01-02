# Unicode grapheme boundaries (640) — implementation and verification

English · [日本語](GRAPHEME_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-20. Baseline main `8f4a968`, Zig 0.17.1, Windows/PowerShell and WSL Linux.
The changes were uncommitted at the time of writing. See the [adopted design](../design/GRAPHEME_DESIGN.md) and [review assessment](../reviews/640-review-response.md).

## Implementation

- EXTENSION provides `X-GRAPHEME ( c-addr u -- u1 )` and `X-GRAPHEME-LAST ( c-addr u -- u1 )`.
  They return the UTF-8 byte length of the first and last default extended grapheme cluster, respectively, or 0 for empty input.
- Segmentation uses Unicode 18.0.0 / UAX #29 revision 49. Display width still uses 15.1.0.
- The forward operation strictly decodes only the first cluster and one following code point, as requested by Lemon.
  For `ab FF`, the forward result is 1 and the last-cluster operation reports invalid UTF-8. For `a FF`, invalid lookahead also causes the forward operation to fail.
- The last-cluster operation takes the original start and full length and scans the entire text once. It uses O(1) extra space without recursion or allocation.
  Forward iteration takes O(n log R). Repeated deletion from the end can take O(n² log R).
- First validate the whole range with memoryAddress. Invalid encoding gives -24. Invalid ranges and negative lengths give -9.
  Until validation succeeds, use only peek to preserve arguments on error. Existing XCHAR decoding is unchanged.
- Generate a combined interval table for GCB, Extended_Pictographic, and InCB. Keep InCB=Extend for GB9c separate from
  GCB=Extend for GB11. Apply the Unicode 18 rules for sequences starting with Linker.
- `-Dextension=false` excludes registration, HELP, and execution entry points. No State additions or OS services are needed.
  Appending built-ins changes the image ABI signature. Recreate older images from source.

## Results

| Target | Result |
| --- | --- |
| Normal Windows | 23/23 steps passed. Core had 1082 passes and 9 skips, host had 143 passes and 12 skips. Runtime reused a cached pass. |
| Linux musl/WSL | Core had 1082 passes and 9 skips, host had 148 passes and 14 skips, and runtime had 15 passes. |
| Windows without extension | 23/23 steps passed. Core had 1066 passes and 25 skips. Tests covered refusal to execute the words and their absence from HELP and the dictionary. |
| Without graphics/audio/files | 13/13 steps passed. Core had 715 passes and 375 skips, host had 133 passes and 18 skips. These results predate adding official data to the regular tests. |
| Official conformance tests through the public words | All 3 configurations (normal Windows, Linux, and fast Windows) passed 853 cases and 3,096 checks each. |
| Official conformance in regular unit tests | Added one test to `zig build test` checking all 853 lines from both ends. Only core tests embed the official data. |
| UTF-8, stack, and memory | Overlong encodings, surrogates, out-of-range values, truncated sequences, invalid continuations, scalar boundaries, empty input, NUL, CRLF, invalid ranges, insufficient stack, and argument preservation on failure all passed. |
| Rules and images | Long combining sequences, overlapping GB9c/GB11 properties, all official RI/ZWJ cases, and image save/restore of definitions using the public words passed. |
| Mac target | All 14/14 core, host, and runtime compilation steps passed for aarch64-macos with graphics/audio/float disabled. Testing on a Mac passed in 1111 below. |
| OS independence | The freestanding Cortex-M0+ compilation in the normal Windows tests passed. |
| Documentation and live dictionary | Checks passed for all 1797 word entries, 1583 HELP entries, 35 standard keys, 28 documentation examples, and 393 standalone examples. |
| Reproducibility | The SHA values for all 5 pinned inputs matched, as did the generated table. The check also ran under check-docs with 0 findings. |

Before starting, we checked the normal Windows build including the Mac process fix (23/23 steps), 16 native Linux cases
(rollback and resource count 6→6), and 5 cases for the public PROC words.

Use the rerun logs as the authoritative record for the final full dictionary scan and bounds checks in the official data parser.
Local evidence under `.work/640/` includes `windows-final-tests.log`, `excluded-final-tests.log`,
`linux-final-core.log`, `linux-host.log`, `linux-runtime.log`,
`{windows,linux,fast}-graphemes.json`, `macos-compile.log`, `reference.log`, and `docs-final.log`.
Reruns reuse the existing cache if the host code is unchanged. Pass counts exclude skips.

## Data and reproduction

`tests/data/unicode-18.0.0/manifest.json` is the authoritative list of pinned official URLs and SHA values.
`.gitattributes` preserves the input text files byte for byte to prevent Git line ending conversion from changing the hashes.
The generator's `--check` validates every input, including the official tests and license.
The product includes only `src/core/grapheme_data.zig` and omits the official fixtures.

```powershell
python scripts/make-grapheme-table.py --check
zig build test --summary all
zig build
python tests/scripts/verify-graphemes.py --sigma zig-out/bin/sigma.exe
python scripts/word-reference.py --check --sigma zig-out/bin/sigma.exe
python scripts/check-docs.py
```

## Acceptance on a Mac (1111)

2026-11-20, macOS 27.2.1 (26B131) / Apple M5 arm64 / Zig 0.17.1, target commit `789420e` with no uncommitted changes.
All steps in the [acceptance procedure](../validation/GRAPHEME_MAC_ACCEPTANCE.md) passed on the Mac.

| Check | Result |
| --- | --- |
| `zig build test` (normal) | 23/23 steps, 1248 passes, 26 skips, 0 failures |
| `zig build test -Dextension=false` | 23/23 steps, 1208 passes, 51 skips, 0 failures |
| `zig build test -Dgraphics=false -Daudio=false -Dfiles=false` | 13/13 steps, 855 passes, 399 skips, 0 failures |
| `make-grapheme-table.py --check` | Pinned input hashes matched and the generated table was reproduced. |
| `verify-graphemes.py` (public words) | Unicode 18.0.0, 853 cases and 3,096 checks passed. |

Unit tests covered all 853 official cases, UTF-8 boundaries and errors, lookahead limits, long combining sequences, GB9c/GB11 overlap,
image restoration, dictionary and HELP exclusion, and refusal to execute excluded words. Pass counts exclude skips.
Logs and the source fingerprint (aggregate SHA-256 `a2e3e78e…`) are in `.work/640-mac/`.

## Remaining work

Cluster display width, word boundaries, and integration into the existing terminal line editor were outside this implementation.
This work did not include a commit, tag, push, or distribution build.
