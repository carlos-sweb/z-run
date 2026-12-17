//! `z-run sdk`: project scaffolding, modular SDK + plugin download (with SHA256
//! verification), and fast-build workflow (`z-run sdk init`, `z-run sdk build`,
//! `z-run sdk build run`, `z-run sdk run`, `z-run sdk update`).
const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const zrun_version = @import("version.zig").version;
const url_cache = @import("url_cache.zig");

pub const usage_text =
    \\usage: z-run sdk <command> [options]
    \\
    \\commands:
    \\  install [version]     Download & cache SDK in ~/.z-run/sdk/v<ver>/ (or $ZRUN_SDK_ROOT)
    \\  list                  List installed SDK versions in the global cache
    \\  uninstall <version>   Remove a cached SDK version from ~/.z-run/sdk/
    \\  path [version]        Print the resolved SDK directory path
    \\  init [name]           Scaffold zrun.toml, main.zig, src/app.js (reuses global SDK cache)
    \\  check [build|run]     Scan JS/TS files, update zrun.toml (also check build-static/dynamic)
    \\  build [run]           Build using zrun.toml as-is (~3s in ReleaseFast)
    \\  build-static [run]    Set linkage = "static" in zrun.toml and build (and run)
    \\  build-dynamic [run]   Set linkage = "dynamic" in zrun.toml and build (and run)
    \\  build-check [run]     Alias for `z-run sdk check build [run]`
    \\  run                   Alias for `z-run sdk build run`
    \\  update                Update the resolved SDK to latest (or --version <tag>)
    \\
    \\init options:
    \\  --ts            Create src/app.ts instead of src/app.js
    \\  --local         Vendor SDK into ./zrun-sdk/ instead of ~/.z-run/sdk/v<ver>/
    \\  --version <ver> Pin a specific SDK version (default: current z-run version)
    \\  --no-download   Skip downloading SDK archive (offline / local build)
    \\  -f, --force     Overwrite existing starter files (zrun.toml, main.zig, src/app.js)
    \\
    \\build / run options:
    \\  -f, --force     Force recompilation even when the binary is up to date
    \\  --sdk-dir <dir> Override SDK directory (also respects $ZRUN_SDK_ROOT)
    \\  --target=<list> Target(s) to build: all, host, arm64, macos, macos-x64,
    \\                  freebsd, freebsd-arm64, riscv64, windows, win-arm64, or any
    \\                  Zig triple (comma-separated, e.g. --target=arm64,windows)
    \\  --run           Execute the compiled binary immediately after building
    \\  -h, --help      Print this help and exit
    \\
;

pub const PluginSpec = struct {
    feature: []const u8,
    repo: []const u8,
    tag: []const u8,
    lib_name: []const u8,
    init_symbol: []const u8,
};

pub const official_plugins = [_]PluginSpec{
    .{ .feature = "yaml", .repo = "carlos-sweb/z-yaml", .tag = "v0.3.4", .lib_name = "libzyaml", .init_symbol = "zrun_plugin_yaml_init" },
    .{ .feature = "toml", .repo = "carlos-sweb/z-toml", .tag = "v0.3.4", .lib_name = "libztoml", .init_symbol = "zrun_plugin_toml_init" },
    .{ .feature = "voca", .repo = "carlos-sweb/z-voca", .tag = "v0.3.0", .lib_name = "libzvoca", .init_symbol = "zrun_plugin_voca_init" },
    .{ .feature = "args", .repo = "carlos-sweb/z-args", .tag = "v0.3.0", .lib_name = "libzargs", .init_symbol = "zrun_plugin_args_init" },
    .{ .feature = "crypto", .repo = "carlos-sweb/z-crypto", .tag = "v0.2.0", .lib_name = "libzcrypto", .init_symbol = "zrun_plugin_crypto_init" },
    .{ .feature = "qr", .repo = "carlos-sweb/z-libqr", .tag = "v1.7.0", .lib_name = "libzqr_plugin", .init_symbol = "zrun_plugin_qr_init" },
    .{ .feature = "fetch", .repo = "carlos-sweb/z-fetch", .tag = "v0.1.0", .lib_name = "libzfetch_plugin", .init_symbol = "zrun_plugin_fetch_init" },
    .{ .feature = "dom", .repo = "carlos-sweb/z-dom", .tag = "v1.0.0", .lib_name = "libzdom_plugin", .init_symbol = "zrun_plugin_dom_init" },
    .{ .feature = "kdl", .repo = "carlos-sweb/z-kdl", .tag = "v0.1.1", .lib_name = "libzkdl_plugin", .init_symbol = "zrun_plugin_kdl_init" },
    .{ .feature = "md", .repo = "carlos-sweb/z-md", .tag = "v0.1.1", .lib_name = "libzmd_plugin", .init_symbol = "zrun_plugin_md_init" },
    .{ .feature = "xml", .repo = "carlos-sweb/z-xml", .tag = "v0.1.1", .lib_name = "libzxml_plugin", .init_symbol = "zrun_plugin_xml_init" },
    .{ .feature = "shell", .repo = "carlos-sweb/z-shell", .tag = "v0.1.1", .lib_name = "libzshell_plugin", .init_symbol = "zrun_plugin_shell_init" },
};

pub const default_embed_extensions = [_][]const u8{
    // Code & templates
    "js",   "mjs",  "cjs", "ts",   "mts",  "jsx", "tsx", "html", "css",   "svg", "zpug",
    // Data & text
    "json", "yaml", "yml", "toml", "kdl",  "xml", "md",  "csv",  "tsv",   "txt", "ini",
    "sql",
    // Images, fonts & lightweight binaries
     "png",  "jpg", "jpeg", "webp", "gif", "ico", "woff", "woff2", "ttf", "wasm",
};

pub const EmbedConfig = struct {
    enabled: bool = false,
    urls: bool = true,
    max_file_mb: u64 = 10,
    /// Raw TOML string-array slices borrowed from `zrun.toml` (single or multi-line).
    include_raw: []const u8 = "",
    extensions_raw: []const u8 = "",
    exclude_extensions_raw: []const u8 = "",
    exclude_paths_raw: []const u8 = "",
};

pub const EmbeddedAsset = struct {
    /// Lookup key in the runtime VFS: normalized project-relative path or HTTP(S) URL.
    key: []u8,
    /// Project-relative path on disk passed to `@embedFile("../<disk_path>")`.
    disk_path: []u8,
    /// Optional effective URL after HTTP redirects (for remote ESM modules).
    final_url: ?[]u8 = null,
    size: usize = 0,
    is_remote: bool = false,

    pub fn deinit(self: *EmbeddedAsset, gpa: Allocator) void {
        gpa.free(self.key);
        gpa.free(self.disk_path);
        if (self.final_url) |fu| gpa.free(fu);
    }
};

pub const SdkConfig = struct {
    app_name: []const u8 = "my-app",
    entry: []const u8 = "main.zig",
    script: []const u8 = "src/app.js",
    optimize: []const u8 = "ReleaseFast",
    strip: bool = true,
    target: []const u8 = "",
    out_dir: []const u8 = "bin",

    sdk_version: []const u8 = zrun_version,
    /// Empty string means resolve via `--sdk-dir` > `$ZRUN_SDK_ROOT` > `~/.z-run/sdk/v<version>`.
    sdk_dir: []const u8 = "",
    mode: []const u8 = "modular",
    linkage: []const u8 = "static",

    feat_ts: bool = true,
    feat_regex: bool = true,
    feat_temporal: bool = false,
    feat_yaml: bool = false,
    feat_toml: bool = false,
    feat_crypto: bool = false,
    feat_args: bool = false,
    feat_voca: bool = false,
    feat_qr: bool = false,
    feat_fetch: bool = false,
    feat_dom: bool = false,
    feat_kdl: bool = false,
    feat_md: bool = false,
    feat_xml: bool = false,
    feat_shell: bool = false,
    feat_os: bool = true,

    embed: EmbedConfig = .{},

    pub fn isModular(_: SdkConfig) bool {
        return true;
    }

    pub fn isDynamic(self: SdkConfig) bool {
        return std.mem.eql(u8, self.linkage, "dynamic");
    }

    pub fn isPluginEnabled(self: SdkConfig, feature: []const u8) bool {
        if (std.mem.eql(u8, feature, "yaml")) return self.feat_yaml;
        if (std.mem.eql(u8, feature, "toml")) return self.feat_toml;
        if (std.mem.eql(u8, feature, "voca")) return self.feat_voca;
        if (std.mem.eql(u8, feature, "args")) return self.feat_args;
        if (std.mem.eql(u8, feature, "crypto")) return self.feat_crypto;
        if (std.mem.eql(u8, feature, "qr")) return self.feat_qr;
        if (std.mem.eql(u8, feature, "fetch")) return self.feat_fetch;
        if (std.mem.eql(u8, feature, "dom")) return self.feat_dom;
        if (std.mem.eql(u8, feature, "kdl")) return self.feat_kdl;
        if (std.mem.eql(u8, feature, "md")) return self.feat_md;
        if (std.mem.eql(u8, feature, "xml")) return self.feat_xml;
        if (std.mem.eql(u8, feature, "shell")) return self.feat_shell;
        return false;
    }
};

pub fn detectTarget() ?[]const u8 {
    return switch (builtin.os.tag) {
        .linux => switch (builtin.cpu.arch) {
            .x86_64 => "x86_64-linux-musl",
            .aarch64 => "aarch64-linux-musl",
            .riscv64 => "riscv64-linux-musl",
            else => null,
        },
        .macos => switch (builtin.cpu.arch) {
            .aarch64 => "aarch64-macos",
            .x86_64 => "x86_64-macos",
            else => null,
        },
        .freebsd => switch (builtin.cpu.arch) {
            .x86_64 => "x86_64-freebsd",
            .aarch64 => "aarch64-freebsd",
            else => null,
        },
        .windows => switch (builtin.cpu.arch) {
            .x86_64 => "x86_64-windows-gnu",
            .aarch64 => "aarch64-windows-gnu",
            else => null,
        },
        else => null,
    };
}

pub fn detectDynamicTarget() ?[]const u8 {
    return switch (builtin.os.tag) {
        .linux => switch (builtin.cpu.arch) {
            .x86_64 => "x86_64-linux-gnu",
            .aarch64 => "aarch64-linux-gnu",
            .riscv64 => "riscv64-linux-gnu",
            else => null,
        },
        else => null,
    };
}

/// Parses a `zrun.toml` configuration buffer into `SdkConfig`.
/// Slices in the returned struct borrow directly from `text`.
pub fn parseToml(text: []const u8) !SdkConfig {
    var cfg: SdkConfig = .{};
    var section: enum { root, app, sdk, features, embed } = .root;

    var pos: usize = 0;
    while (pos < text.len) {
        const line_start = pos;
        const nl_rel = std.mem.indexOfScalarPos(u8, text, pos, '\n') orelse text.len;
        pos = if (nl_rel < text.len) nl_rel + 1 else text.len;

        const raw_line = text[line_start..nl_rel];
        const line = stripCommentAndTrim(raw_line);
        if (line.len == 0) continue;

        if (line[0] == '[' and line[line.len - 1] == ']') {
            const sec_name = std.mem.trim(u8, line[1 .. line.len - 1], " \t");
            if (std.mem.eql(u8, sec_name, "app")) {
                section = .app;
            } else if (std.mem.eql(u8, sec_name, "sdk")) {
                section = .sdk;
            } else if (std.mem.eql(u8, sec_name, "features")) {
                section = .features;
            } else if (std.mem.eql(u8, sec_name, "embed")) {
                section = .embed;
            } else {
                section = .root;
            }
            continue;
        }

        const eq = std.mem.indexOfScalar(u8, line, '=') orelse return error.InvalidToml;
        const key = std.mem.trim(u8, line[0..eq], " \t");
        var val_raw = std.mem.trim(u8, line[eq + 1 ..], " \t");

        // Support multi-line TOML arrays (`key = [\n  "a",\n  "b"\n]`).
        if (val_raw.len > 0 and val_raw[0] == '[') {
            const eq_abs = line_start + (std.mem.indexOfScalar(u8, raw_line, '=') orelse return error.InvalidToml);
            const arr_start = std.mem.indexOfScalarPos(u8, text, eq_abs + 1, '[') orelse return error.InvalidToml;
            const arr_end = findClosingBracket(text, arr_start) orelse return error.InvalidToml;
            val_raw = text[arr_start .. arr_end + 1];
            const after_end = std.mem.indexOfScalarPos(u8, text, arr_end + 1, '\n') orelse text.len;
            pos = if (after_end < text.len) after_end + 1 else text.len;
        }

        switch (section) {
            .app => {
                if (std.mem.eql(u8, key, "name")) {
                    cfg.app_name = try unquote(val_raw);
                } else if (std.mem.eql(u8, key, "entry")) {
                    cfg.entry = try unquote(val_raw);
                } else if (std.mem.eql(u8, key, "script")) {
                    cfg.script = try unquote(val_raw);
                } else if (std.mem.eql(u8, key, "optimize")) {
                    cfg.optimize = try unquote(val_raw);
                } else if (std.mem.eql(u8, key, "strip")) {
                    cfg.strip = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "target")) {
                    cfg.target = try unquote(val_raw);
                } else if (std.mem.eql(u8, key, "out_dir")) {
                    cfg.out_dir = try unquote(val_raw);
                }
            },
            .sdk => {
                if (std.mem.eql(u8, key, "version")) {
                    cfg.sdk_version = try unquote(val_raw);
                } else if (std.mem.eql(u8, key, "dir")) {
                    cfg.sdk_dir = try unquote(val_raw);
                } else if (std.mem.eql(u8, key, "mode")) {
                    // Accepted and ignored for backwards compatibility; SDK is always modular.
                    _ = try unquote(val_raw);
                } else if (std.mem.eql(u8, key, "linkage")) {
                    cfg.linkage = try unquote(val_raw);
                }
            },
            .features => {
                if (std.mem.eql(u8, key, "ts")) {
                    cfg.feat_ts = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "regex")) {
                    cfg.feat_regex = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "temporal")) {
                    cfg.feat_temporal = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "yaml")) {
                    cfg.feat_yaml = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "toml")) {
                    cfg.feat_toml = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "crypto")) {
                    cfg.feat_crypto = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "args")) {
                    cfg.feat_args = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "voca")) {
                    cfg.feat_voca = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "qr")) {
                    cfg.feat_qr = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "fetch")) {
                    cfg.feat_fetch = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "dom")) {
                    cfg.feat_dom = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "kdl")) {
                    cfg.feat_kdl = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "md")) {
                    cfg.feat_md = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "xml")) {
                    cfg.feat_xml = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "shell")) {
                    cfg.feat_shell = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "os")) {
                    cfg.feat_os = try parseBool(val_raw);
                }
            },
            .embed => {
                if (std.mem.eql(u8, key, "enabled")) {
                    cfg.embed.enabled = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "urls")) {
                    cfg.embed.urls = try parseBool(val_raw);
                } else if (std.mem.eql(u8, key, "max_file_mb")) {
                    cfg.embed.max_file_mb = std.fmt.parseInt(u64, val_raw, 10) catch return error.InvalidToml;
                } else if (std.mem.eql(u8, key, "include")) {
                    if (val_raw.len < 2 or val_raw[0] != '[') return error.InvalidToml;
                    cfg.embed.include_raw = val_raw;
                } else if (std.mem.eql(u8, key, "extensions")) {
                    if (val_raw.len < 2 or val_raw[0] != '[') return error.InvalidToml;
                    cfg.embed.extensions_raw = val_raw;
                } else if (std.mem.eql(u8, key, "exclude_extensions")) {
                    if (val_raw.len < 2 or val_raw[0] != '[') return error.InvalidToml;
                    cfg.embed.exclude_extensions_raw = val_raw;
                } else if (std.mem.eql(u8, key, "exclude_paths")) {
                    if (val_raw.len < 2 or val_raw[0] != '[') return error.InvalidToml;
                    cfg.embed.exclude_paths_raw = val_raw;
                }
            },
            .root => {},
        }
    }
    return cfg;
}

fn findClosingBracket(text: []const u8, open_idx: usize) ?usize {
    var i: usize = open_idx + 1;
    var in_double = false;
    var in_single = false;
    var in_comment = false;
    while (i < text.len) : (i += 1) {
        const c = text[i];
        if (in_comment) {
            if (c == '\n') in_comment = false;
            continue;
        }
        if (in_double) {
            if (c == '\\' and i + 1 < text.len) {
                i += 1;
                continue;
            }
            if (c == '"') in_double = false;
            continue;
        }
        if (in_single) {
            if (c == '\'') in_single = false;
            continue;
        }
        if (c == '#') {
            in_comment = true;
        } else if (c == '"') {
            in_double = true;
        } else if (c == '\'') {
            in_single = true;
        } else if (c == ']') {
            return i;
        }
    }
    return null;
}

/// Extracts quoted string elements from a TOML array literal (`["a", "b"]`).
/// Returned slices borrow directly from `raw`.
pub fn parseTomlStringArray(gpa: Allocator, raw: []const u8) !std.ArrayList([]const u8) {
    var out: std.ArrayList([]const u8) = .empty;
    errdefer out.deinit(gpa);
    if (raw.len < 2 or raw[0] != '[' or raw[raw.len - 1] != ']') return out;

    const inner = raw[1 .. raw.len - 1];
    var i: usize = 0;
    while (i < inner.len) {
        const c = inner[i];
        if (c == '#') {
            while (i < inner.len and inner[i] != '\n') : (i += 1) {}
            continue;
        }
        if (c == '"' or c == '\'') {
            const q = c;
            i += 1;
            const start = i;
            while (i < inner.len and inner[i] != q) {
                if (q == '"' and inner[i] == '\\' and i + 1 < inner.len) {
                    i += 2;
                    continue;
                }
                i += 1;
            }
            if (i < inner.len) {
                try out.append(gpa, inner[start..i]);
                i += 1;
            }
            continue;
        }
        i += 1;
    }
    return out;
}

fn stripCommentAndTrim(raw: []const u8) []const u8 {
    var in_quotes = false;
    var end: usize = raw.len;
    for (raw, 0..) |c, i| {
        if (c == '"' and (i == 0 or raw[i - 1] != '\\')) {
            in_quotes = !in_quotes;
        } else if (c == '#' and !in_quotes) {
            end = i;
            break;
        }
    }
    return std.mem.trim(u8, raw[0..end], " \t\r");
}

fn unquote(raw: []const u8) ![]const u8 {
    if (raw.len >= 2 and ((raw[0] == '"' and raw[raw.len - 1] == '"') or (raw[0] == '\'' and raw[raw.len - 1] == '\''))) {
        return raw[1 .. raw.len - 1];
    }
    return error.InvalidToml;
}

fn parseBool(raw: []const u8) !bool {
    if (std.mem.eql(u8, raw, "true")) return true;
    if (std.mem.eql(u8, raw, "false")) return false;
    return error.InvalidToml;
}

pub fn renderToml(gpa: Allocator, app_name: []const u8, script: []const u8, sdk_ver: []const u8, full_mode: bool) ![]u8 {
    return renderTomlEx(gpa, app_name, script, sdk_ver, full_mode, false);
}

pub fn renderTomlEx(gpa: Allocator, app_name: []const u8, script: []const u8, sdk_ver: []const u8, _: bool, local_sdk: bool) ![]u8 {
    const plugin_default = "false";
    const dir_line = if (local_sdk)
        "dir = \"zrun-sdk\"\n"
    else
        "# dir = \"zrun-sdk\"       # optional: omit to use global ~/.z-run/sdk/v<version> (or $ZRUN_SDK_ROOT)\n";
    return std.fmt.allocPrint(gpa,
        \\# z-run SDK project configuration
        \\# Docs: https://carlos-sweb.github.io/z-run/#!/en/docs/sdk
        \\
        \\[app]
        \\name = "{s}"
        \\entry = "main.zig"
        \\script = "{s}"
        \\out_dir = "bin"
        \\optimize = "ReleaseFast" # Debug | ReleaseSafe | ReleaseFast | ReleaseSmall
        \\strip = true
        \\
        \\[sdk]
        \\version = "{s}"
        \\{s}linkage = "static"       # static (.a/.lib, default) | dynamic (.so on Linux)
        \\
        \\[features]
        \\# Only enabled plugins are linked into your binary.
        \\ts = true                # TypeScript support (.ts/.mts/.cts via z-ts)
        \\regex = true             # RegExp engine (libzregex; false links ~2 KB stub saving ~1.6 MB)
        \\temporal = false         # TC39 Temporal + IANA TZDB (false links ~2 KB stub saving ~1.8 MB)
        \\yaml = {s}               # Plugin libzyaml (YAML.parse / parseAll / stringify / validate)
        \\toml = {s}               # Plugin libztoml (TOML.parse / stringify / validate)
        \\crypto = {s}             # Plugin libzcrypto (all 9 namespaces: uuid/random/hash/hmac/aead/password/base32/totp/jws)
        \\args = {s}               # Plugin libzargs (all 4 tiers: simple/Builder/Schema/Commands)
        \\voca = {s}               # Plugin libzvoca (all 67 Voca.* methods + chain)
        \\qr = false               # Plugin libzqr (Qr.* encoder/decoder/SVG/PNG, Tiers 1-3)
        \\fetch = false            # Plugin libzfetch (WHATWG fetch(), Headers, HTTP/1.1 + TLS)
        \\dom = false              # Plugin libzdom (WHATWG DOM Engine: z-html + z-css + querySelector + getComputedStyle)
        \\kdl = false              # Plugin libzkdl (KDL v2.0.0: KDL.parse / format / stringify)
        \\md = false               # Plugin libzmd (CommonMark 0.31.2: Markdown.toHtml / render / parse)
        \\xml = false              # Plugin libzxml (W3C XML 1.0: XML.parse / format / stringify)
        \\shell = false            # Plugin libzshell (Shell`...` & os.shell: pipelines, builtins, globs, timeouts)
        \\os = true                # Global os (readFile, readFileBytes, embeddedFiles, writeFile, args, exit)
        \\
        \\# [embed]
        \\# enabled = true         # Embed app.js, local assets & remote HTTPS imports via Zig @embedFile
        \\# urls = true            # Also embed `import ... from "https://..."` modules (offline binary)
        \\# include = ["."]        # Files or directories to scan (relative to project root)
        \\# exclude_extensions = ["mp4", "mov", "avi", "mkv", "zip", "tar", "gz"]
        \\# exclude_paths = ["assets/videos/**"]
        \\# max_file_mb = 10
        \\
    , .{ app_name, script, sdk_ver, dir_line, plugin_default, plugin_default, plugin_default, plugin_default, plugin_default });
}

pub fn renderConfigZig(gpa: Allocator, cfg: SdkConfig) ![]u8 {
    return renderConfigZigWithAssets(gpa, cfg, &.{});
}

fn writeZigStringLiteral(w: *std.Io.Writer, s: []const u8) !void {
    try w.writeByte('"');
    for (s) |c| {
        switch (c) {
            '\\' => try w.writeAll("\\\\"),
            '"' => try w.writeAll("\\\""),
            '\n' => try w.writeAll("\\n"),
            '\r' => try w.writeAll("\\r"),
            '\t' => try w.writeAll("\\t"),
            else => try w.writeByte(c),
        }
    }
    try w.writeByte('"');
}

pub fn renderConfigZigWithAssets(gpa: Allocator, cfg: SdkConfig, assets: []const EmbeddedAsset) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(gpa);
    errdefer out.deinit();
    const w = &out.writer;

    try w.print(
        \\// Auto-generated by `z-run sdk build` from zrun.toml -- do not edit manually.
        \\const zrun = @import("zrun_sdk");
        \\
        \\pub const app_name = "{s}";
        \\pub const script = "{s}";
        \\pub const mode = "{s}";
        \\pub const features: zrun.Features = .{{
        \\    .ts = {},
        \\    .yaml = {},
        \\    .toml = {},
        \\    .crypto = {},
        \\    .args = {},
        \\    .voca = {},
        \\    .os = {},
        \\}};
        \\
    , .{
        cfg.app_name,
        cfg.script,
        cfg.mode,
        cfg.feat_ts,
        cfg.feat_yaml,
        cfg.feat_toml,
        cfg.feat_crypto,
        cfg.feat_args,
        cfg.feat_voca,
        cfg.feat_os,
    });

    // Deduplicate `@embedFile` constants by on-disk path so multiple URL aliases
    // pointing to the same `.zrun-cache/` file share a single `.rodata` slice.
    var disk_to_id = std.StringHashMap(usize).init(gpa);
    defer disk_to_id.deinit();

    var unique_disks: std.ArrayList([]const u8) = .empty;
    defer unique_disks.deinit(gpa);

    for (assets) |asset| {
        if (!disk_to_id.contains(asset.disk_path)) {
            const id = unique_disks.items.len;
            try disk_to_id.put(asset.disk_path, id);
            try unique_disks.append(gpa, asset.disk_path);
        }
    }

    if (unique_disks.items.len > 0) {
        try w.writeAll("\n// Embedded assets via Zig @embedFile (wired as -Membed_N=<path> module imports)\n");
        for (unique_disks.items, 0..) |disk_path, id| {
            try w.print("const embed_{d} = @embedFile(\"embed_{d}\"); // {s}\n", .{ id, id, disk_path });
        }
    }

    if (cfg.isModular()) {
        for (official_plugins) |p| {
            if (cfg.isPluginEnabled(p.feature)) {
                try w.print("extern fn {s}(engine: *zrun.Engine) callconv(.c) c_int;\n", .{p.init_symbol});
            }
        }
        try w.writeAll("\npub fn registerPlugins(engine: *zrun.Engine) !void {\n");
        var used_engine = false;
        for (official_plugins) |p| {
            if (cfg.isPluginEnabled(p.feature)) {
                used_engine = true;
                try w.print("    if ({s}(engine) != 0) return error.PluginInitFailed;\n", .{p.init_symbol});
            }
        }
        for (assets) |asset| {
            used_engine = true;
            const id = disk_to_id.get(asset.disk_path).?;
            try w.writeAll("    try engine.registerEmbedded(");
            try writeZigStringLiteral(w, asset.key);
            try w.print(", embed_{d}, ", .{id});
            if (asset.final_url) |fu| {
                try writeZigStringLiteral(w, fu);
            } else {
                try w.writeAll("null");
            }
            try w.writeAll(");\n");
        }
        if (!used_engine) {
            try w.writeAll("    _ = engine;\n");
        }
        try w.writeAll("}\n");
    } else {
        try w.writeAll("\npub fn registerPlugins(engine: *zrun.Engine) !void {\n");
        if (assets.len == 0) {
            try w.writeAll("    _ = engine;\n");
        } else {
            for (assets) |asset| {
                const id = disk_to_id.get(asset.disk_path).?;
                try w.writeAll("    try engine.registerEmbedded(");
                try writeZigStringLiteral(w, asset.key);
                try w.print(", embed_{d}, ", .{id});
                if (asset.final_url) |fu| {
                    try writeZigStringLiteral(w, fu);
                } else {
                    try w.writeAll("null");
                }
                try w.writeAll(");\n");
            }
        }
        try w.writeAll("}\n");
    }

    return out.toOwnedSlice();
}

const starter_main_zig =
    \\const zrun = @import("zrun_sdk");
    \\const config = @import("zrun_config");
    \\
    \\// Minimal native Zig function example (uncomment to expose to JavaScript).
    \\// For more information, visit https://carlos-sweb.github.io/z-run/#!/es/docs/sdk
    \\//
    \\// fn addNative(
    \\//     engine: *zrun.Engine,
    \\//     _: ?*anyopaque,
    \\//     _: zrun.Value,
    \\//     args: [*]const zrun.Value,
    \\//     argc: usize,
    \\// ) callconv(.c) zrun.Value {
    \\//     if (argc < 2) return engine.throwTypeError("add(a, b): expected 2 numbers");
    \\//     const a = args[0].asNumber() orelse return engine.throwTypeError("add(a, b): expected number");
    \\//     const b = args[1].asNumber() orelse return engine.throwTypeError("add(a, b): expected number");
    \\//     return zrun.Value.fromNumber(a + b);
    \\// }
    \\
    \\pub fn main() !void {
    \\    const engine = try zrun.Engine.initWithFeatures(config.features);
    \\    defer engine.deinit();
    \\
    \\    try config.registerPlugins(engine);
    \\    // try engine.defineFn("add", 2, addNative, null);
    \\    try engine.evalFile(config.script);
    \\}
    \\
;

const starter_app_js =
    \\console.log("Hello z-run!");
    \\
;

const starter_app_ts =
    \\console.log("Hello z-run!");
    \\
;

fn writeFileIfAllowed(io: Io, dir: std.Io.Dir, path: []const u8, data: []const u8, force: bool, stdout: *std.Io.Writer) !void {
    if (!force) {
        if (dir.access(io, path, .{})) |_| {
            try stdout.print("  skip  {s} (already exists; use --force to overwrite)\n", .{path});
            return;
        } else |_| {}
    }
    try dir.writeFile(io, .{ .sub_path = path, .data = data });
    try stdout.print("  write {s}\n", .{path});
}

/// Scaffolds `zrun.toml`, `main.zig`, `app.js`/`app.ts`, and `.gitignore` inside `dir`.
pub fn scaffoldProject(
    gpa: Allocator,
    io: Io,
    dir: std.Io.Dir,
    app_name: []const u8,
    use_ts: bool,
    full_mode: bool,
    sdk_ver: []const u8,
    force: bool,
    stdout: *std.Io.Writer,
) !void {
    return scaffoldProjectEx(gpa, io, dir, app_name, use_ts, full_mode, sdk_ver, false, force, stdout);
}

pub fn scaffoldProjectEx(
    gpa: Allocator,
    io: Io,
    dir: std.Io.Dir,
    app_name: []const u8,
    use_ts: bool,
    full_mode: bool,
    sdk_ver: []const u8,
    local_sdk: bool,
    force: bool,
    stdout: *std.Io.Writer,
) !void {
    const script_name = if (use_ts) "src/app.ts" else "src/app.js";
    const toml_content = try renderTomlEx(gpa, app_name, script_name, sdk_ver, full_mode, local_sdk);
    defer gpa.free(toml_content);

    const gitignore_content = try std.fmt.allocPrint(gpa,
        \\zrun-sdk/
        \\.zrun-cache/
        \\.zig-cache/
        \\zig-out/
        \\bin/
        \\/{s}
        \\
    , .{app_name});
    defer gpa.free(gitignore_content);

    try dir.createDirPath(io, "src");
    try writeFileIfAllowed(io, dir, "zrun.toml", toml_content, force, stdout);
    try writeFileIfAllowed(io, dir, "main.zig", starter_main_zig, force, stdout);
    try writeFileIfAllowed(io, dir, script_name, if (use_ts) starter_app_ts else starter_app_js, force, stdout);
    try writeFileIfAllowed(io, dir, ".gitignore", gitignore_content, force, stdout);
}

fn downloadReleaseArchive(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    repo: []const u8,
    version: []const u8,
    archive: []const u8,
    dest_dir: []const u8,
) !u8 {
    const is_latest = std.mem.eql(u8, version, "latest") or version.len == 0;
    const tag = if (is_latest)
        "latest"
    else if (version[0] == 'v')
        version
    else
        try std.fmt.allocPrint(gpa, "v{s}", .{version});
    defer if (!is_latest and version[0] != 'v') gpa.free(tag);

    const base_url = if (is_latest)
        try std.fmt.allocPrint(gpa, "https://github.com/{s}/releases/latest/download", .{repo})
    else
        try std.fmt.allocPrint(gpa, "https://github.com/{s}/releases/download/{s}", .{ repo, tag });
    defer gpa.free(base_url);

    try stdout.print("==> Downloading {s} ({s} {s})...\n", .{ archive, repo, tag });
    try stdout.flush();

    const script = try std.fmt.allocPrint(gpa,
        \\set -euo pipefail
        \\TMP="$(mktemp -d)"
        \\trap 'rm -rf "$TMP"' EXIT
        \\curl -fsSL -o "$TMP/{0s}" "{1s}/{0s}"
        \\if curl -fsSL -o "$TMP/SHA256SUMS.txt" "{1s}/SHA256SUMS.txt" 2>/dev/null; then
        \\  EXPECTED="$(grep "  {0s}$" "$TMP/SHA256SUMS.txt" | awk '{{print $1}}')"
        \\  if [ -n "$EXPECTED" ]; then
        \\    if command -v sha256sum >/dev/null 2>&1; then
        \\      ACTUAL="$(sha256sum "$TMP/{0s}" | awk '{{print $1}}')"
        \\    else
        \\      ACTUAL="$(shasum -a 256 "$TMP/{0s}" | awk '{{print $1}}')"
        \\    fi
        \\    if [ "$EXPECTED" != "$ACTUAL" ]; then
        \\      echo "z-run sdk: SHA256 mismatch for {0s}!" >&2
        \\      exit 1
        \\    fi
        \\    echo "✓ SHA256 verified ({0s})"
        \\  fi
        \\fi
        \\mkdir -p "{2s}"
        \\tar -xzf "$TMP/{0s}" -C "{2s}"
        \\echo "✓ Extracted into {2s}/"
    , .{ archive, base_url, dest_dir });
    defer gpa.free(script);

    var child = std.process.spawn(io, .{
        .argv = &.{ "bash", "-c", script },
        .environ_map = env,
    }) catch |err| {
        try stderr.print("z-run sdk: failed to spawn bash/curl: {t}\n", .{err});
        try stderr.flush();
        return 1;
    };
    const term = child.wait(io) catch |err| {
        try stderr.print("z-run sdk: download failed: {t}\n", .{err});
        try stderr.flush();
        return 1;
    };
    return switch (term) {
        .exited => |code| code,
        else => 1,
    };
}

fn downloadSdkBundle(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    sdk_dir: []const u8,
    version: []const u8,
) !u8 {
    const ver_tag = if (std.mem.startsWith(u8, version, "v")) version else try std.fmt.allocPrint(gpa, "v{s}", .{version});
    defer if (!std.mem.startsWith(u8, version, "v")) gpa.free(ver_tag);
    const archive = try std.fmt.allocPrint(gpa, "zrun-sdk-{s}.tar.gz", .{ver_tag});
    defer gpa.free(archive);
    return downloadReleaseArchive(gpa, io, env, stdout, stderr, "carlos-sweb/z-run", version, archive, sdk_dir);
}

fn downloadEngineSdk(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    sdk_dir: []const u8,
    version: []const u8,
    modular: bool,
    dynamic: bool,
) !u8 {
    const prefix = if (modular) "libzrun-core" else "libzrun";
    const archive = if (dynamic) blk: {
        const dyn_target = detectDynamicTarget() orelse {
            try stderr.writeAll("z-run sdk: precompiled dynamic (.so) SDK is available on Linux (x86_64/aarch64/riscv64).\n" ++
                "On macOS/FreeBSD, use linkage = \"static\" (default) or build locally with `zig build lib-core -Dlinkage=dynamic`.\n");
            try stderr.flush();
            return 1;
        };
        break :blk try std.fmt.allocPrint(gpa, "{s}-{s}-shared.tar.gz", .{ prefix, dyn_target });
    } else blk: {
        const target = detectTarget() orelse {
            try stderr.writeAll("z-run sdk: unsupported OS/architecture for precompiled SDK\n");
            try stderr.flush();
            return 1;
        };
        break :blk try std.fmt.allocPrint(gpa, "{s}-{s}.tar.gz", .{ prefix, target });
    };
    defer gpa.free(archive);

    return downloadReleaseArchive(gpa, io, env, stdout, stderr, "carlos-sweb/z-run", version, archive, sdk_dir);
}

fn downloadPluginArchive(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    plugin: PluginSpec,
    sdk_dir: []const u8,
    dynamic: bool,
) !u8 {
    const archive = if (dynamic) blk: {
        const dyn_target = detectDynamicTarget() orelse {
            try stderr.print("z-run sdk: precompiled dynamic plugin '{s}.so' is only available on Linux GNU targets.\n", .{plugin.lib_name});
            try stderr.flush();
            return 1;
        };
        break :blk try std.fmt.allocPrint(gpa, "{s}-{s}-shared.tar.gz", .{ plugin.lib_name, dyn_target });
    } else blk: {
        const target = detectTarget() orelse {
            try stderr.writeAll("z-run sdk: unsupported OS/architecture for precompiled plugin\n");
            try stderr.flush();
            return 1;
        };
        break :blk try std.fmt.allocPrint(gpa, "{s}-{s}.tar.gz", .{ plugin.lib_name, target });
    };
    defer gpa.free(archive);

    return downloadReleaseArchive(gpa, io, env, stdout, stderr, plugin.repo, plugin.tag, archive, sdk_dir);
}

fn formatVersionTag(gpa: Allocator, version: []const u8) ![]u8 {
    if (version.len == 0 or std.mem.eql(u8, version, "latest")) {
        return std.fmt.allocPrint(gpa, "v{s}", .{zrun_version});
    }
    if (version[0] == 'v') return gpa.dupe(u8, version);
    return std.fmt.allocPrint(gpa, "v{s}", .{version});
}

/// Returns the global SDK root directory:
/// `$ZRUN_SDK_ROOT` if set, else `$ZRUN_HOME/sdk`, else `$HOME/.z-run/sdk` (or `%USERPROFILE%/.z-run/sdk`).
pub fn defaultSdkRoot(gpa: Allocator, env: *const std.process.Environ.Map) ![]u8 {
    if (env.get("ZRUN_SDK_ROOT")) |r| {
        if (r.len > 0) return gpa.dupe(u8, std.mem.trimEnd(u8, r, "/\\"));
    }
    if (env.get("ZRUN_HOME")) |h| {
        if (h.len > 0) return std.fmt.allocPrint(gpa, "{s}/sdk", .{std.mem.trimEnd(u8, h, "/\\")});
    }
    if (env.get("HOME")) |h| {
        if (h.len > 0) return std.fmt.allocPrint(gpa, "{s}/.z-run/sdk", .{std.mem.trimEnd(u8, h, "/\\")});
    }
    if (env.get("USERPROFILE")) |h| {
        if (h.len > 0) return std.fmt.allocPrint(gpa, "{s}/.z-run/sdk", .{std.mem.trimEnd(u8, h, "/\\")});
    }
    return gpa.dupe(u8, "zrun-sdk");
}

fn sdkDirInstalled(io: Io, gpa: Allocator, sdk_dir: []const u8) bool {
    const marker = std.fmt.allocPrint(gpa, "{s}/sdk/zrun_sdk.zig", .{sdk_dir}) catch return false;
    defer gpa.free(marker);
    std.Io.Dir.cwd().access(io, marker, .{}) catch return false;
    return true;
}

/// Resolves the effective SDK directory with strict precedence:
/// 1. CLI `--sdk-dir` override
/// 2. `ZRUN_SDK_ROOT` env var (`$ZRUN_SDK_ROOT/v<ver>` or `$ZRUN_SDK_ROOT` if it directly has `lib/`)
/// 3. Explicit `[sdk] dir = "..."` in `zrun.toml` (backwards-compatible with local `./zrun-sdk`)
/// 4. Global toolchain cache `~/.z-run/sdk/v<ver>` (respecting `ZRUN_HOME`).
pub fn resolveSdkDir(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    cli_sdk_dir: ?[]const u8,
    cfg_sdk_dir: []const u8,
    version: []const u8,
) ![]u8 {
    if (cli_sdk_dir) |d| {
        if (d.len > 0) return gpa.dupe(u8, std.mem.trimEnd(u8, d, "/\\"));
    }

    const ver_tag = try formatVersionTag(gpa, version);
    defer gpa.free(ver_tag);

    if (env.get("ZRUN_SDK_ROOT")) |env_root| {
        if (env_root.len > 0) {
            const trimmed = std.mem.trimEnd(u8, env_root, "/\\");
            const ver_sub = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ trimmed, ver_tag });
            if (sdkDirInstalled(io, gpa, ver_sub)) return ver_sub;
            if (sdkDirInstalled(io, gpa, trimmed)) {
                gpa.free(ver_sub);
                return gpa.dupe(u8, trimmed);
            }
            return ver_sub;
        }
    }

    if (cfg_sdk_dir.len > 0) {
        return gpa.dupe(u8, std.mem.trimEnd(u8, cfg_sdk_dir, "/\\"));
    }

    const root = try defaultSdkRoot(gpa, env);
    defer gpa.free(root);
    return std.fmt.allocPrint(gpa, "{s}/{s}", .{ root, ver_tag });
}

fn runSdkInstall(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    args: []const [:0]const u8,
) !u8 {
    var version: []const u8 = zrun_version;
    var force = false;

    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (std.mem.eql(u8, a, "-h") or std.mem.eql(u8, a, "--help")) {
            try stdout.writeAll(usage_text);
            try stdout.flush();
            return 0;
        } else if (std.mem.eql(u8, a, "-f") or std.mem.eql(u8, a, "--force")) {
            force = true;
        } else if (std.mem.eql(u8, a, "--version")) {
            if (i + 1 >= args.len) {
                try stderr.writeAll("z-run sdk install: --version requires a value\n");
                try stderr.flush();
                return 1;
            }
            i += 1;
            version = args[i];
        } else if (a.len > 0 and a[0] == '-') {
            try stderr.print("z-run sdk install: unknown option '{s}'\n", .{a});
            try stderr.flush();
            return 1;
        } else {
            version = a;
        }
    }

    const dest = try resolveSdkDir(gpa, io, env, null, "", version);
    defer gpa.free(dest);

    if (!force and sdkDirInstalled(io, gpa, dest)) {
        try stdout.print("✓ z-run SDK already installed at {s} (use --force to reinstall)\n", .{dest});
        try stdout.flush();
        return 0;
    }

    return downloadSdkBundle(gpa, io, env, stdout, stderr, dest, version);
}

fn runSdkList(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
) !u8 {
    const root = try defaultSdkRoot(gpa, env);
    defer gpa.free(root);

    var active_tag: ?[]u8 = null;
    defer if (active_tag) |t| gpa.free(t);
    if (std.Io.Dir.cwd().readFileAlloc(io, "zrun.toml", gpa, .limited(1024 * 1024))) |toml_text| {
        defer gpa.free(toml_text);
        if (parseToml(toml_text)) |cfg| {
            active_tag = try formatVersionTag(gpa, cfg.sdk_version);
        } else |_| {}
    } else |_| {}
    if (active_tag == null) active_tag = try formatVersionTag(gpa, zrun_version);

    try stdout.print("SDK cache root: {s}\n", .{root});
    var dir = std.Io.Dir.cwd().openDir(io, root, .{ .iterate = true }) catch {
        try stdout.writeAll("  (no SDK versions installed yet; run `z-run sdk install`)\n");
        try stdout.flush();
        return 0;
    };
    defer dir.close(io);

    var count: usize = 0;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .directory) continue;
        const is_active = if (active_tag) |t| std.mem.eql(u8, entry.name, t) else false;
        const mark: []const u8 = if (is_active) "*" else " ";
        try stdout.print("  {s} {s}  ({s}/{s})\n", .{ mark, entry.name, root, entry.name });
        count += 1;
    }
    if (count == 0) {
        try stdout.writeAll("  (no SDK versions installed yet; run `z-run sdk install`)\n");
    }
    try stdout.flush();
    return 0;
}

fn runSdkUninstall(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    args: []const [:0]const u8,
) !u8 {
    if (args.len == 0 or std.mem.eql(u8, args[0], "-h") or std.mem.eql(u8, args[0], "--help")) {
        try stderr.writeAll("usage: z-run sdk uninstall <version>\n");
        try stderr.flush();
        return if (args.len == 0) 1 else 0;
    }

    const root = try defaultSdkRoot(gpa, env);
    defer gpa.free(root);
    const ver_tag = try formatVersionTag(gpa, args[0]);
    defer gpa.free(ver_tag);
    const target_dir = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ root, ver_tag });
    defer gpa.free(target_dir);

    std.Io.Dir.cwd().access(io, target_dir, .{}) catch {
        try stderr.print("z-run sdk uninstall: {s} is not installed\n", .{target_dir});
        try stderr.flush();
        return 1;
    };

    std.Io.Dir.cwd().deleteTree(io, target_dir) catch |err| {
        try stderr.print("z-run sdk uninstall: failed to remove {s}: {t}\n", .{ target_dir, err });
        try stderr.flush();
        return 1;
    };
    try stdout.print("✓ Removed {s}\n", .{target_dir});
    try stdout.flush();
    return 0;
}

fn runSdkPath(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    args: []const [:0]const u8,
) !u8 {
    var version: []const u8 = zrun_version;
    var cfg_sdk_dir: []const u8 = "";
    var toml_owned: ?[]u8 = null;
    defer if (toml_owned) |t| gpa.free(t);

    if (args.len > 0) {
        version = args[0];
    } else if (std.Io.Dir.cwd().readFileAlloc(io, "zrun.toml", gpa, .limited(1024 * 1024))) |toml_text| {
        toml_owned = toml_text;
        if (parseToml(toml_text)) |cfg| {
            version = cfg.sdk_version;
            cfg_sdk_dir = cfg.sdk_dir;
        } else |_| {}
    } else |_| {}

    const resolved = try resolveSdkDir(gpa, io, env, null, cfg_sdk_dir, version);
    defer gpa.free(resolved);
    try stdout.print("{s}\n", .{resolved});
    try stdout.flush();
    return 0;
}

pub fn runSdk(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    args: []const [:0]const u8,
) !u8 {
    if (args.len == 0 or std.mem.eql(u8, args[0], "-h") or std.mem.eql(u8, args[0], "--help")) {
        try stdout.writeAll(usage_text);
        try stdout.flush();
        return 0;
    }

    const sub = args[0];
    const rest = args[1..];

    if (std.mem.eql(u8, sub, "install")) {
        return runSdkInstall(gpa, io, env, stdout, stderr, rest);
    } else if (std.mem.eql(u8, sub, "list")) {
        return runSdkList(gpa, io, env, stdout);
    } else if (std.mem.eql(u8, sub, "uninstall")) {
        return runSdkUninstall(gpa, io, env, stdout, stderr, rest);
    } else if (std.mem.eql(u8, sub, "path")) {
        return runSdkPath(gpa, io, env, stdout, rest);
    } else if (std.mem.eql(u8, sub, "init")) {
        return runInit(gpa, io, env, stdout, stderr, rest);
    } else if (std.mem.eql(u8, sub, "check")) {
        if (rest.len > 0 and std.mem.eql(u8, rest[0], "build")) {
            const chk_rc = try runCheck(gpa, io, stdout, stderr, &.{});
            if (chk_rc != 0) return chk_rc;
            return runBuild(gpa, io, env, stdout, stderr, rest[1..], false);
        } else if (rest.len > 0 and std.mem.eql(u8, rest[0], "build-static")) {
            const chk_rc = try runCheck(gpa, io, stdout, stderr, &.{});
            if (chk_rc != 0) return chk_rc;
            const lnk_rc = try ensureTomlLinkage(gpa, io, stdout, stderr, "static");
            if (lnk_rc != 0) return lnk_rc;
            return runBuild(gpa, io, env, stdout, stderr, rest[1..], false);
        } else if (rest.len > 0 and std.mem.eql(u8, rest[0], "build-dynamic")) {
            const chk_rc = try runCheck(gpa, io, stdout, stderr, &.{});
            if (chk_rc != 0) return chk_rc;
            const lnk_rc = try ensureTomlLinkage(gpa, io, stdout, stderr, "dynamic");
            if (lnk_rc != 0) return lnk_rc;
            return runBuild(gpa, io, env, stdout, stderr, rest[1..], false);
        } else if (rest.len > 0 and std.mem.eql(u8, rest[0], "run")) {
            const chk_rc = try runCheck(gpa, io, stdout, stderr, &.{});
            if (chk_rc != 0) return chk_rc;
            return runBuild(gpa, io, env, stdout, stderr, rest[1..], true);
        }
        return runCheck(gpa, io, stdout, stderr, rest);
    } else if (std.mem.eql(u8, sub, "build-check")) {
        const chk_rc = try runCheck(gpa, io, stdout, stderr, &.{});
        if (chk_rc != 0) return chk_rc;
        return runBuild(gpa, io, env, stdout, stderr, rest, false);
    } else if (std.mem.eql(u8, sub, "build-static")) {
        const lnk_rc = try ensureTomlLinkage(gpa, io, stdout, stderr, "static");
        if (lnk_rc != 0) return lnk_rc;
        return runBuild(gpa, io, env, stdout, stderr, rest, false);
    } else if (std.mem.eql(u8, sub, "build-dynamic")) {
        const lnk_rc = try ensureTomlLinkage(gpa, io, stdout, stderr, "dynamic");
        if (lnk_rc != 0) return lnk_rc;
        return runBuild(gpa, io, env, stdout, stderr, rest, false);
    } else if (std.mem.eql(u8, sub, "build")) {
        return runBuild(gpa, io, env, stdout, stderr, rest, false);
    } else if (std.mem.eql(u8, sub, "run")) {
        return runBuild(gpa, io, env, stdout, stderr, rest, true);
    } else if (std.mem.eql(u8, sub, "update")) {
        return runSdkUpdate(gpa, io, env, stdout, stderr, rest);
    } else {
        try stderr.print("z-run sdk: unknown subcommand '{s}'\n\n{s}", .{ sub, usage_text });
        try stderr.flush();
        return 1;
    }
}

fn runInit(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    args: []const [:0]const u8,
) !u8 {
    var app_name: []const u8 = "my-app";
    var sdk_ver: []const u8 = zrun_version;
    var use_ts = false;
    var local_sdk = false;
    var force = false;
    var no_download = false;

    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (std.mem.eql(u8, a, "-h") or std.mem.eql(u8, a, "--help")) {
            try stdout.writeAll(usage_text);
            try stdout.flush();
            return 0;
        } else if (std.mem.eql(u8, a, "--ts")) {
            use_ts = true;
        } else if (std.mem.eql(u8, a, "--local")) {
            local_sdk = true;
        } else if (std.mem.eql(u8, a, "-f") or std.mem.eql(u8, a, "--force")) {
            force = true;
        } else if (std.mem.eql(u8, a, "--no-download")) {
            no_download = true;
        } else if (std.mem.eql(u8, a, "--version")) {
            if (i + 1 >= args.len) {
                try stderr.writeAll("z-run sdk init: --version requires a value\n");
                try stderr.flush();
                return 1;
            }
            i += 1;
            sdk_ver = args[i];
        } else if (a.len > 0 and a[0] == '-') {
            try stderr.print("z-run sdk init: unknown option '{s}'\n", .{a});
            try stderr.flush();
            return 1;
        } else {
            app_name = a;
        }
    }

    try stdout.print("==> Initializing z-run SDK project '{s}'...\n", .{app_name});
    try scaffoldProjectEx(gpa, io, std.Io.Dir.cwd(), app_name, use_ts, false, sdk_ver, local_sdk, force, stdout);
    try stdout.flush();

    if (!no_download) {
        const dest = try resolveSdkDir(gpa, io, env, null, if (local_sdk) "zrun-sdk" else "", sdk_ver);
        defer gpa.free(dest);
        if (!force and sdkDirInstalled(io, gpa, dest)) {
            try stdout.print("✓ Reusing cached SDK at {s}\n", .{dest});
            try stdout.flush();
        } else {
            const rc = try downloadSdkBundle(gpa, io, env, stdout, stderr, dest, sdk_ver);
            if (rc != 0) return rc;
        }
    }

    try stdout.writeAll("\nDone! Next steps:\n  z-run sdk build run\n");
    try stdout.flush();
    return 0;
}

pub const all_static_targets = [_][]const u8{
    "x86_64-linux-musl",
    "aarch64-linux-musl",
    "riscv64-linux-musl",
    "aarch64-macos",
    "x86_64-macos",
    "x86_64-freebsd",
    "aarch64-freebsd",
    "x86_64-windows-gnu",
    "aarch64-windows-gnu",
};

pub const all_dynamic_targets = [_][]const u8{
    "x86_64-linux-gnu",
    "aarch64-linux-gnu",
    "riscv64-linux-gnu",
};

fn appendUniqueTarget(gpa: Allocator, list: *std.ArrayList([]const u8), t: []const u8) !void {
    for (list.items) |existing| {
        if (std.mem.eql(u8, existing, t)) return;
    }
    try list.append(gpa, t);
}

/// Expands one or more CLI target specs (e.g. `all`, `arm64,macos`, `x86_64-freebsd`)
/// into deduplicated Zig target triples appropriate for `is_dynamic`.
pub fn resolveTargets(
    gpa: Allocator,
    raw_specs: []const []const u8,
    is_dynamic: bool,
) error{ OutOfMemory, UnsupportedDynamicTarget, UnknownTarget, UnsupportedHost }!std.ArrayList([]const u8) {
    var out: std.ArrayList([]const u8) = .empty;
    errdefer out.deinit(gpa);

    for (raw_specs) |spec| {
        var parts = std.mem.splitScalar(u8, spec, ',');
        while (parts.next()) |raw_part| {
            const p = std.mem.trim(u8, raw_part, " \t");
            if (p.len == 0) continue;

            if (std.mem.eql(u8, p, "all")) {
                if (is_dynamic) {
                    for (all_dynamic_targets) |t| try appendUniqueTarget(gpa, &out, t);
                } else {
                    for (all_static_targets) |t| try appendUniqueTarget(gpa, &out, t);
                }
            } else if (std.mem.eql(u8, p, "host")) {
                const ht = if (is_dynamic)
                    (detectDynamicTarget() orelse return error.UnsupportedDynamicTarget)
                else
                    (detectTarget() orelse return error.UnsupportedHost);
                try appendUniqueTarget(gpa, &out, ht);
            } else if (std.mem.eql(u8, p, "linux") or std.mem.eql(u8, p, "linux-x64") or std.mem.eql(u8, p, "x64") or std.mem.eql(u8, p, "x86_64")) {
                try appendUniqueTarget(gpa, &out, if (is_dynamic) "x86_64-linux-gnu" else "x86_64-linux-musl");
            } else if (std.mem.eql(u8, p, "linux-arm64") or std.mem.eql(u8, p, "arm64") or std.mem.eql(u8, p, "aarch64")) {
                try appendUniqueTarget(gpa, &out, if (is_dynamic) "aarch64-linux-gnu" else "aarch64-linux-musl");
            } else if (std.mem.eql(u8, p, "linux-riscv64") or std.mem.eql(u8, p, "riscv64")) {
                try appendUniqueTarget(gpa, &out, if (is_dynamic) "riscv64-linux-gnu" else "riscv64-linux-musl");
            } else if (std.mem.eql(u8, p, "macos") or std.mem.eql(u8, p, "macos-arm64") or std.mem.eql(u8, p, "darwin-arm64")) {
                if (is_dynamic) return error.UnsupportedDynamicTarget;
                try appendUniqueTarget(gpa, &out, "aarch64-macos");
            } else if (std.mem.eql(u8, p, "macos-x64") or std.mem.eql(u8, p, "darwin-x64")) {
                if (is_dynamic) return error.UnsupportedDynamicTarget;
                try appendUniqueTarget(gpa, &out, "x86_64-macos");
            } else if (std.mem.eql(u8, p, "freebsd") or std.mem.eql(u8, p, "freebsd-x64")) {
                if (is_dynamic) return error.UnsupportedDynamicTarget;
                try appendUniqueTarget(gpa, &out, "x86_64-freebsd");
            } else if (std.mem.eql(u8, p, "freebsd-arm64")) {
                if (is_dynamic) return error.UnsupportedDynamicTarget;
                try appendUniqueTarget(gpa, &out, "aarch64-freebsd");
            } else if (std.mem.eql(u8, p, "windows") or std.mem.eql(u8, p, "win") or std.mem.eql(u8, p, "windows-x64") or std.mem.eql(u8, p, "win-x64")) {
                if (is_dynamic) return error.UnsupportedDynamicTarget;
                try appendUniqueTarget(gpa, &out, "x86_64-windows-gnu");
            } else if (std.mem.eql(u8, p, "windows-arm64") or std.mem.eql(u8, p, "win-arm64")) {
                if (is_dynamic) return error.UnsupportedDynamicTarget;
                try appendUniqueTarget(gpa, &out, "aarch64-windows-gnu");
            } else {
                // Check exact Zig target triples.
                var matched = false;
                if (is_dynamic) {
                    for (all_dynamic_targets) |t| {
                        if (std.mem.eql(u8, p, t)) {
                            try appendUniqueTarget(gpa, &out, t);
                            matched = true;
                            break;
                        }
                    }
                    if (!matched) {
                        for (all_static_targets) |t| {
                            if (std.mem.eql(u8, p, t)) return error.UnsupportedDynamicTarget;
                        }
                        return error.UnknownTarget;
                    }
                } else {
                    for (all_static_targets) |t| {
                        if (std.mem.eql(u8, p, t)) {
                            try appendUniqueTarget(gpa, &out, t);
                            matched = true;
                            break;
                        }
                    }
                    if (!matched) return error.UnknownTarget;
                }
            }
        }
    }

    return out;
}

fn copyPortableSharedLibs(
    gpa: Allocator,
    io: Io,
    src_lib_dir: []const u8,
    dst_lib_dir: []const u8,
    needed_bases: []const []const u8,
) !void {
    const cwd = std.Io.Dir.cwd();
    try cwd.createDirPath(io, dst_lib_dir);

    var dir = try cwd.openDir(io, src_lib_dir, .{ .iterate = true });
    defer dir.close(io);

    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .file and entry.kind != .sym_link) continue;
        var wanted = false;
        for (needed_bases) |base| {
            const so_prefix = try std.fmt.allocPrint(gpa, "{s}.so", .{base});
            defer gpa.free(so_prefix);
            if (std.mem.eql(u8, entry.name, so_prefix) or
                (std.mem.startsWith(u8, entry.name, so_prefix) and entry.name.len > so_prefix.len and entry.name[so_prefix.len] == '.'))
            {
                wanted = true;
                break;
            }
        }
        if (!wanted) continue;

        const src_path = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ src_lib_dir, entry.name });
        defer gpa.free(src_path);
        const dst_path = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ dst_lib_dir, entry.name });
        defer gpa.free(dst_path);

        const data = try cwd.readFileAlloc(io, src_path, gpa, .limited(128 * 1024 * 1024));
        defer gpa.free(data);
        try cwd.writeFile(io, .{ .sub_path = dst_path, .data = data });
    }
}

fn hashFileStat(hasher: *std.crypto.hash.sha2.Sha256, io: Io, path: []const u8) void {
    hasher.update(path);
    hasher.update("\x00");
    const st = std.Io.Dir.cwd().statFile(io, path, .{}) catch {
        hasher.update("missing\x00");
        return;
    };
    const size_bytes = std.mem.toBytes(st.size);
    hasher.update(&size_bytes);
    const mtime_ns = st.mtime.nanoseconds;
    const mtime_bytes = std.mem.toBytes(mtime_ns);
    hasher.update(&mtime_bytes);
}

fn hashFileContents(gpa: Allocator, hasher: *std.crypto.hash.sha2.Sha256, io: Io, path: []const u8) void {
    hasher.update(path);
    hasher.update("\x00");
    const data = std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(64 * 1024 * 1024)) catch {
        hasher.update("unreadable\x00");
        return;
    };
    defer gpa.free(data);
    hasher.update(data);
    hasher.update("\x00");
}

/// Computes a deterministic SHA-256 hex fingerprint of all inputs that affect a
/// `z-run sdk build` output binary (flags, generated config, entry Zig source,
/// SDK libraries, and embedded asset contents).
pub fn computeBuildFingerprintHex(
    gpa: Allocator,
    io: Io,
    argv_items: []const []const u8,
    config_src: []const u8,
    entry_zig_path: []const u8,
    sdk_zig_path: []const u8,
    lib_path: []const u8,
    plugin_args: []const []const u8,
    embed_assets: []const EmbeddedAsset,
) ![64]u8 {
    var hasher = std.crypto.hash.sha2.Sha256.init(.{});
    hasher.update("zrun-sdk-cache-v1\x00");

    for (argv_items) |arg| {
        hasher.update(arg);
        hasher.update("\x00");
    }
    hasher.update("CFG\x00");
    hasher.update(config_src);
    hasher.update("\x00");

    hashFileContents(gpa, &hasher, io, entry_zig_path);
    hashFileStat(&hasher, io, sdk_zig_path);
    hashFileStat(&hasher, io, lib_path);
    for (plugin_args) |p_arg| {
        if (std.mem.endsWith(u8, p_arg, ".a") or
            std.mem.endsWith(u8, p_arg, ".lib") or
            std.mem.endsWith(u8, p_arg, ".so") or
            std.mem.endsWith(u8, p_arg, ".dylib"))
        {
            hashFileStat(&hasher, io, p_arg);
        }
    }

    var seen_disks = std.StringHashMap(void).init(gpa);
    defer seen_disks.deinit();
    for (embed_assets) |asset| {
        if (seen_disks.contains(asset.disk_path)) continue;
        try seen_disks.put(asset.disk_path, {});
        hashFileContents(gpa, &hasher, io, asset.disk_path);
    }

    var digest: [32]u8 = undefined;
    hasher.final(&digest);
    return std.fmt.bytesToHex(digest, .lower);
}

fn isBuildUpToDate(gpa: Allocator, io: Io, bin_rel: []const u8, stamp_path: []const u8, expected_hex: []const u8) bool {
    const cwd = std.Io.Dir.cwd();
    cwd.access(io, bin_rel, .{}) catch return false;
    const saved = cwd.readFileAlloc(io, stamp_path, gpa, .limited(256)) catch return false;
    defer gpa.free(saved);
    return std.mem.eql(u8, std.mem.trim(u8, saved, " \t\r\n"), expected_hex);
}

fn runBuild(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    args: []const [:0]const u8,
    always_run: bool,
) !u8 {
    var should_run = always_run;
    var force_rebuild = false;
    var run_args_start: usize = args.len;
    var cli_sdk_dir: ?[]const u8 = null;
    var target_specs: std.ArrayList([]const u8) = .empty;
    defer target_specs.deinit(gpa);

    var idx: usize = 0;
    while (idx < args.len) : (idx += 1) {
        const a = args[idx];
        if (std.mem.eql(u8, a, "-h") or std.mem.eql(u8, a, "--help")) {
            try stdout.writeAll(usage_text);
            try stdout.flush();
            return 0;
        } else if (std.mem.eql(u8, a, "-f") or std.mem.eql(u8, a, "--force")) {
            force_rebuild = true;
        } else if (std.mem.startsWith(u8, a, "--sdk-dir=")) {
            cli_sdk_dir = a["--sdk-dir=".len..];
        } else if (std.mem.eql(u8, a, "--sdk-dir")) {
            if (idx + 1 >= args.len) {
                try stderr.writeAll("z-run sdk build: --sdk-dir requires a path\n");
                try stderr.flush();
                return 1;
            }
            idx += 1;
            cli_sdk_dir = args[idx];
        } else if (std.mem.startsWith(u8, a, "--target=")) {
            try target_specs.append(gpa, a["--target=".len..]);
        } else if (std.mem.startsWith(u8, a, "target=")) {
            try target_specs.append(gpa, a["target=".len..]);
        } else if (std.mem.eql(u8, a, "--target")) {
            if (idx + 1 >= args.len) {
                try stderr.writeAll("z-run sdk build: --target requires a value (e.g. --target=all)\n");
                try stderr.flush();
                return 1;
            }
            idx += 1;
            try target_specs.append(gpa, args[idx]);
        } else if (std.mem.eql(u8, a, "run") or std.mem.eql(u8, a, "--run")) {
            should_run = true;
            run_args_start = idx + 1;
            break;
        } else if (std.mem.eql(u8, a, "--")) {
            run_args_start = idx + 1;
            break;
        } else if (always_run) {
            run_args_start = idx;
            break;
        } else {
            try stderr.print("z-run sdk build: unknown argument '{s}'\n", .{a});
            try stderr.flush();
            return 1;
        }
    }

    const toml_text = std.Io.Dir.cwd().readFileAlloc(io, "zrun.toml", gpa, .limited(1024 * 1024)) catch {
        try stderr.writeAll("z-run sdk build: zrun.toml not found (run `z-run sdk init` first)\n");
        try stderr.flush();
        return 1;
    };
    defer gpa.free(toml_text);

    const cfg = parseToml(toml_text) catch {
        try stderr.writeAll("z-run sdk build: invalid syntax in zrun.toml\n");
        try stderr.flush();
        return 1;
    };

    const is_modular = cfg.isModular();
    const is_dynamic = cfg.isDynamic();
    const explicit_targets = target_specs.items.len > 0 or cfg.target.len > 0;

    if (target_specs.items.len == 0 and cfg.target.len > 0) {
        try target_specs.append(gpa, cfg.target);
    }

    var targets = if (target_specs.items.len > 0)
        resolveTargets(gpa, target_specs.items, is_dynamic) catch |err| {
            switch (err) {
                error.UnsupportedDynamicTarget => try stderr.writeAll("z-run sdk build: dynamic (.so) linkage is only available for Linux GNU targets. Use `z-run sdk build-static --target=...` for macOS/FreeBSD.\n"),
                error.UnknownTarget => try stderr.writeAll("z-run sdk build: unknown target (use all, host, linux, arm64, riscv64, macos, macos-x64, freebsd, freebsd-arm64, or a Zig triple).\n"),
                error.UnsupportedHost => try stderr.writeAll("z-run sdk build: unsupported host target; pass --target=<triple>.\n"),
                error.OutOfMemory => return error.OutOfMemory,
            }
            try stderr.flush();
            return 1;
        }
    else blk: {
        var single: std.ArrayList([]const u8) = .empty;
        const host_t = if (is_dynamic)
            (detectDynamicTarget() orelse {
                try stderr.writeAll("z-run sdk: dynamic (.so) linkage requires a Linux GNU target (e.g. x86_64-linux-gnu).\n");
                try stderr.flush();
                return 1;
            })
        else
            (detectTarget() orelse {
                try stderr.writeAll("z-run sdk: unsupported host target; pass --target=<triple>.\n");
                try stderr.flush();
                return 1;
            });
        try single.append(gpa, host_t);
        break :blk single;
    };
    defer targets.deinit(gpa);

    const host_match_target: ?[]const u8 = if (is_dynamic) detectDynamicTarget() else detectTarget();
    const engine_base = if (is_modular) "libzrun-core" else "libzrun";

    const resolved_sdk_dir = try resolveSdkDir(gpa, io, env, cli_sdk_dir, cfg.sdk_dir, cfg.sdk_version);
    defer gpa.free(resolved_sdk_dir);

    const sdk_zig_path = try std.fmt.allocPrint(gpa, "{s}/sdk/zrun_sdk.zig", .{resolved_sdk_dir});
    defer gpa.free(sdk_zig_path);
    const config_zig_path = ".zig-cache/zrun_config.zig";

    var embed_assets: std.ArrayList(EmbeddedAsset) = .empty;
    defer {
        for (embed_assets.items) |*a| a.deinit(gpa);
        embed_assets.deinit(gpa);
    }
    if (cfg.embed.enabled) {
        embed_assets = try collectEmbeddedAssets(gpa, io, cfg, stdout);
    }

    // Emit per-project config.zig inside .zig-cache/ only when its contents changed
    // so global ~/.z-run/sdk/ stays read-only & shareable without touching mtime unnecessarily.
    const config_src = try renderConfigZigWithAssets(gpa, cfg, embed_assets.items);
    defer gpa.free(config_src);
    try std.Io.Dir.cwd().createDirPath(io, ".zig-cache");
    const need_write_cfg = blk_cfg: {
        const existing = std.Io.Dir.cwd().readFileAlloc(io, config_zig_path, gpa, .limited(4 * 1024 * 1024)) catch break :blk_cfg true;
        defer gpa.free(existing);
        break :blk_cfg !std.mem.eql(u8, existing, config_src);
    };
    if (need_write_cfg) {
        try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = config_zig_path, .data = config_src });
    }

    // Deduplicate embedded on-disk paths in the exact same order as `renderConfigZigWithAssets`
    // so `embed_N` module flags match `@embedFile("embed_N")` 1-to-1.
    var embed_dep_names: std.ArrayList([]u8) = .empty;
    defer {
        for (embed_dep_names.items) |s| gpa.free(s);
        embed_dep_names.deinit(gpa);
    }
    var embed_mod_flags: std.ArrayList([]u8) = .empty;
    defer {
        for (embed_mod_flags.items) |s| gpa.free(s);
        embed_mod_flags.deinit(gpa);
    }
    {
        var seen_disks = std.StringHashMap(void).init(gpa);
        defer seen_disks.deinit();
        for (embed_assets.items) |asset| {
            if (seen_disks.contains(asset.disk_path)) continue;
            const id = embed_dep_names.items.len;
            try seen_disks.put(asset.disk_path, {});
            try embed_dep_names.append(gpa, try std.fmt.allocPrint(gpa, "embed_{d}", .{id}));
            try embed_mod_flags.append(gpa, try std.fmt.allocPrint(gpa, "-Membed_{d}={s}", .{ id, asset.disk_path }));
        }
    }

    const opt_flag = try std.fmt.allocPrint(gpa, "-O{s}", .{cfg.optimize});
    defer gpa.free(opt_flag);
    const mroot_flag = try std.fmt.allocPrint(gpa, "-Mroot={s}", .{cfg.entry});
    defer gpa.free(mroot_flag);
    const msdk_flag = try std.fmt.allocPrint(gpa, "-Mzrun_sdk={s}", .{sdk_zig_path});
    defer gpa.free(msdk_flag);
    const mcfg_flag = try std.fmt.allocPrint(gpa, "-Mzrun_config={s}", .{config_zig_path});
    defer gpa.free(mcfg_flag);
    const engine_dyn_flag = try std.fmt.allocPrint(gpa, "-l{s}", .{std.mem.trimStart(u8, engine_base, "lib")});
    defer gpa.free(engine_dyn_flag);

    var host_exe_path: ?[]u8 = null;
    defer if (host_exe_path) |p| gpa.free(p);

    for (targets.items) |resolved_target| {
        const is_windows = std.mem.indexOf(u8, resolved_target, "windows") != null;
        const ext = if (is_dynamic)
            (if (std.mem.indexOf(u8, resolved_target, "macos") != null) "dylib" else "so")
        else if (is_windows)
            "lib"
        else
            "a";

        const lib_dir = try std.fmt.allocPrint(gpa, "{s}/lib/{s}", .{ resolved_sdk_dir, resolved_target });
        defer gpa.free(lib_dir);
        const engine_file = if (is_windows) std.mem.trimStart(u8, engine_base, "lib") else engine_base;
        const lib_path = try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, engine_file, ext });
        defer gpa.free(lib_path);

        // Auto-fetch unified all-targets SDK bundle into resolved_sdk_dir if missing.
        std.Io.Dir.cwd().access(io, lib_path, .{}) catch {
            try stdout.print("==> {s} not found; fetching unified SDK bundle ({s})...\n", .{ lib_path, cfg.sdk_version });
            try stdout.flush();
            const dl_rc = try downloadSdkBundle(gpa, io, env, stdout, stderr, resolved_sdk_dir, cfg.sdk_version);
            if (dl_rc != 0) return dl_rc;
        };

        var plugin_args: std.ArrayList([]u8) = .empty;
        defer {
            for (plugin_args.items) |p| gpa.free(p);
            plugin_args.deinit(gpa);
        }
        var needed_so_bases: std.ArrayList([]const u8) = .empty;
        defer needed_so_bases.deinit(gpa);

        try needed_so_bases.append(gpa, engine_base);

        if (is_modular) {
            const regex_base = if (cfg.feat_regex) "libzregex" else "libzregex-stub";
            const temporal_base = if (cfg.feat_temporal) "libztemporal_builtin" else "libztemporal_stub";
            try needed_so_bases.append(gpa, regex_base);
            try needed_so_bases.append(gpa, temporal_base);

            if (is_dynamic) {
                const regex_flag = if (cfg.feat_regex) "-needed-lzregex" else "-needed-lzregex-stub";
                const temporal_flag = if (cfg.feat_temporal) "-needed-lztemporal_builtin" else "-needed-lztemporal_stub";
                try plugin_args.append(gpa, try gpa.dupe(u8, regex_flag));
                try plugin_args.append(gpa, try gpa.dupe(u8, temporal_flag));
                for (official_plugins) |p| {
                    if (!cfg.isPluginEnabled(p.feature)) continue;
                    try needed_so_bases.append(gpa, p.lib_name);
                    const short_name = std.mem.trimStart(u8, p.lib_name, "lib");
                    try plugin_args.append(gpa, try std.fmt.allocPrint(gpa, "-l{s}", .{short_name}));
                    if (std.mem.eql(u8, p.feature, "qr")) {
                        for ([_][]const u8{ "libzqr_t1", "libzqr_t2", "libzqr_t3" }) |qb| {
                            try needed_so_bases.append(gpa, qb);
                            try plugin_args.append(gpa, try std.fmt.allocPrint(gpa, "-needed-l{s}", .{std.mem.trimStart(u8, qb, "lib")}));
                        }
                    } else if (std.mem.eql(u8, p.feature, "fetch")) {
                        try needed_so_bases.append(gpa, "libzfetch");
                        try plugin_args.append(gpa, try gpa.dupe(u8, "-needed-lzfetch"));
                    } else if (std.mem.eql(u8, p.feature, "dom")) {
                        for ([_][]const u8{ "libzdom", "libzhtml", "libzcss" }) |db| {
                            try needed_so_bases.append(gpa, db);
                            try plugin_args.append(gpa, try std.fmt.allocPrint(gpa, "-needed-l{s}", .{std.mem.trimStart(u8, db, "lib")}));
                        }
                    } else if (std.mem.eql(u8, p.feature, "kdl")) {
                        try needed_so_bases.append(gpa, "libzkdl");
                        try plugin_args.append(gpa, try gpa.dupe(u8, "-needed-lzkdl"));
                    } else if (std.mem.eql(u8, p.feature, "md")) {
                        try needed_so_bases.append(gpa, "libzmd");
                        try plugin_args.append(gpa, try gpa.dupe(u8, "-needed-lzmd"));
                    } else if (std.mem.eql(u8, p.feature, "xml")) {
                        try needed_so_bases.append(gpa, "libzxml");
                        try plugin_args.append(gpa, try gpa.dupe(u8, "-needed-lzxml"));
                    } else if (std.mem.eql(u8, p.feature, "shell")) {
                        try needed_so_bases.append(gpa, "libzshell");
                        try plugin_args.append(gpa, try gpa.dupe(u8, "-needed-lzshell"));
                    }
                }
            } else {
                const regex_file = if (is_windows) std.mem.trimStart(u8, regex_base, "lib") else regex_base;
                const regex_path = try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, regex_file, ext });
                try plugin_args.append(gpa, regex_path);
                const temporal_file = if (is_windows) std.mem.trimStart(u8, temporal_base, "lib") else temporal_base;
                const temporal_path = try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, temporal_file, ext });
                try plugin_args.append(gpa, temporal_path);
                for (official_plugins) |p| {
                    if (!cfg.isPluginEnabled(p.feature)) continue;
                    const p_file = if (is_windows) std.mem.trimStart(u8, p.lib_name, "lib") else p.lib_name;
                    const p_path = try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, p_file, ext });
                    try plugin_args.append(gpa, p_path);
                    if (std.mem.eql(u8, p.feature, "qr")) {
                        for ([_][]const u8{ "libzqr_t1", "libzqr_t2", "libzqr_t3" }) |qb| {
                            const q_file = if (is_windows) std.mem.trimStart(u8, qb, "lib") else qb;
                            try plugin_args.append(gpa, try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, q_file, ext }));
                        }
                    } else if (std.mem.eql(u8, p.feature, "fetch")) {
                        const f_file = if (is_windows) "zfetch" else "libzfetch";
                        try plugin_args.append(gpa, try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, f_file, ext }));
                    } else if (std.mem.eql(u8, p.feature, "dom")) {
                        for ([_][]const u8{ "libzdom", "libzhtml", "libzcss" }) |db| {
                            const d_file = if (is_windows) std.mem.trimStart(u8, db, "lib") else db;
                            try plugin_args.append(gpa, try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, d_file, ext }));
                        }
                    } else if (std.mem.eql(u8, p.feature, "kdl")) {
                        const k_file = if (is_windows) "zkdl" else "libzkdl";
                        try plugin_args.append(gpa, try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, k_file, ext }));
                    } else if (std.mem.eql(u8, p.feature, "md")) {
                        const m_file = if (is_windows) "zmd" else "libzmd";
                        try plugin_args.append(gpa, try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, m_file, ext }));
                    } else if (std.mem.eql(u8, p.feature, "xml")) {
                        const x_file = if (is_windows) "zxml" else "libzxml";
                        try plugin_args.append(gpa, try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, x_file, ext }));
                    } else if (std.mem.eql(u8, p.feature, "shell")) {
                        const sh_file = if (is_windows) "zshell" else "libzshell";
                        try plugin_args.append(gpa, try std.fmt.allocPrint(gpa, "{s}/{s}.{s}", .{ lib_dir, sh_file, ext }));
                    }
                }
            }
        }

        const out_subdir = if (explicit_targets)
            try std.fmt.allocPrint(gpa, "{s}/{s}", .{ cfg.out_dir, resolved_target })
        else
            try gpa.dupe(u8, cfg.out_dir);
        defer gpa.free(out_subdir);
        try std.Io.Dir.cwd().createDirPath(io, out_subdir);

        const bin_rel = if (is_windows and !std.mem.endsWith(u8, cfg.app_name, ".exe"))
            try std.fmt.allocPrint(gpa, "{s}/{s}.exe", .{ out_subdir, cfg.app_name })
        else
            try std.fmt.allocPrint(gpa, "{s}/{s}", .{ out_subdir, cfg.app_name });
        defer gpa.free(bin_rel);
        const emit_flag = try std.fmt.allocPrint(gpa, "-femit-bin={s}", .{bin_rel});
        defer gpa.free(emit_flag);

        const is_host_target = if (host_match_target) |ht| std.mem.eql(u8, ht, resolved_target) else false;

        var argv: std.ArrayList([]const u8) = .empty;
        defer argv.deinit(gpa);
        try argv.appendSlice(gpa, &.{ "zig", "build-exe", opt_flag });
        if (explicit_targets or !is_host_target) {
            try argv.appendSlice(gpa, &.{ "-target", resolved_target });
        }
        if (cfg.strip) try argv.append(gpa, "-fstrip");
        if (is_dynamic) {
            try argv.appendSlice(gpa, &.{ "-lc", "-L", lib_dir });
        }
        try argv.appendSlice(gpa, &.{
            "--dep",    "zrun_sdk",
            "--dep",    "zrun_config",
            mroot_flag, msdk_flag,
            "--dep",    "zrun_sdk",
        });
        for (embed_dep_names.items) |dep_name| {
            try argv.appendSlice(gpa, &.{ "--dep", dep_name });
        }
        try argv.append(gpa, mcfg_flag);
        for (embed_mod_flags.items) |m_flag| {
            try argv.append(gpa, m_flag);
        }
        if (is_dynamic) {
            try argv.append(gpa, engine_dyn_flag);
        } else {
            try argv.append(gpa, lib_path);
        }
        for (plugin_args.items) |p_arg| {
            try argv.append(gpa, p_arg);
        }
        if (is_dynamic) {
            // Portable layout: copy needed .so files into <out_subdir>/lib/ and set $ORIGIN/lib.
            try argv.appendSlice(gpa, &.{ "-rpath", "$ORIGIN/lib" });
        }
        try argv.append(gpa, emit_flag);

        // Incremental build cache: skip `zig build-exe` when the output binary exists
        // and the SHA-256 fingerprint of flags, config, main.zig, SDK libs, and embedded
        // assets matches the previous successful build stamp.
        const stamp_path = try std.fmt.allocPrint(gpa, ".zig-cache/build-{s}-{s}.sha256", .{ resolved_target, cfg.linkage });
        defer gpa.free(stamp_path);
        const fingerprint = try computeBuildFingerprintHex(
            gpa,
            io,
            argv.items,
            config_src,
            cfg.entry,
            sdk_zig_path,
            lib_path,
            plugin_args.items,
            embed_assets.items,
        );

        if (!force_rebuild and isBuildUpToDate(gpa, io, bin_rel, stamp_path, &fingerprint)) {
            try stdout.print("✓ Up to date ./{s}\n", .{bin_rel});
            try stdout.flush();
            if (is_host_target and host_exe_path == null) {
                host_exe_path = try std.fmt.allocPrint(gpa, "./{s}", .{bin_rel});
            }
            continue;
        }

        try stdout.print("==> Building ./{s} ({s}, {s}, {s}, {d} plugin(s))...\n", .{
            bin_rel,
            resolved_target,
            cfg.optimize,
            cfg.linkage,
            plugin_args.items.len,
        });
        try stdout.flush();

        var build_child = std.process.spawn(io, .{
            .argv = argv.items,
            .environ_map = env,
        }) catch |err| {
            try stderr.print("z-run sdk build: failed to spawn `zig` (is Zig 0.17 installed?): {t}\n", .{err});
            try stderr.flush();
            return 1;
        };
        const build_term = build_child.wait(io) catch |err| {
            try stderr.print("z-run sdk build: zig build-exe failed: {t}\n", .{err});
            try stderr.flush();
            return 1;
        };
        const build_rc: u8 = switch (build_term) {
            .exited => |code| code,
            else => 1,
        };
        if (build_rc != 0) return build_rc;

        if (is_dynamic) {
            const dst_lib_dir = try std.fmt.allocPrint(gpa, "{s}/lib", .{out_subdir});
            defer gpa.free(dst_lib_dir);
            try copyPortableSharedLibs(gpa, io, lib_dir, dst_lib_dir, needed_so_bases.items);
            try stdout.print("✓ Built ./{s} (+ portable libs in ./{s}/)\n", .{ bin_rel, dst_lib_dir });
        } else {
            try stdout.print("✓ Built ./{s}\n", .{bin_rel});
        }
        try stdout.flush();

        // Persist build fingerprint stamp for instant subsequent `z-run sdk run`.
        std.Io.Dir.cwd().writeFile(io, .{ .sub_path = stamp_path, .data = &fingerprint }) catch {};

        if (is_host_target and host_exe_path == null) {
            host_exe_path = try std.fmt.allocPrint(gpa, "./{s}", .{bin_rel});
        }
    }

    if (!should_run) return 0;

    const exe_path = host_exe_path orelse {
        try stdout.writeAll("(skip run: built target(s) do not match this host platform)\n");
        try stdout.flush();
        return 0;
    };

    var run_argv: std.ArrayList([]const u8) = .empty;
    defer run_argv.deinit(gpa);
    try run_argv.append(gpa, exe_path);
    if (run_args_start < args.len) {
        for (args[run_args_start..]) |extra| try run_argv.append(gpa, extra);
    }

    try stdout.flush();
    var run_child = std.process.spawn(io, .{
        .argv = run_argv.items,
        .environ_map = env,
    }) catch |err| {
        try stderr.print("z-run sdk run: failed to launch {s}: {t}\n", .{ exe_path, err });
        try stderr.flush();
        return 1;
    };
    const run_term = run_child.wait(io) catch |err| {
        try stderr.print("z-run sdk run: process failed: {t}\n", .{err});
        try stderr.flush();
        return 1;
    };
    return switch (run_term) {
        .exited => |code| code,
        else => 1,
    };
}

fn runSdkUpdate(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    args: []const [:0]const u8,
) !u8 {
    var target_ver: []const u8 = "latest";
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (std.mem.eql(u8, a, "-h") or std.mem.eql(u8, a, "--help")) {
            try stdout.writeAll(usage_text);
            try stdout.flush();
            return 0;
        } else if (std.mem.eql(u8, a, "--version")) {
            if (i + 1 >= args.len) {
                try stderr.writeAll("z-run sdk update: --version requires a value\n");
                try stderr.flush();
                return 1;
            }
            i += 1;
            target_ver = args[i];
        } else {
            try stderr.print("z-run sdk update: unknown option '{s}'\n", .{a});
            try stderr.flush();
            return 1;
        }
    }

    var cfg_sdk_dir: []const u8 = "";
    var toml_owned: ?[]u8 = null;
    defer if (toml_owned) |t| gpa.free(t);

    if (std.Io.Dir.cwd().readFileAlloc(io, "zrun.toml", gpa, .limited(1024 * 1024))) |toml_text| {
        toml_owned = toml_text;
        if (parseToml(toml_text)) |cfg| {
            cfg_sdk_dir = cfg.sdk_dir;
        } else |_| {}
    } else |_| {}

    const sdk_dir = try resolveSdkDir(gpa, io, env, null, cfg_sdk_dir, target_ver);
    defer gpa.free(sdk_dir);
    return downloadSdkBundle(gpa, io, env, stdout, stderr, sdk_dir, target_ver);
}

// ============================================================================
// Static JS/TS feature usage scanner (`z-run sdk check` & `build-check`)
// ============================================================================

pub const DetectedFeatures = struct {
    regex: bool = false,
    temporal: bool = false,
    yaml: bool = false,
    toml: bool = false,
    voca: bool = false,
    args: bool = false,
    crypto: bool = false,
    qr: bool = false,
    fetch: bool = false,
    dom: bool = false,
    kdl: bool = false,
    md: bool = false,
    xml: bool = false,
    shell: bool = false,
    files_scanned: usize = 0,
};

fn isIdentStart(c: u8) bool {
    return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or c == '_' or c == '$';
}

fn isIdentPart(c: u8) bool {
    return isIdentStart(c) or (c >= '0' and c <= '9');
}

fn isKeywordBeforeRegex(word: []const u8) bool {
    const kws = [_][]const u8{
        "return",  "case",       "throw",   "in", "of", "typeof", "void", "delete", "new", "yield", "await", "else", "do",
        "default", "instanceof", "extends",
    };
    for (kws) |kw| {
        if (std.mem.eql(u8, word, kw)) return true;
    }
    return false;
}

fn isControlHeaderKw(word: []const u8) bool {
    return std.mem.eql(u8, word, "if") or
        std.mem.eql(u8, word, "while") or
        std.mem.eql(u8, word, "for") or
        std.mem.eql(u8, word, "with");
}

fn nextNonWsIsLParen(src: []const u8, start: usize) bool {
    var j = start;
    while (j < src.len and (src[j] == ' ' or src[j] == '\t' or src[j] == '\r' or src[j] == '\n')) : (j += 1) {}
    return j < src.len and src[j] == '(';
}

/// Scans a single JS/TS source buffer for global plugin/regex references while
/// skipping comments and string literals (descending into `${...}` template
/// interpolations), and records relative import specifiers.
pub fn scanJsSource(
    gpa: Allocator,
    src: []const u8,
    out: *DetectedFeatures,
    imports_out: ?*std.ArrayList([]u8),
) !void {
    var i: usize = 0;
    var prev_can_end_expr = false;
    var prev_dot = false;
    var prev_was_os = false;
    var prev_was_ctrl_kw = false;
    var expect_import_str = false;

    var brace_depth: usize = 0;
    var tpl_brace_depths: [32]usize = @splat(0);
    var tpl_depth: usize = 0;

    var paren_is_ctrl: [64]bool = @splat(false);
    var paren_depth: usize = 0;

    while (i < src.len) {
        const c = src[i];

        // Skip whitespace
        if (c == ' ' or c == '\t' or c == '\r' or c == '\n') {
            i += 1;
            continue;
        }

        // Line comment //
        if (c == '/' and i + 1 < src.len and src[i + 1] == '/') {
            i += 2;
            while (i < src.len and src[i] != '\n') : (i += 1) {}
            continue;
        }

        // Block comment /* ... */
        if (c == '/' and i + 1 < src.len and src[i + 1] == '*') {
            i += 2;
            while (i + 1 < src.len and !(src[i] == '*' and src[i + 1] == '/')) : (i += 1) {}
            i = @min(i + 2, src.len);
            continue;
        }

        // String literal ("..." or '...')
        if (c == '"' or c == '\'') {
            const quote = c;
            const start = i + 1;
            i += 1;
            while (i < src.len) {
                if (src[i] == '\\' and i + 1 < src.len) {
                    i += 2;
                    continue;
                }
                if (src[i] == quote) break;
                i += 1;
            }
            const lit = src[start..@min(i, src.len)];
            if (expect_import_str) {
                if (imports_out) |list| {
                    if (std.mem.startsWith(u8, lit, "./") or
                        std.mem.startsWith(u8, lit, "../") or
                        url_cache.isHttpUrl(lit) or
                        (std.mem.startsWith(u8, lit, "/") and !std.mem.startsWith(u8, lit, "//")))
                    {
                        try list.append(gpa, try gpa.dupe(u8, lit));
                    }
                }
                expect_import_str = false;
            }
            if (i < src.len) i += 1;
            prev_can_end_expr = true;
            prev_dot = false;
            prev_was_os = false;
            prev_was_ctrl_kw = false;
            continue;
        }

        // Template literal (`...`) — descends into `${ ... }` expressions!
        if (c == '`') {
            i += 1;
            var entered_interp = false;
            while (i < src.len) {
                if (src[i] == '\\' and i + 1 < src.len) {
                    i += 2;
                    continue;
                }
                if (src[i] == '$' and i + 1 < src.len and src[i + 1] == '{') {
                    if (tpl_depth < tpl_brace_depths.len) {
                        tpl_brace_depths[tpl_depth] = brace_depth;
                        tpl_depth += 1;
                    }
                    i += 2;
                    entered_interp = true;
                    break;
                }
                if (src[i] == '`') {
                    i += 1;
                    break;
                }
                i += 1;
            }
            prev_can_end_expr = !entered_interp;
            prev_dot = false;
            prev_was_os = false;
            prev_was_ctrl_kw = false;
            expect_import_str = false;
            continue;
        }

        // Closing '}' of a `${ ... }` template interpolation: resume scanning template tail
        if (c == '}' and tpl_depth > 0 and brace_depth == tpl_brace_depths[tpl_depth - 1]) {
            tpl_depth -= 1;
            i += 1;
            var entered_interp = false;
            while (i < src.len) {
                if (src[i] == '\\' and i + 1 < src.len) {
                    i += 2;
                    continue;
                }
                if (src[i] == '$' and i + 1 < src.len and src[i + 1] == '{') {
                    if (tpl_depth < tpl_brace_depths.len) {
                        tpl_brace_depths[tpl_depth] = brace_depth;
                        tpl_depth += 1;
                    }
                    i += 2;
                    entered_interp = true;
                    break;
                }
                if (src[i] == '`') {
                    i += 1;
                    break;
                }
                i += 1;
            }
            prev_can_end_expr = !entered_interp;
            prev_dot = false;
            prev_was_os = false;
            prev_was_ctrl_kw = false;
            expect_import_str = false;
            continue;
        }

        // RegExp literal vs division operator
        if (c == '/' and !prev_can_end_expr) {
            out.regex = true;
            i += 1;
            var in_class = false;
            while (i < src.len) {
                if (src[i] == '\\' and i + 1 < src.len) {
                    i += 2;
                    continue;
                }
                if (src[i] == '[') in_class = true else if (src[i] == ']') in_class = false else if (src[i] == '/' and !in_class) {
                    i += 1;
                    while (i < src.len and isIdentStart(src[i])) : (i += 1) {}
                    break;
                } else if (src[i] == '\n') break;
                i += 1;
            }
            prev_can_end_expr = true;
            prev_dot = false;
            prev_was_os = false;
            prev_was_ctrl_kw = false;
            continue;
        }

        // Identifier / keyword
        if (isIdentStart(c)) {
            const start = i;
            i += 1;
            while (i < src.len and isIdentPart(src[i])) : (i += 1) {}
            const ident = src[start..i];

            if (prev_dot) {
                if (prev_was_os) {
                    if (std.mem.eql(u8, ident, "crypto")) out.crypto = true;
                    if (std.mem.eql(u8, ident, "argsParser")) out.args = true;
                    if (std.mem.eql(u8, ident, "shell")) out.shell = true;
                }
                if (std.mem.eql(u8, ident, "YAML")) out.yaml = true;
                if (std.mem.eql(u8, ident, "TOML")) out.toml = true;
                if (std.mem.eql(u8, ident, "Voca")) out.voca = true;
                if (std.mem.eql(u8, ident, "ParseArgs")) out.args = true;
                if (std.mem.eql(u8, ident, "Crypto")) out.crypto = true;
                if (std.mem.eql(u8, ident, "Qr")) out.qr = true;
                if (std.mem.eql(u8, ident, "fetch") or std.mem.eql(u8, ident, "Headers")) out.fetch = true;
                if (std.mem.eql(u8, ident, "DOM") or std.mem.eql(u8, ident, "DOMParser") or std.mem.eql(u8, ident, "getComputedStyle")) out.dom = true;
                if (std.mem.eql(u8, ident, "KDL")) out.kdl = true;
                if (std.mem.eql(u8, ident, "Markdown")) out.md = true;
                if (std.mem.eql(u8, ident, "XML")) out.xml = true;
                if (std.mem.eql(u8, ident, "Shell") or std.mem.eql(u8, ident, "ShellError")) out.shell = true;
                if (std.mem.eql(u8, ident, "RegExp")) out.regex = true;
                if (std.mem.eql(u8, ident, "Temporal") or std.mem.eql(u8, ident, "toTemporalInstant")) out.temporal = true;
                // Implicit String methods that compile RegExp internally even with string args
                if ((std.mem.eql(u8, ident, "match") or std.mem.eql(u8, ident, "matchAll") or std.mem.eql(u8, ident, "search")) and nextNonWsIsLParen(src, i)) {
                    out.regex = true;
                }
            } else {
                if (std.mem.eql(u8, ident, "YAML")) out.yaml = true;
                if (std.mem.eql(u8, ident, "TOML")) out.toml = true;
                if (std.mem.eql(u8, ident, "Voca")) out.voca = true;
                if (std.mem.eql(u8, ident, "ParseArgs")) out.args = true;
                if (std.mem.eql(u8, ident, "Crypto")) out.crypto = true;
                if (std.mem.eql(u8, ident, "Qr")) out.qr = true;
                if (std.mem.eql(u8, ident, "fetch") or std.mem.eql(u8, ident, "Headers")) out.fetch = true;
                if (std.mem.eql(u8, ident, "DOM") or std.mem.eql(u8, ident, "DOMParser") or std.mem.eql(u8, ident, "getComputedStyle") or std.mem.eql(u8, ident, "document")) out.dom = true;
                if (std.mem.eql(u8, ident, "KDL")) out.kdl = true;
                if (std.mem.eql(u8, ident, "Markdown")) out.md = true;
                if (std.mem.eql(u8, ident, "XML")) out.xml = true;
                if (std.mem.eql(u8, ident, "Shell") or std.mem.eql(u8, ident, "ShellError")) out.shell = true;
                if (std.mem.eql(u8, ident, "RegExp")) out.regex = true;
                if (std.mem.eql(u8, ident, "Temporal")) out.temporal = true;
                // Dynamic code execution may evaluate arbitrary regexes at runtime
                if ((std.mem.eql(u8, ident, "eval") or std.mem.eql(u8, ident, "Function")) and nextNonWsIsLParen(src, i)) {
                    out.regex = true;
                }
            }

            if (!prev_dot and (std.mem.eql(u8, ident, "from") or std.mem.eql(u8, ident, "import"))) {
                expect_import_str = true;
            } else {
                expect_import_str = false;
            }

            prev_was_os = !prev_dot and std.mem.eql(u8, ident, "os");
            prev_was_ctrl_kw = !prev_dot and isControlHeaderKw(ident);
            prev_dot = false;
            prev_can_end_expr = !isKeywordBeforeRegex(ident);
            continue;
        }

        // Number
        if (c >= '0' and c <= '9') {
            i += 1;
            while (i < src.len and (isIdentPart(src[i]) or src[i] == '.')) : (i += 1) {}
            prev_can_end_expr = true;
            prev_dot = false;
            prev_was_os = false;
            prev_was_ctrl_kw = false;
            expect_import_str = false;
            continue;
        }

        // Punctuation
        if (c == '.') {
            prev_dot = true;
            prev_can_end_expr = false;
            prev_was_ctrl_kw = false;
            expect_import_str = false;
        } else if (c == '(') {
            if (paren_depth < paren_is_ctrl.len) {
                paren_is_ctrl[paren_depth] = prev_was_ctrl_kw;
                paren_depth += 1;
            }
            prev_dot = false;
            prev_was_os = false;
            prev_was_ctrl_kw = false;
            prev_can_end_expr = false;
        } else if (c == ')') {
            var was_ctrl = false;
            if (paren_depth > 0) {
                paren_depth -= 1;
                was_ctrl = paren_is_ctrl[paren_depth];
            }
            prev_dot = false;
            prev_was_os = false;
            prev_was_ctrl_kw = false;
            // After `if (...)` / `while (...)` / `for (...)` / `with (...)`, `/` starts a RegExp!
            prev_can_end_expr = !was_ctrl;
            expect_import_str = false;
        } else {
            if (c == '{') {
                brace_depth += 1;
            } else if (c == '}' and brace_depth > 0) {
                brace_depth -= 1;
            }
            prev_dot = false;
            prev_was_os = false;
            prev_was_ctrl_kw = false;
            prev_can_end_expr = (c == ']');
            expect_import_str = false;
        }
        i += 1;
    }

    // `dom_plugin.zig` uses `/\s+/` internally (`getElementsByClassName`) and DOM libraries use RegExp.
    if (out.dom) out.regex = true;
}

fn readModuleWithFallback(gpa: Allocator, io: Io, path: []const u8) ?[]u8 {
    if (std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(16 * 1024 * 1024))) |buf| {
        return buf;
    } else |_| {}
    const exts = [_][]const u8{ ".js", ".ts", ".mjs", ".mts", "/index.js", "/index.ts" };
    for (exts) |ext| {
        const cand = std.mem.concat(gpa, u8, &.{ path, ext }) catch continue;
        defer gpa.free(cand);
        if (std.Io.Dir.cwd().readFileAlloc(io, cand, gpa, .limited(16 * 1024 * 1024))) |buf| {
            return buf;
        } else |_| {}
    }
    return null;
}

fn isScriptExt(path: []const u8) bool {
    const ext = fileExtensionNoDot(path);
    return std.ascii.eqlIgnoreCase(ext, "js") or
        std.ascii.eqlIgnoreCase(ext, "mjs") or
        std.ascii.eqlIgnoreCase(ext, "cjs") or
        std.ascii.eqlIgnoreCase(ext, "ts") or
        std.ascii.eqlIgnoreCase(ext, "mts");
}

fn fileExtensionNoDot(path: []const u8) []const u8 {
    const base = std.fs.path.basename(path);
    const dot = std.mem.lastIndexOfScalar(u8, base, '.') orelse return "";
    if (dot == 0 or dot + 1 >= base.len) return "";
    return base[dot + 1 ..];
}

fn trimDotExt(ext: []const u8) []const u8 {
    return std.mem.trimStart(u8, ext, ".");
}

fn extInList(ext: []const u8, list: []const []const u8) bool {
    if (ext.len == 0) return false;
    for (list) |item| {
        const norm = trimDotExt(item);
        if (norm.len > 0 and std.ascii.eqlIgnoreCase(ext, norm)) return true;
    }
    return false;
}

fn hasDotDotSegment(path: []const u8) bool {
    var it = std.mem.splitAny(u8, path, "/\\");
    while (it.next()) |seg| {
        if (std.mem.eql(u8, seg, "..")) return true;
    }
    return false;
}

fn isHardExcludedDir(name: []const u8, out_dir: []const u8) bool {
    const hard_dirs = [_][]const u8{
        ".git", ".zig-cache", "zig-out", "bin", "node_modules", ".zrun-cache",
    };
    for (hard_dirs) |d| {
        if (std.mem.eql(u8, name, d)) return true;
    }
    const norm_out = std.mem.trim(u8, out_dir, "./\\");
    if (norm_out.len > 0 and std.mem.eql(u8, name, norm_out)) return true;
    return false;
}

fn stripLeadingDotSlash(s: []const u8) []const u8 {
    var cur = s;
    while (std.mem.startsWith(u8, cur, "./")) {
        cur = cur[2..];
    }
    return cur;
}

fn isHardExcludedFile(rel_path: []const u8, entry_zig: []const u8) bool {
    if (std.mem.eql(u8, rel_path, "zrun.toml") or
        std.mem.eql(u8, rel_path, "main.zig") or
        std.mem.eql(u8, rel_path, ".gitignore"))
    {
        return true;
    }
    const norm_entry = stripLeadingDotSlash(entry_zig);
    if (norm_entry.len > 0 and std.mem.eql(u8, rel_path, norm_entry)) return true;
    return false;
}

/// Glob matcher supporting `*` (single segment), `**` (cross-segment), and `?`.
pub fn globMatch(pattern: []const u8, path: []const u8) bool {
    const norm_pat = stripLeadingDotSlash(pattern);
    const norm_path = stripLeadingDotSlash(path);
    return globMatchInner(norm_pat, norm_path);
}

fn globMatchInner(pat: []const u8, s: []const u8) bool {
    if (pat.len == 0) return s.len == 0;

    if (pat.len >= 2 and pat[0] == '*' and pat[1] == '*') {
        // Skip consecutive `*` and optional following `/`.
        var next_pat = pat[2..];
        while (next_pat.len > 0 and next_pat[0] == '*') next_pat = next_pat[1..];
        if (next_pat.len > 0 and next_pat[0] == '/') next_pat = next_pat[1..];
        if (next_pat.len == 0) return true;
        // Try matching at every position in `s`.
        var i: usize = 0;
        while (i <= s.len) : (i += 1) {
            if (globMatchInner(next_pat, s[i..])) return true;
        }
        return false;
    }

    if (pat[0] == '*') {
        const next_pat = pat[1..];
        var i: usize = 0;
        while (i <= s.len) : (i += 1) {
            if (i > 0 and s[i - 1] == '/') break;
            if (globMatchInner(next_pat, s[i..])) return true;
        }
        return false;
    }

    if (s.len == 0) return false;
    if (pat[0] == '?' and s[0] != '/') {
        return globMatchInner(pat[1..], s[1..]);
    }
    if (pat[0] == s[0]) {
        return globMatchInner(pat[1..], s[1..]);
    }
    return false;
}

fn pathExcluded(rel_path: []const u8, exclude_paths: []const []const u8) bool {
    for (exclude_paths) |pat| {
        if (pat.len == 0) continue;
        if (globMatch(pat, rel_path)) return true;
        // If user passed a directory prefix like "assets/videos", also exclude children.
        const trimmed = std.mem.trim(u8, pat, "./");
        if (trimmed.len > 0 and std.mem.startsWith(u8, rel_path, trimmed) and
            rel_path.len > trimmed.len and rel_path[trimmed.len] == '/')
        {
            return true;
        }
    }
    return false;
}

const EmbedWalkCtx = struct {
    gpa: Allocator,
    io: Io,
    cfg: SdkConfig,
    extensions: []const []const u8,
    exclude_extensions: []const []const u8,
    exclude_paths: []const []const u8,
    max_bytes: u64,
    seen_keys: *std.StringHashMap(void),
    assets: *std.ArrayList(EmbeddedAsset),
    stdout: *std.Io.Writer,
};

fn walkEmbedDir(wctx: *EmbedWalkCtx, rel_dir: []const u8, depth: usize) !void {
    if (depth > 32) return;
    const cwd = std.Io.Dir.cwd();
    var dir = if (rel_dir.len == 0 or std.mem.eql(u8, rel_dir, "."))
        cwd.openDir(wctx.io, ".", .{ .iterate = true }) catch return
    else
        cwd.openDir(wctx.io, rel_dir, .{ .iterate = true }) catch return;
    defer dir.close(wctx.io);

    // Collect entry names and sort for deterministic builds.
    var names: std.ArrayList([]u8) = .empty;
    defer {
        for (names.items) |n| wctx.gpa.free(n);
        names.deinit(wctx.gpa);
    }

    var it = dir.iterate();
    while (it.next(wctx.io) catch null) |entry| {
        try names.append(wctx.gpa, try wctx.gpa.dupe(u8, entry.name));
    }
    std.mem.sort([]u8, names.items, {}, struct {
        fn lessThan(_: void, a: []u8, b: []u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    for (names.items) |name| {
        const st = dir.statFile(wctx.io, name, .{ .follow_symlinks = false }) catch continue;
        if (st.kind == .sym_link) continue;

        const child_rel = if (rel_dir.len == 0 or std.mem.eql(u8, rel_dir, "."))
            try wctx.gpa.dupe(u8, name)
        else
            try std.fmt.allocPrint(wctx.gpa, "{s}/{s}", .{ rel_dir, name });
        defer wctx.gpa.free(child_rel);

        if (st.kind == .directory) {
            if (isHardExcludedDir(name, wctx.cfg.out_dir)) continue;
            if (pathExcluded(child_rel, wctx.exclude_paths)) continue;
            try walkEmbedDir(wctx, child_rel, depth + 1);
            continue;
        }
        if (st.kind != .file) continue;

        if (isHardExcludedFile(child_rel, wctx.cfg.entry)) continue;
        if (pathExcluded(child_rel, wctx.exclude_paths)) continue;

        const ext = fileExtensionNoDot(child_rel);
        if (extInList(ext, wctx.exclude_extensions)) continue;
        if (!extInList(ext, wctx.extensions)) continue;

        if (wctx.max_bytes > 0 and st.size > wctx.max_bytes) {
            try wctx.stdout.print("  skip embed '{s}' ({d} bytes > max_file_mb={d})\n", .{
                child_rel, st.size, wctx.cfg.embed.max_file_mb,
            });
            continue;
        }

        if (wctx.seen_keys.contains(child_rel)) continue;
        try wctx.seen_keys.put(try wctx.gpa.dupe(u8, child_rel), {});
        try wctx.assets.append(wctx.gpa, .{
            .key = try wctx.gpa.dupe(u8, child_rel),
            .disk_path = try wctx.gpa.dupe(u8, child_rel),
            .final_url = null,
            .size = @intCast(st.size),
            .is_remote = false,
        });
    }
}

pub fn collectEmbeddedAssets(
    gpa: Allocator,
    io: Io,
    cfg: SdkConfig,
    stdout: *std.Io.Writer,
) !std.ArrayList(EmbeddedAsset) {
    var assets: std.ArrayList(EmbeddedAsset) = .empty;
    errdefer {
        for (assets.items) |*a| a.deinit(gpa);
        assets.deinit(gpa);
    }

    var seen_keys = std.StringHashMap(void).init(gpa);
    defer {
        var it = seen_keys.keyIterator();
        while (it.next()) |k| gpa.free(k.*);
        seen_keys.deinit();
    }

    var parsed_inc = try parseTomlStringArray(gpa, cfg.embed.include_raw);
    defer parsed_inc.deinit(gpa);
    const default_inc = [_][]const u8{"."};
    const includes: []const []const u8 = if (parsed_inc.items.len > 0) parsed_inc.items else &default_inc;

    var parsed_ext = try parseTomlStringArray(gpa, cfg.embed.extensions_raw);
    defer parsed_ext.deinit(gpa);
    const extensions: []const []const u8 = if (parsed_ext.items.len > 0) parsed_ext.items else &default_embed_extensions;

    var parsed_exc_ext = try parseTomlStringArray(gpa, cfg.embed.exclude_extensions_raw);
    defer parsed_exc_ext.deinit(gpa);

    var parsed_exc_paths = try parseTomlStringArray(gpa, cfg.embed.exclude_paths_raw);
    defer parsed_exc_paths.deinit(gpa);

    const max_bytes: u64 = cfg.embed.max_file_mb * 1024 * 1024;
    const cwd = std.Io.Dir.cwd();

    // 1. Always embed the entry script (`app.js` / `app.ts`) first.
    const norm_script = stripLeadingDotSlash(cfg.script);
    if (norm_script.len > 0 and !hasDotDotSegment(norm_script)) {
        if (cwd.statFile(io, norm_script, .{ .follow_symlinks = false })) |st| {
            if (st.kind == .file) {
                try seen_keys.put(try gpa.dupe(u8, norm_script), {});
                try assets.append(gpa, .{
                    .key = try gpa.dupe(u8, norm_script),
                    .disk_path = try gpa.dupe(u8, norm_script),
                    .final_url = null,
                    .size = @intCast(st.size),
                    .is_remote = false,
                });
            }
        } else |_| {}
    }

    // 2. Walk configured `include` paths applying exclusions & extension allowlist.
    var wctx = EmbedWalkCtx{
        .gpa = gpa,
        .io = io,
        .cfg = cfg,
        .extensions = extensions,
        .exclude_extensions = parsed_exc_ext.items,
        .exclude_paths = parsed_exc_paths.items,
        .max_bytes = max_bytes,
        .seen_keys = &seen_keys,
        .assets = &assets,
        .stdout = stdout,
    };

    for (includes) |raw_inc| {
        if (raw_inc.len == 0 or hasDotDotSegment(raw_inc)) continue;
        const inc = stripLeadingDotSlash(raw_inc);
        if (inc.len == 0 or std.mem.eql(u8, raw_inc, ".")) {
            try walkEmbedDir(&wctx, "", 0);
            continue;
        }
        const st = cwd.statFile(io, inc, .{ .follow_symlinks = false }) catch continue;
        if (st.kind == .directory) {
            if (!pathExcluded(inc, parsed_exc_paths.items)) {
                try walkEmbedDir(&wctx, inc, 0);
            }
        } else if (st.kind == .file) {
            if (isHardExcludedFile(inc, cfg.entry)) continue;
            if (pathExcluded(inc, parsed_exc_paths.items)) continue;
            const ext = fileExtensionNoDot(inc);
            if (extInList(ext, parsed_exc_ext.items)) continue;
            if (max_bytes > 0 and st.size > max_bytes) continue;
            if (!seen_keys.contains(inc)) {
                try seen_keys.put(try gpa.dupe(u8, inc), {});
                try assets.append(gpa, .{
                    .key = try gpa.dupe(u8, inc),
                    .disk_path = try gpa.dupe(u8, inc),
                    .final_url = null,
                    .size = @intCast(st.size),
                    .is_remote = false,
                });
            }
        }
    }

    // 3. Crawl remote `import ... from "https://..."` modules & transitive CDN sub-imports.
    if (cfg.embed.urls) {
        var url_visited = std.StringHashMap(void).init(gpa);
        defer {
            var it = url_visited.keyIterator();
            while (it.next()) |k| gpa.free(k.*);
            url_visited.deinit();
        }

        var url_queue: std.ArrayList([]u8) = .empty;
        defer {
            for (url_queue.items) |u| gpa.free(u);
            url_queue.deinit(gpa);
        }

        // Seed URL queue by scanning all embedded JS/TS local files.
        const local_count = assets.items.len;
        for (assets.items[0..local_count]) |asset| {
            if (!isScriptExt(asset.disk_path)) continue;
            const src = cwd.readFileAlloc(io, asset.disk_path, gpa, .limited(32 * 1024 * 1024)) catch continue;
            defer gpa.free(src);

            var dummy: DetectedFeatures = .{};
            var imports: std.ArrayList([]u8) = .empty;
            defer {
                for (imports.items) |imp| gpa.free(imp);
                imports.deinit(gpa);
            }
            try scanJsSource(gpa, src, &dummy, &imports);
            for (imports.items) |imp| {
                if (url_cache.isHttpUrl(imp) and !url_visited.contains(imp)) {
                    try url_queue.append(gpa, try gpa.dupe(u8, imp));
                }
            }
        }

        var qi: usize = 0;
        while (qi < url_queue.items.len) : (qi += 1) {
            const req_url = url_queue.items[qi];
            if (url_visited.contains(req_url)) continue;
            try url_visited.put(try gpa.dupe(u8, req_url), {});

            const fetched = url_cache.fetchOrReadCached(io, gpa, req_url, ".zrun-cache") catch |err| {
                try stdout.print("  warn: cannot embed remote URL '{s}' ({s})\n", .{ req_url, @errorName(err) });
                continue;
            };
            defer gpa.free(fetched.source);
            defer gpa.free(fetched.final_url);
            defer gpa.free(fetched.cache_path);

            const norm_cache = stripLeadingDotSlash(fetched.cache_path);
            if (!seen_keys.contains(req_url)) {
                try seen_keys.put(try gpa.dupe(u8, req_url), {});
                try assets.append(gpa, .{
                    .key = try gpa.dupe(u8, req_url),
                    .disk_path = try gpa.dupe(u8, norm_cache),
                    .final_url = try gpa.dupe(u8, fetched.final_url),
                    .size = fetched.source.len,
                    .is_remote = true,
                });
            }
            // Also register final_url alias (shares the same @embedFile slice).
            if (!std.mem.eql(u8, fetched.final_url, req_url) and !seen_keys.contains(fetched.final_url)) {
                try seen_keys.put(try gpa.dupe(u8, fetched.final_url), {});
                try assets.append(gpa, .{
                    .key = try gpa.dupe(u8, fetched.final_url),
                    .disk_path = try gpa.dupe(u8, norm_cache),
                    .final_url = try gpa.dupe(u8, fetched.final_url),
                    .size = 0,
                    .is_remote = true,
                });
            }

            // Crawl transitive sub-imports inside the remote module.
            var dummy: DetectedFeatures = .{};
            var imports: std.ArrayList([]u8) = .empty;
            defer {
                for (imports.items) |imp| gpa.free(imp);
                imports.deinit(gpa);
            }
            try scanJsSource(gpa, fetched.source, &dummy, &imports);
            for (imports.items) |imp| {
                const next_url = (try url_cache.resolveUrl(gpa, fetched.final_url, imp)) orelse continue;
                defer gpa.free(next_url);
                if (!url_visited.contains(next_url)) {
                    try url_queue.append(gpa, try gpa.dupe(u8, next_url));
                }
            }
        }
    }

    var local_n: usize = 0;
    var remote_n: usize = 0;
    var total_bytes: usize = 0;
    for (assets.items) |a| {
        if (a.is_remote) {
            if (a.size > 0) remote_n += 1;
        } else {
            local_n += 1;
        }
        total_bytes += a.size;
    }
    try stdout.print("==> Embedding {d} local file(s) + {d} remote URL(s) ({d} KiB)\n", .{
        local_n, remote_n, (total_bytes + 1023) / 1024,
    });
    try stdout.flush();

    return assets;
}

fn scanProjectUsage(
    gpa: Allocator,
    io: Io,
    entry_script: []const u8,
) !DetectedFeatures {
    var result: DetectedFeatures = .{};
    var visited = std.StringHashMap(void).init(gpa);
    defer {
        var it = visited.keyIterator();
        while (it.next()) |k| gpa.free(k.*);
        visited.deinit();
    }

    var queue: std.ArrayList([]u8) = .empty;
    defer {
        for (queue.items) |p| gpa.free(p);
        queue.deinit(gpa);
    }

    try queue.append(gpa, try gpa.dupe(u8, entry_script));

    var qi: usize = 0;
    while (qi < queue.items.len) : (qi += 1) {
        const path = queue.items[qi];
        if (visited.contains(path)) continue;
        try visited.put(try gpa.dupe(u8, path), {});

        const is_remote = url_cache.isHttpUrl(path);
        var remote_final_url: ?[]u8 = null;
        defer if (remote_final_url) |u| gpa.free(u);

        const content = if (is_remote) blk: {
            const fetched = url_cache.fetchOrReadCached(io, gpa, path, ".zrun-cache") catch continue;
            gpa.free(fetched.cache_path);
            remote_final_url = fetched.final_url;
            break :blk fetched.source;
        } else readModuleWithFallback(gpa, io, path) orelse continue;
        defer gpa.free(content);

        result.files_scanned += 1;

        var imports: std.ArrayList([]u8) = .empty;
        defer {
            for (imports.items) |imp| gpa.free(imp);
            imports.deinit(gpa);
        }
        try scanJsSource(gpa, content, &result, &imports);

        if (is_remote) {
            const base_url = remote_final_url orelse path;
            for (imports.items) |imp| {
                const next_url = (try url_cache.resolveUrl(gpa, base_url, imp)) orelse continue;
                defer gpa.free(next_url);
                if (!visited.contains(next_url)) {
                    try queue.append(gpa, try gpa.dupe(u8, next_url));
                }
            }
        } else {
            const base_dir = std.fs.path.dirname(path) orelse ".";
            for (imports.items) |rel| {
                if (url_cache.isHttpUrl(rel)) {
                    if (!visited.contains(rel)) {
                        try queue.append(gpa, try gpa.dupe(u8, rel));
                    }
                } else if (std.mem.startsWith(u8, rel, "./") or std.mem.startsWith(u8, rel, "../")) {
                    const joined = try std.fs.path.join(gpa, &.{ base_dir, rel });
                    defer gpa.free(joined);
                    if (!visited.contains(joined)) {
                        try queue.append(gpa, try gpa.dupe(u8, joined));
                    }
                }
            }
        }
    }

    return result;
}

fn isPinnedComment(comment: []const u8) bool {
    // Matches `# pin`, `# keep`, `#pin`, `#keep` (case-insensitive)
    var i: usize = 0;
    while (i < comment.len) : (i += 1) {
        if (i + 3 <= comment.len and std.ascii.eqlIgnoreCase(comment[i .. i + 3], "pin")) {
            const before_ok = (i == 0 or !isIdentPart(comment[i - 1]));
            const after_ok = (i + 3 == comment.len or !isIdentPart(comment[i + 3]));
            if (before_ok and after_ok) return true;
        }
        if (i + 4 <= comment.len and std.ascii.eqlIgnoreCase(comment[i .. i + 4], "keep")) {
            const before_ok = (i == 0 or !isIdentPart(comment[i - 1]));
            const after_ok = (i + 4 == comment.len or !isIdentPart(comment[i + 4]));
            if (before_ok and after_ok) return true;
        }
    }
    return false;
}

/// Rewrites `[features]` boolean flags in `zrun.toml` while preserving all
/// other sections, comments, formatting, and `# pin` / `# keep` overrides.
pub fn updateTomlFeatures(gpa: Allocator, toml_text: []const u8, det: DetectedFeatures) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(gpa);
    errdefer out.deinit();
    const w = &out.writer;

    var in_features = false;
    var seen_regex = false;
    var seen_temporal = false;
    var seen_yaml = false;
    var seen_toml = false;
    var seen_crypto = false;
    var seen_args = false;
    var seen_voca = false;
    var seen_qr = false;
    var seen_fetch = false;
    var seen_dom = false;
    var seen_kdl = false;
    var seen_md = false;
    var seen_xml = false;
    var seen_shell = false;

    var lines = std.mem.splitScalar(u8, toml_text, '\n');
    var first_line = true;
    while (lines.next()) |raw_line| {
        if (!first_line) try w.writeByte('\n');
        first_line = false;

        const trimmed = std.mem.trim(u8, raw_line, " \t\r");
        if (trimmed.len >= 2 and trimmed[0] == '[' and trimmed[trimmed.len - 1] == ']') {
            if (in_features) {
                try writeMissingFeatures(w, det, seen_regex, seen_temporal, seen_yaml, seen_toml, seen_crypto, seen_args, seen_voca, seen_qr, seen_fetch, seen_dom, seen_kdl, seen_md, seen_xml, seen_shell);
                seen_regex = true;
                seen_temporal = true;
                seen_yaml = true;
                seen_toml = true;
                seen_crypto = true;
                seen_args = true;
                seen_voca = true;
                seen_qr = true;
                seen_fetch = true;
                seen_dom = true;
                seen_kdl = true;
                seen_md = true;
                seen_xml = true;
                seen_shell = true;
            }
            const sec = std.mem.trim(u8, trimmed[1 .. trimmed.len - 1], " \t");
            in_features = std.mem.eql(u8, sec, "features");
            try w.writeAll(raw_line);
            continue;
        }

        if (in_features and trimmed.len > 0 and trimmed[0] != '#') {
            if (std.mem.indexOfScalar(u8, raw_line, '=')) |eq| {
                const key = std.mem.trim(u8, raw_line[0..eq], " \t");
                const new_val: ?bool = blk: {
                    if (std.mem.eql(u8, key, "regex")) {
                        seen_regex = true;
                        break :blk det.regex;
                    } else if (std.mem.eql(u8, key, "temporal")) {
                        seen_temporal = true;
                        break :blk det.temporal;
                    } else if (std.mem.eql(u8, key, "yaml")) {
                        seen_yaml = true;
                        break :blk det.yaml;
                    } else if (std.mem.eql(u8, key, "toml")) {
                        seen_toml = true;
                        break :blk det.toml;
                    } else if (std.mem.eql(u8, key, "crypto")) {
                        seen_crypto = true;
                        break :blk det.crypto;
                    } else if (std.mem.eql(u8, key, "args")) {
                        seen_args = true;
                        break :blk det.args;
                    } else if (std.mem.eql(u8, key, "voca")) {
                        seen_voca = true;
                        break :blk det.voca;
                    } else if (std.mem.eql(u8, key, "qr")) {
                        seen_qr = true;
                        break :blk det.qr;
                    } else if (std.mem.eql(u8, key, "fetch")) {
                        seen_fetch = true;
                        break :blk det.fetch;
                    } else if (std.mem.eql(u8, key, "dom")) {
                        seen_dom = true;
                        break :blk det.dom;
                    } else if (std.mem.eql(u8, key, "kdl")) {
                        seen_kdl = true;
                        break :blk det.kdl;
                    } else if (std.mem.eql(u8, key, "md")) {
                        seen_md = true;
                        break :blk det.md;
                    } else if (std.mem.eql(u8, key, "xml")) {
                        seen_xml = true;
                        break :blk det.xml;
                    } else if (std.mem.eql(u8, key, "shell")) {
                        seen_shell = true;
                        break :blk det.shell;
                    }
                    break :blk null;
                };
                if (new_val) |b| {
                    const comment_idx = std.mem.indexOfScalar(u8, raw_line[eq + 1 ..], '#');
                    if (comment_idx) |cidx| {
                        const comment = raw_line[eq + 1 + cidx ..];
                        if (isPinnedComment(comment)) {
                            // Respect explicit `# pin` / `# keep` override
                            try w.writeAll(raw_line);
                            continue;
                        }
                        const val_str = if (b) "true" else "false";
                        try w.print("{s} = {s}  {s}", .{ key, val_str, comment });
                    } else {
                        const val_str = if (b) "true" else "false";
                        try w.print("{s} = {s}", .{ key, val_str });
                    }
                    continue;
                }
            }
        }

        try w.writeAll(raw_line);
    }

    if (in_features) {
        try w.writeByte('\n');
        try writeMissingFeatures(w, det, seen_regex, seen_temporal, seen_yaml, seen_toml, seen_crypto, seen_args, seen_voca, seen_qr, seen_fetch, seen_dom, seen_kdl, seen_md, seen_xml, seen_shell);
    }

    return out.toOwnedSlice();
}

fn writeMissingFeatures(
    w: *std.Io.Writer,
    det: DetectedFeatures,
    seen_regex: bool,
    seen_temporal: bool,
    seen_yaml: bool,
    seen_toml: bool,
    seen_crypto: bool,
    seen_args: bool,
    seen_voca: bool,
    seen_qr: bool,
    seen_fetch: bool,
    seen_dom: bool,
    seen_kdl: bool,
    seen_md: bool,
    seen_xml: bool,
    seen_shell: bool,
) !void {
    if (!seen_regex) try w.print("regex = {s}\n", .{if (det.regex) "true" else "false"});
    if (!seen_temporal) try w.print("temporal = {s}\n", .{if (det.temporal) "true" else "false"});
    if (!seen_yaml) try w.print("yaml = {s}\n", .{if (det.yaml) "true" else "false"});
    if (!seen_toml) try w.print("toml = {s}\n", .{if (det.toml) "true" else "false"});
    if (!seen_crypto) try w.print("crypto = {s}\n", .{if (det.crypto) "true" else "false"});
    if (!seen_args) try w.print("args = {s}\n", .{if (det.args) "true" else "false"});
    if (!seen_voca) try w.print("voca = {s}\n", .{if (det.voca) "true" else "false"});
    if (!seen_qr) try w.print("qr = {s}\n", .{if (det.qr) "true" else "false"});
    if (!seen_fetch) try w.print("fetch = {s}\n", .{if (det.fetch) "true" else "false"});
    if (!seen_dom) try w.print("dom = {s}\n", .{if (det.dom) "true" else "false"});
    if (!seen_kdl) try w.print("kdl = {s}\n", .{if (det.kdl) "true" else "false"});
    if (!seen_md) try w.print("md = {s}\n", .{if (det.md) "true" else "false"});
    if (!seen_xml) try w.print("xml = {s}\n", .{if (det.xml) "true" else "false"});
    if (!seen_shell) try w.print("shell = {s}\n", .{if (det.shell) "true" else "false"});
}

fn runCheck(
    gpa: Allocator,
    io: Io,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    args: []const [:0]const u8,
) !u8 {
    var dry_run = false;
    for (args) |a| {
        if (std.mem.eql(u8, a, "-h") or std.mem.eql(u8, a, "--help")) {
            try stdout.writeAll(usage_text);
            try stdout.flush();
            return 0;
        } else if (std.mem.eql(u8, a, "--dry-run")) {
            dry_run = true;
        } else {
            try stderr.print("z-run sdk check: unknown option '{s}'\n", .{a});
            try stderr.flush();
            return 1;
        }
    }

    const toml_text = std.Io.Dir.cwd().readFileAlloc(io, "zrun.toml", gpa, .limited(1024 * 1024)) catch {
        try stderr.writeAll("z-run sdk check: zrun.toml not found in current directory.\n");
        try stderr.flush();
        return 1;
    };
    defer gpa.free(toml_text);

    const cfg = parseToml(toml_text) catch {
        try stderr.writeAll("z-run sdk check: invalid syntax in zrun.toml\n");
        try stderr.flush();
        return 1;
    };

    const det = try scanProjectUsage(gpa, io, cfg.script);
    const updated = try updateTomlFeatures(gpa, toml_text, det);
    defer gpa.free(updated);
    const next_cfg = parseToml(updated) catch cfg;

    try stdout.print("==> Scanned {d} file(s) starting from '{s}':\n", .{ det.files_scanned, cfg.script });

    const rows = .{
        .{ "regex", cfg.feat_regex, next_cfg.feat_regex, det.regex },
        .{ "temporal", cfg.feat_temporal, next_cfg.feat_temporal, det.temporal },
        .{ "yaml", cfg.feat_yaml, next_cfg.feat_yaml, det.yaml },
        .{ "toml", cfg.feat_toml, next_cfg.feat_toml, det.toml },
        .{ "crypto", cfg.feat_crypto, next_cfg.feat_crypto, det.crypto },
        .{ "args", cfg.feat_args, next_cfg.feat_args, det.args },
        .{ "voca", cfg.feat_voca, next_cfg.feat_voca, det.voca },
        .{ "qr", cfg.feat_qr, next_cfg.feat_qr, det.qr },
        .{ "fetch", cfg.feat_fetch, next_cfg.feat_fetch, det.fetch },
        .{ "dom", cfg.feat_dom, next_cfg.feat_dom, det.dom },
        .{ "kdl", cfg.feat_kdl, next_cfg.feat_kdl, det.kdl },
        .{ "md", cfg.feat_md, next_cfg.feat_md, det.md },
        .{ "xml", cfg.feat_xml, next_cfg.feat_xml, det.xml },
        .{ "shell", cfg.feat_shell, next_cfg.feat_shell, det.shell },
    };
    var changed: usize = 0;
    inline for (rows) |row| {
        const name = row[0];
        const prev = row[1];
        const next = row[2];
        const scanned = row[3];
        if (prev != next) {
            changed += 1;
            try stdout.print("  {s:<8}: {s} -> {s}\n", .{ name, if (prev) "true" else "false", if (next) "true" else "false" });
        } else if (next != scanned) {
            try stdout.print("  {s:<8}: {s} (pinned)\n", .{ name, if (next) "true" else "false" });
        } else {
            try stdout.print("  {s:<8}: {s}\n", .{ name, if (next) "true" else "false" });
        }
    }

    if (changed == 0) {
        try stdout.writeAll("✓ zrun.toml is already up to date.\n");
        try stdout.flush();
        return 0;
    }

    if (dry_run) {
        try stdout.print("(--dry-run: {d} change(s) not written to zrun.toml)\n", .{changed});
        try stdout.flush();
        return 0;
    }

    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = "zrun.toml", .data = updated });
    try stdout.print("✓ Updated zrun.toml ({d} change(s)).\n", .{changed});
    try stdout.flush();
    return 0;
}

/// Rewrites `linkage = "..."` inside `[sdk]` in `zrun.toml` while preserving
/// comments and all other sections. Appends `linkage = "<val>"` under `[sdk]`
/// if the key was absent.
pub fn updateTomlLinkage(gpa: Allocator, toml_text: []const u8, new_linkage: []const u8) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(gpa);
    errdefer out.deinit();
    const w = &out.writer;

    var in_sdk = false;
    var seen_linkage = false;

    var lines = std.mem.splitScalar(u8, toml_text, '\n');
    var first_line = true;
    while (lines.next()) |raw_line| {
        if (!first_line) try w.writeByte('\n');
        first_line = false;

        const trimmed = std.mem.trim(u8, raw_line, " \t\r");
        if (trimmed.len >= 2 and trimmed[0] == '[' and trimmed[trimmed.len - 1] == ']') {
            if (in_sdk and !seen_linkage) {
                try w.print("linkage = \"{s}\"\n", .{new_linkage});
                seen_linkage = true;
            }
            const sec = std.mem.trim(u8, trimmed[1 .. trimmed.len - 1], " \t");
            in_sdk = std.mem.eql(u8, sec, "sdk");
            try w.writeAll(raw_line);
            continue;
        }

        if (in_sdk and trimmed.len > 0 and trimmed[0] != '#') {
            if (std.mem.indexOfScalar(u8, raw_line, '=')) |eq| {
                const key = std.mem.trim(u8, raw_line[0..eq], " \t");
                if (std.mem.eql(u8, key, "linkage")) {
                    seen_linkage = true;
                    const comment_idx = std.mem.indexOfScalar(u8, raw_line[eq + 1 ..], '#');
                    if (comment_idx) |cidx| {
                        const comment = raw_line[eq + 1 + cidx ..];
                        try w.print("linkage = \"{s}\"  {s}", .{ new_linkage, comment });
                    } else {
                        try w.print("linkage = \"{s}\"", .{new_linkage});
                    }
                    continue;
                }
            }
        }

        try w.writeAll(raw_line);
    }

    if (in_sdk and !seen_linkage) {
        try w.print("\nlinkage = \"{s}\"\n", .{new_linkage});
        seen_linkage = true;
    } else if (!seen_linkage) {
        try w.print("\n[sdk]\nlinkage = \"{s}\"\n", .{new_linkage});
    }

    return out.toOwnedSlice();
}

fn ensureTomlLinkage(
    gpa: Allocator,
    io: Io,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    target_linkage: []const u8,
) !u8 {
    const toml_text = std.Io.Dir.cwd().readFileAlloc(io, "zrun.toml", gpa, .limited(1024 * 1024)) catch {
        try stderr.writeAll("z-run sdk: zrun.toml not found in current directory.\n");
        try stderr.flush();
        return 1;
    };
    defer gpa.free(toml_text);

    const cfg = parseToml(toml_text) catch {
        try stderr.writeAll("z-run sdk: invalid syntax in zrun.toml\n");
        try stderr.flush();
        return 1;
    };

    if (std.mem.eql(u8, cfg.linkage, target_linkage)) return 0;

    const updated = try updateTomlLinkage(gpa, toml_text, target_linkage);
    defer gpa.free(updated);
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = "zrun.toml", .data = updated });
    try stdout.print("✓ Updated zrun.toml: linkage = \"{s}\" -> \"{s}\"\n", .{ cfg.linkage, target_linkage });
    try stdout.flush();
    return 0;
}

test "scanJsSource: division does not trigger regex false positive" {
    const alloc = std.testing.allocator;
    var det: DetectedFeatures = .{};
    try scanJsSource(alloc, "const x = a / b / c; const y = (1 + 2) / 3;", &det, null);
    try std.testing.expect(!det.regex);
}

test "scanJsSource: template literal ${...} interpolation detects regex" {
    const alloc = std.testing.allocator;
    var det: DetectedFeatures = .{};
    try scanJsSource(alloc, "const s = `ok=${/^\\d+$/.test(v)}`;", &det, null);
    try std.testing.expect(det.regex);
}

test "scanJsSource: regex after if/while/for/export default" {
    const alloc = std.testing.allocator;
    var d1: DetectedFeatures = .{};
    try scanJsSource(alloc, "if (ok) /foo/.test(s);", &d1, null);
    try std.testing.expect(d1.regex);

    var d2: DetectedFeatures = .{};
    try scanJsSource(alloc, "export default /bar/i;", &d2, null);
    try std.testing.expect(d2.regex);
}

test "scanJsSource: implicit String regex methods and eval/Function" {
    const alloc = std.testing.allocator;
    var d1: DetectedFeatures = .{};
    try scanJsSource(alloc, "const m = str.match('a.*b');", &d1, null);
    try std.testing.expect(d1.regex);

    var d2: DetectedFeatures = .{};
    try scanJsSource(alloc, "const p = str.search('\\\\d+');", &d2, null);
    try std.testing.expect(d2.regex);

    var d3: DetectedFeatures = .{};
    try scanJsSource(alloc, "eval('1 + 1');", &d3, null);
    try std.testing.expect(d3.regex);
}

test "scanJsSource: DOM implies regex" {
    const alloc = std.testing.allocator;
    var det: DetectedFeatures = .{};
    try scanJsSource(alloc, "const doc = DOM.parse('<p>hi</p>');", &det, null);
    try std.testing.expect(det.dom);
    try std.testing.expect(det.regex);
}

test "scanJsSource: detects KDL, Markdown, and XML plugins" {
    const alloc = std.testing.allocator;
    var det: DetectedFeatures = .{};
    try scanJsSource(alloc,
        \\const nodes = KDL.parse('server "127.0.0.1" port=8080');
        \\const html = Markdown.toHtml('# Hello **z-run**');
        \\const root = XML.parse('<note id="1"><to>Zig</to></note>');
    , &det, null);
    try std.testing.expect(det.kdl);
    try std.testing.expect(det.md);
    try std.testing.expect(det.xml);
    try std.testing.expect(!det.dom);
}

test "updateTomlFeatures: preserves # pin and # keep overrides" {
    const alloc = std.testing.allocator;
    const toml =
        \\[features]
        \\regex = true # pin
        \\yaml = true
        \\
    ;
    const det: DetectedFeatures = .{ .regex = false, .yaml = false };
    const updated = try updateTomlFeatures(alloc, toml, det);
    defer alloc.free(updated);
    try std.testing.expect(std.mem.indexOf(u8, updated, "regex = true # pin") != null);
    try std.testing.expect(std.mem.indexOf(u8, updated, "yaml = false") != null);
}
