//! Runs the fast loop and the existing uncounted loop on separate States and compares them.
const std = @import("std");
const forth = @import("../forth.zig");
const defs = @import("../core/defs.zig");
const calls = @import("../core/inline_calls.zig");
const support = @import("support.zig");
const Pair = @import("fast_loop_support.zig").Pair;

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
        if (halted) try std.testing.expect(p.a.fast_loop_test_handoffs != 0);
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
    // This VM test rewrites Ops or asserts VM dispatch directly.
    machine.no_native_code = true;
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
test "S2 early exits quotations anonymous DOES and inline ranges" {
    const cases = [_][]const u8{
        ": RUN 3 EXIT 9 10 + ;",
        ": TARGET 7 ; : RUN ['] TARGET EXECUTE-EXIT 99 ;",
        ": RUN 1 ?EXIT 9 10 + ;",
        ": RUN 0 ?EXIT 9 10 + ;",
        ": RUN [: 7 EXIT 99 ;] EXECUTE 8 ;",
        ": RUN [: [: 7 ;] ;] EXECUTE EXECUTE 8 ;",
        ":NONAME 7 EXIT 99 ; CONSTANT ACTION : RUN ACTION EXECUTE 8 ;",
        ": MK CREATE , DOES> @ 1+ ; 41 MK ITEM : RUN ITEM 8 ;",
        "CREATE LATE : USE-LATE LATE ; : ATTACH DOES> DROP 99 ; : RUN ATTACH USE-LATE ;",
        ": SMALL 1 2 + ; : RUN SMALL 4 + ;",
        ": BAD 1 + ; : RUN [: BAD ;] EXECUTE ;",
        ":NONAME 1 + ; CONSTANT ACTION : RUN ACTION EXECUTE ;",
        ": MK CREATE DOES> DROP 1 + ; MK ITEM : RUN ITEM ;",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
    }
}

test "S2 empty natural branch and LEAVE boundaries" {
    for (0..10) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, ": INNER 3 4 + ; : RUN 0 ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            const id = try m.lookupOrFail("INNER");
            const inner = m.words[id];
            const run = m.words[try m.lookupOrFail("RUN")];
            m.code[run.code_start] = .{ .kind = .call, .value = id };
            switch (variant) {
                0 => m.words[id].code_end = inner.code_start,
                1 => m.code[inner.code_end - 1] = .{ .kind = .literal, .value = 8 },
                2, 3, 4, 5 => {
                    m.code[inner.code_start] = .{ .kind = if (variant < 4) .branch else .branch_zero, .value = @intCast(inner.code_end + (variant % 2)) };
                    if (variant >= 4) try m.push(0);
                },
                6, 7 => {
                    // LEAVE uses the frame's destination, including destinations beyond the range.
                    m.code[inner.code_start] = .{ .kind = .leave };
                    m.loop_stack[0] = .{ .index = 0, .limit = 2, .exit_pc = inner.code_end + @as(u16, @intCast(variant % 2)) };
                    m.loop_depth = 1;
                },
                8 => {
                    // A taken LOOP updates its frame before handing over at end_pc.
                    m.code[inner.code_start] = .{ .kind = .loop, .value = inner.code_end };
                    m.loop_stack[0] = .{ .index = 0, .limit = 2, .exit_pc = inner.code_end };
                    m.loop_depth = 1;
                },
                9 => {
                    // An unfinished range with an end beyond code_count remains a slow range.
                    m.code_count = inner.code_end - 1;
                },
                else => unreachable,
            }
        }
        try p.run(&oa, &ob, "RUN");
        try std.testing.expect(p.a.fast_loop_test_handoffs != 0);
    }
}

test "S2 mutation during execution FORGET MARKER reuse and caller overwrite" {
    const cases = [_][]const u8{
        ": A 1+ ; : RUN S\" FORGET A\" EVALUATE 10 A . ;",
        "MARKER M : A 1+ ; : RUN M 10 A . ;",
        ": A 1+ ; : BODY A A ; : RUN S\" FORGET A\" EVALUATE 10 BODY . ;",
        "MARKER M : A 1+ ; : BODY A A ; : RUN M 10 BODY . ;",
        ": A 1+ ; : RUN S\" FORGET A 23 CONSTANT NEW\" EVALUATE 10 A ;",
        ": A 1+ ; : RUN S\" FORGET A : NEW 42 ; : OTHER 43 ;\" EVALUATE 10 A ;",
        ": A 1+ ; : RUN S\" FORGET A : NEW 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 ;\" EVALUATE 10 A ;",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        try std.testing.expect(p.a.fast_loop_test_handoffs != 0);
    }
}

test "S2 u16 edge explicit and natural return" {
    for (0..3) |ending| {
        for ([_]forth.Cell{ 0, 1 }) |flag| {
            var oa = support.Output{};
            var ob = support.Output{};
            const p = try Pair.init(&oa, &ob, ": EDGE DUP IF DROP 41 ELSE DROP 42 THEN ; : RUN 0 ;");
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                const id = try m.lookupOrFail("EDGE");
                const edge = m.words[id];
                const caller = m.words[try m.lookupOrFail("RUN")];
                const end = @import("../core/memory_map.zig").max_code;
                const start: u16 = @intCast(end - (edge.code_end - edge.code_start));
                @memcpy(m.code[start..end], m.code[edge.code_start..edge.code_end]);
                for (m.code[start..end]) |*op| {
                    if (op.kind == .branch or op.kind == .branch_zero) op.value += start - edge.code_start;
                }
                m.words[id].code_start = start;
                m.words[id].code_end = end;
                m.code_count = end;
                m.code[caller.code_start] = .{ .kind = .call, .value = id };
                if (ending == 1) m.code[end - 1] = .{ .kind = .literal, .value = 7 };
                if (ending == 2) {
                    m.code[end - 2] = .{ .kind = .add };
                    m.data_depth = 0;
                }
                try m.push(flag);
            }
            try p.run(&oa, &ob, "RUN");
        }
    }
}

test "S2 restored SAVESYS payload ranges" {
    try support.skipWithout(&.{.image});
    for (0..4) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        var saved_output = support.Output{};
        const source = try support.createMachine(&saved_output);
        defer support.destroyMachine(source);
        try source.interpretLine(": INNER 3 4 + 5 + 6 + ; : RUN INNER [: 8 ;] EXECUTE ;");
        source.fast_loop_test_mode = true;
        try source.executeWord(try source.lookupOrFail("RUN"));
        try std.testing.expect(source.fast_loop_test_entries != 0);
        try source.interpretLine("SAVESYS s2.exe");
        const inner = try source.lookupOrFail("INNER");
        const word = source.words[inner];
        switch (variant) {
            0 => {},
            1 => source.words[inner].code_end = word.code_start,
            2 => source.code[word.code_end - 1] = .{ .kind = .literal, .value = 9 },
            3 => source.code[word.code_start] = .{ .kind = .branch, .value = word.code_end },
            else => unreachable,
        }
        const image = try std.testing.allocator.alloc(u8, forth.State.imageCapacity(.small));
        defer std.testing.allocator.free(image);
        const length = try source.encodeImage(image);
        try p.a.restoreImage(image[0..length]);
        try p.b.restoreImage(image[0..length]);
        try p.run(&oa, &ob, "RUN");
    }
}

test "S2 live backtrace output at nested boundaries" {
    try support.skipWithout(&.{.debug});
    for ([_][]const u8{
        ": INNER ~~BT ; : OUTER INNER ; : RUN 5 OUTER ;",
        ": RUN [: ~~BT ;] EXECUTE ;",
        ":NONAME ~~BT ; CONSTANT ACTION : RUN ACTION EXECUTE ;",
        ": MK CREATE DOES> DROP ~~BT ; MK ITEM : RUN ITEM ;",
        ": SMALL 1 2 + ; : RUN SMALL ~~BT ;",
        ": INNER ~~BT ; : RUN S\" INNER\" EVALUATE ;",
    }) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        try std.testing.expect(oa.stderr_len != 0);
    }
}

test "S2 quotation and anonymous bodies enter fast independently" {
    for ([_][]const u8{
        ": RUN [: 7 EXIT 99 ;] DROP 8 ;",
        ": RUN [: 0 ?EXIT 9 ;] DROP 8 ;",
        ":NONAME 7 EXIT 99 ; CONSTANT ACTION : RUN ACTION EXECUTE ;",
        ": RUN [: 1 + ;] DROP 8 ;",
    }) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        // Every colon range is entered directly, including the anonymous inner ranges.
        for (p.a.builtin_count..p.a.word_count) |index| {
            if (p.a.words[index].kind == .colon) try p.runId(&oa, &ob, @intCast(index));
        }
    }
}

// Exercise every state-only tag through both dispatchers, including partial failures.
test "S3 every classified slow tag populated and empty stacks" {
    const fast = @import("../core/fast_loop.zig");
    const kinds = comptime blk: {
        const names = @typeInfo(defs.OpKind).@"enum".field_names;
        var values: [names.len]defs.OpKind = undefined;
        for (names, 0..) |name, i| values[i] = @field(defs.OpKind, name);
        break :blk values;
    };
    for (kinds) |kind| {
        if (fast.classify(kind) == .slow) {
            for (0..4) |variant| {
                var oa = support.Output{};
                var ob = support.Output{};
                const p = try Pair.init(&oa, &ob, "VARIABLE V 10 VALUE VAL : RUN 0 ;");
                defer p.deinit();
                for ([_]*forth.State{ p.a, p.b }) |m| {
                    const run = m.words[try m.lookupOrFail("RUN")];
                    const address = m.words[try m.lookupOrFail("V")].value;
                    var value: forth.Cell = 0;
                    switch (kind) {
                        .call_builtin => value = m.builtinWord(.dup),
                        .builtin => value = @backingInt(defs.Builtin.dup),
                        .store_value, .add_value => value = try m.lookupOrFail("VAL"),
                        .compile_call => value = m.builtinWord(.dup),
                        .print_string, .string_literal, .counted_string => value = address,
                        else => {},
                    }
                    if (variant == 2 and (kind == .print_string or kind == .string_literal or kind == .call_builtin or kind == .store_value or kind == .add_value)) value = -1;
                    m.code[run.code_start] = .{ .kind = kind, .value = value };
                    if (kind == .compile_call and variant == 1) m.compiling = true;
                    if (variant == 1) {
                        m.loop_stack[0] = .{ .index = 1, .limit = 3, .exit_pc = run.code_end };
                        m.loop_stack[1] = .{ .index = 2, .limit = 4, .exit_pc = run.code_end };
                        m.loop_depth = 2;
                    }
                    if (variant != 0) {
                        try m.push(3);
                        try m.push(4);
                        try m.push(if (variant == 2) -1 else address);
                        try m.push(if (variant == 2) -1 else address);
                        if (@import("build_options").float) {
                            try m.fpush(2);
                            try m.fpush(3);
                        }
                        m.return_stack[0] = 7;
                        m.return_depth = 1;
                    }
                    if (variant == 3) {
                        m.data_depth = m.data_stack.len;
                        m.float_depth = m.float_stack.len;
                        m.return_depth = m.return_stack.len;
                        @memset(m.float_stack, 0);
                        @memset(m.return_stack, 0);
                    }
                }
                try p.run(&oa, &ob, "RUN");
                if (kind != .abort_string and variant == 1) try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
            }
        }
    }
}

test "S3 boundaries resume stop throw output and dynamic calls" {
    for ([_][]const u8{
        ": RUN 1 DUP DROP 2 + ;",
        ": RUN .\" hello\" 7 . 8 ;",
        ": RUN BYE 99 ;",
        ": STOP BYE ; : RUN ['] STOP CATCH 99 ;",
        ": BAD -77 THROW ; : RUN ['] BAD CATCH 8 ;",
        ": BAD DROP DROP ; : RUN ['] BAD CATCH 8 ;",
        ": TARGET 7 ; DEFER ACTION ' TARGET IS ACTION : RUN ACTION 8 ;",
        "DEFER ACTION ' DUP IS ACTION : RUN 7 ACTION 8 ;",
        "DEFER ACTION : RUN ACTION 8 ;",
        ": TARGET 7 ; : RUN ['] TARGET EXECUTE 8 ;",
        ": RUN 7 ['] DUP EXECUTE 8 ;",
        ": RUN -1 EXECUTE ;",
        ": INNER 8 ; : RUN S\" INNER\" EVALUATE 9 ;",
        ": A 1+ ; : RUN S\" FORGET A\" EVALUATE 10 A ;",
    }) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
    }
}

const Reentry = struct {
    machine: *forth.State,
    output: *support.Output,
    id: u16,
    entered: bool = false,
    enable_counted: bool = false,
    failure: ?forth.RuntimeError = null,
    fn write(context: ?*anyopaque, bytes: []const u8) void {
        const c: *Reentry = @ptrCast(@alignCast(context.?));
        support.Output.write(c.output, bytes);
        if (!c.entered) {
            c.entered = true;
            if (defs.debug_enabled and c.enable_counted) {
                c.machine.step_limit = 1;
                c.machine.steps_left = 1;
            }
            c.machine.executeWord(c.id) catch |err| {
                c.failure = err;
            };
        }
    }
};

test "S5 BYE routes suppress subsequent memory and output including nested catches" {
    const routes = [_][]const u8{
        "BYE",
        "STOP",
        "ACTION",
        "['] BYE EXECUTE",
        "['] STOP EXECUTE",
        "['] STOP CATCH",
        "['] MIDDLE CATCH",
        "['] MIDDLE CATCH-NOBT",
        "S\" STOP\" EVALUATE",
        "ITEM",
        "['] STOP LOCAL-CALL",
    };
    for (routes) |route| {
        var oa = support.Output{};
        var ob = support.Output{};
        const source = try std.fmt.allocPrint(std.testing.allocator, "VARIABLE V : STOP BYE 1 V ! 65 EMIT ; DEFER ACTION ' BYE IS ACTION " ++
            ": MIDDLE ['] STOP CATCH 2 V ! 66 EMIT ; " ++
            ": MK CREATE DOES> DROP STOP ; MK ITEM : LOCAL-CALL {{ XT: F }} F ; " ++
            ": RUN {s} 3 V ! 67 EMIT ;", .{route});
        defer std.testing.allocator.free(source);
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        try std.testing.expect(p.a.halted);
        try std.testing.expectEqual(@as(forth.Cell, 0), try p.a.readCell(p.a.words[try p.a.lookupOrFail("V")].value));
        try std.testing.expectEqual(@as(usize, 0), oa.len);
    }
}

test "S5 halted entry and catch zero overflow preserve partial state" {
    for (0..3) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        var p = try Pair.init(&oa, &ob, "VARIABLE V : STOP BYE ; : MIDDLE ['] STOP CATCH ; : RUN ['] MIDDLE CATCH 9 V ! 65 EMIT ;");
        defer p.deinit();
        p.report_errors = false;
        for ([_]*forth.State{ p.a, p.b }) |m| {
            if (variant == 0) m.halted = true;
            if (variant != 0) m.data_depth = m.data_stack.len - variant;
        }
        try p.run(&oa, &ob, "RUN");
        try std.testing.expectEqual(@as(usize, 0), oa.len);
        try std.testing.expectEqual(@as(forth.Cell, 0), try p.a.readCell(p.a.words[try p.a.lookupOrFail("V")].value));
    }
}

const S5Host = struct {
    machine: *forth.State,
    output: *support.Output,
    action: u16,
    fail: bool = false,
    called: bool = false,
    const file_ops: forth.FileOps = blk: {
        var ops = support.fake_file_ops;
        ops.write = fileWrite;
        break :blk ops;
    };
    fn fileWrite(raw: ?*anyopaque, id: forth.Cell, bytes: []const u8) forth.Cell {
        const c: *S5Host = @ptrCast(@alignCast(raw.?));
        return support.fake_file_ops.write(c.output, id, bytes);
    }
    fn enter(c: *S5Host) forth.RuntimeError!void {
        if (c.called) return;
        c.called = true;
        try c.machine.executeWord(c.action);
        if (c.fail) return error.HostFailed;
    }
    fn write(raw: ?*anyopaque, bytes: []const u8) void {
        const c: *S5Host = @ptrCast(@alignCast(raw.?));
        support.Output.write(c.output, bytes);
        c.enter() catch {};
    }
    fn sleep(raw: ?*anyopaque, _: forth.Cell) forth.RuntimeError!void {
        const c: *S5Host = @ptrCast(@alignCast(raw.?));
        try c.enter();
    }
};

test "S5 output and host reentry BYE normal error locals frames and recovered catch" {
    for ([_][]const u8{ "BYE", "['] BAD CATCH DROP BYE" }) |inner| {
        for (0..3) |variant| {
            var oa = support.Output{};
            var ob = support.Output{};
            const source = try std.fmt.allocPrint(std.testing.allocator, "VARIABLE V : BAD -77 THROW ; : INNER {s} 9 V ! 66 EMIT ; " ++
                ": OUTER {{ X }} {s} 8 V ! 67 EMIT X ; : RUN 42 OUTER 7 V ! 68 EMIT ;", .{ inner, if (variant == 0) ".\" A\"" else "1 MS" });
            defer std.testing.allocator.free(source);
            var p = try Pair.init(&oa, &ob, source);
            defer p.deinit();
            // Inspect execution output before an explicit diagnostic report.
            p.report_errors = false;
            var ca = S5Host{ .machine = p.a, .output = &oa, .action = try p.a.lookupOrFail("INNER"), .fail = variant == 2 };
            var cb = S5Host{ .machine = p.b, .output = &ob, .action = try p.b.lookupOrFail("INNER"), .fail = variant == 2 };
            p.a.writer.context = &ca;
            p.b.writer.context = &cb;
            p.a.writer.write_fn = S5Host.write;
            p.b.writer.write_fn = S5Host.write;
            p.a.writer.sleep_fn = S5Host.sleep;
            p.b.writer.sleep_fn = S5Host.sleep;
            p.a.writer.file_ops = &S5Host.file_ops;
            p.b.writer.file_ops = &S5Host.file_ops;
            defer {
                p.a.writer = oa.writer();
                p.b.writer = ob.writer();
            }
            try p.run(&oa, &ob, "RUN");
            try std.testing.expect(ca.called and cb.called);
            try std.testing.expect(p.a.halted);
            try std.testing.expectEqual(@as(forth.Cell, 0), try p.a.readCell(p.a.words[try p.a.lookupOrFail("V")].value));
            try std.testing.expectEqualStrings(if (variant == 0) "A" else "", oa.written());
        }
    }
}

test "S5 exception formatter BYE rethrow and CATCH-NOBT restore halted" {
    for ([_][]const u8{ "BYE", "-77 THROW", "['] BAD CATCH-NOBT DROP BYE" }) |body| {
        for ([_]bool{ false, true }) |halted| {
            var oa = support.Output{};
            var ob = support.Output{};
            const source = try std.fmt.allocPrint(std.testing.allocator, "VARIABLE V : BAD -77 THROW ; : MSG DROP {s} 9 V ! S\" custom\" ; ' MSG 1 EXCEPTIONS CONSTANT E : RUN 1 ;", .{body});
            defer std.testing.allocator.free(source);
            const p = try Pair.init(&oa, &ob, source);
            defer p.deinit();
            try p.run(&oa, &ob, "RUN");
            for ([_]*forth.State{ p.a, p.b }) |m| {
                m.halted = halted;
                m.throw_code = m.words[try m.lookupOrFail("E")].value;
                m.report(error.Thrown);
                try std.testing.expectEqual(halted, m.halted);
            }
            try std.testing.expectEqualSlices(u8, ob.written(), oa.written());
            try std.testing.expectEqual(@as(forth.Cell, 0), try p.a.readCell(p.a.words[try p.a.lookupOrFail("V")].value));
            try std.testing.expectEqualSlices(forth.Cell, p.b.data_stack, p.a.data_stack);
        }
    }
}

test "S5 WATCH activated in callback switches before next store" {
    try support.skipWithout(&.{.debug});
    var oa = support.Output{};
    var ob = support.Output{};
    const p = try Pair.init(&oa, &ob, "VARIABLE V : INNER V WATCH ; : RUN .\" A\" 9 V ! 8 V +! ;");
    defer p.deinit();
    // The reference uses the existing counted loop to observe callback activation.
    p.b.keep_counting = true;
    var ca = S5Host{ .machine = p.a, .output = &oa, .action = try p.a.lookupOrFail("INNER") };
    var cb = S5Host{ .machine = p.b, .output = &ob, .action = try p.b.lookupOrFail("INNER") };
    p.a.writer.context = &ca;
    p.b.writer.context = &cb;
    p.a.writer.write_fn = S5Host.write;
    p.b.writer.write_fn = S5Host.write;
    p.a.writer.file_ops = &S5Host.file_ops;
    p.b.writer.file_ops = &S5Host.file_ops;
    defer {
        p.a.writer = oa.writer();
        p.b.writer = ob.writer();
    }
    try p.run(&oa, &ob, "RUN");
    try std.testing.expectEqual(@as(usize, 1), p.a.cell_watch_count);
    try std.testing.expect(p.a.fast_loop_test_handoffs != 0);
    try std.testing.expect(oa.stderr_len != 0);
}

test "S5 independent child halt and worker cancellation leave parent running" {
    var oa = support.Output{};
    var ob = support.Output{};
    const p = try Pair.init(&oa, &ob, ": RUN 7 ;");
    defer p.deinit();
    var child_output = support.Output{};
    const child = try support.createMachine(&child_output);
    defer support.destroyMachine(child);
    try child.interpretLine(": STOP BYE ; : BUSY BEGIN AGAIN ; : BAD TYPE ;");
    var token: @import("../core/runtime_base.zig").Cancellation = .{};
    token.request();
    try std.testing.expectError(error.TaskCancelled, child.runAsWorker(try child.lookupOrFail("BUSY"), &token));
    try std.testing.expectError(error.InvalidExecutionToken, child.runAsWorker(try child.lookupOrFail("BAD"), &.{}));
    try child.executeWord(try child.lookupOrFail("STOP"));
    try std.testing.expect(child.halted);
    try std.testing.expect(!p.a.halted and !p.b.halted);
    try p.run(&oa, &ob, "RUN");
    try support.expectStack(p.a, &.{7});
}
test "S3 writer reenters executeWord and resumes or halts" {
    for ([_][]const u8{ ": INNER 20 ;", ": INNER BYE ;", ": INNER -77 THROW ;" }) |inner| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, inner);
        defer p.deinit();
        try p.a.interpretLine(": RUN 3 . 8 ;");
        try p.b.interpretLine(": RUN 3 . 8 ;");
        var ca = Reentry{ .machine = p.a, .output = &oa, .id = try p.a.lookupOrFail("INNER") };
        var cb = Reentry{ .machine = p.b, .output = &ob, .id = try p.b.lookupOrFail("INNER") };
        p.a.writer.context = &ca;
        p.a.writer.write_fn = Reentry.write;
        p.b.writer.context = &cb;
        p.b.writer.write_fn = Reentry.write;
        defer {
            p.a.writer = oa.writer();
            p.b.writer = ob.writer();
        }
        try p.run(&oa, &ob, "RUN");
        try std.testing.expect(ca.entered and cb.entered);
        try std.testing.expectEqual(cb.failure, ca.failure);
    }
}

test "S3 counted activation at writer boundary charges the next operation" {
    try support.skipWithout(&.{.debug});
    var output = support.Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    try m.interpretLine(": INNER ; : RUN 3 . 8 9 ;");
    m.fast_loop_test_mode = true;
    var context = Reentry{ .machine = m, .output = &output, .id = try m.lookupOrFail("INNER"), .enable_counted = true };
    m.writer.context = &context;
    m.writer.write_fn = Reentry.write;
    defer m.writer = output.writer();
    try std.testing.expectError(error.StepLimit, m.executeWord(try m.lookupOrFail("RUN")));
    try std.testing.expect(m.fast_loop_test_handoffs != 0);
    try std.testing.expect(!m.in_counted);
}

test "S4 branches conditions underflow and range handoff" {
    for ([_]defs.OpKind{ .branch, .branch_zero }) |kind| {
        for (0..6) |variant| {
            var oa = support.Output{};
            var ob = support.Output{};
            const p = try Pair.init(&oa, &ob, ": BEFORE ; : RUN 11 22 ;");
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                const w = m.words[try m.lookupOrFail("RUN")];
                m.code[w.code_start] = .{ .kind = kind, .value = if (variant == 3) w.code_end else if (variant == 4) w.code_end + 1 else if (variant == 5) w.code_start - 1 else w.code_end - 1 };
                if (kind == .branch_zero and variant != 0) try m.push(if (variant == 2) -1 else 0);
            }
            try p.run(&oa, &ob, "RUN");
            if (variant >= 3) try std.testing.expect(p.a.fast_loop_test_handoffs != 0);
        }
    }
}

fn directStackCases(kinds: []const defs.OpKind) !void {
    for (kinds) |kind| {
        try std.testing.expectEqual(@import("../core/fast_loop.zig").Class.direct, @import("../core/fast_loop.zig").classify(kind));
        for (0..6) |variant| {
            var oa = support.Output{};
            var ob = support.Output{};
            const p = try Pair.init(&oa, &ob, ": RUN 0 ;");
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                const w = m.words[try m.lookupOrFail("RUN")];
                m.code[w.code_start] = .{ .kind = kind };
                const depth = if (variant < 4) variant else m.data_stack.len - (5 - variant);
                for (0..depth) |i| try m.push(@as(forth.Cell, @intCast(i)) - 2);
            }
            try p.run(&oa, &ob, "RUN");
            try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
        }
    }
}

test "S4 cell stack kernels partial consumption and capacity" {
    try directStackCases(&.{ .dup, .drop, .swap, .over, .rot, .nip, .tuck, .two_dup, .two_drop });
}

test "S4 cell arithmetic errors wrapping signed comparisons and shift edges" {
    const kinds = [_]defs.OpKind{ .sub, .equal, .not_equal, .less, .greater, .zero_equal, .zero_less, .bit_or, .bit_xor, .bit_complement, .negate, .one_plus, .one_minus, .cells, .cell_plus, .two_star, .two_slash, .lshift, .rshift };
    try directStackCases(&kinds);
    const values = [_]forth.Cell{ 0, 1, -1, 63, 64, 65, std.math.minInt(forth.Cell), std.math.maxInt(forth.Cell) };
    for (kinds) |kind| {
        for (values) |a| {
            for (values) |b| {
                var oa = support.Output{};
                var ob = support.Output{};
                const p = try Pair.init(&oa, &ob, ": RUN 0 ;");
                defer p.deinit();
                for ([_]*forth.State{ p.a, p.b }) |m| {
                    const w = m.words[try m.lookupOrFail("RUN")];
                    m.code[w.code_start] = .{ .kind = kind };
                    try m.push(a);
                    try m.push(b);
                }
                try p.run(&oa, &ob, "RUN");
                try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
            }
        }
    }
}

test "S4 loop completion partial errors range handoff and special modes" {
    const loops = @import("../core/words_loops.zig");
    const values = [_]forth.Cell{ 0, 1, -1, std.math.minInt(forth.Cell), std.math.maxInt(forth.Cell) };
    for ([_]defs.OpKind{ .q_do_loop, .plus_loop, .leave, .index_2 }) |kind| {
        for (0..17) |variant| {
            for (values) |step| {
                var oa = support.Output{};
                var ob = support.Output{};
                const p = try Pair.init(&oa, &ob, ": BEFORE ; : RUN 0 ;");
                defer p.deinit();
                for ([_]*forth.State{ p.a, p.b }) |m| {
                    const w = m.words[try m.lookupOrFail("RUN")];
                    const target: u16 = if (variant == 5) w.code_end else if (variant == 6) w.code_start - 1 else w.code_end - 1;
                    m.code[w.code_start] = .{ .kind = kind, .value = @as(forth.Cell, target) | (if (kind == .q_do_loop and variant % 2 == 0) loops.done_flag else @as(forth.Cell, 0)) };
                    if (variant != 0 and variant != 14) {
                        try m.push(step);
                        if (variant != 1) try m.push(if (variant % 3 == 0 or variant >= 15) step else step -% 1);
                    }
                    m.loop_depth = if (variant == 0 or variant == 12) 0 else if (variant == 1 or variant == 14) 1 else if (variant == 4 or variant >= 15) m.loop_stack.len else 2;
                    for (m.loop_stack) |*f| f.* = .{ .index = step, .limit = if (variant % 2 == 0) step +% 1 else 0, .exit_pc = target, .leave_keeps_frame = variant % 2 == 0 };
                    if (variant >= 9 and variant <= 11) m.loop_stack[m.loop_depth - 1].mode = switch (variant) {
                        9 => .countdown,
                        10 => .memory_up,
                        else => .memory_down,
                    };
                    if (variant == 13) {
                        @memset(m.data_stack, 1);
                        m.data_depth = m.data_stack.len;
                    }
                }
                try p.run(&oa, &ob, "RUN");
                if (variant >= 9 and variant <= 11 and (kind == .plus_loop or kind == .leave)) try std.testing.expect(p.a.fast_loop_test_handoffs != 0);
            }
        }
    }
}

test "S4 plus loop signed wrapping boundaries" {
    const values = [_]forth.Cell{ 0, 1, -1, std.math.minInt(forth.Cell), std.math.maxInt(forth.Cell) };
    for (values) |index| for (values) |limit| for (values) |step| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, ": BEFORE ; : RUN 0 ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            const w = m.words[try m.lookupOrFail("RUN")];
            m.code[w.code_start] = .{ .kind = .plus_loop, .value = w.code_end - 1 };
            m.loop_stack[0] = .{ .index = index, .limit = limit, .exit_pc = w.code_end };
            m.loop_depth = 1;
            try m.push(step);
        }
        try p.run(&oa, &ob, "RUN");
        try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
    };
}

test "S4 cell locals zero fill capacity repeated frame invalid address and release" {
    for ([_]defs.OpKind{ .local_store, .local_fetch, .local_address }) |kind| {
        for (0..10) |variant| {
            var oa = support.Output{};
            var ob = support.Output{};
            const p = try Pair.init(&oa, &ob, ": RUN 0 0 0 ;");
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                const id = try m.lookupOrFail("RUN");
                const w = m.words[id];
                m.words[id].locals_size = if (variant == 8) 0 else 16;
                @memset(m.memory[@intCast(m.sizes.localsBase())..@intCast(m.sizes.localsEnd())], 0xa5);
                m.code[w.code_start] = .{ .kind = if (variant == 0) .branch else .local_frame, .value = if (variant == 0) w.code_start + 2 else if (variant == 1) -1 else id };
                // A repeated frame must skip even an invalid word id.
                m.code[w.code_start + 1] = .{ .kind = .local_frame, .value = -1 };
                m.code[w.code_start + 2] = .{ .kind = kind, .value = if (variant == 7) 0xffff_ffff else 8 };
                if (variant == 2 or variant == 3) m.locals_top = m.sizes.localsEnd() - (if (variant == 2) @as(forth.Cell, 8) else 16);
                if (variant >= 5) try m.push(123);
                if (variant == 6 or variant == 9) {
                    @memset(m.data_stack, 17);
                    m.data_depth = m.data_stack.len;
                }
                if (variant == 9) m.code[w.code_start + 2].value = 0xffff_ffff;
            }
            try p.run(&oa, &ob, "RUN");
            try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
            try std.testing.expectEqualSlices(u8, p.b.memory[@intCast(p.b.sizes.localsBase())..@intCast(p.b.sizes.localsEnd())], p.a.memory[@intCast(p.a.sizes.localsBase())..@intCast(p.a.sizes.localsEnd())]);
        }
    }
}

test "S4 locals nested recursive catch early exit and typed access" {
    for ([_][]const u8{
        ": F { n } n 2 < IF n ELSE n 1- RECURSE n 2 - RECURSE + THEN ; : RUN 8 F ;",
        ": LEAF { x } x 1+ ; : MID { y } y LEAF y + ; : RUN 20 MID ;",
        ": INNER { a | b } a TO b b EXIT 999 ; : RUN 7 INNER ;",
        ": BAD { x } x DROP DROP ; : RUN 3 ' BAD CATCH ;",
        ": RUN 3 { W^ x | y } x @ TO y y ;",
        ": RUN 5000. { D: x } x ;",
        ": RUN 321 { C: x } x ;",
        ": RUN 12 { C^ x } x C@ ;",
        ": RUN 1 2 ['] + { XT: x } x ;",
    }, 0..) |source, index| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        try std.testing.expectEqual(index == 5 or index == 8, p.a.fast_loop_test_handoffs != 0);
    }
    for (0..2) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, ": LEAF { x } x 1+ ; : MID { y } y LEAF y + ; : RUN 20 ['] MID CATCH ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| m.locals_top = m.sizes.localsEnd() - (if (variant == 0) @as(forth.Cell, 16) else 8);
        try p.run(&oa, &ob, "RUN");
    }
    if (@import("build_options").float) {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, ": RUN 3E { F: x } x ;");
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
    }
}

// Pair compares partial stacks, error kinds, failed_pc and complete backtraces.
test "S7 light operations partial failures and capacities" {
    const kinds = [_]defs.OpKind{ .to_r, .from_r, .r_fetch, .cfetch, .cstore, .f_add, .f_sub, .f_mul, .f_div, .f_dup, .f_drop, .f_swap, .f_over, .float_literal, .execution_token, .counted_string, .string_literal, .store_value, .add_value };
    for (kinds) |kind| for (0..9) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, "VARIABLE V 10 VALUE VAL : INNER 0 ; : RUN INNER ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            const w = m.words[try m.lookupOrFail("INNER")];
            const address = m.words[try m.lookupOrFail("V")].value;
            const operand: forth.Cell = switch (kind) {
                .store_value, .add_value => if (variant == 7) -1 else try m.lookupOrFail("VAL"),
                .string_literal, .counted_string => if (variant == 7) -1 else address,
                .float_literal => defs.floatBits(1.5),
                else => 42,
            };
            m.code[w.code_start] = .{ .kind = kind, .value = operand };
            if (variant != 0) try m.push(if (variant == 7) -1 else address);
            if (variant >= 2) try m.push(if (variant == 7) -1 else address);
            if (variant == 3 or variant == 4) {
                m.data_depth = m.data_stack.len - (variant - 3);
                @memset(m.data_stack, address);
            }
            if (@import("build_options").float) {
                const count: usize = if (variant == 0) 0 else if (variant == 1) 1 else if (variant == 5) m.float_stack.len else if (variant == 6) m.float_stack.len - 1 else 2;
                for (0..count) |_| try m.fpush(2);
            }
            m.return_depth = if (variant == 0) 0 else if (variant == 8) m.return_stack.len else 1;
            @memset(m.return_stack, 7);
            if (variant == 8 and (kind == .store_value or kind == .add_value)) m.words[try m.lookupOrFail("VAL")].value = -1;
        }
        try p.run(&oa, &ob, "RUN");
        try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
    };
}

test "S7 VALUE and floating data words read checks and capacities" {
    for (0..3) |kind| {
        if (kind != 0 and !@import("build_options").float) continue;
        for (0..4) |variant| {
            var oa = support.Output{};
            var ob = support.Output{};
            const p = try Pair.init(&oa, &ob, if (kind == 0) "12 VALUE VAL : INNER VAL ; : RUN INNER ;" else if (kind == 1) "2E FVALUE VAL : INNER VAL ; : RUN INNER ;" else "3E FCONSTANT VAL : INNER VAL ; : RUN INNER ;");
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                if (variant == 1) m.words[try m.lookupOrFail("VAL")].value = -1;
                if (variant >= 2) {
                    @memset(m.data_stack, 0);
                    m.data_depth = m.data_stack.len;
                    @memset(m.float_stack, 0);
                    m.float_depth = m.float_stack.len;
                    if (variant == 3) m.words[try m.lookupOrFail("VAL")].value = -1;
                }
            }
            try p.run(&oa, &ob, "RUN");
        }
    }
}

test "S7 CATCH success THROW nested locals execute and boundary errors" {
    const cases = [_][]const u8{
        ": B-WORK 1+ ; : RUN 0 10 0 DO ['] B-WORK CATCH DROP LOOP ;",
        ": BAD -77 THROW ; : RUN ['] BAD CATCH ;",
        ": LEAF { X } X 1+ ; : INNER 7 ['] LEAF CATCH ; : RUN ['] INNER CATCH ;",
        ": BAD DROP ; : INNER ['] BAD CATCH-NOBT ; : RUN ['] INNER CATCH ;",
        ": LEAF 7 ; : INNER ['] LEAF EXECUTE ; : RUN INNER ;",
        ": BAD -77 THROW ; : INNER ['] BAD EXECUTE ; : RUN INNER ;",
        ": INNER ; : RUN ['] INNER CATCH ;",
    };
    for (cases) |source| for (0..3) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            if (variant == 1) m.call_depth = m.frames.len - 1;
            if (variant == 2) {
                @memset(m.data_stack, 0);
                m.data_depth = m.data_stack.len - 1;
            }
        }
        try p.run(&oa, &ob, "RUN");
    };
}

test "S7 typed VALUE stores and additions preserve checks" {
    for (0..3) |kind| {
        if (kind == 1 and !@import("build_options").float) continue;
        for ([_]defs.OpKind{ .store_value, .add_value }) |op| for (0..5) |variant| {
            var oa = support.Output{};
            var ob = support.Output{};
            const p = try Pair.init(&oa, &ob, if (kind == 0) "10 VALUE VAL : INNER 0 ; : RUN INNER ;" else if (kind == 1) "2E FVALUE VAL : INNER 0 ; : RUN INNER ;" else "1 2 2VALUE VAL : INNER 0 ; : RUN INNER ;");
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                const w = m.words[try m.lookupOrFail("INNER")];
                const id = try m.lookupOrFail("VAL");
                m.code[w.code_start] = .{ .kind = op, .value = if (variant == 4) -1 else id };
                if (variant > 0) {
                    try m.push(5);
                    if (@import("build_options").float) try m.fpush(3);
                }
                if (variant > 1) try m.push(6);
                if (variant == 3) m.words[id].value = -1;
            }
            try p.run(&oa, &ob, "RUN");
        };
    }
}

test "S7 string VALUE stores and additions stay within light boundary" {
    const cases = [_][]const u8{
        "S\" old\" $VALUE VAL : RUN S\" new\" TO VAL VAL ;",
        "S\" old\" $VALUE VAL : RUN S\" new\" +TO VAL VAL ;",
        "S\" old\" $VALUE VAL : INNER -1 2 TO VAL ; : RUN INNER ;",
        "S\" old\" $VALUE VAL : INNER -1 2 +TO VAL ; : RUN INNER ;",
        "S\" old\" $VALUE VAL : INNER TO VAL ; : RUN INNER ;",
        "S\" old\" $VALUE VAL : INNER 1 +TO VAL ; : RUN INNER ;",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
    }
}

test "S7 builtin VALUE reads retain excluded CSV checks" {
    for ([_]defs.Builtin{ .csv_quote, .csv_separator }) |builtin| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, ": INNER 0 ; : RUN INNER ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            const w = m.words[try m.lookupOrFail("INNER")];
            // Builtin VALUE entries retain their builtin tag but have kind .value.
            const id: u16 = for (m.words[0..m.builtin_count], 0..) |entry, index| {
                if (entry.builtin == builtin) break @intCast(index);
            } else unreachable;
            m.code[w.code_start] = .{ .kind = .call, .value = id };
        }
        try p.run(&oa, &ob, "RUN");
    }
}

// Pair checks partial stacks, failed_pc and the full recorded backtrace.
test "S8 inline colon returns and dynamic CATCH continuations" {
    const cases = [_][]const u8{
        ": LEAF 1+ ; : MID LEAF ; : RUN 0 20 0 DO MID LOOP ;",
        ": LEAF 1+ ; : MID ['] LEAF EXECUTE ; : RUN 0 20 0 DO MID LOOP ;",
        ": REC RECURSIVE RECURSE ; : RUN REC ;",
        ": LEAF R> DROP ; : MID LEAF ; : RUN MID ;",
        ": LEAF 1 >R ; : MID LEAF ; : RUN MID ;",
        ": LEAF DROP ; : MID LEAF ; : RUN MID ;",
        ": B-NEST RECURSIVE DUP IF 1- ['] B-NEST CATCH THROW ELSE DROP THEN ; : RUN 64 ['] B-NEST CATCH ;",
        ": LEAF -77 THROW ; : MID LEAF ; : TOP MID ; : RUN ['] TOP CATCH ;",
        ": LEAF 7 ; : RUN ['] LEAF ['] CATCH EXECUTE ;",
        "DEFER DC ' CATCH IS DC : LEAF 7 ; : RUN ['] LEAF DC ;",
        "SYNONYM SC CATCH : LEAF 7 ; : RUN ['] LEAF SC ;",
        ": LEAF 7 ; SYNONYM SL LEAF : RUN ['] SL CATCH ;",
        "DEFER DL : LEAF 7 ; ' LEAF IS DL : RUN ['] DL CATCH ;",
    };
    for (cases) |source| for (0..3) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            if (variant == 1) m.call_depth = m.frames.len - 2;
            if (variant == 2) {
                @memset(m.return_stack, 0);
                m.return_depth = m.return_stack.len;
            }
        }
        try p.run(&oa, &ob, "RUN");
    };
}

test "S8 cell add VALUE partial stack and invalid address" {
    for (0..4) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, "10 VALUE VAL : RUN +TO VAL ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            if (variant & 1 != 0) try m.push(5);
            if (variant & 2 != 0) m.words[try m.lookupOrFail("VAL")].value = -1;
        }
        try p.run(&oa, &ob, "RUN");
    }
}

test "S8 float binary local depth preserves partial underflow" {
    if (!@import("build_options").float) return;
    for ([_][]const u8{ ": RUN F+ ;", ": RUN F- ;", ": RUN F* ;", ": RUN F/ ;" }) |source| {
        for (0..4) |count| {
            var oa = support.Output{};
            var ob = support.Output{};
            const p = try Pair.init(&oa, &ob, source);
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                for (0..count) |_| try m.fpush(2.0);
            }
            try p.run(&oa, &ob, "RUN");
        }
    }
}

test "S9 direct token and cell TO preserve partial stack and error priority" {
    for (0..8) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, "10 VALUE VAL : RUN 0 ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            const run = m.words[try m.lookupOrFail("RUN")];
            const id = try m.lookupOrFail("VAL");
            m.code[run.code_start] = if (variant < 2)
                .{ .kind = .execution_token, .value = -123 }
            else
                .{ .kind = .store_value, .value = if (variant == 7) -1 else id };
            if (variant == 1) {
                @memset(m.data_stack, 42);
                m.data_depth = m.data_stack.len;
            }
            if (variant >= 4) try m.push(77);
            if (variant == 3 or variant == 5) m.words[id].value = -1;
            // STORE-VALUE's cell fallback also applies to non-VALUE word kinds.
            if (variant == 6) m.words[id].kind = .constant;
        }
        try p.run(&oa, &ob, "RUN");
    }
}

test "S9 boundary value survives nested EXECUTE CATCH locals and handoff" {
    const cases = [_][]const u8{
        ": INC 1+ ; : RUN 0 12 0 DO ['] INC EXECUTE LOOP ;",
        ": INNER {: x :} x 1+ ; : MID ['] INNER CATCH ; : RUN 40 ['] MID CATCH ;",
        ": BAD {: x :} x -1 @ ; : MID ['] BAD CATCH ; : RUN 40 ['] MID CATCH ;",
        ": STOP BYE ; : RUN ['] STOP CATCH -1 @ ;",
        ": REC RECURSIVE DUP IF 1- ['] REC CATCH THROW ELSE DROP THEN ; : RUN 64 ['] REC CATCH ;",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
    }
}

test "S9 zero THROW in nested success CATCH keeps later failures and halt" {
    const cases = [_][]const u8{
        ": RUN 0 THROW 42 ;",
        ": RUN THROW ;",
        ": RUN 0 THROW -1 @ ;",
        ": INNER 0 THROW 7 ; : RUN ['] INNER CATCH ;",
        ": INNER 0 THROW BYE ; : RUN ['] INNER CATCH -1 @ ;",
        ": INNER 0 THROW 77 THROW ; : MID ['] INNER CATCH THROW ; : RUN ['] MID CATCH ;",
        ": RUN 0 ['] THROW EXECUTE 42 ;",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
    }
}

test "S9 zero THROW consumes pending output error after pop" {
    for ([_][]const u8{ ": RUN 0 THROW 7 ;", ": INNER 0 THROW ; : RUN ['] INNER CATCH ;" }) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        p.a.output_error = -37;
        p.b.output_error = -37;
        try p.run(&oa, &ob, "RUN");
    }
}

test "S9 dynamic colon CATCH preserves deferred depth and fallback errors" {
    const cases = [_][]const u8{
        "DEFER D1 DEFER D2 ' CATCH IS D2 ' D2 IS D1 : LEAF 7 ; : RUN ['] LEAF D1 ;",
        "DEFER D1 DEFER D2 ' CATCH-NOBT IS D2 ' D2 IS D1 : LEAF 77 THROW ; : RUN ['] LEAF D1 ;",
        "SYNONYM SC CATCH : LEAF 7 ; : RUN ['] LEAF ['] SC EXECUTE ;",
        "DEFER D1 DEFER D2 ' D2 IS D1 : LEAF 7 ; : RUN ['] LEAF D1 ;",
        "DEFER D1 DEFER D2 ' D2 IS D1 ' D1 IS D2 : LEAF 7 ; : RUN ['] LEAF D1 ;",
    };
    for (cases) |source| for (0..4) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            if (variant == 1) m.call_depth = m.frames.len - 2;
            if (variant == 2) m.call_depth = m.frames.len - 3;
            if (variant == 3) {
                if (m.lookup("D2")) |id| m.words[id].value = -1;
            }
        }
        try p.run(&oa, &ob, "RUN");
    };
}

test "S9 empty DO loop stays fast including wrap" {
    const cases = [_][]const u8{
        ": RUN 1 0 DO LOOP 7 ;",
        ": RUN 100 0 DO LOOP 7 ;",
        ": RUN 0 -3 DO LOOP 7 ;",
        ": RUN -9223372036854775808 9223372036854775807 DO LOOP 7 ;",
        ": INNER 3 0 DO LOOP ; : RUN 5 0 DO INNER LOOP 7 ;",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
    }
    var oa = support.Output{};
    var ob = support.Output{};
    const p = try Pair.init(&oa, &ob, ": RUN 0 8 0 DO I + LOOP ;");
    defer p.deinit();
    try p.run(&oa, &ob, "RUN");
    try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
}

test "S9 tiny dynamic colon stays fast preserving token and PC behavior" {
    const cases = [_][]const u8{
        ": LEAF 1+ ; : RUN 40 ['] LEAF EXECUTE ;",
        ": LEAF 7 ; : RUN ['] LEAF EXECUTE ;",
        ": LEAF ; : RUN ['] LEAF EXECUTE ;",
        ": LEAF DROP ; : RUN ['] LEAF EXECUTE ;",
        ": LEAF @ ; : RUN -1 ['] LEAF EXECUTE ;",
        ": LEAF THROW ; : MID 77 ['] LEAF EXECUTE ; : RUN ['] MID CATCH ;",
        ": LEAF BYE ; : RUN ['] LEAF EXECUTE -1 @ ;",
        "SYNONYM PLUS 1+ : LEAF PLUS ; SYNONYM SL LEAF : RUN 40 ['] SL EXECUTE ;",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        if (!p.a.halted) try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
    }
    var oa = support.Output{};
    var ob = support.Output{};
    const p = try Pair.init(&oa, &ob, ": LEAF 1+ 1+ ; : RUN 40 ['] LEAF EXECUTE ;");
    defer p.deinit();
    try p.run(&oa, &ob, "RUN");
    try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
}

test "S9 CATCH stays fast on every entry preserving argument behavior" {
    const cases = [_][]const u8{
        ": LEAF 1+ 1+ ; : RUN 40 ['] LEAF CATCH ;",
        ": LEAF 1+ 1+ ; : RUN 40 ['] LEAF CATCH-NOBT ;",
        ": LEAF 1+ 1+ ; : RUN 40 ['] LEAF ['] CATCH EXECUTE ;",
        "SYNONYM SC CATCH : LEAF 1+ 1+ ; : RUN 40 ['] LEAF SC ;",
        "DEFER DC ' CATCH IS DC : LEAF 1+ 1+ ; : RUN 40 ['] LEAF DC ;",
        ": RUN CATCH ;",
        ": RUN -1 CATCH ;",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
    }
}

test "S9 direct colon CATCH builtin tags stay in the fast loop" {
    inline for (.{ defs.OpKind.builtin, defs.OpKind.call_builtin }) |kind| {
        for ([_][]const u8{ "CATCH", "CATCH-NOBT" }) |name| {
            var oa = support.Output{};
            var ob = support.Output{};
            const source = try std.fmt.allocPrint(std.testing.allocator, ": LEAF 1+ ; : RUN 40 ['] LEAF {s} ;", .{name});
            defer std.testing.allocator.free(source);
            const p = try Pair.init(&oa, &ob, source);
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                const run = m.words[try m.lookupOrFail("RUN")];
                const id = try m.lookupOrFail(name);
                m.code[run.code_end - 2] = .{
                    .kind = kind,
                    .value = if (kind == .builtin) @backingInt(m.words[id].builtin) else id,
                };
            }
            try p.run(&oa, &ob, "RUN");
            try std.testing.expect(p.a.fast_loop_test_entries != 0);
            try std.testing.expectEqual(@as(usize, 0), p.a.fast_loop_test_handoffs);
        }
    }
}

test "S9 combined float underflow preserves partial depth through a caller" {
    if (!@import("build_options").float) return;
    inline for (.{ "F+", "F-", "F*", "F/" }) |op| {
        for (0..4) |count| {
            var oa = support.Output{};
            var ob = support.Output{};
            const p = try Pair.init(&oa, &ob, ": INNER {: x :} " ++ op ++ " x ; : RUN 7 INNER ;");
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                for (0..count) |i| try m.fpush(@floatFromInt(i + 1));
            }
            try p.run(&oa, &ob, "RUN");
            if (count < 2) try std.testing.expectEqual(@as(usize, 0), p.a.float_depth);
        }
    }
}

test "direct data operations preserve checked failures" {
    const cases = [_][]const u8{
        "VARIABLE V : RUN 12 V ! 3 V +! V @ V ;",
        "CREATE V 8 ALLOT : RUN 12 V ! V @ ;",
        "7 VALUE V : RUN V 9 TO V V ;",
        "VARIABLE V V VALUE P : RUN 12 P ! 3 P +! P @ ;",
        "CREATE V 8 ALLOT V VALUE P : RUN 12 P ! 3 P +! P @ ;",
        "VARIABLE V : RUN V ! ;",
        "VARIABLE V : RUN V +! ;",
        "VARIABLE V : RUN 9223372036854775807 V ! 1 V +! V @ ;",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        {
            const run = p.a.words[try p.a.lookupOrFail("RUN")];
            var found = false;
            for (p.a.code[run.code_start..run.code_end]) |op| {
                if (defs.isDirectVariableOp(op.kind)) {
                    found = true;
                    try std.testing.expect(op.value >= p.a.builtin_count);
                }
            }
            try std.testing.expect(found);
        }
        try p.run(&oa, &ob, "RUN");
    }
    // The address push must overflow before a fused fetch/store can pop it.
    inline for (.{ "@", "!", "+!" }) |primitive| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, "VARIABLE V : RUN V " ++ primitive ++ " ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            @memset(m.data_stack, 123);
            m.data_depth = m.data_stack.len;
        }
        try p.run(&oa, &ob, "RUN");
    }
}

test "direct data operations read current dictionary addresses with checked errors" {
    for (0..5) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, "VARIABLE V 7 VALUE VAL");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            const id = try m.lookupOrFail(if (variant == 3) "VAL" else "V");
            if (variant < 4) m.words[id].value = -1;
            try m.interpretLine(switch (variant) {
                0 => ": RUN V @ ;",
                1 => ": RUN 9 V ! ;",
                2 => ": RUN 9 V +! ;",
                3 => ": RUN VAL ;",
                else => ": RUN V @ ;",
            });
            if (variant == 4) m.words[id].value = -1;
        }
        try p.run(&oa, &ob, "RUN");
    }
}

test "direct variable pairs retain control targets and later DOES semantics" {
    const cases = [_][]const u8{
        "VARIABLE V 42 V ! : RUN V BEGIN @ DUP 42 = UNTIL ;",
        "VARIABLE V 42 V ! : RUN V 1 IF DROP V THEN @ ;",
        "VARIABLE V 42 V ! : RUN V 0 IF DROP V THEN @ ;",
        "CREATE V 42 , : RUN V @ ; : ATTACH DOES> @ 1+ ; ATTACH",
        "CREATE V 42 , : RUN V ; : ATTACH DOES> @ 1+ ; ATTACH",
    };
    for (cases) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
    }
}

test "completed variable fusion marks all branch and loop targets in linear ranges" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.no_native_code = true;
    try m.interpretLine("VARIABLE V");
    const v = try m.lookupOrFail("V");
    // Synthetic labels use precisely the VM's branch/loop encodings. The second
    // instruction must remain independently executable, including DONE exits.
    inline for (.{ .branch, .branch_zero, .loop, .plus_loop, .negative_loop, .next_loop, .do_loop, .q_do_loop, .positive_do, .for_loop }) |kind| {
        const start = m.code_count;
        _ = try m.emit(.{ .kind = .variable_address, .value = v });
        _ = try m.emit(.{ .kind = .fetch });
        _ = try m.emit(.{ .kind = kind, .value = start + 1 });
        m.fuseVariables(start, m.code_count);
        try std.testing.expectEqual(defs.OpKind.variable_address, m.code[start].kind);
        m.code_count = start;
    }
    const cases = [_][]const u8{
        ": BEGIN-TARGET V BEGIN @ DUP WHILE DROP V REPEAT ;",
        ": IF-TARGET V 1 IF DROP V THEN @ ;",
        ": LOOP-TARGET 1 0 DO V @ DROP LOOP ;",
        ": QUOTE-TARGET V [: V @ ;] DROP @ ;",
    };
    for (cases) |source| try m.interpretLine(source);
    for ([_][]const u8{ "BEGIN-TARGET", "IF-TARGET" }) |name| {
        const w = m.words[try m.lookupOrFail(name)];
        for (m.code[w.code_start..w.code_end]) |op| {
            if (op.kind == .branch or op.kind == .branch_zero) {
                const target: u16 = @intCast(op.value);
                if (target > w.code_start and m.code[target].kind == .fetch)
                    try std.testing.expectEqual(defs.OpKind.variable_address, m.code[target - 1].kind);
            }
        }
    }
    try m.interpretLine(": RUN 12 V ! 3 V +! V @ ;");
    const run = m.words[try m.lookupOrFail("RUN")];
    try std.testing.expectEqual(defs.OpKind.variable_store, m.code[run.code_start + 1].kind);
    try std.testing.expectEqual(defs.OpKind.variable_add_store, m.code[run.code_start + 4].kind);
    try std.testing.expectEqual(defs.OpKind.variable_fetch, m.code[run.code_start + 6].kind);
    // Rebuilding is idempotent; a later range can introduce an earlier label.
    m.fuseVariables(run.code_start, run.code_end);
    const end = m.code_count;
    _ = try m.emit(.{ .kind = .branch, .value = run.code_start + 7 });
    try std.testing.expectEqual(defs.OpKind.variable_address, m.code[run.code_start + 6].kind);
    m.code_count = end;
    try m.interpretLine("RUN MARKER M : TEMP V @ ; M FORGET RUN : RUN 19 V ! V @ ; RUN");
    try support.expectStack(m, &.{ 15, 19 });
}

test "direct variable writes preserve address registry full cell repair" {
    const registry = @import("../core/address_registry.zig");
    var oa = support.Output{};
    var ob = support.Output{};
    const p = try Pair.init(&oa, &ob, "AVARIABLE V : RUN HERE V ! 0 V +! ;");
    defer p.deinit();
    for ([_]*forth.State{ p.a, p.b }) |m| {
        const address = m.words[try m.lookupOrFail("V")].value;
        // A partial write damages the typed slot; full ! and +! repair it.
        registry.written(m, address, 1, false);
    }
    try p.run(&oa, &ob, "RUN");
    try std.testing.expectEqual(p.b.addresses.count, p.a.addresses.count);
    try std.testing.expectEqualDeep(p.b.addresses.records[0..p.b.addresses.count], p.a.addresses.records[0..p.a.addresses.count]);
}

test "specialized data operations match canonical CALL errors PCs and messages" {
    for (0..12) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        var p = try Pair.init(&oa, &ob, "VARIABLE V 7 VALUE N : RUN V @ ;");
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            try m.interpretLine(switch (variant) {
                0, 3, 6 => ": PROBE V @ ;",
                1, 4, 7 => ": PROBE V ! ;",
                2, 5, 8 => ": PROBE V +! ;",
                else => ": PROBE N ;",
            });
            if (variant < 3 or variant == 9 or variant == 11) {
                m.words[try m.lookupOrFail(if (variant >= 9) "N" else "V")].value = -1;
                try m.push(9);
            }
            if ((variant >= 6 and variant <= 8) or variant >= 10) {
                @memset(m.data_stack, 123);
                m.data_depth = m.data_stack.len;
            }
        }
        for (p.b.code[0..p.b.code_count]) |*op| if (defs.isDirectVariableOp(op.kind)) {
            op.kind = .call;
        };
        p.compare_code = false;
        try p.run(&oa, &ob, "PROBE");
    }
}

test "specialized locals preserve zero ranges partial initialization and byte offsets" {
    for ([_][]const u8{
        ": A {: a b | c :} a b + TO c c ; : RUN A ;",
        ": A {: a b :} a b ; : RUN A ;",
        ": A {: a b :} a b 10 {: c | d :} c d ; : RUN A ;",
        ": A {: D: wide W: x | C^ ch W^ addr :} wide x ch C@ addr @ ; : RUN A ;",
        ": A {: a | b :} a TO b b 2 * TO a a ; : RUN A ;",
    }) |source| {
        for (0..5) |arguments| {
            var oa = support.Output{};
            var ob = support.Output{};
            const p = try Pair.init(&oa, &ob, source);
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                @memset(m.memory[@intCast(m.sizes.localsBase())..@intCast(m.sizes.localsEnd())], 0xa5);
                for (0..arguments) |i| try m.push(@intCast(i + 11));
            }
            try p.run(&oa, &ob, "RUN");
            try std.testing.expectEqualSlices(u8, p.b.memory[@intCast(p.b.sizes.localsBase())..@intCast(p.b.sizes.localsEnd())], p.a.memory[@intCast(p.a.sizes.localsBase())..@intCast(p.a.sizes.localsEnd())]);
        }
    }
}

test "specialized local stores still notify registered local memory" {
    const registry = @import("../core/address_registry.zig");
    var oa = support.Output{};
    var ob = support.Output{};
    const p = try Pair.init(&oa, &ob, ": RUN 17 {: a :} a ;");
    defer p.deinit();
    for ([_]*forth.State{ p.a, p.b }) |m| {
        try m.writeCell(m.locals_top, 0);
        try registry.registerMemory(m, m.locals_top);
        for (0..40) |_| try m.writeCell(m.locals_top, 0);
    }
    try p.run(&oa, &ob, "RUN");
    try std.testing.expectEqualDeep(p.b.addresses.records[0], p.a.addresses.records[0]);
}

test "typed locals preserve partial failures and selective fast paths" {
    for ([_][]const u8{
        ": RUN { D: x } x ;",
        ": RUN 1 { D: x } x ;",
        ": RUN { C: x } x ;",
        ": RUN 257 { C: x } 258 TO x x ;",
        ": RUN 1. { D^ x } 2. x 2! x 2@ ;",
        ": BAD { D: x } x ; : RUN ['] BAD CATCH ;",
    }) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        const wide = std.mem.indexOf(u8, source, "D:") != null or std.mem.indexOf(u8, source, "D^") != null;
        try std.testing.expectEqual(wide, p.a.fast_loop_test_handoffs != 0);
    }
    if (!defs.float_enabled) return error.SkipZigTest;
    for ([_][]const u8{
        ": RUN { F: x } x ;",
        ": RUN 3e { F: x } x 2e F+ TO x x ;",
        ": RUN 3e { F^ x } 4e x F! x F@ ;",
        ": BAD { F: x } x ; : RUN ['] BAD CATCH ;",
        ": BAD 3e { F: x } FDROP ; : RUN ['] BAD CATCH ;",
        ": F { n F: x } n IF n 1- x 1e F+ RECURSE ELSE x THEN ; : RUN 8 2e F ;",
    }) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        try std.testing.expectEqual(std.mem.indexOf(u8, source, "F^") != null, p.a.fast_loop_test_handoffs != 0);
    }
}

test "float memory preserves partial pops checks and registered writes" {
    if (!defs.float_enabled) return error.SkipZigTest;
    const registry = @import("../core/address_registry.zig");
    for ([_][]const u8{
        "F@",            "F!",        "F+!",       "DF@",          "DF!",
        "-1 F@",         "-1 F!",     "-1 F+!",    "-1 DF@",       "-1 DF!",
        "3e -1 F!",      "3e -1 F+!", "3e -1 DF!", "V F@",         "V F!",
        "V F+!",         "V DF@",     "V DF!",     "3e V F! V F@", "3e V DF! V DF@",
        "3e V F+! V F@",
    }) |body| {
        for (0..3) |variant| {
            var oa = support.Output{};
            var ob = support.Output{};
            var buffer: [256]u8 = undefined;
            const source = try std.fmt.bufPrint(&buffer, "AVARIABLE V : RUN {s} ;", .{body});
            const p = try Pair.init(&oa, &ob, source);
            defer p.deinit();
            for ([_]*forth.State{ p.a, p.b }) |m| {
                const address = m.words[try m.lookupOrFail("V")].value;
                registry.written(m, address, 1, false);
                if (variant == 1) {
                    @memset(m.float_stack, 1);
                    m.float_depth = m.float_stack.len;
                } else if (variant == 2) {
                    // Exercise canonical builtin ops as well as CALL_BUILTIN.
                    const run = m.words[try m.lookupOrFail("RUN")];
                    for (m.code[run.code_start..run.code_end]) |*op| {
                        if (op.kind == .call_builtin) op.* = .{ .kind = .builtin, .value = @intCast(@backingInt(m.words[@intCast(op.value)].builtin)) };
                    }
                }
            }
            try p.run(&oa, &ob, "RUN");
            try std.testing.expectEqualDeep(p.b.addresses.records[0..p.b.addresses.count], p.a.addresses.records[0..p.a.addresses.count]);
        }
    }
}

test "float writes match canonical cell writes and notification state" {
    if (!defs.float_enabled) return error.SkipZigTest;
    const registry = @import("../core/address_registry.zig");
    for (0..2) |clean| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, "AVARIABLE V");
        defer p.deinit();
        const slot = p.a.words[try p.a.lookupOrFail("V")].value;
        for ([_]*forth.State{ p.a, p.b }) |m| {
            registry.written(m, slot, 1, false);
            if (clean != 0) for (0..40) |_| try m.writeCell(slot, 0);
        }
        for ([_]forth.Cell{ slot, slot + 1, p.a.locals_top, -1, @as(forth.Cell, @intCast(p.a.memory.len)) - 4 }, 0..) |address, index| {
            const bits: u64 = 0x7ff8_0000_0000_1234 + index;
            const actual: ?forth.RuntimeError = if (p.a.writeFloat(address, defs.bitsFloat(@bitCast(bits)))) |_| null else |err| err;
            const expected: ?forth.RuntimeError = if (p.b.writeCell(address, @bitCast(bits))) |_| null else |err| err;
            try std.testing.expectEqual(expected, actual);
            try std.testing.expectEqualSlices(u8, p.b.memory, p.a.memory);
            try std.testing.expectEqualDeep(p.b.addresses.records[0..p.b.addresses.count], p.a.addresses.records[0..p.a.addresses.count]);
            try std.testing.expectEqual(p.b.addresses.index_dirty, p.a.addresses.index_dirty);
            try std.testing.expectEqual(p.b.addresses.stable_writes, p.a.addresses.stable_writes);
            try std.testing.expectEqual(p.b.addresses.memory_count, p.a.addresses.memory_count);
        }
    }
}

test "float dispatch locals preserve errors CATCH EXECUTE and handoff" {
    if (!defs.float_enabled) return error.SkipZigTest;
    const sources = [_][]const u8{
        ": RUN 1e F+ ;",
        ": RUN 1e FDROP FDROP ;",
        ": RUN 1e FSWAP ;",
        ": RUN 1e FOVER ;",
        ": RUN 1e FDROP FDUP ;",
        ": RUN 1e 2e FOVER FSWAP F+ F* ;",
        ": BAD FDROP -42 THROW ; : RUN 7e ['] BAD CATCH 3e F+ ;",
        ": BAD 2e F+ ; : RUN 7e ['] BAD CATCH 3e F+ ;",
        ": BAD F+ ; : RUN 7e ['] BAD CATCH 3e F+ ;",
        ": RUN 3e 4e ['] F+ EXECUTE 2e ['] F* EXECUTE ;",
        ": STEP 1e F+ 2e F* ; : RUN 3e ['] STEP EXECUTE 5e F+ ;",
        ": RUN 2e { F: x } x 3e F+ TO x x ;",
        ": RUN 2e { F^ x } 3e x F! x F@ 4e F+ ;",
        "1e FVALUE V : RUN 2e TO V V 3e F+ ;",
    };
    for (sources) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        try p.run(&oa, &ob, "RUN");
        if (std.mem.indexOf(u8, source, "F^") != null)
            try std.testing.expect(p.a.fast_loop_test_handoffs != 0);
    }
    for ([_][]const u8{ ": RUN 1e ;", ": RUN FDUP ;", ": RUN FOVER ;", "2e FCONSTANT K : RUN K ;", ": RUN 1e { F: x } x ;" }) |source| {
        var oa = support.Output{};
        var ob = support.Output{};
        const p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        for ([_]*forth.State{ p.a, p.b }) |m| {
            @memset(m.float_stack, 7);
            m.float_depth = m.float_stack.len;
        }
        try p.run(&oa, &ob, "RUN");
    }
}

test "float fast boundary retains canonical partial pops and full stack on error" {
    if (!defs.float_enabled) return error.SkipZigTest;
    const fast = @import("../core/fast_loop.zig");
    for ([_]defs.OpKind{ .f_add, .f_sub, .f_mul, .f_div, .f_dup, .f_drop, .f_swap, .f_over, .float_literal }) |kind| {
        for ([_]usize{ 0, 1, 2, std.math.maxInt(usize) }) |count| {
            var oa = support.Output{};
            var ob = support.Output{};
            const p = try Pair.init(&oa, &ob, ": RUN 2e ;");
            defer p.deinit();
            const id = try p.a.lookupOrFail("RUN");
            const word = p.a.words[id];
            p.a.code[word.code_start] = .{ .kind = kind, .value = defs.floatBits(2) };
            for ([_]*forth.State{ p.a, p.b }) |m| {
                @memset(m.float_stack, 2);
                m.float_depth = @min(count, m.float_stack.len);
            }
            var running = forth.State.Running{ .pc = word.code_start, .end_pc = word.code_end, .defining_word = id };
            const actual = fast.run(p.a, &running, 0);
            const expected = if (kind == .float_literal) p.b.fpush(2) else switch (kind) {
                inline .f_add, .f_sub, .f_mul, .f_div, .f_dup, .f_drop, .f_swap, .f_over => |op| p.b.fastPrimitive(op),
                else => unreachable,
            };
            if (expected) |_| {
                try std.testing.expectEqual(fast.Result.complete, try actual);
            } else |err| try std.testing.expectError(err, actual);
            try std.testing.expectEqual(p.b.float_depth, p.a.float_depth);
            try std.testing.expectEqualSlices(u8, std.mem.sliceAsBytes(p.b.float_stack), std.mem.sliceAsBytes(p.a.float_stack));
        }
    }
}
