//! C-ABI static library boundary for `libzrun.a`.
//!
//! Exposes `z-run` + `z-interpreter` behind ~22 `export fn` symbols so
//! downstream Zig (via `sdk/zrun_sdk.zig`), C, C++, or Rust projects can link
//! a precompiled `libzrun.a` in < 1 second without re-compiling the JS engine.
//!
//! `ZRunValue` is literally `JSValue.bits` (`u64` NaN-box, 0 marshaling).
const std = @import("std");
const Allocator = std.mem.Allocator;
const zinterpreter = @import("zinterpreter");
const zvalue = @import("zvalue");
const zrun = @import("zrun");
const Interpreter = zinterpreter.Interpreter;
const JSValue = zvalue.JSValue;

pub const ZRunValue = u64;

pub const ZRunNativeFn = *const fn (
    engine: *ZRunEngine,
    user_ctx: ?*anyopaque,
    this_val: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue;

const CallbackEntry = struct {
    engine: *ZRunEngine,
    fn_ptr: ZRunNativeFn,
    user_ctx: ?*anyopaque,
};

pub const ZRunEngine = struct {
    gpa: Allocator,
    io_threaded: std.Io.Threaded,
    stdout_buf: [4096]u8,
    stderr_buf: [4096]u8,
    stdout_writer: std.Io.File.Writer,
    stderr_writer: std.Io.File.Writer,
    interp: Interpreter,
    pending_throw: bool,
    callbacks: std.ArrayListUnmanaged(*CallbackEntry),
};

inline fn toJS(v: ZRunValue) JSValue {
    return .{ .bits = v };
}

inline fn fromJS(v: JSValue) ZRunValue {
    return v.bits;
}

fn nativeBridge(
    ctx: *anyopaque,
    _: Allocator,
    this_value: JSValue,
    args: []const JSValue,
) anyerror!JSValue {
    const entry: *CallbackEntry = @ptrCast(@alignCast(ctx));
    const engine = entry.engine;
    engine.pending_throw = false;

    comptime {
        std.debug.assert(@sizeOf(JSValue) == @sizeOf(ZRunValue));
        std.debug.assert(@alignOf(JSValue) == @alignOf(ZRunValue));
    }
    const raw_args: [*]const ZRunValue = @ptrCast(args.ptr);
    const ret = entry.fn_ptr(engine, entry.user_ctx, fromJS(this_value), raw_args, args.len);

    if (engine.pending_throw) {
        engine.pending_throw = false;
        return error.JsThrow;
    }
    return toJS(ret);
}

// ---------------------------------------------------------------------------
// Lifecycle
// ---------------------------------------------------------------------------

pub export fn zrun_create() callconv(.c) ?*ZRunEngine {
    const gpa = std.heap.smp_allocator;
    const engine = gpa.create(ZRunEngine) catch return null;
    errdefer gpa.destroy(engine);

    engine.gpa = gpa;
    engine.io_threaded = .init_single_threaded;
    const io = engine.io_threaded.io();
    engine.stdout_writer = std.Io.File.stdout().writer(io, &engine.stdout_buf);
    engine.stderr_writer = std.Io.File.stderr().writer(io, &engine.stderr_buf);
    engine.pending_throw = false;
    engine.callbacks = .empty;

    engine.interp = Interpreter.init(gpa, &engine.stdout_writer.interface) catch return null;
    errdefer engine.interp.deinit();

    engine.interp.console_error_writer = &engine.stderr_writer.interface;
    engine.interp.console_color = std.Io.File.stdout().isTty(io) catch false;
    engine.interp.console_error_color = std.Io.File.stderr().isTty(io) catch false;

    zrun.install(&engine.interp, io, &.{}) catch return null;
    zrun.installYaml(&engine.interp) catch return null;
    zrun.installToml(&engine.interp) catch return null;
    zrun.installCrypto(&engine.interp, io) catch return null;
    zrun.installArgsParser(&engine.interp) catch return null;

    return engine;
}

pub export fn zrun_destroy(engine: *ZRunEngine) callconv(.c) void {
    const gpa = engine.gpa;
    _ = engine.stdout_writer.interface.flush() catch {};
    _ = engine.stderr_writer.interface.flush() catch {};
    engine.interp.deinit();
    for (engine.callbacks.items) |entry| gpa.destroy(entry);
    engine.callbacks.deinit(gpa);
    gpa.destroy(engine);
}

pub export fn zrun_eval(
    engine: *ZRunEngine,
    code_ptr: [*]const u8,
    code_len: usize,
    is_ts: bool,
) callconv(.c) c_int {
    const raw = code_ptr[0..code_len];
    const arena = engine.interp.arena_state.allocator();
    const source = if (is_ts) blk: {
        var diag: zrun.ts_strip.Diagnostic = .{};
        break :blk zrun.ts_strip.maybeStripWithOptions(arena, "<eval>", raw, .{ .force_ts = true }, &diag) catch |err| {
            _ = engine.stdout_writer.interface.flush() catch {};
            _ = zrun.ts_strip.printError(&engine.stderr_writer.interface, "<eval>", err, diag) catch {};
            _ = engine.stderr_writer.interface.flush() catch {};
            return 1;
        };
    } else raw;

    _ = engine.interp.run(source) catch |err| {
        _ = engine.stdout_writer.interface.flush() catch {};
        _ = zrun.printFailure(arena, &engine.stderr_writer.interface, err, engine.interp.pending_exception) catch {};
        _ = engine.stderr_writer.interface.flush() catch {};
        return 1;
    };

    _ = engine.stdout_writer.interface.flush() catch {};
    _ = engine.stderr_writer.interface.flush() catch {};
    return 0;
}

pub export fn zrun_eval_file(
    engine: *ZRunEngine,
    path_ptr: [*]const u8,
    path_len: usize,
) callconv(.c) c_int {
    const path = path_ptr[0..path_len];
    const io = engine.io_threaded.io();
    const arena = engine.interp.arena_state.allocator();

    var loader_ctx = zrun.LoaderCtx{ .io = io };
    engine.interp.setModuleLoader(zrun.loader(&loader_ctx));

    _ = engine.interp.runModule(path) catch |err| {
        _ = engine.stdout_writer.interface.flush() catch {};
        _ = zrun.printFailure(arena, &engine.stderr_writer.interface, err, engine.interp.pending_exception) catch {};
        _ = engine.stderr_writer.interface.flush() catch {};
        return 1;
    };

    _ = engine.stdout_writer.interface.flush() catch {};
    _ = engine.stderr_writer.interface.flush() catch {};
    return 0;
}

// ---------------------------------------------------------------------------
// Native function registration
// ---------------------------------------------------------------------------

pub export fn zrun_define_fn(
    engine: *ZRunEngine,
    name_ptr: [*]const u8,
    name_len: usize,
    arity: u16,
    fn_ptr: ZRunNativeFn,
    user_ctx: ?*anyopaque,
) callconv(.c) c_int {
    const gpa = engine.gpa;
    const arena = engine.interp.arena_state.allocator();
    const name = arena.dupe(u8, name_ptr[0..name_len]) catch return 1;

    const entry = gpa.create(CallbackEntry) catch return 1;
    entry.* = .{
        .engine = engine,
        .fn_ptr = fn_ptr,
        .user_ctx = user_ctx,
    };
    engine.callbacks.append(gpa, entry) catch {
        gpa.destroy(entry);
        return 1;
    };

    const fn_val = JSValue.newFunction(arena, .{
        .ctx = entry,
        .name = name,
        .arity = arity,
        .call = nativeBridge,
    }) catch return 1;

    engine.interp.defineGlobal(name, fn_val) catch return 1;
    return 0;
}

// ---------------------------------------------------------------------------
// Immediate JSValue helpers
// ---------------------------------------------------------------------------

pub export fn zrun_val_undefined() callconv(.c) ZRunValue {
    return fromJS(JSValue.UNDEFINED);
}

pub export fn zrun_val_null() callconv(.c) ZRunValue {
    return fromJS(JSValue.NULL);
}

pub export fn zrun_val_bool(b: bool) callconv(.c) ZRunValue {
    return fromJS(JSValue.fromBool(b));
}

pub export fn zrun_val_number(n: f64) callconv(.c) ZRunValue {
    return fromJS(JSValue.fromNumber(n));
}

pub export fn zrun_val_is_number(v: ZRunValue) callconv(.c) bool {
    return toJS(v).isNumber();
}

pub export fn zrun_val_as_number(v: ZRunValue) callconv(.c) f64 {
    return toJS(v).asNumber();
}

pub export fn zrun_val_is_bool(v: ZRunValue) callconv(.c) bool {
    return switch (toJS(v).unpack()) {
        .boolean => true,
        else => false,
    };
}

pub export fn zrun_val_as_bool(v: ZRunValue) callconv(.c) bool {
    return switch (toJS(v).unpack()) {
        .boolean => |b| b,
        else => false,
    };
}

pub export fn zrun_val_is_string(v: ZRunValue) callconv(.c) bool {
    return toJS(v).isString();
}

// ---------------------------------------------------------------------------
// Strings & Zero-Copy Uint8Array buffers (GC-safe)
// ---------------------------------------------------------------------------

pub export fn zrun_string_slice(v: ZRunValue, out_len: *usize) callconv(.c) ?[*]const u8 {
    const js = toJS(v);
    if (!js.isString()) return null;
    const data = js.asString().value.data;
    out_len.* = data.len;
    return data.ptr;
}

pub export fn zrun_new_string(engine: *ZRunEngine, ptr: [*]const u8, len: usize) callconv(.c) ZRunValue {
    const val = engine.interp.gcNewString(ptr[0..len]) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    return fromJS(val);
}

pub export fn zrun_uint8array_slice(
    engine: *ZRunEngine,
    v: ZRunValue,
    out_len: *usize,
) callconv(.c) ?[*]u8 {
    return switch (toJS(v).unpack()) {
        .typed_array => |box| blk: {
            const ta = &box.value;
            if (ta.kind != .u8 and ta.kind != .u8_clamped) {
                _ = zrun_throw_type_error(engine, "expected Uint8Array", 19);
                break :blk null;
            }
            const buf = &ta.owner.asArrayBuffer().value;
            if (buf.isDetached()) {
                _ = zrun_throw_type_error(engine, "TypedArray buffer is detached", 29);
                break :blk null;
            }
            if (ta.isOutOfBounds()) {
                _ = zrun_throw_type_error(engine, "TypedArray view is out of bounds", 32);
                break :blk null;
            }
            const slice = buf.bytes[ta.byte_offset..][0..ta.byteLength()];
            out_len.* = slice.len;
            break :blk slice.ptr;
        },
        else => blk: {
            _ = zrun_throw_type_error(engine, "expected Uint8Array", 19);
            break :blk null;
        },
    };
}

/// Allocates a GC-tracked ArrayBuffer + Uint8Array of `len` bytes and writes
/// the raw mutable byte pointer to `out_ptr` for zero-copy filling.
pub export fn zrun_new_uint8array(
    engine: *ZRunEngine,
    len: usize,
    out_ptr: *?[*]u8,
) callconv(.c) ZRunValue {
    const buf_val = engine.interp.gcNewArrayBuffer(len) catch {
        out_ptr.* = null;
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    errdefer buf_val.deinit();
    const bytes = buf_val.asArrayBuffer().value.bytes;
    const ta_val = engine.interp.gcNewTypedArray(buf_val, 0, len, .u8) catch {
        out_ptr.* = null;
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    out_ptr.* = bytes.ptr;
    return fromJS(ta_val);
}

// ---------------------------------------------------------------------------
// Catchable JS Exceptions
// ---------------------------------------------------------------------------

fn throwKind(engine: *ZRunEngine, kind: zvalue.ErrorKind, ptr: [*]const u8, len: usize) ZRunValue {
    _ = engine.interp.throwError(kind, "{s}", .{ptr[0..len]}) catch {};
    engine.pending_throw = true;
    return fromJS(JSValue.UNDEFINED);
}

pub export fn zrun_throw_type_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue {
    return throwKind(engine, .type_error, msg_ptr, msg_len);
}

pub export fn zrun_throw_range_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue {
    return throwKind(engine, .range_error, msg_ptr, msg_len);
}

pub export fn zrun_throw_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue {
    return throwKind(engine, .generic, msg_ptr, msg_len);
}
