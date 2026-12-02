//! Derived native metadata and the guarded VM entry.
const std = @import("std");
const forth = @import("../forth.zig");
const defs = @import("defs.zig");
const types = @import("native_types.zig");
const memory = @import("native_memory.zig");
const gen = @import("native_codegen.zig");
const options = @import("build_options");
pub const available = options.native_code != .off and @import("native_memory.zig").supported;
const allocator = std.heap.page_allocator;
pub const Record = struct { id: u16, start: u16, end: u16, origin: bool, vm_only: bool = false, unit: ?*Unit = null };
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
    const cache = allocator.create(Cache) catch {
        self.native_invalidated = true;
        return null;
    };
    cache.* = .{ .manager = .{ .api = .{}, .limit = self.native_limit } };
    cache.continuations = allocator.alloc(gen.Continuation, self.frames.len) catch {
        self.native_invalidated = true;
        allocator.destroy(cache);
        return null;
    };
    @memset(cache.continuations, .{});
    cache.by_word = allocator.alloc(?usize, self.words.len) catch {
        self.native_invalidated = true;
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
        if (gen.vmOnlyOp(self, op)) return false;
        if (gen.rewriteable(self, op) or gen.constantCall(self, op) or gen.mutationOp(self, op)) continue;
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
    // Diagnostic hosts may time generation without a product clock or counter.
    // The normal main/test roots have no such declaration, so emit no calls.
    const root = @import("root");
    if (comptime @hasDecl(root, "nativeGeneration")) root.nativeGeneration(self, id, true);
    defer if (comptime @hasDecl(root, "nativeGeneration")) root.nativeGeneration(self, id, false);
    const cache = ensure(self) orelse return;
    const word = self.words[id];
    self.native_published[id] = false;
    cache.records.append(allocator, .{ .id = id, .start = word.code_start, .end = word.code_end, .origin = origin }) catch {
        cache.stopped = true;
        return;
    };
    cache.by_word[id] = cache.records.items.len - 1;
    if (comptime @import("builtin").is_test) {
        if (self.native_omit_next) {
            self.native_omit_next = false;
            cache.record(id).?.vm_only = true;
            return;
        }
    }
    gen.analyzeClosure(self, id, allocator) catch |err| {
        if (err == error.OutOfMemory) cache.stopped = true;
        return;
    };
    const unit = allocator.create(Unit) catch {
        cache.stopped = true;
        return;
    };
    unit.* = .{};
    // Retain ownership before any OS operation, including failed publication.
    cache.units.append(allocator, unit) catch {
        cache.stopped = true;
        allocator.destroy(unit);
        return;
    };
    const use_l1 = options.native_code == .l1 and (if (comptime @import("builtin").is_test) !self.native_force_l0 else true);
    const compile: *const fn (*forth.State, u16, *Unit, std.mem.Allocator) anyerror!void = if (use_l1) &gen.compileL1 else &gen.compileL0;
    compile(self, id, unit, allocator) catch |err| {
        switch (err) {
            error.Ineligible, error.UnknownOrigin, error.MutualRecursion, error.InvalidBranch, error.MissingDependency => {},
            else => cache.stopped = true,
        }
        cache.manager.retire(&unit.code);
        if (unit.code.memory != null) cache.manager.release(&unit.code) catch {};
        return;
    };
    cache.record(id).?.unit = unit;
    self.native_published[id] = true;
}
pub fn lookup(self: *const forth.State, id: u16) ?*Unit {
    if (comptime !available) return null;
    if (self.no_native_code or self.native_invalidated or self.native_blocked) return null;
    const cache = self.native_cache orelse return null;
    if (cache.stopped or cache.manager.stopped) return null;
    const r = cache.record(id) orelse return null;
    const unit = r.unit orelse return null;
    if (unit.code.phase != .published) return null;
    return unit;
}
pub const Reason = enum { failure, halted, counted, context, disabled, unavailable, pure_callee, dynamic_callee, generation };
pub const Proof = struct {
    l0: [@typeInfo(@import("defs.zig").OpKind).@"enum".field_names.len]u64 = @splat(0),
    l1: [@typeInfo(@import("defs.zig").OpKind).@"enum".field_names.len]u64 = @splat(0),
    vm: [@typeInfo(Reason).@"enum".field_names.len]u64 = @splat(0),
    vm_last_pc: [@typeInfo(Reason).@"enum".field_names.len]u16 = @splat(0),
    rejected: [@typeInfo(Reason).@"enum".field_names.len]u64 = @splat(0),
    last_pc: u16 = 0,
    entries: u64 = 0,
    vm_to_native: u64 = 0,
    native_to_vm: u64 = 0,
    vm_returns: u64 = 0,
    invalid_executions: u64 = 0,
    handoff_returns: u64 = 0,
    mutation_checks: u64 = 0,
    pub fn total(self: *const @This()) u64 {
        var sum: u64 = 0;
        for (self.l0) |n| sum += n;
        for (self.l1) |n| sum += n;
        return sum;
    }
};
fn resumeVM(self: *forth.State, reason: Reason, pc: u16) void {
    if (comptime options.native_code_proof) {
        self.native_proof.vm[@backingInt(reason)] += 1;
        self.native_proof.vm_last_pc[@backingInt(reason)] = pc;
        self.native_proof.last_pc = pc;
    }
}
pub const Result = enum { complete, resume_vm };
/// Called only with a complete Running, before fetching or advancing an Op.
pub fn tryRun(self: *forth.State, running: *forth.State.Running, entry_frames: usize, comptime counted: bool, comptime worker: bool) forth.RuntimeError!Result {
    if (comptime !available) return .resume_vm;
    const reason: ?Reason = if (worker or self.in_counted or self.native_blocked) .context else if (counted or @import("fast_loop.zig").countedActive(self)) .counted else if (self.halted) .halted else if (self.no_native_code) .disabled else null;
    if (reason) |r| {
        if (comptime options.native_code_proof) self.native_proof.rejected[@backingInt(r)] += 1;
        return .resume_vm;
    }
    // No certified operation can set output_error. Refuse the session before
    // mutation rather than depending on the ABI layout of an optional Cell.
    const product_bodies = if (comptime @import("builtin").is_test) self.native_product_bodies else !options.native_code_proof;
    if (product_bodies and self.output_error != null) return .resume_vm;
    const id = running.defining_word orelse return .resume_vm;
    const unit = lookup(self, id) orelse {
        if (comptime options.native_code_proof) self.native_proof.rejected[@backingInt(Reason.unavailable)] += 1;
        return .resume_vm;
    };
    const cache = self.native_cache.?;
    // Reentry and non-normal loop frames remain VM-only in this stage.
    if (cache.manager.stopped or cache.session.owned or cache.session.active or self.frame_depth < entry_frames or running.pc != unit.code.op_start or running.end_pc != unit.code.op_end or running.locals_frame != 0) return .resume_vm;
    for (self.loop_stack[0..self.loop_depth]) |frame| if (frame.mode != .normal) return .resume_vm;
    const native_frames = self.frame_depth;
    cache.session = .{ .running = running.*, .entry_frames = native_frames, .continuation_end = native_frames, .active = true, .owned = true, .serial = unit.code.serial, .unit = unit, .exit_address = @intFromPtr(unit.code.memory.?.ptr) + unit.map.host_exit };
    unit.code.references += 1;
    defer {
        running.* = cache.session.running;
        cache.session.active = false;
        cache.session.owned = false;
        cache.session.unit.?.code.references -= 1;
        // Failed callees leave VM frames for the existing backtrace owner.
        // Only slots written by this session can own references. Scanning the
        // entire return-stack capacity makes even an empty hand-off expensive.
        for (cache.continuations[native_frames..cache.session.continuation_end]) |*slot| {
            if (slot.unit) |caller| caller.code.references -= 1;
            slot.* = .{};
        }
        collect(self);
    }
    if (comptime options.native_code_proof) {
        self.native_proof.entries += 1;
        if (native_frames > entry_frames) self.native_proof.vm_to_native += 1;
    }
    const entry: *const fn (*forth.State) callconv(.c) void = @ptrCast(@alignCast(unit.code.memory.?.ptr));
    while (true) {
        entry(self);
        if (!cache.session.vm_callee or cache.session.pending_error != null) break;
        // The fixed host frame is closed. State retains the exact caller,
        // pinned by serial, while the existing VM driver owns the callee.
        resumeVM(self, if (cache.session.mutation_pending) .dynamic_callee else .pure_callee, cache.session.running.pc);
        if (comptime options.native_code_proof) self.native_proof.native_to_vm += 1;
        cache.session.active = false;
        const blocked = self.native_blocked;
        self.native_blocked = true;
        const vm_result = self.resumeOperations(false, false, &cache.session.running);
        self.native_blocked = blocked;
        cache.session.active = true;
        vm_result catch |err| {
            cache.session.pending_error = err;
            if (cache.session.mutation_pending) @import("native_helpers.zig").finishMutation(self);
            break;
        };
        const callee_frames = self.frame_depth;
        const returned = self.returnToCaller(&cache.session.running, native_frames) catch |err| {
            if (defs.debug_enabled) self.failed_pc = cache.session.running.pc;
            if (self.frame_depth < callee_frames) cache.session.unit.?.code.references -= 1;
            cache.session.pending_error = err;
            if (cache.session.mutation_pending) @import("native_helpers.zig").finishMutation(self);
            break;
        };
        std.debug.assert(returned);
        cache.session.unit.?.code.references -= 1;
        if (comptime options.native_code_proof) self.native_proof.vm_returns += 1;
        cache.session.vm_callee = false;
        if (cache.session.mutation_pending) @import("native_helpers.zig").finishMutation(self);
        if (cache.session.resume_vm) break;
    }
    if (cache.session.pending_error) |err| {
        resumeVM(self, .failure, cache.session.running.pc);
        return err;
    }
    if (cache.session.resume_vm) {
        resumeVM(self, if (self.halted) .halted else .generation, cache.session.running.pc);
        if (comptime options.native_code_proof) self.native_proof.native_to_vm += 1;
        return .resume_vm;
    }
    return .complete;
}
/// Saturation withdraws all entries rather than aliasing an older generation.
pub fn advanceGeneration(self: *forth.State) void {
    if (self.native_generation == std.math.maxInt(u64)) {
        invalidateAll(self);
        return;
    }
    self.native_generation += 1;
}
/// Remove a dictionary suffix before IDs or PCs can be reused. Surviving
/// immutable callers cannot depend on later entries; FORWARD sites stay VM-only.
pub fn rollback(self: *forth.State, id: u16) void {
    advanceGeneration(self);
    if (comptime !available) return;
    const cache = self.native_cache orelse return;
    for (cache.records.items) |*r| {
        if (r.id < id) continue;
        self.native_published[r.id] = false;
        if (cache.by_word[r.id]) |index| {
            if (&cache.records.items[index] == r) cache.by_word[r.id] = null;
        }
        if (r.unit) |unit| cache.manager.retire(&unit.code);
    }
    collect(self);
}
/// No executable pages can be released while a host entry (including a
/// suspended callback/VM callee) owns native positions or State continuations.
pub fn collect(self: *forth.State) void {
    const cache = self.native_cache orelse return;
    if (cache.session.owned or cache.session.active) return;
    // Retired units no longer need their outgoing direct-jump graph. Live
    // callers retain their dependencies through ordinary references.
    for (cache.units.items) |unit| {
        if (unit.code.phase != .retired) continue;
        for (unit.dependencies.items) |dep| dep.code.references -= 1;
        unit.dependencies.clearRetainingCapacity();
    }
    for (cache.units.items) |unit| {
        if (unit.code.phase == .retired and unit.code.references == 0 and unit.code.memory != null)
            cache.manager.release(&unit.code) catch {};
    }
}
/// Conservative stage-three revocation. No subsequent generation in this State.
pub fn invalidateAll(self: *forth.State) void {
    self.native_generation +|= 1;
    self.native_invalidated = true;
    if (comptime available) @memset(&self.native_published, false);
    if (self.native_cache) |cache| {
        cache.stopped = true;
        for (cache.units.items) |unit| cache.manager.retire(&unit.code);
    }
}
pub fn deinit(self: *forth.State) void {
    const cache = self.native_cache orelse return;
    invalidateAll(self);
    // Sessions own execution references until they leave the host entry.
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

/// Proof-only stderr report. Never enabled in a performance executable.
pub fn reportProof(self: *const forth.State) void {
    if (comptime !options.native_code_proof) return;
    const p = &self.native_proof;
    std.debug.print("NATIVE-PROOF entries={d} vm_to_native={d} native_to_vm={d} vm_returns={d} last_pc={d} invalid_executions={d} handoff_returns={d} mutation_checks={d}\n", .{ p.entries, p.vm_to_native, p.native_to_vm, p.vm_returns, p.last_pc, p.invalid_executions, p.handoff_returns, p.mutation_checks });
    inline for (std.meta.tags(@import("defs.zig").OpKind)) |kind| {
        const i = @backingInt(kind);
        if (p.l0[i] != 0 or p.l1[i] != 0) std.debug.print("NATIVE-OP {s} l0={d} l1={d}\n", .{ @tagName(kind), p.l0[i], p.l1[i] });
    }
    inline for (std.meta.tags(Reason)) |reason| {
        const i = @backingInt(reason);
        std.debug.print("NATIVE-REASON {s} vm={d} next_pc={d} rejected={d}\n", .{ @tagName(reason), p.vm[i], p.vm_last_pc[i], p.rejected[i] });
    }
    if (self.native_cache) |cache| {
        var code: usize = 0;
        var unwind: usize = 0;
        var padding: usize = 0;
        var retired: usize = 0;
        var unfinalized: usize = 0;
        var maps: usize = 0;
        var management: usize = @sizeOf(Cache) + cache.records.capacity * @sizeOf(Record) + cache.units.capacity * @sizeOf(*Unit) + cache.by_word.len * @sizeOf(?usize);
        for (cache.records.items) |*record| {
            if (record.id >= self.word_count or self.native_invalidated or cache.record(record.id) != record) {
                std.debug.print("NATIVE-WORD id={d} current-source-unavailable\n", .{record.id});
                continue;
            }
            const word = self.words[record.id];
            std.debug.print("NATIVE-WORD id={d} name={s} origin={} generated={} start={d} end={d}\n", .{ record.id, self.names[word.name_start..][0..word.name_len], record.origin, record.unit != null, record.start, record.end });
            for (self.code[record.start..record.end], record.start..) |op, pc| std.debug.print("NATIVE-SOURCE pc={d} kind={s} value={d}\n", .{ pc, @tagName(op.kind), op.value });
        }
        for (cache.units.items) |unit| {
            maps += unit.map.entries.len * @sizeOf(usize) + unit.map.errors.len * @sizeOf(usize) + unit.map.ranges.len * @sizeOf(gen.Position);
            management += @sizeOf(Unit) + unit.targets.len * @sizeOf(?*Unit) + unit.dependencies.capacity * @sizeOf(*Unit);
            if (unit.code.memory) |mem| {
                if (unit.code.code_len == 0) {
                    unfinalized += mem.len;
                } else {
                    // finalize records the emitted unwind before OS publication;
                    // failed unregister/free may retain it without registration.
                    code += unit.code.code_len;
                    unwind += 8;
                    padding += mem.len - unit.code.code_len - 8;
                }
                if (unit.code.phase == .retired) retired += mem.len;
            }
            std.debug.print("NATIVE-UNIT serial={d} word={d} phase={s} level={s} code={d} refs={d}\n", .{ unit.code.serial, unit.code.word_id, @tagName(unit.code.phase), @tagName(unit.code.level), unit.code.code_len, unit.code.references });
        }
        std.debug.print("NATIVE-MEM pages={d} code={d} unwind={d} padding={d} unfinalized_pages={d} retired_pages={d} maps={d} management={d} sidecar={d} stopped={}\n", .{ cache.manager.used, code, unwind, padding, unfinalized, retired, maps, management, cache.continuations.len * @sizeOf(gen.Continuation), cache.stopped or cache.manager.stopped });
    }
}
