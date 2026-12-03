//! Local variables: declarations, frames, and access.

const std = @import("std");
const defs = @import("defs.zig");
const forth = @import("../forth.zig");
const memory_map = @import("memory_map.zig");
const text_input = @import("text_input.zig");
const Cell = memory_map.Cell;
const Local = defs.Local;
const LocalKind = defs.LocalKind;
const OpKind = defs.OpKind;
const RuntimeError = defs.RuntimeError;
const State = forth.State;
const UCell = memory_map.UCell;
const asciiEqlIgnoreCase = text_input.asciiEqlIgnoreCase;
const cell_size = memory_map.cell_size;
const max_locals = memory_map.max_locals;
const max_name = memory_map.max_name;

pub fn findLocal(self: *State, name: []const u8) ?Local {
    var index = self.local_count;
    while (index > 0) {
        index -= 1;
        const local = self.locals[index];
        if (asciiEqlIgnoreCase(local.name[0..local.name_len], name)) return local;
    }
    return null;
}

pub fn localOperand(local: Local) Cell {
    return @as(Cell, local.offset) | (@as(Cell, @backingInt(local.kind)) << 32);
}

pub fn compileLocalReference(self: *State, local: Local) RuntimeError!void {
    const kind: OpKind = if (local.variable) .local_address else if (local.kind == .xt) .local_execute else .local_fetch;
    _ = try self.emit(.{ .kind = kind, .value = localOperand(local) });
}

pub fn addLocal(self: *State, name: []const u8, kind: LocalKind, variable: bool) RuntimeError!Local {
    if (self.local_count == max_locals) return error.InvalidDefinition;
    if (name.len == 0 or name.len > max_name) return error.NameTooLong;
    const size: u16 = if (kind == .double) 2 * cell_size else cell_size;
    var local = Local{ .name_len = @intCast(name.len), .kind = kind, .variable = variable, .offset = self.locals_frame_size };
    @memcpy(local.name[0..name.len], name);
    self.locals[self.local_count] = local;
    self.local_count += 1;
    self.locals_frame_size += size;
    return local;
}

/// Emits the frame setup and the stores that take initial values off the stacks.
/// `locals` is in the order the values are popped (top of stack first).
pub fn compileLocalInitialization(self: *State, locals: []const Local) RuntimeError!void {
    _ = try self.emit(.{ .kind = .local_frame, .value = self.current_word });
    for (locals) |local| _ = try self.emit(.{ .kind = .local_store, .value = localOperand(local) });
}

/// gforth's `{ ... }` and the standard `{: ... :}`: typed names take their values from
/// the stacks (the last name from the top), names after `|` start at zero, and
/// everything after `--` is a comment.
pub fn compileLocals(self: *State, closing: []const u8) RuntimeError!void {
    if (!self.compiling or !self.defining) return error.CompileOnly;
    var initialized: [max_locals]Local = undefined;
    var initialized_count: usize = 0;
    var uninitialized = false;
    var comment = false;
    const Flavor = struct { kind: LocalKind, variable: bool };
    var pending: ?Flavor = null;
    while (true) {
        const token = (try self.nextSourceToken()) orelse return error.InvalidDefinition;
        if (std.mem.eql(u8, token, closing)) break;
        if (comment) continue;
        if (std.mem.eql(u8, token, "--")) {
            comment = true;
            continue;
        }
        if (std.mem.eql(u8, token, "|")) {
            if (pending != null) return error.InvalidDefinition;
            uninitialized = true;
            continue;
        }
        const types = [_]struct { []const u8, LocalKind, bool }{
            .{ "W:", .cell, false },  .{ "W^", .cell, true },  .{ "D:", .double, false }, .{ "D^", .double, true },
            .{ "F:", .float, false }, .{ "F^", .float, true }, .{ "C:", .char, false },   .{ "C^", .char, true },
            .{ "XT:", .xt, false },   .{ "XT^", .xt, true },
        };
        const prefix = for (types) |entry| {
            if (!defs.float_enabled and entry[1] == .float) continue;
            if (asciiEqlIgnoreCase(token, entry[0])) break entry;
        } else null;
        if (prefix) |entry| {
            if (pending != null) return error.InvalidDefinition;
            pending = .{ .kind = entry[1], .variable = entry[2] };
            continue;
        }
        const flavor = pending orelse Flavor{ .kind = .cell, .variable = false };
        pending = null;
        const local = try self.addLocal(token, flavor.kind, flavor.variable);
        if (!uninitialized) {
            initialized[initialized_count] = local;
            initialized_count += 1;
        }
    }
    if (pending != null) return error.InvalidDefinition;
    std.mem.reverse(Local, initialized[0..initialized_count]);
    try self.compileLocalInitialization(initialized[0..initialized_count]);
}

/// The standard `LOCALS| a b |`: the first name takes the top of the stack.
pub fn compileAnsLocals(self: *State) RuntimeError!void {
    if (!self.compiling or !self.defining) return error.CompileOnly;
    var names: [max_locals]Local = undefined;
    var count: usize = 0;
    while (true) {
        const token = (try self.nextSourceToken()) orelse return error.InvalidDefinition;
        if (std.mem.eql(u8, token, "|")) break;
        names[count] = try self.addLocal(token, .cell, false);
        count += 1;
    }
    try self.compileLocalInitialization(names[0..count]);
}

pub fn storeLocal(self: *State, address: Cell, kind: LocalKind) RuntimeError!void {
    switch (kind) {
        .cell, .xt => try storeCell(self, address),
        .double => try self.writeDouble(address, try self.popDouble()),
        .float => try self.writeFloat(address, try self.fpop()),
        .char => self.memory[try self.memoryAddress(address, 1)] = @truncate(@as(UCell, @bitCast(try self.pop()))),
    }
}

pub fn fetchLocal(self: *State, address: Cell, kind: LocalKind) RuntimeError!void {
    switch (kind) {
        .cell, .xt => try fetchCell(self, address),
        .double => try self.pushDouble(try self.readDouble(address)),
        .float => try self.fpush(try self.readFloat(address)),
        .char => try self.push(self.memory[try self.memoryAddress(address, 1)]),
    }
}

// Shared cell kernels also accept a stack view with checked memory access.
pub inline fn storeCell(self: anytype, address: Cell) RuntimeError!void {
    try self.writeCell(address, try self.pop());
}
pub inline fn fetchCell(self: anytype, address: Cell) RuntimeError!void {
    try self.push(try self.readCell(address));
}

/// Derive runtime-only tags without adding/removing operations or changing PCs.
/// Only an immediately following, complete cell-store prefix may avoid zero fill.
pub fn specialize(self: *State, start: usize, end: usize) void {
    for (self.code[start..end], start..) |*op, pc| {
        if (op.kind == .local_frame and op.value >= 0 and op.value < self.word_count) {
            const size = self.words[@intCast(op.value)].locals_size;
            var prefix: Cell = 0;
            if (pc + 1 < end) {
                const first = defs.canonicalLocal(self.code[pc + 1]);
                if (first.kind == .local_store and first.value >> 32 == 0 and first.value < size and @mod(first.value, cell_size) == 0) {
                    var remaining = first.value + cell_size;
                    var next_pc = pc + 1;
                    while (remaining > 0 and next_pc < end) : (next_pc += 1) {
                        const store = defs.canonicalLocal(self.code[next_pc]);
                        if (store.kind != .local_store or store.value != remaining - cell_size) break;
                        remaining -= cell_size;
                    }
                    if (remaining == 0) prefix = first.value + cell_size;
                }
            }
            op.* = .{ .kind = .local_frame_cells, .value = op.value | (@as(Cell, size) << 16) | (prefix << 32) };
        } else if (op.kind == .local_store and op.value >> 32 == 0) {
            op.kind = .local_cell_store;
        } else if (op.kind == .local_fetch and op.value >> 32 == 0) {
            op.kind = .local_cell_fetch;
        }
    }
}
