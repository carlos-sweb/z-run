const std = @import("std");
const testing = std.testing;
const zrun = @import("zrun");
const sdk_cmd = zrun.sdk_cmd;

test "parseToml reads app, sdk, and all feature toggles" {
    const sample =
        \\# Project config
        \\[app]
        \\name = "fast-cli"
        \\entry = "src/main.zig"
        \\script = "app.ts"
        \\optimize = "ReleaseSmall" # comment after string
        \\strip = false
        \\
        \\[sdk]
        \\version = "0.1.38"
        \\dir = "vendor/sdk"
        \\mode = "modular"
        \\linkage = "dynamic"
        \\
        \\[features]
        \\ts = true
        \\yaml = false # disable YAML
        \\toml = false
        \\crypto = false
        \\args = true
        \\voca = false
        \\os = true
    ;
    const cfg = try sdk_cmd.parseToml(sample);
    try testing.expectEqualStrings("fast-cli", cfg.app_name);
    try testing.expectEqualStrings("src/main.zig", cfg.entry);
    try testing.expectEqualStrings("app.ts", cfg.script);
    try testing.expectEqualStrings("ReleaseSmall", cfg.optimize);
    try testing.expect(!cfg.strip);

    try testing.expectEqualStrings("0.1.38", cfg.sdk_version);
    try testing.expectEqualStrings("vendor/sdk", cfg.sdk_dir);
    try testing.expectEqualStrings("modular", cfg.mode);
    try testing.expect(cfg.isModular());
    try testing.expect(cfg.isDynamic());
    try testing.expectEqualStrings("dynamic", cfg.linkage);

    try testing.expect(cfg.feat_ts);
    try testing.expect(!cfg.feat_yaml);
    try testing.expect(!cfg.feat_toml);
    try testing.expect(!cfg.feat_crypto);
    try testing.expect(cfg.feat_args);
    try testing.expect(!cfg.feat_voca);
    try testing.expect(cfg.feat_os);
}

test "renderToml round-trips through parseToml and renderConfigZig" {
    const gpa = testing.allocator;
    const toml = try sdk_cmd.renderToml(gpa, "demo-app", "app.js", "0.1.38", false);
    defer gpa.free(toml);

    var cfg = try sdk_cmd.parseToml(toml);
    try testing.expectEqualStrings("demo-app", cfg.app_name);
    try testing.expectEqualStrings("app.js", cfg.script);
    try testing.expectEqualStrings("0.1.38", cfg.sdk_version);
    try testing.expect(cfg.isModular());
    try testing.expect(!cfg.feat_yaml);

    cfg.feat_yaml = true;
    cfg.feat_toml = true;
    cfg.feat_voca = true;
    cfg.feat_crypto = false;
    const zig_cfg = try sdk_cmd.renderConfigZig(gpa, cfg);
    defer gpa.free(zig_cfg);

    try testing.expect(std.mem.indexOf(u8, zig_cfg, ".yaml = true,") != null);
    try testing.expect(std.mem.indexOf(u8, zig_cfg, ".toml = true,") != null);
    try testing.expect(std.mem.indexOf(u8, zig_cfg, ".crypto = false,") != null);
    // YAML & TOML are link-time C-ABI v1 libraries (libzyaml/libztoml vs stubs), no init symbol.
    try testing.expect(std.mem.indexOf(u8, zig_cfg, "zrun_plugin_yaml_init") == null);
    try testing.expect(std.mem.indexOf(u8, zig_cfg, "zrun_plugin_toml_init") == null);
    try testing.expect(std.mem.indexOf(u8, zig_cfg, "extern fn zrun_plugin_voca_init(") != null);
    try testing.expect(std.mem.indexOf(u8, zig_cfg, "zrun_plugin_crypto_init") == null);
    try testing.expect(std.mem.indexOf(u8, zig_cfg, "pub const app_name = \"demo-app\";") != null);
}

test "scaffoldProject writes starter files and respects --force" {
    const gpa = testing.allocator;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();

    try sdk_cmd.scaffoldProject(gpa, testing.io, tmp.dir, "hello-app", false, false, "0.1.38", false, &out.writer);

    const toml = try tmp.dir.readFileAlloc(testing.io, "zrun.toml", gpa, .limited(64 * 1024));
    defer gpa.free(toml);
    try testing.expect(std.mem.indexOf(u8, toml, "name = \"hello-app\"") != null);
    try testing.expect(std.mem.indexOf(u8, toml, "script = \"src/app.js\"") != null);
    try testing.expect(std.mem.indexOf(u8, toml, "yaml = false") != null);

    const main_src = try tmp.dir.readFileAlloc(testing.io, "main.zig", gpa, .limited(64 * 1024));
    defer gpa.free(main_src);
    try testing.expect(std.mem.indexOf(u8, main_src, "config.registerPlugins(engine)") != null);
    try testing.expect(std.mem.indexOf(u8, main_src, "https://carlos-sweb.github.io/z-run/#!/es/docs/sdk") != null);

    const app_js = try tmp.dir.readFileAlloc(testing.io, "src/app.js", gpa, .limited(64 * 1024));
    defer gpa.free(app_js);
    try testing.expect(std.mem.indexOf(u8, app_js, "console.log(\"Hello z-run!\");") != null);

    // Second call without force skips existing files.
    out.clearRetainingCapacity();
    try sdk_cmd.scaffoldProject(gpa, testing.io, tmp.dir, "other-app", false, false, "0.1.38", false, &out.writer);
    try testing.expect(std.mem.indexOf(u8, out.written(), "zrun.toml") != null);
    try testing.expect(std.mem.indexOf(u8, out.written(), "exists; use --force") != null);
}

test "z-run sdk -h prints usage and exits 0" {
    const gpa = testing.allocator;
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    var err_w: std.Io.Writer.Allocating = .init(gpa);
    defer err_w.deinit();
    var env: std.process.Environ.Map = .init(gpa);
    defer env.deinit();

    const rc = try sdk_cmd.runSdk(gpa, testing.io, &env, &out.writer, &err_w.writer, &.{"-h"});
    try testing.expectEqual(@as(u8, 0), rc);
    try testing.expect(std.mem.indexOf(u8, out.written(), "z-run sdk <command>") != null);
    try testing.expect(std.mem.indexOf(u8, out.written(), "build-check") != null);
}

test "scanJsSource detects identifiers, ignores comments/strings, distinguishes regex vs division" {
    const gpa = testing.allocator;

    var clean: sdk_cmd.DetectedFeatures = .{};
    try sdk_cmd.scanJsSource(gpa,
        \\// Voca.slugify("hi") YAML.parse("a: 1")
        \\/* Crypto.hash.sha256("x") /abc/ */
        \\const s = "Voca TOML ParseArgs /regex/";
        \\const avg = total / count;
        \\console.log("hola mundo");
    , &clean, null);
    try testing.expect(!clean.regex);
    try testing.expect(!clean.yaml);
    try testing.expect(!clean.toml);
    try testing.expect(!clean.voca);
    try testing.expect(!clean.args);
    try testing.expect(!clean.crypto);

    var used: sdk_cmd.DetectedFeatures = .{};
    var imports: std.ArrayList([]u8) = .empty;
    defer {
        for (imports.items) |imp| gpa.free(imp);
        imports.deinit(gpa);
    }
    try sdk_cmd.scanJsSource(gpa,
        \\import { helper } from "./helper.js";
        \\const v = Voca;
        \\const c = os.crypto;
        \\const svg = Qr.t1.toSvg("hi");
        \\const today = Temporal.PlainDate.from("2026-12-13");
        \\const ok = /^hola/.test(v.camelCase("a b"));
    , &used, &imports);
    try testing.expect(used.voca);
    try testing.expect(used.crypto);
    try testing.expect(used.qr);
    try testing.expect(used.temporal);
    try testing.expect(used.regex);
    try testing.expect(!used.yaml);
    try testing.expect(!used.toml);
    try testing.expect(!used.args);
    try testing.expectEqual(@as(usize, 1), imports.items.len);
    try testing.expectEqualStrings("./helper.js", imports.items[0]);
}

test "updateTomlFeatures updates [features] and preserves comments & other sections" {
    const gpa = testing.allocator;
    const orig =
        \\[app]
        \\name = "demo"
        \\
        \\[features]
        \\ts = true
        \\regex = true # regex comment
        \\yaml = false
        \\voca = false
        \\os = true
    ;
    const updated = try sdk_cmd.updateTomlFeatures(gpa, orig, .{
        .regex = false,
        .yaml = true,
        .voca = true,
    });
    defer gpa.free(updated);

    const cfg = try sdk_cmd.parseToml(updated);
    try testing.expectEqualStrings("demo", cfg.app_name);
    try testing.expect(cfg.feat_ts);
    try testing.expect(!cfg.feat_regex);
    try testing.expect(cfg.feat_yaml);
    try testing.expect(cfg.feat_voca);
    try testing.expect(!cfg.feat_toml);
    try testing.expect(std.mem.indexOf(u8, updated, "# regex comment") != null);
}

test "updateTomlLinkage switches static <-> dynamic and preserves comments" {
    const gpa = testing.allocator;
    const orig =
        \\[sdk]
        \\version = "0.1.39"
        \\linkage = "static" # static or dynamic
        \\
        \\[features]
        \\yaml = true
    ;
    const to_dyn = try sdk_cmd.updateTomlLinkage(gpa, orig, "dynamic");
    defer gpa.free(to_dyn);
    const cfg_dyn = try sdk_cmd.parseToml(to_dyn);
    try testing.expectEqualStrings("dynamic", cfg_dyn.linkage);
    try testing.expect(cfg_dyn.feat_yaml);
    try testing.expect(std.mem.indexOf(u8, to_dyn, "# static or dynamic") != null);

    const to_stat = try sdk_cmd.updateTomlLinkage(gpa, to_dyn, "static");
    defer gpa.free(to_stat);
    const cfg_stat = try sdk_cmd.parseToml(to_stat);
    try testing.expectEqualStrings("static", cfg_stat.linkage);
}

test "resolveTargets expands all, aliases, commas, deduplicates, and guards dynamic" {
    const gpa = testing.allocator;

    var all_stat = try sdk_cmd.resolveTargets(gpa, &.{"all"}, false);
    defer all_stat.deinit(gpa);
    try testing.expectEqual(@as(usize, 9), all_stat.items.len);

    var all_dyn = try sdk_cmd.resolveTargets(gpa, &.{"all"}, true);
    defer all_dyn.deinit(gpa);
    try testing.expectEqual(@as(usize, 3), all_dyn.items.len);

    var mixed = try sdk_cmd.resolveTargets(gpa, &.{ "arm64,macos,windows", "aarch64-linux-musl", "win-arm64" }, false);
    defer mixed.deinit(gpa);
    try testing.expectEqual(@as(usize, 4), mixed.items.len);
    try testing.expectEqualStrings("aarch64-linux-musl", mixed.items[0]);
    try testing.expectEqualStrings("aarch64-macos", mixed.items[1]);
    try testing.expectEqualStrings("x86_64-windows-gnu", mixed.items[2]);
    try testing.expectEqualStrings("aarch64-windows-gnu", mixed.items[3]);

    try testing.expectError(error.UnsupportedDynamicTarget, sdk_cmd.resolveTargets(gpa, &.{"macos"}, true));
    try testing.expectError(error.UnsupportedDynamicTarget, sdk_cmd.resolveTargets(gpa, &.{"windows"}, true));
    try testing.expectError(error.UnknownTarget, sdk_cmd.resolveTargets(gpa, &.{"wasm32-bogus"}, false));
}

test "resolveSdkDir precedence: cli > ZRUN_SDK_ROOT > zrun.toml dir > global ~/.z-run/sdk/v<ver>" {
    const gpa = testing.allocator;
    var env: std.process.Environ.Map = .init(gpa);
    defer env.deinit();
    try env.put("HOME", "/home/demo");

    // 4. Default global cache
    const d_global = try sdk_cmd.resolveSdkDir(gpa, testing.io, &env, null, "", "0.1.40");
    defer gpa.free(d_global);
    try testing.expectEqualStrings("/home/demo/.z-run/sdk/v0.1.40", d_global);

    // 3. Explicit zrun.toml dir (backwards-compatible)
    const d_local = try sdk_cmd.resolveSdkDir(gpa, testing.io, &env, null, "zrun-sdk", "0.1.40");
    defer gpa.free(d_local);
    try testing.expectEqualStrings("zrun-sdk", d_local);

    // 2. ZRUN_SDK_ROOT env var overrides zrun.toml dir
    try env.put("ZRUN_SDK_ROOT", "/opt/zrun-cache");
    const d_env = try sdk_cmd.resolveSdkDir(gpa, testing.io, &env, null, "zrun-sdk", "0.1.40");
    defer gpa.free(d_env);
    try testing.expectEqualStrings("/opt/zrun-cache/v0.1.40", d_env);

    // 1. CLI --sdk-dir overrides everything
    const d_cli = try sdk_cmd.resolveSdkDir(gpa, testing.io, &env, "/tmp/custom-sdk", "zrun-sdk", "0.1.40");
    defer gpa.free(d_cli);
    try testing.expectEqualStrings("/tmp/custom-sdk", d_cli);
}

test "scanJsSource collects remote HTTPS ESM imports and url_cache resolves CDN sub-imports" {
    const gpa = testing.allocator;
    const url_cache = zrun.url_cache;

    var det: sdk_cmd.DetectedFeatures = .{};
    var imports: std.ArrayList([]u8) = .empty;
    defer {
        for (imports.items) |imp| gpa.free(imp);
        imports.deinit(gpa);
    }
    try sdk_cmd.scanJsSource(
        gpa,
        \\import ppIs from "https://cdn.jsdelivr.net/npm/pp-is@2.1.0/+esm";
        \\import dep from "/npm/other@1.0.0/+esm";
        \\console.log(ppIs.isString("ok"), dep);
    ,
        &det,
        &imports,
    );
    try testing.expectEqual(@as(usize, 2), imports.items.len);
    try testing.expectEqualStrings("https://cdn.jsdelivr.net/npm/pp-is@2.1.0/+esm", imports.items[0]);
    try testing.expectEqualStrings("/npm/other@1.0.0/+esm", imports.items[1]);

    const resolved = (try url_cache.resolveUrl(gpa, imports.items[0], imports.items[1])).?;
    defer gpa.free(resolved);
    try testing.expectEqualStrings("https://cdn.jsdelivr.net/npm/other@1.0.0/+esm", resolved);

    const fname = try url_cache.cacheFilenameAlloc(gpa, imports.items[0]);
    defer gpa.free(fname);
    try testing.expect(std.mem.endsWith(u8, fname, ".mjs"));
}

test "parseToml reads [embed] single-line and multi-line arrays" {
    const gpa = testing.allocator;
    const sample =
        \\[app]
        \\name = "embedded-demo"
        \\script = "app.js"
        \\
        \\[embed]
        \\enabled = true
        \\urls = true
        \\max_file_mb = 5
        \\include = [".", "assets"]
        \\extensions = [
        \\  "js", "json", "csv", "yaml", # data files
        \\  "png", "jpg"
        \\]
        \\exclude_extensions = ["mp4", "mkv"]
        \\exclude_paths = ["assets/videos/**", "secrets.json"]
        \\
    ;
    const cfg = try sdk_cmd.parseToml(sample);
    try testing.expect(cfg.embed.enabled);
    try testing.expect(cfg.embed.urls);
    try testing.expectEqual(@as(u64, 5), cfg.embed.max_file_mb);

    var inc = try sdk_cmd.parseTomlStringArray(gpa, cfg.embed.include_raw);
    defer inc.deinit(gpa);
    try testing.expectEqual(@as(usize, 2), inc.items.len);
    try testing.expectEqualStrings(".", inc.items[0]);
    try testing.expectEqualStrings("assets", inc.items[1]);

    var exts = try sdk_cmd.parseTomlStringArray(gpa, cfg.embed.extensions_raw);
    defer exts.deinit(gpa);
    try testing.expectEqual(@as(usize, 6), exts.items.len);
    try testing.expectEqualStrings("yaml", exts.items[3]);
    try testing.expectEqualStrings("jpg", exts.items[5]);

    var exc_ext = try sdk_cmd.parseTomlStringArray(gpa, cfg.embed.exclude_extensions_raw);
    defer exc_ext.deinit(gpa);
    try testing.expectEqual(@as(usize, 2), exc_ext.items.len);
    try testing.expectEqualStrings("mp4", exc_ext.items[0]);
}

test "globMatch handles *, **, and ? for [embed] exclude_paths" {
    try testing.expect(sdk_cmd.globMatch("assets/videos/**", "assets/videos/intro.mp4"));
    try testing.expect(sdk_cmd.globMatch("assets/videos/**", "assets/videos/2026/demo.mp4"));
    try testing.expect(!sdk_cmd.globMatch("assets/videos/**", "assets/images/logo.png"));
    try testing.expect(sdk_cmd.globMatch("*.mp4", "clip.mp4"));
    try testing.expect(!sdk_cmd.globMatch("*.mp4", "sub/clip.mp4"));
    try testing.expect(sdk_cmd.globMatch("**/*.mp4", "sub/deep/clip.mp4"));
    try testing.expect(sdk_cmd.globMatch("data/file?.csv", "data/file1.csv"));
}

test "renderConfigZigWithAssets emits deduplicated @embedFile and remote final_url" {
    const gpa = testing.allocator;
    const cfg: sdk_cmd.SdkConfig = .{ .app_name = "demo", .script = "app.js" };

    var assets = [_]sdk_cmd.EmbeddedAsset{
        .{
            .key = try gpa.dupe(u8, "app.js"),
            .disk_path = try gpa.dupe(u8, "app.js"),
            .final_url = null,
            .size = 10,
            .is_remote = false,
        },
        .{
            .key = try gpa.dupe(u8, "https://cdn.jsdelivr.net/npm/zod/+esm"),
            .disk_path = try gpa.dupe(u8, ".zrun-cache/zod-1234.mjs"),
            .final_url = try gpa.dupe(u8, "https://cdn.jsdelivr.net/npm/zod@3.24.2/+esm"),
            .size = 100,
            .is_remote = true,
        },
        .{
            .key = try gpa.dupe(u8, "https://cdn.jsdelivr.net/npm/zod@3.24.2/+esm"),
            .disk_path = try gpa.dupe(u8, ".zrun-cache/zod-1234.mjs"),
            .final_url = try gpa.dupe(u8, "https://cdn.jsdelivr.net/npm/zod@3.24.2/+esm"),
            .size = 0,
            .is_remote = true,
        },
    };
    defer for (&assets) |*a| a.deinit(gpa);

    const out = try sdk_cmd.renderConfigZigWithAssets(gpa, cfg, &assets);
    defer gpa.free(out);

    try testing.expect(std.mem.indexOf(u8, out, "const embed_0 = @embedFile(\"embed_0\"); // app.js") != null);
    try testing.expect(std.mem.indexOf(u8, out, "const embed_1 = @embedFile(\"embed_1\"); // .zrun-cache/zod-1234.mjs") != null);
    // Deduplicated: no embed_2 emitted for the alias sharing `.zrun-cache/zod-1234.mjs`.
    try testing.expect(std.mem.indexOf(u8, out, "const embed_2 =") == null);
    try testing.expect(std.mem.indexOf(u8, out, "try engine.registerEmbedded(\"https://cdn.jsdelivr.net/npm/zod/+esm\", embed_1, \"https://cdn.jsdelivr.net/npm/zod@3.24.2/+esm\");") != null);
}

test "computeBuildFingerprintHex is deterministic and invalidates on config change" {
    const gpa = testing.allocator;
    const io = testing.io;
    const argv = [_][]const u8{ "zig", "build-exe", "-OReleaseFast" };

    const h1 = try sdk_cmd.computeBuildFingerprintHex(
        gpa,
        io,
        &argv,
        "pub const script = \"src/app.js\";",
        "nonexistent_main.zig",
        "nonexistent_sdk.zig",
        "nonexistent_core.a",
        &.{},
        &.{},
    );
    const h2 = try sdk_cmd.computeBuildFingerprintHex(
        gpa,
        io,
        &argv,
        "pub const script = \"src/app.js\";",
        "nonexistent_main.zig",
        "nonexistent_sdk.zig",
        "nonexistent_core.a",
        &.{},
        &.{},
    );
    const h3 = try sdk_cmd.computeBuildFingerprintHex(
        gpa,
        io,
        &argv,
        "pub const script = \"src/other.js\";",
        "nonexistent_main.zig",
        "nonexistent_sdk.zig",
        "nonexistent_core.a",
        &.{},
        &.{},
    );

    try testing.expectEqualStrings(&h1, &h2);
    try testing.expect(!std.mem.eql(u8, &h1, &h3));
}

test "updateTomlSdkVersion rewrites [sdk].version while preserving comments and other sections" {
    const gpa = testing.allocator;
    const src =
        \\[app]
        \\name = "demo"
        \\
        \\[sdk]
        \\version = "0.1.51" # pinned
        \\linkage = "static"
        \\
        \\[features]
        \\json = true
        \\
    ;
    const out = try sdk_cmd.updateTomlSdkVersion(gpa, src, "0.1.53");
    defer gpa.free(out);

    try testing.expect(std.mem.indexOf(u8, out, "version = \"0.1.53\"  # pinned") != null);
    try testing.expect(std.mem.indexOf(u8, out, "linkage = \"static\"") != null);
    try testing.expect(std.mem.indexOf(u8, out, "json = true") != null);
}
