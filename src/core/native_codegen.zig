//! Whole-word L0 eligibility, checked semantics and code generation.
const std = @import("std");
const defs = @import("defs.zig");
const forth = @import("../forth.zig");
const native = @import("native_code.zig");
const x64 = @import("native_x64.zig");
const abi = @import("native_abi.zig");
pub const Error = error{ Ineligible, UnknownOrigin, MutualRecursion, InvalidBranch, MissingDependency };
pub const Role = enum { host_entry, helper, dispatch, error_exit, terminal, host_exit };
pub const Position = struct { start: usize, end: usize, op_pc: u16, next_pc: u16, role: Role };
pub const PositionMap = struct {
    start_pc: u16 = 0,
    entries: []usize = &.{},
    ranges: []Position = &.{},
    errors: []usize = &.{},
    terminal: usize = 0,
    host_exit: usize = 0,
    pub fn deinit(self: *@This(), a: std.mem.Allocator) void {
        a.free(self.entries);
        a.free(self.errors);
        a.free(self.ranges);
        self.* = .{};
    }
    pub fn entry(self: *const @This(), pc: u16) ?usize {
        if (pc < self.start_pc) return null;
        const i = @as(usize, pc) - self.start_pc;
        if (i == self.entries.len) return self.terminal;
        if (i > self.entries.len) return null;
        return self.entries[i];
    }
    pub fn reverse(self: *const @This(), offset: usize, host_return: bool) ?Position {
        if (host_return and offset == 0) return null;
        const at = if (host_return) offset - 1 else offset;
        for (self.ranges) |r| if (r.start <= at and at < r.end) return r;
        return null;
    }
};
pub const NativeFrame = struct { serial: u64 = 0, offset: usize = 0, unit: ?*native.Unit = null };
pub const Continuation = NativeFrame;
pub const Session = struct {
    running: forth.State.Running = .{ .pc = 0, .end_pc = 0, .defining_word = null },
    entry_frames: usize = 0,
    continuation_end: usize = 0,
    pending_error: ?forth.RuntimeError = null,
    active: bool = false,
    serial: u64 = 0,
    unit: ?*native.Unit = null,
    exit_address: usize = 0,
    vm_callee: bool = false,
    resume_vm: bool = false,
    owned: bool = false,
    mutation_generation: u64 = 0,
    mutation_pending: bool = false,
};
pub fn allowedBuiltin(b: defs.Builtin) bool {
    return switch (b) {
        .throw, .dup, .drop, .swap, .over, .rot, .nip, .tuck, .two_dup, .two_drop, .add, .sub, .mul, .equal, .not_equal, .less, .greater, .zero_equal, .zero_less, .bit_and, .bit_or, .bit_xor, .bit_complement, .negate, .one_plus, .one_minus, .cells, .cell_plus, .two_star, .two_slash, .lshift, .rshift, .index, .index_2 => !defs.isExcludedBuiltin(b),
        else => false,
    };
}
pub fn builtinFor(self: *const forth.State, op: defs.Op) ?defs.Builtin {
    const primitive: ?defs.Builtin = switch (op.kind) {
        inline .dup, .drop, .swap, .over, .rot, .nip, .tuck, .two_dup, .two_drop, .add, .sub, .mul, .equal, .not_equal, .less, .greater, .zero_equal, .zero_less, .bit_and, .bit_or, .bit_xor, .bit_complement, .negate, .one_plus, .one_minus, .to_r, .from_r, .r_fetch, .fetch, .store, .cfetch, .cstore, .add_store, .index, .index_2, .cells, .cell_plus, .two_star, .two_slash, .lshift, .rshift, .f_add, .f_sub, .f_mul, .f_div, .f_dup, .f_drop, .f_swap, .f_over, .execute => |kind| (comptime defs.primitiveBuiltin(kind)),
        else => null,
    };
    if (primitive) |b| return b;
    if (op.kind == .builtin) {
        if (op.value < 0 or op.value >= @typeInfo(defs.Builtin).@"enum".field_names.len) return null;
        return @fromBackingInt(@intCast(op.value));
    }
    if (op.kind == .call_builtin) {
        if (op.value < 0 or op.value >= self.builtin_count) return null;
        const word = self.words[@intCast(op.value)];
        if (word.kind != .builtin) return null;
        return word.builtin;
    }
    return null;
}
/// A direct data-word call has no frame or dynamic target resolution.
pub fn constantCall(self: *const forth.State, op: defs.Op) bool {
    if (op.kind != .call or op.value < 0 or op.value >= self.word_count) return false;
    const w = self.words[@intCast(op.value)];
    return w.kind == .constant and !w.has_does and !w.quotation and !rewriteable(self, op);
}
/// Dynamic execution remains VM-only, including explicit builtin encodings.
pub fn vmOnlyOp(self: *const forth.State, op: defs.Op) bool {
    if (builtinFor(self, op)) |b| if (b == .execute) return true;
    return (op.kind == .call or op.kind == .call_colon) and
        op.value >= 0 and op.value < self.word_count and
        self.words[@intCast(op.value)].kind == .deferred;
}
/// These helpers can invoke interpreter/host code. The generation comparison
/// belongs to this boundary, never to ordinary immutable colon edges.
pub fn mutationBuiltin(b: defs.Builtin) bool {
    return switch (b) {
        .evaluate, .include, .included, .include_file, .key, .echo, .type, .traverse_wordlist, .defer_store => !defs.isExcludedBuiltin(b),
        else => false,
    };
}
pub fn mutationOp(self: *const forth.State, op: defs.Op) bool {
    if (builtinFor(self, op)) |b| return mutationBuiltin(b);
    if (op.kind == .call and op.value >= 0 and op.value < self.word_count) {
        const kind = self.words[@intCast(op.value)].kind;
        return kind == .marker;
    }
    return false;
}
/// Includes unresolved operands and every call to a bound target, regardless
/// of whether the site originally mentioned the FORWARD name. A target is
/// always newer than its FORWARD; later declarations cannot bind older words.
pub fn rewriteable(self: *const forth.State, op: defs.Op) bool {
    if (op.kind != .call and op.kind != .call_colon and op.kind != .compile_call) return false;
    if (op.value < 0 or op.value >= self.word_count) return false;
    if (self.words[@intCast(op.value)].kind == .forward) return true;
    for (self.words[0..self.word_count]) |w| {
        if (w.kind == .forward and w.value == op.value) return true;
    }
    return false;
}
pub fn staticColon(self: *const forth.State, op: defs.Op) bool {
    return !vmOnlyOp(self, op) and !constantCall(self, op) and !mutationOp(self, op) and (op.kind == .call or op.kind == .call_colon) and
        op.value >= 0 and op.value < self.word_count and self.words[@intCast(op.value)].kind == .colon;
}
pub fn analyzeWord(self: *const forth.State, id: u16) Error!void {
    if (id >= self.word_count) return error.Ineligible;
    const w = self.words[id];
    if (w.kind != .colon or w.name_len == 0 or w.quotation or w.has_does or w.locals_size != 0 or
        w.code_start >= w.code_end or w.code_end > self.code_count) return error.Ineligible;
    const cache = self.native_cache orelse return error.UnknownOrigin;
    if (cache.stopped or self.native_invalidated) return error.Ineligible;
    const record = cache.record(id) orelse return error.UnknownOrigin;
    if (!record.origin or record.start != w.code_start or record.end != w.code_end) return error.UnknownOrigin;
    // Overlapping quotation/DOES ranges cannot be certified by an Op allowlist.
    for (self.words[0..self.word_count], 0..) |other, other_id| {
        if (other_id == id) continue;
        if ((other.quotation and other.code_start < w.code_end and other.code_end > w.code_start) or
            (other.has_does and other.does_code_start < w.code_end and other.does_code_end > w.code_start)) return error.Ineligible;
    }
    for (self.code[w.code_start..w.code_end]) |op| {
        if (vmOnlyOp(self, op)) return error.Ineligible;
        if (rewriteable(self, op)) {
            // A site without a captured entry would hand off on every call,
            // even after resolution. Keep the whole word in the VM instead.
            if (!staticColon(self, op)) return error.Ineligible;
            if (op.value != id) {
                const target = cache.record(@intCast(op.value)) orelse return error.MissingDependency;
                const captured = target.unit orelse return error.MissingDependency;
                if (captured.code.phase != .published) return error.MissingDependency;
            }
            continue;
        }
        if (constantCall(self, op) or mutationOp(self, op)) continue;
        if (builtinFor(self, op)) |b| {
            if (!allowedBuiltin(b) and !mutationBuiltin(b)) return error.Ineligible;
            continue;
        }
        switch (op.kind) {
            .literal, .execution_token, .string_literal, .exit => {},
            .call, .call_colon => {
                if (@import("inline_calls.zig").isInline(op)) return error.Ineligible;
                if (op.value < 0 or op.value >= self.word_count or self.words[@intCast(op.value)].kind != .colon) return error.Ineligible;
            },
            .branch, .branch_zero, .loop, .do_loop => {
                // DONE and other extended DO encodings are deliberately excluded.
                if (op.value < w.code_start or op.value > w.code_end) return error.InvalidBranch;
            },
            else => return error.Ineligible,
        }
    }
}
pub fn analyzeClosure(self: *const forth.State, id: u16, a: std.mem.Allocator) !void {
    const visits = try a.alloc(u8, self.word_count);
    defer a.free(visits);
    @memset(visits, 0);
    if (id >= self.word_count) return error.Ineligible;
    const Node = struct { id: u16, pc: u16 };
    const stack = try a.alloc(Node, self.word_count);
    defer a.free(stack);
    try analyzeWord(self, id);
    visits[id] = 1;
    stack[0] = .{ .id = id, .pc = self.words[id].code_start };
    var depth: usize = 1;
    while (depth != 0) {
        const node = &stack[depth - 1];
        if (node.pc == self.words[node.id].code_end) {
            visits[node.id] = 2;
            depth -= 1;
            continue;
        }
        const op = self.code[node.pc];
        node.pc += 1;
        if (vmOnlyOp(self, op)) return error.Ineligible;
        if (rewriteable(self, op) or constantCall(self, op) or mutationOp(self, op)) continue;
        if (op.kind != .call and op.kind != .call_colon) continue;
        const target: u16 = @intCast(op.value);
        if (target == node.id or visits[target] == 2) continue;
        if (visits[target] == 1) return error.MutualRecursion;
        try analyzeWord(self, target);
        visits[target] = 1;
        stack[depth] = .{ .id = target, .pc = self.words[target].code_start };
        depth += 1;
    }
}
/// Validate a complete partition, including entry, terminal and error/host exits.
pub fn buildPositionMap(map: *const PositionMap, code_len: usize) Error!void {
    var next: usize = 0;
    for (map.ranges) |r| {
        if (r.start != next or r.end <= r.start or r.end > code_len) return error.Ineligible;
        next = r.end;
    }
    if (next != code_len) return error.Ineligible;
    if (map.errors.len != map.entries.len) return error.Ineligible;
    for (map.entries, 0..) |offset, i| {
        const r = map.reverse(offset, false) orelse return error.Ineligible;
        if (r.start != offset or r.role != .helper or r.op_pc != @as(usize, map.start_pc) + i) return error.Ineligible;
        const failed = map.reverse(map.errors[i], false) orelse return error.Ineligible;
        if (failed.start != map.errors[i] or failed.role != .error_exit or failed.op_pc != r.op_pc) return error.Ineligible;
    }
    if (map.terminal >= map.host_exit or map.host_exit >= code_len) return error.Ineligible;
}
pub fn compileL0(self: *forth.State, id: u16, unit: *native.Unit, a: std.mem.Allocator) !void {
    return compileLevel(self, id, unit, a, .l0);
}
pub fn compileL1(self: *forth.State, id: u16, unit: *native.Unit, a: std.mem.Allocator) !void {
    return compileLevel(self, id, unit, a, .l1);
}
fn compileLevel(self: *forth.State, id: u16, unit: *native.Unit, a: std.mem.Allocator, level: @import("native_types.zig").Level) !void {
    if (comptime !native.available) return error.Ineligible;
    if (self.no_native_code or self.native_invalidated) return error.Ineligible;
    if (unit.code.phase != .released or unit.code.memory != null) return error.InvalidState;
    try analyzeClosure(self, id, a);
    const cache = self.native_cache.?;
    const w = self.words[id];
    const count: usize = w.code_end - w.code_start;
    const l1 = @import("native_l1.zig");
    const product = level == .l1 and l1.product(self);
    // Product includes both proved and individually checked copies.
    var rewrite_count: usize = 0;
    for (self.code[w.code_start..w.code_end]) |op| {
        if (rewriteable(self, op)) rewrite_count += 1;
    }
    const base_size = try std.math.mul(usize, count, if (product) 2048 else if (level == .l1) 768 else 96);
    const size = try std.math.add(usize, base_size, try std.math.add(usize, 128, try std.math.mul(usize, rewrite_count, 160)));
    unit.map.start_pc = w.code_start;
    unit.map.entries = try a.alloc(usize, count);
    unit.map.errors = try a.alloc(usize, count);
    unit.targets = try a.alloc(?*native.Unit, count);
    @memset(unit.targets, null);
    unit.map.ranges = try a.alloc(Position, count * (if (product) @as(usize, 4) else 3) + 3);
    for (self.code[w.code_start..w.code_end], 0..) |op, i| {
        if (staticColon(self, op) and op.value != id) {
            const record = cache.record(@intCast(op.value)) orelse {
                if (rewriteable(self, op)) continue;
                return error.MissingDependency;
            };
            const dep = record.unit orelse {
                if (rewriteable(self, op)) continue;
                if (comptime @import("builtin").is_test) {
                    if (record.vm_only) continue;
                }
                return error.MissingDependency;
            };
            if (dep.code.phase != .published) return error.MissingDependency;
            unit.targets[i] = dep;
            var found = false;
            for (unit.dependencies.items) |old| {
                if (old == dep) found = true;
            }
            if (!found) {
                try unit.dependencies.append(a, dep);
                dep.code.references += 1;
            }
        }
    }
    try cache.manager.allocate(&unit.code, size);
    unit.code.word_id = id;
    unit.code.op_start = w.code_start;
    unit.code.op_end = w.code_end;
    unit.code.level = level;
    const labels = try a.alloc(?usize, count * 48 + 1);
    defer a.free(labels);
    const relocations = try a.alloc(x64.Relocation, count * 48 + 1);
    defer a.free(relocations);
    var e = x64.Encoder{ .buffer = unit.code.memory.?, .labels = labels, .relocations = relocations };
    const op_labels = try a.alloc(x64.Label, count + 1);
    defer a.free(op_labels);
    for (op_labels) |*label| label.* = try e.newLabel();
    const bodies = try a.alloc(x64.Label, count + 1);
    defer a.free(bodies);
    for (bodies) |*label| label.* = try e.newLabel();
    const boundaries = try a.alloc(bool, count + 1);
    defer a.free(boundaries);
    @memset(boundaries, false);
    boundaries[0] = true;
    boundaries[count] = true;
    for (self.code[w.code_start..w.code_end], 0..) |op, i| {
        if (!l1.direct(self, op)) {
            boundaries[i] = true;
            boundaries[i + 1] = true;
        }
        switch (op.kind) {
            .branch, .branch_zero, .loop, .do_loop => {
                boundaries[@as(usize, @intCast(op.value)) - w.code_start] = true;
                boundaries[i + 1] = true;
            },
            else => {},
        }
    }
    const suffix = try a.alloc(l1.Needs, count);
    defer a.free(suffix);
    // Backwards composition is linear in the number of Ops, including long words.
    var remaining = count;
    while (remaining != 0) {
        remaining -= 1;
        const op = self.code[w.code_start + remaining];
        var needs = l1.requirements(op, builtinFor(self, op));
        const loops = l1.loopRequirements(op, builtinFor(self, op));
        needs.loop_required = loops.loop_required;
        needs.loop_extra = loops.loop_extra;
        needs.normal_top = loops.normal_top;
        if (remaining + 1 < count and !boundaries[remaining + 1]) {
            const following = suffix[remaining + 1];
            // DO and LOOP end a block, so no frame change precedes
            // this suffix. I/J only read it. Do not compose across a pop/push.
            std.debug.assert(op.kind != .do_loop and op.kind != .loop);
            needs.loop_required = @max(needs.loop_required, following.loop_required);
            needs.loop_extra = @max(needs.loop_extra, following.loop_extra);
            needs.normal_top = needs.normal_top or following.normal_top;
            const change = l1.delta(self, op);
            needs.required = @max(needs.required, @as(usize, @intCast(@max(0, @as(i32, @intCast(following.required)) - change))));
            needs.extra = @max(needs.extra, @as(usize, @intCast(@max(0, @as(i32, @intCast(following.extra)) + change))));
        }
        suffix[remaining] = needs;
    }
    try abi.emitHostEntry(&e);
    try e.emitCallHelper(@intFromPtr(&resumeAddress));
    try e.emitJumpRegister(.rax);
    unit.map.ranges[0] = .{ .start = 0, .end = e.len, .op_pc = w.code_start, .next_pc = w.code_start, .role = .host_entry };
    var range_index: usize = 1;
    if (product) {
        for (self.code[w.code_start..w.code_end], 0..) |op, i| {
            const pc: u16 = @intCast(w.code_start + i);
            try e.bind(bodies[i]);
            const start = e.len;
            if (l1.direct(self, op)) {
                const target = switch (op.kind) {
                    .branch, .branch_zero, .loop => op_labels[@as(usize, @intCast(op.value)) - w.code_start],
                    else => null,
                };
                _ = try l1.emitCached(self, &e, unit, pc, op_labels[i + 1], target);
                if (boundaries[i + 1] and op.kind != .branch and op.kind != .branch_zero and op.kind != .loop)
                    try e.emitJump(op_labels[i + 1]);
            } else try e.emitJump(op_labels[i]);
            unit.map.ranges[range_index] = .{ .start = start, .end = e.len, .op_pc = pc, .next_pc = pc + 1, .role = .helper };
            range_index += 1;
        }
    } else {
        for (unit.map.entries, 0..) |*entry, i| {
            const pc: u16 = @intCast(w.code_start + i);
            try e.bind(op_labels[i]);
            entry.* = e.len;
            const op = self.code[pc];
            const target = switch (op.kind) {
                .branch, .branch_zero, .loop => op_labels[@as(usize, @intCast(op.value)) - w.code_start],
                else => null,
            };
            const rewrite = rewriteable(self, op);
            const rewrite_only = rewrite and (!staticColon(self, op) or (unit.targets[i] == null and op.value != id));
            if (rewrite) try emitRewriteGuard(self, &e, pc, !rewrite_only);
            try e.bind(bodies[i]);
            if (!rewrite_only) {
                var direct = false;
                direct = level == .l1 and try l1.emit(self, &e, unit, pc, op_labels[i + 1], target);
                if (!direct) {
                    try abi.emitStateArgument(&e);
                    try e.emitMov(abi.arg1, @intFromPtr(unit));
                    try e.emitMov(abi.arg2, pc);
                    try e.emitCallHelper(@intFromPtr(@import("native_helpers.zig").helperFor(self, op)));
                }
                const colon = staticColon(self, op);
                if (!colon) {
                    // Capture status before installing arguments; no L1 scratch value
                    // remains live across this boundary (SysV arg2/arg3 overlap it).
                    try e.emitMovRegister(abi.arg3, .rax);
                    try abi.emitStateArgument(&e);
                    try e.emitMov(abi.arg1, @intFromPtr(unit));
                    try e.emitMov(abi.arg2, pc);
                    try e.emitCallHelper(if (mutationOp(self, op)) @intFromPtr(&mutationStep) else @intFromPtr(&step));
                }
            }
            unit.map.ranges[1 + i * 3] = .{ .start = entry.*, .end = e.len, .op_pc = pc, .next_pc = pc + 1, .role = .helper };
            const at = e.len;
            if (rewrite_only) {
                try abi.emitHostExit(&e);
            } else if (staticColon(self, op)) {
                if (unit.targets[i] orelse if (op.value == id) unit else null) |callee| {
                    try emitColonJump(&e, callee);
                } else try abi.emitHostExit(&e);
            } else try emitExitJump(&e);
            unit.map.ranges[2 + i * 3] = .{ .start = at, .end = e.len, .op_pc = pc, .next_pc = pc + 1, .role = .dispatch };
            unit.map.errors[i] = e.len;
            try abi.emitHostExit(&e);
            unit.map.ranges[3 + i * 3] = .{ .start = unit.map.errors[i], .end = e.len, .op_pc = pc, .next_pc = pc + 1, .role = .error_exit };
        }
        range_index = count * 3 + 1;
    }
    try e.bind(op_labels[count]);
    try e.bind(bodies[count]);
    unit.map.terminal = e.len;
    // Natural end has no checked Op to publish its PC before leaveColon.
    if (product) {
        try e.emitMov(.rcx, @intFromPtr(&cache.session.running.pc));
        try l1.writePc(&e, unit, w.code_end);
    }
    try abi.emitStateArgument(&e);
    try e.emitMov(abi.arg1, @intFromPtr(unit));
    try e.emitMov(abi.arg2, w.code_end);
    try e.emitMov(abi.arg3, @import("native_helpers.zig").complete);
    try e.emitCallHelper(@intFromPtr(&step));
    try e.emitJumpRegister(.rax);
    unit.map.ranges[range_index] = .{ .start = unit.map.terminal, .end = e.len, .op_pc = w.code_end, .next_pc = w.code_end, .role = .terminal };
    range_index += 1;
    unit.map.host_exit = e.len;
    try abi.emitHostExit(&e);
    unit.map.ranges[range_index] = .{ .start = unit.map.host_exit, .end = e.len, .op_pc = w.code_end, .next_pc = w.code_end, .role = .host_exit };
    range_index += 1;
    if (product) {
        for (unit.map.entries, 0..) |*entry, i| {
            const pc: u16 = @intCast(w.code_start + i);
            const op = self.code[pc];
            try e.bind(op_labels[i]);
            entry.* = e.len;
            const target = switch (op.kind) {
                .branch, .branch_zero, .loop => op_labels[@as(usize, @intCast(op.value)) - w.code_start],
                else => null,
            };
            const rewrite = rewriteable(self, op);
            const rewrite_only = rewrite and (!staticColon(self, op) or (unit.targets[i] == null and op.value != id));
            if (rewrite) try emitRewriteGuard(self, &e, pc, !rewrite_only);
            if (!rewrite_only) {
                var direct = false;
                if (l1.direct(self, op)) {
                    const slow = try e.newLabel();
                    try l1.reload(&e);
                    try l1.guard(&e, suffix[i], slow);
                    try l1.guardLoops(&e, suffix[i], slow);
                    try e.emitJump(bodies[i]);
                    try e.bind(slow);
                    direct = try l1.emit(self, &e, unit, pc, op_labels[i + 1], target);
                }
                if (!direct) {
                    try abi.emitStateArgument(&e);
                    try e.emitMov(abi.arg1, @intFromPtr(unit));
                    try e.emitMov(abi.arg2, pc);
                    try e.emitCallHelper(@intFromPtr(@import("native_helpers.zig").helperFor(self, op)));
                }
                const colon = staticColon(self, op);
                if (!colon) {
                    // Capture status before installing arguments; no L1 scratch value
                    // remains live across this boundary (SysV arg2/arg3 overlap it).
                    try e.emitMovRegister(abi.arg3, .rax);
                    try abi.emitStateArgument(&e);
                    try e.emitMov(abi.arg1, @intFromPtr(unit));
                    try e.emitMov(abi.arg2, pc);
                    try e.emitCallHelper(if (mutationOp(self, op)) @intFromPtr(&mutationStep) else @intFromPtr(&step));
                }
            }
            unit.map.ranges[range_index] = .{ .start = entry.*, .end = e.len, .op_pc = pc, .next_pc = pc + 1, .role = .helper };
            range_index += 1;
            const at = e.len;
            if (rewrite_only) {
                try abi.emitHostExit(&e);
            } else if (staticColon(self, op)) {
                if (unit.targets[i] orelse if (op.value == id) unit else null) |callee| {
                    try emitColonJump(&e, callee);
                } else try abi.emitHostExit(&e);
            } else try emitExitJump(&e);
            unit.map.ranges[range_index] = .{ .start = at, .end = e.len, .op_pc = pc, .next_pc = pc + 1, .role = .dispatch };
            range_index += 1;
            unit.map.errors[i] = e.len;
            try abi.emitHostExit(&e);
            unit.map.ranges[range_index] = .{ .start = unit.map.errors[i], .end = e.len, .op_pc = pc, .next_pc = pc + 1, .role = .error_exit };
            range_index += 1;
        }
    }
    std.debug.assert(range_index == unit.map.ranges.len);
    const code_len = e.len;
    _ = try e.finish();
    try buildPositionMap(&unit.map, code_len);
    const unwind = try abi.emitUnwind(&e);
    if (comptime @import("builtin").is_test) {
        if (self.native_fail_before_publish) return error.InjectedFailure;
    }
    try cache.manager.finalize(&unit.code, code_len, unwind);
}
/// Checked operation semantics, independently testable without executing code.
/// true means EXIT/natural end; the caller owns returnToCaller and native roots.
pub fn perform(self: *forth.State, running: *forth.State.Running, op: defs.Op) forth.RuntimeError!bool {
    if (mutationOp(self, op)) return performMutation(self, running, op);
    if (constantCall(self, op)) {
        try self.push(self.words[@intCast(op.value)].value);
        return false;
    }
    if (builtinFor(self, op)) |b| {
        if (!allowedBuiltin(b)) return error.InvalidExecutionToken;
        if (defs.isPrimitiveOp(op.kind)) {
            try directPrimitive(self, b);
        } else {
            if (defs.debug_enabled) self.outer_pc = running.pc;
            try self.executeBuiltin(b);
        }
        return false;
    }
    switch (op.kind) {
        .literal, .execution_token => try self.push(op.value),
        .string_literal => {
            const memory_at = try self.memoryAddress(op.value, 1);
            try self.push(op.value + 1);
            try self.push(self.memory[memory_at]);
        },
        .branch => running.pc = @intCast(op.value),
        .branch_zero => {
            if (try self.pop() == 0) running.pc = @intCast(op.value);
        },
        .do_loop => {
            const start = try self.pop();
            const limit = try self.pop();
            if (self.loop_depth == self.loop_stack.len) return error.StackOverflow;
            self.loop_stack[self.loop_depth] = .{ .index = start, .limit = limit, .exit_pc = @intCast(op.value) };
            self.loop_depth += 1;
        },
        .loop => {
            if (self.loop_depth == 0) return error.LoopMismatch;
            if (self.loop_stack[self.loop_depth - 1].mode != .normal) {
                if (try @import("words_loops.zig").finish(self, .loop)) running.pc = @intCast(op.value);
            } else {
                const frame = &self.loop_stack[self.loop_depth - 1];
                frame.index +%= 1;
                if (frame.index != frame.limit) running.pc = @intCast(op.value) else self.loop_depth -= 1;
            }
        },
        .call, .call_colon => {
            const target = try self.wordId(op.value);
            const w = self.words[target];
            if (w.kind != .colon) return error.InvalidExecutionToken;
            if (self.call_depth == self.frames.len) return error.ReturnStackOverflow;
            self.call_depth += 1;
            self.frames[self.frame_depth] = running.*;
            self.frame_depth += 1;
            running.* = .{ .pc = w.code_start, .end_pc = w.code_end, .defining_word = target };
        },
        .exit => return true,
        else => return error.InvalidExecutionToken,
    }
    return false;
}
fn performMutation(self: *forth.State, running: *forth.State.Running, op: defs.Op) forth.RuntimeError!bool {
    if (builtinFor(self, op)) |b| {
        if (defs.debug_enabled) self.outer_pc = running.pc;
        try self.executeBuiltin(b);
    } else {
        const id = try self.wordId(op.value);
        if (defs.debug_enabled) self.outer_pc = running.pc;
        try self.wordInLoop(false, false, id, running);
    }
    return false;
}
// Match the VM primitive path: executeBuiltin also checks output_error and
// can change error precedence, so only explicit builtin encodings use it.
fn directPrimitive(self: *forth.State, builtin: defs.Builtin) forth.RuntimeError!void {
    switch (builtin) {
        inline .dup, .drop, .swap, .over, .rot, .nip, .tuck, .two_dup, .two_drop => |word| {
            if (comptime defs.isExcludedBuiltin(word)) return error.InvalidExecutionToken;
            try @import("words_stack.zig").execute(self, word);
        },
        inline .add, .sub, .mul, .equal, .not_equal, .less, .greater, .zero_equal, .zero_less, .bit_and, .bit_or, .bit_xor, .bit_complement, .negate, .one_plus, .one_minus, .two_star, .two_slash, .lshift, .rshift => |word| {
            if (comptime defs.isExcludedBuiltin(word)) return error.InvalidExecutionToken;
            try @import("words_arithmetic.zig").execute(self, word);
        },
        inline .cells, .cell_plus => |word| {
            if (comptime defs.isExcludedBuiltin(word)) return error.InvalidExecutionToken;
            try @import("words_memory.zig").execute(self, word);
        },
        inline .index, .index_2 => |word| {
            if (comptime defs.isExcludedBuiltin(word)) return error.InvalidExecutionToken;
            try @import("words_compiling.zig").execute(self, word);
        },
        else => return error.InvalidExecutionToken,
    }
}
fn resumeAddress(self: *forth.State) callconv(.c) usize {
    const session = &self.native_cache.?.session;
    return address(session.unit.?, session.unit.?.map.entry(session.running.pc).?);
}
fn address(unit: *const native.Unit, offset: usize) usize {
    return @intFromPtr(unit.code.memory.?.ptr) + offset;
}
/// Resolve a small helper status to an immutable native label. This control
/// helper never executes an Op and never creates a Forth or host call chain.
fn step(self: *forth.State, unit: *native.Unit, pc: u64, status: u32) callconv(.c) usize {
    const helpers = @import("native_helpers.zig");
    if (status == helpers.failure) {
        return address(unit, unit.map.errors[@as(usize, @intCast(pc)) - unit.map.start_pc]);
    }
    if (status == helpers.complete) return helpers.leaveColon(self);
    return address(unit, unit.map.entry(self.native_cache.?.session.running.pc).?);
}

fn mutationStep(self: *forth.State, unit: *native.Unit, pc: u64, status: u32) callconv(.c) usize {
    const session = &self.native_cache.?.session;
    if (session.vm_callee or session.resume_vm) return session.exit_address;
    return step(self, unit, pc, status);
}
/// A failed enter falls through to its attributed error exit. Success jumps
/// to a compile-time target, skipping its host prologue, without a resolver.
pub fn emitColonJump(e: *x64.Encoder, target: *native.Unit) !void {
    try e.emitBytes(&.{ 0x85, 0xc0, 0x75, 13 });
    try e.emitJumpAbsolute(address(target, target.map.entries[0]));
}
pub fn emitExitJump(e: *x64.Encoder) !void {
    try e.emitJumpRegister(.rax);
}

/// Mismatches resume at this Op, before any effect or PC advance. The VM owns
/// all dispatch/error/compile semantics, including non-colon and recursive
/// targets. This boundary executes no Forth instruction.
fn rewriteVM(self: *forth.State, pc: u64) callconv(.c) void {
    const session = &self.native_cache.?.session;
    session.running.pc = @intCast(pc);
    session.resume_vm = true;
}
fn emitRewriteGuard(self: *forth.State, e: *x64.Encoder, pc: u16, fast: bool) !void {
    comptime std.debug.assert(@sizeOf(defs.OpKind) == 1);
    const slow = try e.newLabel();
    const unchanged = try e.newLabel();
    if (fast) {
        const op = self.code[pc];
        // State.code backing storage is fixed for the lifetime of State.
        try e.emitMov(.r10, @intFromPtr(&self.code[pc]));
        try e.emitLoad8(.rax, .r10, @offsetOf(defs.Op, "kind"));
        try e.emitMov(.r11, @backingInt(op.kind));
        try e.emitBinary(0x39, .rax, .r11);
        try e.emitConditionalJump(5, slow);
        try e.emitLoad(.rax, .r10, @offsetOf(defs.Op, "value"));
        try e.emitMov(.r11, @bitCast(op.value));
        try e.emitBinary(0x39, .rax, .r11);
        try e.emitConditionalJump(4, unchanged);
    }
    try e.bind(slow);
    try abi.emitStateArgument(e);
    try e.emitMov(abi.arg1, pc);
    try e.emitCallHelper(@intFromPtr(&rewriteVM));
    try abi.emitHostExit(e);
    try e.bind(unchanged);
}
