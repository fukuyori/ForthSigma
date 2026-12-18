const std = @import("std");
const forth = @import("../forth.zig");
const permissions = @import("../core/task_permissions.zig");
const inlining = @import("../core/inline_calls.zig");
const support = @import("support.zig");
fn inspect(vm: *forth.State, name: []const u8) !void {
    _ = try permissions.inspect(std.testing.allocator, vm, vm.lookup(name).?, .{});
}
test "worker admission accepts optimized arithmetic BEGIN and recursive static calls" {
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    try vm.interpretLine(": INC 1+ ; : CALC 0 BEGIN DUP 4 < WHILE INC REPEAT ; : REC DUP IF 1- RECURSE THEN ;");
    try inspect(vm, "CALC");
    try inspect(vm, "REC");
    try vm.interpretLine("CALC 3 REC");
    try support.expectStack(vm, &.{ 4, 0 });
}
test "worker admission rejects direct and indirect forbidden definitions" {
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    for ([_][]const u8{ "EXECUTE", "CATCH", "THROW", "PAD", "EVALUATE", "SYSTEM", "!", "LEAVE", ".", "CREATE" }) |name| {
        try std.testing.expectError(if (std.mem.eql(u8, name, "!")) error.MemoryChecksRequired else error.Denied, inspect(vm, name));
    }
    try vm.interpretLine(": BAD EXECUTE ; : INDIRECT BAD ; : LOOPY 2 0 DO LOOP ;");
    try std.testing.expectError(error.Denied, inspect(vm, "INDIRECT"));
    try inspect(vm, "LOOPY");
}
test "worker admission decodes actual Op dispatch and inline bodies" {
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    // This VM test rewrites Ops or asserts VM dispatch directly.
    vm.no_native_code = true;
    try vm.interpretLine(": ENTRY 1 ; : OTHER 2 ;");
    const id = vm.lookup("ENTRY").?;
    const pc = vm.words[id].code_start;
    const plus = vm.lookup("+").?;
    const execute = vm.lookup("EXECUTE").?;
    vm.code[pc] = .{ .kind = .call_builtin, .value = execute };
    try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    const original_plus = vm.words[plus];
    defer vm.words[plus] = original_plus;
    vm.words[plus].kind = .constant;
    vm.code[pc] = .{ .kind = .call_builtin, .value = plus };
    try inspect(vm, "ENTRY"); // VM uses builtin even if kind is not builtin.
    try vm.push(20);
    try vm.push(22);
    try vm.executeWord(id);
    try support.expectStack(vm, &.{42});
    vm.words[plus].builtin = .execute;
    try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    vm.code[pc] = .{ .kind = .call_colon, .value = plus };
    try std.testing.expectError(error.InvalidCode, inspect(vm, "ENTRY"));
    vm.code[pc] = .{ .kind = .call_builtin, .value = id };
    try std.testing.expectError(error.InvalidCode, inspect(vm, "ENTRY"));
    vm.code[pc] = .{ .kind = .call_colon, .value = inlining.operand(id, 2, 1) };
    vm.code[pc + 1] = .{ .kind = .execute };
    try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    vm.code[pc + 1] = .{ .kind = .add };
    try inspect(vm, "ENTRY");
    const other = vm.lookup("OTHER").?;
    vm.words[id].kind = .synonym;
    vm.words[id].value = other;
    vm.words[other].kind = .synonym;
    vm.words[other].value = id;
    try std.testing.expectError(error.SynonymCycle, inspect(vm, "ENTRY"));
    vm.words[id].has_does = true;
    try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
}
test "worker memory contract requires grants bounds write permission and native budget" {
    const grants = [_]permissions.Region{.{ .start = 100, .length = 10, .writable = false, .kind = .input }};
    try std.testing.expect(permissions.checkAccess(&grants, 100, 10, false, 10));
    try std.testing.expect(!permissions.checkAccess(&grants, 100, 10, true, 10));
    try std.testing.expect(!permissions.checkAccess(&grants, 99, 1, false, 10));
    try std.testing.expect(!permissions.checkAccess(&grants, 109, 2, false, 10));
    try std.testing.expect(!permissions.checkAccess(&grants, 100, -1, false, 10));
    try std.testing.expect(!permissions.checkAccess(&grants, 100, 10, false, 9));
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    const gate = permissions.MemoryGate{ .context = &grants, .check = denyMemory };
    const result = try permissions.inspect(std.testing.allocator, vm, vm.lookup("@").?, .{ .memory_gate = &gate, .max_native_bytes = 123 });
    try std.testing.expectEqual(&gate, result.memory_gate.?);
    try std.testing.expect(!gate.permits(&.{}, 0, 123));
    try std.testing.expectEqual(@as(usize, 123), result.max_native_bytes);
}

test "protected worker regions cannot be granted even for reading" {
    for ([_]permissions.RegionKind{ .system, .block_buffer, .heap_header, .local_frame }) |kind| {
        const grants = [_]permissions.Region{.{ .start = 100, .length = 10, .writable = true, .kind = kind }};
        try std.testing.expect(!permissions.checkAccess(&grants, 100, 1, false, 10));
        try std.testing.expect(!permissions.checkAccess(&grants, 100, 1, true, 10));
    }
}

test "worker denies every non-admitted control operation in copied code" {
    const defs = @import("../core/defs.zig");
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    try vm.interpretLine(": ENTRY 1 ;");
    const id = vm.lookup("ENTRY").?;
    const pc = vm.words[id].code_start;
    for ([_]defs.OpKind{
        .execute,       .local_execute, .does,      .abort_string, .print_string, .compile_call,
        .local_address, .store_value,   .add_value,
    }) |kind| {
        vm.code[pc] = .{ .kind = kind };
        try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    }
    for ([_]defs.WordKind{ .forward, .deferred, .marker, .vocabulary, .exception_entry }) |kind| {
        vm.words[id].kind = kind;
        try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    }
}

test "worker builtin forms cannot hide forbidden implementations" {
    const defs = @import("../core/defs.zig");
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    try vm.interpretLine(": ENTRY 1 ; : SAFE 2 ;");
    const entry = vm.lookup("ENTRY").?;
    const pc = vm.words[entry].code_start;
    vm.code[pc] = .{ .kind = .builtin, .value = @backingInt(defs.Builtin.execute) };
    try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    vm.code[pc] = .{ .kind = .call, .value = vm.lookup("EXECUTE").? };
    try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    vm.code[pc] = .{ .kind = .branch, .value = @as(forth.Cell, pc) - 1 };
    try std.testing.expectError(error.InvalidCode, inspect(vm, "ENTRY"));
    const safe = vm.lookup("SAFE").?;
    vm.words[entry].kind = .synonym;
    vm.words[entry].value = safe;
    try inspect(vm, "ENTRY");
}

fn denyMemory(_: *const anyopaque, _: []const permissions.Access, _: usize) bool {
    return false;
}

test "worker rejects protected overlaps before accepting payload grants" {
    for ([_]permissions.RegionKind{ .system, .block_buffer, .heap_header, .local_frame }) |kind| {
        for ([_]bool{ false, true }) |reverse| {
            var grants = [_]permissions.Region{
                .{ .start = 90, .length = 40, .writable = true, .kind = .heap_payload },
                .{ .start = 100, .length = 10, .writable = true, .kind = kind },
            };
            if (reverse) std.mem.swap(permissions.Region, &grants[0], &grants[1]);
            for ([_]bool{ false, true }) |write| {
                for ([_][2]forth.Cell{ .{ 99, 2 }, .{ 100, 1 }, .{ 109, 2 }, .{ 90, 30 } }) |range| {
                    try std.testing.expect(!permissions.checkAccess(&grants, range[0], range[1], write, 40));
                }
                try std.testing.expect(permissions.checkAccess(&grants, 90, 10, write, 40));
                try std.testing.expect(permissions.checkAccess(&grants, 110, 10, write, 40));
            }
        }
    }
}

test "worker admission rejects dirty state and counted settings individually" {
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    inline for (.{ "halted", "compiling", "defining" }) |field| {
        @field(vm, field) = true;
        try std.testing.expectError(error.DirtyVm, inspect(vm, "+"));
        @field(vm, field) = false;
    }
    inline for (.{ "return_depth", "loop_depth", "catch_depth", "frame_depth", "call_depth", "control_depth", "interpret_loop_depth", "quote_depth" }) |field| {
        @field(vm, field) = 1;
        try std.testing.expectError(error.DirtyVm, inspect(vm, "+"));
        @field(vm, field) = 0;
    }
    vm.output_error = -1;
    try std.testing.expectError(error.DirtyVm, inspect(vm, "+"));
    vm.output_error = null;
    inline for (.{ "tracing", "keep_counting", "in_counted" }) |field| {
        @field(vm, field) = true;
        try std.testing.expectError(error.CountedMode, inspect(vm, "+"));
        @field(vm, field) = false;
    }
    inline for (.{ "step_limit", "cell_watch_count" }) |field| {
        @field(vm, field) = 1;
        try std.testing.expectError(error.CountedMode, inspect(vm, "+"));
        @field(vm, field) = 0;
    }
    inline for (.{ .armed, .on }) |mode| {
        vm.stepper = mode;
        try std.testing.expectError(error.CountedMode, inspect(vm, "+"));
    }
    vm.stepper = .off;
    var profile: forth.Profile = undefined;
    vm.profile = &profile;
    try std.testing.expectError(error.CountedMode, inspect(vm, "+"));
    vm.profile = null;
    if (comptime @import("../core/defs.zig").debug_enabled) {
        vm.execution.depth = 1;
        try std.testing.expectError(error.CountedMode, inspect(vm, "+"));
        vm.execution.depth = 0;
    }
    try inspect(vm, "+");
}

test "worker admission covers word kinds strings malformed guards and builtin escapes" {
    const defs = @import("../core/defs.zig");
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    try vm.interpretLine(": ENTRY 1 ; : TARGET 2 ; : MAKER CREATE DOES> 1 ; MAKER CHILD");
    const entry = vm.lookup("ENTRY").?;
    const target = vm.lookup("TARGET").?;
    const child = vm.lookup("CHILD").?;
    const pc = vm.words[entry].code_start;
    const end = vm.words[entry].code_end;
    const saved = vm.words[target];
    for ([_]defs.WordKind{ .value, .fvalue, .two_constant, .field, .constant, .variable }) |kind| {
        vm.words[target].kind = kind;
        vm.code[pc] = .{ .kind = .call, .value = target };
        switch (kind) {
            .field, .constant, .variable => try inspect(vm, "ENTRY"),
            else => try std.testing.expectError(error.Denied, inspect(vm, "ENTRY")),
        }
    }
    vm.words[target] = saved;
    try std.testing.expect(vm.words[child].has_does);
    vm.code[pc] = .{ .kind = .call, .value = child };
    try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    for ([_]defs.OpKind{ .string_literal, .counted_string }) |kind| {
        vm.code[pc] = .{ .kind = kind, .value = 0 };
        vm.memory[0] = 0;
        try std.testing.expectError(error.MemoryChecksRequired, inspect(vm, "ENTRY"));
    }
    for ([_]defs.OpKind{ .branch, .branch_zero }) |kind| {
        vm.code[pc] = .{ .kind = kind, .value = @as(forth.Cell, end) + 1 };
        try std.testing.expectError(error.InvalidCode, inspect(vm, "ENTRY"));
    }
    vm.code[pc] = .{ .kind = .execution_token, .value = vm.word_count };
    try std.testing.expectError(error.InvalidCode, inspect(vm, "ENTRY"));
    for ([_]struct { id: u16, span: u16, depth: u16, does: bool, expected: permissions.Error }{
        .{ .id = vm.lookup("+").?, .span = 1, .depth = 1, .does = false, .expected = error.InvalidCode },
        .{ .id = target, .span = 1, .depth = 1, .does = true, .expected = error.Denied },
        .{ .id = target, .span = end - pc + 1, .depth = 1, .does = false, .expected = error.InvalidCode },
        .{ .id = target, .span = 1, .depth = 0, .does = false, .expected = error.InvalidCode },
    }) |case| {
        vm.words[target].has_does = case.does;
        vm.code[pc] = .{ .kind = .call_colon, .value = inlining.operand(case.id, case.span, case.depth) };
        try std.testing.expectError(case.expected, inspect(vm, "ENTRY"));
    }
    vm.words[target] = saved;
    for ([_]defs.Builtin{ .fast_throw, .assert_paren, .assert_run, .assert_close, .assert_level, .assert_zero, .assert_one, .assert_two, .assert_three, .abort }) |builtin| {
        vm.words[target].kind = .builtin;
        vm.words[target].builtin = builtin;
        vm.code[pc] = .{ .kind = .call, .value = target };
        try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
        vm.code[pc] = .{ .kind = .builtin, .value = @backingInt(builtin) };
        try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    }
    vm.code[pc] = .{ .kind = .abort_string, .value = 0 };
    try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
}

test "worker admission checks compiled string and abort quote bodies" {
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    for ([_]struct { source: []const u8, expected: permissions.Error }{
        .{ .source = ": CASE S\" text\" ;", .expected = error.MemoryChecksRequired },
        .{ .source = ": CASE C\" text\" ;", .expected = error.MemoryChecksRequired },
        .{ .source = ": CASE ABORT\" text\" ;", .expected = error.Denied },
    }) |case| {
        try vm.interpretLine(case.source);
        try std.testing.expectError(case.expected, inspect(vm, "CASE"));
    }
}

fn allowMemory(context: *const anyopaque, accesses: []const permissions.Access, native_bytes: usize) bool {
    const expected: *const usize = @ptrCast(@alignCast(context));
    return accesses.len == 2 and accesses[0].address == 100 and
        accesses[1].write and native_bytes == expected.*;
}

test "worker gate invokes supplied checker and enforces total native budget" {
    const work: usize = 20;
    const gate = permissions.MemoryGate{ .context = &work, .check = allowMemory };
    const accesses = [_]permissions.Access{
        .{ .address = 100, .length = 10, .write = false },
        .{ .address = 200, .length = 10, .write = true },
    };
    try std.testing.expect(gate.permits(&accesses, 20, 20));
    try std.testing.expect(!gate.permits(&accesses, 20, 19));
    try std.testing.expect(!gate.permits(accesses[0..1], 20, 20));
}

test "worker locals and loop operands reject malformed code before conversion" {
    const defs = @import("../core/defs.zig");
    const loops = @import("../core/words_loops.zig");
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    try vm.interpretLine(": ENTRY { x } x ; : OTHER { y } y ;");
    const id = vm.lookup("ENTRY").?;
    const pc = vm.words[id].code_start;
    const end = vm.words[id].code_end;
    const saved = vm.code[pc];
    try inspect(vm, "ENTRY"); // specialized locals
    vm.code[pc] = .{ .kind = .local_frame, .value = vm.lookup("OTHER").? };
    try std.testing.expectError(error.InvalidCode, inspect(vm, "ENTRY"));
    vm.code[pc] = .{ .kind = .local_frame, .value = vm.word_count };
    try std.testing.expectError(error.InvalidCode, inspect(vm, "ENTRY"));
    for ([_]forth.Cell{ -1, @as(forth.Cell, 255) << 32, @as(forth.Cell, 256) << 32, 8, 1, (@as(forth.Cell, @backingInt(defs.LocalKind.double)) << 32) }) |value| {
        // offset 1 leaves only seven bytes for a cell; double needs sixteen.
        vm.code[pc] = .{ .kind = .local_fetch, .value = value };
        try std.testing.expectError(error.InvalidCode, inspect(vm, "ENTRY"));
    }
    for ([_]defs.OpKind{ .local_store, .local_fetch }) |kind| {
        vm.code[pc] = .{ .kind = kind, .value = @as(forth.Cell, @backingInt(defs.LocalKind.xt)) << 32 };
        try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    }
    for ([_]defs.OpKind{ .local_address, .local_execute }) |kind| {
        vm.code[pc] = .{ .kind = kind };
        try std.testing.expectError(error.Denied, inspect(vm, "ENTRY"));
    }
    for ([_]defs.OpKind{ .do_loop, .q_do_loop, .positive_do, .unsigned_positive_do, .negative_do, .unsigned_negative_do, .inclusive_negative_do, .unsigned_inclusive_negative_do, .for_loop, .memory_up_do, .memory_down_do, .loop, .plus_loop, .negative_loop, .next_loop }) |kind| {
        for ([_]forth.Cell{ @as(forth.Cell, pc) - 1, end, -1, 1 << 40 }) |target| {
            vm.code[pc] = .{ .kind = kind, .value = target };
            try std.testing.expectError(error.InvalidCode, inspect(vm, "ENTRY"));
        }
        vm.code[pc] = .{ .kind = kind, .value = pc };
        try inspect(vm, "ENTRY");
        if (loops.isEntry(kind)) {
            vm.code[pc].value |= loops.done_flag;
            try inspect(vm, "ENTRY");
            vm.code[pc].value = @as(forth.Cell, end) | loops.done_flag;
            try std.testing.expectError(error.InvalidCode, inspect(vm, "ENTRY"));
        }
    }
    vm.code[pc] = saved;
    try vm.interpretLine(": QUOTED { outer } 2 0 DO outer DROP LOOP [: { x } 2 0 DO x DROP LOOP ;] 2 0 DO outer DROP LOOP EXECUTE ;");
    // All local/loop operands pass before the final denied EXECUTE is reached.
    try std.testing.expectError(error.Denied, inspect(vm, "QUOTED"));
    const quoted = vm.lookup("QUOTED").?;
    var quotation_frame: ?usize = null;
    for (vm.code[vm.words[quoted].code_start..vm.words[quoted].code_end], vm.words[quoted].code_start..) |raw, at| {
        const op = defs.canonicalLocal(raw);
        if (op.kind == .local_frame and op.value != quoted) {
            quotation_frame = at;
            break;
        }
    }
    try std.testing.expect(quotation_frame != null);
    const frame_pc = quotation_frame.?;
    const frame = vm.code[frame_pc];
    vm.code[frame_pc] = .{ .kind = .local_frame, .value = quoted };
    try std.testing.expectError(error.InvalidCode, inspect(vm, "QUOTED"));
    vm.code[frame_pc] = frame;
    // Also inspect the canonical serialized representation, then its restored form.
    const image = try std.testing.allocator.alloc(u8, try vm.encodedSize());
    defer std.testing.allocator.free(image);
    _ = try vm.encodeImage(image);
    const format = @import("../core/image_format.zig");
    const workspace = try std.testing.allocator.create(format.Workspace);
    defer std.testing.allocator.destroy(workspace);
    const view = try format.parse(image, workspace);
    try std.testing.expectError(error.Denied, permissions.inspectImage(std.testing.allocator, view, quoted, .{}));
    const restored = try support.createMachine(&output);
    defer support.destroyMachine(restored);
    try restored.restoreImage(image);
    try std.testing.expectError(error.Denied, inspect(restored, "QUOTED"));
}

test "worker admission keeps address locals dynamic calls values and defers denied" {
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    for ([_][]const u8{ ": BAD { W^ x } x ;", ": BAD { XT: x } x ;", "1 VALUE V : BAD V ;", "DEFER D : BAD D ;", ": BAD EXECUTE ;", ": BAD CATCH ;", ": BAD 0 THROW ;" }) |source| {
        try vm.interpretLine(source);
        try std.testing.expectError(error.Denied, inspect(vm, "BAD"));
    }
}

test "admitted workers compute with typed locals counted loops nested calls and recursion" {
    const defs = @import("../core/defs.zig");
    const token: @import("../core/runtime_base.zig").Cancellation = .{};
    for ([_]struct { source: []const u8, result: []const forth.Cell }{
        .{ .source = ": T 3 0 DO 2 0 DO 2 0 DO I J + K + LOOP LOOP LOOP ;", .result = &.{ 0, 1, 1, 2, 1, 2, 2, 3, 2, 3, 3, 4 } },
        .{ .source = ": T 6 0 DO I 2 +LOOP ;", .result = &.{ 0, 2, 4 } },
        .{ .source = ": T 0 5 DO I 2 -LOOP ;", .result = &.{ 5, 3, 1 } },
        .{ .source = ": T 2 FOR I NEXT ;", .result = &.{ 2, 1, 0 } },
        .{ .source = ": T 100 5 2 MEM+DO I LOOP 100 5 2 MEM-DO I LOOP ;", .result = &.{ 100, 102, 104, 103, 101 } },
        .{ .source = ": T 3 0 DO I LEAVE LOOP ;", .result = &.{0} },
        .{ .source = ": T 3 0 DO I I 1 = ?LEAVE LOOP ;", .result = &.{ 0, 1 } },
        .{ .source = ": T 3 0 DO I UNLOOP EXIT LOOP ;", .result = &.{0} },
        .{ .source = ": T 3 0 DO I LEAVE DONE UNLOOP 9 ;", .result = &.{ 0, 9 } },
        .{ .source = ": T 0 0 ?DO 99 LEAVE DONE UNLOOP 7 ;", .result = &.{7} },
        .{ .source = ": T 2 0 +DO I LOOP 2 0 U+DO I LOOP 0 2 -DO I 1 -LOOP 0 2 U-DO I 1 -LOOP 0 0 -[DO I -1 +LOOP 0 0 U-[DO I -1 +LOOP ;", .result = &.{ 0, 1, 0, 1, 2, 1, 2, 1, 0, 0 } },
        .{ .source = ": H I I' DELTA-I ; : T 2 0 DO H LOOP ;", .result = &.{ 0, 2, 2, 1, 2, 1 } },
        .{ .source = ": H { x } x 2* ; : T 21 { x } x H x + ;", .result = &.{63} },
        .{ .source = ": R { n } n 0> IF n 1- RECURSE n + ELSE 0 THEN ; : T 4 R ;", .result = &.{10} },
        .{ .source = ": T 123. { D: d } d ;", .result = &.{ 123, 0 } },
        .{ .source = ": T 300 { C: c } c ;", .result = &.{44} },
        .{ .source = ": T { | x } x ;", .result = &.{0} },
    }) |case| {
        var output = support.Output{};
        const vm = try support.createMachine(&output);
        defer support.destroyMachine(vm);
        try vm.interpretLine(case.source);
        try inspect(vm, "T");
        const base = vm.locals_top;
        try vm.runAsWorker(vm.lookup("T").?, &token);
        try support.expectStack(vm, case.result);
        try std.testing.expectEqual(base, vm.locals_top);
        try std.testing.expectEqual(@as(usize, 0), vm.loop_depth);
        try std.testing.expectEqual(@as(usize, 0), vm.frame_depth);
    }
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    if (comptime defs.float_enabled) {
        try vm.interpretLine(": T 1e { F: x } x x F+ ;");
        try inspect(vm, "T");
        try vm.runAsWorker(vm.lookup("T").?, &token);
        try std.testing.expectEqual(@as(forth.Float, 2), try vm.fpop());
    } else {
        try vm.interpretLine(": T { x } x ;");
        const pc = vm.words[vm.lookup("T").?].code_start;
        vm.code[pc] = .{ .kind = .local_fetch, .value = @as(forth.Cell, @backingInt(defs.LocalKind.float)) << 32 };
        try std.testing.expectError(error.Denied, inspect(vm, "T"));
        try std.testing.expectError(error.InvalidExecutionToken, vm.runAsWorker(vm.lookup("T").?, &token));
    }
}

test "worker LEAVE cannot jump to caller after UNLOOP and errors reclaim local and loop state" {
    var output = support.Output{};
    const vm = try support.createMachine(&output);
    defer support.destroyMachine(vm);
    const token: @import("../core/runtime_base.zig").Cancellation = .{};
    try vm.interpretLine(": INNER 7 { x } 2 0 DO UNLOOP LEAVE LOOP ; : T 2 0 DO INNER LOOP ;");
    try inspect(vm, "T");
    const base = vm.locals_top;
    try std.testing.expectError(error.LoopMismatch, vm.runAsWorker(vm.lookup("T").?, &token));
    try std.testing.expectEqual(base, vm.locals_top);
    try std.testing.expectEqual(@as(usize, 0), vm.loop_depth);
    try std.testing.expectEqual(@as(usize, 0), vm.frame_depth);
    try vm.interpretLine(": FAIL { x } 2 0 DO 0 0 / LOOP ; : T 7 { x } x FAIL ;");
    try inspect(vm, "T");
    try std.testing.expectError(error.DivisionByZero, vm.runAsWorker(vm.lookup("T").?, &token));
    try std.testing.expectEqual(base, vm.locals_top);
    try std.testing.expectEqual(@as(usize, 0), vm.loop_depth);
    try std.testing.expectEqual(@as(usize, 0), vm.frame_depth);
}
