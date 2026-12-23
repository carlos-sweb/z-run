const std = @import("std");

fn overrideImportGraph(
    alloc: std.mem.Allocator,
    mod: *std.Build.Module,
    import_name: []const u8,
    replacement: *std.Build.Module,
    visited: *std.AutoHashMapUnmanaged(*std.Build.Module, void),
) void {
    const gop = visited.getOrPut(alloc, mod) catch @panic("OOM");
    if (gop.found_existing) return;
    if (mod == replacement) return;

    if (mod.import_table.contains(import_name)) {
        mod.addImport(import_name, replacement);
    }
    mod.cached_graph = .{ .modules = &.{}, .names = &.{} };

    for (mod.import_table.values()) |child| {
        overrideImportGraph(alloc, child, import_name, replacement, visited);
    }
}

fn mergeStaticArchives(
    b: *std.Build,
    primary: std.Build.LazyPath,
    extra: std.Build.LazyPath,
    out_name: []const u8,
) std.Build.LazyPath {
    const merge = b.addSystemCommand(&.{
        "sh",
        "-c",
        "rm -f \"$3\" && printf 'CREATE %s\\nADDLIB %s\\nADDLIB %s\\nSAVE\\nEND\\n' \"$3\" \"$1\" \"$2\" | \"$0\" ar -M",
        b.graph.zig_exe,
    });
    merge.addFileArg(primary);
    merge.addFileArg(extra);
    return merge.addOutputFileArg(out_name);
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const enable_regex = b.option(bool, "regex", "Enable RegExp engine via z-regex (default true; false uses lightweight stub saving ~1.6 MB)") orelse true;
    const enable_temporal = b.option(bool, "temporal", "Enable TC39 Temporal global (default true; false links ~2 KB stub saving ~1.8 MB)") orelse true;
    const enable_json = b.option(bool, "json", "Enable native JSON global (default true; false links ~1.5 KB stub)") orelse true;
    const regex_sdk_dir = b.option([]const u8, "regex-sdk-dir", "Path to precompiled z-regex prefix containing lib/libzregex.a and sdk/zregex_sdk.zig");
    const core_lib_dir = b.option([]const u8, "core-lib-dir", "Link z-run CLI against precompiled libzrun-core (.a/.so) in this directory (~3s build)");
    const plugins_dir = b.option([]const u8, "plugins-dir", "Directory containing precompiled plugin libraries (libzyaml/libztoml/libzvoca/libzargs/libzcrypto); defaults to core-lib-dir") orelse core_lib_dir;
    const LibLinkage = enum { static, dynamic, both };
    const lib_linkage = b.option(LibLinkage, "linkage", "Library linkage: static (default), dynamic, or both") orelse .static;
    const regex_lib_lp: ?std.Build.LazyPath = if (enable_regex)
        if (regex_sdk_dir) |dir|
            .{ .cwd_relative = b.fmt("{s}/lib/libzregex.a", .{dir}) }
        else
            null
    else
        null;
    const zregex_sdk_mod: ?*std.Build.Module = if (!enable_regex)
        b.createModule(.{
            .root_source_file = b.path("src/zregex_stub.zig"),
            .target = target,
            .optimize = optimize,
        })
    else if (regex_sdk_dir) |dir|
        b.createModule(.{
            .root_source_file = .{ .cwd_relative = b.fmt("{s}/sdk/zregex_sdk.zig", .{dir}) },
            .target = target,
            .optimize = optimize,
        })
    else
        null;

    // Feature flags: each disables a host extension's JS-visible surface
    // AND its underlying sibling dependency (never imported, so the linker
    // never sees it) -- not just a runtime no-op. All default true, so a
    // plain `zig build` is unchanged. `crypto-*` sub-flags are additionally
    // gated by the `crypto` master switch (see `enable_crypto_*` below).
    const enable_yaml = b.option(bool, "yaml", "Enable the YAML global (YAML.parse/stringify)") orelse true;
    const enable_toml = b.option(bool, "toml", "Enable the TOML global (TOML.parse/stringify)") orelse true;
    const enable_args = b.option(bool, "args", "Enable the ParseArgs global (Tiers 1-4) and os.argsParser.*") orelse true;
    const enable_voca = b.option(bool, "voca", "Enable the Voca global (voca.js string API via z-voca)") orelse true;
    const enable_ts = b.option(bool, "ts", "Enable TypeScript type stripping (.ts/.mts/.cts and --ts via z-ts)") orelse true;
    const enable_crypto = b.option(bool, "crypto", "Enable the Crypto global and os.crypto.* alias (master switch)") orelse true;
    const enable_crypto_uuid = (b.option(bool, "crypto-uuid", "Enable Crypto.uuid.*") orelse true) and enable_crypto;
    const enable_crypto_random = (b.option(bool, "crypto-random", "Enable Crypto.random.*") orelse true) and enable_crypto;
    const enable_crypto_hash = (b.option(bool, "crypto-hash", "Enable Crypto.hash.*") orelse true) and enable_crypto;
    const enable_crypto_hmac = (b.option(bool, "crypto-hmac", "Enable Crypto.hmac.*") orelse true) and enable_crypto;
    const enable_crypto_aead = (b.option(bool, "crypto-aead", "Enable Crypto.aead.*") orelse true) and enable_crypto;
    const enable_crypto_password = (b.option(bool, "crypto-password", "Enable Crypto.password.*") orelse true) and enable_crypto;
    const enable_crypto_base32 = (b.option(bool, "crypto-base32", "Enable Crypto.base32.*") orelse true) and enable_crypto;
    const enable_crypto_totp = (b.option(bool, "crypto-totp", "Enable Crypto.totp.*") orelse true) and enable_crypto;
    const enable_crypto_jws = (b.option(bool, "crypto-jws", "Enable Crypto.jws.*") orelse true) and enable_crypto;

    const feature_options = b.addOptions();
    feature_options.addOption(bool, "enable_yaml", enable_yaml);
    feature_options.addOption(bool, "enable_toml", enable_toml);
    feature_options.addOption(bool, "enable_args", enable_args);
    feature_options.addOption(bool, "enable_voca", enable_voca);
    feature_options.addOption(bool, "enable_ts", enable_ts);
    feature_options.addOption(bool, "enable_crypto", enable_crypto);
    feature_options.addOption(bool, "enable_crypto_uuid", enable_crypto_uuid);
    feature_options.addOption(bool, "enable_crypto_random", enable_crypto_random);
    feature_options.addOption(bool, "enable_crypto_hash", enable_crypto_hash);
    feature_options.addOption(bool, "enable_crypto_hmac", enable_crypto_hmac);
    feature_options.addOption(bool, "enable_crypto_aead", enable_crypto_aead);
    feature_options.addOption(bool, "enable_crypto_password", enable_crypto_password);
    feature_options.addOption(bool, "enable_crypto_base32", enable_crypto_base32);
    feature_options.addOption(bool, "enable_crypto_totp", enable_crypto_totp);
    feature_options.addOption(bool, "enable_crypto_jws", enable_crypto_jws);
    const build_options_module = feature_options.createModule();

    const zinterpreter_dep = b.dependency("zinterpreter", .{
        .target = target,
        .optimize = optimize,
        .toml = enable_toml,
        .yaml = enable_yaml,
        .args = enable_args,
        .voca = enable_voca,
        .crypto = enable_crypto,
        .@"crypto-uuid" = enable_crypto_uuid,
        .@"crypto-random" = enable_crypto_random,
        .@"crypto-hash" = enable_crypto_hash,
        .@"crypto-hmac" = enable_crypto_hmac,
        .@"crypto-aead" = enable_crypto_aead,
        .@"crypto-password" = enable_crypto_password,
        .@"crypto-base32" = enable_crypto_base32,
        .@"crypto-totp" = enable_crypto_totp,
        .@"crypto-jws" = enable_crypto_jws,
    });
    const zinterpreter_module = zinterpreter_dep.module("zinterpreter");

    const zvalue_dep = b.dependency("zvalue", .{ .target = target, .optimize = optimize });
    const zvalue_module = zvalue_dep.module("zvalue");

    const zrun_module = b.addModule("zrun", .{
        .root_source_file = b.path("src/zrun.zig"),
    });
    zrun_module.addImport("zinterpreter", zinterpreter_module);
    zrun_module.addImport("zvalue", zvalue_module);
    // Reuse the engine's parser error set for CLI diagnostics.
    zrun_module.addImport("zfunctions", zinterpreter_module.import_table.get("zfunctions").?);
    zrun_module.addImport("build_options", build_options_module);

    // zargs is a mandatory import of zrun_module now (unlike the
    // conditionally-fetched siblings below): `compile_cmd.zig` (the
    // `z-run compile` subcommand) always needs its Declarative tier,
    // independent of `-Dargs` -- that flag only gates the JS-visible
    // `ParseArgs` global and `os.argsParser.*` alias (see `args_globals.zig`).
    const zargs_dep = b.dependency("zargs", .{ .target = target, .optimize = optimize });
    zrun_module.addImport("zargs", zargs_dep.module("zargs"));

    if (enable_ts) {
        if (b.lazyDependency("zts", .{ .target = target, .optimize = optimize })) |zts_dep| {
            zrun_module.addImport("zts", zts_dep.module("zts"));
        }
    }

    var regex_visited: std.AutoHashMapUnmanaged(*std.Build.Module, void) = .empty;
    if (zregex_sdk_mod) |sdk_mod| {
        overrideImportGraph(b.allocator, zrun_module, "zregex", sdk_mod, &regex_visited);
        overrideImportGraph(b.allocator, zvalue_module, "zregex", sdk_mod, &regex_visited);
    }

    // Strip DWARF debug tables in Release modes (Debug keeps full stack traces).
    const strip_release = optimize != .debug;

    // The z-run executable:
    // - Modular mode (`-Dcore-lib-dir=<dir>`): compiles only `main_modular.zig`
    //   and links precompiled `libzrun-core` + enabled plugins (`.a` or `.so`)
    //   in ~3 seconds without recompiling `z-interpreter`.
    // - Source mode (default): compiles from source (used by `zig build test`).
    if (core_lib_dir) |core_dir| {
        const use_dynamic = (lib_linkage == .dynamic);
        const ext = if (use_dynamic) "so" else "a";
        const pdir = plugins_dir orelse core_dir;

        const zrun_sdk_mod = b.createModule(.{
            .root_source_file = b.path("sdk/zrun_sdk.zig"),
            .target = target,
            .optimize = optimize,
        });

        const exe_module = b.createModule(.{
            .root_source_file = b.path("src/main_modular.zig"),
            .target = target,
            .optimize = optimize,
            .strip = strip_release,
            .link_libc = use_dynamic,
        });
        exe_module.addImport("zrun_sdk", zrun_sdk_mod);
        exe_module.addImport("build_options", build_options_module);
        exe_module.addImport("zargs", zargs_dep.module("zargs"));
        if (enable_ts) {
            if (b.lazyDependency("zts", .{ .target = target, .optimize = optimize })) |zts_dep| {
                exe_module.addImport("zts", zts_dep.module("zts"));
            }
        }

        if (use_dynamic) {
            exe_module.addLibraryPath(.{ .cwd_relative = core_dir });
            if (!std.mem.eql(u8, pdir, core_dir)) {
                exe_module.addLibraryPath(.{ .cwd_relative = pdir });
            }
            exe_module.linkSystemLibrary("zrun-core", .{});
            if (enable_regex) {
                exe_module.linkSystemLibrary("zregex", .{ .needed = true });
            } else {
                exe_module.linkSystemLibrary("zregex-stub", .{ .needed = true });
            }
            if (enable_temporal) {
                exe_module.linkSystemLibrary("ztemporal_builtin", .{ .needed = true });
            } else {
                exe_module.linkSystemLibrary("ztemporal_stub", .{ .needed = true });
            }
            if (enable_json) {
                exe_module.linkSystemLibrary("zjson", .{ .needed = true });
            } else {
                exe_module.linkSystemLibrary("zjson_stub", .{ .needed = true });
            }
            if (enable_yaml) {
                exe_module.linkSystemLibrary("zyaml", .{ .needed = true });
            } else {
                exe_module.linkSystemLibrary("zyaml_stub", .{ .needed = true });
            }
            if (enable_toml) {
                exe_module.linkSystemLibrary("ztoml", .{ .needed = true });
            } else {
                exe_module.linkSystemLibrary("ztoml_stub", .{ .needed = true });
            }
            if (enable_voca) {
                exe_module.linkSystemLibrary("zvoca_plugin", .{});
                exe_module.linkSystemLibrary("zvoca", .{ .needed = true });
            }
            if (enable_args) {
                exe_module.linkSystemLibrary("zargs_plugin", .{});
                exe_module.linkSystemLibrary("zargs", .{ .needed = true });
            }
            if (enable_crypto) {
                exe_module.linkSystemLibrary("zcrypto_plugin", .{});
                exe_module.linkSystemLibrary("zcrypto", .{ .needed = true });
            }
            exe_module.addRPathSpecial("$ORIGIN/../lib");
        } else {
            const is_win = target.result.os.tag == .windows;
            const pfx: []const u8 = if (is_win) "" else "lib";
            const sext: []const u8 = if (is_win) "lib" else ext;
            exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zrun-core.{s}", .{ core_dir, pfx, sext }) });
            if (enable_regex) {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zregex.{s}", .{ pdir, pfx, sext }) });
            } else {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zregex-stub.{s}", .{ core_dir, pfx, sext }) });
            }
            if (enable_temporal) {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}ztemporal_builtin.{s}", .{ core_dir, pfx, sext }) });
            } else {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}ztemporal_stub.{s}", .{ core_dir, pfx, sext }) });
            }
            if (enable_json) {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zjson.{s}", .{ pdir, pfx, sext }) });
            } else {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zjson_stub.{s}", .{ core_dir, pfx, sext }) });
            }
            if (enable_yaml) {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zyaml.{s}", .{ pdir, pfx, sext }) });
            } else {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zyaml_stub.{s}", .{ core_dir, pfx, sext }) });
            }
            if (enable_toml) {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}ztoml.{s}", .{ pdir, pfx, sext }) });
            } else {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}ztoml_stub.{s}", .{ core_dir, pfx, sext }) });
            }
            if (enable_voca) {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zvoca_plugin.{s}", .{ core_dir, pfx, sext }) });
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zvoca.{s}", .{ pdir, pfx, sext }) });
            }
            if (enable_args) {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zargs_plugin.{s}", .{ core_dir, pfx, sext }) });
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zargs.{s}", .{ pdir, pfx, sext }) });
            }
            if (enable_crypto) {
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zcrypto_plugin.{s}", .{ core_dir, pfx, sext }) });
                exe_module.addObjectFile(.{ .cwd_relative = b.fmt("{s}/{s}zcrypto.{s}", .{ pdir, pfx, sext }) });
            }
        }

        const exe = b.addExecutable(.{
            .name = "z-run",
            .root_module = exe_module,
        });
        b.installArtifact(exe);
    } else {
        const exe_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .strip = strip_release,
        });
        exe_module.addImport("zrun", zrun_module);
        exe_module.addImport("zinterpreter", zinterpreter_module);
        exe_module.addImport("zvalue", zvalue_module);
        if (regex_lib_lp) |lp| exe_module.addObjectFile(lp);
        const exe = b.addExecutable(.{
            .name = "z-run",
            .root_module = exe_module,
        });
        b.installArtifact(exe);
    }

    // Self-contained binary: `zig build -Dscript=file.js [-Dname=app]` bakes
    // the script into a standalone executable (engine + script), separate
    // from the normal argv-reading z-run. Single-file (run as a script).
    if (b.option([]const u8, "script", "Embed this .js and build a self-contained binary")) |script_path| {
        const bin_name = b.option([]const u8, "name", "Output binary name for -Dscript") orelse "app";
        const embed_module = b.createModule(.{
            .root_source_file = b.path("src/embed_main.zig"),
            .target = target,
            .optimize = optimize,
            .strip = strip_release,
        });
        embed_module.addImport("zrun", zrun_module);
        embed_module.addImport("zinterpreter", zinterpreter_module);
        embed_module.addImport("zvalue", zvalue_module);
        // @embedFile("embedded_script") in embed_main.zig resolves here.
        // Accept both build-root-relative and absolute -Dscript paths.
        const script_lp: std.Build.LazyPath = if (std.fs.path.isAbsolute(script_path))
            .{ .cwd_relative = script_path }
        else
            b.path(script_path);
        embed_module.addAnonymousImport("embedded_script", .{ .root_source_file = script_lp });
        if (regex_lib_lp) |lp| embed_module.addObjectFile(lp);
        const app = b.addExecutable(.{ .name = bin_name, .root_module = embed_module });
        b.installArtifact(app);
    }

    // Optional native-extension benchmark/example:
    // `zig build example-fib -Doptimize=ReleaseFast`
    const example_fib_step = b.step("example-fib", "Build native Zig fib/hello extension demo");
    {
        const demo_mod = b.createModule(.{
            .root_source_file = b.path("examples/native_fib/main.zig"),
            .target = target,
            .optimize = optimize,
        });
        demo_mod.addImport("zrun", zrun_module);
        demo_mod.addImport("zinterpreter", zinterpreter_module);
        demo_mod.addImport("zvalue", zvalue_module);
        if (regex_lib_lp) |lp| demo_mod.addObjectFile(lp);
        const demo_exe = b.addExecutable(.{
            .name = "native-fib-demo",
            .root_module = demo_mod,
        });
        const install_demo = b.addInstallArtifact(demo_exe, .{});
        example_fib_step.dependOn(&install_demo.step);
    }

    // Optional advanced native-extension demo (hello, sumSquares, Uint8Array):
    // `zig build example-advanced -Doptimize=ReleaseFast`
    const example_adv_step = b.step("example-advanced", "Build advanced native Zig extension demo");
    {
        const adv_mod = b.createModule(.{
            .root_source_file = b.path("examples/native_advanced/main.zig"),
            .target = target,
            .optimize = optimize,
        });
        adv_mod.addImport("zrun", zrun_module);
        adv_mod.addImport("zinterpreter", zinterpreter_module);
        adv_mod.addImport("zvalue", zvalue_module);
        if (regex_lib_lp) |lp| adv_mod.addObjectFile(lp);
        const adv_exe = b.addExecutable(.{
            .name = "native-advanced-demo",
            .root_module = adv_mod,
        });
        const install_adv = b.addInstallArtifact(adv_exe, .{});
        example_adv_step.dependOn(&install_adv.step);
    }

    // Precompiled library (`zig build lib -Doptimize=ReleaseFast`):
    // -Dlinkage=static (default): builds `zig-out/lib/libzrun.a`
    // -Dlinkage=dynamic:          builds `zig-out/lib/libzrun.so` (or .dylib)
    // -Dlinkage=both:             builds both `.a` and `.so`
    // Strips DWARF in Release modes for compact artifacts and fast linking.
    const strip_lib = strip_release;

    const lib_step = b.step("lib", "Build precompiled libzrun (.a default, or -Dlinkage=dynamic|both) + SDK + C header");
    {
        const install_sdk = b.addInstallFile(b.path("sdk/zrun_sdk.zig"), "sdk/zrun_sdk.zig");
        lib_step.dependOn(&install_sdk.step);

        if (lib_linkage == .static or lib_linkage == .both) {
            const c_api_static_mod = b.createModule(.{
                .root_source_file = b.path("src/c_api.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
            });
            c_api_static_mod.addImport("zrun", zrun_module);
            c_api_static_mod.addImport("zinterpreter", zinterpreter_module);
            c_api_static_mod.addImport("zvalue", zvalue_module);

            const static_lib = b.addLibrary(.{
                .name = "zrun",
                .root_module = c_api_static_mod,
                .linkage = .static,
            });
            if (regex_lib_lp) |lp| {
                const merged = mergeStaticArchives(b, static_lib.getEmittedBin(), lp, "libzrun.a");
                const install_merged = b.addInstallLibFile(merged, "libzrun.a");
                const install_hdr = b.addInstallHeaderFile(b.path("include/zrun.h"), "zrun.h");
                lib_step.dependOn(&install_merged.step);
                lib_step.dependOn(&install_hdr.step);
            } else {
                static_lib.installHeader(b.path("include/zrun.h"), "zrun.h");
                const install_static = b.addInstallArtifact(static_lib, .{});
                lib_step.dependOn(&install_static.step);
            }
        }

        if (lib_linkage == .dynamic or lib_linkage == .both) {
            const c_api_dyn_mod = b.createModule(.{
                .root_source_file = b.path("src/c_api.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .link_libc = true,
            });
            c_api_dyn_mod.addImport("zrun", zrun_module);
            c_api_dyn_mod.addImport("zinterpreter", zinterpreter_module);
            c_api_dyn_mod.addImport("zvalue", zvalue_module);
            if (regex_lib_lp) |lp| c_api_dyn_mod.addObjectFile(lp);

            const shared_lib = b.addLibrary(.{
                .name = "zrun",
                .root_module = c_api_dyn_mod,
                .linkage = .dynamic,
            });
            shared_lib.installHeader(b.path("include/zrun.h"), "zrun.h");
            const install_shared = b.addInstallArtifact(shared_lib, .{});
            lib_step.dependOn(&install_shared.step);
        }
    }

    // Minimal core library (`zig build lib-core -Doptimize=ReleaseFast`):
    // Compiles `libzrun-core.a` WITHOUT yaml/toml/crypto/args/voca so external
    // C-ABI plugins (`libzyaml.a`, `libzsqlite.a`, `libzgtk4.a`, ...) can link
    // against a slim core engine.
    const lib_core_step = b.step("lib-core", "Build minimal libzrun-core (.a default, no yaml/toml/crypto/args/voca) + SDK + C header");
    const lib_voca_step = b.step("lib-voca", "Build libzvoca_plugin (.a/.so) only");
    const lib_args_step = b.step("lib-args", "Build libzargs_plugin (.a/.so) only");
    const lib_crypto_step = b.step("lib-crypto", "Build libzcrypto_plugin (.a/.so) only");
    const lib_qr_step = b.step("lib-qr", "Build libzqr_plugin (.a/.so) only");
    const lib_fetch_step = b.step("lib-fetch", "Build libzfetch_plugin (.a/.so) only");
    const lib_dom_step = b.step("lib-dom", "Build libzdom_plugin (.a/.so) only");
    const lib_kdl_step = b.step("lib-kdl", "Build libzkdl_plugin (.a/.so) only");
    const lib_md_step = b.step("lib-md", "Build libzmd_plugin (.a/.so) only");
    const lib_xml_step = b.step("lib-xml", "Build libzxml_plugin (.a/.so) only");
    const lib_shell_step = b.step("lib-shell", "Build libzshell_plugin (.a/.so) only");
    {
        const core_options = b.addOptions();
        core_options.addOption(bool, "enable_yaml", false);
        core_options.addOption(bool, "enable_toml", false);
        core_options.addOption(bool, "enable_args", false);
        core_options.addOption(bool, "enable_voca", false);
        core_options.addOption(bool, "enable_ts", enable_ts);
        core_options.addOption(bool, "enable_crypto", false);
        core_options.addOption(bool, "enable_crypto_uuid", false);
        core_options.addOption(bool, "enable_crypto_random", false);
        core_options.addOption(bool, "enable_crypto_hash", false);
        core_options.addOption(bool, "enable_crypto_hmac", false);
        core_options.addOption(bool, "enable_crypto_aead", false);
        core_options.addOption(bool, "enable_crypto_password", false);
        core_options.addOption(bool, "enable_crypto_base32", false);
        core_options.addOption(bool, "enable_crypto_totp", false);
        core_options.addOption(bool, "enable_crypto_jws", false);
        const core_options_mod = core_options.createModule();

        const core_interp_dep = b.dependency("zinterpreter", .{
            .target = target,
            .optimize = optimize,
            .@"temporal-external" = true,
            .@"json-external" = true,
            .@"yaml-external" = true,
            .@"toml-external" = true,
            .toml = false,
            .yaml = false,
            .args = false,
            .voca = false,
            .crypto = false,
            .@"crypto-uuid" = false,
            .@"crypto-random" = false,
            .@"crypto-hash" = false,
            .@"crypto-hmac" = false,
            .@"crypto-aead" = false,
            .@"crypto-password" = false,
            .@"crypto-base32" = false,
            .@"crypto-totp" = false,
            .@"crypto-jws" = false,
        });
        const core_interp_mod = core_interp_dep.module("zinterpreter");
        const temporal_builtin_abi_mod = core_interp_dep.module("temporal_builtin_abi");
        const temporal_stub_abi_mod = core_interp_dep.module("temporal_stub_abi");
        const json_stub_abi_mod = core_interp_dep.module("json_stub_abi");
        const yaml_stub_abi_mod = core_interp_dep.module("yaml_stub_abi");
        const toml_stub_abi_mod = core_interp_dep.module("toml_stub_abi");
        if (zregex_sdk_mod) |sdk_mod| {
            overrideImportGraph(b.allocator, temporal_builtin_abi_mod, "zregex", sdk_mod, &regex_visited);
        }

        const core_zrun_mod = b.createModule(.{
            .root_source_file = b.path("src/zrun.zig"),
            .target = target,
            .optimize = optimize,
        });
        core_zrun_mod.addImport("zinterpreter", core_interp_mod);
        core_zrun_mod.addImport("zvalue", zvalue_module);
        core_zrun_mod.addImport("zfunctions", core_interp_mod.import_table.get("zfunctions").?);
        core_zrun_mod.addImport("build_options", core_options_mod);
        core_zrun_mod.addImport("zargs", zargs_dep.module("zargs"));
        if (enable_ts) {
            if (b.lazyDependency("zts", .{ .target = target, .optimize = optimize })) |zts_dep| {
                core_zrun_mod.addImport("zts", zts_dep.module("zts"));
            }
        }
        if (zregex_sdk_mod) |sdk_mod| {
            overrideImportGraph(b.allocator, core_zrun_mod, "zregex", sdk_mod, &regex_visited);
        }

        const install_core_sdk = b.addInstallFile(b.path("sdk/zrun_sdk.zig"), "sdk/zrun_sdk.zig");
        lib_core_step.dependOn(&install_core_sdk.step);

        if (lib_linkage == .static or lib_linkage == .both) {
            const core_c_api_mod = b.createModule(.{
                .root_source_file = b.path("src/c_api.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
            });
            core_c_api_mod.addImport("zrun", core_zrun_mod);
            core_c_api_mod.addImport("zinterpreter", core_interp_mod);
            core_c_api_mod.addImport("zvalue", zvalue_module);

            // Keep libzrun-core.a decoupled from libzregex.a so consumers choose
            // libzregex.a (regex=true) or libzregex-stub.a (~2 KB, regex=false)
            // at link time without recompiling libzrun-core.
            const core_static = b.addLibrary(.{
                .name = "zrun-core",
                .root_module = core_c_api_mod,
                .linkage = .static,
            });
            core_static.installHeader(b.path("include/zrun.h"), "zrun.h");
            const install_core_static = b.addInstallArtifact(core_static, .{});
            lib_core_step.dependOn(&install_core_static.step);

            const stub_static = b.addLibrary(.{
                .name = "zregex-stub",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/zregex_stub_abi.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_stub_static = b.addInstallArtifact(stub_static, .{});
            lib_core_step.dependOn(&install_stub_static.step);

            const voca_plugin_static = b.addLibrary(.{
                .name = "zvoca_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/voca_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_voca_static = b.addInstallArtifact(voca_plugin_static, .{});
            lib_core_step.dependOn(&install_voca_static.step);
            lib_voca_step.dependOn(&install_voca_static.step);

            const args_plugin_static = b.addLibrary(.{
                .name = "zargs_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/args_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_args_static = b.addInstallArtifact(args_plugin_static, .{});
            lib_core_step.dependOn(&install_args_static.step);
            lib_args_step.dependOn(&install_args_static.step);

            const crypto_plugin_static = b.addLibrary(.{
                .name = "zcrypto_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/crypto_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_crypto_static = b.addInstallArtifact(crypto_plugin_static, .{});
            lib_core_step.dependOn(&install_crypto_static.step);
            lib_crypto_step.dependOn(&install_crypto_static.step);

            const qr_plugin_static = b.addLibrary(.{
                .name = "zqr_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/qr_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_qr_static = b.addInstallArtifact(qr_plugin_static, .{});
            lib_core_step.dependOn(&install_qr_static.step);
            lib_qr_step.dependOn(&install_qr_static.step);

            const fetch_plugin_static = b.addLibrary(.{
                .name = "zfetch_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/fetch_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_fetch_static = b.addInstallArtifact(fetch_plugin_static, .{});
            lib_core_step.dependOn(&install_fetch_static.step);
            lib_fetch_step.dependOn(&install_fetch_static.step);

            const dom_plugin_static = b.addLibrary(.{
                .name = "zdom_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/dom_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_dom_static = b.addInstallArtifact(dom_plugin_static, .{});
            lib_core_step.dependOn(&install_dom_static.step);
            lib_dom_step.dependOn(&install_dom_static.step);

            const kdl_plugin_static = b.addLibrary(.{
                .name = "zkdl_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/kdl_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_kdl_static = b.addInstallArtifact(kdl_plugin_static, .{});
            lib_core_step.dependOn(&install_kdl_static.step);
            lib_kdl_step.dependOn(&install_kdl_static.step);

            const md_plugin_static = b.addLibrary(.{
                .name = "zmd_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/md_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_md_static = b.addInstallArtifact(md_plugin_static, .{});
            lib_core_step.dependOn(&install_md_static.step);
            lib_md_step.dependOn(&install_md_static.step);

            const xml_plugin_static = b.addLibrary(.{
                .name = "zxml_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/xml_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_xml_static = b.addInstallArtifact(xml_plugin_static, .{});
            lib_core_step.dependOn(&install_xml_static.step);
            lib_xml_step.dependOn(&install_xml_static.step);

            const shell_plugin_static = b.addLibrary(.{
                .name = "zshell_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/shell_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                }),
                .linkage = .static,
            });
            const install_shell_static = b.addInstallArtifact(shell_plugin_static, .{});
            lib_core_step.dependOn(&install_shell_static.step);
            lib_shell_step.dependOn(&install_shell_static.step);

            const tb_static_mod = b.createModule(.{
                .root_source_file = b.path("src/ztemporal_builtin_entry.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .pic = true,
            });
            tb_static_mod.addImport("temporal_builtin_abi", temporal_builtin_abi_mod);
            const tb_static = b.addLibrary(.{
                .name = "ztemporal_builtin",
                .root_module = tb_static_mod,
                .linkage = .static,
            });
            lib_core_step.dependOn(&b.addInstallArtifact(tb_static, .{}).step);

            const ts_static_mod = b.createModule(.{
                .root_source_file = b.path("src/ztemporal_stub_entry.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .pic = true,
            });
            ts_static_mod.addImport("temporal_stub_abi", temporal_stub_abi_mod);
            const ts_static = b.addLibrary(.{
                .name = "ztemporal_stub",
                .root_module = ts_static_mod,
                .linkage = .static,
            });
            lib_core_step.dependOn(&b.addInstallArtifact(ts_static, .{}).step);

            const js_static_mod = b.createModule(.{
                .root_source_file = b.path("src/zjson_stub_entry.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .pic = true,
            });
            js_static_mod.addImport("json_stub_abi", json_stub_abi_mod);
            const js_static = b.addLibrary(.{
                .name = "zjson_stub",
                .root_module = js_static_mod,
                .linkage = .static,
            });
            lib_core_step.dependOn(&b.addInstallArtifact(js_static, .{}).step);

            const ys_static_mod = b.createModule(.{
                .root_source_file = b.path("src/zyaml_stub_entry.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .pic = true,
            });
            ys_static_mod.addImport("yaml_stub_abi", yaml_stub_abi_mod);
            const ys_static = b.addLibrary(.{
                .name = "zyaml_stub",
                .root_module = ys_static_mod,
                .linkage = .static,
            });
            lib_core_step.dependOn(&b.addInstallArtifact(ys_static, .{}).step);

            const tm_static_mod = b.createModule(.{
                .root_source_file = b.path("src/ztoml_stub_entry.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .pic = true,
            });
            tm_static_mod.addImport("toml_stub_abi", toml_stub_abi_mod);
            const tm_static = b.addLibrary(.{
                .name = "ztoml_stub",
                .root_module = tm_static_mod,
                .linkage = .static,
            });
            lib_core_step.dependOn(&b.addInstallArtifact(tm_static, .{}).step);
        }

        if (lib_linkage == .dynamic or lib_linkage == .both) {
            const core_c_api_dyn = b.createModule(.{
                .root_source_file = b.path("src/c_api.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .link_libc = true,
            });
            core_c_api_dyn.addImport("zrun", core_zrun_mod);
            core_c_api_dyn.addImport("zinterpreter", core_interp_mod);
            core_c_api_dyn.addImport("zvalue", zvalue_module);

            // Keep libzrun-core.so decoupled from libzregex.so so executables
            // link libzregex.so (regex=true) or libzregex-stub.so (regex=false).
            const core_shared = b.addLibrary(.{
                .name = "zrun-core",
                .root_module = core_c_api_dyn,
                .linkage = .dynamic,
            });
            core_shared.installHeader(b.path("include/zrun.h"), "zrun.h");
            const install_core_shared = b.addInstallArtifact(core_shared, .{});
            lib_core_step.dependOn(&install_core_shared.step);

            const stub_shared = b.addLibrary(.{
                .name = "zregex-stub",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/zregex_stub_abi.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_stub_shared = b.addInstallArtifact(stub_shared, .{});
            lib_core_step.dependOn(&install_stub_shared.step);

            const qr_plugin_shared = b.addLibrary(.{
                .name = "zqr_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/qr_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_qr_shared = b.addInstallArtifact(qr_plugin_shared, .{});
            lib_core_step.dependOn(&install_qr_shared.step);
            lib_qr_step.dependOn(&install_qr_shared.step);

            const fetch_plugin_shared = b.addLibrary(.{
                .name = "zfetch_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/fetch_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_fetch_shared = b.addInstallArtifact(fetch_plugin_shared, .{});
            lib_core_step.dependOn(&install_fetch_shared.step);
            lib_fetch_step.dependOn(&install_fetch_shared.step);

            const dom_plugin_shared = b.addLibrary(.{
                .name = "zdom_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/dom_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_dom_shared = b.addInstallArtifact(dom_plugin_shared, .{});
            lib_core_step.dependOn(&install_dom_shared.step);
            lib_dom_step.dependOn(&install_dom_shared.step);

            const kdl_plugin_shared = b.addLibrary(.{
                .name = "zkdl_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/kdl_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_kdl_shared = b.addInstallArtifact(kdl_plugin_shared, .{});
            lib_core_step.dependOn(&install_kdl_shared.step);
            lib_kdl_step.dependOn(&install_kdl_shared.step);

            const md_plugin_shared = b.addLibrary(.{
                .name = "zmd_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/md_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_md_shared = b.addInstallArtifact(md_plugin_shared, .{});
            lib_core_step.dependOn(&install_md_shared.step);
            lib_md_step.dependOn(&install_md_shared.step);

            const voca_plugin_shared = b.addLibrary(.{
                .name = "zvoca_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/voca_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_voca_shared = b.addInstallArtifact(voca_plugin_shared, .{});
            lib_core_step.dependOn(&install_voca_shared.step);
            lib_voca_step.dependOn(&install_voca_shared.step);

            const args_plugin_shared = b.addLibrary(.{
                .name = "zargs_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/args_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_args_shared = b.addInstallArtifact(args_plugin_shared, .{});
            lib_core_step.dependOn(&install_args_shared.step);
            lib_args_step.dependOn(&install_args_shared.step);

            const crypto_plugin_shared = b.addLibrary(.{
                .name = "zcrypto_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/crypto_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_crypto_shared = b.addInstallArtifact(crypto_plugin_shared, .{});
            lib_core_step.dependOn(&install_crypto_shared.step);
            lib_crypto_step.dependOn(&install_crypto_shared.step);

            const xml_plugin_shared = b.addLibrary(.{
                .name = "zxml_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/xml_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_xml_shared = b.addInstallArtifact(xml_plugin_shared, .{});
            lib_core_step.dependOn(&install_xml_shared.step);
            lib_xml_step.dependOn(&install_xml_shared.step);

            const shell_plugin_shared = b.addLibrary(.{
                .name = "zshell_plugin",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("src/shell_plugin.zig"),
                    .target = target,
                    .optimize = optimize,
                    .strip = strip_lib,
                    .pic = true,
                    .link_libc = true,
                }),
                .linkage = .dynamic,
            });
            const install_shell_shared = b.addInstallArtifact(shell_plugin_shared, .{});
            lib_core_step.dependOn(&install_shell_shared.step);
            lib_shell_step.dependOn(&install_shell_shared.step);

            const tb_shared_mod = b.createModule(.{
                .root_source_file = b.path("src/ztemporal_builtin_entry.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .pic = true,
                .link_libc = true,
            });
            tb_shared_mod.addImport("temporal_builtin_abi", temporal_builtin_abi_mod);
            const tb_shared = b.addLibrary(.{
                .name = "ztemporal_builtin",
                .root_module = tb_shared_mod,
                .linkage = .dynamic,
            });
            lib_core_step.dependOn(&b.addInstallArtifact(tb_shared, .{}).step);

            const ts_shared_mod = b.createModule(.{
                .root_source_file = b.path("src/ztemporal_stub_entry.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .pic = true,
                .link_libc = true,
            });
            ts_shared_mod.addImport("temporal_stub_abi", temporal_stub_abi_mod);
            const ts_shared = b.addLibrary(.{
                .name = "ztemporal_stub",
                .root_module = ts_shared_mod,
                .linkage = .dynamic,
            });
            lib_core_step.dependOn(&b.addInstallArtifact(ts_shared, .{}).step);

            const js_shared_mod = b.createModule(.{
                .root_source_file = b.path("src/zjson_stub_entry.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .pic = true,
                .link_libc = true,
            });
            js_shared_mod.addImport("json_stub_abi", json_stub_abi_mod);
            const js_shared = b.addLibrary(.{
                .name = "zjson_stub",
                .root_module = js_shared_mod,
                .linkage = .dynamic,
            });
            lib_core_step.dependOn(&b.addInstallArtifact(js_shared, .{}).step);

            const ys_shared_mod = b.createModule(.{
                .root_source_file = b.path("src/zyaml_stub_entry.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .pic = true,
                .link_libc = true,
            });
            ys_shared_mod.addImport("yaml_stub_abi", yaml_stub_abi_mod);
            const ys_shared = b.addLibrary(.{
                .name = "zyaml_stub",
                .root_module = ys_shared_mod,
                .linkage = .dynamic,
            });
            lib_core_step.dependOn(&b.addInstallArtifact(ys_shared, .{}).step);

            const tm_shared_mod = b.createModule(.{
                .root_source_file = b.path("src/ztoml_stub_entry.zig"),
                .target = target,
                .optimize = optimize,
                .strip = strip_lib,
                .pic = true,
                .link_libc = true,
            });
            tm_shared_mod.addImport("toml_stub_abi", toml_stub_abi_mod);
            const tm_shared = b.addLibrary(.{
                .name = "ztoml_stub",
                .root_module = tm_shared_mod,
                .linkage = .dynamic,
            });
            lib_core_step.dependOn(&b.addInstallArtifact(tm_shared, .{}).step);
        }
    }

    const test_step = b.step("test", "Run all tests");

    const test_files = [_][]const u8{
        "tests/os_test.zig",
        "tests/yaml_test.zig",
        "tests/toml_test.zig",
        "tests/crypto_test.zig",
        "tests/args_test.zig",
        "tests/voca_test.zig",
        "tests/payload_test.zig",
        "tests/compile_cmd_test.zig",
        "tests/cli_args_test.zig",
        "tests/manage_cmd_test.zig",
        "tests/sdk_cmd_test.zig",
        "tests/diagnostics_test.zig",
        "tests/ts_test.zig",
    };

    inline for (test_files) |test_file| {
        const unit_tests = b.addTest(.{
            .root_module = b.createModule(.{
                .root_source_file = b.path(test_file),
                .target = target,
                .optimize = optimize,
            }),
        });
        unit_tests.root_module.addImport("zrun", zrun_module);
        unit_tests.root_module.addImport("zinterpreter", zinterpreter_module);
        unit_tests.root_module.addImport("zvalue", zvalue_module);
        if (regex_lib_lp) |lp| unit_tests.root_module.addObjectFile(lp);
        const run_unit_tests = b.addRunArtifact(unit_tests);
        test_step.dependOn(&run_unit_tests.step);
    }

    // Plugin C-ABI v1 tests (`tests/c_api_test.zig`).
    {
        const c_api_test_mod = b.createModule(.{
            .root_source_file = b.path("src/c_api.zig"),
            .target = target,
            .optimize = optimize,
        });
        c_api_test_mod.addImport("zrun", zrun_module);
        c_api_test_mod.addImport("zinterpreter", zinterpreter_module);
        c_api_test_mod.addImport("zvalue", zvalue_module);

        const c_api_tests = b.addTest(.{
            .root_module = b.createModule(.{
                .root_source_file = b.path("tests/c_api_test.zig"),
                .target = target,
                .optimize = optimize,
            }),
        });
        const zrun_sdk_test_mod = b.createModule(.{
            .root_source_file = b.path("sdk/zrun_sdk.zig"),
            .target = target,
            .optimize = optimize,
        });
        c_api_tests.root_module.addImport("c_api", c_api_test_mod);
        c_api_tests.root_module.addImport("zrun_sdk", zrun_sdk_test_mod);
        if (regex_lib_lp) |lp| c_api_tests.root_module.addObjectFile(lp);
        const run_c_api_tests = b.addRunArtifact(c_api_tests);
        test_step.dependOn(&run_c_api_tests.step);
    }

    b.default_step = test_step;
}
