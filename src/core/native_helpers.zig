//! Checked L0 operations. Only integer statuses cross the C ABI.
const forth = @import("../forth.zig");
const defs = @import("defs.zig");
const gen = @import("native_codegen.zig");
const native = @import("native_code.zig");
pub const next: u32 = 0;
pub const complete: u32 = 1;
pub const failure: u32 = 2;
pub const Helper = *const fn (*forth.State, *native.Unit, u64) callconv(.c) u32;

pub fn helperFor(self: *const forth.State, op: defs.Op) Helper {
    if (gen.builtinFor(self, op)) |b| return switch (b) {
        .dup, .drop, .swap, .over, .rot, .nip, .tuck, .two_dup, .two_drop => &stepStack,
        .index, .index_2 => &stepLoop,
        else => &stepInteger,
    };
    return switch (op.kind) {
        .literal => &stepLiteral,
        .branch, .branch_zero, .exit => &stepBranch,
        .do_loop, .loop => &stepLoop,
        else => unreachable,
    };
}

// Publish the next PC before even a failing pop. Existing checked semantics
// update State depths after each consumption and preserve unused-slot writes.
fn checked(self: *forth.State, unit: *native.Unit, pc: u64) u32 {
    const session = &self.native_cache.?.session;
    stdAssert(session.active and session.serial == unit.code.serial);
    session.running.pc = @intCast(pc + 1);
    if (comptime @import("builtin").is_test) {
        if (self.native_test_observer) |observe| observe(self, self.native_test_context.?, false);
    }
    defer if (comptime @import("builtin").is_test) {
        if (self.native_test_observer) |observe| observe(self, self.native_test_context.?, true);
    };
    const op = self.code[@intCast(pc)];
    if (comptime @import("build_options").native_code_proof) {
        self.native_proof.l0[@backingInt(op.kind)] += 1;
    }
    const done = gen.perform(self, &session.running, op) catch |err| {
        session.pending_error = err;
        if (defs.debug_enabled) self.failed_pc = session.running.pc;
        return failure;
    };
    return if (done) complete else next;
}
const stdAssert = @import("std").debug.assert;
pub fn stepLiteral(self: *forth.State, unit: *native.Unit, pc: u64) callconv(.c) u32 {
    return checked(self, unit, pc);
}
pub fn stepStack(self: *forth.State, unit: *native.Unit, pc: u64) callconv(.c) u32 {
    return checked(self, unit, pc);
}
pub fn stepInteger(self: *forth.State, unit: *native.Unit, pc: u64) callconv(.c) u32 {
    return checked(self, unit, pc);
}
pub fn stepBranch(self: *forth.State, unit: *native.Unit, pc: u64) callconv(.c) u32 {
    return checked(self, unit, pc);
}
pub fn stepLoop(self: *forth.State, unit: *native.Unit, pc: u64) callconv(.c) u32 {
    return checked(self, unit, pc);
}
