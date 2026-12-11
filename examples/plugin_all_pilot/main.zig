//! Combined pilot: slim `libzrun-core.a` + 5 external plugins over Plugin C-ABI v1
//! (libzyaml.a, libztoml.a, libzvoca.a, libzargs.a, libzcrypto.a).
const std = @import("std");
const zrun = @import("zrun_sdk");

extern fn zrun_plugin_yaml_init(engine: *zrun.Engine) callconv(.c) c_int;
extern fn zrun_plugin_toml_init(engine: *zrun.Engine) callconv(.c) c_int;
extern fn zrun_plugin_voca_init(engine: *zrun.Engine) callconv(.c) c_int;
extern fn zrun_plugin_args_init(engine: *zrun.Engine) callconv(.c) c_int;
extern fn zrun_plugin_crypto_init(engine: *zrun.Engine) callconv(.c) c_int;

pub fn main() !void {
    const engine = try zrun.Engine.init();
    defer engine.deinit();

    // 1. Core must be clean (no built-in YAML/TOML/Voca/ParseArgs/Crypto).
    try engine.eval(
        \\for (const n of ["YAML", "TOML", "Voca", "ParseArgs", "Crypto"]) {
        \\  if (typeof globalThis[n] !== "undefined") throw new Error(n + " should NOT be in libzrun-core.a");
        \\}
    );

    // 2. Register every external plugin.
    if (zrun_plugin_yaml_init(engine) != 0) return error.YamlPluginFailed;
    if (zrun_plugin_toml_init(engine) != 0) return error.TomlPluginFailed;
    if (zrun_plugin_voca_init(engine) != 0) return error.VocaPluginFailed;
    if (zrun_plugin_args_init(engine) != 0) return error.ArgsPluginFailed;
    if (zrun_plugin_crypto_init(engine) != 0) return error.CryptoPluginFailed;

    // 3. Exercise each plugin from JS.
    try engine.eval(
        \\const y = YAML.parse("app: z-run\nport: 8080\n");
        \\if (y.app !== "z-run" || y.port !== 8080) throw new Error("YAML failed");
        \\
        \\const t = TOML.parse('title = "demo"\n[server]\nport = 9000\ntags = ["a", "b"]\n');
        \\if (t.title !== "demo" || t.server.port !== 9000 || t.server.tags.length !== 2) throw new Error("TOML failed");
        \\const tOut = TOML.stringify(t);
        \\if (TOML.parse(tOut).server.port !== 9000) throw new Error("TOML roundtrip failed");
        \\
        \\if (Voca.slugify("Hola Mundo z-run!") !== "hola-mundo-z-run") throw new Error("Voca.slugify failed");
        \\if (Voca.camelCase("hello world ts") !== "helloWorldTs") throw new Error("Voca.camelCase failed");
        \\
        \\const a = ParseArgs.simple(["-v", "--port", "8080", "file.txt"], [
        \\  { short: "v", long: "verbose" },
        \\  { long: "port", kind: "value" },
        \\]);
        \\if (!a.flags.verbose || a.options.port !== "8080" || a.positionals[0] !== "file.txt") {
        \\  throw new Error("ParseArgs failed");
        \\}
        \\
        \\const sha = Crypto.hash.sha256("z-run");
        \\if (sha.length !== 64) throw new Error("Crypto.hash failed");
        \\const tok = Crypto.jws.sign('{"sub":"1"}', "secret");
        \\if (Crypto.jws.verify(tok, "secret") !== '{"sub":"1"}') throw new Error("Crypto.jws failed");
        \\if (Crypto.base32.decode(Crypto.base32.encode("hola")) !== "hola") throw new Error("Crypto.base32 failed");
        \\
        \\console.log({
        \\  yaml: y,
        \\  toml: t,
        \\  voca: Voca.slugify("Hola Mundo z-run!"),
        \\  args: a,
        \\  sha256: sha.slice(0, 16),
        \\});
        \\console.log("All 5 plugins OK over Plugin C-ABI v1");
    );
}
