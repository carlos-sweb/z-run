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
pub const cli_args = @import("cli_args.zig");
pub const ts_strip = @import("ts_strip.zig");

pub const install = os_globals.install;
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

/// Keep in sync with build.zig.zon's `.version` by hand -- no build-time
/// plumbing for a single string.
pub const version = "0.1.35";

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
}
