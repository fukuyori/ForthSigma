const Op = extern struct { value: i64, kind: u8, pad: [7]u8 = @splat(0) };
const State = struct { loops: [16]i64 = undefined, result: i64 = 0 };
const Handler = *const fn (*State, [*]const Op, [*]i64, usize, usize, usize) callconv(.c) void;
const table = [_]Handler{ opLit, opAdd, opLoop, opHalt };
inline fn next(s: *State, ip: [*]const Op, st: [*]i64, d: usize, len: usize, ld: usize) void {
    return @call(.always_tail, table[ip[0].kind], .{ s, ip, st, d, len, ld });
}
fn opLit(s: *State, ip: [*]const Op, st: [*]i64, d: usize, len: usize, ld: usize) callconv(.c) void {
    if (d == len) { @branchHint(.cold); s.result = -1; return; }
    st[d] = ip[0].value;
    return next(s, ip + 1, st, d + 1, len, ld);
}
fn opAdd(s: *State, ip: [*]const Op, st: [*]i64, d: usize, len: usize, ld: usize) callconv(.c) void {
    if (d < 2) { @branchHint(.cold); s.result = -2; return; }
    st[d - 2] +%= st[d - 1];
    return next(s, ip + 1, st, d - 1, len, ld);
}
fn opLoop(s: *State, ip: [*]const Op, st: [*]i64, d: usize, len: usize, ld: usize) callconv(.c) void {
    s.loops[ld - 1] -= 1;
    if (s.loops[ld - 1] != 0) return next(s, ip - @as(usize, @intCast(ip[0].value)), st, d, len, ld);
    return next(s, ip + 1, st, d, len, ld - 1);
}
fn opHalt(s: *State, ip: [*]const Op, st: [*]i64, d: usize, len: usize, ld: usize) callconv(.c) void {
    _ = ip; _ = len; _ = ld;
    s.result = st[d - 1];
}
export fn run(s: *State, code: [*]const Op, st: [*]i64, len: usize) i64 {
    s.loops[0] = 1000;
    table[code[0].kind](s, code, st, 0, len, 1);
    return s.result;
}
