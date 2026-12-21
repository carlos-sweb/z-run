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
    gen: u32 = 1,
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

pub const ZRUN_SYM_ITERATOR: u8 = 0;
pub const ZRUN_SYM_ASYNC_ITERATOR: u8 = 1;
pub const ZRUN_SYM_HAS_INSTANCE: u8 = 2;
pub const ZRUN_SYM_TO_PRIMITIVE: u8 = 3;
pub const ZRUN_SYM_TO_STRING_TAG: u8 = 4;
pub const ZRUN_SYM_SPECIES: u8 = 5;
pub const ZRUN_SYM_IS_CONCAT_SPREADABLE: u8 = 6;
pub const ZRUN_SYM_MATCH: u8 = 7;
pub const ZRUN_SYM_MATCH_ALL: u8 = 8;
pub const ZRUN_SYM_REPLACE: u8 = 9;
pub const ZRUN_SYM_SEARCH: u8 = 10;
pub const ZRUN_SYM_SPLIT: u8 = 11;
pub const ZRUN_SYM_UNSCOPABLES: u8 = 12;
pub const ZRUN_SYM_DISPOSE: u8 = 13;
pub const ZRUN_SYM_ASYNC_DISPOSE: u8 = 14;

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
    free_externals: std.ArrayListUnmanaged(u32),
    external_by_box: std.AutoHashMapUnmanaged(usize, u32),
    interned_keys: std.StringHashMapUnmanaged(void),
    callback_depth: u32,
    callback_externals: std.ArrayListUnmanaged(JSValue),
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
    const ext_base = engine.callback_externals.items.len;
    engine.callback_depth += 1;
    defer {
        engine.callback_depth -= 1;
        while (engine.callback_externals.items.len > ext_base) {
            const ext_val = engine.callback_externals.pop().?;
            ext_val.deinit();
        }
    }

    const raw_args: [*]const ZRunValue = @ptrCast(args.ptr);
    const ret = entry.fn_ptr(engine, entry.user_ctx, fromJS(this_value), raw_args, args.len);

    if (engine.pending_throw) {
        engine.pending_throw = false;
        return error.JsThrow;
    }
    // Retain evaluates BEFORE `defer` drops local callback_externals refs so a
    // returned external handle leaves with exact refcount == 1 (while borrowed
    // returns like `this_val` or `args[0]` stay properly retained).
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

/// Internal allocator-injectable constructor for leak-checked Zig tests.
pub fn createWithAllocator(gpa: Allocator, features: u32) ?*ZRunEngine {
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
    engine.free_externals = .empty;
    engine.external_by_box = .empty;
    engine.interned_keys = .empty;
    engine.callback_depth = 0;
    engine.callback_externals = .empty;
    engine.vfs = .empty;
    errdefer engine.vfs.deinit(gpa);

    engine.interp = Interpreter.init(gpa, &engine.stdout_writer.interface) catch return null;
    errdefer engine.interp.deinit();
    engine.interp.setHostBoxDestroyHook(engine, onHostBoxDestroyed);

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

pub export fn zrun_create_ex(features: u32) callconv(.c) ?*ZRunEngine {
    return createWithAllocator(std.heap.smp_allocator, features);
}

pub export fn zrun_create() callconv(.c) ?*ZRunEngine {
    return zrun_create_ex(ZRUN_FEAT_ALL);
}

pub export fn zrun_destroy(engine: *ZRunEngine) callconv(.c) void {
    const gpa = engine.gpa;
    _ = engine.stdout_writer.interface.flush() catch {};
    _ = engine.stderr_writer.interface.flush() catch {};
    // Disable host GC destroy hook BEFORE finalizing externals and tearing down
    // the interpreter so no finalizer can fire twice or touch freed engine state.
    engine.interp.setHostBoxDestroyHook(null, null);
    var ext_idx: usize = 0;
    while (ext_idx < engine.externals.items.len) : (ext_idx += 1) {
        const ext = &engine.externals.items[ext_idx];
        if (ext.ptr) |p| {
            const fin = ext.finalizer;
            ext.ptr = null;
            ext.finalizer = null;
            ext.gen +%= 1;
            if (ext.gen == 0) ext.gen = 1;
            if (fin) |f| f(p);
        }
    }
    engine.external_by_box.deinit(gpa);
    engine.free_externals.deinit(gpa);
    engine.externals.deinit(gpa);
    engine.callback_externals.deinit(gpa);
    engine.vfs.deinit(gpa);
    engine.interp.deinit();
    // Free interned borrowed property keys AFTER `interp.deinit()` destroys all ZObjects.
    var kit = engine.interned_keys.keyIterator();
    while (kit.next()) |k| gpa.free(k.*);
    engine.interned_keys.deinit(gpa);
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

pub export fn zrun_val_is_bigint(v: ZRunValue) callconv(.c) bool {
    return toJS(v).isBigInt();
}

pub export fn zrun_new_bigint_i64(engine: *ZRunEngine, v: i64) callconv(.c) ZRunValue {
    const bi = zvalue.ZBigInt.fromInt(engine.interp.gc_allocator, v) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    // `gcNewBigIntValue` takes unconditional ownership of `bi` (internal errdefer cleans up on OOM).
    const val = engine.interp.gcNewBigIntValue(bi) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    return fromJS(val);
}

pub export fn zrun_new_bigint_u64(engine: *ZRunEngine, v: u64) callconv(.c) ZRunValue {
    const managed = std.math.big.int.Managed.initSet(engine.interp.gc_allocator, v) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    const bi: zvalue.ZBigInt = .{ .value = managed };
    // `gcNewBigIntValue` takes unconditional ownership of `bi` (internal errdefer cleans up on OOM).
    const val = engine.interp.gcNewBigIntValue(bi) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    return fromJS(val);
}

pub export fn zrun_bigint_as_i64(v: ZRunValue, out: ?*i64) callconv(.c) bool {
    const dst = out orelse return false;
    const js = toJS(v);
    if (!js.isBigInt()) return false;
    dst.* = js.asBigInt().value.value.toInt(i64) catch return false;
    return true;
}

pub export fn zrun_bigint_as_u64(v: ZRunValue, out: ?*u64) callconv(.c) bool {
    const dst = out orelse return false;
    const js = toJS(v);
    if (!js.isBigInt()) return false;
    dst.* = js.asBigInt().value.value.toInt(u64) catch return false;
    return true;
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
    const s = engine.interp.toDisplayStringJS(engine.gpa, js) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    defer engine.gpa.free(s);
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
    if (engine.interp.protos.object.isObject()) {
        val.asObject().value.setPrototype(&engine.interp.protos.object.asObject().value) catch {};
    }
    return fromJS(val);
}

fn internKey(engine: *ZRunEngine, key: []const u8) Allocator.Error![]const u8 {
    if (engine.interned_keys.getKey(key)) |existing| return existing;
    const copy = try engine.gpa.dupe(u8, key);
    errdefer engine.gpa.free(copy);
    try engine.interned_keys.putNoClobber(engine.gpa, copy, {});
    return copy;
}

pub export fn zrun_new_object_with_props(
    engine: *ZRunEngine,
    key_ptrs: ?[*]const [*]const u8,
    key_lens: ?[*]const usize,
    vals: ?[*]const ZRunValue,
    count: usize,
) callconv(.c) ZRunValue {
    if (count == 0) return zrun_new_object(engine);
    const kptrs = key_ptrs orelse {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    const klens = key_lens orelse {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    const vptr = vals orelse {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };

    const obj = engine.interp.gcNewObject() catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    const bag = &obj.asObject().value;
    if (engine.interp.protos.object.isObject()) {
        bag.setPrototype(&engine.interp.protos.object.asObject().value) catch {};
    }
    bag.properties.ensureTotalCapacity(bag.allocator, count) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };

    for (0..count) |i| {
        const raw_key = kptrs[i][0..klens[i]];
        const key = internKey(engine, raw_key) catch {
            engine.pending_throw = true;
            return fromJS(JSValue.UNDEFINED);
        };
        const prev_val: ?JSValue = bag.getOwn(key);
        const retained = toJS(vptr[i]).retain();
        bag.setBorrowedKey(key, retained) catch {
            retained.deinit();
            engine.pending_throw = true;
            return fromJS(JSValue.UNDEFINED);
        };
        if (prev_val) |old| old.deinit();
    }
    return fromJS(obj);
}

pub export fn zrun_set_prop(
    engine: *ZRunEngine,
    obj: ZRunValue,
    key_ptr: [*]const u8,
    key_len: usize,
    val: ZRunValue,
) callconv(.c) c_int {
    const key = key_ptr[0..key_len];
    const target = toJS(obj);
    return switch (target.unpack()) {
        .object => |box| blk: {
            const bag = &box.value;
            const prev = bag.getOwnRecord(key);
            const prev_val: ?JSValue = if (prev) |r| r.value else null;
            const prev_getter: ?JSValue = if (prev) |r| r.getter else null;
            const prev_setter: ?JSValue = if (prev) |r| r.setter else null;

            const retained = toJS(val).retain();
            bag.set(key, retained) catch {
                retained.deinit();
                break :blk 1;
            };
            if (prev_getter) |g| g.deinit();
            if (prev_setter) |s| s.deinit();
            if (prev_val) |old| old.deinit();
            break :blk 0;
        },
        .function => blk: {
            engine.interp.setPropertyOnValue(target, key, toJS(val)) catch break :blk 1;
            break :blk 0;
        },
        else => 1,
    };
}

pub export fn zrun_set_well_known_symbol(
    engine: *ZRunEngine,
    target: ZRunValue,
    sym_id: u8,
    val: ZRunValue,
) callconv(.c) bool {
    if (sym_id >= engine.interp.well_known_symbols.len) return false;

    const target_js = toJS(target);
    switch (target_js.unpack()) {
        .object, .function => {},
        else => return false,
    }

    if (!engine.interp.globals_ready) {
        const res = engine.interp.run("") catch {
            engine.pending_throw = true;
            return false;
        };
        res.deinit();
    }

    const sym = engine.interp.well_known_symbols[sym_id] orelse return false;

    const bag_val: JSValue = switch (target_js.unpack()) {
        .object => target_js,
        .function => engine.interp.functionStatics(target_js) catch {
            engine.pending_throw = true;
            return false;
        },
        else => unreachable,
    };

    const key = engine.interp.encodeKey(sym) catch {
        engine.pending_throw = true;
        return false;
    };
    defer engine.interp.gc_allocator.free(key);

    const bag = &bag_val.asObject().value;
    const prev_rec = bag.getOwnRecord(key);
    const prev_val: ?JSValue = if (prev_rec) |r| r.value else null;
    const prev_getter: ?JSValue = if (prev_rec) |r| r.getter else null;
    const prev_setter: ?JSValue = if (prev_rec) |r| r.setter else null;

    var desc: zvalue.PropertyDescriptor = .{
        .writable = sym_id != ZRUN_SYM_TO_STRING_TAG,
        .enumerable = false,
        .configurable = true,
    };
    if (prev_rec) |r| desc.borrowed_key = r.descriptor.borrowed_key;

    const retained = toJS(val).retain();
    bag.defineProperty(key, retained, desc) catch |err| {
        retained.deinit();
        if (err == error.OutOfMemory) {
            engine.pending_throw = true;
        }
        return false;
    };

    if (prev_getter != null or prev_setter != null) {
        if (bag.getOwnRecordMut(key)) |rec| {
            rec.getter = null;
            rec.setter = null;
        }
        if (prev_getter) |g| g.deinit();
        if (prev_setter) |s| s.deinit();
    }
    if (prev_val) |old| old.deinit();
    return true;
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

pub export fn zrun_new_array_with_elems(
    engine: *ZRunEngine,
    vals: ?[*]const ZRunValue,
    count: usize,
) callconv(.c) ZRunValue {
    if (count == 0) return zrun_new_array(engine);
    const vptr = vals orelse {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    const arr = engine.interp.gcNewArray() catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    const zarr = &arr.asArray().value;
    zarr.items.ensureTotalCapacity(zarr.allocator, count) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    for (0..count) |i| {
        zarr.items.appendAssumeCapacity(toJS(vptr[i]).retain());
    }
    return fromJS(arr);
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
const ext_gen_slot = "\x00zrun_ext_gen";

const ExternalLookup = struct {
    id: u32,
    entry: *ExternalEntry,
    obj: JSValue,
};

inline fn decodeU32Slot(v: JSValue) ?u32 {
    if (!v.isNumber()) return null;
    const f = v.asNumber();
    if (!std.math.isFinite(f) or f < 0 or f > @as(f64, std.math.maxInt(u32))) return null;
    const u: u32 = @intFromFloat(f);
    if (@as(f64, @floatFromInt(u)) != f) return null;
    return u;
}

fn onHostBoxDestroyed(ctx: *anyopaque, box_addr: usize) void {
    const engine: *ZRunEngine = @ptrCast(@alignCast(ctx));
    const kv = engine.external_by_box.fetchRemove(box_addr) orelse return;
    const id = kv.value;
    if (id >= engine.externals.items.len) return;
    const entry = &engine.externals.items[id];
    const p = entry.ptr orelse return;
    const fin = entry.finalizer;

    // Mutate table state BEFORE invoking finalizer (reentrancy-safe; box is already torn down).
    entry.ptr = null;
    entry.finalizer = null;
    entry.gen +%= 1;
    if (entry.gen == 0) entry.gen = 1;
    engine.free_externals.append(engine.gpa, id) catch {};

    // Contract: `ZRunFinalizer` only receives `ptr` and releases the native resource
    // without re-entering the JS engine (safe during refcount->0 and `collectGarbage()`).
    if (fin) |f| f(p);
}

pub export fn zrun_new_external(
    engine: *ZRunEngine,
    ptr: ?*anyopaque,
    type_tag: u32,
    finalizer: ?ZRunFinalizer,
) callconv(.c) ZRunValue {
    const reuse_id: ?u32 = if (engine.free_externals.items.len > 0)
        engine.free_externals.items[engine.free_externals.items.len - 1]
    else
        null;

    const id: u32 = if (reuse_id) |rid| rid else blk: {
        if (engine.externals.items.len > std.math.maxInt(u32)) {
            engine.pending_throw = true;
            return fromJS(JSValue.UNDEFINED);
        }
        engine.externals.ensureUnusedCapacity(engine.gpa, 1) catch {
            engine.pending_throw = true;
            return fromJS(JSValue.UNDEFINED);
        };
        break :blk @intCast(engine.externals.items.len);
    };
    const gen: u32 = if (reuse_id) |rid| engine.externals.items[rid].gen else 1;

    engine.external_by_box.ensureUnusedCapacity(engine.gpa, 1) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    if (engine.callback_depth > 0) {
        engine.callback_externals.ensureUnusedCapacity(engine.gpa, 1) catch {
            engine.pending_throw = true;
            return fromJS(JSValue.UNDEFINED);
        };
    }

    const obj = engine.interp.gcNewObject() catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    const bag = &obj.asObject().value;
    bag.setBorrowedKey(ext_id_slot, JSValue.fromNumber(@floatFromInt(id))) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    bag.setBorrowedKey(ext_tag_slot, JSValue.fromNumber(@floatFromInt(type_tag))) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };
    bag.setBorrowedKey(ext_gen_slot, JSValue.fromNumber(@floatFromInt(gen))) catch {
        engine.pending_throw = true;
        return fromJS(JSValue.UNDEFINED);
    };

    // Infallible commit: only after ZObject is fully populated and all side tables reserved.
    if (reuse_id) |rid| {
        _ = engine.free_externals.pop();
        engine.externals.items[rid] = .{
            .ptr = ptr,
            .tag = type_tag,
            .gen = gen,
            .finalizer = finalizer,
        };
    } else {
        engine.externals.appendAssumeCapacity(.{
            .ptr = ptr,
            .tag = type_tag,
            .gen = gen,
            .finalizer = finalizer,
        });
    }
    engine.external_by_box.putAssumeCapacity(@intFromPtr(obj.asObject()), id);
    if (engine.callback_depth > 0) {
        engine.callback_externals.appendAssumeCapacity(obj);
    }
    return fromJS(obj);
}

fn lookupExternalEntry(engine: *ZRunEngine, val: ZRunValue, type_tag: u32) ?ExternalLookup {
    return switch (toJS(val).unpack()) {
        .object => |box| blk: {
            const bag = &box.value;
            const id = decodeU32Slot(bag.getOwn(ext_id_slot) orelse break :blk null) orelse break :blk null;
            const stored_tag = decodeU32Slot(bag.getOwn(ext_tag_slot) orelse break :blk null) orelse break :blk null;
            const stored_gen = decodeU32Slot(bag.getOwn(ext_gen_slot) orelse break :blk null) orelse break :blk null;
            if (stored_gen == 0 or stored_tag != type_tag) break :blk null;
            if (id >= engine.externals.items.len) break :blk null;
            const entry = &engine.externals.items[id];
            if (entry.ptr == null or entry.tag != type_tag or entry.gen != stored_gen) break :blk null;
            break :blk .{ .id = id, .entry = entry, .obj = toJS(val) };
        },
        else => null,
    };
}

pub export fn zrun_get_external(engine: *ZRunEngine, val: ZRunValue, type_tag: u32) callconv(.c) ?*anyopaque {
    const found = lookupExternalEntry(engine, val, type_tag) orelse return null;
    return found.entry.ptr;
}

pub export fn zrun_free_external(engine: *ZRunEngine, val: ZRunValue, type_tag: u32) callconv(.c) void {
    const found = lookupExternalEntry(engine, val, type_tag) orelse return;
    const p = found.entry.ptr orelse return;
    const fin = found.entry.finalizer;

    // 1. Remove from box->external side table & invalidate ZObject handle slot
    //    (0-alloc, works even on frozen objects, prevents address-reuse collisions).
    _ = engine.external_by_box.remove(@intFromPtr(found.obj.asObject()));
    if (found.obj.asObject().value.getOwnRecordMut(ext_gen_slot)) |rec| {
        rec.value = JSValue.fromNumber(0);
    }

    // 2. Invalidate table entry and bump generation (0 is reserved as invalid).
    found.entry.ptr = null;
    found.entry.finalizer = null;
    found.entry.gen +%= 1;
    if (found.entry.gen == 0) found.entry.gen = 1;

    // 3. Push slot index onto freelist (degrade safely on OOM).
    engine.free_externals.append(engine.gpa, found.id) catch {};

    // 4. Invoke finalizer AFTER all state mutations (reentrancy-safe).
    if (fin) |f| f(p);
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
