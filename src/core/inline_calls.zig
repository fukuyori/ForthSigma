//! Bounded inlining of straight-line colon definitions. Guards preserve call limits.
const defs = @import("defs.zig");
const forth = @import("../forth.zig");
const limits = @import("memory_map.zig");
pub const max_body = 4;

pub fn isInline(op: defs.Op) bool {
    return op.kind == .call_colon and op.value >= (@as(forth.Cell, 1) << 32);
}

// Low 16 bits: original word id; next 16: span including this guard; next 16:
// required call-depth headroom relative to the non-inlined caller.
pub fn wordId(value: forth.Cell) u16 {
    return @truncate(@as(u64, @bitCast(value)));
}
pub fn span(value: forth.Cell) u16 {
    return @truncate(@as(u64, @bitCast(value)) >> 16);
}
pub fn depth(value: forth.Cell) u16 {
    return @truncate(@as(u64, @bitCast(value)) >> 32);
}
pub fn operand(id: u16, length: u16, nesting: u16) forth.Cell {
    return @as(forth.Cell, id) | (@as(forth.Cell, length) << 16) | (@as(forth.Cell, nesting) << 32);
}

/// The guard of a built-in word's expansion: no call, so no headroom. A bit above the
/// depth marks it, as `isInline` needs the value to be 1 << 32 or more.
fn builtinOperand(id: u16, length: u16) forth.Cell {
    return operand(id, length, 0) | (@as(forth.Cell, 1) << 48);
}
/// Whether a guard is for a built-in word, which SEE, the debugger and the errors show
/// as the one word it is.
pub fn isBuiltin(self: anytype, op: defs.Op) bool {
    return isInline(op) and op.value >> 48 == 1 and wordId(op.value) < self.builtin_count;
}
/// The guard in a copy of its definition, one call deeper.
fn deeper(op: defs.Op) defs.Op {
    return .{ .kind = op.kind, .value = op.value + (@as(forth.Cell, 1) << 32) };
}

/// The same work with operations of the fast loop. A `branch_zero` has the distance from
/// the first operation. Some need one or two more places on the data stack than the word.
fn builtinBody(builtin: defs.Builtin) ?[]const defs.Op {
    const sign = defs.Op{ .kind = .literal, .value = @import("std").math.minInt(forth.Cell) };
    return switch (builtin) {
        .zero_not_equal => &.{ .{ .kind = .zero_equal }, .{ .kind = .zero_equal } },
        .zero_greater => &.{ .{ .kind = .literal, .value = 0 }, .{ .kind = .greater } },
        .less_equal => &.{ .{ .kind = .greater }, .{ .kind = .zero_equal } },
        .greater_equal => &.{ .{ .kind = .less }, .{ .kind = .zero_equal } },
        .minus_rot => &.{ .{ .kind = .rot }, .{ .kind = .rot } },
        .question_dup => &.{ .{ .kind = .dup }, .{ .kind = .branch_zero, .value = 3 }, .{ .kind = .dup } },
        .abs => &.{ .{ .kind = .dup }, .{ .kind = .zero_less }, .{ .kind = .branch_zero, .value = 4 }, .{ .kind = .negate } },
        .min => &.{ .{ .kind = .two_dup }, .{ .kind = .greater }, .{ .kind = .branch_zero, .value = 4 }, .{ .kind = .swap }, .{ .kind = .drop } },
        .max => &.{ .{ .kind = .two_dup }, .{ .kind = .less }, .{ .kind = .branch_zero, .value = 4 }, .{ .kind = .swap }, .{ .kind = .drop } },
        .u_less => &.{ sign, .{ .kind = .bit_xor }, .{ .kind = .swap }, sign, .{ .kind = .bit_xor }, .{ .kind = .greater } },
        else => null,
    };
}
fn builtinOperation(self: *const forth.State, op: defs.Op, first: usize) defs.Op {
    if (op.kind == .branch_zero) return .{ .kind = .branch_zero, .value = op.value + @as(forth.Cell, @intCast(first)) };
    if (!defs.isPrimitiveOp(op.kind)) return op;
    return switch (op.kind) {
        inline else => |kind| if (comptime defs.isPrimitiveOp(kind)) .{ .kind = kind, .value = self.builtinWord(comptime defs.primitiveBuiltin(kind)) } else unreachable,
    };
}
fn expandable(self: *const forth.State, id: u16) ?[]const defs.Op {
    if (comptime !defs.expand_builtins) return null;
    if (id >= self.builtin_count or self.words[id].kind != .builtin) return null;
    return builtinBody(self.words[id].builtin);
}

fn body(self: *const forth.State, id: u16) ?[]const defs.Op {
    const word = self.words[id];
    if (word.kind != .colon or word.immediate or word.locals_size != 0) return null;
    if (word.code_end <= word.code_start or word.code_end > self.code_count) return null;
    if (word.code_end - word.code_start <= 1) return null;
    if (self.code[word.code_end - 1].kind != .exit) return null;
    const ops = self.code[word.code_start .. word.code_end - 1];
    if (ops.len > max_body) return null;
    for (ops) |op| {
        // EXECUTE runs any word; a definition with it stays a call.
        if (op.kind == .execute) return null;
        if (defs.isPrimitiveOp(op.kind)) continue;
        switch (op.kind) {
            .literal, .float_literal, .execution_token => {},
            .call_colon => if (!isInline(op) or depth(op.value) >= @min(self.frames.len, 65535)) return null,
            else => return null,
        }
    }
    return ops;
}

pub fn compile(self: *forth.State, id: u16) forth.RuntimeError!bool {
    // The trace and the profile note a word when it is called and when it returns.
    if (self.keepsCalls() or self.calls.inline_off) return false;
    if (self.defining and id == self.current_word) return false;
    if (expandable(self, id)) |ops| {
        if (@as(usize, self.code_count) + ops.len + 1 >= limits.max_code) return false;
        const first = @as(usize, self.code_count) + 1;
        _ = try self.emit(.{ .kind = .call_colon, .value = builtinOperand(id, @intCast(ops.len + 1)) });
        for (ops) |op| _ = try self.emit(builtinOperation(self, op, first));
        return true;
    }
    const ops = body(self, id) orelse return false;
    // Fall back to an ordinary call if expansion would exhaust the code area.
    if (@as(usize, self.code_count) + ops.len + 1 >= limits.max_code) return false;
    _ = try self.emit(.{ .kind = .call_colon, .value = operand(id, @intCast(ops.len + 1), 1) });
    for (ops) |original| {
        var op = original;
        if (isInline(op)) op = deeper(op);
        _ = try self.emit(op);
    }
    return true;
}

fn mark(targets: []u8, target: usize) void {
    targets[target / 8] |= @as(u8, 1) << @as(u3, @intCast(target % 8));
}
fn marked(targets: []const u8, target: usize) bool {
    return targets[target / 8] & (@as(u8, 1) << @as(u3, @intCast(target % 8))) != 0;
}

fn isPadding(self: *const forth.State, targets: []const u8, pc: usize, end: usize) bool {
    if (end > self.code_count) return false;
    for (pc + 1..end) |index| {
        const padding = self.code[index];
        if (marked(targets, index) or padding.kind != .branch or padding.value != end) return false;
    }
    return true;
}

/// Saved expansions are an ordinary call followed by branches over the reserved
/// slots. Rebuild only exact padding spans with no other entry point inside them.
pub fn restore(self: *forth.State) void {
    if (self.keepsCalls()) return;
    var targets: [(limits.max_code + 7) / 8]u8 = @splat(0);
    for (self.words[0..self.word_count]) |word| {
        if (word.kind == .colon) {
            if (word.code_start <= self.code_count) mark(&targets, word.code_start);
            if (word.code_end <= self.code_count) mark(&targets, word.code_end);
        }
        if (word.has_does) {
            if (word.does_code_start <= self.code_count) mark(&targets, word.does_code_start);
            if (word.does_code_end <= self.code_count) mark(&targets, word.does_code_end);
        }
    }
    for (self.code[0..self.code_count]) |op| switch (op.kind) {
        .branch, .branch_zero, .do_loop, .q_do_loop, .loop, .plus_loop, .positive_do, .unsigned_positive_do, .negative_do, .unsigned_negative_do, .inclusive_negative_do, .unsigned_inclusive_negative_do, .for_loop, .memory_up_do, .memory_down_do, .negative_loop, .next_loop => {
            const destination = if (@import("words_loops.zig").isEntry(op.kind)) @import("words_loops.zig").target(op.value) else op.value;
            if (destination >= 0 and destination <= self.code_count) mark(&targets, @intCast(destination));
        },
        else => {},
    };
    var pc: usize = 0;
    while (pc + 1 < self.code_count) : (pc += 1) {
        const call = self.code[pc];
        if (call.kind == .call_builtin and call.value >= 0 and call.value < self.builtin_count) {
            const id: u16 = @intCast(call.value);
            const ops = expandable(self, id) orelse continue;
            const end = pc + ops.len + 1;
            if (!isPadding(self, &targets, pc, end)) continue;
            self.code[pc] = .{ .kind = .call_colon, .value = builtinOperand(id, @intCast(ops.len + 1)) };
            for (ops, pc + 1..) |op, index| self.code[index] = builtinOperation(self, op, pc + 1);
            pc = end - 1;
            continue;
        }
        if (call.kind != .call_colon or isInline(call) or call.value < 0 or call.value >= self.word_count) continue;
        const id: u16 = @intCast(call.value);
        if (self.words[id].code_end > pc) continue;
        const ops = body(self, id) orelse continue;
        const end = pc + ops.len + 1;
        if (!isPadding(self, &targets, pc, end)) continue;
        self.code[pc] = .{ .kind = .call_colon, .value = operand(id, @intCast(ops.len + 1), 1) };
        for (ops, pc + 1..) |original, index| {
            var op = original;
            if (isInline(op)) op = deeper(op);
            self.code[index] = op;
        }
        pc = end - 1;
    }
}
