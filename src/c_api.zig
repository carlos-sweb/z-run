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

pub const ZRUN_EVAL_TS: u32 = 1 << 0;
pub const ZRUN_EVAL_PRINT: u32 = 1 << 1;
pub const ZRUN_EVAL_TS_STRIP_ONLY: u32 = 1 << 2;

pub const ZRUN_FILE_FORCE_MODULE: u32 = 1 << 0;
pub const ZRUN_FILE_FORCE_SCRIPT: u32 = 1 << 1;
pub const ZRUN_FILE_FORCE_TS: u32 = 1 << 2;
pub const ZRUN_FILE_TS_STRIP_ONLY: u32 = 1 << 3;

const max_script_bytes: std.Io.Limit = .limited(64 * 1024 * 1024);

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
    force_ts: bool,
    ts_strip_only: bool,
    callbacks: std.ArrayListUnmanaged(*CallbackEntry),
    externals: std.ArrayListUnmanaged(ExternalEntry),
    vfs: zrun.EmbedVfs,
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
    return toJS(ret).retain();
}

// ---------------------------------------------------------------------------
// Lifecycle
// ---------------------------------------------------------------------------

fn applyFeatureMask(engine: *ZRunEngine) void {
    if (engine.features_applied) return;
    engine.features_applied = true;
    const f = engine.features;
    var buf: [256]u8 = undefined;
    var pos: usize = 0;
    const bo = zrun.build_options;
    const checks = .{
        .{ bo.enable_yaml, ZRUN_FEAT_YAML, "delete globalThis.YAML;" },
        .{ bo.enable_toml, ZRUN_FEAT_TOML, "delete globalThis.TOML;" },
        .{ bo.enable_crypto, ZRUN_FEAT_CRYPTO, "delete globalThis.Crypto;" },
        .{ bo.enable_args, ZRUN_FEAT_ARGS, "delete globalThis.ParseArgs;" },
        .{ bo.enable_voca, ZRUN_FEAT_VOCA, "delete globalThis.Voca;" },
    };
    inline for (checks) |entry| {
        if (comptime entry[0]) {
            if ((f & entry[1]) == 0) {
                @memcpy(buf[pos..][0..entry[2].len], entry[2]);
                pos += entry[2].len;
            }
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
    engine.force_ts = false;
    engine.ts_strip_only = false;
    engine.callbacks = .empty;
    engine.externals = .empty;
    engine.vfs = .empty;
    errdefer engine.vfs.deinit(gpa);

    engine.interp = Interpreter.init(gpa, &engine.stdout_writer.interface) catch return null;
    errdefer engine.interp.deinit();

    engine.interp.console_error_writer = &engine.stderr_writer.interface;
    engine.interp.console_color = std.Io.File.stdout().isTty(io) catch false;
    engine.interp.console_error_color = std.Io.File.stderr().isTty(io) catch false;

    if ((features & ZRUN_FEAT_OS) != 0) {
        zrun.installWithVfs(&engine.interp, io, &.{}, &engine.vfs) catch return null;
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
    engine.vfs.deinit(gpa);
    engine.interp.deinit();
    for (engine.callbacks.items) |entry| gpa.destroy(entry);
    engine.callbacks.deinit(gpa);
    gpa.destroy(engine);
}

pub export fn zrun_set_script_args(
    engine: *ZRunEngine,
    argv_ptrs: ?[*]const [*]const u8,
    argv_lens: ?[*]const usize,
    argc: usize,
) callconv(.c) c_int {
    const os_val = engine.interp.global_env.get("os") orelse return 0;
    const arena = engine.interp.arena_state.allocator();
    var args_arr = JSValue.newArray(arena) catch return 1;
    if (argc > 0) {
        const ptrs = argv_ptrs orelse return 1;
        const lens = argv_lens orelse return 1;
        for (0..argc) |i| {
            const s = JSValue.newString(arena, ptrs[i][0..lens[i]]) catch return 1;
            _ = args_arr.asArray().value.push(s) catch return 1;
        }
    }
    os_val.asObject().value.set("args", args_arr) catch return 1;
    return 0;
}

pub export fn zrun_set_engine_mode(engine: *ZRunEngine, mode: u8) callconv(.c) void {
    // 0 = bytecode (default), 1 = ast/tree
    engine.interp.compile_options.use_bytecode_vm = (mode == 0);
}

pub export fn zrun_set_disasm(engine: *ZRunEngine, enabled: bool) callconv(.c) void {
    engine.interp.compile_options.disasm = enabled;
}

pub export fn zrun_set_console_colors(engine: *ZRunEngine, stdout_color: bool, stderr_color: bool) callconv(.c) void {
    engine.interp.console_color = stdout_color;
    engine.interp.console_error_color = stderr_color;
}

pub export fn zrun_set_ts_options(engine: *ZRunEngine, force_ts: bool, strip_only: bool) callconv(.c) void {
    engine.force_ts = force_ts;
    engine.ts_strip_only = strip_only;
}

/// Registers an embedded static byte slice (e.g. from Zig `@embedFile`) in the
/// engine's in-memory VFS under `key` (local project-relative path or HTTP(S) URL).
/// `data_ptr` must outlive the engine (`.rodata` static lifetime).
pub export fn zrun_register_embedded(
    engine: *ZRunEngine,
    key_ptr: ?[*]const u8,
    key_len: usize,
    data_ptr: ?[*]const u8,
    data_len: usize,
    final_url_ptr: ?[*]const u8,
    final_url_len: usize,
) callconv(.c) c_int {
    if (key_len == 0 or key_ptr == null) return 1;
    if (data_len > 0 and data_ptr == null) return 1;
    if (final_url_len > 0 and final_url_ptr == null) return 1;

    const key = key_ptr.?[0..key_len];
    const data: []const u8 = if (data_len == 0) &.{} else data_ptr.?[0..data_len];
    const final_url: ?[]const u8 = if (final_url_len == 0) null else final_url_ptr.?[0..final_url_len];

    engine.vfs.put(engine.gpa, key, data, final_url) catch return 1;
    return 0;
}

pub export fn zrun_eval_preload(
    engine: *ZRunEngine,
    path_ptr: [*]const u8,
    path_len: usize,
) callconv(.c) c_int {
    applyFeatureMask(engine);
    const path = path_ptr[0..path_len];
    const io = engine.io_threaded.io();
    const arena = engine.interp.arena_state.allocator();
    const raw_preload = std.Io.Dir.cwd().readFileAlloc(io, path, arena, max_script_bytes) catch |err| {
        _ = engine.stderr_writer.interface.print("z-run: {t}: cannot open preload '{s}'\n", .{ err, path }) catch {};
        _ = engine.stderr_writer.interface.flush() catch {};
        return 1;
    };
    var ts_diag: zrun.ts_strip.Diagnostic = .{};
    const preload_src = zrun.ts_strip.maybeStripWithOptions(arena, path, raw_preload, .{
        .force_ts = engine.force_ts,
        .strip_only = engine.ts_strip_only,
    }, &ts_diag) catch |err| {
        _ = zrun.ts_strip.printError(&engine.stderr_writer.interface, path, err, ts_diag) catch {};
        _ = engine.stderr_writer.interface.flush() catch {};
        return 1;
    };
    _ = engine.interp.runPreload(preload_src) catch |err| {
        _ = engine.stdout_writer.interface.flush() catch {};
        _ = zrun.printFailure(arena, &engine.stderr_writer.interface, err, engine.interp.pending_exception) catch {};
        _ = engine.stderr_writer.interface.flush() catch {};
        return 1;
    };
    return 0;
}

pub export fn zrun_eval_ex(
    engine: *ZRunEngine,
    code_ptr: [*]const u8,
    code_len: usize,
    flags: u32,
) callconv(.c) c_int {
    applyFeatureMask(engine);
    const is_ts = (flags & ZRUN_EVAL_TS) != 0 or engine.force_ts;
    const print_result = (flags & ZRUN_EVAL_PRINT) != 0;
    const strip_only = (flags & ZRUN_EVAL_TS_STRIP_ONLY) != 0 or engine.ts_strip_only;
    if (is_ts and (engine.features & ZRUN_FEAT_TS) == 0) {
        _ = engine.stderr_writer.interface.writeAll("Error: TypeScript support is disabled (features.ts = false)\n") catch {};
        _ = engine.stderr_writer.interface.flush() catch {};
        return 1;
    }
    const raw = code_ptr[0..code_len];
    const arena = engine.interp.arena_state.allocator();
    const source = if (is_ts) blk: {
        var diag: zrun.ts_strip.Diagnostic = .{};
        break :blk zrun.ts_strip.maybeStripWithOptions(arena, "<eval>", raw, .{
            .force_ts = true,
            .strip_only = strip_only,
        }, &diag) catch |err| {
            _ = engine.stdout_writer.interface.flush() catch {};
            _ = zrun.ts_strip.printError(&engine.stderr_writer.interface, "<eval>", err, diag) catch {};
            _ = engine.stderr_writer.interface.flush() catch {};
            return 1;
        };
    } else raw;

    const result = zrun.evalSource(&engine.interp, source) catch |err| {
        _ = engine.stdout_writer.interface.flush() catch {};
        _ = zrun.printFailure(arena, &engine.stderr_writer.interface, err, engine.interp.pending_exception) catch {};
        _ = engine.stderr_writer.interface.flush() catch {};
        return 1;
    };

    if (print_result and !result.isUndefined()) {
        var buf: std.ArrayList(u8) = .empty;
        defer buf.deinit(arena);
        zinterpreter.inspect.inspectWithOptions(arena, &buf, result, .{
            .colors = engine.interp.console_color,
            .quote_top_strings = true,
        }) catch {};
        _ = engine.stdout_writer.interface.writeAll(buf.items) catch {};
        _ = engine.stdout_writer.interface.writeAll("\n") catch {};
    }

    _ = engine.stdout_writer.interface.flush() catch {};
    _ = engine.stderr_writer.interface.flush() catch {};
    return 0;
}

pub export fn zrun_eval(
    engine: *ZRunEngine,
    code_ptr: [*]const u8,
    code_len: usize,
    is_ts: bool,
) callconv(.c) c_int {
    return zrun_eval_ex(engine, code_ptr, code_len, if (is_ts) ZRUN_EVAL_TS else 0);
}

pub export fn zrun_eval_file_ex(
    engine: *ZRunEngine,
    path_ptr: [*]const u8,
    path_len: usize,
    flags: u32,
) callconv(.c) c_int {
    applyFeatureMask(engine);
    const path = path_ptr[0..path_len];
    const force_module = (flags & ZRUN_FILE_FORCE_MODULE) != 0;
    const force_script = (flags & ZRUN_FILE_FORCE_SCRIPT) != 0;
    const force_ts = (flags & ZRUN_FILE_FORCE_TS) != 0 or engine.force_ts;
    const strip_only = (flags & ZRUN_FILE_TS_STRIP_ONLY) != 0 or engine.ts_strip_only;

    if ((engine.features & ZRUN_FEAT_TS) == 0 and (force_ts or zrun.ts_strip.isTypeScriptPath(path))) {
        _ = engine.stderr_writer.interface.writeAll("Error: TypeScript support is disabled (features.ts = false)\n") catch {};
        _ = engine.stderr_writer.interface.flush() catch {};
        return 1;
    }
    const io = engine.io_threaded.io();
    const arena = engine.interp.arena_state.allocator();

    const script_source = if (engine.vfs.get(path)) |entry|
        entry.bytes
    else
        std.Io.Dir.cwd().readFileAlloc(io, path, arena, max_script_bytes) catch |err| {
            _ = engine.stderr_writer.interface.print("z-run: {t}: cannot open '{s}'\n", .{ err, path }) catch {};
            _ = engine.stderr_writer.interface.flush() catch {};
            return 1;
        };

    var loader_ctx = zrun.LoaderCtx{
        .io = io,
        .force_ts = force_ts,
        .ts_strip_only = strip_only,
        .vfs = &engine.vfs,
    };
    engine.interp.setModuleLoader(zrun.loader(&loader_ctx));

    const exec_res = if (force_module)
        engine.interp.runModuleStrict(path)
    else if (force_script) blk: {
        var ts_diag: zrun.ts_strip.Diagnostic = .{};
        const stripped = zrun.ts_strip.maybeStripWithOptions(arena, path, script_source, .{
            .force_ts = force_ts,
            .strip_only = strip_only,
        }, &ts_diag) catch |err| {
            _ = zrun.ts_strip.printError(&engine.stderr_writer.interface, path, err, ts_diag) catch {};
            _ = engine.stderr_writer.interface.flush() catch {};
            return 1;
        };
        break :blk engine.interp.runScriptFile(path, stripped);
    } else zrun.runFileAuto(&engine.interp, path, script_source);

    _ = exec_res catch |err| {
        _ = engine.stdout_writer.interface.flush() catch {};
        if (loader_ctx.last_ts_path) |ts_path| {
            if (loader_ctx.last_ts_err) |ts_err| {
                _ = zrun.ts_strip.printError(&engine.stderr_writer.interface, ts_path, ts_err, loader_ctx.last_ts_diag) catch {};
                _ = engine.stderr_writer.interface.flush() catch {};
                return 1;
            }
        }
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
    return zrun_eval_file_ex(engine, path_ptr, path_len, 0);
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

pub export fn zrun_new_constructor(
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
        .constructable = true,
    }) catch return fromJS(JSValue.UNDEFINED);
    return fromJS(fn_val);
}

pub export fn zrun_function_prototype(engine: *ZRunEngine, fn_val: ZRunValue) callconv(.c) ZRunValue {
    const proto = engine.interp.functionPrototype(toJS(fn_val)) catch return fromJS(JSValue.UNDEFINED);
    return fromJS(proto);
}

pub export fn zrun_set_prototype(engine: *ZRunEngine, obj: ZRunValue, proto: ZRunValue) callconv(.c) c_int {
    const o = toJS(obj);
    const p = toJS(proto);
    if (o.tag() != .object or p.tag() != .object) return 1;
    engine.interp.setOwnedPrototype(o, p) catch return 1;
    return 0;
}

pub export fn zrun_get_global(
    engine: *ZRunEngine,
    name_ptr: [*]const u8,
    name_len: usize,
) callconv(.c) ZRunValue {
    const val = engine.interp.global_env.get(name_ptr[0..name_len]) orelse return fromJS(JSValue.UNDEFINED);
    return fromJS(val);
}

pub export fn zrun_call(
    engine: *ZRunEngine,
    fn_val: ZRunValue,
    this_val: ZRunValue,
    args: ?[*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    const js_args: []const JSValue = if (argc == 0)
        &.{}
    else blk: {
        const ptr = args orelse return fromJS(JSValue.UNDEFINED);
        const casted: [*]const JSValue = @ptrCast(ptr);
        break :blk casted[0..argc];
    };
    const ret = engine.interp.callValue(toJS(fn_val), toJS(this_val), js_args, "<plugin>") catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    return fromJS(ret);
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

pub export fn zrun_val_is_function(v: ZRunValue) callconv(.c) bool {
    return switch (toJS(v).unpack()) {
        .function => true,
        .proxy => |box| zrun_val_is_function(fromJS(box.value.target)),
        else => false,
    };
}

pub export fn zrun_val_is_regex(v: ZRunValue) callconv(.c) bool {
    return toJS(v).tag() == .regex;
}

pub export fn zrun_regex_source(engine: *ZRunEngine, v: ZRunValue, out_len: *usize) callconv(.c) ?[*]const u8 {
    const js = toJS(v);
    if (js.tag() != .regex) return null;
    const src = engine.interp.regexState(js).source;
    out_len.* = src.len;
    return src.ptr;
}

pub export fn zrun_to_string(engine: *ZRunEngine, v: ZRunValue) callconv(.c) ZRunValue {
    const js = toJS(v);
    if (js.isString()) return v;
    const arena = engine.interp.arena_state.allocator();
    const s = engine.interp.toDisplayStringJS(arena, js) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    const out = engine.interp.gcNewString(s) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    return fromJS(out);
}

pub export fn zrun_to_number(engine: *ZRunEngine, v: ZRunValue) callconv(.c) f64 {
    return engine.interp.toNumberJS(toJS(v)) catch {
        engine.pending_throw = true;
        return std.math.nan(f64);
    };
}

pub export fn zrun_to_bool(v: ZRunValue) callconv(.c) bool {
    return toJS(v).toBoolean();
}

pub export fn zrun_has_exception(engine: *ZRunEngine) callconv(.c) bool {
    return engine.pending_throw or engine.interp.pending_exception != null;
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
    const arena = engine.interp.arena_state.allocator();
    const key = arena.dupe(u8, key_ptr[0..key_len]) catch return 1;
    const target = toJS(obj);
    return switch (target.unpack()) {
        .object => |box| blk: {
            box.value.set(key, toJS(val).retain()) catch break :blk 1;
            break :blk 0;
        },
        .function => blk: {
            engine.interp.setPropertyOnValue(target, key, toJS(val)) catch break :blk 1;
            break :blk 0;
        },
        else => 1,
    };
}

pub export fn zrun_get_prop(
    engine: *ZRunEngine,
    obj: ZRunValue,
    key_ptr: [*]const u8,
    key_len: usize,
) callconv(.c) ZRunValue {
    const key = key_ptr[0..key_len];
    const target = toJS(obj);
    return switch (target.unpack()) {
        .object => |box| fromJS(box.value.get(key) orelse JSValue.UNDEFINED),
        .function => blk: {
            const v = engine.interp.getProperty(target, key) catch break :blk fromJS(JSValue.UNDEFINED);
            break :blk fromJS(v);
        },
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
            _ = box.value.push(toJS(val).retain()) catch break :blk 1;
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

pub const ZRUN_ERR_GENERIC: u32 = 0;
pub const ZRUN_ERR_TYPE: u32 = 1;
pub const ZRUN_ERR_RANGE: u32 = 2;
pub const ZRUN_ERR_SYNTAX: u32 = 3;

pub export fn zrun_new_error_object(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue {
    const obj = engine.interp.gcNewObject() catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    if (engine.interp.protos.@"error".tag() == .object) {
        engine.interp.setOwnedPrototype(obj, engine.interp.protos.@"error") catch {};
    }
    const name_s = engine.interp.gcNewString("Error") catch return fromJS(JSValue.UNDEFINED);
    const msg_s = engine.interp.gcNewString(msg_ptr[0..msg_len]) catch return fromJS(JSValue.UNDEFINED);
    obj.asObject().value.set("name", name_s) catch {};
    obj.asObject().value.set("message", msg_s) catch {};
    return fromJS(obj);
}

pub export fn zrun_new_typed_error(
    engine: *ZRunEngine,
    kind: u32,
    msg_ptr: [*]const u8,
    msg_len: usize,
) callconv(.c) ZRunValue {
    const err_kind: zvalue.ErrorKind = switch (kind) {
        ZRUN_ERR_TYPE => .type_error,
        ZRUN_ERR_RANGE => .range_error,
        ZRUN_ERR_SYNTAX => .syntax_error,
        else => .generic,
    };
    const obj = engine.interp.gcNewObject() catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    const proto = engine.interp.protos.errorProtoFor(err_kind);
    if (proto.tag() == .object) {
        engine.interp.setOwnedPrototype(obj, proto) catch {};
    }
    obj.asObject().value.is_error_data = true;
    const hidden = zvalue.PropertyDescriptor{ .writable = true, .enumerable = false, .configurable = true };
    const msg_s = engine.interp.gcNewString(msg_ptr[0..msg_len]) catch return fromJS(JSValue.UNDEFINED);
    obj.asObject().value.defineProperty("message", msg_s, hidden) catch {};
    return fromJS(obj);
}

pub export fn zrun_throw_value(engine: *ZRunEngine, val: ZRunValue) callconv(.c) ZRunValue {
    _ = engine.interp.throwValue(toJS(val).retain()) catch {};
    engine.pending_throw = true;
    return fromJS(JSValue.UNDEFINED);
}
