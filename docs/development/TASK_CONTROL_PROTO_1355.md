# Task 1355 — comparing the effect of W1 on normal builds

English · [日本語](TASK_CONTROL_PROTO_1355.ja.md) · [Index](README.md)

Created on 2026-11-23. This is the English translation of a Japanese report comparing generated code statically.

## 1. Conclusions and scope

**The instruction sequence in the plain variant changed.** In all 4 combinations of Windows x86_64 and Linux x86_64 with ReleaseFast and ReleaseSmall, the plain variant of runOperations differed even after excluding address and symbol name differences. The compiler inlined runOperationsLoop into runOperations, leaving no separate function. In addition to the worker check at entry, differences include the layout of State, the exclusion of cancellation errors from recovery even in the plain variant, register allocation, and instruction placement.

The worker's Cancellation read and its check every 1024 Ops reside in a separate variant. The plain path did not gain the worker's periodic check. However, the additional work across the normal path extends beyond a single read at entry.

The baseline tree was `D:/tmp/forthz-base` and the prototype was `D:/tmp/forthz-1352`. Both had HEAD `35523f676836134c4fbaed19e3d01d2a23ec2a92`. The comparison used the prototype's uncommitted W1 changes. The baseline's `git status --short` was empty at both start and finish. The prototype retained all existing changes and untracked files. The work left the sources, tque, Git refs, and index unchanged and involved no commit, tag, or push.

We collected no speed, elapsed time, or benchmark measurements. Instruction counts refer to lines in static disassembly. They give no execution counts or speed information. This task involved neither functional tests nor launching the executables.

## 2. Conditions, tools, and commands

- Zig 0.17.1 at `C:/Users/n_fuk/AppData/Local/Microsoft/WinGet/Links/zig.exe`.
- LLVM objdump and pdbutil 22.1.8 in `C:/Program Files/LLVM/bin`.
- Windows GNU objdump from GNU Binutils 2.47.20260726 confirmed that function symbols were absent from the PE symbol listing.
- GNU objdump in WSL Ubuntu used GNU Binutils for Ubuntu 2.46, x86_64.
- Python 3.14.3 assisted with extraction, size totals, text differences, and SHA-256.
- Explicit targets were `x86_64-windows` and `x86_64-linux`. Both builds for each target used Zig's baseline CPU setting. No native optimization for features specific to the Windows host CPU was enabled.
- `-Doptimize=fast` selects ReleaseFast and `small` selects ReleaseSmall. Both used `-Ddebug=false -Dstrip=false`.
- Word sets float, files, help, tools, image, graphics, x11, audio, and extension all retained the build.zig default of true. All other capacity settings used matching defaults. The two build.zig files had identical SHA-256 values of `99863ea3298a40159762109d7e135149fb73c42719e8a413d6d47472fffc9982`.
- The same Zig installation on Windows cross-compiled the Linux executables. No separate Zig version in WSL was used. The WSL file utility reported ELF64 x86-64, statically linked, with debug_info, not stripped.

The following PowerShell commands ran with each tree as the current directory. All 8 builds exited with code 0 and no failure output. Both global and local caches stayed inside the specified tree.

```powershell
# $root is D:/tmp/forthz-base or D:/tmp/forthz-1352
$env:ZIG_GLOBAL_CACHE_DIR = "$root/.zig-cache/1355-global"
$env:ZIG_LOCAL_CACHE_DIR = "$root/.zig-cache/1355-local"
zig build -Dtarget=x86_64-windows -Doptimize=fast -Ddebug=false -Dstrip=false --prefix zig-out/1355/windows-fast --summary failures
foreach ($cfg in @(@('windows','small'),@('linux','fast'),@('linux','small'))) {
    zig build "-Dtarget=x86_64-$($cfg[0])" "-Doptimize=$($cfg[1])" -Ddebug=false -Dstrip=false --prefix "zig-out/1355/$($cfg[0])-$($cfg[1])" --summary failures
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
```

The following commands collected the data. The variables `$exe`, `$pdb`, `$start`, and `$end` refer to the variants listed below. For PE, add `0x140001000` to the decimal offset in PDB section 0001 to obtain the start address. Add code size to that address to obtain the end.

```powershell
zig version
llvm-objdump --version
objdump --version
wsl --list --quiet
wsl -d Ubuntu -- sh -lc 'command -v objdump; objdump --version | head -1; uname -m'
llvm-objdump --syms $exe
objdump -t $exe
llvm-pdbutil dump -publics $pdb
llvm-pdbutil dump -symbols $pdb
llvm-pdbutil dump -types $pdb
llvm-objdump -t $exe
llvm-objdump -h $exe
llvm-objdump -d --no-show-raw-insn --x86-asm-syntax=intel --start-address=$start --stop-address=$end $exe
llvm-objdump -d --no-show-raw-insn --x86-asm-syntax=intel --source --line-numbers --start-address=$start --stop-address=$end $exe
wsl -d Ubuntu -- objdump -h -d -Mintel /mnt/d/tmp/forthz-1352/zig-out/1355/linux-fast/bin/sigma
wsl -d Ubuntu -- file /mnt/d/tmp/forthz-1352/zig-out/1355/linux-fast/bin/sigma
```

WSL objdump ran on both linux-fast and linux-small in each tree. PE publics and EXE symbols alone did not identify the target functions, so we used PDB S_LPROC32 records. Since `llvm-dwarfdump` was absent from PATH, we used ELF symbols and LLVM disassembly with source lines for Linux.

We stored aggregation and extraction scripts and raw evidence in the authorized comparison output directory `zig-out/1355/analysis/`. The following sequence repeats the analysis. It does not measure timing.

```powershell
python zig-out/1355/analysis/analyze.py
python zig-out/1355/analysis/compare.py
python zig-out/1355/analysis/evidence.py
python zig-out/1355/analysis/pe.py
python zig-out/1355/analysis/extra.py
python zig-out/1355/analysis/shape.py
```

## 3. Executable and section sizes in bytes

All sizes are in bytes. Differences are W1 minus baseline. With strip=false, Windows stores debug information in a separate PDB while Linux includes it in the ELF file. Avoid direct comparisons of overall size between operating systems.

| Target / optimization | Baseline executable | W1 executable | Difference |
|---|---:|---:|---:|
| windows-fast | 2,447,360 | 2,461,184 | +13,824 |
| windows-small | 1,908,224 | 1,918,464 | +10,240 |
| linux-fast | 10,330,664 | 10,408,264 | +77,600 |
| linux-small | 7,133,424 | 7,195,096 | +61,672 |

### 3.1 Windows PE

Distinguish VirtualSize (content length in memory) from SizeOfRawData (space in the file aligned to 512 bytes). LLVM -h displays raw size for PE sections such as .data, so we also read both fields directly from the PE section headers. The VirtualSize of .data includes zero-initialized storage. Total EXE size includes headers and alignment and excludes the PDB.

| Optimization | Section | Baseline virtual | W1 virtual | Difference | Baseline raw | W1 raw | Difference |
|---|---|---:|---:|---:|---:|---:|---:|
| windows-fast | .text | 1,429,334 | 1,442,502 | +13,168 | 1,429,504 | 1,442,816 | +13,312 |
| windows-fast | .rdata | 974,568 | 975,264 | +696 | 974,848 | 975,360 | +512 |
| windows-fast | .buildid | 90 | 90 | +0 | 512 | 512 | +0 |
| windows-fast | .data | 904,600 | 904,600 | +0 | 1,024 | 1,024 | +0 |
| windows-fast | .pdata | 25,332 | 25,392 | +60 | 25,600 | 25,600 | +0 |
| windows-fast | .tls | 16 | 16 | +0 | 512 | 512 | +0 |
| windows-fast | .reloc | 14,088 | 14,096 | +8 | 14,336 | 14,336 | +0 |
| windows-small | .text | 912,358 | 921,830 | +9,472 | 912,384 | 922,112 | +9,728 |
| windows-small | .rdata | 954,204 | 954,800 | +596 | 954,368 | 954,880 | +512 |
| windows-small | .buildid | 90 | 90 | +0 | 512 | 512 | +0 |
| windows-small | .data | 904,600 | 904,600 | +0 | 1,024 | 1,024 | +0 |
| windows-small | .pdata | 23,904 | 23,976 | +72 | 24,064 | 24,064 | +0 |
| windows-small | .tls | 16 | 16 | +0 | 512 | 512 | +0 |
| windows-small | .reloc | 14,164 | 14,168 | +4 | 14,336 | 14,336 | +0 |

The following PDB file sizes include paths, types, line information, and other data. They do not quantify instructions in the normal path.

| Optimization | Baseline PDB | W1 PDB | Difference |
|---|---:|---:|---:|
| windows-fast | 6,639,616 | 6,680,576 | +40,960 |
| windows-small | 5,021,696 | 5,050,368 | +28,672 |

### 3.2 Linux ELF

The following section sizes come from LLVM -h. The .bss, .tbss, and .relro_padding sections are NOBITS/BSS, so their full sizes need not be stored in the file. The table also includes debug data, symbols, and string tables. Only the overall size includes the ELF header, program headers, section headers, and alignment.

| Optimization | Section | Baseline | W1 | Difference |
|---|---|---:|---:|---:|
| linux-fast | .rodata | 1,028,784 | 1,029,968 | +1,184 |
| linux-fast | .eh_frame_hdr | 14,948 | 14,988 | +40 |
| linux-fast | .eh_frame | 82,856 | 82,556 | -300 |
| linux-fast | .text | 1,282,131 | 1,295,187 | +13,056 |
| linux-fast | .tbss | 262,148 | 262,148 | +0 |
| linux-fast | .got | 0 | 0 | +0 |
| linux-fast | .relro_padding | 3,240 | 1,544 | -1,696 |
| linux-fast | .data | 4,400 | 4,400 | +0 |
| linux-fast | .bss | 1,373,472 | 1,373,472 | +0 |
| linux-fast | .debug_loc | 3,331,248 | 3,358,964 | +27,716 |
| linux-fast | .debug_abbrev | 76,692 | 76,692 | +0 |
| linux-fast | .debug_info | 1,789,878 | 1,806,405 | +16,527 |
| linux-fast | .debug_str | 405,192 | 406,225 | +1,033 |
| linux-fast | .comment | 40 | 40 | +0 |
| linux-fast | .debug_line | 1,126,035 | 1,133,925 | +7,890 |
| linux-fast | .debug_ranges | 555,888 | 564,352 | +8,464 |
| linux-fast | .debug_pubnames | 131,759 | 131,947 | +188 |
| linux-fast | .debug_pubtypes | 181,600 | 183,084 | +1,484 |
| linux-fast | .debug_aranges | 240 | 240 | +0 |
| linux-fast | .symtab | 183,576 | 183,720 | +144 |
| linux-fast | .shstrtab | 232 | 232 | +0 |
| linux-fast | .strtab | 133,099 | 133,269 | +170 |
| linux-small | .rodata | 1,008,816 | 1,009,744 | +928 |
| linux-small | .eh_frame_hdr | 13,692 | 13,740 | +48 |
| linux-small | .eh_frame | 67,836 | 68,112 | +276 |
| linux-small | .text | 818,069 | 827,765 | +9,696 |
| linux-small | .tbss | 262,148 | 262,148 | +0 |
| linux-small | .got | 0 | 0 | +0 |
| linux-small | .relro_padding | 3,832 | 1,080 | -2,752 |
| linux-small | .data | 4,408 | 4,408 | +0 |
| linux-small | .bss | 1,373,472 | 1,373,472 | +0 |
| linux-small | .debug_loc | 1,919,053 | 1,943,562 | +24,509 |
| linux-small | .debug_abbrev | 76,426 | 76,426 | +0 |
| linux-small | .debug_info | 1,245,142 | 1,257,247 | +12,105 |
| linux-small | .debug_str | 404,370 | 405,403 | +1,033 |
| linux-small | .comment | 40 | 40 | +0 |
| linux-small | .debug_line | 757,236 | 763,894 | +6,658 |
| linux-small | .debug_ranges | 193,600 | 197,984 | +4,384 |
| linux-small | .debug_pubnames | 130,748 | 130,936 | +188 |
| linux-small | .debug_pubtypes | 183,211 | 184,695 | +1,484 |
| linux-small | .debug_aranges | 240 | 240 | +0 |
| linux-small | .symtab | 182,520 | 182,688 | +168 |
| linux-small | .shstrtab | 232 | 232 | +0 |
| linux-small | .strtab | 125,719 | 125,916 | +197 |

## 4. Identifying variants and function sizes

With debug=false, the compiler eliminates the counted=true selection. In W1, we identified the target called when the worker marker is null as the plain variant. Function numbers alone did not determine their roles. On Windows W1, `__func_134` is plain and `__func_133` is the worker. The baseline has only `__func_133`. On Linux W1, `__func_170` is plain and `__func_169` is the worker. The baseline has only `__func_169`. Linux symbols have the prefix `forth.State.`.

In ReleaseSmall, the call on the null branch of executeOperations establishes this directly. In ReleaseFast, executeOperations is inlined into executeWord, where we confirmed the same call on the null branch. No combination among the 4 has a separate runOperationsLoop symbol. On Windows the PDB contains an inlinee record for runOperationsLoop. On Linux the disassembly with source lines maps the loop body to runOperations. Both the PDB information and State sizeof came from debug information with strip=false. We therefore compare the entire runOperations function without assigning a separate byte count to the loop alone.

The table gives start addresses, code sizes or ELF symbol sizes, and static instruction line counts. The normal path comparison excludes W1's worker variant. Sizes include the prologue, epilogue, recovery paths, and NOPs.

| Configuration | Variant | Baseline address | W1 address | Baseline bytes | W1 bytes | Difference | Baseline instruction lines | W1 instruction lines |
|---|---|---|---|---:|---:|---:|---:|---:|
| windows-fast | executeWord | 0x140041710 | 0x140041730 | 2,515 | 2,729 | +214 | 549 | 591 |
| windows-fast | executeOperations | inline | inline | — | — | — | — | — |
| windows-fast | runOperations plain | 0x1400420f0 | 0x1400421e0 | 11,295 | 10,051 | -1,244 | 2,157 | 1,906 |
| windows-fast | executeBuiltin | 0x14004b430 | 0x14004e910 | 21,033 | 21,033 | +0 | 4,433 | 4,433 |
| windows-small | executeWord | 0x14003876c | 0x14003877d | 1,323 | 1,510 | +187 | 329 | 357 |
| windows-small | executeOperations | 0x140038c97 | 0x140038d63 | 86 | 116 | +30 | 25 | 33 |
| windows-small | runOperations plain | 0x140038ced | 0x140038dd7 | 8,675 | 7,995 | -680 | 1,768 | 1,604 |
| windows-small | executeBuiltin | 0x14003e5bc | 0x140040a17 | 119,323 | 119,331 | +8 | 24,425 | 24,427 |
| linux-fast | executeWord | 0x115add0 | 0x115b190 | 2,474 | 2,596 | +122 | 538 | 565 |
| linux-fast | executeOperations | inline | inline | — | — | — | — | — |
| linux-fast | runOperations plain | 0x115b780 | 0x115bbc0 | 10,865 | 11,051 | +186 | 2,177 | 2,202 |
| linux-fast | executeBuiltin | 0x1164650 | 0x1167dd0 | 21,157 | 21,157 | +0 | 4,429 | 4,429 |
| linux-small | executeWord | 0x1146415 | 0x1146903 | 1,280 | 1,437 | +157 | 313 | 348 |
| linux-small | executeOperations | 0x1146915 | 0x1146ea0 | 86 | 115 | +29 | 25 | 33 |
| linux-small | runOperations plain | 0x114696b | 0x1146f13 | 8,172 | 8,032 | -140 | 1,728 | 1,693 |
| linux-small | executeBuiltin | 0x114bdd2 | 0x114e7e5 | 118,434 | 118,434 | +0 | 24,741 | 24,742 |

The W1 worker sizes in bytes were 12,781 for Windows fast, 8,528 for Windows small, 11,270 for Linux fast, and 8,266 for Linux small. They establish the existence of a dedicated variant. Worker size alone cannot account for the total increase.

## 5. Instruction differences and their causes

### 5.1 Comparison method and treatment of address differences

Each `analysis/<tree>-<config>/` directory contains raw `.asm` files, `.source.asm` with source lines, auxiliary `.norm` files, `symbols.txt`, `sections.txt`, and, on Windows, `types.txt`. Each `<config>-<function>.diff` is a unified diff after normalization. Windows PDB type information records State field offsets.

Normalization removed leading instruction addresses and display-only `<symbol+offset>` annotations. It replaced direct branch targets with relative positions within a function or callee names and replaced RIP-relative data displacements with DATA. Plain and worker targets retained distinct names. State offsets, stack offsets, register names, and ordinary immediate values remained visible. Adding instructions can shift LOCAL positions within functions. External function numbers, unresolved ADDR values, and jump table addresses can also produce superficial differences. A diff line count therefore does not count actual changes. Replacing a displacement with DATA cannot establish that referenced data contents match.

An additional comparison in shape.py masked all immediate values and displacements in Windows executeBuiltin. This diagnostic separates layout differences from changes to opcodes, registers, and ordering. It cannot prove identical code. The findings below rely on the raw disassembly and its mapping to source.

### 5.2 executeOperations retains a branch on normal entry

The excerpt below is from Windows ReleaseSmall. The null branch of W1 selects plain. The baseline calls a single variant without this cmp and conditional branch.

```asm
; W1 executeOperations
140038d8a: cmp  qword ptr [rcx + 0x463d80], 0x0 ; worker_cancellation
140038d95: je   0x140038da8
140038da1: call 0x14003e6cf                     ; worker
140038da6: jmp  0x140038db7
140038da8: lea  r9, [rbp - 0x8]
140038dac: mov  dword ptr [r9], eax
140038daf: mov  rcx, rsi
140038db2: call 0x140038dd7                     ; plain
```

Linux ReleaseSmall likewise compares `[rdi + 0x463d80]`, calls `0x1146f13` (plain) on null, and calls `0x114c5a9` (worker) otherwise. In ReleaseFast the check remains in executeWord even after the compiler removes the separate function. Linux fast shows the cmp at `0x115b328`, the je at `0x115b330`, the worker call at `0x115b33b`, and the plain call on the null branch. Losing a separate symbol therefore does not imply removal of the extra check.

### 5.3 executeWord adds a separate check and rejection path

The extra read and branch correspond to `if (self.worker_cancellation != null) try self.checkWorkerWord(id);` at `src/forth.zig:1555`. The following excerpt is from Windows fast.

```asm
140041757: mov  r14, qword ptr [rcx + 0x463d80]
; Look up the word
1400417a6: test r14, r14
1400417a9: je   0x14004181a ; Skip rejection logic on null
; Scan synonyms, check kind/has_does, and call checkWorkerBuiltin
```

This check is separate from the entry check in executeOperations. It also affects executeWord during ordinary interpretation and reentry from native code. The rejection logic runs only on the non-null branch. Plain execution does not scan the rejection set each time. On Linux, test/je and the rejection logic map to the same source line. Size differences also include inlined executeOperations and changes in layout and register allocation.

### 5.4 State layout changes displacements for fields with the same names

The values below come from Windows fast PDB LF_MEMBER records. They show changes to actual memory operands that cannot be explained by relocated link targets or renamed symbols.

| State field | Baseline offset | W1 offset |
|---|---:|---:|
| words | 0x163dd8 | 0xfd0 |
| code | 0x16e8 | 0x301aa8 |
| data_depth | 0x1031b0 | 0x4033c0 |
| backtrace_suppression | 0x1484b0 | 0x4486a0 |
| frame_depth | 0x163b40 | 0x463d58 |
| catch_depth | 0x163b58 | 0x463d70 |
| worker_cancellation | Absent | 0x463d80 |
| halted | 0x550b44 | 0x550b4c |

Both baseline and W1 define State as an ordinary `struct`. The PDB confirms different layouts. The change goes beyond adding 8 bytes to every field offset. Both have a State sizeof of 6,777,936 bytes despite different internal layouts. The compiler's internal reasons for changing the layout were outside this analysis.

For example, both Windows fast versions of executeBuiltin have 21,033 bytes and 4,433 instruction lines, yet the following operands differ.

```diff
-cmp byte ptr [rsi + 0x163940], 0x1
+cmp byte ptr [rsi + 0x463b40], 0x1
-mov rax, qword ptr [rsi + 0x163938]
+mov rax, qword ptr [rsi + 0x463b38]
-mov qword ptr [rsi + 0x463db8], rax
+mov qword ptr [rsi + 0x463dc0], rax
```

Masking immediate values and displacements yielded matching opcode, register, and instruction order sequences for Windows fast executeBuiltin. The displacements above represent genuine differences, so this comparison cannot establish identical instruction sequences. Linux fast executeBuiltin also matches in size and instruction line count but differs in the normalized comparison that retains State displacements.

### 5.5 Plain runOperations and the inlined loop differ in recovery and register allocation

Plain and worker are separate variants, yet the entire plain instruction sequence differs from baseline. The start of Windows fast shows the following actual changes.

```diff
-sub rsp, 0x228
+sub rsp, 0x238
-mov rax, qword ptr [rcx + 0x163b58]
-mov qword ptr [rbp + 0x100], rax
+mov r11, qword ptr [rcx + 0x463d70]
 ; The compiler now uses r11 to hold catch depth, previously kept mainly on the stack
```

The loop's Op fetch also differs in State.code displacement, destination register, and block placement. Baseline uses `lea r8,[rsi+0x16e8]` and `mov rdx,[r8+rcx]`. W1 uses `lea rdx,[rsi+0x301aa8]` and `mov r15,[rdx+rcx]`. Differences therefore extend beyond the entry and end of the function. In all 4 combinations the plain size and instruction line count changed.

In W1 at `src/forth.zig:1941`, the exclusion of TaskCancelled from recovery lies outside the worker comptime condition, so the compiler emits it for plain as well. The following source-mapped excerpt from Linux fast shows the difference.

```asm
; Baseline — Quit / StepLimit
115e020: cmp   r13w, 0x2f
115e025: je    0x115e1aa
115e02b: movzx eax, r13w
115e02f: cmp   eax, 0x4f
115e032: je    0x115e1aa
; W1 plain — Quit / StepLimit / TaskCancelled
115e1e0: movzx eax, di
115e1e3: add   eax, -0x2f
115e1e6: cmp   eax, 0x21
115e1e9: ja    0x115e1ff
115e1eb: movabs rcx, 0x300000001
115e1f5: bt    rcx, rax
115e1f9: jb    0x115e6ad
```

The sequence of comparisons and bit tests itself changed. The expanded error check can be traced from the source line to machine code. Changes in register allocation, instruction scheduling, and block layout are also visible. This analysis did not isolate how much each difference came from the added State field or the changed recovery condition. **Hypothesis. These changes likely affected optimization decisions.** Rebuilding with isolated source modifications was outside the authorized scope.

The Windows fast worker fetches a token from `[State+0x463d80]` and executes a sequence including `movzx eax, byte ptr [rax]`, `mov r14d,0x400`, and `test al,0x1`. Raw disassembly and the mapping to the source's comptime separation confirm that the corresponding plain loop contains neither this periodic worker check nor a call to checkWorkerOp. Since x86_64 acquire reads can compile to ordinary loads, the absence of a lock instruction alone could not establish separation.

### 5.6 ReleaseSmall executeBuiltin can differ in instructions even at equal size

Windows small changed from 119,323 to 119,331 bytes. Both Linux small versions have 118,434 bytes. The Linux small static instruction count changed from 24,741 to 24,742 lines despite the same size.

In the Windows small THROW reverse lookup loop, the baseline scan starts with `lea r8,[rdx+0x10]`. W1 includes the following sequence.

```asm
1400561af: cmp rdx, 0x300
1400561b6: je  0x14005afc9
1400561bc: mov r8, rdx
1400561bf: add rdx, 0x10
1400561c3: cmp r8, 0x2f0
1400561ca: je  0x1400561af
```

This corresponds to `if (entry[0] == error.TaskCancelled) continue;` in `src/core/words_system.zig` and the extended error table. Inlining lower-level built-ins incorporates those changes into executeBuiltin even without a worker marker check in executeBuiltin itself. Windows small also showed reordered loads and a change from `movdqu` to `movdqa`. The latter changes the instruction's treatment of memory alignment. The reasons behind the individual optimization decisions remain undetermined. Linux small differences also include the THROW scan, offsets, and instruction placement. Symbol names and addresses alone cannot account for all the changes.

## 6. Remaining issues and evidence for 1357

1. W1 separates periodic worker checks from the plain loop, but the normal code fails the identical-machine-code condition. Assess the added entry branch and executeWord check, plain recovery handling, State reference displacements, and optimized instruction placement.
2. The total .text increase includes the worker variant and shared functions. The smaller Windows plain variant cannot establish faster execution or zero overhead. Avoid estimating timing costs from executable growth.
3. The original comparison omitted ReleaseSafe because both ReleaseFast and ReleaseSmall already showed changes. On 2026-12-31, a ReleaseSafe comparison of the adopted implementation (`6f5d596`) with the immediately preceding version confirmed that the normal path changed. The differences were confined to State displacements, instruction ordering, and the check that keeps TaskCancelled from being caught. This report excludes strip=true, reduced word sets, other CPUs, and other ABIs. The supported Zig version was 0.17.1. Other versions were outside the checks.
4. Linux coverage was limited to cross-compilation and static analysis in WSL. It did not check startup, functionality, cancellation, or concurrent isolation in WSL. Repeating Windows functional tests was also outside this task.
5. At the user's direction on 2026-12-31, we omitted checks of the separate contributions of the State addition and the error set/recovery changes, the compiler's internal allocation decisions, and semantic equivalence across all functions and data. Normalized matches alone cannot establish the identity of unexamined data.
6. These findings inform the explicit decision in 1357 on whether the normal path must retain its instruction sequence or whether the changes observed here are acceptable. This task alone cannot determine preference among W1/W2/W3, adoption, or size limits. The evidence supports no conclusion about speed or timing.
7. To bring generated code closer to its original form, examine State layout effects, the TaskCancelled recovery exclusion still present in plain, runtime rejection in executeWord, and where entry selection occurs. These are follow-up considerations. This task made no source changes.

## 7. Evidence locations and scope

- Build outputs are in `zig-out/1355/{windows,linux}-{fast,small}/bin/` in both trees.
- Aggregate results are in `zig-out/1355/analysis/results.json` and `pe-sizes.json` in the prototype tree.
- Raw disassembly is in `analysis/<tree>-<config>/*.asm`. For Linux, `wsl-objdump.txt` in the same directory contains the complete GNU objdump output.
- Individual differences are in `analysis/<config>-<function>.diff`. Section 4 maps function numbers to variants.
- Hashes are in each configuration's `sha256.txt`. The final source check is in `analysis/<tree>-source-hashes.json`.
- This file was the only document changed by the task. All auxiliary scripts and analysis results stayed within the authorized build output directory. No packages or installers were built.

### SHA-256 values of executables

| Configuration | Baseline | W1 |
|---|---|---|
| windows-fast | `0f7dba0cebcc3c8b4cb8ebfa8effc69810abe3084187caedee8db7243497a491` | `91d4516b587aeb0a442587530c8bf469a4039038c5cc5c3597753b0550f5b19b` |
| windows-small | `0ecabfd79b8cc1eab73f03c459aa4dd6dca1604373916963147dd7a59ad90b95` | `d28700926e605a965bfa46d68dd4eb87dca27ceb312279c5a9d3e51e5deff163` |
| linux-fast | `8d5581e18d71780263838add8071a5c70597ef11c676e7c338bce451b252324b` | `616f2b047d49f08dd73ea9f28e085b5ddc218fd789aafe7192537cad6a25a187` |
| linux-small | `49698e018475c1f40b68cb466a5e45faf965791648eb8521cca1f9e99806f022` | `50c5525484a689f5af784ea6d973ec0e26997eea004403e2860338c62d023b5f` |
