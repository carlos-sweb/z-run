//! Pilot demo: links slim `libzrun-core.a` (no YAML/TOML/Crypto/Voca/Args)
//! together with the standalone external plugin `libzyaml.a` over Plugin C-ABI v1.
const std = @import("std");
const zrun = @import("zrun_sdk");

extern fn zrun_plugin_yaml_init(engine: *zrun.Engine) callconv(.c) c_int;

pub fn main() !void {
    const engine = try zrun.Engine.init();
    defer engine.deinit();

    // 1. Confirm YAML is NOT baked into libzrun-core.a before loading the plugin:
    try engine.eval(
        \\if (typeof YAML !== "undefined") throw new Error("YAML should NOT be in libzrun-core.a!");
        \\if (typeof TOML !== "undefined") throw new Error("TOML should NOT be in libzrun-core.a!");
    );

    // 2. Register external plugin `libzyaml.a`:
    if (zrun_plugin_yaml_init(engine) != 0) return error.PluginInitFailed;

    // 3. Use full SIMD YAML.parse / YAML.parseAll / YAML.stringify / YAML.validate from JS:
    try engine.eval(
        \\const cfg = YAML.parse("app: z-run\nport: 8080\ntags:\n  - zig\n  - plugin\n");
        \\if (cfg.app !== "z-run" || cfg.port !== 8080 || cfg.tags.length !== 2) {
        \\  throw new Error("YAML.parse failed");
        \\}
        \\const docs = YAML.parseAll("---\na: 1\n---\nb: 2\n");
        \\if (docs.length !== 2 || docs[0].a !== 1 || docs[1].b !== 2) {
        \\  throw new Error("YAML.parseAll failed");
        \\}
        \\if (!YAML.validate("ok: true\n")) throw new Error("YAML.validate failed");
        \\const out = YAML.stringify(cfg);
        \\console.log({ plugin: "libzyaml.a", parsed: cfg, docsCount: docs.length });
        \\console.log(out.trim());
    );
}
