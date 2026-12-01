const std = @import("std");
const forth = @import("../forth.zig");
const defs = @import("../core/defs.zig");
const native = @import("../core/native_code.zig");
const proof_enabled = @import("build_options").native_code_proof;
const support = @import("support.zig");

pub const Pair = struct {
    a: *forth.State,
    b: *forth.State,
    a_storage: forth.Storage,
    b_storage: forth.Storage,
    compare_unused_stack: bool = true,
    report_errors: bool = true,
    require_native: bool = true,
    mixed: bool = false,
    pub fn init(oa: *support.Output, ob: *support.Output, source: []const u8) !Pair {
        if (comptime !native.available) return error.SkipZigTest;
        const a = try support.createMachine(oa);
        errdefer support.destroyMachine(a);
        const b = try support.createMachine(ob);
        errdefer support.destroyMachine(b);
        // Fill the unused area too, so writes made just before a failure are compared.
        @memset(a.data_stack, 0);
        @memset(b.data_stack, 0);
        a.native_limit = 8 * 1024 * 1024;
        b.no_native_code = true;
        a.fast_loop_test_mode = false;
        b.fast_loop_test_mode = true;
        try a.interpretLine(source);
        try b.interpretLine(source);

        return .{ .a = a, .b = b, .a_storage = a.storage(), .b_storage = b.storage() };
    }
    pub fn deinit(p: Pair) void {
        // Capacity tests shorten views; allocation ownership retains full slices.
        inline for (.{ "data_stack", "loop_stack", "frames", "catches" }) |field| {
            @field(p.a, field) = @field(p.a_storage, field);
            @field(p.b, field) = @field(p.b_storage, field);
        }
        support.destroyMachine(p.b);
        support.destroyMachine(p.a);
    }
    pub fn run(p: Pair, oa: *support.Output, ob: *support.Output, name: []const u8) !void {
        const id = try p.a.lookupOrFail(name);
        try std.testing.expectEqual(id, try p.b.lookupOrFail(name));
        try p.runId(oa, ob, id);
    }
    pub fn runId(p: Pair, oa: *support.Output, ob: *support.Output, id: u16) !void {
        for ([_]*forth.State{ p.a, p.b }) |m| {
            if (comptime proof_enabled) m.native_proof = .{};
            m.fast_loop_test_entries = 0;
            m.fast_loop_test_handoffs = 0;
        }
        const ra = p.a.executeWord(id);
        const rb = p.b.executeWord(id);
        if (rb) |_| {
            try ra;
        } else |err| {
            try std.testing.expectError(err, ra);
        }
        try p.compare(oa, ob);
        if (rb) |_| {} else |err| {
            if (p.report_errors) {
                p.a.report(err);
                p.b.report(err);
                try p.compare(oa, ob);
                try std.testing.expectEqualSlices(u8, ob.bytes[0..ob.len], oa.bytes[0..oa.len]);
                try std.testing.expectEqualSlices(u8, ob.stderr_bytes[0..ob.stderr_len], oa.stderr_bytes[0..oa.stderr_len]);
            }
        }
        if (p.mixed) {
            if (comptime proof_enabled) if (!p.a.native_product_bodies) try std.testing.expect(p.a.native_proof.total() != 0);
        } else if (p.require_native) {
            const unit = native.lookup(p.a, id) orelse return error.TestUnexpectedResult;
            const session = &p.a.native_cache.?.session;
            const current = if (session.vm_callee) session.unit.? else native.lookup(p.a, session.running.defining_word.?) orelse return error.TestUnexpectedResult;
            try std.testing.expectEqual(current.code.serial, session.serial);
            try std.testing.expect(!p.a.native_cache.?.session.active);
            try std.testing.expectEqual(@as(usize, 0), unit.code.references);
            if (comptime proof_enabled) {
                if (!p.a.native_product_bodies) try std.testing.expect(p.a.native_proof.total() != 0);
                try std.testing.expectEqual(@as(u64, 1), p.a.native_proof.entries);
                try std.testing.expectEqual(@as(u64, 0), p.b.native_proof.total());
            }
            if (rb) |_| {} else |_| {
                if (defs.debug_enabled) try std.testing.expectEqual(p.b.failed_pc, p.a.native_cache.?.session.running.pc);
            }
        } else if (comptime proof_enabled) {
            try std.testing.expectEqual(@as(u64, 0), p.a.native_proof.total());
        }
    }
    pub fn compare(p: Pair, oa: *support.Output, ob: *support.Output) !void {
        inline for (.{ "data_depth", "return_depth", "float_depth", "loop_depth", "frame_depth", "call_depth", "catch_depth", "locals_top", "throw_code", "halted", "code_count", "word_count", "data_here", "output_error", "control_depth", "interpret_loop_depth", "hold_depth", "include_depth", "block_depth", "quote_depth", "backtrace_suppression", "backtrace_level" }) |field| {
            try std.testing.expectEqual(@field(p.b, field), @field(p.a, field));
        }
        const stack_end = if (p.compare_unused_stack) p.a.data_stack.len else p.a.data_depth;
        try std.testing.expectEqualSlices(forth.Cell, p.b.data_stack[0..stack_end], p.a.data_stack[0..stack_end]);
        try std.testing.expectEqualSlices(forth.Cell, p.b.return_stack[0..p.b.return_depth], p.a.return_stack[0..p.a.return_depth]);
        try std.testing.expectEqualSlices(u8, std.mem.sliceAsBytes(p.b.float_stack[0..p.b.float_depth]), std.mem.sliceAsBytes(p.a.float_stack[0..p.a.float_depth]));
        for (p.a.loop_stack[0..p.a.loop_depth], p.b.loop_stack[0..p.b.loop_depth]) |a, b| try std.testing.expectEqualDeep(b, a);
        try std.testing.expectEqualSlices(u8, p.b.memory[0..@intCast(p.b.data_here)], p.a.memory[0..@intCast(p.a.data_here)]);
        try std.testing.expectEqualSlices(u8, p.b.memory[@intCast(p.b.sizes.localsBase())..@intCast(p.b.locals_top)], p.a.memory[@intCast(p.a.sizes.localsBase())..@intCast(p.a.locals_top)]);
        for (p.a.code[0..p.a.code_count], p.b.code[0..p.b.code_count]) |a, b| try std.testing.expectEqualDeep(b, a);
        for (p.a.words[0..p.a.word_count], p.b.words[0..p.b.word_count]) |a, b| try std.testing.expectEqualDeep(b, a);
        try std.testing.expectEqualSlices(u8, p.b.names[0..p.b.names_used], p.a.names[0..p.a.names_used]);
        try std.testing.expectEqualSlices(u8, ob.bytes[0..ob.len], oa.bytes[0..oa.len]);
        try std.testing.expectEqualSlices(u8, ob.stderr_bytes[0..ob.stderr_len], oa.stderr_bytes[0..oa.stderr_len]);
        if (defs.debug_enabled) {
            try std.testing.expectEqual(p.b.failed_pc, p.a.failed_pc);
            try std.testing.expectEqual(p.b.backtrace_total, p.a.backtrace_total);
            try std.testing.expectEqual(p.b.backtrace_count, p.a.backtrace_count);
            try std.testing.expectEqualSlices(u16, p.b.backtrace[0..p.b.backtrace_count], p.a.backtrace[0..p.a.backtrace_count]);
        }
    }
};
