//! Helpers shared by the core tests: a fake host with output capture and files.

const std = @import("std");

/// Skips a test that uses floating-point words in a build without them (-Dfloat=false).
pub fn skipWithoutFloat() error{SkipZigTest}!void {
    if (!@import("build_options").float) return error.SkipZigTest;
}

/// Skips a test that uses a word group the build leaves out (-Dfiles=false, -Dhelp=false,
/// -Dtools=false, -Dimage=false, or -Ddebug=false); several groups may be named.
pub fn skipWithout(comptime groups: []const enum { files, help, tools, image, graphics, audio, extension, debug }) error{SkipZigTest}!void {
    const options = @import("build_options");
    inline for (groups) |group| {
        if (!@field(options, @tagName(group))) return error.SkipZigTest;
    }
}

/// `text` in a build with SEE, LOCATE, and WHERE, and nothing in one without them
/// (-Dtools=false): a test puts its SEE and what SEE prints in it, so that the rest of
/// the test still runs without the tools.
pub inline fn see(comptime text: []const u8) []const u8 {
    return if (@import("build_options").tools) text else "";
}

/// `text` in a build with the debugging features, and nothing in one without them
/// (-Ddebug=false): a test puts in it the backtrace that follows an error message.
pub inline fn backtrace(comptime text: []const u8) []const u8 {
    return if (@import("build_options").debug) text else "";
}
const forth = @import("../forth.zig");

/// `text` written `count` times, which Zig 0.17 no longer has an operator for.
pub fn repeat(comptime text: []const u8, comptime count: usize) *const [text.len * count]u8 {
    return comptime blk: {
        @setEvalBranchQuota(count * 10 + 1000);
        var result: [text.len * count]u8 = undefined;
        for (0..count) |index| @memcpy(result[index * text.len ..][0..text.len], text);
        const final = result;
        break :blk &final;
    };
}

pub const Output = struct {
    bytes: [32768]u8 = undefined,
    len: usize = 0,
    input_lines: [4][]const u8 = undefined,
    input_count: usize = 0,
    input_index: usize = 0,
    keys: []const u8 = "",
    key_index: usize = 0,
    slept: forth.Cell = -1,
    terminal_mask: u8 = 0,
    terminal_set_calls: usize = 0,
    terminal_ior: forth.Cell = 0,
    input_failure: ?forth.RuntimeError = null,
    host_fails: bool = false,
    close_fails: bool = false,
    command: [64]u8 = undefined,
    command_len: usize = 0,
    files: [5]FakeFile = .{ .{}, .{}, .{}, .{}, .{} },
    stdout_bytes: [64]u8 = undefined,
    stdout_len: usize = 0,
    /// What was written to STDERR (as ~~ does), as far as it fits.
    stderr_bytes: [512]u8 = undefined,
    stderr_len: usize = 0,
    /// Two graphics images in turn, so that a new one is given while the old one stays;
    /// an image of more than `framebuffer_capacity` pixels fails, as does any image when
    /// `framebuffer_fails` is set.
    framebuffers: [2][framebuffer_capacity]u32 = undefined,
    framebuffer_index: usize = 0,
    framebuffer_fails: bool = false,
    /// Gives one pixel less than asked, as a host that breaks its contract would.
    framebuffer_short: bool = false,
    image_fails: bool = false,
    images_live: usize = 0,
    /// When not 0, the write to a file (not STDOUT) with this number, counted from 1,
    /// fails with the ior of errno 28 (no space).
    write_fails_at: usize = 0,
    file_writes: usize = 0,
    /// The terminal size the host reports; 0 columns reports none (not a terminal).
    terminal_columns: u32 = 0,
    terminal_rows: u32 = 0,
    /// The calls of the UTF-8 hook, as "+" (begin) and "-" (end).
    utf8_calls: [8]u8 = undefined,
    utf8_count: usize = 0,
    /// Whether the host has a window; set before createMachine. The last image shown in
    /// it: its size and the first pixel, and how many times SHOW used it.
    has_window: bool = false,
    window_shows: usize = 0,
    window_width: u32 = 0,
    window_height: u32 = 0,
    window_first_pixel: u32 = 0,
    window_mode: forth.ColorMode = .{},
    window_size: [2]u32 = .{ 0, 0 },
    /// FULLSCREEN as the window keeps it (a test clears it as the user's Alt+Enter
    /// would), the requests that changed it, and MOUSE-CURSOR.
    window_fullscreen: bool = false,
    fullscreen_requests: usize = 0,
    window_cursor: bool = true,
    /// MOUSE-CAPTURE, and whether the window has the focus it needs.
    window_captured: bool = false,
    window_focus: bool = true,
    /// The input events INKEY and MOUSE get from the host, in turn; then none.
    events: []const forth.InputEvent = &.{},
    event_index: usize = 0,
    /// The calls of MOUSE-ON and MOUSE-OFF, as "+" and "-".
    mouse_calls: [8]u8 = undefined,
    mouse_count: usize = 0,
    /// The cursor's row that the host reports (column 0), or none.
    cursor_row: ?i32 = null,
    cursor_queries: usize = 0,
    /// UTIME's value, which grows by `time_step` at each call.
    time: forth.Double = 1_700_000_000_000_000,
    time_step: forth.Double = 0,
    /// LOAD-FONT's two buffers, which fail when `font_fails` is set, more is asked, or
    /// both are in use; how many are in use.
    font_words: [2][4096]u64 = undefined,
    font_in_use: [2]bool = .{ false, false },
    font_fails: bool = false,
    /// A text that replaces the fake file of that index at its next reposition (to 0),
    /// as a file that changes between LOAD-FONT's two readings.
    swap_file: ?struct { index: usize, text: []const u8 } = null,
    /// Whether the host has system fonts (set before createMachine): only "Fake", whose
    /// glyphs are 2 by 2 pixels of coverage 255, 128, 0, 64, 1 pixel left of the pen,
    /// advancing 3; it has no glyph for "~".
    has_system_fonts: bool = false,
    system_height: u32 = 0,
    /// DISPLAY in the environment (unset when null): a desktop, for SHOW's choice.
    display: ?[]const u8 = null,
    /// The Tcl program: how many times it was started and stopped, with which program
    /// name and script; what Sigma wrote to it; and what it answers, given out a few
    /// bytes at a time (when they run out, a read that waits finds it ended).
    process_starts: usize = 0,
    process_stops: usize = 0,
    process_running: bool = false,
    process_stop_fails: bool = false,
    process_program: [64]u8 = undefined,
    process_program_len: usize = 0,
    process_script_len: usize = 0,
    process_written: [16384]u8 = undefined,
    process_written_len: usize = 0,
    process_replies: []const u8 = "",
    process_reply_index: usize = 0,
    /// How many bytes of the answers have come so far; the rest has not.
    process_reply_limit: usize = std.math.maxInt(usize),
    /// SAVE and SAVESYS save nothing: they count, and keep the heap's top as it was.
    saves: usize = 0,
    saved_heap_top: forth.Cell = 0,
    /// The sound engine the audio words use (null: the host cannot start its thread),
    /// and whether it reaches a device. Each wait of PLAY plays `audio_wait_samples`
    /// frames, as the audio thread would meanwhile; the wait numbered
    /// `audio_interrupt_at` (from 1) reports Ctrl+C, and from `audio_read_input_at` on
    /// the waits say the terminal gives single keys.
    audio: ?*@import("../core/sound_engine.zig").Engine = null,
    audio_device: bool = false,
    audio_waits: usize = 0,
    audio_wait_samples: usize = 960,
    audio_interrupt_at: usize = 0,
    audio_read_input_at: usize = 0,

    pub const framebuffer_capacity = 1600;

    pub fn fontBuffer(context: ?*anyopaque, words: usize) ?[]u64 {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.font_fails or words > output.font_words[0].len) return null;
        for (&output.font_in_use, 0..) |*in_use, index| {
            if (in_use.*) continue;
            in_use.* = true;
            // Old contents, so that a font read wrongly does not pass by chance.
            @memset(&output.font_words[index], 0xAAAA_AAAA_AAAA_AAAA);
            return output.font_words[index][0..words];
        }
        return null;
    }

    pub fn fontFree(context: ?*anyopaque, buffer: []u64) void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        for (&output.font_in_use, 0..) |*in_use, index| {
            if (buffer.ptr == &output.font_words[index]) {
                std.debug.assert(in_use.*);
                in_use.* = false;
            }
        }
    }

    pub fn processStart(context: ?*anyopaque, program: []const u8, script: []const u8) forth.RuntimeError!void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        output.process_starts += 1;
        output.process_running = true;
        @memcpy(output.process_program[0..program.len], program);
        output.process_program_len = program.len;
        output.process_script_len = script.len;
    }

    pub fn processWrite(context: ?*anyopaque, bytes: []const u8) forth.RuntimeError!void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (!output.process_running) return error.HostFailed;
        const count = @min(bytes.len, output.process_written.len - output.process_written_len);
        @memcpy(output.process_written[output.process_written_len..][0..count], bytes[0..count]);
        output.process_written_len += count;
    }

    pub fn processRead(context: ?*anyopaque, buffer: []u8, wait: bool) forth.RuntimeError!usize {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (!output.process_running) return error.HostFailed;
        const rest = output.process_replies[output.process_reply_index..@min(output.process_replies.len, @max(output.process_reply_index, output.process_reply_limit))];
        if (rest.len == 0) return if (wait) error.HostFailed else 0;
        // A few bytes at a time, as a pipe may give them.
        const count = @min(rest.len, buffer.len, 7);
        @memcpy(buffer[0..count], rest[0..count]);
        output.process_reply_index += count;
        return count;
    }

    pub fn saveImage(context: ?*anyopaque, _: []const u8, machine: *forth.State) forth.RuntimeError!void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        output.saves += 1;
        output.saved_heap_top = machine.readCellConst(@import("../core/memory_map.zig").heap_top_address);
    }

    pub fn processStop(context: ?*anyopaque) bool {
        const output: *Output = @ptrCast(@alignCast(context.?));
        output.process_stops += 1;
        output.process_running = false;
        return !output.process_stop_fails;
    }

    pub fn processWritten(self: *const Output) []const u8 {
        return self.process_written[0..self.process_written_len];
    }

    pub fn fontsInUse(self: *const Output) usize {
        return @intFromBool(self.font_in_use[0]) + @intFromBool(self.font_in_use[1]);
    }

    pub fn systemFont(context: ?*anyopaque, name: []const u8, height: u32) forth.RuntimeError!bool {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (!std.mem.eql(u8, name, "Fake")) return false;
        output.system_height = height;
        return true;
    }

    pub fn systemGlyph(context: ?*anyopaque, code: u21, alpha: []u8, max_width: u32) ?forth.SystemGlyph {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (code == '~' or max_width < 2) return null;
        @memset(alpha[0 .. 2 * output.system_height], 0);
        alpha[0] = 255;
        alpha[1] = 128;
        alpha[2] = 0;
        alpha[3] = 64;
        return .{ .advance = 3, .left = -1, .width = 2, .height = output.system_height };
    }

    pub fn input(context: ?*anyopaque) ?forth.InputEvent {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.event_index == output.events.len) return null;
        output.event_index += 1;
        return output.events[output.event_index - 1];
    }

    pub fn mouse(context: ?*anyopaque, on: bool) void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.mouse_count == output.mouse_calls.len) return;
        output.mouse_calls[output.mouse_count] = if (on) '+' else '-';
        output.mouse_count += 1;
    }

    pub fn cursor(context: ?*anyopaque) ?forth.CursorPosition {
        const output: *Output = @ptrCast(@alignCast(context.?));
        output.cursor_queries += 1;
        return .{ .column = 0, .row = output.cursor_row orelse return null };
    }

    pub fn terminalSize(context: ?*anyopaque) ?forth.TerminalSize {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.terminal_columns == 0) return null;
        return .{ .columns = output.terminal_columns, .rows = output.terminal_rows };
    }

    pub fn terminalUtf8(context: ?*anyopaque, begin: bool) void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.utf8_count == output.utf8_calls.len) return;
        output.utf8_calls[output.utf8_count] = if (begin) '+' else '-';
        output.utf8_count += 1;
    }

    pub fn window(context: ?*anyopaque, pixels: []const u32, width: u32, height: u32, mode: forth.ColorMode, size: [2]u32) forth.RuntimeError!void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        output.window_size = size;
        output.window_mode = mode;
        output.window_shows += 1;
        output.window_width = width;
        output.window_height = height;
        output.window_first_pixel = pixels[0];
    }

    pub fn fullscreen(context: ?*anyopaque, request: i8) forth.RuntimeError!bool {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (request >= 0) {
            output.window_fullscreen = request == 1;
            output.fullscreen_requests += 1;
        }
        return output.window_fullscreen;
    }

    pub fn windowCursor(context: ?*anyopaque, visible: bool) forth.RuntimeError!void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        output.window_cursor = visible;
    }

    pub fn windowCapture(context: ?*anyopaque, request: i8) bool {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (request >= 0) output.window_captured = request == 1 and output.window_focus;
        return output.window_captured;
    }

    /// Images of the pool from the testing allocator, so that a test that leaves one
    /// behind fails; `image_fails` refuses them, and `images_live` counts those not freed.
    pub fn imageAlloc(context: ?*anyopaque, pixels: usize) ?[]u32 {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.image_fails) return null;
        const buffer = std.testing.allocator.alloc(u32, pixels) catch return null;
        @memset(buffer, 0x12345678);
        output.images_live += 1;
        return buffer;
    }

    pub fn imageFree(context: ?*anyopaque, pixels: []u32) void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        std.testing.allocator.free(pixels);
        output.images_live -= 1;
    }

    pub fn framebuffer(context: ?*anyopaque, pixels: usize) ?[]u32 {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.framebuffer_fails or pixels > framebuffer_capacity) return null;
        output.framebuffer_index = 1 - output.framebuffer_index;
        // Old contents, so that a test sees GFX-INIT clear the image.
        const buffer = output.framebuffers[output.framebuffer_index][0..pixels];
        @memset(buffer, 0x12345678);
        return if (output.framebuffer_short) buffer[0 .. pixels - 1] else buffer;
    }

    pub fn write(context: ?*anyopaque, bytes: []const u8) void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        const count = @min(bytes.len, output.bytes.len - output.len);
        @memcpy(output.bytes[output.len .. output.len + count], bytes[0..count]);
        output.len += count;
    }

    pub fn writer(self: *Output) forth.Writer {
        return .{ .context = @ptrCast(self), .write_fn = write, .read_fn = read, .save_fn = saveImage, .savesys_fn = saveImage, .key_fn = key, .key_ready_fn = keyReady, .unread_fn = unread, .sleep_fn = sleep, .utime_fn = utime, .local_time_fn = localTime, .getenv_fn = getenv, .system_fn = system, .file_ops = &fake_file_ops, .framebuffer_fn = framebuffer, .image_alloc_fn = imageAlloc, .image_free_fn = imageFree, .terminal_size_fn = terminalSize, .terminal_utf8_fn = terminalUtf8, .window_fn = if (self.has_window) window else null, .window_fullscreen_fn = if (self.has_window) fullscreen else null, .window_cursor_fn = if (self.has_window) windowCursor else null, .window_capture_fn = if (self.has_window) windowCapture else null, .input_fn = input, .mouse_fn = mouse, .cursor_fn = cursor, .font_buffer_fn = fontBuffer, .font_free_fn = fontFree, .system_font_fn = if (self.has_system_fonts) systemFont else null, .system_glyph_fn = if (self.has_system_fonts) systemGlyph else null, .process_start_fn = processStart, .process_write_fn = processWrite, .process_read_fn = processRead, .process_stop_fn = processStop, .audio_fn = audioEngine, .audio_device_fn = audioDevice, .audio_wait_fn = audioWait };
    }

    pub fn audioEngine(context: ?*anyopaque) ?*@import("../core/sound_engine.zig").Engine {
        const output: *Output = @ptrCast(@alignCast(context.?));
        return output.audio;
    }

    pub fn audioDevice(context: ?*anyopaque) bool {
        const output: *Output = @ptrCast(@alignCast(context.?));
        return output.audio_device;
    }

    pub fn audioWait(context: ?*anyopaque) forth.AudioWait {
        const output: *Output = @ptrCast(@alignCast(context.?));
        output.audio_waits += 1;
        if (output.audio) |engine| {
            var samples: [960 * 2]i16 = undefined;
            var left = output.audio_wait_samples;
            while (left > 0) {
                const count: usize = @min(left, 960);
                engine.render(samples[0 .. count * 2]);
                left -= count;
            }
        }
        if (output.audio_waits == output.audio_interrupt_at) return .interrupted;
        if (output.audio_read_input_at != 0 and output.audio_waits >= output.audio_read_input_at) return .read_input;
        return .waited;
    }

    pub fn sleep(context: ?*anyopaque, milliseconds: forth.Cell) forth.RuntimeError!void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.host_fails) return error.HostFailed;
        output.slept = milliseconds;
    }

    pub fn localTime(context: ?*anyopaque) forth.RuntimeError!forth.LocalTime {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.host_fails) return error.HostFailed;
        return .{ .second = 14, .minute = 39, .hour = 18, .day = 30, .month = 10, .year = 2026 };
    }

    pub fn utime(context: ?*anyopaque) forth.RuntimeError!forth.Double {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.host_fails) return error.HostFailed;
        const now = output.time;
        output.time += output.time_step;
        return now;
    }

    pub fn getenv(context: ?*anyopaque, name: []const u8, buffer: []u8) forth.RuntimeError!?usize {
        const output: *Output = @ptrCast(@alignCast(context.?));
        const value: []const u8 = if (std.mem.eql(u8, name, "HOME")) "/home/lemon" else if (std.mem.eql(u8, name, "DISPLAY") and output.display != null) output.display.? else if (std.mem.eql(u8, name, "EMPTY")) "" else if (std.mem.eql(u8, name, "LONG")) &@as([4000]u8, @splat('x')) else return null;
        if (value.len > buffer.len) return error.StringTooLong;
        @memcpy(buffer[0..value.len], value);
        return value.len;
    }

    pub fn system(context: ?*anyopaque, command: []const u8) forth.RuntimeError!forth.Cell {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (std.mem.eql(u8, command, "fail")) return error.HostFailed;
        @memcpy(output.command[0..command.len], command);
        output.command_len = command.len;
        return if (std.mem.eql(u8, command, "exit 3")) 768 else 0;
    }

    pub fn key(context: ?*anyopaque) ?u8 {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.key_index == output.keys.len) return null;
        output.key_index += 1;
        return output.keys[output.key_index - 1];
    }

    pub fn unread(context: ?*anyopaque, _: u8) void {
        const output: *Output = @ptrCast(@alignCast(context.?));
        output.key_index -= 1;
    }

    pub fn keyReady(context: ?*anyopaque) bool {
        const output: *Output = @ptrCast(@alignCast(context.?));
        return output.key_index < output.keys.len;
    }

    pub fn read(context: ?*anyopaque, buffer: []u8) ?[]const u8 {
        const output: *Output = @ptrCast(@alignCast(context.?));
        if (output.input_index == output.input_count) return null;
        const line = output.input_lines[output.input_index];
        output.input_index += 1;
        if (line.len > buffer.len) return null;
        @memcpy(buffer[0..line.len], line);
        return buffer[0..line.len];
    }

    pub fn written(self: *const Output) []const u8 {
        return self.bytes[0..self.len];
    }
};

/// An in-memory file for the fake host; "a.txt" and "b.txt" are the only names.
pub const FakeFile = struct {
    data: [8192]u8 = undefined,
    len: usize = 0,
    position: usize = 0,
    open: bool = false,
    exists: bool = false,
    eof: bool = false,
    permissions: u16 = 0o666,
};

/// The last name is long, for WHERE lines whose place takes more than 80 columns.
pub const fake_file_names = [_][]const u8{ "a.txt", "b.txt", "c.txt", "d.txt", repeat("f", 75) ++ ".txt" };

pub fn setFakeFile(output: *Output, index: usize, text: []const u8) void {
    @memcpy(output.files[index].data[0..text.len], text);
    output.files[index].len = text.len;
    output.files[index].exists = true;
}

pub const fake_file_ops = forth.FileOps{ .open = fakeOpen, .close = fakeClose, .read_line = fakeReadLine, .read = fakeRead, .write = fakeWrite, .size = fakeSize, .reposition = fakeReposition, .position = fakePosition, .resize = fakeResize, .flush = fakeFlush, .delete = fakeDelete, .rename = fakeRename, .status = fakeStatus, .key = fakeKey, .unread = fakeUnread, .ready = fakeReady, .eof = fakeEof, .create_mode = fakeCreateMode };

pub fn fakeOutput(context: ?*anyopaque) *Output {
    return @ptrCast(@alignCast(context.?));
}

pub fn fakeFile(context: ?*anyopaque, fileid: forth.Cell) ?*FakeFile {
    const output = fakeOutput(context);
    if (fileid < forth.first_file_id or fileid - forth.first_file_id >= output.files.len) return null;
    const file = &output.files[@intCast(fileid - forth.first_file_id)];
    return if (file.open) file else null;
}

pub fn fakeOpen(context: ?*anyopaque, name: []const u8, _: forth.FileAccess, create: bool) forth.FileResult {
    const index: usize = for (fake_file_names, 0..) |known, position| {
        if (std.mem.eql(u8, name, known)) break position;
    } else return .{ .ior = forth.errnoIor(2) };
    const file = &fakeOutput(context).files[index];
    if (!create and !file.exists) return .{ .ior = forth.errnoIor(2) };
    if (create) {
        if (!file.exists) file.permissions = 0o666;
        file.len = 0;
    }
    file.exists = true;
    file.open = true;
    file.position = 0;
    file.eof = false;
    return .{ .value = @intCast(forth.first_file_id + @as(forth.Cell, @intCast(index))) };
}

pub fn fakeCreateMode(context: ?*anyopaque, name: []const u8, access: forth.FileAccess, permissions: u16) forth.FileResult {
    const index = fakeIndex(name) orelse return .{ .ior = forth.errnoIor(2) };
    const existed = fakeOutput(context).files[index].exists;
    const result = fakeOpen(context, name, access, true);
    if (result.ior == 0 and !existed) fakeOutput(context).files[index].permissions = permissions;
    return result;
}

pub fn fakeClose(context: ?*anyopaque, fileid: forth.Cell) forth.Cell {
    const file = fakeFile(context, fileid) orelse return forth.errnoIor(forth.errno_bad_file);
    file.open = false;
    return if (fakeOutput(context).close_fails) forth.errnoIor(5) else 0;
}

pub fn fakeReadLine(context: ?*anyopaque, fileid: forth.Cell, buffer: []u8) forth.LineResult {
    const file = fakeFile(context, fileid) orelse return .{ .ior = forth.errnoIor(forth.errno_bad_file) };
    if (file.position >= file.len) {
        if (buffer.len != 0) file.eof = true;
        return .{};
    }
    if (file.eof) return .{};
    var length: usize = 0;
    while (length < buffer.len and file.position < file.len) {
        const byte = file.data[file.position];
        file.position += 1;
        if (byte == '\n') break;
        if (byte == '\r') continue;
        buffer[length] = byte;
        length += 1;
    }
    if (length < buffer.len and file.position == file.len and file.data[file.len - 1] != '\n') file.eof = true;
    return .{ .length = length, .found = true };
}

pub fn fakeRead(context: ?*anyopaque, fileid: forth.Cell, buffer: []u8) forth.FileResult {
    const file = fakeFile(context, fileid) orelse return .{ .ior = forth.errnoIor(forth.errno_bad_file) };
    if (buffer.len == 0 or file.eof) return .{};
    const count = @min(buffer.len, file.len -| file.position);
    @memcpy(buffer[0..count], file.data[file.position .. file.position + count]);
    file.position += count;
    if (count < buffer.len) file.eof = true;
    return .{ .value = count };
}

pub fn fakeKey(context: ?*anyopaque, fileid: forth.Cell) forth.RuntimeError!forth.FileKeyResult {
    var byte: [1]u8 = undefined;
    const read = fakeRead(context, fileid, &byte);
    return .{ .byte = if (read.value == 1 and read.ior == 0) byte[0] else null, .ior = read.ior };
}
pub fn fakeUnread(context: ?*anyopaque, fileid: forth.Cell, byte: u8) forth.RuntimeError!void {
    const file = fakeFile(context, fileid) orelse return error.InvalidAddress;
    if (file.position == 0 or file.data[file.position - 1] != byte) return error.InvalidAddress;
    file.position -= 1;
    file.eof = false;
}
pub fn fakeReady(context: ?*anyopaque, fileid: forth.Cell) forth.RuntimeError!forth.FileResult {
    const file = fakeFile(context, fileid) orelse return .{ .ior = forth.errnoIor(forth.errno_bad_file) };
    return .{ .value = @intFromBool(!file.eof and file.position < file.len) };
}
pub fn fakeEof(context: ?*anyopaque, fileid: forth.Cell) forth.FileResult {
    const file = fakeFile(context, fileid) orelse return .{ .ior = forth.errnoIor(forth.errno_bad_file) };
    return .{ .value = @intFromBool(file.eof) };
}

pub fn fakeWrite(context: ?*anyopaque, fileid: forth.Cell, bytes: []const u8) forth.Cell {
    if (fileid == forth.stdout_fileid) {
        const output = fakeOutput(context);
        @memcpy(output.stdout_bytes[output.stdout_len .. output.stdout_len + bytes.len], bytes);
        output.stdout_len += bytes.len;
        return 0;
    }
    if (fileid == forth.stderr_fileid) {
        const output = fakeOutput(context);
        const count = @min(bytes.len, output.stderr_bytes.len - output.stderr_len);
        @memcpy(output.stderr_bytes[output.stderr_len..][0..count], bytes[0..count]);
        output.stderr_len += count;
        return 0;
    }
    const file = fakeFile(context, fileid) orelse return forth.errnoIor(forth.errno_bad_file);
    const output = fakeOutput(context);
    output.file_writes += 1;
    if (output.file_writes == output.write_fails_at) return forth.errnoIor(28);
    @memcpy(file.data[file.position .. file.position + bytes.len], bytes);
    file.position += bytes.len;
    file.len = @max(file.len, file.position);
    return 0;
}

pub fn fakeSize(context: ?*anyopaque, fileid: forth.Cell) forth.FileResult {
    const file = fakeFile(context, fileid) orelse return .{ .ior = forth.errnoIor(forth.errno_bad_file) };
    return .{ .value = file.len };
}

pub fn fakePosition(context: ?*anyopaque, fileid: forth.Cell) forth.FileResult {
    const file = fakeFile(context, fileid) orelse return .{ .ior = forth.errnoIor(forth.errno_bad_file) };
    return .{ .value = file.position };
}

pub fn fakeResize(context: ?*anyopaque, fileid: forth.Cell, size: forth.UCell) forth.Cell {
    const file = fakeFile(context, fileid) orelse return forth.errnoIor(forth.errno_bad_file);
    if (size > file.data.len) return forth.errnoIor(28);
    const length: usize = @intCast(size);
    if (length > file.len) @memset(file.data[file.len..length], 0);
    file.len = length;
    return 0;
}

pub fn fakeFlush(context: ?*anyopaque, fileid: forth.Cell) forth.Cell {
    _ = fakeFile(context, fileid) orelse return forth.errnoIor(forth.errno_bad_file);
    return 0;
}

fn fakeIndex(name: []const u8) ?usize {
    for (fake_file_names, 0..) |known, index| {
        if (std.mem.eql(u8, name, known)) return index;
    }
    return null;
}

pub fn fakeDelete(context: ?*anyopaque, name: []const u8) forth.Cell {
    const index = fakeIndex(name) orelse return forth.errnoIor(2);
    const file = &fakeOutput(context).files[index];
    if (!file.exists) return forth.errnoIor(2);
    file.exists = false;
    file.len = 0;
    return 0;
}

pub fn fakeRename(context: ?*anyopaque, old: []const u8, new: []const u8) forth.Cell {
    const from = fakeIndex(old) orelse return forth.errnoIor(2);
    const to = fakeIndex(new) orelse return forth.errnoIor(13);
    const files = &fakeOutput(context).files;
    if (!files[from].exists) return forth.errnoIor(2);
    files[to] = files[from];
    files[from] = .{};
    return 0;
}

pub fn fakeStatus(context: ?*anyopaque, name: []const u8) forth.FileResult {
    const index = fakeIndex(name) orelse return .{ .ior = forth.errnoIor(2) };
    if (!fakeOutput(context).files[index].exists) return .{ .ior = forth.errnoIor(2) };
    return .{ .value = @bitCast(forth.fam_read_write) };
}

pub fn fakeReposition(context: ?*anyopaque, fileid: forth.Cell, position: forth.UCell) forth.Cell {
    const file = fakeFile(context, fileid) orelse return forth.errnoIor(forth.errno_bad_file);
    file.position = @intCast(position);
    file.eof = false;
    const output: *Output = @ptrCast(@alignCast(context.?));
    if (output.swap_file) |swap| {
        if (file == &output.files[swap.index]) {
            output.swap_file = null;
            setFakeFile(output, swap.index, swap.text);
        }
    }
    return 0;
}

pub fn createMachine(output: *Output) !*forth.State {
    const machine = try std.testing.allocator.create(forth.State);
    machine.init(output.writer(), try testStorage());
    return machine;
}

/// A machine with these sizes; `destroyMachine` destroys it.
pub fn createMachineWith(output: *Output, sizes: forth.Sizes) !*forth.State {
    const machine = try std.testing.allocator.create(forth.State);
    machine.init(output.writer(), try forth.Storage.allocate(std.testing.allocator, false, sizes));
    return machine;
}

/// The memory and the stacks of a machine that `destroyMachine` destroys.
pub fn testStorage() !forth.Storage {
    return forth.Storage.allocate(std.testing.allocator, false, .small);
}

/// Feeds a definition of `count` literals over several lines, since one input line holds
/// at most `forth.tib_size` bytes.
pub fn interpretLiteralDefinition(machine: *forth.State, prefix: []const u8, count: usize) !void {
    try machine.interpretLine(prefix);
    var line: [2000]u8 = undefined;
    var remaining = count;
    while (remaining > 0) {
        const batch: usize = @min(remaining, line.len / 2);
        for (0..batch) |index| @memcpy(line[index * 2 ..][0..2], "1 ");
        try machine.interpretLine(line[0 .. batch * 2]);
        remaining -= batch;
    }
    try machine.interpretLine(";");
}

/// Fills the dictionary up to `free` entries before its end with words named F0, F1,
/// ..., which run DROP. Defining them in Forth would search the whole dictionary for
/// each, which is slow with tens of thousands of words.
pub fn fillDictionary(machine: *forth.State, free: usize) !void {
    var name: [16]u8 = undefined;
    while (machine.word_count < machine.words.len - free) {
        _ = try machine.appendWord(try std.fmt.bufPrint(&name, "F{d}", .{machine.word_count}), .builtin, .drop, 0);
    }
}

pub fn destroyMachine(machine: *forth.State) void {
    machine.deinitNative();
    forth.releaseImages(machine);
    machine.storage().free(std.testing.allocator);
    std.testing.allocator.destroy(machine);
}

pub fn expectStack(machine: *const forth.State, expected: []const forth.Cell) !void {
    try std.testing.expectEqual(expected.len, machine.data_depth);
    try std.testing.expectEqualSlices(forth.Cell, expected, machine.data_stack[0..machine.data_depth]);
}

pub fn expectFloatStack(machine: *const forth.State, expected: []const forth.Float) !void {
    try std.testing.expectEqual(expected.len, machine.float_depth);
    try std.testing.expectEqualSlices(forth.Float, expected, machine.float_stack[0..machine.float_depth]);
}

pub fn expectOutput(line: []const u8, expected: []const u8) !void {
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);
    try machine.interpretLine(line);
    try std.testing.expectEqualStrings(expected, output.written());
}
