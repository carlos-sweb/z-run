//! z-run: minimal script runtime for the z-* engine.
//! `z-run <script.js> [args...]` -- reads the script, runs it with the
//! `os` global installed (synchronous fs, script args), console on real
//! stdout. Also supports `-e/--eval <code>` (optionally `-p/--print`),
//! a REPL (no script/`-e` given), `-v/--version`, `-h/--help`,
//! `compile <script.js> -o <output>` (bake a standalone binary, see
//! `compile_cmd.zig`). Exit codes: 0 ok, 1 uncaught exception / parse
//! error / usage.
const std = @import("std");
const zinterpreter = @import("zinterpreter");
const zvalue = @import("zvalue");
const zrun = @import("zrun");
const repl = @import("repl.zig");

const max_script_bytes: std.Io.Limit = .limited(64 * 1024 * 1024);

const usage_text =
    \\usage: z-run [options] [script.js] [args...]
    \\       z-run compile <script.js> -o <output> [-f]
    \\       z-run update [--version <tag>] [-f]
    \\       z-run uninstall [-y] [--keep-path]
    \\       z-run sdk <init|build|run|update> [options]
    \\
    \\options:
    \\  -e, --eval <code>   evaluate <code> instead of a script file
    \\  -p, --print         with -e, print the result of the evaluation
    \\  -v, --version       print the version and exit
    \\  -h, --help          print this help and exit
    \\  --engine=<eng>      execution engine: bytecode (default), ast, or tree
    \\  --disasm            print bytecode disassembly before execution
    \\  --preload <file>    evaluate <file> as a script before running the target
    \\  --module            force ES Module goal symbol for <script.js>
    \\  --script            force classic Script goal symbol for <script.js>
    \\  --ts                enable TypeScript support for -e / --preload / REPL / script
    \\  --ts-strip-only     reject non-erasable TS syntax (enum, namespace, param props)
    \\  --                  treat every following argument as positional
    \\
    \\with no script and no -e, starts a REPL.
    \\
    \\`compile` bakes a script into a standalone executable -- see
    \\`z-run compile -h` for its own options.
    \\
;

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const gpa = init.gpa;
    const arena = init.arena.allocator();

    var stderr_buf: [4096]u8 = undefined;
    var stderr_writer = std.Io.File.stderr().writer(io, &stderr_buf);
    const stderr = &stderr_writer.interface;

    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writer(io, &stdout_buf);
    const stdout = &stdout_writer.interface;

    // Self-extracting payload check (`z-run compile`, A2 -- see
    // payload.zig): if THIS binary has a script appended, run it instead
    // of behaving like normal z-run, with every argv[1..] becoming the
    // script's own args -- same contract as embed_main.zig's build-time
    // equivalent (A1). Runs on every startup, so it must stay cheap; see
    // `tryReadEmbeddedPayload`'s doc comment.
    if (try zrun.payload.tryReadEmbeddedPayload(io, gpa)) |source| {
        defer gpa.free(source);
        var payload_args_it = try std.process.Args.Iterator.initAllocator(init.minimal.args, arena);
        defer payload_args_it.deinit();
        _ = payload_args_it.skip(); // argv[0]
        var script_args: std.ArrayList([]const u8) = .empty;
        while (payload_args_it.next()) |a| try script_args.append(arena, try arena.dupe(u8, a));

        var interp = try zinterpreter.Interpreter.init(gpa, stdout);
        interp.console_error_writer = stderr;
        zrun.configureConsoleColors(&interp, io, init.environ_map);
        defer interp.deinit();
        try zrun.install(&interp, io, script_args.items);
        try zrun.installYaml(&interp);
        try zrun.installToml(&interp);
        try zrun.installCrypto(&interp, io);
        try zrun.installArgsParser(&interp);

        _ = interp.run(source) catch |err| {
            try stdout.flush();
            try zrun.printFailure(interp.arena_state.allocator(), stderr, err, interp.pending_exception);
            try stderr.flush();
            return 1;
        };

        try stdout.flush();
        try stderr.flush();
        return 0;
    }

    // `z-run compile <script.js> -o <output> [-f]`: reserved first-token
    // subcommand, dispatched before the normal flat CLI (`zrun.cli_args
    // .parse`) below. A script literally named `compile` needs
    // `z-run ./compile` or `z-run -- compile` (documented narrowing, see
    // `~/.plans/z-run-compile-a2.md`).
    {
        var peek_it = try std.process.Args.Iterator.initAllocator(init.minimal.args, arena);
        defer peek_it.deinit();
        _ = peek_it.skip(); // argv[0]
        if (peek_it.next()) |first| {
            if (std.mem.eql(u8, first, "compile")) {
                var rest: std.ArrayList([:0]const u8) = .empty;
                while (peek_it.next()) |a| try rest.append(arena, try arena.dupeSentinel(u8, a, 0));
                return zrun.compile_cmd.run(gpa, io, stdout, stderr, rest.items);
            }
            if (std.mem.eql(u8, first, "update")) {
                var rest: std.ArrayList([:0]const u8) = .empty;
                while (peek_it.next()) |a| try rest.append(arena, try arena.dupeSentinel(u8, a, 0));
                return zrun.manage_cmd.runUpdate(gpa, io, init.environ_map, stdout, stderr, rest.items);
            }
            if (std.mem.eql(u8, first, "uninstall")) {
                var rest: std.ArrayList([:0]const u8) = .empty;
                while (peek_it.next()) |a| try rest.append(arena, try arena.dupeSentinel(u8, a, 0));
                return zrun.manage_cmd.runUninstall(gpa, io, init.environ_map, stdout, stderr, rest.items);
            }
            if (std.mem.eql(u8, first, "sdk")) {
                var rest: std.ArrayList([:0]const u8) = .empty;
                while (peek_it.next()) |a| try rest.append(arena, try arena.dupeSentinel(u8, a, 0));
                return zrun.sdk_cmd.runSdk(gpa, io, init.environ_map, stdout, stderr, rest.items);
            }
        }
    }

    var argv_it = try std.process.Args.Iterator.initAllocator(init.minimal.args, arena);
    defer argv_it.deinit();
    _ = argv_it.skip(); // argv[0]
    var argv_rest: std.ArrayList([:0]const u8) = .empty;
    while (argv_it.next()) |a| try argv_rest.append(arena, try arena.dupeSentinel(u8, a, 0));

    const args = try zrun.cli_args.parse(arena, argv_rest.items) orelse {
        try stderr.writeAll(usage_text);
        try stderr.flush();
        return 1;
    };

    switch (args.mode) {
        .help => {
            try stdout.writeAll(usage_text);
            try stdout.flush();
            return 0;
        },
        .version => {
            try stdout.print("z-run {s}\n", .{zrun.version});
            try stdout.flush();
            return 0;
        },
        .run_file => {
            const script_path = args.script_path.?;
            // Existence check up front for a clean CLI error (the loader's
            // not-found becomes a JS-level error otherwise).
            const script_source = std.Io.Dir.cwd().readFileAlloc(io, script_path, arena, max_script_bytes) catch |err| {
                try stderr.print("z-run: {t}: cannot open '{s}'\n", .{ err, script_path });
                try stderr.flush();
                return 1;
            };

            var interp = try zinterpreter.Interpreter.init(gpa, stdout);
            interp.console_error_writer = stderr;
            zrun.configureConsoleColors(&interp, io, init.environ_map);
            interp.compile_options.use_bytecode_vm = (args.engine == .bytecode);
            interp.compile_options.disasm = args.disasm;
            defer interp.deinit();
            try zrun.install(&interp, io, args.script_args);
            try zrun.installYaml(&interp);
            try zrun.installToml(&interp);
            try zrun.installCrypto(&interp, io);
            try zrun.installArgsParser(&interp);

            var loader_ctx = zrun.LoaderCtx{ .io = io, .force_ts = args.force_ts, .ts_strip_only = args.ts_strip_only };
            interp.setModuleLoader(zrun.loader(&loader_ctx));

            for (args.preloads) |preload_path| {
                const raw_preload = std.Io.Dir.cwd().readFileAlloc(io, preload_path, arena, max_script_bytes) catch |err| {
                    try stderr.print("z-run: {t}: cannot open preload '{s}'\n", .{ err, preload_path });
                    try stderr.flush();
                    return 1;
                };
                var ts_diag: zrun.ts_strip.Diagnostic = .{};
                const preload_src = zrun.ts_strip.maybeStripWithOptions(arena, preload_path, raw_preload, .{
                    .force_ts = args.force_ts,
                    .strip_only = args.ts_strip_only,
                }, &ts_diag) catch |err| {
                    try zrun.ts_strip.printError(stderr, preload_path, err, ts_diag);
                    try stderr.flush();
                    return 1;
                };
                _ = interp.runPreload(preload_src) catch |err| {
                    try stdout.flush();
                    try zrun.printFailure(interp.arena_state.allocator(), stderr, err, interp.pending_exception);
                    try stderr.flush();
                    return 1;
                };
            }

            const is_mts = std.mem.endsWith(u8, script_path, ".mts");
            const exec_res = if (args.force_module or is_mts)
                interp.runModuleStrict(script_path)
            else if (args.force_script) blk: {
                var ts_diag: zrun.ts_strip.Diagnostic = .{};
                const stripped = zrun.ts_strip.maybeStripWithOptions(arena, script_path, script_source, .{
                    .force_ts = args.force_ts,
                    .strip_only = args.ts_strip_only,
                }, &ts_diag) catch |err| {
                    try zrun.ts_strip.printError(stderr, script_path, err, ts_diag);
                    try stderr.flush();
                    return 1;
                };
                break :blk interp.runScriptFile(script_path, stripped);
            } else interp.runModule(script_path);

            _ = exec_res catch |err| {
                // console output emitted before the failure must still land,
                // in order, before the error report.
                try stdout.flush();
                if (loader_ctx.last_ts_path) |ts_path| {
                    if (loader_ctx.last_ts_err) |ts_err| {
                        try zrun.ts_strip.printError(stderr, ts_path, ts_err, loader_ctx.last_ts_diag);
                        try stderr.flush();
                        return 1;
                    }
                }
                try zrun.printFailure(interp.arena_state.allocator(), stderr, err, interp.pending_exception);
                try stderr.flush();
                return 1;
            };

            try stdout.flush();
            try stderr.flush();
            return 0;
        },
        .eval => {
            var interp = try zinterpreter.Interpreter.init(gpa, stdout);
            interp.console_error_writer = stderr;
            zrun.configureConsoleColors(&interp, io, init.environ_map);
            interp.compile_options.use_bytecode_vm = (args.engine == .bytecode);
            interp.compile_options.disasm = args.disasm;
            defer interp.deinit();
            try zrun.install(&interp, io, args.script_args);
            try zrun.installYaml(&interp);
            try zrun.installToml(&interp);
            try zrun.installCrypto(&interp, io);
            try zrun.installArgsParser(&interp);

            var ts_diag: zrun.ts_strip.Diagnostic = .{};
            const eval_src = zrun.ts_strip.maybeStripWithOptions(arena, "<eval>", args.eval_code.?, .{
                .force_ts = args.force_ts,
                .strip_only = args.ts_strip_only,
            }, &ts_diag) catch |err| {
                try zrun.ts_strip.printError(stderr, "<eval>", err, ts_diag);
                try stderr.flush();
                return 1;
            };

            const result = interp.run(eval_src) catch |err| {
                try stdout.flush();
                try zrun.printFailure(interp.arena_state.allocator(), stderr, err, interp.pending_exception);
                try stderr.flush();
                return 1;
            };

            if (args.print_result and !result.isUndefined()) {
                var buf: std.ArrayList(u8) = .empty;
                defer buf.deinit(interp.arena_state.allocator());
                try zinterpreter.inspect.inspectWithOptions(interp.arena_state.allocator(), &buf, result, .{
                    .colors = interp.console_color,
                    .quote_top_strings = true,
                });
                try stdout.writeAll(buf.items);
                try stdout.writeAll("\n");
            }

            try stdout.flush();
            try stderr.flush();
            return 0;
        },
        .repl => {
            var interp = try zinterpreter.Interpreter.init(gpa, stdout);
            interp.console_error_writer = stderr;
            zrun.configureConsoleColors(&interp, io, init.environ_map);
            interp.compile_options.use_bytecode_vm = (args.engine == .bytecode);
            interp.compile_options.disasm = args.disasm;
            defer interp.deinit();
            try zrun.install(&interp, io, args.script_args);
            try zrun.installYaml(&interp);
            try zrun.installToml(&interp);
            try zrun.installCrypto(&interp, io);
            try zrun.installArgsParser(&interp);

            return try repl.run(&interp, io, stdout, stderr, args.force_ts, args.ts_strip_only);
        },
    }
}
