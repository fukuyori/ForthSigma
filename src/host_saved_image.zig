//! Validated saved-image metadata before command-line grammar is selected.
const std = @import("std");
const format = @import("core/image_format.zig");
const defs = @import("core/defs.zig");
const entry = @import("core/app_entry.zig");
pub const footer_size = 20;
pub const magic = "SIGEND01";
pub const Footer = struct { image_len: u32, base_len: u64 };
pub const Info = struct { m: usize, l: usize, entry: ?u16 };
pub fn footer(bytes: *const [footer_size]u8, end: u64) defs.RuntimeError!?Footer {
    if (!std.mem.eql(u8, bytes[0..8], magic)) return null;
    const image_len = std.mem.readInt(u32, bytes[8..12], .little);
    const base_len = std.mem.readInt(u64, bytes[12..20], .little);
    const sum = @addWithOverflow(base_len, @as(u64, image_len));
    const total = @addWithOverflow(sum[0], footer_size);
    if (sum[1] != 0 or total[1] != 0 or total[0] != end or base_len == 0 or image_len < format.header_size + format.checksum_size) return error.InvalidImage;
    return .{ .image_len = image_len, .base_len = base_len };
}
pub fn inspect(bytes: []const u8, allocator: std.mem.Allocator) defs.RuntimeError!Info {
    const workspace = allocator.create(format.Workspace) catch return error.MemoryExhausted;
    defer allocator.destroy(workspace);
    const view = try format.parse(bytes, workspace);
    const root = try entry.imageEntry(view);
    for (0..view.header.word_count) |index| {
        const word = std.mem.bytesToValue(defs.Word, view.words[index * @sizeOf(defs.Word) ..][0..@sizeOf(defs.Word)]);
        try @import("core/image_features.zig").validateWord(word, index, view.header.builtin_count);
    }
    for (0..view.header.code_count) |index| {
        const op = std.mem.bytesToValue(defs.Op, view.code[index * @sizeOf(defs.Op) ..][0..@sizeOf(defs.Op)]);
        try @import("core/image_features.zig").validateOperation(op);
    }
    return .{ .m = view.header.m, .l = view.header.l, .entry = root };
}

test "saved footer differentiates absence and corrupt framing" {
    const t = std.testing;
    var bytes: [20]u8 = @splat(0);
    try t.expectEqual(@as(?Footer, null), try footer(&bytes, 1000));
    @memcpy(bytes[0..8], magic);
    std.mem.writeInt(u32, bytes[8..12], 200, .little);
    std.mem.writeInt(u64, bytes[12..20], 1000, .little);
    try t.expectEqual(@as(u64, 1000), (try footer(&bytes, 1220)).?.base_len);
    try t.expectError(error.InvalidImage, footer(&bytes, 1219));
    std.mem.writeInt(u64, bytes[12..20], std.math.maxInt(u64), .little);
    try t.expectError(error.InvalidImage, footer(&bytes, 0));
}

// A bounded locator shared by startup and SAVESYS. This recognizes the PE
// certificate container, not the cryptographic validity or publisher identity.
pub const Layout = struct {
    image: ?Footer = null,
    content_end: u64,
    security_directory: ?u64 = null,
    checksum: ?u64 = null,
};

fn readFooter(reader: anytype, end: u64) defs.RuntimeError!?Footer {
    if (end < footer_size) return null;
    var bytes: [footer_size]u8 = undefined;
    try reader.readAt(end - footer_size, &bytes);
    return footer(&bytes, end);
}

pub fn locate(reader: anytype, end: u64) defs.RuntimeError!Layout {
    var result = Layout{ .image = try readFooter(reader, end), .content_end = end };
    if (end < 64) return result;
    var dos: [64]u8 = undefined;
    try reader.readAt(0, &dos);
    if (!std.mem.eql(u8, dos[0..2], "MZ")) return result;
    const pe: u64 = std.mem.readInt(u32, dos[60..64], .little);
    if (pe > end or end - pe < 24) return error.InvalidImage;
    var coff: [24]u8 = undefined;
    try reader.readAt(pe, &coff);
    if (!std.mem.eql(u8, coff[0..4], "PE\x00\x00")) return result;
    const optional = pe + 24;
    const optional_size: u64 = std.mem.readInt(u16, coff[20..22], .little);
    if (optional_size < 2 or optional_size > end - optional) return error.InvalidImage;
    if (result.image) |info| {
        if (info.base_len < optional + optional_size) return error.InvalidImage;
    }
    var kind: [2]u8 = undefined;
    try reader.readAt(optional, &kind);
    const directory_start: u64 = switch (std.mem.readInt(u16, &kind, .little)) {
        0x10b => 96,
        0x20b => 112,
        else => return result,
    };
    if (optional_size < directory_start) return error.InvalidImage;
    var count: [4]u8 = undefined;
    try reader.readAt(optional + directory_start - 4, &count);
    if (std.mem.readInt(u32, &count, .little) < 5) return result;
    if (optional_size < directory_start + 40) return error.InvalidImage;
    const security = optional + directory_start + 32;
    var table: [8]u8 = undefined;
    try reader.readAt(security, &table);
    const offset: u64 = std.mem.readInt(u32, table[0..4], .little);
    const size: u64 = std.mem.readInt(u32, table[4..8], .little);
    if (offset == 0 and size == 0) return result;
    // A certificate must follow every byte required by the loaded PE. Header
    // size alone is insufficient: cutting into a section would corrupt SAVESYS.
    var headers: [4]u8 = undefined;
    try reader.readAt(optional + 60, &headers);
    var required_end: u64 = std.mem.readInt(u32, &headers, .little);
    const section_table = optional + optional_size;
    const section_count: u64 = std.mem.readInt(u16, coff[6..8], .little);
    const section_bytes = section_count * 40;
    if (section_bytes > end - section_table or required_end < section_table + section_bytes or required_end > end) return error.InvalidImage;
    var section_index: u64 = 0;
    while (section_index < section_count) : (section_index += 1) {
        var section: [40]u8 = undefined;
        try reader.readAt(section_table + section_index * section.len, &section);
        const raw_size: u64 = std.mem.readInt(u32, section[16..20], .little);
        const raw_offset: u64 = std.mem.readInt(u32, section[20..24], .little);
        if (raw_size == 0) continue;
        const headers_end: u64 = std.mem.readInt(u32, &headers, .little);
        if (raw_offset < headers_end or raw_offset > end or raw_size > end - raw_offset) return error.InvalidImage;
        required_end = @max(required_end, raw_offset + raw_size);
    }
    if (result.image) |info| {
        if (info.base_len < required_end) return error.InvalidImage;
    }
    if (offset < required_end or offset % 8 != 0 or size < 8 or
        offset > end or size > end - offset) return error.InvalidImage;
    result.security_directory = security;
    result.checksum = optional + 64;
    // Validate each WIN_CERTIFICATE length including its alignment padding.
    var position = offset;
    const certificate_end = offset + size;
    while (position < certificate_end) {
        if (certificate_end - position < 8) return error.InvalidImage;
        var header: [8]u8 = undefined;
        try reader.readAt(position, &header);
        const length: u64 = std.mem.readInt(u32, header[0..4], .little);
        if (length < 8 or length > certificate_end - position) return error.InvalidImage;
        const padded = (length + 7) & ~@as(u64, 7);
        if (padded > certificate_end - position) return error.InvalidImage;
        position += padded;
    }
    // An unsigned legacy SAVESYS can contain its source runtime's certificate
    // inside the base. The EOF footer takes precedence; save clears that entry.
    if (result.image) |info| {
        if (certificate_end > info.base_len) return error.InvalidImage;
        return result;
    }
    if (certificate_end != end) return error.InvalidImage;
    result.content_end = offset;
    // Signing aligns the certificate on an eight-byte boundary. Only zero
    // padding of at most seven bytes can separate it from the saved footer.
    var padding: u64 = 0;
    while (padding < 8 and offset >= footer_size + padding) : (padding += 1) {
        if (try readFooter(reader, offset - padding)) |info| {
            if (info.base_len < optional + optional_size) return error.InvalidImage;
            result.image = info;
            return result;
        }
        if (padding == 7) break;
        var byte: [1]u8 = undefined;
        try reader.readAt(offset - padding - 1, &byte);
        if (byte[0] != 0) break;
    }
    return result;
}

const TestReader = struct {
    bytes: []const u8,
    pub fn readAt(self: @This(), offset: u64, output: []u8) defs.RuntimeError!void {
        if (offset > self.bytes.len or output.len > self.bytes.len - offset) return error.InvalidImage;
        @memcpy(output, self.bytes[@intCast(offset)..][0..output.len]);
    }
};
fn testPe(bytes: []u8, plus: bool, certificate: u32, size: u32) void {
    @memset(bytes, 0);
    @memcpy(bytes[0..2], "MZ");
    std.mem.writeInt(u32, bytes[60..64], 64, .little);
    @memcpy(bytes[64..68], "PE\x00\x00");
    std.mem.writeInt(u16, bytes[70..72], 1, .little);
    std.mem.writeInt(u16, bytes[84..86], 240, .little);
    std.mem.writeInt(u32, bytes[148..152], 512, .little);
    std.mem.writeInt(u32, bytes[344..348], 128, .little);
    std.mem.writeInt(u32, bytes[348..352], 512, .little);
    std.mem.writeInt(u16, bytes[88..90], if (plus) 0x20b else 0x10b, .little);
    const directory: usize = if (plus) 200 else 184;
    std.mem.writeInt(u32, bytes[directory - 4 ..][0..4], 16, .little);
    std.mem.writeInt(u32, bytes[directory + 32 ..][0..4], certificate, .little);
    std.mem.writeInt(u32, bytes[directory + 36 ..][0..4], size, .little);
    if (certificate > 0 and certificate + 8 <= bytes.len) {
        std.mem.writeInt(u32, bytes[certificate..][0..4], 8, .little);
        std.mem.writeInt(u16, bytes[certificate + 4 ..][0..2], 0x200, .little);
        std.mem.writeInt(u16, bytes[certificate + 6 ..][0..2], 2, .little);
    }
}
fn testFooter(bytes: []u8, end: usize) void {
    const start = end - footer_size;
    @memcpy(bytes[start..][0..8], magic);
    std.mem.writeInt(u32, bytes[start + 8 ..][0..4], @intCast(end - footer_size - 800), .little);
    std.mem.writeInt(u64, bytes[start + 12 ..][0..8], 800, .little);
}

test "PE32 and PE32+ signed saved images allow all alignment paddings" {
    for ([_]bool{ false, true }) |plus| {
        for (0..8) |padding| {
            var bytes: [1032]u8 = undefined;
            testPe(&bytes, plus, 1024, 8);
            testFooter(&bytes, 1024 - padding);
            const found = try locate(TestReader{ .bytes = &bytes }, bytes.len);
            try std.testing.expectEqual(@as(u64, 800), found.image.?.base_len);
            try std.testing.expectEqual(@as(u32, @intCast(204 - padding)), found.image.?.image_len);
            try std.testing.expectEqual(@as(u64, 1024), found.content_end);
        }
    }
}

test "ordinary unsigned and signed runtimes and legacy signed base" {
    var bytes: [1232]u8 = undefined;
    testPe(&bytes, true, 0, 0);
    try std.testing.expectEqual(@as(?Footer, null), (try locate(TestReader{ .bytes = &bytes }, bytes.len)).image);
    testPe(&bytes, true, 1224, 8);
    const plain_signed = try locate(TestReader{ .bytes = &bytes }, bytes.len);
    try std.testing.expectEqual(@as(?Footer, null), plain_signed.image);
    try std.testing.expectEqual(@as(u64, 1224), plain_signed.content_end);
    testPe(&bytes, true, 648, 8);
    testFooter(&bytes, bytes.len);
    const legacy = try locate(TestReader{ .bytes = &bytes }, bytes.len);
    try std.testing.expectEqual(@as(u64, 800), legacy.image.?.base_len);
    try std.testing.expectEqual(@as(?u64, 232), legacy.security_directory);
}

test "certificate bounds and corrupt saved framing fail closed" {
    var bytes: [1032]u8 = undefined;
    testPe(&bytes, true, 1024, 8);
    testFooter(&bytes, 1023);
    bytes[1022] = 1; // Corrupt base_len in a recognized footer.
    try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
    for ([_][2]u32{ .{ 1023, 8 }, .{ 1024, 16 }, .{ 1024, 0 }, .{ 0, 8 }, .{ 8, 1024 }, .{ 1024, 7 } }) |range| {
        testPe(&bytes, true, range[0], range[1]);
        try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
    }
    testPe(&bytes, true, 1024, 8);
    std.mem.writeInt(u32, bytes[1024..1028], 0xffff_ffff, .little);
    try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
    testPe(&bytes, true, 1024, 8);
    std.mem.writeInt(u16, bytes[84..86], 112, .little); // Truncated optional directory.
    try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
}
test "certificate enumeration and limited footer search" {
    var bytes: [1040]u8 = undefined;
    testPe(&bytes, true, 1024, 16);
    std.mem.writeInt(u32, bytes[1032..1036], 8, .little);
    testFooter(&bytes, 1024);
    try std.testing.expect((try locate(TestReader{ .bytes = &bytes }, bytes.len)).image != null);
    // A non-zero separator, or eight zero bytes, cannot extend the search window.
    testPe(&bytes, true, 1024, 16);
    std.mem.writeInt(u32, bytes[1032..1036], 8, .little);
    testFooter(&bytes, 1022);
    bytes[1023] = 1;
    try std.testing.expect((try locate(TestReader{ .bytes = &bytes }, bytes.len)).image == null);
    testPe(&bytes, true, 1024, 16);
    std.mem.writeInt(u32, bytes[1032..1036], 8, .little);
    testFooter(&bytes, 1016);
    try std.testing.expect((try locate(TestReader{ .bytes = &bytes }, bytes.len)).image == null);
    // A table pointing into the saved payload is not a legacy signed base.
    testPe(&bytes, true, 512, 8);
    testFooter(&bytes, bytes.len);
    try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
    // Unexplained bytes after the table must not fall back to the plain CLI.
    testPe(&bytes, true, 1024, 8);
    try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
}

test "certificate cannot overlap headers or section raw data" {
    var bytes: [1032]u8 = undefined;
    for ([_]u32{ 384, 512, 632 }) |offset| {
        testPe(&bytes, true, offset, 8);
        try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
    }
    testPe(&bytes, true, 1024, 8);
    std.mem.writeInt(u32, bytes[148..152], 320, .little); // Header omits section table.
    try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
    testPe(&bytes, true, 1024, 8);
    std.mem.writeInt(u16, bytes[70..72], 0xffff, .little); // Table outside file.
    try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
    testPe(&bytes, true, 1024, 8);
    std.mem.writeInt(u32, bytes[344..348], 0xffff_ffff, .little); // Raw data outside file.
    try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
    testPe(&bytes, true, 1024, 8);
    std.mem.writeInt(u32, bytes[348..352], 256, .little); // Raw data inside header.
    try std.testing.expectError(error.InvalidImage, locate(TestReader{ .bytes = &bytes }, bytes.len));
}
