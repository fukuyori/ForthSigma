# P02 implementation notes on arithmetic and numeric I/O

English · [日本語](P02_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-13. Parent task 545 has child tasks 557 (P02a), 558 (P02b) and 559 (P02c). The [implementation phases](../plans/GFORTH_WORD_PHASES.md) specify the words and completion criteria. Comparisons use the [P00 specification](../spec/GFORTH_P00_SPEC.md) and saved cases.

## Integer arithmetic (32 words)

For signed division, the F family rounds down and the S family truncates toward 0. Words returning both remainder and quotient put the remainder on the stack first, leaving the quotient on top. Combined multiplication and division retain a 128-bit product. As in existing Sigma operations, division by zero raises -10, and a quotient that cannot fit in a cell raises -11. MOD operations also check the quotient range.

The U family uses unsigned 64-bit cells. UD/MOD divides an unsigned 128-bit value and returns a single-cell remainder and a double-cell quotient. DU/MOD performs floor division of a signed 128-bit value by an unsigned cell and returns **an unsigned remainder and a signed single-cell quotient**. We tested negative inputs as well as checking the type names in the reference stack effects.

The user accepted the following recommendations.

- ARSHIFT performs an arithmetic right shift. It treats the count as unsigned and fills with the sign bit for counts of 64 or more, producing 0 or -1.
- DLSHIFT and DRSHIFT perform 128-bit logical shifts. Counts of 128 or more give 0. DARSHIFT performs an arithmetic shift and fills with the sign bit for counts of 128 or more.
- DROL and DROR rotate 128 bits, taking the rotation count modulo 128.
- WROL and WROR rotate the low 16 bits. LROL and LROR rotate the low 32 bits. Both pairs clear the upper bits and take the count modulo the respective width. Even negative raw cell values are treated as unsigned counts.

In the designated Gforth build, ARSHIFT wraps the count at 64. Double-cell shifts can differ from the documented behavior at boundaries such as 0 and counts of 64 or more. Narrow rotations can differ for out-of-range counts or when input upper bits are set. Sigma uses the agreed specification above. Common comparisons with Gforth and Sigma-specific boundary tests are separate. For example, `1. 128 DLSHIFT` gives 2^64 in the designated Gforth and 0 in Sigma. `-8 64 ARSHIFT` gives -8 in the designated Gforth and -1 in Sigma.

On input 0, CTZ returns 64 and LOG2 returns -1. POW2? returns true (-1) for a value with exactly 1 bit set. `>POW2` rounds up to a power of 2 and returns 0 for input 0 or a result wider than 64 bits. MUX selects the first input for each 1 bit in the mask and the second input for each 0 bit.

## Floating point (16 words)

These words use f64 and a separate floating-point stack. INF/INFINITY, -INF/-INFINITY, NAN, 1/F, F2*, F2/ and FCOPYSIGN handle IEEE infinities, NaNs and signed zeros. NaN payloads may differ.

`F*+` computes `r1+r2*r3` as a fused multiply-add with a single rounding. A regression test uses `-1 + (1+2^-27)*(1-2^-27) = -2^-54` to detect the difference from separate multiplication and addition. Bitwise agreement with every Gforth environment is unnecessary.

F~ABS uses the strict inequality `abs(r1-r2) < r3` and F~REL uses `abs(r1-r2) < r3*(abs(r1)+abs(r2))`. The reference description gives `abs(r1+r2)`. Tests with opposite signs in the designated build confirmed the implemented rule, which matches relative error in the existing F~.

`V*` calculates a dot product. FAXPY updates `y=a*x+y` in element order. Strides are signed byte counts and may be negative or 0. With 0 elements, neither word dereferences an address, and `V*` returns +0. Both vector ranges are checked in advance using the endpoints and 128-bit arithmetic. An out-of-bounds range causes no partial writes by FAXPY. Overlapping regions are accessed in sequential order. These array operations do not require fused rounding.

## Conversion, display and random numbers (17 words)

- `>FLOAT1` treats the specified single byte as the decimal point. Empty and whitespace-only strings convert to 0. Only successful conversion puts a value on the floating-point stack. Failure returns a flag of 0. Any byte may serve as c, including a digit, sign, e/E or whitespace. Tests against the designated Gforth confirmed that the specified byte serves as the decimal point in each case.
- BASE-EXECUTE runs xt in a base from 2 through 36 and restores the original BASE on normal completion and THROW.
- CONVERT skips the first byte, accumulates digits in BASE into an unsigned double cell, and returns the address of the first unconverted character. Accumulation wraps at 128 bits. Memory bounds are checked.
- DPL resides at logical address 0x0d50. For an integer conversion it holds the number of characters after the last decimal point. It holds -1 for a single cell or a failed conversion and starts at -1 in a new VM. Ordinary numeric literals and `S>NUMBER?` also update it.
- DEC. prints signed decimal. DEC.R prints right-aligned **unsigned** decimal. The designated Gforth prints negative raw cells as signed values. The user accepted the recommendation to follow the documented unsigned contract.
- H. and HEX. print unsigned hexadecimal with a $ prefix. DEC., DEC.R, H. and HEX. leave BASE unchanged.
- UD. and UD.R print unsigned double cells in BASE. Right-aligned output has no trailing space. Other integer output includes a trailing space.
- E. chooses the fewest significant digits that round-trip to the original f64. E.EXACT prints the exact decimal value. E.P uses the requested number of significant digits (1–1000, with -11 outside this range) and adds 1 digit when the unrounded value allows it to avoid an exponent. For example, at 3 digits, 999.9e prints as 1e3 and 1000e as 1000e, matching the designated Gforth. Output includes the e marker without a trailing space. The E.EXACT tests include the smallest subnormal value.
- FP. uses PRECISION for engineering notation and SI prefixes (10^-30 to 10^30, ASCII u for micro). It uses an E exponent outside that range and always prints a trailing space, including for NaN and infinities.
- SEED! sets the VM's own 64-bit random state. RND returns the next raw cell. RANDOM returns a value below the unsigned upper bound, or 0 for a bound of 0. The same seed reproduces the same sequence, which may differ from Gforth's sequence. Sigma uses a 64-bit LCG with multiplier 6364136223846793005 and increment 1442695040888963407, taking the high 64 bits of the product with the upper bound for RANDOM. This generator is unsuitable for cryptography. As specified in P00, a new VM takes the low 64 bits of the host's microseconds since the Unix epoch, or 0 if the host clock is absent or fails. The dictionary image omits random state. RND exposes the raw LCG state, whose low bits are weak. The least significant bit alternates. Use RANDOM for bounded selection and avoid masking the low bits of RND.

## Validation results

`zig build test` passed both with the default configuration and with all feature groups disabled. The root tests include `src/tests/p02a_test.zig`, `p02b_test.zig` and `p02c_test.zig`. Tests also confirmed that the new words execute after dictionary image restore and append.

| Test | Cases | Coverage |
|---|---:|---|
| P02a | 3,521 | 2,888 common Gforth cases and 633 Sigma boundary policy cases |
| P02b | 259 | 16 basic cases and 243 covering IEEE behavior, comparisons, strides and more. FAXPY comparisons include negative and zero strides and overlap. |
| P02c | 119 | 13 basic cases, 70 conversion and related cases, 28 output captures, 6 E.P formatting cases and 2 Sigma DEC.R policy cases |
| Total | 3,899 | Includes intentional differences from the reference. Some results differ from Gforth by design. |

After pushing the initial commit c3cde8a, we requested a read-only review from Claude Code Sonnet. We addressed 1 P2 and 8 P3 findings through fixes, measurements against the reference and documentation. See the [review record](../reviews/P02_REVIEW.md). The second review found all issues resolved and no new concrete problems. Tasks 545/557/558/559 in tque were completed with auto progress. Task 614 covered the review response. Windows and Linux checks moved to task 607.

## Running the checks again

```sh
ZIG_GLOBAL_CACHE_DIR="$PWD/.zig-global-cache" zig build test --cache-dir .zig-cache
ZIG_GLOBAL_CACHE_DIR="$PWD/.zig-global-cache" zig build test \
  -Dfloat=false -Dgraphics=false -Daudio=false -Dfiles=false \
  -Dimage=false -Dhelp=false -Dtools=false -Ddebug=false --cache-dir .zig-cache
ZIG_GLOBAL_CACHE_DIR="$PWD/.zig-global-cache" zig build --cache-dir .zig-cache
python3 tests/scripts/verify-p02a.py zig-out/bin/sigma --gforth-build .work/gforth-audit/gforth-build --report .work/p02a-check/results.json
python3 tests/scripts/verify-p02b.py zig-out/bin/sigma --gforth-build .work/gforth-audit/gforth-build --report .work/p02b-check/results.json
python3 tests/scripts/verify-p02c.py zig-out/bin/sigma --gforth-build .work/gforth-audit/gforth-build --report .work/p02c-check/results.json
```

Omitting `--gforth-build` checks Sigma alone. The original 4 P02c display cases used `>STRING-EXECUTE`, unavailable at that stage. They were replaced by host-side output capture. Tests of the E family verify recovery of the value and signed zero, allowing byte-level formatting differences. Zig regression tests also cover fused rounding in `F*+`, exact values for E.EXACT, insufficient input and the absence of partial writes on bounds failures.

The reference is the same working Gforth 1.0.1 arm64 build as in P00. No code was reused. Logs and JSON files go under .zig-cache and .work, outside Git tracking. At the user's request, Windows and Linux checks were left to separate environment tests. This work included no version change or packaging.

## Limitations clarified in review

In debug-enabled configurations, long native loops in `V*`, FAXPY, DEC.R and UD.R count each group of at most 256 iterations as 1 unit toward `--max-steps`. The limit also applies to direct calls. As before, CATCH cannot intercept StepLimit (-280). The normal compiled execution loop is unchanged. The default value 0 imposes no limit, and configurations without debug support have no step limit. Computations, writes and output before interruption stand. The guarantee against partial writes applies separately to bounds check failures. Existing loops such as .R remain unchanged.

In bases such as HEX, code that previously used E. or DEC. as a numeric literal now resolves to the new words. Prefix the numbers as $E. or $DEC. Existing examples that redefine RND and RANDOM retain precedence for their definitions. Sharing names with builtins may trigger redefinition warnings or the REDEFINED lint diagnostic.
