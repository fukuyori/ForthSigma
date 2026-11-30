const std = @import("std");
const testing = std.testing;
const memory = @import("../core/native_memory.zig");
const windows = @import("../core/native_windows.zig");
const types = @import("../core/native_types.zig");
const Fake = struct {
    bytes: [4096]u8 = undefined,
    page_size: usize = 4096,
    events: [32]u8 = undefined,
    count: usize = 0,
    fail: u8 = 0,
    pub fn pageSize(self: *@This()) memory.Error!usize {
        return self.page_size;
    }
    fn event(self: *@This(), id: u8, err: memory.Error) memory.Error!void {
        self.events[self.count] = id;
        self.count += 1;
        if (self.fail == id) return err;
    }
    pub fn queryPolicy(self: *@This()) memory.Error!void {
        try self.event('q', error.Policy);
    }
    pub fn allocateRW(self: *@This(), size: usize) memory.Error![]u8 {
        try self.event('a', error.Allocate);
        return self.bytes[0..size];
    }
    pub fn protectRX(self: *@This(), _: []u8) memory.Error!void {
        try self.event('p', error.Protect);
    }
    pub fn flush(self: *@This(), _: []u8) memory.Error!void {
        try self.event('f', error.Flush);
    }
    pub fn registerUnwind(self: *@This(), _: *types.RuntimeFunction, _: []u8) memory.Error!void {
        try self.event('r', error.Register);
    }
    pub fn unregisterUnwind(self: *@This(), _: *types.RuntimeFunction) memory.Error!void {
        try self.event('d', error.Unregister);
    }
    pub fn free(self: *@This(), _: []u8) memory.Error!void {
        try self.event('x', error.Free);
    }
};
const Manager = memory.Manager(Fake);
const unwind: types.RuntimeFunction = .{ .begin = 0, .end = 1, .unwind = 4 };

test "native publication and retained retirement" {
    var manager: Manager = .{ .api = .{}, .limit = 4096 };
    var unit: types.CodeUnit = .{};
    try manager.allocate(&unit, 8);
    try testing.expectEqual(@as(u64, 1), unit.serial);
    try testing.expectError(error.InvalidState, manager.allocate(&unit, 8));
    try testing.expectError(error.InvalidState, manager.release(&unit));
    try manager.finalize(&unit, 1, unwind);
    try testing.expectEqual(types.Phase.published, unit.phase);
    try testing.expectEqualStrings("qapfr", manager.api.events[0..manager.api.count]);
    try testing.expectError(error.InvalidState, manager.finalize(&unit, 1, unwind));
    unit.references = 1;
    manager.retire(&unit);
    try testing.expectError(error.Referenced, manager.release(&unit));
    unit.references = 0;
    try manager.release(&unit);
    try testing.expectEqualStrings("qapfrdx", manager.api.events[0..manager.api.count]);
    try testing.expectEqual(@as(usize, 0), manager.used);
    try testing.expectError(error.InvalidState, manager.release(&unit));
    try manager.allocate(&unit, 8);
    try testing.expectEqual(@as(u64, 2), unit.serial);
    manager.retire(&unit);
    try manager.release(&unit);
}

test "native every API failure and cleanup order" {
    const failures = "qapfrdx";
    const errors = [_]memory.Error{ error.Policy, error.Allocate, error.Protect, error.Flush, error.Register, error.Unregister, error.Free };
    const sequences = [_][]const u8{ "q", "qa", "qapx", "qapfx", "qapfrx", "qapfrddx", "qapfrdxx" };
    for (failures, errors, sequences) |failure, expected, sequence| {
        var manager: Manager = .{ .api = .{ .fail = failure }, .limit = 4096 };
        var unit: types.CodeUnit = .{};
        if (failure == 'q' or failure == 'a') {
            try testing.expectError(expected, manager.allocate(&unit, 8));
            try testing.expectEqual(@as(usize, 0), manager.used);
            try testing.expectEqual(types.Phase.released, unit.phase);
        } else {
            try manager.allocate(&unit, 8);
            if (failure == 'p' or failure == 'f' or failure == 'r') {
                try testing.expectError(expected, manager.finalize(&unit, 1, unwind));
                try testing.expectEqual(types.Phase.retired, unit.phase);
            } else {
                try manager.finalize(&unit, 1, unwind);
                manager.retire(&unit);
                try testing.expectError(expected, manager.release(&unit));
                try testing.expectEqual(@as(usize, 4096), manager.used);
                try testing.expect(unit.memory != null);
                try testing.expectEqual(failure == 'd', unit.registered);
            }
            manager.api.fail = 0;
            try manager.release(&unit);
            try testing.expectEqual(@as(usize, 0), manager.used);
        }
        try testing.expectEqualStrings(sequence, manager.api.events[0..manager.api.count]);
    }
}

test "native size overflow limits serial exhaustion and invalid layout" {
    var manager: Manager = .{ .api = .{}, .limit = 4096 };
    var unit: types.CodeUnit = .{};
    try testing.expectError(error.InvalidLayout, manager.allocate(&unit, 0));
    try testing.expectError(error.Overflow, manager.allocate(&unit, std.math.maxInt(usize)));
    manager.used = std.math.maxInt(usize) - 1;
    try testing.expectError(error.Overflow, manager.allocate(&unit, 1));
    manager.used = 0;
    try manager.allocate(&unit, 1);
    var other: types.CodeUnit = .{};
    try testing.expectError(error.Limit, manager.allocate(&other, 1));
    manager.retire(&unit);
    try manager.release(&unit);
    try testing.expectError(error.Limit, manager.allocate(&other, 1));
    manager.stopped = false;
    manager.next_serial = std.math.maxInt(u64);
    try testing.expectError(error.Limit, manager.allocate(&other, 1));
    manager.stopped = false;
    manager.next_serial = 3;
    try manager.allocate(&unit, 1);
    try testing.expectError(error.InvalidLayout, manager.finalize(&unit, 4097, unwind));
    try manager.release(&unit);
    try testing.expectEqualStrings("qaxqax", manager.api.events[0..manager.api.count]);
}

test "native unsupported targets reject every OS API at comptime" {
    if (comptime windows.supported) return;
    var api: windows.Api = .{};
    var bytes: [8]u8 = undefined;
    var entry = unwind;
    try testing.expectError(error.Unsupported, api.queryPolicy());
    try testing.expectError(error.Unsupported, api.pageSize());
    try testing.expectError(error.Unsupported, api.allocateRW(8));
    try testing.expectError(error.Unsupported, api.protectRX(&bytes));
    try testing.expectError(error.Unsupported, api.flush(&bytes));
    try testing.expectError(error.Unsupported, api.registerUnwind(&entry, &bytes));
    try testing.expectError(error.Unsupported, api.unregisterUnwind(&entry));
    try testing.expectError(error.Unsupported, api.free(&bytes));
}

test "native Windows dedicated pages publication and OS cleanup" {
    if (comptime !windows.supported) return;
    var manager: memory.Native = .{ .api = .{}, .limit = 8192 };
    var unit: types.CodeUnit = .{};
    // A restrictive process policy is a supported VM fallback.
    manager.allocate(&unit, 8) catch |err| {
        if (err == error.Policy) return error.SkipZigTest;
        return err;
    };
    defer {
        manager.retire(&unit);
        manager.release(&unit) catch @panic("native cleanup failed");
    }
    const bytes = unit.memory.?;
    // mov eax,42; ret, followed by leaf UNWIND_INFO (version 1).
    @memcpy(bytes[0..12], &[_]u8{ 0xb8, 42, 0, 0, 0, 0xc3, 0, 0, 1, 0, 0, 0 });
    try manager.finalize(&unit, 6, .{ .begin = 0, .end = 6, .unwind = 8 });
    const function: *const fn () callconv(.c) u32 = @ptrCast(bytes.ptr);
    try testing.expectEqual(@as(u32, 42), function());
    var next: types.CodeUnit = .{};
    try manager.allocate(&next, 8);
    next.memory.?[0] = 0xa5;
    try testing.expectEqual(@as(u32, 42), function());
    manager.retire(&next);
    try manager.release(&next);
}

test "native CFG and unknown policy flags are rejected" {
    try testing.expect(windows.policyAllowed(0));
    for (0..32) |bit| try testing.expect(!windows.policyAllowed(@as(u32, 1) << @intCast(bit)));
}

test "native page accounting uses injected OS page size" {
    var manager: Manager = .{ .api = .{ .page_size = 1024 }, .limit = 4096 };
    var unit: types.CodeUnit = .{};
    try manager.allocate(&unit, 1025);
    try testing.expectEqual(@as(usize, 2048), manager.used);
    try testing.expectEqual(@as(usize, 2048), unit.memory.?.len);
    manager.retire(&unit);
    try manager.release(&unit);
    manager.api.page_size = 0;
    try testing.expectError(error.InvalidLayout, manager.allocate(&unit, 1));
    manager.api.page_size = 1536;
    try manager.allocate(&unit, 1537);
    try testing.expectEqual(@as(usize, 3072), manager.used);
    manager.retire(&unit);
    try manager.release(&unit);
}
