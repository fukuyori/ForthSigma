# Development and implementation

[Documentation](../README.md) · [日本語](README.ja.md)

Follow implementation notes and changes by component.

[Version update checklist](../version-update-checklist.md)

[General](#group-0) · [Audio](#group-1) · [Forth compatibility](#group-2) · [Task control](#group-3)

<a id="group-0"></a>

## General

- [Nonblocking I/O — implementation and verification (639)](ASYNC_IO_IMPLEMENTATION.md) · [日本語](ASYNC_IO_IMPLEMENTATION.ja.md)
- [613 Implementation and validation record](CORE_EXTENSION_IMPLEMENTATION.md) · [日本語](CORE_EXTENSION_IMPLEMENTATION.ja.md)
- [652 Execution control — implementation and verification](EXECUTION_CONTROL_IMPLEMENTATION.md) · [日本語](EXECUTION_CONTROL_IMPLEMENTATION.ja.md)
- [1078 Implementation record for file input waits](FILE_INPUT_WAIT_IMPLEMENTATION.md) · [日本語](FILE_INPUT_WAIT_IMPLEMENTATION.ja.md)
- [646 Filesystem extensions — implementation and verification](FILESYSTEM_IMPLEMENTATION.md) · [日本語](FILESYSTEM_IMPLEMENTATION.ja.md)
- [Unicode grapheme boundaries (640) — implementation and verification](GRAPHEME_IMPLEMENTATION.md) · [日本語](GRAPHEME_IMPLEMENTATION.ja.md)
- [ForthSigma handoff](HANDOFF.md) · [日本語](HANDOFF.ja.md)
- [Zig implementation notes](IMPLEMENTATION.md)
- [Terminal SHOW output activity (tque698)](OUTPUT_ACTIVITY_FIX.md)
- [997 Physical key implementation and acceptance record](PHYSICAL_KEY_IMPLEMENTATION.md) · [日本語](PHYSICAL_KEY_IMPLEMENTATION.ja.md)
- [Saving PNG files with alpha (1309)](PNG_ALPHA_SAVE.md) · [日本語](PNG_ALPHA_SAVE.ja.md)
- [Child process management implementation record (643)](PROCESS_MANAGEMENT_IMPLEMENTATION.md) · [日本語](PROCESS_MANAGEMENT_IMPLEMENTATION.ja.md)
- [Saved application startup — implementation and verification](SAVED_APPLICATION_STARTUP_IMPLEMENTATION.md) · [日本語](SAVED_APPLICATION_STARTUP_IMPLEMENTATION.ja.md)

<a id="group-1"></a>

## Audio

- [Forth audio for the Apple II/II+ built-in speaker and Mockingboard (1179)](APPLE2_AUDIO_FORTH.md) · [日本語](APPLE2_AUDIO_FORTH.ja.md)
- [CHIP-8 / SUPER-CHIP / XO-CHIP audio model (1164)](CHIP8_AUDIO_FORTH.md) · [日本語](CHIP8_AUDIO_FORTH.ja.md)
- [NES APU prototype in Forth (4 NTSC voices, 1134)](NES_APU_FORTH.md) · [日本語](NES_APU_FORTH.ja.md)
- [Forth prototype of NES DMC and five voices (1135)](NES_DMC_FORTH.md) · [日本語](NES_DMC_FORTH.ja.md)
- [Forth register model of Paula (1137)](PAULA_FORTH.md) · [日本語](PAULA_FORTH.ja.md)
- [PCM03 Audio host shutdown and cleanup (1127)](PCM_HOST_LIFETIME_IMPLEMENTATION.md) · [日本語](PCM_HOST_LIFETIME_IMPLEMENTATION.ja.md)
- [PCM public words — implementation and Windows/Linux verification (1128 / 1129)](PCM_PUBLIC_IMPLEMENTATION.md) · [日本語](PCM_PUBLIC_IMPLEMENTATION.ja.md)
- [PCM streams — internal implementation and verification (998 / 1125 and 1126)](PCM_STREAM_IMPLEMENTATION.md) · [日本語](PCM_STREAM_IMPLEMENTATION.ja.md)
- [Forth audio prototype and measurement (999 / 1131)](PCM_SYNTH_PROTOTYPE.md) · [日本語](PCM_SYNTH_PROTOTYPE.ja.md)
- [Forth model of the C64 SID (1136, 1141/1142)](SID_FORTH.md) · [日本語](SID_FORTH.ja.md)
- [Forth sound model of the standard SNES S-DSP (1174)](SNES_DSP_AUDIO_FORTH.md) · [日本語](SNES_DSP_AUDIO_FORTH.ja.md)
- [Atari ST YM2149 support audit and Forth model (1138)](YM2149_FORTH.md) · [日本語](YM2149_FORTH.ja.md)
- [ZX Spectrum 48K/128K sound in Forth (1169)](ZX_SPECTRUM_AUDIO_FORTH.md) · [日本語](ZX_SPECTRUM_AUDIO_FORTH.ja.md)

<a id="group-2"></a>

## Forth compatibility

- [P02 implementation notes on arithmetic and numeric I/O](P02_IMPLEMENTATION.md) · [日本語](P02_IMPLEMENTATION.ja.md)
- [P03 memory and data layout implementation record](P03_IMPLEMENTATION.md) · [日本語](P03_IMPLEMENTATION.ja.md)
- [P04 implementation and validation](P04_IMPLEMENTATION.md)
- [P05 implementation and validation](P05_IMPLEMENTATION.md)
- [P06 implementation and validation](P06_IMPLEMENTATION.md)
- [P07 implementation and validation](P07_IMPLEMENTATION.md)
- [P08 implementation and validation](P08_IMPLEMENTATION.md)
- [P09 diagnostics and development support](P09_IMPLEMENTATION.md)
- [P10 implementation record](P10_IMPLEMENTATION.md) · [日本語](P10_IMPLEMENTATION.ja.md)

<a id="group-3"></a>

## Task control

- [Task 1359 — Production implementation of the internal explicit Snapshot API](TASK_CONTROL_IMPL_1359.md) · [日本語](TASK_CONTROL_IMPL_1359.ja.md)
- [Task control 05-C — Permission checks (1360)](TASK_CONTROL_IMPL_1360.md) · [日本語](TASK_CONTROL_IMPL_1360.ja.md)
- [Task 1361 — Input and result transfer (review fixes)](TASK_CONTROL_IMPL_1361.md) · [日本語](TASK_CONTROL_IMPL_1361.ja.md)
- [Task 1362 — VM lifetime for a single job](TASK_CONTROL_IMPL_1362.md) · [日本語](TASK_CONTROL_IMPL_1362.ja.md)
- [Task 1364 — Task ledger and handles](TASK_CONTROL_IMPL_1364.md) · [日本語](TASK_CONTROL_IMPL_1364.ja.md)
- [Task 1365 — Owned buffers for results and diagnostics](TASK_CONTROL_IMPL_1365.md) · [日本語](TASK_CONTROL_IMPL_1365.ja.md)
- [Task control 02-D — Submission queue and completion storage (1366)](TASK_CONTROL_IMPL_1366.md) · [日本語](TASK_CONTROL_IMPL_1366.ja.md)
- [Task control 02-E — State reproduction tests (1367)](TASK_CONTROL_IMPL_1367.md) · [日本語](TASK_CONTROL_IMPL_1367.ja.md)
- [Task control 03-B (1369) implementation record](TASK_CONTROL_IMPL_1369.md) · [日本語](TASK_CONTROL_IMPL_1369.ja.md)
- [Task 1370 — Connecting paint completion to the common Wake](TASK_CONTROL_IMPL_1370.md) · [日本語](TASK_CONTROL_IMPL_1370.ja.md)
- [Task 1371 — Task control 03-D scheduling](TASK_CONTROL_IMPL_1371.md) · [日本語](TASK_CONTROL_IMPL_1371.ja.md)
- [Task control 03-E (1372) — Wait reproduction tests](TASK_CONTROL_IMPL_1372.md) · [日本語](TASK_CONTROL_IMPL_1372.ja.md)
- [Task 1373 — Task control 04-A cancellation implementation](TASK_CONTROL_IMPL_1373.md) · [日本語](TASK_CONTROL_IMPL_1373.ja.md)
- [Task 1374 — Shutdown cleanup after integration with 1375](TASK_CONTROL_IMPL_1374.md) · [日本語](TASK_CONTROL_IMPL_1374.ja.md)
- [Task 1375 — Handling an unresponsive worker and integration with 1374](TASK_CONTROL_IMPL_1375.md) · [日本語](TASK_CONTROL_IMPL_1375.ja.md)
- [Task control 04-D (1376) — Cleanup reproduction tests](TASK_CONTROL_IMPL_1376.md) · [日本語](TASK_CONTROL_IMPL_1376.ja.md)
- [Task control 06-C — Public words and documentation (1379)](TASK_CONTROL_IMPL_1379.md) · [日本語](TASK_CONTROL_IMPL_1379.ja.md)
- [Task control 06-D — Examples and integration tests (1380)](TASK_CONTROL_IMPL_1380.md) · [日本語](TASK_CONTROL_IMPL_1380.ja.md)
- [Task Control 06-E — Configuration Tests (1381)](TASK_CONTROL_IMPL_1381.md) · [日本語](TASK_CONTROL_IMPL_1381.ja.md)
- [Task 1382 — Preparing Windows and Linux hardware acceptance](TASK_CONTROL_IMPL_1382.md) · [日本語](TASK_CONTROL_IMPL_1382.ja.md)
- [1383 Task Control 06-G — Preparing macOS hardware acceptance](TASK_CONTROL_IMPL_1383.md) · [日本語](TASK_CONTROL_IMPL_1383.ja.md)
- [Task 1384 — Reducing W1's impact on the normal path](TASK_CONTROL_IMPL_1384.md) · [日本語](TASK_CONTROL_IMPL_1384.ja.md)
- [Task 1387 — Task Control 03-F Schedule integration](TASK_CONTROL_IMPL_1387.md) · [日本語](TASK_CONTROL_IMPL_1387.ja.md)
- [tque 1390: single-VM A/A'/B comparison tooling](TASK_CONTROL_IMPL_1390.md) · [日本語](TASK_CONTROL_IMPL_1390.ja.md)
- [tque 1391, 1392, 1393: single-VM run-time measurement and verdict](TASK_CONTROL_IMPL_1391.md) · [日本語](TASK_CONTROL_IMPL_1391.ja.md)
- [1394: native task drawing and resource shutdown](TASK_CONTROL_IMPL_1394.md) · [日本語](TASK_CONTROL_IMPL_1394.ja.md)
- [tque 1396: queue residence endpoints](TASK_CONTROL_IMPL_1396.md) · [日本語](TASK_CONTROL_IMPL_1396.ja.md)
- [tque 1397: Windows real-machine check of the added fixtures](TASK_CONTROL_IMPL_1397.md) · [日本語](TASK_CONTROL_IMPL_1397.ja.md)
- [tque 1398: Linux real-machine check of the added fixtures](TASK_CONTROL_IMPL_1398.md) · [日本語](TASK_CONTROL_IMPL_1398.ja.md)
- [tque 1399: macOS real-machine check of the added fixtures](TASK_CONTROL_IMPL_1399.md) · [日本語](TASK_CONTROL_IMPL_1399.ja.md)
- [AC-28: task exclusion checks (1400)](TASK_CONTROL_IMPL_1400.md) · [日本語](TASK_CONTROL_IMPL_1400.ja.md)
- [Task 1401: deterministic embedded text](TASK_CONTROL_IMPL_1401.md) · [日本語](TASK_CONTROL_IMPL_1401.ja.md)
- [tque 1402: matched single-VM layout variants](TASK_CONTROL_IMPL_1402.md) · [日本語](TASK_CONTROL_IMPL_1402.ja.md)
- [tque 1403: Windows PDB single-VM layout inspection](TASK_CONTROL_IMPL_1403.md) · [日本語](TASK_CONTROL_IMPL_1403.ja.md)
- [tque 1406: Linux X11 paint batching](TASK_CONTROL_IMPL_1406.md) · [日本語](TASK_CONTROL_IMPL_1406.ja.md)
- [tque 1407: Windows native paint pair, measured again](TASK_CONTROL_IMPL_1407.md) · [日本語](TASK_CONTROL_IMPL_1407.ja.md)
- [tque 1408: TASK-SUBMIT latency measurement](TASK_CONTROL_IMPL_1408.md) · [日本語](TASK_CONTROL_IMPL_1408.ja.md)
- [Task 1352 — W1 cancellation path prototype](TASK_CONTROL_PROTO_1352.md) · [日本語](TASK_CONTROL_PROTO_1352.ja.md)
- [Task 1353 — Minimal isolation prototype and review changes](TASK_CONTROL_PROTO_1353.md) · [日本語](TASK_CONTROL_PROTO_1353.ja.md)
- [1354 — Explicit Snapshot prototype (review revision)](TASK_CONTROL_PROTO_1354.md) · [日本語](TASK_CONTROL_PROTO_1354.ja.md)
- [Task 1355 — comparing the effect of W1 on normal builds](TASK_CONTROL_PROTO_1355.md) · [日本語](TASK_CONTROL_PROTO_1355.ja.md)
- [Task 1356 — task control 01-C5 timing measurements](TASK_CONTROL_PROTO_1356.md) · [日本語](TASK_CONTROL_PROTO_1356.ja.md)
