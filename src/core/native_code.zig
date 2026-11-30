//! Derived native metadata. No execution-loop entry exists in stage three.
const std = @import("std");
const forth = @import("../forth.zig");
const types = @import("native_types.zig");
const memory = @import("native_memory.zig");
const gen = @import("native_codegen.zig");
const options = @import("build_options");
pub const available = options.native_code != .off and @import("native_windows.zig").supported;
const allocator = std.heap.page_allocator;
pub const Record = struct { id: u16, start: u16, end: u16, origin: bool, unit: ?*Unit = null };
pub const Unit = struct {
    code: types.CodeUnit = .{},
    map: gen.PositionMap = .{},
    dependencies: std.ArrayList(*Unit) = .empty,
    targets: []?*Unit = &.{},
};
pub const Cache = struct {
    manager: memory.Native,
    records: std.ArrayList(Record) = .empty,
    units: std.ArrayList(*Unit) = .empty,
    by_word: []?usize = &.{},
    stopped: bool = false,
    session: gen.Session = .{},
    continuations: []gen.Continuation = &.{},
    pub fn record(self: *Cache, id: u16) ?*Record {
        if (self.by_word.len != 0) {
            if (id >= self.by_word.len) return null;
            return if (self.by_word[id]) |i| &self.records.items[i] else null;
        }
        for (self.records.items) |*r| if (r.id == id) return r;
        return null;
    }
};
fn ensure(self: *forth.State) ?*Cache {
    if (comptime !available) return null;
    if (self.no_native_code or self.native_invalidated or self.native_limit == 0) return null;
    if (self.native_cache) |cache| return if (cache.stopped or cache.manager.stopped) null else cache;
    const cache = allocator.create(Cache) catch return null;
    cache.* = .{ .manager = .{ .api = .{}, .limit = self.native_limit } };
    cache.continuations = allocator.alloc(gen.Continuation, self.frames.len) catch {
        allocator.destroy(cache);
        return null;
    };
    @memset(cache.continuations, .{});
    cache.by_word = allocator.alloc(?usize, self.words.len) catch {
        allocator.free(cache.continuations);
        allocator.destroy(cache);
        return null;
    };
    @memset(cache.by_word, null);
    self.native_cache = cache;
    return cache;
}
/// Capture origin before resolve can erase FORWARD operands. Unknown image or
/// synthetic calls have no completed record and never acquire a certificate.
pub fn definitionOrigin(self: *forth.State, id: u16) bool {
    const cache = ensure(self) orelse return false;
    if (self.quote_depth != 0 or self.quote_closing) return false;
    const word = self.words[id];
    for (self.code[word.code_start..word.code_end]) |op| {
        if (op.kind != .call and op.kind != .call_colon) continue;
        if (@import("inline_calls.zig").isInline(op)) return false;
        if (op.value < 0 or op.value >= self.word_count) return false;
        const target: u16 = @intCast(op.value);
        if (self.words[target].kind != .colon) return false;
        if (target != id) {
            const r = cache.record(target) orelse return false;
            if (!r.origin or r.start != self.words[target].code_start or r.end != self.words[target].code_end) return false;
        }
    }
    return true;
}
pub fn onDefinition(self: *forth.State, id: u16, origin: bool) void {
    if (comptime !available) return;
    const cache = ensure(self) orelse return;
    const word = self.words[id];
    cache.records.append(allocator, .{ .id = id, .start = word.code_start, .end = word.code_end, .origin = origin }) catch return;
    cache.by_word[id] = cache.records.items.len - 1;
    gen.analyzeClosure(self, id, allocator) catch return;
    const unit = allocator.create(Unit) catch return;
    unit.* = .{};
    // Retain ownership before any OS operation, including failed publication.
    cache.units.append(allocator, unit) catch {
        allocator.destroy(unit);
        return;
    };
    gen.compileL0(self, id, unit, allocator) catch {
        cache.manager.retire(&unit.code);
        if (unit.code.memory != null) cache.manager.release(&unit.code) catch {};
        return;
    };
    cache.record(id).?.unit = unit;
}
pub fn lookup(self: *const forth.State, id: u16) ?*const Unit {
    if (comptime !available) return null;
    if (self.no_native_code) return null;
    const cache = self.native_cache orelse return null;
    if (cache.stopped) return null;
    const r = cache.record(id) orelse return null;
    const unit = r.unit orelse return null;
    if (unit.code.phase != .published) return null;
    return unit;
}
/// Conservative stage-three revocation. No subsequent generation in this State.
pub fn invalidateAll(self: *forth.State) void {
    self.native_invalidated = true;
    if (self.native_cache) |cache| {
        cache.stopped = true;
        for (cache.units.items) |unit| cache.manager.retire(&unit.code);
    }
}
pub fn deinit(self: *forth.State) void {
    const cache = self.native_cache orelse return;
    invalidateAll(self);
    // Dependencies are not execution roots in this stage: generated code is never run.
    for (cache.units.items) |unit| {
        for (unit.dependencies.items) |dep| dep.code.references -= 1;
        unit.dependencies.clearRetainingCapacity();
    }
    var retained: usize = 0;
    for (cache.units.items) |unit| {
        if (unit.code.memory != null) cache.manager.release(&unit.code) catch {
            cache.units.items[retained] = unit;
            retained += 1;
            continue;
        };
        unit.map.deinit(allocator);
        allocator.free(unit.targets);
        unit.dependencies.deinit(allocator);
        allocator.destroy(unit);
    }
    // A failed OS deletion must keep both its registration owner and accounting.
    // Keep the cache too; do not retry through dangling successfully freed entries.
    if (retained != 0) {
        cache.units.shrinkRetainingCapacity(retained);
        return;
    }
    cache.records.deinit(allocator);
    cache.units.deinit(allocator);
    allocator.free(cache.by_word);
    allocator.free(cache.continuations);
    allocator.destroy(cache);
    self.native_cache = null;
}
