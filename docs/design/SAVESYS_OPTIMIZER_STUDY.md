# A proposed optimizer for executables produced by SAVESYS

English · [日本語](SAVESYS_OPTIMIZER_STUDY.ja.md) · [Index](README.md)

Written on 2026-12-13. This study examines an idea from Lemon. It records no user decision. The initial study involved no implementation, prototype or new measurements. Figures came from existing documents. Conjectures and questions awaiting verification are marked as such. Codex reviewed the first draft. We checked the findings against the code and incorporated them here.

## 1. Requirements from the user

| Item | Requirement |
|---|---|
| Goal | Speed up emulators and similar programs. |
| Scope | Change the underlying structures that impose overhead even after rewriting the Forth source of existing emulators. |
| Optimization | Irreversibly transform the representation of words and variables. |
| Output | An executable without debug information. |
| Form | A standalone tool that reads a SAVESYS executable and produces an optimized executable. SAVESYS itself stays unchanged. |

This approach preserves Forth syntax as required by section 4.2 of `docs/emu/arduboy/NATIVE_CORE_STUDY.md`. The tool transforms saved images without adding syntax or words to user programs.

## 2. Current SAVESYS and image behavior verified in the source

### 2.1 Executable layout

- In `src/main.zig:2952`, `saveExecutableImage` copies the first `base_len` bytes of the running Sigma executable verbatim, then appends the dictionary image and a footer.
- `src/host_saved_image.zig:7-18` defines the footer as the eight bytes `SIGEND01`, followed by image length (u32) and base length (u64). `footer` checks the envelope and `inspect` checks words and instructions.
- Startup reads the last 20 bytes (`src/main.zig:2530-2534`). A missing `SIGEND01` means there is no image and does not raise an error.
- SAVESYS copies the running executable, so the machine code is identical to that of its source Sigma. Distribution builds already use `-Doptimize=fast` (`scripts/build-release.ps1:51`, `scripts/build-release.sh:124`). Running SAVESYS with such a build leaves no higher Zig optimization level to select.

### 2.2 Stored and runtime representations

The instruction sequence in the image differs from the sequence that runs.

- On save, `src/core/image_encoder.zig:34-48` reverses inlining into ordinary calls and branches. It also turns specialized variable instructions back into ordinary calls.
- On load, `src/core/image_restore.zig:96-101` reconstructs specialized calls and local-variable operations, fused variable accesses and inlining.

The tool therefore has two distinct concerns.

- **Transforming the stored instructions.** This determines what the tool writes into the image.
- **Rebuilding the runtime representation.** This determines what the base executable constructs when loading the image.

The existing base cannot read a new representation. Passing transformed instructions through the existing encoder would restore the ordinary form.

### 2.3 Existing optimizations

- Short-word inlining (`src/core/inline_calls.zig`). The limit is four instructions (`max_body = 4`). Exclusions include locals, `EXECUTE` and branches (lines 28–41). Guard instructions enforce call depth.
- Fused variable accesses. Sigma fuses `X @`, `X !` and `X +!` (`src/forth.zig:1623-1652`, `src/core/fast_loop.zig:231-261`). The second instruction remains in place. Only the fast loop skips it. This applies to `VARIABLE` and excludes addresses defined with `CONSTANT`, such as Arduboy's `AB@CPU-XT` (`src/forth.zig:1535-1538`).
- The source already includes the Arduboy changes from 1606–1609 (`docs/development/HANDOFF.md:285-288`). Task 1609 inlined decoding and the entry to `IRQ-POLL`.

## 3. Overhead that remains after rewriting the source

### 3.1 Arduboy

The Arduboy CPU loop (`emu/arduboy/cpu.fs:322-329`, `347-379`) incurs these costs per instruction.

| Cost | Location | Details |
|---|---|---|
| ① Compute the decode cache row and copy fields into working storage (`AB@CPU-XT !`, `AB@CPU-D !`, etc.) | `AB@CPU-DECODE` | `AB@CPU-XT` and its peers are `CONSTANT` addresses within the nine cells of `AB@CPU-OPERANDS` (`cpu.fs:4-13`). Lines 283 and 354 write them together with `MOVE`. Section 2.3's variable fusion does not apply. |
| ② Call the instruction body indirectly with `AB@CPU-XT @ EXECUTE` | Lines 326 and 368 | The execution token comes from the decode cache. |
| ③ Add cycles (`AB@STATE-CYCLE +!`) | Lines 329 and 371 | This state persists. Readers include `AB-CYCLES@` (`emu/arduboy/state.fs:48`), interrupt timing checks (`peripherals/irq.fs:23`) and USB (`peripherals/usb.fs:26`). |
| ④ Call the bus handler indirectly with `AB@BUS-TICK-XT @ EXECUTE` | Lines 329 and 371 | A variable holds the execution token. |
| ⑤ Check interrupts and the next event (`AB@STATE-ACK-XT @ EXECUTE`, `AB@STATE-NEXT-XT @ EXECUTE`) | Lines 313, 322 and 379 | Same as ④. |

The loop runs inside `CATCH` (`cpu.fs:342`, `381`).

The decision for 1505 (`docs/design/DECISIONS.md:1156-1167`) reports a 4.4% reduction in time after rewriting the top three words to pass values on the stack. Adding the new variable mechanisms (proposals 1 and 2) brought the reduction to 5.3%, an extra 0.9 percentage points. This work left ②, ④ and ⑤ untouched.

### 3.2 NES and ZX

NES (`emu/6502/cpu.fs:278`) and ZX (`emu/z80/cpu.fs:425`, `429`) primarily use `EXECUTE` on tokens retrieved from tables. Their design differs from Arduboy's decode cache. Investigate each CPU individually before applying ①–⑤.

## 4. Tool design

### 4.1 Input and output

- Input is an executable produced by SAVESYS.
- Output is a separate optimized executable. Keep the input intact.

### 4.2 Proposed steps

1. Read the input footer and extract the image.
2. Verify the checksum and ABI using existing code (`format.parse`, `host_saved_image.inspect`).
3. Transform the stored instructions and representations of words and variables (section 5).
4. Replace the original base with a dedicated base for optimized images (section 4.3).
5. Write that base followed by the transformed image and a footer identifying the optimized format.

### 4.3 Base executable for optimized images

Removing debug support alone would leave two requirements unmet. A dedicated base must do both of the following.

- Recognize an optimized footer, for example `SIGEND02`. The current base recognizes only `SIGEND01` and treats any other signature as absence of an image (section 2.1).
- Read the new representations of words and variables and reconstruct the runtime form (section 2.2). The current base rejects runtime-only instruction tags on load (`src/core/image_format.zig:345`).

The set of vocabularies in the base also matters.

- Build with `-Ddebug=false`, omit unnecessary vocabularies with options such as `-Dtools=false` and `-Dhelp=false`, and distribute the base with the tool.
- Successful loading does not establish that a program will run. `src/core/image_features.zig:3-10` checks additional built-ins and direct built-in instructions but permits calls to reserved core words. Executing a core word in an omitted group gives `INVALID EXECUTION TOKEN` (`docs/manual/USER_MANUAL.ja.md:18`). This also applies through tokens passed to `EXECUTE`.
- All additional built-ins undergo checks regardless of use.
- The initial study had no timing data for `-Ddebug=false`. Measurements on 2026-12-31 found no overall VM speedup. On Windows (Ryzen 7 7700) we ran all 18 workloads in `scripts/benchmark-runtime.py` on the same CPU, alternating builds five times each in two rounds. The geometric means of the medians differed by −0.7% and −0.5%, indistinguishable from same-build differences of +1.1% and +0.5%. Integer and floating-point arithmetic took 6–10% less time, while locals and `EXECUTE` took 6–11% more. Machine-code layout is a possible explanation.

### 4.4 Stripping information from the image

Disabling debugging in the base leaves information in the image.

- Each word (`Word`) retains its source location (`src/core/defs.zig:1373-1377`). The encoder saves words, names and the source file table (`src/core/image_encoder.zig:30-32`, `52-55`).
- `REQUIRE` uses that source file table to track loading (`src/core/memory_map.zig:134-148`).

Consider removal of debugging in the base separately from stripping source locations and file information in the image.

### 4.5 Where to implement the tool

One option is a separate build target in this repository, for example `zig build optimizer`, reusing image code in `src/core/` such as `image_format.zig`, `image_restore.zig`, `image_encoder.zig` and `decompiler.zig`. Sharing code reduces format drift. However, changes to ABI signatures or enum values may still compile when function types remain unchanged (`src/core/image_format.zig:426-445`). Compilation alone cannot establish format compatibility.

Another option is Forth. We found no public words to read and write arbitrary VM instructions. `@` and `!` access logical memory. The VM code array is separate (`src/forth.zig:216`, `2947-2985`). `COMPILE,` only appends instructions (`src/core/words_defining.zig:65-69`). A Forth tool would read the saved file as bytes.

## 5. Candidate transformations and their preconditions

None of these transformations has been prototyped. Their expected effects are conjecture.

### 5.1 Conditions shared by all transformations

- **Exceptions and control flow.** `CATCH` retains a continuation and frames (`src/forth.zig:1929-1943`). On an exception it restores frames, call depth and local storage (`1990-1998`). Removing calls or merging words must preserve `CATCH`/`THROW`, `EXIT`, loop exits, local storage and return destinations even without debugging.
- **Call depth.** Both ordinary and inline calls raise `ReturnStackOverflow` at the limit (`src/core/fast_loop.zig:110`, `605-607`). Chains of `DEFER` also count toward depth (`src/forth.zig:1961-1965`). The optimized executable must preserve this behavior because `CATCH` can observe it. Branch targets, `DOES>` entry points and code capacity impose further constraints (`src/core/inline_calls.zig:75-88`, `src/core/memory_map.zig:25`).
- **Remapping word numbers and addresses.** Variables, constants and numeric `LITERAL` values may contain execution tokens or addresses that limit remapping (`docs/manual/USER_MANUAL.ja.md:1007`). The design never infers pointers from raw cells (`src/core/address_registry.zig:1`). Loading processes only explicit relocation tables (`src/core/image_restore_plan.zig:58-83`). To compact word numbers or data, either preserve their original positions or reject inputs for which safe remapping cannot be established.
- **Tasks and workers.** Task snapshots use the public `SAVE` encoder (`src/core/task_snapshot.zig:85-97`) and restore into a worker (`263-265`). They rely on name lookup and per-VM word numbers (`274-275`). Workers also enforce permissions (`src/forth.zig:1715`). Disabling `SAVE` in the output may still leave a need for internal snapshots. Check whether optimized representations can be copied and restored, and account for per-worker state, name lookup and permissions.

### 5.2 Words

| Candidate | Additional conditions beyond section 5.1 |
|---|---|
| Raise the four-instruction inlining limit and reduce guards | Prevent word redefinition in the output and preserve the observable depth limit. |
| Remove indirect call and return overhead in ② by placing instruction bodies directly in a dispatch table | Identify all possible execution tokens passed to `EXECUTE` at save time. The decode cache fills at runtime, so a way to establish this set is needed. |
| Replace token variables in ④ and ⑤ with direct calls or inline code | Prevent writes after startup. Prove this from the program at save time or enforce it at runtime. |
| Replace `DEFER` with a direct call | Ensure the target cell cannot change. Check `IS`, `DEFER!` (`src/core/words_defining.zig:50-55`), completion of `:IS` (`src/core/words_value_extensions.zig:45-48`), writes via the storage address (lines `66-84`) and temporary behavior changes. |
| Remove unused names and words | This reduces file size. The user waived timing checks on 2026-12-31 while the tool was still under consideration. |

### 5.3 Variables and working storage

| Candidate | Additional conditions beyond section 5.1 |
|---|---|
| Fuse `@` and `!` on addresses defined by `CONSTANT`, such as Arduboy's `AB@CPU-XT`, as in section 2.3 | Restrict this to accesses outside existing fusion. Check aliases, range writes such as `MOVE` and references from callees. |
| Keep storage used only between decode and execution (①) in VM locals | The address must never escape to other words. Handle bulk writes by `MOVE` (`cpu.fs:283`, `354`) and references from callees. |
| Treat variables that remain unchanged after startup as constants | Establish immutability as for token variables in section 5.2. |

Exclude the cycle count in ③ from local storage because other words read it (section 3.1).

## 6. Restrictions on the output

The irreversible transformation would make the following unavailable.

- `SEE`, `LOCATE` and backtraces.
- `SAVE` and `SAVESYS`.
- Dictionary lookup by name, including `FIND` and runtime `'`, because names may have been removed.
- Interactive Forth entered via `--sigma --no-app`, depending on retention of the compiler in the base.

Reject any input carrying an optimized footer.

## 7. Open questions

| Topic | Considerations |
|---|---|
| Selecting the base | Match the input OS and CPU. Infer them from the original executable format (PE, ELF or Mach-O) or ask the user to specify them. |
| Images and OS/CPU combinations | Images store `Word` and `Op` using the native ABI (`docs/spec/IMAGE_FORMAT45.md:5`). Loading checks endianness, sizes and ABI signatures (`src/core/image_format.zig:173-174`). With no OS marker, a base on another OS with the same ABI may be able to read the structure. Host features, libraries and applications can still behave differently. |
| Version alignment | The replacement base requires the same image ABI version. Match the versions of the tool, base and Sigma that created the input. Reject ABI mismatches. |
| Runtime definitions | Arduboy's `emu/arduboy/fast.fs:216-229` defines frequently executed traces at runtime using `:NONAME`, `EVALUATE` and `MARKER`. Options are (a) retain the compiler and leave runtime definitions unoptimized, (b) remove fast.fs if the tool makes it redundant, or (c) reject such programs. |
| Load-time `EVALUATE` | Both the 6502 (`emu/6502/cpu.fs:178-180`, `243`, `275-281`) and Z80 (`emu/z80/cpu.fs:239`, `249`, `310-311`, `341`, `370`, `418-431`) use `EVALUATE` to generate instruction words. Both finish at load time in normal execution. Users may call the generators again later. |
| Execution profiles | One idea is to run the input with `--profile` and transform only hot paths. A debug-enabled base accepts `app --sigma --profile -- …` even when the executable registers `APP-ENTRY!` (`src/main.zig:2740-2749`, `2853-2859`, `3974-3986`). Profiling inhibits inlining, so instruction counts differ from normal execution (`docs/manual/USER_MANUAL.ja.md:182`). |
| macOS signing | SAVESYS does not re-sign its output (`src/main.zig:2989-3009`, `src/host_saved_image_native.c:97-115`). `scripts/sign-and-notarize-macos.sh` handles distribution binaries and packages. Since the base reads the last 20 bytes, verify that it can still recognize the image after signing. |
| Equivalence testing | Run both executables with identical input and compare results. For an emulator, a possible test is to compare the screen and state after a fixed number of frames (proposal). |

## 8. Expected impact

- The 1505 prototype reduced time by 5.3% across the top three rewritten words (section 3.1). This does not establish an upper bound for changing variable representation. The user waived measurement of this tool's scope and impact on 2026-12-31 while the tool was still under consideration.
- Task 1505 left ②, ④ and ⑤ untouched. Only a prototype and measurements can establish the benefit.
- The source already includes Arduboy changes 1606–1609 (section 2.3). Use that source as the baseline.

## 9. Decisions for the overall study

| Decision | Evidence | Current assessment |
|---|---|---|
| Whether to build the tool | Section 8 | Requires a prototype and measurements. |
| First transformation to try | Section 5 | Token variables in ④ and ⑤ may have the simplest preconditions to establish (conjecture). |
| Optimized base | Section 4.3 | Needs a dedicated footer and a reader for new representations. How much to share with the current base remains open. |
| Image stripping | Section 4.4 | First examine how `REQUIRE` tracks loaded files. |
| Tasks and workers | Section 5.1 | Open. |
| Treatment of fast.fs | Section 7, options (a)–(c) | Open. |
| Zig or Forth for the tool | Section 4.5 | Open. |
| Vocabularies in the base | Section 4.3 | Decide after measuring the effect of `-Ddebug=false`. |
