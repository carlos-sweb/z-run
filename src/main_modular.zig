//! Modular `z-run` CLI driver: links precompiled `libzrun-core.a` / `.so`
//! plus each enabled C-ABI plugin (`libzyaml`, `libztoml`, `libzvoca`,
//! `libzargs`, `libzcrypto`) without recompiling `z-interpreter`.
const std = @import("std");
const build_options = @import("build_options");
const zrun = @import("zrun_sdk");
const cli_args = @import("cli_args.zig");
const payload = @import("payload.zig");
const compile_cmd = @import("compile_cmd.zig");
const manage_cmd = @import("manage_cmd.zig");
const sdk_cmd = @import("sdk_cmd.zig");
const zrun_version = @import("version.zig").version;

extern fn zrun_plugin_yaml_init(engine: *zrun.Engine) callconv(.c) c_int;
extern fn zrun_plugin_toml_init(engine: *zrun.Engine) callconv(.c) c_int;
extern fn zrun_plugin_voca_init(engine: *zrun.Engine) callconv(.c) c_int;
extern fn zrun_plugin_args_init(engine: *zrun.Engine) callconv(.c) c_int;
extern fn zrun_plugin_crypto_init(engine: *zrun.Engine) callconv(.c) c_int;

const usage_text =
    \\usage: z-run [options] <script.js> [args...]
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
    \\  --ts                enable TypeScript support for -e / --preload / script
    \\  --ts-strip-only     reject non-erasable TS syntax (enum, namespace, param props)
    \\  --                  treat every following argument as positional
    \\
    \\`compile` bakes a script into a standalone executable -- see
    \\`z-run compile -h` for its own options.
    \\
;

fn registerEnabledPlugins(engine: *zrun.Engine) error{PluginInitFailed}!void {
    if (comptime build_options.enable_yaml) {
        if (zrun_plugin_yaml_init(engine) != 0) return error.PluginInitFailed;
    }
    if (comptime build_options.enable_toml) {
        if (zrun_plugin_toml_init(engine) != 0) return error.PluginInitFailed;
    }
    if (comptime build_options.enable_voca) {
        if (zrun_plugin_voca_init(engine) != 0) return error.PluginInitFailed;
    }
    if (comptime build_options.enable_args) {
        if (zrun_plugin_args_init(engine) != 0) return error.PluginInitFailed;
    }
    if (comptime build_options.enable_crypto) {
        if (zrun_plugin_crypto_init(engine) != 0) return error.PluginInitFailed;
    }
}

fn configureColors(engine: *zrun.Engine, io: std.Io, env: *const std.process.Environ.Map) void {
    if (env.get("NO_COLOR")) |v| {
        if (v.len > 0) {
            engine.setConsoleColors(false, false);
            return;
        }
    }
    if (env.get("FORCE_COLOR")) |v| {
        if (v.len > 0) {
            const enable = !(std.mem.eql(u8, v, "0") or std.mem.eql(u8, v, "false"));
            engine.setConsoleColors(enable, enable);
            return;
        }
    }
    const out_tty = std.Io.File.stdout().isTty(io) catch false;
    const err_tty = std.Io.File.stderr().isTty(io) catch false;
    engine.setConsoleColors(out_tty, err_tty);
}

fn createModularEngine(
    allocator: std.mem.Allocator,
    io: std.Io,
    env: *const std.process.Environ.Map,
    script_args: []const []const u8,
) !*zrun.Engine {
    const engine = try zrun.Engine.initWithFeatures(.{
        .ts = build_options.enable_ts,
        .yaml = false,
        .toml = false,
        .crypto = false,
        .args = false,
        .voca = false,
        .os = true,
    });
    errdefer engine.deinit();

    configureColors(engine, io, env);
    try engine.setScriptArgs(allocator, script_args);
    try registerEnabledPlugins(engine);
    return engine;
}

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

    // Self-extracting payload check (`z-run compile`).
    if (try payload.tryReadEmbeddedPayload(io, gpa)) |source| {
        defer gpa.free(source);
        var payload_args_it = try std.process.Args.Iterator.initAllocator(init.minimal.args, arena);
        defer payload_args_it.deinit();
        _ = payload_args_it.skip();
        var script_args: std.ArrayList([]const u8) = .empty;
        while (payload_args_it.next()) |a| try script_args.append(arena, try arena.dupe(u8, a));

        const engine = try createModularEngine(arena, io, init.environ_map, script_args.items);
        defer engine.deinit();
        engine.eval(source) catch return 1;
        return 0;
    }

    // Reserved first-token subcommands.
    {
        var peek_it = try std.process.Args.Iterator.initAllocator(init.minimal.args, arena);
        defer peek_it.deinit();
        _ = peek_it.skip();
        if (peek_it.next()) |first| {
            if (std.mem.eql(u8, first, "compile")) {
                var rest: std.ArrayList([:0]const u8) = .empty;
                while (peek_it.next()) |a| try rest.append(arena, try arena.dupeSentinel(u8, a, 0));
                return compile_cmd.run(gpa, io, stdout, stderr, rest.items);
            }
            if (std.mem.eql(u8, first, "update")) {
                var rest: std.ArrayList([:0]const u8) = .empty;
                while (peek_it.next()) |a| try rest.append(arena, try arena.dupeSentinel(u8, a, 0));
                return manage_cmd.runUpdate(gpa, io, init.environ_map, stdout, stderr, rest.items);
            }
            if (std.mem.eql(u8, first, "uninstall")) {
                var rest: std.ArrayList([:0]const u8) = .empty;
                while (peek_it.next()) |a| try rest.append(arena, try arena.dupeSentinel(u8, a, 0));
                return manage_cmd.runUninstall(gpa, io, init.environ_map, stdout, stderr, rest.items);
            }
            if (std.mem.eql(u8, first, "sdk")) {
                var rest: std.ArrayList([:0]const u8) = .empty;
                while (peek_it.next()) |a| try rest.append(arena, try arena.dupeSentinel(u8, a, 0));
                return sdk_cmd.runSdk(gpa, io, init.environ_map, stdout, stderr, rest.items);
            }
        }
    }

    var argv_it = try std.process.Args.Iterator.initAllocator(init.minimal.args, arena);
    defer argv_it.deinit();
    _ = argv_it.skip();
    var argv_rest: std.ArrayList([:0]const u8) = .empty;
    while (argv_it.next()) |a| try argv_rest.append(arena, try arena.dupeSentinel(u8, a, 0));

    const args = try cli_args.parse(arena, argv_rest.items) orelse {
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
            try stdout.print("z-run {s}\n", .{zrun_version});
            try stdout.flush();
            return 0;
        },
        .repl => {
            try stdout.writeAll(usage_text);
            try stdout.flush();
            return 0;
        },
        .run_file => {
            const engine = try createModularEngine(arena, io, init.environ_map, args.script_args);
            defer engine.deinit();
            engine.setEngineMode(if (args.engine == .bytecode) 0 else 1);
            engine.setDisasm(args.disasm);
            engine.setTsOptions(args.force_ts, args.ts_strip_only);

            for (args.preloads) |preload_path| {
                engine.evalPreload(preload_path) catch return 1;
            }

            var flags: u32 = 0;
            if (args.force_module) flags |= zrun.FILE_FORCE_MODULE;
            if (args.force_script) flags |= zrun.FILE_FORCE_SCRIPT;
            if (args.force_ts) flags |= zrun.FILE_FORCE_TS;
            if (args.ts_strip_only) flags |= zrun.FILE_TS_STRIP_ONLY;

            engine.evalFileEx(args.script_path.?, flags) catch return 1;
            return 0;
        },
        .eval => {
            const engine = try createModularEngine(arena, io, init.environ_map, args.script_args);
            defer engine.deinit();
            engine.setEngineMode(if (args.engine == .bytecode) 0 else 1);
            engine.setDisasm(args.disasm);
            engine.setTsOptions(args.force_ts, args.ts_strip_only);

            var flags: u32 = 0;
            if (args.force_ts) flags |= zrun.EVAL_TS;
            if (args.print_result) flags |= zrun.EVAL_PRINT;
            if (args.ts_strip_only) flags |= zrun.EVAL_TS_STRIP_ONLY;

            engine.evalEx(args.eval_code.?, flags) catch return 1;
            return 0;
        },
    }
}
