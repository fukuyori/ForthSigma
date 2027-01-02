# Forth register model of Paula (1137)

English · [日本語](PAULA_FORTH.ja.md) · [Index](README.md)

2026-11-21. The models and supporting tables moved to `include/`. Demo words such as `*-DEMO-SETUP` moved to separate `examples/<name>-demo.fs` files (1185). Each `*-play.fs` loads its demo file. Model paths under `examples/` below predate the move.

## Linux listening acceptance 1156 completed (2026-11-20)

Lemon checked the Linux build on WSL through pacat and WSLg PulseAudio RDPSink. Four-voice stereo lasted about 3 seconds, then DMACON=6/9 produced left-only and right-only output for about 1.5 seconds each. Physical Ctrl+C stopped playback and replay lasted about 3 seconds. Results were CATCH=-28/handle=0, REPLAY-OK handle=0, code 0 and 0 underruns. Completed 1156 and parent 1137. [Environment and full results](../measurements/2026-11-20-linux-audio-listening.json). Native Linux ALSA and Amiga hardware compatibility were outside this test. References below to pending Linux checks reflect earlier stages.

## Windows listening acceptance 1155 completed (2026-11-20)

On Windows 11 Pro 10.0.26300 with default waveOut output, Lemon checked about 3 seconds of four-voice stereo from PA-DEMO-MEMORY/PA-DEMO-SETUP and the subsequent stop. Writing 6 (stop ch1/2) then 9 (stop ch0/3) to DMACON confirmed separation with left-only and right-only output for about 1.5 seconds each. Physical Ctrl+C in foreground PowerShell stopped continuous playback with CATCH=-28/handle=0. Replay lasted about 3 seconds with REPLAY-OK handle=0. All processes returned code 0 with 0 recorded underruns. [Commands, source and listening log](../measurements/2026-11-20-paula-ym-windows-listening.json). Completed 1155. Linux 1156 remained open. References below to pending Windows checks predate acceptance. Amiga hardware compatibility was outside scope.

2026-11-20, baseline main 1f1a67c. Completed implementation 1145 and Windows/Linux verification and measurements 1146. Parent 1137 remained open at auto 66%. Mac acceptance 1147 passed the same day ([below](#mac-hardware-acceptance-1147)). Parent 1137 remained open because child listening tasks 1155/1156 for Windows/Linux remained. Existing AMIGA-SOUND and builtins are unchanged.

## Primary references and model conventions

Consulted a [copy of Amiga Hardware Reference Manual chapter 5](https://www.amigarealm.com/computing/knowledge/hardref/ch5.htm), [Appendix A](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_a.html) and [Appendix B](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_b.html) on 2026-11-20. Checked 2 signed 8-bit samples per word, 0/3=L and 1/2=R, PAL 3546895 Hz, LC/LEN, VOL bit6 maximum 64, set/clear and interrupt bits, attach destinations and alternating control. Chapter 5 gives minima of 123 for PAL and 124 for NTSC. The PAL model therefore uses 123, differing from both the shared MML value of 124 and Appendix A's 124.

The following conventions define this model without guaranteeing hardware clock accuracy. Assume 512 KiB/19-bit OCS memory, PER/LEN 0=65536, immediate fetch on the next tick, reload on last-word fetch, immediate stop with DAC retention on DMA disable, voice order for simultaneous deadlines and word-level attach. Omit actual Agnus scanline slots, 14-clock response, first-word discard, CPU/Copper/DMA contention and interrupt pipeline. Also exclude NTSC/ECS extended memory, analog/LED filters, band limiting, ROM/MOD playback and hardware compatibility. Existing AMIGA-SOUND includes filters and MML ADSR, so output differs.

No third-party emulator code, ROMs, MODs or song data were imported. The first 1024 sample bytes use an original byte[i]=(37i+11)&255 pattern. The rest are 0. Register facts and model-specific state transitions are documented separately.

## Library words and input contract

Load from repository root. Loading alone leaves audio closed. Uses 64-bit cells and 48 kHz stereo signed 16-bit little-endian PCM.

| Word | Contract |
| --- | --- |
| PA-RESET ( -- ) | Initialize registers, internal state, schedule, IRQ, masks, fractions, statistics and slow selection. Preserve sample memory |
| PA-MEM! ( byte address -- ) | Write 0..255 to 0..7FFFF at current time. Out of range gives -24. Already fetched words stay unchanged |
| PA-WRITE ( word offset tick -- ) | Advance to tick and write a 16-bit value to a custom-chip offset. Omit the DFF000 CPU base address |
| PA-EVENT! ( word offset tick -- ) | Schedule the same write in time order. Capacity 1024 pending, full -528, backward -24, insertion order at equal times. Reclaim consumed space |
| PA-TO ( tick -- ) / PA-RUN ( ticks -- ) | Advance to absolute/relative time. Backward time, negative deltas and signed 64-bit addition overflow give -24 |
| PA-READ ( offset tick -- word ) | Read DMACONR 002, ADKCONR 010, INTENAR 01C or INTREQR 01E without acknowledgment |
| PA-IRQ? ( -- flag ) | Test whether INTENA master AND audio enable AND pending is nonzero without changing state |
| PA-SAMPLE ( -- left right ) | Mix current DAC and volume values into left and right without advancing time |
| PA-RENDER ( address frames -- ) | Generate 48 kHz stereo with fractional carry in caller-provided storage. Negative frame count gives -24. No rollback on mid-render overflow |
| PA-DEMO-MEMORY ( -- ) / PA-DEMO-SETUP ( -- ) | Populate original data/configure 4 voices. RESET alone preserves memory |
| PA-STREAM ( blocks audible -- ) | Available only after loading paula-play.fs. Stereo PCM in 512-frame blocks. FALSE zeroes output after synthesis. Only TRUE sends generated audio |

AUDx offsets start at A0+10h*x, stepping 2 bytes through LCH/LCL/LEN/PER/VOL/DAT. DMACON 096, ADKCON 09E, INTENA 09A, INTREQ 09C. Odd, out-of-range, unsupported or read-only writes give -24. Odd or out-of-range reads give -24 and unsupported reads give -21. Values span 0..65535. Bits outside allowed masks give -21 for both set and clear. Only DMACON 020F, ADKCON 00FF, INTENA 4780 and INTREQ 0780 are handled, preventing silent changes to unrelated bits. The no-op 8000 alone is accepted.

LCH uses &7 and LCL &FFFE. VOL uses 64 if bit6 is set, otherwise the low 6 bits. PER 0 means 65536 by model convention and 1..122 are rejected with -21. Hardware does not necessarily guarantee this PER 0 behavior. LEN 0 also means 65536 words. The memory pointer wraps from 7FFFF to 0.

Check values, offsets, masks, PER, past times, schedule order and capacity before changing time, queue or state. A write/read at tick t first processes transitions and scheduled writes due through t. Immediate writes follow scheduled writes at the same tick. PA-SLOW=TRUE selects single ticks. Default FALSE batches up to the next byte deadline. Shared internal helpers warrant an independent single-tick Python model and hand calculations.

## DMA, manual output and IRQ ordering

A rising edge of DMAEN bit9 AND AUDxEN copies LC/LEN internally. First fetch and high-byte output occur next tick. Output the low byte after PER ticks and fetch the next word after another PER ticks. Latch both big-endian bytes together. CPU/attach changes preserve the current PER countdown. New values apply at the next byte reload. Volume applies immediately because PA-SAMPLE reads it at sampling time.

IRQ becomes pending on the first fetch after DMA enable and each last-word fetch. Later block starts do not add requests. For LEN 1 the simultaneous first and last requests merge into 1 bit. Fetching the last word also copies LC/LEN for the next block, so subsequent CPU writes take effect at the following reload. This rule omits the hardware pipeline. IRQ timing is a convention independent of measured byte completion.

A falling DMAEN/AUDxEN edge stops immediately, retaining the final DAC value and pending IRQ. Restart uses new LC/LEN values. The model omits potential midstream hardware resumption after a short disable.

With DMA disabled, DAT writes enter a 1-word latch. If idle, high/low output begins next tick. During playback the current word finishes uninterrupted. The last of multiple writes remains as the next word. Once output finishes after 2PER, assert IRQ and output the next high byte that tick if latched. Otherwise become idle and retain the last DAC value. During DMA, CPU DAT writes update only the register, preserving the fetched word and its output. Hardware state-machine branches on IRQ acknowledgment are omitted.

Each tick decrements all voice counters first, snapshots deadlines and processes transitions from voice 0 to 3. If attach changes the next voice's PER that tick, its reload uses the new value without changing whether it was already due.

## Attach and mixing

Volume-only sends the fetched word to the next voice's volume under VOL rules (bit6 selects 64, otherwise use low 6 bits). Period-only sends the entire word to the next PER. Both alternates volume and period per word, starting with volume at each block. This groups 2 bytes into a word and omits hardware request differences between 010/011. Manual playback also starts with volume. Changing ADKCON during playback leaves the alternating phase intact. Detaching preserves the target's last value. The latest CPU or attach write wins. Programmed PER/VOL copies retain CPU values separately from effective latches.

Attach mutes its source without stopping DMA/IRQ. Attaching ch3 only mutes it, with no wrap to ch0. Modulated PER 0 means 65536. Clamp 1..122 to 123 and increment PA-PER-CLAMPS. External PER writes follow the separate rejection rule.

Sum signed 8-bit sample×volume×2 per voice on each side. Maximum 32512 and minimum -32768 fit s16 without final clipping or filtering. Point sampling with zero-order hold causes aliasing. No claim of matching hardware quality or loudness.

## Verification, measurements and remaining work

```powershell
sigma tests/audio/paula-play.fs -e "PA-DEMO-MEMORY PA-DEMO-SETUP 16 FALSE PA-STREAM BYE"
python tests/scripts/verify-paula.py zig-out/bin/sigma --benchmark
```

Compare all PCM and state across the Python single-tick model and Forth reference, batched and split rendering. Include hand calculations for byte order, manual latch, IRQ masks, memory wrap, buffer retention and delayed PER changes, all 128 volume values, all 256 attach masks, retention of all 512 KiB and state atomicity on invalid inputs. Automated PCM checks send zeros after synthesis. Listening is separate. See completed Mac check 1147 below.

Measure 32768 frames excluding initialization, reset, warm-up and initial queue, with 7 fresh processes for each of 6 workloads. Save NTIME wall ns and user+system CPUTIME us. Separate normal, single-tick, all 4 voices at minimum period 123/LEN 1, modulation, 8 kHz volume writes and 8 kHz manual DAT. Include streaming enqueue and reclamation in timing. Before timing each workload, compare all PCM to Python in a separate untimed process. Raw data and decisions follow.

The auxiliary `python tests/scripts/verify-paula-stream.py path-to-SIGMA` uses an in-process fixture without opening real PCM. It verifies stereo 2-channel/4-byte offsets, every byte copied on partial→full→retry, timeout, close retries, main/cleanup exception precedence and ID retention, open failure and drain failure. Nonzero generated audio is copied only to memory. Separate hand calculations check 5 alternating boundaries for both attach (64→123→32→124) and the return to volume at an odd LEN 3 block boundary.

## Windows/Linux results and decision

Each of 6 configurations on Windows GNU and Linux musl (WSL), standard, without debug/graphics/extension, and additionally without float, passed 10 groups and 10 auxiliary tests. For all 6 workloads of 32768 frames, compared every untimed Forth byte and IRQ/clamp/fetch counts against Python. For 8192 frames with 1365 writes at 8 kHz, compared all stereo PCM across space reclamation beyond 1024 entries. Fixed 2048-frame SHA256 was ab75b30b15c8d7f96ad1d05d57931f054d132483ad9779a07b7f8ce5560ad52d.

| Workload | Windows real-time factor | Linux real-time factor |
| --- | --- | --- |
| Normal batched | 9.443 | 10.463 |
| Normal 1-tick | 0.568 | 0.708 |
| All 4 voices PER123/LEN1 | 6.556 | 7.880 |
| Volume/period modulation | 5.517 | 6.443 |
| 8kHz volume write | 8.626 | 10.289 |
| 8kHz manual DAT | 7.637 | 8.754 |

Factor is audio duration divided by median wall time. Each measurement covered 32768 frames, 2421346 ticks (about 0.683 seconds), across 7 fresh processes. Windows and Linux ran sequentially on the same AMD Ryzen 7 7700 (8 cores/16 threads) with other applications running and clocks unrestricted. All 6 workloads had nonzero samples on both sides, including modulation with nonzero volume. NTIME wall readings may reflect clock adjustments, so all 7 user+system CPU times were retained. See [full results, commands, source text and LF fingerprints](../measurements/2026-11-20-paula.json).

Keep this standalone Paula model in Forth without new builtins or native implementation. This does not establish real-time performance or compatibility for the full Amiga with Agnus bus or CPU/Copper. Applications requiring analog/LED filters need separate modeling and measurement. Sound quality differs from existing MML synthesis.

Core source matched all 19 PCM 1128 fingerprints. Reused ReleaseFast/cpu=baseline/strip=true executables. Standard executable growth was 0. Standard Windows HERE grew 549616 bytes on load (122880 to 672496), mainly 512 KiB memory and 24 KiB queue. This measures dictionary space separately from RSS. Pure synthesis also ran on both systems with audio/graphics/extension=false, reaching 37833 ticks and stack depth 0 after 512 frames.

Automated real PCM checks zeroed 8192 synthesized frames and verified stereo open/write/wait/drain/close and handle release after time overflow during rendering. Windows had AUDIO?=-1. WSL Linux used a silent consumer with AUDIO?=0, bypassing Linux hardware. The nonzero PCM fixture also bypasses devices and cannot establish listening acceptance.

Mac acceptance 1147 passed below, separately from existing PCM infrastructure Mac 1130. Windows/Linux PCM listening 1148/1149 also remained under their respective features.

Saved [review assessment, decisions and original design, implementation, supplementary and final reviews](../reviews/1137-review-response.md). Testing odd LEN 3 resolved the supplementary Medium finding. Final Claude review had no High/Medium findings. A negative control removing reset in a temporary copy detected a value mismatch with stack 0. Mac 1147 follows.

## Mac hardware acceptance (1147)

2026-11-20, main `cf080b4`, macOS 27.2.1 / Apple M5 / Zig 0.17.1. Zig source was unchanged since 9d1c528. Reused ReleaseFast / cpu=baseline / strip=true executables from 1130 (full, without debug/graphics/extension, without float/debug/graphics/extension, without audio/graphics/extension). Working files in `.work/1147-mac/` are outside Git.

| Target | Result |
| --- | --- |
| verify-paula.py --benchmark (full, without debug etc., without float) | 10 groups passed each, all results matched Windows. Fixed 2048 frames ab75b30b…ad52d |
| verify-paula-stream.py (same 3 configurations) | 10 checks passed each, matching Windows |
| Without audio/graphics/extension | `37833 0`, status 0 |
| Logical dictionary space | 122880→672496, difference 549616 bytes |
| Silent PCM submission | 8192 stereo frames, AUDIO?=-1, whole process about 0.284 seconds |

Synthesis workloads (32768 frames, median of 7 processes each, audio duration divided by wall time)

| Configuration | Normal batched | 1 tick | PER123/LEN1 | Modulation | 8 kHz volume | 8 kHz DAT |
| --- | --- | --- | --- | --- | --- | --- |
| Full | 14.27× | 0.90× | 9.81× | 7.95× | 12.94× | 11.37× |
| Without debug etc. | 10.85× | 0.78× | 7.16× | 6.30× | 9.77× | 8.76× |
| Without float | 11.03× | 0.81× | 7.79× | 6.47× | 10.40× | 9.08× |

To verify separation, wrote 6 (stop ch1/2) or 9 (stop ch0/3) to DMACON after demo setup. Over 1 second of rendering all right samples were 0 for left-only and all left samples were 0 for right-only (RMS with both active was 6795/6774).

Lemon listened in Ghostty (`.work/1147-mac/paula.fs`). Four-voice stereo lasted about 3 seconds, with correct left-only and right-only separation. Ctrl+C during continuous playback gave `CATCH= -28 handle=0`, followed by replay and `ACCEPT` input. Each run had 0 underruns, fd13 unchanged, threads 8→7. The first Ctrl+C occurred during synthesis and the OS terminated the process. The second confirmed the results above. As with NES/SID, existing rules allow OS termination on Ctrl+C during computation without checkpoints. In the full build (including extension and debug), wrapping synthesis in EXEC-LIMITED (budget 0) also catches Ctrl+C during synthesis as -28. As documented for execution control, wrapped calculations run about 2.8× slower. Estimates put the SID demo at about 1.3× real time on Mac and below real time at about 0.9× on Windows. We therefore omitted the wrapper from the example (prototyped 2026-11-20 and reverted after 20 of 20 full-build trials returned -28).

Windows/Linux listening to generated waveforms was pending then (later completed in 1155 for Windows and 1156 for Linux). Agnus bus, analog filters and Amiga hardware compatibility remain outside scope.
