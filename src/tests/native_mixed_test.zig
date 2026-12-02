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

test "native revoked instances are released and replacement IDs get new serials" {
    for (0..2) |variant| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.fast_loop_test_mode = true;
        try define(p, "MARKER M : A 3 0 + 0 + ;");
        const old_id = p.a.lookup("A").?;
        const old = native.lookup(p.a, old_id).?;
        const serial = old.code.serial;
        try define(p, if (variant == 0) "FORGET A : A 9 0 + 0 + ;" else "M : A 9 0 + 0 + ;");
        try t.expect(!p.a.native_invalidated);
        try t.expectEqual(serial, old.code.serial);
        try t.expect(old.code.phase == .released);
        const replacement = native.lookup(p.a, p.a.lookup("A").?).?;
        try t.expect(replacement.code.serial != serial);
        if (variant == 0) try t.expectEqual(old_id, p.a.lookup("A").?);
        try t.expectEqual(old.code.op_start, replacement.code.op_start);
        try p.run(&oa, &ob, "A");
        try support.expectStack(p.a, &.{9});
    }
}
test "native EXECUTE DEFER and CATCH bodies and their callers stay VM only" {
    const sources = [_][]const u8{ ": RUN ['] B EXECUTE ;", "DEFER D ' B IS D : RUN D ;", ": RUN ['] B CATCH ;" };
    for (sources) |source| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.fast_loop_test_mode = true;
        p.require_native = false;
        try define(p, ": A 3 0 + 0 + ; : B A ;");
        try define(p, source);
        try define(p, ": CALLER RUN 1+ ;");
        try t.expect(native.lookup(p.a, p.a.lookup("CALLER").?) == null);
        try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) == null);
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

test "D13 mutation resumes VM at next Op with native State callers intact" {
    const cases = [_]struct { source: []const u8, expected: forth.Cell, handoffs: u64, retained: bool = false }{
        .{ .source = "MARKER M : LEAF M 10 0 + 0 + ; : RUN 1 LEAF 2 + + ;", .expected = 13, .handoffs = 1 },
        .{ .source = ": RUN S\" FORGET RUN\" EVALUATE 9 ;", .expected = 9, .handoffs = 1 },
        .{ .source = ": REMOVE S\" FORGET RUN\" EVALUATE ; : RUN S\" REMOVE\" EVALUATE 7 ;", .expected = 7, .handoffs = 1 },
        .{ .source = ": RUN S\" : NEW 5 ;\" EVALUATE 6 ;", .expected = 6, .handoffs = 0 },
        .{ .source = "MARKER M : RUN S\" M\" EVALUATE 8 ;", .expected = 8, .handoffs = 1 },
        .{ .source = ": OLD 1 ; : RUN S\" FORGET OLD\" EVALUATE 4 ;", .expected = 4, .handoffs = 1 },
        .{ .source = ": RUN S\" FORGET LATER\" EVALUATE 4 ; : LATER 5 ;", .expected = 4, .handoffs = 1, .retained = true },
    };
    for ([_]bool{ false, true }) |l0| for ([_]bool{ false, true }) |product| for (cases) |case| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.mixed = true;
        p.a.native_force_l0 = l0;
        p.a.native_product_bodies = product;
        try define(p, case.source);
        const id = p.a.lookup("RUN").?;
        const old = native.lookup(p.a, id) orelse return error.TestUnexpectedResult;
        try p.run(&oa, &ob, "RUN");
        try support.expectStack(p.a, &.{case.expected});
        if (case.handoffs != 0 and !case.retained and old.code.phase != .released) {
            std.debug.print("D13 unreleased source={s} l0={} product={} phase={s} refs={d} owned={}\n", .{ case.source, l0, product, @tagName(old.code.phase), old.code.references, p.a.native_cache.?.session.owned });
            return error.TestUnexpectedResult;
        }
        if (case.retained) try t.expect(old.code.phase == .published and old.code.references == 0);
        for (p.a.native_cache.?.continuations) |slot| try t.expect(slot.unit == null);
        if (comptime @import("build_options").native_code_proof) {
            try t.expectEqual(@as(u64, 1), p.a.native_proof.entries);
            try t.expectEqual(case.handoffs, p.a.native_proof.handoff_returns);
            try t.expectEqual(@as(u64, 0), p.a.native_proof.invalid_executions);
            try t.expectEqual(@as(u64, 1), p.a.native_proof.mutation_checks);
            std.debug.print("D13-PROOF l0={} product={} invalid={d} handoff={d} checks={d} source={s}\n", .{ l0, product, p.a.native_proof.invalid_executions, p.a.native_proof.handoff_returns, p.a.native_proof.mutation_checks, case.source });
        }
    };
}

test "VM-only EXECUTE and DEFER resolve each action from State at every use" {
    for ([_]bool{ false, true }) |l0| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.require_native = false;
        p.a.native_force_l0 = l0;
        p.a.native_product_bodies = true;
        try define(p, "DEFER D : A 3 0 + 0 + ; : B 9 0 + 0 + ; : RUN ['] A ['] D DEFER! D ['] B ['] D DEFER! D ['] A EXECUTE + + ;");
        try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) == null);
        try p.run(&oa, &ob, "RUN");
        try support.expectStack(p.a, &.{15});
        if (comptime @import("build_options").native_code_proof) {
            try t.expectEqual(@as(u64, 0), p.a.native_proof.mutation_checks);
            try t.expectEqual(@as(u64, 0), p.a.native_proof.handoff_returns);
            try t.expectEqual(@as(u64, 0), p.a.native_proof.invalid_executions);
        }
    }
}

test "D13 native DEFER store and evaluated IS retain mutation checks without deferred calls" {
    for ([_]bool{ false, true }) |l0| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.native_force_l0 = l0;
        p.a.native_product_bodies = true;
        try define(p, "DEFER D : A 3 ; : B 9 ; : RUN ['] A ['] D DEFER! S\" ' B IS D\" EVALUATE 7 ;");
        try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) != null);
        try p.run(&oa, &ob, "RUN");
        try support.expectStack(p.a, &.{7});
        try p.a.interpretLine("D");
        try p.b.interpretLine("D");
        try p.compare(&oa, &ob);
        try support.expectStack(p.a, &.{ 7, 9 });
        if (comptime @import("build_options").native_code_proof) {
            try t.expectEqual(@as(u64, 2), p.a.native_proof.mutation_checks);
            try t.expectEqual(@as(u64, 0), p.a.native_proof.handoff_returns);
            try t.expectEqual(@as(u64, 0), p.a.native_proof.invalid_executions);
        }
    }
}

test "D13 suspended host callback pins serial and VM reentry changes dictionary" {
    const Callback = struct {
        machine: *forth.State,
        output: *support.Output,
        fired: bool = false,
        retained: bool = false,
        failure: ?forth.RuntimeError = null,
        fn write(context: ?*anyopaque, bytes: []const u8) void {
            const c: *@This() = @ptrCast(@alignCast(context.?));
            support.Output.write(c.output, bytes);
        }
        fn key(context: ?*anyopaque) ?u8 {
            const c: *@This() = @ptrCast(@alignCast(context.?));
            const cache = c.machine.native_cache;
            const old = if (cache) |value| value.session.unit else null;
            c.machine.interpretLine("REMOVE") catch |err| {
                c.failure = err;
                return null;
            };
            c.fired = true;
            if (old) |unit| c.retained = unit.code.phase == .retired and unit.code.memory != null and unit.code.references != 0;
            return 65;
        }
    };
    for ([_]bool{ false, true }) |l0| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.mixed = true;
        p.a.native_product_bodies = true;
        p.a.native_force_l0 = l0;
        try define(p, ": REMOVE S\" FORGET RUN\" EVALUATE ; : RUN KEY 1+ ;");
        const unit = native.lookup(p.a, p.a.lookup("RUN").?).?;
        var ca: Callback = .{ .machine = p.a, .output = &oa };
        var cb: Callback = .{ .machine = p.b, .output = &ob };
        p.a.writer.context = &ca;
        p.a.writer.write_fn = &Callback.write;
        p.a.writer.key_fn = &Callback.key;
        p.b.writer.context = &cb;
        p.b.writer.write_fn = &Callback.write;
        p.b.writer.key_fn = &Callback.key;
        defer {
            p.a.writer = oa.writer();
            p.b.writer = ob.writer();
        }
        try p.run(&oa, &ob, "RUN");
        try t.expect(ca.failure == null and cb.failure == null);
        try t.expect(ca.fired and cb.fired and ca.retained);
        try t.expect(unit.code.phase == .released);
        try support.expectStack(p.a, &.{66});
        if (comptime @import("build_options").native_code_proof) {
            try t.expectEqual(@as(u64, 1), p.a.native_proof.handoff_returns);
            try t.expectEqual(@as(u64, 1), p.a.native_proof.mutation_checks);
            try t.expectEqual(@as(u64, 0), p.a.native_proof.invalid_executions);
        }
    }
}

test "D13 dynamic helpers preserve partial errors and failed PCs" {
    const sources = [_][]const u8{
        ": RUN -1 EXECUTE ;",
        ": RUN EXECUTE ;",
        ": RUN ['] BYE EXECUTE 99 ;",
        ": BAD DROP DROP DROP DROP DROP ; : RUN 1 ['] BAD EXECUTE 7 ;",
        "DEFER D : RUN D ;",
        ": RUN S\" FORGET RUN -1 THROW\" EVALUATE 7 ;",
        ": BAD -1 THROW ; : RUN ['] BAD ['] CATCH EXECUTE 7 ;",
    };
    for ([_]bool{ false, true }) |l0| for (sources, 0..) |source, index| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.mixed = index == 5;
        p.require_native = index == 5;
        p.a.native_product_bodies = true;
        p.a.native_force_l0 = l0;
        try define(p, source);
        try t.expectEqual(index == 5, native.lookup(p.a, p.a.lookup("RUN").?) != null);
        try p.run(&oa, &ob, "RUN");
        if (comptime @import("build_options").native_code_proof) try t.expectEqual(@as(u64, 0), p.a.native_proof.invalid_executions);
    };
}

test "D13 reused IDs and PCs cannot retain EXECUTE or DEFER native mappings" {
    for ([_]bool{ false, true }) |l0| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.require_native = false;
        p.a.native_product_bodies = true;
        p.a.native_force_l0 = l0;
        try define(p, "DEFER D : A 3 0 + 0 + ; ' A IS D : RUN D ['] A EXECUTE + ;");
        const id = p.a.lookup("A").?;
        const old = native.lookup(p.a, id).?;
        try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) == null);
        try p.run(&oa, &ob, "RUN");
        try support.expectStack(p.a, &.{6});
        p.a.data_depth = 0;
        p.b.data_depth = 0;
        try define(p, "FORGET A : A 9 0 + 0 + ; ' A IS D : RUN D ['] A EXECUTE + ;");
        const replacement = native.lookup(p.a, id).?;
        try t.expectEqual(id, p.a.lookup("A").?);
        try t.expectEqual(old.code.op_start, replacement.code.op_start);
        try t.expect(old.code.serial != replacement.code.serial);
        try t.expect(old.code.phase == .released);
        try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) == null);
        try p.run(&oa, &ob, "RUN");
        try support.expectStack(p.a, &.{18});
        if (comptime @import("build_options").native_code_proof) try t.expectEqual(@as(u64, 0), p.a.native_proof.invalid_executions);
    }
}
