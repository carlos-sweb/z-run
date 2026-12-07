//! Compatibility shim for `zrun.installYaml`.
//!
//! As of `z-interpreter v0.4.26`, the `YAML` global (`YAML.parse` /
//! `YAML.parseAll` / `YAML.stringify`) is a first-class native builtin inside
//! `z-interpreter` controlled by `-Dyaml=true` (passed through from `z-run`'s
//! own `-Dyaml` option, default `true`). `Interpreter` installs `YAML`
//! automatically during `setupGlobals`, so this function is retained as a no-op
//! for API compatibility with existing callers.

const zinterpreter = @import("zinterpreter");
const Interpreter = zinterpreter.Interpreter;

/// Retained as a compatibility no-op: `z-interpreter` installs `YAML`
/// natively when compiled with `-Dyaml=true`.
pub fn install(_: *Interpreter) !void {}
