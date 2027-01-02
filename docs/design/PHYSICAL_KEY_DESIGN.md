# Detailed design for physical keys (997)

English · [日本語](PHYSICAL_KEY_DESIGN.ja.md) · [Index](README.md)

2026-11-19. Task 997 covers 1079 (design), 1080 (implementation), and 1081 (automated Windows/Linux acceptance), in that order. **The design, implementation, integration review, automated acceptance, 1087 (Windows US), and 1089 (additional Windows JIS checks) are complete. The hardware test records for Mac (1082) and Linux JIS (1090) from remote commit 81294af have also been integrated. Both tasks are complete in tque. The earlier Linux US task 1088 could not be found in tque at integration time. The implementation record retains the earlier WSLg results.**

The [original design review](../reviews/997-design-claude-review.md), [decisions and responses](../reviews/997-review-response.md), and [implementation and test record](../development/PHYSICAL_KEY_IMPLEMENTATION.md) serve distinct purposes.

## Purpose and placement

The user chose to read physical keys through separate GRAPHICS words and keep them out of EKEY. Never infer key positions from strings, committed IME text, or terminal escape sequences. Use 8-bit IDs from USB HID Keyboard/Keypad usage page 0x07. Never generate 0–3 as ordinary keys. Volume and media keys on other pages and the Fn key are outside the scope.

Retain the `KEY-HELD?` contract for characters and special keys, with up to 16 simultaneous keys. The new state uses 256 bits, with a queue of 256 press and release events. Physical key input is independent of INKEY, EKEY, KEY, and KEY?. Reading physical keys consumes no text input. Support covers native window input. Terminals, SIXEL, and Tk must not claim support.

| Component | Responsibility |
|---|---|
| Internal core components | Host-independent IDs, Event, Tracker, range and logical memory checks, and an optional Writer interface. Keep physical keys out of the general InputEvent. |
| GRAPHICS dispatch | Public words, constants, and host calls. Omit the public interface when graphics=false. Keep these words separate from EKEY in EXTENSION. |
| Native host | Feed Windows messages, AppKit child process input, and X11/XKB input to a host-owned Tracker. The UI thread never accesses Forth State. |
| AUDIO | No additions. |

Follow the ownership and image boundaries in 900/1064. Share only pure internal types. Workers have no access to the main input resources.

## Public words

| GRAPHICS word | Stack effect | Contract |
|---|---|---|
| SCAN-INPUT? | `( -- flag )` | True when a native window is open and a mapping is available. Never open a window automatically. |
| SCAN-SUPPORTED? | `( scan -- flag )` | True when the current source can report both an actual press and an actual release for this key. Out-of-range input gives -24. Unsupported keys and reserved IDs 0–3 give false. |
| SCAN-HELD? | `( scan -- flag )` | Last state received. Accept 0–255 and report -24 outside that range. Return false if unsupported. |
| KEY-EVENT | `( -- scan kind true \| false )` | Kind 1 means press, 2 release, and 3 resync required. Return history, then a resync request, then false when neither remains. Even when available=false, return pre-close history and resync requests. Kind 3 has scan=0. |
| KEY-RESYNC | `( addr -- )` | Copy the state to 32 bytes in logical memory. Key n occupies bit (n%8) at `addr+n/8`. Clear history. Normally clear the resync request as well, but leave it pending if waiting for a snapshot over the transport. |
| SC-A…SC-Z, SC-0…SC-9 | `( -- scan )` | Physical key positions independent of printed characters. Match the mapping tables for each OS. |
| SC-LSHIFT/SC-RSHIFT and related words | `( -- scan )` | Left and right CTRL/SHIFT/ALT/GUI (224–231). Also define constants for mapped arrows, editing keys, F1–F24, keypad keys, and international keys. |

Expose the event kinds as SC-PRESS=1, SC-RELEASE=2, and SC-RESYNC=3. The five underlying built-ins are GFX-SCAN-INPUT?, GFX-SCAN-SUPPORTED?, GFX-SCAN-HELD?, GFX-KEY-EVENT, and GFX-KEY-RESYNC. Define `SC-*` with CONSTANT in graphics.fs, following the existing `K-*` convention.

Append the built-ins at the designated end of the list, preserving existing Builtin numbers and registration order. Adding built-ins changes the dictionary ABI. Existing checks reject images with different builtin_count or ABI values. The format number alone does not establish compatibility with earlier images. Update the constants list, English and Japanese references, HELP, and examples together during implementation.

Treat absent optional host operations as unsupported. SCAN-INPUT?, SCAN-SUPPORTED?, SCAN-HELD?, and KEY-EVENT return false. KEY-RESYNC checks the address and writes all zeros. The same rules apply with only terminal, SIXEL, or Tk output. KEY-EVENT can still retrieve release history from an earlier native window.

## State machine and bounded history

Tracker in `src/core/physical_keys.zig` holds `bitmap[32]`, `events[256]`, head/count, resync_required, and stale. The host holds available, the supported bitmap, and transport sequence numbers. Tracker requires no heap allocation, clock, or OS services.

Record a press only on a false-to-true transition and a release only on a true-to-false transition. Ignore duplicate state notifications, including autorepeat. If a key is pressed and released before the VM reads it, retain both events.

On overflow at event 257, retain the first 256 events and set resync_required=true. Keep updating held state. While resync is pending, stop adding transitions. KEY-EVENT returns the remaining history in order and then returns `0 SC-RESYNC true` on every call. Calling KEY-RESYNC early discards unread history too. Callers need not drain the entire history first.

KEY-RESYNC takes the bitmap and acknowledges history and the request under one lock. Ordering is guaranteed again starting with the next transition. If stale=true, the transport is fetching the latest state, so keep the request pending. When the latest snapshot arrives, clear stale, discard old history, and raise a new resync request. The consumer retrieves and acknowledges the new snapshot with KEY-RESYNC.

The tracker can signal the loss of short key presses but cannot recover their timing or count. This follows type B1 in [section 4 of the common rules](ASYNC_COMMON_RULES.md). The terminal decoder in 638 has a separate guarantee that it preserves keys and characters. SCAN-HELD? leaves history intact. While stale is set, the bitmap contains only the last available data. The state is authoritative only after the resync request clears.

### Focus, closure, and boundaries

- Loss of focus retains earlier short presses and adds release transitions for all held keys. Apply normal overflow handling if the queue fills. Always clear all held bits.
- On closure, disconnection, or child exit, release all keys. The state is now known to be zero, so clear stale and then set available=false. Retain history and resync requests. On reopening, keep old history and resume tracking from new actual notifications.
- On successful dictionary restoration or a change to the XKB physical mapping, establish a boundary with held=0, history clear, stale=false, and resync required=true. Discard Tracker history from before the restore.
- When focus returns or a restore establishes a boundary, never infer which keys are down. For a key already held, begin tracking with the next actual notification.

The boundary clears the state already received by the host Tracker. **Notifications still in the OS or the Mac pipe that arrive after the boundary count as new arrivals. There is no guarantee that an event's original OS timestamp will exclude it as an earlier event.** Apply the same boundary on all platforms without an input generation handshake. Document this scope in the manual and restoration tests as well.

## Host interface, locking, and restoration

Writer's optional PhysicalKeyOps provides available, supported, held, next, resync, and reset. The host protects Tracker with the existing owner's lock. Windows uses an SRW lock and Linux the existing guard. On the Mac parent, only the VM thread reads the state, so it needs no extra lock. The Mac child protects state, sequence number, and dirty status with a short critical section under physical_guard. Use only try-lock on stdout_lock. If the lock is unavailable, consolidate changes in a dirty snapshot. The pure Tracker has no lock of its own.

Keep OS waits and IPC outside locks. A single lock acquisition covers the resync copy into scratch space and the clearing of history. Likewise, releaseAll releases all keys under one lock. Check the existing critical sections when connecting these operations so callers never reacquire the same lock recursively.

KEY-RESYNC proceeds as follows.

1. Validate the address with `State.memoryAddress(addr, 32)`. On failure report InvalidAddress (-9) without accessing the host or memory. No alignment is required.
2. Use `ops.resync(ctx, *[32]u8)` to copy the state to a Zig scratch buffer. This host operation cannot fail.
3. Copy 32 bytes into logical memory and report the write with `address_registry.written(self, addr, 32, false)`.

A scan outside the range gives InvalidNumber (-24). Check before narrowing the value. The error numbers were checked against the error table in `src/core/defs.zig`.

Exclude held state, the queue, OS identifiers, and pointers from dictionary images. In `image_restore.apply`, call the infallible physical reset operation next to `words_graphics.clearImage(state)`. Skip it on preflight failure. Reset affects only the Tracker boundary. It performs no OS or IPC waits and sends no command to the child.

### Worker boundary

GRAPHICS input belongs exclusively to the owner. The Forth worker execution context and word guards are still planned for 1049–1053. Task 997 makes no claim that such guards or dedicated errors exist. A future worker Writer will use PhysicalKeyOps=null. Both static and dynamic word permission checks must prohibit the five words above as input/UI operations. The existing WrongOwner check in the resource registry cannot serve as a Forth word execution guard.

## Windows

At the start of WM_KEYDOWN, WM_SYSKEYDOWN, WM_KEYUP, and WM_SYSKEYUP handling, convert the Set1 make code in lParam (bits 16–23) and extended bit 24 to HID. Add handling for WM_SYSKEYUP. Avoid deriving a US character layout from VK alone.

Distinguish left and right Shift/Ctrl/Alt/GUI, regular and keypad Enter, regular slash and keypad divide, and navigation and keypad keys. Capture physical notifications before branching for host shortcuts such as Alt+Enter. Leave WM_CHAR and IME handling unchanged.

On Windows, mark usage 53 (US grave or JIS half-width/full-width position) and 136 (Katakana/Hiragana) as supported=false. Exclude them from physical state, transitions, and snapshots. On a physical JIS keyboard, ordinary notifications after IME processing showed an up followed by a down, leaving the key held. Usage 53 therefore excludes the same physical position on US layouts as well. Keep the existing text input and IME switching paths. Retain the current input API without switching to Raw Input.

Pause (non-extended 0x45) and PrintScreen have supported=false. Extended 0x45 identifies NumLock. When both Shift keys are held, a keyup can be lost. Use a 16 ms UI timer to compare against GetKeyState and supply only missing releases. If the timer cannot be created, mark both Shift keys unsupported. Windows and Mac also exclude system keys such as power and volume. Never synthesize speculative notifications for unsupported keys. Release all keys on WM_KILLFOCUS. On WM_DESTROY, release all keys and then mark input unavailable. Per-keyboard identification, Raw Input, and global hooks are outside the scope.

## macOS

Use a fixed keyCode-to-HID table. For modifier flagsChanged events, compare the left/right device-dependent masks and the aggregate mask. CapsLock is unsupported because its toggle state cannot serve as a physical held state. Fn and other keys outside the usage page are also excluded.

Adopt the approach of intercepting KeyDown, KeyUp, and FlagsChanged in `sendEvent:` of an NSApplication subclass before forwarding to the superclass. Register the class before sharedApplication. **Hypothesis:** This should also catch notifications for Command combinations that never reach the view. During implementation, check Objective-C calls and method registration against primary documentation. Test real Command combinations and key equivalents in 1082. Keep the text view's keyDown/insertText path.

### Parent-child IPC and loss recovery

The existing outputInput drops non-keep lines and also drops keep lines when its 2048-byte buffer fills. Reusing it as is would allow data loss. Physical key lines have independent loss recovery.

- `INPUT SCAN <seq> <usage> <0|1>` reports a real transition with a monotonically increasing sequence number per child.
- `INPUT SCANSNAP <seq> <64 hex digits>` reports the entire 32-byte state through that sequence number.
- `SCANSYNC` from the parent requests the latest snapshot from the child.

The child protects state, sequence number, and dirty status with physical_guard. Use try-lock on stdout_lock so physical state updates and command reads can proceed even during a blocking write on the output thread. If a nonblocking SCAN write fails, mark the state dirty, suspend transition messages, and retain the newest snapshot. Resume sending transitions only after successfully sending the latest snapshot. Send each line of at most 512 bytes atomically under the same lock as existing stdout output. Keep physical key lines out of the keep queue.

To recover even when the last release alone is lost, change readParentLoop on the command reader thread to use `poll(fd0, 16ms)` and try sending a snapshot each cycle. Do not assume a new NSTimer already exists. Keep the AppKit thread free of waits. Preserve normal FRAME/QUIT processing and EOF shutdown. Continue processing command input even when stdout is unwritable.

The parent processes physical key lines in enqueueInputLine. It reads them during polling, in readUntil/readFrameStatus during SHOW, and during close. On a sequence gap or malformed physical key line, Tracker.transportLost sets stale and requests resync. Send SCANSYNC without blocking. If the write fails, retry at the next read opportunity. Once all 9 bytes are sent, clear the retry flag to avoid duplicating the same request on every poll. Process only immediately available input without entering a GUI wait.

Until SCANSNAP arrives, KEY-RESYNC copies the latest available bitmap and clears history but leaves the request pending. Raise the request again when the snapshot arrives. The child's dirty retry sends the latest state even if the parent cannot write its request. Initialize sequence numbers for each child. Reset the parent's receiver state in startChild when opening a new pipe. Apply the arrival-order boundary defined above on restoration, without a generation handshake. A restore reset preserves the host's expected sequence and any pending SCANSYNC retry. A later snapshot raises the resync request again.

Release all keys in the child on loss of focus and before exit, and in the parent on EOF. Preserve the existing requirement that the child exit when the parent dies. Keep the number of IPC threads and buffers bounded. Increment the u64 sequence number with wrapping arithmetic. The receiver allows wraparound and rejects stale snapshots using a half-range comparison. Normal stdout retains its existing blocking output contract. Physical key processing never waits for stdout.

## Linux X11

Connect to the existing X11 input from 982/994–996. Avoid the assumption that subtracting a fixed 8 from a keycode yields an evdev number. Build an HID mapping from the 4-byte key names returned by XKB GetNames (AD01, AC01, LFSH, etc.). Reserve keysyms for text input. Set supported=true only for usages with mapped names.

Store xkb_opcode in Connection and subscribe to NamesNotify as well. Only catch GetNames Unavailable and fully consumed X11 error packets to mark physical input unsupported. Propagate deadline expiry, incomplete reads, and a full event holding buffer to the existing disconnect path because the protocol cannot safely continue. X11 PAUS is unsupported because it cannot guarantee an actual release. Also accept the official name COMP for Menu. Fetch the mapping again on NewKeyboardNotify or NamesNotify. Establish a boundary only when the mapping actually changes, or when retrieval fails. After a failure, try to recover on the next notification. A MapNotify affecting only keysyms leaves the physical table valid.

If detectable autorepeat is unavailable, apply the existing suppression of release/press pairs with the same keycode and timestamp before passing events to Tracker. Do not propagate physical_down=false immediately on receipt. Release only when the pending release is known to have no matching repeat press. Release all keys on FocusOut, disconnection, and close. Direct Wayland connections, exclusive evdev keyboard access, and global input are outside the scope.

### Checking the XKB wire format

On 2026-11-19, we checked the [XKB definition in xcb-proto](https://github.com/freedesktop-unofficial-mirror/xcb__proto/blob/master/src/xkb.xml) via the GitHub API. GetNames uses minor opcode 17, deviceSpec=UseCoreKbd 0x100, and KeyNames at bit 9 of which. The request body contains deviceSpec u16, pad2, and which u32, in addition to the common 4-byte X11 header. A KeyName occupies 4 bytes.

After the common 8 bytes, the reply contains which u32 (offset 8), min/maxKeyCode (12/13), nTypes (14), groupNames (15), virtualMods u16 (16), firstKey/nKeys (18/19), indicators u32 (20), nRadioGroups/nKeyAliases (24/25), nKTLevels u16 (26), and pad4 (28). Request only KeyNames and check that reply.which contains only that bit. The valueList starts at offset 32 and spans nKeys × 4 bytes. Compute firstKey+nKeys in a wide integer, verify that it is at most 256, and check the reply length before reading. Use the existing little-endian readers. Never cast a host structure to the wire format.

The xkbType for NamesNotify is 6. In 1084, check the SelectEvents selection bit and detail, aliases, unknown names, invalid lengths, missing names, and invalidation on map changes against the protocol definition. Implement and test these cases.

## Implementation order and completion criteria

1. 1079 covers Claude Code review of the detailed design and a record of decisions and fixes.
2. 1080 proceeds from the pure Tracker (1083) to native host and Writer Ops (1084), GRAPHICS words, constants, checks, restore reset, and word references (1085), and integration review (1086). Claude Code reviews the code at each stage.
3. 1081 exercises native input and the public words on Windows and Linux, checks Mac cross-compilation, and checks builds with features excluded. Verify short presses, full state, out-of-range input, left and right modifiers, repeat, focus, overflow, stale snapshots, independence from text input, successful and failed restoration, absent optional operations, and lost IPC messages. Pass worker execution guard tests to 1049–1053.
4. 1082 runs AppKit, Command combinations, left and right modifiers, focus, loss and recovery of the last release message, and full and feature-exclusion configurations on a Mac. Distinguish compilation and synthetic events from hardware tests.

5. Separate physical keyboard tests by OS and layout. These cover Windows US (1087, complete), Linux US (1088), extra Windows JIS checks (1089, complete, excluding 53/136), and Linux JIS (1090). On each target OS, test international keys, holding both sides and releasing one, and combinations with the IME. Synthetic notifications alone cannot complete these tests.

Record any physical JIS/US keyboard or IME tests that have yet to run. Automated tests alone cannot establish hardware acceptance. Keep 997 open through hardware testing. The focus/close notifications in 1042 reuse this physical input release-all path without creating a separate held table.

## References and licenses

Existing implementation files include `src/core/host_interface.zig`, `graphics_input.zig`, `words_graphics.zig`, `image_restore.zig`, `src/host_window{,_macos,_linux}.zig`, and `src/host_x11.zig`. Common rules are in [ASYNC_COMMON_RULES](ASYNC_COMMON_RULES.md) and [CORE_EXTENSION_DETAILED_DESIGN](CORE_EXTENSION_DETAILED_DESIGN.md).

We checked the original SDL implementation via the GitHub API on 2026-11-19. See the [HID IDs](https://github.com/libsdl-org/SDL/blob/main/include/SDL3/SDL_scancode.h), [Windows mapping table](https://github.com/libsdl-org/SDL/blob/main/src/events/scancodes_windows.h), [Darwin mapping table](https://github.com/libsdl-org/SDL/blob/main/src/events/scancodes_darwin.h), and [AppKit modifier handling](https://github.com/libsdl-org/SDL/blob/main/src/video/cocoa/SDL_cocoakeyboard.m). When adapting tables or algorithms, retain the zlib license copyright notice, disclaimer, and conditions, clearly identify the modified version, and add it to the third-party notices. Keep the project free of any new SDL library dependency. If adapting xcb-proto XML into code, check the MIT license notice requirements as well.
