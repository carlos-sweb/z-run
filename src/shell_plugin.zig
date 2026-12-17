//! z-run Plugin C-ABI adapter for `z-shell` (pure-Zig cross-platform shell).
//!
//! Links against precompiled `libzshell.{a,lib,so,dll}` without coupling
//! `z-shell` to `z-run`.
//!
//! Exports `zrun_plugin_shell_init(engine)` registering:
//!   - `globalThis.Shell` (tagged template `Shell\`...\`` + `.raw/.escape/.throws/.cwd/.env/.exec/.version`)
//!   - `globalThis.os.shell(cmdOrArgv, opts?)` (when `globalThis.os` exists)
//!   - `globalThis.ShellError`
const std = @import("std");

const gpa = std.heap.smp_allocator;

pub const ZRunEngine = opaque {};
pub const ZRunValue = u64;
pub const ZRunFinalizer = *const fn (ptr: ?*anyopaque) callconv(.c) void;
pub const ZRunNativeFn = *const fn (
    engine: *ZRunEngine,
    user_ctx: ?*anyopaque,
    this_val: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue;

// --- z-run C-ABI imports ---
extern fn zrun_abi_version() callconv(.c) u32;
extern fn zrun_eval(engine: *ZRunEngine, code_ptr: [*]const u8, code_len: usize, is_ts: bool) callconv(.c) c_int;
extern fn zrun_new_function(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: ZRunNativeFn, user_ctx: ?*anyopaque) callconv(.c) ZRunValue;
extern fn zrun_define_global(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_val_undefined() callconv(.c) ZRunValue;
extern fn zrun_val_null() callconv(.c) ZRunValue;
extern fn zrun_val_bool(b: bool) callconv(.c) ZRunValue;
extern fn zrun_val_number(n: f64) callconv(.c) ZRunValue;
extern fn zrun_val_is_undefined(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_null(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_number(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_as_number(v: ZRunValue) callconv(.c) f64;
extern fn zrun_val_is_string(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_object(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_array(v: ZRunValue) callconv(.c) bool;
extern fn zrun_to_bool(v: ZRunValue) callconv(.c) bool;
extern fn zrun_string_slice(v: ZRunValue, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zrun_new_string(engine: *ZRunEngine, ptr: [*]const u8, len: usize) callconv(.c) ZRunValue;
extern fn zrun_uint8array_slice(engine: *ZRunEngine, v: ZRunValue, out_len: *usize) callconv(.c) ?[*]u8;
extern fn zrun_new_uint8array(engine: *ZRunEngine, len: usize, out_ptr: *?[*]u8) callconv(.c) ZRunValue;
extern fn zrun_new_object(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_set_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_get_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize) callconv(.c) ZRunValue;
extern fn zrun_object_keys(engine: *ZRunEngine, obj: ZRunValue) callconv(.c) ZRunValue;
extern fn zrun_array_len(arr: ZRunValue) callconv(.c) usize;
extern fn zrun_array_get(arr: ZRunValue, index: usize) callconv(.c) ZRunValue;
extern fn zrun_new_external(engine: *ZRunEngine, ptr: ?*anyopaque, type_tag: u32, finalizer: ?ZRunFinalizer) callconv(.c) ZRunValue;
extern fn zrun_throw_type_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;

// --- z-shell C-ABI v1 imports (matching include/zshell.h 1:1) ---
const ZSHELL_ABI_VERSION: u32 = 1;
const ZSHELL_EXT_TAG: u32 = 0x5A53484C; // 'ZSHL'

const ZSHELL_OPT_STDOUT_INHERIT: u32 = 1 << 0;
const ZSHELL_OPT_STDERR_INHERIT: u32 = 1 << 1;
const ZSHELL_OPT_STDOUT_IGNORE: u32 = 1 << 2;
const ZSHELL_OPT_STDERR_IGNORE: u32 = 1 << 3;
const ZSHELL_OPT_STDIN_INHERIT: u32 = 1 << 4;
const ZSHELL_OPT_CLEAR_ENV: u32 = 1 << 5;
const ZSHELL_OPT_TRUNCATE_OUTPUT: u32 = 1 << 6;
const ZSHELL_OPT_PIPEFAIL: u32 = 1 << 7;

const ZSHELL_RES_STDOUT_TRUNCATED: u32 = 1 << 0;
const ZSHELL_RES_STDERR_TRUNCATED: u32 = 1 << 1;

const ZSHELL_VAL_NONE: u32 = 0;
const ZSHELL_VAL_RAW: u32 = 1 << 0;

const ZShellCtx = opaque {};

const ZShellEnvEntry = extern struct {
    key: ?[*:0]const u8 = null,
    value: ?[*:0]const u8 = null,
};

const ZShellTemplateVal = extern struct {
    data: ?[*]const u8 = null,
    len: usize = 0,
    flags: u32 = 0,
    _reserved: u32 = 0,
};

const ZShellOptions = extern struct {
    abi_version: u32 = ZSHELL_ABI_VERSION,
    flags: u32 = 0,
    cwd: ?[*:0]const u8 = null,
    env: ?[*]const ZShellEnvEntry = null,
    env_len: usize = 0,
    stdin_data: ?[*]const u8 = null,
    stdin_len: usize = 0,
    timeout_ms: u64 = 0,
    max_output_bytes: usize = 0,
};

const ZShellResult = extern struct {
    exit_code: i32 = 0,
    signal: u32 = 0,
    stdout_data: ?[*]u8 = null,
    stdout_len: usize = 0,
    stderr_data: ?[*]u8 = null,
    stderr_len: usize = 0,
    flags: u32 = 0,
    _reserved: u32 = 0,
};

extern fn zshell_abi_version() callconv(.c) u32;
extern fn zshell_version_string() callconv(.c) [*:0]const u8;
extern fn zshell_err_string(err: c_int) callconv(.c) [*:0]const u8;
extern fn zshell_ctx_create() callconv(.c) ?*ZShellCtx;
extern fn zshell_ctx_destroy(ctx: ?*ZShellCtx) callconv(.c) void;
extern fn zshell_ctx_exec_argv(
    ctx: ?*ZShellCtx,
    argv: ?[*]const ?[*:0]const u8,
    argc: usize,
    options: ?*const ZShellOptions,
    out_result: ?*ZShellResult,
) callconv(.c) c_int;
extern fn zshell_ctx_exec_script(
    ctx: ?*ZShellCtx,
    script: ?[*]const u8,
    script_len: usize,
    options: ?*const ZShellOptions,
    out_result: ?*ZShellResult,
) callconv(.c) c_int;
extern fn zshell_ctx_exec_template(
    ctx: ?*ZShellCtx,
    parts: ?[*]const ?[*]const u8,
    part_lens: ?[*]const usize,
    parts_len: usize,
    vals: ?[*]const ZShellTemplateVal,
    vals_len: usize,
    options: ?*const ZShellOptions,
    out_result: ?*ZShellResult,
) callconv(.c) c_int;
extern fn zshell_result_free(result: ?*ZShellResult) callconv(.c) void;

// --- Helpers ---
inline fn getStr(v: ZRunValue) ?[]const u8 {
    var len: usize = 0;
    const p = zrun_string_slice(v, &len) orelse return null;
    return p[0..len];
}

inline fn makeStr(engine: *ZRunEngine, s: []const u8) ZRunValue {
    const ptr: [*]const u8 = if (s.len > 0) s.ptr else "".ptr;
    return zrun_new_string(engine, ptr, s.len);
}

inline fn setProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8, val: ZRunValue) void {
    _ = zrun_set_prop(engine, obj, key.ptr, key.len, val);
}

inline fn getProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8) ZRunValue {
    return zrun_get_prop(engine, obj, key.ptr, key.len);
}

inline fn throwTypeErr(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    return zrun_throw_type_error(engine, msg.ptr, msg.len);
}

inline fn throwErr(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    return zrun_throw_error(engine, msg.ptr, msg.len);
}

fn ctxFinalizer(ptr: ?*anyopaque) callconv(.c) void {
    if (ptr) |p| {
        zshell_ctx_destroy(@ptrCast(p));
    }
}

/// Owned temporary allocations for marshaling a JS options object into `ZShellOptions`.
const ParsedOptions = struct {
    opts: ZShellOptions = .{},
    cwd_z: ?[:0]u8 = null,
    env_entries: std.ArrayListUnmanaged(ZShellEnvEntry) = .empty,
    owned_strings: std.ArrayListUnmanaged([:0]u8) = .empty,

    fn deinit(self: *ParsedOptions) void {
        if (self.cwd_z) |c| gpa.free(c);
        for (self.owned_strings.items) |s| gpa.free(s);
        self.owned_strings.deinit(gpa);
        self.env_entries.deinit(gpa);
    }
};

fn parseOptions(engine: *ZRunEngine, opts_val: ZRunValue, out: *ParsedOptions) !void {
    out.* = .{};
    if (zrun_val_is_undefined(opts_val) or zrun_val_is_null(opts_val) or !zrun_val_is_object(opts_val)) {
        return;
    }

    var flags: u32 = 0;
    if (zrun_to_bool(getProp(engine, opts_val, "stdoutInherit"))) flags |= ZSHELL_OPT_STDOUT_INHERIT;
    if (zrun_to_bool(getProp(engine, opts_val, "stderrInherit"))) flags |= ZSHELL_OPT_STDERR_INHERIT;
    if (zrun_to_bool(getProp(engine, opts_val, "stdoutIgnore"))) flags |= ZSHELL_OPT_STDOUT_IGNORE;
    if (zrun_to_bool(getProp(engine, opts_val, "stderrIgnore"))) flags |= ZSHELL_OPT_STDERR_IGNORE;
    if (zrun_to_bool(getProp(engine, opts_val, "stdinInherit"))) flags |= ZSHELL_OPT_STDIN_INHERIT;
    if (zrun_to_bool(getProp(engine, opts_val, "clearEnv"))) flags |= ZSHELL_OPT_CLEAR_ENV;
    if (zrun_to_bool(getProp(engine, opts_val, "truncateOutput"))) flags |= ZSHELL_OPT_TRUNCATE_OUTPUT;
    if (zrun_to_bool(getProp(engine, opts_val, "pipefail"))) flags |= ZSHELL_OPT_PIPEFAIL;
    out.opts.flags = flags;

    const cwd_v = getProp(engine, opts_val, "cwd");
    if (zrun_val_is_string(cwd_v)) {
        if (getStr(cwd_v)) |s| {
            if (s.len > 0) {
                const cz = try gpa.dupeSentinel(u8, s, 0);
                out.cwd_z = cz;
                out.opts.cwd = cz.ptr;
            }
        }
    }

    const timeout_v = getProp(engine, opts_val, "timeout");
    if (zrun_val_is_number(timeout_v)) {
        const n = zrun_val_as_number(timeout_v);
        if (n > 0) out.opts.timeout_ms = @intFromFloat(n);
    }

    const max_out_v = getProp(engine, opts_val, "maxOutput");
    if (zrun_val_is_number(max_out_v)) {
        const n = zrun_val_as_number(max_out_v);
        if (n > 0) out.opts.max_output_bytes = @intFromFloat(n);
    }

    const stdin_v = getProp(engine, opts_val, "stdin");
    if (!zrun_val_is_undefined(stdin_v) and !zrun_val_is_null(stdin_v)) {
        if (zrun_val_is_string(stdin_v)) {
            if (getStr(stdin_v)) |s| {
                out.opts.stdin_data = if (s.len > 0) s.ptr else "".ptr;
                out.opts.stdin_len = s.len;
            }
        } else {
            var u8_len: usize = 0;
            if (zrun_uint8array_slice(engine, stdin_v, &u8_len)) |p| {
                out.opts.stdin_data = p;
                out.opts.stdin_len = u8_len;
            }
        }
    }

    const env_v = getProp(engine, opts_val, "env");
    if (zrun_val_is_object(env_v) and !zrun_val_is_array(env_v)) {
        const keys_arr = zrun_object_keys(engine, env_v);
        if (zrun_val_is_array(keys_arr)) {
            const klen = zrun_array_len(keys_arr);
            for (0..klen) |i| {
                const kv = zrun_array_get(keys_arr, i);
                const ks = getStr(kv) orelse continue;
                const kz = try gpa.dupeSentinel(u8, ks, 0);
                try out.owned_strings.append(gpa, kz);

                const vv = zrun_get_prop(engine, env_v, ks.ptr, ks.len);
                if (zrun_val_is_undefined(vv) or zrun_val_is_null(vv)) {
                    try out.env_entries.append(gpa, .{ .key = kz.ptr, .value = null });
                } else if (getStr(vv)) |vs| {
                    const vz = try gpa.dupeSentinel(u8, vs, 0);
                    try out.owned_strings.append(gpa, vz);
                    try out.env_entries.append(gpa, .{ .key = kz.ptr, .value = vz.ptr });
                }
            }
            if (out.env_entries.items.len > 0) {
                out.opts.env = out.env_entries.items.ptr;
                out.opts.env_len = out.env_entries.items.len;
            }
        }
    }
}

fn buildResultObj(engine: *ZRunEngine, err_code: c_int, res: *ZShellResult) ZRunValue {
    defer zshell_result_free(res);

    const obj = zrun_new_object(engine);
    setProp(engine, obj, "err", zrun_val_number(@floatFromInt(err_code)));
    const err_str = std.mem.span(zshell_err_string(err_code));
    setProp(engine, obj, "errString", makeStr(engine, err_str));
    setProp(engine, obj, "exitCode", zrun_val_number(@floatFromInt(res.exit_code)));
    setProp(engine, obj, "signal", if (res.signal != 0) zrun_val_number(@floatFromInt(res.signal)) else zrun_val_null());
    setProp(engine, obj, "stdoutTruncated", zrun_val_bool((res.flags & ZSHELL_RES_STDOUT_TRUNCATED) != 0));
    setProp(engine, obj, "stderrTruncated", zrun_val_bool((res.flags & ZSHELL_RES_STDERR_TRUNCATED) != 0));

    var out_ptr: ?[*]u8 = null;
    const stdout_arr = zrun_new_uint8array(engine, res.stdout_len, &out_ptr);
    if (res.stdout_len > 0 and res.stdout_data != null and out_ptr != null) {
        @memcpy(out_ptr.?[0..res.stdout_len], res.stdout_data.?[0..res.stdout_len]);
    }
    setProp(engine, obj, "stdout", stdout_arr);

    var err_ptr: ?[*]u8 = null;
    const stderr_arr = zrun_new_uint8array(engine, res.stderr_len, &err_ptr);
    if (res.stderr_len > 0 and res.stderr_data != null and err_ptr != null) {
        @memcpy(err_ptr.?[0..res.stderr_len], res.stderr_data.?[0..res.stderr_len]);
    }
    setProp(engine, obj, "stderr", stderr_arr);

    return obj;
}

fn nativeExecScriptFn(
    engine: *ZRunEngine,
    user_ctx: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    const ctx: *ZShellCtx = @ptrCast(user_ctx orelse return throwErr(engine, "z-shell: missing context"));
    if (argc < 1) return throwTypeErr(engine, "z-shell: execScript requires a script string");
    const script = getStr(args[0]) orelse return throwTypeErr(engine, "z-shell: script must be a string");

    var parsed: ParsedOptions = .{};
    defer parsed.deinit();
    if (argc >= 2) {
        parseOptions(engine, args[1], &parsed) catch return throwErr(engine, "z-shell: out of memory parsing options");
    }

    var res: ZShellResult = .{};
    const script_ptr: [*]const u8 = if (script.len > 0) script.ptr else "".ptr;
    const err = zshell_ctx_exec_script(ctx, script_ptr, script.len, &parsed.opts, &res);
    return buildResultObj(engine, err, &res);
}

fn nativeExecArgvFn(
    engine: *ZRunEngine,
    user_ctx: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    const ctx: *ZShellCtx = @ptrCast(user_ctx orelse return throwErr(engine, "z-shell: missing context"));
    if (argc < 1 or !zrun_val_is_array(args[0])) {
        return throwTypeErr(engine, "z-shell: execArgv requires an array of strings");
    }

    const arr_len = zrun_array_len(args[0]);
    if (arr_len == 0) return throwTypeErr(engine, "z-shell: argv array cannot be empty");

    var owned_args: std.ArrayListUnmanaged([:0]u8) = .empty;
    defer {
        for (owned_args.items) |s| gpa.free(s);
        owned_args.deinit(gpa);
    }
    var ptrs: std.ArrayListUnmanaged(?[*:0]const u8) = .empty;
    defer ptrs.deinit(gpa);

    for (0..arr_len) |i| {
        const elem = zrun_array_get(args[0], i);
        const s = getStr(elem) orelse return throwTypeErr(engine, "z-shell: every argv element must be a string");
        const sz = gpa.dupeSentinel(u8, s, 0) catch return throwErr(engine, "z-shell: out of memory");
        owned_args.append(gpa, sz) catch {
            gpa.free(sz);
            return throwErr(engine, "z-shell: out of memory");
        };
        ptrs.append(gpa, sz.ptr) catch return throwErr(engine, "z-shell: out of memory");
    }

    var parsed: ParsedOptions = .{};
    defer parsed.deinit();
    if (argc >= 2) {
        parseOptions(engine, args[1], &parsed) catch return throwErr(engine, "z-shell: out of memory parsing options");
    }

    var res: ZShellResult = .{};
    const err = zshell_ctx_exec_argv(ctx, ptrs.items.ptr, ptrs.items.len, &parsed.opts, &res);
    return buildResultObj(engine, err, &res);
}

fn nativeExecTemplateFn(
    engine: *ZRunEngine,
    user_ctx: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    const ctx: *ZShellCtx = @ptrCast(user_ctx orelse return throwErr(engine, "z-shell: missing context"));
    if (argc < 2 or !zrun_val_is_array(args[0]) or !zrun_val_is_array(args[1])) {
        return throwTypeErr(engine, "z-shell: execTemplate requires (parts[], vals[], opts?)");
    }

    const parts_len = zrun_array_len(args[0]);
    const vals_len = zrun_array_len(args[1]);

    var part_ptrs: std.ArrayListUnmanaged(?[*]const u8) = .empty;
    defer part_ptrs.deinit(gpa);
    var part_lens: std.ArrayListUnmanaged(usize) = .empty;
    defer part_lens.deinit(gpa);

    for (0..parts_len) |i| {
        const pv = zrun_array_get(args[0], i);
        const s = getStr(pv) orelse return throwTypeErr(engine, "z-shell: template parts must be strings");
        part_ptrs.append(gpa, if (s.len > 0) s.ptr else "".ptr) catch return throwErr(engine, "z-shell: out of memory");
        part_lens.append(gpa, s.len) catch return throwErr(engine, "z-shell: out of memory");
    }

    var c_vals: std.ArrayListUnmanaged(ZShellTemplateVal) = .empty;
    defer c_vals.deinit(gpa);

    for (0..vals_len) |i| {
        const vv = zrun_array_get(args[1], i);
        const data_v = getProp(engine, vv, "data");
        const raw_v = getProp(engine, vv, "raw");
        const s = getStr(data_v) orelse "";
        const flags: u32 = if (zrun_to_bool(raw_v)) ZSHELL_VAL_RAW else ZSHELL_VAL_NONE;
        c_vals.append(gpa, .{
            .data = if (s.len > 0) s.ptr else "".ptr,
            .len = s.len,
            .flags = flags,
            ._reserved = 0,
        }) catch return throwErr(engine, "z-shell: out of memory");
    }

    var parsed: ParsedOptions = .{};
    defer parsed.deinit();
    if (argc >= 3) {
        parseOptions(engine, args[2], &parsed) catch return throwErr(engine, "z-shell: out of memory parsing options");
    }

    var res: ZShellResult = .{};
    const p_ptr: ?[*]const ?[*]const u8 = if (part_ptrs.items.len > 0) part_ptrs.items.ptr else null;
    const l_ptr: ?[*]const usize = if (part_lens.items.len > 0) part_lens.items.ptr else null;
    const v_ptr: ?[*]const ZShellTemplateVal = if (c_vals.items.len > 0) c_vals.items.ptr else null;

    const err = zshell_ctx_exec_template(ctx, p_ptr, l_ptr, parts_len, v_ptr, vals_len, &parsed.opts, &res);
    return buildResultObj(engine, err, &res);
}

fn nativeVersionFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    _: [*]const ZRunValue,
    _: usize,
) callconv(.c) ZRunValue {
    const v = std.mem.span(zshell_version_string());
    return makeStr(engine, v);
}

fn nativeUtf8DecodeFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    if (argc < 1) return makeStr(engine, "");
    var len: usize = 0;
    const p = zrun_uint8array_slice(engine, args[0], &len) orelse return makeStr(engine, "");
    return makeStr(engine, p[0..len]);
}

const SHELL_BOOTSTRAP_JS =
    \\(function() {
    \\  const native = globalThis.__zshell_native;
    \\  delete globalThis.__zshell_native;
    \\  if (!native) return;
    \\
    \\  const RAW_TAG = Symbol('zshell.raw');
    \\  let defaultThrows = true;
    \\  let defaultCwd = undefined;
    \\  let defaultEnv = undefined;
    \\
    \\  class ShellError extends Error {
    \\    constructor(message, info) {
    \\      super(message);
    \\      this.name = 'ShellError';
    \\      this.exitCode = info.exitCode;
    \\      this.signal = info.signal;
    \\      this.stdout = info.stdout;
    \\      this.stderr = info.stderr;
    \\      this.errCode = info.errCode;
    \\      this.errString = info.errString;
    \\    }
    \\    text() { return native.decodeUtf8(this.stdout); }
    \\    stderrText() { return native.decodeUtf8(this.stderr); }
    \\  }
    \\
    \\  class ShellOutput {
    \\    constructor(raw) {
    \\      this.exitCode = raw.exitCode;
    \\      this.ok = raw.exitCode === 0;
    \\      this.signal = raw.signal;
    \\      this.stdout = raw.stdout;
    \\      this.stderr = raw.stderr;
    \\      this.stdoutTruncated = raw.stdoutTruncated;
    \\      this.stderrTruncated = raw.stderrTruncated;
    \\    }
    \\    text() { return native.decodeUtf8(this.stdout); }
    \\    stderrText() { return native.decodeUtf8(this.stderr); }
    \\    bytes() { return this.stdout; }
    \\    lines() {
    \\      const s = this.text();
    \\      if (s.length === 0) return [];
    \\      const rawParts = s.split('\n');
    \\      if (rawParts.length > 0 && rawParts[rawParts.length - 1] === '') rawParts.pop();
    \\      for (let i = 0; i < rawParts.length; i++) {
    \\        const line = rawParts[i];
    \\        if (line.length > 0 && line.charCodeAt(line.length - 1) === 13) {
    \\          rawParts[i] = line.slice(0, -1);
    \\        }
    \\      }
    \\      return rawParts;
    \\    }
    \\    json() { return JSON.parse(this.text()); }
    \\  }
    \\
    \\  function mergeEnv(base, extra) {
    \\    if (!base && !extra) return undefined;
    \\    const out = {};
    \\    if (base) {
    \\      const ks = Object.keys(base);
    \\      for (let i = 0; i < ks.length; i++) out[ks[i]] = base[ks[i]];
    \\    }
    \\    if (extra) {
    \\      const ks = Object.keys(extra);
    \\      for (let i = 0; i < ks.length; i++) {
    \\        const v = extra[ks[i]];
    \\        out[ks[i]] = (v === undefined || v === null) ? null : String(v);
    \\      }
    \\    }
    \\    return out;
    \\  }
    \\
    \\  function normalizeTemplate(strings, values) {
    \\    const parts = [];
    \\    const vals = [];
    \\    for (let i = 0; i < strings.length; i++) {
    \\      parts.push(String(strings[i]));
    \\      if (i < values.length) {
    \\        const v = values[i];
    \\        if (v && typeof v === 'object' && v[RAW_TAG]) {
    \\          vals.push({ data: String(v.raw), raw: true });
    \\        } else if (Array.isArray(v)) {
    \\          if (v.length === 0) {
    \\            vals.push({ data: '', raw: false });
    \\          } else {
    \\            for (let j = 0; j < v.length; j++) {
    \\              const item = v[j];
    \\              if (j > 0) parts.push(' ');
    \\              if (item && typeof item === 'object' && item[RAW_TAG]) {
    \\                vals.push({ data: String(item.raw), raw: true });
    \\              } else {
    \\                vals.push({ data: (item === null || item === undefined) ? '' : String(item), raw: false });
    \\              }
    \\            }
    \\          }
    \\        } else {
    \\          vals.push({ data: (v === null || v === undefined) ? '' : String(v), raw: false });
    \\        }
    \\      }
    \\    }
    \\    return { parts, vals };
    \\  }
    \\
    \\  class ShellCommand {
    \\    constructor(kind, payload, opts) {
    \\      this._kind = kind;
    \\      this._payload = payload;
    \\      this._opts = {
    \\        cwd: defaultCwd,
    \\        env: defaultEnv ? mergeEnv(defaultEnv, null) : undefined,
    \\        clearEnv: false,
    \\        stdin: undefined,
    \\        stdinInherit: false,
    \\        stdoutInherit: false,
    \\        stderrInherit: false,
    \\        stdoutIgnore: false,
    \\        stderrIgnore: false,
    \\        truncateOutput: false,
    \\        pipefail: false,
    \\        timeout: 0,
    \\        maxOutput: 0,
    \\        nothrow: !defaultThrows,
    \\      };
    \\      if (opts && typeof opts === 'object') {
    \\        if (opts.cwd !== undefined) this._opts.cwd = String(opts.cwd);
    \\        if (opts.env !== undefined) this._opts.env = mergeEnv(this._opts.env, opts.env);
    \\        if (opts.clearEnv) this._opts.clearEnv = true;
    \\        if (opts.stdin !== undefined) this._opts.stdin = opts.stdin;
    \\        if (opts.stdinInherit) this._opts.stdinInherit = true;
    \\        if (opts.stdoutInherit) this._opts.stdoutInherit = true;
    \\        if (opts.stderrInherit) this._opts.stderrInherit = true;
    \\        if (opts.inherit) { this._opts.stdoutInherit = true; this._opts.stderrInherit = true; }
    \\        if (opts.quiet) { this._opts.stdoutInherit = false; this._opts.stderrInherit = false; }
    \\        if (opts.stdoutIgnore) this._opts.stdoutIgnore = true;
    \\        if (opts.stderrIgnore) this._opts.stderrIgnore = true;
    \\        if (opts.truncateOutput || opts.truncate) this._opts.truncateOutput = true;
    \\        if (opts.pipefail) this._opts.pipefail = true;
    \\        if (opts.timeout !== undefined) this._opts.timeout = Number(opts.timeout) || 0;
    \\        if (opts.maxOutput !== undefined) this._opts.maxOutput = Number(opts.maxOutput) || 0;
    \\        if (opts.nothrow !== undefined) this._opts.nothrow = Boolean(opts.nothrow);
    \\        if (opts.throws !== undefined) this._opts.nothrow = !Boolean(opts.throws);
    \\      }
    \\    }
    \\    cwd(p) { this._opts.cwd = String(p); return this; }
    \\    env(vars) { this._opts.env = mergeEnv(this._opts.env, vars); return this; }
    \\    clearEnv(enabled) { this._opts.clearEnv = (enabled === undefined) ? true : Boolean(enabled); return this; }
    \\    stdin(data) { this._opts.stdin = data; return this; }
    \\    stdinInherit(enabled) { this._opts.stdinInherit = (enabled === undefined) ? true : Boolean(enabled); return this; }
    \\    stdoutIgnore(enabled) { this._opts.stdoutIgnore = (enabled === undefined) ? true : Boolean(enabled); return this; }
    \\    stderrIgnore(enabled) { this._opts.stderrIgnore = (enabled === undefined) ? true : Boolean(enabled); return this; }
    \\    timeout(ms) { this._opts.timeout = Number(ms) || 0; return this; }
    \\    maxOutput(bytes) { this._opts.maxOutput = Number(bytes) || 0; return this; }
    \\    truncate(enabled) { this._opts.truncateOutput = (enabled === undefined) ? true : Boolean(enabled); return this; }
    \\    pipefail(enabled) { this._opts.pipefail = (enabled === undefined) ? true : Boolean(enabled); return this; }
    \\    quiet(enabled) {
    \\      const q = (enabled === undefined) ? true : Boolean(enabled);
    \\      this._opts.stdoutInherit = !q;
    \\      this._opts.stderrInherit = !q;
    \\      return this;
    \\    }
    \\    inherit(enabled) {
    \\      const inh = (enabled === undefined) ? true : Boolean(enabled);
    \\      this._opts.stdoutInherit = inh;
    \\      this._opts.stderrInherit = inh;
    \\      return this;
    \\    }
    \\    nothrow(enabled) { this._opts.nothrow = (enabled === undefined) ? true : Boolean(enabled); return this; }
    \\    throws(enabled) { this._opts.nothrow = !(enabled === undefined ? true : Boolean(enabled)); return this; }
    \\    _runSync() {
    \\      let raw;
    \\      if (this._kind === 'template') {
    \\        raw = native.execTemplate(this._payload.parts, this._payload.vals, this._opts);
    \\      } else if (this._kind === 'argv') {
    \\        raw = native.execArgv(this._payload, this._opts);
    \\      } else {
    \\        raw = native.execScript(this._payload, this._opts);
    \\      }
    \\      if (raw.err !== 0) {
    \\        throw new ShellError('z-shell: ' + raw.errString, {
    \\          exitCode: -1,
    \\          signal: null,
    \\          stdout: raw.stdout,
    \\          stderr: raw.stderr,
    \\          errCode: raw.err,
    \\          errString: raw.errString,
    \\        });
    \\      }
    \\      const out = new ShellOutput(raw);
    \\      if (out.exitCode !== 0 && !this._opts.nothrow) {
    \\        const stderrMsg = out.stderrText().trim();
    \\        const msg = stderrMsg
    \\          ? 'Command failed with exit code ' + out.exitCode + ': ' + stderrMsg
    \\          : 'Command failed with exit code ' + out.exitCode;
    \\        throw new ShellError(msg, {
    \\          exitCode: out.exitCode,
    \\          signal: out.signal,
    \\          stdout: out.stdout,
    \\          stderr: out.stderr,
    \\          errCode: 0,
    \\          errString: 'ok',
    \\        });
    \\      }
    \\      return out;
    \\    }
    \\    sync() { return this._runSync(); }
    \\    _toPromise() {
    \\      try {
    \\        return Promise.resolve(this._runSync());
    \\      } catch (e) {
    \\        return Promise.reject(e);
    \\      }
    \\    }
    \\    then(onFulfilled, onRejected) { return this._toPromise().then(onFulfilled, onRejected); }
    \\    catch(onRejected) { return this._toPromise().catch(onRejected); }
    \\    finally(onFinally) { return this._toPromise().finally(onFinally); }
    \\    text() { return this._toPromise().then(o => o.text()); }
    \\    lines() { return this._toPromise().then(o => o.lines()); }
    \\    json() { return this._toPromise().then(o => o.json()); }
    \\    bytes() { return this._toPromise().then(o => o.bytes()); }
    \\  }
    \\
    \\  function Shell(strings, ...values) {
    \\    if (Array.isArray(strings) && strings.length > 0 && Object.prototype.hasOwnProperty.call(strings, 'raw')) {
    \\      return new ShellCommand('template', normalizeTemplate(strings, values));
    \\    }
    \\    if (Array.isArray(strings)) {
    \\      return new ShellCommand('argv', strings.map(String), values[0]);
    \\    }
    \\    return new ShellCommand('script', String(strings), values[0]);
    \\  }
    \\
    \\  Shell.raw = function(value) {
    \\    const o = { raw: String(value) };
    \\    o[RAW_TAG] = true;
    \\    return o;
    \\  };
    \\  Shell.escape = function(value) {
    \\    return "'" + String(value).split("'").join("'\\''") + "'";
    \\  };
    \\  Shell.throws = function(enabled) {
    \\    defaultThrows = Boolean(enabled);
    \\    return Shell;
    \\  };
    \\  Shell.cwd = function(path) {
    \\    if (path === undefined) return defaultCwd;
    \\    defaultCwd = (path === null) ? undefined : String(path);
    \\    return Shell;
    \\  };
    \\  Shell.env = function(vars) {
    \\    if (vars === undefined) return defaultEnv;
    \\    defaultEnv = (vars === null) ? undefined : mergeEnv(defaultEnv, vars);
    \\    return Shell;
    \\  };
    \\  Shell.exec = function(cmdOrArgv, opts) {
    \\    if (Array.isArray(cmdOrArgv)) {
    \\      return new ShellCommand('argv', cmdOrArgv.map(String), opts);
    \\    }
    \\    return new ShellCommand('script', String(cmdOrArgv), opts);
    \\  };
    \\  Shell.version = function() { return native.version(); };
    \\  Shell.ShellError = ShellError;
    \\  Shell.ShellOutput = ShellOutput;
    \\
    \\  globalThis.Shell = Shell;
    \\  globalThis.ShellError = ShellError;
    \\  if (globalThis.os && typeof globalThis.os === 'object') {
    \\    globalThis.os.shell = Shell.exec;
    \\  }
    \\})();
;

pub export fn zrun_plugin_shell_init(engine: *ZRunEngine) callconv(.c) c_int {
    if (zrun_abi_version() != 1) return -1;
    if (zshell_abi_version() != ZSHELL_ABI_VERSION) return -2;

    const ctx = zshell_ctx_create() orelse return -3;

    // Anchor reusable zshell_ctx_t lifetime to ZRunEngine via external finalizer
    const ext = zrun_new_external(engine, ctx, ZSHELL_EXT_TAG, ctxFinalizer);
    const native_obj = zrun_new_object(engine);
    setProp(engine, native_obj, "_ctx", ext);
    setProp(engine, native_obj, "execScript", zrun_new_function(engine, "execScript", 10, 2, nativeExecScriptFn, ctx));
    setProp(engine, native_obj, "execArgv", zrun_new_function(engine, "execArgv", 8, 2, nativeExecArgvFn, ctx));
    setProp(engine, native_obj, "execTemplate", zrun_new_function(engine, "execTemplate", 12, 3, nativeExecTemplateFn, ctx));
    setProp(engine, native_obj, "version", zrun_new_function(engine, "version", 7, 0, nativeVersionFn, null));
    setProp(engine, native_obj, "decodeUtf8", zrun_new_function(engine, "decodeUtf8", 10, 1, nativeUtf8DecodeFn, null));

    if (zrun_define_global(engine, "__zshell_native", 15, native_obj) != 0) return -4;
    if (zrun_eval(engine, SHELL_BOOTSTRAP_JS.ptr, SHELL_BOOTSTRAP_JS.len, false) != 0) return -5;
    return 0;
}
