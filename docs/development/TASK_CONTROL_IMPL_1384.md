# Task 1384 — Reducing W1's impact on the normal path

English · [日本語](TASK_CONTROL_IMPL_1384.ja.md) · [Index](README.md)

Created 2026-11-24. This report describes improvements to W1 and a static comparison of generated code.

## 1. Findings and scope

The normal path has no added periodic per-instruction cancellation checks. Only the worker=true instantiation checks worker Ops and performs an atomic read every 1024 Ops.

Removed runtime worker detection from executeOperations. A comptime worker argument now propagates from runAsWorker through word execution, recursion and compiled loops. The added worker_cancellation field moved out of State into a context on the executing thread's stack. Excluding internal cancellation from the regular numeric THROW table at compile time eliminated the runtime exclusion branch.

**The executeWord reentry check and the check that keeps normal CATCH from catching cancellation remain.** They preserve the existing contract in which a callback in a normal VM's CATCH calls runAsWorker and propagates the resulting internal cancellation through the same RuntimeError. Some additional checks remain on normal paths. This report makes no claim of identical machine code or acceptable timing cost.

The baseline is D:/tmp/forthz-base and the implementation is D:/tmp/forthz-1352. Both have HEAD 35523f676836134c4fbaed19e3d01d2a23ec2a92. Work started from the existing uncommitted W1 and retained changes from other tasks. Baseline sources were unchanged. Access to bench-1356/ and zig-out/1355/ was read-only. No commits, tags, branch creation, pushes or tque changes were made.

The basis is the user's decisions in CORE_EXTENSION_DESIGN_DECISIONS.md, TASK_CONTROL_METHOD_DECISION.md section 8, TASK_CONTROL_DETAILED_PLAN.md sections 4.1 and 9, TASK_CONTROL_AUDIT_REENTRY.md, TASK_CONTROL_AUDIT_ALLOWED_SET.md and PROTO_1352–1356. TASK_CONTROL_STATE_MACHINE.md did not exist at the time of inspection. This task did not implement Snapshot, TaskManager, submission checks or collection mechanisms. It added or finalized no public Forth words or public error values.

## 2. Files changed and reasons for editing existing files

The following changes are relative to W1 at the start of this task. The full git diff also includes preexisting changes from other tasks.

| File | Changes and rationale |
|---|---|
| src/core/task_context.zig (new) | Implements a threadlocal current scope and a stack-based Context holding VM identity, token and parent scope to handle reentry, nesting of different VMs and restoration without enlarging State. |
| src/core/task_policy.zig (new) | Moves W1's worker boundary rejections here, adds the approved DO-family rejections and generates the numeric THROW table at compile time. The full allowed set remains outside its scope. |
| src/tests/task_control_1384_test.zig (new) | Adds 5 tests covering native reentry via direct executeWord, wordInLoop fallback and aliases, nested scopes and thread isolation, DO-family rejection and the already-cancelled non-colon entry added during review. |
| src/forth.zig | Threads the comptime execution mode through runAsWorker, executeWord, executeColon, executeOperationsMode, wordInLoop and their call sites. Sharing the executor body avoids hand-written duplication and semantic drift from normal execution. Replaces the additional State field with workerCancellation(). |
| src/core/exception_registry.zig | Uses workerCancellation() for the existing ban on diagnostic callbacks in workers to keep callbacks that swallow cancellation disabled. |
| src/core/words_system.zig | Uses numeric_throw_codes for numeric THROW lookups and removes the in-loop TaskCancelled exclusion. Retains the CatchContext bypass condition. |
| src/tests/task_control_w1_test.zig | Replaces field references with workerCancellation() in 12 existing W1 tests while preserving requirements and watchdogs. |
| src/forth_test.zig | Registers the new tests in 1 line. |
| This report (new) | Records improvements, static comparisons, tests and outstanding decisions. |

This work leaves W1's internal TaskCancelled and provisional diagnostic value -282 in defs.zig and error_reporting.zig unchanged. Numeric -282 still cannot generate TaskCancelled. No third-party code or library dependencies were added.

## 3. Design choices

### 3.1 Dedicated entry and reentry

runAsWorker sets up Context, checks for cancellation on entry and calls executeWordMode(true) directly. A pending request returns TaskCancelled before even native (builtin) or data words run. This entry check applies only to workers. defer restores the parent context on success, rejection, cancellation or any other error. Forward, synonym and colon execution inherit the same comptime mode. For workers, wordInLoop's general-word fallback calls executeWordMode(true) directly. Selection of executeOperationsMode also occurs at comptime. Normal entry never examines the token. Workers never select counted.

Only the path where a native callback calls the existing executeWord looks up the VM's worker context at runtime. Forcing plain execution here would let native reentry escape to the normal path, so the check remains. After review, normal wordInLoop also calls executeWordMode(false) directly. TLS mode dispatch remains in executeWord, the exposed internal entry point used by native callbacks. It adds no public Forth word.

Context lookup walks from the current scope through its parents, matching VM addresses. Nesting different VMs preserves the outer VM's marker. Nesting the same VM selects the innermost token. Only the owning thread sets and restores scopes. A requesting thread calls only Cancellation.request() and never accesses Context or State. The API neither transfers scopes between threads nor permits concurrent execution on one State. The caller retains the token and VM until the synchronous call returns.

Context.leave() checks nesting with std.debug.assert(current == self). ReleaseFast removes the assertion and assigns self.previous to current even when nesting is invalid. The owning thread must call leave exactly once in reverse order of enter. Violations invalidate guarantees about the Context chain and safe recovery. These tests cover restoration with correct nesting.

### 3.2 State layout

The struct section of the official Zig 0.17.1 language reference in doc/langref.html (lines 4124–4125) guarantees field ABI alignment for ordinary structs while leaving field order and size unspecified. An extern struct is a separate type with guaranteed C ABI layout. The local reference inspected was C:/Users/n_fuk/AppData/Local/Microsoft/WinGet/Packages/zig.zig_Microsoft.Winget.Source_8wekyb3d8bbwe/zig-x86_64-windows-0.17.1/doc/langref.html.

Moving the field to the end of the declaration therefore cannot guarantee existing field offsets. Making all of State extern would expand scope to ABI changes throughout the internal types. Embedding a pointer in another existing value such as Writer would change that value's layout and contract. Both alternatives were rejected. The chosen approach removes the field entirely from State, stores 1 pointer to the current Context in threadlocal storage and puts a Context on each synchronous call's stack. Context itself is an ordinary struct with no fixed ABI requirement.

In Windows fast/small PDB type information, baseline and revised State both occupied 6,777,936 bytes, with matching names and offsets for the 173 fields retrieved from PDB. Both source declarations had 176 fields with identical names and order. The 3 fields code_lines, code_columns and execution have size 0 with -Ddebug=false and are absent from this PDB. Old W1 kept the same size but changed internal offsets. These observations apply to the configurations inspected and imply no fixed layout guarantee for future Zig versions or other configurations.

| State field | base | Old W1 | Revised (CLI and supplementary comparison) |
|---|---:|---:|---:|
| words | 0x163dd8 | 0xfd0 | 0x163dd8 |
| code | 0x16e8 | 0x301aa8 | 0x16e8 |
| data_depth | 0x1031b0 | 0x4033c0 | 0x1031b0 |
| backtrace_suppression | 0x1484b0 | 0x4486a0 | 0x1484b0 |
| frame_depth | 0x163b40 | 0x463d58 | 0x163b40 |
| catch_depth | 0x163b58 | 0x463d70 | 0x163b58 |
| halted | 0x550b44 | 0x550b4c | 0x550b44 |
| worker_cancellation | Absent | 0x463d80 | Absent |


### 3.3 CATCH, THROW and retained checks

Workers still reject CATCH/THROW. W1 allows a native callback inside an interpreted or compiled CATCH in a normal VM to call runAsWorker. This path remains. Once runAsWorker returns the context has already been restored, and TaskCancelled reaches the outer plain recovery handler.

Removing the plain bypass check with comptime(worker) would let this path catch cancellation as a normal exception. Moving the check solely to CatchContext would allow resumeCatch to modify frames, locals and other state beforehand, changing the existing unwind and diagnostic contract for uncaught errors. Reusing Quit/StepLimit as a carrier would require a new contract to distinguish propagated cancellation from genuine Quit/StepLimit in the outer scope. These options were rejected.

The TaskCancelled bypass checks in runOperations and CatchContext.handleError therefore remain. Normal recovery still differs from the baseline. A worker-only recovery handler alone cannot address outer plain CATCH. Removing the checks would require changing the outer callback and error propagation contracts, which this task leaves intact pending a decision.

For numeric THROW, the TaskCancelled exclusion moved into compile-time generation of task_policy.numeric_throw_codes. Runtime scans only a table that excludes cancellation. Numeric -282 remains catchable as ordinary Thrown. This does not approve W1's provisional TaskCancelled diagnostic value as public specification.

## 4. Static comparison of generated code

The tables and figures in 4.2 and 4.3 are preserved pre-review results. Section 4.4 repeats the comparison after review changes.

### 4.1 Conditions and procedure

Used Zig 0.17.1 and LLVM objdump/pdbutil 22.1.8 with the same settings as 1355 — x86_64-windows / x86_64-linux, ReleaseFast / ReleaseSmall, -Ddebug=false -Dstrip=false, all word groups and default capacities. Linux was cross-built with the same Zig on Windows. -j2 limits only concurrent build jobs. GNU objdump 2.46 on WSL Ubuntu also produced -h -d -Mintel output for the 4 ELF files across both trees and optimization modes. The file utility identified all 4 as ELF64 x86-64, statically linked, with debug_info, not stripped. No executable was launched.

```powershell
# From each tree, run the 4 target/optimize combinations.
$env:ZIG_GLOBAL_CACHE_DIR = "$PWD/.zig-cache/1355-global"
$env:ZIG_LOCAL_CACHE_DIR = "$PWD/.zig-cache/1355-local"
zig build -Dtarget=x86_64-windows -Doptimize=fast -Ddebug=false -Dstrip=false --prefix zig-out/1384/windows-fast -j2 --summary failures
# Use the same options for windows-small, linux-fast and linux-small.
```

Target functions came from PDB S_LPROC32 on Windows and the ELF symbol table on Linux. LLVM disassembled their address ranges. Output with --source --line-numbers was also saved. PDB identified Windows instances and types. The ELF symbol table identified Linux instances. Add 0x140001000 to the PDB section 0001 offset for the PE start address. runOperationsLoop has no separate symbol and is compared as an inlined body within runOperations.

Normalization removed leading instruction addresses and displayed symbols, replacing direct call targets with names, intrafunction branch targets with LOCAL+offset and RIP-relative data displacements with DATA. State and stack displacements, registers and ordinary immediates remained, as did large bitset immediates. A supplementary shape comparison hid only LOCAL positions. This cannot prove semantic identity of branch targets. Conclusions rely on raw output and source mappings.

Old W1 data came from the protected zig-out/1355/analysis/results.json and raw output. All 4 rebuilt baseline executables matched the 1355 baseline down to SHA-256. The starting W1 copies of forth.zig, words_system.zig and exception_registry.zig also matched the SHA-256 values saved in 1355. Reachable function sets change between old and revised W1, so the CLI comparison below is separate from a supplementary comparison retaining both entry points.

### 4.2 Comparison of the requested CLI builds

This CLI has no caller of runAsWorker. With no reachable write to the threadlocal current scope, optimization eliminated the worker entry and runtime lookup in executeWord. The plain executeWordMode body remains. **This elimination cannot establish zero checks when workers are integrated.**

| Configuration | Target | base bytes / instruction lines | Old W1 bytes / instruction lines | Revised CLI bytes / instruction lines |
|---|---|---:|---:|---:|
| windows-fast | executeWord | 2,515 / 549 | 2,729 / 591 | 2,515 / 549 |
| windows-fast | executeOperations | inline / removed | inline / removed | inline / removed |
| windows-fast | runOperations | 11,295 / 2,157 | 10,051 / 1,906 | 11,308 / 2,159 |
| windows-fast | executeBuiltin | 21,033 / 4,433 | 21,033 / 4,433 | 21,033 / 4,433 |
| windows-small | executeWord | 1,323 / 329 | 1,510 / 357 | 1,323 / 329 |
| windows-small | executeOperations | 86 / 25 | 116 / 33 | 86 / 25 |
| windows-small | runOperations | 8,675 / 1,768 | 7,995 / 1,604 | 8,690 / 1,770 |
| windows-small | executeBuiltin | 119,323 / 24,425 | 119,331 / 24,427 | 119,323 / 24,425 |
| linux-fast | executeWord | 2,474 / 538 | 2,596 / 565 | 2,474 / 538 |
| linux-fast | executeOperations | inline / removed | inline / removed | inline / removed |
| linux-fast | runOperations | 10,865 / 2,177 | 11,051 / 2,202 | 10,868 / 2,178 |
| linux-fast | executeBuiltin | 21,157 / 4,429 | 21,157 / 4,429 | 21,157 / 4,429 |
| linux-small | executeWord | 1,280 / 313 | 1,437 / 348 | 1,280 / 313 |
| linux-small | executeOperations | 86 / 25 | 115 / 33 | 86 / 25 |
| linux-small | runOperations | 8,172 / 1,728 | 8,032 / 1,693 | 8,165 / 1,729 |
| linux-small | executeBuiltin | 118,434 / 24,741 | 118,434 / 24,742 | 118,434 / 24,741 |


Units are bytes and static instruction lines. These counts measure neither dynamic executions nor speed. In the revision, executeWord denotes the executeWordMode(false) body and executeOperations denotes executeOperationsMode(false). Fast inlines executeOperations into executeWord.

| Configuration | base total | Old W1 total | Revised CLI total | base .text | Old W1 .text | Revised CLI .text |
|---|---:|---:|---:|---:|---:|---:|
| windows-fast | 2447360 | 2461184 | 2448384 | 1429334 | 1442502 | 1429398 |
| windows-small | 1908224 | 1918464 | 1909760 | 912358 | 921830 | 912390 |
| linux-fast | 10330664 | 10408264 | 10338168 | 1282131 | 1295187 | 1282195 |
| linux-small | 7133424 | 7195096 | 7141488 | 818069 | 827765 | 818101 |


Total size is executable file length excluding the PDB. The .text figure is section content length. Total differences also include debug information, other shared functions, data and alignment. They do not isolate the cost of a plain function.

In all 4 CLI builds the normalized plain executeWord body matched base. Small executeOperations also matched. Fast inlined executeOperations, and the enclosing executeWord matched including this region. executeBuiltin matched in both 2 Fast builds. In the 2 Small builds, immediates returning internal error numbers changed in 2 places — 0x4c→0x4d and 0x36→0x37 on Windows Small, 0x6e→0x6f and 0x50→0x51 on Linux Small. No cancellation exclusion loop remains in numeric THROW. Matches here mean identical instruction sequences after the address normalization described above.

Plain runOperations changed in all 4 builds. Differences from base were Windows Fast +13 bytes / +2 instruction lines, Windows Small +15 / +2, Linux Fast +3 / +1 and Linux Small -7 / +1. The following change to the recovery condition appears in Windows Fast.

```asm
; base: check 2 values, Quit / StepLimit
mov eax, r14d
and eax, 0xffdf
cmp ax, 0x15
je NON_CATCHABLE
; Revised CLI: bitset check for 3 values including TaskCancelled
cmp r14w, 0x36
ja CHECK_CATCH_DEPTH
movzx eax, r14w
movabs rcx, 0x60000000200000
bt rcx, rax
jb NON_CATCHABLE
```

This condition runs during recovery after a failure. It never reads cancellation requests per Op. Linux Fast also differs in the stack positions and instruction order for saved entry_frames, entry_catches and suppression. Small differs in registers, local stack values and branch locations. Changes in instruction layout propagate to LOCAL targets, so diff line counts cannot measure added operations. This CLI eliminates old W1's State displacement changes and two runtime entry checks. The plain recovery handler still differs from base.

### 4.3 Supplementary comparison with both entries reachable

To examine more than CLI optimization alone, copies of base and revised sources under the build output directory underwent another static comparison with the same settings. Original base sources remained untouched. Only main in each copy was replaced by a harness passing plainEntry and workerEntry addresses to doNotOptimizeAway. plainEntry calls executeWord. Revised workerEntry calls runAsWorker. The base control workerEntry calls executeWord. The harness was never run.

This check supplements the same CLI comparison as 1355. Keep its figures separate from CLI results. The initial supplementary harness used only export declarations and failed to retain both entries after Linux optimization. The final harness retained both addresses. The final table reports only the rebuilt results with retention.

| Configuration | base executeWord | Revised dispatcher / plain body | base / revised executeOperations | base / revised plain runOperations | Revised worker runOperations | base / revised executeBuiltin |
|---|---:|---:|---:|---:|---:|---:|
| windows-fast | 2,515 | 81 / 1,914 | Both inline | 11,295 / 10,051 | 12,049 | 21,081 / 21,081 |
| windows-small | 1,323 | 56 / 940 | 86 / 86 | 8,675 / 7,995 | 8,483 | 119,846 / 119,846 |
| linux-fast | 2,474 | 65 / 1,908 | Both inline | 10,865 / 11,051 | 11,666 | 21,205 / 21,205 |
| linux-small | 1,280 | 45 / 935 | 86 / 86 | 8,172 / 8,032 | 8,461 | 118,917 / 118,917 |


The table gives function sizes in bytes. Adding the dispatcher and plain body sizes cannot give the cost of 1 call. Small retains workerCancellation separately at 57 bytes on Windows and 47 bytes on Linux. Fast also inlines lookup in plainEntry, so executeWord size alone does not represent the entire normal entry.

Mode identification followed the word instances called from workerEntry and the null branch of executeWord, then the calls from executeOperations to runOperations. Function numbering played no role. The table gives the mappings.

| Configuration | plain mode / worker mode | plain loop / worker loop |
|---|---|---|
| windows-fast | executeWordMode__func_10 / executeWordMode__func_9 | runOperations__func_13 / runOperations__func_1466 |
| windows-small | executeWordMode__func_10 / executeWordMode__func_9 | runOperations__func_13 / runOperations__func_1466 |
| linux-fast | executeWordMode__func_29 / executeWordMode__func_28 | runOperations__func_36 / runOperations__func_35 |
| linux-small | executeWordMode__func_29 / executeWordMode__func_28 | runOperations__func_36 / runOperations__func_35 |

In this comparison, Small plain executeOperations also matched base after address normalization and contained no worker check. The plain body of executeWord differed from base in all 4 builds due to changes to recursive targets, function boundaries and inlining. The dispatcher retains TLS reads, comparisons, branches and parent-link traversal to locate the VM's context.

Plain runOperations differs from base in all 4 builds. Alongside register, stack and block layout differences, it retains a recovery condition covering cancellation. Sizes matched the old W1 plain instances in 1355 for all 4 builds, but State displacements reverted to base, so the instruction sequences differ from old W1.

Normalized executeBuiltin matched in the 2 Fast builds. Small had identical size and instruction line counts but different error immediates at 2 locations and different targets at 14 executeWord call sites. These calls now reach the dispatcher instead of the old word body. The comparison preserves this change by distinguishing the symbol names. These results cannot establish that the full normal path including callees is unchanged.

In all 4 builds plain runOperations had neither TLS segment references nor a 0x400 poll reset. All 4 worker instances reset after 1024 Ops and read a token byte. Fast inlines TLS lookup. Small calls workerCancellation before reading the token. The following sequence appears in the Windows Fast worker.

```asm
; Worker-only poll (surrounded by a remaining-count check and Context lookup)
mov rax, qword ptr [rcx + 0x8] ; Context.token
movzx eax, byte ptr [rax]     ; acquire load of Cancellation.requested
mov r14d, 0x400
test al, 0x1
jne CANCELLED
```

On x86_64 an acquire load becomes an ordinary load, so the absence of lock instructions alone cannot establish separation. Verification combined source comptime conditions, instance identification by calls and raw instructions at the loop head. The lookup during native callback reentry through public executeWord is separate from periodic Op checks. Review changes removed lookup from normal loop fallback.

### 4.4 Remaining normal-path differences

1. When workers are included, executeWord retains an entry that searches threadlocal storage for the VM's scope. Unlike the old W1 State field load, nested execution also searches parent links. Relative timing costs were not measured.
2. Making executeWordMode(false) a separate instance changes recursion targets, call boundaries and inlining choices. The executeOperations runtime worker check is gone. With both entries retained, word execution as a whole may still differ from base in machine instructions.
3. The observed Windows layouts no longer show displacement differences from the additional State field. TLS and references to it are new differences.
4. runOperations and CatchContext still bypass TaskCancelled. Static observations also include a bitset recovery condition and changes to branch locations, register assignments and stack locals. Recovery-only checks are distinct from periodic Op checks.
5. Removed the runtime TaskCancelled exclusion branch in numeric THROW. The normal error table, internal error number allocation and shared function layout may still have effects.
6. executeBuiltin has no added entry check for the worker marker. Callee inlining, error numbers, call targets and data locations may still change generated code. Matching instructions alone cannot establish identical referenced data.
7. For each error report that traverses the diagnostic registry, writeMessage in exception_registry.zig looks up TLS via workerCancellation(). This addition affects only error reporting.
8. Message selection in error_reporting.zig adds 1 comparison with error.TaskCancelled, also confined to error reporting.
9. The worker check counter, atomic reads and checkOp occur only in the worker=true comptime block. No periodic per-instruction checks were added to normal instances. The supplementary comparison retaining workers also verified plain and worker instances separately.

After review changes, the CLI was rebuilt in 4 combinations with the same target, optimization and debug/strip settings as 1355. Saved base output was reanalyzed. Function byte counts, instruction line counts and normalized comparison results remained as in section 4.2. The plain executeWord body matched in all 4 builds, as did Small executeOperations. All 4 runOperations instances differed, retaining changes in normal recovery conditions, register and stack allocation and branch layout. Fast executeBuiltin matched. Small differed in the 2 internal error immediates in section 4.2.

Both base and current copies were rebuilt in all 4 supplementary configurations retaining both entries. The table gives base / current bytes. Normal entry dispatcher sizes remained as in section 4.3 — Windows Fast 81, Small 56, Linux Fast 65, Small 45 bytes. Neither the plain body nor runOperations matched base after normalization. Equal sizes alone cannot establish identical instruction sequences.

| Configuration | Plain executeWord body (base / current) | plain runOperations (base / current) |
|---|---:|---:|
| windows-fast | 2515 / 1914 | 11295 / 10051 |
| windows-small | 1323 / 940 | 8675 / 7995 |
| linux-fast | 2474 / 1908 | 10865 / 11051 |
| linux-small | 1280 / 935 | 8172 / 8032 |

Tracing wordInLoop by target address from plain runOperations showed fallback calling executeWordMode(false) directly in all 4 builds. That wordInLoop had neither fs:/gs: TLS references nor calls to workerCancellation. Its names were wordInLoop__func_20 on Windows and forth.State.wordInLoop__func_39 on Linux. The trace confirms it bypasses the public executeWord dispatcher (review-fallback-evidence.txt). Worker polling remains in a separate instance. The normal loop has no added periodic cancellation check. All Windows CLI and supplementary builds again showed a PDB State size of 6,777,936 bytes and matching offsets for the 173 retrieved fields. The source comparison of 176 matching field names and their order is in review-state-source.json.

### 4.5 Review findings

All findings 1–5 agreed with the source. None was dismissed as incorrect. Source changes were limited to 2 lines in src/forth.zig and revised or added tests in src/tests/task_control_1384_test.zig. The 2 lines remove an unnecessary normal loop TLS lookup and enforce cancellation before execution at non-colon entries. Diagnostic code and Context.leave() remained unchanged.

## 5. Tests and results

The following main checks on final sources ran from PowerShell and exited with code 0. None of the 3 test configurations emitted failure diagnostics. Coverage included all 12 tests from 1352 and all 5 from 1384. Test caches were .zig-cache/1384-global and 1384-local in the working tree.

| Command or check | Result |
|---|---|
| zig build test -j2 --summary failures | exit 0 |
| zig build test -Ddebug=false -j2 --summary failures | exit 0 |
| zig build test -Ddebug=false -Dfloat=false -Dgraphics=false -Daudio=false -Dimage=false -Dextension=false -j2 --summary failures | exit 0 |
| Rebuild CLI with requested settings (revised × 4 combinations) | All 4 exited 0. Saved base output was reanalyzed. |
| Supplementary builds retaining both entries (base and revised × 4 combinations) | All 8 exited 0 |
| zig fmt --check on the 8 Zig files covered by 1384 | exit 0 |
| Additional check — zig fmt --check build.zig src | exit 1. Listed 285 out-of-scope files. No bulk formatting outside scope. |
| git diff --check | exit 0. Only LF/CRLF conversion warnings for existing files. |


The additional full formatting check is in review-fmt.log. After normalizing the listed files to LF in a separate working-tree copy, 23 files still appeared. Line endings alone cannot explain the result. Whole-tree formatting requires a separate decision given this task's minimal-diff constraint. The 8 target files passed formatting checks. The repository-wide check did not.

Retained 12 existing W1 tests and registered 5 new tests. With debug=false the existing debug-only counted test returns SkipZigTest. Existing OS and word group skips also remain separate from executed passes. --summary failures gives no counts on success, so results use exit codes and the presence or absence of failure diagnostics.

W1 checks BEGIN AGAIN, nested colon definitions, inline/specialize, reentry within an existing worker, interpreted and compiled outer CATCH, pending cancellation, rejection of dynamic execution, exceptions and PAD, diagnostic callback blocking, numeric -282 THROW/FAST-THROW and context restoration after normal return or failure. Existing watchdogs remain to fail hangs. No speed or cancellation timing samples were collected.

The revised synonym test follows .call ALIAS to the colon definition BAD and verifies that its PAD is rejected in a worker. The same SLOT runs in plain mode and pushes 1 value. A mutation test in a separate copy regressed executeLoopWord(true) to plain. Only this test failed because the expected error was missing (review-mutation.log). A separate mutation removed the entry cancellation check, causing the added pre-cancelled entry test to fail (review-mutation-entry.log). Both detections were intentional. Neither mutation was applied to the main sources. The pre-cancelled entry test uses DUP and CONSTANT to verify an unchanged stack and restored Context.

Additional tests check cancellation when a native callback reenters executeWord without calling runAsWorker again. Scope tests check nesting with different VM keys and different tokens for one VM, and verify that a child thread does not inherit its parent's marker. The latter tests Context only. It does not test isolation of multiple production VMs running concurrently. DO-family tests verify rejection of 16 Op types and 10 basic Builtin types before argument consumption. The full allowed table and all operand checks belong to follow-up task 1360.

Update 2026-12-19 — Issue #9 (commit 34b5c16) lifted rejection of DO-family Ops and I, J, K and UNLOOP. The test `1384 worker rejects unverified DO family before operand consumption` became `1384 worker keeps compile-time loop builtins forbidden` and now checks only rejection of compile-time loop words (immediate words).

## 6. Outstanding items and user decisions

- Decide whether to accept threadlocal storage and stack Context to preserve State layout. Consider remaining normal-entry lookup, parent traversal when nested, the owning-thread execution contract and code size with both paths retained.
- Decide whether to accept the revision retaining executeWord reentry detection and the normal CATCH bypass for TaskCancelled. Full removal would require redesigning the contract for starting workers from outer callbacks and propagating cancellation.
- The CLI alone eliminates the worker path, so consider supplementary differences as well. Size changes alone imply neither speedups, regressions nor zero cost. No additional speed or timing measurements were taken.
- Linux coverage extends to cross-building and static code inspection. ReleaseSafe checks on 2026-12-31 found periodic cancellation checks only in worker instances and none in normal execution loops (Windows and Linux x86_64, Zig 0.17.1). Linux execution tests, macOS, strip=true and other CPUs fall outside this report. Zig 0.17.1 is the supported version. Other versions were not tested.
- The decision to use a fresh VM with Storage.allocate/State.init as baseline remains. Evidence here does not cover implementation or acceptance of full State reuse, Snapshot invalidation and lifetime, concurrent isolation of multiple workers and the main UI, native stop bounds, terminal races or collection.
- bench-1356/main.zig directly references the type and value of the old worker_cancellation field and is incompatible with the revised API. As requested, it was neither modified nor run. Updating this old harness for future use is separate work.

Decisions remain open on finalizing and publishing the method, public adoption of -282, the cancellation interval and memory and timing thresholds. Preserving mandatory conditions and obtaining user acceptance of the remaining differences are separate decisions.

## 7. Evidence and final Git state

Primary evidence is under zig-out/1384/. The build procedures are static-build.ps1, prepare-reachable.py and reachable-build.ps1. Static analysis helpers are analyze.py, analyze-reachable.py, compare.py, compare-reachable.py and layout.py. The analysis/ directory contains raw asm, source-annotated asm, symbols, type information, normalized differences and function summaries. Only existing base build outputs reside under base/zig-out/1384/. Review changes reused those saved outputs without rebuilding base. The supplementary base copy is in this worktree. The analysis-initial/ directory contains intermediate results preceding further numeric THROW table changes. Keep them separate from final results.

Starting differences and status were saved as zig-out/1384/start.patch and start.status, and W1's forth.zig as forth-before.zig. The same directory contains test logs, build results, final hashes and status. Review logs use the review- prefix. The older final-hashes.json predates review. The 1384-from-W1.patch file isolates this task's changes from the starting W1. It requires a working tree with W1 already applied. Its contents were checked against the current tree with git apply --check --reverse. All src files in the copies except main.zig matched their original trees by SHA-256. All base src files also matched hashes saved in 1355.

The final git status --short follows. It includes changes and untracked files present from the start. The section 2 table identifies this task's edits. The final base git status --short remained empty.

```text
 M docs/design/CORE_EXTENSION_DESIGN_DECISIONS.md
 M docs/design/CORE_EXTENSION_DETAILED_DESIGN.md
 M docs/plans/CORE_EXTENSION_PLAN.md
 M docs/README.ja.md
 M docs/README.md
 M docs/plans/TASK_CONTROL_PLAN.md
 M docs/validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md
 M src/core/defs.zig
 M src/core/error_reporting.zig
 M src/core/exception_registry.zig
 M src/core/words_system.zig
 M src/forth.zig
 M src/forth_test.zig
?? bench-1356/
?? docs/validation/TASK_CONTROL_ACCEPTANCE.md
?? docs/reviews/TASK_CONTROL_AUDIT_ALLOWED_SET.md
?? docs/reviews/TASK_CONTROL_AUDIT_REENTRY.md
?? docs/reviews/TASK_CONTROL_AUDIT_SHARED_STATE.md
?? docs/validation/TASK_CONTROL_CONFIG_MATRIX.md
?? docs/plans/TASK_CONTROL_DETAILED_PLAN.md
?? docs/development/TASK_CONTROL_IMPL_1384.md
?? docs/design/TASK_CONTROL_METHOD_COMPARISON.md
?? docs/design/TASK_CONTROL_METHOD_DECISION.md
?? docs/development/TASK_CONTROL_PROTO_1352.md
?? docs/development/TASK_CONTROL_PROTO_1353.md
?? docs/development/TASK_CONTROL_PROTO_1354.md
?? docs/development/TASK_CONTROL_PROTO_1355.md
?? docs/development/TASK_CONTROL_PROTO_1356.md
?? docs/manual/TASK_CONTROL_USAGE_CONDITIONS.md
?? src/core/task_context.zig
?? src/core/task_policy.zig
?? src/tests/task_control_1384_test.zig
?? src/tests/task_control_w1_test.zig
```
