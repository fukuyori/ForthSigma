const std = @import("std");
const t = std.testing;
const forth = @import("../forth.zig");
const defs = @import("../core/defs.zig");
const gen = @import("../core/native_codegen.zig");
const native = @import("../core/native_code.zig");
const support = @import("support.zig");

fn certify(cache: *native.Cache, m: *forth.State, id: u16) !void {
    const w = m.words[id];
    try cache.records.append(t.allocator, .{ .id = id, .start = w.code_start, .end = w.code_end, .origin = true });
}

test "native L0 exact primitive allowlist and malformed operands" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    inline for (@typeInfo(defs.OpKind).@"enum".field_names) |name| {
        const kind: defs.OpKind = @field(defs.OpKind, name);
        if (comptime defs.isPrimitiveOp(kind)) {
            const b = (comptime defs.primitiveBuiltin(kind));
            try t.expectEqual(b, gen.builtinFor(m, .{ .kind = kind }).?);
        }
    }
    try t.expect(!gen.allowedBuiltin(.div));
    try t.expect(!gen.allowedBuiltin(.execute));
    try t.expect(!gen.allowedBuiltin(.f_add));
    try t.expect(!gen.allowedBuiltin(.fetch));
    try t.expect(gen.builtinFor(m, .{ .kind = .builtin, .value = -1 }) == null);
    try t.expect(gen.builtinFor(m, .{ .kind = .builtin, .value = std.math.maxInt(forth.Cell) }) == null);
    try t.expect(gen.builtinFor(m, .{ .kind = .call_builtin, .value = m.word_count }) == null);
}

test "native whole word rejects every unsupported operation and unknown origin" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    try m.interpretLine(": NC 1 ;");
    const id = m.lookup("NC").?;
    var cache: native.Cache = .{ .manager = .{ .api = .{}, .limit = 0 } };
    defer cache.records.deinit(t.allocator);
    m.native_cache = &cache;
    defer m.native_cache = null;
    try t.expectError(error.UnknownOrigin, gen.analyzeWord(m, id));
    try certify(&cache, m, id);
    const pc = m.words[id].code_start;
    const original = m.code[pc];
    inline for (@typeInfo(defs.OpKind).@"enum".field_names) |name| {
        const kind: defs.OpKind = @field(defs.OpKind, name);
        if (comptime defs.isPrimitiveOp(kind)) {
            m.code[pc] = .{ .kind = kind };
            if (gen.allowedBuiltin((comptime defs.primitiveBuiltin(kind))) or gen.mutationBuiltin((comptime defs.primitiveBuiltin(kind)))) try gen.analyzeWord(m, id) else try t.expectError(error.Ineligible, gen.analyzeWord(m, id));
        } else switch (kind) {
            .literal, .execution_token, .string_literal, .exit, .call, .call_colon, .branch, .branch_zero, .do_loop, .loop, .builtin, .call_builtin => {},
            else => {
                m.code[pc] = .{ .kind = kind };
                try t.expectError(error.Ineligible, gen.analyzeWord(m, id));
            },
        }
    }
    m.code[pc] = original;
    m.words[id].quotation = true;
    try t.expectError(error.Ineligible, gen.analyzeWord(m, id));
    m.words[id].quotation = false;
    m.words[id].has_does = true;
    try t.expectError(error.Ineligible, gen.analyzeWord(m, id));
}

test "native dynamic operations reject all encodings at origin word and closure" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    try m.interpretLine("DEFER ND : NC 1 ; : CALLER NC ;");
    const id = m.lookup("NC").?;
    const caller = m.lookup("CALLER").?;
    const deferred = m.lookup("ND").?;
    const execute = m.lookup("EXECUTE").?;
    var cache: native.Cache = .{ .manager = .{ .api = .{}, .limit = 0 } };
    defer cache.records.deinit(t.allocator);
    m.native_cache = &cache;
    defer m.native_cache = null;
    try certify(&cache, m, id);
    try certify(&cache, m, caller);
    m.native_limit = 1;
    if (native.available) try t.expect(native.definitionOrigin(m, id));
    const ops = [_]defs.Op{
        .{ .kind = .execute },
        .{ .kind = .builtin, .value = @backingInt(defs.Builtin.execute) },
        .{ .kind = .call_builtin, .value = execute },
        .{ .kind = .call, .value = deferred },
        .{ .kind = .call_colon, .value = deferred },
    };
    for (ops) |op| {
        m.code[m.words[id].code_start] = op;
        try t.expect(gen.vmOnlyOp(m, op));
        try t.expect(!gen.mutationOp(m, op));
        try t.expect(!native.definitionOrigin(m, id));
        try t.expectError(error.Ineligible, gen.analyzeWord(m, id));
        try t.expectError(error.Ineligible, gen.analyzeClosure(m, id, t.allocator));
        try t.expectError(error.Ineligible, gen.analyzeClosure(m, caller, t.allocator));
    }
    try t.expect(gen.mutationBuiltin(.defer_store));
    try t.expect(gen.mutationBuiltin(.evaluate));
}

test "native closure self recursion terminates mutual recursion and unsafe callee reject" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    try m.interpretLine(": NA RECURSE ; : NB 1 ;");
    const a = m.lookup("NA").?;
    const b = m.lookup("NB").?;
    var cache: native.Cache = .{ .manager = .{ .api = .{}, .limit = 0 } };
    defer cache.records.deinit(t.allocator);
    m.native_cache = &cache;
    defer m.native_cache = null;
    try certify(&cache, m, a);
    try gen.analyzeClosure(m, a, t.allocator);
    m.code[m.words[a].code_start] = .{ .kind = .call, .value = b };
    try t.expectError(error.UnknownOrigin, gen.analyzeClosure(m, a, t.allocator));
    try certify(&cache, m, b);
    try gen.analyzeClosure(m, a, t.allocator);
    m.code[m.words[a].code_start] = .{ .kind = .call_colon, .value = b };
    try gen.analyzeClosure(m, a, t.allocator);
    m.code[m.words[b].code_start] = .{ .kind = .call_colon, .value = a };
    try t.expectError(error.MutualRecursion, gen.analyzeClosure(m, a, t.allocator));
    m.code[m.words[b].code_start] = .{ .kind = .fetch };
    try t.expectError(error.Ineligible, gen.analyzeClosure(m, a, t.allocator));
    m.code[m.words[a].code_start] = .{ .kind = .call_colon, .value = @import("../core/inline_calls.zig").operand(b, 2, 1) };
    try t.expectError(error.Ineligible, gen.analyzeWord(m, a));
}

test "native branch boundaries distinguish terminal from external target" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    try m.interpretLine(": NC 1 ;");
    const id = m.lookup("NC").?;
    var cache: native.Cache = .{ .manager = .{ .api = .{}, .limit = 0 } };
    defer cache.records.deinit(t.allocator);
    m.native_cache = &cache;
    defer m.native_cache = null;
    try certify(&cache, m, id);
    const w = m.words[id];
    for ([_]defs.OpKind{ .branch, .branch_zero, .loop, .do_loop }) |kind| {
        for ([_]forth.Cell{ w.code_start, w.code_end }) |target| {
            m.code[w.code_start] = .{ .kind = kind, .value = target };
            try gen.analyzeWord(m, id);
        }
        for ([_]forth.Cell{ -1, w.code_end + 1, @as(forth.Cell, w.code_end) | @import("../core/words_loops.zig").done_flag }) |target| {
            m.code[w.code_start].value = target;
            try t.expectError(error.InvalidBranch, gen.analyzeWord(m, id));
        }
    }
}

test "native helper preserves partial pops shift bounds and loop errors" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    var r: forth.State.Running = .{ .pc = 1, .end_pc = 2, .defining_word = null };
    try m.push(9);
    try t.expectError(error.StackUnderflow, gen.perform(m, &r, .{ .kind = .add }));
    try t.expectEqual(@as(usize, 0), m.data_depth);
    try m.push(9);
    try t.expectError(error.StackUnderflow, gen.perform(m, &r, .{ .kind = .nip }));
    try t.expectEqual(@as(usize, 0), m.data_depth);
    for ([_]forth.Cell{ -1, 64, 65 }) |shift| {
        try m.push(-1);
        try m.push(shift);
        _ = try gen.perform(m, &r, .{ .kind = .lshift });
        try t.expectEqual(@as(forth.Cell, 0), try m.pop());
    }
    try m.push(1);
    try t.expectError(error.StackUnderflow, gen.perform(m, &r, .{ .kind = .do_loop }));
    try t.expectEqual(@as(usize, 0), m.data_depth);
    try t.expectError(error.LoopMismatch, gen.perform(m, &r, .{ .kind = .loop }));
    try m.push(3);
    try m.push(2);
    _ = try gen.perform(m, &r, .{ .kind = .do_loop, .value = 9 });
    _ = try gen.perform(m, &r, .{ .kind = .index });
    try t.expectEqual(@as(forth.Cell, 2), try m.pop());
    _ = try gen.perform(m, &r, .{ .kind = .loop, .value = 0 });
    try t.expectEqual(@as(usize, 0), m.loop_depth);
}

test "native zero limit no-native and off never generate" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    m.native_limit = 0;
    try m.interpretLine(": ZERO-LIMIT 1 ;");
    try t.expect(m.native_cache == null);
    m.native_limit = 1024 * 1024;
    m.no_native_code = true;
    try m.interpretLine(": DISABLED 1 ;");
    try t.expect(m.native_cache == null);
    m.no_native_code = false;
    if (comptime !native.available) {
        try m.interpretLine(": OFF 1 ;");
        try t.expect(m.native_cache == null);
    }
}

test "native publication map partition and static colon publication" {
    if (comptime !native.available) return error.SkipZigTest;
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    m.native_limit = 1024 * 1024;
    m.plain_calls = true;
    try m.interpretLine(": NA 1 0 + 0 + ; : NB NA IF 2 ELSE 3 THEN ; : NR RECURSE ; : NL 0 3 0 DO I + LOOP ; : NJ 2 0 DO 3 0 DO I J + DROP LOOP LOOP ;");
    const a = m.lookup("NA").?;
    const b = m.lookup("NB").?;
    const unit = native.lookup(m, a) orelse return error.TestUnexpectedResult;
    try t.expectEqual(defs.OpKind.call_colon, m.code[m.words[b].code_start].kind);
    try t.expectEqual(@as(usize, 0), unit.dependencies.items.len);
    try t.expect(native.lookup(m, b) != null);
    try t.expect(native.lookup(m, m.lookup("NR").?) != null);
    try t.expect(native.lookup(m, m.lookup("NL").?) != null);
    try t.expect(native.lookup(m, m.lookup("NJ").?) != null);
    try gen.buildPositionMap(&unit.map, unit.code.code_len);
    try dump(unit.code.memory.?[0..unit.code.code_len]);
    for (0..unit.code.code_len) |offset| try t.expect(unit.map.reverse(offset, false) != null);
    for (unit.map.ranges) |range| {
        try t.expectEqual(range.op_pc, unit.map.reverse(range.end, true).?.op_pc);
    }
    try t.expect(unit.map.reverse(unit.code.code_len, false) == null);
    try t.expectEqual(unit.map.terminal, unit.map.entry(m.words[a].code_end).?);
    try m.interpretLine("NB");
    try support.expectStack(m, &.{2});
    try t.expectEqual(m.words[b].code_end, m.native_cache.?.session.running.pc);
    native.invalidateAll(m);
    try t.expect(native.lookup(m, a) == null);
    try m.interpretLine(": AFTER 5 ;");
    try t.expect(native.lookup(m, m.lookup("AFTER").?) == null);
}

test "native accepts captured FORWARD targets and rejects unresolved sites quotations and inline calls" {
    if (comptime !native.available) return error.SkipZigTest;
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    m.native_limit = 1024 * 1024;
    try m.interpretLine(": SMALL 1 ; : INLINED SMALL ; : QUOTED [: 1 ;] DROP ;");
    try t.expect(native.lookup(m, m.lookup("INLINED").?) == null);
    try t.expect(native.lookup(m, m.lookup("QUOTED").?) == null);
    // Keep LATER above the packed-inline body limit so CAPTURED retains its
    // static target call with debug=false as well as with debug=true.
    try m.interpretLine("FORWARD LATER : CALLER LATER ; : LATER 3 0 + 0 + ;");
    try t.expect(native.lookup(m, m.lookup("CALLER").?) == null);
    try t.expect(native.lookup(m, m.lookup("LATER").?) != null);
    m.plain_calls = true;
    try m.interpretLine(": CAPTURED 0 DROP LATER ;");
    try t.expect(native.lookup(m, m.lookup("CAPTURED").?) != null);
    try t.expect(!m.native_cache.?.stopped);
}

test "native page limit leaves valid VM definition without publication" {
    if (comptime !native.available) return error.SkipZigTest;
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    m.native_limit = 1;
    try m.interpretLine(": LIMITED 17 ; LIMITED");
    try support.expectStack(m, &.{17});
    try t.expect(native.lookup(m, m.lookup("LIMITED").?) == null);
    try t.expectEqual(@as(usize, 0), m.native_cache.?.manager.used);
}

extern "kernel32" fn GetEnvironmentVariableA([*:0]const u8, [*]u8, u32) callconv(.winapi) u32;
fn dump(bytes: []const u8) !void {
    if (comptime !@import("../core/native_windows.zig").supported) return;
    var enabled: [2]u8 = undefined;
    if (GetEnvironmentVariableA("SIGMA_NATIVE_CODEGEN_DUMP", &enabled, enabled.len) != 1 or enabled[0] != '1') return;
    try std.Io.Dir.cwd().writeFile(std.Io.Threaded.global_single_threaded.io(), .{ .sub_path = ".work/1563/stage3-code.bin", .data = bytes });
}

test "native injected pre-publication failure never exposes a unit" {
    if (comptime !native.available) return error.SkipZigTest;
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    m.native_limit = 1024 * 1024;
    m.native_fail_before_publish = true;
    try m.interpretLine(": FAILED 19 ; FAILED");
    try support.expectStack(m, &.{19});
    try t.expect(native.lookup(m, m.lookup("FAILED").?) == null);
    try t.expectEqual(@as(usize, 0), m.native_cache.?.manager.used);
    m.native_fail_before_publish = false;
    try m.interpretLine(": GOOD 23 ;");
    try t.expect(native.lookup(m, m.lookup("GOOD").?) == null);
}

test "native revocation before cache allocation is permanent" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    native.invalidateAll(m);
    m.native_limit = 1024 * 1024;
    try m.interpretLine(": AFTER-CHANGE 11 ;");
    try t.expect(m.native_cache == null);
}

test "native helpers preserve primitive versus builtin output error precedence" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    var r: forth.State.Running = .{ .pc = 7, .end_pc = 8, .defining_word = null };
    m.output_error = -1;
    try t.expectError(error.StackUnderflow, gen.perform(m, &r, .{ .kind = .drop }));
    try t.expectEqual(@as(?forth.Cell, -1), m.output_error);
    try m.push(5);
    _ = try gen.perform(m, &r, .{ .kind = .drop });
    try t.expectEqual(@as(?forth.Cell, -1), m.output_error);
    try m.push(5);
    try t.expectError(error.Thrown, gen.perform(m, &r, .{ .kind = .builtin, .value = @backingInt(defs.Builtin.drop) }));
    try t.expect(m.output_error == null);
    try t.expectEqual(@as(forth.Cell, -1), m.throw_code);
    try t.expectEqual(@as(usize, 0), m.data_depth);
    if (@import("build_options").debug) try t.expectEqual(@as(?u16, r.pc), m.outer_pc);
}

test "L1 data references retain the canonical CALL VM fallback" {
    var out: support.Output = .{};
    const m = try support.createMachine(&out);
    defer support.destroyMachine(m);
    m.native_limit = 0;
    try m.interpretLine("VARIABLE V 7 VALUE N : ADDR V ; : READ V @ ; : WRITE 12 V ! ; : ADD 3 V +! ; : VAL N ;");
    var cache: native.Cache = .{ .manager = .{ .api = .{}, .limit = 0 } };
    defer cache.records.deinit(t.allocator);
    m.native_cache = &cache;
    defer m.native_cache = null;
    for ([_][]const u8{ "ADDR", "READ", "WRITE", "ADD", "VAL" }) |name| {
        const id = try m.lookupOrFail(name);
        try certify(&cache, m, id);
        try t.expectError(error.Ineligible, gen.analyzeWord(m, id));
        var unit: native.Unit = .{};
        try t.expectError(error.Ineligible, gen.compileL1(m, id, &unit, t.allocator));
        try t.expect(unit.code.memory == null);
        const w = m.words[id];
        for (m.code[w.code_start..w.code_end]) |*op| {
            if (defs.isDirectVariableOp(op.kind)) op.kind = .call;
        }
        // Exactly the pre-specialization representation: data word CALL followed
        // by the retained primitive, which L1 did not support either.
        try t.expectError(error.Ineligible, gen.analyzeWord(m, id));
        try t.expectError(error.Ineligible, gen.compileL1(m, id, &unit, t.allocator));
        try t.expect(unit.code.memory == null);
    }
}
