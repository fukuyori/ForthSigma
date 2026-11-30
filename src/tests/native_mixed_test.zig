const std = @import("std");
const t = std.testing;
const forth = @import("../forth.zig");
const native = @import("../core/native_code.zig");
const helpers = @import("../core/native_helpers.zig");
const support = @import("support.zig");
const Pair = @import("native_code_support.zig").Pair;

fn define(p: Pair, source: []const u8) !void {
    for ([_]*forth.State{ p.a, p.b }) |m| {
        m.plain_calls = true;
        try m.interpretLine(source);
    }
}
test "native mixed VM caller enters independent native callee and restores caller once" {
    for (0..2) |variant| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.fast_loop_test_mode = true;
        p.mixed = true;
        p.report_errors = false;
        try define(p, if (variant == 0) ": A 3 0 + 0 + ; : RUN 4 >R A R> + ;" else ": A 3 0 + 0 + DROP DROP ; : RUN 4 >R A R> + ;");
        try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) == null);
        try t.expect(native.lookup(p.a, p.a.lookup("A").?) != null);
        try p.run(&oa, &ob, "RUN");
        if (variant == 0) try support.expectStack(p.a, &.{7});
        for (p.a.native_cache.?.continuations) |slot| try t.expect(slot.unit == null);
    }
}
test "native mixed pure omitted VM callee returns to saved native continuation" {
    for (0..2) |variant| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.report_errors = false;
        p.a.native_omit_next = true;
        try define(p, if (variant == 0) ": A 3 0 + 0 + ;" else ": A 3 0 + 0 + DROP DROP DROP ;");
        try define(p, ": RUN 11 A 7 + + ;");
        try t.expect(native.lookup(p.a, p.a.lookup("A").?) == null);
        try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) != null);
        try p.run(&oa, &ob, "RUN");
        if (variant == 0) try support.expectStack(p.a, &.{21});
        for (p.a.native_cache.?.continuations) |slot| try t.expect(slot.unit == null);
    }
}
test "native leaveColon preserves returnToCaller error and transfers consumed frame root" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try Pair.init(&oa, &ob, ": A 1 ; : B 2 ;");
    defer p.deinit();
    const m = p.a;
    const a = native.lookup(m, m.lookup("A").?).?;
    const b = native.lookup(m, m.lookup("B").?).?;
    const cache = m.native_cache.?;
    cache.session = .{ .active = true, .unit = b, .serial = b.code.serial, .exit_address = 1234, .running = .{ .pc = @intCast(b.code.op_end), .end_pc = @intCast(b.code.op_end), .defining_word = @intCast(b.code.word_id) } };
    a.code.references += 1;
    b.code.references += 1;
    cache.continuations[0] = .{ .unit = a, .serial = a.code.serial, .offset = a.map.terminal };
    m.frames[0] = .{ .pc = @intCast(a.code.op_end), .end_pc = @intCast(a.code.op_end), .defining_word = @intCast(a.code.word_id) };
    m.frame_depth = 1;
    m.call_depth = 1;
    m.catch_depth = 1;
    m.catches[0] = std.mem.zeroes(forth.State.CatchContinuation);
    m.data_depth = m.data_stack.len;
    try t.expectEqual(@as(usize, 1234), helpers.leaveColon(m));
    try t.expectEqual(error.StackOverflow, cache.session.pending_error.?);
    try t.expectEqualDeep(m.frames[0], cache.session.running);
    try t.expectEqual(@as(usize, 0), m.frame_depth);
    try t.expectEqual(@as(usize, 0), m.catch_depth);
    try t.expectEqual(@as(usize, 0), b.code.references);
    try t.expectEqual(@as(usize, 1), a.code.references);
    try t.expect(cache.continuations[0].unit == null);
    cache.session.active = false;
    a.code.references -= 1;
}

test "native revoked entries stay closed after FORGET MARKER and reused word PCs" {
    for (0..2) |variant| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.fast_loop_test_mode = true;
        p.require_native = false;
        try define(p, "MARKER M : A 3 0 + 0 + ;");
        const old_id = p.a.lookup("A").?;
        const old = native.lookup(p.a, old_id).?;
        const serial = old.code.serial;
        try define(p, if (variant == 0) "FORGET A : A 9 0 + 0 + ;" else "M : A 9 0 + 0 + ;");
        try t.expect(p.a.native_invalidated);
        try t.expectEqual(serial, old.code.serial);
        try t.expect(old.code.phase == .retired);
        try t.expect(native.lookup(p.a, old_id) == null);
        try p.run(&oa, &ob, "A");
        try support.expectStack(p.a, &.{9});
    }
}
test "native dynamic EXECUTE and CATCH reject even safe static descendants" {
    for (0..2) |variant| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.fast_loop_test_mode = true;
        p.require_native = false;
        try define(p, ": A 3 0 + 0 + ; : B A ;");
        try define(p, if (variant == 0) ": RUN ['] B EXECUTE ;" else ": RUN ['] B CATCH ;");
        try p.run(&oa, &ob, "RUN");
    }
}

test "native interpreted EXECUTE CATCH DEFER and quotation have no entry" {
    const sources = [_][]const u8{ "' B EXECUTE", "' B CATCH", "DEFER D ' B IS D D", "[: B ;] EXECUTE" };
    for (sources) |source| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.fast_loop_test_mode = true;
        try define(p, ": A 3 0 + 0 + ; : B A ;");
        try t.expect(native.lookup(p.a, p.a.lookup("B").?) != null);
        try p.a.interpretLine(source);
        try p.b.interpretLine(source);
        try p.compare(&oa, &ob);
        try t.expectEqual(@as(u64, 0), p.a.native_cache.?.session.serial);
        if (comptime @import("build_options").native_code_proof) try t.expectEqual(@as(u64, 0), p.a.native_proof.total());
    }
}
