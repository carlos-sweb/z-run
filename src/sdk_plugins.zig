//! Third-party plugin authoring, building, packaging, and consumption for `z-run sdk`.
//!
//! Commands:
//!   - `z-run sdk plugin-zig init <name>`    Scaffold a Zig C-ABI v1 plugin project
//!   - `z-run sdk plugin build [--target=...]`     Compile `lib/<target>/lib<name>.{a,lib}` via `lang` in zrun-plugin.toml
//!   - `z-run sdk plugin test`                     Build for host & run local main.zig + src/app.js
//!   - `z-run sdk plugin pack [opts]`              Package into dist/ (--per-target, --bundle, --source, --all)
//!   - `z-run sdk add <path|github-url>`           Install/register a third-party plugin in `zrun.toml`
//!   - `z-run sdk remove <name>`                   Remove a third-party plugin from `zrun.toml`
const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;

pub const PluginActivation = enum {
    auto,
    force_on,
    force_off,
};

pub const PluginManifest = struct {
    name: []const u8 = "",
    version: []const u8 = "0.1.0",
    abi: u32 = 1,
    /// Primary implementation language (`"zig"` default, or `"c"`, `"rust"`, `"cmake"`, `"ninja"`, `"nim"`, `"crystal"`, `"custom"`).
    /// Read from `[plugin].lang` (falls back to `[build].lang`, then `"zig"`).
    lang: []const u8 = "zig",
    lang_explicit: bool = false,
    global: []const u8 = "",
    init_symbol: []const u8 = "",
    /// Logical library name without `lib` prefix or `.a`/`.lib` extension (e.g. `"zrut"`).
    lib_name: []const u8 = "",
    entry: []const u8 = "plugin.zig",
    /// Whether this plugin (or its wrapped native libs) requires `-lc` at link time.
    libc: bool = false,
    /// Raw TOML string array of `name=rel/path.zig` extra Zig modules (borrowed from text).
    modules_raw: []const u8 = "",
    /// `[native]` section: logical names of wrapped native libraries (e.g. `["rut_c"]`).
    /// Resolved automatically to `lib<name>.a` on POSIX and `<name>.lib` (fallback `lib<name>.a`) on Windows.
    native_libs_raw: []const u8 = "",
    /// `[native]` section: local author-side directory containing prebuilt native libs per target
    /// (supports `{target}`, e.g. `"../zig-out/dist/lib/{target}"`).
    native_source_dir: []const u8 = "",
    /// Legacy raw TOML string array of explicit extra library paths (still accepted for compatibility).
    extra_libs_raw: []const u8 = "",
    /// `[build]` section: legacy/build-tool language override (`"zig"` default).
    build_lang: []const u8 = "zig",
    /// Optional explicit shell build command defined by the plugin author.
    build_command: []const u8 = "",

    /// Returns the effective plugin language (`[plugin].lang` if set, else `[build].lang`, else `"zig"`).
    pub fn effectiveLang(self: PluginManifest) []const u8 {
        if (self.lang_explicit and self.lang.len > 0) return self.lang;
        if (self.build_lang.len > 0) return self.build_lang;
        return "zig";
    }

    /// Returns the shell command to run for non-Zig / custom builds, or `null` when
    /// `z-run`'s built-in `zig build` / `zig build-lib` path should be used directly.
    pub fn effectiveBuildCommand(self: PluginManifest) ?[]const u8 {
        if (self.build_command.len > 0) return self.build_command;
        const l = self.effectiveLang();
        if (std.mem.eql(u8, l, "cmake")) {
            return "cmake -B .zrun-build -DCMAKE_BUILD_TYPE=Release && cmake --build .zrun-build";
        }
        if (std.mem.eql(u8, l, "ninja")) {
            return "cmake -B .zrun-build -G Ninja -DCMAKE_BUILD_TYPE=Release && cmake --build .zrun-build";
        }
        return null;
    }
};

pub const ThirdPartyPluginRef = struct {
    name: []u8,
    lang: []u8,
    global: []u8,
    init_symbol: []u8,
    lib_name: []u8,
    plugin_dir: []u8,
    libc: bool = false,
    activation: PluginActivation = .auto,
    active: bool = true,
    build_lang: []u8,
    build_command: []u8,
    native_libs_raw: []u8,
    native_source_dir: []u8,
    extra_libs_raw: []u8,
    /// Set when installed from GitHub so cross-compiles can fetch per-target archives on demand.
    github_owner: ?[]u8 = null,
    github_repo: ?[]u8 = null,
    github_version: ?[]u8 = null,

    pub fn deinit(self: *ThirdPartyPluginRef, gpa: Allocator) void {
        gpa.free(self.name);
        gpa.free(self.lang);
        gpa.free(self.global);
        gpa.free(self.init_symbol);
        gpa.free(self.lib_name);
        gpa.free(self.plugin_dir);
        gpa.free(self.build_lang);
        gpa.free(self.build_command);
        gpa.free(self.native_libs_raw);
        gpa.free(self.native_source_dir);
        gpa.free(self.extra_libs_raw);
        if (self.github_owner) |s| gpa.free(s);
        if (self.github_repo) |s| gpa.free(s);
        if (self.github_version) |s| gpa.free(s);
    }

    pub fn effectiveBuildCommand(self: ThirdPartyPluginRef) ?[]const u8 {
        if (self.build_command.len > 0) return self.build_command;
        const l = if (self.lang.len > 0) self.lang else self.build_lang;
        if (std.mem.eql(u8, l, "cmake")) {
            return "cmake -B .zrun-build -DCMAKE_BUILD_TYPE=Release && cmake --build .zrun-build";
        }
        if (std.mem.eql(u8, l, "ninja")) {
            return "cmake -B .zrun-build -G Ninja -DCMAKE_BUILD_TYPE=Release && cmake --build .zrun-build";
        }
        return null;
    }
};

/// Validates whether `lang` is a recognized plugin implementation language.
pub fn isSupportedLang(lang: []const u8) bool {
    const known = [_][]const u8{
        "zig", "c", "cpp", "cmake", "ninja", "rust", "nim", "crystal", "custom",
    };
    for (known) |k| {
        if (std.mem.eql(u8, lang, k)) return true;
    }
    return false;
}

/// Parses inline activation override comment on a `[plugins]` line in `zrun.toml`:
///   - `# pin`, `# keep`, `# on`  -> `.force_on`
///   - `# off`, `# disable`       -> `.force_off`
///   - otherwise                  -> `.auto`
pub fn parseActivationComment(raw_line: []const u8) PluginActivation {
    var in_quotes = false;
    var hash_pos: ?usize = null;
    for (raw_line, 0..) |c, i| {
        if (c == '"' and (i == 0 or raw_line[i - 1] != '\\')) {
            in_quotes = !in_quotes;
        } else if (c == '#' and !in_quotes) {
            hash_pos = i;
            break;
        }
    }
    const pos = hash_pos orelse return .auto;
    const comment = raw_line[pos + 1 ..];
    var it = std.mem.tokenizeAny(u8, comment, " \t\r,;");
    while (it.next()) |tok| {
        if (std.mem.eql(u8, tok, "pin") or std.mem.eql(u8, tok, "keep") or std.mem.eql(u8, tok, "on")) {
            return .force_on;
        }
        if (std.mem.eql(u8, tok, "off") or std.mem.eql(u8, tok, "disable") or std.mem.eql(u8, tok, "disabled")) {
            return .force_off;
        }
    }
    return .auto;
}

/// Normalizes a logical library name (accepting `"zrut"` or `"libzrut"`) into the
/// platform-native static library filename:
///   - POSIX:   `lib<base>.a`
///   - Windows: `<base>.lib`
pub fn resolveStaticLibFilename(gpa: Allocator, logical_name: []const u8, is_windows: bool) ![]u8 {
    const base = if (std.mem.startsWith(u8, logical_name, "lib") and logical_name.len > 3)
        logical_name["lib".len..]
    else
        logical_name;
    if (is_windows) {
        return std.fmt.allocPrint(gpa, "{s}.lib", .{base});
    }
    return std.fmt.allocPrint(gpa, "lib{s}.a", .{base});
}

/// Locates a static native library inside `dir` by logical name (e.g. `"rut_c"`).
/// On Windows checks `<base>.lib` first, then falls back to `lib<base>.a` (MinGW/CMake).
pub fn findNativeLibInDir(
    gpa: Allocator,
    io: Io,
    dir_path: []const u8,
    logical_name: []const u8,
    is_windows: bool,
) !?[]u8 {
    const primary = try resolveStaticLibFilename(gpa, logical_name, is_windows);
    defer gpa.free(primary);
    const primary_path = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ dir_path, primary });
    if (std.Io.Dir.cwd().access(io, primary_path, .{})) |_| {
        return primary_path;
    } else |_| {
        gpa.free(primary_path);
    }

    if (is_windows) {
        const fallback = try resolveStaticLibFilename(gpa, logical_name, false);
        defer gpa.free(fallback);
        const fallback_path = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ dir_path, fallback });
        if (std.Io.Dir.cwd().access(io, fallback_path, .{})) |_| {
            return fallback_path;
        } else |_| {
            gpa.free(fallback_path);
        }
    }
    return null;
}

pub const PluginSpec = union(enum) {
    local_path: []const u8,
    github: struct {
        owner: []const u8,
        repo: []const u8,
        version: []const u8, // "latest" or "vX.Y.Z"
    },
};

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
    return error.InvalidPluginManifest;
}

/// Parses `zrun-plugin.toml` into `PluginManifest` (slices borrow from `text`).
pub fn parsePluginManifest(text: []const u8) !PluginManifest {
    var m: PluginManifest = .{};
    var section: enum { none, plugin, native, build } = .none;

    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw_line| {
        const line = stripCommentAndTrim(raw_line);
        if (line.len == 0) continue;

        if (line[0] == '[' and line[line.len - 1] == ']') {
            const sec = std.mem.trim(u8, line[1 .. line.len - 1], " \t");
            if (std.mem.eql(u8, sec, "plugin")) {
                section = .plugin;
            } else if (std.mem.eql(u8, sec, "native")) {
                section = .native;
            } else if (std.mem.eql(u8, sec, "build")) {
                section = .build;
            } else {
                section = .none;
            }
            continue;
        }
        if (section == .none) continue;

        const eq = std.mem.indexOfScalar(u8, line, '=') orelse return error.InvalidPluginManifest;
        const key = std.mem.trim(u8, line[0..eq], " \t");
        const val = std.mem.trim(u8, line[eq + 1 ..], " \t");

        switch (section) {
            .plugin => {
                if (std.mem.eql(u8, key, "name")) {
                    m.name = try unquote(val);
                } else if (std.mem.eql(u8, key, "version")) {
                    m.version = try unquote(val);
                } else if (std.mem.eql(u8, key, "abi")) {
                    m.abi = std.fmt.parseInt(u32, val, 10) catch return error.InvalidPluginManifest;
                } else if (std.mem.eql(u8, key, "lang")) {
                    m.lang = try unquote(val);
                    m.lang_explicit = true;
                } else if (std.mem.eql(u8, key, "global")) {
                    m.global = try unquote(val);
                } else if (std.mem.eql(u8, key, "init")) {
                    m.init_symbol = try unquote(val);
                } else if (std.mem.eql(u8, key, "lib")) {
                    m.lib_name = try unquote(val);
                } else if (std.mem.eql(u8, key, "entry")) {
                    m.entry = try unquote(val);
                } else if (std.mem.eql(u8, key, "libc")) {
                    if (std.mem.eql(u8, val, "true")) {
                        m.libc = true;
                    } else if (std.mem.eql(u8, val, "false")) {
                        m.libc = false;
                    } else {
                        return error.InvalidPluginManifest;
                    }
                } else if (std.mem.eql(u8, key, "modules")) {
                    if (val.len < 2 or val[0] != '[' or val[val.len - 1] != ']') return error.InvalidPluginManifest;
                    m.modules_raw = val;
                } else if (std.mem.eql(u8, key, "extra_libs")) {
                    if (val.len < 2 or val[0] != '[' or val[val.len - 1] != ']') return error.InvalidPluginManifest;
                    m.extra_libs_raw = val;
                }
            },
            .native => {
                if (std.mem.eql(u8, key, "libs")) {
                    if (val.len < 2 or val[0] != '[' or val[val.len - 1] != ']') return error.InvalidPluginManifest;
                    m.native_libs_raw = val;
                } else if (std.mem.eql(u8, key, "source_dir")) {
                    m.native_source_dir = try unquote(val);
                }
            },
            .build => {
                if (std.mem.eql(u8, key, "lang")) {
                    m.build_lang = try unquote(val);
                } else if (std.mem.eql(u8, key, "command")) {
                    m.build_command = try unquote(val);
                }
            },
            .none => {},
        }
    }

    if (m.name.len == 0 or m.init_symbol.len == 0 or m.lib_name.len == 0) {
        return error.InvalidPluginManifest;
    }
    return m;
}

/// Sanitizes a plugin name into a valid C/Zig identifier fragment (`my-lib` -> `my_lib`).
pub fn sanitizeIdentAlloc(gpa: Allocator, raw: []const u8) ![]u8 {
    var out = try gpa.alloc(u8, raw.len);
    for (raw, 0..) |c, i| {
        out[i] = if (std.ascii.isAlphanumeric(c)) std.ascii.toLower(c) else '_';
    }
    return out;
}

/// Converts a plugin name into PascalCase for the default JS global (`zrut` -> `Zrut`).
pub fn toPascalCaseAlloc(gpa: Allocator, raw: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    var cap_next = true;
    for (raw) |c| {
        if (!std.ascii.isAlphanumeric(c)) {
            cap_next = true;
            continue;
        }
        try out.append(gpa, if (cap_next) std.ascii.toUpper(c) else std.ascii.toLower(c));
        cap_next = false;
    }
    if (out.items.len == 0) try out.appendSlice(gpa, "Plugin");
    return out.toOwnedSlice(gpa);
}

/// Parses a plugin spec from `z-run sdk add <source>` or `[plugins]` in `zrun.toml`:
///   - `path:../zrut` or `../zrut` or `./zrut` or `/abs/path`
///   - `https://github.com/owner/repo[@vX.Y.Z]`
///   - `github:owner/repo[@vX.Y.Z]`
///   - `owner/repo[@vX.Y.Z]`
pub fn parsePluginSpec(raw_in: []const u8) !PluginSpec {
    const raw = std.mem.trim(u8, raw_in, " \t\r\n");
    if (raw.len == 0) return error.InvalidPluginSpec;

    if (std.mem.startsWith(u8, raw, "path:")) {
        const p = raw["path:".len..];
        if (p.len == 0) return error.InvalidPluginSpec;
        return .{ .local_path = p };
    }
    if (std.mem.startsWith(u8, raw, "./") or
        std.mem.startsWith(u8, raw, "../") or
        std.mem.startsWith(u8, raw, "/") or
        std.mem.eql(u8, raw, "."))
    {
        return .{ .local_path = raw };
    }

    var rest = raw;
    if (std.mem.startsWith(u8, rest, "https://github.com/")) {
        rest = rest["https://github.com/".len..];
    } else if (std.mem.startsWith(u8, rest, "http://github.com/")) {
        rest = rest["http://github.com/".len..];
    } else if (std.mem.startsWith(u8, rest, "github:")) {
        rest = rest["github:".len..];
    }
    rest = std.mem.trimEnd(u8, rest, "/");

    var version: []const u8 = "latest";
    if (std.mem.indexOfScalar(u8, rest, '@')) |at| {
        version = rest[at + 1 ..];
        rest = rest[0..at];
        if (version.len == 0) return error.InvalidPluginSpec;
    }

    const slash = std.mem.indexOfScalar(u8, rest, '/') orelse return error.InvalidPluginSpec;
    const owner = rest[0..slash];
    var repo = rest[slash + 1 ..];
    if (std.mem.endsWith(u8, repo, ".git")) {
        repo = repo[0 .. repo.len - 4];
    }
    if (owner.len == 0 or repo.len == 0 or std.mem.indexOfScalar(u8, repo, '/') != null) {
        return error.InvalidPluginSpec;
    }

    return .{ .github = .{
        .owner = owner,
        .repo = repo,
        .version = version,
    } };
}

fn writeFileIfAllowed(io: Io, dir: std.Io.Dir, path: []const u8, data: []const u8, force: bool, stdout: *std.Io.Writer) !void {
    if (!force) {
        if (dir.access(io, path, .{})) |_| {
            try stdout.print("  \x1b[33m~\x1b[0m {s} \x1b[2m(exists; use --force)\x1b[0m\n", .{path});
            return;
        } else |_| {}
    }
    try dir.writeFile(io, .{ .sub_path = path, .data = data });
    try stdout.print("  \x1b[32m+\x1b[0m {s}\n", .{path});
}

/// Computes a valid Zig 0.17 `build.zig.zon` package fingerprint (`checksum << 32 | id`)
/// where `checksum = crc32(ident)` and `id` is a deterministic non-zero u32.
pub fn computeZigFingerprint(ident: []const u8) u64 {
    const checksum: u64 = std.hash.Crc32.hash(ident);
    // Deterministic non-zero, non-max id derived from Wyhash of ident.
    var id: u32 = @truncate(std.hash.Wyhash.hash(0x7a72756e, ident));
    if (id == 0 or id == std.math.maxInt(u32)) id = 0x12345678;
    return (checksum << 32) | @as(u64, id);
}

/// Scaffolds a third-party `z-run` SDK Zig plugin (`z-run sdk plugin-zig init <name>`).
/// Generates a real, transparent `build.zig` + `build.zig.zon`, `zrun-plugin.toml`, `plugin.zig`,
/// and a local test harness (`zrun.toml`, `main.zig`, `src/app.js` — excluded from `z-run sdk plugin pack`).
pub fn scaffoldPlugin(
    gpa: Allocator,
    io: Io,
    dir: std.Io.Dir,
    raw_name: []const u8,
    sdk_version: []const u8,
    force: bool,
    stdout: *std.Io.Writer,
) !void {
    const ident = try sanitizeIdentAlloc(gpa, raw_name);
    defer gpa.free(ident);
    const global_name = try toPascalCaseAlloc(gpa, raw_name);
    defer gpa.free(global_name);
    const fingerprint = computeZigFingerprint(ident);

    const build_zig = try std.fmt.allocPrint(gpa,
        \\const std = @import("std");
        \\
        \\fn defaultSdkDir(b: *std.Build) []const u8 {{
        \\    if (b.graph.environ_map.get("ZRUN_SDK_ROOT")) |root| {{
        \\        if (root.len > 0) return b.fmt("{{s}}/v{s}", .{{root}});
        \\    }}
        \\    if (b.graph.environ_map.get("HOME")) |home| {{
        \\        if (home.len > 0) return b.fmt("{{s}}/.z-run/sdk/v{s}", .{{home}});
        \\    }}
        \\    return "zrun-sdk";
        \\}}
        \\
        \\pub fn build(b: *std.Build) void {{
        \\    const target = b.standardTargetOptions(.{{}});
        \\    const optimize = b.standardOptimizeOption(.{{}});
        \\    const sdk_dir = b.option([]const u8, "sdk-dir", "Path to z-run SDK directory") orelse
        \\        defaultSdkDir(b);
        \\    const out_target = b.option([]const u8, "out-target", "Target subdirectory under lib/") orelse
        \\        (target.result.zigTriple(b.allocator) catch @panic("OOM"));
        \\
        \\    const zrun_sdk_mod = b.createModule(.{{
        \\        .root_source_file = .{{ .cwd_relative = b.fmt("{{s}}/sdk/zrun_sdk.zig", .{{sdk_dir}}) }},
        \\        .target = target,
        \\        .optimize = optimize,
        \\    }});
        \\
        \\    const plugin_mod = b.createModule(.{{
        \\        .root_source_file = b.path("plugin.zig"),
        \\        .target = target,
        \\        .optimize = optimize,
        \\        .pic = true,
        \\        .strip = optimize != .debug,
        \\        .imports = &.{{
        \\            .{{ .name = "zrun_sdk", .module = zrun_sdk_mod }},
        \\        }},
        \\    }});
        \\
        \\    // Add any Zig dependencies from build.zig.zon here, e.g.:
        \\    // const dep = b.dependency("foo", .{{ .target = target, .optimize = optimize }});
        \\    // plugin_mod.addImport("foo", dep.module("foo"));
        \\
        \\    const lib = b.addLibrary(.{{
        \\        .linkage = .static,
        \\        .name = "{s}",
        \\        .root_module = plugin_mod,
        \\    }});
        \\
        \\    const out_dir: std.Build.InstallDir = .{{ .custom = b.fmt("lib/{{s}}", .{{out_target}}) }};
        \\    const install_lib = b.addInstallArtifact(lib, .{{
        \\        .dest_dir = .{{ .override = out_dir }},
        \\        .h_dir = .disabled,
        \\    }});
        \\    b.getInstallStep().dependOn(&install_lib.step);
        \\
        \\    // Unit tests (`zig build test`)
        \\    const test_mod = b.createModule(.{{
        \\        .root_source_file = b.path("plugin.zig"),
        \\        .target = target,
        \\        .optimize = optimize,
        \\        .imports = &.{{
        \\            .{{ .name = "zrun_sdk", .module = zrun_sdk_mod }},
        \\        }},
        \\    }});
        \\    const tests = b.addTest(.{{ .root_module = test_mod }});
        \\    const test_step = b.step("test", "Run plugin unit tests");
        \\    test_step.dependOn(&b.addRunArtifact(tests).step);
        \\}}
        \\
    , .{ sdk_version, sdk_version, ident });
    defer gpa.free(build_zig);

    const build_zig_zon = try std.fmt.allocPrint(gpa,
        \\.{{
        \\    .name = .{s},
        \\    .version = "0.1.0",
        \\    .fingerprint = 0x{x:0>16},
        \\    .minimum_zig_version = "0.17.0",
        \\    .dependencies = .{{
        \\        // Add Zig dependencies with `zig fetch --save <url>`
        \\    }},
        \\    .paths = .{{
        \\        "build.zig",
        \\        "build.zig.zon",
        \\        "zrun-plugin.toml",
        \\        "plugin.zig",
        \\    }},
        \\}}
        \\
    , .{ ident, fingerprint });
    defer gpa.free(build_zig_zon);

    const manifest = try std.fmt.allocPrint(gpa,
        \\# z-run SDK Third-Party Plugin Manifest
        \\# Build logic lives transparently in `build.zig` + `build.zig.zon`.
        \\# Docs: https://carlos-sweb.github.io/z-run/#!/es/docs/sdk
        \\
        \\[plugin]
        \\name = "{s}"
        \\version = "0.1.0"
        \\abi = 1
        \\lang = "zig"
        \\global = "{s}"
        \\init = "zrun_plugin_{s}_init"
        \\lib = "{s}"                 # Logical name -> lib{s}.a (POSIX) / {s}.lib (Windows)
        \\entry = "plugin.zig"
        \\libc = false                # Set true if this plugin or its native libs require -lc
        \\
        \\[native]
        \\# Additional static libraries installed into lib/<target>/ by build.zig (logical names):
        \\# libs = ["foo_c"]
        \\
        \\[build]
        \\# Leave empty to run `zig build` via build.zig, or set an explicit custom command:
        \\command = ""
        \\
    , .{ raw_name, global_name, ident, ident, ident, ident });
    defer gpa.free(manifest);

    const plugin_zig = try std.fmt.allocPrint(gpa,
        \\//! z-run C-ABI v1 plugin: `{s}` (exposes global `{s}`).
        \\//! For more information, visit https://carlos-sweb.github.io/z-run/#!/es/docs/sdk
        \\const std = @import("std");
        \\const builtin = @import("builtin");
        \\const zrun = @import("zrun_sdk");
        \\
        \\pub fn formatGreeting(name: []const u8, buf: []u8) ?[]const u8 {{
        \\    const prefix = "Hello from {s}, ";
        \\    if (prefix.len + name.len + 1 > buf.len) return null;
        \\    @memcpy(buf[0..prefix.len], prefix);
        \\    @memcpy(buf[prefix.len..][0..name.len], name);
        \\    buf[prefix.len + name.len] = '!';
        \\    return buf[0 .. prefix.len + name.len + 1];
        \\}}
        \\
        \\fn versionFn(
        \\    engine: *zrun.Engine,
        \\    _: ?*anyopaque,
        \\    _: zrun.Value,
        \\    _: [*]const zrun.Value,
        \\    _: usize,
        \\) callconv(.c) zrun.Value {{
        \\    return engine.newString("0.1.0");
        \\}}
        \\
        \\fn helloFn(
        \\    engine: *zrun.Engine,
        \\    _: ?*anyopaque,
        \\    _: zrun.Value,
        \\    args: [*]const zrun.Value,
        \\    argc: usize,
        \\) callconv(.c) zrun.Value {{
        \\    if (argc < 1) return engine.throwTypeError("{s}.hello(name): expected string");
        \\    const name = args[0].asString() orelse
        \\        return engine.throwTypeError("{s}.hello(name): expected string");
        \\    var buf: [256]u8 = undefined;
        \\    const out = formatGreeting(name, &buf) orelse
        \\        return engine.throwRangeError("{s}.hello(name): input too long");
        \\    return engine.newString(out);
        \\}}
        \\
        \\fn initPlugin(engine: *zrun.Engine) callconv(.c) c_int {{
        \\    const obj = engine.newObject();
        \\    engine.setProp(obj, "version", engine.newFunction("version", 0, versionFn, null)) catch return 1;
        \\    engine.setProp(obj, "hello", engine.newFunction("hello", 1, helloFn, null)) catch return 1;
        \\    engine.defineGlobal("{s}", obj) catch return 1;
        \\    return 0;
        \\}}
        \\
        \\// Export the C-ABI v1 entry symbol when building the library (skipped during `zig build test`
        \\// so unit tests run standalone without linking `libzrun-core.a`).
        \\comptime {{
        \\    if (!builtin.is_test) {{
        \\        @export(&initPlugin, .{{ .name = "zrun_plugin_{s}_init" }});
        \\    }}
        \\}}
        \\
        \\test "formatGreeting formats plugin greeting" {{
        \\    var buf: [64]u8 = undefined;
        \\    const msg = formatGreeting("z-run", &buf).?;
        \\    try std.testing.expectEqualStrings("Hello from {s}, z-run!", msg);
        \\}}
        \\
    , .{ raw_name, global_name, raw_name, global_name, global_name, global_name, global_name, ident, raw_name });
    defer gpa.free(plugin_zig);

    const test_zrun_toml = try std.fmt.allocPrint(gpa,
        \\# Local test config for plugin `{s}` (excluded from `z-run sdk plugin pack`)
        \\[app]
        \\name = "test-{s}"
        \\script = "src/app.js"
        \\entry = "main.zig"
        \\out_dir = "bin"
        \\
        \\[sdk]
        \\linkage = "static"
        \\optimize = "ReleaseFast"
        \\
        \\[features]
        \\regex = false
        \\
        \\[plugins]
        \\{s} = "path:."
        \\
    , .{ raw_name, ident, raw_name });
    defer gpa.free(test_zrun_toml);

    const test_main_zig =
        \\// Local test entrypoint for this plugin (excluded from `z-run sdk plugin pack`).
        \\// For more information, visit https://carlos-sweb.github.io/z-run/#!/es/docs/sdk
        \\const std = @import("std");
        \\const zrun = @import("zrun_sdk");
        \\const config = @import("zrun_config");
        \\
        \\pub fn main(init: std.process.Init) !void {
        \\    const engine = try zrun.Engine.initWithFeatures(config.features);
        \\    defer engine.deinit();
        \\
        \\    try engine.setProcessArgs(init);
        \\    try config.registerPlugins(engine);
        \\    try engine.evalFile(config.script);
        \\}
        \\
    ;

    const test_app_js = try std.fmt.allocPrint(gpa,
        \\// Local smoke test for plugin `{s}` (global `{s}`).
        \\// Run with: z-run sdk plugin test  (or `z-run sdk run`)
        \\console.log("{s} v" + {s}.version());
        \\console.log({s}.hello("z-run"));
        \\
    , .{ raw_name, global_name, raw_name, global_name, global_name });
    defer gpa.free(test_app_js);

    const gitignore =
        \\.zig-cache/
        \\zig-out/
        \\bin/
        \\lib/
        \\dist/
        \\
    ;

    try dir.createDirPath(io, "src");
    try dir.createDirPath(io, "lib");
    try writeFileIfAllowed(io, dir, "build.zig", build_zig, force, stdout);
    try writeFileIfAllowed(io, dir, "build.zig.zon", build_zig_zon, force, stdout);
    try writeFileIfAllowed(io, dir, "zrun-plugin.toml", manifest, force, stdout);
    try writeFileIfAllowed(io, dir, "plugin.zig", plugin_zig, force, stdout);
    try writeFileIfAllowed(io, dir, "zrun.toml", test_zrun_toml, force, stdout);
    try writeFileIfAllowed(io, dir, "main.zig", test_main_zig, force, stdout);
    try writeFileIfAllowed(io, dir, "src/app.js", test_app_js, force, stdout);
    try writeFileIfAllowed(io, dir, ".gitignore", gitignore, force, stdout);
}

/// Inserts or updates `<plugin_name> = "<spec_value>"` inside `[plugins]` in `toml_text`.
pub fn upsertPluginInToml(
    gpa: Allocator,
    toml_text: []const u8,
    plugin_name: []const u8,
    spec_value: []const u8,
) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(gpa);
    errdefer out.deinit();
    const w = &out.writer;

    var in_plugins = false;
    var saw_plugins_section = false;
    var replaced = false;

    var lines = std.mem.splitScalar(u8, toml_text, '\n');
    var first = true;
    while (lines.next()) |raw_line| {
        const trimmed = stripCommentAndTrim(raw_line);
        const is_header = trimmed.len >= 2 and trimmed[0] == '[' and trimmed[trimmed.len - 1] == ']';

        if (is_header) {
            if (in_plugins and !replaced) {
                if (!first) try w.writeByte('\n');
                first = false;
                try w.print("{s} = \"{s}\"", .{ plugin_name, spec_value });
                replaced = true;
            }
            const sec = std.mem.trim(u8, trimmed[1 .. trimmed.len - 1], " \t");
            in_plugins = std.mem.eql(u8, sec, "plugins");
            if (in_plugins) saw_plugins_section = true;
        } else if (in_plugins and trimmed.len > 0) {
            if (std.mem.indexOfScalar(u8, trimmed, '=')) |eq| {
                const k = std.mem.trim(u8, trimmed[0..eq], " \t");
                if (std.mem.eql(u8, k, plugin_name)) {
                    if (!first) try w.writeByte('\n');
                    first = false;
                    try w.print("{s} = \"{s}\"", .{ plugin_name, spec_value });
                    replaced = true;
                    continue;
                }
            }
        }

        if (!first) try w.writeByte('\n');
        first = false;
        try w.writeAll(raw_line);
    }

    if (in_plugins and !replaced) {
        if (!std.mem.endsWith(u8, out.written(), "\n")) try w.writeByte('\n');
        try w.print("{s} = \"{s}\"\n", .{ plugin_name, spec_value });
        replaced = true;
    }

    if (!saw_plugins_section) {
        if (out.written().len > 0 and !std.mem.endsWith(u8, out.written(), "\n")) {
            try w.writeByte('\n');
        }
        try w.print("\n[plugins]\n{s} = \"{s}\"\n", .{ plugin_name, spec_value });
    }

    return out.toOwnedSlice();
}

/// Removes `<plugin_name> = ...` from `[plugins]` in `toml_text`. Returns `null` if not found.
pub fn removePluginFromToml(
    gpa: Allocator,
    toml_text: []const u8,
    plugin_name: []const u8,
) !?[]u8 {
    var out: std.Io.Writer.Allocating = .init(gpa);
    errdefer out.deinit();
    const w = &out.writer;

    var in_plugins = false;
    var removed = false;

    var lines = std.mem.splitScalar(u8, toml_text, '\n');
    var first = true;
    while (lines.next()) |raw_line| {
        const trimmed = stripCommentAndTrim(raw_line);
        const is_header = trimmed.len >= 2 and trimmed[0] == '[' and trimmed[trimmed.len - 1] == ']';
        if (is_header) {
            const sec = std.mem.trim(u8, trimmed[1 .. trimmed.len - 1], " \t");
            in_plugins = std.mem.eql(u8, sec, "plugins");
        } else if (in_plugins and trimmed.len > 0) {
            if (std.mem.indexOfScalar(u8, trimmed, '=')) |eq| {
                const k = std.mem.trim(u8, trimmed[0..eq], " \t");
                if (std.mem.eql(u8, k, plugin_name)) {
                    removed = true;
                    continue;
                }
            }
        }
        if (!first) try w.writeByte('\n');
        first = false;
        try w.writeAll(raw_line);
    }

    if (!removed) {
        out.deinit();
        return null;
    }
    return try out.toOwnedSlice();
}

test "parsePluginManifest parses zrun-plugin.toml cleanly" {
    const sample =
        \\[plugin]
        \\name = "zrut"
        \\version = "0.3.0"
        \\abi = 1
        \\global = "Rut"
        \\init = "zrun_plugin_zrut_init"
        \\lib = "zrut"
        \\entry = "src/plugin.zig"
        \\libc = true
        \\
        \\[native]
        \\libs = ["rut_c"]
        \\source_dir = "../zig-out/dist/lib/{target}"
        \\
        \\[build]
        \\lang = "ninja"
        \\command = "cmake -B build -G Ninja && cmake --build build && cp build/libzrut.a $ZRUN_OUT_LIB"
        \\
    ;
    const m = try parsePluginManifest(sample);
    try std.testing.expectEqualStrings("zrut", m.name);
    try std.testing.expectEqualStrings("0.3.0", m.version);
    try std.testing.expectEqual(@as(u32, 1), m.abi);
    try std.testing.expectEqualStrings("Rut", m.global);
    try std.testing.expectEqualStrings("zrun_plugin_zrut_init", m.init_symbol);
    try std.testing.expectEqualStrings("zrut", m.lib_name);
    try std.testing.expect(m.libc);
    try std.testing.expectEqualStrings("[\"rut_c\"]", m.native_libs_raw);
    try std.testing.expectEqualStrings("../zig-out/dist/lib/{target}", m.native_source_dir);
    try std.testing.expectEqualStrings("ninja", m.build_lang);
    try std.testing.expect(m.effectiveBuildCommand() != null);
}

test "resolveStaticLibFilename handles POSIX and Windows logical names" {
    const gpa = std.testing.allocator;

    const p1 = try resolveStaticLibFilename(gpa, "rut_c", false);
    defer gpa.free(p1);
    try std.testing.expectEqualStrings("librut_c.a", p1);

    const p2 = try resolveStaticLibFilename(gpa, "librut_c", false);
    defer gpa.free(p2);
    try std.testing.expectEqualStrings("librut_c.a", p2);

    const w1 = try resolveStaticLibFilename(gpa, "rut_c", true);
    defer gpa.free(w1);
    try std.testing.expectEqualStrings("rut_c.lib", w1);

    const w2 = try resolveStaticLibFilename(gpa, "libzrut", true);
    defer gpa.free(w2);
    try std.testing.expectEqualStrings("zrut.lib", w2);
}

test "effectiveLang defaults to zig and respects [plugin].lang over [build].lang" {
    const minimal =
        \\[plugin]
        \\name = "foo"
        \\init = "zrun_plugin_foo_init"
        \\lib = "foo"
        \\
    ;
    const m1 = try parsePluginManifest(minimal);
    try std.testing.expectEqualStrings("zig", m1.effectiveLang());

    const with_plugin_lang =
        \\[plugin]
        \\name = "foo"
        \\lang = "rust"
        \\init = "zrun_plugin_foo_init"
        \\lib = "foo"
        \\
        \\[build]
        \\lang = "zig"
        \\
    ;
    const m2 = try parsePluginManifest(with_plugin_lang);
    try std.testing.expectEqualStrings("rust", m2.effectiveLang());

    const legacy_build_lang =
        \\[plugin]
        \\name = "foo"
        \\init = "zrun_plugin_foo_init"
        \\lib = "foo"
        \\
        \\[build]
        \\lang = "cmake"
        \\
    ;
    const m3 = try parsePluginManifest(legacy_build_lang);
    try std.testing.expectEqualStrings("cmake", m3.effectiveLang());
}

test "parseActivationComment handles # pin, # off, and default auto" {
    try std.testing.expectEqual(PluginActivation.auto, parseActivationComment("rut = \"path:../rut\""));
    try std.testing.expectEqual(PluginActivation.force_on, parseActivationComment("rut = \"path:../rut\" # pin"));
    try std.testing.expectEqual(PluginActivation.force_on, parseActivationComment("rut = \"path:../rut\" # keep"));
    try std.testing.expectEqual(PluginActivation.force_off, parseActivationComment("rut = \"path:../rut\" # off"));
    try std.testing.expectEqual(PluginActivation.force_off, parseActivationComment("rut = \"path:../rut\" # disable"));
}

test "computeZigFingerprint produces valid CRC32-prefixed non-zero id" {
    const fp = computeZigFingerprint("zrut");
    const crc: u32 = @truncate(fp >> 32);
    const id: u32 = @truncate(fp & 0xffffffff);
    try std.testing.expectEqual(std.hash.Crc32.hash("zrut"), crc);
    try std.testing.expect(id != 0 and id != std.math.maxInt(u32));
}

test "parsePluginSpec handles local paths and GitHub URLs" {
    const p1 = try parsePluginSpec("../librut/z-run");
    try std.testing.expectEqualStrings("../librut/z-run", p1.local_path);

    const p2 = try parsePluginSpec("https://github.com/carlos-sweb/librut@v0.3.0");
    try std.testing.expectEqualStrings("carlos-sweb", p2.github.owner);
    try std.testing.expectEqualStrings("librut", p2.github.repo);
    try std.testing.expectEqualStrings("v0.3.0", p2.github.version);

    const p3 = try parsePluginSpec("github:carlos-sweb/zrut");
    try std.testing.expectEqualStrings("latest", p3.github.version);
}

test "upsertPluginInToml and removePluginFromToml round-trip cleanly" {
    const gpa = std.testing.allocator;
    const base =
        \\[app]
        \\name = "demo"
        \\
    ;
    const added = try upsertPluginInToml(gpa, base, "zrut", "path:../librut/z-run");
    defer gpa.free(added);
    try std.testing.expect(std.mem.indexOf(u8, added, "[plugins]") != null);
    try std.testing.expect(std.mem.indexOf(u8, added, "zrut = \"path:../librut/z-run\"") != null);

    const updated = try upsertPluginInToml(gpa, added, "zrut", "github:carlos-sweb/librut@v0.3.0");
    defer gpa.free(updated);
    try std.testing.expect(std.mem.indexOf(u8, updated, "zrut = \"github:carlos-sweb/librut@v0.3.0\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, updated, "path:../librut/z-run") == null);

    const removed = (try removePluginFromToml(gpa, updated, "zrut")).?;
    defer gpa.free(removed);
    try std.testing.expect(std.mem.indexOf(u8, removed, "zrut =") == null);
}
