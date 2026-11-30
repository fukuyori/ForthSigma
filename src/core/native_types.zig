//! OS-independent ownership of a dedicated native code allocation.
pub const Level = enum { off, l0, l1 };
pub const Phase = enum { building, published, retired, released };
pub const Label = struct { index: usize };
pub const Relocation = struct { displacement: usize, target: Label };
pub const RuntimeFunction = extern struct {
    begin: u32,
    end: u32,
    unwind: u32,
};

/// Must remain at a stable address from registration through successful deletion.
/// This is an owning object: copying a live unit is forbidden.
pub const CodeUnit = struct {
    serial: u64 = 0,
    word_id: u32 = 0,
    op_start: u32 = 0,
    op_end: u32 = 0,
    level: Level = .off,
    phase: Phase = .released,
    memory: ?[]u8 = null,
    code_len: usize = 0,
    references: usize = 0,
    registered: bool = false,
    unwind: RuntimeFunction = .{ .begin = 0, .end = 0, .unwind = 0 },
};
