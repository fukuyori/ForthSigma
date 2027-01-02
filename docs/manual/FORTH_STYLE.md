# Writing Forth for Sigma

English · [日本語](FORTH_STYLE.ja.md) · [Index](README.md)

First written on 2026-12-03, with new measurements on 2026-12-08. This guide brings together general advice on Forth style from the web and practical rules based on performance measurements in Sigma. Section 4, on optimizing program structure, was added on 2026-12-26. The update on 2027-01-01 added techniques that worked in other emulators, examples that failed, and a table of slow words. The update on 2027-01-02 added guidance on choosing words in 0.16.1, a procedure for improving performance, and examples of how to check the results. As Sigma improves, repeat the measurements and update this guide.

To speed up a program, start with the measurement example in section 3 to find out where it spends its time. If it repeats work, use section 4 to reduce the number of repetitions. Then apply the rules in section 3 to the remaining loops. The figures in section 2 come from different versions and machines.

## 1. General advice on Forth style

### Points of broad agreement
- **Factor code into short words.** Factoring is central to Forth style. The gforth Factoring Tutorial suggests about 3 lines per word and points out that good ways to factor code often emerge during a rewrite. Ultratechnology sums up Chuck Moore's advice as “factor, factor, factor.” One rule of thumb in Thinking Forth is to factor when the complexity starts to strain your ability to keep track of it.
- **Document stack effects.** Write `( before -- after )` for every word. Use `r:` to distinguish the return stack (Oracle OpenBoot style guide, gforth).
- **Leave no stray items on the stack.** Always pair `>R` and `R>` within the same word. Oracle explicitly advises caution.
- **Use PICK and ROLL sparingly.** Frequent use can signal tangled data flow (comp.lang.forth).
- **Choose names** that describe what the word does in natural language.
- **Build from the bottom up and test each word interactively** (Starting FORTH, Thinking Forth).
- **Build a vocabulary for the problem.** Design the words in each layer so they form a specialized language for the layer above.

### Where opinions differ on variables
- **Advocates of the stack** pass values on the data stack by default. They argue that locals discourage practice in factoring and tend to make words longer (primer, comp.lang.postscript, Kragen Sitaker).
- **Advocates of locals** include Ertl, whose gforth manual explains how locals can eliminate much stack manipulation and improve readability. The manual favors `{ }` over `LOCALS|`. The author of Ficl reports using locals all the time.
- **Global variables.** Some consider passing state between words through global variables poor style. Sitaker argues that globals often make sense in Forth. The primer recommends moving values that change infrequently or are used in arbitrary order into variables when the stack gets too complicated. If several tasks use the same word, they can overwrite one another's globals (ForthFreak).
- In short, **no single rule about avoiding variables fits every program**. Variables are a natural choice for persistent state, settings, and values accessed in arbitrary order. Use the stack by default for temporary values within a word. Weigh the cost of locals against their effect on readability.

### Performance depends on the implementation
- gforth uses dynamic superinstructions and stack caching to improve speed. Short words benefit especially from implementations that can inline them (Ertl's paper, VFX example).
- EXECUTE and DEFER incur overhead on each call and tend to benefit less from those optimizations.
- The fastest idiom depends on the implementation. Measure before choosing.

## 2. Measurements in Sigma (Linux x86_64, VM)

### Comparison with gforth

**This table and the following comparison of coding styles use a development build of 0.14.0. The tests were not repeated for 0.16.0.** On 2026-12-08, `scripts/benchmark-runtime.py` ran 10 million iterations per run, pinned to CPU 2 of an i7-8700K. The table shows the median of 5 runs. The Sigma development build used the release flags `-Doptimize=fast -Dcpu=baseline -Dstrip=true`. The comparison used standard gforth 1.0.2 rather than gforth-fast. The earlier Sigma results are from 2026-12-03 (`-Doptimize=fast`, targeting this CPU). Code layout alone can change the result by 10–20%, so small differences are insignificant. The raw data files `.work/1752/bench.json` and `.work/gap/bench.json` are excluded from Git.

| Kernel | Sigma ms | gforth ms | Sigma / gforth | Earlier Sigma ms |
|---|---:|---:|---:|---:|
| empty-loop (empty loop) | 17.6 | 15.4 | 1.1 | 15.2 |
| extended | 82.7 | 60.3 | 1.4 | 84.8 |
| float | 57.3 | 39.5 | 1.5 | 55.4 |
| calls (3 call levels) | 247.1 | 166.6 | 1.5 | 221.5 |
| plus-loop | 36.4 | 19.2 | 1.9 | 36.1 |
| loops | 54.2 | 27.0 | 2.0 | 50.3 |
| value-fetch (read a VALUE) | 46.1 | 22.8 | 2.0 | 61.7 |
| arithmetic | 68.1 | 32.7 | 2.1 | 65.1 |
| emulator-like (emulator workload) | 872.0 | 388.2 | 2.2 | 2144.2 |
| variable-traffic (repeated @ and ! on a variable) | 115.4 | 42.3 | 2.7 | 251.4 |
| value-plus-to (+TO) | 61.7 | 22.2 | 2.8 | 88.0 |
| stacks (stack operations) | 136.6 | 48.8 | 2.8 | 142.2 |
| value-to (TO) | 68.6 | 23.2 | 3.0 | 87.7 |
| variables (+! on a variable) | 74.5 | 22.1 | 3.4 | 135.5 |
| execute (EXECUTE) | 124.3 | 33.5 | 3.7 | 145.8 |
| locals-uninitialized (uninitialized locals) | 324.3 | 86.5 | 3.7 | 466.1 |
| constant-literal (CONSTANT) | 69.8 | 17.4 | 4.0 | 73.7 |
| locals-read (2 locals) | 284.8 | 63.1 | 4.5 | 378.4 |

Reads and writes of variables, VALUEs and locals have become faster since 2026-12-03. In these tests they still took 2 to 4.5 times as long as in gforth. Sigma checks the bounds on every memory access and also checks write permissions on every store. Repeated reads and writes of the same variable repeat those checks.

### Comparison of coding styles

These tests used the same executable on 2026-12-08, with 10 million iterations per run. The figures are medians of 5 runs (`.work/1752/style.py` and `const.py`).

| Operation | Implementation | ms |
|---|---|---:|
| Update a value | Data stack | 34.8 |
| | Variable | 82.0 |
| | Local | 84.5 |
| Read 4 consecutive values | Use the word defined by `CREATE` each time | 186.5 |
| | Keep the address on the return stack | 225.5 |
| | Keep the address in a local | 251.8 |
| | Data stack (rearrange items) | 259.4 |
| | Data stack (PICK) | 806.9 |
| Add a fixed number | Literal | 34.3 |
| | VALUE | 46.1 |
| | CONSTANT | 53.8 |
| Update a variable twice | Read once, write once at the end | 100.0 |
| | Read and write on each update | 147.9 |
| Run 4 instructions | Write the code in place | 56.7 |
| | Factor it into a small word (inlined) | 75.9 |

Several features of Sigma help explain these results.
- **Inlining** (`src/core/inline_calls.zig`) applies only to colon definitions of at most 4 instructions with no branches, locals or EXECUTE. The body can contain numbers, `[']`, primitives with their own instructions (such as `+`, `@` and `CELLS`), and calls that have themselves been inlined. **A word containing the name of a VARIABLE, CREATE, VALUE or CONSTANT definition cannot be inlined, however short it is.** In 0.16.0, words containing the slow words in the next table also prevented inlining. Inlining removes the call, leaving only minor checks such as the call depth check.
- Words that use locals cannot be inlined (`locals_size != 0`).
- References to VARIABLE, to CREATE without `DOES>`, and to single-cell VALUEs use dedicated instructions. Sigma can combine a reference and an immediately following `@`, `!` or `+!` into one operation. CONSTANT still uses a call instruction and is slower than a literal.
- `--profile` disables inlining. A percentage reduction in instructions does not predict the same percentage reduction in time.
- **Words without dedicated instructions are slow** (see the next table).
- When the same kind of instruction runs repeatedly, fewer repetitions reduce the time spent processing those instructions. Replacing them with an expensive built-in word can reduce the instruction count without saving time.

### Slow words

Even common built-in words incur dispatch overhead if they lack dedicated instructions. The figures count CPU instructions per iteration of `DO … LOOP` in 0.16.0 on macOS (Apple M5), 2027-01-01. A loop containing only `I 5 2DROP` used 57 instructions.

| Loop body | Instructions | Loop body | Instructions |
|---|---:|---|---:|
| `I 5 + DROP` | 74 | `I 5 MIN DROP` (also `MAX`) | 257 |
| `I 5 < DROP` (also `=` `>` `<>`) | 75 | `I 5 U< DROP` (also `<=` `>=`) | 258 |
| `I 0= DROP` (also `0<`) | 59 | `I 0<> DROP` (also `0>` `ABS`) | 241 |
| `I INVERT DROP` | 58 | `I NOT DROP` | 312 |
| `I DUP IF DROP ELSE DROP THEN` | 89 | `I ?DUP IF DROP THEN` | 257 |
| `I 5 9 ROT 2DROP DROP` | 140 | `I 5 9 -ROT 2DROP DROP` | 361 |
| `I 5 2DUP > IF SWAP THEN DROP DROP` | 131 | `I 5 9 WITHIN DROP` | 276 |
| `D @ DROP` (`C@` takes 70) | 53 | `D W@ DROP` (also `L@`) | 318 |

- **Even a slow word can pay off if it does several operations at once.** Copying 64 bytes takes 1,985 instructions with a `DO` loop over 8 cells and 684 with `MOVE`.

### Choosing words in 0.16.1

Starting with 0.16.1, Sigma normally expands the following 10 words within a definition into sequences of fast instructions. For example, `0<>` becomes `0= 0=`. The older figures above alone give no reason to rewrite these words by hand. The expansion excludes `NOT`, `WITHIN`, `W@` and `L@`.

The table gives loop CPU time with expansion enabled, taking 0.16.0 as 100%. On 2027-01-02 the versions ran in alternation on an Apple M5, an i7-8700K and a Ryzen 7 7700. We compared medians. Each range covers the lowest and highest results across the words in the row and the machines tested.

| Words | CPU time relative to the earlier version | Free data stack slots required for expansion |
|---|---:|---:|
| `0<>` `<=` `>=` | 40.0–49.5% | 0 |
| `0>` `ABS` `?DUP` | 40.5–56.0% | 1 |
| `MIN` `MAX` | 56.3–64.4% | 2 |
| `U<` | 88.0–95.2% | 1 |
| `-ROT` | 59.5–79.7% | 0 |

`?DUP` needs 1 free slot even when the input is 0. Insufficient space causes `STACK OVER FLOW`. In a full program, the Z80 workload, for example, took 88.5–99.4% of the time of the previous version. Avoid extrapolating from individual words to the whole program.

Expansion takes up more code space. When space runs low, bracket only infrequently called definitions, such as those used during setup, as follows.

```forth
REQUIRE-EXTENSION ALSO EXTENSION
INLINE-OFF
: SETUP-LEVEL ( n -- n' )  0 MAX 255 MIN ;
INLINE-ON
: MIX-LEVEL ( n -- n' )  0 MAX 255 MIN ;
```

`INLINE-OFF` disables both the expansion of the 10 words and the inlining of short colon definitions for definitions compiled from that point on. `INLINE-ON` re-enables both. Neither changes existing definitions. Reload the program from the beginning each time you test a different setting.

## 3. Writing Forth for Sigma

Separate the words that run millions of times, such as those executed once per emulated instruction or per pixel, from the rest of the program.

### Performance-critical code
1. **Pass temporary values within a word on the stack.** Updating a variable or a local takes about 2.4 times as long as updating a value on the data stack. Locals also prevent inlining.
2. **Use variables for persistent state such as settings or hardware state. Avoid repeated access to the same variable within a word.** Read it once, keep the value on the stack, and store it once at the end. The difference was a factor of about 1.5 in the tests above.
3. **Use CONSTANT for fixed values** to improve readability. Since a literal is currently faster, generated code may use literals directly in the innermost loop.
4. **Avoid PICK and ROLL.** The PICK version took about 3 times as long as rearranging the stack. For a table at a fixed address, the fastest option is to use its `CREATE` name directly each time. Choose a stack order that needs only `DUP OVER SWAP ROT NIP TUCK`.
5. **Use `>R` and `R>` to save 1 or 2 values temporarily.** When reusing an address, these were faster than locals or stack rearrangement. Pair them within the same word.
6. **Factor out small words with at most 4 instructions and no branches.** Inlining keeps the overhead low. Use this form for words that take an address and calculate an offset, such as `: CELL+N ( a n -- a' ) CELLS + ;`. A word containing a `CREATE` name, such as `: ITEM ( n -- a ) CELLS ITEM-DATA + ;`, cannot be inlined. In the innermost loop, write the code in place or use rule 8.
7. **Keep EXECUTE and DEFER out of inner loops.** Call a known target directly. Reserve indirect calls for cases that really need a table lookup, such as instruction dispatch.
8. **Use `TEXT:` to compile short sequences in place when Sigma cannot inline them.** These may include branches, variables and names defined with `CREATE`. The bundled `emu/z80/cpu.fs` and other examples define `TEXT:` in Forth. It is not built into Sigma.

   ```forth
   : TEXT: ( "name" "text" -- )
    CREATE IMMEDIATE 0 PARSE DUP , HERE SWAP DUP ALLOT MOVE ALIGN
    DOES> DUP CELL+ SWAP @ EVALUATE ;
   CREATE ITEM-DATA 64 CELLS ALLOT
   TEXT: ITEM ( n -- a ) CELLS ITEM-DATA +
   : READ-ITEM ( n -- x )  ITEM @ ;
   ```

   - Each use compiles another copy of the body and takes up code space. Reserve it for short, frequently executed sequences.
   - Use the resulting word only inside definitions. The text is interpreted using the search order and `BASE` in effect at the point of use.
9. **Choose a word according to how the result of the test will be used.** Since `IF` treats any nonzero value as true, `x IF` suffices for `x 0<> IF`. Keep `0<>` when the result serves as a bit mask, because 1 differs from a true flag with every bit set. Omit an upper bound check with `MIN` only when all inputs are guaranteed to be within the bound.
10. **Avoid doing the same calculation twice.** For example, define `: SQUARE ( n -- n2 ) DUP * ;` and replace `A @ B @ + A @ B @ + *` with `A @ B @ + SQUARE`. Keep separate reads when reading changes the device state or the read itself has meaning.
11. **Compute values in advance.** At 48,000 samples per second, dividing to derive the increment from the period on every sample takes 48,000 divisions per second. Calculate the increment only when the setting changes. If it changes 10 times per second after initialization, you need just 10 divisions per second. Section 4 gives an example including initialization and updates.

### Other code (loading, setup, user interface, error handling and so on)
12. **Favor readability.** When 4 or more arguments make stack rearrangement complicated, feel free to use locals.
13. Document the stack effect of every word. Use `r:` for the return stack.
14. Choose names that describe what each word does.

### Procedure
15. **Measure before making changes.** Use execution and instruction counts to identify candidates, then time that part of the program under realistic conditions.
16. When rewriting for speed, check that the behavior before and after the change agrees byte for byte.

### Measurement example

Both versions sum the integers from 0 through n−1. The first updates a variable on every iteration. The second keeps the sum on the stack for the duration of the loop. Save the following as `sum.fs`.

```forth
REQUIRE-EXTENSION ALSO EXTENSION
VARIABLE ACC
: SUM-A ( n -- sum )
  0 ACC !  0 ?DO  I ACC +!  LOOP  ACC @ ;
: SUM-B ( n -- sum )
  0 SWAP 0 ?DO  I +  LOOP  DUP ACC ! ;
: RUN-A ( -- sum )  200000000 SUM-A ;
: RUN-B ( -- sum )  200000000 SUM-B ;
: MEASURE ( xt -- sum ns )
  THREAD-CPU-NS >R EXECUTE THREAD-CPU-NS R> - ;
```

In `SUM-B`, `0 SWAP 0` leaves `( sum limit start )` on the stack. `?DO` consumes the limit and start, and `I +` updates the sum on each iteration. The final `DUP ACC !` makes sure the variable also has the same value after either call. This change is unsuitable if another operation reads `ACC` during the loop. Using `?DO` skips the loop entirely when n is 0. Assume n is nonnegative.

**Compare results first.** For inputs 0, 1 and 10 in that order, this command prints `0 0 0 0 45 45`.

```text
sigma sum.fs -e "0 SUM-A . 0 SUM-B . 1 SUM-A . 1 SUM-B . 10 SUM-A . 10 SUM-B . BYE"
```

**Next, identify repeated work.** Inspect the call profile for a small input.

```text
sigma --profile --no-native-code sum.fs -e "10 SUM-A . 10 SUM-B . BYE"
```

In Sigma 0.16.1, `SUM-A` and `SUM-B` both had a `CALLS` count of 1. Their `SELF` counts were 48 and 38 respectively. Each word runs its loop 10 times in a single call.

`CALLS` counts calls. `SELF` counts VM instructions executed by the word itself. `TOTAL` includes the instructions of the words it calls. When `TOTAL` is high and `SELF` is low, inspect the callees. Adding the `TOTAL` counts of a caller and its callee counts the same work twice. A word such as `MOVE` can process many bytes in 1 instruction, so the profile cannot tell you what fraction of the time each word takes.

**Finally, time both versions with profiling off.** Alternate the following 2 commands several times. Each command warms up on the first run and times only the second. It prints the CPU time in nanoseconds followed by the sum (`19999999900000000`).

```text
sigma sum.fs -e "RUN-A DROP ' RUN-A MEASURE . . BYE"
sigma sum.fs -e "RUN-B DROP ' RUN-B MEASURE . . BYE"
```

`THREAD-CPU-NS` returns the calling thread's CPU time. On Windows the clock advances in steps of about 15.6 ms. If the measurement spans only a few ticks, increase the number of iterations within each timed interval.

Use `NTIME` to measure elapsed time including display response and I/O waits. It returns a 2-cell time. Save both cells of the start time and subtract them from the end time with `D-`. Append the following to `sum.fs`.

```forth
: ELAPSED ( xt -- sum d-ns )
  NTIME 2>R EXECUTE NTIME 2R> D- ;
```

Run `sigma sum.fs -e "RUN-B DROP ' RUN-B ELAPSED D. . BYE"` to print elapsed nanoseconds followed by the sum. `NTIME` reads the system clock, so clock corrections can cause jumps in the difference.

Use the median for each version to calculate the percentage reduction as `(before − after) ÷ before × 100`. For example, halving a 20 ms operation in a 100 ms run brings the total to 90 ms, a 10% reduction. Compare the difference with the variation between repeated runs of the same version, then check whether it also appears in the actual program.

## 4. Optimizing program structure

Section 3 covers how to write individual words. This section looks at how to reduce the number of times work is done. These techniques proved useful in emulators written in Sigma and are presented here for use in other programs. Unless a machine is named, “the emulator” refers to the Apple IIgs emulator.

### Where to make changes

Collect the following counts in the part of the program that takes the most time. Updating counters costs time too, so remove the counters when comparing speed.

| What to count | Observation | First change to try | Test cases for correctness |
|---|---|---|---|
| Time steps and reads | Many steps between reads | Batch steps until the next read or settings change | A rate change partway through, an interrupt coinciding with a read |
| Writes to settings and uses of a computed result | Many uses under the same settings | Calculate the increment or build a table on each write | Repeat a setting, reset, restore a saved state |
| Results computed and results read | Many overwrites before a read | Keep the last input and compute the result on demand | An instruction that updates only some flags |
| Lines drawn and lines identical to the previous frame | Many lines have unchanged inputs | Skip drawing lines whose inputs match | A still image, a full redraw, a color-only change |
| Entries into specialized words and fallbacks to general words | Many inputs meet the same condition | Check the condition once outside the loop | A condition that changes mid-loop, a partial final group |

### Principles

1. **Batch updates.** Compute an entire interval at once when nothing observes the intermediate changes.
2. **Make decisions in advance.** Use tables or specialized words for each setting to avoid repeating the same test.
3. **Reuse results.** Save tables and images for later use.
4. **Use idle time.** Do work that will be needed later while waiting.

In every case, preserve externally observable values and the times at which they change.

### Batch updates

For a device or state that advances a little on each tick, remember the time of the last update. Bring it up to the current time **before reading its value** and **before changing its inputs**.

```forth
VARIABLE T-NOW                  \ Current time
VARIABLE T-DONE                 \ Time through which updates are complete
VARIABLE WAVE  VARIABLE WAVE-STEP
: WAVE-SYNC ( -- )  T-NOW @ T-DONE @ - WAVE-STEP @ * WAVE +!  T-NOW @ T-DONE ! ;
: WAVE@ ( -- n )  WAVE-SYNC WAVE @ ;            \ Catch up before reading
: WAVE-STEP! ( n -- )  WAVE-SYNC WAVE-STEP ! ;  \ Catch up before changing the input
0 T-NOW !  0 T-DONE !  0 WAVE !  3 WAVE-STEP !
4 T-NOW !  5 WAVE-STEP!
7 T-NOW !  WAVE@ .  WAVE@ .
```

This example assumes time never goes backward and no intermediate waveform value triggers an event. At time 4, apply the old increment of 3 to reach `4 × 3 = 12` before changing the increment to 5. At time 7, add only the remaining `3 × 5 = 15`, giving the output `27 27`. Changing the increment first would apply 5 even to the first 4 ticks and produce 35. The elapsed time must be 0 for a second read at the same instant.

- Even when a single formula cannot give the result, one loop that advances to the target time can save a call per step. The emulator uses this approach for 3.5-inch disk reads and for drawing one scan line.
- Stop batching just before the next externally visible change, such as an interrupt or overflow. Leave that change to the single-step code.
- Diagnostic code that reads variables directly must first call the word that brings them up to date.

**Skip synchronization when a change has no effect.** Even a write to video memory need not advance drawing if the display will read that address only after the current scan position. In the Apple IIgs emulator, this test reduced the time for a game frame from 24.3 ms to 12.8 ms.

**Advance independent parts separately.** Let each part run up to its next change. Even when parts interact, split the interval only where one part affects another. The C64 sound emulation advances 3 voices independently. When oscillator sync links the voices, it splits the interval only at the instants when the phase resets to 0.

**Skip uneventful waits by advancing the counters.** For recognized wait loops, advance only time and the iteration count up to just before the next event. The PC Engine emulator restricts this to a branch in ROM that jumps to itself. For a voice at volume 0, advance just its counters and skip waveform calculation.

**Combine time checks too.** Keep the earliest of the next event time, the execution deadline and other limits in one variable. Before that point, an addition and a single comparison suffice. Recompute the variable when registering an event or changing a setting affects the deadline.

For example, suppose the current time is 100, the next interrupt is at 113, drawing is due at 120 and execution must stop at 150. The first boundary is 113. If a wait takes 4 ticks per iteration and has no side effects, batch 3 iterations to reach 112. The next iteration crosses the boundary, so resume normal processing. If the boundary coincides with the current time, handle the events due now first. Preserve the original order of simultaneous events.

### Make decisions in advance

**Store test results in a table.** For example, classify addresses once per 256-byte page. In the following example, only pages with a table entry of 0 use the general handler.

```forth
CREATE PAGE-MAP 256 CELLS ALLOT   PAGE-MAP 256 CELLS ERASE
CREATE MAIN-RAM 65536 ALLOT
: SLOW-C@ ( a -- b )  DROP 255 ;                \ Device handler and similar cases. Return 255 as a placeholder.
: MAP-RAM ( page -- )  CELLS PAGE-MAP + MAIN-RAM SWAP ! ;
: FAST-C@ ( a -- b )
  DUP 8 RSHIFT CELLS PAGE-MAP + @  DUP IF + C@ ELSE DROP SLOW-C@ THEN ;
```

Each table entry stores the actual location minus the emulated address. Add the address to the entry to find the byte to read. Update the table whenever a setting such as the selected memory bank changes the mapping.

This example accepts inputs from 0 through 65535. For example, `18 MAP-RAM` registers addresses 4608 through 4863. Since `4609 8 RSHIFT` gives 18, the code fetches `MAIN-RAM` from the table and adds 4609 to read the byte. Addresses 4607 and 4864 are still unmapped, so they go to `SLOW-C@`. The following test prints `255 42 255`.

```forth
18 MAP-RAM  42 MAIN-RAM 4609 + C!
4607 FAST-C@ .  4609 FAST-C@ .  4864 FAST-C@ .
```

If even 1 address on a page belongs to a device whose state changes on a read, leave the entire page to the general handler. Some pages allow unrestricted reads only, so track write permissions separately. When unmapping a bank, clear the corresponding cell to 0 to remove the stale address.

**Calculate a value when its setting is written.** This pays off when reads greatly outnumber writes.

```forth
VARIABLE PERIOD   VARIABLE STEP
: CALC-STEP ( -- )  65536 PERIOD @ 1 MAX / STEP ! ;
: PERIOD! ( n -- )
  DUP PERIOD @ = IF DROP EXIT THEN              \ Skip recalculation for the same value
  PERIOD ! CALC-STEP ;
: RESET ( -- )  1 PERIOD ! CALC-STEP ;          \ Recalculate on direct changes too
```

The initial `RESET` sets `STEP` to 65536. After `4 PERIOD!` it is 16384. Writing 4 again skips the division. If a saved state restores only `PERIOD` directly, passing the same value to `PERIOD!` will take the equality branch and leave a stale `STEP`. Call `CALC-STEP` directly after restoration.

- Recalculate on reset and when restoring saved state. When skipping a repeated value, preserve any updates already scheduled.
- In the Amstrad CPC emulator, skipping writes of unchanged values reduced color table rebuilds from 826 to 1 over 600 frames.

**Specialize words for each condition.** For conditions that rarely change, such as register width, create separate words and tables for each case. Switch tables when the condition changes to avoid testing it on each call inside the loop.

- This can produce many words. Generate them with a script and avoid editing generated code by hand.
- **The code area holds at most 65,535 instructions** (`max_code` in `src/core/memory_map.zig`). Use `--profile` or similar tools to count executions. Specialize only common cases and share the rest. The emulator specialized just the cases accounting for 90% of the instructions executed.
- Inlining (section 2) also takes up code space.

**Handle common cases first.** Test the common condition at the start of the word and return early. Put general processing, including locals and loops, in a separate word. Keep rare features in the original word to avoid duplicating them on the fast path.

### Pack several operations into 1 cell

Packing 8 pixels of 1 byte each into a single cell turns 8 operations into 1. Prepare a table of all 256 possible `mask` values, with 255 for each foreground byte and 0 for each background byte.

```forth
: BLEND8 ( fg bg mask -- cell )  >R TUCK XOR R> AND XOR ;
```

- Form `fg` and `bg` by repeating the corresponding color index across all 8 bytes.
- The expression is `bg XOR ((fg XOR bg) AND mask)`. A mask byte of 0 leaves the background intact. A byte of 255 applies XOR with the background twice, leaving just the foreground. Test the low byte with `17 34 0 BLEND8 .` and `17 34 255 BLEND8 .`. The results are 34 and 17 respectively.
- Writing 8 pixels at once requires an 8-byte cell. On a line 19 pixels wide, for example, write the first 16 pixels in 2 operations and the last 3 individually. Keep each write within the line. Try a pattern with only the leftmost pixel in the foreground to check the byte order of the table against the output's left-to-right order.
- In the C64 emulator, specialized words for standard character lines and multicolor lines reduced the average time per frame from 7.42 ms to 5.55 ms.
- Skip empty regions by comparing 8 bytes at a time with 0.
- For display, pass color indices directly to `GFX-INDEXED` to avoid converting colors pixel by pixel.

### Defer computation until needed

For a result that might not be used immediately, save the original values and compute the result when it is read. CPU flags are a good example.

```forth
VARIABLE LAST-RESULT
: ADD8 ( a b -- n )  + 255 AND DUP LAST-RESULT ! ;
: ZERO? ( -- flag )  LAST-RESULT @ 0= ;         \ Compute only on a read
```

`255 1 ADD8` returns 0, so `ZERO?` immediately afterwards is true. After `1 2 ADD8`, `ZERO?` is false. If nothing reads the zero flag in between, the first test can be skipped.

The saved 8-bit result alone cannot recover the carry. Both `0 + 0` and `255 + 1` have 0 in the low 8 bits. If the carry is needed too, retain the sum before truncation. If the next instruction changes only the zero flag, calculate the old carry before overwriting the saved sum.

### Reuse results

- **Cache results by setting.** Keep a fixed number of previously built tables keyed by a value representing the settings. The emulator retains 32 sets of memory maps. Invalidate cached results when the underlying data changes.
- **Save the inputs used for drawing.** For each scan line, save the source data and display settings. Skip drawing when they match. Compare the original values directly because different inputs can have the same hash.
- **Include the cost of reuse.** Suppose drawing 1 line takes 10 time units, comparison takes 2, and saving the inputs of a redrawn line takes 1. If 80 of 100 lines match, the total is `100 × 2 + 20 × (10 + 1) = 420`, less than the 1000 units needed to draw every line. If every line changes, the total rises to 1300. If the output was overwritten while comparisons were suspended, redraw once when resuming to bring the saved inputs and output back into agreement. A match against old inputs alone is insufficient.
- **Suspend comparisons when few inputs match.** If the image changes every frame, comparing and saving inputs adds overhead. When the match rate is low, stop comparing and saving, then sample occasionally to decide when to resume. In an MSX prototype this technique cut the time for a still image by 37–41%. In a game scene where every line changed, time rose by 1–2% and more frames missed their deadlines. Adoption is on hold.
- **Check only active entries.** For a fixed-size table with many empty slots, keep a compact list of the indices in use. As the table fills, looking up indices adds overhead. For the emulator's 64-slot event table, the code switches to a full scan at 24 occupied slots. Measure to find the threshold.

### Use idle time

Use any remaining wait for synchronization to prepare upcoming data a little at a time. The emulator prepares disk tracks in advance, 1 track at a time. Keep the original on-demand path available if preparation falls behind.

For display updates, one option is to skip a frame if the previous one is still being displayed. This drops images, so use it only where skipping the display leaves the computation unaffected.

### Examples of performance gains

These figures show performance before and after each change to the emulator. Each value is a single measurement or a median under the stated conditions. The workload varied across stages, so **compare only the before and after values within a row**.

| Technique | Component | Workload | Before | After |
|---|---|---|---:|---:|
| Batch updates | Sound | 20.4 s of startup | 86.2 s | 66.5 s |
| Batch updates and skip redundant redraws | Display (Super Hi-Res) | 145 s of startup and interaction | 272.5 s | 95.6 s |
| Batch updates and prepare data ahead of time | 3.5-inch disk reads | 1 s of continuous reading | 1.16 s | 0.28 s |
| Specialized words, tables, fewer time checks, deferred flags and other changes | CPU (65C816 and MCU) | 145 s of startup and interaction | 385.5 s | 101.3 s |
| Handle common cases first | Clock and instruction setup | Arithmetic and branches in RAM, median of 5 runs | 2.738 M cycle/s | 3.636 M cycle/s |
| Check active entries only | Event lookup | 32 million instructions from a real ROM | 444.2 s | 389.7 s |

The following measurements come from several emulators. The emulated machines, software versions, scenes and host computers differ, so comparisons across rows are invalid.

| Machine | Technique | Workload | Before | After |
|---|---|---|---:|---:|
| Amstrad CPC | Compute scan line data on writes | 1 frame of R-Type | 7.666 ms | 6.702 ms |
| Amstrad CPC | Skip writes of unchanged values to the color table | Same as above | 6.702 ms | 6.046 ms |
| C64 | Advance voices independently | 1 frame of a competitive game (PAL) | 11.70 ms | 7.04 ms |
| C64 | 8 pixels per cell, specialized scan line words | Same as above | 7.42 ms | 5.55 ms |
| ZX Spectrum | Draw a whole line at once | 1 frame in each of 6 workloads | — | 11.09–16.30% reduction |
| PC-8001mkII SR | Reuse character and color layers independently, among other changes | 300 frames with a real ROM | 4.389 s | 1.859 s |
| Apple IIgs | Skip drawing synchronization for writes with no effect | 1 game frame | 24.3 ms | 12.8 ms |

### Techniques that fell short

- **Adding a test on a frequently used path.** In the PC Engine emulator, testing for event batching on the shared path sped up favorable scenes by about 24% but slowed ordinary scenes by about 1.4%. The adopted version separates the paths.
- **Using a large table.** A 64 KiB table that expanded 2 pixels at a time slowed the PC Engine emulator.
- **Reusing layers on fast-changing screens.** For full-screen updates on the PC-8001mkII SR, 2 of 3 sets of measurements showed a slowdown.
- **Relying only on synthetic scenes.** Changes to C64 audio and drawing reduced time by 38–49% on synthetic scenes but only 7–9% in an actual competitive game. The features used by the game bypassed the fast path. Profiling and correcting those cases reduced the time by 56–57% from the original baseline.
- **Too little benefit.** Optimizing only the inactive parts of the Apple IIgs sound emulation brought the time down from 7.950 s to just 7.786 s.

### Rules to follow

1. **Measure first.** Time each part of the program before deciding where to make changes.
2. **Keep the original implementation.** Use a variable to switch to it as a baseline for comparison.
3. **Compare the old and new results.** Run both versions with the same randomly generated sequence of operations. Compare output, timing and internal state. Verify that the tests detect a deliberately introduced fault.
4. **Measure remaining code space.** Load the complete configuration used in practice before measuring.
5. **Keep measurement conditions consistent.** Stop unrelated work and measure both versions under the same conditions. Alternate versions between runs. Compare runs of the same version too. Treat differences smaller than the variation between those runs as noise.
6. **Measure real usage.** In addition to synthetic loads, examine the time spent in each part of the real program to choose the next target.
7. **Set acceptance criteria in advance.** Decide on the target reduction and the acceptable slowdown in other scenarios before measuring. Once the target is met, the remaining proposals can wait.

### Investigating differences in results

For example, when batching time steps, start both implementations in the same state and write the same settings in the same order. On every read, log the time, input, return value and next event time in both versions. An interrupt can be off by 1 tick even when the final images match.

1. Find the first record that differs. Compare the versions tick by tick from the last matching time. Bring any deferred computations up to the same time before comparing them.
2. Test the instants immediately before, at and immediately after a settings change separately. Also test reading twice at the same time and saving and restoring state.
3. Keep a test with the smallest input that reproduces the problem and the expected result. In the waveform example, comparing the output with `27 27` catches the error of synchronizing after changing the increment.
4. Once the results match, remove logging and measure both ordinary and worst-case workloads. For display updates, compare both average time and the number of frames that missed their deadlines.

## Sources
- FORTH/Σ — [Memory checks (D4)](https://github.com/fukuyori/ForthSigma/blob/44a7433d09dc41fb01aafa2ed8f5c64c2ccb4ec4/docs/DECISIONS.md), [Measurements before and after expanding 10 words](https://github.com/fukuyori/ForthSigma/blob/44a7433d09dc41fb01aafa2ed8f5c64c2ccb4ec4/experiments/slow-words/README.md)

### Emulator performance records

These sources were consulted on 2027-01-01. Links point to the revisions checked on GitHub on 2027-01-02.

- [Apple IIgs optimization techniques](https://github.com/fukuyori/Apple2GSemu/blob/087c9c2684c8a03000cb49f826bc8366f1339528/docs/PERFORMANCE.md), [Performance measurements starting at boot](https://github.com/fukuyori/Apple2GSemu/blob/087c9c2684c8a03000cb49f826bc8366f1339528/docs/PLAYER_SPEED.md)
- [Amstrad CPC optimization plan](https://github.com/fukuyori/AmstradCPCemu/blob/6206f74cc218c827570b805d5baf0ec0fcee560a/docs/PERFORMANCE.md)
- [C64 performance measurements](https://github.com/fukuyori/C64emu/blob/ecb305f150b040d049ca48192aab5ac1fe22d9ea/docs/PERFORMANCE.md)
- [ZX Spectrum optimization results](https://github.com/fukuyori/ZXemu/blob/1fc42944b1f932dbb9a775b4e164c87a55ec4c6f/docs/performance-results.md)
- [PC-8001mkII SR optimization measurements](https://github.com/fukuyori/PC8001emu/blob/94677aeca31d3d7a468598622279304524dff53a/docs/performance-results.md)
- [MSX optimization plan](https://github.com/fukuyori/MSXemu/blob/0d9dd63fecf957dfa79e8dbfe0b0b9e12743dfc8/docs/performance-plan.md)
- PC Engine — [Wait loop acceleration](https://github.com/fukuyori/PCENGINEemu/blob/10619eae3a7edb47ffac93b0b1655aa605a38643/docs/investigations/bra-acceleration.md), [Batching peripheral events](https://github.com/fukuyori/PCENGINEemu/blob/10619eae3a7edb47ffac93b0b1655aa605a38643/docs/investigations/event-batching.md), [Comparison of tables for expanding 2 pixels at a time](https://github.com/fukuyori/PCENGINEemu/blob/10619eae3a7edb47ffac93b0b1655aa605a38643/docs/investigations/forth-optimization-next.md)

### Forth style and implementations

- gforth Factoring Tutorial: https://www.complang.tuwien.ac.at/forth/gforth/Docs-html/Factoring-Tutorial.html
- gforth Locals programming style: https://www.complang.tuwien.ac.at/forth/gforth/Docs-html/Locals-programming-style.html
- Forth Programming Style (TU Wien): https://www.complang.tuwien.ac.at/forth/style-notes/
- Paul Bennett, Forth Coding Rules: https://www.complang.tuwien.ac.at/forth/coding-rules
- Oracle OpenBoot Forth style: https://docs.oracle.com/cd/E19455-01/806-1379-10/appstyle.html
- Factoring in Forth: https://www.ultratechnology.com/forth-factors
- A Beginner's Guide to Forth: https://galileo.phys.virginia.edu/classes/551.jvn.fall01/primer.htm
- Thinking Forth: https://thinking-forth.sourceforge.net
- Rarely are function-local variables in Forth justified: https://dercuano.github.io/notes/forthlocals.html
- ForthFreak UsingVariables: https://github.com/ForthHub/ForthFreak/blob/master/UsingVariables
- comp.lang.forth (PICK/ROLL): https://groups.google.com/g/comp.lang.forth/c/hvXr30y2Tdk
- Ertl, interpreter speed: https://www.complang.tuwien.ac.at/papers/ertl24-interpreter-speed.pdf
- Ficl locals: https://ficl.sourceforge.net/ficl_loc.html
