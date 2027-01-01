const std = @import("std");
const t = std.testing;
const support = @import("support.zig");
const api = @import("../host_task_api.zig");
const forth = @import("../forth.zig");

test "public Forth task lifecycle copies, short retry, nonconsuming and stale IDs" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("public test cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION TASK-SUCCEEDED TASK-E-SHORT");
    try support.expectStack(machine, &.{ 3, -307 });
    try t.expect(!service.initialized);
    machine.data_depth = 0;
    try machine.interpretLine(": ECHO ; CREATE OUT 32 ALLOT TASK-SNAPSHOT THROW CONSTANT SNAP");
    try t.expect(service.initialized);
    try machine.interpretLine("SNAP S\" ECHO\" S\" abc\" TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB");
    try machine.interpretLine("JOB -1 TASK-WAIT THROW DROP");
    try support.expectStack(machine, &.{3});
    machine.data_depth = 0;
    try machine.interpretLine("JOB OUT 0 TASK-RESULT");
    try support.expectStack(machine, &.{ 3, 3, -307 });
    machine.data_depth = 0;
    try machine.interpretLine("JOB OUT 32 TASK-RESULT");
    try support.expectStack(machine, &.{ 3, 3, 0 });
    machine.data_depth = 0;
    service.jobs.notification_failed.store(true, .release);
    try machine.interpretLine("JOB OUT 32 TASK-RESULT JOB TASK-CANCEL JOB TASK-RELEASE JOB TASK-STATE SNAP TASK-SNAPSHOT-RELEASE SNAP TASK-SNAPSHOT-RELEASE");
    try support.expectStack(machine, &.{ 3, 3, 0, 0, 0, 0, 0, 0, 0, -300, 0, -300 });
}

test "public submission rejects missing and forbidden entries before acceptance" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : BAD TYPE ; TASK-SNAPSHOT THROW CONSTANT SNAP");
    try machine.interpretLine("SNAP S\" MISSING\" 0 0 TASK-I1 0 TASK-SUBMIT SNAP S\" BAD\" 0 0 TASK-I1 0 TASK-SUBMIT");
    try support.expectStack(machine, &.{ 0, -303, 0, -304 });
    try t.expectEqual(@as(usize, 0), service.host.ledger.count());
    machine.data_depth = 0;
    try machine.interpretLine("MARKER M M SNAP S\" BAD\" 0 0 TASK-I1 0 TASK-SUBMIT");
    try support.expectStack(machine, &.{ 0, -302 });
}

test "public argument THROW preserves inputs and does not initialize host" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION");
    try machine.push(0);
    try machine.push(0);
    try machine.push(-1);
    try t.expectError(error.Thrown, api.execute(&service, machine, .task_result));
    try support.expectStack(machine, &.{ 0, 0, -1 });
    try t.expectEqual(@as(forth.Cell, -24), machine.throw_code);
    machine.data_depth = 0;
    try machine.push(0);
    try machine.push(std.math.maxInt(forth.Cell));
    try machine.push(1);
    try t.expectError(error.InvalidAddress, api.execute(&service, machine, .task_result));
    try support.expectStack(machine, &.{ 0, std.math.maxInt(forth.Cell), 1 });
    machine.data_depth = 0;
    inline for (.{ .task_snapshot_release, .task_submit, .task_state, .task_cancel, .task_wait, .task_result, .task_diagnostic, .task_release, .task_wait_many }) |word| {
        try t.expectError(error.StackUnderflow, @import("../core/words_task.zig").execute(machine, word));
    }
    machine.data_depth = machine.data_stack.len;
    try t.expectError(error.StackOverflow, @import("../core/words_task.zig").execute(machine, .task_snapshot));
    machine.data_depth = 0;
    try t.expect(!service.initialized);
}

test "public handles are process unique and bound to the source VM" {
    try support.skipWithout(&.{.extension});
    var out1: support.Output = .{};
    var out2: support.Output = .{};
    const one = try support.createMachine(&out1);
    defer support.destroyMachine(one);
    const two = try support.createMachine(&out2);
    defer support.destroyMachine(two);
    var first: api.Service = .{};
    defer first.finish(.owner_exit) catch @panic("cleanup");
    var second: api.Service = .{};
    defer second.finish(.owner_exit) catch @panic("cleanup");
    try api.execute(&first, one, .task_snapshot);
    const id = one.data_stack[0];
    try two.push(id);
    try api.execute(&second, two, .task_snapshot_release);
    try support.expectStack(two, &.{-300});
    two.data_depth = 0;
    try api.execute(&second, two, .task_snapshot);
    try t.expect(id != two.data_stack[0]);
    two.data_depth = 0;
    try two.push(id);
    try api.execute(&first, two, .task_snapshot_release);
    try support.expectStack(two, &.{-300});
}

test "public many wait returns duplicate clock events in index order and timeout together" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION CREATE TARGETS 4 , 0 , 0 , 0 , 71 , 4 , 0 , 0 , 0 , 72 , CREATE EVENTS 64 ALLOT TARGETS 2 EVENTS 1 0 TASK-WAIT-MANY");
    try support.expectStack(machine, &.{ 2, 0, -307 });
    try t.expect(!service.initialized);
    machine.data_depth = 0;
    try machine.interpretLine("TARGETS 2 EVENTS 2 0 TASK-WAIT-MANY");
    try support.expectStack(machine, &.{ 2, 1, 0 });
    machine.data_depth = 0;
    try machine.interpretLine("EVENTS @ EVENTS CELL+ @ EVENTS 2 CELLS + @ EVENTS 4 CELLS + @ EVENTS 5 CELLS + @");
    try support.expectStack(machine, &.{ 0, 71, 1024, 1, 72 });
}

test "public failed ABI has nonconsuming diagnostics and no successful result" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : BAD DEPTH ; CREATE OUT 128 ALLOT TASK-SNAPSHOT THROW CONSTANT SNAP SNAP S\" BAD\" 0 0 TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB -1 TASK-WAIT THROW DROP");
    try support.expectStack(machine, &.{4});
    machine.data_depth = 0;
    try machine.interpretLine("JOB 0 OUT 0 TASK-DIAGNOSTIC");
    try t.expect(machine.data_stack[0] > 0);
    try t.expectEqual(@as(forth.Cell, -308), machine.data_stack[1]);
    try t.expectEqual(@as(forth.Cell, -307), machine.data_stack[2]);
    machine.data_depth = 0;
    try machine.interpretLine("JOB 0 OUT 128 TASK-DIAGNOSTIC THROW DROP DROP JOB 0 OUT 128 TASK-DIAGNOSTIC THROW DROP DROP JOB OUT 128 TASK-RESULT");
    try support.expectStack(machine, &.{ 0, 4, 0 });
}

test "public cancellation and release retain resources until worker handback" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : FOREVER BEGIN AGAIN ; CREATE OUT 1 ALLOT TASK-SNAPSHOT THROW CONSTANT SNAP SNAP S\" FOREVER\" 0 0 TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB OUT 1 TASK-RESULT");
    try support.expectStack(machine, &.{ 0, 0, -306 });
    machine.data_depth = 0;
    try machine.interpretLine("JOB 3 OUT 1 TASK-DIAGNOSTIC");
    try support.expectStack(machine, &.{ 0, 0, -306 });
    machine.data_depth = 0;
    try machine.interpretLine("JOB TASK-CANCEL THROW JOB -1 TASK-WAIT THROW DROP");
    try support.expectStack(machine, &.{5});
    machine.data_depth = 0;
    try machine.interpretLine("JOB OUT 1 TASK-RESULT JOB TASK-RELEASE THROW SNAP TASK-SNAPSHOT-RELEASE THROW");
    try support.expectStack(machine, &.{ 0, 5, 0 });
    for (0..10_000_000) |_| {
        try service.poll();
        if (service.host.ledger.count() == 0) break;
        std.atomic.spinLoopHint();
    } else return error.Timeout;
    try t.expectEqual(@as(usize, 0), service.host.ledger.count());
}

test "public limits, busy capture, unavailable capability and exhausted identities" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try api.execute(&service, machine, .task_snapshot);
    machine.data_depth = 0;
    try api.execute(&service, machine, .task_snapshot);
    machine.data_depth = 0;
    try api.execute(&service, machine, .task_snapshot);
    machine.data_depth = 0;
    try api.execute(&service, machine, .task_snapshot);
    try support.expectStack(machine, &.{ 0, -301 });
    // Drop one captured external reference, then test a parser transaction.
    machine.data_depth = 0;
    try machine.push(service.snapshots[0].?.id);
    try api.execute(&service, machine, .task_snapshot_release);
    machine.data_depth = 0;
    machine.defining = true;
    try api.execute(&service, machine, .task_snapshot);
    machine.defining = false;
    try support.expectStack(machine, &.{ 0, -309 });
    machine.data_depth = 0;
    const saved_limit = service.manager.max_image_bytes;
    service.manager.max_image_bytes = 0;
    try api.execute(&service, machine, .task_snapshot);
    service.manager.max_image_bytes = saved_limit;
    try support.expectStack(machine, &.{ 0, -305 });
    machine.data_depth = 0;
    machine.task_structure_epoch = std.math.maxInt(u64);
    try api.execute(&service, machine, .task_snapshot);
    try support.expectStack(machine, &.{ 0, -310 });
    var ids: api.Identities = .{ .serial = .init(std.math.maxInt(i64) - 1) };
    try t.expectEqual(@as(u64, std.math.maxInt(i64)), try ids.take());
    try t.expectError(error.IdentityExhausted, ids.take());
}

test "public task operations reject the worker thread and missing host" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    var worker: @import("../core/task_context.zig").WorkerScope = .{};
    worker.enter();
    try api.execute(&service, machine, .task_snapshot);
    worker.leave();
    try support.expectStack(machine, &.{ 0, -304 });
    try t.expect(!service.initialized);
    machine.data_depth = 0;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION");
    try t.expectError(error.HostUnavailable, machine.interpretLine("TASK-SNAPSHOT"));
    try support.expectStack(machine, &.{});
}

test "public many wait preserves inputs on Ctrl-C equivalent and combines IO reasons" {
    try support.skipWithout(&.{ .extension, .files });
    const Fake = struct {
        var interrupt = true;
        var failure = false;
        fn check(_: forth.Cell, _: bool) forth.Cell {
            return 0;
        }
        fn attach(_: forth.Cell, _: bool) forth.RuntimeError!void {}
        fn probe(_: forth.Cell, writing: bool) forth.RuntimeError!@import("../core/task_wait.zig").State {
            if (interrupt) return error.UserInterrupt;
            if (failure and !writing) return .{ .reason = .failure, .detail = -521 };
            return .{ .reason = if (writing) .writable else .readable };
        }
        fn interest(_: forth.Cell, _: bool) ?@import("../host_wake.zig").Wake.Interest {
            return null;
        }
        const ops: api.IoOps = .{ .check = check, .attach = attach, .probe = probe, .interest = interest };
    };
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{ .io = &Fake.ops };
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION CREATE T 2 , 123 , 3 , 0 , 42 , CREATE E 32 ALLOT T 1 E 1 -1");
    const before = machine.data_depth;
    Fake.interrupt = true;
    Fake.failure = false;
    try t.expectError(error.UserInterrupt, api.execute(&service, machine, .task_wait_many));
    try t.expectEqual(before, machine.data_depth);
    try t.expect(!service.waiting);
    Fake.interrupt = false;
    try api.execute(&service, machine, .task_wait_many);
    try support.expectStack(machine, &.{ 1, 0, 0 });
    machine.data_depth = 0;
    try machine.interpretLine("E 2 CELLS + @");
    try support.expectStack(machine, &.{6});
    machine.data_depth = 0;
    Fake.failure = true;
    try machine.interpretLine("T 1 E 1 0 TASK-WAIT-MANY THROW 2DROP E 2 CELLS + @ E 3 CELLS + @");
    try support.expectStack(machine, &.{ 20, -521 });
    Fake.failure = false;
}

test "public host errors retain fixed outputs; capability absence does not register" {
    try support.skipWithout(&.{.extension});
    const Failure = struct {
        fn now(_: ?*anyopaque) @import("../core/runtime_base.zig").Error!i128 {
            return error.HostFailed;
        }
    };
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION CREATE T 5 , 0 , 0 , 0 , 0 , CREATE E 32 ALLOT T 1 E 1 0 TASK-WAIT-MANY");
    try support.expectStack(machine, &.{ 0, 0, -311 });
    try t.expect(!service.initialized);
    machine.data_depth = 0;
    try api.execute(&service, machine, .task_snapshot);
    machine.data_depth = 0;
    const saved = service.jobs.clock;
    service.jobs.clock = .{ .context = null, .now_fn = Failure.now };
    try machine.push(0);
    try api.execute(&service, machine, .task_state);
    service.jobs.clock = saved;
    try support.expectStack(machine, &.{ 0, 0, 0, 0, -312 });
    machine.data_depth = 0;
    service.jobs.clock = .{ .context = null, .now_fn = Failure.now };
    try machine.push(0);
    try machine.push(0);
    try api.execute(&service, machine, .task_wait);
    service.jobs.clock = saved;
    try support.expectStack(machine, &.{ 0, 8, -312 });
}

test "public old snapshot values survive ordinary writes and REPL recovery" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION VARIABLE V 7 V ! : VALUE-RESULT 2DROP V 8 ; CREATE OUT 8 ALLOT TASK-SNAPSHOT THROW CONSTANT SNAP 9 V ! SNAP S\" VALUE-RESULT\" 0 0 TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB -1 TASK-WAIT THROW 2DROP");
    machine.report(error.Aborted);
    machine.report(error.Quit);
    try machine.interpretLine("JOB OUT 8 TASK-RESULT THROW 2DROP OUT @");
    try support.expectStack(machine, &.{7});
}

test "public allocation failure distinguishes exhausted budget from allocator failure" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    var failing = t.FailingAllocator.init(t.allocator, .{ .fail_index = 0 });
    service.allocations.backing = failing.allocator();
    try api.execute(&service, machine, .task_snapshot);
    try support.expectStack(machine, &.{ 0, -257 });
    try t.expectEqual(@as(usize, 0), service.manager.live_versions.load(.acquire));
    machine.data_depth = 0;
    service.allocations.limit = 0;
    try api.execute(&service, machine, .task_snapshot);
    try support.expectStack(machine, &.{ 0, -305 });
    try t.expectEqual(@as(usize, 0), service.allocations.used.load(.acquire));
}

test "public diagnostic adapters preserve queue expiry and stop codes without changing terminal state" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : BAD DEPTH ; CREATE OUT 128 ALLOT TASK-SNAPSHOT THROW CONSTANT SNAP SNAP S\" BAD\" 0 0 TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB -1 TASK-WAIT THROW 2DROP");
    const task = service.tasks[0].?;
    // Inject host-owned sealed metadata only after physical worker handback.
    // Real queue-expiry/stop transitions are covered by queue/schedule tests.
    task.job.terminal.?.reason = .queue_expired;
    try machine.interpretLine("JOB 0 OUT 128 TASK-DIAGNOSTIC THROW");
    try t.expectEqual(@as(forth.Cell, -313), try machine.pop());
    _ = try machine.pop();
    const now = try service.jobs.clock.now();
    try service.host.requestCancel(task.handle, service.owner, now);
    for (&service.host.entries) |*slot| if (slot.*) |*entry| {
        entry.stop.?.stop_exceeded = true;
    };
    try machine.interpretLine("JOB 3 OUT 128 TASK-DIAGNOSTIC THROW");
    try t.expectEqual(@as(forth.Cell, -314), try machine.pop());
    _ = try machine.pop();
    try machine.interpretLine("JOB TASK-STATE THROW 2DROP DROP");
    try support.expectStack(machine, &.{4});
}

test "public VM execution exception is a diagnostic, not a failed state query" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : BAD 1 0 / ; CREATE OUT 128 ALLOT TASK-SNAPSHOT THROW CONSTANT SNAP SNAP S\" BAD\" 0 0 TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB -1 TASK-WAIT THROW 2DROP JOB 0 OUT 128 TASK-DIAGNOSTIC THROW");
    try t.expectEqual(@as(forth.Cell, -10), try machine.pop());
    _ = try machine.pop();
    try machine.interpretLine("JOB TASK-STATE THROW 2DROP DROP");
    try support.expectStack(machine, &.{4});
}

test "public worker VM partition counts State and every Storage allocation" {
    try t.expect(api.vmBytes(.small) <= 76 * 1024 * 1024);
    var sizes = forth.Sizes.small;
    sizes.m = 64 * 1024 * 1024;
    try t.expect(api.vmBytes(sizes) > 76 * 1024 * 1024);
}

test "the worker keeps the main sizes when they fit, and else gets 16 or 24 MiB" {
    const mib = 1024 * 1024;
    var sizes = forth.Sizes.small;
    for ([_]usize{ 1, 16, 32, 33 }) |m| {
        sizes.m = m * mib;
        try t.expectEqual(sizes, api.workerSizes(sizes, 30 * mib, 4 * mib));
    }
    for ([_]usize{ 40, 64, 256, 1023 }) |m| {
        sizes.m = m * mib;
        var expected = sizes;
        expected.m = 16 * mib;
        try t.expectEqual(expected, api.workerSizes(sizes, 1 * mib, 1 * mib));
        // The largest input still fits after the dictionary.
        try t.expectEqual(expected, api.workerSizes(sizes, 14 * mib - 16, 14 * mib));
        expected.m = 24 * mib;
        try t.expectEqual(expected, api.workerSizes(sizes, 14 * mib - 8, 14 * mib));
        // Heap objects need the room too.
        try t.expectEqual(expected, api.workerSizes(sizes, 1 * mib, 16 * mib + 1));
        // No size holds this dictionary.
        try t.expectEqual(sizes, api.workerSizes(sizes, 23 * mib, 23 * mib));
    }
    // Stacks that are too large by themselves are refused as before.
    sizes.m = 2 * mib;
    sizes.return_stack = 64 * mib;
    try t.expectEqual(sizes, api.workerSizes(sizes, 1 * mib, 1 * mib));
}

test "a task of a program with a large memory runs in a smaller worker, heap included" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    var sizes = forth.Sizes.small;
    sizes.m = 40 * 1024 * 1024;
    const machine = try support.createMachineWith(&output, sizes);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION 100 ALLOCATE THROW DROP 64 ALLOCATE THROW ACONSTANT H 65 H 60 + C! AVARIABLE P H 60 + P ! CREATE D 66 C, CREATE OUT 32 ALLOT");
    try machine.interpretLine(": ENTRY {: a u -- :} a C@ 1+ a C! H 60 + C@ a 1+ C! P @ C@ a 2 + C! D C@ a 3 + C! a 4 ;");
    try machine.interpretLine("TASK-SNAPSHOT THROW CONSTANT SNAP SNAP S\" ENTRY\" S\" abcdef\" TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB");
    try t.expectEqual(@as(usize, 16 * 1024 * 1024), service.snapshots[0].?.value.sizes.m);
    try t.expectEqual(sizes, machine.sizes);
    try machine.interpretLine("JOB -1 TASK-WAIT THROW DROP JOB OUT 32 TASK-RESULT THROW");
    try support.expectStack(machine, &.{ 3, 4, 3 });
    machine.data_depth = 0;
    try machine.interpretLine("OUT C@ OUT 1+ C@ OUT 2 + C@ OUT 3 + C@ H 60 + C@");
    try support.expectStack(machine, &.{ 98, 65, 65, 66, 65 });
}

test "three versions of a large dictionary fit beside their worker; above 16 MiB one is refused" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    var sizes = forth.Sizes.small;
    sizes.m = 40 * 1024 * 1024;
    const machine = try support.createMachineWith(&output, sizes);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION CREATE BIG 15000000 ALLOT 77 BIG 14999999 + C! CREATE OUT 32 ALLOT");
    try machine.interpretLine(": ENTRY DROP BIG 14999999 + C@ OVER C! 1 ; TASK-SNAPSHOT THROW CONSTANT SNAP");
    try t.expectEqual(@as(usize, 24 * 1024 * 1024), service.snapshots[0].?.value.sizes.m);
    try machine.interpretLine("SNAP S\" ENTRY\" S\" abcdef\" TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB -1 TASK-WAIT THROW DROP JOB OUT 32 TASK-RESULT THROW OUT C@");
    try support.expectStack(machine, &.{ 3, 1, 3, 77 });
    machine.data_depth = 0;
    // The first task is not released, and the last one runs with three versions alive.
    try machine.interpretLine("78 BIG 14999999 + C! TASK-SNAPSHOT THROW DROP TASK-SNAPSHOT THROW CONSTANT LAST");
    try machine.interpretLine("LAST S\" ENTRY\" S\" abcdef\" TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB3 JOB3 -1 TASK-WAIT THROW DROP JOB3 OUT 32 TASK-RESULT THROW OUT C@");
    try support.expectStack(machine, &.{ 3, 1, 3, 78 });
    machine.data_depth = 0;
    try machine.interpretLine("SNAP TASK-SNAPSHOT-RELEASE THROW 2000000 ALLOT TASK-SNAPSHOT");
    try support.expectStack(machine, &.{ 0, -305 });
}

// Exercise the public wait and its real task_paint adapter without an OS window.
// I/O probe publishes after registration, so close/completion occur while waiting.
test "public paint many validates arguments, backend, lifetime and simultaneous events" {
    try support.skipWithout(&.{.extension});
    const options = @import("build_options");
    const window = @import("../host_window.zig");
    const paint = &@import("../host_paint.zig").source;
    const Fake = struct {
        var shown: u64 = 0;
        var closing = false;
        fn check(_: forth.Cell, _: bool) forth.Cell {
            return 0;
        }
        fn attach(_: forth.Cell, _: bool) forth.RuntimeError!void {}
        fn probe(_: forth.Cell, _: bool) forth.RuntimeError!@import("../core/task_wait.zig").State {
            @import("../host_paint.zig").source.publish(true, !closing, shown, shown);
            return .{ .reason = .readable };
        }
        fn interest(_: forth.Cell, _: bool) ?@import("../host_wake.zig").Wake.Interest {
            return null;
        }
        const ops: api.IoOps = .{ .check = check, .attach = attach, .probe = probe, .interest = interest };
    };
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{ .io = &Fake.ops };
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION CREATE T 5 , 0 , 1 , 0 , 91 , CREATE E 96 ALLOT");
    try machine.interpretLine("1 T 3 CELLS + ! : INVALID T 1 E 1 0 TASK-WAIT-MANY ; ' INVALID CATCH");
    try support.expectStack(machine, &.{-24});
    try t.expect(!service.initialized);
    machine.data_depth = 0;
    try machine.interpretLine("0 T 3 CELLS + ! 1 T CELL+ ! T 1 E 1 0 TASK-WAIT-MANY");
    try support.expectStack(machine, &.{ 0, 0, -300 });
    machine.data_depth = 0;
    try machine.interpretLine("0 T CELL+ ! T 1 E 1 0 TASK-WAIT-MANY");
    try support.expectStack(machine, &.{ 0, 0, -311 });
    if (!options.graphics or !window.available) return;
    machine.data_depth = 0;
    try machine.interpretLine("REQUIRE-GRAPHICS ALSO GRAPHICS 2 GFX-AUTO-DISPLAY!");
    // This synthetic test has no OS window or backend publisher. Restore its
    // invented frame numbers before the subsequent real-window smoke runs.
    const saved_paint = paint.*;
    defer paint.* = saved_paint;
    const number = paint.shown + 1;
    // No native window, explicit Tk, and AUTO selecting Tk all reject registration.
    paint.publish(true, false, number - 1, number - 1);
    try machine.interpretLine("T 1 E 1 0 TASK-WAIT-MANY");
    try support.expectStack(machine, &.{ 0, 0, -311 });
    paint.publish(true, true, number, number - 1);
    for ([_][]const u8{ "DISPLAY-TK", "DISPLAY-AUTO 3 GFX-AUTO-DISPLAY!" }) |select| {
        machine.data_depth = 0;
        try machine.interpretLine(select);
        try machine.interpretLine("T 1 E 1 0 TASK-WAIT-MANY");
        try support.expectStack(machine, &.{ 0, 0, -311 });
    }
    machine.data_depth = 0;
    try machine.interpretLine("DISPLAY-AUTO 2 GFX-AUTO-DISPLAY!");
    // 0, a future number, and the previous lifetime's number are invalid targets.
    for ([_]u64{ 0, number + 1, number - 1 }) |invalid| {
        try machine.push(@bitCast(invalid));
        try machine.interpretLine("T 2 CELLS + ! T 1 E 1 0 TASK-WAIT-MANY");
        try support.expectStack(machine, &.{ 0, 0, -300 });
        machine.data_depth = 0;
    }
    try machine.push(@intCast(number));
    try machine.interpretLine("T 2 CELLS + ! T 1 E 1 0 TASK-WAIT-MANY");
    try support.expectStack(machine, &.{ 0, 1, 0 }); // pending, zero call timeout
    machine.data_depth = 0;
    paint.publish(true, true, number, number);
    try machine.interpretLine("T 1 E 1 0 TASK-WAIT-MANY THROW 2DROP E 2 CELLS + @");
    try support.expectStack(machine, &.{2048}); // already achieved
    if (!options.files) return;
    // I/O is index 0 so its probe publishes before paint index 1 is probed.
    machine.data_depth = 0;
    try machine.interpretLine("ALIGN CREATE MANY 2 , 1 , 1 , 0 , 90 , 5 , 0 , 0 , 0 , 91 , 4 , 0 , 0 , 0 , 92 ,");
    try machine.push(@intCast(number));
    try machine.interpretLine("MANY 7 CELLS + !");
    Fake.shown = number;
    for ([_]bool{ false, true }) |closing| {
        paint.publish(true, true, number, number - 1);
        Fake.closing = closing;
        try machine.interpretLine("MANY 3 E 3 0 TASK-WAIT-MANY THROW DROP E 2 CELLS + @ E 6 CELLS + @ E 10 CELLS + @");
        try support.expectStack(machine, &.{ 3, 2, if (closing) 512 else 2048, 1024 });
        machine.data_depth = 0;
    }
}

const paint_smoke_env = struct {
    extern "c" fn getenv([*:0]const u8) ?[*:0]const u8;
};
test "public paint real native window wait (opt in)" {
    try support.skipWithout(&.{ .extension, .graphics });
    const window = @import("../host_window.zig");
    if (!window.available or @import("builtin").os.tag == .macos or paint_smoke_env.getenv("FORTHZ_PAINT_SMOKE") == null) return error.SkipZigTest;
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var wake = try @import("../host_wake.zig").Wake.init();
    defer wake.deinit() catch unreachable;
    const paint = &@import("../host_paint.zig").source;
    paint.bind(wake.operations());
    defer paint.bind(null);
    var service: api.Service = .{ .common_wake = &wake };
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    machine.writer.window_state_fn = window.windowState;
    window.close();
    defer window.close();
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION REQUIRE-GRAPHICS ALSO GRAPHICS DISPLAY-AUTO 2 GFX-AUTO-DISPLAY! ALIGN CREATE T 5 , 0 , 0 , 0 , 77 , CREATE E 32 ALLOT");
    const pixels = [_]u32{ 0xff0000, 0x00ff00, 0x0000ff, 0xffffff };
    try window.show(null, &pixels, 2, 2, .{}, .{ 128, 128 });
    try machine.interpretLine("GFX-WINDOW-FRAMES DROP T 2 CELLS + ! T 1 E 1 5000 TASK-WAIT-MANY");
    try support.expectStack(machine, &.{ 1, 0, 0 });
    machine.data_depth = 0;
    try machine.interpretLine("E 2 CELLS + @");
    try support.expectStack(machine, &.{2048});
    machine.data_depth = 0;
    try machine.interpretLine("T 1 E 1 0 TASK-WAIT-MANY THROW 2DROP E 2 CELLS + @");
    try support.expectStack(machine, &.{2048});
}

test "terminal wait releases snapshot version slot before another capture" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : ECHO ; TASK-SNAPSHOT THROW CONSTANT A TASK-SNAPSHOT THROW CONSTANT B TASK-SNAPSHOT THROW CONSTANT C");
    try machine.interpretLine("A S\" ECHO\" 0 0 TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB -1 TASK-WAIT THROW 2DROP A TASK-SNAPSHOT-RELEASE THROW TASK-SNAPSHOT THROW DROP");
    try support.expectStack(machine, &.{});
}

test "issue 9 public submission accepts local and loop entries and returns updated state" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : ISSUE-LOCAL { inputaddr inputlen -- resultaddr resultlen } inputaddr inputlen ; : ISSUE-LOOP 2 0 DO LOOP ; CREATE STATE 4 ALLOT : UPDATE-STATE { src len } src STATE len MOVE len 0 DO STATE I + DUP C@ I + SWAP C! LOOP STATE len ; CREATE OUT 32 ALLOT TASK-SNAPSHOT THROW CONSTANT SNAP");
    for ([_]struct { name: []const u8, expected: []const u8 }{
        .{ .name = "ISSUE-LOCAL", .expected = "abcd" },
        .{ .name = "ISSUE-LOOP", .expected = "abcd" },
        .{ .name = "UPDATE-STATE", .expected = "aceg" },
    }) |case| {
        var buffer: [256]u8 = undefined;
        const source = try std.fmt.bufPrint(&buffer, "SNAP S\" {s}\" S\" abcd\" TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB -1 TASK-WAIT THROW", .{case.name});
        try machine.interpretLine(source);
        try support.expectStack(machine, &.{ 3, 0 });
        machine.data_depth = 0;
        try machine.interpretLine("JOB OUT 32 TASK-RESULT THROW");
        try support.expectStack(machine, &.{ 4, 3 });
        const address: usize = @intCast(machine.words[machine.lookup("OUT").?].value);
        try t.expectEqualStrings(case.expected, machine.memory[address..][0..4]);
        machine.data_depth = 0;
        try machine.interpretLine("JOB TASK-RELEASE THROW");
    }
    try machine.interpretLine("SNAP TASK-SNAPSHOT-RELEASE THROW");
}

test "public EXIT with a live loop frame still fails the result ABI" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : LIVE 2 0 DO EXIT LOOP ; CREATE OUT 256 ALLOT TASK-SNAPSHOT THROW CONSTANT SNAP SNAP S\" LIVE\" 0 0 TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB -1 TASK-WAIT THROW");
    try support.expectStack(machine, &.{ 4, 0 });
    machine.data_depth = 0;
    try machine.interpretLine("JOB 0 OUT 256 TASK-DIAGNOSTIC THROW");
    try t.expect(machine.data_stack[0] > 0);
    try t.expectEqual(@as(forth.Cell, -308), machine.data_stack[1]);
    machine.data_depth = 0;
    try machine.interpretLine("JOB TASK-RELEASE THROW SNAP TASK-SNAPSHOT-RELEASE THROW");
}

test "public loop locals and return stack overflow fail with runtime diagnostics" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION : LEAK 1 0 DO EXIT LOOP ; : LOOP-OVER BEGIN LEAK AGAIN ; : RETURN-OVER BEGIN 1 >R AGAIN ; : LOCAL-OVER { | x } RECURSE ; CREATE OUT 256 ALLOT");
    // A large, valid local frame makes local storage exhaust before call depth.
    machine.words[machine.lookup("LOCAL-OVER").?].locals_size = 32768;
    try machine.interpretLine("TASK-SNAPSHOT THROW CONSTANT SNAP");
    for ([_]struct { name: []const u8, expected: forth.RuntimeError }{
        .{ .name = "LOOP-OVER", .expected = error.StackOverflow },
        .{ .name = "LOCAL-OVER", .expected = error.ReturnStackOverflow },
        .{ .name = "RETURN-OVER", .expected = error.ReturnStackOverflow },
    }) |case| {
        var buffer: [256]u8 = undefined;
        try machine.interpretLine(try std.fmt.bufPrint(&buffer, "SNAP S\" {s}\" 0 0 TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB -1 TASK-WAIT THROW", .{case.name}));
        try support.expectStack(machine, &.{ 4, 0 });
        machine.data_depth = 0;
        try machine.interpretLine("JOB 0 OUT 256 TASK-DIAGNOSTIC THROW");
        try t.expect(machine.data_stack[0] > 0);
        try t.expectEqual(machine.throwCodeOf(case.expected), machine.data_stack[1]);
        machine.data_depth = 0;
        try machine.interpretLine("JOB TASK-RELEASE THROW");
    }
    try machine.interpretLine("SNAP TASK-SNAPSHOT-RELEASE THROW");
}

fn expectDenied(machine: *forth.State, expected: []const u8) !void {
    machine.data_depth = 0;
    try machine.interpretLine("OUT 1024 TASK-DENIED");
    try t.expectEqual(@as(usize, 2), machine.data_depth);
    try t.expectEqual(@as(forth.Cell, 0), machine.data_stack[1]);
    const needed: usize = @intCast(machine.data_stack[0]);
    machine.data_depth = 0;
    try machine.interpretLine("OUT");
    const at: usize = @intCast(try machine.pop());
    try t.expectEqualStrings(expected, machine.memory[at..][0..needed]);
}

test "public TASK-DENIED preserves and replaces saved admission refusal text" {
    try support.skipWithout(&.{.extension});
    var output: support.Output = .{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var service: api.Service = .{};
    defer service.finish(.owner_exit) catch @panic("cleanup");
    machine.writer.task_fn = api.execute;
    machine.writer.task_context = &service;
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION CREATE OUT 1024 ALLOT OUT 0 TASK-DENIED");
    try support.expectStack(machine, &.{ 0, 0 });
    // Sibling queries initialize the host, even with an empty response.
    try t.expect(service.initialized);
    machine.data_depth = 0;
    try machine.interpretLine(": HELPER EXECUTE ; : ENTRY HELPER ; : DIRECT EXECUTE ; 7 VALUE V : USE-V V ; : LOCAL { W^ x } x ; : XTLOCAL { XT: x } x ; : SELF TASK-DENIED ; : GOOD ; : THROUGH-V USE-V ; DEFER D : USE-D D ; : MAKER CREATE DOES> 1 ; MAKER CHILD : USE-CHILD CHILD ; : ORDER V D ; :NONAME EXECUTE ; CONSTANT ANON : CALLANON [ ANON COMPILE, ] ; TASK-SNAPSHOT THROW CONSTANT SNAP");
    const cases = .{
        .{ "ENTRY", "HELPER: EXECUTE at 0 (reached from ENTRY)" },
        .{ "DIRECT", "DIRECT: EXECUTE at 0" },
        .{ "USE-V", "USE-V: V at 0" },
        .{ "LOCAL", "LOCAL: local_address at 2" },
        .{ "XTLOCAL", "XTLOCAL: local_store at 1" },
        .{ "V", "V: forbidden" },
        .{ "EXECUTE", "EXECUTE: forbidden" },
        .{ "THROUGH-V", "USE-V: V at 0 (reached from THROUGH-V)" },
        .{ "USE-D", "USE-D: D at 0" },
        .{ "USE-CHILD", "USE-CHILD: CHILD at 0" },
        .{ "ORDER", "ORDER: D at 1" },
        .{ "CALLANON", "(noname): EXECUTE at 0 (reached from CALLANON)" },
        .{ "SELF", "SELF: TASK-DENIED at 0" },
    };
    inline for (cases) |case| {
        machine.data_depth = 0;
        try machine.interpretLine("SNAP S\" " ++ case[0] ++ "\" 0 0 TASK-I1 0 TASK-SUBMIT");
        try support.expectStack(machine, &.{ 0, -304 });
        try expectDenied(machine, case[1]);
    }
    if (comptime @import("../core/defs.zig").help_enabled) {
        try machine.interpretLine("HELP TASK-DENIED");
        try t.expect(std.mem.indexOf(u8, output.written(), "worker: forbidden") != null);
    }
    const expected = "SELF: TASK-DENIED at 0";
    try machine.interpretLine("OUT 1024 85 FILL OUT 1 TASK-DENIED");
    try support.expectStack(machine, &.{ expected.len, -307 });
    machine.data_depth = 0;
    try machine.interpretLine("OUT");
    const at: usize = @intCast(try machine.pop());
    for (machine.memory[at..][0..1024]) |byte| try t.expectEqual(@as(u8, 85), byte);
    try machine.interpretLine("OUT 0 TASK-DENIED");
    try support.expectStack(machine, &.{ expected.len, -307 });
    machine.data_depth = 0;
    try machine.interpretLine("SNAP S\" GOOD\" 0 0 TASK-I1 0 TASK-SUBMIT THROW CONSTANT JOB JOB -1 TASK-WAIT THROW DROP DROP JOB TASK-RELEASE THROW");
    try expectDenied(machine, expected);
    try t.expectEqual(@as(u8, 85), machine.memory[at + expected.len]);
    try machine.push(@intCast(at));
    try machine.push(expected.len);
    try machine.interpretLine("TASK-DENIED");
    try support.expectStack(machine, &.{ expected.len, 0 });
    machine.data_depth = 0;
    try machine.interpretLine("SNAP S\" MISSING\" 0 0 TASK-I1 0 TASK-SUBMIT 2DROP");
    try expectDenied(machine, expected);
    try machine.interpretLine("SNAP S\" DIRECT\" 0 0 TASK-I1 0 TASK-SUBMIT 2DROP");
    try expectDenied(machine, "DIRECT: EXECUTE at 0");
    // Invalid arguments preserve the stack, exactly as the sibling copies do.
    try machine.push(@intCast(at));
    try machine.push(-1);
    try t.expectError(error.Thrown, machine.interpretLine("TASK-DENIED"));
    try t.expectEqual(@as(forth.Cell, -24), machine.throw_code);
    try support.expectStack(machine, &.{ @intCast(at), -1 });
    machine.data_depth = 0;
    try machine.push(std.math.maxInt(forth.Cell));
    try machine.push(1);
    try t.expectError(error.InvalidAddress, machine.interpretLine("TASK-DENIED"));
    try support.expectStack(machine, &.{ std.math.maxInt(forth.Cell), 1 });
}
