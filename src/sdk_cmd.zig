//! `z-run sdk`: project scaffolding, SDK download (with SHA256 verification),
//! and fast-build workflow (`z-run sdk init`, `z-run sdk build`, `z-run sdk build run`,
//! `z-run sdk run`, `z-run sdk update`).
const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const zrun_version = @import("zrun.zig").version;

pub const usage_text =
    \\usage: z-run sdk <command> [options]
    \\
    \\commands:
    \\  init [name]     Scaffold zrun.toml, main.zig, app.js and download libzrun.a
    \\  build [run]     Build the native binary from zrun.toml (~3s in ReleaseFast)
    \\  run             Alias for `z-run sdk build run`
    \\  update          Update zrun-sdk/ to the latest (or --version <tag>) release
    \\
    \\init options:
    \\  --ts            Create app.ts instead of app.js
    \\  --version <ver> Pin a specific SDK version (default: current z-run version)
    \\  --no-download   Skip downloading libzrun.a (offline / local build)
    \\  -f, --force     Overwrite existing starter files (zrun.toml, main.zig, app.js)
    \\
    \\build / run options:
    \\  --run           Execute the compiled binary immediately after building
    \\  -h, --help      Print this help and exit
    \\
;

pub const SdkConfig = struct {
    app_name: []const u8 = "my-app",
    entry: []const u8 = "main.zig",
    script: []const u8 = "app.js",
    optimize: []const u8 = "ReleaseFast",
    strip: bool = true,

    sdk_version: []const u8 = zrun_version,
    sdk_dir: []const u8 = "zrun-sdk",
    linkage: []const u8 = "static",

    feat_ts: bool = true,
    feat_yaml: bool = true,
    feat_toml: bool = true,
    feat_crypto: bool = true,
    feat_args: bool = true,
    feat_voca: bool = true,
    feat_os: bool = true,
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
        else => null,
    };
}

/// Parses a `zrun.toml` configuration buffer into `SdkConfig`.
/// Slices in the returned struct borrow directly from `text`.
pub fn parseToml(text: []const u8) !SdkConfig {
    var cfg: SdkConfig = .{};
    var section: enum { root, app, sdk, features } = .root;

    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw_line| {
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
            } else {
                section = .root;
            }
            continue;
        }

        const eq = std.mem.indexOfScalar(u8, line, '=') orelse return error.InvalidToml;
        const key = std.mem.trim(u8, line[0..eq], " \t");
        const val_raw = std.mem.trim(u8, line[eq + 1 ..], " \t");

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
                }
            },
            .sdk => {
                if (std.mem.eql(u8, key, "version")) {
                    cfg.sdk_version = try unquote(val_raw);
                } else if (std.mem.eql(u8, key, "dir")) {
                    cfg.sdk_dir = try unquote(val_raw);
                } else if (std.mem.eql(u8, key, "linkage")) {
                    cfg.linkage = try unquote(val_raw);
                }
            },
            .features => {
                if (std.mem.eql(u8, key, "ts")) {
                    cfg.feat_ts = try parseBool(val_raw);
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
                } else if (std.mem.eql(u8, key, "os")) {
                    cfg.feat_os = try parseBool(val_raw);
                }
            },
            .root => {},
        }
    }
    return cfg;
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

pub fn renderToml(gpa: Allocator, app_name: []const u8, script: []const u8, sdk_ver: []const u8) ![]u8 {
    return std.fmt.allocPrint(gpa,
        \\# z-run SDK project configuration
        \\# Docs: https://carlos-sweb.github.io/z-run/#!/en/docs/sdk
        \\
        \\[app]
        \\name = "{s}"
        \\entry = "main.zig"
        \\script = "{s}"
        \\optimize = "ReleaseFast" # Debug | ReleaseSafe | ReleaseFast | ReleaseSmall
        \\strip = true
        \\
        \\[sdk]
        \\version = "{s}"
        \\dir = "zrun-sdk"
        \\linkage = "static"       # static (.a, default) | dynamic (.so / .dylib)
        \\
        \\[features]
        \\# Toggle JS-visible globals at engine init (~3s build with precompiled libzrun.a).
        \\# To also strip disabled modules from binary size, rebuild libzrun.a with -D<feat>=false.
        \\ts = true                # TypeScript support (.ts/.mts/.cts via z-ts)
        \\yaml = true              # Global YAML (YAML.parse / YAML.stringify)
        \\toml = true              # Global TOML (TOML.parse / TOML.stringify)
        \\crypto = true            # Global Crypto & os.crypto
        \\args = true              # Global ParseArgs & os.argsParser
        \\voca = true              # Global Voca string utilities
        \\os = true                # Global os (readFile, writeFile, args, exit)
        \\
    , .{ app_name, script, sdk_ver });
}

pub fn renderConfigZig(gpa: Allocator, cfg: SdkConfig) ![]u8 {
    return std.fmt.allocPrint(gpa,
        \\// Auto-generated by `z-run sdk build` from zrun.toml -- do not edit manually.
        \\const zrun = @import("zrun_sdk");
        \\
        \\pub const app_name = "{s}";
        \\pub const script = "{s}";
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
        cfg.feat_ts,
        cfg.feat_yaml,
        cfg.feat_toml,
        cfg.feat_crypto,
        cfg.feat_args,
        cfg.feat_voca,
        cfg.feat_os,
    });
}

const starter_main_zig =
    \\const std = @import("std");
    \\const zrun = @import("zrun_sdk");
    \\const config = @import("zrun_config");
    \\
    \\fn fibImpl(n: u64) u64 {
    \\    if (n <= 1) return n;
    \\    return fibImpl(n - 1) + fibImpl(n - 2);
    \\}
    \\
    \\fn fibNative(
    \\    engine: *zrun.Engine,
    \\    _: ?*anyopaque,
    \\    _: zrun.Value,
    \\    args: [*]const zrun.Value,
    \\    argc: usize,
    \\) callconv(.c) zrun.Value {
    \\    if (argc == 0) return engine.throwTypeError("fibZig(n): expected number");
    \\    const f = args[0].asNumber() orelse return engine.throwTypeError("fibZig(n): expected number");
    \\    if (f < 0 or !std.math.isFinite(f) or f > 45) {
    \\        return engine.throwRangeError("fibZig(n): n must be in [0, 45]");
    \\    }
    \\    return zrun.Value.fromNumber(@floatFromInt(fibImpl(@intFromFloat(f))));
    \\}
    \\
    \\pub fn main() !void {
    \\    const engine = try zrun.Engine.initWithFeatures(config.features);
    \\    defer engine.deinit();
    \\
    \\    try engine.defineFn("fibZig", 1, fibNative, null);
    \\    try engine.evalFile(config.script);
    \\}
    \\
;

const starter_app_js =
    \\const start = Date.now();
    \\const result = fibZig(35);
    \\const elapsedMs = Date.now() - start;
    \\
    \\console.log({ result, elapsedMs });
    \\
;

const starter_app_ts =
    \\const start: number = Date.now();
    \\const result: number = fibZig(35);
    \\const elapsedMs: number = Date.now() - start;
    \\
    \\console.log({ result, elapsedMs });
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
    sdk_ver: []const u8,
    force: bool,
    stdout: *std.Io.Writer,
) !void {
    const script_name = if (use_ts) "app.ts" else "app.js";
    const toml_content = try renderToml(gpa, app_name, script_name, sdk_ver);
    defer gpa.free(toml_content);

    const gitignore_content = try std.fmt.allocPrint(gpa,
        \\zrun-sdk/
        \\.zig-cache/
        \\zig-out/
        \\/{s}
        \\
    , .{app_name});
    defer gpa.free(gitignore_content);

    try writeFileIfAllowed(io, dir, "zrun.toml", toml_content, force, stdout);
    try writeFileIfAllowed(io, dir, "main.zig", starter_main_zig, force, stdout);
    try writeFileIfAllowed(io, dir, script_name, if (use_ts) starter_app_ts else starter_app_js, force, stdout);
    try writeFileIfAllowed(io, dir, ".gitignore", gitignore_content, force, stdout);
}

fn downloadSdk(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    sdk_dir: []const u8,
    version: []const u8,
) !u8 {
    const target = detectTarget() orelse {
        try stderr.writeAll("z-run sdk: unsupported OS/architecture for precompiled libzrun.a\n");
        try stderr.flush();
        return 1;
    };

    const is_latest = std.mem.eql(u8, version, "latest") or version.len == 0;
    const tag = if (is_latest)
        "latest"
    else if (version[0] == 'v')
        version
    else
        try std.fmt.allocPrint(gpa, "v{s}", .{version});
    defer if (!is_latest and version[0] != 'v') gpa.free(tag);

    const base_url = if (is_latest)
        try gpa.dupe(u8, "https://github.com/carlos-sweb/z-run/releases/latest/download")
    else
        try std.fmt.allocPrint(gpa, "https://github.com/carlos-sweb/z-run/releases/download/{s}", .{tag});
    defer gpa.free(base_url);

    const archive = try std.fmt.allocPrint(gpa, "libzrun-{s}.tar.gz", .{target});
    defer gpa.free(archive);

    try stdout.print("==> Downloading {s} ({s})...\n", .{ archive, tag });
    try stdout.flush();

    const script = try std.fmt.allocPrint(gpa,
        \\set -euo pipefail
        \\TMP="$(mktemp -d)"
        \\trap 'rm -rf "$TMP"' EXIT
        \\curl -fsSL -H 'Cache-Control: no-cache' "{s}/{s}" -o "$TMP/{s}"
        \\if curl -fsSL -H 'Cache-Control: no-cache' "{s}/SHA256SUMS.txt" -o "$TMP/SHA256SUMS.txt" 2>/dev/null; then
        \\  EXPECTED="$(grep "  {s}$" "$TMP/SHA256SUMS.txt" | awk '{{print $1}}')"
        \\  if [ -n "$EXPECTED" ]; then
        \\    if command -v sha256sum >/dev/null 2>&1; then
        \\      ACTUAL="$(sha256sum "$TMP/{s}" | awk '{{print $1}}')"
        \\    else
        \\      ACTUAL="$(shasum -a 256 "$TMP/{s}" | awk '{{print $1}}')"
        \\    fi
        \\    if [ "$EXPECTED" != "$ACTUAL" ]; then
        \\      echo "Error: SHA256 mismatch for {s}" >&2
        \\      exit 1
        \\    fi
        \\    echo "  SHA256 verified"
        \\  fi
        \\fi
        \\mkdir -p "{s}"
        \\tar -xzf "$TMP/{s}" -C "{s}"
        \\echo "  Extracted SDK to {s}/"
    , .{ base_url, archive, archive, base_url, archive, archive, archive, archive, sdk_dir, archive, sdk_dir, sdk_dir });
    defer gpa.free(script);

    var child = std.process.spawn(io, .{
        .argv = &.{ "bash", "-c", script },
        .environ_map = env,
    }) catch |err| {
        try stderr.print("z-run sdk: failed to spawn bash/curl/tar: {t}\n", .{err});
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

    if (std.mem.eql(u8, sub, "init")) {
        return runInit(gpa, io, env, stdout, stderr, rest);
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
    try scaffoldProject(gpa, io, std.Io.Dir.cwd(), app_name, use_ts, sdk_ver, force, stdout);
    try stdout.flush();

    if (!no_download) {
        const rc = try downloadSdk(gpa, io, env, stdout, stderr, "zrun-sdk", sdk_ver);
        if (rc != 0) return rc;
    }

    try stdout.writeAll("\nDone! Next steps:\n  z-run sdk build run\n");
    try stdout.flush();
    return 0;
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
    var run_args_start: usize = args.len;

    for (args, 0..) |a, idx| {
        if (std.mem.eql(u8, a, "-h") or std.mem.eql(u8, a, "--help")) {
            try stdout.writeAll(usage_text);
            try stdout.flush();
            return 0;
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

    const is_dynamic = std.mem.eql(u8, cfg.linkage, "dynamic");
    const lib_filename = if (is_dynamic)
        (if (builtin.os.tag == .macos) "libzrun.dylib" else "libzrun.so")
    else
        "libzrun.a";

    const lib_path = try std.fmt.allocPrint(gpa, "{s}/lib/{s}", .{ cfg.sdk_dir, lib_filename });
    defer gpa.free(lib_path);
    const sdk_zig_path = try std.fmt.allocPrint(gpa, "{s}/sdk/zrun_sdk.zig", .{cfg.sdk_dir});
    defer gpa.free(sdk_zig_path);
    const config_zig_path = try std.fmt.allocPrint(gpa, "{s}/config.zig", .{cfg.sdk_dir});
    defer gpa.free(config_zig_path);
    const lib_dir = try std.fmt.allocPrint(gpa, "{s}/lib", .{cfg.sdk_dir});
    defer gpa.free(lib_dir);

    // Auto-fetch precompiled static SDK if missing (great after `git clone`).
    std.Io.Dir.cwd().access(io, lib_path, .{}) catch {
        if (is_dynamic) {
            try stderr.print("z-run sdk build: missing dynamic library '{s}'\n", .{lib_path});
            try stderr.flush();
            return 1;
        }
        try stdout.print("==> {s} not found; fetching SDK ({s})...\n", .{ lib_path, cfg.sdk_version });
        try stdout.flush();
        const dl_rc = try downloadSdk(gpa, io, env, stdout, stderr, cfg.sdk_dir, cfg.sdk_version);
        if (dl_rc != 0) return dl_rc;
    };

    // Emit auto-generated config.zig from zrun.toml so [app] & [features] stay in sync.
    const config_src = try renderConfigZig(gpa, cfg);
    defer gpa.free(config_src);
    try std.Io.Dir.cwd().createDirPath(io, cfg.sdk_dir);
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = config_zig_path, .data = config_src });

    const opt_flag = try std.fmt.allocPrint(gpa, "-O{s}", .{cfg.optimize});
    defer gpa.free(opt_flag);
    const mroot_flag = try std.fmt.allocPrint(gpa, "-Mroot={s}", .{cfg.entry});
    defer gpa.free(mroot_flag);
    const msdk_flag = try std.fmt.allocPrint(gpa, "-Mzrun_sdk={s}", .{sdk_zig_path});
    defer gpa.free(msdk_flag);
    const mcfg_flag = try std.fmt.allocPrint(gpa, "-Mzrun_config={s}", .{config_zig_path});
    defer gpa.free(mcfg_flag);
    const emit_flag = try std.fmt.allocPrint(gpa, "-femit-bin=./{s}", .{cfg.app_name});
    defer gpa.free(emit_flag);

    var argv: std.ArrayList([]const u8) = .empty;
    defer argv.deinit(gpa);
    try argv.appendSlice(gpa, &.{ "zig", "build-exe", opt_flag });
    if (cfg.strip) try argv.append(gpa, "-fstrip");
    if (is_dynamic) try argv.append(gpa, "-lc");
    try argv.appendSlice(gpa, &.{
        "--dep",    "zrun_sdk",
        "--dep",    "zrun_config",
        mroot_flag, msdk_flag,
        "--dep",    "zrun_sdk",
        mcfg_flag,  lib_path,
    });
    if (is_dynamic) {
        try argv.appendSlice(gpa, &.{ "-rpath", lib_dir });
    }
    try argv.append(gpa, emit_flag);

    try stdout.print("==> Building ./{s} ({s}, {s})...\n", .{ cfg.app_name, cfg.optimize, cfg.linkage });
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

    if (!should_run) {
        try stdout.print("✓ Built ./{s}\n", .{cfg.app_name});
        try stdout.flush();
        return 0;
    }

    const exe_path = try std.fmt.allocPrint(gpa, "./{s}", .{cfg.app_name});
    defer gpa.free(exe_path);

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

    const sdk_dir: []const u8 = blk: {
        if (std.Io.Dir.cwd().readFileAlloc(io, "zrun.toml", gpa, .limited(1024 * 1024))) |toml_text| {
            defer gpa.free(toml_text);
            if (parseToml(toml_text)) |cfg| {
                break :blk try gpa.dupe(u8, cfg.sdk_dir);
            } else |_| {}
        } else |_| {}
        break :blk try gpa.dupe(u8, "zrun-sdk");
    };
    defer gpa.free(sdk_dir);

    return downloadSdk(gpa, io, env, stdout, stderr, sdk_dir, target_ver);
}
