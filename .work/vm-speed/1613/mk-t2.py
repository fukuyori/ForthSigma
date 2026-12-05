# Make t1-tree: runHot's switch body becomes one function per OpKind, chained by tail calls.
import re,sys
from pathlib import Path
src=Path(sys.argv[1]);dst=Path(sys.argv[2])
s=src.read_text();L=s.split('\n')
h=next(i for i,l in enumerate(L) if l.startswith('noinline fn runHot'))
d=next(i for i in range(h,len(L)) if 'dispatch: switch (next(ip)) {' in L[i])
e=next(i for i in range(d,len(L)) if L[i]=='}')  # end of runHot
body=L[d+1:e-1]  # prongs, without the switch's closing brace
cont='return @call(.always_tail, tail_table[kindByte(ip)], .{ self, boundary, ip, stack.ptr, depth, loop_depth });'
out=[]
for l in body:
  l=l.replace('continue :dispatch (next(ip));',cont)
  l=re.sub(r'(?<![.\w])range_start\b','boundary.hot_start',l)
  l=re.sub(r'(?<![.\w])range_len\b','boundary.hot_len',l)
  out.append(l)
assert not any('continue :dispatch' in l for l in out)
gen='''
// Each operation kind runs in its own function and tail-calls the next one, so the
// dispatch state stays in argument registers and every handler is allocated alone.
const TailCc: @import("std").builtin.CallingConvention = if (@import("builtin").cpu.arch == .x86_64) .{ .x86_64_sysv = .{} } else .auto;
const Tail = *const fn (*forth.State, *Boundary, usize, [*]Cell, usize, usize) callconv(TailCc) HotResult;
const tail_table = table: {
    const kinds = @import("std").enums.values(defs.OpKind);
    // Indexed by the raw kind byte, so dispatch needs no mask to the enum's width.
    var table: [256]Tail = @splat(&tailInvalid);
    for (kinds) |kind| table[@intFromEnum(kind)] = tailHandler(kind);
    break :table table;
};
fn tailInvalid(_: *forth.State, _: *Boundary, _: usize, _: [*]Cell, _: usize, _: usize) callconv(TailCc) HotResult {
    @trap();
}
inline fn kindByte(address: usize) u8 {
    return @as(*const u8, @ptrFromInt(address + @offsetOf(defs.Op, "kind"))).*;
}
fn tailHandler(comptime this_kind: defs.OpKind) Tail {
    return struct {
        fn handle(self: *forth.State, boundary: *Boundary, ip_in: usize, stack_ptr: [*]Cell, depth_in: usize, loop_depth_in: usize) callconv(TailCc) HotResult {
            @setEvalBranchQuota(10_000);
            var ip = ip_in;
            var stack = stack_ptr[0..self.data_stack.len];
            var depth = depth_in;
            var loop_depth = loop_depth_in;
            _ = .{ &ip, &stack, &depth, &loop_depth };
            switch (this_kind) {
'''.split('\n')
gen+= ['        '+l if l else l for l in out]
gen+='''            }
        }
    }.handle;
}
fn runTail(self: *forth.State, boundary: *Boundary) HotResult {
    boundary.hot_start = codeAddress(self, boundary.range_start);
    boundary.hot_len = codeAddress(self, boundary.running.end_pc) - boundary.hot_start;
    const ip = codeAddress(self, boundary.running.pc);
    return tail_table[kindByte(ip)](self, boundary, ip, self.data_stack.ptr, self.data_depth, self.loop_depth);
}'''.split('\n')
L=L[:e+1]+gen+L[e+1:]
s='\n'.join(L)
s=s.replace('    const hot = runHot(self, &boundary);','    const hot = runTail(self, &boundary);')
s=s.replace('    entry_frames: usize,\n','    entry_frames: usize,\n    // The hot range as instruction addresses, for the tail-called handlers.\n    hot_start: usize = 0,\n    hot_len: usize = 0,\n',1)
assert 'runTail(self, &boundary)' in s and 'hot_start: usize = 0' in s
dst.write_text(s)
