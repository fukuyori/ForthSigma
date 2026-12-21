const forth = @import("../forth.zig");
const defs = @import("defs.zig");
extern fn sigma_ymfm_create(u32, u32, u32) ?*anyopaque;
extern fn sigma_ymfm_destroy(*anyopaque) void;
extern fn sigma_ymfm_reset(*anyopaque) void;
pub extern fn sigma_ymfm_batch(*anyopaque, [*]const u8, usize, u64, [*]u8, usize, *usize) c_int;
pub extern fn sigma_ymfm_status(*anyopaque, u64, *u8, *u8) c_int;
pub fn deinit(s: *forth.State) void {
    for (&s.ymfm_handles) |*p| {
        if (p.*) |v| sigma_ymfm_destroy(v);
        p.* = null;
    }
}
pub fn execute(s: *forth.State, b: defs.Builtin) forth.RuntimeError!void {
    if (b == .snd_ymfm_create) {
        try s.requireDepth(3);
        const model = try s.peek(2);
        const clock = try s.peek(1);
        const rate = try s.peek(0);
        if (model != 2203 or clock <= 0 or clock > 100000000 or rate <= 0 or rate > 100000000) return error.InvalidNumber;
        for (&s.ymfm_handles, 0..) |*p, i| {
            if (p.* == null) {
                const v = sigma_ymfm_create(@intCast(model), @intCast(clock), @intCast(rate)) orelse return error.InvalidNumber;
                p.* = v;
                s.data_depth -= 3;
                try s.push(@intCast(i + 1));
                return;
            }
        }
        return error.InvalidNumber;
    }
    const depth: usize = switch (b) {
        .snd_ymfm_batch => 6,
        .snd_ymfm_status => 2,
        else => 1,
    };
    try s.requireDepth(depth);
    const id = try s.peek(depth - 1);
    if (id < 1 or id > s.ymfm_handles.len) return error.InvalidNumber;
    const p = s.ymfm_handles[@intCast(id - 1)] orelse return error.InvalidNumber;
    switch (b) {
        .snd_ymfm_destroy => {
            sigma_ymfm_destroy(p);
            s.ymfm_handles[@intCast(id - 1)] = null;
            s.data_depth -= 1;
        },
        .snd_ymfm_reset => {
            sigma_ymfm_reset(p);
            s.data_depth -= 1;
        },
        .snd_ymfm_status => {
            const time = try s.peek(0);
            if (time < 0) return error.InvalidNumber;
            var status: u8 = 0;
            var irq: u8 = 0;
            if (sigma_ymfm_status(p, @intCast(time), &status, &irq) != 0) return error.InvalidNumber;
            s.data_depth -= 2;
            try s.push(status);
            try s.push(irq);
        },
        .snd_ymfm_batch => {
            const n = try s.peek(3);
            const end = try s.peek(2);
            const cap = try s.peek(0);
            if (n < 0 or n > 0x7fffffff or cap < 0 or cap > 0x7fffffff or end < 0) return error.InvalidNumber;
            const wa = try s.memoryAddress(try s.peek(4), @as(usize, @intCast(n)) * 24);
            const oa = try s.memoryAddress(try s.peek(1), @as(usize, @intCast(cap)) * 2);
            if (wa < oa + @as(usize, @intCast(cap)) * 2 and oa < wa + @as(usize, @intCast(n)) * 24) return error.InvalidNumber;
            var written: usize = 0;
            const status = sigma_ymfm_batch(p, s.memory[wa..].ptr, @intCast(n), @intCast(end), s.memory[oa..].ptr, @intCast(cap), &written);
            if (status != 0) return error.InvalidNumber;
            s.data_depth -= 6;
            try s.push(@intCast(written));
            try s.push(status);
        },
        else => unreachable,
    }
}
