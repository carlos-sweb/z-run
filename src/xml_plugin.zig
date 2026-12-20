//! z-run Plugin C-ABI adapter for `z-xml` (W3C XML 1.0 Fifth Edition).
//!
//! Links against precompiled `libzxml` without coupling `z-xml` to `z-run`.
//!
//! Exports `zrun_plugin_xml_init(engine)` registering `globalThis.XML`:
//!   - `XML.parse(input)` -> root element `{ type: "element", name, attrs, children }`
//!   - `XML.validate(input)` -> `boolean`
//!   - `XML.format(input, opts?)` -> well-formed XML 1.0 `string` (`opts: { indent?, declaration? }`)
//!   - `XML.stringify(input, opts?)` -> alias of `format`
//!   - `XML.version()` -> `string`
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
extern fn zrun_val_is_undefined(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_null(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_number(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_as_number(v: ZRunValue) callconv(.c) f64;
extern fn zrun_val_is_string(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_object(v: ZRunValue) callconv(.c) bool;
extern fn zrun_to_bool(v: ZRunValue) callconv(.c) bool;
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

extern fn zrun_val_bool(b: bool) callconv(.c) ZRunValue;
extern fn zrun_val_number(n: f64) callconv(.c) ZRunValue;
extern fn zrun_new_typed_error(engine: *ZRunEngine, kind: u32, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_value(engine: *ZRunEngine, val: ZRunValue) callconv(.c) ZRunValue;

// --- z-xml C-ABI v1 imports (matching include/zxml.h 1:1) ---
const ZXmlDocument = opaque {};
const ZXmlNode = opaque {};

const ZXmlStr = extern struct {
    ptr: ?[*]const u8,
    len: usize,
};

const ZXmlErrorInfo = extern struct {
    code: u32,
    name: [*:0]const u8,
    message: [*:0]const u8,
    offset: usize,
    line: u32,
    column: u32,
};

const ZXML_NODE_ELEMENT: u32 = 0;
const ZXML_NODE_TEXT: u32 = 1;
const ZXML_NODE_CDATA: u32 = 2;
const ZXML_NODE_COMMENT: u32 = 3;
const ZXML_NODE_PI: u32 = 4;

const ZXML_ERR_INPUT_TOO_LARGE: u32 = 1;
const ZXML_ERR_DEPTH_LIMIT_EXCEEDED: u32 = 20;
const ZXML_ERR_NODE_LIMIT_EXCEEDED: u32 = 21;
const ZXML_ERR_ENTITY_EXPANSION_LIMIT_EXCEEDED: u32 = 22;
const ZXML_ERR_OUT_OF_MEMORY: u32 = 24;
const ZXML_ERR_INVALID_ARGUMENT: u32 = 25;

extern fn zxml_version() callconv(.c) [*:0]const u8;
extern fn zxml_last_error_info(out: ?*ZXmlErrorInfo) callconv(.c) bool;
extern fn zxml_validate(input: ?[*]const u8, input_len: usize) callconv(.c) bool;
extern fn zxml_parse(input: ?[*]const u8, input_len: usize) callconv(.c) ?*ZXmlDocument;
extern fn zxml_free(doc: ?*ZXmlDocument) callconv(.c) void;
extern fn zxml_stringify(doc: ?*const ZXmlDocument, indent_spaces: usize, include_decl: bool) callconv(.c) ZXmlStr;
extern fn zxml_string_free(s: ZXmlStr) callconv(.c) void;
extern fn zxml_doc_root(doc: ?*const ZXmlDocument) callconv(.c) ?*const ZXmlNode;
extern fn zxml_node_kind(node: ?*const ZXmlNode) callconv(.c) u32;
extern fn zxml_node_name(node: ?*const ZXmlNode) callconv(.c) ZXmlStr;
extern fn zxml_node_data(node: ?*const ZXmlNode) callconv(.c) ZXmlStr;
extern fn zxml_node_attr_count(node: ?*const ZXmlNode) callconv(.c) usize;
extern fn zxml_node_attr_name(node: ?*const ZXmlNode, index: usize) callconv(.c) ZXmlStr;
extern fn zxml_node_attr_value(node: ?*const ZXmlNode, index: usize) callconv(.c) ZXmlStr;
extern fn zxml_node_child_count(node: ?*const ZXmlNode) callconv(.c) usize;
extern fn zxml_node_child_at(node: ?*const ZXmlNode, index: usize) callconv(.c) ?*const ZXmlNode;

inline fn makeStr(engine: *ZRunEngine, s: []const u8) ZRunValue {
    return zrun_new_string(engine, s.ptr, s.len);
}

inline fn xmlStrSlice(s: ZXmlStr) []const u8 {
    if (s.len == 0) return "";
    const p = s.ptr orelse return "";
    return p[0..s.len];
}

inline fn setProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8, val: ZRunValue) void {
    _ = zrun_set_prop(engine, obj, key.ptr, key.len, val);
}

fn xmlErrKind(code: u32) u32 {
    return switch (code) {
        ZXML_ERR_INPUT_TOO_LARGE, ZXML_ERR_DEPTH_LIMIT_EXCEEDED, ZXML_ERR_NODE_LIMIT_EXCEEDED, ZXML_ERR_ENTITY_EXPANSION_LIMIT_EXCEEDED, ZXML_ERR_OUT_OF_MEMORY => ZRUN_ERR_RANGE,
        ZXML_ERR_INVALID_ARGUMENT => ZRUN_ERR_TYPE,
        else => ZRUN_ERR_SYNTAX,
    };
}

fn throwTypeErr(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    const err = zrun_new_typed_error(engine, ZRUN_ERR_TYPE, msg.ptr, msg.len);
    setProp(engine, err, "code", makeStr(engine, "INVALID_ARGUMENT"));
    setProp(engine, err, "format", makeStr(engine, "xml"));
    return zrun_throw_value(engine, err);
}

fn throwXmlErr(engine: *ZRunEngine, fallback_msg: []const u8) ZRunValue {
    var info: ZXmlErrorInfo = undefined;
    if (zxml_last_error_info(&info)) {
        const msg = std.mem.span(info.message);
        const name = std.mem.span(info.name);
        const err = zrun_new_typed_error(engine, xmlErrKind(info.code), msg.ptr, msg.len);
        setProp(engine, err, "code", makeStr(engine, name));
        setProp(engine, err, "format", makeStr(engine, "xml"));
        if (info.line > 0) {
            setProp(engine, err, "line", zrun_val_number(@floatFromInt(info.line)));
            setProp(engine, err, "column", zrun_val_number(@floatFromInt(info.column)));
            setProp(engine, err, "offset", zrun_val_number(@floatFromInt(info.offset)));
        }
        return zrun_throw_value(engine, err);
    }
    const err = zrun_new_typed_error(engine, ZRUN_ERR_SYNTAX, fallback_msg.ptr, fallback_msg.len);
    setProp(engine, err, "code", makeStr(engine, "UNEXPECTED_TOKEN"));
    setProp(engine, err, "format", makeStr(engine, "xml"));
    return zrun_throw_value(engine, err);
}

fn readStringArg(v: ZRunValue) ?[]const u8 {
    if (!zrun_val_is_string(v)) return null;
    var len: usize = 0;
    const ptr = zrun_string_slice(v, &len) orelse return "";
    return ptr[0..len];
}

fn convertNode(engine: *ZRunEngine, node: *const ZXmlNode) ZRunValue {
    const obj = zrun_new_object(engine);
    const k = zxml_node_kind(node);
    switch (k) {
        ZXML_NODE_ELEMENT => {
            setProp(engine, obj, "type", makeStr(engine, "element"));
            setProp(engine, obj, "name", makeStr(engine, xmlStrSlice(zxml_node_name(node))));

            const attrs_obj = zrun_new_object(engine);
            const attr_count = zxml_node_attr_count(node);
            for (0..attr_count) |i| {
                const aname = xmlStrSlice(zxml_node_attr_name(node, i));
                const aval = xmlStrSlice(zxml_node_attr_value(node, i));
                setProp(engine, attrs_obj, aname, makeStr(engine, aval));
            }
            setProp(engine, obj, "attrs", attrs_obj);

            const children_arr = zrun_new_array(engine);
            const child_count = zxml_node_child_count(node);
            for (0..child_count) |i| {
                if (zxml_node_child_at(node, i)) |ch| {
                    _ = zrun_array_push(engine, children_arr, convertNode(engine, ch));
                }
            }
            setProp(engine, obj, "children", children_arr);
        },
        ZXML_NODE_TEXT => {
            setProp(engine, obj, "type", makeStr(engine, "text"));
            setProp(engine, obj, "data", makeStr(engine, xmlStrSlice(zxml_node_data(node))));
        },
        ZXML_NODE_CDATA => {
            setProp(engine, obj, "type", makeStr(engine, "cdata"));
            setProp(engine, obj, "data", makeStr(engine, xmlStrSlice(zxml_node_data(node))));
        },
        ZXML_NODE_COMMENT => {
            setProp(engine, obj, "type", makeStr(engine, "comment"));
            setProp(engine, obj, "data", makeStr(engine, xmlStrSlice(zxml_node_data(node))));
        },
        ZXML_NODE_PI => {
            setProp(engine, obj, "type", makeStr(engine, "pi"));
            setProp(engine, obj, "name", makeStr(engine, xmlStrSlice(zxml_node_name(node))));
            setProp(engine, obj, "data", makeStr(engine, xmlStrSlice(zxml_node_data(node))));
        },
        else => {
            setProp(engine, obj, "type", makeStr(engine, "unknown"));
        },
    }
    return obj;
}

const FormatOpts = struct {
    indent: usize = 0,
    declaration: bool = false,
};

fn readFormatOpts(engine: *ZRunEngine, args: [*]const ZRunValue, argc: usize) FormatOpts {
    var out = FormatOpts{};
    if (argc < 2 or zrun_val_is_undefined(args[1]) or zrun_val_is_null(args[1])) return out;
    if (zrun_val_is_number(args[1])) {
        const n = zrun_val_as_number(args[1]);
        if (n > 0 and !std.math.isNan(n)) out.indent = @min(@as(usize, @intFromFloat(n)), 64);
        return out;
    }
    if (zrun_val_is_object(args[1])) {
        const ind = zrun_get_prop(engine, args[1], "indent", 6);
        if (zrun_val_is_number(ind)) {
            const n = zrun_val_as_number(ind);
            if (n > 0 and !std.math.isNan(n)) out.indent = @min(@as(usize, @intFromFloat(n)), 64);
        }
        const decl = zrun_get_prop(engine, args[1], "declaration", 11);
        if (!zrun_val_is_undefined(decl)) out.declaration = zrun_to_bool(decl);
    }
    return out;
}

fn xmlValidateFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    if (argc < 1) return throwTypeErr(engine, "XML.validate requires a string argument");
    const input = readStringArg(args[0]) orelse return throwTypeErr(engine, "XML.validate argument must be a string");
    return zrun_val_bool(zxml_validate(input.ptr, input.len));
}

fn xmlParseFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    if (argc < 1) return throwTypeErr(engine, "XML.parse requires a string argument");
    const input = readStringArg(args[0]) orelse return throwTypeErr(engine, "XML.parse argument must be a string");

    const doc = zxml_parse(input.ptr, input.len) orelse return throwXmlErr(engine, "XML.parse: malformed W3C XML 1.0 input");
    defer zxml_free(doc);

    const root = zxml_doc_root(doc) orelse return throwXmlErr(engine, "XML.parse: missing root element");
    return convertNode(engine, root);
}

fn xmlFormatFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    if (argc < 1) return throwTypeErr(engine, "XML.format requires a string argument");
    const input = readStringArg(args[0]) orelse return throwTypeErr(engine, "XML.format argument must be a string");
    const opts = readFormatOpts(engine, args, argc);

    const doc = zxml_parse(input.ptr, input.len) orelse return throwXmlErr(engine, "XML.format: malformed W3C XML 1.0 input");
    defer zxml_free(doc);

    const out = zxml_stringify(doc, opts.indent, opts.declaration);
    if (out.ptr == null) return throwXmlErr(engine, "XML.format: serialization failed");
    defer zxml_string_free(out);
    return makeStr(engine, xmlStrSlice(out));
}

fn xmlVersionFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    _: [*]const ZRunValue,
    _: usize,
) callconv(.c) ZRunValue {
    const v = std.mem.span(zxml_version());
    return makeStr(engine, v);
}

pub export fn zrun_plugin_xml_init(engine: *ZRunEngine) callconv(.c) c_int {
    const ns = zrun_new_object(engine);

    const parse_fn = zrun_new_function(engine, "parse", 5, 1, xmlParseFn, null);
    setProp(engine, ns, "parse", parse_fn);

    const validate_fn = zrun_new_function(engine, "validate", 8, 1, xmlValidateFn, null);
    setProp(engine, ns, "validate", validate_fn);

    const format_fn = zrun_new_function(engine, "format", 6, 2, xmlFormatFn, null);
    setProp(engine, ns, "format", format_fn);
    setProp(engine, ns, "stringify", format_fn);

    const version_fn = zrun_new_function(engine, "version", 7, 0, xmlVersionFn, null);
    setProp(engine, ns, "version", version_fn);

    return zrun_define_global(engine, "XML", 3, ns);
}
