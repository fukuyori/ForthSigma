const std = @import("std");
const forth = @import("../forth.zig");
const defs = @import("defs.zig");
extern fn sigma_ymfm_create(u32, u32, u32, u32) ?*anyopaque;
pub extern fn sigma_ymfm_model(*anyopaque) u32;
pub extern fn sigma_ymfm_rom(*anyopaque, [*]const u8) void;
extern fn sigma_ymfm_frame_bytes(*anyopaque) u32;
pub extern fn sigma_ymfm_input(*anyopaque, u64, u32, u32) c_int;
extern fn sigma_ymfm_destroy(*anyopaque) void;
extern fn sigma_ymfm_reset(*anyopaque) void;
pub extern fn sigma_ymfm_time(*anyopaque) u64;
pub extern fn sigma_ymfm_deadline(*anyopaque) u64;
pub extern fn sigma_ymfm_state(*anyopaque, *u8, *u8) void;
pub extern fn sigma_ymfm_bus(*anyopaque, u64, u32, u32, c_int, *u8) c_int;
pub extern fn sigma_ymfm_run(*anyopaque, [*]const u8, usize, u64, [*]u8, usize, *usize, *usize, *u64) c_int;
pub fn deinit(s: *forth.State) void {
    for (&s.ymfm_handles) |*p| {
        if (p.*) |v| sigma_ymfm_destroy(v);
        p.* = null;
    }
}
fn result(s: *forth.State, consumed: usize, values: []const forth.Cell, ior: forth.Cell) forth.RuntimeError!void {
    s.data_depth -= consumed;
    for (values) |v| try s.push(v);
    try s.push(ior);
}
fn range(s: *forth.State, address: forth.Cell, count: forth.Cell, size: u64) forth.RuntimeError!usize {
    const product = @mulWithOverflow(@as(u64, @intCast(count)), size);
    if (product[1] != 0 or product[0] > std.math.maxInt(usize)) return error.InvalidAddress;
    return s.memoryAddress(address, @intCast(product[0]));
}
pub fn execute(s: *forth.State, b: defs.Builtin) forth.RuntimeError!void {
    if (b == .snd_chip_ym2608) return s.push(2608);
    if (b == .snd_chip_ym2203) return s.push(2203);
    if (b == .snd_chip_s16le) return s.push(1);
    if (b == .snd_chip_parts32) return s.push(2);
    // The PCM family is denied by the same worker policy before dispatch.
    if (s.workerCancellation() != null) return error.InvalidExecutionToken;
    const depth: usize = switch (b) {
        .snd_chip_create => 5,
        .snd_chip_write, .snd_chip_input => 4,
        .snd_chip_read, .snd_chip_rom => 3,
        .snd_chip_run => 6,
        else => 1,
    };
    const outputs: usize = switch (b) {
        .snd_chip_create, .snd_chip_read, .snd_chip_time => 2,
        .snd_chip_state, .snd_chip_deadline => 3,
        .snd_chip_run => 4,
        else => 1,
    };
    try s.requireDepth(depth);
    if (s.data_depth - depth + outputs > s.data_stack.len) return error.StackOverflow;
    if (b == .snd_chip_create) {
        const model = try s.peek(4);
        const clock = try s.peek(3);
        const rate = try s.peek(2);
        const format = try s.peek(0);
        const channels = try s.peek(1);
        const valid = (model == 2203 and channels == 1 and (format == 1 or format == 2)) or
            (model == 2608 and ((channels == 2 and format == 1) or (channels == 1 and format == 2)));
        if (!valid or clock <= 0 or clock > 100000000 or rate <= 0 or rate > 100000000) return error.InvalidNumber;
        for (&s.ymfm_handles, 0..) |*slot, i| {
            if (slot.* == null) {
                slot.* = sigma_ymfm_create(@intCast(model), @intCast(clock), @intCast(rate), @intCast(try s.peek(0)));
                return result(s, depth, &.{if (slot.* != null) @intCast(i + 1) else 0}, if (slot.* != null) 0 else -265);
            }
        }
        return result(s, depth, &.{0}, -528);
    }
    var tick: forth.Cell = 0;
    var port: forth.Cell = 0;
    var value: forth.Cell = 0;
    var wa: usize = 0;
    var oa: usize = 0;
    var n: forth.Cell = 0;
    var cap: forth.Cell = 0;
    if (b == .snd_chip_write or b == .snd_chip_read or b == .snd_chip_input) {
        tick = try s.peek(1);
        port = try s.peek(2);
        if (b == .snd_chip_write or b == .snd_chip_input) value = try s.peek(3);
        if (tick < 0 or (b == .snd_chip_input and (port < 0 or port > 1)) or value < 0 or value > 255) return error.InvalidNumber;
    }
    if (b == .snd_chip_run) {
        n = try s.peek(4);
        tick = try s.peek(3);
        cap = try s.peek(1);
        if (n < 0 or cap < 0 or tick < 0) return error.InvalidNumber;
    }

    const id = try s.peek(0);
    const p = if (id > 0 and id <= s.ymfm_handles.len) s.ymfm_handles[@intCast(id - 1)] else null;
    if (p == null) return result(s, depth, switch (outputs) {
        2 => &.{0},
        3 => &.{ 0, 0 },
        4 => &.{ 0, 0, 0 },
        else => &.{},
    }, -521);
    const chip = p.?;
    const max_port: forth.Cell = if (sigma_ymfm_model(chip) == 2608) 3 else 1;
    if ((b == .snd_chip_write or b == .snd_chip_read) and (port < 0 or port > max_port)) return error.InvalidNumber;
    if (b == .snd_chip_rom) {
        if (sigma_ymfm_model(chip) != 2608 or try s.peek(1) != 8192) return error.InvalidNumber;
        const address = try s.memoryAddress(try s.peek(2), 8192);
        sigma_ymfm_rom(chip, s.memory[address..].ptr);
        return result(s, depth, &.{}, 0);
    }
    if (b == .snd_chip_run) {
        const frame_bytes = sigma_ymfm_frame_bytes(chip);
        wa = try range(s, try s.peek(5), n, 32);
        oa = try range(s, try s.peek(2), cap, frame_bytes);
        const wl: usize = @as(usize, @intCast(n)) * 32;
        const ol: usize = @as(usize, @intCast(cap)) * frame_bytes;
        if (wl != 0 and ol != 0 and wa < oa + ol and oa < wa + wl) return error.InvalidNumber;
        var prev: u64 = sigma_ymfm_time(chip);
        for (0..@intCast(n)) |i| {
            const e = s.memory[wa + i * 32 ..][0..32];
            const t = std.mem.readInt(u64, e[0..8], .little);
            if (t < prev or t > tick or std.mem.readInt(u64, e[8..16], .little) > 1 or std.mem.readInt(u64, e[16..24], .little) > (if (std.mem.readInt(u64, e[8..16], .little) == 1) @as(u64, 1) else @as(u64, @intCast(max_port))) or std.mem.readInt(u64, e[24..32], .little) > 255) return error.InvalidNumber;
            prev = t;
        }
    }
    switch (b) {
        .snd_chip_reset => {
            sigma_ymfm_reset(chip);
            return result(s, depth, &.{}, 0);
        },
        .snd_chip_destroy => {
            sigma_ymfm_destroy(chip);
            s.ymfm_handles[@intCast(id - 1)] = null;
            return result(s, depth, &.{}, 0);
        },
        .snd_chip_time => return result(s, depth, &.{@intCast(sigma_ymfm_time(chip))}, 0),
        .snd_chip_state => {
            var status: u8 = 0;
            var irq: u8 = 0;
            sigma_ymfm_state(chip, &status, &irq);
            return result(s, depth, &.{ status, if (irq != 0) -1 else 0 }, 0);
        },
        .snd_chip_deadline => {
            const d = sigma_ymfm_deadline(chip);
            // A timer started near the cell limit can expire beyond that limit.
            if (d != std.math.maxInt(u64) and d > std.math.maxInt(forth.Cell)) return result(s, depth, &.{ 0, 0 }, -265);
            return result(s, depth, &.{ if (d == std.math.maxInt(u64)) 0 else @intCast(d), if (d == std.math.maxInt(u64)) 0 else -1 }, 0);
        },
        .snd_chip_input => {
            const rc = sigma_ymfm_input(chip, @intCast(tick), @intCast(port), @intCast(value));
            if (rc == 1) return error.InvalidNumber;
            return result(s, depth, &.{}, if (rc == 2) -528 else 0);
        },
        .snd_chip_write, .snd_chip_read => {
            var v: u8 = 0;
            const rc = sigma_ymfm_bus(chip, @intCast(tick), @intCast(port), @intCast(value), @intFromBool(b == .snd_chip_read), &v);
            if (rc == 1) return error.InvalidNumber;
            return result(s, depth, if (b == .snd_chip_read) &.{v} else &.{}, if (rc == 2) -528 else 0);
        },
        .snd_chip_run => {
            var events: usize = 0;
            var frames: usize = 0;
            var reached: u64 = 0;
            if (sigma_ymfm_run(chip, s.memory[wa..].ptr, @intCast(n), @intCast(tick), s.memory[oa..].ptr, @intCast(cap), &events, &frames, &reached) != 0) return error.InvalidNumber;
            return result(s, depth, &.{ @intCast(events), @intCast(frames), @intCast(reached) }, 0);
        },
        else => unreachable,
    }
}
