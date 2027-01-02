//! Built-in words compiled as several operations of the fast loop (4736, 4739).
const std = @import("std");
const defs = @import("../core/defs.zig");
const forth = @import("../forth.zig");
const inline_calls = @import("../core/inline_calls.zig");
const support = @import("support.zig");
const Output = support.Output;
const t = std.testing;

const source = ": RUN 3 0<> 4 0> 5 6 <= 5 6 >= -7 ABS 0 ?DUP 8 ?DUP 1 2 MIN 1 2 MAX -1 1 U< 1 2 3 -ROT ; : SMALL 0<> ; : USER SMALL ; : CHOOSE IF 1 MIN ELSE 2 MAX THEN ;";
const results = [_]forth.Cell{ -1, -1, -1, 0, 7, 0, 8, 8, 1, 2, 0, 3, 1, 2 };

fn start() !void {
    if (!defs.expand_builtins) return error.SkipZigTest;
}
fn saveImage(m: *forth.State) ![]u8 {
    const image = try t.allocator.alloc(u8, forth.State.imageCapacity(.small));
    errdefer t.allocator.free(image);
    return image[0..try m.encodeImage(image)];
}
fn freeImage(image: []u8) void {
    t.allocator.free(image.ptr[0..forth.State.imageCapacity(.small)]);
}
fn expansions(m: *forth.State, name: []const u8) !usize {
    const word = m.words[try m.lookupOrFail(name)];
    var count: usize = 0;
    for (m.code[word.code_start..word.code_end]) |op| count += @intFromBool(inline_calls.isBuiltin(m, op));
    return count;
}

test "expanded words give the results of the words, in images too" {
    try start();
    try support.skipWithout(&.{ .image, .tools });
    var output = Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    try m.interpretLine(source);
    try t.expectEqual(@as(usize, 11), try expansions(m, "RUN"));
    try m.interpretLine("RUN");
    try support.expectStack(m, &results);
    m.data_depth = 0;
    const image = try saveImage(m);
    defer freeImage(image);

    const restored = try support.createMachine(&output);
    defer support.destroyMachine(restored);
    try restored.restoreImage(image);
    try t.expectEqual(@as(usize, 11), try expansions(restored, "RUN"));
    try t.expectEqual(@as(usize, 1), try expansions(restored, "USER"));
    try restored.interpretLine("RUN");
    try support.expectStack(restored, &results);
    restored.data_depth = 0;
    const again = try saveImage(restored);
    defer freeImage(again);
    try t.expectEqual(image.len, again.len);

    const added = try support.createMachine(&output);
    defer support.destroyMachine(added);
    try added.interpretLine("1 CONSTANT OLD : BEFORE OLD 0<> IF 5 THEN ;");
    try added.appendImage(m);
    try added.interpretLine("BEFORE RUN 9 USER 7 TRUE CHOOSE 1 FALSE CHOOSE");
    try support.expectStack(added, &(.{5} ++ results ++ .{ -1, 1, 2 }));
}

test "SEE shows the words, and no THEN of their own" {
    try start();
    try support.skipWithout(&.{.tools});
    var output = Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    try m.interpretLine(source);
    output.len = 0;
    try m.interpretLine(support.see("SEE CHOOSE"));
    try t.expect(std.mem.indexOf(u8, output.written(), "IF 1 MIN ELSE 2 MAX THEN") != null);
    try t.expectEqual(@as(usize, 1), std.mem.count(u8, output.written(), "THEN"));
}

test "an expanded word needs no room for a call" {
    try start();
    var output = Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    try m.interpretLine(": DEEP 1 0<> ;");
    const word = m.words[try m.lookupOrFail("DEEP")];
    const guard = m.code[word.code_start + 1];
    try t.expect(inline_calls.isBuiltin(m, guard));
    try t.expectEqual(@as(u16, 0), inline_calls.depth(guard.value));
}
