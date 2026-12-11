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

pub const ZRUN_ABI_VERSION: u32 = 1;
pub const ZRunValue = u64;

pub const ZRunFinalizer = *const fn (ptr: ?*anyopaque) callconv(.c) void;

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

const ExternalEntry = struct {
    ptr: ?*anyopaque,
    tag: u32,
    finalizer: ?ZRunFinalizer,
};

pub const ZRUN_FEAT_TS: u32 = 1 << 0;
pub const ZRUN_FEAT_YAML: u32 = 1 << 1;
pub const ZRUN_FEAT_TOML: u32 = 1 << 2;
pub const ZRUN_FEAT_CRYPTO: u32 = 1 << 3;
pub const ZRUN_FEAT_ARGS: u32 = 1 << 4;
pub const ZRUN_FEAT_VOCA: u32 = 1 << 5;
pub const ZRUN_FEAT_OS: u32 = 1 << 6;
pub const ZRUN_FEAT_ALL: u32 = 0x7F;

pub const ZRunEngine = struct {
    gpa: Allocator,
    io_threaded: std.Io.Threaded,
    stdout_buf: [4096]u8,
    stderr_buf: [4096]u8,
    stdout_writer: std.Io.File.Writer,
    stderr_writer: std.Io.File.Writer,
    interp: Interpreter,
    pending_throw: bool,
    features: u32,
    features_applied: bool,
    callbacks: std.ArrayListUnmanaged(*CallbackEntry),
    externals: std.ArrayListUnmanaged(ExternalEntry),
};

pub export fn zrun_abi_version() callconv(.c) u32 {
    return ZRUN_ABI_VERSION;
}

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

fn applyFeatureMask(engine: *ZRunEngine) void {
    if (engine.features_applied) return;
    engine.features_applied = true;
    const f = engine.features;
    if ((f & (ZRUN_FEAT_YAML | ZRUN_FEAT_TOML | ZRUN_FEAT_CRYPTO | ZRUN_FEAT_ARGS | ZRUN_FEAT_VOCA)) ==
        (ZRUN_FEAT_YAML | ZRUN_FEAT_TOML | ZRUN_FEAT_CRYPTO | ZRUN_FEAT_ARGS | ZRUN_FEAT_VOCA))
    {
        return;
    }
    var buf: [256]u8 = undefined;
    var pos: usize = 0;
    const checks = .{
        .{ ZRUN_FEAT_YAML, "delete globalThis.YAML;" },
        .{ ZRUN_FEAT_TOML, "delete globalThis.TOML;" },
        .{ ZRUN_FEAT_CRYPTO, "delete globalThis.Crypto;" },
        .{ ZRUN_FEAT_ARGS, "delete globalThis.ParseArgs;" },
        .{ ZRUN_FEAT_VOCA, "delete globalThis.Voca;" },
    };
    inline for (checks) |entry| {
        if ((f & entry[0]) == 0) {
            @memcpy(buf[pos..][0..entry[1].len], entry[1]);
            pos += entry[1].len;
        }
    }
    if (pos > 0) {
        _ = engine.interp.run(buf[0..pos]) catch {};
    }
}

pub export fn zrun_create_ex(features: u32) callconv(.c) ?*ZRunEngine {
    const gpa = std.heap.smp_allocator;
    const engine = gpa.create(ZRunEngine) catch return null;
    errdefer gpa.destroy(engine);

    engine.gpa = gpa;
    engine.io_threaded = .init_single_threaded;
    const io = engine.io_threaded.io();
    engine.stdout_writer = std.Io.File.stdout().writer(io, &engine.stdout_buf);
    engine.stderr_writer = std.Io.File.stderr().writer(io, &engine.stderr_buf);
    engine.pending_throw = false;
    engine.features = features;
    engine.features_applied = false;
    engine.callbacks = .empty;
    engine.externals = .empty;

    engine.interp = Interpreter.init(gpa, &engine.stdout_writer.interface) catch return null;
    errdefer engine.interp.deinit();

    engine.interp.console_error_writer = &engine.stderr_writer.interface;
    engine.interp.console_color = std.Io.File.stdout().isTty(io) catch false;
    engine.interp.console_error_color = std.Io.File.stderr().isTty(io) catch false;

    if ((features & ZRUN_FEAT_OS) != 0) {
        zrun.install(&engine.interp, io, &.{}) catch return null;
        if ((features & ZRUN_FEAT_CRYPTO) != 0) {
            zrun.installCrypto(&engine.interp, io) catch return null;
        }
        if ((features & ZRUN_FEAT_ARGS) != 0) {
            zrun.installArgsParser(&engine.interp) catch return null;
        }
    }
    if ((features & ZRUN_FEAT_YAML) != 0) {
        zrun.installYaml(&engine.interp) catch return null;
    }
    if ((features & ZRUN_FEAT_TOML) != 0) {
        zrun.installToml(&engine.interp) catch return null;
    }

    return engine;
}

pub export fn zrun_create() callconv(.c) ?*ZRunEngine {
    return zrun_create_ex(ZRUN_FEAT_ALL);
}

pub export fn zrun_destroy(engine: *ZRunEngine) callconv(.c) void {
    const gpa = engine.gpa;
    _ = engine.stdout_writer.interface.flush() catch {};
    _ = engine.stderr_writer.interface.flush() catch {};
    for (engine.externals.items) |*ext| {
        if (ext.ptr) |p| {
            ext.ptr = null;
            if (ext.finalizer) |fin| fin(p);
        }
    }
    engine.externals.deinit(gpa);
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
    applyFeatureMask(engine);
    if (is_ts and (engine.features & ZRUN_FEAT_TS) == 0) {
        _ = engine.stderr_writer.interface.writeAll("Error: TypeScript support is disabled (features.ts = false)\n") catch {};
        _ = engine.stderr_writer.interface.flush() catch {};
        return 1;
    }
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
    applyFeatureMask(engine);
    const path = path_ptr[0..path_len];
    if ((engine.features & ZRUN_FEAT_TS) == 0 and zrun.ts_strip.isTypeScriptPath(path)) {
        _ = engine.stderr_writer.interface.writeAll("Error: TypeScript support is disabled (features.ts = false)\n") catch {};
        _ = engine.stderr_writer.interface.flush() catch {};
        return 1;
    }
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

pub export fn zrun_new_function(
    engine: *ZRunEngine,
    name_ptr: [*]const u8,
    name_len: usize,
    arity: u16,
    fn_ptr: ZRunNativeFn,
    user_ctx: ?*anyopaque,
) callconv(.c) ZRunValue {
    const gpa = engine.gpa;
    const arena = engine.interp.arena_state.allocator();
    const name = arena.dupe(u8, name_ptr[0..name_len]) catch return fromJS(JSValue.UNDEFINED);

    const entry = gpa.create(CallbackEntry) catch return fromJS(JSValue.UNDEFINED);
    entry.* = .{
        .engine = engine,
        .fn_ptr = fn_ptr,
        .user_ctx = user_ctx,
    };
    engine.callbacks.append(gpa, entry) catch {
        gpa.destroy(entry);
        return fromJS(JSValue.UNDEFINED);
    };

    const fn_val = JSValue.newFunction(arena, .{
        .ctx = entry,
        .name = name,
        .arity = arity,
        .call = nativeBridge,
    }) catch return fromJS(JSValue.UNDEFINED);
    return fromJS(fn_val);
}

pub export fn zrun_define_global(
    engine: *ZRunEngine,
    name_ptr: [*]const u8,
    name_len: usize,
    val: ZRunValue,
) callconv(.c) c_int {
    const arena = engine.interp.arena_state.allocator();
    const name = arena.dupe(u8, name_ptr[0..name_len]) catch return 1;
    engine.interp.defineGlobal(name, toJS(val)) catch return 1;
    return 0;
}

pub export fn zrun_define_fn(
    engine: *ZRunEngine,
    name_ptr: [*]const u8,
    name_len: usize,
    arity: u16,
    fn_ptr: ZRunNativeFn,
    user_ctx: ?*anyopaque,
) callconv(.c) c_int {
    const fn_val = zrun_new_function(engine, name_ptr, name_len, arity, fn_ptr, user_ctx);
    if (zrun_val_is_undefined(fn_val)) return 1;
    return zrun_define_global(engine, name_ptr, name_len, fn_val);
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

pub export fn zrun_val_is_undefined(v: ZRunValue) callconv(.c) bool {
    return switch (toJS(v).unpack()) {
        .undefined => true,
        else => false,
    };
}

pub export fn zrun_val_is_null(v: ZRunValue) callconv(.c) bool {
    return switch (toJS(v).unpack()) {
        .null => true,
        else => false,
    };
}

pub export fn zrun_val_is_object(v: ZRunValue) callconv(.c) bool {
    return switch (toJS(v).unpack()) {
        .object => true,
        else => false,
    };
}

pub export fn zrun_val_is_array(v: ZRunValue) callconv(.c) bool {
    return switch (toJS(v).unpack()) {
        .array => true,
        else => false,
    };
}

// ---------------------------------------------------------------------------
// Objects & Arrays (Plugin C-ABI v1)
// ---------------------------------------------------------------------------

pub export fn zrun_new_object(engine: *ZRunEngine) callconv(.c) ZRunValue {
    const val = engine.interp.gcNewObject() catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    return fromJS(val);
}

pub export fn zrun_set_prop(
    engine: *ZRunEngine,
    obj: ZRunValue,
    key_ptr: [*]const u8,
    key_len: usize,
    val: ZRunValue,
) callconv(.c) c_int {
    return switch (toJS(obj).unpack()) {
        .object => |box| blk: {
            const arena = engine.interp.arena_state.allocator();
            const key = arena.dupe(u8, key_ptr[0..key_len]) catch break :blk 1;
            box.value.set(key, toJS(val)) catch break :blk 1;
            break :blk 0;
        },
        else => 1,
    };
}

pub export fn zrun_get_prop(
    _: *ZRunEngine,
    obj: ZRunValue,
    key_ptr: [*]const u8,
    key_len: usize,
) callconv(.c) ZRunValue {
    return switch (toJS(obj).unpack()) {
        .object => |box| fromJS(box.value.get(key_ptr[0..key_len]) orelse JSValue.UNDEFINED),
        else => fromJS(JSValue.UNDEFINED),
    };
}

pub export fn zrun_object_keys(engine: *ZRunEngine, obj: ZRunValue) callconv(.c) ZRunValue {
    return switch (toJS(obj).unpack()) {
        .object => |box| blk: {
            const keys = box.value.keys(engine.gpa) catch break :blk fromJS(JSValue.UNDEFINED);
            defer engine.gpa.free(keys);
            const arr = engine.interp.gcNewArray() catch break :blk fromJS(JSValue.UNDEFINED);
            for (keys) |k| {
                // Skip internal private slots (\x00...)
                if (k.len > 0 and k[0] == 0) continue;
                const s = engine.interp.gcNewString(k) catch break :blk fromJS(JSValue.UNDEFINED);
                _ = arr.asArray().value.push(s) catch break :blk fromJS(JSValue.UNDEFINED);
            }
            break :blk fromJS(arr);
        },
        else => fromJS(JSValue.UNDEFINED),
    };
}

pub export fn zrun_new_array(engine: *ZRunEngine) callconv(.c) ZRunValue {
    const val = engine.interp.gcNewArray() catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    return fromJS(val);
}

pub export fn zrun_array_len(arr: ZRunValue) callconv(.c) usize {
    return switch (toJS(arr).unpack()) {
        .array => |box| box.value.toSlice().len,
        else => 0,
    };
}

pub export fn zrun_array_get(arr: ZRunValue, index: usize) callconv(.c) ZRunValue {
    return switch (toJS(arr).unpack()) {
        .array => |box| blk: {
            const items = box.value.toSlice();
            if (index >= items.len) break :blk fromJS(JSValue.UNDEFINED);
            break :blk fromJS(items[index]);
        },
        else => fromJS(JSValue.UNDEFINED),
    };
}

pub export fn zrun_array_push(_: *ZRunEngine, arr: ZRunValue, val: ZRunValue) callconv(.c) c_int {
    return switch (toJS(arr).unpack()) {
        .array => |box| blk: {
            _ = box.value.push(toJS(val)) catch break :blk 1;
            break :blk 0;
        },
        else => 1,
    };
}

// ---------------------------------------------------------------------------
// Opaque External Native Handles (sqlite3*, CURL*, GtkWidget*, PGconn*, ...)
// ---------------------------------------------------------------------------

const ext_id_slot = "\x00zrun_ext_id";
const ext_tag_slot = "\x00zrun_ext_tag";

pub export fn zrun_new_external(
    engine: *ZRunEngine,
    ptr: ?*anyopaque,
    type_tag: u32,
    finalizer: ?ZRunFinalizer,
) callconv(.c) ZRunValue {
    const id = engine.externals.items.len;
    engine.externals.append(engine.gpa, .{
        .ptr = ptr,
        .tag = type_tag,
        .finalizer = finalizer,
    }) catch return fromJS(JSValue.UNDEFINED);

    const obj = engine.interp.gcNewObject() catch return fromJS(JSValue.UNDEFINED);
    obj.asObject().value.set(ext_id_slot, JSValue.fromNumber(@floatFromInt(id))) catch return fromJS(JSValue.UNDEFINED);
    obj.asObject().value.set(ext_tag_slot, JSValue.fromNumber(@floatFromInt(type_tag))) catch return fromJS(JSValue.UNDEFINED);
    return fromJS(obj);
}

fn lookupExternalEntry(engine: *ZRunEngine, val: ZRunValue, type_tag: u32) ?*ExternalEntry {
    return switch (toJS(val).unpack()) {
        .object => |box| blk: {
            const id_val = box.value.get(ext_id_slot) orelse break :blk null;
            const tag_val = box.value.get(ext_tag_slot) orelse break :blk null;
            if (!id_val.isNumber() or !tag_val.isNumber()) break :blk null;
            const tag_f = tag_val.asNumber();
            const id_f = id_val.asNumber();
            if (tag_f < 0 or id_f < 0) break :blk null;
            const stored_tag: u32 = @intFromFloat(tag_f);
            if (stored_tag != type_tag) break :blk null;
            const id: usize = @intFromFloat(id_f);
            if (id >= engine.externals.items.len) break :blk null;
            const entry = &engine.externals.items[id];
            if (entry.tag != type_tag) break :blk null;
            break :blk entry;
        },
        else => null,
    };
}

pub export fn zrun_get_external(engine: *ZRunEngine, val: ZRunValue, type_tag: u32) callconv(.c) ?*anyopaque {
    const entry = lookupExternalEntry(engine, val, type_tag) orelse return null;
    return entry.ptr;
}

pub export fn zrun_free_external(engine: *ZRunEngine, val: ZRunValue, type_tag: u32) callconv(.c) void {
    const entry = lookupExternalEntry(engine, val, type_tag) orelse return;
    if (entry.ptr) |p| {
        entry.ptr = null;
        if (entry.finalizer) |fin| fin(p);
    }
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
