//! The fast run loop (stage 5): it runs the canonical code at its own PCs,
//! with the PC and the stack depths in locals.
const forth = @import("../forth.zig");
const defs = @import("defs.zig");
const map = @import("memory_map.zig");
const loops = @import("words_loops.zig");
const calls = @import("inline_calls.zig");
const Cell = map.Cell;
const Error = forth.RuntimeError;
pub const Result = enum(u16) { complete, handoff, resume_native };
fn handoff(self: *forth.State) Result {
    if (@import("builtin").is_test) self.fast_loop_test_handoffs += 1;
    return .handoff;
}
fn eligible(self: *forth.State, running: forth.State.Running, start: usize) bool {
    return start < running.end_pc and running.pc >= start and running.pc < running.end_pc and running.end_pc <= self.code_count and self.code[running.end_pc - 1].kind == .exit;
}
inline fn operation(address: usize) *const defs.Op {
    return @ptrFromInt(address);
}
inline fn next(address: usize) defs.OpKind {
    // Direct kernels cannot halt or reenter; external boundaries check halted.
    return operation(address).kind;
}
inline fn pop(stack: []Cell, depth: usize) Error!struct { value: Cell, depth: usize } {
    if (depth == 0) return error.StackUnderflow;
    return .{ .value = stack[depth - 1], .depth = depth - 1 };
}
inline fn push(stack: []Cell, depth: usize, value: Cell) Error!usize {
    if (depth == stack.len) return error.StackOverflow;
    stack[depth] = value;
    return depth + 1;
}

// A stack view keeps the dispatch-local depth and forwards checked memory access.
const Data = struct {
    state: *forth.State,
    data_stack: []Cell,
    data_depth: usize,
    pub inline fn readCell(self: *Data, address: Cell) Error!Cell {
        return self.state.readCell(address);
    }
    pub inline fn writeCell(self: *Data, address: Cell, value: Cell) Error!void {
        const start = try self.state.memoryAddress(address, map.cell_size);
        @import("std").mem.writeInt(Cell, self.state.memory[start..][0..map.cell_size], value, .little);
        const registry = @import("address_registry.zig");
        if (registry.mayOverlap(self.state, address)) registry.written(self.state, address, map.cell_size, true);
    }
    pub const binary = @import("integer_math.zig").binary;
    pub inline fn pop(self: *Data) Error!Cell {
        const value = try popValue(self.data_stack, self.data_depth);
        self.data_depth = value.depth;
        return value.value;
    }
    pub inline fn push(self: *Data, value: Cell) Error!void {
        self.data_depth = try pushValue(self.data_stack, self.data_depth, value);
    }
    pub inline fn requireDepth(self: *Data, count: usize) Error!void {
        if (self.data_depth < count) return error.StackUnderflow;
    }
    pub inline fn peek(self: *Data, offset: usize) Error!Cell {
        if (offset >= self.data_depth) return error.StackUnderflow;
        return self.data_stack[self.data_depth - offset - 1];
    }
};
const popValue = pop;
const pushValue = push;

// Publish the partial depth on errors, but only the final depth on success.
inline fn floatBinary(self: *forth.State, comptime kind: defs.OpKind) Error!void {
    if (comptime defs.isExcludedBuiltin(defs.primitiveBuiltin(kind))) return error.InvalidExecutionToken;
    const depth = self.float_depth;
    if (depth < 2) {
        // Both failed pop sequences finish at zero without writing an element.
        self.float_depth = 0;
        return error.FloatStackUnderflow;
    }
    const stack = self.float_stack;
    const b = stack[depth - 1];
    const a = stack[depth - 2];
    // Two consumed values leave room for the single result.
    stack[depth - 2] = switch (kind) {
        .f_add => a + b,
        .f_sub => a - b,
        .f_mul => a * b,
        .f_div => a / b,
        else => unreachable,
    };
    self.float_depth = depth - 1;
}

// Frame values used only at calls and returns, kept apart from the dispatch locals.
const Boundary = struct {
    running: *forth.State.Running,
    initial_start: usize,
    range_start: usize,
    entry_frames: usize,
    native_allowed: if (@import("native_code.zig").available) bool else void = if (@import("native_code.zig").available) true else {},
};

const Entered = struct { pc: usize, eligible: bool };

// Copy a frame as two words, rather than field by field around its padding.
inline fn copyFrame(destination: *forth.State.Running, source: *const forth.State.Running) void {
    comptime @import("std").debug.assert(@sizeOf(forth.State.Running) == 16);
    @as(*[2]u64, @ptrCast(destination)).* = @as(*const [2]u64, @ptrCast(source)).*;
}

inline fn enterColon(self: *forth.State, boundary: *Boundary, id: u16, pc: usize) Error!Entered {
    if (self.call_depth == self.frames.len) return error.ReturnStackOverflow;
    self.call_depth += 1;
    const saved = &self.frames[self.frame_depth];
    copyFrame(saved, boundary.running);
    saved.pc = @intCast(pc);
    self.frame_depth += 1;
    // Read the code range only once the word is known to be a colon definition.
    const word = &self.words[id];
    const entered: forth.State.Running = .{ .pc = word.code_start, .end_pc = word.code_end, .defining_word = id };
    boundary.running.* = entered;
    boundary.range_start = entered.pc;
    return .{ .pc = entered.pc, .eligible = eligible(self, entered, entered.pc) };
}

const Return = enum { complete, resume_loop, handoff };

// On an error too, hand back what returnToCaller changed.
const Left = struct {
    result: Return = .complete,
    err: ?Error = null,
    pc: usize,
    depth: usize,
    loop_depth: usize,
};
inline fn leaveColon(self: *forth.State, boundary: *Boundary, pc: usize, depth: usize, loop_depth: usize) Left {
    var running = boundary.running.*;
    running.pc = @intCast(pc);
    defer boundary.running.* = running;
    var returned_depth = depth;
    const resumed = self.frame_depth != boundary.entry_frames;
    if (resumed) {
        if (running.locals_frame != 0) self.locals_top = running.locals_frame;
        self.frame_depth -= 1;
        running = self.frames[self.frame_depth];
        self.call_depth -= 1;
        if (self.catch_depth != 0 and self.catches[self.catch_depth - 1].frame_depth == self.frame_depth) {
            self.catch_depth -= 1;
            self.backtrace_suppression = self.catches[self.catch_depth].context.backtrace_suppression;
            self.call_depth = self.catches[self.catch_depth].call_depth;
            returned_depth = push(self.data_stack, depth, 0) catch |err| {
                return .{ .err = err, .pc = running.pc, .depth = depth, .loop_depth = loop_depth };
            };
        }
    }
    var result: Return = .complete;
    if (resumed) {
        boundary.range_start = if (running.defining_word) |id| self.words[id].code_start else boundary.initial_start;
        result = if (eligible(self, running, boundary.range_start)) .resume_loop else .handoff;
        if (result == .handoff) _ = handoff(self);
    }
    return .{ .result = result, .pc = running.pc, .depth = returned_depth, .loop_depth = loop_depth };
}

pub const Class = enum { direct, slow, control, handoff };
pub fn classify(kind: defs.OpKind) Class {
    return switch (kind) {
        .branch, .branch_zero, .dup, .drop, .swap, .over, .rot, .nip, .tuck, .two_dup, .two_drop, .sub, .equal, .not_equal, .less, .greater, .zero_equal, .zero_less, .bit_or, .bit_xor, .bit_complement, .negate, .one_plus, .one_minus, .cells, .cell_plus, .two_star, .two_slash, .lshift, .rshift, .q_do_loop, .plus_loop, .leave, .index_2, .local_frame_cells, .local_cell_store, .local_cell_fetch, .local_frame, .local_store, .local_fetch, .local_address, .literal, .index, .do_loop, .loop, .fetch, .add, .mul, .bit_and, .store, .add_store, .call, .call_colon, .variable_address, .value_fetch, .variable_fetch, .variable_store, .variable_add_store, .exit => .direct,
        .compile_call, .builtin, .float_literal, .execution_token, .store_value, .add_value, .call_builtin, .print_string, .counted_string, .abort_string, .string_literal, .to_r, .from_r, .r_fetch, .cfetch, .cstore, .f_add, .f_sub, .f_mul, .f_div, .f_dup, .f_drop, .f_swap, .f_over => .slow,
        .does, .local_execute, .positive_do, .unsigned_positive_do, .negative_do, .unsigned_negative_do, .inclusive_negative_do, .unsigned_inclusive_negative_do, .for_loop, .memory_up_do, .memory_down_do, .negative_loop, .next_loop, .execute => .control,
    };
}

pub fn run(self: *forth.State, saved: *forth.State.Running, entry_frames: usize) Error!Result {
    var boundary = Boundary{ .running = saved, .initial_start = saved.pc, .range_start = saved.pc, .entry_frames = entry_frames };
    if (@import("builtin").is_test) self.fast_loop_test_entries += 1;
    if (self.halted or !eligible(self, saved.*, boundary.range_start)) return handoff(self);
    const hot = runHot(self, &boundary);
    if (hot.failure != 0) return @errorCast(@errorFromInt(hot.failure));
    return hot.result;
}

// A small value, so the Windows ABI needs no result pointer on the hot path.
const HotResult = packed struct(u32) { failure: u16 = 0, result: Result = .complete };
inline fn failed(self: *forth.State, pc: usize, err: Error) HotResult {
    if (defs.debug_enabled) self.failed_pc = @intCast(pc);
    return .{ .failure = @intFromError(err) };
}
inline fn hotHandoff(self: *forth.State) HotResult {
    return .{ .result = handoff(self) };
}
inline fn finish(self: *forth.State, boundary: *Boundary, pc: usize, depth: usize, loop_depth: usize, result: HotResult) HotResult {
    self.data_depth = depth;
    self.loop_depth = loop_depth;
    boundary.running.pc = @intCast(pc);
    return result;
}
pub fn countedActive(self: *forth.State) bool {
    return defs.debug_enabled and (self.step_limit != 0 or self.tracing or self.profile != null or self.keep_counting or self.cell_watch_count != 0 or self.stepper != .off or @import("execution_control.zig").active(self));
}

// State PCs remain operation indices; only the hot dispatch uses byte addresses.
inline fn codeAddress(self: *forth.State, pc: usize) usize {
    return @intFromPtr(&self.code) + pc * @sizeOf(defs.Op);
}
inline fn codeIndex(self: *forth.State, address: usize) usize {
    return (address - @intFromPtr(&self.code)) / @sizeOf(defs.Op);
}

noinline fn runHot(self: *forth.State, boundary: *Boundary) align(64) HotResult {
    @setEvalBranchQuota(10_000);
    // An instruction address needs no separate code-base register at dispatch.
    var ip = codeAddress(self, boundary.running.pc);
    var range_start = codeAddress(self, boundary.range_start);
    var range_len = codeAddress(self, boundary.running.end_pc) - range_start;
    var stack = self.data_stack;
    var depth = self.data_depth;
    var loop_depth = self.loop_depth;
    dispatch: switch (next(ip)) {
        .variable_address => {
            const address = self.words[@intCast(operation(ip).*.value)].value;
            ip += @sizeOf(defs.Op);
            depth = push(stack, depth, address) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .value_fetch => {
            const address = self.words[@intCast(operation(ip).*.value)].value;
            ip += @sizeOf(defs.Op);
            const value = self.readCell(address) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = push(stack, depth, value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .variable_fetch => {
            const address = self.words[@intCast(operation(ip).*.value)].value;
            ip += @sizeOf(defs.Op);
            depth = push(stack, depth, address) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            ip += @sizeOf(defs.Op);
            depth -= 1;
            const value = self.readCell(address) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = push(stack, depth, value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .variable_store => {
            const address = self.words[@intCast(operation(ip).*.value)].value;
            ip += @sizeOf(defs.Op);
            depth = push(stack, depth, address) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            ip += @sizeOf(defs.Op);
            depth -= 1;
            const item = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = item.depth;
            self.writeCell(address, item.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .variable_add_store => {
            const address = self.words[@intCast(operation(ip).*.value)].value;
            ip += @sizeOf(defs.Op);
            depth = push(stack, depth, address) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            ip += @sizeOf(defs.Op);
            depth -= 1;
            const item = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = item.depth;
            const old = self.readCell(address) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            self.writeCell(address, old +% item.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .literal, .execution_token => {
            const value = operation(ip).*.value;
            ip += @sizeOf(defs.Op);
            depth = push(stack, depth, value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        inline .f_add, .f_sub, .f_mul, .f_div => |kind| {
            ip += @sizeOf(defs.Op);
            floatBinary(self, kind) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        inline .f_dup, .f_drop, .f_swap, .f_over => |kind| {
            ip += @sizeOf(defs.Op);
            @call(.always_inline, forth.State.fastPrimitive, .{ self, kind }) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .float_literal => {
            const value = operation(ip).*.value;
            ip += @sizeOf(defs.Op);
            @call(.always_inline, forth.State.fpush, .{ self, defs.bitsFloat(value) }) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        inline .to_r, .from_r, .r_fetch, .cfetch, .cstore => |kind| {
            ip += @sizeOf(defs.Op);
            self.data_depth = depth;
            const result = self.fastPrimitive(kind);
            depth = self.data_depth;
            result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .add_value => {
            const op = operation(ip).*;
            ip += @sizeOf(defs.Op);
            const id = self.wordId(op.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            const word = self.words[id];
            if (comptime defs.isExcludedBuiltin(.csv_quote)) {
                if (word.builtin == .csv_quote or word.builtin == .csv_separator) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.InvalidExecutionToken));
            }
            if (word.kind == .value) {
                const old = self.readCell(word.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                const value = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                depth = value.depth;
                self.writeCell(word.value, old +% value.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            } else {
                self.data_depth = depth;
                const result = self.addToValue(id);
                depth = self.data_depth;
                result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            }
            continue :dispatch (next(ip));
        },
        .store_value => {
            const op = operation(ip).*;
            ip += @sizeOf(defs.Op);
            const id = self.wordId(op.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            const word = self.words[id];
            if (comptime defs.isExcludedBuiltin(.csv_quote)) {
                if (word.builtin == .csv_quote or word.builtin == .csv_separator) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.InvalidExecutionToken));
            }
            switch (word.kind) {
                .fvalue, .two_value, .string_value => {
                    self.data_depth = depth;
                    const result = self.fastSlowOperation(op, boundary.running);
                    depth = self.data_depth;
                    result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                },
                else => {
                    const value = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                    depth = value.depth;
                    self.writeCell(word.value, value.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                },
            }
            continue :dispatch (next(ip));
        },
        .counted_string, .string_literal => {
            const op = operation(ip).*;
            ip += @sizeOf(defs.Op);
            self.data_depth = depth;
            const result = self.fastSlowOperation(op, boundary.running);
            depth = self.data_depth;
            result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .branch, .branch_zero => |kind| {
            const op = operation(ip).*;
            ip += @sizeOf(defs.Op);
            var take = kind == .branch;
            if (kind == .branch_zero) {
                const condition = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                depth = condition.depth;
                take = condition.value == 0;
            }
            if (take) ip = codeAddress(self, @as(u16, @intCast(op.value)));
            if (ip -% range_start >= range_len) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
            continue :dispatch (next(ip));
        },
        inline .dup, .drop, .swap, .over, .rot, .nip, .tuck, .two_dup, .two_drop => |kind| {
            ip += @sizeOf(defs.Op);
            const builtin = comptime defs.primitiveBuiltin(kind);
            if (comptime defs.isExcludedBuiltin(builtin)) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.InvalidExecutionToken));
            var data = Data{ .state = self, .data_stack = stack, .data_depth = depth };
            const result = @call(.always_inline, @import("words_stack.zig").execute, .{ &data, builtin });
            depth = data.data_depth;
            result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        inline .sub, .equal, .not_equal, .less, .greater, .zero_equal, .zero_less, .bit_or, .bit_xor, .bit_complement, .negate, .one_plus, .one_minus, .cells, .cell_plus, .two_star, .two_slash, .lshift, .rshift => |kind| {
            ip += @sizeOf(defs.Op);
            const builtin = comptime defs.primitiveBuiltin(kind);
            if (comptime defs.isExcludedBuiltin(builtin)) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.InvalidExecutionToken));
            var data = Data{ .state = self, .data_stack = stack, .data_depth = depth };
            const module = if (kind == .cells or kind == .cell_plus) @import("words_memory.zig") else @import("words_arithmetic.zig");
            const result = @call(.always_inline, module.execute, .{ &data, builtin });
            depth = data.data_depth;
            result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        inline .index, .index_2 => |kind| {
            ip += @sizeOf(defs.Op);
            if (kind == .index_2 and comptime defs.isExcludedBuiltin(.index_2)) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.InvalidExecutionToken));
            const offset: usize = if (kind == .index) 1 else 2;
            if (loop_depth < offset) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.LoopMismatch));
            depth = push(stack, depth, self.loop_stack[loop_depth - offset].index) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .do_loop, .q_do_loop => {
            const op = operation(ip).*;
            ip += @sizeOf(defs.Op);
            const first_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = first_pop.depth;
            const first = first_pop.value;
            const limit_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = limit_pop.depth;
            const limit = limit_pop.value;
            const exit_pc: u16 = @intCast(loops.target(op.value));
            const keep = op.value & loops.done_flag != 0;
            if (op.kind == .q_do_loop and first == limit and !keep) {
                ip = codeAddress(self, exit_pc);
                if (ip -% range_start >= range_len) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
                continue :dispatch (next(ip));
            }
            if (loop_depth == self.loop_stack.len) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.StackOverflow));
            self.loop_stack[loop_depth] = .{ .index = first, .limit = limit, .exit_pc = exit_pc, .leave_keeps_frame = keep };
            loop_depth += 1;
            if (op.kind == .q_do_loop and first == limit) {
                ip = codeAddress(self, exit_pc);
                if (ip -% range_start >= range_len) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
            }
            continue :dispatch (next(ip));
        },
        inline .loop, .plus_loop => |kind| {
            const op = operation(ip).*;
            if (loop_depth == 0) {
                ip += @sizeOf(defs.Op);
                return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.LoopMismatch));
            }
            const frame = &self.loop_stack[loop_depth - 1];
            if (frame.mode != .normal) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
            ip += @sizeOf(defs.Op);
            var step: Cell = 1;
            if (kind == .plus_loop) {
                const step_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                depth = step_pop.depth;
                step = step_pop.value;
            }
            const crossed = if (kind == .plus_loop) @import("integer_math.zig").loopCrossed(frame.index, frame.limit, step) else false;
            frame.index +%= step;
            const again = if (kind == .loop) frame.index != frame.limit else !crossed;
            if (again) {
                ip = codeAddress(self, @intCast(op.value));
                if (ip -% range_start >= range_len) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
            } else {
                loop_depth -= 1;
            }
            continue :dispatch (next(ip));
        },
        .leave => {
            if (loop_depth != 0 and self.loop_stack[loop_depth - 1].mode != .normal) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
            ip += @sizeOf(defs.Op);
            if (loop_depth == 0) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.LoopMismatch));
            const frame = self.loop_stack[loop_depth - 1];
            if (!frame.leave_keeps_frame) loop_depth -= 1;
            ip = codeAddress(self, frame.exit_pc);
            if (ip -% range_start >= range_len) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
            continue :dispatch (next(ip));
        },
        .local_frame_cells => {
            const operand = operation(ip).*.value;
            ip += @sizeOf(defs.Op);
            if (boundary.running.locals_frame == 0) {
                const size: usize = @intCast((operand >> 16) & 0xffff);
                if (self.sizes.localsEnd() - self.locals_top < size) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.ReturnStackOverflow));
                const prefix: usize = @intCast(operand >> 32);
                // With missing arguments the canonical frame is fully zeroed
                // before any store pops, including a failing store.
                const skip = if (depth >= prefix / map.cell_size) prefix else 0;
                const start: usize = @intCast(self.locals_top);
                const bytes = self.memory[start + skip .. start + size];
                // Keep the common tiny ranges out of an external memset call.
                switch (bytes.len) {
                    0 => {},
                    8 => @import("std").mem.writeInt(Cell, bytes[0..8], 0, .little),
                    16 => @memset(bytes[0..16], 0),
                    else => @memset(bytes, 0),
                }
                boundary.running.locals_frame = self.locals_top;
                self.locals_top += @intCast(size);
            }
            continue :dispatch (next(ip));
        },
        inline .local_cell_store, .local_cell_fetch => |kind| {
            const offset = operation(ip).*.value;
            ip += @sizeOf(defs.Op);
            if (boundary.running.locals_frame == 0) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.InvalidAddress));
            const address = boundary.running.locals_frame + offset;
            var data = Data{ .state = self, .data_stack = stack, .data_depth = depth };
            const result = if (kind == .local_cell_store)
                @import("local_variables.zig").storeCell(&data, address)
            else
                @import("local_variables.zig").fetchCell(&data, address);
            depth = data.data_depth;
            result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .local_frame => {
            const op = operation(ip).*;
            ip += @sizeOf(defs.Op);
            if (boundary.running.locals_frame == 0) {
                const id = self.wordId(op.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                const size = self.words[id].locals_size;
                if (self.sizes.localsEnd() - self.locals_top < size) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.ReturnStackOverflow));
                const start: usize = @intCast(self.locals_top);
                @memset(self.memory[start .. start + size], 0);
                boundary.running.locals_frame = self.locals_top;
                self.locals_top += size;
            }
            continue :dispatch (next(ip));
        },
        .local_store, .local_fetch, .local_address => |kind| {
            const op = operation(ip).*;
            ip += @sizeOf(defs.Op);
            if (boundary.running.locals_frame == 0) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.InvalidAddress));
            const address: Cell = @as(Cell, boundary.running.locals_frame) + (op.value & 0xffff_ffff);
            // Typed locals use the canonical checked accessors. Publish the
            // data depth before calling them and retain partial pops on error.
            if (op.value >> 32 != @backingInt(defs.LocalKind.cell)) {
                self.data_depth = depth;
                const local_kind: defs.LocalKind = @fromBackingInt(@intCast(op.value >> 32));
                // Addressed float locals and double locals are cheaper in the
                // canonical loop. Leave their first operation unconsumed.
                if (local_kind == .double or (kind == .local_address and local_kind == .float))
                    return finish(self, boundary, codeIndex(self, ip - @sizeOf(defs.Op)), depth, loop_depth, hotHandoff(self));
                const result = if (kind == .local_store)
                    self.storeLocal(address, local_kind)
                else if (kind == .local_fetch)
                    self.fetchLocal(address, local_kind)
                else
                    self.push(address);
                depth = self.data_depth;
                result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                continue :dispatch (next(ip));
            }
            var data = Data{ .state = self, .data_stack = stack, .data_depth = depth };
            const result = if (kind == .local_store)
                @import("local_variables.zig").storeCell(&data, address)
            else if (kind == .local_fetch)
                @import("local_variables.zig").fetchCell(&data, address)
            else
                data.push(address);
            depth = data.data_depth;
            result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .fetch => {
            ip += @sizeOf(defs.Op);
            const address_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = address_pop.depth;
            const address = address_pop.value;
            const value = self.readCell(address) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = push(stack, depth, value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .add => {
            ip += @sizeOf(defs.Op);
            const b_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = b_pop.depth;
            const b = b_pop.value;
            const a_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = a_pop.depth;
            const a = a_pop.value;
            depth = push(stack, depth, a +% b) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .mul => {
            ip += @sizeOf(defs.Op);
            const b_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = b_pop.depth;
            const b = b_pop.value;
            const a_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = a_pop.depth;
            const a = a_pop.value;
            depth = push(stack, depth, a *% b) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .bit_and => {
            ip += @sizeOf(defs.Op);
            const b_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = b_pop.depth;
            const b = b_pop.value;
            const a_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = a_pop.depth;
            const a = a_pop.value;
            depth = push(stack, depth, a & b) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .store => {
            ip += @sizeOf(defs.Op);
            const address_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = address_pop.depth;
            const address = address_pop.value;
            const value_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = value_pop.depth;
            const value = value_pop.value;
            self.writeCell(address, value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .add_store => {
            ip += @sizeOf(defs.Op);
            const address_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = address_pop.depth;
            const address = address_pop.value;
            const value_pop = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            depth = value_pop.depth;
            const value = value_pop.value;
            const old = self.readCell(address) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            self.writeCell(address, old +% value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            continue :dispatch (next(ip));
        },
        .call, .call_colon, .execute => {
            const op = operation(ip).*;
            ip += @sizeOf(defs.Op);
            if (op.kind == .call_colon and calls.isInline(op)) {
                if (calls.wordId(op.value) >= self.word_count) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.InvalidExecutionToken));
                if (self.call_depth + calls.depth(op.value) > self.frames.len) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.ReturnStackOverflow));
                continue :dispatch (next(ip));
            }
            var id: u16 = undefined;
            if (comptime @import("native_code.zig").available) {
                if (op.kind == .execute) boundary.native_allowed = false;
            }
            // Generic calls include resolved FORWARD operands. Keep their VM
            // dispatch in this loop rather than entering a tiny native target
            // and returning across the VM/native boundary on every iteration.
            const static_colon = if (comptime @import("native_code.zig").available) op.kind == .call_colon else {};
            if (op.kind == .execute) {
                const xt = pop(stack, depth) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                depth = xt.depth;
                id = self.synonymTarget(self.wordId(xt.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err)));
            } else id = self.wordId(op.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            var word = &self.words[id];
            if (op.kind == .call and word.kind == .deferred) {
                if (comptime @import("native_code.zig").available) {
                    boundary.native_allowed = false;
                }
                const action = self.readCell(word.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                const target: ?u16 = if (action < 0 or action >= self.word_count) null else self.synonymTarget(@intCast(action));
                if (target != null and self.words[target.?].kind == .colon) {
                    id = target.?;
                    word = &self.words[id];
                }
            }
            if (op.kind == .call_colon) @import("std").debug.assert(word.kind == .colon);
            if (op.kind == .call and (word.kind == .constant or word.kind == .array or ((word.kind == .variable or word.kind == .created) and !word.has_does))) {
                depth = push(stack, depth, word.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                continue :dispatch (next(ip));
            }
            if (op.kind == .call and word.kind == .value) {
                if (comptime defs.isExcludedBuiltin(.csv_quote)) {
                    if (id < self.builtin_count and (word.builtin == .csv_quote or word.builtin == .csv_separator)) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.InvalidExecutionToken));
                }
                const value = self.readCell(word.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                depth = push(stack, depth, value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                continue :dispatch (next(ip));
            }
            if (op.kind == .call and (word.kind == .fconstant or word.kind == .fvalue)) {
                if (comptime defs.isExcludedBuiltin(.csv_quote)) {
                    if (id < self.builtin_count and (word.builtin == .csv_quote or word.builtin == .csv_separator)) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), error.InvalidExecutionToken));
                }
                const value = if (word.kind == .fconstant) defs.bitsFloat(word.value) else self.readFloat(word.value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                self.fpush(value) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                continue :dispatch (next(ip));
            }
            if (word.kind != .colon) {
                if (comptime @import("native_code.zig").available) {
                    boundary.native_allowed = false;
                }
                boundary.running.pc = @intCast(codeIndex(self, ip));
                self.data_depth = depth;
                self.loop_depth = loop_depth;
                if (defs.debug_enabled) self.outer_pc = @intCast(codeIndex(self, ip));
                const native_blocked = if (comptime @import("native_code.zig").available) self.native_blocked else {};
                if (comptime @import("native_code.zig").available) {
                    self.native_blocked = true;
                }
                const result = self.wordInLoop(false, false, id, boundary.running);
                if (comptime @import("native_code.zig").available) {
                    self.native_blocked = native_blocked;
                }
                ip = codeAddress(self, boundary.running.pc);
                depth = self.data_depth;
                loop_depth = self.loop_depth;
                stack = self.data_stack;
                result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                boundary.range_start = if (boundary.running.defining_word) |wid| self.words[wid].code_start else boundary.initial_start;
                if (self.halted or countedActive(self) or !eligible(self, boundary.running.*, boundary.range_start)) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
                range_start = codeAddress(self, boundary.range_start);
                range_len = codeAddress(self, boundary.running.end_pc) - range_start;
                continue :dispatch (next(ip));
            }
            const entered = enterColon(self, boundary, id, codeIndex(self, ip)) catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            ip = codeAddress(self, entered.pc);
            if (comptime @import("native_code.zig").available) {
                if (self.native_published[id] and boundary.native_allowed and static_colon and @import("native_code.zig").lookup(self, id) != null and !self.in_counted and !countedActive(self))
                    return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, .{ .result = .resume_native });
            }
            if (!entered.eligible) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
            range_start = codeAddress(self, boundary.range_start);
            range_len = codeAddress(self, boundary.running.end_pc) - range_start;
            continue :dispatch (next(ip));
        },
        .exit => {
            ip += @sizeOf(defs.Op);
            const left = leaveColon(self, boundary, codeIndex(self, ip), depth, loop_depth);
            ip = codeAddress(self, left.pc);
            depth = left.depth;
            loop_depth = left.loop_depth;
            if (left.err) |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            if (left.result == .complete) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, .{});
            if (left.result == .handoff) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, .{ .result = .handoff });
            range_start = codeAddress(self, boundary.range_start);
            range_len = codeAddress(self, boundary.running.end_pc) - range_start;
            continue :dispatch (next(ip));
        },
        // Enumerate the remaining tags so dispatch is exhaustive over canonical ops.
        .compile_call, .builtin, .call_builtin, .print_string, .abort_string, .does, .local_execute, .positive_do, .unsigned_positive_do, .negative_do, .unsigned_negative_do, .inclusive_negative_do, .unsigned_inclusive_negative_do, .for_loop, .memory_up_do, .memory_down_do, .negative_loop, .next_loop => |kind| {
            if (classify(kind) != .slow) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
            const op = operation(ip).*;
            ip += @sizeOf(defs.Op);
            // A direct CATCH of a colon xt has no callback or dictionary mutation.
            const builtin: ?defs.Builtin = switch (op.kind) {
                .builtin => @fromBackingInt(@intCast(op.value)),
                .call_builtin => if (op.value >= 0 and op.value < self.builtin_count) self.words[@intCast(op.value)].builtin else null,
                else => null,
            };
            if (builtin != null and (builtin.? == .catch_word or builtin.? == .catch_nobt) and depth != 0 and self.call_depth < self.frames.len) {
                const xt = stack[depth - 1];
                if (xt >= 0 and xt < self.word_count and self.words[self.synonymTarget(@intCast(xt))].kind == .colon) {
                    var running = boundary.running.*;
                    running.pc = @intCast(codeIndex(self, ip));
                    self.data_depth = depth;
                    self.loop_depth = loop_depth;
                    if (defs.debug_enabled) self.outer_pc = running.pc;
                    const result = self.enterCatch(false, &running, builtin.? == .catch_nobt);
                    boundary.running.* = running;
                    ip = codeAddress(self, running.pc);
                    depth = self.data_depth;
                    _ = result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
                    if (comptime @import("native_code.zig").available) {
                        if (boundary.native_allowed and self.native_published[running.defining_word.?] and !self.no_native_code and !self.native_blocked and !self.in_counted and !countedActive(self))
                            return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, .{ .result = .resume_native });
                    }
                    boundary.range_start = self.words[running.defining_word.?].code_start;
                    if (!eligible(self, running, boundary.range_start)) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
                    range_start = codeAddress(self, boundary.range_start);
                    range_len = codeAddress(self, running.end_pc) - range_start;
                    continue :dispatch (next(ip));
                }
            }
            // Unclassified builtins can execute callbacks or change Running.
            // Keep the remainder of this VM run native-free in the prototype.
            if (comptime @import("native_code.zig").available) {
                if (builtin) |b| {
                    if (!@import("native_codegen.zig").allowedBuiltin(b)) boundary.native_allowed = false;
                }
            }
            boundary.running.pc = @intCast(codeIndex(self, ip));
            self.data_depth = depth;
            self.loop_depth = loop_depth;
            const result = self.fastSlowOperation(op, boundary.running);
            ip = codeAddress(self, boundary.running.pc);
            depth = self.data_depth;
            loop_depth = self.loop_depth;
            stack = self.data_stack;
            result catch |err| return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, failed(self, codeIndex(self, ip), err));
            boundary.range_start = if (boundary.running.defining_word) |id| self.words[id].code_start else boundary.initial_start;
            if (self.halted or countedActive(self) or !eligible(self, boundary.running.*, boundary.range_start)) return finish(self, boundary, codeIndex(self, ip), depth, loop_depth, hotHandoff(self));
            range_start = codeAddress(self, boundary.range_start);
            range_len = codeAddress(self, boundary.running.end_pc) - range_start;
            continue :dispatch (next(ip));
        },
    }
}
