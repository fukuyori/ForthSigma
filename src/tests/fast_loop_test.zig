//! Runs the fast loop and the existing uncounted loop on separate States and compares them.
const std = @import("std");
const forth = @import("../forth.zig");
const defs = @import("../core/defs.zig");
const calls = @import("../core/inline_calls.zig");
const support = @import("support.zig");
const Pair = struct {
    a: *forth.State,
    b: *forth.State,
    fn init(oa: *support.Output, ob: *support.Output, source: []const u8) !Pair {
        const a = try support.createMachine(oa);
        errdefer support.destroyMachine(a);
        const b = try support.createMachine(ob);
        errdefer support.destroyMachine(b);
        // Fill the unused area too, so writes made just before a failure are compared.
        @memset(a.data_stack, 0);
        @memset(b.data_stack, 0);
        try a.interpretLine(source);
        try b.interpretLine(source);
        a.fast_loop_test_mode = true;
        b.fast_loop_test_mode = false;
        return .{ .a = a, .b = b };
    }
    fn deinit(p: Pair) void {
        support.destroyMachine(p.b);
        support.destroyMachine(p.a);
    }
    fn run(p: Pair, oa: *support.Output, ob: *support.Output, name: []const u8) !void {
        const ra = p.a.executeWord(try p.a.lookupOrFail(name));
        const rb = p.b.executeWord(try p.b.lookupOrFail(name));
        if (rb) |_| {
            try ra;
        } else |err| {
            try std.testing.expectError(err, ra);
        }
        inline for (.{ "data_depth", "return_depth", "float_depth", "loop_depth", "frame_depth", "call_depth", "catch_depth", "locals_top", "throw_code", "halted", "code_count", "word_count", "data_here", "output_error" }) |field| {
            try std.testing.expectEqual(@field(p.b, field), @field(p.a, field));
        }
        try std.testing.expectEqualSlices(forth.Cell, p.b.data_stack, p.a.data_stack);
        try std.testing.expectEqualSlices(forth.Cell, p.b.return_stack[0..p.b.return_depth], p.a.return_stack[0..p.a.return_depth]);
        try std.testing.expectEqualSlices(forth.Float, p.b.float_stack[0..p.b.float_depth], p.a.float_stack[0..p.a.float_depth]);
        for (p.a.loop_stack[0..p.a.loop_depth], p.b.loop_stack[0..p.b.loop_depth]) |a, b| try std.testing.expectEqualDeep(b, a);
        try std.testing.expectEqualSlices(u8, p.b.memory[0..@intCast(p.b.data_here)], p.a.memory[0..@intCast(p.a.data_here)]);
        try std.testing.expectEqualSlices(u8, p.b.memory[@intCast(p.b.sizes.localsBase())..@intCast(p.b.locals_top)], p.a.memory[@intCast(p.a.sizes.localsBase())..@intCast(p.a.locals_top)]);
        for (p.a.code[0..p.a.code_count], p.b.code[0..p.b.code_count]) |a, b| try std.testing.expectEqualDeep(b, a);
        try std.testing.expectEqualSlices(u8, ob.bytes[0..ob.len], oa.bytes[0..oa.len]);
        if (defs.debug_enabled) {
            try std.testing.expectEqual(p.b.failed_pc, p.a.failed_pc);
            try std.testing.expectEqual(p.b.backtrace_total, p.a.backtrace_total);
            try std.testing.expectEqualSlices(u16, p.b.backtrace[0..p.b.backtrace_count], p.a.backtrace[0..p.a.backtrace_count]);
        }
        try std.testing.expect(p.a.fast_loop_test_entries != 0);
        try std.testing.expectEqual(@as(usize, 0), p.b.fast_loop_test_entries);
    }
};
test "fast loop kernels calls recursion handoff and errors" {
    const cases = [_][]const u8{
        ": RUN 1 100 0 DO 3 * 7 + 65535 AND LOOP ;",
        "VARIABLE V 7 CONSTANT K : RUN 0 V ! 100 0 DO K V +! LOOP V @ ;",
        ": RUN 0 100 0 DO I 7 AND + LOOP ;",
        ": SHORT 2 + ; : RUN 40 SHORT ;",
        ": INNER 1 2 + 3 + 4 + 5 + ; : RUN INNER INNER + ;",
        ": REC RECURSE ; : RUN REC ;",
        ": RUN 7 . 8 ;",
        ": RUN 7 2 0 DO I LOOP ;",
        ": RUN 100 0 DO LOOP 0 ;",
        ": INNER 7 0 DO LOOP ; : RUN 5 0 DO INNER LOOP 0 ;",
        ": RUN -9223372036854775808 9223372036854775807 DO LOOP 0 ;",
        ": REC DUP IF 1- RECURSE THEN ; : RUN 10 REC ;",
        ": INNER DUP . ; : RUN 7 INNER 2 + ;",
        ": RUN 1 + ;",
        ": RUN 1 -1 ! ;",
        ": RUN I ;",
        ": RUN @ ;",
        ": RUN 9 + ;",
        ": INNER 1 2 + ; : MID INNER ; : RUN MID MID + ;",
        ": OK 7 ; : RUN ['] OK CATCH ;",
        ": BAD 1 + ; : RUN ['] BAD CATCH ;",
        ": INNER { X } X ; : RUN 7 INNER 2 + ;",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
    }
}
test "fast loop inline guards and forgotten data words" {
    for (0..4) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, ": SMALL 1 + ; : RUN 40 SMALL ; 11 CONSTANT OLD");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            const run = m.words[try m.lookupOrFail("RUN")];
            const small = try m.lookupOrFail("SMALL");
            if (variant < 3) {
                m.code[run.code_start + 1] = .{ .kind = .call_colon, .value = calls.operand(if (variant == 1) @intCast(m.word_count) else small, 2, if (variant == 2) @intCast(m.frames.len) else 1) };
            } else {
                const old = try m.lookupOrFail("OLD");
                m.code[run.code_start] = .{ .kind = .call, .value = old };
                try m.interpretLine("FORGET OLD");
            }
        }
        try p.run(&oa, &ob, "RUN");
    }
}
test "fast loop natural ends branch handoff and current data dictionary" {
    for (0..7) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, "7 CONSTANT K VARIABLE V CREATE C : INNER 3 ; : RUN 0 ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            const run = m.words[try m.lookupOrFail("RUN")];
            if (variant < 3) {
                const names = [_][]const u8{ "K", "V", "C" };
                m.code[run.code_start] = .{ .kind = .call, .value = try m.lookupOrFail(names[variant]) };
            } else if (variant == 3) {
                const inner = m.words[try m.lookupOrFail("INNER")];
                m.code[inner.code_end - 1] = .{ .kind = .literal, .value = 7 };
                m.code[run.code_start] = .{ .kind = .call, .value = try m.lookupOrFail("INNER") };
            } else if (variant == 4) {
                m.code[run.code_start] = .{ .kind = .literal, .value = 1 };
                m.code[run.code_end - 1] = .{ .kind = .literal, .value = 7 };
            } else {
                try m.interpretLine(": BR 1 0 DO LOOP ;");
                const br = m.words[try m.lookupOrFail("BR")];
                m.code[br.code_end - 2].value = if (variant == 5) br.code_end else br.code_start - 1;
                // The branch lands on end_pc and is handed over; the loop goes on.
                m.code[br.code_start].value = 2;
            }
        }
        try p.run(&oa, &ob, if (variant >= 5) "BR" else "RUN");
        if (variant >= 3) try std.testing.expect(p.a.fast_loop_test_handoffs != 0);
    }
}

test "fast inline guards capacity partial consumption CATCH and FORGET" {
    for (0..10) |scenario| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, "7 CONSTANT K : SHORT 2 + ; : RUN 1 SHORT ; : BAD 1 + ; : CAUGHT ['] BAD CATCH ; : REC RECURSE ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            const run = m.words[try m.lookupOrFail("RUN")];
            const short = try m.lookupOrFail("SHORT");
            switch (scenario) {
                0, 1 => {
                    m.code[run.code_start] = .{ .kind = .call_colon, .value = calls.operand(if (scenario == 0) m.word_count else short, 1, if (scenario == 0) 1 else @intCast(m.frames.len)) };
                },
                2 => {
                    m.code[run.code_start] = .{ .kind = .add };
                },
                3 => {
                    m.data_depth = m.data_stack.len;
                },
                4 => {
                    m.code[run.code_start] = .{ .kind = .call, .value = short };
                    m.words[short].code_end = m.words[short].code_start;
                },
                5 => {
                    m.code[run.code_start] = .{ .kind = .index };
                },
                6 => {
                    m.code[run.code_start] = .{ .kind = .fetch };
                    try m.push(-1);
                },
                7 => {
                    m.code[run.code_start] = .{ .kind = .store };
                    try m.push(9);
                    try m.push(-1);
                },
                8 => {
                    m.code[run.code_start] = .{ .kind = .do_loop };
                    m.loop_depth = m.loop_stack.len;
                    for (m.loop_stack) |*f| f.* = .{ .index = 0, .limit = 1, .exit_pc = 0 };
                    try m.push(2);
                    try m.push(0);
                },
                else => {},
            }
        }
        try p.run(&oa, &ob, if (scenario == 9) "CAUGHT" else "RUN");
    }
}
test "fast call validates current dictionary after FORGET and reuse" {
    var oa = support.Output{};
    var ob = support.Output{};
    const p = try Pair.init(&oa, &ob, ": RUN 0 ; 11 CONSTANT OLD");
    defer p.deinit();
    for ([_]*forth.State{ p.a, p.b }) |m| {
        const run = m.words[try m.lookupOrFail("RUN")];
        m.code[run.code_start] = .{ .kind = .call, .value = try m.lookupOrFail("OLD") };
        try m.interpretLine("FORGET OLD");
    }
    try p.run(&oa, &ob, "RUN");
    for ([_]*forth.State{ p.a, p.b }) |m| {
        m.clearBacktrace();
        try m.interpretLine("23 CONSTANT NEW");
    }
    try p.run(&oa, &ob, "RUN");
}

test "fast halted and output error hand off without repeating operations" {
    for ([_]bool{ false, true }) |halted| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, ": RUN 7 . 8 ;");
        defer p.deinit();
        p.a.halted = halted;
        p.b.halted = halted;
        if (!halted) {
            oa.host_fails = true;
            ob.host_fails = true;
        }
        try p.run(&oa, &ob, "RUN");
        try std.testing.expect(p.a.fast_loop_test_handoffs != 0);
    }
}

// When CATCH returns normally but cannot push 0, compare the returned PC and depths.
test "fast loop CATCH return overflow preserves restored state" {
    var oa = support.Output{};
    var ob = support.Output{};
    const p = try Pair.init(&oa, &ob, ": FULL 1 2 ; : RUN ['] FULL CATCH ;");
    defer p.deinit();
    p.a.data_depth = p.a.data_stack.len - 2;
    p.b.data_depth = p.b.data_stack.len - 2;
    try p.run(&oa, &ob, "RUN");
}

// Without forcing a loop: the entry chooses as the product does.
test "runtime no-fast-loop disables fast entry" {
    var output = support.Output{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    try machine.interpretLine(": RUN 0 10 0 DO I + LOOP ;");
    machine.fast_loop_test_entries = 0;
    try machine.executeWord(try machine.lookupOrFail("RUN"));
    try std.testing.expectEqual(@import("build_options").fast_loop, machine.fast_loop_test_entries != 0);
    try std.testing.expectEqual(@as(forth.Cell, 45), try machine.pop());
    machine.no_fast_loop = true;
    machine.fast_loop_test_entries = 0;
    try machine.executeWord(try machine.lookupOrFail("RUN"));
    try std.testing.expectEqual(@as(usize, 0), machine.fast_loop_test_entries);
    try std.testing.expectEqual(@as(forth.Cell, 45), try machine.pop());
}
