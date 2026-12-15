//! z-run embedded-script entry point (build-time `@embedFile`): builds a
//! self-contained binary that runs ONE JS script baked in at compile time.
//! Produced by `zig build -Dscript=file.js -Dname=app`. Unlike main.zig it
//! reads no script path from argv -- all of argv[1..] are the script's own
//! args (exposed via the `os` global). Single-file: run as a script (the
//! engine is always-strict); `import`/`export` are not resolved.
const std = @import("std");
const zinterpreter = @import("zinterpreter");
const zrun = @import("zrun");

/// The JS source baked into this binary. `build.zig` maps the anonymous
/// import "embedded_script" to the file given via -Dscript.
const embedded_source = @embedFile("embedded_script");

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const gpa = init.gpa;
    const arena = init.arena.allocator();

    var stderr_buf: [4096]u8 = undefined;
    var stderr_writer = std.Io.File.stderr().writer(io, &stderr_buf);
    const stderr = &stderr_writer.interface;

    // No script-path argument here: every argv[1..] is a script arg.
    var args_it = try std.process.Args.Iterator.initAllocator(init.minimal.args, arena);
    defer args_it.deinit();
    _ = args_it.skip(); // argv[0]
    var script_args: std.ArrayList([]const u8) = .empty;
    while (args_it.next()) |a| try script_args.append(arena, try arena.dupe(u8, a));

    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writer(io, &stdout_buf);
    const stdout = &stdout_writer.interface;

    var interp = try zinterpreter.Interpreter.init(gpa, stdout);
    interp.console_error_writer = stderr;
    zrun.configureConsoleColors(&interp, io, init.environ_map);
    defer interp.deinit();
    try zrun.install(&interp, io, script_args.items);
    try zrun.installYaml(&interp);
    try zrun.installToml(&interp);
    try zrun.installCrypto(&interp, io);
    try zrun.installArgsParser(&interp);

    _ = zrun.evalSource(&interp, embedded_source) catch |err| {
        try stdout.flush();
        try zrun.printFailure(arena, stderr, err, interp.pending_exception);
        try stderr.flush();
        return 1;
    };

    try stdout.flush();
    try stderr.flush();
    return 0;
}
