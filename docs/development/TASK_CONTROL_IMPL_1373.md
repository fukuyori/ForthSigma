# Task 1373 — Task control 04-A cancellation implementation

English · [日本語](TASK_CONTROL_IMPL_1373.ja.md) · [Index](README.md)

Created 2026-11-24 by Roku. Baseline HEAD `83987a2ce1ea22d333eae4a05cc532928d9cd275` in the dedicated worktree.

## 1. Implementation

Connected per-task cancellation tokens, copies of requests in the host ledger, and terminal decisions based on execution results. Connected MemoryGate to the worker's comptime instantiation, lifting task_job's blanket rejection of entries that access memory. No public Forth words or public errors were added.

| Changed file | Highlights |
|---|---|
| `src/core/task_memory.zig` (new) | Preflight checks of ranges and work for all allowed memory words, cancellation checks before and after native operations, and a per-VM table of permitted regions. |
| `src/core/task_cancel.zig` (new) | A host-owned Binding associates a ledger ID, owner, and fixed Job. Forward cancellation and RELEASE, then advance the ledger to a terminal state once from the result published by the queue. |
| `src/core/task_job_queue.zig` (new) | Call task_job from the queue runner with the Job's Cancellation. Convert only TaskCancelled to cancelled. Release Admission even on cancellation before execution. |
| `src/core/task_context.zig` | Keep MemoryGate and the native work limit in a threadlocal scope without adding State fields. Preserve save and restore for nesting and other VMs. |
| `src/core/task_job.zig` | Build the restored VM's permitted region table and pass the same Gate to inspection and execution. Add internal Options for the native work limit and check cancellation before entry. |
| `src/core/task_queue.zig` | Add phaseOf for querying the phase under lock. Latch requests in the token even between sealing and host receipt. Keep the sealed result unchanged. |
| `src/core/task_ledger.zig` | Add latchCancellation so the host can copy atomic requests set by internal shutdown, stop diagnostics, and similar paths into the ledger. |
| `src/core/task_permissions.zig` | Expose the existing policy internally to share it with the runtime guard. Preserve the allowed set. |
| `src/core/task_policy.zig` | Tighten the runtime guard to block unchecked word kinds, Ops, and builtins. Reject scalar output and KEY-IOR by default. Restrict exceptions to explicitly configured boundary tests in test binaries. |
| `src/forth.zig` | Add worker-only WithMemory entry and connect builtins, direct primitives, and string literals on the comptime worker path. |
| `src/tests/task_cancel_memory_test.zig` (new) | Test memory guards, native limits, practical entries, state isolation, and equivalence to ordinary execution. |
| `src/tests/task_cancel_queue_test.zig` (new) | Test integration of the real queue, a fresh VM, and the ledger, cancellation before execution, and D04 ordering through simulated publication synchronization points. |
| `src/tests/task_job_test.zig` | Replace the expectation of blanket memory rejection with actual runtime region rejection. |
| `src/forth_test.zig` and `src/runtime_test.zig` | Register core tests and integration tests requiring a real host Wake in separate roots. |
| `build.zig` | Supply existing build_options, embedded documents, and CORE-MATH to runtime-test so it can run a fresh VM. |
| `scripts/compare-task-1373-code.py` (new) | Helper for reproducing PDB/ELF symbol extraction and static disassembly comparisons following 1355. |
| `docs/measurements/2026-11-24-task-1373-generated-code.json` (new) | Record generated code sizes, instruction line counts, hashes, normalization rules, and source hashes. |

## 2. Design choices

### Cancellation and terminal states

The worker reads only the Job's atomic Cancellation. The host keeps the ledger private. Binding.cancel and Binding.release connect the ledger and queue. poll receives the queue's acquisition record and sealed result. poll also copies tokens set by host shutdown or similar events into the ledger. Requests remain latched and Jobs are single-use.

Retain the worker-only check every 1024 Ops. Also check immediately before and after native memory operations and string literal header reads. Retain the TaskCancelled exemption from CATCH recovery implemented in 1384. The initial worker still prohibits its own CATCH/THROW.

Never replace a returned success or failure based on a later request check. Only observing cancellation and returning TaskCancelled gives cancellation. Failure to copy the result gives failed. Receive internal results even after RELEASE and drop the execution reference after receipt. For unexecuted items, the queue claims the item exclusively and releases Admission before publishing cancellation. Binding is host-only. Keep the mapping and lifetimes of Job, Execution, owner, and ledger ID fixed.

### MemoryGate and native work

Route builtin entry, call/call_builtin/builtin Ops, and specialized direct primitives through the same preflight checks. Allow input and dictionary data regions and live heap payloads. Exclude system space, legacy input buffers, block buffers, heap headers, free heap, and local frames. The input ABI still copies the input bytes into owned dictionary data space. The upper boundary is dataLimit, matching the transfer ABI.

Check overflow in address addition, array index multiplication, and total work calculations. Operations such as MOVE validate all read and write ranges before execution. Pass both Access records for read-modify-write operations. The Gate and region table belong exclusively to the executing VM. Use binary search on a sorted region table. Reject unconnected logical memory paths at runtime as well.

The native limit defaults to 64 KiB and is configurable through internal Options. Count the sum of accessed ranges. This gives MOVE a default maximum copy length of 32 KiB. SEARCH also conservatively limits comparison work to the budget using text length × max(1, pattern length). Reject excess before execution with the existing InvalidAddress. No new public error value is needed.

+PLACE skips reading the count header during preflight. To validate all ranges together, conservatively require a 256-byte destination and the maximum input length. This can reject +PLACE into small heap payloads even if the append would fit. The normal path keeps its existing semantics.

The existing address_registry tracks image relocation. Ledger operations and heap searches associated with MOVE or cell writes could bypass the native work limit. After preparing input and immediately before execution, task_job discards the disposable VM's private relocation ledger. Workers prohibit image saving, relocation, and heap allocation or release. Results are copied as independent raw bytes. When a direct worker invocation retains a relocation ledger, reject memory words with InvalidExecutionToken. Leave the original Snapshot and main VM's ledger and data intact.

### Reasons for edits outside the assigned area

The connections in forth.zig guard both direct primitive and builtin paths. task_context stores MemoryGate in place of adding it to State. Exposing the policy in task_permissions and restricting task_policy prevent unchecked logical memory paths. Lifting task_job's former rejection and discarding its private relocation ledger follow the handoff from 1362. The phase query and latching after sealing in task_queue and request copying in task_ledger safely connect the host ledger to the worker.

Changes to 2 test roots and 3 lines in build.zig place fresh-VM integration tests using an actual host in runtime-test. Updated task_job tests match the actual region checks after removal of blanket denial. Other host implementations, the transfer ABI, Snapshot format, public words, and version are unchanged.

## 3. Test results

Final results appear in the verification section below. Tests ran in PowerShell with Zig 0.17.1. This work included no speed or timing measurements, package creation, tque edits, Git commits, branches, tags, or pushes. Test deadlines are watchdogs for hangs and yield no latency measurements.

- For every allowed memory builtin, check rejection of system memory and unchanged operands on rejection.
- For every allowed memory builtin, compare stack and memory results on valid data regions in ordinary and worker execution.
- Check successful and rejected stores in 4 encodings, primitive, builtin, call_builtin, and call.
- Reject system, block buffer, heap header, local frame, negative and maximum cell values, accesses crossing region boundaries, and index multiplication overflow.
- Check success within a live heap payload and rejection on either side and in a local frame.
- Check that MOVE with a valid destination and invalid source writes nothing. Test configured limits at 7/8 bytes and the default boundary at 65536/65537 bytes.
- Check that a request observed before a native operation prevents effects and that a request at a simulated Gate synchronization point produces TaskCancelled after the native operation.
- Test entries that read input and use FILL to write results, consecutive jobs involving variable writes, and unchanged variables in the original VM. Include a Snapshot with a relocation ledger.
- Run a fresh VM from a real queue worker and verify result BBB and ledger state succeeded. For cancellation before execution, check the task-specific token, the ledger copy, and Admission release.
- Use simulated publication synchronization points to reproduce request → TaskCancelled, normal return → RELEASE → seal, committed success → request, and another error return → RELEASE. Check D04 result stability including the existing task_queue test of a normal return while a request awaits acknowledgment.
- Rerun existing W1/1384 tests covering pure Forth BEGIN loops, nesting, specialization and inlining, cancellation propagating through ordinary interpreted/compiled CATCH, prohibited words, DO-family operations pending validation, and context restoration.

## 4. Generated code comparison for the normal path before review fixes

This section and the measurement JSON describe the implementation before fixes. The generated code comparison was not rerun after this round. The results cannot establish what the latest sources generate.

Extracted the baseline into `.zig-cache/1373-base/` within the same worktree using `git archive HEAD`. There were no additional Git worktrees, branches, or writes outside the worktree. As in 1355, compare Windows/Linux x86_64, Fast/Small, debug=false, strip=false, baseline CPU, and default word sets and capacities.

```powershell
$env:ZIG_GLOBAL_CACHE_DIR = "$PWD/.zig-cache/global"
# Run the following 4 combinations for the baseline and changed versions.
zig build -Dtarget=x86_64-windows -Doptimize=fast -Ddebug=false -Dstrip=false --prefix zig-out/1373/windows-fast
zig build -Dtarget=x86_64-windows -Doptimize=small -Ddebug=false -Dstrip=false --prefix zig-out/1373/windows-small
zig build -Dtarget=x86_64-linux -Doptimize=fast -Ddebug=false -Dstrip=false --prefix zig-out/1373/linux-fast
zig build -Dtarget=x86_64-linux -Doptimize=small -Ddebug=false -Dstrip=false --prefix zig-out/1373/linux-small
# Extract and compare from the root of the changed version.
python scripts/compare-task-1373-code.py
```

Identify targets through llvm-pdbutil S_LPROC32 on Windows and llvm-objdump ELF symbols on Linux. Compare Intel-syntax static disassembly from llvm-objdump. Normalize instruction addresses, branch targets within functions, symbols for calls outside functions, and RIP-relative relocations. Preserve other immediates, State reference displacements, registers, and instruction order. The JSON also records normalization limits. Helper tools use LLVM 22.1.8.

| Configuration | Plain runOperations bytes/instruction lines | Plain executeWordMode bytes/instruction lines | executeBuiltin bytes/instruction lines |
|---|---:|---:|---:|
| Windows Fast | 11308／2159 | 2515／549 | 21033／4433 |
| Windows Small | 8690／1770 | 1323／329 | 119323／24425 |
| Linux Fast | 10868／2178 | 2474／538 | 21158／4429 |
| Linux Small | 8165／1729 | 1280／313 | 118437／24741 |

All sizes and instruction line counts matched between the baseline and changed builds. Normalized instructions matched in plain runOperations and executeWordMode for all 4 combinations. Since executeWord was inlined without a standalone function, compare its plain body executeWordMode and enclosing runOperations. Memory primitives are also inlined into runOperations/executeBuiltin without standalone functions.

Normalized executeBuiltin instructions matched for Windows Fast/Small and Linux Fast. Linux Small retained 3 differences in immediate data addresses, `0x109eae8` → `0x109ef40`. Both ELF addresses point to 2-byte rodata objects containing `00 00`. Source-annotated disassembly associates the difference with selection of an optional FileAccess value in words_files. Mapping those 3 addresses leaves no other instruction differences. The machine code itself still differs.

| Configuration | Executable bytes, baseline → changed | .text bytes, baseline → changed |
|---|---:|---:|
| Windows Fast | 2450432→2450432 | 1431366→1431366 |
| Windows Small | 1911296→1911296 | 913942→913942 |
| Linux Fast | 10359728→10360912 | 1285651→1285651 |
| Linux Small | 7152072→7153224 | 820101→820101 |

Growth in the Linux executable occurred outside .text. Overall growth cannot establish speed or startup costs.

Normal-path source changes pass a comptime worker parameter to builtinInLoop and use executeBuiltinMode, which inlines back to the original executeBuiltin in plain mode. All memory checks, cancellation checks before and after native operations, and extra string checks reside on the comptime worker side. State layout and ordinary memory primitives remain unchanged. Plain execution gains no periodic per-instruction cancellation checks.

This comparison used the ordinary application executable. At this point main cannot reach task submission, so the executable retains no separate worker instantiation. Tests exercised worker functionality in test executables. Consequently the executable/.text changes above cannot estimate full worker size once a public entry is integrated. The comparison also cannot prove semantic equivalence of all functions.

Evidence consists of symbol lists, asm, normalized output, and diffs under `zig-out/1373/analysis/` and the tracked JSON. The JSON contains SHA-256 hashes of executables and sources.

## 5. Outstanding checks and user decisions

This round excluded execution on Linux and macOS hardware. Linux execution was handed off to Claude on another machine. No speed or timing measurements were taken, so this work cannot assess the 10 ms request-to-stop and 100 ms collection targets, 60 Hz, 1 ms management per pass, 128 MiB of additional memory, or normal-path timing guidelines.

The 64 KiB check applies to allowed native Forth memory operations. Host operations for Snapshot restoration, VM initialization, input preparation, and result copying remain unsplit into 64 KiB chunks. Integration must check cancellation during those operations and stopping and collection deadlines for the entire task. The transfer ABI input and output limits remain unchanged.

This task introduces neither public SUBMIT/CANCEL/RELEASE nor a host-wide TaskManager. The higher-level owner connecting Binding and Execution must reserve resources before submission, own input and entry names, maintain the mapping between fixed Jobs and ledger IDs, and preserve Snapshot, result, and budget lifetimes. The existing queue/results/ledger contracts remain in force.

The user should assess the generated differences and comparison limitations in section 4 and the conservative worker restrictions on +PLACE, SEARCH, and MOVE. Small machine code differences confer neither automatic approval nor a performance guarantee. No additional public specification or error value decisions were made.


## 6. Review fixes (2026-11-24)

All 5 findings were addressed. For finding 4, the source shows that PICK references 1 cell at the specified depth without moving that many cells. PICK also receives the depth limit to keep worker restrictions conservatively consistent. No other finding was rejected.

### Changed files and design decisions

- `src/core/task_cancel.zig` — poll mirrors an exclusive claim. It makes no execution reservation. Switch from start to observeStart to avoid rechecking ledger occupancy. Consulting the queue's claim history ensures observeStart → finish → executionStopped even when cancellation returned before the first poll. Unclaimed cancellation still follows queued → cancelled. The final Record gets no new history.
- `src/core/task_ledger.zig` — The only additional change outside the assignment is observeStart. It checks queued and records running and execution_ref. Existing start and checkWorkerAvailable are unchanged. Multiple execution references awaiting receipt can coexist without increasing queue concurrency. Integration in 1387 must distinguish reserving capacity from mirroring claim history.
- `src/core/task_queue.zig` — Additional changes outside the assignment are Job.acquired and release stores immediately before 2 existing transitions to running. Binding reads the history with an acquire load. Jobs are single-use. This avoids inferring claim history from the terminal phase and leaves occupancy and reservation logic unchanged.
- `src/core/task_permissions.zig` and `src/core/task_policy.zig` — Add internal Options.test_host_probes, default false. Exceptions for dot and key_ior require both builtin.is_test and this option set to true. Even explicit settings have no effect in production executables. The inspect allowlist remains unchanged.
- `src/tests/task_control_w1_test.zig` and `src/tests/task_control_1384_test.zig` — The only changes outside the assignment explicitly enable the above option at the entry of existing tests that use host callbacks for synchronization.
- `src/core/task_memory.zig` — Worker-only before/after checks now include ROLL, PICK, N>R, and NR>. Check for overflow in (depth or count + 1) × 8 bytes. Reject amounts exceeding max_native_bytes with InvalidAddress before effects. NR> reads the count on the return stack. These words require no MemoryGate.
- `src/tests/task_cancel_memory_test.zig` — Added rejection tests for all 30 memory primitive Ops, an inline call_colon copied from an actual colon body, a call to a non-builtin colon word, and a string_literal returning a protected address with the Gate installed. Added tests rejecting dot and key_ior on a default direct worker call, checking rejection of variable stack operations before effects, and checking the 65536/65544-byte boundary. Test the budget boundary directly through before to avoid allocating a large VM.
- `src/tests/task_cancel_queue_test.zig` — Added the sequence of receiving A's claim → sealing A → claiming B → receiving B first → receiving A at simulated publication synchronization points. Another case covers a job already claimed and returned through cancellation before the first poll. Existing direct runner tests now set claim history equivalent to the real queue.

This round makes no further normal-path changes. New checks run only at existing comptime worker connections and in worker policy. No per-instruction cancellation checks were added to ordinary execution. Public Forth words, public error values, Snapshot format, and stack implementation remain unchanged. No speed or timing measurements, package creation, tque edits, Git commits, branches, tags, or pushes were performed.

### Outstanding checks and user decisions

Execution on Linux and macOS hardware and measurements of performance, stopping and collection deadlines, and the additional memory budget were pending here and completed later. Linux execution was handed off to Claude on another machine. There are no open specification questions requiring new user decisions. Handoff notes cover the conservative depth limit also applied to PICK and the distinction between reserving occupancy and mirroring acquisition in 1387. Earlier generated code evidence is identified as predating the fixes.

### Final verification results
| Check | Result |
|---|---|
| `zig build test` | Exit code 0, 23/23 steps succeeded. Core 1281 passed and 10 skipped (1291 total). Host/runtime also passed. |
| `zig build test -Ddebug=false` | Exit code 0, 23/23 steps succeeded. Core 1208 passed and 83 skipped (1291 total). Host/runtime also passed. |
| `zig build runtime-test` | Exit code 0, 6/6 steps succeeded, 57 passed and 3 skipped (60 total). |
| `zig build -Dtarget=x86_64-linux` | Exit code 0, 13/13 steps succeeded. Build only. |
| `zig build -Dtarget=aarch64-macos` | Exit code 0, 11/11 steps succeeded. Build only. |
| `zig fmt --check` on every modified Zig file | Exit code 0 |
| `git diff --check` | Exit code 0 |

In the test of initial receipt following a cancellation return, a thin wrapper observing calls to the real ledger verified passage through both observeStart and executionStopped in addition to checking the final state.

During verification, the Python report updater stopped because the Windows default encoding could not read UTF-8. The update then succeeded with explicit UTF-8 reads and writes. No source tests failed.

The final `git status --short` follows. It includes changes present at the start.

```text
 M build.zig
 M src/core/task_context.zig
 M src/core/task_job.zig
 M src/core/task_ledger.zig
 M src/core/task_permissions.zig
 M src/core/task_policy.zig
 M src/core/task_queue.zig
 M src/forth.zig
 M src/forth_test.zig
 M src/runtime_test.zig
 M src/tests/task_control_1384_test.zig
 M src/tests/task_control_w1_test.zig
 M src/tests/task_job_test.zig
?? docs/development/TASK_CONTROL_IMPL_1373.md
?? docs/measurements/2026-11-24-task-1373-generated-code.json
?? scripts/compare-task-1373-code.py
?? src/core/task_cancel.zig
?? src/core/task_job_queue.zig
?? src/core/task_memory.zig
?? src/tests/task_cancel_memory_test.zig
?? src/tests/task_cancel_queue_test.zig
```
