const std = @import("std");
const t = std.testing;
const x = @import("../core/native_x64.zig");
const abi = @import("../core/native_abi.zig");
const types = @import("../core/native_types.zig");
const memory = @import("../core/native_memory.zig");
const windows = @import("../core/native_windows.zig");

extern "kernel32" fn GetEnvironmentVariableA([*:0]const u8, [*]u8, u32) callconv(.winapi) u32;

// Opt-in artifacts contain the exact bytes compared or executed by these tests.
fn dump(path: []const u8, bytes: []const u8) !void {
    if (comptime !windows.supported) return;
    var enabled: [2]u8 = undefined;
    if (GetEnvironmentVariableA("SIGMA_NATIVE_TEST_DUMP", &enabled, enabled.len) != 1 or enabled[0] != '1') return;
    try std.Io.Dir.cwd().writeFile(std.Io.Threaded.global_single_threaded.io(), .{ .sub_path = path, .data = bytes });
}

const Fixture = struct {
    bytes: [1024]u8 = undefined,
    labels: [16]?usize = undefined,
    relocations: [16]x.Relocation = undefined,
    fn encoder(self: *@This()) x.Encoder {
        return .{ .buffer = &self.bytes, .labels = &self.labels, .relocations = &self.relocations };
    }
};

test "native x64 immediate register memory and absolute jump bytes" {
    var f: Fixture = .{};
    var e = f.encoder();
    try e.emitMov(.rax, 0);
    try e.emitMov(.r15, std.math.maxInt(u64));
    try e.emitMov(.r8, 0x8000000000000000);
    try e.emitLoad(.r9, .r12, std.math.minInt(i32));
    try e.emitStore(.r13, std.math.maxInt(i32), .r10);
    try e.emitLoad(.rax, .rbp, 0);
    try e.emitMovRegister(.r11, .r8);
    try e.emitJumpRegister(.r11);
    try e.emitCallHelper(0x0123456789abcdef);
    try e.emitJumpAbsolute(0xfedcba9876543210);
    try t.expectEqualSlices(u8, &.{
        0x48, 0xb8, 0,    0,    0,    0,    0,    0,    0,    0,
        0x49, 0xbf, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
        0x49, 0xb8, 0,    0,    0,    0,    0,    0,    0,    0x80,
        0x4d, 0x8b, 0x8c, 0x24, 0,    0,    0,    0x80, 0x4d, 0x89,
        0x95, 0xff, 0xff, 0xff, 0x7f, 0x48, 0x8b, 0x85, 0,    0,
        0,    0,    0x4d, 0x89, 0xc3, 0x41, 0xff, 0xe3, 0x48, 0xb8,
        0xef, 0xcd, 0xab, 0x89, 0x67, 0x45, 0x23, 1,    0xff, 0xd0,
        0x49, 0xbb, 0x10, 0x32, 0x54, 0x76, 0x98, 0xba, 0xdc, 0xfe,
        0x41, 0xff, 0xe3,
    }, try e.finish());
    try dump(".work/1563/stage2-encoding.bin", e.buffer[0..e.len]);
    try t.expectEqual(@as(i32, 2147483647), try x.relativeDisplacement(0, 2147483647));
    try t.expectEqual(@as(i32, -2147483648), try x.relativeDisplacement(2147483648, 0));
    try t.expectError(error.DisplacementOverflow, x.relativeDisplacement(0, 2147483648));
    try t.expectError(error.DisplacementOverflow, x.relativeDisplacement(2147483649, 0));
    try t.expectError(error.DisplacementOverflow, x.relativeDisplacement(0, std.math.maxInt(usize)));
}

test "native x64 labels resolve both directions and reject incomplete code" {
    var f: Fixture = .{};
    var e = f.encoder();
    const start = try e.newLabel();
    const end = try e.newLabel();
    try e.bind(start);
    try e.emitJump(end);
    try e.emitJump(start);
    try t.expectError(error.UnresolvedLabel, e.finish());
    try t.expectEqualSlices(u8, &.{ 0xe9, 0, 0, 0, 0, 0xe9, 0, 0, 0, 0 }, e.buffer[0..e.len]);
    try e.bind(end);
    try t.expectEqualSlices(u8, &.{ 0xe9, 5, 0, 0, 0, 0xe9, 0xf6, 0xff, 0xff, 0xff }, try e.finish());
    try dump(".work/1563/stage2-labels.bin", e.buffer[0..e.len]);
    try t.expectError(error.AlreadyBound, e.bind(start));
    try t.expectError(error.InvalidLabel, e.emitJump(.{ .index = 2 }));
    try t.expectError(error.InvalidLabel, e.bind(.{ .index = 2 }));
    const unused = try e.newLabel();
    try t.expectError(error.UnresolvedLabel, e.finish());
    try e.bind(unused);
    _ = try e.finish();
}

test "native x64 capacity failures leave complete instructions and relocations" {
    var f: Fixture = .{};
    var e = f.encoder();
    e.buffer = e.buffer[0..9];
    try t.expectError(error.NoSpace, e.emitMov(.rax, 1));
    try t.expectError(error.NoSpace, e.emitCallHelper(1));
    try t.expectError(error.NoSpace, e.emitJumpAbsolute(1));
    try t.expectEqual(@as(usize, 0), e.len);
    const label = try e.newLabel();
    e.relocations = e.relocations[0..0];
    try t.expectError(error.NoSpace, e.emitJump(label));
    try t.expectEqual(@as(usize, 0), e.relocation_count);
    try t.expectEqual(@as(usize, 0), e.len);
    try t.expectError(error.InvalidRegister, e.emitJumpRegister(.rsp));
    e.labels = e.labels[0..1];
    try t.expectError(error.NoSpace, e.newLabel());
}

test "native fixed host frame and unwind bytes" {
    var f: Fixture = .{};
    var e = f.encoder();
    try abi.emitHostEntry(&e);
    try t.expectEqual(@as(usize, abi.internal_entry), e.len);
    try abi.emitStateArgument(&e);
    try abi.emitHostExit(&e);
    _ = try e.finish();
    const entry = try abi.emitUnwind(&e);
    try t.expectEqual(types.RuntimeFunction{ .begin = 0, .end = 25, .unwind = 28 }, entry);
    try t.expectEqualSlices(u8, &.{
        0x48, 0x83, 0xec,                         0x38,
        0x48, 0x89, if (abi.sysv) 0xbc else 0x8c, 0x24,
        0x20, 0,    0,                            0,
        0x48, 0x8b, if (abi.sysv) 0xbc else 0x8c, 0x24,
        0x20, 0,    0,                            0,
        0x48, 0x83, 0xc4,                         0x38,
        0xc3, 0,    0,                            0,
        1,    4,    1,                            0,
        4,    0x62, 0,                            0,
    }, e.buffer[0..e.len]);
}

// This surrogate is deliberately independent of the Forth State and Op types.
const Probe = extern struct {
    stack: [3]usize = @splat(0),
    continuation: usize = 0,
    calls: u64 = 0,
    failed: u64 = 0,
};

fn unwindAt(pc: usize, sp: usize, expected_ip: usize, expected_sp: usize) bool {
    const w = std.os.windows;
    var base: usize = 0;
    var history = std.mem.zeroes(w.UNWIND_HISTORY_TABLE);
    const entry = w.ntdll.RtlLookupFunctionEntry(pc, &base, &history) orelse return false;
    var context = std.mem.zeroes(w.CONTEXT);
    context.setIp(pc);
    context.setSp(sp);
    var handler: ?w.PVOID = null;
    var frame: usize = 0;
    _ = w.ntdll.RtlVirtualUnwind(0, base, pc, entry, &context, &handler, &frame, null);
    const restored = context.getRegs();
    if (restored.ip != expected_ip or restored.sp != expected_sp) std.debug.print("unwind mismatch offset={d} ip=0x{x}/0x{x} sp=0x{x}/0x{x}\n", .{ pc - base, restored.ip, expected_ip, restored.sp, expected_sp });
    return restored.ip == expected_ip and restored.sp == expected_sp;
}

noinline fn helper(probe: *Probe) callconv(.c) u64 {
    const sp = probe.stack[0];
    const expected_ip = @as(*const usize, @ptrFromInt(sp + abi.frame_size)).*;
    if (sp % 16 != 0) probe.failed += 1;
    if (comptime windows.supported) {
        if (!unwindAt(@returnAddress(), sp, expected_ip, sp + abi.frame_size + 8)) probe.failed += 1;
    }
    probe.calls += 1;
    return 42;
}

fn recordStack(e: *x.Encoder, index: usize) !void {
    try abi.emitStateArgument(e);
    try e.emitStore(abi.arg0, @intCast(index * 8), .rsp);
}

test "native helper round trip D22 page jumps and Windows VirtualUnwind" {
    if (comptime !memory.supported) return;
    var api: memory.backend.Api = .{};
    const page_size = try api.pageSize();
    var manager: memory.Native = .{ .api = .{}, .limit = page_size * 3 };
    var units: [3]types.CodeUnit = .{ .{}, .{}, .{} };
    defer for (&units) |*unit| {
        if (unit.memory != null) {
            manager.retire(unit);
            manager.release(unit) catch @panic("native test cleanup failed");
        }
    };
    for (&units) |*unit| manager.allocate(unit, 1024) catch |err| {
        if (err == error.Policy) return error.SkipZigTest;
        return err;
    };

    // Test-only leaf helper: use every shadow slot and destroy every volatile
    // integer register plus XMM0-XMM5. No product-side clobber wrapper exists.
    var scratch: Fixture = .{};
    var poison = scratch.encoder();
    poison.buffer = units[2].memory.?;
    try poison.emitMov(.rax, 0xa5a5a5a5a5a5a5a5);
    for ([_]i32{ 8, 16, 24, 32 }) |offset| try poison.emitStore(.rsp, offset, .rax);
    for ([_]x.Register{ .rcx, .rdx, .r8, .r9, .r10, .r11 }) |reg| try poison.emitMov(reg, 0);
    if (comptime abi.sysv) {
        try poison.emitMov(.rsi, 0);
        try poison.emitMov(.rdi, 0);
    }
    for (0..6) |reg| try poison.emitBytes(&.{ 0x0f, 0x57, 0xc0 | (@as(u8, @intCast(reg)) * 9) });
    try poison.emitBytes(&.{0xc3});
    const poison_end = poison.len;
    while (poison.len % 4 != 0) try poison.emitBytes(&.{0});
    const poison_unwind = poison.len;
    try poison.emitBytes(&.{ 1, 0, 0, 0 });
    try manager.finalize(&units[2], poison_end, .{ .begin = 0, .end = @intCast(poison_end), .unwind = @intCast(poison_unwind) });

    var fa: Fixture = .{};
    var a = fa.encoder();
    a.buffer = units[0].memory.?;
    try abi.emitHostEntry(&a);
    try recordStack(&a, 0);
    const local_target = try a.newLabel();
    const local_jump = a.len;
    try a.emitJump(local_target);
    try a.emitBytes(&.{0xcc});
    try a.bind(local_target);
    try a.emitCallHelper(@intFromPtr(&helper));
    try a.emitCallHelper(@intFromPtr(units[2].memory.?.ptr));
    const jump_a = a.len;
    try a.emitJumpAbsolute(@intFromPtr(units[1].memory.?.ptr) + abi.internal_entry);
    const continuation = a.len;
    try recordStack(&a, 2);
    try a.emitCallHelper(@intFromPtr(&helper));
    const exit_a = a.len;
    try abi.emitHostExit(&a);
    _ = try a.finish();
    const unwind_a = try abi.emitUnwind(&a);

    var fb: Fixture = .{};
    var b = fb.encoder();
    b.buffer = units[1].memory.?;
    try abi.emitHostEntry(&b);
    try recordStack(&b, 1);
    try b.emitCallHelper(@intFromPtr(&helper));
    try b.emitCallHelper(@intFromPtr(units[2].memory.?.ptr));
    try abi.emitStateArgument(&b);
    try b.emitLoad(.rax, abi.arg0, @offsetOf(Probe, "continuation"));
    const jump_b = b.len;
    try b.emitJumpRegister(.rax);
    // Also allow a direct host invocation of B to return via A's continuation.
    _ = try b.finish();
    const unwind_b = try abi.emitUnwind(&b);
    try dump(".work/1563/stage2-unit-a.bin", a.buffer[0..a.len]);
    try dump(".work/1563/stage2-unit-b.bin", b.buffer[0..b.len]);
    try dump(".work/1563/stage2-poison.bin", poison.buffer[0..poison.len]);
    try manager.finalize(&units[0], unwind_a.end, unwind_a);
    try manager.finalize(&units[1], unwind_b.end, unwind_b);

    var probe: Probe = .{ .continuation = @intFromPtr(a.buffer.ptr) + continuation };
    const function: *const fn (*Probe) callconv(.c) u64 = @ptrCast(a.buffer.ptr);
    try t.expectEqual(@as(u64, 42), function(&probe));
    try t.expectEqual(@as(u64, 3), probe.calls);
    try t.expectEqual(@as(u64, 0), probe.failed);
    try t.expectEqual(probe.stack[0], probe.stack[1]);
    try t.expectEqual(probe.stack[0], probe.stack[2]);

    if (comptime !windows.supported) return;

    // Synthetic contexts let us probe internal entry and jump instructions,
    // not merely return addresses observed by the live Zig helper.
    var stack: [16]usize align(16) = @splat(0);
    const sp = @intFromPtr(&stack);
    const sentinel: usize = 0x12345678;
    stack[abi.frame_size / 8] = sentinel;
    for ([_]usize{ abi.prologue_size, abi.internal_entry, local_jump, a.labels[local_target.index].?, jump_a, jump_a + 10, continuation, exit_a }) |offset| {
        try t.expect(unwindAt(@intFromPtr(a.buffer.ptr) + offset, sp, sentinel, sp + 64));
    }
    for ([_]usize{ abi.internal_entry, jump_b }) |offset| {
        try t.expect(unwindAt(@intFromPtr(b.buffer.ptr) + offset, sp, sentinel, sp + 64));
    }
    // Before allocation, and after the epilogue's ADD, RSP points to the host
    // return address. VirtualUnwind must not apply ALLOC_SMALL again.
    stack[0] = sentinel;
    try t.expect(unwindAt(@intFromPtr(a.buffer.ptr), sp, sentinel, sp + 8));
    try t.expect(unwindAt(@intFromPtr(a.buffer.ptr) + exit_a + 4, sp, sentinel, sp + 8));
}

test "native x64 SysV argument register encodings" {
    var f: Fixture = .{};
    var e = f.encoder();
    try e.emitMov(.rsi, 1);
    try e.emitMov(.rdi, 2);
    try e.emitLoad(.rdi, .rsp, 32);
    try e.emitStore(.rsp, 32, .rdi);
    try e.emitMovRegister(.rcx, .rax);
    try e.emitMovRegister(.rsi, .rdi);
    try e.emitLoad(.rsi, .rdi, 0);
    try e.emitStore(.rsi, 8, .rdi);
    try t.expectEqualSlices(u8, &.{
        0x48, 0xbe, 1,    0,    0,    0, 0,    0,    0,    0,
        0x48, 0xbf, 2,    0,    0,    0, 0,    0,    0,    0,
        0x48, 0x8b, 0xbc, 0x24, 32,   0, 0,    0,    0x48, 0x89,
        0xbc, 0x24, 32,   0,    0,    0, 0x48, 0x89, 0xc1, 0x48,
        0x89, 0xfe, 0x48, 0x8b, 0xb7, 0, 0,    0,    0,    0x48,
        0x89, 0xbe, 8,    0,    0,    0,
    }, try e.finish());
}
