//! The `os` global -- z-run's host bindings, QuickJS-libc-style: the
//! engine (z-interpreter) knows nothing about files; this module installs
//! a plain `os` object (like `console`/`Math`) whose natives do
//! synchronous file I/O through the host's `std.Io` instance. Async fs /
//! timers / the event loop arrive with Etapa C and will live here too.
const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const zinterpreter = @import("zinterpreter");
const zvalue = @import("zvalue");
const JSValue = zvalue.JSValue;
const Interpreter = zinterpreter.Interpreter;

/// Shared ctx for every `os.*` native. Arena-allocated by `install`, so
/// its address is stable for the interpreter's lifetime.
pub const RunCtx = struct {
    interp: *Interpreter,
    io: std.Io,
};

/// Refuse to slurp files past this size rather than OOM (matches the
/// spirit of quickjs-libc's bounded loads). 256 MiB.
const max_file_bytes: std.Io.Limit = .limited(256 * 1024 * 1024);

/// Installs the `os` global: `readFile`/`writeFile` (synchronous),
/// `args` (script arguments as an array of strings), `exit(code)`.
/// Call before the first `run()`.
pub fn install(interp: *Interpreter, io: std.Io, args: []const []const u8) !void {
    interp.host_io = io;
    const arena = interp.arena_state.allocator();

    const ctx = try arena.create(RunCtx);
    ctx.* = .{ .interp = interp, .io = io };

    var os_obj = try JSValue.newObject(arena);
    try os_obj.asObject().value.set("readFile", try native(arena, ctx, "readFile", osReadFile));
    try os_obj.asObject().value.set("writeFile", try native(arena, ctx, "writeFile", osWriteFile));
    try os_obj.asObject().value.set("which", try native(arena, ctx, "which", osWhich));
    try os_obj.asObject().value.set("exit", try native(arena, ctx, "exit", osExit));

    var args_arr = try JSValue.newArray(arena);
    for (args) |a| {
        _ = try args_arr.asArray().value.push(try JSValue.newString(arena, a));
    }
    try os_obj.asObject().value.set("args", args_arr);

    try interp.defineGlobal("os", os_obj);
}

const NativeFn = *const fn (ctx: *anyopaque, allocator: Allocator, this_value: JSValue, args: []const JSValue) anyerror!JSValue;

fn native(arena: Allocator, ctx: *RunCtx, name: []const u8, call_fn: NativeFn) !JSValue {
    return JSValue.newFunction(arena, .{ .ctx = ctx, .name = name, .call = call_fn });
}

fn runCtx(ctx: *anyopaque) *RunCtx {
    return @ptrCast(@alignCast(ctx));
}

fn arg(args: []const JSValue, i: usize) JSValue {
    return if (i < args.len) args[i] else JSValue.UNDEFINED;
}

/// The one string-argument rule every fs native shares: a non-string
/// path/content is a catchable TypeError, not a coercion (narrow and
/// explicit beats silently stringifying an object into a filename).
fn requireString(rc: *RunCtx, v: JSValue, what: []const u8) anyerror![]const u8 {
    if (!v.isString()) return rc.interp.throwError(.type_error, "{s} must be a string", .{what});
    return v.asString().value.data;
}

fn osReadFile(ctx: *anyopaque, allocator: Allocator, this_value: JSValue, args: []const JSValue) anyerror!JSValue {
    _ = this_value;
    const rc = runCtx(ctx);
    const path = try requireString(rc, arg(args, 0), "path");
    const bytes = std.Io.Dir.cwd().readFileAlloc(rc.io, path, allocator, max_file_bytes) catch |err| {
        // Node-flavored message ("ENOENT: no such file or directory,
        // open 'x'") built from the Zig error name -- catchable in JS.
        return rc.interp.throwError(.generic, "{s}: cannot read file, open '{s}'", .{ @errorName(err), path });
    };
    defer allocator.free(bytes);
    // gcNewString, not a raw JSValue.newString -- same GC-tracking gap
    // JSON.parse/YAML.parse had (see Interpreter.gcAdoptTree's doc
    // comment): an untracked value is invisible to freeAllGcNodes() and
    // leaks unless the script's own refcounting happens to free it.
    return rc.interp.gcNewString(bytes);
}

fn osWriteFile(ctx: *anyopaque, allocator: Allocator, this_value: JSValue, args: []const JSValue) anyerror!JSValue {
    _ = allocator;
    _ = this_value;
    const rc = runCtx(ctx);
    const path = try requireString(rc, arg(args, 0), "path");
    const contents: []const u8 = switch (arg(args, 1).unpack()) {
        .string => |s| s.value.data,
        .typed_array => |box| blk: {
            const ta = &box.value;
            const buf = &ta.owner.asArrayBuffer().value;
            if (buf.isDetached()) {
                return rc.interp.throwError(.type_error, "contents TypedArray buffer is detached", .{});
            }
            if (ta.isOutOfBounds()) {
                return rc.interp.throwError(.type_error, "contents TypedArray view is out of bounds", .{});
            }
            break :blk buf.bytes[ta.byte_offset..][0..ta.byteLength()];
        },
        .array_buffer => |box| blk: {
            const buf = &box.value;
            if (buf.isDetached()) {
                return rc.interp.throwError(.type_error, "contents ArrayBuffer is detached", .{});
            }
            break :blk buf.bytes;
        },
        else => return rc.interp.throwError(.type_error, "contents must be a string, TypedArray, or ArrayBuffer", .{}),
    };
    std.Io.Dir.cwd().writeFile(rc.io, .{ .sub_path = path, .data = contents }) catch |err| {
        return rc.interp.throwError(.generic, "{s}: cannot write file, open '{s}'", .{ @errorName(err), path });
    };
    return JSValue.UNDEFINED;
}

fn osExit(ctx: *anyopaque, allocator: Allocator, this_value: JSValue, args: []const JSValue) anyerror!JSValue {
    _ = allocator;
    _ = this_value;
    _ = ctx;
    const code: u8 = switch (arg(args, 0).unpack()) {
        .number => |n| if (n >= 0 and n <= 255) @intFromFloat(n) else 1,
        .undefined => 0,
        else => 1,
    };
    std.process.exit(code);
}

fn isExecutableFile(io: std.Io, path: []const u8) bool {
    const st = std.Io.Dir.cwd().statFile(io, path, .{}) catch return false;
    if (st.kind != .file) return false;
    if (builtin.os.tag == .windows) return true;
    std.Io.Dir.cwd().access(io, path, .{ .execute = true }) catch return false;
    return true;
}

fn getPathEnvAlloc(io: std.Io, allocator: Allocator) ?[]u8 {
    if (builtin.os.tag == .linux and !builtin.link_libc) {
        const raw = std.Io.Dir.cwd().readFileAlloc(io, "/proc/self/environ", allocator, .limited(1024 * 1024)) catch return null;
        defer allocator.free(raw);
        var it = std.mem.splitScalar(u8, raw, 0);
        while (it.next()) |entry| {
            if (std.mem.startsWith(u8, entry, "PATH=")) {
                return allocator.dupe(u8, entry[5..]) catch return null;
            }
        }
        return null;
    }
    if (builtin.link_libc) {
        const c_val = std.c.getenv("PATH") orelse return null;
        return allocator.dupe(u8, std.mem.span(c_val)) catch return null;
    }
    return null;
}

fn osWhich(ctx: *anyopaque, allocator: Allocator, this_value: JSValue, args: []const JSValue) anyerror!JSValue {
    _ = this_value;
    const rc = runCtx(ctx);
    const name = try requireString(rc, arg(args, 0), "name");
    if (name.len == 0) return JSValue.NULL;

    const is_windows = builtin.os.tag == .windows;
    const has_sep = std.mem.indexOfScalar(u8, name, '/') != null or
        (is_windows and std.mem.indexOfScalar(u8, name, '\\') != null);

    // Explicit path (e.g. "/usr/bin/ls" or "./tool")
    if (has_sep) {
        if (isExecutableFile(rc.io, name)) {
            return rc.interp.gcNewString(name);
        }
        return JSValue.NULL;
    }

    const owned_path = getPathEnvAlloc(rc.io, allocator);
    defer if (owned_path) |p| allocator.free(p);
    const path_env: []const u8 = owned_path orelse if (is_windows) "" else "/usr/local/bin:/usr/bin:/bin";
    if (path_env.len == 0) return JSValue.NULL;

    const path_sep: u8 = if (is_windows) ';' else ':';
    const dir_sep: []const u8 = if (is_windows) "\\" else "/";
    const win_exts = [_][]const u8{ "", ".exe", ".cmd", ".bat", ".com" };
    const posix_exts = [_][]const u8{""};
    const exts: []const []const u8 = if (is_windows) &win_exts else &posix_exts;

    var dirs = std.mem.splitScalar(u8, path_env, path_sep);
    while (dirs.next()) |raw_dir| {
        const dir = if (raw_dir.len == 0) "." else raw_dir;
        const trimmed = std.mem.trimEnd(u8, dir, "/\\");
        for (exts) |ext| {
            const candidate = if (trimmed.len == 0)
                try std.mem.concat(allocator, u8, &.{ dir_sep, name, ext })
            else
                try std.mem.concat(allocator, u8, &.{ trimmed, dir_sep, name, ext });
            defer allocator.free(candidate);
            if (isExecutableFile(rc.io, candidate)) {
                return rc.interp.gcNewString(candidate);
            }
        }
    }

    return JSValue.NULL;
}
