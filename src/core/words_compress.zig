//! CRC32, INFLATE, and DEFLATE: memory to memory, with no host services.
//!
//! The compressor and the decompressor are the standard library's. What they need to work
//! (their state and the window) comes from the Forth heap and is freed again at the end,
//! so nothing large is on the stack. Neither gets the caller's output area: the
//! decompressor reads back through its own window, and the compressor writes ahead of the
//! place it has reached.
const std = @import("std");
const forth = @import("../forth.zig");
const defs = @import("defs.zig");
const map = @import("memory_map.zig");
const registry = @import("address_registry.zig");
const flate = std.compress.flate;
const State = forth.State;
const RuntimeError = defs.RuntimeError;

/// ZIP-E-DATA of extension.fs: the compressed data is damaged.
pub const error_data: map.Cell = -322;
const errno_invalid = 22;
const errno_range = 34;

pub fn execute(self: *State, comptime word: defs.Builtin) RuntimeError!void {
    if (word == .crc32) {
        try self.requireDepth(3);
        const bytes = try area(self, 0);
        var crc: std.hash.Crc32 = .init();
        crc.crc = ~@as(u32, @truncate(@as(u64, @bitCast(try self.peek(2)))));
        crc.update(bytes);
        self.data_depth -= 2;
        self.data_stack[self.data_depth - 1] = crc.final();
        return;
    }
    try self.requireDepth(4);
    const source = try area(self, 2);
    const target = try area(self, 0);
    const target_address = try self.peek(1);
    const result: Result = if (overlap(source, target)) .{ .ior = map.errnoIor(errno_invalid) } else switch (word) {
        .inflate => try inflate(self, source, target),
        .deflate => try deflate(self, source, target),
        else => comptime unreachable,
    };
    // The bytes of the target may have changed even when the result is an error.
    if (result.touched != 0) registry.written(self, target_address, result.touched, false);
    self.data_depth -= 4;
    try self.push(if (result.ior == 0) @intCast(result.touched) else 0);
    try self.push(result.ior);
}

/// `touched` bytes at the start of the target were written.
const Result = struct { touched: usize = 0, ior: map.Cell = 0 };

/// The memory of the c-addr u pair whose length is `depth` cells below the top.
fn area(self: *State, depth: usize) RuntimeError![]u8 {
    return slice(self, try self.peek(depth + 1), try self.peek(depth));
}

fn slice(self: *State, address: map.Cell, count: map.Cell) RuntimeError![]u8 {
    const length = std.math.cast(usize, count) orelse return error.InvalidAddress;
    const start = try self.memoryAddress(address, length);
    return self.memory[start..][0..length];
}

fn overlap(a: []const u8, b: []const u8) bool {
    if (a.len == 0 or b.len == 0) return false;
    return @intFromPtr(a.ptr) < @intFromPtr(b.ptr) + b.len and @intFromPtr(b.ptr) < @intFromPtr(a.ptr) + a.len;
}

/// A T and a window from the heap. An area the caller gives may reach into the free part of
/// the heap; one that meets the scratch memory would change the state at work, and is refused.
fn Scratch(comptime T: type) type {
    return struct {
        block: map.Cell,
        state: *T,
        window: []u8,

        fn get(self: *State, source: []const u8, target: []const u8) RuntimeError!@This() {
            const size = @sizeOf(T) + @alignOf(T) + flate.max_window_len;
            const block = try self.heapAllocate(size) orelse return error.MemoryExhausted;
            const bytes = self.memory[@intCast(block)..][0..size];
            // With the headers of this block and of the one that may follow it.
            const around = self.memory[@intCast(block - map.heap_header)..@min(self.memory.len, @as(usize, @intCast(block)) + size + map.cell_size + 2 * map.heap_header)];
            if (overlap(around, source) or overlap(around, target)) {
                _ = self.heapFree(block) catch {};
                return error.InvalidAddress;
            }
            const skip = std.mem.alignForward(usize, @intFromPtr(bytes.ptr), @alignOf(T)) - @intFromPtr(bytes.ptr);
            return .{
                .block = block,
                .state = @ptrCast(@alignCast(bytes[skip..].ptr)),
                .window = bytes[skip + @sizeOf(T) ..][0..flate.max_window_len],
            };
        }

        fn release(scratch: @This(), self: *State) void {
            _ = self.heapFree(scratch.block) catch {};
        }
    };
}

fn inflate(self: *State, source: []const u8, target: []u8) RuntimeError!Result {
    const scratch = try Scratch(flate.Decompress).get(self, source, target);
    defer scratch.release(self);
    var input: std.Io.Reader = .fixed(source);
    const state = scratch.state;
    state.* = .init(&input, .raw, scratch.window);
    var count: usize = 0;
    while (true) {
        const ready = state.reader.peekGreedy(1) catch |err| switch (err) {
            error.EndOfStream => break,
            error.ReadFailed => return .{ .touched = count, .ior = error_data },
        };
        if (count == target.len) return .{ .touched = count, .ior = map.errnoIor(errno_range) };
        const length = @min(ready.len, target.len - count);
        @memcpy(target[count..][0..length], ready[0..length]);
        state.reader.toss(length);
        count += length;
    }
    if (input.bufferedLen() != 0) return .{ .touched = count, .ior = error_data };
    return .{ .touched = count };
}

/// A writer that copies what the compressor has finished to the target, and fails when
/// that is more than the target holds.
const Bounded = struct {
    writer: std.Io.Writer,
    target: []u8,
    count: usize = 0,
    buffer: [512]u8 = undefined,

    fn put(bounded: *Bounded, bytes: []const u8) std.Io.Writer.Error!void {
        if (bytes.len > bounded.target.len - bounded.count) return error.WriteFailed;
        @memcpy(bounded.target[bounded.count..][0..bytes.len], bytes);
        bounded.count += bytes.len;
    }

    fn drain(w: *std.Io.Writer, data: []const []const u8, splat: usize) std.Io.Writer.Error!usize {
        const bounded: *Bounded = @alignCast(@fieldParentPtr("writer", w));
        try bounded.put(w.buffered());
        w.end = 0;
        var done: usize = 0;
        for (data[0 .. data.len - 1]) |bytes| {
            try bounded.put(bytes);
            done += bytes.len;
        }
        for (0..splat) |_| {
            try bounded.put(data[data.len - 1]);
            done += data[data.len - 1].len;
        }
        return done;
    }
};

fn deflate(self: *State, source: []const u8, target: []u8) RuntimeError!Result {
    const scratch = try Scratch(flate.Compress).get(self, source, target);
    defer scratch.release(self);
    var out: Bounded = .{ .writer = undefined, .target = target };
    out.writer = .{ .buffer = &out.buffer, .vtable = &.{ .drain = Bounded.drain } };
    compress(scratch.state, scratch.window, source, &out.writer) catch return .{ .touched = out.count, .ior = map.errnoIor(errno_range) };
    return .{ .touched = out.count };
}

fn compress(state: *flate.Compress, window: []u8, source: []const u8, out: *std.Io.Writer) std.Io.Writer.Error!void {
    state.* = try .init(out, window, .raw, .default);
    try state.writer.writeAll(source);
    try state.finish();
    try out.flush();
}
