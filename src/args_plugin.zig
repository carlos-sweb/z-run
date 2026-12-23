//! z-run Plugin C-ABI v1 adapter for `z-args` (`libzargs_plugin`).
//!
//! Thin JS runtime bridge with ZERO Zig source dependency on `z-args`:
//! calls exclusively `extern fn zrun_*` (from `libzrun-core`) and
//! `extern fn zargs_*` (from standalone agnostic `libzargs` v0.4.0+).
//!
//! Exports `zrun_plugin_args_init(engine)` registering:
//!   - `globalThis.ParseArgs` (Tiers 1-4: `simple`, `new ParseArgs()`, `parse`, `usage`, `resolve`, `run`, `commandUsage`)
//!   - `globalThis.os.argsParser.simple` alias
const std = @import("std");
const Allocator = std.mem.Allocator;

// ============================================================================
// z-run Host C-ABI v1 externs
// ============================================================================

pub const ZRunEngine = opaque {};
pub const ZRunValue = u64;
pub const ZRunNativeFn = *const fn (
    engine: *ZRunEngine,
    user_ctx: ?*anyopaque,
    this_val: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue;

extern fn zrun_abi_version() callconv(.c) u32;
extern fn zrun_new_function(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: ZRunNativeFn, user_ctx: ?*anyopaque) callconv(.c) ZRunValue;
extern fn zrun_new_constructor(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: ZRunNativeFn, user_ctx: ?*anyopaque) callconv(.c) ZRunValue;
extern fn zrun_function_prototype(engine: *ZRunEngine, fn_val: ZRunValue) callconv(.c) ZRunValue;
extern fn zrun_define_global(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_get_global(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize) callconv(.c) ZRunValue;
extern fn zrun_call(engine: *ZRunEngine, fn_val: ZRunValue, this_val: ZRunValue, args: ?[*]const ZRunValue, argc: usize) callconv(.c) ZRunValue;

extern fn zrun_val_undefined() callconv(.c) ZRunValue;
extern fn zrun_val_bool(b: bool) callconv(.c) ZRunValue;
extern fn zrun_val_number(n: f64) callconv(.c) ZRunValue;
extern fn zrun_val_is_undefined(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_null(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_bool(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_as_bool(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_number(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_as_number(v: ZRunValue) callconv(.c) f64;
extern fn zrun_val_is_string(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_object(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_array(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_function(v: ZRunValue) callconv(.c) bool;
extern fn zrun_to_string(engine: *ZRunEngine, v: ZRunValue) callconv(.c) ZRunValue;
extern fn zrun_to_bool(v: ZRunValue) callconv(.c) bool;
extern fn zrun_has_exception(engine: *ZRunEngine) callconv(.c) bool;

extern fn zrun_new_object(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_set_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_get_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize) callconv(.c) ZRunValue;
extern fn zrun_object_keys(engine: *ZRunEngine, obj: ZRunValue) callconv(.c) ZRunValue;
extern fn zrun_new_array(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_array_len(arr: ZRunValue) callconv(.c) usize;
extern fn zrun_array_get(arr: ZRunValue, index: usize) callconv(.c) ZRunValue;
extern fn zrun_array_push(engine: *ZRunEngine, arr: ZRunValue, val: ZRunValue) callconv(.c) c_int;

extern fn zrun_string_slice(v: ZRunValue, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zrun_new_string(engine: *ZRunEngine, ptr: [*]const u8, len: usize) callconv(.c) ZRunValue;

extern fn zrun_throw_type_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_range_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_new_error_object(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_value(engine: *ZRunEngine, val: ZRunValue) callconv(.c) ZRunValue;

// ============================================================================
// Agnostic libzargs C-ABI v1 externs
// ============================================================================

const ZARGS_ERR_OK: u32 = 0;
const ZARGS_ERR_OUT_OF_MEMORY: u32 = 1;
const ZARGS_ERR_INVALID_SCHEMA: u32 = 2;
const ZARGS_ERR_UNKNOWN_OPTION: u32 = 3;
const ZARGS_ERR_MISSING_VALUE: u32 = 4;
const ZARGS_ERR_UNEXPECTED_VALUE: u32 = 5;
const ZARGS_ERR_INVALID_VALUE: u32 = 6;
const ZARGS_ERR_MISSING_REQUIRED_FLAG: u32 = 7;
const ZARGS_ERR_MISSING_REQUIRED_POSITIONAL: u32 = 8;
const ZARGS_ERR_TOO_MANY_POSITIONALS: u32 = 9;
const ZARGS_ERR_MISSING_REQUIREMENT: u32 = 10;
const ZARGS_ERR_CONFLICTING_OPTIONS: u32 = 11;

const ZARGS_OPT_FLAG: u8 = 0;
const ZARGS_OPT_VALUE: u8 = 1;

const ZARGS_TOK_FLAG: u8 = 0;
const ZARGS_TOK_OPTION: u8 = 1;
const ZARGS_TOK_POSITIONAL: u8 = 2;
const ZARGS_TOK_UNKNOWN_OPTION: u8 = 3;
const ZARGS_TOK_MISSING_VALUE: u8 = 4;
const ZARGS_TOK_UNEXPECTED_VALUE: u8 = 5;

const ZARGS_VAL_BOOLEAN: u8 = 0;
const ZARGS_VAL_STRING: u8 = 1;
const ZARGS_VAL_INT: u8 = 2;
const ZARGS_VAL_FLOAT: u8 = 3;
const ZARGS_VAL_ENUM: u8 = 4;
const ZARGS_VAL_LIST: u8 = 5;

const ZArgsSlice = extern struct {
    ptr: ?[*]const u8,
    len: usize,
};

const ZArgsStr = extern struct {
    ptr: ?[*]const u8,
    len: usize,
};

const ZArgsDiag = extern struct {
    err_code: u32,
    short_opt: u8,
    long_opt: ZArgsStr,
    field: ZArgsStr,
    raw: ZArgsStr,
    related: ZArgsStr,
};

const ZArgsRule = extern struct {
    a: ZArgsSlice,
    b: ZArgsSlice,
};

const ZArgsSimpleSpec = extern struct {
    short_opt: u8,
    long_opt: ZArgsSlice,
    kind: u8,
};

const ZArgsSimpleToken = extern struct {
    kind: u8,
    short_opt: u8,
    long_opt: ZArgsStr,
    value: ZArgsStr,
};

const ZArgsSimpleResult = extern struct {
    items: ?[*]ZArgsSimpleToken,
    len: usize,
};

const ZArgsBuilderSpec = extern struct {
    name: ZArgsSlice,
    kind: u8,
    short_opt: u8,
    long_opt: ZArgsSlice,
    help: ZArgsSlice,
    value_name: ZArgsSlice,
};

const ZArgsBuilderConfig = extern struct {
    banner: ZArgsSlice,
    stop_at_positional: bool,
    specs: ?[*]const ZArgsBuilderSpec,
    spec_count: usize,
    requires: ?[*]const ZArgsRule,
    requires_count: usize,
    conflicts: ?[*]const ZArgsRule,
    conflicts_count: usize,
};

const ZArgsBuilderEntry = extern struct {
    name: ZArgsStr,
    kind: u8,
    flag_val: bool,
    has_value: bool,
    opt_val: ZArgsStr,
};

const ZArgsBuilderResult = extern struct {
    entries: ?[*]ZArgsBuilderEntry,
    entries_len: usize,
    positionals: ?[*]ZArgsStr,
    positionals_len: usize,
    err_code: u32,
    diag: ZArgsDiag,
};

const ZArgsDefault = extern struct {
    has_default: bool,
    kind: u8,
    bool_val: bool,
    int_val: i64,
    float_val: f64,
    str_val: ZArgsSlice,
};

const ZArgsSchemaFlag = extern struct {
    name: ZArgsSlice,
    value_type: u8,
    short_opt: u8,
    long_opt: ZArgsSlice,
    help: ZArgsSlice,
    value_name: ZArgsSlice,
    required: bool,
    multiple: bool,
    choices: ?[*]const ZArgsSlice,
    choices_len: usize,
    default_val: ZArgsDefault,
};

const ZArgsSchemaPositional = extern struct {
    name: ZArgsSlice,
    value_type: u8,
    help: ZArgsSlice,
    required: bool,
    rest: bool,
    choices: ?[*]const ZArgsSlice,
    choices_len: usize,
    default_val: ZArgsDefault,
};

const ZArgsSchema = extern struct {
    banner: ZArgsSlice,
    stop_at_positional: bool,
    flags: ?[*]const ZArgsSchemaFlag,
    flags_len: usize,
    positionals: ?[*]const ZArgsSchemaPositional,
    positionals_len: usize,
    requires: ?[*]const ZArgsRule,
    requires_len: usize,
    conflicts: ?[*]const ZArgsRule,
    conflicts_len: usize,
};

const ZArgsParsedVal = extern struct {
    kind: u8,
    bool_val: bool,
    int_val: i64,
    float_val: f64,
    str_val: ZArgsStr,
    list_items: ?[*]ZArgsParsedVal,
    list_len: usize,
};

const ZArgsNamedVal = extern struct {
    name: ZArgsStr,
    value: ZArgsParsedVal,
};

const ZArgsSchemaResult = extern struct {
    values: ?[*]ZArgsNamedVal,
    values_len: usize,
    positionals: ?[*]ZArgsNamedVal,
    positionals_len: usize,
    rest: ?[*]ZArgsStr,
    rest_len: usize,
    raw_positionals: ?[*]ZArgsStr,
    raw_positionals_len: usize,
    err_code: u32,
    diag: ZArgsDiag,
};

const ZArgsCommand = extern struct {
    name: ZArgsSlice,
    alias: ZArgsSlice,
    help: ZArgsSlice,
    children: ?[*]const ZArgsCommand,
    children_len: usize,
    user_data: usize,
};

const ZArgsCommandResolved = extern struct {
    command_name: ZArgsStr,
    user_data: usize,
    path: ?[*]ZArgsStr,
    path_len: usize,
    remaining: ?[*]ZArgsStr,
    remaining_len: usize,
    err_code: u32,
};

extern fn zargs_abi_version() callconv(.c) u32;
extern fn zargs_str_free(s: ZArgsStr) callconv(.c) void;
extern fn zargs_kebab(s: ?[*]const u8, len: usize) callconv(.c) ZArgsStr;
extern fn zargs_simple_parse(argv: ?[*]const ZArgsSlice, argc: usize, specs: ?[*]const ZArgsSimpleSpec, spec_count: usize) callconv(.c) ZArgsSimpleResult;
extern fn zargs_simple_result_free(res: ZArgsSimpleResult) callconv(.c) void;
extern fn zargs_builder_parse(cfg: ?*const ZArgsBuilderConfig, argv: ?[*]const ZArgsSlice, argc: usize) callconv(.c) ZArgsBuilderResult;
extern fn zargs_builder_result_free(res: ZArgsBuilderResult) callconv(.c) void;
extern fn zargs_builder_usage(cfg: ?*const ZArgsBuilderConfig) callconv(.c) ZArgsStr;
extern fn zargs_schema_parse(schema: ?*const ZArgsSchema, argv: ?[*]const ZArgsSlice, argc: usize) callconv(.c) ZArgsSchemaResult;
extern fn zargs_schema_result_free(res: ZArgsSchemaResult) callconv(.c) void;
extern fn zargs_schema_usage(schema: ?*const ZArgsSchema) callconv(.c) ZArgsStr;
extern fn zargs_commands_resolve(root: ?*const ZArgsCommand, argv: ?[*]const ZArgsSlice, argc: usize) callconv(.c) ZArgsCommandResolved;
extern fn zargs_commands_resolved_free(res: ZArgsCommandResolved) callconv(.c) void;
extern fn zargs_commands_usage(cmd: ?*const ZArgsCommand, banner: ZArgsSlice) callconv(.c) ZArgsStr;

// ============================================================================
// Internal helpers
// ============================================================================

const KEY_BANNER = "\x00pa_banner";
const KEY_STOP = "\x00pa_stop";
const KEY_SPECS = "\x00pa_specs";
const KEY_REQUIRES = "\x00pa_requires";
const KEY_CONFLICTS = "\x00pa_conflicts";
const non_null_empty: [1]u8 = .{0};

inline fn slicePtr(s: []const u8) [*]const u8 {
    return if (s.len == 0) &non_null_empty else s.ptr;
}

inline fn toZSlice(s: []const u8) ZArgsSlice {
    return .{ .ptr = slicePtr(s), .len = s.len };
}

inline fn toOptZSlice(opt: ?[]const u8) ZArgsSlice {
    const s = opt orelse return .{ .ptr = null, .len = 0 };
    return toZSlice(s);
}

inline fn zStrToOptSlice(s: ZArgsStr) ?[]const u8 {
    const p = s.ptr orelse return null;
    return p[0..s.len];
}

inline fn zStrToSlice(s: ZArgsStr) []const u8 {
    const p = s.ptr orelse return "";
    return p[0..s.len];
}

inline fn argAt(args: [*]const ZRunValue, argc: usize, i: usize) ZRunValue {
    return if (i < argc) args[i] else zrun_val_undefined();
}

inline fn asString(v: ZRunValue) ?[]const u8 {
    var len: usize = 0;
    const ptr = zrun_string_slice(v, &len) orelse return null;
    return ptr[0..len];
}

inline fn newStr(engine: *ZRunEngine, s: []const u8) ZRunValue {
    return zrun_new_string(engine, slicePtr(s), s.len);
}

inline fn newOwnedZStr(engine: *ZRunEngine, s: ZArgsStr) ZRunValue {
    defer zargs_str_free(s);
    const p = s.ptr orelse return zrun_val_undefined();
    return zrun_new_string(engine, p, s.len);
}

inline fn setProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8, val: ZRunValue) void {
    _ = zrun_set_prop(engine, obj, key.ptr, key.len, val);
}

inline fn getProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8) ZRunValue {
    return zrun_get_prop(engine, obj, key.ptr, key.len);
}

inline fn throwType(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    return zrun_throw_type_error(engine, msg.ptr, msg.len);
}

inline fn throwRange(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    return zrun_throw_range_error(engine, msg.ptr, msg.len);
}

inline fn isObjectLike(v: ZRunValue) bool {
    return zrun_val_is_object(v) or zrun_val_is_function(v);
}

fn throwArgsError(
    engine: *ZRunEngine,
    code: []const u8,
    msg: []const u8,
    field: ?[]const u8,
    option_str: ?[]const u8,
    raw: ?[]const u8,
    related: ?[]const u8,
) ZRunValue {
    const o = zrun_new_error_object(engine, msg.ptr, msg.len);
    setProp(engine, o, "code", newStr(engine, code));
    if (field) |f| setProp(engine, o, "field", newStr(engine, f));
    if (option_str) |opt| setProp(engine, o, "option", newStr(engine, opt));
    if (raw) |r| setProp(engine, o, "raw", newStr(engine, r));
    if (related) |rel| setProp(engine, o, "related", newStr(engine, rel));
    return zrun_throw_value(engine, o);
}

fn formatOptionLabel(aa: Allocator, short_opt: u8, long_opt: ?[]const u8, raw: ?[]const u8) !?[]const u8 {
    if (long_opt) |l| return try std.fmt.allocPrint(aa, "--{s}", .{l});
    if (short_opt != 0) return try std.fmt.allocPrint(aa, "-{c}", .{short_opt});
    return raw;
}

fn throwDiagError(engine: *ZRunEngine, aa: Allocator, err_code: u32, diag: ZArgsDiag) ZRunValue {
    const long_s = zStrToOptSlice(diag.long_opt);
    const field_s = zStrToOptSlice(diag.field);
    const raw_s = zStrToOptSlice(diag.raw);
    const rel_s = zStrToOptSlice(diag.related);
    return switch (err_code) {
        ZARGS_ERR_OUT_OF_MEMORY => zrun_val_undefined(),
        ZARGS_ERR_INVALID_SCHEMA => throwType(engine, "Invalid ParseArgs schema"),
        ZARGS_ERR_UNKNOWN_OPTION => {
            const opt = formatOptionLabel(aa, diag.short_opt, long_s, raw_s) catch null;
            const msg = if (opt) |o| std.fmt.allocPrint(aa, "Unknown option '{s}'", .{o}) catch "Unknown option" else "Unknown option";
            return throwArgsError(engine, "UNKNOWN_OPTION", msg, field_s, opt, raw_s, null);
        },
        ZARGS_ERR_MISSING_VALUE => {
            const opt = formatOptionLabel(aa, diag.short_opt, long_s, raw_s) catch null;
            const msg = if (opt) |o| std.fmt.allocPrint(aa, "Option '{s}' requires a value", .{o}) catch "Missing option value" else "Missing option value";
            return throwArgsError(engine, "MISSING_VALUE", msg, field_s, opt, raw_s, null);
        },
        ZARGS_ERR_UNEXPECTED_VALUE => {
            const opt = formatOptionLabel(aa, diag.short_opt, long_s, raw_s) catch null;
            const msg = if (opt) |o| std.fmt.allocPrint(aa, "Flag '{s}' does not take a value", .{o}) catch "Unexpected option value" else "Unexpected option value";
            return throwArgsError(engine, "UNEXPECTED_VALUE", msg, field_s, opt, raw_s, null);
        },
        ZARGS_ERR_INVALID_VALUE => {
            const opt = formatOptionLabel(aa, diag.short_opt, long_s, null) catch null;
            const msg = std.fmt.allocPrint(aa, "Invalid value '{s}' for '{s}'", .{ raw_s orelse "", field_s orelse "" }) catch "Invalid value";
            return throwArgsError(engine, "INVALID_VALUE", msg, field_s, opt, raw_s, null);
        },
        ZARGS_ERR_MISSING_REQUIRED_FLAG => {
            const opt = formatOptionLabel(aa, diag.short_opt, long_s, null) catch null;
            const msg = std.fmt.allocPrint(aa, "Missing required flag '{s}'", .{field_s orelse ""}) catch "Missing required flag";
            return throwArgsError(engine, "MISSING_REQUIRED_FLAG", msg, field_s, opt, null, null);
        },
        ZARGS_ERR_MISSING_REQUIRED_POSITIONAL => {
            const msg = std.fmt.allocPrint(aa, "Missing required positional argument '{s}'", .{field_s orelse ""}) catch "Missing required positional";
            return throwArgsError(engine, "MISSING_REQUIRED_POSITIONAL", msg, field_s, null, null, null);
        },
        ZARGS_ERR_TOO_MANY_POSITIONALS => {
            const msg = std.fmt.allocPrint(aa, "Unexpected positional argument '{s}'", .{raw_s orelse ""}) catch "Too many positionals";
            return throwArgsError(engine, "TOO_MANY_POSITIONALS", msg, null, null, raw_s, null);
        },
        ZARGS_ERR_MISSING_REQUIREMENT => {
            const msg = std.fmt.allocPrint(aa, "Option '{s}' requires '{s}'", .{ field_s orelse "", rel_s orelse "" }) catch "Missing requirement";
            return throwArgsError(engine, "MISSING_REQUIREMENT", msg, field_s, null, null, rel_s);
        },
        ZARGS_ERR_CONFLICTING_OPTIONS => {
            const msg = std.fmt.allocPrint(aa, "Option '{s}' conflicts with '{s}'", .{ field_s orelse "", rel_s orelse "" }) catch "Conflicting options";
            return throwArgsError(engine, "CONFLICTING_OPTIONS", msg, field_s, null, null, rel_s);
        },
        else => throwType(engine, "ParseArgs error"),
    };
}

fn coerceArgv(engine: *ZRunEngine, aa: Allocator, argv_val: ZRunValue) ?[]const ZArgsSlice {
    if (!zrun_val_is_array(argv_val)) {
        _ = throwType(engine, "argv must be an array of strings");
        return null;
    }
    const len = zrun_array_len(argv_val);
    const out = aa.alloc(ZArgsSlice, len) catch return null;
    for (0..len) |i| {
        const item = zrun_array_get(argv_val, i);
        const s = asString(item) orelse {
            _ = throwType(engine, "argv must contain only strings");
            return null;
        };
        const dup = aa.dupe(u8, s) catch return null;
        out[i] = toZSlice(dup);
    }
    return out;
}

fn getOptStringProp(engine: *ZRunEngine, aa: Allocator, obj: ZRunValue, key: []const u8) error{ TypeError, OutOfMemory }!?[]const u8 {
    const v = getProp(engine, obj, key);
    if (zrun_val_is_undefined(v) or zrun_val_is_null(v)) return null;
    const s = asString(v) orelse {
        _ = throwType(engine, "expected string property");
        return error.TypeError;
    };
    return try aa.dupe(u8, s);
}

fn getOptCharProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8) error{ TypeError, RangeError }!?u8 {
    const v = getProp(engine, obj, key);
    if (zrun_val_is_undefined(v) or zrun_val_is_null(v)) return null;
    const s = asString(v) orelse {
        _ = throwType(engine, "short must be a single-character string");
        return error.TypeError;
    };
    if (s.len != 1) {
        _ = throwRange(engine, "short must be a single ASCII character");
        return error.RangeError;
    }
    return s[0];
}

fn getOptBoolProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8, default_val: bool) bool {
    const v = getProp(engine, obj, key);
    if (zrun_val_is_undefined(v)) return default_val;
    return zrun_to_bool(v);
}

fn setOptChar(engine: *ZRunEngine, obj: ZRunValue, key: []const u8, c: u8) void {
    if (c != 0) {
        const buf = [_]u8{c};
        setProp(engine, obj, key, newStr(engine, &buf));
    }
}

fn setOptZStr(engine: *ZRunEngine, obj: ZRunValue, key: []const u8, s: ZArgsStr) void {
    if (zStrToOptSlice(s)) |sl| setProp(engine, obj, key, newStr(engine, sl));
}

// ============================================================================
// Tier 1: ParseArgs.simple(argv, specs)
// ============================================================================

fn staticSimpleFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    const argv = coerceArgv(engine, aa, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const specs_val = argAt(args, argc, 1);
    if (!zrun_val_is_array(specs_val)) return throwType(engine, "specs must be an array");

    const slen = zrun_array_len(specs_val);
    const specs = aa.alloc(ZArgsSimpleSpec, slen) catch return zrun_val_undefined();
    for (0..slen) |i| {
        const item = zrun_array_get(specs_val, i);
        if (!isObjectLike(item)) return throwType(engine, "each spec must be an object");
        const short_opt = (getOptCharProp(engine, item, "short") catch return zrun_val_undefined()) orelse 0;
        const long_opt = getOptStringProp(engine, aa, item, "long") catch return zrun_val_undefined();
        if (short_opt == 0 and long_opt == null) {
            return throwType(engine, "spec needs at least one of short or long");
        }
        var kind: u8 = ZARGS_OPT_FLAG;
        if (getOptStringProp(engine, aa, item, "kind") catch return zrun_val_undefined()) |kind_s| {
            if (std.mem.eql(u8, kind_s, "value")) {
                kind = ZARGS_OPT_VALUE;
            } else if (std.mem.eql(u8, kind_s, "flag")) {
                kind = ZARGS_OPT_FLAG;
            } else {
                return throwRange(engine, "spec.kind must be \"flag\" or \"value\"");
            }
        }
        specs[i] = .{
            .short_opt = short_opt,
            .long_opt = toOptZSlice(long_opt),
            .kind = kind,
        };
    }

    const res = zargs_simple_parse(
        if (argv.len > 0) argv.ptr else null,
        argv.len,
        if (specs.len > 0) specs.ptr else null,
        specs.len,
    );
    defer zargs_simple_result_free(res);
    const items = res.items orelse return zrun_val_undefined();

    const tokens = zrun_new_array(engine);
    for (items[0..res.len]) |tok| {
        const obj = zrun_new_object(engine);
        switch (tok.kind) {
            ZARGS_TOK_FLAG => {
                setProp(engine, obj, "type", newStr(engine, "flag"));
                setOptChar(engine, obj, "short", tok.short_opt);
                setOptZStr(engine, obj, "long", tok.long_opt);
            },
            ZARGS_TOK_OPTION => {
                setProp(engine, obj, "type", newStr(engine, "option"));
                setOptChar(engine, obj, "short", tok.short_opt);
                setOptZStr(engine, obj, "long", tok.long_opt);
                setProp(engine, obj, "value", newStr(engine, zStrToSlice(tok.value)));
            },
            ZARGS_TOK_POSITIONAL => {
                setProp(engine, obj, "type", newStr(engine, "positional"));
                setProp(engine, obj, "value", newStr(engine, zStrToSlice(tok.value)));
            },
            ZARGS_TOK_UNKNOWN_OPTION => {
                setProp(engine, obj, "type", newStr(engine, "unknownOption"));
                setOptChar(engine, obj, "short", tok.short_opt);
                setOptZStr(engine, obj, "long", tok.long_opt);
            },
            ZARGS_TOK_MISSING_VALUE => {
                setProp(engine, obj, "type", newStr(engine, "missingValue"));
                setOptChar(engine, obj, "short", tok.short_opt);
                setOptZStr(engine, obj, "long", tok.long_opt);
            },
            ZARGS_TOK_UNEXPECTED_VALUE => {
                setProp(engine, obj, "type", newStr(engine, "unexpectedValue"));
                setOptChar(engine, obj, "short", tok.short_opt);
                setOptZStr(engine, obj, "long", tok.long_opt);
                setProp(engine, obj, "value", newStr(engine, zStrToSlice(tok.value)));
            },
            else => {},
        }
        _ = zrun_array_push(engine, tokens, obj);
    }
    return tokens;
}

// ============================================================================
// Tier 2: new ParseArgs(bannerOrOpts?) fluent Builder
// ============================================================================

fn requireBuilderThis(engine: *ZRunEngine, this_val: ZRunValue) ?ZRunValue {
    if (!zrun_val_is_object(this_val) or zrun_val_is_undefined(getProp(engine, this_val, KEY_SPECS))) {
        _ = throwType(engine, "Method called on incompatible ParseArgs receiver");
        return null;
    }
    return this_val;
}

fn parseArgsCtorFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (!zrun_val_is_object(this_val)) {
        return throwType(engine, "Constructor ParseArgs requires 'new'");
    }
    var banner_val = newStr(engine, "");
    var stop_pos = false;

    const first = argAt(args, argc, 0);
    if (zrun_val_is_string(first)) {
        banner_val = first;
    } else if (isObjectLike(first)) {
        const b_v = getProp(engine, first, "banner");
        if (!zrun_val_is_undefined(b_v) and !zrun_val_is_null(b_v)) {
            banner_val = zrun_to_string(engine, b_v);
            if (zrun_has_exception(engine)) return zrun_val_undefined();
        }
        stop_pos = getOptBoolProp(engine, first, "stopAtPositional", false);
    } else if (!zrun_val_is_undefined(first) and !zrun_val_is_null(first)) {
        return throwType(engine, "ParseArgs constructor expects a banner string or options object");
    }

    setProp(engine, this_val, KEY_BANNER, banner_val);
    setProp(engine, this_val, KEY_STOP, zrun_val_bool(stop_pos));
    setProp(engine, this_val, KEY_SPECS, zrun_new_array(engine));
    setProp(engine, this_val, KEY_REQUIRES, zrun_new_array(engine));
    setProp(engine, this_val, KEY_CONFLICTS, zrun_new_array(engine));
    return this_val;
}

fn builderBannerFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const recv = requireBuilderThis(engine, this_val) orelse return zrun_val_undefined();
    const text = zrun_to_string(engine, argAt(args, argc, 0));
    if (zrun_has_exception(engine)) return zrun_val_undefined();
    setProp(engine, recv, KEY_BANNER, text);
    return recv;
}

fn builderStopAtPositionalFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const recv = requireBuilderThis(engine, this_val) orelse return zrun_val_undefined();
    const enabled = if (argc == 0) true else zrun_to_bool(args[0]);
    setProp(engine, recv, KEY_STOP, zrun_val_bool(enabled));
    return recv;
}

fn builderAddSpec(engine: *ZRunEngine, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize, is_option: bool) ZRunValue {
    const recv = requireBuilderThis(engine, this_val) orelse return zrun_val_undefined();
    const name_s = asString(argAt(args, argc, 0)) orelse return throwType(engine, "option/flag name must be a non-empty string");
    if (name_s.len == 0) return throwType(engine, "option/flag name must be a non-empty string");

    const opts_v = argAt(args, argc, 1);
    const entry = zrun_new_object(engine);
    setProp(engine, entry, "name", newStr(engine, name_s));
    setProp(engine, entry, "kind", newStr(engine, if (is_option) "value" else "flag"));

    var has_short = false;
    var has_long = false;

    if (isObjectLike(opts_v)) {
        if (getOptCharProp(engine, opts_v, "short") catch return zrun_val_undefined()) |sc| {
            setOptChar(engine, entry, "short", sc);
            has_short = true;
        }
        const long_v = getProp(engine, opts_v, "long");
        if (!zrun_val_is_undefined(long_v) and !zrun_val_is_null(long_v)) {
            const ls = asString(long_v) orelse return throwType(engine, "opts.long must be a string");
            setProp(engine, entry, "long", newStr(engine, ls));
            has_long = true;
        }
        const help_v = getProp(engine, opts_v, "help");
        if (!zrun_val_is_undefined(help_v) and !zrun_val_is_null(help_v)) {
            const hs = zrun_to_string(engine, help_v);
            if (zrun_has_exception(engine)) return zrun_val_undefined();
            setProp(engine, entry, "help", hs);
        }
        const vn_v = getProp(engine, opts_v, "valueName");
        if (!zrun_val_is_undefined(vn_v) and !zrun_val_is_null(vn_v)) {
            const vns = zrun_to_string(engine, vn_v);
            if (zrun_has_exception(engine)) return zrun_val_undefined();
            setProp(engine, entry, "valueName", vns);
        }
    } else if (!zrun_val_is_undefined(opts_v) and !zrun_val_is_null(opts_v)) {
        return throwType(engine, "opts must be an object");
    }

    if (!has_short and !has_long) {
        const kebab = zargs_kebab(slicePtr(name_s), name_s.len);
        defer zargs_str_free(kebab);
        if (kebab.ptr == null) return zrun_val_undefined();
        setProp(engine, entry, "long", newStr(engine, zStrToSlice(kebab)));
    }

    const specs_arr = getProp(engine, recv, KEY_SPECS);
    _ = zrun_array_push(engine, specs_arr, entry);
    return recv;
}

fn builderFlagFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    return builderAddSpec(engine, this_val, args, argc, false);
}

fn builderOptionFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    return builderAddSpec(engine, this_val, args, argc, true);
}

fn builderAddRule(engine: *ZRunEngine, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize, slot_key: []const u8) ZRunValue {
    const recv = requireBuilderThis(engine, this_val) orelse return zrun_val_undefined();
    const a_v = argAt(args, argc, 0);
    const b_v = argAt(args, argc, 1);
    if (!zrun_val_is_string(a_v) or !zrun_val_is_string(b_v)) {
        return throwType(engine, "rule arguments must be option name strings");
    }
    const pair = zrun_new_array(engine);
    _ = zrun_array_push(engine, pair, a_v);
    _ = zrun_array_push(engine, pair, b_v);
    const list_arr = getProp(engine, recv, slot_key);
    _ = zrun_array_push(engine, list_arr, pair);
    return recv;
}

fn builderRequiresFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    return builderAddRule(engine, this_val, args, argc, KEY_REQUIRES);
}

fn builderConflictsFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    return builderAddRule(engine, this_val, args, argc, KEY_CONFLICTS);
}

fn buildCBuilderConfig(engine: *ZRunEngine, aa: Allocator, recv: ZRunValue) Allocator.Error!ZArgsBuilderConfig {
    const banner_opt: ?[]const u8 = if (asString(getProp(engine, recv, KEY_BANNER))) |bs| try aa.dupe(u8, bs) else null;
    const stop_pos = zrun_to_bool(getProp(engine, recv, KEY_STOP));

    const specs_arr = getProp(engine, recv, KEY_SPECS);
    const slen = zrun_array_len(specs_arr);
    const specs = try aa.alloc(ZArgsBuilderSpec, slen);
    for (0..slen) |i| {
        const item = zrun_array_get(specs_arr, i);
        const name = try aa.dupe(u8, asString(getProp(engine, item, "name")).?);
        const is_val = std.mem.eql(u8, asString(getProp(engine, item, "kind")).?, "value");
        const short_opt: u8 = if (asString(getProp(engine, item, "short"))) |sv| (if (sv.len > 0) sv[0] else 0) else 0;
        const long_opt: ?[]const u8 = if (asString(getProp(engine, item, "long"))) |lv| try aa.dupe(u8, lv) else null;
        const help_opt: ?[]const u8 = if (asString(getProp(engine, item, "help"))) |hv| try aa.dupe(u8, hv) else null;
        const vn_opt: ?[]const u8 = if (asString(getProp(engine, item, "valueName"))) |vv| try aa.dupe(u8, vv) else null;
        specs[i] = .{
            .name = toZSlice(name),
            .kind = if (is_val) ZARGS_OPT_VALUE else ZARGS_OPT_FLAG,
            .short_opt = short_opt,
            .long_opt = toOptZSlice(long_opt),
            .help = toOptZSlice(help_opt),
            .value_name = toOptZSlice(vn_opt),
        };
    }

    const req_arr = getProp(engine, recv, KEY_REQUIRES);
    const rlen = zrun_array_len(req_arr);
    const reqs = try aa.alloc(ZArgsRule, rlen);
    for (0..rlen) |i| {
        const pair = zrun_array_get(req_arr, i);
        reqs[i] = .{
            .a = toZSlice(try aa.dupe(u8, asString(zrun_array_get(pair, 0)).?)),
            .b = toZSlice(try aa.dupe(u8, asString(zrun_array_get(pair, 1)).?)),
        };
    }

    const conf_arr = getProp(engine, recv, KEY_CONFLICTS);
    const clen = zrun_array_len(conf_arr);
    const confs = try aa.alloc(ZArgsRule, clen);
    for (0..clen) |i| {
        const pair = zrun_array_get(conf_arr, i);
        confs[i] = .{
            .a = toZSlice(try aa.dupe(u8, asString(zrun_array_get(pair, 0)).?)),
            .b = toZSlice(try aa.dupe(u8, asString(zrun_array_get(pair, 1)).?)),
        };
    }

    return .{
        .banner = toOptZSlice(banner_opt),
        .stop_at_positional = stop_pos,
        .specs = if (specs.len > 0) specs.ptr else null,
        .spec_count = specs.len,
        .requires = if (reqs.len > 0) reqs.ptr else null,
        .requires_count = reqs.len,
        .conflicts = if (confs.len > 0) confs.ptr else null,
        .conflicts_count = confs.len,
    };
}

fn builderUsageFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, _: [*]const ZRunValue, _: usize) callconv(.c) ZRunValue {
    const recv = requireBuilderThis(engine, this_val) orelse return zrun_val_undefined();
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    const cfg = buildCBuilderConfig(engine, aa, recv) catch return zrun_val_undefined();
    return newOwnedZStr(engine, zargs_builder_usage(&cfg));
}

fn builderParseFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const recv = requireBuilderThis(engine, this_val) orelse return zrun_val_undefined();
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    const argv = coerceArgv(engine, aa, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const cfg = buildCBuilderConfig(engine, aa, recv) catch return zrun_val_undefined();

    const res = zargs_builder_parse(&cfg, if (argv.len > 0) argv.ptr else null, argv.len);
    defer zargs_builder_result_free(res);
    if (res.err_code != ZARGS_ERR_OK) {
        return throwDiagError(engine, aa, res.err_code, res.diag);
    }

    const out = zrun_new_object(engine);
    const flags_obj = zrun_new_object(engine);
    const options_obj = zrun_new_object(engine);
    const pos_arr = zrun_new_array(engine);

    if (res.entries) |entries| {
        for (entries[0..res.entries_len]) |e| {
            const name_s = zStrToSlice(e.name);
            if (e.kind == ZARGS_OPT_FLAG) {
                setProp(engine, flags_obj, name_s, zrun_val_bool(e.flag_val));
            } else if (e.has_value) {
                setProp(engine, options_obj, name_s, newStr(engine, zStrToSlice(e.opt_val)));
            }
        }
    }
    if (res.positionals) |pos| {
        for (pos[0..res.positionals_len]) |p| {
            _ = zrun_array_push(engine, pos_arr, newStr(engine, zStrToSlice(p)));
        }
    }

    setProp(engine, out, "flags", flags_obj);
    setProp(engine, out, "options", options_obj);
    setProp(engine, out, "positionals", pos_arr);
    return out;
}

// ============================================================================
// Tier 3: ParseArgs.parse(argv, schema) & ParseArgs.usage(schema)
// ============================================================================

fn parseValueType(engine: *ZRunEngine, raw: []const u8) ?u8 {
    if (std.mem.eql(u8, raw, "boolean") or std.mem.eql(u8, raw, "bool")) return ZARGS_VAL_BOOLEAN;
    if (std.mem.eql(u8, raw, "string")) return ZARGS_VAL_STRING;
    if (std.mem.eql(u8, raw, "int") or std.mem.eql(u8, raw, "integer")) return ZARGS_VAL_INT;
    if (std.mem.eql(u8, raw, "number") or std.mem.eql(u8, raw, "float")) return ZARGS_VAL_FLOAT;
    if (std.mem.eql(u8, raw, "enum")) return ZARGS_VAL_ENUM;
    _ = throwRange(engine, "Unknown schema value type");
    return null;
}

fn coerceDefaultValue(engine: *ZRunEngine, aa: Allocator, vt: u8, v: ZRunValue) error{ BadDefault, OutOfMemory }!ZArgsDefault {
    var out = ZArgsDefault{
        .has_default = false,
        .kind = vt,
        .bool_val = false,
        .int_val = 0,
        .float_val = 0,
        .str_val = .{ .ptr = null, .len = 0 },
    };
    if (zrun_val_is_undefined(v)) return out;
    out.has_default = true;
    switch (vt) {
        ZARGS_VAL_BOOLEAN => {
            if (!zrun_val_is_bool(v)) {
                _ = throwType(engine, "default must be a boolean");
                return error.BadDefault;
            }
            out.bool_val = zrun_val_as_bool(v);
        },
        ZARGS_VAL_STRING, ZARGS_VAL_ENUM => {
            const s = asString(v) orelse {
                _ = throwType(engine, "default must be a string");
                return error.BadDefault;
            };
            out.str_val = toZSlice(try aa.dupe(u8, s));
        },
        ZARGS_VAL_INT => {
            if (!zrun_val_is_number(v)) {
                _ = throwType(engine, "default must be an integer");
                return error.BadDefault;
            }
            const n = zrun_val_as_number(v);
            if (!std.math.isFinite(n) or @trunc(n) != n) {
                _ = throwRange(engine, "default must be a finite integer");
                return error.BadDefault;
            }
            out.int_val = @intFromFloat(n);
        },
        ZARGS_VAL_FLOAT => {
            if (!zrun_val_is_number(v)) {
                _ = throwType(engine, "default must be a number");
                return error.BadDefault;
            }
            const n = zrun_val_as_number(v);
            if (!std.math.isFinite(n)) {
                _ = throwRange(engine, "default must be finite");
                return error.BadDefault;
            }
            out.float_val = n;
        },
        else => return error.BadDefault,
    }
    return out;
}

fn coerceChoices(engine: *ZRunEngine, aa: Allocator, obj: ZRunValue) error{ BadChoices, OutOfMemory }![]const ZArgsSlice {
    const cv = getProp(engine, obj, "choices");
    if (zrun_val_is_undefined(cv) or zrun_val_is_null(cv)) return &.{};
    if (!zrun_val_is_array(cv)) {
        _ = throwType(engine, "choices must be an array of strings");
        return error.BadChoices;
    }
    const len = zrun_array_len(cv);
    const out = try aa.alloc(ZArgsSlice, len);
    for (0..len) |i| {
        const s = asString(zrun_array_get(cv, i)) orelse {
            _ = throwType(engine, "choices must contain only strings");
            return error.BadChoices;
        };
        out[i] = toZSlice(try aa.dupe(u8, s));
    }
    return out;
}

fn coerceRules(engine: *ZRunEngine, aa: Allocator, obj: ZRunValue, prop_name: []const u8) error{ BadRules, OutOfMemory }![]const ZArgsRule {
    const rv = getProp(engine, obj, prop_name);
    if (zrun_val_is_undefined(rv) or zrun_val_is_null(rv)) return &.{};
    if (!zrun_val_is_array(rv)) {
        _ = throwType(engine, "rules must be an array of [a, b] pairs");
        return error.BadRules;
    }
    const len = zrun_array_len(rv);
    const out = try aa.alloc(ZArgsRule, len);
    for (0..len) |i| {
        const pair = zrun_array_get(rv, i);
        if (!zrun_val_is_array(pair)) {
            _ = throwType(engine, "each rule must be a [a, b] string pair");
            return error.BadRules;
        }
        const a_s = asString(zrun_array_get(pair, 0)) orelse {
            _ = throwType(engine, "each rule must be a [a, b] string pair");
            return error.BadRules;
        };
        const b_s = asString(zrun_array_get(pair, 1)) orelse {
            _ = throwType(engine, "each rule must be a [a, b] string pair");
            return error.BadRules;
        };
        out[i] = .{
            .a = toZSlice(try aa.dupe(u8, a_s)),
            .b = toZSlice(try aa.dupe(u8, b_s)),
        };
    }
    return out;
}

fn coerceSchema(engine: *ZRunEngine, aa: Allocator, schema_val: ZRunValue) ?ZArgsSchema {
    if (!isObjectLike(schema_val)) {
        _ = throwType(engine, "schema must be an object");
        return null;
    }
    var schema = ZArgsSchema{
        .banner = .{ .ptr = null, .len = 0 },
        .stop_at_positional = getOptBoolProp(engine, schema_val, "stopAtPositional", false),
        .flags = null,
        .flags_len = 0,
        .positionals = null,
        .positionals_len = 0,
        .requires = null,
        .requires_len = 0,
        .conflicts = null,
        .conflicts_len = 0,
    };
    if (getOptStringProp(engine, aa, schema_val, "banner") catch return null) |b| {
        schema.banner = toZSlice(b);
    }

    const flags_v = blk: {
        const f = getProp(engine, schema_val, "flags");
        if (!zrun_val_is_undefined(f) and !zrun_val_is_null(f)) break :blk f;
        break :blk getProp(engine, schema_val, "options");
    };

    if (!zrun_val_is_undefined(flags_v) and !zrun_val_is_null(flags_v)) {
        if (!isObjectLike(flags_v)) {
            _ = throwType(engine, "schema.flags must be an object");
            return null;
        }
        const keys_arr = zrun_object_keys(engine, flags_v);
        const klen = zrun_array_len(keys_arr);
        var flist: std.ArrayList(ZArgsSchemaFlag) = .empty;
        for (0..klen) |i| {
            const k = asString(zrun_array_get(keys_arr, i)) orelse continue;
            const fv = getProp(engine, flags_v, k);
            if (!isObjectLike(fv)) {
                _ = throwType(engine, "flag specification must be an object");
                return null;
            }
            const name_dup = aa.dupe(u8, k) catch return null;
            var vt: u8 = ZARGS_VAL_BOOLEAN;
            if (getOptStringProp(engine, aa, fv, "type") catch return null) |ts| {
                vt = parseValueType(engine, ts) orelse return null;
            }
            const short_opt = (getOptCharProp(engine, fv, "short") catch return null) orelse 0;
            const long_opt = getOptStringProp(engine, aa, fv, "long") catch return null;
            const help_opt = getOptStringProp(engine, aa, fv, "help") catch return null;
            const vn_opt = getOptStringProp(engine, aa, fv, "valueName") catch return null;
            const choices = coerceChoices(engine, aa, fv) catch return null;
            const def_v = coerceDefaultValue(engine, aa, vt, getProp(engine, fv, "default")) catch return null;
            flist.append(aa, .{
                .name = toZSlice(name_dup),
                .value_type = vt,
                .short_opt = short_opt,
                .long_opt = toOptZSlice(long_opt),
                .help = toOptZSlice(help_opt),
                .value_name = toOptZSlice(vn_opt),
                .required = getOptBoolProp(engine, fv, "required", false),
                .multiple = getOptBoolProp(engine, fv, "multiple", false),
                .choices = if (choices.len > 0) choices.ptr else null,
                .choices_len = choices.len,
                .default_val = def_v,
            }) catch return null;
        }
        if (flist.items.len > 0) {
            schema.flags = flist.items.ptr;
            schema.flags_len = flist.items.len;
        }
    }

    const pos_v = getProp(engine, schema_val, "positionals");
    if (!zrun_val_is_undefined(pos_v) and !zrun_val_is_null(pos_v)) {
        if (!zrun_val_is_array(pos_v)) {
            _ = throwType(engine, "schema.positionals must be an array");
            return null;
        }
        const plen = zrun_array_len(pos_v);
        const plist = aa.alloc(ZArgsSchemaPositional, plen) catch return null;
        for (0..plen) |i| {
            const pv = zrun_array_get(pos_v, i);
            if (!isObjectLike(pv)) {
                _ = throwType(engine, "each positional spec must be an object");
                return null;
            }
            const pname = (getOptStringProp(engine, aa, pv, "name") catch return null) orelse {
                _ = throwType(engine, "positional spec requires a 'name' string");
                return null;
            };
            var vt: u8 = ZARGS_VAL_STRING;
            if (getOptStringProp(engine, aa, pv, "type") catch return null) |ts| {
                vt = parseValueType(engine, ts) orelse return null;
            }
            const help_opt = getOptStringProp(engine, aa, pv, "help") catch return null;
            const choices = coerceChoices(engine, aa, pv) catch return null;
            const def_v = coerceDefaultValue(engine, aa, vt, getProp(engine, pv, "default")) catch return null;
            plist[i] = .{
                .name = toZSlice(pname),
                .value_type = vt,
                .help = toOptZSlice(help_opt),
                .required = getOptBoolProp(engine, pv, "required", false),
                .rest = getOptBoolProp(engine, pv, "rest", false),
                .choices = if (choices.len > 0) choices.ptr else null,
                .choices_len = choices.len,
                .default_val = def_v,
            };
        }
        if (plist.len > 0) {
            schema.positionals = plist.ptr;
            schema.positionals_len = plist.len;
        }
    }

    const reqs = coerceRules(engine, aa, schema_val, "requires") catch return null;
    if (reqs.len > 0) {
        schema.requires = reqs.ptr;
        schema.requires_len = reqs.len;
    }
    const confs = coerceRules(engine, aa, schema_val, "conflicts") catch return null;
    if (confs.len > 0) {
        schema.conflicts = confs.ptr;
        schema.conflicts_len = confs.len;
    }
    return schema;
}

fn parsedValueToJS(engine: *ZRunEngine, pv: ZArgsParsedVal) ZRunValue {
    return switch (pv.kind) {
        ZARGS_VAL_BOOLEAN => zrun_val_bool(pv.bool_val),
        ZARGS_VAL_STRING => newStr(engine, zStrToSlice(pv.str_val)),
        ZARGS_VAL_INT => zrun_val_number(@floatFromInt(pv.int_val)),
        ZARGS_VAL_FLOAT => zrun_val_number(pv.float_val),
        ZARGS_VAL_LIST => blk: {
            const arr = zrun_new_array(engine);
            if (pv.list_items) |items| {
                for (items[0..pv.list_len]) |it| {
                    _ = zrun_array_push(engine, arr, parsedValueToJS(engine, it));
                }
            }
            break :blk arr;
        },
        else => zrun_val_undefined(),
    };
}

fn schemaResultToJS(engine: *ZRunEngine, res: *const ZArgsSchemaResult) ZRunValue {
    const out = zrun_new_object(engine);
    const values_obj = zrun_new_object(engine);
    if (res.values) |vals| {
        for (vals[0..res.values_len]) |nv| {
            setProp(engine, values_obj, zStrToSlice(nv.name), parsedValueToJS(engine, nv.value));
        }
    }
    const pos_obj = zrun_new_object(engine);
    if (res.positionals) |pos| {
        for (pos[0..res.positionals_len]) |nv| {
            setProp(engine, pos_obj, zStrToSlice(nv.name), parsedValueToJS(engine, nv.value));
        }
    }
    const rest_arr = zrun_new_array(engine);
    if (res.rest) |r| {
        for (r[0..res.rest_len]) |s| _ = zrun_array_push(engine, rest_arr, newStr(engine, zStrToSlice(s)));
    }
    const raw_arr = zrun_new_array(engine);
    if (res.raw_positionals) |rp| {
        for (rp[0..res.raw_positionals_len]) |s| _ = zrun_array_push(engine, raw_arr, newStr(engine, zStrToSlice(s)));
    }

    setProp(engine, out, "values", values_obj);
    setProp(engine, out, "positionals", pos_obj);
    setProp(engine, out, "rest", rest_arr);
    setProp(engine, out, "rawPositionals", raw_arr);
    return out;
}

fn staticParseFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    const argv = coerceArgv(engine, aa, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const schema = coerceSchema(engine, aa, argAt(args, argc, 1)) orelse return zrun_val_undefined();

    const res = zargs_schema_parse(&schema, if (argv.len > 0) argv.ptr else null, argv.len);
    defer zargs_schema_result_free(res);
    if (res.err_code != ZARGS_ERR_OK) {
        return throwDiagError(engine, aa, res.err_code, res.diag);
    }
    return schemaResultToJS(engine, &res);
}

fn staticUsageFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    const schema = coerceSchema(engine, aa, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    return newOwnedZStr(engine, zargs_schema_usage(&schema));
}

// ============================================================================
// Tier 4: ParseArgs.resolve / ParseArgs.run / ParseArgs.commandUsage
// ============================================================================

const JsCommandTable = struct {
    nodes: std.ArrayList(ZRunValue) = .empty,
    cmds: std.ArrayList(*ZArgsCommand) = .empty,
};

fn buildCommandTree(engine: *ZRunEngine, aa: Allocator, table: *JsCommandTable, node_val: ZRunValue, depth: u32) ?*ZArgsCommand {
    if (depth > 64) {
        _ = throwRange(engine, "Command tree nesting depth exceeded");
        return null;
    }
    if (!isObjectLike(node_val)) {
        _ = throwType(engine, "command node must be an object");
        return null;
    }
    const idx = table.nodes.items.len;
    const cmd_ptr = aa.create(ZArgsCommand) catch return null;
    table.nodes.append(aa, node_val) catch return null;
    table.cmds.append(aa, cmd_ptr) catch return null;

    const name = (getOptStringProp(engine, aa, node_val, "name") catch return null) orelse "";
    const alias = getOptStringProp(engine, aa, node_val, "alias") catch return null;
    const help = getOptStringProp(engine, aa, node_val, "help") catch return null;

    const children_v = blk: {
        const c = getProp(engine, node_val, "commands");
        if (!zrun_val_is_undefined(c) and !zrun_val_is_null(c)) break :blk c;
        break :blk getProp(engine, node_val, "children");
    };

    var children_ptr: ?[*]const ZArgsCommand = null;
    var children_len: usize = 0;
    if (!zrun_val_is_undefined(children_v) and !zrun_val_is_null(children_v)) {
        if (!zrun_val_is_array(children_v)) {
            _ = throwType(engine, "command.commands must be an array");
            return null;
        }
        const clen = zrun_array_len(children_v);
        if (clen > 0) {
            const carr = aa.alloc(ZArgsCommand, clen) catch return null;
            for (0..clen) |i| {
                const child_ptr = buildCommandTree(engine, aa, table, zrun_array_get(children_v, i), depth + 1) orelse return null;
                carr[i] = child_ptr.*;
                table.cmds.items[child_ptr.user_data] = &carr[i];
            }
            children_ptr = carr.ptr;
            children_len = carr.len;
        }
    }

    cmd_ptr.* = .{
        .name = toZSlice(name),
        .alias = toOptZSlice(alias),
        .help = toOptZSlice(help),
        .children = children_ptr,
        .children_len = children_len,
        .user_data = idx,
    };
    return cmd_ptr;
}

fn formatCommandUsage(engine: *ZRunEngine, aa: Allocator, cmd: *const ZArgsCommand, js_node: ZRunValue) ?[]const u8 {
    const cmd_name = if (cmd.name.ptr) |p| p[0..cmd.name.len] else "";
    const explicit_banner = getOptStringProp(engine, aa, js_node, "banner") catch return null;
    const banner = explicit_banner orelse if (cmd_name.len > 0)
        std.fmt.allocPrint(aa, "Usage: {s} <command>", .{cmd_name}) catch return null
    else
        "Usage: <command>";

    if (cmd.children_len > 0) {
        const u = zargs_commands_usage(cmd, toZSlice(banner));
        defer zargs_str_free(u);
        if (u.ptr == null) return null;
        return aa.dupe(u8, zStrToSlice(u)) catch null;
    }
    var schema = coerceSchema(engine, aa, js_node) orelse return null;
    if (schema.banner.ptr == null or schema.banner.len == 0) schema.banner = toZSlice(banner);
    const u = zargs_schema_usage(&schema);
    defer zargs_str_free(u);
    if (u.ptr == null) return null;
    return aa.dupe(u8, zStrToSlice(u)) catch null;
}

fn staticResolveFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    const argv = coerceArgv(engine, aa, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    var table = JsCommandTable{};
    const root_cmd = buildCommandTree(engine, aa, &table, argAt(args, argc, 1), 0) orelse return zrun_val_undefined();

    const resolved = zargs_commands_resolve(root_cmd, if (argv.len > 0) argv.ptr else null, argv.len);
    defer zargs_commands_resolved_free(resolved);
    if (resolved.err_code != ZARGS_ERR_OK) return zrun_val_undefined();

    const matched_js = table.nodes.items[resolved.user_data];
    const matched_cmd = table.cmds.items[resolved.user_data];
    const usage_text = formatCommandUsage(engine, aa, matched_cmd, matched_js) orelse return zrun_val_undefined();

    const out = zrun_new_object(engine);
    setProp(engine, out, "command", newStr(engine, zStrToSlice(resolved.command_name)));

    const path_arr = zrun_new_array(engine);
    if (resolved.path) |p| {
        for (p[0..resolved.path_len]) |seg| _ = zrun_array_push(engine, path_arr, newStr(engine, zStrToSlice(seg)));
    }
    setProp(engine, out, "path", path_arr);

    const rem_arr = zrun_new_array(engine);
    if (resolved.remaining) |r| {
        for (r[0..resolved.remaining_len]) |a| _ = zrun_array_push(engine, rem_arr, newStr(engine, zStrToSlice(a)));
    }
    setProp(engine, out, "args", rem_arr);

    setProp(engine, out, "node", matched_js);
    setProp(engine, out, "usage", newStr(engine, usage_text));
    return out;
}

fn staticRunFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    const argv = coerceArgv(engine, aa, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    var table = JsCommandTable{};
    const root_cmd = buildCommandTree(engine, aa, &table, argAt(args, argc, 1), 0) orelse return zrun_val_undefined();

    const resolved = zargs_commands_resolve(root_cmd, if (argv.len > 0) argv.ptr else null, argv.len);
    defer zargs_commands_resolved_free(resolved);
    if (resolved.err_code != ZARGS_ERR_OK) return zrun_val_undefined();

    const matched_js = table.nodes.items[resolved.user_data];
    const matched_cmd = table.cmds.items[resolved.user_data];
    const cmd_name = zStrToSlice(resolved.command_name);

    const action_v = getProp(engine, matched_js, "action");
    if (!zrun_val_is_function(action_v)) {
        const msg = std.fmt.allocPrint(aa, "Missing subcommand for '{s}'", .{cmd_name}) catch "Missing subcommand";
        const first_rem: ?[]const u8 = if (resolved.remaining != null and resolved.remaining_len > 0)
            zStrToSlice(resolved.remaining.?[0])
        else
            null;
        return throwArgsError(engine, "MISSING_SUBCOMMAND", msg, cmd_name, null, first_rem, null);
    }

    const usage_text = formatCommandUsage(engine, aa, matched_cmd, matched_js) orelse return zrun_val_undefined();
    const schema = coerceSchema(engine, aa, matched_js) orelse return zrun_val_undefined();
    const has_schema = schema.flags_len > 0 or schema.positionals_len > 0 or schema.requires_len > 0 or schema.conflicts_len > 0;

    const ctx_obj = zrun_new_object(engine);
    setProp(engine, ctx_obj, "command", newStr(engine, cmd_name));

    const path_arr = zrun_new_array(engine);
    if (resolved.path) |p| {
        for (p[0..resolved.path_len]) |seg| _ = zrun_array_push(engine, path_arr, newStr(engine, zStrToSlice(seg)));
    }
    setProp(engine, ctx_obj, "path", path_arr);

    const rem_arr = zrun_new_array(engine);
    const rem_slices = aa.alloc(ZArgsSlice, resolved.remaining_len) catch return zrun_val_undefined();
    if (resolved.remaining) |r| {
        for (r[0..resolved.remaining_len], 0..) |a, i| {
            const s = zStrToSlice(a);
            _ = zrun_array_push(engine, rem_arr, newStr(engine, s));
            rem_slices[i] = toZSlice(s);
        }
    }
    setProp(engine, ctx_obj, "args", rem_arr);
    setProp(engine, ctx_obj, "usage", newStr(engine, usage_text));

    if (has_schema) {
        const res = zargs_schema_parse(&schema, if (rem_slices.len > 0) rem_slices.ptr else null, rem_slices.len);
        defer zargs_schema_result_free(res);
        if (res.err_code != ZARGS_ERR_OK) {
            return throwDiagError(engine, aa, res.err_code, res.diag);
        }
        const parsed_js = schemaResultToJS(engine, &res);
        setProp(engine, ctx_obj, "values", getProp(engine, parsed_js, "values"));
        setProp(engine, ctx_obj, "positionals", getProp(engine, parsed_js, "positionals"));
        setProp(engine, ctx_obj, "rest", getProp(engine, parsed_js, "rest"));
        setProp(engine, ctx_obj, "rawPositionals", getProp(engine, parsed_js, "rawPositionals"));
    } else {
        setProp(engine, ctx_obj, "values", zrun_new_object(engine));
        setProp(engine, ctx_obj, "positionals", zrun_new_object(engine));
        const rest_copy = zrun_new_array(engine);
        const raw_copy = zrun_new_array(engine);
        if (resolved.remaining) |r| {
            for (r[0..resolved.remaining_len]) |a| {
                const s = zStrToSlice(a);
                _ = zrun_array_push(engine, rest_copy, newStr(engine, s));
                _ = zrun_array_push(engine, raw_copy, newStr(engine, s));
            }
        }
        setProp(engine, ctx_obj, "rest", rest_copy);
        setProp(engine, ctx_obj, "rawPositionals", raw_copy);
    }

    const call_args = [_]ZRunValue{ctx_obj};
    return zrun_call(engine, action_v, matched_js, &call_args, 1);
}

fn staticCommandUsageFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    var table = JsCommandTable{};
    const root_cmd = buildCommandTree(engine, aa, &table, argAt(args, argc, 0), 0) orelse return zrun_val_undefined();
    const path_v = argAt(args, argc, 1);

    var target_idx: usize = root_cmd.user_data;
    if (!zrun_val_is_undefined(path_v) and !zrun_val_is_null(path_v)) {
        const path_args = coerceArgv(engine, aa, path_v) orelse return zrun_val_undefined();
        const resolved = zargs_commands_resolve(root_cmd, if (path_args.len > 0) path_args.ptr else null, path_args.len);
        defer zargs_commands_resolved_free(resolved);
        if (resolved.err_code != ZARGS_ERR_OK) return zrun_val_undefined();
        target_idx = resolved.user_data;
    }

    const matched_js = table.nodes.items[target_idx];
    const matched_cmd = table.cmds.items[target_idx];
    const usage_text = formatCommandUsage(engine, aa, matched_cmd, matched_js) orelse return zrun_val_undefined();
    return newStr(engine, usage_text);
}

inline fn addFn(engine: *ZRunEngine, obj: ZRunValue, name: []const u8, arity: u16, func: ZRunNativeFn) void {
    const fn_val = zrun_new_function(engine, name.ptr, name.len, arity, func, null);
    setProp(engine, obj, name, fn_val);
}

/// Plugin entry point: registers `globalThis.ParseArgs` (all 4 tiers) + `os.argsParser`.
pub export fn zrun_plugin_args_init(engine: *ZRunEngine) callconv(.c) c_int {
    if (zrun_abi_version() != 1 or zargs_abi_version() != 1) return -1;

    const ctor = zrun_new_constructor(engine, "ParseArgs", 9, 0, parseArgsCtorFn, null);
    const simple_fn = zrun_new_function(engine, "simple", 6, 2, staticSimpleFn, null);

    setProp(engine, ctor, "simple", simple_fn);
    addFn(engine, ctor, "parse", 2, staticParseFn);
    addFn(engine, ctor, "usage", 1, staticUsageFn);
    addFn(engine, ctor, "resolve", 2, staticResolveFn);
    addFn(engine, ctor, "run", 2, staticRunFn);
    addFn(engine, ctor, "commandUsage", 1, staticCommandUsageFn);

    const proto = zrun_function_prototype(engine, ctor);
    if (zrun_val_is_object(proto)) {
        setProp(engine, proto, "constructor", ctor);
        addFn(engine, proto, "banner", 1, builderBannerFn);
        addFn(engine, proto, "stopAtPositional", 1, builderStopAtPositionalFn);
        addFn(engine, proto, "flag", 2, builderFlagFn);
        addFn(engine, proto, "option", 2, builderOptionFn);
        addFn(engine, proto, "requires", 2, builderRequiresFn);
        addFn(engine, proto, "conflicts", 2, builderConflictsFn);
        addFn(engine, proto, "parse", 1, builderParseFn);
        addFn(engine, proto, "usage", 0, builderUsageFn);
    }

    if (zrun_define_global(engine, "ParseArgs", 9, ctor) != 0) return -1;

    const os_val = zrun_get_global(engine, "os", 2);
    if (zrun_val_is_object(os_val)) {
        const ap = zrun_new_object(engine);
        setProp(engine, ap, "simple", simple_fn);
        setProp(engine, os_val, "argsParser", ap);
    }
    return 0;
}
