//! Sigma's icon as the value of X11's _NET_WM_ICON (Issue #16): for each size its width,
//! its height, and its pixels as ARGB, all 32-bit. Windows takes it from sigma.rc, macOS
//! from a PNG that the system reads.
const std = @import("std");
const x = @import("host_x11.zig");
const unfilter = @import("core/graphics_decode.zig").unfilter;

pub const pictures = [_][]const u8{
    @embedFile("sigma_icon_16"),
    @embedFile("sigma_icon_32"),
    @embedFile("sigma_icon_48"),
    @embedFile("sigma_icon_256"),
};

/// The part of ChangeProperty before the value, without the request's first four bytes.
const head = 20;
const max_side = 1024;

/// The value, after `head` bytes that `part` uses; the caller frees it. A picture that
/// cannot be read is left out; null when none is left or the memory does not suffice.
pub fn build(allocator: std.mem.Allocator, pngs: []const []const u8) ?[]u8 {
    var out: std.ArrayList(u8) = .empty;
    out.appendNTimes(allocator, 0, head) catch return null;
    for (pngs) |png| {
        const before = out.items.len;
        append(allocator, &out, png) catch out.shrinkRetainingCapacity(before);
    }
    if (out.items.len > head) {
        if (out.toOwnedSlice(allocator)) |bytes| return bytes else |_| {}
    }
    out.deinit(allocator);
    return null;
}

/// Reads the kind of PNG that assets/icon has: 8-bit RGBA, not interlaced, one IDAT.
fn append(allocator: std.mem.Allocator, out: *std.ArrayList(u8), png: []const u8) !void {
    const start = "\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR";
    if (png.len < 33 or !std.mem.startsWith(u8, png, start)) return error.ImageInvalid;
    const width = std.mem.readInt(u32, png[16..20], .big);
    const height = std.mem.readInt(u32, png[20..24], .big);
    if (width == 0 or height == 0 or width > max_side or height > max_side) return error.ImageInvalid;
    if (!std.mem.eql(u8, png[24..29], &.{ 8, 6, 0, 0, 0 })) return error.ImageInvalid;
    const data = try pixelData(png);

    const row_len = 4 * @as(usize, width);
    const window_len = std.compress.flate.max_window_len;
    const scratch = try allocator.alloc(u8, window_len + 2 * (row_len + 1));
    defer allocator.free(scratch);
    var input: std.Io.Reader = .fixed(data);
    var inflate: std.compress.flate.Decompress = .init(&input, .zlib, scratch[0..window_len]);
    var previous = scratch[window_len..][0 .. row_len + 1];
    var current = scratch[window_len + row_len + 1 ..][0 .. row_len + 1];
    @memset(previous, 0);

    var size: [8]u8 = undefined;
    x.put32(&size, 0, width);
    x.put32(&size, 4, height);
    try out.ensureUnusedCapacity(allocator, size.len + row_len * height);
    out.appendSliceAssumeCapacity(&size);
    for (0..height) |_| {
        try inflate.reader.readSliceAll(current);
        try unfilter(current[0], current[1..], previous[1..], 4);
        var at: usize = 1;
        while (at < current.len) : (at += 4) {
            // R G B A in the file; B G R A is ARGB as the connection's little-endian word.
            out.appendSliceAssumeCapacity(&.{ current[at + 2], current[at + 1], current[at], current[at + 3] });
        }
        std.mem.swap([]u8, &previous, &current);
    }
}

/// The IDAT's data, when it and the chunks before it have the right CRC-32.
fn pixelData(png: []const u8) ![]const u8 {
    var at: usize = 8;
    while (at + 12 <= png.len) {
        const length = std.mem.readInt(u32, png[at..][0..4], .big);
        if (length > png.len - at - 12) break;
        if (std.mem.readInt(u32, png[at + 8 + length ..][0..4], .big) != std.hash.Crc32.hash(png[at + 4 ..][0 .. 4 + length])) break;
        if (std.mem.eql(u8, png[at + 4 ..][0..4], "IDAT")) return png[at + 8 ..][0..length];
        at += 12 + length;
    }
    return error.ImageInvalid;
}

pub const Part = struct {
    /// ChangeProperty's mode: 0 replaces the value, 2 appends to it.
    mode: u8,
    body: []const u8,
    /// The `at` of the part after this one.
    next: usize,
};

/// The body of the ChangeProperty that sends the value from byte `at` on, as much as one
/// request of `max_request` bytes takes; null at the end. It is made in place, over the
/// bytes before, so the parts are asked for and sent in order.
pub fn part(bytes: []u8, at: usize, max_request: usize, window: u32, atom: u32) ?Part {
    const left = bytes.len - head - at;
    if (left == 0) return null;
    const length = @min(left, (@min(max_request, 65535 * 4) - 4 - head) / 4 * 4);
    const body = bytes[at..][0 .. head + length];
    @memset(body[0..head], 0);
    x.put32(body, 0, window);
    x.put32(body, 4, atom);
    x.put32(body, 8, 6); // CARDINAL
    body[12] = 32;
    x.put32(body, 16, @intCast(length / 4));
    return .{ .mode = if (at == 0) 0 else 2, .body = body, .next = at + length };
}

test "the window's icon has the four sizes, each the small picture enlarged" {
    const allocator = std.testing.allocator;
    const bytes = build(allocator, &pictures) orelse return error.IconNotRead;
    defer allocator.free(bytes);
    const value = bytes[head..];
    const small = value[8..];
    var at: usize = 0;
    for ([_]u32{ 16, 32, 48, 256 }) |side| {
        try std.testing.expectEqual(side, x.get32(value, at));
        try std.testing.expectEqual(side, x.get32(value, at + 4));
        at += 8;
        for (0..side * side) |i| {
            const from = (i / side) / (side / 16) * 16 + (i % side) / (side / 16);
            try std.testing.expectEqual(x.get32(small, 4 * from), x.get32(value, at + 4 * i));
        }
        at += 4 * side * side;
    }
    try std.testing.expectEqual(value.len, at);
    // The corner, the ground, and a green and a pink point of sigma-16.svg.
    try std.testing.expectEqual(@as(u32, 0), x.get32(small, 0) >> 24);
    try std.testing.expectEqual(@as(u32, 0xff0b1f3a), x.get32(small, 4 * (1 * 16 + 1)));
    try std.testing.expectEqual(@as(u32, 0xff4ade80), x.get32(small, 4 * (3 * 16 + 7)));
    try std.testing.expectEqual(@as(u32, 0xfff472b6), x.get32(small, 4 * (3 * 16 + 10)));
}

test "the window's icon is sent in requests the server takes, and comes out whole" {
    const allocator = std.testing.allocator;
    for ([_]usize{ 16384, 16387, 65535 * 4, 16 * 1024 * 1024 }) |max_request| {
        const bytes = build(allocator, &pictures) orelse return error.IconNotRead;
        defer allocator.free(bytes);
        const expected = try allocator.dupe(u8, bytes[head..]);
        defer allocator.free(expected);
        var got: std.ArrayList(u8) = .empty;
        defer got.deinit(allocator);
        var at: usize = 0;
        var count: usize = 0;
        while (part(bytes, at, max_request, 77, 88)) |piece| : (at = piece.next) {
            try std.testing.expectEqual(@as(u8, if (count == 0) 0 else 2), piece.mode);
            try std.testing.expect(4 + piece.body.len <= @min(max_request, 65535 * 4));
            try std.testing.expectEqual(@as(u32, 77), x.get32(piece.body, 0));
            try std.testing.expectEqual(@as(u32, 88), x.get32(piece.body, 4));
            try std.testing.expectEqual(@as(u32, 6), x.get32(piece.body, 8));
            try std.testing.expectEqual(@as(u32, 32), x.get32(piece.body, 12));
            try std.testing.expectEqual(piece.body.len - head, 4 * @as(usize, x.get32(piece.body, 16)));
            try got.appendSlice(allocator, piece.body[head..]);
            count += 1;
        }
        try std.testing.expect(count > 1);
        try std.testing.expectEqualSlices(u8, expected, got.items);
    }
}

test "the window's icon leaves out a broken picture, and is none without a good one" {
    const allocator = std.testing.allocator;
    const good = pictures[0];
    var wrong: [pictures[1].len]u8 = pictures[1][0..].*;
    wrong[wrong.len / 2] ^= 0x55; // In the pixel data.
    const short = pictures[1][0 .. pictures[1].len / 2];
    const bytes = build(allocator, &.{ "", "not a picture", &wrong, short, good }) orelse return error.IconNotRead;
    defer allocator.free(bytes);
    const alone = build(allocator, &.{good}) orelse return error.IconNotRead;
    defer allocator.free(alone);
    try std.testing.expectEqualSlices(u8, alone, bytes);
    try std.testing.expect(build(allocator, &.{ "", &wrong, short }) == null);
    // One wrong byte anywhere before the end chunk.
    for (0..wrong.len - 12) |i| {
        wrong = pictures[1][0..].*;
        wrong[i] ^= 0x10;
        try std.testing.expect(build(allocator, &.{&wrong}) == null);
    }
    // Without memory there is no icon or a smaller one, and nothing is left allocated.
    for (0..12) |fail| {
        var failing: std.testing.FailingAllocator = .init(allocator, .{ .fail_index = fail });
        if (build(failing.allocator(), &pictures)) |some| failing.allocator().free(some);
    }
}
