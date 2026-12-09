//! Optional TypeScript type-stripping bridge (`-Dts`, default `true`).
//!
//! When `-Dts=false`, `z-ts` is never fetched, built, or linked; JS files run
//! with zero overhead and `--ts` reports `error.TypeScriptDisabled`.
const std = @import("std");
const Allocator = std.mem.Allocator;
const build_options = @import("build_options");
const zts = if (build_options.enable_ts) @import("zts") else void;

pub const Diagnostic = struct {
    line: u32 = 0,
    column: u32 = 0,
    message: []const u8 = "",
};

pub const Error = error{
    OutOfMemory,
    LexError,
    UnsupportedSyntax,
    UnexpectedToken,
    TypeScriptDisabled,
};

pub fn isTypeScriptPath(path: []const u8) bool {
    if (comptime build_options.enable_ts) {
        return zts.isTypeScriptPath(path);
    }
    return std.mem.endsWith(u8, path, ".ts") or
        std.mem.endsWith(u8, path, ".mts") or
        std.mem.endsWith(u8, path, ".cts");
}

pub const Options = struct {
    force_ts: bool = false,
    /// When false (default in z-run, matching Bun/Deno), transforms `enum`,
    /// constructor parameter properties, and `namespace` automatically.
    /// When true (`--ts-strip-only`, matching Node's default), rejects them.
    strip_only: bool = false,
};

/// Strips/transforms TypeScript syntax when `force_ts` is true or `path` ends with
/// `.ts`/`.mts`/`.cts`. For plain JS paths without `force_ts`, returns `source`
/// unchanged with zero allocation.
pub fn maybeStrip(
    allocator: Allocator,
    path: []const u8,
    source: []const u8,
    force_ts: bool,
    diag: ?*Diagnostic,
) Error![]const u8 {
    return maybeStripWithOptions(allocator, path, source, .{ .force_ts = force_ts }, diag);
}

pub fn maybeStripWithOptions(
    allocator: Allocator,
    path: []const u8,
    source: []const u8,
    opts: Options,
    diag: ?*Diagnostic,
) Error![]const u8 {
    if (!opts.force_ts and !isTypeScriptPath(path)) return source;
    if (comptime !build_options.enable_ts) {
        if (diag) |d| {
            d.* = .{ .line = 1, .column = 1, .message = "TypeScript support was disabled at build time (-Dts=false)" };
        }
        return error.TypeScriptDisabled;
    }
    var inner_diag: zts.Diagnostic = .{};
    const stripped = zts.stripTypesWithOptions(allocator, source, .{
        .erasable_only = opts.strip_only,
        .diagnostic = &inner_diag,
    }) catch |err| {
        if (diag) |d| {
            d.* = .{
                .line = inner_diag.line,
                .column = inner_diag.column,
                .message = inner_diag.message,
            };
        }
        return err;
    };
    return stripped;
}

pub fn printError(stderr: *std.Io.Writer, path: []const u8, err: Error, diag: Diagnostic) !void {
    if (diag.message.len > 0 and diag.line > 0) {
        try stderr.print("TypeScriptError: {s} ({s}:{d}:{d})\n", .{ diag.message, path, diag.line, diag.column });
    } else if (diag.message.len > 0) {
        try stderr.print("TypeScriptError: {s} ({s})\n", .{ diag.message, path });
    } else {
        try stderr.print("TypeScriptError: {s} ({s})\n", .{ @errorName(err), path });
    }
}
