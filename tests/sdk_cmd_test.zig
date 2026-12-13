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
    cfg.feat_crypto = false;
    const zig_cfg = try sdk_cmd.renderConfigZig(gpa, cfg);
    defer gpa.free(zig_cfg);

    try testing.expect(std.mem.indexOf(u8, zig_cfg, ".yaml = true,") != null);
    try testing.expect(std.mem.indexOf(u8, zig_cfg, ".crypto = false,") != null);
    try testing.expect(std.mem.indexOf(u8, zig_cfg, "extern fn zrun_plugin_yaml_init(") != null);
    try testing.expect(std.mem.indexOf(u8, zig_cfg, "extern fn zrun_plugin_toml_init(") != null);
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
    try testing.expect(std.mem.indexOf(u8, toml, "mode = \"modular\"") != null);
    try testing.expect(std.mem.indexOf(u8, toml, "yaml = false") != null);

    const main_src = try tmp.dir.readFileAlloc(testing.io, "main.zig", gpa, .limited(64 * 1024));
    defer gpa.free(main_src);
    try testing.expect(std.mem.indexOf(u8, main_src, "config.registerPlugins(engine)") != null);

    const app_js = try tmp.dir.readFileAlloc(testing.io, "app.js", gpa, .limited(64 * 1024));
    defer gpa.free(app_js);
    try testing.expect(std.mem.indexOf(u8, app_js, "fibZig(35)") != null);

    // Second call without force skips existing files.
    out.clearRetainingCapacity();
    try sdk_cmd.scaffoldProject(gpa, testing.io, tmp.dir, "other-app", false, false, "0.1.38", false, &out.writer);
    try testing.expect(std.mem.indexOf(u8, out.written(), "skip  zrun.toml") != null);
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
}
