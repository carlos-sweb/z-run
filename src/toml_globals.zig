//! Compatibility shim for `zrun.installToml`.
//!
//! As of `z-interpreter v0.4.25`, the `TOML` global (`TOML.parse` /
//! `TOML.stringify`) is a first-class native builtin inside `z-interpreter`
//! controlled by `-Dtoml=true` (passed through from `z-run`'s own `-Dtoml`
//! option, default `true`). `Interpreter` installs `TOML` automatically during
//! `setupGlobals`, so this function is retained as a no-op for API
//! compatibility with existing callers.

const zinterpreter = @import("zinterpreter");
const Interpreter = zinterpreter.Interpreter;

/// Retained as a compatibility no-op: `z-interpreter` installs `TOML`
/// natively when compiled with `-Dtoml=true`.
pub fn install(_: *Interpreter) !void {}
