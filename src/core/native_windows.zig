//! Windows x64 only. Unsupported targets never analyze Windows declarations.
const builtin = @import("builtin");
const types = @import("native_types.zig");
const Error = @import("native_memory.zig").Error;
pub const supported = builtin.os.tag == .windows and builtin.cpu.arch == .x86_64;
const Win = if (supported) struct {
    const SystemInfo = extern struct {
        architecture: u32,
        page_size: u32,
        minimum: ?*anyopaque,
        maximum: ?*anyopaque,
        processor_mask: usize,
        processor_count: u32,
        processor_type: u32,
        allocation_granularity: u32,
        processor_level: u16,
        processor_revision: u16,
    };
    extern "kernel32" fn GetSystemInfo(*SystemInfo) callconv(.winapi) void;
    extern "kernel32" fn VirtualAlloc(?*anyopaque, usize, u32, u32) callconv(.winapi) ?[*]u8;
    extern "kernel32" fn VirtualProtect(*anyopaque, usize, u32, *u32) callconv(.winapi) c_int;
    extern "kernel32" fn VirtualFree(*anyopaque, usize, u32) callconv(.winapi) c_int;
    extern "kernel32" fn FlushInstructionCache(*anyopaque, *anyopaque, usize) callconv(.winapi) c_int;
    extern "kernel32" fn GetCurrentProcess() callconv(.winapi) *anyopaque;
    extern "kernel32" fn GetProcessMitigationPolicy(*anyopaque, u32, *u32, usize) callconv(.winapi) c_int;
    extern "ntdll" fn RtlAddFunctionTable(*types.RuntimeFunction, u32, usize) callconv(.winapi) u8;
    extern "ntdll" fn RtlDeleteFunctionTable(*types.RuntimeFunction) callconv(.winapi) u8;
} else struct {};

/// Reject CFG and unknown flags conservatively; this prototype does not register CFG targets.
pub fn policyAllowed(flags: u32) bool {
    return flags == 0;
}

pub const Api = struct {
    pub fn pageSize(_: *@This()) Error!usize {
        if (comptime !supported) return error.Unsupported;
        var info: Win.SystemInfo = undefined;
        Win.GetSystemInfo(&info);
        if (info.page_size == 0) return error.InvalidLayout;
        return info.page_size;
    }
    pub fn queryPolicy(_: *@This()) Error!void {
        if (comptime !supported) return error.Unsupported;
        var flags: u32 = 0;
        if (Win.GetProcessMitigationPolicy(Win.GetCurrentProcess(), 7, &flags, @sizeOf(u32)) == 0 or !policyAllowed(flags)) return error.Policy;
    }
    pub fn allocateRW(_: *@This(), size: usize) Error![]u8 {
        if (comptime !supported) return error.Unsupported;
        const ptr = Win.VirtualAlloc(null, size, 0x3000, 0x04) orelse return error.Allocate;
        return ptr[0..size];
    }
    pub fn protectRX(_: *@This(), memory: []u8) Error!void {
        if (comptime !supported) return error.Unsupported;
        var old: u32 = 0;
        if (Win.VirtualProtect(memory.ptr, memory.len, 0x20, &old) == 0 or old != 0x04) return error.Protect;
    }
    pub fn flush(_: *@This(), memory: []u8) Error!void {
        if (comptime !supported) return error.Unsupported;
        if (Win.FlushInstructionCache(Win.GetCurrentProcess(), memory.ptr, memory.len) == 0) return error.Flush;
    }
    pub fn registerUnwind(_: *@This(), entry: *types.RuntimeFunction, memory: []u8) Error!void {
        if (comptime !supported) return error.Unsupported;
        if (Win.RtlAddFunctionTable(entry, 1, @intFromPtr(memory.ptr)) == 0) return error.Register;
    }
    pub fn unregisterUnwind(_: *@This(), entry: *types.RuntimeFunction) Error!void {
        if (comptime !supported) return error.Unsupported;
        if (Win.RtlDeleteFunctionTable(entry) == 0) return error.Unregister;
    }
    pub fn free(_: *@This(), memory: []u8) Error!void {
        if (comptime !supported) return error.Unsupported;
        if (Win.VirtualFree(memory.ptr, 0, 0x8000) == 0) return error.Free;
    }
};
