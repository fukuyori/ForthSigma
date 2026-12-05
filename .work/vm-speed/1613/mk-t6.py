# Make t3-tree: like t2, but preserve_none (12 argument registers) carries the whole dispatch state,
# including the hot range and the jump table, so handlers have the remaining registers free.
import re,sys
from pathlib import Path
src=Path(sys.argv[1]);dst=Path(sys.argv[2])
s=src.read_text();L=s.split('\n')
h=next(i for i,l in enumerate(L) if l.startswith('noinline fn runHot'))
d=next(i for i in range(h,len(L)) if 'dispatch: switch (next(ip)) {' in L[i])
e=next(i for i in range(d,len(L)) if L[i]=='}')
body=L[d+1:e-1]
cont='return @call(.always_tail, tableOf(table)[kindByte(ip)], .{ self, ip, depth, stack.ptr, stack.len, loop_depth, boundary, range_start, range_len, table });'
out=[l.replace('continue :dispatch (next(ip));',cont) for l in body]
assert not any('continue :dispatch' in l for l in out)
gen='''
// Each operation kind runs in its own function and tail-calls the next one. The
// dispatch state travels in argument registers, so every handler is allocated alone
// and a change to one handler cannot move another one's registers.
const TailCc: @import("std").builtin.CallingConvention = switch (@import("builtin").cpu.arch) {
    .x86_64 => .{ .x86_64_preserve_none = .{} },
    .aarch64 => .{ .aarch64_preserve_none = .{} },
    else => .auto,
};
const Tail = *const fn (*forth.State, usize, usize, [*]Cell, usize, usize, *Boundary, usize, usize, *const anyopaque) callconv(TailCc) HotResult;
const TailTable = [256]Tail;
const tail_table: TailTable = table: {
    const kinds = @import("std").enums.values(defs.OpKind);
    // Indexed by the raw kind byte, so dispatch needs no mask to the enum's width.
    var table: TailTable = @splat(&tailInvalid);
    for (kinds) |kind| table[@intFromEnum(kind)] = tailHandler(kind);
    break :table table;
};
fn tailInvalid(_: *forth.State, _: usize, _: usize, _: [*]Cell, _: usize, _: usize, _: *Boundary, _: usize, _: usize, _: *const anyopaque) callconv(TailCc) HotResult {
    @trap();
}
// The table passes as an opaque pointer, since its own type names the handler type.
inline fn tableOf(table: *const anyopaque) *const TailTable {
    return @ptrCast(@alignCast(table));
}
inline fn kindByte(address: usize) u8 {
    return @as(*const u8, @ptrFromInt(address + @offsetOf(defs.Op, "kind"))).*;
}
fn tailHandler(comptime this_kind: defs.OpKind) Tail {
    return struct {
        fn handle(self: *forth.State, ip_in: usize, depth_in: usize, stack_ptr: [*]Cell, stack_len: usize, loop_depth_in: usize, boundary: *Boundary, range_start_in: usize, range_len_in: usize, table: *const anyopaque) callconv(TailCc) HotResult {
            @setEvalBranchQuota(10_000);
            var ip = ip_in;
            var stack = stack_ptr[0..stack_len];
            var depth = depth_in;
            var loop_depth = loop_depth_in;
            var range_start = range_start_in;
            var range_len = range_len_in;
            _ = .{ &ip, &stack, &depth, &loop_depth, &range_start, &range_len, table };
            switch (this_kind) {
'''.split('\n')
gen+=['        '+l if l else l for l in out]
gen+='''            }
        }
    }.handle;
}
fn runTail(self: *forth.State, boundary: *Boundary) HotResult {
    const range_start = codeAddress(self, boundary.range_start);
    const range_len = codeAddress(self, boundary.running.end_pc) - range_start;
    const ip = codeAddress(self, boundary.running.pc);
    return tail_table[kindByte(ip)](self, ip, self.data_depth, self.data_stack.ptr, self.data_stack.len, self.loop_depth, boundary, range_start, range_len, &tail_table);
}'''.split('\n')
L=L[:e+1]+gen+L[e+1:]
s='\n'.join(L).replace('    const hot = runHot(self, &boundary);','    const hot = if (comptime use_tail) runTail(self, &boundary) else runHot(self, &boundary);')
assert 'runTail(self, &boundary)' in s
s=s.replace('// Each operation kind runs in its own function','// Only LLVM lowers these tail calls; other backends keep the switch loop.\nconst use_tail = @import("builtin").zig_backend == .stage2_llvm;\n// Each operation kind runs in its own function',1)
dst.write_text(s)
