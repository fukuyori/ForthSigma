//! Tests of HELP and LICENSE.

const std = @import("std");
const forth = @import("../forth.zig");
const help_text = @import("../core/help_text.zig");
const words_graphics = @import("../core/words_graphics.zig");
const words_audio = @import("../core/words_audio.zig");
const words_help = @import("../core/words_help.zig");
const support = @import("support.zig");
const Output = support.Output;
const createMachine = support.createMachine;
const destroyMachine = support.destroyMachine;
const expectStack = support.expectStack;

test "HELP has a description for every built-in word, and only for words that exist" {
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);

    for (machine.words[0..machine.builtin_count]) |word| {
        // A word the build leaves out keeps its place without a name.
        if (word.name_len == 0) continue;
        const name = machine.wordName(word);
        if (words_help.entry(name) == null) {
            std.debug.print("no help for {s}\n", .{name});
            return error.TestExpectedEqual;
        }
    }
    // The GFX- words are in the dictionary once REQUIRE-GRAPHICS has loaded them.
    if (@import("build_options").graphics) {
        try machine.interpretLine("REQUIRE-GRAPHICS ALSO GRAPHICS");
        // The floating-point part of the library is neither defined nor described
        // in a build without floats.
        for (words_graphics.float_library_words) |name| {
            if (@import("build_options").float) continue;
            if (machine.lookup(name) != null or words_help.entry(name) != null) {
                std.debug.print("float library word in a build without floats: {s}\n", .{name});
                return error.TestExpectedEqual;
            }
        }
        const float_words = if (@import("build_options").float) words_graphics.float_library_words else [0][]const u8{};
        for (words_graphics.library_words ++ float_words) |name| {
            if (machine.lookup(name) == null or words_help.entry(name) == null) {
                std.debug.print("library word without help or definition: {s}\n", .{name});
                return error.TestExpectedEqual;
            }
        }
        for (words_graphics.definitions) |definition| {
            if (words_help.entry(definition[0]) == null) {
                std.debug.print("no help for {s}\n", .{definition[0]});
                return error.TestExpectedEqual;
            }
        }
    }
    // The GUI library's words.
    if (@import("build_options").graphics) {
        try machine.interpretLine("REQUIRE-GUI ALSO GUI");
        for (@import("../core/words_gui.zig").library_words) |name| {
            if (machine.lookup(name) == null or words_help.entry(name) == null) {
                std.debug.print("GUI library word without help or definition: {s}\n", .{name});
                return error.TestExpectedEqual;
            }
        }
    }
    // The game library's words.
    if (@import("build_options").graphics) {
        try machine.interpretLine("REQUIRE-GAME ALSO GAME");
        for (@import("../core/words_game.zig").library_words) |name| {
            if (machine.lookup(name) == null or words_help.entry(name) == null) {
                std.debug.print("game library word without help or definition: {s}\n", .{name});
                return error.TestExpectedEqual;
            }
        }
    }
    // The same for the SND- words and the audio library.
    if (@import("build_options").audio) {
        try machine.interpretLine("REQUIRE-AUDIO ALSO AUDIO");
        for (words_audio.library_words) |name| {
            if (machine.lookup(name) == null or words_help.entry(name) == null) {
                std.debug.print("audio library word without help or definition: {s}\n", .{name});
                return error.TestExpectedEqual;
            }
        }
        for (words_audio.definitions) |definition| {
            if (words_help.entry(definition[0]) == null) {
                std.debug.print("no help for {s}\n", .{definition[0]});
                return error.TestExpectedEqual;
            }
        }
    }
    if (@import("build_options").extension) {
        const here_before = machine.data_here;
        try machine.interpretLine("REQUIRE-EXTENSION ALSO EXTENSION");
        for (@import("../core/words_extension.zig").enabled_definitions) |definition| {
            try std.testing.expect(machine.lookup(definition[0]) != null);
            try std.testing.expect(words_help.entry(definition[0]) != null);
        }
        const extension = @import("../core/words_extension.zig");
        // zip.fs leaves HERE aligned for what the program makes next. Without it the library has
        // only constants, and HERE stays where the libraries loaded above left it.
        if (@import("build_options").files) {
            try std.testing.expectEqual(@as(forth.Cell, 0), @mod(machine.data_here, 8));
        } else {
            try std.testing.expectEqual(here_before, machine.data_here);
        }
        for (extension.library_words) |name| {
            try std.testing.expect(machine.lookup(name) != null and words_help.entry(name) != null);
        }
        for (extension.file_library_words) |name| {
            try std.testing.expectEqual(@import("build_options").files, machine.lookup(name) != null);
            try std.testing.expectEqual(@import("build_options").files and @import("build_options").help, words_help.entry(name) != null);
        }
    }
    // The parser handles these without dictionary entries.
    const parser_words = [_][]const u8{ "[[", "(", "\\", ".(", "[", "]", "[']", "CHAR", "[CHAR]", "POSTPONE", "TO", "IS", "+TO", "ACTION-OF", ":NONAME", "{", "{:", "LOCALS|", "S\"", "S\\\"", ".\"", ".\\\"", "\"", "C\"", "ABORT\"", "FORGET", "REQUIRE-GRAPHICS", "REQUIRE-GUI", "REQUIRE-GAME", "REQUIRE-AUDIO", "REQUIRE-EXTENSION" };
    for (words_help.help_entries, 0..) |entry, index| {
        const known = machine.lookup(entry.name) != null or for (parser_words) |parser_word| {
            if (std.mem.eql(u8, parser_word, entry.name)) break true;
        } else false;
        if (!known) {
            std.debug.print("help for a word that does not exist: {s}\n", .{entry.name});
            return error.TestExpectedEqual;
        }
        for (words_help.help_entries[index + 1 ..]) |other| {
            if (std.ascii.eqlIgnoreCase(other.name, entry.name)) {
                std.debug.print("two help entries for {s}\n", .{entry.name});
                return error.TestExpectedEqual;
            }
        }
    }
}

test "HELP shows the basic help, a word's description, or where to look for a defined word" {
    try support.skipWithout(&.{.help});
    var output = Output{};
    output.input_lines[0] = "DUP";
    output.input_count = 1;
    const machine = try createMachine(&output);
    defer destroyMachine(machine);

    // HELP alone does not read the next input line as a name.
    try machine.interpretLine("HELP");
    try std.testing.expectEqualStrings(words_help.basic, output.written());
    try std.testing.expectEqual(@as(usize, 0), output.input_index);
    output.len = 0;
    try machine.interpretLine("help dup HELP to : SQ DUP * ; HELP sq");
    try std.testing.expectEqualStrings("DUP ( x -- x x )\n  Copy the top cell.\n" ++ (if (@import("build_options").extension) "  worker: allowed\n" else "") ++ "TO ( x \"name\" -- )\n  Change a value, DEFER action, or compiled local. Tick executes interpretation even during compilation; POSTPONE selects compilation.\n" ++ (if (@import("build_options").extension) "  worker: forbidden\n" else "") ++ "" ++
        (if (@import("build_options").tools) "SQ is a word defined after start-up; SEE SQ shows its definition.\n" else "SQ is a word defined after start-up.\n") ++ (if (@import("build_options").extension) "  worker: depends on definition\n" else ""), output.written());
    try std.testing.expectError(error.UnknownWord, machine.interpretLine("HELP NO-SUCH-WORD"));
    machine.report(error.UnknownWord);
}

test "HELP takes a name only from its own line, also in EVALUATE, and in a definition when it runs" {
    try support.skipWithout(&.{.help});
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);

    // The DUP on the next line of the string runs; HELP shows the basic help.
    try machine.interpretLine("7 S\\\" HELP\\nDUP\" EVALUATE");
    try std.testing.expectEqualStrings(words_help.basic, output.written());
    try expectStack(machine, &.{ 7, 7 });
    output.len = 0;
    try machine.interpretLine("S\\\" HELP  \\n SWAP\" EVALUATE S\\\" HELP DUP\\nOVER\" EVALUATE");
    try std.testing.expectEqualStrings(words_help.basic ++ "DUP ( x -- x x )\n  Copy the top cell.\n" ++ (if (@import("build_options").extension) "  worker: allowed\n" else "") ++ "", output.written());
    try expectStack(machine, &.{ 7, 7, 7 });
    output.len = 0;
    try machine.interpretLine(": H HELP ; H SWAP H");
    try std.testing.expectEqualStrings("SWAP ( x1 x2 -- x2 x1 )\n  Exchange the top two cells.\n" ++ (if (@import("build_options").extension) "  worker: allowed\n" else "") ++ "" ++ words_help.basic, output.written());
    try std.testing.expectError(error.UnknownWord, machine.interpretLine("H NO-SUCH-WORD 1"));
    machine.report(error.UnknownWord);
    try expectStack(machine, &.{});
}

test "LICENSE shows the MIT License and the CORE-MATH notices with LF line ends before the host" {
    try support.skipWithout(&.{.help});
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);

    try machine.interpretLine("LICENSE");
    const text = output.written();
    try std.testing.expect(std.mem.startsWith(u8, text, "MIT License\n"));
    try std.testing.expect(std.mem.indexOf(u8, text, "Copyright (c) 2026 fukuyori") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "## CORE-MATH") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "Paul Zimmermann and Tom Hubrecht") != null);
    try std.testing.expect(std.mem.indexOfScalar(u8, text, '\r') == null);
}

test "HELP worker policy uses the documented builtin independently of search order" {
    try support.skipWithout(&.{ .help, .extension });
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);
    try machine.interpretLine("REQUIRE-EXTENSION HELP HOST-OS");
    try std.testing.expect(std.mem.indexOf(u8, output.written(), "worker: forbidden") != null);
    output.len = 0;
    try machine.interpretLine("ALSO EXTENSION HELP HOST-OS");
    try std.testing.expect(std.mem.indexOf(u8, output.written(), "worker: forbidden") != null);
    output.len = 0;
    try machine.interpretLine(": DUP EXECUTE ;");
    output.len = 0;
    try machine.interpretLine("HELP DUP");
    try std.testing.expect(std.mem.indexOf(u8, output.written(), "Copy the top cell") == null);
    try std.testing.expect(std.mem.indexOf(u8, output.written(), "worker: depends on definition") != null);
}

test "HELP distinguishes runtime loop access from immediate loop compilation" {
    try support.skipWithout(&.{ .help, .extension });
    var output = Output{};
    const machine = try createMachine(&output);
    defer destroyMachine(machine);
    for ([_][]const u8{ "I", "J", "K", "UNLOOP", "I'", "DELTA-I" }) |name| {
        var buffer: [64]u8 = undefined;
        output.len = 0;
        try machine.interpretLine(try std.fmt.bufPrint(&buffer, "HELP {s}", .{name}));
        try std.testing.expect(std.mem.indexOf(u8, output.written(), "worker: allowed") != null);
    }
    for ([_][]const u8{ "DO", "?DO", "LOOP", "+LOOP", "LEAVE", "?LEAVE", "DONE" }) |name| {
        var buffer: [64]u8 = undefined;
        output.len = 0;
        try machine.interpretLine(try std.fmt.bufPrint(&buffer, "HELP {s}", .{name}));
        try std.testing.expect(std.mem.indexOf(u8, output.written(), "worker: forbidden") != null);
    }
}
