//! L0 execution against the same executable's native-disabled fast VM.
const std = @import("std");
const t = std.testing;
const forth = @import("../forth.zig");
const defs = @import("../core/defs.zig");
const native = @import("../core/native_code.zig");
const support = @import("support.zig");
const Pair = @import("native_code_support.zig").Pair;
const proof = @import("build_options").native_code_proof;

const words = [_][]const u8{
    "DUP", "DROP", "SWAP",   "OVER",   "ROT",    "NIP", "TUCK", "2DUP",  "2DROP",
    "+",   "-",    "*",      "=",      "<>",     "<",   ">",    "0=",    "0<",
    "AND", "OR",   "XOR",    "INVERT", "NEGATE", "1+",  "1-",   "CELLS", "CELL+",
    "2*",  "2/",   "LSHIFT", "RSHIFT", "I",      "J",
};

test "native L0 each stack and integer word all insufficient depths and capacity" {
    for (words) |word| {
        var text: [96]u8 = undefined;
        const source = try std.fmt.bufPrint(&text, ": RUN {s} ;", .{word});
        for (0..5) |depth| {
            var oa: support.Output = .{};
            var ob: support.Output = .{};
            const p = try Pair.init(&oa, &ob, source);
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                m.data_stack = m.data_stack[0..4];
                for (0..depth) |i| try m.push(@intCast(i + 1));
            }
            try p.run(&oa, &ob, "RUN");
        }
    }
}

test "native L0 literal capacity and no replay after partial pop" {
    for ([_][]const u8{ ": RUN 7 ;", ": RUN 9 + 71 ;", ": RUN 9 NIP 71 ;", ": RUN 9 0 DO LOOP 71 ;" }) |source| {
        for (0..5) |depth| {
            var oa: support.Output = .{};
            var ob: support.Output = .{};
            const p = try Pair.init(&oa, &ob, source);
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                m.data_stack = m.data_stack[0..4];
                for (0..depth) |i| try m.push(@intCast(i + 1));
            }
            try p.run(&oa, &ob, "RUN");
        }
    }
}

test "native L0 integer wrapping sign shift boundaries and deterministic operands" {
    const edge = [_]forth.Cell{ std.math.minInt(forth.Cell), std.math.maxInt(forth.Cell), -65, -1, 0, 1, 63, 64, 65 };
    for (words[9..31]) |word| {
        var text: [96]u8 = undefined;
        const source = try std.fmt.bufPrint(&text, ": RUN {s} ;", .{word});
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        var seed: u64 = 0x156304;
        for (0..32) |i| {
            seed = seed *% 6364136223846793005 +% 1;
            const a: forth.Cell = if (i < edge.len) edge[i] else @bitCast(seed);
            seed = seed *% 6364136223846793005 +% 1;
            const b: forth.Cell = if (i < edge.len) edge[edge.len - 1 - i] else @bitCast(seed);
            for ([_]*forth.State{ p.a, p.b }) |m| {
                m.data_depth = 0;
                try m.push(a);
                try m.push(b);
            }
            try p.run(&oa, &ob, "RUN");
        }
    }
}

test "native L0 branches normal nested loops wrap exit and natural terminal" {
    const cases = [_][]const u8{
        ": RUN 0 IF 7 ELSE 8 THEN ;",
        ": RUN -1 IF 7 ELSE 8 THEN ;",
        ": RUN IF 7 THEN ;",
        ": RUN 3 BEGIN 1- DUP 0= UNTIL ;",
        ": RUN 0 4 0 DO I + LOOP ;",
        ": RUN 0 2 0 DO 3 0 DO I J + + LOOP LOOP ;",
        ": RUN -9223372036854775808 9223372036854775807 DO LOOP 9 ;",
        ": RUN 7 EXIT 9 ;",
        ": RUN 0 1 0 DO LOOP ;",
        ": RUN ;",
    };
    for (cases) |source| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
    }
    // Test-only Op changes are made before republishing a fresh immutable unit.
    for (0..3) |variant| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, ": RUN 1 ;");
        defer p.deinit();
        const id = p.a.lookup("RUN").?;
        for ([_]*forth.State{ p.a, p.b }) |m| {
            const w = m.words[id];
            m.code[w.code_start] = switch (variant) {
                0 => .{ .kind = .branch, .value = w.code_end },
                1 => .{ .kind = .loop, .value = w.code_start },
                else => .{ .kind = .literal, .value = 1 },
            };
            if (variant == 2) m.code[w.code_end - 1] = .{ .kind = .literal, .value = 8 };
        }
        native.onDefinition(p.a, id, true);
        try p.run(&oa, &ob, "RUN");
    }
}

test "native L0 DO partial pops loop capacity and I J existing frames" {
    for (0..7) |variant| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, if (variant < 4) ": RUN DO LOOP ;" else if (variant == 4) ": RUN I ;" else ": RUN J ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            if (variant < 4) {
                if (variant >= 1) try m.push(3);
                if (variant >= 2) try m.push(2);
                if (variant == 2) m.loop_stack = m.loop_stack[0..0];
            } else {
                const depth: usize = if (variant == 4) 1 else variant - 5;
                for (0..depth) |i| m.loop_stack[i] = .{ .index = @intCast(i + 7), .limit = 10, .exit_pc = 0 };
                m.loop_depth = depth;
            }
        }
        try p.run(&oa, &ob, "RUN");
    }
}

test "native L0 explicit builtin encodings preserve pending output error precedence" {
    for (0..3) |variant| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, ": RUN DROP ;");
        defer p.deinit();
        const id = p.a.lookup("RUN").?;
        for ([_]*forth.State{ p.a, p.b }) |m| {
            m.output_error = -1;
            try m.push(5);
            m.code[m.words[id].code_start] = switch (variant) {
                0 => .{ .kind = .drop },
                1 => .{ .kind = .builtin, .value = @backingInt(defs.Builtin.drop) },
                else => .{ .kind = .call_builtin, .value = m.lookup("DROP").? },
            };
        }
        native.onDefinition(p.a, id, true);
        try p.run(&oa, &ob, "RUN");
    }
}

test "native L0 VM guards no native counted halted and colon rejection" {
    for (0..6) |variant| {
        if (variant == 2 and !defs.debug_enabled) continue;
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        var p = try Pair.init(&oa, &ob, ": LEAF 1 2 + 3 + 4 + ; : RUN LEAF . ;");
        defer p.deinit();
        p.require_native = false;
        if (variant < 5) {
            for ([_]*forth.State{ p.a, p.b }) |m| {
                switch (variant) {
                    0 => m.no_native_code = true,
                    1 => m.in_counted = true,
                    2 => {
                        m.step_limit = 100;
                        m.resetSteps();
                    },
                    3 => m.halted = true,
                    4 => if (comptime native.available) {
                        m.native_blocked = true;
                    },
                    else => unreachable,
                }
            }
            try p.run(&oa, &ob, "LEAF");
        } else {
            try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) == null);
            try p.run(&oa, &ob, "RUN");
        }
    }
}

test "native proof counts executed operation kinds and single failure exit" {
    if (comptime !proof) return error.SkipZigTest;
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try Pair.init(&oa, &ob, ": RUN 1 DUP + DROP 9 NIP 71 ;");
    defer p.deinit();
    try p.run(&oa, &ob, "RUN");
    try t.expectEqual(@as(u64, 2), p.a.native_proof.l0[@backingInt(defs.OpKind.literal)] + p.a.native_proof.l1[@backingInt(defs.OpKind.literal)]);
    try t.expectEqual(@as(u64, 1), p.a.native_proof.l0[@backingInt(defs.OpKind.nip)] + p.a.native_proof.l1[@backingInt(defs.OpKind.nip)]);
    try t.expectEqual(@as(u64, 6), p.a.native_proof.total());
    try t.expectEqual(@as(u64, 1), p.a.native_proof.vm[@backingInt(native.Reason.failure)]);
    try t.expectEqual(p.a.words[p.a.lookup("RUN").?].code_start + 6, p.a.native_proof.last_pc);
}

const Trace = struct {
    const Snapshot = struct { running: forth.State.Running, data: usize, loops: usize, frames: usize, calls: usize, after: bool, pending: bool, loop: ?defs.Loop, caller: forth.State.Running };
    snapshots: [32]Snapshot = undefined,
    len: usize = 0,
    fn observe(m: *forth.State, context: *anyopaque, after: bool) void {
        const self: *Trace = @ptrCast(@alignCast(context));
        const session = &m.native_cache.?.session;
        std.debug.assert(self.len < self.snapshots.len);
        self.snapshots[self.len] = .{ .running = session.running, .data = m.data_depth, .loops = m.loop_depth, .frames = m.frame_depth, .calls = m.call_depth, .after = after, .pending = session.pending_error != null, .loop = if (m.loop_depth == 0) null else m.loop_stack[m.loop_depth - 1], .caller = if (m.frame_depth == 0) .{ .pc = 0, .end_pc = 0, .defining_word = null } else m.frames[m.frame_depth - 1] };
        self.len += 1;
    }
};

test "native helper boundaries publish Running depths and caller before error cleanup" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try Pair.init(&oa, &ob, ": RUN 3 2 DO I DROP LOOP 9 NIP ;");
    defer p.deinit();
    var trace: Trace = .{};
    p.a.native_test_observer = &Trace.observe;
    p.a.native_test_context = &trace;
    try p.run(&oa, &ob, "RUN");
    const w = p.a.words[p.a.lookup("RUN").?];
    const depths = [_]usize{ 1, 2, 0, 1, 0, 0, 1, 0 };
    try t.expectEqual(depths.len * 2, trace.len);
    for (depths, 0..) |depth, i| {
        const before = trace.snapshots[i * 2];
        const after = trace.snapshots[i * 2 + 1];
        try t.expect(!before.after and after.after);
        try t.expectEqual(w.code_start + i + 1, before.running.pc);
        try t.expectEqual(w.code_end, before.running.end_pc);
        try t.expectEqual(@as(?u16, p.a.lookup("RUN").?), before.running.defining_word);
        try t.expectEqual(depth, after.data);
        try t.expectEqual(@as(usize, 1), after.calls);
        try t.expectEqual(@as(usize, if (defs.debug_enabled) 1 else 0), after.frames);
        try t.expectEqualDeep(before.caller, after.caller);
        try t.expectEqual(i == depths.len - 1, after.pending);
        try t.expectEqual(@as(usize, if (i >= 2 and i < 5) 1 else 0), after.loops);
        if (after.loop) |loop| {
            try t.expectEqual(@as(forth.Cell, 2), loop.index);
            try t.expectEqual(@as(forth.Cell, 3), loop.limit);
            try t.expectEqual(w.code_start + 6, loop.exit_pc);
            try t.expect(loop.mode == .normal);
        }
    }
}

test "native worker counted reentry and non-normal loop entries stay in VM" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try Pair.init(&oa, &ob, ": RUN 7 ;");
    defer p.deinit();
    const id = p.a.lookup("RUN").?;
    const w = p.a.words[id];
    const initial: forth.State.Running = .{ .pc = w.code_start, .end_pc = w.code_end, .defining_word = id };
    var running = initial;
    try t.expectEqual(native.Result.resume_vm, try native.tryRun(p.a, &running, 0, false, true));
    try t.expectEqual(native.Result.resume_vm, try native.tryRun(p.a, &running, 0, true, false));
    p.a.native_cache.?.session.active = true;
    try t.expectEqual(native.Result.resume_vm, try native.tryRun(p.a, &running, 0, false, false));
    p.a.native_cache.?.session.active = false;
    p.a.loop_stack[0] = .{ .index = 3, .limit = 0, .exit_pc = 0, .mode = .countdown };
    p.a.loop_depth = 1;
    try t.expectEqual(native.Result.resume_vm, try native.tryRun(p.a, &running, 0, false, false));
    p.a.loop_depth = 0;
    if (defs.debug_enabled) {
        p.a.tracing = true;
        try t.expectEqual(native.Result.resume_vm, try native.tryRun(p.a, &running, 0, false, false));
        p.a.tracing = false;
        p.a.cell_watch_count = 1;
        try t.expectEqual(native.Result.resume_vm, try native.tryRun(p.a, &running, 0, false, false));
        p.a.cell_watch_count = 0;
        p.a.stepper = .armed;
        try t.expectEqual(native.Result.resume_vm, try native.tryRun(p.a, &running, 0, false, false));
        p.a.stepper = .off;
    }
    try t.expectEqualDeep(initial, running);
    try t.expectEqual(@as(usize, 0), p.a.data_depth);
    if (comptime proof) try t.expectEqual(@as(u64, 0), p.a.native_proof.total());
}

test "native VM pending caller accepts a natural-end native callee" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    var p = try Pair.init(&oa, &ob, ": LEAF 1 2 + 3 + ; : RUN LEAF 9 1 1 / DROP ;");
    defer p.deinit();
    p.mixed = true;
    p.a.fast_loop_test_mode = true;
    const id = p.a.lookup("LEAF").?;
    for ([_]*forth.State{ p.a, p.b }) |m| {
        // A natural-end callee forces the fast loop to hand off after entry.
        m.code[m.words[id].code_end - 1] = .{ .kind = .literal, .value = 8 };
    }
    native.onDefinition(p.a, id, true);
    try p.run(&oa, &ob, "RUN");
    try support.expectStack(p.a, &.{ 6, 8, 9 });
    try t.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
}
