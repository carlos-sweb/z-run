//! z-run's module loader: resolves RELATIVE specifiers (`./x.js`,
//! `../y.ts`, `./utils`) against the referrer's directory (pure string work via
//! std.fs.path -- no Io involved in resolution) and reads sources
//! through the host's std.Io. Bare specifiers ('lodash') are not
//! resolved -- there is no node_modules algorithm here (documented).
//!
//! TypeScript & extensionless resolution:
//! - When `-Dts=true`, `.ts`/`.mts`/`.cts` sources are automatically passed
//!   through `ts_strip.maybeStripWithOptions`, and a `.ts` referrer importing
//!   `./foo.js` falls back to `./foo.ts` when `./foo.js` does not exist.
//! - Extensionless imports (`./foo`, `./dir`) try `.ts`/`.mts`/`.js`/`.mjs`
//!   and `/index.ts`..`/index.mjs` (or `.js`/`.mjs` only when `-Dts=false`).
const std = @import("std");
const Allocator = std.mem.Allocator;
const build_options = @import("build_options");
const zinterpreter = @import("zinterpreter");
const ts_strip = @import("ts_strip.zig");
const url_cache = @import("url_cache.zig");
const embed_vfs = @import("embed_vfs.zig");

pub const LoaderCtx = struct {
    io: std.Io,
    force_ts: bool = false,
    ts_strip_only: bool = false,
    cache_dir: ?[]const u8 = null,
    vfs: ?*const embed_vfs.EmbedVfs = null,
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

    // Remote ES Module URL (`https://...`, `http://...`, or relative/origin-absolute
    // sub-imports inside a remote module). Cached in `.zrun-cache/` (SDK projects)
    // or `~/.z-run/cache/` (generic CLI).
    if (try url_cache.resolveUrl(arena, referrer, specifier)) |target_url| {
        if (lc.vfs) |vfs| {
            if (vfs.get(target_url)) |entry| {
                const eff_url = entry.final_url orelse target_url;
                var ts_diag: ts_strip.Diagnostic = .{};
                const source = ts_strip.maybeStripWithOptions(arena, eff_url, entry.bytes, .{
                    .force_ts = lc.force_ts and referrer == null,
                    .strip_only = lc.ts_strip_only,
                }, &ts_diag) catch |err| {
                    lc.last_ts_diag = ts_diag;
                    lc.last_ts_path = eff_url;
                    lc.last_ts_err = err;
                    return err;
                };
                return .{ .path = try arena.dupe(u8, eff_url), .source = source };
            }
        }
        const fetched = url_cache.fetchOrReadCached(lc.io, arena, target_url, lc.cache_dir) catch return null;
        var ts_diag: ts_strip.Diagnostic = .{};
        const source = ts_strip.maybeStripWithOptions(arena, fetched.cache_path, fetched.source, .{
            .force_ts = lc.force_ts and referrer == null,
            .strip_only = lc.ts_strip_only,
        }, &ts_diag) catch |err| {
            lc.last_ts_diag = ts_diag;
            lc.last_ts_path = fetched.final_url;
            lc.last_ts_err = err;
            return err;
        };
        return .{ .path = fetched.final_url, .source = source };
    }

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

    const raw_source = blk_src: {
        if (lc.vfs) |vfs| {
            if (try resolveFromVfs(arena, vfs, resolved, referrer)) |hit| {
                resolved = hit.path;
                break :blk_src hit.bytes;
            }
        }
        break :blk_src std.Io.Dir.cwd().readFileAlloc(lc.io, resolved, arena, max_module_bytes) catch blk: {
            // 1. Standard TypeScript ESM convention: `import ... from './foo.js'` inside a `.ts` file
            //    resolves to `./foo.ts` if `./foo.js` does not exist on disk.
            if (comptime build_options.enable_ts) {
                if (try tryTsFallback(arena, resolved, referrer)) |alt_path| {
                    if (std.Io.Dir.cwd().readFileAlloc(lc.io, alt_path, arena, max_module_bytes)) |alt_src| {
                        resolved = alt_path;
                        break :blk alt_src;
                    } else |_| {}
                }
            }
            // 2. Extensionless file or directory index resolution (`./foo` -> `./foo.ts` / `./foo/index.ts`).
            if (try tryExtensionlessFallback(lc.io, arena, resolved)) |found| {
                resolved = found.path;
                break :blk found.source;
            }
            return null;
        };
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

const VfsHit = struct {
    path: []u8,
    bytes: []const u8,
};

fn resolveFromVfs(
    arena: Allocator,
    vfs: *const embed_vfs.EmbedVfs,
    resolved: []u8,
    referrer: ?[]const u8,
) !?VfsHit {
    if (vfs.get(resolved)) |entry| {
        return .{ .path = resolved, .bytes = entry.bytes };
    }
    if (comptime build_options.enable_ts) {
        if (try tryTsFallback(arena, resolved, referrer)) |alt_path| {
            if (vfs.get(alt_path)) |entry| {
                return .{ .path = alt_path, .bytes = entry.bytes };
            }
        }
    }
    const suffixes = if (comptime build_options.enable_ts)
        [_][]const u8{ ".ts", ".mts", ".js", ".mjs", "/index.ts", "/index.mts", "/index.js", "/index.mjs" }
    else
        [_][]const u8{ ".js", ".mjs", "/index.js", "/index.mjs" };

    for (suffixes) |suffix| {
        const candidate = try std.fmt.allocPrint(arena, "{s}{s}", .{ resolved, suffix });
        if (vfs.get(candidate)) |entry| {
            return .{ .path = candidate, .bytes = entry.bytes };
        }
    }
    return null;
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

const ResolvedFile = struct {
    path: []u8,
    source: []u8,
};

fn tryExtensionlessFallback(io: std.Io, arena: Allocator, resolved: []const u8) !?ResolvedFile {
    const suffixes = if (comptime build_options.enable_ts)
        [_][]const u8{ ".ts", ".mts", ".js", ".mjs", "/index.ts", "/index.mts", "/index.js", "/index.mjs" }
    else
        [_][]const u8{ ".js", ".mjs", "/index.js", "/index.mjs" };

    for (suffixes) |suffix| {
        const candidate = try std.fmt.allocPrint(arena, "{s}{s}", .{ resolved, suffix });
        if (std.Io.Dir.cwd().readFileAlloc(io, candidate, arena, max_module_bytes)) |src| {
            return .{ .path = candidate, .source = src };
        } else |_| {}
    }
    return null;
}
