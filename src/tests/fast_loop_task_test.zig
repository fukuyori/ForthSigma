const std = @import("std");
const forth = @import("../forth.zig");
const support = @import("support.zig");
const Pair = @import("fast_loop_support.zig").Pair;

test "S5 task completion cancellation permission error and main continuation" {
    try support.skipWithout(&.{.extension});
    const api = @import("../host_task_api.zig");
    for (0..3) |variant| {
        var oa = support.Output{};
        var ob = support.Output{};
        const source = try std.fmt.allocPrint(std.testing.allocator, "REQUIRE-EXTENSION ALSO EXTENSION VARIABLE S VARIABLE J VARIABLE V " ++
            ": ECHO ; : BUSY 2DROP BEGIN AGAIN ; : BAD TYPE ; " ++
            ": RUN TASK-SNAPSHOT THROW S ! S @ S\" {s}\" 0 0 TASK-I1 0 TASK-SUBMIT {s} " ++
            "S @ TASK-SNAPSHOT-RELEASE THROW 0 S ! 0 J ! 7 V ! BYE 9 V ! 65 EMIT ;", .{ if (variant == 0) "ECHO" else if (variant == 1) "BUSY" else "BAD", if (variant == 2) "NIP TASK-E-DENIED <> IF -77 THROW THEN" else if (variant == 0) "THROW J ! J @ -1 TASK-WAIT THROW DROP TASK-SUCCEEDED <> IF -77 THROW THEN J @ TASK-RELEASE THROW" else "THROW J ! J @ TASK-CANCEL THROW J @ -1 TASK-WAIT THROW DROP TASK-CANCELLED <> IF -77 THROW THEN J @ TASK-RELEASE THROW" });
        defer std.testing.allocator.free(source);
        var p = try Pair.init(&oa, &ob, source);
        defer p.deinit();
        // Public task handles have process-unique identities in the unused cells.
        // Exclude definition-time redefinition warnings from execution output.
        oa.len = 0;
        ob.len = 0;
        p.compare_unused_stack = false;
        var sa: api.Service = .{};
        var sb: api.Service = .{};
        defer sa.finish(.owner_exit) catch @panic("S5 task cleanup");
        defer sb.finish(.owner_exit) catch @panic("S5 task cleanup");
        p.a.writer.task_fn = api.execute;
        p.b.writer.task_fn = api.execute;
        p.a.writer.task_context = &sa;
        p.b.writer.task_context = &sb;
        try p.run(&oa, &ob, "RUN");
        try std.testing.expect(p.a.halted);
        try std.testing.expectEqual(@as(forth.Cell, 7), try p.a.readCell(p.a.words[try p.a.lookupOrFail("V")].value));
        try std.testing.expectEqual(@as(usize, 0), oa.len);
    }
}
