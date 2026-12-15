//! Remote ES Module URL cache for `z-run` (`import ... from "https://..."`).
//!
//! Cache directory policy:
//!   1. Explicit override: `cache_dir_override` or `$ZRUN_CACHE_DIR`.
//!   2. Inside a `z-run sdk` project (`zrun.toml` or `.zrun-cache/` present in CWD):
//!      uses `./.zrun-cache` (next to `zrun.toml`).
//!   3. Generic `z-run` CLI outside an SDK project:
//!      uses `$HOME/.z-run/cache` (same `~/.z-run/` root as `~/.z-run/bin/z-run`
//!      and `~/.z-run/sdk/`), falling back to `./.zrun-cache` if `$HOME` is unset.
//!
//! Files are cached under `<slug>-<sha256_16>.<ext>` so there are never name
//! collisions across CDNs (`+esm`, `index.js`, query strings) and subsequent
//! runs are 100% offline with 0 ms network overhead.
const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const os_globals = @import("os_globals.zig");

const max_remote_bytes: Io.Limit = .limited(32 * 1024 * 1024);

pub const FetchResult = struct {
    /// Final effective URL after HTTP redirects (used as `referrer` for nested
    /// relative or origin-absolute imports inside CDN bundles).
    final_url: []u8,
    /// Raw module source bytes (owned by caller's allocator).
    source: []u8,
    /// Path on disk inside the cache directory.
    cache_path: []u8,
    /// True if served from local cache without touching the network.
    from_cache: bool,
};

pub fn isHttpUrl(s: []const u8) bool {
    return std.mem.startsWith(u8, s, "https://") or std.mem.startsWith(u8, s, "http://");
}

/// Extracts `scheme://authority` (e.g. `https://cdn.jsdelivr.net`) from a URL.
pub fn urlOrigin(url: []const u8) ?[]const u8 {
    const scheme_end = std.mem.indexOf(u8, url, "://") orelse return null;
    const after_scheme = scheme_end + 3;
    const path_start = std.mem.indexOfScalarPos(u8, url, after_scheme, '/') orelse url.len;
    return url[0..path_start];
}

/// Resolves `specifier` against an optional remote `referrer` URL.
/// Supports:
///   - Full URLs (`https://...`, `http://...`)
///   - Origin-absolute paths (`/npm/foo@1.2/+esm` emitted by jsDelivr / esm.sh)
///   - Relative paths (`./chunk.mjs`, `../utils.js`)
/// Returns `null` if neither `specifier` nor `referrer` is an HTTP(S) URL or
/// if `specifier` is a bare specifier.
pub fn resolveUrl(allocator: Allocator, referrer: ?[]const u8, specifier: []const u8) !?[]u8 {
    if (isHttpUrl(specifier)) {
        return try allocator.dupe(u8, specifier);
    }
    const base = referrer orelse return null;
    if (!isHttpUrl(base)) return null;

    const origin = urlOrigin(base) orelse return null;

    // Origin-absolute path (`/npm/pkg@1.0/+esm`)
    if (std.mem.startsWith(u8, specifier, "/") and !std.mem.startsWith(u8, specifier, "//")) {
        return try std.fmt.allocPrint(allocator, "{s}{s}", .{ origin, specifier });
    }

    // Protocol-relative (`//cdn.jsdelivr.net/...`)
    if (std.mem.startsWith(u8, specifier, "//")) {
        const scheme_end = std.mem.indexOf(u8, base, "://") orelse return null;
        return try std.fmt.allocPrint(allocator, "{s}:{s}", .{ base[0..scheme_end], specifier });
    }

    // Relative path (`./...` or `../...`)
    if (std.mem.startsWith(u8, specifier, "./") or std.mem.startsWith(u8, specifier, "../")) {
        // Strip query/fragment from base
        const base_no_q = base[0 .. std.mem.indexOfAny(u8, base, "?#") orelse base.len];
        const base_path = if (base_no_q.len > origin.len) base_no_q[origin.len..] else "/";
        const last_slash = std.mem.lastIndexOfScalar(u8, base_path, '/') orelse 0;
        const base_dir = base_path[0 .. last_slash + 1];

        // Split query/fragment from specifier
        const spec_q_idx = std.mem.indexOfAny(u8, specifier, "?#") orelse specifier.len;
        const spec_path = specifier[0..spec_q_idx];
        const spec_tail = specifier[spec_q_idx..];

        // Normalize path segments
        var segs: std.ArrayListUnmanaged([]const u8) = .empty;
        defer segs.deinit(allocator);

        var it_base = std.mem.splitScalar(u8, base_dir, '/');
        while (it_base.next()) |seg| {
            if (seg.len == 0 or std.mem.eql(u8, seg, ".")) continue;
            try segs.append(allocator, seg);
        }
        var it_spec = std.mem.splitScalar(u8, spec_path, '/');
        while (it_spec.next()) |seg| {
            if (seg.len == 0 or std.mem.eql(u8, seg, ".")) continue;
            if (std.mem.eql(u8, seg, "..")) {
                if (segs.items.len > 0) _ = segs.pop();
            } else {
                try segs.append(allocator, seg);
            }
        }

        var out: std.ArrayListUnmanaged(u8) = .empty;
        errdefer out.deinit(allocator);
        try out.appendSlice(allocator, origin);
        if (segs.items.len == 0) {
            try out.append(allocator, '/');
        } else {
            for (segs.items) |seg| {
                try out.append(allocator, '/');
                try out.appendSlice(allocator, seg);
            }
        }
        try out.appendSlice(allocator, spec_tail);
        return try out.toOwnedSlice(allocator);
    }

    return null;
}

/// Deterministic, filesystem-safe cache filename: `<slug>-<sha256_16>.<ext>`.
pub fn cacheFilenameAlloc(allocator: Allocator, url: []const u8) ![]u8 {
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(url, &digest, .{});
    const hex_all = std.fmt.bytesToHex(digest, .lower);
    const hex16 = hex_all[0..16];

    // Pick extension (preserve .ts/.mts so ts_strip knows when to strip types)
    const no_q = url[0 .. std.mem.indexOfAny(u8, url, "?#") orelse url.len];
    const ext: []const u8 = if (std.mem.endsWith(u8, no_q, ".mts"))
        ".mts"
    else if (std.mem.endsWith(u8, no_q, ".ts"))
        ".ts"
    else
        ".mjs";

    // Build readable slug from the last ~2 path segments
    const path_part = if (urlOrigin(no_q)) |orig|
        (if (no_q.len > orig.len) no_q[orig.len..] else "")
    else
        no_q;
    const trimmed_path = std.mem.trim(u8, path_part, "/");
    var slug_buf: [40]u8 = undefined;
    var slen: usize = 0;
    const start_idx = if (trimmed_path.len > 40) trimmed_path.len - 40 else 0;
    for (trimmed_path[start_idx..]) |ch| {
        if (slen >= slug_buf.len) break;
        const ok = std.ascii.isAlphanumeric(ch) or ch == '-' or ch == '.' or ch == '_';
        const mapped: u8 = if (ok) ch else '_';
        if (mapped == '_' and (slen == 0 or slug_buf[slen - 1] == '_')) continue;
        slug_buf[slen] = mapped;
        slen += 1;
    }
    const slug_trimmed = std.mem.trim(u8, slug_buf[0..slen], "._");
    const slug = if (slug_trimmed.len > 0) slug_trimmed else "mod";

    return try std.fmt.allocPrint(allocator, "{s}-{s}{s}", .{ slug, hex16, ext });
}

fn pathExists(io: Io, path: []const u8) bool {
    std.Io.Dir.cwd().access(io, path, .{}) catch return false;
    return true;
}

/// Resolves the active cache directory:
///   1. `override_dir` if provided
///   2. `$ZRUN_CACHE_DIR` if set
///   3. `.zrun-cache` if inside an SDK project (`zrun.toml` or `.zrun-cache` exists in CWD)
///   4. `$HOME/.z-run/cache` (or `%USERPROFILE%\.z-run\cache` on Windows)
///   5. Fallback `.zrun-cache`
pub fn resolveCacheDirAlloc(io: Io, allocator: Allocator, override_dir: ?[]const u8) ![]u8 {
    if (override_dir) |d| {
        if (d.len > 0) return try allocator.dupe(u8, d);
    }
    if (os_globals.getEnvAlloc(io, allocator, "ZRUN_CACHE_DIR")) |env_dir| {
        if (env_dir.len > 0) return env_dir;
        allocator.free(env_dir);
    }
    // SDK project local cache: same directory where `z-run sdk init` was run
    if (pathExists(io, "zrun.toml") or pathExists(io, ".zrun-cache")) {
        return try allocator.dupe(u8, ".zrun-cache");
    }
    // Generic z-run CLI global cache: alongside ~/.z-run/bin/z-run & ~/.z-run/sdk/
    const home_key: [:0]const u8 = if (builtin.os.tag == .windows) "USERPROFILE" else "HOME";
    if (os_globals.getEnvAlloc(io, allocator, home_key)) |home| {
        defer allocator.free(home);
        if (home.len > 0) {
            const sep = if (builtin.os.tag == .windows) "\\" else "/";
            const trimmed = std.mem.trimEnd(u8, home, "/\\");
            return try std.fmt.allocPrint(allocator, "{s}{s}.z-run{s}cache", .{ trimmed, sep, sep });
        }
    }
    return try allocator.dupe(u8, ".zrun-cache");
}

/// Loads a remote ES Module URL from the local cache if present; otherwise
/// downloads it via `curl -fsSL` (following redirects), stores it in the cache
/// directory, and returns the bytes + effective URL.
pub fn fetchOrReadCached(
    io: Io,
    allocator: Allocator,
    url: []const u8,
    override_cache_dir: ?[]const u8,
) !FetchResult {
    const cache_dir = try resolveCacheDirAlloc(io, allocator, override_cache_dir);
    defer allocator.free(cache_dir);

    const filename = try cacheFilenameAlloc(allocator, url);
    defer allocator.free(filename);

    const sep = if (builtin.os.tag == .windows) "\\" else "/";
    const cache_path = try std.fmt.allocPrint(allocator, "{s}{s}{s}", .{ cache_dir, sep, filename });
    errdefer allocator.free(cache_path);

    const url_meta_path = try std.fmt.allocPrint(allocator, "{s}.url", .{cache_path});
    defer allocator.free(url_meta_path);

    // 1. Fast path: cache hit (0 ms, 100% offline)
    if (std.Io.Dir.cwd().readFileAlloc(io, cache_path, allocator, max_remote_bytes)) |cached_src| {
        const effective = std.Io.Dir.cwd().readFileAlloc(io, url_meta_path, allocator, .limited(4096)) catch null;
        const final_url = if (effective) |e| blk: {
            const t = std.mem.trim(u8, e, " \t\r\n");
            if (isHttpUrl(t)) {
                const dup = try allocator.dupe(u8, t);
                allocator.free(e);
                break :blk dup;
            }
            allocator.free(e);
            break :blk try allocator.dupe(u8, url);
        } else try allocator.dupe(u8, url);

        return .{
            .final_url = final_url,
            .source = cached_src,
            .cache_path = cache_path,
            .from_cache = true,
        };
    } else |_| {}

    // 2. Cache miss: ensure cache directory exists and fetch via curl
    try std.Io.Dir.cwd().createDirPath(io, cache_dir);

    const tmp_path = try std.fmt.allocPrint(allocator, "{s}.tmp", .{cache_path});
    defer allocator.free(tmp_path);

    const curl_bin: []const u8 = if (builtin.os.tag == .windows) "curl.exe" else "curl";
    const run_res = std.process.run(allocator, io, .{
        .argv = &.{
            curl_bin,
            "-fsSL",
            "--max-time",
            "30",
            "-o",
            tmp_path,
            "-w",
            "%{url_effective}",
            url,
        },
        .stdout_limit = .limited(8192),
        .stderr_limit = .limited(8192),
    }) catch return error.RemoteModuleFetchFailed;
    defer allocator.free(run_res.stdout);
    defer allocator.free(run_res.stderr);

    const ok = switch (run_res.term) {
        .exited => |code| code == 0,
        else => false,
    };
    if (!ok) {
        std.Io.Dir.cwd().deleteFile(io, tmp_path) catch {};
        return error.RemoteModuleFetchFailed;
    }

    const effective_trimmed = std.mem.trim(u8, run_res.stdout, " \t\r\n");
    const final_url = try allocator.dupe(u8, if (isHttpUrl(effective_trimmed)) effective_trimmed else url);
    errdefer allocator.free(final_url);

    // Move tmp file into final cache path (overwrite if another process raced)
    std.Io.Dir.rename(std.Io.Dir.cwd(), tmp_path, std.Io.Dir.cwd(), cache_path, io) catch {
        // Fallback: read tmp and write directly
        const tmp_bytes = try std.Io.Dir.cwd().readFileAlloc(io, tmp_path, allocator, max_remote_bytes);
        defer allocator.free(tmp_bytes);
        try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = cache_path, .data = tmp_bytes });
        std.Io.Dir.cwd().deleteFile(io, tmp_path) catch {};
    };

    // Persist effective URL if redirected so offline sub-imports resolve identically
    if (!std.mem.eql(u8, final_url, url)) {
        std.Io.Dir.cwd().writeFile(io, .{ .sub_path = url_meta_path, .data = final_url }) catch {};
    }

    const source = try std.Io.Dir.cwd().readFileAlloc(io, cache_path, allocator, max_remote_bytes);
    return .{
        .final_url = final_url,
        .source = source,
        .cache_path = cache_path,
        .from_cache = false,
    };
}

test "url_cache: resolveUrl handles full, origin-absolute, and relative URLs" {
    const alloc = std.testing.allocator;

    const full = (try resolveUrl(alloc, null, "https://cdn.jsdelivr.net/npm/pp-is@2.1.0/+esm")).?;
    defer alloc.free(full);
    try std.testing.expectEqualStrings("https://cdn.jsdelivr.net/npm/pp-is@2.1.0/+esm", full);

    const orig_abs = (try resolveUrl(alloc, full, "/npm/dep@1.0.0/+esm")).?;
    defer alloc.free(orig_abs);
    try std.testing.expectEqualStrings("https://cdn.jsdelivr.net/npm/dep@1.0.0/+esm", orig_abs);

    const rel = (try resolveUrl(alloc, "https://esm.sh/pkg@1.0.0/es2022/index.mjs", "./chunk.mjs")).?;
    defer alloc.free(rel);
    try std.testing.expectEqualStrings("https://esm.sh/pkg@1.0.0/es2022/chunk.mjs", rel);

    const up = (try resolveUrl(alloc, "https://esm.sh/pkg@1.0.0/es2022/sub/a.mjs", "../b.mjs?v=1")).?;
    defer alloc.free(up);
    try std.testing.expectEqualStrings("https://esm.sh/pkg@1.0.0/es2022/b.mjs?v=1", up);

    const bare = try resolveUrl(alloc, full, "lodash");
    try std.testing.expect(bare == null);
}

test "url_cache: cacheFilenameAlloc is deterministic and preserves .ts" {
    const alloc = std.testing.allocator;
    const f1 = try cacheFilenameAlloc(alloc, "https://cdn.jsdelivr.net/npm/pp-is@2.1.0/+esm");
    defer alloc.free(f1);
    const f2 = try cacheFilenameAlloc(alloc, "https://cdn.jsdelivr.net/npm/pp-is@2.1.0/+esm");
    defer alloc.free(f2);
    try std.testing.expectEqualStrings(f1, f2);
    try std.testing.expect(std.mem.endsWith(u8, f1, ".mjs"));

    const fts = try cacheFilenameAlloc(alloc, "https://example.com/lib/mod.ts");
    defer alloc.free(fts);
    try std.testing.expect(std.mem.endsWith(u8, fts, ".ts"));
}
