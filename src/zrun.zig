const std = @import("std");
const zvalue = @import("zvalue");
const os_globals = @import("os_globals.zig");
const module_loader = @import("module_loader.zig");
const yaml_globals = @import("yaml_globals.zig");
const toml_globals = @import("toml_globals.zig");
const crypto_globals = @import("crypto_globals.zig");
const args_globals = @import("args_globals.zig");
pub const payload = @import("payload.zig");
pub const compile_cmd = @import("compile_cmd.zig");
pub const manage_cmd = @import("manage_cmd.zig");
pub const sdk_cmd = @import("sdk_cmd.zig");
pub const sdk_plugins = @import("sdk_plugins.zig");
pub const cli_args = @import("cli_args.zig");
pub const ts_strip = @import("ts_strip.zig");
pub const url_cache = @import("url_cache.zig");
pub const embed_vfs = @import("embed_vfs.zig");
pub const EmbedVfs = embed_vfs.EmbedVfs;

pub const install = os_globals.install;
pub const installWithVfs = os_globals.installWithVfs;
pub const RunCtx = os_globals.RunCtx;
pub const LoaderCtx = module_loader.LoaderCtx;
pub const loader = module_loader.loader;
/// Installs the `YAML` global (`YAML.parse`/`YAML.stringify`) -- a separate
/// call from `install` since it needs no io/args, only the interpreter.
pub const installYaml = yaml_globals.install;
/// Installs the `TOML` global (`TOML.parse`/`TOML.stringify`) -- same
/// contract as `installYaml`.
pub const installToml = toml_globals.install;
/// Attaches `os.crypto` (alias to the native `Crypto` global) onto the
/// ALREADY-installed `os` global and binds `interp.host_io` -- call after
/// `install`, not standalone.
pub const installCrypto = crypto_globals.install;
/// Attaches `os.argsParser` (alias to `ParseArgs.simple`) onto the
/// ALREADY-installed `os` global -- same contract as `installCrypto`.
pub const installArgsParser = args_globals.install;

pub const build_options = @import("build_options");
pub const version = @import("version.zig").version;

/// Configures `interp.console_color` and `interp.console_error_color` based on
/// TTY detection and standard `NO_COLOR` / `FORCE_COLOR` environment variables.
pub fn configureConsoleColors(
    interp: *@import("zinterpreter").Interpreter,
    io: std.Io,
    env: *const std.process.Environ.Map,
) void {
    if (env.get("NO_COLOR")) |v| {
        if (v.len > 0) {
            interp.console_color = false;
            interp.console_error_color = false;
            return;
        }
    }
    if (env.get("FORCE_COLOR")) |v| {
        if (v.len > 0) {
            const enable = !(std.mem.eql(u8, v, "0") or std.mem.eql(u8, v, "false"));
            interp.console_color = enable;
            interp.console_error_color = enable;
            return;
        }
    }
    interp.console_color = std.Io.File.stdout().isTty(io) catch false;
    interp.console_error_color = std.Io.File.stderr().isTty(io) catch false;
}

/// Report a pending JS exception when present; otherwise classify the Zig
/// failure without turning resource or engine failures into SyntaxError.
pub fn printFailure(allocator: std.mem.Allocator, stderr: *std.Io.Writer, err: anyerror, pending_exception: ?zvalue.JSValue) !void {
    if (pending_exception) |ex| return printUncaught(allocator, stderr, ex);
    try stderr.print("{s}: {s}\n", .{ failureLabel(err), @errorName(err) });
}

fn isSyntaxFailure(err: anyerror, pending_exception: ?zvalue.JSValue) bool {
    if (pending_exception) |ex| {
        return switch (ex.unpack()) {
            .@"error" => |box| std.mem.eql(u8, box.value.kind.name(), "SyntaxError"),
            else => false,
        };
    }
    return std.mem.eql(u8, failureLabel(err), "SyntaxError");
}

fn mayNeedModuleMode(source: []const u8) bool {
    return std.mem.indexOf(u8, source, "await") != null or
        std.mem.indexOf(u8, source, "import") != null or
        std.mem.indexOf(u8, source, "export") != null;
}

const InMemoryEvalLoader = struct {
    specifier: []const u8,
    source: []const u8,
    fallback: ?@import("zinterpreter").ModuleLoader,

    fn load(
        ctx: *anyopaque,
        arena: std.mem.Allocator,
        specifier: []const u8,
        referrer: ?[]const u8,
    ) anyerror!?@import("zinterpreter").LoadedModule {
        const self: *InMemoryEvalLoader = @ptrCast(@alignCast(ctx));
        if (referrer == null and std.mem.eql(u8, specifier, self.specifier)) {
            return .{
                .path = try arena.dupe(u8, self.specifier),
                .source = try arena.dupe(u8, self.source),
            };
        }
        if (self.fallback) |fb| {
            return fb.load(fb.ctx, arena, specifier, referrer);
        }
        return null;
    }
};

var eval_module_counter: std.atomic.Value(u64) = .init(0);

/// Evaluates JS source as a classic script first (preserving completion value
/// for `-p` / REPL and zero overhead for normal scripts). If parsing fails
/// with SyntaxError and the source contains `await` / `import` / `export`,
/// transparently retries as an ES Module so top-level `await` works in `-e`,
/// `z-run sdk`, standalone compiled binaries, and the REPL.
pub fn evalSource(interp: *@import("zinterpreter").Interpreter, source: []const u8) anyerror!zvalue.JSValue {
    return interp.run(source) catch |err| {
        if (!isSyntaxFailure(err, interp.pending_exception) or !mayNeedModuleMode(source)) {
            return err;
        }
        if (interp.pending_exception) |ex| {
            ex.deinit();
            interp.pending_exception = null;
        }
        const id = eval_module_counter.fetchAdd(1, .monotonic);
        var spec_buf: [64]u8 = undefined;
        const spec = std.fmt.bufPrint(&spec_buf, "<eval#{d}>", .{id}) catch "<eval#0>";
        const prev_loader = interp.module_loader;
        var mem_loader = InMemoryEvalLoader{
            .specifier = spec,
            .source = source,
            .fallback = prev_loader,
        };
        interp.setModuleLoader(.{ .ctx = &mem_loader, .load = InMemoryEvalLoader.load });
        defer interp.module_loader = prev_loader;
        return interp.runModuleStrict(spec);
    };
}

/// Evaluates a script file in auto mode: runs `runModule` first, and if
/// script-mode parsing rejects top-level `await`, transparently retries via
/// `runModuleStrict` (same detection strategy as Bun / Node detect-module).
pub fn runFileAuto(
    interp: *@import("zinterpreter").Interpreter,
    script_path: []const u8,
    script_source: []const u8,
) anyerror!zvalue.JSValue {
    if (std.mem.endsWith(u8, script_path, ".mts") or std.mem.endsWith(u8, script_path, ".mjs")) {
        return interp.runModuleStrict(script_path);
    }
    return interp.runModule(script_path) catch |err| {
        if (!isSyntaxFailure(err, interp.pending_exception) or !mayNeedModuleMode(script_source)) {
            return err;
        }
        if (interp.pending_exception) |ex| {
            ex.deinit();
            interp.pending_exception = null;
        }
        return interp.runModuleStrict(script_path);
    };
}

fn failureLabel(err: anyerror) []const u8 {
    switch (err) {
        error.SyntaxError, error.ParseError => return "SyntaxError",
        error.OutOfMemory => return "Out of memory",
        error.IoError => return "I/O error",
        error.StepLimitExceeded => return "Execution step limit exceeded",
        error.UnsupportedFeature, error.NotImplemented => return "Unsupported feature",
        else => {},
    }
    // ParseError includes allocator failures: classify those above first.
    inline for (@typeInfo(@import("zfunctions").ParseError).error_set.error_names.?) |name| {
        if (std.mem.eql(u8, @errorName(err), name)) return "SyntaxError";
    }
    return "Engine error";
}

/// Formats an uncaught top-level exception the same way in every entry
/// point (script file, `-e`, REPL) so error output never drifts between
/// them.
pub fn printUncaught(allocator: std.mem.Allocator, stderr: *std.Io.Writer, ex: zvalue.JSValue) !void {
    switch (ex.unpack()) {
        .@"error" => |box| try stderr.print("Uncaught {s}: {s}\n", .{ box.value.kind.name(), box.value.message }),
        .string => |box| try stderr.print("Uncaught '{s}'\n", .{box.value.data}),
        .number => |n| try stderr.print("Uncaught {d}\n", .{n}),
        else => {
            var buf: std.ArrayList(u8) = .empty;
            defer buf.deinit(allocator);
            const zinterpreter = @import("zinterpreter");
            zinterpreter.inspect.inspect(allocator, &buf, ex) catch {
                try stderr.print("Uncaught [{s}]\n", .{ex.typeOf()});
                return;
            };
            try stderr.print("Uncaught {s}\n", .{buf.items});
        },
    }
}

test {
    _ = @import("os_globals.zig");
    _ = @import("module_loader.zig");
    _ = @import("yaml_globals.zig");
    _ = @import("toml_globals.zig");
    _ = @import("crypto_globals.zig");
    _ = @import("args_globals.zig");
    _ = @import("ts_strip.zig");
    _ = @import("url_cache.zig");
    _ = @import("embed_vfs.zig");
    _ = @import("sdk_plugins.zig");
}
