//! Compatibility shim for `os.argsParser.simple`.
//!
//! As of `z-interpreter v0.4.27`, the full `ParseArgs` global (supporting all
//! 4 tiers of `z-args`: Simple, Builder, Schema/Declarative, and Commands) is
//! a first-class native builtin inside `z-interpreter` controlled by
//! `-Dargs=true` (passed through from `z-run`'s own `-Dargs` option, default
//! `true`).
//!
//! Because `z-interpreter` installs its builtins lazily on the first `run()`
//! (after `zrun.install*` runs), `os.argsParser.simple` forwards directly to
//! `ParseArgs.simple` at call time -- keeping existing scripts 100% compatible
//! with zero duplicated parsing glue. Call `install` after `os_globals.install`.
const std = @import("std");
const Allocator = std.mem.Allocator;
const build_options = @import("build_options");
const zinterpreter = @import("zinterpreter");
const zvalue = @import("zvalue");
const JSValue = zvalue.JSValue;
const Interpreter = zinterpreter.Interpreter;

/// A no-op when `-Dargs=false`.
pub fn install(interp: *Interpreter) !void {
    if (comptime !build_options.enable_args) return;

    const arena = interp.arena_state.allocator();
    const os_val = interp.global_env.get("os") orelse return error.OsGlobalMissing;

    var args_parser_obj = try JSValue.newObject(arena);
    try args_parser_obj.asObject().value.set("simple", try JSValue.newFunction(arena, .{
        .ctx = interp,
        .name = "simple",
        .call = forwardSimple,
    }));
    try os_val.asObject().value.set("argsParser", args_parser_obj);
}

fn forwardSimple(ctx: *anyopaque, _: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const pa_val = interp.global_env.get("ParseArgs") orelse {
        return interp.throwError(.reference_error, "ParseArgs is not defined", .{});
    };
    const simple_fn = try interp.getProperty(pa_val, "simple");
    defer simple_fn.deinit();
    return interp.callValue(simple_fn, pa_val, args, "simple");
}
