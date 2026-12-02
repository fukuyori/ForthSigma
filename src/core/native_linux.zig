//! Linux x86_64 W^X pages. Unwind metadata is retained but never registered.
const std = @import("std");
const builtin = @import("builtin");
const types = @import("native_types.zig");
const Error = @import("native_memory.zig").Error;
const linux = std.os.linux;
pub const supported = builtin.os.tag == .linux and builtin.cpu.arch == .x86_64;

pub const Api = struct {
    pub fn pageSize(_: *@This()) Error!usize {
        if (comptime !supported) return error.Unsupported;
        return std.heap.pageSize();
    }
    pub fn queryPolicy(_: *@This()) Error!void {
        if (comptime !supported) return error.Unsupported;
    }
    pub fn allocateRW(_: *@This(), size: usize) Error![]u8 {
        if (comptime !supported) return error.Unsupported;
        const result = linux.mmap(null, size, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
        if (linux.errno(result) != .SUCCESS) return error.Allocate;
        return @as([*]u8, @ptrFromInt(result))[0..size];
    }
    pub fn protectRX(_: *@This(), memory: []u8) Error!void {
        if (comptime !supported) return error.Unsupported;
        if (linux.errno(linux.mprotect(memory.ptr, memory.len, .{ .READ = true, .EXEC = true })) != .SUCCESS) return error.Protect;
    }
    pub fn flush(_: *@This(), _: []u8) Error!void {
        if (comptime !supported) return error.Unsupported;
        // x86 instruction fetch is coherent; mprotect precedes publication.
    }
    pub fn registerUnwind(_: *@This(), _: *types.RuntimeFunction, _: []u8) Error!void {
        if (comptime !supported) return error.Unsupported;
    }
    pub fn unregisterUnwind(_: *@This(), _: *types.RuntimeFunction) Error!void {
        if (comptime !supported) return error.Unsupported;
    }
    pub fn free(_: *@This(), memory: []u8) Error!void {
        if (comptime !supported) return error.Unsupported;
        if (linux.errno(linux.munmap(memory.ptr, memory.len)) != .SUCCESS) return error.Free;
    }
};
