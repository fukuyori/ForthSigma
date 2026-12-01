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
    if (gen.constantCall(self, op)) return &stepLiteral;
    if (gen.builtinFor(self, op)) |b| return switch (b) {
        .dup, .drop, .swap, .over, .rot, .nip, .tuck, .two_dup, .two_drop => &stepStack,
        .index, .index_2 => &stepLoop,
        else => &stepInteger,
    };
    return switch (op.kind) {
        .call, .call_colon => &enterColon,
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
    if (!gen.constantCall(self, op) and (op.kind == .call or op.kind == .call_colon)) {
        const cache = self.native_cache.?;
        const target = unit.targets[@as(usize, @intCast(pc)) - unit.map.start_pc];
        cache.continuations[self.frame_depth - 1] = .{ .serial = unit.code.serial, .offset = unit.map.entry(@intCast(pc + 1)).?, .unit = unit };
        if (target orelse if (op.value == unit.code.word_id) unit else null) |callee| {
            callee.code.references += 1;
            session.unit = callee;
            session.serial = callee.code.serial;
        } else {
            unit.code.references += 1;
            session.vm_callee = true;
        }
    }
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

pub fn enterColon(self: *forth.State, unit: *native.Unit, pc: u64) callconv(.c) u32 {
    return checked(self, unit, pc);
}
/// All native returns share the VM frame restoration rules. The sidecar is
/// copied first because returnToCaller invalidates the consumed VM slot.
pub fn leaveColon(self: *forth.State) usize {
    const cache = self.native_cache.?;
    const session = &cache.session;
    if (self.frame_depth == session.entry_frames) return session.exit_address;
    const continuation = cache.continuations[self.frame_depth - 1];
    const caller = continuation.unit.?;
    stdAssert(caller.code.serial == continuation.serial);
    const current = session.unit.?;
    const returned = self.returnToCaller(&session.running, session.entry_frames) catch |err| {
        // returnToCaller already consumed the frame, including on a failed
        // CATCH result push. Transfer the execution root before leaving.
        session.unit = caller;
        session.serial = continuation.serial;
        current.code.references -= 1;
        session.pending_error = err;
        if (defs.debug_enabled) self.failed_pc = session.running.pc;
        return session.exit_address;
    };
    stdAssert(returned);
    session.unit = caller;
    session.serial = continuation.serial;
    current.code.references -= 1;
    return @intFromPtr(caller.code.memory.?.ptr) + continuation.offset;
}
