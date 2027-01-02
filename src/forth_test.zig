//! Root of the core test suite: each file under tests/ holds the tests of one subject.

comptime {
    _ = @import("tests/native_memory_test.zig");
    _ = @import("tests/native_x64_test.zig");
    _ = @import("tests/task_exclusion_test.zig");
    _ = @import("tests/task_cancel_memory_test.zig");
    _ = @import("tests/task_wait_test.zig");
    _ = @import("tests/task_wait_reproduction_test.zig");
    _ = @import("tests/task_transfer_test.zig");
    _ = @import("tests/task_snapshot_test.zig");
    _ = @import("tests/task_permissions_test.zig");
    _ = @import("tests/task_control_1384_test.zig");
    _ = @import("tests/task_control_w1_test.zig");
    _ = @import("tests/task_results_test.zig");
    _ = @import("tests/task_schedule_test.zig");
    _ = @import("tests/task_job_test.zig");
    _ = @import("tests/physical_key_test.zig");
    _ = @import("physical_key_protocol.zig");
    _ = @import("physical_key_map.zig");
    _ = @import("core/physical_keys.zig");
    _ = @import("core/graphics_images.zig");
    _ = @import("core/graphics_rotate.zig");
    _ = @import("tests/p07d_test.zig");
    _ = @import("tests/p09a_test.zig");
    _ = @import("tests/p09b_test.zig");
    _ = @import("tests/p09c_test.zig");
    _ = @import("tests/output_activity_test.zig");
    _ = @import("tests/p08a_test.zig");
    _ = @import("tests/p08b_test.zig");
    _ = @import("tests/p08_review_test.zig");
    _ = @import("tests/p07c_test.zig");
    _ = @import("tests/p07b_test.zig");
    _ = @import("tests/p07a_test.zig");
    _ = @import("tests/p07_prework_test.zig");
    _ = @import("tests/image_format_test.zig");
    _ = @import("tests/p01c_test.zig");
    _ = @import("tests/p02a_test.zig");
    _ = @import("tests/p02b_test.zig");
    _ = @import("tests/p02c_test.zig");
    _ = @import("tests/p03a_test.zig");
    _ = @import("tests/p03b_data_test.zig");
    _ = @import("tests/p03b_address_test.zig");
    _ = @import("tests/p03c_test.zig");
    _ = @import("tests/p03_review_test.zig");
    _ = @import("tests/p04a_basic_test.zig");
    _ = @import("tests/p04a_edit_test.zig");
    _ = @import("tests/p04a_xc_test.zig");
    _ = @import("tests/p04b_values_test.zig");
    _ = @import("tests/p04b_macros_test.zig");
    _ = @import("tests/p04_review_test.zig");
    _ = @import("tests/p05a_stream_test.zig");
    _ = @import("tests/p05a_input_test.zig");
    _ = @import("tests/p05a_misc_test.zig");
    _ = @import("tests/p05a_path_test.zig");
    _ = @import("tests/p06a_capture_test.zig");
    _ = @import("tests/p06a_output_test.zig");
    _ = @import("tests/p06a_input_test.zig");
    _ = @import("tests/p06b_csv_output_test.zig");
    _ = @import("tests/p06b_csv_input_test.zig");
    _ = @import("tests/p06b_sh_test.zig");
    _ = @import("tests/p06b_pipe_test.zig");
    _ = @import("tests/p06b_sh_get_test.zig");
    _ = @import("tests/p06c_test.zig");
    _ = @import("tests/p05a_search_test.zig");
    _ = @import("tests/p05b_path_parts_test.zig");
    _ = @import("tests/p05b_filename_match_test.zig");
    _ = @import("tests/p05b_cwd_test.zig");
    _ = @import("tests/p05b_mkdir_test.zig");
    _ = @import("tests/p05b_dir_iterator_test.zig");
    _ = @import("tests/p05b_clocks_test.zig");
    _ = @import("tests/p05b_ns_test.zig");
    _ = @import("tests/p05b_timezone_test.zig");
    _ = @import("tests/p01b_test.zig");
    _ = @import("tests/p01a_test.zig");
    _ = @import("core/blocks.zig");
    _ = @import("tests/blocks_test.zig");
    _ = @import("tests/core_words_test.zig");
    // The floating-point tests need the floating-point words (not in -Dfloat=false).
    if (@import("build_options").float) _ = @import("tests/float_test.zig");
    _ = @import("tests/text_and_numbers_test.zig");
    _ = @import("tests/host_words_test.zig");
    _ = @import("tests/xchar_test.zig");
    _ = @import("tests/files_and_heap_test.zig");
    _ = @import("tests/locals_test.zig");
    _ = @import("tests/catch_test.zig");
    _ = @import("tests/source_and_see_test.zig");
    _ = @import("tests/wordlists_test.zig");
    _ = @import("tests/definitions_test.zig");
    _ = @import("tests/help_test.zig");
    _ = @import("tests/dictionary_test.zig");
    _ = @import("tests/inline_calls_test.zig");
    _ = @import("tests/expand_builtins_test.zig");
    _ = @import("tests/inline_switch_test.zig");
    _ = @import("tests/graphics_test.zig");
    _ = @import("tests/library_loading_test.zig");
    _ = @import("tests/extension_test.zig");
    _ = @import("tests/grapheme_test.zig");
    _ = @import("tests/filesystem_test.zig");
    _ = @import("tests/compress_test.zig");
    _ = @import("tests/execution_replay_test.zig");
    _ = @import("tests/execution_control_test.zig");
    _ = @import("tests/app_entry_test.zig");
    _ = @import("tests/event_queue_test.zig");
    _ = @import("tests/async_io_test.zig");
    _ = @import("tests/process_test.zig");
    _ = @import("tests/terminal_modes_test.zig");
    _ = @import("tests/graphics_images_test.zig");
    _ = @import("tests/load_image_test.zig");
    _ = @import("tests/gui_test.zig");
    _ = @import("tests/game_test.zig");
    _ = @import("tests/gamepad_test.zig");
    _ = @import("tests/sound_test.zig");
    _ = @import("tests/audio_test.zig");
    if (@import("build_options").ymfm) _ = @import("tests/ymfm_test.zig");
    _ = @import("tests/sound_voice_test.zig");
    _ = @import("tests/pcm_stream_test.zig");
    _ = @import("tests/pcm_words_test.zig");
    _ = @import("tests/snes_dsp_test.zig");
    _ = @import("tests/gforth_rest_test.zig");
    _ = @import("tests/debug_test.zig");
    _ = @import("tests/debug_words_test.zig");
    _ = @import("tests/debug_step_test.zig");
    _ = @import("tests/debug_log_test.zig");
    _ = @import("core/lint.zig");
    _ = @import("tests/lint_test.zig");
}

comptime {
    _ = @import("tests/image_graph_test.zig");
    _ = @import("tests/image_encoder_test.zig");
    _ = @import("tests/image_restore_plan_test.zig");
    _ = @import("tests/image_restore_typed_test.zig");
    _ = @import("tests/image_append_plan_test.zig");
    _ = @import("tests/image_append_typed_test.zig");
    _ = @import("tests/internal_pointer_test.zig");
}

test {
    _ = @import("tests/fast_loop_test.zig");
}

comptime {
    _ = @import("tests/native_codegen_test.zig");
}

comptime {
    _ = @import("tests/native_code_test.zig");
    _ = @import("tests/native_calls_test.zig");
}

test {
    _ = @import("tests/native_mixed_test.zig");
}

test {
    _ = @import("tests/native_l1_test.zig");
    _ = @import("tests/native_loops_test.zig");
}

test "optional chip words absent without ymfm while legacy chip remains" {
    if (!@import("build_options").audio) return;
    const std = @import("std");
    const support = @import("tests/support.zig");
    var output = support.Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    try m.interpretLine("REQUIRE-AUDIO ALSO AUDIO");
    try m.interpretLine("' SND-CHIP DROP");
    if (!@import("build_options").ymfm) {
        try std.testing.expectError(error.UnknownWord, m.interpretLine("SND-CHIP-CREATE"));
        try std.testing.expectError(error.InvalidImage, @import("core/image_features.zig").validateOperation(.{ .kind = .builtin, .value = @backingInt(@import("core/defs.zig").Builtin.snd_chip_create) }));
    } else try m.interpretLine("' SND-CHIP-CREATE DROP");
}
