//! z-run Plugin C-ABI adapter for `z-md` (CommonMark 0.31.2).
//!
//! Links against precompiled `libzmd` without coupling `z-md` to `z-run`.
//!
//! Exports `zrun_plugin_md_init(engine)` registering `globalThis.Markdown`:
//!   - `Markdown.toHtml(input, opts?)` -> HTML5 `string` (`opts: { safe?: boolean }`)
//!   - `Markdown.render(input, opts?)` -> alias of `toHtml`
//!   - `Markdown.parse(input)` -> CommonMark AST object `{ type, children, ... }`
//!   - `Markdown.version()` -> `string`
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
extern fn zrun_val_bool(b: bool) callconv(.c) ZRunValue;
extern fn zrun_val_number(n: f64) callconv(.c) ZRunValue;
extern fn zrun_val_is_undefined(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_null(v: ZRunValue) callconv(.c) bool;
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
const ZRUN_ERR_GENERIC: u32 = 0;
const ZRUN_ERR_TYPE: u32 = 1;
const ZRUN_ERR_RANGE: u32 = 2;

extern fn zrun_new_typed_error(engine: *ZRunEngine, kind: u32, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_value(engine: *ZRunEngine, val: ZRunValue) callconv(.c) ZRunValue;

// --- z-md C-ABI v1 imports (matching include/zmd.h 1:1) ---
const ZMdDocument = opaque {};
const ZMdNode = opaque {};

const ZMdStr = extern struct {
    ptr: ?[*]const u8,
    len: usize,
};

const ZMdErrorInfo = extern struct {
    code: u32,
    name: [*:0]const u8,
    message: [*:0]const u8,
    offset: usize,
    line: u32,
    column: u32,
};

const ZMD_ERR_INPUT_TOO_LARGE: u32 = 1;
const ZMD_ERR_NODE_LIMIT_EXCEEDED: u32 = 2;
const ZMD_ERR_DEPTH_LIMIT_EXCEEDED: u32 = 3;
const ZMD_ERR_OUT_OF_MEMORY: u32 = 4;
const ZMD_ERR_INVALID_ARGUMENT: u32 = 5;

extern fn zmd_version() callconv(.c) [*:0]const u8;
extern fn zmd_last_error_info(out: ?*ZMdErrorInfo) callconv(.c) bool;
extern fn zmd_to_html(input: ?[*]const u8, input_len: usize, safe_mode: bool) callconv(.c) ZMdStr;
extern fn zmd_string_free(s: ZMdStr) callconv(.c) void;
extern fn zmd_parse(input: ?[*]const u8, input_len: usize) callconv(.c) ?*ZMdDocument;
extern fn zmd_free(doc: ?*ZMdDocument) callconv(.c) void;
extern fn zmd_doc_root(doc: ?*const ZMdDocument) callconv(.c) ?*const ZMdNode;
extern fn zmd_node_kind(node: ?*const ZMdNode) callconv(.c) u32;
extern fn zmd_node_first_child(node: ?*const ZMdNode) callconv(.c) ?*const ZMdNode;
extern fn zmd_node_next(node: ?*const ZMdNode) callconv(.c) ?*const ZMdNode;
extern fn zmd_node_literal(node: ?*const ZMdNode) callconv(.c) ZMdStr;
extern fn zmd_node_url(node: ?*const ZMdNode) callconv(.c) ZMdStr;
extern fn zmd_node_title(node: ?*const ZMdNode) callconv(.c) ZMdStr;
extern fn zmd_node_info(node: ?*const ZMdNode) callconv(.c) ZMdStr;
extern fn zmd_node_heading_level(node: ?*const ZMdNode) callconv(.c) u8;
extern fn zmd_node_list_ordered(node: ?*const ZMdNode) callconv(.c) bool;
extern fn zmd_node_list_tight(node: ?*const ZMdNode) callconv(.c) bool;
extern fn zmd_node_list_start(node: ?*const ZMdNode) callconv(.c) u32;

inline fn makeStr(engine: *ZRunEngine, s: []const u8) ZRunValue {
    return zrun_new_string(engine, s.ptr, s.len);
}

inline fn mdStrSlice(s: ZMdStr) []const u8 {
    if (s.len == 0) return "";
    const p = s.ptr orelse return "";
    return p[0..s.len];
}

inline fn setProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8, val: ZRunValue) void {
    _ = zrun_set_prop(engine, obj, key.ptr, key.len, val);
}

fn mdErrKind(code: u32) u32 {
    return switch (code) {
        ZMD_ERR_INPUT_TOO_LARGE, ZMD_ERR_NODE_LIMIT_EXCEEDED, ZMD_ERR_DEPTH_LIMIT_EXCEEDED, ZMD_ERR_OUT_OF_MEMORY => ZRUN_ERR_RANGE,
        ZMD_ERR_INVALID_ARGUMENT => ZRUN_ERR_TYPE,
        else => ZRUN_ERR_GENERIC,
    };
}

fn throwTypeErr(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    const err = zrun_new_typed_error(engine, ZRUN_ERR_TYPE, msg.ptr, msg.len);
    setProp(engine, err, "code", makeStr(engine, "INVALID_ARGUMENT"));
    setProp(engine, err, "format", makeStr(engine, "markdown"));
    return zrun_throw_value(engine, err);
}

fn throwMdErr(engine: *ZRunEngine, fallback_msg: []const u8) ZRunValue {
    var info: ZMdErrorInfo = undefined;
    if (zmd_last_error_info(&info)) {
        const msg = std.mem.span(info.message);
        const name = std.mem.span(info.name);
        const err = zrun_new_typed_error(engine, mdErrKind(info.code), msg.ptr, msg.len);
        setProp(engine, err, "code", makeStr(engine, name));
        setProp(engine, err, "format", makeStr(engine, "markdown"));
        if (info.line > 0) {
            setProp(engine, err, "line", zrun_val_number(@floatFromInt(info.line)));
            setProp(engine, err, "column", zrun_val_number(@floatFromInt(info.column)));
            setProp(engine, err, "offset", zrun_val_number(@floatFromInt(info.offset)));
        }
        return zrun_throw_value(engine, err);
    }
    const err = zrun_new_typed_error(engine, ZRUN_ERR_GENERIC, fallback_msg.ptr, fallback_msg.len);
    setProp(engine, err, "code", makeStr(engine, "OUT_OF_MEMORY"));
    setProp(engine, err, "format", makeStr(engine, "markdown"));
    return zrun_throw_value(engine, err);
}

fn readStringArg(v: ZRunValue) ?[]const u8 {
    if (!zrun_val_is_string(v)) return null;
    var len: usize = 0;
    const ptr = zrun_string_slice(v, &len) orelse return "";
    return ptr[0..len];
}

fn kindName(kind: u32) []const u8 {
    return switch (kind) {
        0 => "document",
        1 => "block_quote",
        2 => "list",
        3 => "item",
        4 => "thematic_break",
        5 => "heading",
        6 => "code_block",
        7 => "html_block",
        8 => "paragraph",
        9 => "text",
        10 => "softbreak",
        11 => "linebreak",
        12 => "code",
        13 => "html_inline",
        14 => "emph",
        15 => "strong",
        16 => "link",
        17 => "image",
        else => "unknown",
    };
}

fn convertNode(engine: *ZRunEngine, node: *const ZMdNode) ZRunValue {
    const obj = zrun_new_object(engine);
    const k = zmd_node_kind(node);
    setProp(engine, obj, "type", makeStr(engine, kindName(k)));

    switch (k) {
        5 => { // heading
            setProp(engine, obj, "level", zrun_val_number(@floatFromInt(zmd_node_heading_level(node))));
        },
        6 => { // code_block
            setProp(engine, obj, "info", makeStr(engine, mdStrSlice(zmd_node_info(node))));
            setProp(engine, obj, "literal", makeStr(engine, mdStrSlice(zmd_node_literal(node))));
        },
        7, 9, 12, 13 => { // html_block, text, code, html_inline
            setProp(engine, obj, "literal", makeStr(engine, mdStrSlice(zmd_node_literal(node))));
        },
        2 => { // list
            setProp(engine, obj, "ordered", zrun_val_bool(zmd_node_list_ordered(node)));
            setProp(engine, obj, "tight", zrun_val_bool(zmd_node_list_tight(node)));
            setProp(engine, obj, "start", zrun_val_number(@floatFromInt(zmd_node_list_start(node))));
        },
        16, 17 => { // link, image
            setProp(engine, obj, "url", makeStr(engine, mdStrSlice(zmd_node_url(node))));
            setProp(engine, obj, "title", makeStr(engine, mdStrSlice(zmd_node_title(node))));
        },
        else => {},
    }

    if (zmd_node_first_child(node) != null or k <= 3 or k == 5 or k == 8 or k == 14 or k == 15 or k == 16 or k == 17) {
        const arr = zrun_new_array(engine);
        var cur = zmd_node_first_child(node);
        while (cur) |ch| : (cur = zmd_node_next(ch)) {
            _ = zrun_array_push(engine, arr, convertNode(engine, ch));
        }
        setProp(engine, obj, "children", arr);
    }

    return obj;
}

fn readSafeOpt(engine: *ZRunEngine, args: [*]const ZRunValue, argc: usize) bool {
    if (argc < 2 or zrun_val_is_undefined(args[1]) or zrun_val_is_null(args[1])) return false;
    if (zrun_val_is_object(args[1])) {
        const v = zrun_get_prop(engine, args[1], "safe", 4);
        if (!zrun_val_is_undefined(v)) return zrun_to_bool(v);
        return false;
    }
    return zrun_to_bool(args[1]);
}

fn mdToHtmlFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    if (argc < 1) return throwTypeErr(engine, "Markdown.toHtml requires a string argument");
    const input = readStringArg(args[0]) orelse return throwTypeErr(engine, "Markdown.toHtml argument must be a string");
    const safe = readSafeOpt(engine, args, argc);

    const out = zmd_to_html(input.ptr, input.len, safe);
    defer zmd_string_free(out);
    if (out.ptr == null) return throwMdErr(engine, "Markdown.toHtml: failed to render CommonMark input");
    return makeStr(engine, mdStrSlice(out));
}

fn mdParseFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue {
    if (argc < 1) return throwTypeErr(engine, "Markdown.parse requires a string argument");
    const input = readStringArg(args[0]) orelse return throwTypeErr(engine, "Markdown.parse argument must be a string");

    const doc = zmd_parse(input.ptr, input.len) orelse return throwMdErr(engine, "Markdown.parse: failed to parse CommonMark input");
    defer zmd_free(doc);

    const root = zmd_doc_root(doc) orelse return throwMdErr(engine, "Markdown.parse: missing document root");
    return convertNode(engine, root);
}

fn mdVersionFn(
    engine: *ZRunEngine,
    _: ?*anyopaque,
    _: ZRunValue,
    _: [*]const ZRunValue,
    _: usize,
) callconv(.c) ZRunValue {
    const v = std.mem.span(zmd_version());
    return makeStr(engine, v);
}

pub export fn zrun_plugin_md_init(engine: *ZRunEngine) callconv(.c) c_int {
    const ns = zrun_new_object(engine);

    const to_html_fn = zrun_new_function(engine, "toHtml", 6, 2, mdToHtmlFn, null);
    setProp(engine, ns, "toHtml", to_html_fn);
    setProp(engine, ns, "render", to_html_fn);

    const parse_fn = zrun_new_function(engine, "parse", 5, 1, mdParseFn, null);
    setProp(engine, ns, "parse", parse_fn);

    const version_fn = zrun_new_function(engine, "version", 7, 0, mdVersionFn, null);
    setProp(engine, ns, "version", version_fn);

    return zrun_define_global(engine, "Markdown", 8, ns);
}
