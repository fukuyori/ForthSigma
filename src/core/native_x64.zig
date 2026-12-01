//! Small, buffer-backed x86_64 encoder. No allocation, execution, or VM dependency.
const std = @import("std");
const types = @import("native_types.zig");
pub const Label = types.Label;
pub const Relocation = types.Relocation;
pub const Error = error{ NoSpace, InvalidLabel, AlreadyBound, UnresolvedLabel, DisplacementOverflow, InvalidRegister };
pub const Register = enum(u4) { rax, rcx, rdx, rbx, rsp, rbp, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15 };

pub fn relativeDisplacement(next: usize, target: usize) Error!i32 {
    return std.math.cast(i32, @as(i128, target) - @as(i128, next)) orelse error.DisplacementOverflow;
}

pub const Encoder = struct {
    buffer: []u8,
    labels: []?usize,
    relocations: []Relocation,
    len: usize = 0,
    label_count: usize = 0,
    relocation_count: usize = 0,

    pub fn emitBytes(self: *@This(), bytes: []const u8) Error!void {
        if (bytes.len > self.buffer.len - self.len) return error.NoSpace;
        @memcpy(self.buffer[self.len..][0..bytes.len], bytes);
        self.len += bytes.len;
    }

    pub fn newLabel(self: *@This()) Error!Label {
        if (self.label_count == self.labels.len) return error.NoSpace;
        const label: Label = .{ .index = self.label_count };
        self.labels[self.label_count] = null;
        self.label_count += 1;
        return label;
    }

    pub fn bind(self: *@This(), label: Label) Error!void {
        if (label.index >= self.label_count) return error.InvalidLabel;
        if (self.labels[label.index] != null) return error.AlreadyBound;
        self.labels[label.index] = self.len;
    }

    fn rex(reg: Register, base: Register) u8 {
        return 0x48 | (if (@backingInt(reg) >= 8) @as(u8, 4) else 0) | (if (@backingInt(base) >= 8) @as(u8, 1) else 0);
    }
    fn low(reg: Register) u8 {
        return @as(u8, @backingInt(reg)) & 7;
    }

    /// Always use imm64, avoiding sign-extension and immediate-width ambiguity.
    pub fn emitMov(self: *@This(), dst: Register, value: u64) Error!void {
        var bytes: [10]u8 = undefined;
        bytes[0] = rex(.rax, dst);
        bytes[1] = 0xb8 + low(dst);
        std.mem.writeInt(u64, bytes[2..10], value, .little);
        try self.emitBytes(&bytes);
    }

    pub fn emitMovRegister(self: *@This(), dst: Register, src: Register) Error!void {
        try self.emitBytes(&.{ rex(src, dst), 0x89, 0xc0 | (low(src) << 3) | low(dst) });
    }

    fn memory(self: *@This(), opcode: u8, reg: Register, base: Register, displacement: i32) Error!void {
        // Uniform disp32 also handles RBP/R13 with displacement zero.
        var bytes: [8]u8 = undefined;
        bytes[0] = rex(reg, base);
        bytes[1] = opcode;
        bytes[2] = 0x80 | (low(reg) << 3) | low(base);
        const sib = low(base) == 4;
        const start: usize = if (sib) 4 else 3;
        if (sib) bytes[3] = 0x24;
        std.mem.writeInt(i32, bytes[start..][0..4], displacement, .little);
        try self.emitBytes(bytes[0 .. start + 4]);
    }

    pub fn emitLoad(self: *@This(), dst: Register, base: Register, displacement: i32) Error!void {
        try self.memory(0x8b, dst, base, displacement);
    }
    pub fn emitStore(self: *@This(), base: Register, displacement: i32, src: Register) Error!void {
        try self.memory(0x89, src, base, displacement);
    }

    /// Exact-width stores for VM's u16 PCs and byte-sized flags.
    pub fn emitStore16(self: *@This(), base: Register, displacement: i32, src: Register) Error!void {
        try self.emitBytes(&.{0x66});
        const start = self.len;
        try self.memory(0x89, src, base, displacement);
        self.buffer[start] &= ~@as(u8, 8);
    }
    pub fn emitStore8(self: *@This(), base: Register, displacement: i32, src: Register) Error!void {
        const start = self.len;
        try self.memory(0x88, src, base, displacement);
        self.buffer[start] &= ~@as(u8, 8);
    }
    pub fn emitLoad8(self: *@This(), dst: Register, base: Register, displacement: i32) Error!void {
        try self.emitMov(dst, 0);
        const start = self.len;
        try self.memory(0x8a, dst, base, displacement);
        self.buffer[start] &= ~@as(u8, 8);
    }

    /// Clobbers RAX and all ABI-volatile registers. The caller reloads State.
    pub fn emitCallHelper(self: *@This(), address: u64) Error!void {
        if (self.buffer.len - self.len < 12) return error.NoSpace;
        try self.emitMov(.rax, address);
        try self.emitBytes(&.{ 0xff, 0xd0 });
    }

    pub fn emitJump(self: *@This(), target: Label) Error!void {
        if (target.index >= self.label_count) return error.InvalidLabel;
        if (self.relocation_count == self.relocations.len or self.buffer.len - self.len < 5) return error.NoSpace;
        self.relocations[self.relocation_count] = .{ .displacement = self.len + 1, .target = target };
        self.relocation_count += 1;
        try self.emitBytes(&.{ 0xe9, 0, 0, 0, 0 });
    }

    /// Absolute D22 jump, clobbering R11 without pushing a host return address.
    /// Avoid FF /4 mod=00: Windows treats it as an epilogue tail jump and
    /// would skip the active fixed-frame allocation during VirtualUnwind.
    pub fn emitJumpAbsolute(self: *@This(), address: u64) Error!void {
        if (self.buffer.len - self.len < 13) return error.NoSpace;
        try self.emitMov(.r11, address);
        try self.emitJumpRegister(.r11);
    }

    pub fn emitJumpRegister(self: *@This(), reg: Register) Error!void {
        if (reg == .rsp) return error.InvalidRegister;
        if (@backingInt(reg) >= 8) {
            try self.emitBytes(&.{ 0x41, 0xff, 0xe0 | low(reg) });
        } else try self.emitBytes(&.{ 0xff, 0xe0 | low(reg) });
    }

    pub fn emitBinary(self: *@This(), opcode: u8, dst: Register, src: Register) Error!void {
        try self.emitBytes(&.{ rex(src, dst), opcode, 0xc0 | (low(src) << 3) | low(dst) });
    }
    pub fn emitMultiply(self: *@This(), dst: Register, src: Register) Error!void {
        try self.emitBytes(&.{ rex(dst, src), 0x0f, 0xaf, 0xc0 | (low(dst) << 3) | low(src) });
    }
    pub fn emitConditionalJump(self: *@This(), condition: u4, target: Label) Error!void {
        if (target.index >= self.label_count) return error.InvalidLabel;
        if (self.relocation_count == self.relocations.len or self.buffer.len - self.len < 6) return error.NoSpace;
        self.relocations[self.relocation_count] = .{ .displacement = self.len + 2, .target = target };
        self.relocation_count += 1;
        try self.emitBytes(&.{ 0x0f, 0x80 + @as(u8, condition), 0, 0, 0, 0 });
    }

    /// Validate everything before patching; failed resolution changes no bytes.
    pub fn finish(self: *@This()) Error![]const u8 {
        for (self.labels[0..self.label_count]) |label| if (label == null) return error.UnresolvedLabel;
        for (self.relocations[0..self.relocation_count]) |rel| {
            _ = try relativeDisplacement(rel.displacement + 4, self.labels[rel.target.index].?);
        }
        for (self.relocations[0..self.relocation_count]) |rel| {
            const displacement = try relativeDisplacement(rel.displacement + 4, self.labels[rel.target.index].?);
            std.mem.writeInt(i32, self.buffer[rel.displacement..][0..4], displacement, .little);
        }
        return self.buffer[0..self.len];
    }
};
