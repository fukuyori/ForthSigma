//! 正本 PC と局所スタック深さを使う段階1の高速ループ。
const forth = @import("../forth.zig");
const defs = @import("defs.zig");
const map = @import("memory_map.zig");
const loops = @import("words_loops.zig");
const calls = @import("inline_calls.zig");
const Cell = map.Cell;
const Error = forth.RuntimeError;
pub const Result = enum { complete, handoff };
fn handoff(self: *forth.State) Result {
    if (@import("builtin").is_test) self.fast_loop_test_handoffs += 1;
    return .handoff;
}
fn eligible(self: *forth.State, running: forth.State.Running, start: usize) bool {
    return start < running.end_pc and running.pc >= start and running.pc < running.end_pc and running.end_pc <= self.code_count and self.code[running.end_pc - 1].kind == .exit;
}
inline fn next(self: *forth.State, pc: usize) ?defs.OpKind {
    return if (self.halted) null else self.code[pc].kind;
}
inline fn pop(stack: []Cell, depth: *usize) Error!Cell {
    if (depth.* == 0) return error.StackUnderflow;
    depth.* -= 1;
    return stack[depth.*];
}
inline fn push(stack: []Cell, depth: *usize, value: Cell) Error!void {
    if (depth.* == stack.len) return error.StackOverflow;
    stack[depth.*] = value;
    depth.* += 1;
}

// 低頻度のフレーム情報は、命令ディスパッチの局所値から分離する。
const Boundary = struct {
    running: *forth.State.Running,
    initial_start: usize,
    range_start: usize,
    entry_frames: usize,
};

noinline fn enterColon(self: *forth.State, boundary: *Boundary, id: u16, pc: *usize) Error!bool {
    if (self.call_depth == self.frames.len) return error.ReturnStackOverflow;
    self.call_depth += 1;
    boundary.running.pc = @intCast(pc.*);
    self.frames[self.frame_depth] = boundary.running.*;
    self.frame_depth += 1;
    // コロン定義だと判定してからコード範囲を読む。
    const word = &self.words[id];
    boundary.running.* = .{ .pc = word.code_start, .end_pc = word.code_end, .defining_word = id };
    pc.* = boundary.running.pc;
    boundary.range_start = pc.*;
    return eligible(self, boundary.running.*, boundary.range_start);
}

const Return = enum { complete, resume_loop, handoff };

noinline fn leaveColon(self: *forth.State, boundary: *Boundary, pc: *usize, depth: *usize, loop_depth: *usize) Error!Return {
    boundary.running.pc = @intCast(pc.*);
    self.data_depth = depth.*;
    self.loop_depth = loop_depth.*;
    defer {
        depth.* = self.data_depth;
        loop_depth.* = self.loop_depth;
        pc.* = boundary.running.pc;
    }
    if (!try self.returnToCaller(boundary.running, boundary.entry_frames)) return .complete;
    boundary.range_start = if (boundary.running.defining_word) |id| self.words[id].code_start else boundary.initial_start;
    if (!eligible(self, boundary.running.*, boundary.range_start)) {
        _ = handoff(self);
        return .handoff;
    }
    return .resume_loop;
}

pub fn run(self: *forth.State, saved: *forth.State.Running, entry_frames: usize) Error!Result {
    var boundary = Boundary{ .running = saved, .initial_start = saved.pc, .range_start = saved.pc, .entry_frames = entry_frames };
    if (@import("builtin").is_test) self.fast_loop_test_entries += 1;
    if (!eligible(self, saved.*, boundary.range_start)) return handoff(self);
    return runHot(self, &boundary);
}

noinline fn runHot(self: *forth.State, boundary: *Boundary) Error!Result {
    var pc: usize = boundary.running.pc;
    var end_pc: usize = boundary.running.end_pc;
    const stack = self.data_stack;
    var depth = self.data_depth;
    var loop_depth = self.loop_depth;
    defer {
        self.data_depth = depth;
        self.loop_depth = loop_depth;
        boundary.running.pc = @intCast(pc);
    }
    errdefer if (defs.debug_enabled) {
        self.failed_pc = @intCast(pc);
    };
    dispatch: switch (next(self, pc) orelse return handoff(self)) {
        .literal => {
            const value = self.code[pc].value;
            pc += 1;
            try push(stack, &depth, value);
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .index => {
            pc += 1;
            if (loop_depth == 0) return error.LoopMismatch;
            try push(stack, &depth, self.loop_stack[loop_depth - 1].index);
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .do_loop => {
            const op = self.code[pc];
            pc += 1;
            const first = try pop(stack, &depth);
            const limit = try pop(stack, &depth);
            if (loop_depth == self.loop_stack.len) return error.StackOverflow;
            self.loop_stack[loop_depth] = .{ .index = first, .limit = limit, .exit_pc = @intCast(loops.target(op.value)), .leave_keeps_frame = op.value & loops.done_flag != 0 };
            loop_depth += 1;
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .loop => {
            const op = self.code[pc];
            pc += 1;
            if (loop_depth == 0) return error.LoopMismatch;
            if (self.loop_stack[loop_depth - 1].mode != .normal) {
                pc -= 1;
                return handoff(self);
            }
            const frame = &self.loop_stack[loop_depth - 1];
            frame.index +%= 1;
            if (frame.index != frame.limit) pc = @intCast(op.value) else loop_depth -= 1;
            if (pc < boundary.range_start or pc >= end_pc) return handoff(self);
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .fetch => {
            pc += 1;
            const address = try pop(stack, &depth);
            try push(stack, &depth, try self.readCell(address));
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .add => {
            pc += 1;
            const b = try pop(stack, &depth);
            const a = try pop(stack, &depth);
            try push(stack, &depth, a +% b);
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .mul => {
            pc += 1;
            const b = try pop(stack, &depth);
            const a = try pop(stack, &depth);
            try push(stack, &depth, a *% b);
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .bit_and => {
            pc += 1;
            const b = try pop(stack, &depth);
            const a = try pop(stack, &depth);
            try push(stack, &depth, a & b);
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .store => {
            pc += 1;
            const address = try pop(stack, &depth);
            const value = try pop(stack, &depth);
            try self.writeCell(address, value);
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .add_store => {
            pc += 1;
            const address = try pop(stack, &depth);
            const value = try pop(stack, &depth);
            try self.writeCell(address, (try self.readCell(address)) +% value);
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .call, .call_colon => {
            const op = self.code[pc];
            pc += 1;
            if (op.kind == .call_colon and calls.isInline(op)) {
                if (calls.wordId(op.value) >= self.word_count) return error.InvalidExecutionToken;
                if (self.call_depth + calls.depth(op.value) > self.frames.len) return error.ReturnStackOverflow;
                continue :dispatch (next(self, pc) orelse return handoff(self));
            }
            const id = try self.wordId(op.value);
            const word = &self.words[id];
            if (op.kind == .call_colon) @import("std").debug.assert(word.kind == .colon);
            if (op.kind == .call and (word.kind == .constant or word.kind == .array or ((word.kind == .variable or word.kind == .created) and !word.has_does))) {
                try push(stack, &depth, word.value);
                continue :dispatch (next(self, pc) orelse return handoff(self));
            }
            if (word.kind != .colon) {
                pc -= 1;
                return handoff(self);
            }
            if (!try enterColon(self, boundary, id, &pc)) return handoff(self);
            end_pc = boundary.running.end_pc;
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        .exit => {
            pc += 1;
            const result = try leaveColon(self, boundary, &pc, &depth, &loop_depth);
            if (result == .complete) return .complete;
            if (result == .handoff) return .handoff;
            end_pc = boundary.running.end_pc;
            continue :dispatch (next(self, pc) orelse return handoff(self));
        },
        else => return handoff(self),
    }
}
