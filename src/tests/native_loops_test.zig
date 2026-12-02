const std = @import("std");
const t = std.testing;
const forth = @import("../forth.zig");
const defs = @import("../core/defs.zig");
const native = @import("../core/native_code.zig");
const options = @import("build_options");
const support = @import("support.zig");
const Pair = @import("native_code_support.zig").Pair;

fn pair(oa: *support.Output, ob: *support.Output, product: bool, l0: bool, source: []const u8) !Pair {
    const p = try Pair.init(oa, ob, "");
    errdefer p.deinit();
    p.a.native_product_bodies = product;
    p.a.native_force_l0 = l0;
    for ([_]*forth.State{ p.a, p.b }) |m| {
        m.plain_calls = true;
        try m.interpretLine(source);
    }
    return p;
}

test "native loops L0 observed L1 and product L1 branches nesting calls and finite wrapping" {
    const cases = [_][]const u8{
        ": RUN 0 IF 7 ELSE 8 THEN ;",
        ": RUN -1 IF 7 ELSE 8 THEN ;",
        ": RUN 0 BEGIN DUP 3 < WHILE 1+ REPEAT ;",
        ": RUN 3 BEGIN 1- DUP 0= UNTIL ;",
        ": RUN 0 4 0 DO I + LOOP ;",
        ": RUN 0 2 0 DO 3 0 DO I J + + LOOP LOOP ;",
        ": RUN 1 0 DO LOOP 9 ;",
        ": RUN -9223372036854775807 9223372036854775807 DO I LOOP ;",
        ": LONGLEAF I 3 + 0 + ; : RUN 0 3 0 DO LONGLEAF + LOOP ;",
        ": LEAF I 3 + ; : RUN 0 3 0 DO LEAF + LOOP ;",
        ": RUN 1 3 * 7 + 65535 AND 3 LSHIFT 2 RSHIFT NEGATE 2/ ;",
    };
    for ([_]bool{ false, true }) |product| {
        for ([_]bool{ false, true }) |l0| {
            for (cases) |source| {
                var oa: support.Output = .{};
                var ob: support.Output = .{};
                const p = try pair(&oa, &ob, product, l0, source);
                defer p.deinit();
                var checked = p;
                if (!defs.debug_enabled and std.mem.startsWith(u8, source, ": LEAF I 3 + ;")) {
                    // keepsCalls() is debug-only: this short leaf is packed inline.
                    const rid = try p.a.lookupOrFail("RUN");
                    const w = p.a.words[rid];
                    var has_inline = false;
                    for (p.a.code[w.code_start..w.code_end]) |op| has_inline = has_inline or @import("../core/inline_calls.zig").isInline(op);
                    try t.expect(has_inline);
                    try t.expect(!p.a.native_cache.?.record(rid).?.origin);
                    try t.expect(native.lookup(p.a, rid) == null);
                    checked.require_native = false;
                }
                try checked.run(&oa, &ob, "RUN");
            }
        }
    }
}

test "native loops guards preserve all partial pops and loop capacity" {
    for ([_]bool{ false, true }) |product| {
        for ([_][]const u8{ ": RUN DO LOOP ;", ": RUN IF 7 THEN ;", ": RUN I ;", ": RUN J ;" }) |source| {
            for (0..3) |data_depth| {
                for (0..3) |loop_depth| {
                    var oa: support.Output = .{};
                    var ob: support.Output = .{};
                    const p = try pair(&oa, &ob, product, false, source);
                    defer p.deinit();
                    for ([_]*forth.State{ p.a, p.b }) |m| {
                        m.loop_stack = m.loop_stack[0..loop_depth];
                        // RUN's DO must fail on capacity; I/J exercise missing frames.
                        for (0..loop_depth) |i| m.loop_stack[i] = .{ .index = @intCast(i + 7), .limit = 10, .exit_pc = 0 };
                        m.loop_depth = loop_depth;
                        for (0..data_depth) |i| try m.push(@intCast(i + 1));
                    }
                    try p.run(&oa, &ob, "RUN");
                }
            }
        }
    }
}

test "native product guards each arithmetic and stack op at every depth including full" {
    const words = [_][]const u8{ "7", "DUP", "DROP", "SWAP", "OVER", "ROT", "NIP", "TUCK", "2DUP", "2DROP", "+", "-", "*", "=", "<>", "<", ">", "0=", "0<", "AND", "OR", "XOR", "INVERT", "NEGATE", "1+", "1-", "CELLS", "CELL+", "2*", "2/", "LSHIFT", "RSHIFT", "I", "J" };
    for (words) |word| {
        var text: [96]u8 = undefined;
        const source = try std.fmt.bufPrint(&text, ": RUN {s} ;", .{word});
        for (0..5) |depth| {
            var oa: support.Output = .{};
            var ob: support.Output = .{};
            const p = try pair(&oa, &ob, true, false, source);
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                m.data_stack = m.data_stack[0..4];
                for (0..depth) |i| try m.push(@intCast(i + 1));
                m.loop_stack[0] = .{ .index = 7, .limit = 9, .exit_pc = 0 };
                m.loop_stack[1] = .{ .index = 8, .limit = 9, .exit_pc = 0 };
                m.loop_depth = 2;
            }
            try p.run(&oa, &ob, "RUN");
        }
    }
}

test "native loops proof records branch do loop I J and checksum separately from L0" {
    if (comptime !options.native_code_proof or options.native_code != .l1) return error.SkipZigTest;
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try pair(&oa, &ob, false, false, ": RUN 0 2 0 DO 3 0 DO I J + + LOOP LOOP DUP IF 1+ ELSE 2 + THEN ;");
    defer p.deinit();
    try p.run(&oa, &ob, "RUN");
    try t.expectEqual(@as(forth.Cell, 10), p.a.data_stack[0]);
    inline for (.{ .do_loop, .loop, .index, .index_2, .branch_zero, .branch }) |kind| {
        try t.expect(p.a.native_proof.l1[@backingInt(@as(defs.OpKind, kind))] > 0);
        try t.expectEqual(@as(u64, 0), p.a.native_proof.l0[@backingInt(@as(defs.OpKind, kind))]);
    }
}

test "native loops no-native switch after publication keeps all native proof zero" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    var p = try pair(&oa, &ob, false, false, ": RUN 0 3 0 DO I + LOOP ;");
    defer p.deinit();
    p.a.no_native_code = true;
    p.require_native = false;
    try p.run(&oa, &ob, "RUN");
    if (comptime options.native_code_proof) try t.expectEqual(@as(u64, 0), p.a.native_proof.entries);
}

test "native product pending output error refuses session before mutation" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    var p = try pair(&oa, &ob, true, false, ": RUN DROP ;");
    defer p.deinit();
    p.require_native = false;
    for ([_]*forth.State{ p.a, p.b }) |m| {
        try m.push(5);
        m.output_error = -1;
    }
    try p.run(&oa, &ob, "RUN");
}

test "native constant calls read live values preserve capacity debug and L1 proof" {
    for ([_]bool{ false, true }) |product| {
        for ([_]bool{ false, true }) |l0| {
            for ([_][]const u8{
                "7 CONSTANT K : RUN K ;",
                "7 CONSTANT K : RUN 0 3 0 DO K + LOOP ;",
                "7 CONSTANT K : LEAF K ; : RUN LEAF ;",
            }) |source| {
                for (0..5) |capacity| {
                    var oa: support.Output = .{};
                    var ob: support.Output = .{};
                    const p = try pair(&oa, &ob, product, l0, source);
                    defer p.deinit();
                    const id = try p.a.lookupOrFail("K");
                    for ([_]*forth.State{ p.a, p.b }) |m| {
                        // A host-side change after publication proves a runtime read.
                        m.words[id].value = -19;
                        m.data_stack = m.data_stack[0..capacity];
                        if (capacity == 1) try m.push(23);
                        m.outer_pc = 123;
                    }
                    try p.run(&oa, &ob, "RUN");
                    try t.expectEqual(p.b.outer_pc, p.a.outer_pc);
                    if (defs.debug_enabled) try t.expectEqual(p.b.failed_pc, p.a.failed_pc);
                    if (comptime options.native_code_proof) {
                        if (!product and capacity == 2 and std.mem.eql(u8, source, "7 CONSTANT K : RUN K ;")) {
                            const count = if (!l0 and options.native_code == .l1) p.a.native_proof.l1[@backingInt(defs.OpKind.call)] else p.a.native_proof.l0[@backingInt(defs.OpKind.call)];
                            try t.expectEqual(@as(u64, 1), count);
                            try t.expectEqual(@as(forth.Cell, -19), p.a.data_stack[0]);
                        }
                    }
                }
            }
        }
    }
}

test "native constants keep other data and FORWARD calls ineligible" {
    const gen = @import("../core/native_codegen.zig");
    for ([_][]const u8{
        "VARIABLE K : RUN K ;",
        "CREATE K : RUN K ;",
        "FORWARD K : RUN K ; : K 7 ;",
    }) |source| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try pair(&oa, &ob, false, false, source);
        defer p.deinit();
        try t.expect(native.lookup(p.a, try p.a.lookupOrFail("RUN")) == null);
    }
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try pair(&oa, &ob, false, false, "7 CONSTANT K : RUN K ;");
    defer p.deinit();
    const id = try p.a.lookupOrFail("K");
    const op: defs.Op = .{ .kind = .call, .value = id };
    try t.expect(gen.constantCall(p.a, op));
    p.a.words[id].has_does = true;
    try t.expect(!gen.constantCall(p.a, op));
    p.a.words[id].has_does = false;
    p.a.words[id].kind = .array;
    try t.expect(!gen.constantCall(p.a, op));
    try t.expect(!gen.constantCall(p.a, .{ .kind = .call_colon, .value = id }));
    try t.expect(!gen.constantCall(p.a, .{ .kind = .call, .value = -1 }));
}

test "native constant redefinition preserves the original fixed word id" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try pair(&oa, &ob, false, false, "7 CONSTANT K : RUN K ; : K 9 ;");
    defer p.deinit();
    const rid = try p.a.lookupOrFail("RUN");
    const op = p.a.code[p.a.words[rid].code_start];
    try t.expectEqual(defs.OpKind.call, op.kind);
    try t.expect(op.value != try p.a.lookupOrFail("K"));
    try t.expectEqual(defs.WordKind.constant, p.a.words[@intCast(op.value)].kind);
    try p.run(&oa, &ob, "RUN");
    try t.expectEqual(@as(forth.Cell, 7), p.a.data_stack[0]);
}

// Stage 10: exercise failures beyond the first Op and compare unused slots too.
test "native product block suffix guards preserve middle op errors and mutations" {
    for ([_][]const u8{
        ": RUN 7 DROP DROP ;",     ": RUN DROP TUCK ;",  ": RUN DROP 2DUP ;",
        ": RUN DROP 7 DUP 2DUP ;", ": RUN SWAP ROT + ;", ": RUN 7 DROP 3 0 DO I + LOOP ;",
    }) |source| {
        for (0..7) |capacity| {
            for (0..capacity + 1) |initial| {
                var oa: support.Output = .{};
                var ob: support.Output = .{};
                const p = try pair(&oa, &ob, true, false, source);
                defer p.deinit();
                for ([_]*forth.State{ p.a, p.b }) |m| {
                    m.data_stack = m.data_stack[0..capacity];
                    for (0..initial) |i| try m.push(@intCast(i + 1));
                }
                try p.run(&oa, &ob, "RUN");
            }
        }
    }
}

test "native product reload after L0 calls mixed branch arrivals and exit PCs" {
    for ([_][]const u8{
        ": LEAF 4 5 + 0 + ; : RUN 1 LEAF + 2 * ;",
        ": LEAF 0 0 + 0 + ; : RUN 2 BEGIN 1- DUP IF LEAF DROP THEN DUP 0= UNTIL ;",
        ": LEAF DROP DROP 0 + 0 + ; : RUN 1 LEAF 8 ;",
        ": LEAF 7 0 + 0 + ; : RUN 1 IF LEAF ELSE 9 THEN 2 + ;",
        ": LEAF 7 0 + 0 + ; : RUN 0 IF LEAF ELSE 9 THEN 2 + ;",
        ": LEAF 7 0 + 0 + ; : RUN 1 LEAF EXIT 99 ;",
    }) |source| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.native_product_bodies = true;
        p.a.native_force_l0 = true;
        // Define the callee at L0, then generate its caller at product L1.
        const split = std.mem.indexOf(u8, source, ";").? + 1;
        for ([_]*forth.State{ p.a, p.b }) |m| {
            m.plain_calls = true;
            try m.interpretLine(source[0..split]);
        }
        p.a.native_force_l0 = false;
        for ([_]*forth.State{ p.a, p.b }) |m| try m.interpretLine(source[split..]);
        try p.run(&oa, &ob, "RUN");
        try t.expectEqual(p.b.outer_pc, p.a.outer_pc);
    }
}

test "native product natural terminal publishes end PC and explicit builtin outer PC" {
    for ([_]bool{ false, true }) |builtin| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.native_product_bodies = true;
        for ([_]*forth.State{ p.a, p.b }) |m| {
            try m.interpretLine(": RUN 7 8 + ;");
            const id = try m.lookupOrFail("RUN");
            const w = m.words[id];
            if (builtin) m.code[w.code_start + 2] = .{ .kind = .builtin, .value = @backingInt(defs.Builtin.add) };
            // Replace EXIT, forcing the generated natural-terminal path.
            m.code[w.code_end - 1] = .{ .kind = .literal, .value = 9 };
            m.outer_pc = 321;
        }
        const id = try p.a.lookupOrFail("RUN");
        native.onDefinition(p.a, id, true);
        try p.run(&oa, &ob, "RUN");
        try t.expectEqual(p.a.words[id].code_end, p.a.native_cache.?.session.running.pc);
        try t.expectEqual(p.b.outer_pc, p.a.outer_pc);
    }
}

test "native published hints match lookup and clear on all dictionary revocations" {
    if (comptime !native.available) return error.SkipZigTest;
    for ([_][]const u8{ "FORGET LEAF", "RESTORE" }) |revoke| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try pair(&oa, &ob, true, false, "MARKER RESTORE : LEAF 7 ; : VM 0 1 / ;");
        defer p.deinit();
        const id = try p.a.lookupOrFail("LEAF");
        try t.expect(p.a.native_published[id]);
        try t.expect(!p.a.native_published[try p.a.lookupOrFail("VM")]);
        try p.a.interpretLine(revoke);
        for (p.a.native_published) |hint| try t.expect(!hint);
        try t.expect(native.lookup(p.a, id) == null);
    }
}

const LoopFallback = struct {
    exit_pc: u16,
    fired: bool = false,
    fn observe(m: *forth.State, context: *anyopaque, after: bool) void {
        const c: *@This() = @ptrCast(@alignCast(context));
        if (!c.fired and after and m.native_cache.?.session.running.pc == c.exit_pc) {
            m.loop_stack[0].mode = .memory_up;
            c.fired = true;
        }
    }
};
test "native product L1 checked loop fallback L1 reload and shared branch target" {
    if (comptime options.native_code != .l1) return error.SkipZigTest;
    for ([_]bool{ false, true }) |fallback| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.native_product_bodies = true;
        p.a.native_force_l0 = true;
        for ([_]*forth.State{ p.a, p.b }) |m| {
            m.plain_calls = true;
            try m.interpretLine(": LEAF 3 DROP 0 0 + DROP ;");
        }
        p.a.native_force_l0 = false;
        for ([_]*forth.State{ p.a, p.b }) |m| {
            try m.interpretLine(": RUN LEAF 7 DROP 9 ;");
            const w = m.words[try m.lookupOrFail("RUN")];
            m.code[w.code_start + 2] = .{ .kind = .loop, .value = w.code_start + 1 };
            m.loop_stack[0] = .{ .index = 0, .limit = 2, .exit_pc = w.code_end, .stride = 1 };
            m.loop_depth = 1;
        }
        native.onDefinition(p.a, try p.a.lookupOrFail("RUN"), true);
        var context: LoopFallback = .{ .exit_pc = p.a.words[try p.a.lookupOrFail("LEAF")].code_end };
        if (fallback) {
            // Inject a supported checked-only mode at a helper boundary. The VM
            // starts with that mode; LEAF neither reads nor changes loop frames.
            p.a.native_test_observer = &LoopFallback.observe;
            p.a.native_test_context = &context;
            p.b.loop_stack[0].mode = .memory_up;
        }
        try p.run(&oa, &ob, "RUN");
        try support.expectStack(p.a, &.{ 7, 7, 9 });
        if (fallback) {
            try t.expect(context.fired);
            if (comptime options.native_code_proof) try t.expectEqual(@as(u64, 2), p.a.native_proof.l0[@backingInt(defs.OpKind.loop)]);
        }
    }
}

test "native published hints clear on image restore and failed publication stays absent" {
    if (comptime !native.available) return error.SkipZigTest;
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try pair(&oa, &ob, true, false, ": RUN 7 ;");
    defer p.deinit();
    const id = try p.a.lookupOrFail("RUN");
    try t.expect(p.a.native_published[id]);
    const image = try t.allocator.alloc(u8, try @import("../core/dictionary_image.zig").encodedSize(p.a));
    defer t.allocator.free(image);
    const size = try p.a.encodeImage(image);
    try p.a.restoreImage(image[0..size]);
    for (p.a.native_published) |hint| try t.expect(!hint);
    try t.expect(native.lookup(p.a, id) == null);
    p.b.no_native_code = false;
    p.b.native_limit = 8 * 1024 * 1024;
    p.b.native_fail_before_publish = true;
    try p.b.interpretLine(": FAIL-PUBLISH 8 ;");
    const failed = try p.b.lookupOrFail("FAIL-PUBLISH");
    try t.expect(!p.b.native_published[failed]);
    try t.expect(native.lookup(p.b, failed) == null);
}

// Stage 11: a suffix rejection must replay the successful prefix before the
// first failing loop Op, including DO's partial pops and later I/J failures.
test "native product loop suffix guards preserve middle failures and frame changes" {
    for ([_][]const u8{
        ": RUN 7 DROP 2 0 DO I DROP LOOP 9 ;",
        ": RUN 7 DROP I DROP J DROP 9 ;",
        ": RUN 7 DROP J DROP 9 ;",
        ": RUN 7 DROP 99 DROP 9 ;",
    }, 0..) |source, case| {
        for (0..3) |capacity| {
            for (0..capacity + 1) |initial| {
                var oa: support.Output = .{};
                var ob: support.Output = .{};
                const p = try pair(&oa, &ob, true, false, source);
                defer p.deinit();
                for ([_]*forth.State{ p.a, p.b }) |m| {
                    const w = m.words[try m.lookupOrFail("RUN")];
                    if (case == 3) m.code[w.code_start + 2] = .{ .kind = .loop, .value = w.code_start + 3 };
                    m.loop_stack = m.loop_stack[0..capacity];
                    m.loop_depth = initial;
                    for (m.loop_stack, 0..) |*frame, i| frame.* = .{ .index = @intCast(i + 7), .limit = @intCast(i + 8), .exit_pc = w.code_end };
                }
                if (case == 3) native.onDefinition(p.a, try p.a.lookupOrFail("RUN"), true);
                try p.run(&oa, &ob, "RUN");
                // Compare popped/unused loop slots as well as active frames.
                for (p.a.loop_stack, p.b.loop_stack) |a, b| try t.expectEqualDeep(b, a);
            }
        }
    }
}

test "native product cached loop frame survives nested DO I J and CL shifts" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try pair(&oa, &ob, true, false, ": RUN 0 2 0 DO 3 0 DO I 1 LSHIFT J + + I 1 RSHIFT DROP LOOP LOOP ;");
    defer p.deinit();
    try p.run(&oa, &ob, "RUN");
    try support.expectStack(p.a, &.{15});
}

const Stage11Mode = struct {
    exit_pc: u16,
    mode: @FieldType(defs.Loop, "mode"),
    fired: bool = false,
    fn observe(m: *forth.State, context: *anyopaque, after: bool) void {
        const c: *@This() = @ptrCast(@alignCast(context));
        if (!c.fired and after and m.native_cache.?.session.running.pc == c.exit_pc) {
            m.loop_stack[0].mode = c.mode;
            c.fired = true;
        }
    }
};
test "native product loop mode suffix fallback preserves prefix errors and continuations" {
    if (comptime options.native_code != .l1) return error.SkipZigTest;
    for ([_]@FieldType(defs.Loop, "mode"){ .countdown, .memory_up, .memory_down }) |mode| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.native_product_bodies = true;
        p.a.native_force_l0 = true;
        for ([_]*forth.State{ p.a, p.b }) |m| {
            m.plain_calls = true;
            try m.interpretLine(": LEAF 3 DROP 0 0 + DROP ;");
        }
        p.a.native_force_l0 = false;
        for ([_]*forth.State{ p.a, p.b }) |m| {
            try m.interpretLine(": RUN LEAF 7 DROP I DROP 99 9 ;");
            const w = m.words[try m.lookupOrFail("RUN")];
            m.code[w.code_start + 5] = .{ .kind = .loop, .value = w.code_start + 6 };
            m.loop_stack[0] = .{ .index = 1, .limit = 2, .exit_pc = w.code_end, .stride = 1 };
            m.loop_depth = 1;
        }
        native.onDefinition(p.a, try p.a.lookupOrFail("RUN"), true);
        var context: Stage11Mode = .{ .exit_pc = p.a.words[try p.a.lookupOrFail("LEAF")].code_end, .mode = mode };
        p.a.native_test_observer = &Stage11Mode.observe;
        p.a.native_test_context = &context;
        p.b.loop_stack[0].mode = mode;
        try p.run(&oa, &ob, "RUN");
        try t.expect(context.fired);
        for (p.a.loop_stack[0..1], p.b.loop_stack[0..1]) |a, b| try t.expectEqualDeep(b, a);
    }
}

test "native product tail position map and Windows unwind cover every range" {
    if (comptime !native.available or options.native_code != .l1) return error.SkipZigTest;
    const gen = @import("../core/native_codegen.zig");
    const abi = @import("../core/native_abi.zig");
    const windows = std.os.windows;
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try pair(&oa, &ob, true, false, ": RUN 0 2 0 DO 3 0 DO I J + + LOOP LOOP ;");
    defer p.deinit();
    const unit = native.lookup(p.a, try p.a.lookupOrFail("RUN")).?;
    try gen.buildPositionMap(&unit.map, unit.code.code_len);
    try t.expect(unit.map.entries[0] > unit.map.host_exit);
    if (comptime @import("../core/native_windows.zig").supported) {
        var stack: [16]usize align(16) = @splat(0);
        const sp = @intFromPtr(&stack);
        stack[abi.frame_size / 8] = 0x12345678;
        for (unit.map.ranges) |r| {
            if (r.role == .host_entry) continue;
            var base: usize = 0;
            var history = std.mem.zeroes(windows.UNWIND_HISTORY_TABLE);
            const pc = @intFromPtr(unit.code.memory.?.ptr) + r.start;
            const entry = windows.ntdll.RtlLookupFunctionEntry(pc, &base, &history) orelse return error.TestUnexpectedResult;
            try t.expectEqual(@as(u32, @intCast(unit.code.code_len)), entry.EndAddress);
            var context = std.mem.zeroes(windows.CONTEXT);
            context.setIp(pc);
            context.setSp(sp);
            var handler: ?windows.PVOID = null;
            var frame: usize = 0;
            _ = windows.ntdll.RtlVirtualUnwind(0, base, pc, entry, &context, &handler, &frame, null);
            try t.expectEqual(@as(usize, 0x12345678), context.getRegs().ip);
            try t.expectEqual(sp + 64, context.getRegs().sp);
        }
    }
    try p.run(&oa, &ob, "RUN");
}

test "native product tail guarded copies resume after every direct stack and integer op" {
    const words = [_][]const u8{ "7", "K", "DUP", "DROP", "SWAP", "OVER", "ROT", "NIP", "TUCK", "2DUP", "2DROP", "+", "-", "*", "=", "<>", "<", ">", "0=", "0<", "AND", "OR", "XOR", "INVERT", "NEGATE", "1+", "1-", "CELLS", "CELL+", "2*", "2/", "LSHIFT", "RSHIFT", "I", "J" };
    for (words) |word| {
        var text: [160]u8 = undefined;
        // The final DROP fails, so the entry must select the individually
        // guarded copy even though the first Op itself succeeds.
        const source = try std.fmt.bufPrint(&text, "7 CONSTANT K : RUN {s} DROP DROP DROP DROP DROP DROP DROP ;", .{word});
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try pair(&oa, &ob, true, false, source);
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            try m.push(1);
            try m.push(2);
            try m.push(3);
            try m.push(4);
            m.loop_stack[0] = .{ .index = 8, .limit = 10, .exit_pc = 0 };
            m.loop_stack[1] = .{ .index = 9, .limit = 10, .exit_pc = 0 };
            m.loop_depth = 2;
        }
        try p.run(&oa, &ob, "RUN");
    }
}
