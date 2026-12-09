//! z-run's module loader: resolves RELATIVE specifiers (`./x.js`,
//! `../y.ts`) against the referrer's directory (pure string work via
//! std.fs.path -- no Io involved in resolution) and reads sources
//! through the host's std.Io. Bare specifiers ('lodash') are not
//! resolved -- there is no node_modules algorithm here (documented).
//!
//! TypeScript support: `.ts`/`.mts`/`.cts` sources are automatically passed
//! through `ts_strip.maybeStrip`, and a `.ts` referrer importing `./foo.js`
//! falls back to `./foo.ts` when `./foo.js` does not exist (standard TS ESM).
const std = @import("std");
const Allocator = std.mem.Allocator;
const zinterpreter = @import("zinterpreter");
const ts_strip = @import("ts_strip.zig");

pub const LoaderCtx = struct {
    io: std.Io,
    force_ts: bool = false,
    ts_strip_only: bool = false,
    last_ts_diag: ts_strip.Diagnostic = .{},
    last_ts_path: ?[]const u8 = null,
    last_ts_err: ?ts_strip.Error = null,
};

const max_module_bytes: std.Io.Limit = .limited(64 * 1024 * 1024);

pub fn loader(ctx: *LoaderCtx) zinterpreter.ModuleLoader {
    return .{ .ctx = ctx, .load = load };
}

fn load(ctx: *anyopaque, arena: Allocator, specifier: []const u8, referrer: ?[]const u8) anyerror!?zinterpreter.LoadedModule {
    const lc: *LoaderCtx = @ptrCast(@alignCast(ctx));

    var resolved = blk: {
        if (std.fs.path.isAbsolute(specifier)) {
            break :blk try arena.dupe(u8, specifier);
        }
        const is_relative = std.mem.startsWith(u8, specifier, "./") or std.mem.startsWith(u8, specifier, "../");
        // Bare specifiers only make sense for the entry (a plain
        // `z-run foo.js` from the cwd); imports must be relative.
        if (!is_relative and referrer != null) return null;
        const base = if (referrer) |r| std.fs.path.dirname(r) orelse "." else ".";
        break :blk try std.fs.path.resolve(arena, &.{ base, specifier });
    };

    const raw_source = std.Io.Dir.cwd().readFileAlloc(lc.io, resolved, arena, max_module_bytes) catch blk: {
        // Standard TypeScript ESM convention: `import ... from './foo.js'` inside a `.ts` file
        // resolves to `./foo.ts` if `./foo.js` does not exist on disk.
        if (try tryTsFallback(arena, resolved, referrer)) |alt_path| {
            const alt_src = std.Io.Dir.cwd().readFileAlloc(lc.io, alt_path, arena, max_module_bytes) catch return null;
            resolved = alt_path;
            break :blk alt_src;
        }
        return null;
    };

    var ts_diag: ts_strip.Diagnostic = .{};
    const source = ts_strip.maybeStripWithOptions(arena, resolved, raw_source, .{
        .force_ts = lc.force_ts and referrer == null,
        .strip_only = lc.ts_strip_only,
    }, &ts_diag) catch |err| {
        lc.last_ts_diag = ts_diag;
        lc.last_ts_path = resolved;
        lc.last_ts_err = err;
        return err;
    };
    return .{ .path = resolved, .source = source };
}

fn tryTsFallback(arena: Allocator, resolved: []const u8, referrer: ?[]const u8) !?[]u8 {
    const ref = referrer orelse return null;
    if (!ts_strip.isTypeScriptPath(ref)) return null;
    const replacements = [_][2][]const u8{
        .{ ".js", ".ts" },
        .{ ".mjs", ".mts" },
        .{ ".cjs", ".cts" },
    };
    for (replacements) |pair| {
        if (std.mem.endsWith(u8, resolved, pair[0])) {
            const stem = resolved[0 .. resolved.len - pair[0].len];
            return try std.fmt.allocPrint(arena, "{s}{s}", .{ stem, pair[1] });
        }
    }
    return null;
}
