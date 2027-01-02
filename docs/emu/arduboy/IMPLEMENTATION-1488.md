# 1488. Playing games (saves, window, audio and startup)

English · [日本語](IMPLEMENTATION-1488.ja.md) · [Index](../README.md)

## Conclusions (2026-12-07)

- Play with `sigma emu/arduboy/arduboy.fs game.hex` or the standalone executable. Use the arrow keys, Z (A), X (B), F5 (reset) and Esc (quit).
- Games save to a neighboring `.eep` file. If a write fails partway through, either the previous or the new save survives.
- Automated tests reported 0 failures on Linux, Windows and macOS. The user checked the display, keys, sound and saves on Windows.
- Many games run slower than the hardware (10–61% on an i7-8700K with window and audio). Audio breaks up when execution falls behind.
- FX, `.arduboy` ZIP files and LED display remain outside scope (decision in 1489). Mac display, key and audio checks were pending at the time and later waived.

## 1685 Game saves (`save.fs`)

- `AB@SAVE-ATTACH ( addr u -- )` derives `.eep`, `.eep.tmp` and `.eep.bak` names from the actual path of the loaded ROM and reads 1024 bytes into EEPROM. A missing file yields FF. `AB-LOAD` detaches the save without accessing the disk.
- `AB-SAVE-EEPROM` writes only on changes and first checks that the disk contents match the last read or write. It writes tmp, renames the old eep to bak, renames tmp to eep and deletes bak. On normal exit `AB@SAVE-FINISH` completes the 1 byte being written without advancing the CPU, then saves.
- On retry after failure, first promote any surviving complete tmp to eep, then write the new contents. Handle tmp and bak only when their contents still match what the emulator wrote. Otherwise report an error and leave them untouched.
- Each error occupies 1 line, `ARDUBOY error phase=eeprom code=... file="..." tmp="..." bak="..."`. The tmp and bak fields appear only when those files exist.
- One difference from the specification concerns failure to delete bak. The new save is already in place, so we clear dirty, track the pending deletion separately and retry at the next `AB-SAVE-EEPROM` and normal exit. Another failure raises another error.
- Codex reviewed this twice. We corrected the 3 first-round findings. We left the 1 second-round finding (losing a handle when close fails twice in succession) unchanged. Sigma close can fail with the file still open only for managed writers or readers such as pipes, which ordinary file I/O does not use. We included 1 retry.
- See `tests/test-save.fs`. The full suite reported passed 76133313 failed 0 both in native mode and with `--no-native-code`.

## 1686 Window display and keyboard input (`host.fs`)

- `AB-RUN` opens a window and runs until Esc, a window close or an error. `AB-KEY!`, `AB-KEY-DEFAULTS`, `AB-SCALE`, `AB-PAINT` and `AB-DISPOSE` follow section 8.1. F5 resets the machine.
- The clock, waits, keys and window use execution tokens (xt) held in variables. Tests substitute a clock and keys without opening a real window.
- Frame timing uses the origin and accumulated fractional remainder from chapter 5. When more than 100 ms behind, reset the origin without discarding virtual time or speeding up later to catch up. Also reset it if the clock moves backward or jumps by more than 1 second. Count these cases in `AB@HOST-LATE` and `AB@HOST-CLOCK-JUMPS` respectively.
- Present only changed images, averaging at most 60 per second with at least 13.6 ms between consecutive images. With 1 ms wait granularity, a strict 16.7 ms requirement would drop even on-time frames.
- Draw to SCREEN even if another image is the current drawing target, then restore the original target.
- When the window cannot open and output goes to the terminal, skip focus checks.
- The tests exceeded Sigma's 65,535-instruction limit, so we split them into `tests/run.fs` (machine) and `tests/run-host.fs` (saves, window and audio). **Run both.** The emulator alone uses about 30% of the limit.
- Two Codex reviews led to fixes for the drawing target and presentation intervals (2 rounds).
- Using XTest on a virtual display (Xvfb), we verified Z, X, arrows, simultaneous presses, uppercase letters, focus loss, F5 and Esc.

## 1687 Audio output (`audio.fs`)

- Send samples from `sound.fs` each frame to a single stream opened with `48000 1 4096 PCM-OPEN`. Retain any excess locally and pause the machine until the stream accepts it all. Esc, F5 and close still work during the wait. Never drop, stretch or duplicate samples.
- To prevent underruns, if fewer than 1600 samples (33 ms) remain queued after sending, start the next frame immediately and adjust the wall-clock origin accordingly. This builds a margin at startup, after delays and when the audio device clock runs fast. Typical latency is 1600–3300 samples (33–69 ms) plus device latency.
- Games slower than hardware suffer audio underruns as described in chapter 5. `AB@AUDIO-UNDERRUNS` counts them.
- When `AB-MUTE` is true, skip opening audio. If no audio device exists, print a 1-line warning and continue silently. Open or send failures terminate with an error.
- F5 stops, closes and reopens audio. If closing fails, keep the handle and retry on `AB-DISPOSE` or the next `AB-RUN`.
- Two Codex reviews led to 2 cleanup fixes and 2 test fixes. Ignore errors reading underrun counts because they affect only statistics. Continue closing the stream.
- A sleep-only ROM ran for 10 seconds on a virtual display with a device-free audio engine. There were 0 underruns and at most 2635 samples queued. Task 1691 checks actual audio.

## 1688 Startup and exit (`play.fs`)

- Run `sigma emu/arduboy/arduboy.fs game.hex` at the repository root to play. With no arguments or with `-e` first, it only loads the words.
- `AB-PLAY` loads the game, attaches `.eep`, runs `AB-RUN` and saves. Normal exit (Esc or close) saves even if window or audio cleanup fails. An error stop skips saving and warns of unwritten changes. You can then save explicitly with `AB-SAVE-EEPROM`.
- Print 1 line per error. `AB-MAIN` then invokes QUIT with exit status 1. If both window close and save fail, print 2 lines and return the first exception.
- `tools/check-play.py` (Linux, Xvfb) sends real key events to a virtual display to test usage errors, saving, restarting, F5, window close, error exits and filenames containing Japanese characters and spaces.

## 1689 Standalone executable (`build-app.fs`)

- `sigma emu/arduboy/build-app.fs` creates `.work/arduboy/app/arduboy` (`arduboy.exe` on Windows), about 5.7 MB on Linux. Launch from another directory by passing 1 HEX file.
- `check-play.py` reported 0 failures both from source and with the standalone executable.
- Codex reviewed 1688 and 1689 together once. We fixed reporting for 2 simultaneous errors and filled 2 gaps in test coverage.

## 1690 Overall speed

**None of the games reached real time.** In accordance with chapter 10, we treat this as a reduced-speed Forth version (decision of 2026-11-28).

- Tools included `bench/play-bench.fs` (1 process per run, 10 virtual seconds after 2 virtual seconds of warmup) and `tools/run-play-bench.py` (3 runs for each of 20 representative games).
- Before measurement we changed `AB-FRAMEBUFFER` from pixel-by-pixel to row-by-row processing (1.59 ms → 0.18 ms per call with the display on). A test compares it against `AB@OLED-PIXEL`.
- Conditions on 2026-12-07 were an i7-8700K, Linux, fast Sigma (SHA256 prefix `8e9c956b34e16691`), no input and 3 simultaneous runs on separate physical cores. The window used Xvfb and sound used a device-free engine. All 120 runs succeeded. We checked clock changes only in windowed runs.
- Speed is a percentage of hardware speed (16 MHz), shown as median (minimum–maximum). Other columns refer to windowed runs with audio. The p95, presented frame count and underruns come from the median-speed run. Maximum frame time and input interval are maxima across 3 runs.

| Game | Headless | Window and audio | Frame p95 ms | Max frame ms | Frames presented | Audio underruns | Max input polling interval ms |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| Rogue | 67.3 (67.1–67.4) | 61.0 (60.3–61.0) | 90 | 98 | 34 | 234 | 5.3 |
| Bangi | 62.0 (61.4–62.0) | 58.0 (57.8–58.0) | 67 | 73 | 178 | 269 | 5.9 |
| ArduLO | 54.9 (54.9–55.6) | 52.0 (52.0–52.0) | 59 | 63 | 5 | 438 | 5.6 |
| Minesweeper | 49.0 (48.9–49.1) | 46.3 (46.1–46.7) | 43 | 53 | 30 | 601 | 4.8 |
| Reversi | 44.0 (44.0–44.1) | 41.8 (41.4–41.8) | 48 | 65 | 0 | 601 | 8.2 |
| 1944 | 41.2 (41.2–41.3) | 39.0 (38.9–39.4) | 52 | 55 | 0 | 601 | 7.7 |
| Helii | 40.9 (40.4–40.9) | 37.8 (37.6–38.5) | 75 | 163 | 1 | 456 | 7.9 |
| Fire | 39.3 (39.1–39.4) | 37.5 (37.5–37.5) | 65 | 80 | 0 | 602 | 7.1 |
| ARDecipher | 38.3 (37.9–38.4) | 36.3 (36.3–36.6) | 60 | 65 | 0 | 595 | 6.3 |
| 1943 | 34.8 (34.6–34.9) | 33.2 (33.1–33.2) | 82 | 100 | 65 | 602 | 6.4 |
| Pong | 33.9 (33.6–34.1) | 32.5 (32.5–32.6) | 91 | 167 | 1 | 490 | 5.5 |
| CastleBoy | 24.8 (24.4–24.8) | 23.5 (23.4–23.6) | 86 | 139 | 60 | 601 | 6.5 |
| Choplifter | 21.2 (21.0–21.2) | 20.0 (20.0–20.2) | 113 | 121 | 160 | 578 | 5.8 |
| Ardu-man | 19.7 (19.7–19.7) | 18.7 (18.7–18.8) | 123 | 168 | 1 | 601 | 9.1 |
| Dark & Under | 16.8 (16.7–17.0) | 16.2 (16.1–16.2) | 114 | 129 | 0 | 601 | 5.9 |
| Ardu-Racer | 16.7 (16.5–16.7) | 15.9 (15.8–16.0) | 114 | 122 | 1 | 584 | 5.6 |
| Galaxion | 14.7 (14.7–14.8) | 14.2 (14.2–14.2) | 123 | 135 | 0 | 601 | 6.8 |
| Nohzdyve | 14.8 (14.8–14.9) | 14.2 (14.1–14.3) | 140 | 145 | 107 | 601 | 5.5 |
| Night Raid | 14.9 (14.9–14.9) | 14.1 (14.1–14.8) | 120 | 172 | 525 | 601 | 7.6 |
| Ard-Drivin | 11.0 (10.8–11.1) | 10.5 (10.4–10.6) | 161 | 326 | 575 | 601 | 7.1 |

- Adding the window and audio reduced speed by 3–10%. The longest input polling interval was 9.1 ms, within the 50 ms limit.
- Three runs of 60 virtual seconds on a sleep-only machine (`BENCH-REALTIME`) achieved 99.9–100.0% of real time with 0 underruns. The initial measurement of 1 underrun was a tool error that counted time spent sorting results after measurement (fixed in `42af9fa`). The table above predates this fix and may overcount underruns by 1.
- We relied on measurements from 1483–1487 for the CPU-only and timer/IRQ stages in chapter 10.

### Windows and Mac speed (headless)

Medians of 3 runs with `tools/run-play-bench.py ... headless 3` at `6c782e1`. There were 0 failures or clock changes.

- Windows 11, Ryzen 7 7700 (Sigma SHA256 prefix `A44D181B`). Rogue 120.2, Bangi 116.5, ArduLO 101.4, Minesweeper 96.1, Reversi 86.6, 1944 78.2, Fire 76.7, Helii 74.4, ARDecipher 69.6, 1943 65.2, Pong 62.5, CastleBoy 46.4, Choplifter 36.4, Ardu-man 34.9, Dark & Under 29.4, Ardu-Racer 28.8, Night Raid 26.6, Galaxion 26.2, Nohzdyve 24.5 and Ard-Drivin 21.6. Three games reached 100% or more.
- macOS 27.2.1, Apple M5. 1943 reached 81.0 (only 1 ROM available).

### Windows with window and audio (actual audio device, `42af9fa`, 1 run each)

| Subject | Speed % | Underruns | Max queued samples | Max input polling interval ms |
| --- | ---: | ---: | ---: | ---: |
| Sleep-only machine, 60 seconds (2 runs) | 99.9, 99.9 | 0, 0 | 3759 | 17.5 |
| Rogue | 100.2 | 0 | 4096 | 17.0 |
| ArduLO | 100.1 | 2 | 2640 | 15.1 |
| Bangi | 89.3 | 146 | 4096 | 16.6 |

- The sleep-only machine met the chapter 10 criteria (0.99–1.01, 0 underruns, input within 50 ms).
- Bangi averaged 116.5% headless but had a demanding first 3 seconds. Scaling Linux per-second rates to the Windows average gives 65%, 66% and 82%, then about 160%. Lighter scenes are capped at real time, so the overall estimate is 88.7%, consistent with measurement. **Even a headless average above 100% allows slowdowns in demanding scenes.**
- ArduLO ran consistently near 100% with no margin and had 2 underruns.
- Input intervals of 15–17 ms reflect Windows completing `1 MS` at about 15.6 ms granularity. Test 1690 in `tests/test-host.fs` showed no accumulation of lag or underruns at that granularity with repeating frame times of 35, 5 and 5 ms. We tried polling the clock instead of sleeping and saw no difference, so we omitted that change.

### Correction concerning `--no-native-code`

References in records 1484–1488 to testing both native and `--no-native-code` mean **2 runs on the same VM**. Machine code generation defaults to off for `-Dnative-code` and the default limit is 0, so an ordinary fast build never uses it. A simple loop on this executable also showed no difference. We now run only once.

Task 1720 checked a machine-code-generating configuration (`-Dnative-code=l1 -Dnative-code-limit-mib=64`) on 2026-12-08 on Linux. All 3 suites reported matching counts and failed 0. All 20 games in `core-set.json` produced the same screens and RAM as the ordinary build after 48 million cycles. However, a build counting entries into generated code recorded **0 entries** for `run-devices.fs`, `run-host.fs` and 1943. A word containing only a simple loop did enter generated code. The emulator generated machine code but did not execute it.

## 1691 Checks on a physical Windows machine (2026-12-07)

- Automated tests (`6c782e1`) on Windows 11 and macOS 27.2.1 reported `run.fs` passed 80816871 failed 0 and `run-host.fs` passed 40278 failed 0. Counts matched Linux.
- The standalone executable built on all 3 operating systems and returned exit status 1 on usage errors and missing files.
- On Windows the user ran ArduLO and 1943 with `arduboy.exe` and checked the display, arrows, Z, X, simultaneous presses, audio, resizing, F5, Esc, the × button and `.eep` saving. **Everything worked. 1943 was slow** (65% of hardware speed headless).
- The original plan excluded Mac display, keyboard and sound checks, so we did not run them.

## 1693 Investigating slow execution on Windows (2026-12-07)

**We found no Windows-specific slowdown. Executing AVR instructions individually consumes most of the time.** We made no program changes.

### Same-machine comparison (Ryzen 7 7700, headless, `cd70be9`, medians for 3 games × 3 runs per round, %)

| Round (in run order) | 1943 | Bangi | Galaxion |
| --- | ---: | ---: | ---: |
| Windows, no CPU selection 1 | 67.0 | 120.8 | 27.1 |
| Windows, baseline 1 | 59.2 | 114.0 | 25.5 |
| Windows, baseline 2 | 60.3 | 108.2 | 24.3 |
| Windows, no CPU selection 2 | 60.8 | 108.8 | 24.6 |
| Windows, no CPU selection 3 | 67.2 | 120.7 | 27.1 |
| WSL, no CPU selection 1 | 66.2 | 119.1 | 26.9 |
| WSL, baseline 1 | 65.3 | 116.9 | 26.5 |
| WSL, baseline 2 | 65.4 | 116.2 | 26.5 |
| WSL, no CPU selection 2 | 66.7 | 119.9 | 27.3 |
| Windows, no CPU selection 4 | 67.3 | 121.0 | 27.1 |
| Windows, baseline 3 | 63.5 | 113.8 | 25.4 |

- Without CPU selection, Windows and WSL differed by about 2% at most, except for the second Windows round. That round alone was about 10% slower for an unknown reason. The preceding 2 baseline rounds may have experienced the same effect.
- The third baseline round was about 6% slower than the immediately preceding round without CPU selection (about 1–3% on WSL). Within-round variability prevents a precise comparison.
- The power plan was Balanced. Sigma nearly saturated 1 core with an estimated clock speed of about 5.3 GHz.
- The user authorized WSL only for this comparison.
- With window and audio, 1943 reached 66.8/66.9/67.2% (minimum/median/maximum, Windows, no CPU selection, 3 runs). The difference from headless execution fell within measurement noise. Over 10 virtual seconds (about 15 seconds), audio underruns totaled 411–443 and the maximum input polling interval was 3.5 ms.

### Where time goes (i7-8700K)

- Profiling the first 5.5 virtual seconds of 1943 with `--profile` attributed 35% of Sigma operations to `AB@CPU-RUN-AWAKE` itself and 15% to `AB@IRQ-POLL` and its callees. These percentages are approximate because `--profile` disables short-word inlining.
- Experiments on a copy of the code gave the following headless percentages (medians of 2–3 runs). Final screen and data memory hashes matched in every case.

| Experiment | 1943 | Bangi |
| --- | ---: | ---: |
| Current implementation | 36.9 | 65.7 |
| Reduce interrupt polling to 1 comparison with the scheduled time | 37.8 | 67.4 |
| Replace `9 CELLS MOVE` with 9 pairs of `@ !` | 34.5 | 61.8 |
| Combine the above 2 changes and omit per-instruction stop, phase, line, range and trace processing to estimate the upper bound | 37.8 | 67.6 |

- Keeping `MOVE` and omitting everything else suggests a gain of about 10% (calculated estimate only). Running 1943 at hardware speed on Windows requires about 1.5×, beyond these adjustments.

## 1694 Prototype for translating instruction sequences into Forth words (2026-12-08)

**Speed roughly doubles.** We left production code unchanged. The prototype is under `.work/arduboy/1694/` (`gen.py`, `base.fs` and `tree.patch`). Do not commit words generated from games.

- Instruction counts (`hist.fs`, `blocks.py`, 5.5 virtual seconds) showed that the top 20 sequences accounted for 90% in 1943 and 79% in Bangi. The top 40 accounted for 98% and 94%.
- Translate each of the 100 most frequently executed sequences into a Forth word. Look up flags in tables and skip those overwritten before use. Use the current interpreter when a scheduled event or interrupt falls within the sequence.

| Hardware = 100%, i7-8700K, headless, 10 virtual seconds without buttons, 3 runs | Current | Prototype |
| --- | ---: | ---: |
| 1943 | 32, 32, 32 | 72, 71, 72 |
| Bangi | 40, 40, 39 | 77, 77, 77 |

- Final cycle, PC, screen and data memory matched the current implementation. A 10-virtual-second run with buttons also matched at all 10 points sampled at 1-second intervals. We checked only these 2 games.
- The prototype translates each game in Python ahead of time using the counts. The speed figures exclude translation time. We took no Windows measurements.

Production issues to address include the findings from Codex review `trace1`.

- Translate, select sequences and count executions entirely in Forth during gameplay.
- Sigma's code space holds up to 65,535 ops. The initial attempt with many long sequences (121 averaging 17 instructions) did not fit. Check remaining capacity and stop accordingly.
- When falling back to interpretation partway through a sequence, avoid repeatedly selecting the same sequence forever (when indirect LD/ST targets I/O). This issue remains in the prototype.
- Preserve correct flags even just before an instruction that stops on error. Check high address bits for JMP/CALL and the PC range.
- Match START, OPCODE and BUS values in diagnostics and snapshots or document differences in the specification.
- Discard generated words when flash changes or another game loads.

## 1745 Production instruction sequence translation (2026-12-08)

Implemented at the user's direction in `fast.fs` (Forth only). See SPECIFICATION.md 4.4. Translation is automatic during play. Translating 100 sequences takes about 6 ms (measured with prototype words).

| Hardware = 100%, i7-8700K, headless, 10 virtual seconds without buttons, 3 sequential runs per game | Interpreter only | With translation |
| --- | ---: | ---: |
| 1943 | 31, 31, 31 | 67, 67, 67 |
| Bangi | 38, 39, 38 | 74, 73, 73 |

- For 20 representative games (`.work/arduboy/1745/compare.py`, buttons enabled, 6 in parallel), cycle, PC, screen and data memory matched interpreter-only results at 10 points spaced 1 virtual second apart in every game. Speed increased by 1.5–3.7×.
- Splitting sequences at the start of another sequence nearly eliminated code space rebuilds. With 5 concurrent games, Galaxion rose from 34 to 47% and Night Raid from 28 to 39%.
- Test `tests/run-fast.fs` (passed 429196) compares 53,293 translatable instruction words in 6 states each and 20,000 random sequences of 12 instructions in 6 states each against the interpreter. It also checks I/O read loops, flash changes, loading another game and hook changes. We confirmed failures when ADC omitted reading C or a mid-sequence exit skipped flags.
- Display, keys, audio and exit worked in the Linux window (Omega Monsters, ArduGolf) and standalone executable (Omega Monsters).
- Codex review `fast1` found 2 issues. Loading a different game while translation was active left the previous game's words in place, and changing the output hook still allowed their use. We fixed both and added tests. We fixed 4 of the 5 prototype findings and documented diagnostic values in the specification.
- Windows (1750, Ryzen 7 7700, Windows 11 Pro, `7c03790`, run by Claude on Windows). `run-fast.fs` passed 429196 and `run.fs` passed 75764889, both failed 0. In 3 alternating headless runs of 10 virtual seconds without buttons, 1943 went from 54, 54, 54 to 129, 128, 129% and Bangi from 71, 70, 70 to 145, 144, 145%. Cycle, PC, screen and data memory matched Linux. `arduboy.exe` built and displayed usage with no arguments. We took no Windows speed measurements with window and audio enabled.
- Manual table values (1751, i7-8700K, translation enabled). We ran 20 games plus 2 FX games with `.work/arduboy/1745/table.py` (headless, buttons enabled, 10 virtual seconds, 2 concurrent, 1 run). With window and audio, `run-play-bench.py` (Xvfb, median of 3 runs) measured 66.0% for 1943 and 82.7% for Bangi. Audio underruns over 10 virtual seconds totaled 453–458 for 1943 and 158 for Bangi because neither reached hardware speed. We also enabled translation in `play-bench.fs`.
- Mac (1731, Apple M5, macOS 27.2.1, `eec271d`, run by Claude on Mac). All 4 suites matched Linux counts with failed 0. For 1943 (headless, 10 virtual seconds without buttons, 3 alternating runs) speed went from 75, 75, 75 to 176, 176, 175%. Cycle, PC, screen and data memory matched Linux.
