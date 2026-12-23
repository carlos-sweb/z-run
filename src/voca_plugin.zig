//! z-run Plugin C-ABI adapter for `z-voca` (voca.js string API).
//!
//! Links against precompiled agnostic `libzvoca` without coupling `z-voca` to `z-run`.
//!
//! Exports `zrun_plugin_voca_init(engine)` registering `globalThis.Voca`
//! (all 67 methods across all 10 chapters + `Voca.version` + `Voca.chain(subject)`
//! with `.value()` & `.thru()`).
const std = @import("std");
const Allocator = std.mem.Allocator;

pub const ZRunEngine = opaque {};
pub const ZRunValue = u64;
pub const ZRunNativeFn = *const fn (
    engine: *ZRunEngine,
    user_ctx: ?*anyopaque,
    this_val: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue;

// --- z-run C-ABI v1 imports ---
extern fn zrun_abi_version() callconv(.c) u32;
extern fn zrun_new_function(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: ZRunNativeFn, user_ctx: ?*anyopaque) callconv(.c) ZRunValue;
extern fn zrun_define_global(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_get_global(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize) callconv(.c) ZRunValue;
extern fn zrun_set_prototype(engine: *ZRunEngine, obj: ZRunValue, proto: ZRunValue) callconv(.c) c_int;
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
extern fn zrun_val_is_regex(v: ZRunValue) callconv(.c) bool;
extern fn zrun_regex_source(engine: *ZRunEngine, v: ZRunValue, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zrun_to_string(engine: *ZRunEngine, v: ZRunValue) callconv(.c) ZRunValue;
extern fn zrun_to_number(engine: *ZRunEngine, v: ZRunValue) callconv(.c) f64;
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

// --- z-voca C-ABI v1 imports (matching include/zvoca.h 1:1) ---
const ZVocaStr = extern struct {
    ptr: ?[*]const u8,
    len: usize,
};

const ZVocaStrList = extern struct {
    items: ?[*]const ZVocaStr,
    len: usize,
};

const ZVocaU32List = extern struct {
    items: ?[*]const u32,
    len: usize,
};

const ZVocaFormatArg = extern struct {
    kind: u32,
    str_ptr: ?[*]const u8,
    str_len: usize,
    int_val: i64,
    float_val: f64,
    bool_val: bool,
};

const ZVocaPredFn = *const fn (
    user_ctx: ?*anyopaque,
    cp_ptr: [*]const u8,
    cp_len: usize,
    out_abort: *bool,
) callconv(.c) bool;

const ZVOCA_ARG_STRING: u32 = 0;
const ZVOCA_ARG_INTEGER: u32 = 1;
const ZVOCA_ARG_FLOAT: u32 = 2;
const ZVOCA_ARG_BOOL: u32 = 3;

const ZVOCA_ERR_OK: u32 = 0;
const ZVOCA_ERR_INVALID_COUNT: u32 = 2;

extern fn zvoca_abi_version() callconv(.c) u32;
extern fn zvoca_version() callconv(.c) [*:0]const u8;
extern fn zvoca_str_free(s: ZVocaStr) callconv(.c) void;
extern fn zvoca_str_list_free(list: ZVocaStrList) callconv(.c) void;
extern fn zvoca_u32_list_free(list: ZVocaU32List) callconv(.c) void;

// Case
extern fn zvoca_camel_case(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_capitalize(s: ?[*]const u8, len: usize, rest_to_lower: bool) callconv(.c) ZVocaStr;
extern fn zvoca_decapitalize(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_kebab_case(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_lower_case(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_snake_case(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_swap_case(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_title_case(s: ?[*]const u8, len: usize, no_split_items: ?[*]const ZVocaStr, no_split_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_upper_case(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;

// Chop
extern fn zvoca_char_at(s: ?[*]const u8, len: usize, pos: i64) callconv(.c) ZVocaStr;
extern fn zvoca_code_point_at(s: ?[*]const u8, len: usize, pos: i64, out_cp: ?*u32) callconv(.c) bool;
extern fn zvoca_first(s: ?[*]const u8, len: usize, has_n: bool, n: usize) callconv(.c) ZVocaStr;
extern fn zvoca_grapheme_at(s: ?[*]const u8, len: usize, has_pos: bool, pos: usize) callconv(.c) ZVocaStr;
extern fn zvoca_last(s: ?[*]const u8, len: usize, has_n: bool, n: usize) callconv(.c) ZVocaStr;
extern fn zvoca_prune(s: ?[*]const u8, len: usize, max_len: usize, end_ptr: ?[*]const u8, end_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_slice(s: ?[*]const u8, len: usize, start: i64, has_end: bool, end: i64) callconv(.c) ZVocaStr;
extern fn zvoca_substr(s: ?[*]const u8, len: usize, start: i64, has_len: bool, sub_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_substring(s: ?[*]const u8, len: usize, start: i64, has_end: bool, end: i64) callconv(.c) ZVocaStr;
extern fn zvoca_truncate(s: ?[*]const u8, len: usize, max_len: usize, end_ptr: ?[*]const u8, end_len: usize) callconv(.c) ZVocaStr;

// Count
extern fn zvoca_count(s: ?[*]const u8, len: usize) callconv(.c) usize;
extern fn zvoca_count_graphemes(s: ?[*]const u8, len: usize) callconv(.c) usize;
extern fn zvoca_count_substrings(s: ?[*]const u8, len: usize, sub: ?[*]const u8, sub_len: usize) callconv(.c) usize;
extern fn zvoca_count_where(s: ?[*]const u8, len: usize, pred: ?ZVocaPredFn, user_ctx: ?*anyopaque, out_aborted: ?*bool) callconv(.c) usize;
extern fn zvoca_count_words(s: ?[*]const u8, len: usize, pat_ptr: ?[*]const u8, pat_len: usize, out_err: ?*u32) callconv(.c) usize;

// Escape
extern fn zvoca_escape_html(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_escape_regexp(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_unescape_html(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;

// Format
extern fn zvoca_sprintf(fmt: ?[*]const u8, fmt_len: usize, args: ?[*]const ZVocaFormatArg, argc: usize, out_err: ?*u32) callconv(.c) ZVocaStr;

// Index
extern fn zvoca_index_of(s: ?[*]const u8, len: usize, sub: ?[*]const u8, sub_len: usize, has_pos: bool, pos: i64) callconv(.c) i64;
extern fn zvoca_last_index_of(s: ?[*]const u8, len: usize, sub: ?[*]const u8, sub_len: usize, has_pos: bool, pos: i64) callconv(.c) i64;
extern fn zvoca_search(s: ?[*]const u8, len: usize, pat: ?[*]const u8, pat_len: usize, out_err: ?*u32) callconv(.c) i64;

// Manipulate
extern fn zvoca_insert(s: ?[*]const u8, len: usize, to_ins: ?[*]const u8, to_ins_len: usize, pos: usize) callconv(.c) ZVocaStr;
extern fn zvoca_latinise(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_pad(s: ?[*]const u8, len: usize, target_len: usize, pad_ptr: ?[*]const u8, pad_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_pad_left(s: ?[*]const u8, len: usize, target_len: usize, pad_ptr: ?[*]const u8, pad_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_pad_right(s: ?[*]const u8, len: usize, target_len: usize, pad_ptr: ?[*]const u8, pad_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_repeat(s: ?[*]const u8, len: usize, times: i64, out_err: ?*u32) callconv(.c) ZVocaStr;
extern fn zvoca_replace(s: ?[*]const u8, len: usize, pat: ?[*]const u8, pat_len: usize, repl: ?[*]const u8, repl_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_replace_all(s: ?[*]const u8, len: usize, pat: ?[*]const u8, pat_len: usize, repl: ?[*]const u8, repl_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_reverse(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_reverse_grapheme(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_slugify(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_splice(s: ?[*]const u8, len: usize, start: usize, has_del: bool, del_count: usize, repl_ptr: ?[*]const u8, repl_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_tr(s: ?[*]const u8, len: usize, from: ?[*]const u8, from_len: usize, to: ?[*]const u8, to_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_trim(s: ?[*]const u8, len: usize, ws_ptr: ?[*]const u8, ws_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_trim_left(s: ?[*]const u8, len: usize, ws_ptr: ?[*]const u8, ws_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_trim_right(s: ?[*]const u8, len: usize, ws_ptr: ?[*]const u8, ws_len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_word_wrap(s: ?[*]const u8, len: usize, has_width: bool, width: usize, nl_ptr: ?[*]const u8, nl_len: usize, has_cut: bool, cut: bool) callconv(.c) ZVocaStr;

// Query
extern fn zvoca_ends_with(s: ?[*]const u8, len: usize, end: ?[*]const u8, end_len: usize, has_pos: bool, pos: i64) callconv(.c) bool;
extern fn zvoca_includes(s: ?[*]const u8, len: usize, sub: ?[*]const u8, sub_len: usize, has_pos: bool, pos: i64) callconv(.c) bool;
extern fn zvoca_is_alpha(s: ?[*]const u8, len: usize) callconv(.c) bool;
extern fn zvoca_is_alpha_digit(s: ?[*]const u8, len: usize) callconv(.c) bool;
extern fn zvoca_is_blank(s: ?[*]const u8, len: usize) callconv(.c) bool;
extern fn zvoca_is_digit(s: ?[*]const u8, len: usize) callconv(.c) bool;
extern fn zvoca_is_empty(s: ?[*]const u8, len: usize) callconv(.c) bool;
extern fn zvoca_is_lower_case(s: ?[*]const u8, len: usize) callconv(.c) bool;
extern fn zvoca_is_numeric(s: ?[*]const u8, len: usize) callconv(.c) bool;
extern fn zvoca_is_upper_case(s: ?[*]const u8, len: usize) callconv(.c) bool;
extern fn zvoca_matches(s: ?[*]const u8, len: usize, pat: ?[*]const u8, pat_len: usize, out_err: ?*u32) callconv(.c) bool;
extern fn zvoca_starts_with(s: ?[*]const u8, len: usize, prefix: ?[*]const u8, prefix_len: usize, has_pos: bool, pos: i64) callconv(.c) bool;

// Split
extern fn zvoca_chars(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStrList;
extern fn zvoca_code_points(s: ?[*]const u8, len: usize) callconv(.c) ZVocaU32List;
extern fn zvoca_graphemes(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStrList;
extern fn zvoca_split(s: ?[*]const u8, len: usize, sep_ptr: ?[*]const u8, sep_len: usize, has_limit: bool, limit: usize) callconv(.c) ZVocaStrList;
extern fn zvoca_split_regex(s: ?[*]const u8, len: usize, pat: ?[*]const u8, pat_len: usize, has_limit: bool, limit: usize) callconv(.c) ZVocaStrList;
extern fn zvoca_words(s: ?[*]const u8, len: usize, pat_ptr: ?[*]const u8, pat_len: usize) callconv(.c) ZVocaStrList;

// Strip
extern fn zvoca_strip_bom(s: ?[*]const u8, len: usize) callconv(.c) ZVocaStr;
extern fn zvoca_strip_tags(s: ?[*]const u8, len: usize, allowed_ptr: ?[*]const u8, allowed_len: usize) callconv(.c) ZVocaStr;

const KEY_CHAIN_PROTO = "\x00voca_chain_proto";
const KEY_CHAIN_VAL = "\x00voca_val";
const non_null_empty: [1]u8 = .{0};

inline fn slicePtr(s: []const u8) [*]const u8 {
    return if (s.len == 0) &non_null_empty else s.ptr;
}

inline fn optSlicePtr(opt: ?[]const u8) ?[*]const u8 {
    const s = opt orelse return null;
    return slicePtr(s);
}

inline fn optSliceLen(opt: ?[]const u8) usize {
    return if (opt) |s| s.len else 0;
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

fn toVocaStr(engine: *ZRunEngine, v: ZRunValue) ?[]const u8 {
    if (zrun_val_is_undefined(v) or zrun_val_is_null(v)) return "";
    if (zrun_val_is_string(v)) return asString(v) orelse "";
    const sv = zrun_to_string(engine, v);
    if (zrun_has_exception(engine)) return null;
    return asString(sv) orelse "";
}

fn toOptVocaStr(engine: *ZRunEngine, v: ZRunValue) error{Exception}!?[]const u8 {
    if (zrun_val_is_undefined(v) or zrun_val_is_null(v)) return null;
    return toVocaStr(engine, v) orelse return error.Exception;
}

fn toPatternStr(engine: *ZRunEngine, v: ZRunValue) ?[]const u8 {
    if (zrun_val_is_regex(v)) {
        var len: usize = 0;
        const ptr = zrun_regex_source(engine, v, &len) orelse return "";
        return ptr[0..len];
    }
    return toVocaStr(engine, v);
}

fn toOptPatternStr(engine: *ZRunEngine, v: ZRunValue) error{Exception}!?[]const u8 {
    if (zrun_val_is_undefined(v) or zrun_val_is_null(v)) return null;
    return toPatternStr(engine, v) orelse return error.Exception;
}

fn toI64(engine: *ZRunEngine, v: ZRunValue, default_val: i64) ?i64 {
    if (zrun_val_is_undefined(v) or zrun_val_is_null(v)) return default_val;
    const n = zrun_to_number(engine, v);
    if (zrun_has_exception(engine)) return null;
    if (std.math.isNan(n)) return default_val;
    if (n >= @as(f64, @floatFromInt(std.math.maxInt(i64) / 2))) return std.math.maxInt(i64) / 2;
    if (n <= @as(f64, @floatFromInt(std.math.minInt(i64) / 2))) return std.math.minInt(i64) / 2;
    return @intFromFloat(@trunc(n));
}

fn toOptI64(engine: *ZRunEngine, v: ZRunValue) error{Exception}!?i64 {
    if (zrun_val_is_undefined(v) or zrun_val_is_null(v)) return null;
    return toI64(engine, v, 0) orelse return error.Exception;
}

fn toUsize(engine: *ZRunEngine, v: ZRunValue, default_val: usize) ?usize {
    if (zrun_val_is_undefined(v) or zrun_val_is_null(v)) return default_val;
    const n = zrun_to_number(engine, v);
    if (zrun_has_exception(engine)) return null;
    if (std.math.isNan(n) or n <= 0) return 0;
    if (n >= @as(f64, @floatFromInt(std.math.maxInt(usize) / 2))) return std.math.maxInt(usize) / 2;
    return @intFromFloat(@trunc(n));
}

fn toOptUsize(engine: *ZRunEngine, v: ZRunValue) error{Exception}!?usize {
    if (zrun_val_is_undefined(v) or zrun_val_is_null(v)) return null;
    return toUsize(engine, v, 0) orelse return error.Exception;
}

fn zvocaStrToJS(engine: *ZRunEngine, out: ZVocaStr) ZRunValue {
    defer zvoca_str_free(out);
    const p = out.ptr orelse return zrun_val_undefined();
    return zrun_new_string(engine, p, out.len);
}

fn zvocaListToJSArray(engine: *ZRunEngine, list: ZVocaStrList) ZRunValue {
    defer zvoca_str_list_free(list);
    const items = list.items orelse return zrun_val_undefined();
    const arr = zrun_new_array(engine);
    for (items[0..list.len]) |it| {
        const p = it.ptr orelse &non_null_empty;
        _ = zrun_array_push(engine, arr, zrun_new_string(engine, p, it.len));
    }
    return arr;
}

fn zvocaU32ListToJSArray(engine: *ZRunEngine, list: ZVocaU32List) ZRunValue {
    defer zvoca_u32_list_free(list);
    const items = list.items orelse return zrun_val_undefined();
    const arr = zrun_new_array(engine);
    for (items[0..list.len]) |cp| {
        _ = zrun_array_push(engine, arr, zrun_val_number(@floatFromInt(cp)));
    }
    return arr;
}

// ============================================================================
// Generic wrappers
// ============================================================================

fn wrapUnaryStr(comptime func: *const fn (?[*]const u8, usize) callconv(.c) ZVocaStr) ZRunNativeFn {
    return struct {
        fn call(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
            const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
            return zvocaStrToJS(engine, func(slicePtr(s), s.len));
        }
    }.call;
}

fn wrapUnaryBool(comptime func: *const fn (?[*]const u8, usize) callconv(.c) bool) ZRunNativeFn {
    return struct {
        fn call(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
            const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
            return zrun_val_bool(func(slicePtr(s), s.len));
        }
    }.call;
}

fn wrapUnaryCount(comptime func: *const fn (?[*]const u8, usize) callconv(.c) usize) ZRunNativeFn {
    return struct {
        fn call(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
            const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
            return zrun_val_number(@floatFromInt(func(slicePtr(s), s.len)));
        }
    }.call;
}

fn wrapUnaryStrArray(comptime func: *const fn (?[*]const u8, usize) callconv(.c) ZVocaStrList) ZRunNativeFn {
    return struct {
        fn call(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
            const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
            return zvocaListToJSArray(engine, func(slicePtr(s), s.len));
        }
    }.call;
}

fn wrapPad(comptime func: *const fn (?[*]const u8, usize, usize, ?[*]const u8, usize) callconv(.c) ZVocaStr) ZRunNativeFn {
    return struct {
        fn call(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
            const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
            const target_len = toUsize(engine, argAt(args, argc, 1), 0) orelse return zrun_val_undefined();
            const pad_str = toOptVocaStr(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
            return zvocaStrToJS(engine, func(slicePtr(s), s.len, target_len, optSlicePtr(pad_str), optSliceLen(pad_str)));
        }
    }.call;
}

fn wrapTrim(comptime func: *const fn (?[*]const u8, usize, ?[*]const u8, usize) callconv(.c) ZVocaStr) ZRunNativeFn {
    return struct {
        fn call(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
            const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
            const ws = toOptVocaStr(engine, argAt(args, argc, 1)) catch return zrun_val_undefined();
            return zvocaStrToJS(engine, func(slicePtr(s), s.len, optSlicePtr(ws), optSliceLen(ws)));
        }
    }.call;
}

// ============================================================================
// Chaining (`Voca.chain(subject)`)
// ============================================================================

fn getChainProto(engine: *ZRunEngine, hint_obj: ZRunValue) ?ZRunValue {
    if (zrun_val_is_object(hint_obj)) {
        const p = getProp(engine, hint_obj, KEY_CHAIN_PROTO);
        if (zrun_val_is_object(p)) return p;
    }
    const voca_obj = zrun_get_global(engine, "Voca", 4);
    if (zrun_val_is_object(voca_obj)) {
        const p = getProp(engine, voca_obj, KEY_CHAIN_PROTO);
        if (zrun_val_is_object(p)) return p;
    }
    _ = throwType(engine, "Voca chain prototype unavailable");
    return null;
}

fn newChainObject(engine: *ZRunEngine, proto: ZRunValue, val: ZRunValue) ZRunValue {
    const obj = zrun_new_object(engine);
    _ = zrun_set_prototype(engine, obj, proto);
    setProp(engine, obj, KEY_CHAIN_PROTO, proto);
    setProp(engine, obj, KEY_CHAIN_VAL, val);
    return obj;
}

fn requireChainValue(engine: *ZRunEngine, this_val: ZRunValue) ?ZRunValue {
    if (!zrun_val_is_object(this_val)) {
        _ = throwType(engine, "Method called on incompatible VocaChain receiver");
        return null;
    }
    const v = getProp(engine, this_val, KEY_CHAIN_VAL);
    if (!zrun_val_is_object(getProp(engine, this_val, KEY_CHAIN_PROTO))) {
        _ = throwType(engine, "Method called on incompatible VocaChain receiver");
        return null;
    }
    return v;
}

fn vocaChainFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const proto = getChainProto(engine, this_val) orelse return zrun_val_undefined();
    return newChainObject(engine, proto, argAt(args, argc, 0));
}

fn chainValueFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, _: [*]const ZRunValue, _: usize) callconv(.c) ZRunValue {
    return requireChainValue(engine, this_val) orelse zrun_val_undefined();
}

fn chainThruFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const cur = requireChainValue(engine, this_val) orelse return zrun_val_undefined();
    const proto = getChainProto(engine, this_val) orelse return zrun_val_undefined();
    const fn_val = argAt(args, argc, 0);
    if (!zrun_val_is_function(fn_val)) return throwType(engine, "Voca.chain().thru expects a function");
    const call_args = [_]ZRunValue{cur};
    const next_val = zrun_call(engine, fn_val, zrun_val_undefined(), &call_args, 1);
    if (zrun_has_exception(engine)) return zrun_val_undefined();
    return newChainObject(engine, proto, next_val);
}

fn makeChainMethod(comptime target: ZRunNativeFn) ZRunNativeFn {
    return struct {
        fn call(engine: *ZRunEngine, user_ctx: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
            const cur = requireChainValue(engine, this_val) orelse return zrun_val_undefined();
            const proto = getChainProto(engine, this_val) orelse return zrun_val_undefined();
            const gpa = std.heap.smp_allocator;
            const fwd = gpa.alloc(ZRunValue, argc + 1) catch return zrun_val_undefined();
            defer gpa.free(fwd);
            fwd[0] = cur;
            for (0..argc) |i| fwd[i + 1] = args[i];
            const res = target(engine, user_ctx, zrun_val_undefined(), fwd.ptr, fwd.len);
            if (zrun_has_exception(engine)) return zrun_val_undefined();
            return newChainObject(engine, proto, res);
        }
    }.call;
}

// ============================================================================
// Case
// ============================================================================

fn vocaCapitalize(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const rest_lower = zrun_to_bool(argAt(args, argc, 1));
    return zvocaStrToJS(engine, zvoca_capitalize(slicePtr(s), s.len, rest_lower));
}

fn vocaTitleCase(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const ns_val = argAt(args, argc, 1);
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    var ns_ptr: ?[*]const ZVocaStr = null;
    var ns_len: usize = 0;
    if (!zrun_val_is_undefined(ns_val) and !zrun_val_is_null(ns_val)) {
        if (!zrun_val_is_array(ns_val)) return throwType(engine, "titleCase noSplit must be an array of strings");
        const len = zrun_array_len(ns_val);
        const list = aa.alloc(ZVocaStr, len) catch return zrun_val_undefined();
        for (0..len) |i| {
            const el = toVocaStr(engine, zrun_array_get(ns_val, i)) orelse return zrun_val_undefined();
            const dup = aa.dupe(u8, el) catch return zrun_val_undefined();
            list[i] = .{ .ptr = slicePtr(dup), .len = dup.len };
        }
        ns_ptr = list.ptr;
        ns_len = list.len;
    }
    return zvocaStrToJS(engine, zvoca_title_case(slicePtr(s), s.len, ns_ptr, ns_len));
}

// ============================================================================
// Chop
// ============================================================================

fn vocaCharAt(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const pos = toI64(engine, argAt(args, argc, 1), 0) orelse return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_char_at(slicePtr(s), s.len, pos));
}

fn vocaCodePointAt(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const pos = toI64(engine, argAt(args, argc, 1), 0) orelse return zrun_val_undefined();
    var cp: u32 = 0;
    if (!zvoca_code_point_at(slicePtr(s), s.len, pos, &cp)) return zrun_val_undefined();
    return zrun_val_number(@floatFromInt(cp));
}

fn vocaFirst(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const len = toOptUsize(engine, argAt(args, argc, 1)) catch return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_first(slicePtr(s), s.len, len != null, len orelse 0));
}

fn vocaLast(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const len = toOptUsize(engine, argAt(args, argc, 1)) catch return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_last(slicePtr(s), s.len, len != null, len orelse 0));
}

fn vocaGraphemeAt(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const pos = toOptUsize(engine, argAt(args, argc, 1)) catch return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_grapheme_at(slicePtr(s), s.len, pos != null, pos orelse 0));
}

fn vocaSlice(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const start = toI64(engine, argAt(args, argc, 1), 0) orelse return zrun_val_undefined();
    const end = toOptI64(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_slice(slicePtr(s), s.len, start, end != null, end orelse 0));
}

fn vocaSubstr(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const start = toI64(engine, argAt(args, argc, 1), 0) orelse return zrun_val_undefined();
    const len = toOptUsize(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_substr(slicePtr(s), s.len, start, len != null, len orelse 0));
}

fn vocaSubstring(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const start = toI64(engine, argAt(args, argc, 1), 0) orelse return zrun_val_undefined();
    const end = toOptI64(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_substring(slicePtr(s), s.len, start, end != null, end orelse 0));
}

fn vocaTruncate(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const len = toUsize(engine, argAt(args, argc, 1), s.len) orelse return zrun_val_undefined();
    const end_str = toOptVocaStr(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_truncate(slicePtr(s), s.len, len, optSlicePtr(end_str), optSliceLen(end_str)));
}

fn vocaPrune(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const len = toUsize(engine, argAt(args, argc, 1), s.len) orelse return zrun_val_undefined();
    const end_str = toOptVocaStr(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_prune(slicePtr(s), s.len, len, optSlicePtr(end_str), optSliceLen(end_str)));
}

// ============================================================================
// Count
// ============================================================================

fn vocaCountSubstrings(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const sub = toVocaStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    return zrun_val_number(@floatFromInt(zvoca_count_substrings(slicePtr(s), s.len, slicePtr(sub), sub.len)));
}

fn vocaCountWords(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const pat = toOptPatternStr(engine, argAt(args, argc, 1)) catch return zrun_val_undefined();
    var err_code: u32 = ZVOCA_ERR_OK;
    const total = zvoca_count_words(slicePtr(s), s.len, optSlicePtr(pat), optSliceLen(pat), &err_code);
    if (err_code != ZVOCA_ERR_OK) return zrun_val_undefined();
    return zrun_val_number(@floatFromInt(total));
}

fn vocaCountWhere(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const pred = argAt(args, argc, 1);
    if (!zrun_val_is_function(pred)) return throwType(engine, "Voca.countWhere predicate must be a function");
    const this_arg = argAt(args, argc, 2);

    const PredCtx = struct {
        eng: *ZRunEngine,
        fn_val: ZRunValue,
        this_val: ZRunValue,

        fn trampoline(raw: ?*anyopaque, cp_ptr: [*]const u8, cp_len: usize, out_abort: *bool) callconv(.c) bool {
            const c: *@This() = @ptrCast(@alignCast(raw.?));
            const ch_js = zrun_new_string(c.eng, cp_ptr, cp_len);
            const call_args = [_]ZRunValue{ch_js};
            const r = zrun_call(c.eng, c.fn_val, c.this_val, &call_args, 1);
            if (zrun_has_exception(c.eng)) {
                out_abort.* = true;
                return false;
            }
            return zrun_to_bool(r);
        }
    };

    var pctx = PredCtx{ .eng = engine, .fn_val = pred, .this_val = this_arg };
    var aborted = false;
    const total = zvoca_count_where(slicePtr(s), s.len, PredCtx.trampoline, &pctx, &aborted);
    if (aborted) return zrun_val_undefined();
    return zrun_val_number(@floatFromInt(total));
}

// ============================================================================
// Format
// ============================================================================

fn jsToFormatArg(engine: *ZRunEngine, aa: Allocator, v: ZRunValue) ?ZVocaFormatArg {
    if (zrun_val_is_bool(v)) {
        return .{ .kind = ZVOCA_ARG_BOOL, .str_ptr = null, .str_len = 0, .int_val = 0, .float_val = 0, .bool_val = zrun_val_as_bool(v) };
    }
    if (zrun_val_is_number(v)) {
        const n = zrun_val_as_number(v);
        if (std.math.isFinite(n) and @trunc(n) == n and n >= -9007199254740991.0 and n <= 9007199254740991.0) {
            return .{ .kind = ZVOCA_ARG_INTEGER, .str_ptr = null, .str_len = 0, .int_val = @intFromFloat(n), .float_val = 0, .bool_val = false };
        }
        return .{ .kind = ZVOCA_ARG_FLOAT, .str_ptr = null, .str_len = 0, .int_val = 0, .float_val = n, .bool_val = false };
    }
    const s = toVocaStr(engine, v) orelse return null;
    const dup = aa.dupe(u8, s) catch return null;
    return .{ .kind = ZVOCA_ARG_STRING, .str_ptr = slicePtr(dup), .str_len = dup.len, .int_val = 0, .float_val = 0, .bool_val = false };
}

fn formatWithSlice(engine: *ZRunEngine, fmt_str: []const u8, fargs: []const ZVocaFormatArg) ZRunValue {
    var err_code: u32 = ZVOCA_ERR_OK;
    const out = zvoca_sprintf(
        slicePtr(fmt_str),
        fmt_str.len,
        if (fargs.len > 0) fargs.ptr else null,
        fargs.len,
        &err_code,
    );
    if (out.ptr == null or err_code != ZVOCA_ERR_OK) {
        zvoca_str_free(out);
        return throwRange(engine, "Voca format error");
    }
    return zvocaStrToJS(engine, out);
}

fn vocaSprintf(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    const fmt_str = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const n_rest = if (argc > 1) argc - 1 else 0;
    const fargs = aa.alloc(ZVocaFormatArg, n_rest) catch return zrun_val_undefined();
    for (0..n_rest) |i| {
        fargs[i] = jsToFormatArg(engine, aa, args[i + 1]) orelse return zrun_val_undefined();
    }
    return formatWithSlice(engine, fmt_str, fargs);
}

fn vocaVprintf(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer scratch.deinit();
    const aa = scratch.allocator();

    const fmt_str = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const list_v = argAt(args, argc, 1);
    if (zrun_val_is_undefined(list_v) or zrun_val_is_null(list_v)) {
        return formatWithSlice(engine, fmt_str, &.{});
    }
    if (!zrun_val_is_array(list_v)) return throwType(engine, "Voca.vprintf replacements must be an array");
    const len = zrun_array_len(list_v);
    const fargs = aa.alloc(ZVocaFormatArg, len) catch return zrun_val_undefined();
    for (0..len) |i| {
        fargs[i] = jsToFormatArg(engine, aa, zrun_array_get(list_v, i)) orelse return zrun_val_undefined();
    }
    return formatWithSlice(engine, fmt_str, fargs);
}

// ============================================================================
// Index
// ============================================================================

fn vocaIndexOf(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const sub = toVocaStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const pos = toOptI64(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    return zrun_val_number(@floatFromInt(zvoca_index_of(slicePtr(s), s.len, slicePtr(sub), sub.len, pos != null, pos orelse 0)));
}

fn vocaLastIndexOf(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const sub = toVocaStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const pos = toOptI64(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    return zrun_val_number(@floatFromInt(zvoca_last_index_of(slicePtr(s), s.len, slicePtr(sub), sub.len, pos != null, pos orelse 0)));
}

fn vocaSearch(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const pat = toPatternStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    var err_code: u32 = ZVOCA_ERR_OK;
    const idx = zvoca_search(slicePtr(s), s.len, slicePtr(pat), pat.len, &err_code);
    if (err_code != ZVOCA_ERR_OK) return zrun_val_undefined();
    return zrun_val_number(@floatFromInt(idx));
}

// ============================================================================
// Manipulate
// ============================================================================

fn vocaInsert(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const to_ins = toVocaStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const pos = toUsize(engine, argAt(args, argc, 2), 0) orelse return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_insert(slicePtr(s), s.len, slicePtr(to_ins), to_ins.len, pos));
}

fn vocaRepeat(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const times = toI64(engine, argAt(args, argc, 1), 1) orelse return zrun_val_undefined();
    var err_code: u32 = ZVOCA_ERR_OK;
    const out = zvoca_repeat(slicePtr(s), s.len, times, &err_code);
    if (out.ptr == null or err_code != ZVOCA_ERR_OK) {
        zvoca_str_free(out);
        if (err_code == ZVOCA_ERR_INVALID_COUNT) {
            return throwRange(engine, "Voca.repeat count must be non-negative");
        }
        return zrun_val_undefined();
    }
    return zvocaStrToJS(engine, out);
}

fn vocaReplace(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const pat = toPatternStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const repl = toVocaStr(engine, argAt(args, argc, 2)) orelse return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_replace(slicePtr(s), s.len, slicePtr(pat), pat.len, slicePtr(repl), repl.len));
}

fn vocaReplaceAll(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const pat = toPatternStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const repl = toVocaStr(engine, argAt(args, argc, 2)) orelse return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_replace_all(slicePtr(s), s.len, slicePtr(pat), pat.len, slicePtr(repl), repl.len));
}

fn vocaSplice(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const start = toUsize(engine, argAt(args, argc, 1), 0) orelse return zrun_val_undefined();
    const del_count = toOptUsize(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    const repl = toOptVocaStr(engine, argAt(args, argc, 3)) catch return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_splice(
        slicePtr(s),
        s.len,
        start,
        del_count != null,
        del_count orelse 0,
        optSlicePtr(repl),
        optSliceLen(repl),
    ));
}

fn vocaTr(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const from_v = argAt(args, argc, 1);

    if (zrun_val_is_object(from_v)) {
        var scratch = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
        defer scratch.deinit();
        const aa = scratch.allocator();

        const keys_arr = zrun_object_keys(engine, from_v);
        const klen = zrun_array_len(keys_arr);
        const Pair = struct { k: []const u8, v: []const u8 };
        var pairs: std.ArrayList(Pair) = .empty;
        for (0..klen) |i| {
            const k = asString(zrun_array_get(keys_arr, i)) orelse continue;
            if (k.len == 0) continue;
            const val_s = toVocaStr(engine, getProp(engine, from_v, k)) orelse return zrun_val_undefined();
            pairs.append(aa, .{
                .k = aa.dupe(u8, k) catch return zrun_val_undefined(),
                .v = aa.dupe(u8, val_s) catch return zrun_val_undefined(),
            }) catch return zrun_val_undefined();
        }
        std.mem.sort(Pair, pairs.items, {}, struct {
            fn gt(_: void, a: Pair, b: Pair) bool {
                return a.k.len > b.k.len;
            }
        }.gt);
        var out: std.ArrayList(u8) = .empty;
        var pos: usize = 0;
        while (pos < s.len) {
            var matched = false;
            for (pairs.items) |p| {
                if (std.mem.startsWith(u8, s[pos..], p.k)) {
                    out.appendSlice(aa, p.v) catch return zrun_val_undefined();
                    pos += p.k.len;
                    matched = true;
                    break;
                }
            }
            if (!matched) {
                out.append(aa, s[pos]) catch return zrun_val_undefined();
                pos += 1;
            }
        }
        return newStr(engine, out.items);
    }

    const from_s = toVocaStr(engine, from_v) orelse return zrun_val_undefined();
    const to_s = toVocaStr(engine, argAt(args, argc, 2)) orelse return zrun_val_undefined();
    return zvocaStrToJS(engine, zvoca_tr(slicePtr(s), s.len, slicePtr(from_s), from_s.len, slicePtr(to_s), to_s.len));
}

fn vocaWordWrap(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    var width: ?usize = null;
    var newline_str: ?[]const u8 = null;
    var cut: ?bool = null;

    const second = argAt(args, argc, 1);
    if (zrun_val_is_object(second)) {
        width = toOptUsize(engine, getProp(engine, second, "width")) catch return zrun_val_undefined();
        newline_str = toOptVocaStr(engine, getProp(engine, second, "newLine")) catch return zrun_val_undefined();
        const cut_v = getProp(engine, second, "cut");
        if (!zrun_val_is_undefined(cut_v) and !zrun_val_is_null(cut_v)) cut = zrun_to_bool(cut_v);
    } else {
        width = toOptUsize(engine, second) catch return zrun_val_undefined();
        newline_str = toOptVocaStr(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
        const cut_v = argAt(args, argc, 3);
        if (!zrun_val_is_undefined(cut_v) and !zrun_val_is_null(cut_v)) cut = zrun_to_bool(cut_v);
    }

    return zvocaStrToJS(engine, zvoca_word_wrap(
        slicePtr(s),
        s.len,
        width != null,
        width orelse 0,
        optSlicePtr(newline_str),
        optSliceLen(newline_str),
        cut != null,
        cut orelse false,
    ));
}

// ============================================================================
// Query
// ============================================================================

fn vocaIsString(_: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    return zrun_val_bool(zrun_val_is_string(argAt(args, argc, 0)));
}

fn vocaMatches(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const pat = toPatternStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    var err_code: u32 = ZVOCA_ERR_OK;
    const ok = zvoca_matches(slicePtr(s), s.len, slicePtr(pat), pat.len, &err_code);
    if (err_code != ZVOCA_ERR_OK) return zrun_val_undefined();
    return zrun_val_bool(ok);
}

fn vocaEndsWith(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const end_s = toVocaStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const pos = toOptI64(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    return zrun_val_bool(zvoca_ends_with(slicePtr(s), s.len, slicePtr(end_s), end_s.len, pos != null, pos orelse 0));
}

fn vocaIncludes(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const sub = toVocaStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const pos = toOptI64(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    return zrun_val_bool(zvoca_includes(slicePtr(s), s.len, slicePtr(sub), sub.len, pos != null, pos orelse 0));
}

fn vocaStartsWith(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const prefix = toVocaStr(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const pos = toOptI64(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    return zrun_val_bool(zvoca_starts_with(slicePtr(s), s.len, slicePtr(prefix), prefix.len, pos != null, pos orelse 0));
}

// ============================================================================
// Split
// ============================================================================

fn vocaCodePoints(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    return zvocaU32ListToJSArray(engine, zvoca_code_points(slicePtr(s), s.len));
}

fn vocaSplit(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const sep_arg = argAt(args, argc, 1);
    const limit = toOptUsize(engine, argAt(args, argc, 2)) catch return zrun_val_undefined();
    if (zrun_val_is_regex(sep_arg)) {
        const pat = toPatternStr(engine, sep_arg) orelse return zrun_val_undefined();
        return zvocaListToJSArray(engine, zvoca_split_regex(slicePtr(s), s.len, slicePtr(pat), pat.len, limit != null, limit orelse 0));
    }
    const sep = toOptVocaStr(engine, sep_arg) catch return zrun_val_undefined();
    return zvocaListToJSArray(engine, zvoca_split(slicePtr(s), s.len, optSlicePtr(sep), optSliceLen(sep), limit != null, limit orelse 0));
}

fn vocaWords(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const pat = toOptPatternStr(engine, argAt(args, argc, 1)) catch return zrun_val_undefined();
    return zvocaListToJSArray(engine, zvoca_words(slicePtr(s), s.len, optSlicePtr(pat), optSliceLen(pat)));
}

// ============================================================================
// Strip
// ============================================================================

fn vocaStripTags(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const s = toVocaStr(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    // TODO: forward allowableTags once zvoca.stripTags supports it.
    return zvocaStrToJS(engine, zvoca_strip_tags(slicePtr(s), s.len, null, 0));
}

// ============================================================================
// Method table (all 67 methods + chain wrappers)
// ============================================================================

const MethodEntry = struct {
    name: []const u8,
    arity: u16,
    call: ZRunNativeFn,
};

const voca_methods = [_]MethodEntry{
    // Case (9)
    .{ .name = "camelCase", .arity = 1, .call = wrapUnaryStr(zvoca_camel_case) },
    .{ .name = "capitalize", .arity = 2, .call = vocaCapitalize },
    .{ .name = "decapitalize", .arity = 1, .call = wrapUnaryStr(zvoca_decapitalize) },
    .{ .name = "kebabCase", .arity = 1, .call = wrapUnaryStr(zvoca_kebab_case) },
    .{ .name = "lowerCase", .arity = 1, .call = wrapUnaryStr(zvoca_lower_case) },
    .{ .name = "snakeCase", .arity = 1, .call = wrapUnaryStr(zvoca_snake_case) },
    .{ .name = "swapCase", .arity = 1, .call = wrapUnaryStr(zvoca_swap_case) },
    .{ .name = "titleCase", .arity = 2, .call = vocaTitleCase },
    .{ .name = "upperCase", .arity = 1, .call = wrapUnaryStr(zvoca_upper_case) },
    // Chop (10)
    .{ .name = "charAt", .arity = 2, .call = vocaCharAt },
    .{ .name = "codePointAt", .arity = 2, .call = vocaCodePointAt },
    .{ .name = "first", .arity = 2, .call = vocaFirst },
    .{ .name = "graphemeAt", .arity = 2, .call = vocaGraphemeAt },
    .{ .name = "last", .arity = 2, .call = vocaLast },
    .{ .name = "prune", .arity = 3, .call = vocaPrune },
    .{ .name = "slice", .arity = 3, .call = vocaSlice },
    .{ .name = "substr", .arity = 3, .call = vocaSubstr },
    .{ .name = "substring", .arity = 3, .call = vocaSubstring },
    .{ .name = "truncate", .arity = 3, .call = vocaTruncate },
    // Count (5)
    .{ .name = "count", .arity = 1, .call = wrapUnaryCount(zvoca_count) },
    .{ .name = "countGraphemes", .arity = 1, .call = wrapUnaryCount(zvoca_count_graphemes) },
    .{ .name = "countSubstrings", .arity = 2, .call = vocaCountSubstrings },
    .{ .name = "countWhere", .arity = 3, .call = vocaCountWhere },
    .{ .name = "countWords", .arity = 2, .call = vocaCountWords },
    // Escape (3)
    .{ .name = "escapeHtml", .arity = 1, .call = wrapUnaryStr(zvoca_escape_html) },
    .{ .name = "escapeRegExp", .arity = 1, .call = wrapUnaryStr(zvoca_escape_regexp) },
    .{ .name = "unescapeHtml", .arity = 1, .call = wrapUnaryStr(zvoca_unescape_html) },
    // Format (2)
    .{ .name = "sprintf", .arity = 1, .call = vocaSprintf },
    .{ .name = "vprintf", .arity = 2, .call = vocaVprintf },
    // Index (3)
    .{ .name = "indexOf", .arity = 3, .call = vocaIndexOf },
    .{ .name = "lastIndexOf", .arity = 3, .call = vocaLastIndexOf },
    .{ .name = "search", .arity = 2, .call = vocaSearch },
    // Manipulate (17)
    .{ .name = "insert", .arity = 3, .call = vocaInsert },
    .{ .name = "latinise", .arity = 1, .call = wrapUnaryStr(zvoca_latinise) },
    .{ .name = "pad", .arity = 3, .call = wrapPad(zvoca_pad) },
    .{ .name = "padLeft", .arity = 3, .call = wrapPad(zvoca_pad_left) },
    .{ .name = "padRight", .arity = 3, .call = wrapPad(zvoca_pad_right) },
    .{ .name = "repeat", .arity = 2, .call = vocaRepeat },
    .{ .name = "replace", .arity = 3, .call = vocaReplace },
    .{ .name = "replaceAll", .arity = 3, .call = vocaReplaceAll },
    .{ .name = "reverse", .arity = 1, .call = wrapUnaryStr(zvoca_reverse) },
    .{ .name = "reverseGrapheme", .arity = 1, .call = wrapUnaryStr(zvoca_reverse_grapheme) },
    .{ .name = "slugify", .arity = 1, .call = wrapUnaryStr(zvoca_slugify) },
    .{ .name = "splice", .arity = 4, .call = vocaSplice },
    .{ .name = "tr", .arity = 3, .call = vocaTr },
    .{ .name = "trim", .arity = 2, .call = wrapTrim(zvoca_trim) },
    .{ .name = "trimLeft", .arity = 2, .call = wrapTrim(zvoca_trim_left) },
    .{ .name = "trimRight", .arity = 2, .call = wrapTrim(zvoca_trim_right) },
    .{ .name = "wordWrap", .arity = 2, .call = vocaWordWrap },
    // Query (13)
    .{ .name = "endsWith", .arity = 3, .call = vocaEndsWith },
    .{ .name = "includes", .arity = 3, .call = vocaIncludes },
    .{ .name = "isAlpha", .arity = 1, .call = wrapUnaryBool(zvoca_is_alpha) },
    .{ .name = "isAlphaDigit", .arity = 1, .call = wrapUnaryBool(zvoca_is_alpha_digit) },
    .{ .name = "isBlank", .arity = 1, .call = wrapUnaryBool(zvoca_is_blank) },
    .{ .name = "isDigit", .arity = 1, .call = wrapUnaryBool(zvoca_is_digit) },
    .{ .name = "isEmpty", .arity = 1, .call = wrapUnaryBool(zvoca_is_empty) },
    .{ .name = "isLowerCase", .arity = 1, .call = wrapUnaryBool(zvoca_is_lower_case) },
    .{ .name = "isNumeric", .arity = 1, .call = wrapUnaryBool(zvoca_is_numeric) },
    .{ .name = "isString", .arity = 1, .call = vocaIsString },
    .{ .name = "isUpperCase", .arity = 1, .call = wrapUnaryBool(zvoca_is_upper_case) },
    .{ .name = "matches", .arity = 2, .call = vocaMatches },
    .{ .name = "startsWith", .arity = 3, .call = vocaStartsWith },
    // Split (5)
    .{ .name = "chars", .arity = 1, .call = wrapUnaryStrArray(zvoca_chars) },
    .{ .name = "codePoints", .arity = 1, .call = vocaCodePoints },
    .{ .name = "graphemes", .arity = 1, .call = wrapUnaryStrArray(zvoca_graphemes) },
    .{ .name = "split", .arity = 3, .call = vocaSplit },
    .{ .name = "words", .arity = 2, .call = vocaWords },
    // Strip (2)
    .{ .name = "stripBom", .arity = 1, .call = wrapUnaryStr(zvoca_strip_bom) },
    .{ .name = "stripTags", .arity = 2, .call = vocaStripTags },
};

const InstalledMethod = struct {
    name: []const u8,
    arity: u16,
    call: ZRunNativeFn,
    chain_call: ZRunNativeFn,
};

const installed_methods = blk: {
    @setEvalBranchQuota(10_000);
    var out: [voca_methods.len]InstalledMethod = undefined;
    for (voca_methods, 0..) |m, i| {
        out[i] = .{
            .name = m.name,
            .arity = m.arity,
            .call = m.call,
            .chain_call = makeChainMethod(m.call),
        };
    }
    break :blk out;
};

/// Plugin entry point: registers `globalThis.Voca` (all 67 methods + `chain` + `version`).
pub export fn zrun_plugin_voca_init(engine: *ZRunEngine) callconv(.c) c_int {
    if (zrun_abi_version() != 1 or zvoca_abi_version() != 1) return -1;

    const chain_proto = zrun_new_object(engine);
    setProp(engine, chain_proto, "value", zrun_new_function(engine, "value", 5, 0, chainValueFn, null));
    setProp(engine, chain_proto, "thru", zrun_new_function(engine, "thru", 4, 1, chainThruFn, null));

    const voca_obj = zrun_new_object(engine);
    const ver = std.mem.span(zvoca_version());
    setProp(engine, voca_obj, "version", newStr(engine, ver));
    setProp(engine, voca_obj, "chain", zrun_new_function(engine, "chain", 5, 1, vocaChainFn, null));
    setProp(engine, voca_obj, KEY_CHAIN_PROTO, chain_proto);

    for (installed_methods) |m| {
        setProp(engine, voca_obj, m.name, zrun_new_function(engine, m.name.ptr, m.name.len, m.arity, m.call, null));
        const chain_arity: u16 = if (m.arity > 0) m.arity - 1 else 0;
        setProp(engine, chain_proto, m.name, zrun_new_function(engine, m.name.ptr, m.name.len, chain_arity, m.chain_call, null));
    }

    return zrun_define_global(engine, "Voca", 4, voca_obj);
}
