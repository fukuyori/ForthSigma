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
fn binary(b: defs.Builtin) bool {
    return switch (b) {
        .add, .sub, .mul, .equal, .not_equal, .less, .greater, .bit_and, .bit_or, .bit_xor, .lshift, .rshift => true,
        else => false,
    };
}
/// No mutation or count on rejection: checked() then owns the whole failing Op,
/// preserving partial pops, TUCK's pre-overflow swap and 2DUP's first push.
fn prepare(self: *forth.State, unit: *native.Unit, pc: u64) callconv(.c) u32 {
    if (comptime @import("build_options").native_code_proof) {
        if (unit.code.phase != .published or self.native_cache.?.session.resume_vm) self.native_proof.invalid_executions += 1;
    }
    const op = self.code[@intCast(pc)];
    const b = gen.builtinFor(self, op);
    const needs = requirements(op, b);
    if (self.data_depth < needs.required or self.data_stack.len - self.data_depth < needs.extra) return 0;
    if (b != null and !defs.isPrimitiveOp(op.kind) and self.output_error != null) return 0;
    if (op.kind == .do_loop and self.loop_depth == self.loop_stack.len) return 0;
    if (op.kind == .loop and (self.loop_depth == 0 or self.loop_stack[self.loop_depth - 1].mode != .normal)) return 0;
    if (b == .index or b == .index_2) {
        if (self.loop_depth < @as(usize, if (b == .index) 1 else 2)) return 0;
    }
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
// All operands are constants or the saved State slot. The caller has finished
// using RDX (depth) and RCX (loop/PC address) before installing SysV arguments.
fn arguments(e: *E, unit: *native.Unit, pc: u16) !void {
    try abi.emitStateArgument(e);
    try e.emitMov(abi.arg1, @intFromPtr(unit));
    try e.emitMov(abi.arg2, pc);
}
const observed_build = @import("builtin").is_test or @import("build_options").native_code_proof;
pub const Needs = struct {
    required: usize = 0,
    extra: usize = 0,
    loop_required: usize = 0,
    loop_extra: usize = 0,
    normal_top: bool = false,
};
pub fn loopRequirements(op: defs.Op, b: ?defs.Builtin) Needs {
    return .{
        .loop_required = if (b == .index_2) 2 else if (b == .index or op.kind == .loop) 1 else 0,
        .loop_extra = if (op.kind == .do_loop) 1 else 0,
        .normal_top = op.kind == .loop,
    };
}
// RCX holds the one-past-top loop frame, only on proved product edges.
fn loopAddress(e: *E, dst: x64.Register) !void {
    try e.emitLoad(dst, .r11, @offsetOf(forth.State, "loop_depth"));
    try e.emitMov(.rax, @sizeOf(defs.Loop));
    try e.emitMultiply(dst, .rax);
    try e.emitLoad(.r10, .r11, @offsetOf(forth.State, "loop_stack"));
    try e.emitBinary(0x01, dst, .r10);
}
pub fn guardLoops(e: *E, needs: Needs, slow: x64.Label) !void {
    if (needs.loop_required == 0 and needs.loop_extra == 0) return;
    try e.emitLoad(.r9, .r11, @offsetOf(forth.State, "loop_depth"));
    if (needs.loop_required != 0) try compare(e, .r9, needs.loop_required, 2, slow);
    if (needs.loop_extra != 0) {
        try e.emitLoad(.rax, .r11, @offsetOf(forth.State, "loop_stack") + @sizeOf(usize));
        try e.emitBinary(0x29, .rax, .r9);
        try compare(e, .rax, needs.loop_extra, 2, slow);
    }
    try loopAddress(e, .rcx);
    if (needs.normal_top) {
        try e.emitLoad8(.rax, .rcx, -@as(i32, @sizeOf(defs.Loop)) + @offsetOf(defs.Loop, "mode"));
        try compare(e, .rax, 0, 5, slow);
    }
}
pub fn requirements(op: defs.Op, b: ?defs.Builtin) Needs {
    if (op.kind == .literal or op.kind == .call or b == .index or b == .index_2) return .{ .extra = 1 };
    if (op.kind == .branch_zero) return .{ .required = 1 };
    if (op.kind == .do_loop) return .{ .required = 2 };
    const word = b orelse return .{};
    return .{
        .required = if (binary(word)) 2 else switch (word) {
            .swap, .over, .nip, .tuck, .two_dup, .two_drop => 2,
            .rot => 3,
            else => 1,
        },
        .extra = switch (word) {
            .dup, .over, .tuck => 1,
            .two_dup => 2,
            else => 0,
        },
    };
}
fn compare(e: *E, reg: x64.Register, value: usize, condition: u4, fallback: x64.Label) !void {
    try e.emitMov(.r10, value);
    try e.emitBinary(0x39, reg, .r10);
    try e.emitConditionalJump(condition, fallback);
}
pub fn writePc(e: *E, unit: *native.Unit, pc: u16) !void {
    // Cache and State addresses are stable for the lifetime of published units.
    _ = unit;
    try e.emitMov(.r10, pc);
    // RCX is the address of Session.running.pc, installed by emit().
    try e.emitStore16(.rcx, 0, .r10);
}
pub fn product(self: *const forth.State) bool {
    if (comptime @import("builtin").is_test) return self.native_product_bodies;
    return !observed_build;
}
pub fn direct(self: *const forth.State, op: defs.Op) bool {
    const b = gen.builtinFor(self, op);
    return gen.constantCall(self, op) or op.kind == .literal or switch (op.kind) {
        .branch, .branch_zero, .do_loop, .loop => true,
        else => b != null and b.? != .throw and gen.allowedBuiltin(b.?),
    };
}
pub fn delta(self: *const forth.State, op: defs.Op) i32 {
    if (gen.constantCall(self, op) or op.kind == .literal) return 1;
    if (op.kind == .branch_zero) return -1;
    if (op.kind == .do_loop) return -2;
    const b = gen.builtinFor(self, op) orelse return 0;
    if (binary(b)) return -1;
    return switch (b) {
        .dup, .over, .tuck, .index, .index_2 => 1,
        .two_dup => 2,
        .drop, .nip => -1,
        .two_drop => -2,
        else => 0,
    };
}
/// Only helper-free product edges may use the cached entry.
pub fn reload(e: *E) !void {
    try e.emitLoad(.r11, .rsp, abi.state_slot);
    try e.emitLoad(.rdx, .r11, @offsetOf(forth.State, "data_depth"));
    try stackAddress(e);
}
fn stackAddress(e: *E) !void {
    try e.emitLoad(.r8, .r11, @offsetOf(forth.State, "data_stack"));
    try e.emitMovRegister(.r10, .rdx);
    try e.emitBytes(&.{ 0x49, 0xc1, 0xe2, 3 });
    try e.emitBinary(0x01, .r8, .r10);
}
pub fn guard(e: *E, needs: Needs, slow: x64.Label) !void {
    if (needs.required != 0) try compare(e, .rdx, needs.required, 2, slow);
    if (needs.extra != 0) {
        try e.emitLoad(.r9, .r11, @offsetOf(forth.State, "data_stack") + @sizeOf(usize));
        try e.emitBinary(0x29, .r9, .rdx);
        try compare(e, .r9, needs.extra, 2, slow);
    }
}
pub fn emitCached(self: *const forth.State, e: *E, unit: *native.Unit, pc: u16, next_label: x64.Label, target: ?x64.Label) !bool {
    return emitMode(false, true, self, e, unit, pc, next_label, target);
}
pub fn emit(self: *const forth.State, e: *E, unit: *native.Unit, pc: u16, next_label: x64.Label, target: ?x64.Label) !bool {
    if (comptime @import("builtin").is_test) {
        if (self.native_product_bodies) return emitMode(false, false, self, e, unit, pc, next_label, target);
    }
    return emitMode(observed_build, false, self, e, unit, pc, next_label, target);
}
fn emitMode(comptime observed: bool, comptime cached: bool, self: *const forth.State, e: *E, unit: *native.Unit, pc: u16, next_label: x64.Label, target: ?x64.Label) !bool {
    const op = self.code[pc];
    const b = gen.builtinFor(self, op);
    if (b == .throw and (observed or cached)) return false;
    const control = switch (op.kind) {
        .branch, .branch_zero, .do_loop, .loop => true,
        else => false,
    };
    if (!gen.constantCall(self, op) and op.kind != .literal and !control and (b == null or !gen.allowedBuiltin(b.?))) return false;
    const fallback = try e.newLabel();
    const done = try e.newLabel();
    if (comptime observed) {
        try arguments(e, unit, pc);
        try e.emitCallHelper(@intFromPtr(&prepare));
        try e.emitBytes(&.{ 0x85, 0xc0 });
        try e.emitConditionalJump(4, fallback);
    }
    if (comptime !cached) {
        try e.emitLoad(.r11, .rsp, abi.state_slot);
        try e.emitLoad(.rdx, .r11, @offsetOf(forth.State, "data_depth"));
    }
    if (comptime !observed and !cached) {
        const needs = requirements(op, b);
        if (needs.required != 0) try compare(e, .rdx, needs.required, 2, fallback);
        if (needs.extra != 0) {
            try e.emitLoad(.r9, .r11, @offsetOf(forth.State, "data_stack") + @sizeOf(usize));
            try e.emitBinary(0x29, .r9, .rdx);
            try compare(e, .r9, needs.extra, 2, fallback);
        }
    }
    if (!cached and (control or b == .index or b == .index_2)) {
        try e.emitLoad(.r9, .r11, @offsetOf(forth.State, "loop_depth"));
        if (op.kind == .do_loop) {
            try e.emitLoad(.rax, .r11, @offsetOf(forth.State, "loop_stack") + @sizeOf(usize));
            try e.emitBinary(0x39, .r9, .rax);
            try e.emitConditionalJump(3, fallback);
        } else if (op.kind == .loop or b == .index or b == .index_2) {
            try compare(e, .r9, if (b == .index_2) 2 else 1, 2, fallback);
        }
        try e.emitMov(.rax, @sizeOf(defs.Loop));
        try e.emitMultiply(.r9, .rax);
        try e.emitLoad(.r10, .r11, @offsetOf(forth.State, "loop_stack"));
        try e.emitBinary(0x01, .r9, .r10); // one-past top frame
        if (op.kind == .loop) {
            try e.emitLoad8(.rax, .r9, -@as(i32, @sizeOf(defs.Loop)) + @offsetOf(defs.Loop, "mode"));
            try compare(e, .rax, 0, 5, fallback);
        }
    }
    if (comptime observed) {
        try e.emitMov(.rcx, @intFromPtr(&self.native_cache.?.session.running.pc));
        try writePc(e, unit, pc + 1);
    }
    if (b != null and !defs.isPrimitiveOp(op.kind) and defs.debug_enabled) {
        try e.emitMov(.r10, pc + 1);
        try e.emitStore16(.r11, @offsetOf(forth.State, "outer_pc"), .r10);
    }
    if (comptime !cached) try stackAddress(e);
    if (gen.constantCall(self, op)) {
        // State.words is an inline array: load the current value relative to State.
        try e.emitLoad(.rax, .r11, @intCast(@offsetOf(forth.State, "words") + @as(usize, @intCast(op.value)) * @sizeOf(defs.Word) + @offsetOf(defs.Word, "value")));
        try e.emitStore(.r8, 0, .rax);
        try depth(e, 1);
    } else if (op.kind == .literal) try emitLiteral(e, op.value) else if (op.kind == .do_loop) try emitDo(e, op, if (cached) .rcx else .r9) else if (op.kind == .loop) {
        try emitLoop(observed, e, unit, op, target.?, next_label, if (cached) .rcx else .r9);
    } else if (op.kind == .branch or op.kind == .branch_zero) {
        try emitBranch(observed, e, unit, op, target.?, next_label);
    } else if (b == .throw) {
        // The common zero case needs no helper. Leave nonzero unconsumed so
        // the checked error path preserves output_error and THROW precedence.
        try e.emitLoad(.rax, .r8, -8);
        try compare(e, .rax, 0, 5, fallback);
        try depth(e, -1);
    } else if (b == .index or b == .index_2) try emitIndex(e, b.?, if (cached) .rcx else .r9) else if (stackBuiltin(b.?)) try emitStack(e, b.?) else {
        // CL is the x86 variable shift count; preserve the frame address.
        if (cached and (b == .lshift or b == .rshift)) try e.emitMovRegister(.r10, .rcx);
        try emitInteger(e, b.?);
        if (cached and (b == .lshift or b == .rshift)) try e.emitMovRegister(.rcx, .r10);
    }
    if (comptime cached) {
        // Bodies use the old top throughout an Op. Advance only after its last access.
        const bytes = delta(self, op) * 8;
        if (bytes != 0 and op.kind != .branch_zero) try e.emitBytes(&.{ 0x49, 0x83, if (bytes < 0) @as(u8, 0xe8) else 0xc0, @intCast(@abs(bytes)) });
    }
    if (comptime cached) {
        // Normal non-control Ops fall through. Slow copies and helpers live
        // after the word's terminal/host exit and are emitted by compileLevel.
        try e.bind(fallback);
        try e.bind(done);
        return true;
    }
    if (op.kind != .branch and op.kind != .branch_zero and op.kind != .loop) try success(observed, e, next_label);
    try e.emitJump(done);
    try e.bind(fallback);
    try arguments(e, unit, pc);
    try e.emitCallHelper(@intFromPtr(helpers.helperFor(self, op)));
    try e.bind(done);
    return true;
}
fn success(comptime observed: bool, e: *E, label: x64.Label) !void {
    if (comptime observed) {
        try abi.emitStateArgument(e);
        try e.emitCallHelper(@intFromPtr(&finished));
    }
    try e.emitJump(label);
}
pub fn emitBranch(comptime observed: bool, e: *E, unit: *native.Unit, op: defs.Op, target: x64.Label, next_label: x64.Label) !void {
    if (op.kind == .branch_zero) {
        try e.emitLoad(.rax, .r8, -8);
        try depth(e, -1);
        try e.emitBytes(&.{ 0x48, 0x85, 0xc0 });
        const taken = try e.newLabel();
        try e.emitConditionalJump(4, taken);
        try success(observed, e, next_label);
        try e.bind(taken);
    }
    if (comptime observed) try writePc(e, unit, @intCast(op.value));
    try success(observed, e, target);
}
pub fn emitDo(e: *E, op: defs.Op, frame: x64.Register) !void {
    try e.emitLoad(.rax, .r8, -8);
    try depth(e, -1);
    try e.emitStore(frame, @offsetOf(defs.Loop, "index"), .rax);
    try e.emitLoad(.rax, .r8, -16);
    try depth(e, -1);
    try e.emitStore(frame, @offsetOf(defs.Loop, "limit"), .rax);
    try e.emitMov(.rax, @intCast(op.value));
    try e.emitStore16(frame, @offsetOf(defs.Loop, "exit_pc"), .rax);
    try e.emitMov(.rax, 0);
    try e.emitStore8(frame, @offsetOf(defs.Loop, "leave_keeps_frame"), .rax);
    try e.emitStore8(frame, @offsetOf(defs.Loop, "mode"), .rax);
    try e.emitMov(.rax, 1);
    try e.emitStore(frame, @offsetOf(defs.Loop, "stride"), .rax);
    try e.emitLoad(.rax, .r11, @offsetOf(forth.State, "loop_depth"));
    try e.emitBytes(&.{ 0x48, 0x83, 0xc0, 1 });
    try e.emitStore(.r11, @offsetOf(forth.State, "loop_depth"), .rax);
}
pub fn emitLoop(comptime observed: bool, e: *E, unit: *native.Unit, op: defs.Op, target: x64.Label, next_label: x64.Label, frame: x64.Register) !void {
    const base = -@as(i32, @sizeOf(defs.Loop));
    try e.emitLoad(.rax, frame, base + @offsetOf(defs.Loop, "index"));
    try e.emitBytes(&.{ 0x48, 0x83, 0xc0, 1 });
    try e.emitStore(frame, base + @offsetOf(defs.Loop, "index"), .rax);
    try e.emitLoad(.r10, frame, base + @offsetOf(defs.Loop, "limit"));
    try e.emitBinary(0x39, .rax, .r10);
    const repeat = try e.newLabel();
    try e.emitConditionalJump(5, repeat);
    try e.emitLoad(.rax, .r11, @offsetOf(forth.State, "loop_depth"));
    try e.emitBytes(&.{ 0x48, 0x83, 0xe8, 1 });
    try e.emitStore(.r11, @offsetOf(forth.State, "loop_depth"), .rax);
    try success(observed, e, next_label);
    try e.bind(repeat);
    if (comptime observed) try writePc(e, unit, @intCast(op.value));
    try success(observed, e, target);
}
pub fn emitIndex(e: *E, b: defs.Builtin, frame: x64.Register) !void {
    try e.emitLoad(.rax, frame, -@as(i32, @sizeOf(defs.Loop)) * @as(i32, if (b == .index) 1 else 2) + @offsetOf(defs.Loop, "index"));
    try e.emitStore(.r8, 0, .rax);
    try depth(e, 1);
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
