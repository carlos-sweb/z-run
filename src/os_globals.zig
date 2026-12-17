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
const EmbedVfs = @import("embed_vfs.zig").EmbedVfs;

/// Shared ctx for every `os.*` native. Arena-allocated by `install`, so
/// its address is stable for the interpreter's lifetime.
pub const RunCtx = struct {
    interp: *Interpreter,
    io: std.Io,
    vfs: ?*const EmbedVfs = null,
};

/// Refuse to slurp files past this size rather than OOM (matches the
/// spirit of quickjs-libc's bounded loads). 256 MiB.
const max_file_bytes: std.Io.Limit = .limited(256 * 1024 * 1024);

/// Installs the `os` global: `readFile`/`writeFile` (synchronous),
/// `args` (script arguments as an array of strings), `exit(code)`.
/// Call before the first `run()`.
pub fn install(interp: *Interpreter, io: std.Io, args: []const []const u8) !void {
    return installWithVfs(interp, io, args, null);
}

pub fn installWithVfs(interp: *Interpreter, io: std.Io, args: []const []const u8, vfs: ?*const EmbedVfs) !void {
    interp.host_io = io;
    const arena = interp.arena_state.allocator();

    const ctx = try arena.create(RunCtx);
    ctx.* = .{ .interp = interp, .io = io, .vfs = vfs };

    var os_obj = try JSValue.newObject(arena);
    try os_obj.asObject().value.set("readFile", try native(arena, ctx, "readFile", osReadFile));
    try os_obj.asObject().value.set("readFileBytes", try native(arena, ctx, "readFileBytes", osReadFileBytes));
    try os_obj.asObject().value.set("embeddedFiles", try native(arena, ctx, "embeddedFiles", osEmbeddedFiles));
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
    if (rc.vfs) |vfs| {
        if (vfs.get(path)) |entry| {
            return rc.interp.gcNewString(entry.bytes);
        }
    }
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

fn osReadFileBytes(ctx: *anyopaque, allocator: Allocator, this_value: JSValue, args: []const JSValue) anyerror!JSValue {
    _ = this_value;
    const rc = runCtx(ctx);
    const path = try requireString(rc, arg(args, 0), "path");
    if (rc.vfs) |vfs| {
        if (vfs.get(path)) |entry| {
            return makeUint8Array(rc.interp, entry.bytes);
        }
    }
    const bytes = std.Io.Dir.cwd().readFileAlloc(rc.io, path, allocator, max_file_bytes) catch |err| {
        return rc.interp.throwError(.generic, "{s}: cannot read file, open '{s}'", .{ @errorName(err), path });
    };
    defer allocator.free(bytes);
    return makeUint8Array(rc.interp, bytes);
}

fn makeUint8Array(interp: *Interpreter, data: []const u8) anyerror!JSValue {
    const buf_val = try interp.gcNewArrayBuffer(data.len);
    errdefer buf_val.deinit();
    if (data.len > 0) {
        @memcpy(buf_val.asArrayBuffer().value.bytes[0..data.len], data);
    }
    return interp.gcNewTypedArray(buf_val, 0, data.len, .u8);
}

fn osEmbeddedFiles(ctx: *anyopaque, allocator: Allocator, this_value: JSValue, args: []const JSValue) anyerror!JSValue {
    _ = allocator;
    _ = this_value;
    _ = args;
    const rc = runCtx(ctx);
    var arr = try rc.interp.gcNewArray();
    if (rc.vfs) |vfs| {
        for (vfs.listKeys()) |k| {
            const s = try rc.interp.gcNewString(k);
            _ = try arr.asArray().value.push(s);
        }
    }
    return arr;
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

fn readProcSelfEnvironAlloc(io: std.Io, allocator: Allocator) ?[]u8 {
    // /proc/self/environ is a Linux procfs virtual file whose stat().st_size is 0,
    // so readFileAlloc stops at 0 bytes; stream until EOF instead.
    const file = std.Io.Dir.cwd().openFile(io, "/proc/self/environ", .{}) catch return null;
    defer file.close(io);
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    var buf: [4096]u8 = undefined;
    const max_bytes: usize = 1024 * 1024;
    while (out.items.len < max_bytes) {
        const n = file.readStreaming(io, &.{&buf}) catch |err| switch (err) {
            error.EndOfStream => break,
            else => {
                out.deinit(allocator);
                return null;
            },
        };
        if (n == 0) break;
        out.appendSlice(allocator, buf[0..n]) catch {
            out.deinit(allocator);
            return null;
        };
    }
    return out.toOwnedSlice(allocator) catch {
        out.deinit(allocator);
        return null;
    };
}

pub fn getEnvAlloc(io: std.Io, allocator: Allocator, key: [:0]const u8) ?[]u8 {
    if (builtin.os.tag == .linux and !builtin.link_libc) {
        const raw = readProcSelfEnvironAlloc(io, allocator) orelse return null;
        defer allocator.free(raw);
        var it = std.mem.splitScalar(u8, raw, 0);
        while (it.next()) |entry| {
            if (entry.len > key.len and std.mem.startsWith(u8, entry, key) and entry[key.len] == '=') {
                return allocator.dupe(u8, entry[key.len + 1 ..]) catch return null;
            }
        }
        return null;
    }
    if (builtin.link_libc) {
        const c_val = std.c.getenv(key.ptr) orelse return null;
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

    const owned_path = getEnvAlloc(rc.io, allocator, "PATH");
    defer if (owned_path) |p| allocator.free(p);
    const path_env: []const u8 = owned_path orelse if (is_windows) "" else "/usr/local/bin:/usr/bin:/bin";
    if (path_env.len == 0) return JSValue.NULL;

    const owned_home = if (!is_windows) getEnvAlloc(rc.io, allocator, "HOME") else null;
    defer if (owned_home) |h| allocator.free(h);

    const path_sep: u8 = if (is_windows) ';' else ':';
    const dir_sep: []const u8 = if (is_windows) "\\" else "/";
    const win_exts = [_][]const u8{ "", ".exe", ".cmd", ".bat", ".com" };
    const posix_exts = [_][]const u8{""};
    const exts: []const []const u8 = if (is_windows) &win_exts else &posix_exts;

    var dirs = std.mem.splitScalar(u8, path_env, path_sep);
    while (dirs.next()) |raw_dir| {
        const dir = if (raw_dir.len == 0) "." else raw_dir;
        const trimmed = std.mem.trimEnd(u8, dir, "/\\");
        var expanded_tilde: ?[]u8 = null;
        defer if (expanded_tilde) |et| allocator.free(et);
        const resolved_dir: []const u8 = if (!is_windows and owned_home != null and (std.mem.eql(u8, trimmed, "~") or std.mem.startsWith(u8, trimmed, "~/"))) blk: {
            const home = std.mem.trimEnd(u8, owned_home.?, "/");
            const suffix = if (trimmed.len > 1) trimmed[1..] else "";
            expanded_tilde = try std.mem.concat(allocator, u8, &.{ home, suffix });
            break :blk expanded_tilde.?;
        } else trimmed;
        for (exts) |ext| {
            const candidate = if (resolved_dir.len == 0)
                try std.mem.concat(allocator, u8, &.{ dir_sep, name, ext })
            else
                try std.mem.concat(allocator, u8, &.{ resolved_dir, dir_sep, name, ext });
            defer allocator.free(candidate);
            if (isExecutableFile(rc.io, candidate)) {
                return rc.interp.gcNewString(candidate);
            }
        }
    }

    return JSValue.NULL;
}
