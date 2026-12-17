//! Read-only in-memory Virtual Filesystem (VFS) for `z-run` SDK `[embed]`.
//!
//! Maps normalized project-relative POSIX paths (e.g. `"app.js"`, `"data/users.json"`)
//! and remote HTTPS module URLs (`"https://..."`) directly to static `@embedFile`
//! `.rodata` slices with zero data copies.
const std = @import("std");
const Allocator = std.mem.Allocator;
const url_cache = @import("url_cache.zig");

pub const Entry = struct {
    /// Static byte slice (typically from Zig `@embedFile` `.rodata`). Not owned by the VFS.
    bytes: []const u8,
    /// Optional effective URL after HTTP redirects for remote ESM entries.
    final_url: ?[]const u8 = null,
};

pub const EmbedVfs = struct {
    map: std.StringHashMapUnmanaged(Entry) = .empty,
    keys: std.ArrayListUnmanaged([]u8) = .empty,
    owned_final_urls: std.ArrayListUnmanaged([]u8) = .empty,

    pub const empty: EmbedVfs = .{};

    pub fn deinit(self: *EmbedVfs, allocator: Allocator) void {
        for (self.keys.items) |k| allocator.free(k);
        self.keys.deinit(allocator);
        for (self.owned_final_urls.items) |u| allocator.free(u);
        self.owned_final_urls.deinit(allocator);
        self.map.deinit(allocator);
        self.* = .empty;
    }

    pub fn count(self: *const EmbedVfs) usize {
        return self.keys.items.len;
    }

    pub fn isEmpty(self: *const EmbedVfs) bool {
        return self.keys.items.len == 0;
    }

    /// Registers a static byte slice under `raw_key` (either a local path or an HTTP(S) URL).
    /// Local paths are normalized (`\` -> `/`, `./` stripped, `..` collapsed).
    pub fn put(
        self: *EmbedVfs,
        allocator: Allocator,
        raw_key: []const u8,
        bytes: []const u8,
        final_url: ?[]const u8,
    ) Allocator.Error!void {
        if (raw_key.len == 0) return;

        const key_owned = if (url_cache.isHttpUrl(raw_key))
            try allocator.dupe(u8, raw_key)
        else
            try normalizeLocalPathAlloc(allocator, raw_key);
        errdefer allocator.free(key_owned);

        const final_url_owned: ?[]u8 = if (final_url) |fu|
            if (fu.len > 0) try allocator.dupe(u8, fu) else null
        else
            null;
        errdefer if (final_url_owned) |fu| allocator.free(fu);

        if (final_url_owned) |fu| {
            try self.owned_final_urls.append(allocator, fu);
        }

        const gop = try self.map.getOrPut(allocator, key_owned);
        if (gop.found_existing) {
            allocator.free(key_owned);
            gop.value_ptr.* = .{
                .bytes = bytes,
                .final_url = final_url_owned,
            };
        } else {
            try self.keys.append(allocator, key_owned);
            gop.value_ptr.* = .{
                .bytes = bytes,
                .final_url = final_url_owned,
            };
        }
    }

    /// Looks up a local path or HTTP(S) URL in the VFS with zero heap allocations
    /// for paths up to 1024 bytes.
    pub fn get(self: *const EmbedVfs, raw_key: []const u8) ?Entry {
        if (self.map.count() == 0 or raw_key.len == 0) return null;
        if (url_cache.isHttpUrl(raw_key)) {
            return self.map.get(raw_key);
        }
        var stack_buf: [1024]u8 = undefined;
        if (normalizeLocalPathBuf(raw_key, &stack_buf)) |norm| {
            return self.map.get(norm);
        }
        // Fallback for unusually long paths: exact lookup.
        return self.map.get(raw_key);
    }

    /// Returns all registered keys in insertion order.
    pub fn listKeys(self: *const EmbedVfs) []const []u8 {
        return self.keys.items;
    }
};

/// Normalizes a relative/local path into canonical POSIX form without leading `./`
/// (e.g. `./data/../assets\\logo.png` -> `assets/logo.png`).
/// Returns `null` if the normalized output would exceed `out_buf.len`.
pub fn normalizeLocalPathBuf(raw: []const u8, out_buf: []u8) ?[]const u8 {
    var segs: [128][]const u8 = undefined;
    var seg_count: usize = 0;

    var i: usize = 0;
    while (i < raw.len) {
        while (i < raw.len and (raw[i] == '/' or raw[i] == '\\')) : (i += 1) {}
        if (i >= raw.len) break;
        const start = i;
        while (i < raw.len and raw[i] != '/' and raw[i] != '\\') : (i += 1) {}
        const seg = raw[start..i];
        if (seg.len == 0 or std.mem.eql(u8, seg, ".")) continue;
        if (std.mem.eql(u8, seg, "..")) {
            if (seg_count > 0) seg_count -= 1;
            continue;
        }
        if (seg_count >= segs.len) return null;
        segs[seg_count] = seg;
        seg_count += 1;
    }

    var pos: usize = 0;
    for (segs[0..seg_count], 0..) |seg, idx| {
        if (idx > 0) {
            if (pos >= out_buf.len) return null;
            out_buf[pos] = '/';
            pos += 1;
        }
        if (pos + seg.len > out_buf.len) return null;
        @memcpy(out_buf[pos..][0..seg.len], seg);
        pos += seg.len;
    }
    return out_buf[0..pos];
}

pub fn normalizeLocalPathAlloc(allocator: Allocator, raw: []const u8) Allocator.Error![]u8 {
    var stack_buf: [1024]u8 = undefined;
    if (normalizeLocalPathBuf(raw, &stack_buf)) |norm| {
        return allocator.dupe(u8, norm);
    }
    return allocator.dupe(u8, raw);
}

test "EmbedVfs local path normalization and zero-leak lookup" {
    const allocator = std.testing.allocator;
    var vfs: EmbedVfs = .empty;
    defer vfs.deinit(allocator);

    try vfs.put(allocator, "./data/users.json", "{\"ok\":true}", null);
    try vfs.put(allocator, "assets\\sub\\..\\logo.png", "\x89PNG", null);

    try std.testing.expectEqual(@as(usize, 2), vfs.count());
    try std.testing.expectEqualStrings("{\"ok\":true}", vfs.get("data/users.json").?.bytes);
    try std.testing.expectEqualStrings("{\"ok\":true}", vfs.get("./data/users.json").?.bytes);
    try std.testing.expectEqualStrings("{\"ok\":true}", vfs.get("data/./users.json").?.bytes);
    try std.testing.expectEqualStrings("\x89PNG", vfs.get("./assets/logo.png").?.bytes);
    try std.testing.expect(vfs.get("missing.txt") == null);
}

test "EmbedVfs remote HTTPS URL with final_url redirect preservation" {
    const allocator = std.testing.allocator;
    var vfs: EmbedVfs = .empty;
    defer vfs.deinit(allocator);

    const req_url = "https://cdn.jsdelivr.net/npm/zod/+esm";
    const final_url = "https://cdn.jsdelivr.net/npm/zod@3.24.2/+esm";
    try vfs.put(allocator, req_url, "export const z = 1;", final_url);

    const hit = vfs.get(req_url).?;
    try std.testing.expectEqualStrings("export const z = 1;", hit.bytes);
    try std.testing.expectEqualStrings(final_url, hit.final_url.?);
    try std.testing.expectEqualStrings(req_url, vfs.listKeys()[0]);
}
