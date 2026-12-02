//! x86_64 fixed host frame. Internal colon entries never change RSP.
const x64 = @import("native_x64.zig");
const types = @import("native_types.zig");
// Only C helper boundaries use these registers; L1 scratch registers stay fixed.
pub const sysv = @import("builtin").os.tag == .linux;
pub const arg0: x64.Register = if (sysv) .rdi else .rcx;
pub const arg1: x64.Register = if (sysv) .rsi else .rdx;
pub const arg2: x64.Register = if (sysv) .rdx else .r8;
pub const arg3: x64.Register = if (sysv) .rcx else .r9;
pub const frame_size = 56;
pub const state_slot = 32;
pub const result_slot = 40;
pub const prologue_size = 4;
pub const internal_entry = 12;

/// Every unit starts with this prefix; cross-unit jumps skip it. This makes
/// its internal body describe the same active frame even after a D22 jump.
pub fn emitHostEntry(encoder: *x64.Encoder) x64.Error!void {
    if (encoder.len != 0) return error.InvalidLabel;
    if (encoder.buffer.len < internal_entry) return error.NoSpace;
    try encoder.emitBytes(&.{ 0x48, 0x83, 0xec, frame_size });
    try encoder.emitStore(.rsp, state_slot, arg0);
}

pub fn emitStateArgument(encoder: *x64.Encoder) x64.Error!void {
    try encoder.emitLoad(arg0, .rsp, state_slot);
}

pub fn emitHostExit(encoder: *x64.Encoder) x64.Error!void {
    try encoder.emitBytes(&.{ 0x48, 0x83, 0xc4, frame_size, 0xc3 });
}

/// Code must already be resolved. Metadata follows code, DWORD-aligned.
/// Linux retains these bytes for the shared layout validation but its backend
/// never registers them as unwind information.
/// One ALLOC_SMALL operation exactly matches sub rsp,56 at offset four.
pub fn emitUnwind(encoder: *x64.Encoder) x64.Error!types.RuntimeFunction {
    const code_len = encoder.len;
    if (code_len < internal_entry or code_len > 0xfffffff0) return error.DisplacementOverflow;
    const padding = (4 - code_len % 4) % 4;
    if (encoder.buffer.len - encoder.len < padding + 8) return error.NoSpace;
    for (0..padding) |_| try encoder.emitBytes(&.{0});
    const offset = encoder.len;
    try encoder.emitBytes(&.{ 1, prologue_size, 1, 0, prologue_size, 0x62, 0, 0 });
    return .{ .begin = 0, .end = @intCast(code_len), .unwind = @intCast(offset) };
}
