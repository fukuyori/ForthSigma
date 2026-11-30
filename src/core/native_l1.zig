//! L1 operation bodies. Guards and bookkeeping never execute an Op; rejected
//! preconditions fall back before mutation to the checked L0 implementation.
const std = @import("std");
const forth = @import("../forth.zig");
const defs = @import("defs.zig");
const native = @import("native_code.zig");
const gen = @import("native_codegen.zig");
const helpers = @import("native_helpers.zig");
const x64 = @import("native_x64.zig");
const abi = @import("native_abi.zig");
const E = x64.Encoder;

fn stackBuiltin(b: defs.Builtin) bool {
    return switch (b) {
        .dup, .drop, .swap, .over, .rot, .nip, .tuck, .two_dup, .two_drop => true,
        else => false,
    };
}
fn integerBuiltin(b: defs.Builtin) bool {
    return gen.allowedBuiltin(b) and !stackBuiltin(b) and b != .index and b != .index_2;
}
fn binary(b: defs.Builtin) bool {
    return switch (b) {
        .add, .sub, .mul, .equal, .not_equal, .less, .greater, .bit_and, .bit_or, .bit_xor, .lshift, .rshift => true,
        else => false,
    };
}
/// No mutation or count on rejection: checked() then owns the whole failing Op,
/// preserving partial pops, TUCK's pre-overflow swap and 2DUP's first push.
fn prepare(self: *forth.State, unit: *native.Unit, pc: u64) callconv(.c) u32 {
    const op = self.code[@intCast(pc)];
    const b = gen.builtinFor(self, op);
    var required: usize = 0;
    var extra: usize = 0;
    if (op.kind == .literal) {
        extra = 1;
    } else {
        const builtin = b.?;
        required = if (binary(builtin)) 2 else switch (builtin) {
            .swap, .over, .nip, .tuck, .two_dup, .two_drop => 2,
            .rot => 3,
            else => 1,
        };
        extra = switch (builtin) {
            .dup, .over, .tuck => 1,
            .two_dup => 2,
            else => 0,
        };
        if (!defs.isPrimitiveOp(op.kind) and self.output_error != null) return 0;
    }
    if (self.data_depth < required or self.data_stack.len - self.data_depth < extra) return 0;
    const session = &self.native_cache.?.session;
    std.debug.assert(session.active and session.unit == unit);
    session.running.pc = @intCast(pc + 1);
    if (b != null and !defs.isPrimitiveOp(op.kind) and defs.debug_enabled) self.outer_pc = session.running.pc;
    if (comptime @import("builtin").is_test) {
        if (self.native_test_observer) |observe| observe(self, self.native_test_context.?, false);
    }
    if (comptime @import("build_options").native_code_proof) self.native_proof.l1[@backingInt(op.kind)] += 1;
    return 1;
}
fn finished(self: *forth.State) callconv(.c) u32 {
    if (comptime @import("builtin").is_test) {
        if (self.native_test_observer) |observe| observe(self, self.native_test_context.?, true);
    }
    return helpers.next;
}
fn arguments(e: *E, unit: *native.Unit, pc: u16) !void {
    try abi.emitStateArgument(e);
    try e.emitMov(.rdx, @intFromPtr(unit));
    try e.emitMov(.r8, pc);
}
pub fn emit(self: *const forth.State, e: *E, unit: *native.Unit, pc: u16) !bool {
    const op = self.code[pc];
    const b = gen.builtinFor(self, op);
    if (op.kind != .literal and (b == null or (!stackBuiltin(b.?) and !integerBuiltin(b.?)))) return false;
    const fallback = try e.newLabel();
    const done = try e.newLabel();
    try arguments(e, unit, pc);
    try e.emitCallHelper(@intFromPtr(&prepare));
    try e.emitBytes(&.{ 0x85, 0xc0 });
    try e.emitConditionalJump(4, fallback);
    // No values survive a helper. Reload the State and its stack for this Op.
    try e.emitLoad(.r11, .rsp, abi.state_slot);
    try e.emitLoad(.rdx, .r11, @offsetOf(forth.State, "data_depth"));
    try e.emitLoad(.r8, .r11, @offsetOf(forth.State, "data_stack"));
    try e.emitMovRegister(.r10, .rdx);
    try e.emitBytes(&.{ 0x49, 0xc1, 0xe2, 3 }); // shl r10,3
    try e.emitBinary(0x01, .r8, .r10); // r8 = stack.ptr + original_depth*8
    if (op.kind == .literal) {
        try emitLiteral(e, op.value);
    } else if (stackBuiltin(b.?)) {
        try emitStack(e, b.?);
    } else try emitInteger(e, b.?);
    if (comptime @import("builtin").is_test) {
        try abi.emitStateArgument(e);
        try e.emitCallHelper(@intFromPtr(&finished));
    } else try e.emitMov(.rax, helpers.next);
    try e.emitJump(done);
    try e.bind(fallback);
    try arguments(e, unit, pc);
    try e.emitCallHelper(@intFromPtr(helpers.helperFor(self, op)));
    try e.bind(done);
    return true;
}
fn depth(e: *E, change: i8) !void {
    if (change < 0) {
        try e.emitBytes(&.{ 0x48, 0x83, 0xea, @intCast(-change) });
    } else try e.emitBytes(&.{ 0x48, 0x83, 0xc2, @intCast(change) });
    try e.emitStore(.r11, @offsetOf(forth.State, "data_depth"), .rdx);
}
pub fn emitLiteral(e: *E, value: forth.Cell) !void {
    try e.emitMov(.rax, @bitCast(value));
    try e.emitStore(.r8, 0, .rax);
    try depth(e, 1);
}
pub fn emitStack(e: *E, b: defs.Builtin) !void {
    switch (b) {
        .drop => try depth(e, -1),
        .two_drop => try depth(e, -2),
        .dup, .over => {
            try e.emitLoad(.rax, .r8, if (b == .dup) -8 else -16);
            try e.emitStore(.r8, 0, .rax);
            try depth(e, 1);
        },
        .nip => {
            try e.emitLoad(.rax, .r8, -8);
            try depth(e, -1);
            try depth(e, -1);
            try e.emitStore(.r8, -16, .rax);
            try depth(e, 1);
        },
        .swap, .tuck => {
            try e.emitLoad(.rax, .r8, -16);
            try e.emitLoad(.r9, .r8, -8);
            try e.emitStore(.r8, -16, .r9);
            try e.emitStore(.r8, -8, .rax);
            if (b == .tuck) {
                try e.emitStore(.r8, 0, .r9);
                try depth(e, 1);
            }
        },
        .rot => {
            try e.emitLoad(.rax, .r8, -24);
            try e.emitLoad(.r9, .r8, -16);
            try e.emitLoad(.r10, .r8, -8);
            try e.emitStore(.r8, -24, .r9);
            try e.emitStore(.r8, -16, .r10);
            try e.emitStore(.r8, -8, .rax);
        },
        .two_dup => {
            try e.emitLoad(.rax, .r8, -16);
            try e.emitLoad(.r9, .r8, -8);
            try e.emitStore(.r8, 0, .rax);
            try depth(e, 1);
            try e.emitStore(.r8, 8, .r9);
            try depth(e, 1);
        },
        else => unreachable,
    }
}
fn truth(e: *E, condition: u8) !void {
    try e.emitBytes(&.{ 0x0f, condition, 0xc0, 0x0f, 0xb6, 0xc0, 0x48, 0xf7, 0xd8 });
}
pub fn emitInteger(e: *E, b: defs.Builtin) !void {
    const two = binary(b);
    try e.emitLoad(.rax, .r8, if (two) -16 else -8);
    if (two) try e.emitLoad(.r9, .r8, -8);
    try depth(e, -1);
    if (two) try depth(e, -1);
    switch (b) {
        .add, .sub, .bit_and, .bit_or, .bit_xor => try e.emitBinary(switch (b) {
            .add => 0x01,
            .sub => 0x29,
            .bit_and => 0x21,
            .bit_or => 0x09,
            .bit_xor => 0x31,
            else => unreachable,
        }, .rax, .r9),
        .mul => try e.emitMultiply(.rax, .r9),
        .equal, .not_equal, .less, .greater => {
            try e.emitBinary(0x39, .rax, .r9);
            try truth(e, switch (b) {
                .equal => 0x94,
                .not_equal => 0x95,
                .less => 0x9c,
                .greater => 0x9f,
                else => unreachable,
            });
        },
        .zero_equal, .zero_less => {
            try e.emitBytes(&.{ 0x48, 0x85, 0xc0 });
            try truth(e, if (b == .zero_equal) 0x94 else 0x98);
        },
        .negate => try e.emitBytes(&.{ 0x48, 0xf7, 0xd8 }),
        .bit_complement => try e.emitBytes(&.{ 0x48, 0xf7, 0xd0 }),
        .one_plus, .one_minus, .cell_plus => {
            try e.emitBytes(&.{ 0x48, 0x83, if (b == .one_minus) @as(u8, 0xe8) else 0xc0, if (b == .cell_plus) @as(u8, 8) else 1 });
        },
        .cells, .two_star => try e.emitBytes(&.{ 0x48, 0xc1, 0xe0, if (b == .cells) @as(u8, 3) else 1 }),
        .two_slash => try e.emitBytes(&.{ 0x48, 0xd1, 0xf8 }),
        .lshift, .rshift => {
            // Unsigned b >= 64 includes negative signed counts. Do not rely
            // on the hardware masking counts modulo 64.
            try e.emitBytes(&.{ 0x49, 0x83, 0xf9, 64, 0x73, 8, 0x4c, 0x89, 0xc9, 0x48, 0xd3, if (b == .lshift) @as(u8, 0xe0) else 0xe8, 0xeb, 2, 0x31, 0xc0 });
        },
        else => unreachable,
    }
    try e.emitStore(.r8, if (two) -16 else -8, .rax);
    try depth(e, 1);
}
