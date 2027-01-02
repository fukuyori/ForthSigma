# 997 Physical key implementation and acceptance record

English · [日本語](PHYSICAL_KEY_IMPLEMENTATION.ja.md) · [Index](README.md)

2026-11-19. Completed 1084 (native integration), 1085 (public words), 1086 (integration review) and 1081 (automated Windows/Linux acceptance). **Overall 997 remains open. Completed 1087 (physical Windows US keyboard) and 1089 (additional Windows JIS checks). Imported remote records for 1082 (physical Mac) and 1090 (physical Linux JIS keyboard). See current tque structure for Linux US status.**

## Implementation

- `src/core/physical_keys.zig` provides 256-bit state, 256 edges, overflow preserving earlier history, sticky resynchronization, stale snapshot handling and Host/Ops. Independent of text input and the existing 16-key KEY-HELD? state.
- `src/physical_key_map.zig` maps Windows Set1/E0, Darwin keyCode and XKB position names to HID. SDL tables retain the zlib notice and are marked as modified. No new SDL library dependency.
- `src/physical_key_protocol.zig` implements Mac Sender/Receiver with u64 sequence numbers, latest dirty snapshot, missing/malformed line detection, discarding reads after close and recovery of a final release without subsequent edges.
- Windows captures 4 KEY/SYSKEY types before character conversion under existing SRW lock. Pause and PrintScreen are unsupported. A UI timer and GetKeyState recover missing releases for both Shift keys. Timer failure disables support for both Shift keys.
- Linux uses XKB GetNames/NamesNotify position names without inferring from keycode-8 or keysym characters. Apply a release only after checking for repeat pairs. Distinguish unsupported/XError from disconnection. Expose _NET_WM_PID to restrict test input to owned process windows.
- Mac observes NSApplication.sendEvent: and delegates to its superclass. Separate state lock from stdout try-lock, coalescing into a dirty snapshot without blocking. Existing command reader thread retries every 16 ms. Parent SCANSYNC avoids duplicate sends after successful write.
- GRAPHICS adds SCAN-INPUT?, SCAN-SUPPORTED?, SCAN-HELD?, KEY-EVENT, KEY-RESYNC and 218 SC constants (215 usages + 3 kinds). Append 5 lower-level builtins to existing enum and registration order. Out-of-range gives -24, invalid address -9. Reserve 3 cells before consuming an event. Update snapshots in order of validation, workspace, logical memory and written.
- Images exclude state, history and host references. Perform a nonfailing boundary reset only after successful restore. Treat notifications pending in OS/Mac pipe as arriving after restore. Adding builtins changes image ABI signature, requiring regeneration of images saved by earlier executables.

## Final verification performed

Zig 0.17.1, run from Windows. Linux used WSL X11/XWayland. Distinguish compilation, synthetic input and physical keyboards.

| Check | Result and scope |
|---|---|
| `zig build install test --prefix .work/997-review/windows-final --summary all` | 27/27 steps passed. Core 1071 passed, 8 skipped. Host 106 passed, 11 skipped. Runtime reused existing cache |
| `python tests/scripts/verify-physical-keys.py --sigma .work/997-review/windows-final/bin/sigma.exe` | Real Windows window, 7 stages passed. Injected A and similar keys with SendMessage, Shift with SendInput |
| `zig build install core-check host-check runtime-check -Dtarget=x86_64-linux-musl -Doptimize=ReleaseFast --prefix .work/997-review/linux-final --summary all` | 21/21 steps passed. Ran resulting binaries under WSL. Core 1071 passed, 8 skipped. Host 119 passed, 5 skipped. Runtime 15 passed |
| Same `verify-physical-keys.py --sigma .../linux-final/bin/sigma` on WSL | Queried actual keycodes via XKB GetNames and used SendEvent on X11 window with owned PID. 7 stages passed |
| `zig build core-check host-check runtime-check -Dtarget=aarch64-macos` | Full Mac target configuration, 14/14 steps passed. Compile only |
| Same command plus `-Dgraphics=false -Daudio=false -Dfloat=false` | Reduced Mac target configuration, 14/14 steps passed. Compile only |
| `python tests/scripts/verify-extension-matrix.py` | All 12 configurations passed tests/builds, including 8 audio/graphics/extension combinations and exclusions such as files/debug. Reduced builds also passed atomic rejection of extension images |
| GRAPHICS image round trip and rejection when excluded | Saved/restored dictionary containing physical words under graphics-only 010. Confirmed SC-A=4, SCAN-INPUT?=false and resync request immediately after restore. 000 rejected load, preserving existing words and dictionary |
| `verify-event-queue-windows.py` and Linux `verify-event-queue.py` | Passed existing 638 tests, 5 Windows and 15 Linux PTY/pipe cases |
| `word-reference.py --check --sigma .../windows-final/bin/sigma.exe` | No missing entries against actual dictionaries for all 8 vocabularies. Matched 35 EKEYS values. Passed 28 documentation examples and 377 individual examples. Updated 1563 HELP and 1777 full word entries in English and Japanese |
| `python scripts/check-docs.py` and `git diff --check` | 0 findings and no diff errors |
| Manual checker definitions | Compiled on final Windows executable. Interactive physical keyboard steps excluded |

Final product source SHA-256 for configuration tests was `83aede903ea916ecda7996933c83f82c7849c581878cb39381a3db6297de80a2` (build.zig and all src files). Verified matching hashes in final code and matrix.json. Logs and JSON in `.work/997-review/` and `.work/extension-matrix/`. No distribution packages created.

### Seven stages of automated native acceptance

1. Short press, suppression of duplicate presses (repeat), independent left/right Shift, supported/held/available.
2. Reading stdin EKEY and window INKEY first preserves 4 physical edges in order.
3. Releasing left Shift alone while holding both yields left false, right true.
4. Losing focus releases the remaining right Shift.
5. Windows SYSKEYDOWN/UP (Linux RightCtrl) produces press/release for 228.
6. Beyond 256 entries, the initial 256 precede sticky resync. Held state continues updating. Queue empties after taking a 32-byte snapshot.
7. Release edges remain readable after window closure. Available/held are false.

This tests real OS window paths. It excludes physical JIS/US layouts, IME and hardware-specific omissions. SendInput also cannot establish reproduction of the Windows-specific missing Shift keyup.

### Internal test coverage

9 pure Tracker tests, 4 IPC Sender/Receiver tests, 1 mapping test and 7 public word tests. Covered short presses, all 252 nonreserved usages, left/right modifiers, exact capacity, ring wrap, overflow during focus, generation boundaries, acknowledgment while stale, periodic flush recovery of the last release, post-close lines, sequence wrap, malformed payloads, uniqueness of all SC constants and host table coverage, no acknowledgment on invalid addresses, unaligned copying, written marking relocation records damaged, preserving events on insufficient stack and unchanged state on restore preflight failure.

No dedicated runtime tests covered overflow during wrap, missing device-dependent masks on special Mac keyboards or asynchronous errors from other requests while awaiting X11 GetNames. Disconnect if another X11 request error prevents continuing the reply stream. Avoid assuming support for unknown keys.

## Claude Code reviews

Saved [design and Tracker decisions](../reviews/997-review-response.md), [original 1084 host integration review](../reviews/1084-native-claude-review.md), [original 1085 public word review](../reviews/1085-public-claude-review.md), [fix decisions](../reviews/1084-1085-review-response.md) and [original 1086 final integration review](../reviews/1086-integration-claude-review.md).

Resolved initial findings. Final review found no defects blocking integration. Independent review excluded execution and is separate from measured results above. No worker execution guard exists yet. Recorded optional Writer ops and handoff to prohibited-word checks in future 1049–1053.

## Remaining work and next steps

- 1082. Physical Mac. Run sendEvent/super, both modifier sides, Command combinations, Fn/power/volume exclusions, final release recovery after congestion and full/reduced configurations against the same code.
- 1087. Physical Windows US (complete). 1088. Physical Linux US (completed 2027-01-01, tque 4682). 1089. Additional Windows JIS (complete, 53/136 outside scope). 1090. Physical Linux JIS (pending then, later complete). Track results independently for each OS.
- Hand off actual task-control worker execution checks to 1049–1053. Workers must avoid borrowing input resources and use null physical_key_ops in Writer.
- Next development remains 639 and 1078 (nonblocking I/O/file input waits). Independent work may proceed while hardware checks remain open.

## Starting 1087 physical keyboard checks on Windows

At 2026-11-19T14:39:36.883729+09:00 ran `zig build --prefix .work/1087/windows --summary all` from a clean working tree at commit `ca82413`. All 10/10 steps passed (compilation reused cache). Launched the manual checker with that executable, confirmed the owned native window appeared and checked initial CapsLock/Pause/PrintScreen support values 1/0/0.

Executable `.work/1087/windows/bin/sigma.exe`. Record executable/checker SHA-256, OS, initial Git state and PID in `.work/1087/windows-session.json` and output in `windows-keyboard.log` and `windows-keyboard-error.log`. Windows API returned layout handle `0x4110411` for the target window. This alone cannot establish physical keyboard model or JIS layout.

The user briefly pressed A, held it for about 1 second, held both Shift keys, released only left, then released right and reported completing the actions. Checked 8 recorded events. No synthetic input was sent during this session.

| Windows physical keys, stage 1 | Observation |
|---|---|
| Short and long A presses | 1 usage 4 press/release pair each, 4 events total. Long press produced no extra press edges. Log did not measure duration |
| Both Shift keys held | Received 229 press then 225 press, held L/R=1/1 |
| Only left released | 225 release, held L/R=0/1 |
| Right also released | 229 release, held L/R=0/0 |
| Errors | Empty stderr |

Structured observations in `.work/1087/windows-observations-01.json`. Log does not distinguish Windows keyup from timer supplementation. Verified external state and edges from actual key actions.

The user identified the physical layout as US. Record Windows API input layout handle separately from actual physical layout. Saved response in `.work/1087/windows-user-report.json`.

After the stage 2 report, verified press/release for both Ctrl keys (224/228), left Alt (226), all 4 arrows (82/81/80/79), main Enter (40) and keypad Enter (88). Press/release counts matched for each key and stderr was empty. Right arrow appeared multiple times. No record establishes whether additional actions occurred, so exact agreement with requested order cannot be claimed.

Right Alt (230) is absent from this log. Key presence, OS/menu delivery and input handling remained possible causes without a diagnosis. First ask for right Alt alone. Record in `.work/1087/windows-observations-02.json`. End-of-line modifier values reflect latest read-time state rather than event-time snapshots. A 0 on the press line of a short keypress alone does not signify failure.

Retesting right Alt alone produced 230 press (Alt L/R=0/1) then 230 release (0/0). Stderr was empty. The cause of omission in stage 2 remains unknown but isolated right Alt was captured. Record in `.work/1087/windows-observations-03.json`.

Stage 4 confirmed US symbol keys `[ ] \ ; ' /` as 47/48/49/51/52/56 respectively. Also received press/release for left Windows 227, menu 101 and left Shift 225. The user moved outside the window holding Shift then released it. Verified held L/R=1/0→0/0. Right Windows 231 was absent from the log. The user reported no right Windows key, so record it as absent hardware rather than capture failure. Record in `.work/1087/windows-observations-04.json`. Stderr was empty.

Added `tests/scripts/check-physical-ime.fs` for IME checks, using GUI-FIELD/UTF-8 commit logs from `check-ime.fs` and adding independent reads of up to 32 physical events per frame. Verified definitions compiled, checked the owned PID, closed the old checker normally via WM_CLOSE (exit 0) and opened the new GUI input field. No automatic key injection. Record log in `.work/1087/windows-ime.log`, stderr in `windows-ime-error.log` and executable/script hashes and PID in `windows-ime-session.json`.

Verified IME logs after user actions. GUI-FIELD reported 2 lines, committed `a` (1 byte, 61) with IME off and `あ` (3 bytes, E3 81 82) with IME on. Physical A appeared as 3 usage 4 press/release pairs including editing and switching. All events including Alt, Backspace, Ctrl+Space and Enter had matched presses/releases. No held keys remained, stderr was empty and Quit gave exit 0. Record in `.work/1087/windows-observations-05.json`.

On the available Windows US keyboard verified short/long presses, both modifier sides, arrows, main/keypad Enter, US symbols, left Windows/menu, focus loss, IME commits and independent physical notifications. Recorded right Windows as absent and model as unknown. After splitting, 1087 completed within this physical US scope. Track JIS under 1089 and Linux US under 1088.

## Starting 1088 physical keyboard checks on Linux (formerly 1087)

`zig build -Dtarget=x86_64-linux-musl -Doptimize=ReleaseFast --prefix .work/1087/linux --summary all` passed 12/12 steps (cached compilation). Executable hash matched the Linux executable used for final automated acceptance. Launched manual checker on WSL X11/XWayland. Initial CapsLock/Pause/PrintScreen support values were 1/0/1. User input uses the same US keyboard as Windows. No synthetic input was sent.

OS `Linux-6.18.33.2-microsoft-standard-WSL2-x86_64-with-glibc2.43`, DISPLAY `:0`. Record session, executable/checker hashes and PID in `.work/1087/linux-session.json` and output in `linux-keyboard.log` and `linux-keyboard-error.log`.

This X11 session had no `_XIM_SERVERS` registration. Native Linux XIM integration still requires an XIM-capable environment. With IME off, physical checks confirmed short/long A presses (1 pair each), both Shift/Ctrl/Alt sides, 4 arrow directions, main/keypad Enter, 6 US symbols, menu and Shift release on moving outside the window. Each key had matching press/release counts (Q exits on press, so its release is outside logging). Empty stderr, Q exit 0. Record in `.work/1087/linux-observations-01.json`.

Both Shift keys initially showed held 1/1, but the left release line already showed 0/0. Read timing missed the intermediate right-only state. Since latest state is separate from edge-time snapshots, this alone cannot establish a defect. Retest by waiting 1 second after releasing only left. Left Windows 227 was also absent. Separately confirmed LWIN 133/RWIN 134/COMP 135 via XKB GetNames but the point of notification loss remains unknown. Retest left Windows alone.

The user reported the retest window “isn't open.” Linux process continued and Windows WSLg RAIL window `[WARN:COPY MODE] FORTH/Sigma graphics (Ubuntu)` existed, was visible and unminimized but located at (11,46)-(567,303) on another monitor. Moved to the user's foreground monitor work area (-1920,55)-(0,1135) and confirmed via API it became foreground at (-1238,466)-(-682,723). Record in `.work/1087/linux-recheck-window-visibility.json`. No key injection.

At the user's request to reopen, confirmed previous retest process had exited with 0, then launched a new process. Logs in `.work/1087/linux-reopen.log` etc. Brought Windows WSLg RAIL window to foreground on the current monitor. User reported the application was not in a normal state. Left keyboard testing on hold without marking the reopened display healthy.

Computer Use denied direct screen capture with `Computer Use was not approved to use msrdc`. The assistant could not visually inspect the screen. Initial logs or visible/foreground flags alone cannot establish correct rendering or responsiveness. With cause unknown, confirm the user's display before proceeding. Record in `.work/1087/linux-reopen-display-issue.json`. Keep earlier physical key results separate from pending post-restart checks.

The user's image showed only a gray placeholder in the taskbar preview without the yellow border. Read the owned PID's X11 drawable using GetGeometry/GetImage. It was 480×160, depth 24, with 75524 black pixels and 1276 yellow pixels (matching border perimeter). Image in `.work/1087/linux-owned-x11-drawable.png` and counts in matching JSON. This captures Linux rendering separately from the denied Windows msrdc screen capture.

`wsl --version` reported WSL 2.7.11.0, WSLg 1.0.73.2 and MSRDC 1.2.7214. Microsoft's [openvmm#4274](https://github.com/microsoft/openvmm/issues/4274) reports WARN:COPY MODE, taskbar-only display and blank windows on the same WSL/WSLg versions. Weston's rdprail.c also sets the warning title when use_gfxredir for shared-memory rendering is false. Whether shared memory returned EIO here cannot be established because the earlier environment state cannot be reproduced. A display-path problem is suspected without establishing WSLg as the cause.

External files such as `/mnt/wslg/weston.log` had not been read. The user's AGENTS.md requires permission before reading files outside the repository, so continue after confirming log access. No WSL shutdown, update or mount changes. Diagnostic record in `.work/1087/wslg-display-diagnosis.json`.

After receiving the user's permission for external reads, checked WSLg logs and shared memory state. Weston's startup log at 15:21:13 contains `rdp_allocate_shared_memory: Failed to open ... with error: Input/output error`, `use_gfxredir = 0` and `enable_copy_warning_title = 1`. This confirms shared-memory rendering initialization failure in this session. The trigger for the underlying virtiofs failure remains unknown.

The system distro mounted `/mnt/shared_memory` as virtiofs sourced from wslg. Root stat succeeded, which does not rule out shared-memory allocation failure during startup. Log copy in `.work/1087/weston-readonly.log` and excerpts in `weston-display-failure-extract.txt`. Compared installed WSL 2.7.11.0 with upstream latest stable [3.0.5](https://github.com/microsoft/WSL/releases/tag/3.0.5) at investigation time, without updating.

Restarting the entire WSL VM was a recovery option. Ubuntu was active with multiple zsh processes besides test Sigma, so stopping them awaited user approval. No `wsl --shutdown` or settings/mount changes at this stage.

Explained that a WSL restart would terminate all processes including Ubuntu zsh. The user granted permission and `wsl --shutdown` ran. The running distro list became empty. Next startup logs showed `use_gfxredir = 1`. New Sigma Windows title became `FORTH/Sigma graphics (Ubuntu)` without the COPY MODE warning. The user reported “it's visible,” confirming the yellow frame on black in Windows. Retest intermediate Shift state and left Windows on the recovered display.

New checker record in `.work/1087/linux-recovery-session.json` and output in `linux-recovery.log` etc. Previous PIDs became invalid after restart and were not reused. Also started an owned time-limited session (maximum 1800 seconds) to prevent WSL suspension during acceptance. Recorded PID and purpose in `linux-acceptance-lease.json`. End only this session at test completion. No WSL upgrade or persistent changes.

## Common physical keyboard procedure (1082, 1087–1090)

1. Record OS, Zig version, Git HEAD and uncommitted changes, keyboard model, connection and layout. With uncommitted changes, HEAD alone cannot establish identical code.
2. On the target OS run `zig build test --summary all` and `zig build test -Dgraphics=false -Daudio=false -Dfloat=false --summary all`. Then use `zig build` to create a full executable.
3. Run `zig-out/bin/sigma tests/scripts/check-physical-keys.fs` (sigma.exe on Windows). Click the native window with the yellow frame and press keys. Terminal output shows usage, kind and left/right modifier states. Exit with Q or close the window.
4. Test short/long A presses, both Shift keys with one released, individual left/right Ctrl/Alt/GUI, arrows, main/keypad Enter and JIS international keys. Verify stable physical numbers with IME on/off and independent text commits. Ctrl+C remains the existing interrupt.
5. Check all held values become false on focus loss via Alt+Tab/Command+Tab, closing releases all keys and exits, and unsupported queries return false.
6. On Mac check keyUp with Command and side distinction in FlagsChanged. If using keyboards without device-dependent masks, also check simultaneous left/right presses and revise support and recovery if needed.
7. To test Mac pipe congestion temporarily pause only the checker parent Sigma. Identify parent PID via `ps -ax -o pid,ppid,command` then issue `kill -STOP parentPID` from another terminal. Leave the `--sigma-internal-window-child-v1` child running. Press and release enough keys in the window, release all and always resume via `kill -CONT parentPID`. Record continued responsiveness and return of held to 0 after resync request/snapshot on recovery. This step was pending then (later performed in 1082, “1082 Mac hardware acceptance” below).
8. Append logs and pending checks here. Close only the matching OS/layout task. Cross-compilation or synthetic input alone is insufficient.

### Physical key retest after recovery

After user actions the checker exited via Q with 0. Each Shift produced 1 press/release pair but both held values were 0 at left release. Independent X11 QueryKeymap sampling at 20 ms recorded right then both pressed at 15:47:39 and both released by 15:47:42.995, without an intermediate right-only hold. Check the actual release interval before attributing this to Sigma.

Neither Sigma nor X11 QueryKeymap recorded left Windows down. Focus left and returned in the same interval. Cause of missing delivery remains unknown. Right Windows is absent and excluded. Records in `linux-recovery.log`, `linux-recovery-session.json` and `linux-modifier-server-observations-recovery.json` (all under `.work/1087/`). Linux US task 1088 remained open after the split.

Asked the user whether right Shift alone remained held for at least 1 second after releasing left Shift. The user replied “ok.” The discrepancy with 20 ms QueryKeymap observations remains unresolved. Source inspection showed the Linux host updates state from key notifications and releases all held keys on FocusOut. Shift releases occurred while focused according to observations. Further independent diagnostics must collect actual event times and keycodes. Leave product code unchanged.

Claude Code's read-only review identified no errors in QueryKeymap, GetInputFocus or XKB key name analysis. However, earlier observations stored only state changes and omitted maximum sampling intervals, so the log alone cannot establish continuous 20 ms sampling. Avoid concluding right Shift was absent from X11. Prepared and launched an additional diagnostic subscribing to KeyPress/KeyRelease/Focus on the same window through a separate X11 connection. Applied event selection only to the observer connection without injecting input or modifying product code. Restrict monitored keys to left/right Shift and Windows and record server and receipt times. New records in `.work/1087/linux-events-session.json`, `linux-events.log` and `linux-modifier-events.json`.

### Additional event observations

After the user released left Shift and held right Shift for 2 seconds, the independent X11 connection received KeyRelease for keycodes 50 (left Shift) and 62 (right Shift). Both server times were 536531 ms, received at 15:51:19.182853 and 19.182909. Focus remained inside the target until FocusOut at 15:51:25.452915. The missing interval therefore appeared in actual X11 events on an independent connection as well as Sigma logs. The responsible stage among Windows host, RDP, Weston and XWayland remains unknown. Avoid compensating in product code.

Left Windows keycode 133 appeared in neither events nor QueryKeymap. Focus left and returned but the cause of missing delivery remains uncertain. Right Windows was absent. Checker exited via Q with 0 and empty stderr. End repeated trials of the same actions here. Linux US 1088 retains WSLg limitations on separate Shift releases/left Windows and the Linux XIM check. Separate JIS hardware into Windows 1089 and Linux 1090. Distinguish native Linux checks from these WSLg results. Evidence in `.work/1087/linux-modifier-events.json`, `linux-events.log` and `linux-events-session.json`.

## Task split by OS and layout

On 2026-11-19 separated Windows and Linux at user request. Track each independently under 997 depending on 1081. Leave existing evidence in `.work/1087/` for traceability.

| Task | Target | Status and remaining items |
| --- | --- | --- |
| 1087 | Physical Windows US | Completed. Verified above actions and IME commits. Recorded absent right Windows and unknown model |
| 1088 | Physical Linux US | Completed (2027-01-01, user actions, tque 4682). Physical Ubuntu 26.04.1, ARCHISS M04US, XKB us/pc105, fcitx5. With Japanese input both off and on, separate Shift releases arrived individually about 2 seconds apart. With input on, `あ` committed. No simultaneous release as on WSLg. Left Windows outside scope |
| 1089 | Additional Windows JIS checks | Completed. Excluding 53/136 eliminated stuck held state. Verified 4 other key presses/releases and IME commits on hardware after correction |
| 1090 | Physical Linux JIS | Pending then (later complete). Check international keys, left/right modifiers, one-sided releases and XIM |

Mac hardware 1082 remained open (later complete). Only verified Windows US closed, leaving the original combined Windows/Linux scope of 1087 separate.

### 1089 Physical Windows JIS-specific keys

The user operated keys in requested order. Received 1 press/release pair each for Ro 135, Yen 137, Muhenkan 139 and Henkan 138. Katakana/Hiragana 136 gave only press. Hankaku/Zenkaku 53 gave 10 presses and 9 releases without final release. Q exit 0, empty stderr. With missing releases unexplained, 1089 remained open (later closed, excluding 53 and 136 on Windows). Windows API keyboard type/subtype 7/2 (previous US 4/0). Model cannot be established because no record remains. Executable hash matched earlier Windows US. Records in `.work/1089/windows-session.json`, `windows-keyboard.log` and `windows-jis-observations-01.json`.

### 1089 JIS release retest

Asked the user to press and release Katakana/Hiragana and Hankaku/Zenkaku once each and wait 2 seconds. Logs showed press only for 136, multiple press/release events and a final press for 53, with SCAN-HELD? true for both 136/53 at Q press. Held state persisted after actions, ruling out simple read-time state advancement as the only explanation. Q exit 0, empty stderr. Causes of multiple events and missing releases remained unknown. Diagnose the boundary between Windows key notifications and IME processing.

Records in `.work/1089/windows-jis-release.log`, `windows-jis-release-session.json` and `windows-jis-observations-02.json`. Preserve Windows US 1087 evidence and keep Windows JIS 1089 open. Focus on stuck JIS-specific key releases without repeating all common tests.

### 1089 Preparing Windows message diagnostics

Left product source unchanged. Copied source into `.work/1089/diagnostic-source/` and added only diagnostics logging WM_KEY/WM_SYSKEY, WM_IME and FocusOut message, wParam, lParam, scan, extended and transition to stderr at windowProc entry. Preserved normal handling order and forwarding to DefWindowProc. Build passed 10/10 steps. Diagnostic executable `.work/1089/diagnostic-bin/bin/sigma.exe`, session `windows-jis-messages-session.json`, incoming messages `windows-jis-messages-error.log`. Record executable hash separately from earlier product binary.

Microsoft's WM_IME_KEYUP specification says DefWindowProc generates corresponding WM_KEYUP. Existing WM_IME_KEYUP goes to DefWindowProc via default branch, so code inspection alone cannot establish lost IME releases. Compare actual wParam, scan and transition for presses/releases. Reference https://learn.microsoft.com/en-us/windows/win32/intl/wm-ime-keyup . A read-only Claude Code review was also requested.

### 1089 Findings from notification sequence comparison

Diagnostic windowProc entry logs confirmed release notifications exist. Kana received WM_KEYUP (VK 0xF0) at scan 0x70 first, followed by WM_KEYDOWN (VK_PROCESSKEY=0xE5, scan 0x70) and repeats. Hankaku/Zenkaku likewise received WM_KEYUP (VK 0xF3/0xF4) at scan 0x29 followed by VK_PROCESSKEY WM_KEYDOWN, ending down just before Q. Both had extended bit false and identical scan for down/up. Changed scans or complete absence of release notifications cannot directly explain this record.

Current implementation maps WM_KEYDOWN/UP and WM_SYSKEYDOWN/UP to scans and applies them directly to physical state. Replaying the captured sequence under those rules leaves both usage 136 and 53 true at Q. Analysis in `.work/1089/windows-jis-message-analysis.json`. The immediate cause of stuck state is interpreting ordinary notifications after IME processing as physical presses/releases. Entry logs alone cannot establish why this ordering occurred (IME internals, reentry during TranslateMessage etc.). Avoid concluding actual physical action times were reversed.

Microsoft's [ImmGetVirtualKey specification](https://learn.microsoft.com/en-us/windows/win32/api/imm/nf-imm-immgetvirtualkey) explains the change to VK_PROCESSKEY after IME processing and the need to obtain the original VK before TranslateMessage. Identical scans give no evidence restoring original VK alone would resolve ordering. Consider separating low-level [Raw Input](https://learn.microsoft.com/en-us/windows/win32/inputdev/about-raw-input) keyboard notifications from existing text input. Raw Input make/break had not been captured on this hardware, so no resolution was established. Product changes were pending then (later excluded 53 and 136 without migrating to Raw Input).

Claude Code's earlier log review suggested receipt, mapping and synthetic IME notifications as possibilities and recommended recording scan/ext/transition before filtering. The new logs confirmed same-scan up→VK_PROCESSKEY down. Task 1089 remained open.

### 1089 Scope decision and correction

At user instruction, excluded Windows usages 53 and 136 from physical input without migrating to Raw Input. Usage 53 also maps to US grave/tilde, so US excludes it too. Removed from supported bitmap registration, allowing existing Host has checks to keep them out of held, edge and snapshot. Normal text/IME handling and Linux/Mac mappings remain unchanged. Documented limitations in design and English/Japanese graphics guides.

Windows `zig build test --summary all` passed 23/23 steps (executed 106 passed/11 skipped, others cached). Corrected executable build passed 10/10. Existing 7-stage native synthetic notification acceptance passed. Added up→VK_PROCESSKEY down reproduction verified all supported/held values for 53/136 were 0 and subsequent physical events remained uncontaminated. This automated test precedes separate physical JIS verification. Record in `.work/1089/windows-exclusion-acceptance.json`.

Claude Code fix review had no blockers. Confirmed Host.has exclusion, absence from held/edge/snapshot and preservation of text/IME and Linux/Mac paths. Automated tests bypass real IME and added assertions do not directly check snapshot absence. Refer to earlier successful physical Ro/Yen/Henkan/Muhenkan records pending post-fix checks.

### 1089 Post-fix physical JIS checks

With corrected executable hash `3908bda2bc60b1b9974f76911f6a179f69b2e9f9f20b9b3deb1e0e82f1b0104d` the user operated Kana, Hankaku/Zenkaku, Ro, Yen, Muhenkan and Henkan. Supported for 53/136 was 0/0, held was 0/0 on every event line and at Q exit. No 53/136 edges. Received 1 press/release pair each for 135/137/139/138. Q exit 0, empty stderr. Record in `.work/1089/windows-jis-excluded.log` and corresponding session JSON. Verify IME committed text separately in the next GUI-FIELD check.

### 1089 Final physical IME check and completion

The same corrected executable confirmed 2 committed lines, `a` (UTF-8:61) with IME off and `あ` (E3 81 82) with IME on. Physical A produced usage 4 press/release for each input, 2 pairs total. Muhenkan 139, Henkan 138 and Enter 40 all had matching presses/releases. No physical events for excluded 53/136. Quit exit 0, empty stderr. Records in `.work/1089/windows-jis-ime.log`, `windows-jis-ime-session.json` and `windows-jis-final-acceptance.json`.

Completed 1089 for Windows JIS-specific keys and additional IME checks. See Windows US 1087 evidence for common simultaneous holds, modifiers, focus etc. Local model unknown. Retain Windows physical input exclusions for 53 (US grave/JIS Hankaku-Zenkaku) and 136 (Kana). Linux 1088/1090 and Mac 1082 remained open (1090 and 1082 later completed). Commit and push were pending then (later performed).

## Hardware records imported from remote (81294af)

The following Mac and Linux JIS checks ran in separate environments. Distinguish their environments and executables from earlier WSLg checks. Keep earlier pending and open statuses as historical records for each test.

### 1082 Mac hardware acceptance (2026-11-19)

Target `ca82413b26d8616df2092340d04c605813514b0d`, initially clean working tree. macOS 27.2.1 Build 26B131 (Darwin 27.2.0, arm64), Mac model identifier `Mac17,3`, Zig 0.17.1, Python 3.15.2. Used built-in keyboard. User reported no left Control or numeric keypad. Layout name was not collected.

| Check | Result |
|---|---|
| `zig build test --summary all` | 23/23 steps passed, 1178 passed, 14 skipped. Core 1071 passed, 8 skipped. Host 107 passed, 6 skipped. |
| `zig build test -Dgraphics=false -Daudio=false -Dfloat=false --summary all` | 22/22 steps passed, 958 passed, 205 skipped. |
| `zig build --summary all` | Standard configuration 10/10 steps passed. |
| `verify-extension-matrix.py` | 12 configurations passed, image rejection passed with extension excluded. |
| HELP, word reference and documentation | Word reference check passed. HELP 1563, all vocabularies 1777. check-docs findings=0. |
| Physical keyboard | Ran `zig-out/bin/sigma tests/scripts/check-physical-keys.fs`, exited normally with Q. Received presses/releases for A (usage 4), both Shift (225/229), left Option (226), both Command (227/231), arrows (79–82) and Enter (40). No duplicate presses during long hold. Releasing one Shift left the other held. Left Control and keypad absent. |
| Independent input paths | Received physical A press/release (usage 4) separately from GRAPHICS `INKEY` returning `a` (97). |
| Command combinations and focus | Received key presses/releases while holding Command. Switched applications holding Shift and Command and received both release edges on focus return. All modifiers were 0 on subsequent A event. OS handles Command+Tab, so no Tab edge reaches the application. |
| Fn, power and volume | With native window open, `SCAN-SUPPORTED?` was false for HID usage 0, POWER, MUTE, VOLUMEUP and VOLUMEDOWN. Startup CapsLock/Pause/PrintScreen values were 0/1/1. |
| Overflow and communication recovery | Sent SIGSTOP to parent Sigma PID 67494 for 1 minute 26 seconds, confirming AppKit child PID 67500 continued. After resume confirmed physical input overflow `KEY-RESYNC` and snapshot read. |

Compared 997 design, native integration and public word review responses with code. Prior corrections were present and no new integration blockers were found. Verified Mac hardware notifications, left/right modifiers, Command combinations, focus release and snapshot recovery after overflow.

## 1090 Physical Linux JIS keyboard checks (2026-11-19)

Environment was Ubuntu 26.04.1, kernel 7.0.0-43, GNOME Wayland session (Sigma window via XWayland), fcitx5 XIM, Zig 0.17.1. HEAD `ca82413`. Wireless JIS keyboard via Compx 2.4G Receiver (USB 25a7:fa61), model unknown, no keypad. XKB evdev/pc105, jp,us. ARCHISS M04US (US) also connected but only JIS used for tests. Stopped the resident alt-henkan virtual keyboard tool (single left/right Alt toggles IME) during testing and restarted afterward.

Ran `zig build` then `tests/scripts/check-physical-keys-ime.fs` (new checker recording physical edges while running an IME GUI-FIELD). Log in `.work/1090/session1.log` and xev diagnostics in `.work/1090/xev-super.log`.

| Check | Result |
|---|---|
| International keys | Ro 135, ¥ 137, Muhenkan 139, Henkan 138, Katakana/Hiragana 136, Hankaku/Zenkaku 53. Each delivered 1 press/release pair with supported 1. Windows excludes 53/136 under decision 1089 |
| Short/long A press | Both gave only 1 edge pair. Long press entered 19 `a` characters without physical repeat edges |
| Both Shift keys and one release | Left released first gave `shift=01`, right first gave `shift=10` |
| Both Ctrl, both Alt, menu (101), arrows, Enter | Normal |
| IME integration | Enabled via Hankaku/Zenkaku. `a`→Enter committed `あ` (E3 81 82). Physical numbers stayed unchanged across IME states |
| Focus loss | Alt+Tab released all held keys together |
| Left/right Windows keys (227/231) | Press arrived without release. xev also showed only KeyPress and 0 KeyRelease events. GNOME (overlay-key=Super) intercepted release before X. **The user decided to exclude Windows keys.** Changed XKB LWIN/RWIN to unsupported (supported=false, no edges). On the same hardware after correction confirmed LGUI/RGUI=false, left Alt and Ro=true. Windows build and Mac Command unchanged |
| CapsLock/Pause/PrintScreen | X11 values 1/0/1. Physical PrintScreen (potentially intercepted by GNOME screenshots) omitted by user decision (2026-12-08) |

This machine lacks keypad Enter (verified on Windows hardware, stage 2 above). No explicit IME state transition observation on the off path (`a` in commit 3). Check omitted by user decision (2026-12-08).

Native glibc `zig build test` fails 1 unrelated `host_resize` SIGWINCH test because comparing all 128 sigaction mask bytes encounters differences in trailing bytes unwritten by glibc. All steps pass under `-Dtarget=x86_64-linux-musl`. Address separately from 997.

## 997 Claude Code review (at 1090)

- The 1082 record (`18800bf`) aligned remaining work with tque 1088/1090. The initial status and [detailed design](../design/PHYSICAL_KEY_DESIGN.md) still identified 1087 as Windows/Linux physical keyboards. This repository also lacked Windows US 1087 and Windows JIS 1089 hardware results and code for the “Ro/Yen/Muhenkan/Henkan and IME a/あ fix” in 1089's title. Test 1090 used `ca82413` without that correction.
- Linux code records presses before forwarding to XIM, commits pending releases every cycle and prevents keys returning from IME from changing physical state. No blockers.

### Integration status after import

Fast-forwarded to remote 81294af and restored local Windows fixes and records. English/Japanese descriptions retain both Linux left/right GUI exclusions and Windows 53/136 exclusions. The missing Windows fixes and records mentioned in the 1090 review reflect the review date. They are integrated in this working tree. Current tque marks Mac 1082 and Linux JIS 1090 complete. No commit or push at this stage.

At import ` tque ls --root 1088 --all --json ` returned NotFound. This operation cannot establish deletion or move history, so avoid inferring the completion status of 1088. Preserve earlier WSLg results as history. Retained the backup stash for safety.
