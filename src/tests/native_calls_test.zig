const std = @import("std");
const t = std.testing;
const forth = @import("../forth.zig");
const native = @import("../core/native_code.zig");
const defs = @import("../core/defs.zig");
const abi = @import("../core/native_abi.zig");
const support = @import("support.zig");
const Pair = @import("native_code_support.zig").Pair;

fn define(p: Pair, source: []const u8) !void {
    for ([_]*forth.State{ p.a, p.b }) |m| {
        m.calls.plain = true;
        try m.interpretLine(source);
    }
}
fn smallPair(oa: *support.Output, ob: *support.Output) !Pair {
    if (comptime !native.available) return error.SkipZigTest;
    var sizes = forth.Sizes.small;
    sizes.return_stack = 16;
    const a = try support.createMachineWith(oa, sizes);
    errdefer support.destroyMachine(a);
    const b = try support.createMachineWith(ob, sizes);
    errdefer support.destroyMachine(b);
    @memset(a.data_stack, 0);
    @memset(b.data_stack, 0);
    a.native_limit = 8 * 1024 * 1024;
    b.no_native_code = true;
    a.fast_loop_test_mode = false;
    b.fast_loop_test_mode = true;
    return .{ .a = a, .b = b, .a_storage = a.storage(), .b_storage = b.storage(), .report_errors = false };
}
fn calls(m: *forth.State, name: []const u8) !usize {
    const w = m.words[m.lookup(name).?];
    var count: usize = 0;
    for (m.code[w.code_start..w.code_end]) |op| {
        if (op.kind == .call or op.kind == .call_colon) {
            try t.expect(!@import("../core/inline_calls.zig").isInline(op));
            count += 1;
        }
    }
    return count;
}

test "native D22 multiple calls early EXIT and natural termination" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try Pair.init(&oa, &ob, "");
    defer p.deinit();
    try define(p, ": A 2 0 + 0 + ; : B A 3 + EXIT 99 ; : RUN B A + ;");
    try t.expectEqual(@as(usize, 2), try calls(p.a, "RUN"));
    try t.expectEqual(@as(usize, 1), try calls(p.a, "B"));
    // Replace only the leaf's EXIT before publishing a fresh immutable unit.
    const id = p.a.lookup("A").?;
    for ([_]*forth.State{ p.a, p.b }) |m| m.code[m.words[id].code_end - 1] = .{ .kind = .literal, .value = 4 };
    native.onDefinition(p.a, id, true);
    native.onDefinition(p.a, p.a.lookup("B").?, true);
    native.onDefinition(p.a, p.a.lookup("RUN").?, true);
    try p.run(&oa, &ob, "RUN");
    try support.expectStack(p.a, &.{ 2, 7, 6 });
    for (p.a.native_cache.?.continuations) |slot| try t.expect(slot.unit == null);
}

test "native D22 self recursion small return capacity and failing callee backtrace" {
    if (comptime !native.available) return error.SkipZigTest;
    for (0..4) |variant| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try smallPair(&oa, &ob);
        defer p.deinit();
        var probe: Probe = .{};
        p.a.native_test_observer = &Probe.observe;
        p.a.native_test_context = &probe;
        try define(p, ": R DUP IF 1- RECURSE ELSE DROP THEN ; : BAD 0 DROP 0 DROP 9 NIP ; : RUN BAD ;");
        try t.expectEqual(@as(usize, 1), try calls(p.a, "R"));
        try t.expectEqual(@as(usize, 1), try calls(p.a, "RUN"));
        if (variant < 3) {
            for ([_]*forth.State{ p.a, p.b }) |m| {
                try m.push(@intCast(14 + variant));
            }
            try p.run(&oa, &ob, "R");
            try t.expect(!probe.invalid_frame);
            if (variant == 2) {
                try t.expectEqual(@as(usize, 16), probe.failure_calls);
                try t.expectEqual(@as(usize, if (defs.debug_enabled) 16 else 15), probe.failure_frames);
                try t.expectEqual(error.ReturnStackOverflow, p.a.native_cache.?.session.pending_error.?);
            } else try t.expectEqual(@as(usize, 0), probe.failure_calls);
        } else {
            try p.run(&oa, &ob, "RUN");
            try t.expectEqual(error.StackUnderflow, p.a.native_cache.?.session.pending_error.?);
            if (defs.debug_enabled) {
                try t.expect(p.a.backtrace_total >= 2);
                try t.expectEqual(p.a.words[p.a.lookup("BAD").?].code_start + 5, p.a.backtrace[0]);
            }
            p.a.report(error.StackUnderflow);
            p.b.report(error.StackUnderflow);
            try t.expectEqualSlices(u8, ob.stderr_bytes[0..ob.stderr_len], oa.stderr_bytes[0..oa.stderr_len]);
        }
        for (p.a.native_cache.?.continuations) |slot| try t.expect(slot.unit == null);
    }
}

test "native D22 rejects a caller whose callee was not published" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    var p = try Pair.init(&oa, &ob, "");
    defer p.deinit();
    p.a.native_fail_before_publish = true;
    try define(p, ": A 3 0 + 0 + ;");
    p.a.native_fail_before_publish = false;
    try define(p, ": RUN A ;");
    try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) == null);
    p.require_native = false;
    try p.run(&oa, &ob, "RUN");
}

const Probe = struct {
    min: usize = std.math.maxInt(usize),
    max: usize = 0,
    max_depth: usize = 0,
    samples: usize = 0,
    observer_site: usize = 0,
    invalid_frame: bool = false,
    failure_calls: usize = 0,
    failure_frames: usize = 0,
    fn observe(m: *forth.State, raw: *anyopaque, after: bool) void {
        if (!after) return;
        const p: *Probe = @ptrCast(@alignCast(raw));
        // This observer has one fixed call path from checked at every depth.
        const sp = asm volatile ("movq %%rsp, %[out]"
            : [out] "=r" (-> usize),
        );
        // L1 finished() and L0 checked() have different fixed helper frames.
        // Compare the same observer call site across Forth recursion depths.
        const site = @returnAddress();
        if (p.observer_site == 0) p.observer_site = site;
        if (p.observer_site == site) {
            p.min = @min(p.min, sp);
            p.max = @max(p.max, sp);
        }
        p.max_depth = @max(p.max_depth, m.frame_depth);
        p.samples += 1;
        const cache = m.native_cache.?;
        if (cache.session.pending_error != null) {
            p.failure_calls = m.call_depth;
            p.failure_frames = m.frame_depth;
        }
        for (cache.continuations[cache.session.entry_frames..m.frame_depth], m.frames[cache.session.entry_frames..m.frame_depth]) |slot, frame| {
            const unit = slot.unit orelse {
                p.invalid_frame = true;
                continue;
            };
            if (slot.serial != unit.code.serial or slot.offset != unit.map.entry(frame.pc).? or frame.end_pc != unit.code.op_end or frame.defining_word == null or frame.defining_word.? != unit.code.word_id or frame.locals_frame != 0) p.invalid_frame = true;
        }
    }
};

test "native D22 constant RSP across actual recursion and static jump bytes" {
    if (comptime !native.available) return error.SkipZigTest;
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try Pair.init(&oa, &ob, "");
    defer p.deinit();
    try define(p, ": R DUP IF 1- RECURSE ELSE DROP THEN ; : RUN 12 R ;");
    var probe: Probe = .{};
    p.a.native_test_observer = &Probe.observe;
    p.a.native_test_context = &probe;
    try p.run(&oa, &ob, "RUN");
    try t.expect(probe.max_depth >= 12);
    try t.expectEqual(probe.min, probe.max);
    try t.expect(probe.samples > 12);
    try t.expect(!probe.invalid_frame);
    if (comptime @import("build_options").native_code_proof) std.debug.print("D22 RSP min=0x{x} max=0x{x} max_frame_depth={d} samples={d}\n", .{ probe.min, probe.max, probe.max_depth, probe.samples });
    var unit_index: usize = 0;
    for (p.a.native_cache.?.units.items) |unit| {
        if (unit.code.phase != .published) continue;
        if (comptime @import("../core/native_windows.zig").supported) {
            const w = std.os.windows;
            var stack: [16]usize align(16) = @splat(0);
            const sp = @intFromPtr(&stack);
            stack[abi.frame_size / 8] = 0x12345678;
            for (unit.map.ranges) |r| {
                if (r.role == .host_entry) continue;
                var base: usize = 0;
                var history = std.mem.zeroes(w.UNWIND_HISTORY_TABLE);
                const pc = @intFromPtr(unit.code.memory.?.ptr) + r.start;
                const entry = w.ntdll.RtlLookupFunctionEntry(pc, &base, &history) orelse return error.TestUnexpectedResult;
                var context = std.mem.zeroes(w.CONTEXT);
                context.setIp(pc);
                context.setSp(sp);
                var handler: ?w.PVOID = null;
                var frame: usize = 0;
                _ = w.ntdll.RtlVirtualUnwind(0, base, pc, entry, &context, &handler, &frame, null);
                try t.expectEqual(@as(usize, 0x12345678), context.getRegs().ip);
                try t.expectEqual(sp + 64, context.getRegs().sp);
            }
        }
        if (comptime @import("build_options").native_code_proof) {
            var path_buf: [128]u8 = undefined;
            const path = try std.fmt.bufPrint(&path_buf, ".work/1563/stage5-unit-{d}.bin", .{unit_index});
            try std.Io.Dir.cwd().writeFile(std.Io.Threaded.global_single_threaded.io(), .{ .sub_path = path, .data = unit.code.memory.?[0..unit.code.code_len] });
            std.debug.print("D22 unit {d} base=0x{x} serial={d} ranges={d}\n", .{ unit_index, @intFromPtr(unit.code.memory.?.ptr), unit.code.serial, unit.map.ranges.len });
        }
        unit_index += 1;
        for (unit.map.ranges) |r| {
            if (r.role != .dispatch) continue;
            const op = p.a.code[r.op_pc];
            if (op.kind != .call and op.kind != .call_colon) continue;
            const bytes = unit.code.memory.?[r.start..r.end];
            try t.expectEqualSlices(u8, &.{ 0x85, 0xc0, 0x75, 13, 0x49, 0xbb }, bytes[0..6]);
            try t.expectEqualSlices(u8, &.{ 0x41, 0xff, 0xe3 }, bytes[14..17]);
            const target = unit.targets[r.op_pc - unit.map.start_pc] orelse unit;
            try t.expectEqual(@intFromPtr(target.code.memory.?.ptr) + target.map.entries[0], std.mem.readInt(u64, bytes[6..14], .little));
        }
    }
}

test "native sidecar is invalidated by VM returnToCaller" {
    var oa: support.Output = .{};
    var ob: support.Output = .{};
    const p = try Pair.init(&oa, &ob, ": A 1 ;");
    defer p.deinit();
    const m = p.a;
    m.native_cache.?.continuations[0] = .{ .serial = 123, .offset = 456 };
    m.frames[0] = .{ .pc = 7, .end_pc = 9, .defining_word = null, .locals_frame = 42 };
    m.frame_depth = 1;
    m.call_depth = 1;
    var running: forth.State.Running = .{ .pc = 3, .end_pc = 4, .defining_word = null };
    try t.expect(try m.returnToCaller(&running, 0));
    try t.expectEqualDeep(m.frames[0], running);
    try t.expectEqual(@as(u64, 0), m.native_cache.?.continuations[0].serial);
    try t.expectEqual(@as(usize, 0), m.frame_depth);
    try t.expectEqual(@as(usize, 0), m.call_depth);
}

fn forwardRun(p: Pair, oa: *support.Output, ob: *support.Output, name: []const u8) !void {
    const generated = native.lookup(p.a, try p.a.lookupOrFail(name)) != null;
    const before = if (comptime @import("build_options").native_code_proof) p.a.native_proof.entries else 0;
    const a = p.a.executeWord(try p.a.lookupOrFail(name));
    const b = p.b.executeWord(try p.b.lookupOrFail(name));
    if (b) |_| try a else |err| try t.expectError(err, a);
    try p.compare(oa, ob);
    if (comptime @import("build_options").native_code_proof) {
        if (generated) try t.expect(p.a.native_proof.entries > before);
        try t.expectEqual(@as(u64, 0), p.a.native_proof.invalid_executions);
    }
}

test "native D12 unresolved resolve forget redefine and static target sites" {
    for (0..3) |mode| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.native_force_l0 = mode == 0;
        p.a.native_product_bodies = mode == 2;
        try define(p, "FORWARD F : RUN 0 DROP F ;");
        try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) == null);
        try forwardRun(p, &oa, &ob, "RUN");
        // Exceed the packed-inline body limit so STATIC retains a captured call
        // even with debug=false, where `calls.plain` does not prevent packing.
        try define(p, ": F 7 0 + 0 + ; : STATIC 0 DROP F ;");
        try t.expect(native.lookup(p.a, p.a.lookup("F").?) != null);
        try t.expect(native.lookup(p.a, p.a.lookup("STATIC").?) != null);
        try forwardRun(p, &oa, &ob, "RUN");
        try forwardRun(p, &oa, &ob, "STATIC");
        try support.expectStack(p.a, &.{ 7, 7 });
        try define(p, ": REPEAT-RUN 20 0 DO RUN DROP LOOP ;");
        const handoffs = if (comptime @import("build_options").native_code_proof) p.a.native_proof.native_to_vm else 0;
        p.a.fast_loop_test_mode = true;
        const entries = if (comptime @import("build_options").native_code_proof) p.a.native_proof.entries else 0;
        try forwardRun(p, &oa, &ob, "REPEAT-RUN");
        if (comptime @import("build_options").native_code_proof) try t.expectEqual(entries, p.a.native_proof.entries);
        p.a.fast_loop_test_mode = false;
        try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) == null);
        if (comptime @import("build_options").native_code_proof) try t.expectEqual(handoffs, p.a.native_proof.native_to_vm);
        try define(p, "FORGET F");
        try forwardRun(p, &oa, &ob, "RUN");
        try define(p, ": F 8 ;");
        try forwardRun(p, &oa, &ob, "RUN");
        try support.expectStack(p.a, &.{ 7, 7, 8 });
    }
}

test "native D12 mid-run resolution compile semantics and recursion" {
    for (0..3) |mode| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.native_force_l0 = mode == 0;
        p.a.native_product_bodies = mode == 2;
        try define(p, "FORWARD F : RUN S\" : F 9 ;\" EVALUATE F ;");
        try forwardRun(p, &oa, &ob, "RUN");
        try t.expect(native.lookup(p.a, p.a.lookup("RUN").?) == null);
        try support.expectStack(p.a, &.{9});
        try define(p, "FORWARD R : WALK DUP IF 1- R ELSE DROP THEN ; : R WALK ;");
        try p.a.push(5);
        try p.b.push(5);
        try forwardRun(p, &oa, &ob, "WALK");
        try define(p, "FORWARD SELF : SELF DUP IF 1- SELF ELSE DROP THEN ;");
        try t.expect(native.lookup(p.a, p.a.lookup("SELF").?) != null);
        try p.a.push(5);
        try p.b.push(5);
        const handoffs = if (comptime @import("build_options").native_code_proof) p.a.native_proof.native_to_vm else 0;
        try forwardRun(p, &oa, &ob, "SELF");
        if (comptime @import("build_options").native_code_proof) try t.expectEqual(handoffs, p.a.native_proof.native_to_vm);
        try define(p, "FORWARD C : POST 0 DROP POSTPONE C ; IMMEDIATE");
        try forwardRun(p, &oa, &ob, "POST");
        try define(p, ": EARLY POST ;");
        try forwardRun(p, &oa, &ob, "EARLY");
        try define(p, ": C 17 ; : USE POST ;");
        // POST compiled C rather than executing it during compilation.
        try support.expectStack(p.a, &.{9});
        try forwardRun(p, &oa, &ob, "USE");
        try support.expectStack(p.a, &.{ 9, 17 });
    }
}

test "native D12 current kind and operand mismatch use VM semantics" {
    const gen = @import("../core/native_codegen.zig");
    for (0..3) |mode| {
        var oa: support.Output = .{};
        var ob: support.Output = .{};
        const p = try Pair.init(&oa, &ob, "");
        defer p.deinit();
        p.a.native_force_l0 = mode == 0;
        p.a.native_product_bodies = mode == 2;
        // Keep F above the packed-inline body limit in debug=false builds;
        // RUN needs a captured call site for the kind/operand mutations below.
        try define(p, "FORWARD F : F 7 0 + 0 + ; : OTHER 23 ; 31 CONSTANT DATA : RUN 0 DROP F ;");
        const id = p.a.lookup("RUN").?;
        try t.expect(native.lookup(p.a, id) != null);
        var site: ?u16 = null;
        for (p.a.code[p.a.words[id].code_start..p.a.words[id].code_end], p.a.words[id].code_start..) |op, pc| {
            if (gen.rewriteable(p.a, op)) site = @intCast(pc);
        }
        const pc = site.?;
        const captured = p.a.code[pc];
        // Isolate the two mismatch branches without dictionary rollback, which
        // would retire RUN too. Source FORWARD rejects non-colon definitions;
        // a synthetic operand tests the required defensive VM dispatch.
        for ([_]*forth.State{ p.a, p.b }) |m| m.code[pc].kind = .compile_call;
        try forwardRun(p, &oa, &ob, "RUN");
        for ([_]*forth.State{ p.a, p.b }) |m| m.code[pc] = .{ .kind = captured.kind, .value = m.lookup("OTHER").? };
        try forwardRun(p, &oa, &ob, "RUN");
        for ([_]*forth.State{ p.a, p.b }) |m| m.code[pc] = .{ .kind = .call, .value = m.lookup("DATA").? };
        try forwardRun(p, &oa, &ob, "RUN");
        try support.expectStack(p.a, &.{ 23, 31 });
    }
}
