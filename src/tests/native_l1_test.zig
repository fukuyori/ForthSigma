const std = @import("std");
const t = std.testing;
const native = @import("../core/native_code.zig");
const forth = @import("../forth.zig");
const support = @import("support.zig");
const Pair = @import("native_code_support.zig").Pair;
const options = @import("build_options");
const words = [_][]const u8{ "7", "DUP", "DROP", "SWAP", "OVER", "ROT", "NIP", "TUCK", "2DUP", "2DROP", "+", "-", "*", "=", "<>", "<", ">", "0=", "0<", "AND", "OR", "XOR", "INVERT", "NEGATE", "1+", "1-", "CELLS", "CELL+", "2*", "2/", "LSHIFT", "RSHIFT" };

test "native L1 every direct body executes with separate L0 and L1 proof" {
    if (comptime !native.available) return error.SkipZigTest;
    for ([_]bool{ true, false }) |force_l0| {
        for (words, 0..) |word, index| {
            var oa: support.Output = .{};
            var ob: support.Output = .{};
            const p = try Pair.init(&oa, &ob, "");
            defer p.deinit();
            p.a.native_force_l0 = force_l0;
            var buffer: [96]u8 = undefined;
            const source = try std.fmt.bufPrint(&buffer, ": RUN {s} ;", .{word});
            for ([_]*forth.State{ p.a, p.b }) |m| {
                try m.interpretLine(source);
                try m.push(-3);
                try m.push(64);
                try m.push(1);
            }
            try p.run(&oa, &ob, "RUN");
            const unit = native.lookup(p.a, p.a.lookup("RUN").?).?;
            const direct = options.native_code == .l1 and !force_l0;
            try t.expectEqual(if (direct) @import("../core/native_types.zig").Level.l1 else .l0, unit.code.level);
            if (comptime options.native_code_proof) {
                var total: u64 = 0;
                for (p.a.native_proof.l1) |n| total += n;
                try t.expectEqual(@as(u64, if (direct) 1 else 0), total);
                if (direct) {
                    var path: [128]u8 = undefined;
                    const name = try std.fmt.bufPrint(&path, ".work/1563/stage7-l1-{d}.bin", .{index});
                    try std.Io.Dir.cwd().writeFile(std.Io.Threaded.global_single_threaded.io(), .{ .sub_path = name, .data = unit.code.memory.?[0..unit.code.code_len] });
                    std.debug.print("L1 body {d} {s}: l1=1 serial={d} bytes={d}\n", .{ index, word, unit.code.serial, unit.code.code_len });
                }
            }
        }
    }
}
