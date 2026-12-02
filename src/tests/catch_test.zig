//! Tests of CATCH and THROW.

const std = @import("std");
const forth = @import("../forth.zig");
const support = @import("support.zig");
const Output = support.Output;
const createMachine = support.createMachine;
const createMachineWith = support.createMachineWith;
const destroyMachine = support.destroyMachine;
const expectStack = support.expectStack;
const expectFloatStack = support.expectFloatStack;

test "dynamic recursion reaches the call limit and recovers through CATCH" {
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);
    const locals_top = machine.locals_top;
    const cases = .{
        .{ "VARIABLE XT : X DUP IF 1- XT @ EXECUTE THEN ; ' X XT !", "X", @as(usize, 1023) },
        .{ "DEFER D : Y DUP IF 1- D THEN ; ' Y IS D", "Y", @as(usize, 1023) },
        .{ "VARIABLE ZXT : Z DUP IF 1- ZXT @ CATCH THROW THEN ; ' Z ZXT !", "Z", @as(usize, 1023) },
    };
    inline for (cases) |case| {
        try machine.interpretLine(case[0]);
        for ([_]usize{ case[2], case[2] + 1 }) |depth| {
            machine.data_depth = 0;
            var buffer: [80]u8 = undefined;
            try machine.interpretLine(try std.fmt.bufPrint(&buffer, "{d} ' {s} CATCH", .{ depth, case[1] }));
            const code = try machine.pop();
            try std.testing.expectEqual(@as(forth.Cell, if (depth == case[2]) 0 else -5), code);
            try std.testing.expectEqual(@as(usize, 1), machine.data_depth);
            if (code == 0) try expectStack(machine, &.{0});
            try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
            try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);
            try std.testing.expectEqual(@as(usize, 0), machine.return_depth);
            try std.testing.expectEqual(@as(usize, 0), machine.loop_depth);
            try std.testing.expectEqual(locals_top, machine.locals_top);
            try machine.interpretLine("DROP 40 2 +");
            try expectStack(machine, &.{42});
        }
        machine.data_depth = 0;
    }
}

test "CATCH uses the configured call stack without host recursion" {
    var output = Output{};
    var sizes = forth.Sizes.small;
    sizes.return_stack = 4096;
    const machine = try support.createMachineWith(&output, sizes);
    defer destroyMachine(machine);
    const locals_top = machine.locals_top;
    try machine.interpretLine("VARIABLE XT : Z DUP IF 1- XT @ CATCH THROW THEN ; ' Z XT !");
    // Exercise both execution loops, and a larger stack than the small test host's.
    for ([_]bool{ false, true }) |counted| {
        machine.keep_counting = counted;
        for ([_]usize{ 4095, 4096, 4097 }) |depth| {
            var buffer: [80]u8 = undefined;
            try machine.interpretLine(try std.fmt.bufPrint(&buffer, "{d} ' Z CATCH", .{depth}));
            try std.testing.expectEqual(@as(forth.Cell, if (depth == 4095) 0 else -5), try machine.pop());
            try std.testing.expectEqual(@as(usize, 1), machine.data_depth);
            try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
            try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
            try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);
            try std.testing.expectEqual(locals_top, machine.locals_top);
            try machine.interpretLine("DROP 40 2 +");
            try expectStack(machine, &.{42});
            machine.data_depth = 0;
        }
    }
}

test "deep CATCH resolves deferred and DOES> targets within the call limit" {
    var output = Output{};
    var sizes = forth.Sizes.small;
    sizes.return_stack = 4096;
    const machine = try support.createMachineWith(&output, sizes);
    defer destroyMachine(machine);
    try machine.interpretLine("DEFER D : Z DUP IF 1- ['] D CATCH THROW THEN ; ' Z IS D");
    // Each CATCH of D enters both the DEFER and the colon definition Z.
    try machine.interpretLine("2047 ' D CATCH");
    try expectStack(machine, &.{ 0, 0 });
    machine.data_depth = 0;
    try machine.interpretLine("2048 ' D CATCH");
    try std.testing.expectEqual(@as(forth.Cell, -5), try machine.pop());
    machine.data_depth = 0;
    try machine.interpretLine(": DEF CREATE DOES> DROP DUP IF 1- ['] D CATCH THROW THEN ; DEF CHILD ' CHILD IS D");
    try machine.interpretLine("2047 ' D CATCH");
    try expectStack(machine, &.{ 0, 0 });
    machine.data_depth = 0;
    try machine.interpretLine("2048 ' D CATCH");
    try std.testing.expectEqual(@as(forth.Cell, -5), try machine.pop());
    try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
}

test "a deferred CATCH also keeps its callee in the execution loop" {
    var output = Output{};
    var sizes = forth.Sizes.small;
    sizes.return_stack = 4096;
    const machine = try support.createMachineWith(&output, sizes);
    defer destroyMachine(machine);
    try machine.interpretLine("DEFER CA ' CATCH IS CA VARIABLE XT : Z DUP IF 1- XT @ CA THROW THEN ; ' Z XT !");
    try machine.interpretLine("2047 ' Z CATCH");
    try expectStack(machine, &.{ 0, 0 });
    machine.data_depth = 0;
    try machine.interpretLine("2048 ' Z CATCH");
    try std.testing.expectEqual(@as(forth.Cell, -5), try machine.pop());
    try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
}

test "an uninitialized DEFER still warns at the call limit, including through CATCH" {
    var output = Output{};
    var sizes = forth.Sizes.small;
    sizes.return_stack = 16;
    const machine = try support.createMachineWith(&output, sizes);
    defer destroyMachine(machine);
    try machine.interpretLine("DEFER EMPTY : Z DUP IF 1- RECURSE ELSE ['] EMPTY CATCH THEN ; 15 ' Z CATCH");
    try expectStack(machine, &.{ 0, 0, 0 });
    machine.data_depth = 0;
    try machine.interpretLine(": Y DUP IF 1- RECURSE ELSE EMPTY THEN ; 15 ' Y CATCH");
    try expectStack(machine, &.{ 0, 0 });
    try std.testing.expectEqualStrings("WARNING: DEFERRED WORD EMPTY IS UNINITIALIZED\n" ++
        "WARNING: DEFERRED WORD EMPTY IS UNINITIALIZED\n", output.written());
}

test "compiled CATCH restores nested callers, loops, and locals" {
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);
    const locals_top = machine.locals_top;
    try machine.interpretLine(": FAIL 99 >R 3 0 DO 7 { x } x THROW LOOP ;");
    try machine.interpretLine(": INNER 11 { a } ['] FAIL CATCH a + ; : OUTER ['] INNER CATCH ; OUTER");
    try expectStack(machine, &.{ 18, 0 });
    try std.testing.expectEqual(@as(usize, 0), machine.return_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.loop_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
    try std.testing.expectEqual(locals_top, machine.locals_top);
    machine.data_depth = 0;
    // EXIT and DOES> return through the same CATCH continuation as the end of a word.
    try machine.interpretLine(": EARLY 3 EXIT 4 ; : DEF CREATE DOES> DROP 5 ; DEF DATA");
    try machine.interpretLine(": RUN ['] EARLY CATCH ['] DATA CATCH ; RUN");
    try expectStack(machine, &.{ 3, 0, 5, 0 });
    machine.data_depth = 0;
    // A CATCH reached by EXECUTE or a SYNONYM must also enter the existing loop.
    try machine.interpretLine("SYNONYM CA CATCH : ALIAS ['] FAIL CA ; : DYNAMIC ['] FAIL ['] CATCH EXECUTE ; ALIAS DYNAMIC");
    try expectStack(machine, &.{ 7, 7 });
    try std.testing.expectEqual(locals_top, machine.locals_top);
    try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
}

test "BYE unwinds compiled CATCH continuations" {
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);
    try machine.interpretLine(": STOP BYE ; : INNER ['] STOP CATCH ; : OUTER ['] INNER CATCH ; OUTER");
    try expectStack(machine, &.{ 0, 0 });
    try std.testing.expect(machine.halted);
    try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);
}

test "a successful CATCH without room for zero throws to its caller" {
    var output = Output{};
    var sizes = forth.Sizes.small;
    sizes.data_stack = 16;
    const machine = try support.createMachineWith(&output, sizes);
    defer destroyMachine(machine);
    try machine.interpretLine(": FULL 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 ; : INNER ['] FULL CATCH ; : OUTER ['] INNER CATCH ; OUTER");
    try expectStack(machine, &.{-3});
    try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
}

test "CATCH result overflow keeps the restored caller PC and BYE state" {
    for ([_]bool{ false, true }) |counted| {
        for ([_]bool{ false, true }) |bye| {
            for ([_]bool{ false, true }) |outer| {
                var output = Output{};
                var sizes = forth.Sizes.small;
                sizes.data_stack = 16;
                const machine = try createMachineWith(&output, sizes);
                defer destroyMachine(machine);
                machine.keep_counting = counted;
                try machine.interpretLine(if (bye)
                    ": FULL 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 BYE ;"
                else
                    ": FULL 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 ;");
                try machine.interpretLine(": INNER ['] FULL CATCH ; : OUTER ['] INNER CATCH ;");
                const inner = machine.words[try machine.lookupOrFail("INNER")];
                // CATCH is followed by EXIT. If pushing its success code fails,
                // the saved PC must already be back in INNER, just after CATCH.
                const expected_pc = inner.code_end - 1;
                if (outer) {
                    try machine.interpretLine("OUTER");
                    try expectStack(machine, &.{-3});
                } else {
                    try std.testing.expectError(error.StackOverflow, machine.interpretLine("INNER"));
                    try std.testing.expectEqual(@as(usize, 16), machine.data_depth);
                    for (machine.data_stack[0..16], 1..) |value, expected| {
                        try std.testing.expectEqual(@as(forth.Cell, @intCast(expected)), value);
                    }
                    if (@import("../core/defs.zig").debug_enabled) {
                        try std.testing.expectEqual(expected_pc, machine.failed_pc);
                        try std.testing.expect(machine.backtrace_count != 0);
                        // Backtrace entries name the failing operation itself.
                        try std.testing.expectEqual(expected_pc - 1, machine.backtrace[0]);
                    }
                }
                try std.testing.expectEqual(bye, machine.halted);
                try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
                try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);
                try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
            }
        }
    }
}

test "helper failures keep the caller PC and the innermost backtrace PC" {
    try support.skipWithout(&.{.debug});
    const cases = .{
        .{ "DEFER D ' DROP IS D : RUN D ;", "RUN", false },
        .{ ": RUN { XT: action } action ;", "' DROP RUN", false },
        .{ ": DEF CREATE DOES> DROP DROP ; DEF CHILD : RUN CHILD ;", "RUN", true },
    };
    inline for (cases) |case| {
        for ([_]bool{ false, true }) |counted| {
            var output = Output{};
            const machine = try createMachine(&output);
            defer destroyMachine(machine);
            machine.keep_counting = counted;
            try machine.interpretLine(case[0]);
            const caller = machine.words[try machine.lookupOrFail("RUN")];
            const failed_operation = if (case[2])
                machine.words[try machine.lookupOrFail("CHILD")].does_code_end - 2
            else
                caller.code_end - 2;
            try std.testing.expectError(error.StackUnderflow, machine.interpretLine(case[1]));
            try std.testing.expectEqual(caller.code_end - 1, machine.failed_pc);
            try std.testing.expect(machine.backtrace_count != 0);
            try std.testing.expectEqual(failed_operation, machine.backtrace[0]);
            try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
            try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);
            try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
        }
    }
}

test "PC at the u16 code limit branches and returns through both loop exits" {
    for ([_]bool{ false, true }) |counted| {
        var output = Output{};
        const machine = try createMachine(&output);
        defer destroyMachine(machine);
        // This VM test rewrites Ops or asserts VM dispatch directly.
        machine.no_native_code = true;
        machine.keep_counting = counted;
        try machine.interpretLine(": EDGE DUP IF DROP 41 ELSE DROP 42 THEN ; : CALL 0 ;");
        const edge_id = try machine.lookupOrFail("EDGE");
        const caller = machine.words[try machine.lookupOrFail("CALL")];
        const edge = machine.words[edge_id];
        const end = @import("../core/memory_map.zig").max_code;
        const start: u16 = @intCast(end - (edge.code_end - edge.code_start));
        @memcpy(machine.code[start..end], machine.code[edge.code_start..edge.code_end]);
        for (machine.code[start..end]) |*op| {
            if (op.kind == .branch or op.kind == .branch_zero) op.value += start - edge.code_start;
        }
        machine.words[edge_id].code_start = start;
        machine.words[edge_id].code_end = end;
        machine.code_count = end;
        // An ordinary call ensures returning from the top of the code area
        // restores the low-address caller instead of ending the whole loop.
        machine.code[caller.code_start] = .{ .kind = .call, .value = edge_id };
        const last = machine.code[end - 1];
        try std.testing.expectEqual(@import("../core/defs.zig").OpKind.exit, last.kind);
        for ([_]bool{ false, true }) |implicit| {
            machine.code[end - 1] = if (implicit) .{ .kind = .literal, .value = 7 } else last;
            for ([_]forth.Cell{ 0, 1 }) |flag| {
                try machine.push(flag);
                try machine.executeWord(try machine.lookupOrFail("CALL"));
                if (implicit) try std.testing.expectEqual(@as(forth.Cell, 7), try machine.pop());
                try expectStack(machine, &.{if (flag == 0) 42 else 41});
                machine.data_depth = 0;
                try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
                try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);
            }
        }
    }
}

test "compiled CATCH consumes an invalid xt before propagating its error" {
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);
    try machine.interpretLine(": BAD -1 CATCH ;");
    try std.testing.expectError(error.InvalidExecutionToken, machine.interpretLine("BAD"));
    try expectStack(machine, &.{});
    try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
}

test "host output reentry preserves an outer CATCH and its locals" {
    const Reentry = struct {
        machine: *forth.State,
        inner: u16,
        entered: bool = false,
        restored: bool = false,
        failure: ?anyerror = null,

        fn write(context: ?*anyopaque, bytes: []const u8) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            if (self.entered or bytes.len == 0) return;
            self.entered = true;
            const m = self.machine;
            const catches = m.catch_depth;
            const frames = m.frame_depth;
            const calls = m.call_depth;
            const locals = m.locals_top;
            const counted = m.in_counted;
            m.executeWord(self.inner) catch |err| {
                self.failure = err;
                return;
            };
            self.restored = m.catch_depth == catches and m.frame_depth == frames and
                m.call_depth == calls and m.locals_top == locals and m.in_counted == counted;
        }
    };
    for ([_]bool{ false, true }) |counted| {
        var output = Output{};
        const machine = try createMachine(&output);
        defer destroyMachine(machine);
        machine.keep_counting = counted;
        try machine.interpretLine(": FAIL { n } n -77 THROW ; : INNER 100 ['] FAIL CATCH DROP DROP ; : CALLEE { n } 65 EMIT n 2 + ; : RUN 40 ['] CALLEE CATCH ;");
        var reentry = Reentry{ .machine = machine, .inner = try machine.lookupOrFail("INNER") };
        const writer = machine.writer;
        defer machine.writer = writer;
        machine.writer = .{ .context = &reentry, .write_fn = Reentry.write };
        try machine.interpretLine("RUN");
        try std.testing.expect(reentry.entered and reentry.restored);
        try std.testing.expect(reentry.failure == null);
        try expectStack(machine, &.{ 42, 0 });
        try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
        try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
        try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);
    }
}

test "QUIT and step limits escape compiled CATCH and discard its continuation" {
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);
    try machine.interpretLine(": Q QUIT ; : RUN-Q ['] Q CATCH ;");
    try std.testing.expectError(error.Quit, machine.interpretLine("RUN-Q"));
    try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
    if (@import("../core/defs.zig").debug_enabled) {
        try machine.interpretLine(": FOREVER BEGIN AGAIN ; : RUN-LIMIT ['] FOREVER CATCH ;");
        machine.step_limit = 20;
        machine.resetSteps();
        try std.testing.expectError(error.StepLimit, machine.interpretLine("RUN-LIMIT"));
        try std.testing.expectEqual(@as(usize, 0), machine.catch_depth);
        try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
        machine.step_limit = 0;
    }
    try machine.interpretLine("40 2 +");
    try expectStack(machine, &.{42});
}

test "deep dynamic recursion through CATCH uses VM frames" {
    var output = Output{};
    var sizes = forth.Sizes.small;
    sizes.data_stack = 4096;
    sizes.return_stack = 4096;
    sizes.float_stack = 4096;
    const machine = try createMachineWith(&output, sizes);
    defer destroyMachine(machine);

    try machine.interpretLine("VARIABLE ZXT : Z DUP IF 1- ZXT @ CATCH THROW THEN ; ' Z ZXT !");
    try machine.interpretLine("2047 ' Z CATCH");
    try std.testing.expectEqual(@as(forth.Cell, 0), try machine.pop());
    try expectStack(machine, &.{0});
    try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.return_depth);

    machine.data_depth = 0;
    try machine.interpretLine("SYNONYM CATCH-ALIAS CATCH : SYNONYM-CATCH DUP IF 1- ZXT @ CATCH-ALIAS THROW THEN ; ' SYNONYM-CATCH ZXT !");
    try machine.interpretLine("2047 ' SYNONYM-CATCH CATCH");
    try std.testing.expectEqual(@as(forth.Cell, 0), try machine.pop());
    try expectStack(machine, &.{0});

    machine.data_depth = 0;
    try machine.interpretLine("VARIABLE CATCH-XT ' CATCH CATCH-XT ! : EXECUTE-CATCH DUP IF 1- ZXT @ CATCH-XT @ EXECUTE THROW THEN ; ' EXECUTE-CATCH ZXT !");
    try machine.interpretLine("2047 ' EXECUTE-CATCH CATCH");
    try std.testing.expectEqual(@as(forth.Cell, 0), try machine.pop());
    try expectStack(machine, &.{0});

    machine.data_depth = 0;
    try machine.interpretLine("DEFER CATCHER VARIABLE DXT : DEFER-CATCH DUP IF 1- DXT @ CATCHER THROW THEN ; ' DEFER-CATCH DXT ! ' CATCH IS CATCHER");
    try machine.interpretLine("2047 ' DEFER-CATCH CATCH");
    try std.testing.expectEqual(@as(forth.Cell, 0), try machine.pop());
    try expectStack(machine, &.{0});
    try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);

    machine.data_depth = 0;
    try machine.interpretLine(": SUPPRESS DUP IF 1- ZXT @ CATCH DROP ELSE DROP THEN ; ' SUPPRESS ZXT !");
    try machine.interpretLine("4096 ' SUPPRESS CATCH");
    try std.testing.expectEqual(@as(forth.Cell, 0), try machine.pop());
    try expectStack(machine, &.{0});
    try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);

    machine.data_depth = 0;
    const locals_top = machine.locals_top;
    try machine.interpretLine("VARIABLE DEEP-COUNT : DEEP-THROW { n } DEEP-COUNT @ DUP IF 1- DEEP-COUNT ! 0 ZXT @ CATCH THROW ELSE 77 THROW THEN ; ' DEEP-THROW ZXT !");
    try machine.interpretLine("2047 DEEP-COUNT ! 0 ' DEEP-THROW CATCH");
    try std.testing.expectEqual(@as(forth.Cell, 77), try machine.pop());
    try expectStack(machine, &.{0});
    try std.testing.expectEqual(locals_top, machine.locals_top);
    try std.testing.expectEqual(@as(usize, 0), machine.call_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.frame_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.return_depth);
}

test "CATCH returns 0 or the THROW code and restores the stack depths like gforth" {
    try support.skipWithoutFloat();
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);

    try machine.interpretLine(": T 1 2 3 5 THROW ; 9 ' T CATCH");
    try expectStack(machine, &.{ 9, 5 });
    machine.data_depth = 0;
    try machine.interpretLine(": U DROP DROP DROP DROP ; 1 2 ' U CATCH");
    try expectStack(machine, &.{ 1, 2, -4 });
    machine.data_depth = 0;
    try machine.interpretLine("1 2 ' + CATCH : V 1 0 / ; ' V CATCH ' ABORT CATCH S\" NOSUCHWORD\" ' EVALUATE CATCH NIP NIP");
    try expectStack(machine, &.{ 3, 0, -10, -1, -13 });
    machine.data_depth = 0;
    try machine.interpretLine("1E 2E : X FDROP FDROP 3 THROW ; ' X CATCH : W 1 >R 2 >R 7 THROW ; ' W CATCH : TEST-LINES 10 0 DO I 5 = IF 8 THROW THEN LOOP ; ' TEST-LINES CATCH");
    try expectStack(machine, &.{ 3, 7, 8 });
    try expectFloatStack(machine, &.{ 1, 2 });
    try std.testing.expectEqual(@as(usize, 0), machine.return_depth);
    try std.testing.expectEqual(@as(usize, 0), machine.loop_depth);
    try std.testing.expectEqualStrings("", output.written());
}

test "CATCH works with file iors, nested catches, locals, and $TMP" {
    try support.skipWithout(&.{.files});
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);
    const locals_top = machine.locals_top;

    try machine.interpretLine(": OPEN S\" none.txt\" R/O OPEN-FILE THROW ; ' OPEN CATCH");
    try machine.interpretLine(": INNER 4 THROW ; : OUTER ['] INNER CATCH 10 + THROW ; ' OUTER CATCH");
    try machine.interpretLine(": LOC 5 { a } a 9 THROW ; ' LOC CATCH : NOISY .\" hidden\" 6 THROW ; : CAP ['] NOISY $TMP ; ' CAP CATCH");
    try expectStack(machine, &.{ forth.errnoIor(2), 14, 9, 6 });
    try std.testing.expectEqual(locals_top, machine.locals_top);
    try machine.interpretLine(".\" shown\"");
    try std.testing.expectEqualStrings("shown", output.written());
}

test "a THROWn interpreter code is reported like the original error" {
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);

    const lines = [_][]const u8{ ": V 1 0 / ; ' V CATCH THROW", "-1 ' THROW CATCH THROW", "-13 THROW", "S\" MISSING\" ' EVALUATE CATCH THROW" };
    const errors = [_]anyerror{ error.DivisionByZero, error.Aborted, error.Thrown, error.Thrown };
    for (lines, errors) |line, expected| {
        try std.testing.expectError(expected, machine.interpretLine(line));
        machine.report(expected);
    }
    try std.testing.expectEqualStrings("DIVISION BY ZERO !\nUNDEFINED WORD !\nUNDEFINED WORD !\n", output.written());
}

test "CATCH abandons a definition started by the caught word" {
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);
    const words = machine.word_count;
    const code = machine.code_count;

    try machine.interpretLine("S\" : HALF 1 MISSING\" ' EVALUATE CATCH NIP NIP STATE @");
    try expectStack(machine, &.{ -13, 0 });
    try std.testing.expectEqual(words, machine.word_count);
    try std.testing.expectEqual(code, machine.code_count);
    try std.testing.expect(!machine.defining);
    try machine.interpretLine(": AFTER 3 ; AFTER");
    try expectStack(machine, &.{ -13, 0, 3 });
}

test "EXECUTE and a DEFER in compiled code run every kind of word" {
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);

    // A colon definition (called in the loop that runs the caller), a built-in word,
    // a constant, a word made by a DOES> definer, a name made by SYNONYM, and a DEFER.
    try machine.interpretLine(": TWICE 2* ; 7 CONSTANT SEVEN : ADDER CREATE , DOES> @ + ; 5 ADDER PLUS5 SYNONYM DOUBLE TWICE DEFER LATER ' TWICE IS LATER");
    try machine.interpretLine(": RUN ( x xt -- y ) EXECUTE 1+ ;");
    try machine.interpretLine("3 ' TWICE RUN  3 ' DUP RUN  ' SEVEN RUN  3 ' PLUS5 RUN  3 ' DOUBLE RUN  3 ' LATER RUN");
    try expectStack(machine, &.{ 7, 3, 4, 8, 9, 7, 7 });
    machine.data_depth = 0;

    // A DEFER called by its name: a colon definition, then a built-in word, then
    // another DEFER, then a name made by SYNONYM.
    try machine.interpretLine("DEFER OTHER ' TWICE IS OTHER : VIA ( x -- y ) LATER 1+ ;");
    try machine.interpretLine("3 VIA  ' NEGATE IS LATER 3 VIA  ' OTHER IS LATER 3 VIA  ' DOUBLE IS LATER 3 VIA");
    try expectStack(machine, &.{ 7, -2, 7, 7 });
    machine.data_depth = 0;

    // One without an action warns and goes on, as before.
    try machine.interpretLine("DEFER EMPTY : USES-EMPTY 1 EMPTY 2 ; USES-EMPTY");
    try expectStack(machine, &.{ 1, 2 });
    try std.testing.expectEqualStrings("WARNING: DEFERRED WORD EMPTY IS UNINITIALIZED\n", output.written());
    machine.data_depth = 0;

    // What is not an execution token is an error, and so is none.
    try std.testing.expectError(error.InvalidExecutionToken, machine.interpretLine("-1 ' TWICE DROP RUN"));
    machine.data_depth = 0;
    try std.testing.expectError(error.StackUnderflow, machine.interpretLine(": BARE EXECUTE ; BARE"));
    machine.data_depth = 0;

    // The words called this way return to where they were called, also from a loop
    // and with locals in the caller.
    try machine.interpretLine(": SUM-TWICE { n -- sum } 0 n 0 DO I ['] TWICE EXECUTE + LOOP n + ; 4 SUM-TWICE");
    try expectStack(machine, &.{16});
}

test "a definition with EXECUTE keeps it through SEE and a dictionary image" {
    try support.skipWithout(&.{.image});
    var output = Output{};
    const source = try createMachine(&output);
    defer destroyMachine(source);
    try source.interpretLine(": TWICE 2* ; : RUN ( x xt -- y ) EXECUTE 1+ ;" ++ support.see(" SEE RUN"));
    try std.testing.expectEqualStrings(support.see(": RUN\n  EXECUTE 1+\n;\n"), output.written());
    const image = try std.testing.allocator.alloc(u8, forth.State.imageCapacity(.small));
    defer std.testing.allocator.free(image);
    const length = try source.encodeImage(image);

    const loaded = try createMachine(&output);
    defer destroyMachine(loaded);
    try loaded.restoreImage(image[0..length]);
    try loaded.interpretLine("3 ' TWICE RUN");
    try expectStack(loaded, &.{7});
}
