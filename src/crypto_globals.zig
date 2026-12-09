//! Compatibility alias for `os.crypto` -> global `Crypto`.
//!
//! As of `z-interpreter v0.4.43`, the full `Crypto` global (`uuid`, `random`,
//! `hash`, `hmac`, `aead`, `password`, `base32`, `totp`, `jws`) is a
//! first-class native builtin inside `z-interpreter` controlled by `-Dcrypto`
//! and its 9 `-Dcrypto-*` sub-flags (forwarded from `z-run`).
//!
//! Because `z-interpreter` installs its builtins lazily on the first `run()`
//! (after `zrun.install*` runs), `os.crypto` is exposed as a getter on `os`
//! that resolves the global `Crypto` object at access time (`os.crypto === Crypto`).
//! Also binds `interp.host_io = io` so `Crypto` uses the host's `std.Io`.
const std = @import("std");
const Allocator = std.mem.Allocator;
const build_options = @import("build_options");
const zinterpreter = @import("zinterpreter");
const zvalue = @import("zvalue");
const JSValue = zvalue.JSValue;
const Interpreter = zinterpreter.Interpreter;

/// Attaches the `os.crypto` compatibility getter onto `os` and binds `interp.host_io`.
/// No-op for the `os.crypto` property when `-Dcrypto=false`. Call after `os_globals.install`.
pub fn install(interp: *Interpreter, io: std.Io) !void {
    interp.host_io = io;
    if (comptime !build_options.enable_crypto) return;

    const arena = interp.arena_state.allocator();
    const os_val = interp.global_env.get("os") orelse return error.OsGlobalMissing;

    const getter = try JSValue.newFunction(arena, .{
        .ctx = interp,
        .name = "get crypto",
        .call = getCrypto,
    });
    try os_val.asObject().value.defineAccessor("crypto", getter, null, JSValue.UNDEFINED);
}

fn getCrypto(ctx: *anyopaque, _: Allocator, _: JSValue, _: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const crypto_val = interp.global_env.get("Crypto") orelse return JSValue.UNDEFINED;
    return crypto_val.retain();
}
