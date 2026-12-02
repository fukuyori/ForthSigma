//! Publication and reclamation; no VM or execution-loop dependency.
const std = @import("std");
const types = @import("native_types.zig");
pub const CodeUnit = types.CodeUnit;
pub const Error = error{ Unsupported, Policy, Allocate, Protect, Flush, Register, Unregister, Free, Overflow, Limit, InvalidState, Referenced, InvalidLayout };

/// Backend functions are injected at comptime, including in failure tests.
pub fn Manager(comptime Api: type) type {
    return struct {
        const Self = @This();
        api: Api,
        limit: usize,
        used: usize = 0,
        next_serial: u64 = 1,
        stopped: bool = false,

        pub fn allocate(self: *Self, unit: *CodeUnit, size: usize) Error!void {
            if (unit.phase != .released or unit.memory != null) return error.InvalidState;
            if (self.stopped) return error.Limit;
            if (size == 0) return error.InvalidLayout;
            const page_size = try self.api.pageSize();
            if (page_size == 0) return error.InvalidLayout;
            const rounded = std.math.add(usize, size, page_size - 1) catch return error.Overflow;
            const bytes = rounded / page_size * page_size;
            const total = std.math.add(usize, self.used, bytes) catch return error.Overflow;
            if (total > self.limit or self.next_serial == std.math.maxInt(u64)) {
                self.stopped = true;
                return error.Limit;
            }
            try self.api.queryPolicy();
            const memory = try self.api.allocateRW(bytes);
            unit.* = .{ .serial = self.next_serial, .memory = memory, .phase = .building };
            self.next_serial += 1;
            self.used = total;
        }

        /// The caller completes all code, relocation, and unwind bytes first.
        /// Failure retires the unit; release must be called even after failure.
        pub fn finalize(self: *Self, unit: *CodeUnit, code_len: usize, unwind: types.RuntimeFunction) Error!void {
            if (unit.phase != .building) return error.InvalidState;
            errdefer unit.phase = .retired;
            const memory = unit.memory orelse return error.InvalidState;
            if (code_len == 0 or code_len > memory.len or code_len > std.math.maxInt(u32) or
                unwind.begin >= unwind.end or unwind.end > code_len or
                unwind.unwind % 4 != 0 or unwind.unwind < code_len or
                unwind.unwind > memory.len or memory.len - unwind.unwind < 4) return error.InvalidLayout;
            unit.code_len = code_len;
            unit.unwind = unwind;
            try self.api.protectRX(memory);
            try self.api.flush(memory);
            try self.api.registerUnwind(&unit.unwind, memory);
            unit.registered = true;
            unit.phase = .published;
        }

        pub fn retire(_: *Self, unit: *CodeUnit) void {
            if (unit.phase != .released) unit.phase = .retired;
        }

        pub fn release(self: *Self, unit: *CodeUnit) Error!void {
            if (unit.phase == .released) return error.InvalidState;
            if (unit.phase != .retired) return error.InvalidState;
            if (unit.references != 0) return error.Referenced;
            const memory = unit.memory orelse return error.InvalidState;
            if (unit.registered) {
                try self.api.unregisterUnwind(&unit.unwind);
                unit.registered = false;
            }
            try self.api.free(memory);
            self.used -= memory.len;
            unit.memory = null;
            unit.phase = .released;
        }
    };
}
pub const backend = if (@import("native_linux.zig").supported) @import("native_linux.zig") else @import("native_windows.zig");
pub const supported = backend.supported;
pub const Native = Manager(backend.Api);
