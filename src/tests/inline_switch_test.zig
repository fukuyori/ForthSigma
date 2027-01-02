//! INLINE-OFF and INLINE-ON: whether calls are compiled as the operations of the word (tque 4738).
const std = @import("std");
const defs = @import("../core/defs.zig");
const forth = @import("../forth.zig");
const inline_calls = @import("../core/inline_calls.zig");
const support = @import("support.zig");
const Output = support.Output;
const t = std.testing;

fn guards(m: *forth.State, name: []const u8) !usize {
    const word = m.words[try m.lookupOrFail(name)];
    var count: usize = 0;
    for (m.code[word.code_start..word.code_end]) |op| count += @intFromBool(inline_calls.isInline(op));
    return count;
}
fn length(m: *forth.State, name: []const u8) !usize {
    const word = m.words[try m.lookupOrFail(name)];
    return word.code_end - word.code_start;
}

test "INLINE-OFF keeps the calls of the definitions after it, INLINE-ON ends it" {
    if (!defs.extension_enabled) return error.SkipZigTest;
    var output = Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    try m.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : SMALL 1+ ;");
    try m.interpretLine(": BEFORE SMALL 5 MIN 0<> ;");
    try m.interpretLine("INLINE-OFF : WITHOUT SMALL 5 MIN 0<> ; : SHORT 2 + ;");
    try m.interpretLine("INLINE-ON : AFTER SMALL 5 MIN 0<> ; : LATER SHORT ;");
    const all: usize = if (defs.expand_builtins) 3 else 1;
    try t.expectEqual(all, try guards(m, "BEFORE"));
    try t.expectEqual(@as(usize, 0), try guards(m, "WITHOUT"));
    try t.expectEqual(all, try guards(m, "AFTER"));
    // A definition compiled with it off is copied into a later caller like any other.
    try t.expectEqual(@as(usize, 1), try guards(m, "LATER"));
    // SMALL, the number, MIN, 0<> and the exit.
    try t.expectEqual(@as(usize, 5), try length(m, "WITHOUT"));
    try t.expect(try length(m, "BEFORE") > 5);
    try m.interpretLine("3 BEFORE 3 WITHOUT 3 AFTER 9 WITHOUT -1 WITHOUT 1 LATER");
    try support.expectStack(m, &.{ -1, -1, -1, -1, 0, 3 });
}

test "INLINE-OFF stays after an error, and is not in an image" {
    if (!defs.extension_enabled) return error.SkipZigTest;
    try support.skipWithout(&.{.image});
    var output = Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    try m.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : SMALL 1+ ; INLINE-OFF");
    try t.expectError(error.StackUnderflow, m.interpretLine("DROP"));
    try m.interpretLine(": WITHOUT SMALL 5 MIN ;");
    try t.expectEqual(@as(usize, 0), try guards(m, "WITHOUT"));

    const image = try t.allocator.alloc(u8, forth.State.imageCapacity(.small));
    defer t.allocator.free(image);
    const saved = image[0..try m.encodeImage(image)];
    const restored = try support.createMachine(&output);
    defer support.destroyMachine(restored);
    try restored.restoreImage(saved);
    // What was compiled as calls stays calls; new definitions are compiled as at the start.
    try t.expectEqual(@as(usize, 0), try guards(restored, "WITHOUT"));
    try t.expectEqual(@as(usize, 4), try length(restored, "WITHOUT"));
    try restored.interpretLine(": AFTER SMALL ; 3 WITHOUT 9 WITHOUT 1 AFTER");
    try t.expectEqual(@as(usize, 1), try guards(restored, "AFTER"));
    try support.expectStack(restored, &.{ 4, 5, 2 });
}
