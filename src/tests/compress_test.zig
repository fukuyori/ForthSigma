//! CRC32, INFLATE, DEFLATE: known data, limits, damaged input, and memory contracts.
const std = @import("std");
const support = @import("support.zig");
const defs = @import("../core/defs.zig");
const map = @import("../core/memory_map.zig");
const registry = @import("../core/address_registry.zig");
const State = @import("../forth.zig").State;

// In the dictionary of the test machine (1 MiB), below the heap.
const source = 0x2_0000;
const packed_at = 0x5_0000;
const target = 0x8_0000;
const guard = 16;
const bad_data = -322;
const range = map.errnoIor(34);

fn run(machine: *State, word: defs.Builtin, from: map.Cell, count: usize, to: map.Cell, capacity: usize) ![2]map.Cell {
    machine.data_depth = 0;
    for ([_]map.Cell{ from, @intCast(count), to, @intCast(capacity) }) |cell| try machine.push(cell);
    @memset(machine.memory[@intCast(to - guard)..][0 .. capacity + 2 * guard], 0xA5);
    try switch (word) {
        .inflate => machine.executeBuiltin(.inflate),
        .deflate => machine.executeBuiltin(.deflate),
        else => unreachable,
    };
    try std.testing.expectEqual(@as(usize, 2), machine.data_depth);
    for (machine.memory[@intCast(to - guard)..][0..guard]) |byte| try std.testing.expectEqual(@as(u8, 0xA5), byte);
    for (machine.memory[@as(usize, @intCast(to)) + capacity ..][0..guard]) |byte| try std.testing.expectEqual(@as(u8, 0xA5), byte);
    return .{ machine.data_stack[0], machine.data_stack[1] };
}

fn put(machine: *State, at: usize, bytes: []const u8) void {
    @memcpy(machine.memory[at..][0..bytes.len], bytes);
}

test "CRC32 known values, parts, and argument checks" {
    try support.skipWithout(&.{.extension});
    var output = support.Output{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION");
    try machine.interpretLine("0 S\" 123456789\" CRC32 0 S\" 1234\" CRC32 S\" 56789\" CRC32 0 S\" \" CRC32 -4294967296 S\" 123456789\" CRC32");
    try support.expectStack(machine, &.{ 0xCBF43926, 0xCBF43926, 0, 0xCBF43926 });
    machine.data_depth = 0;
    for ([_]map.Cell{ 0, source, -1 }) |cell| try machine.push(cell);
    try std.testing.expectError(error.InvalidAddress, machine.executeBuiltin(.crc32));
    try support.expectStack(machine, &.{ 0, source, -1 });
    machine.data_depth = 2;
    try std.testing.expectError(error.StackUnderflow, machine.executeBuiltin(.crc32));
}

test "INFLATE takes every block type and refuses what is cut, followed, or too long" {
    try support.skipWithout(&.{.extension});
    var output = support.Output{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    const Case = struct { data: []const u8, text: []const u8 };
    const cases = [_]Case{
        .{ .data = "\x03\x00", .text = "" }, // fixed, empty
        .{ .data = "\x01\x00\x00\xff\xff", .text = "" }, // stored, empty
        .{ .data = "\x01\x03\x00\xfc\xffabc", .text = "abc" }, // stored
        .{ .data = "\x00\x02\x00\xfd\xffab\x01\x01\x00\xfe\xffc", .text = "abc" }, // two blocks
        .{ .data = "\x4b\x4c\x4a\x06\x00", .text = "abc" }, // fixed
        .{ .data = "\x4b\x04\x01\x00", .text = "aaaaa" }, // fixed, a match at distance 1
    };
    for (cases) |case| {
        put(machine, packed_at, case.data);
        for (case.text.len..case.text.len + 3) |capacity| {
            const got = try run(machine, .inflate, packed_at, case.data.len, target, capacity);
            try std.testing.expectEqual([2]map.Cell{ @intCast(case.text.len), 0 }, got);
            try std.testing.expectEqualStrings(case.text, machine.memory[target..][0..case.text.len]);
        }
        for (0..case.text.len) |capacity| try std.testing.expectEqual([2]map.Cell{ 0, range }, try run(machine, .inflate, packed_at, case.data.len, target, capacity));
        for (0..case.data.len) |length| try std.testing.expectEqual([2]map.Cell{ 0, bad_data }, try run(machine, .inflate, packed_at, length, target, 64));
        machine.memory[packed_at + case.data.len] = 0;
        try std.testing.expectEqual([2]map.Cell{ 0, bad_data }, try run(machine, .inflate, packed_at, case.data.len + 1, target, 64));
    }
    // A reserved block type, a wrong stored length, a match before the start.
    for ([_][]const u8{ "\x07\x00", "\x01\x03\x00\xfc\xfeabc", "\x03\x02\x00\x00" }) |data| {
        put(machine, packed_at, data);
        try std.testing.expectEqual([2]map.Cell{ 0, bad_data }, try run(machine, .inflate, packed_at, data.len, target, 64));
    }
}

test "DEFLATE and INFLATE give the data back, and fit exactly" {
    try support.skipWithout(&.{.extension});
    var output = support.Output{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var random = std.Random.DefaultPrng.init(1706);
    const top = machine.heapTop();
    for ([_]usize{ 0, 1, 2, 8, 9, 10, 255, 4096, 32767, 32768, 32769, 65535, 65536, 65537, 150_000 }) |length| {
        for (0..4) |kind| {
            const bytes = machine.memory[source..][0..length];
            for (bytes, 0..) |*byte, i| byte.* = switch (kind) {
                0 => 0,
                1 => random.random().int(u8),
                2 => "ForthSigma ZIP "[i % 15],
                else => random.random().uintLessThan(u8, 4),
            };
            const limit = length + length / 100 + 64;
            const made = try run(machine, .deflate, source, length, packed_at, limit);
            try std.testing.expectEqual(@as(map.Cell, 0), made[1]);
            const size: usize = @intCast(made[0]);
            try std.testing.expectEqual([2]map.Cell{ @intCast(length), 0 }, try run(machine, .inflate, packed_at, size, target, length));
            try std.testing.expectEqualSlices(u8, bytes, machine.memory[target..][0..length]);
            try std.testing.expectEqual(made, try run(machine, .deflate, source, length, target, size));
            try std.testing.expectEqualSlices(u8, machine.memory[packed_at..][0..size], machine.memory[target..][0..size]);
            try std.testing.expectEqual([2]map.Cell{ 0, range }, try run(machine, .deflate, source, length, target, size - 1));
            try std.testing.expectEqual([2]map.Cell{ 0, range }, try run(machine, .deflate, source, length, target, 0));
        }
    }
    try std.testing.expectEqual(top, machine.heapTop());
}

test "INFLATE survives every changed bit, every cut, and random input" {
    try support.skipWithout(&.{.extension});
    var output = support.Output{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    var random = std.Random.DefaultPrng.init(322);
    const length = 1500;
    for (machine.memory[source..][0..length]) |*byte| byte.* = "etaoin shrdlu"[random.random().uintLessThan(usize, 13)];
    const size: usize = @intCast((try run(machine, .deflate, source, length, packed_at, 4096))[0]);
    for (0..size) |cut| try std.testing.expectEqual([2]map.Cell{ 0, bad_data }, try run(machine, .inflate, packed_at, cut, target, length));
    for (0..size * 8) |bit| {
        machine.memory[packed_at + bit / 8] ^= @as(u8, 1) << @intCast(bit % 8);
        const got = try run(machine, .inflate, packed_at, size, target, length);
        try std.testing.expect(got[1] == 0 or got[1] == bad_data or got[1] == range);
        machine.memory[packed_at + bit / 8] ^= @as(u8, 1) << @intCast(bit % 8);
    }
    for (0..3000) |_| {
        const count = random.random().uintLessThan(usize, 300);
        random.random().bytes(machine.memory[packed_at..][0..count]);
        const got = try run(machine, .inflate, packed_at, count, target, 1000);
        try std.testing.expect(got[1] == 0 or got[1] == bad_data or got[1] == range);
    }
}

test "INFLATE and DEFLATE keep their arguments when they throw" {
    try support.skipWithout(&.{.extension});
    var output = support.Output{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    const top = machine.heapTop();
    const size: map.Cell = @intCast(machine.memory.len);
    inline for (.{ defs.Builtin.inflate, defs.Builtin.deflate }) |word| {
        const bad = [_][4]map.Cell{ .{ source, -1, target, 8 }, .{ source, 8, target, -1 }, .{ -1, 8, target, 8 }, .{ source, 8, size - 4, 8 }, .{ source, 8, top, 64 }, .{ top + 100, 64, target, 64 }, .{ source, 8, top, 8 }, .{ source, 8, top + 8, 8 }, .{ top, 1, target, 8 } };
        for (bad) |cells| {
            machine.data_depth = 0;
            for (cells) |cell| try machine.push(cell);
            try std.testing.expectError(error.InvalidAddress, machine.executeBuiltin(word));
            try support.expectStack(machine, &cells);
            try std.testing.expectEqual(top, machine.heapTop());
        }
        machine.data_depth = 3;
        try std.testing.expectError(error.StackUnderflow, machine.executeBuiltin(word));
        // Overlapping areas; touching ones are not.
        put(machine, source, "\x03\x00");
        try std.testing.expectEqual([2]map.Cell{ 0, map.errnoIor(22) }, overlap: {
            machine.data_depth = 0;
            for ([_]map.Cell{ source, 2, source + 1, 64 }) |cell| try machine.push(cell);
            try machine.executeBuiltin(word);
            break :overlap [2]map.Cell{ machine.data_stack[0], machine.data_stack[1] };
        });
        machine.data_depth = 0;
        for ([_]map.Cell{ source, 2, source + 2, 64 }) |cell| try machine.push(cell);
        try machine.executeBuiltin(word);
        try std.testing.expectEqual(@as(map.Cell, 0), machine.data_stack[1]);
        // No room in the heap.
        var block: map.Cell = 0;
        var want: usize = machine.memory.len;
        while (want >= 4096) : (want /= 2) {
            while (try machine.heapAllocate(want)) |address| block = address;
        }
        machine.data_depth = 0;
        for ([_]map.Cell{ source, 2, target, 64 }) |cell| try machine.push(cell);
        try std.testing.expectError(error.MemoryExhausted, machine.executeBuiltin(word));
        try support.expectStack(machine, &.{ source, 2, target, 64 });
        while (block != 0) {
            block = 0;
            var at = machine.sizes.heapBase();
            while (at < machine.heapTop()) : (at += map.heap_header + try machine.blockSize(at)) {
                if (try machine.blockUsed(at)) {
                    block = at + map.heap_header;
                    break;
                }
            }
            if (block != 0) _ = try machine.heapFree(block);
        }
        try std.testing.expectEqual(top, machine.heapTop());
    }
}

test "INFLATE reports only the bytes it wrote to typed addresses" {
    try support.skipWithout(&.{.extension});
    var output = support.Output{};
    const machine = try support.createMachine(&output);
    defer support.destroyMachine(machine);
    try machine.interpretLine("CREATE OUT 16 ALLOT");
    const first = machine.data_here - 16;
    const second = first + map.cell_size;
    for ([_]map.Cell{ first, second }) |cell| {
        try machine.writeCell(cell, first);
        try registry.registerMemory(machine, cell);
    }
    const capacity = second + map.cell_size - first;
    // A block type that does not exist: nothing is written. Then three bytes before it.
    for ([_][]const u8{ "\x07\x00", "\x00\x03\x00\xfc\xffabc\x07\x00" }, 0..) |data, written| {
        put(machine, packed_at, data);
        machine.data_depth = 0;
        for ([_]map.Cell{ packed_at, @intCast(data.len), first, capacity }) |cell| try machine.push(cell);
        try machine.executeBuiltin(.inflate);
        try support.expectStack(machine, &.{ 0, bad_data });
        try std.testing.expectEqual(first, try machine.readCell(second));
        try std.testing.expectEqual(registry.Status.valid, machine.addresses.records[registry.index(machine, .memory, second).?].status);
        try std.testing.expectEqual(if (written == 0) registry.Status.valid else .damaged, machine.addresses.records[registry.index(machine, .memory, first).?].status);
    }
}
