//! A root for compiling the core with no operating system (`zig build freestanding`).
//! Nothing runs it: building it checks that what a host calls (start-up, a line, and the
//! image functions) reaches no OS service through Zig's standard library, so that the
//! core stays usable on a microcontroller with a host of its own. The object is not
//! linked, so a function the core declares `extern` itself is not checked.

const forth = @import("forth.zig");
const runtime = @import("core/runtime_base.zig");

// The shared deadline and metadata contracts must not import a host service.
export fn sigma_runtime_deadline(now: i64, duration_ms: i64) bool {
    const deadline = runtime.Deadline.afterMilliseconds(now, duration_ms) catch return false;
    return deadline.expired(now);
}

export fn sigma_runtime_resource() bool {
    var table = runtime.ResourceTable(u32, 1).init(1) catch return false;
    const handle = table.insert(1, .task, 42) catch return false;
    _ = table.remove(handle, 1, .task) catch return false;
    var scopes = runtime.SignalOwnership(1){};
    const scope = scopes.enter(1) catch return false;
    scopes.leave(scope) catch return false;
    return true;
}

export fn sigma_init(state: *forth.State, writer: *const forth.Writer, storage: *const forth.Storage) void {
    state.init(writer.*, storage.*);
}

export fn sigma_interpret_line(state: *forth.State, line: [*]const u8, length: usize) bool {
    state.interpretLine(line[0..length]) catch |err| {
        state.report(err);
        return false;
    };
    return true;
}

export fn sigma_image_capacity() usize {
    return forth.State.imageCapacity(.small);
}

/// The image's length, or 0 when it does not fit.
export fn sigma_encode_image(state: *forth.State, output: [*]u8, capacity: usize) usize {
    return state.encodeImage(output[0..capacity]) catch 0;
}

export fn sigma_restore_image(state: *forth.State, image: [*]const u8, length: usize) bool {
    state.restoreImage(image[0..length]) catch return false;
    return true;
}

export fn sigma_append_image(state: *forth.State, source: *const forth.State) bool {
    state.appendImage(source) catch return false;
    return true;
}

const sound = @import("core/sound_engine.zig");

/// The sound engine as an audio thread would run it: it, too, must reach no OS service.
export fn sigma_sound_render(engine: *sound.Engine, output: [*]i16, length: usize) void {
    engine.render(output[0..length]);
}

// Structural validation is independent of dictionary installation and OS services.
export fn sigma_check_image45_format(image: [*]const u8, length: usize, workspace: *@import("core/image_format.zig").Workspace) bool {
    _ = @import("core/image_format.zig").parse(image[0..length], workspace) catch return false;
    return true;
}

// Instantiate the native OS rejection path even before the VM uses native code.
export fn sigma_native_unsupported() bool {
    var api: @import("core/native_windows.zig").Api = .{};
    api.queryPolicy() catch |err| return err == error.Unsupported;
    return false;
}
