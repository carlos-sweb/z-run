//! z-run Plugin C-ABI adapter for `z-kdl` (KDL v2.0.0).
//!
//! Links against precompiled `libzkdl` without coupling `z-kdl` to `z-run`.
//!
//! Exports `zrun_plugin_kdl_init(engine)` registering `globalThis.KDL`:
//!   - `KDL.parse(input)` -> `Array<{ name, type, args, props, children }>`
//!   - `KDL.validate(input)` -> `boolean`
//!   - `KDL.stringify(inputOrNodes, opts?)` -> canonical KDL v2.0.0 `string`
//!   - `KDL.format(input, opts?)` -> canonical KDL v2.0.0 `string`
//!   - `KDL.version()` -> `string`
const std = @import("std");

pub const ZRunEngine = opaque {};
pub const ZRunValue = u64;
pub const ZRunNativeFn = *const fn (
    engine: *ZRunEngine,
    user_ctx: ?*anyopaque,
    this_val: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue;

// --- z-run C-ABI imports ---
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
extern fn zrun_string_slice(v: ZRunValue, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zrun_new_string(engine: *ZRunEngine, ptr: [*]const u8, len: usize) callconv(.c) ZRunValue;
extern fn zrun_new_object(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_set_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_get_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize) callconv(.c) ZRunValue;
extern fn zrun_new_array(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_array_push(engine: *ZRunEngine, arr: ZRunValue, val: ZRunValue) callconv(.c) c_int;
const ZRUN_ERR_TYPE: u32 = 1;
const ZRUN_ERR_RANGE: u32 = 2;
const ZRUN_ERR_SYNTAX: u32 = 3;

extern fn zrun_new_typed_error(engine: *ZRunEngine, kind: u32, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_value(engine: *ZRunEngine, val: ZRunValue) callconv(.c) ZRunValue;

// --- z-kdl C-ABI v1 imports (matching include/zkdl.h 1:1) ---
const ZKdlDocument = opaque {};
const ZKdlNode = opaque {};

const ZKdlStr = extern struct {
    ptr: ?[*]const u8,
    len: usize,
};

const ZKdlErrorInfo = extern struct {
    code: u32,
    name: [*:0]const u8,
    message: [*:0]const u8,
    offset: usize,
    line: u32,
    column: u32,
};

const ZKDL_VAL_STRING: u32 = 0;
const ZKDL_VAL_INTEGER: u32 = 1;
const ZKDL_VAL_FLOAT: u32 = 2;
const ZKDL_VAL_BOOL: u32 = 3;
const ZKDL_VAL_NULL: u32 = 4;
const ZKDL_VAL_INF: u32 = 5;
const ZKDL_VAL_NEG_INF: u32 = 6;
const ZKDL_VAL_NAN: u32 = 7;

const ZKDL_ERR_INPUT_TOO_LARGE: u32 = 1;
const ZKDL_ERR_DEPTH_LIMIT_EXCEEDED: u32 = 14;
const ZKDL_ERR_NODE_LIMIT_EXCEEDED: u32 = 15;
const ZKDL_ERR_OUT_OF_MEMORY: u32 = 16;
const ZKDL_ERR_INVALID_ARGUMENT: u32 = 17;

extern fn zkdl_version() callconv(.c) [*:0]const u8;
extern fn zkdl_last_error_info(out: ?*ZKdlErrorInfo) callconv(.c) bool;
extern fn zkdl_validate(input: ?[*]const u8, input_len: usize) callconv(.c) bool;
extern fn zkdl_parse(input: ?[*]const u8, input_len: usize) callconv(.c) ?*ZKdlDocument;
extern fn zkdl_free(doc: ?*ZKdlDocument) callconv(.c) void;
extern fn zkdl_stringify(doc: ?*const ZKdlDocument, indent_spaces: usize) callconv(.c) ZKdlStr;
extern fn zkdl_string_free(s: ZKdlStr) callconv(.c) void;
extern fn zkdl_doc_node_count(doc: ?*const ZKdlDocument) callconv(.c) usize;
extern fn zkdl_doc_node_at(doc: ?*const ZKdlDocument, index: usize) callconv(.c) ?*const ZKdlNode;
extern fn zkdl_node_name(node: ?*const ZKdlNode) callconv(.c) ZKdlStr;
extern fn zkdl_node_type(node: ?*const ZKdlNode) callconv(.c) ZKdlStr;
extern fn zkdl_node_arg_count(node: ?*const ZKdlNode) callconv(.c) usize;
extern fn zkdl_node_prop_count(node: ?*const ZKdlNode) callconv(.c) usize;
extern fn zkdl_node_child_count(node: ?*const ZKdlNode) callconv(.c) usize;
extern fn zkdl_node_child_at(node: ?*const ZKdlNode, index: usize) callconv(.c) ?*const ZKdlNode;
extern fn zkdl_node_arg_kind(node: ?*const ZKdlNode, index: usize) callconv(.c) u32;
extern fn zkdl_node_arg_str(node: ?*const ZKdlNode, index: usize) callconv(.c) ZKdlStr;
extern fn zkdl_node_arg_bool(node: ?*const ZKdlNode, index: usize) callconv(.c) bool;
extern fn zkdl_node_arg_i64(node: ?*const ZKdlNode, index: usize) callconv(.c) i64;
extern fn zkdl_node_arg_f64(node: ?*const ZKdlNode, index: usize) callconv(.c) f64;
extern fn zkdl_node_prop_key(node: ?*const ZKdlNode, index: usize) callconv(.c) ZKdlStr;
extern fn zkdl_node_prop_kind(node: ?*const ZKdlNode, index: usize) callconv(.c) u32;
extern fn zkdl_node_prop_str(node: ?*const ZKdlNode, index: usize) callconv(.c) ZKdlStr;
extern fn zkdl_node_prop_bool(node: ?*const ZKdlNode, index: usize) callconv(.c) bool;
extern fn zkdl_node_prop_i64(node: ?*const ZKdlNode, index: usize) callconv(.c) i64;
extern fn zkdl_node_prop_f64(node: ?*const ZKdlNode, index: usize) callconv(.c) f64;

inline fn makeStr(engine: *ZRunEngine, s: []const u8) ZRunValue {
    return zrun_new_string(engine, s.ptr, s.len);
}

inline fn kdlStrSlice(s: ZKdlStr) []const u8 {
    if (s.len == 0) return "";
    const p = s.ptr orelse return "";
    return p[0..s.len];
}

inline fn setProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8, val: ZRunValue) void {
    _ = zrun_set_prop(engine, obj, key.ptr, key.len, val);
}

fn kdlErrKind(code: u32) u32 {
    return switch (code) {
        ZKDL_ERR_INPUT_TOO_LARGE, ZKDL_ERR_DEPTH_LIMIT_EXCEEDED, ZKDL_ERR_NODE_LIMIT_EXCEEDED, ZKDL_ERR_OUT_OF_MEMORY => ZRUN_ERR_RANGE,
        ZKDL_ERR_INVALID_ARGUMENT => ZRUN_ERR_TYPE,
        else => ZRUN_ERR_SYNTAX,
    };
}

fn throwTypeErr(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    const err = zrun_new_typed_error(engine, ZRUN_ERR_TYPE, msg.ptr, msg.len);
    setProp(engine, err, "code", makeStr(engine, "INVALID_ARGUMENT"));
    setProp(engine, err, "format", makeStr(engine, "kdl"));
    return zrun_throw_value(engine, err);
}

fn throwKdlErr(engine: *ZRunEngine, fallback_msg: []const u8) ZRunValue {
    var info: ZKdlErrorInfo = undefined;
    if (zkdl_last_error_info(&info)) {
        const msg = std.mem.span(info.message);
        const name = std.mem.span(info.name);
        const err = zrun_new_typed_error(engine, kdlErrKind(info.code), msg.ptr, msg.len);
        setProp(engine, err, "code", makeStr(engine, name));
        setProp(engine, err, "format", makeStr(engine, "kdl"));
        if (info.line > 0) {
            setProp(engine, err, "line", zrun_val_number(@floatFromInt(info.line)));
            setProp(engine, err, "column", zrun_val_number(@floatFromInt(info.column)));
            setProp(engine, err, "offset", zrun_val_number(@floatFromInt(info.offset)));
        }
        return zrun_throw_value(engine, err);
    }
    const err = zrun_new_typed_error(engine, ZRUN_ERR_SYNTAX, fallback_msg.ptr, fallback_msg.len);
    setProp(engine, err, "code", makeStr(engine, "UNEXPECTED_TOKEN"));
    setProp(engine, err, "format", makeStr(engine, "kdl"));
    return zrun_throw_value(engine, err);
}

fn readStringArg(v: ZRunValue) ?[]const u8 {
    if (!zrun_val_is_string(v)) return null;
    var len: usize = 0;
    const ptr = zrun_string_slice(v, &len) orelse return "";
    return ptr[0..len];
}

fn convertArgVal(engine: *ZRunEngine, node: *const ZKdlNode, idx: usize) ZRunValue {
    return switch (zkdl_node_arg_kind(node, idx)) {
        ZKDL_VAL_STRING => makeStr(engine, kdlStrSlice(zkdl_node_arg_str(node, idx))),
        ZKDL_VAL_INTEGER => zrun_val_number(@floatFromInt(zkdl_node_arg_i64(node, idx))),
        ZKDL_VAL_FLOAT => zrun_val_number(zkdl_node_arg_f64(node, idx)),
        ZKDL_VAL_BOOL => zrun_val_bool(zkdl_node_arg_bool(node, idx)),
        ZKDL_VAL_NULL => zrun_val_null(),
        ZKDL_VAL_INF => zrun_val_number(std.math.inf(f64)),
        ZKDL_VAL_NEG_INF => zrun_val_number(-std.math.inf(f64)),
        ZKDL_VAL_NAN => zrun_val_number(std.math.nan(f64)),
        else => zrun_val_null(),
    };
}

fn convertPropVal(engine: *ZRunEngine, node: *const ZKdlNode, idx: usize) ZRunValue {
    return switch (zkdl_node_prop_kind(node, idx)) {
        ZKDL_VAL_STRING => makeStr(engine, kdlStrSlice(zkdl_node_prop_str(node, idx))),
        ZKDL_VAL_INTEGER => zrun_val_number(@floatFromInt(zkdl_node_prop_i64(node, idx))),
        ZKDL_VAL_FLOAT => zrun_val_number(zkdl_node_prop_f64(node, idx)),
        ZKDL_VAL_BOOL => zrun_val_bool(zkdl_node_prop_bool(node, idx)),
        ZKDL_VAL_NULL => zrun_val_null(),
        ZKDL_VAL_INF => zrun_val_number(std.math.inf(f64)),
        ZKDL_VAL_NEG_INF => zrun_val_number(-std.math.inf(f64)),
        ZKDL_VAL_NAN => zrun_val_number(std.math.nan(f64)),
        else => zrun_val_null(),
    };
}

fn convertNode(engine: *ZRunEngine, node: *const ZKdlNode) ZRunValue {
    const obj = zrun_new_object(engine);

    const name = kdlStrSlice(zkdl_node_name(node));
    setProp(engine, obj, "name", makeStr(engine, name));

    const ty_raw = zkdl_node_type(node);
    setProp(engine, obj, "type", if (ty_raw.ptr != null) makeStr(engine, kdlStrSlice(ty_raw)) else zrun_val_null());

    const args_arr = zrun_new_array(engine);
    const arg_count = zkdl_node_arg_count(node);
    for (0..arg_count) |i| {
        _ = zrun_array_push(engine, args_arr, convertArgVal(engine, node, i));
    }
    setProp(engine, obj, "args", args_arr);

    const props_obj = zrun_new_object(engine);
    const prop_count = zkdl_node_prop_count(node);
    for (0..prop_count) |i| {
        const key = kdlStrSlice(zkdl_node_prop_key(node, i));
        setProp(engine, props_obj, key, convertPropVal(engine, node, i));
    }
    setProp(engine, obj, "props", props_obj);

    const children_arr = zrun_new_array(engine);
    const child_count = zkdl_node_child_count(node);
    for (0..child_count) |i| {
        if (zkdl_node_child_at(node, i)) |ch| {
            _ = zrun_array_push(engine, children_arr, convertNode(engine, ch));
        }
    }
    setProp(engine, obj, "children", children_arr);

    return obj;
}

fn readIndentOpt(engine: *ZRunEngine, args: [*]const ZRunValue, argc: usize) usize {
    if (argc < 2 or zrun_val_is_undefined(args[1]) or zrun_val_is_null(args[1])) return 4;
    if (zrun_val_is_number(args[1])) {
        const n = zrun_val_as_number(args[1]);
        if (n <= 0 or std.math.isNan(n)) return 0;
        return @min(@as(usize, @intFromFloat(n)), 64);
    }
    if (zrun_val_is_object(args[1])) {
        const v = zrun_get_prop(engine, args[1], "indent", 6);
        if (zrun_val_is_number(v)) {
            const n = zrun_val_as_number(v);
            if (n <= 0 or std.math.isNan(n)) return 0;
            return @min(@as(usize, @intFromFloat(n)), 64);
        }
    }
    return 4;
}

fn kdlValidateFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    if (argc < 1) return throwTypeErr(engine, "KDL.validate requires a string argument");
    const input = readStringArg(args[0]) orelse return throwTypeErr(engine, "KDL.validate argument must be a string");
    return zrun_val_bool(zkdl_validate(input.ptr, input.len));
}

fn kdlParseFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    if (argc < 1) return throwTypeErr(engine, "KDL.parse requires a string argument");
    const input = readStringArg(args[0]) orelse return throwTypeErr(engine, "KDL.parse argument must be a string");

    const doc = zkdl_parse(input.ptr, input.len) orelse return throwKdlErr(engine, "KDL.parse: invalid KDL v2.0.0 input");
    defer zkdl_free(doc);

    const arr = zrun_new_array(engine);
    const count = zkdl_doc_node_count(doc);
    for (0..count) |i| {
        if (zkdl_doc_node_at(doc, i)) |node| {
            _ = zrun_array_push(engine, arr, convertNode(engine, node));
        }
    }
    return arr;
}

fn kdlFormatFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    if (argc < 1) return throwTypeErr(engine, "KDL.format requires a string argument");
    const input = readStringArg(args[0]) orelse return throwTypeErr(engine, "KDL.format argument must be a string");
    const indent = readIndentOpt(engine, args, argc);

    const doc = zkdl_parse(input.ptr, input.len) orelse return throwKdlErr(engine, "KDL.format: invalid KDL v2.0.0 input");
    defer zkdl_free(doc);

    const out = zkdl_stringify(doc, indent);
    if (out.ptr == null) return throwKdlErr(engine, "KDL.format: serialization failed");
    defer zkdl_string_free(out);
    return makeStr(engine, kdlStrSlice(out));
}

fn kdlVersionFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    _: [*]const ZRunValue,
    _: usize,
) callconv(.c) ZRunValue {
    const v = std.mem.span(zkdl_version());
    return makeStr(engine, v);
}

pub export fn zrun_plugin_kdl_init(engine: *ZRunEngine) callconv(.c) c_int {
    const ns = zrun_new_object(engine);

    const parse_fn = zrun_new_function(engine, "parse", 5, 1, kdlParseFn, null);
    setProp(engine, ns, "parse", parse_fn);

    const validate_fn = zrun_new_function(engine, "validate", 8, 1, kdlValidateFn, null);
    setProp(engine, ns, "validate", validate_fn);

    const format_fn = zrun_new_function(engine, "format", 6, 2, kdlFormatFn, null);
    setProp(engine, ns, "format", format_fn);
    setProp(engine, ns, "stringify", format_fn);

    const version_fn = zrun_new_function(engine, "version", 7, 0, kdlVersionFn, null);
    setProp(engine, ns, "version", version_fn);

    return zrun_define_global(engine, "KDL", 3, ns);
}
