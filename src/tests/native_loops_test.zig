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

test "native constants keep other data and dynamic word calls ineligible" {
    const gen = @import("../core/native_codegen.zig");
    for ([_][]const u8{
        "VARIABLE K : RUN K ;",
        "CREATE K : RUN K ;",
        "DEFER K : RUN K ;",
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
