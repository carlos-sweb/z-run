//! z-run Plugin C-ABI adapter for `z-fetch` (WHATWG Fetch Standard).
//!
//! Links against precompiled `libzfetch.{a,lib,so}` without modifying or
//! coupling `z-fetch` to `z-run`.
//!
//! Exports `zrun_plugin_fetch_init(engine)` registering:
//!   - `globalThis.fetch(url, init?)` -> `Promise<Response>`
//!   - `globalThis.Headers` (`new Headers(init?)` with `.get/.set/.append/.delete/.has`)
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
extern fn zrun_new_function(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: ZRunNativeFn, user_ctx: ?*anyopaque) callconv(.c) ZRunValue;
extern fn zrun_new_constructor(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: ZRunNativeFn, user_ctx: ?*anyopaque) callconv(.c) ZRunValue;
extern fn zrun_get_global(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize) callconv(.c) ZRunValue;
extern fn zrun_call(engine: *ZRunEngine, fn_val: ZRunValue, this_val: ZRunValue, args: ?[*]const ZRunValue, argc: usize) callconv(.c) ZRunValue;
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
extern fn zrun_to_string(engine: *ZRunEngine, v: ZRunValue) callconv(.c) ZRunValue;
extern fn zrun_has_exception(engine: *ZRunEngine) callconv(.c) bool;
extern fn zrun_string_slice(v: ZRunValue, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zrun_new_string(engine: *ZRunEngine, ptr: [*]const u8, len: usize) callconv(.c) ZRunValue;
extern fn zrun_uint8array_slice(engine: *ZRunEngine, v: ZRunValue, out_len: *usize) callconv(.c) ?[*]u8;
extern fn zrun_new_uint8array(engine: *ZRunEngine, len: usize, out_ptr: *?[*]u8) callconv(.c) ZRunValue;
extern fn zrun_new_object(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_set_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_get_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize) callconv(.c) ZRunValue;
extern fn zrun_object_keys(engine: *ZRunEngine, obj: ZRunValue) callconv(.c) ZRunValue;
extern fn zrun_new_array(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_array_len(arr: ZRunValue) callconv(.c) usize;
extern fn zrun_array_get(arr: ZRunValue, index: usize) callconv(.c) ZRunValue;
extern fn zrun_array_push(engine: *ZRunEngine, arr: ZRunValue, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_new_external(engine: *ZRunEngine, ptr: ?*anyopaque, type_tag: u32, finalizer: ?ZRunFinalizer) callconv(.c) ZRunValue;
extern fn zrun_get_external(engine: *ZRunEngine, val: ZRunValue, type_tag: u32) callconv(.c) ?*anyopaque;
extern fn zrun_throw_type_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_new_error_object(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;

// --- z-fetch C-ABI v1 imports (matching include/zfetch.h 1:1) ---
const ZFetchClient = opaque {};
const ZFetchHeaders = opaque {};
const ZFetchResponse = opaque {};

const ZFetchRequestInit = extern struct {
    method: ?[*:0]const u8 = null,
    headers: ?*const ZFetchHeaders = null,
    body: ?[*]const u8 = null,
    body_len: usize = 0,
    redirect: u8 = 0,
    integrity: ?[*:0]const u8 = null,
    timeout_ms: u32 = 0,
    max_body_bytes: usize = 0,
};

extern fn zfetch_abi_version() callconv(.c) u32;
extern fn zfetch_client_new() callconv(.c) ?*ZFetchClient;
extern fn zfetch_client_free(client: ?*ZFetchClient) callconv(.c) void;

extern fn zfetch_headers_new() callconv(.c) ?*ZFetchHeaders;
extern fn zfetch_headers_free(headers: ?*ZFetchHeaders) callconv(.c) void;
extern fn zfetch_headers_set(headers: ?*ZFetchHeaders, name: [*:0]const u8, value: [*:0]const u8) callconv(.c) c_int;
extern fn zfetch_headers_append(headers: ?*ZFetchHeaders, name: [*:0]const u8, value: [*:0]const u8) callconv(.c) c_int;
extern fn zfetch_headers_delete(headers: ?*ZFetchHeaders, name: [*:0]const u8) callconv(.c) c_int;
extern fn zfetch_headers_has(headers: ?*const ZFetchHeaders, name: [*:0]const u8) callconv(.c) c_int;
extern fn zfetch_headers_get(headers: ?*ZFetchHeaders, name: [*:0]const u8) callconv(.c) ?[*:0]const u8;
extern fn zfetch_headers_count(headers: ?*const ZFetchHeaders) callconv(.c) usize;

extern fn zfetch_fetch(
    client: ?*ZFetchClient,
    url: [*:0]const u8,
    init: ?*const ZFetchRequestInit,
    out_response: *?*ZFetchResponse,
) callconv(.c) c_int;

extern fn zfetch_response_free(response: ?*ZFetchResponse) callconv(.c) void;
extern fn zfetch_response_status(response: ?*const ZFetchResponse) callconv(.c) u16;
extern fn zfetch_response_ok(response: ?*const ZFetchResponse) callconv(.c) c_int;
extern fn zfetch_response_redirected(response: ?*const ZFetchResponse) callconv(.c) c_int;
extern fn zfetch_response_url(response: ?*ZFetchResponse) callconv(.c) ?[*:0]const u8;
extern fn zfetch_response_body(response: ?*const ZFetchResponse, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zfetch_response_header_get(response: ?*ZFetchResponse, name: [*:0]const u8) callconv(.c) ?[*:0]const u8;
extern fn zfetch_response_set_cookie_count(response: ?*const ZFetchResponse) callconv(.c) usize;
extern fn zfetch_response_set_cookie_at(response: ?*ZFetchResponse, index: usize) callconv(.c) ?[*:0]const u8;

// External type tags
const TAG_HEADERS: u32 = 0x5A464844; // "ZFHD"
const TAG_RESPONSE: u32 = 0x5A465253; // "ZFRS"

// Shared lazy client (reuses HTTP keep-alive pool & OS Root CA bundle)
var shared_client: ?*ZFetchClient = null;

fn getClient() ?*ZFetchClient {
    if (shared_client) |c| return c;
    const c = zfetch_client_new() orelse return null;
    shared_client = c;
    return c;
}

fn headersFinalizer(ptr: ?*anyopaque) callconv(.c) void {
    if (ptr) |p| zfetch_headers_free(@ptrCast(p));
}

fn responseFinalizer(ptr: ?*anyopaque) callconv(.c) void {
    if (ptr) |p| zfetch_response_free(@ptrCast(p));
}

// --- Helpers ---
fn setProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8, val: ZRunValue) void {
    _ = zrun_set_prop(engine, obj, key.ptr, key.len, val);
}

fn getProp(engine: *ZRunEngine, obj: ZRunValue, key: []const u8) ZRunValue {
    return zrun_get_prop(engine, obj, key.ptr, key.len);
}

fn newStr(engine: *ZRunEngine, s: []const u8) ZRunValue {
    return zrun_new_string(engine, s.ptr, s.len);
}

fn getStr(v: ZRunValue) ?[]const u8 {
    var len: usize = 0;
    const ptr = zrun_string_slice(v, &len) orelse return null;
    return ptr[0..len];
}

fn allocZ(s: []const u8) ?[:0]u8 {
    const buf = gpa.alloc(u8, s.len + 1) catch return null;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    return buf[0..s.len :0];
}

fn freeZ(z: [:0]u8) void {
    gpa.free(z.ptr[0 .. z.len + 1]);
}

fn throwType(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    return zrun_throw_type_error(engine, msg.ptr, msg.len);
}

fn throwErr(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    return zrun_throw_error(engine, msg.ptr, msg.len);
}

fn promiseResolve(engine: *ZRunEngine, val: ZRunValue) ZRunValue {
    const p_ctor = zrun_get_global(engine, "Promise", 7);
    if (zrun_val_is_undefined(p_ctor)) return val;
    const resolve_fn = getProp(engine, p_ctor, "resolve");
    if (zrun_val_is_undefined(resolve_fn)) return val;
    var a = [_]ZRunValue{val};
    return zrun_call(engine, resolve_fn, p_ctor, &a, 1);
}

fn promiseReject(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    const err_obj = zrun_new_error_object(engine, msg.ptr, msg.len);
    const p_ctor = zrun_get_global(engine, "Promise", 7);
    if (zrun_val_is_undefined(p_ctor)) return throwErr(engine, msg);
    const reject_fn = getProp(engine, p_ctor, "reject");
    if (zrun_val_is_undefined(reject_fn)) return throwErr(engine, msg);
    var a = [_]ZRunValue{err_obj};
    return zrun_call(engine, reject_fn, p_ctor, &a, 1);
}

fn errorCodeMessage(code: c_int) []const u8 {
    return switch (code) {
        -1 => "fetch: invalid URL",
        -2 => "fetch: unsupported URL scheme (expected http:, https:, or data:)",
        -3 => "fetch: forbidden HTTP method (CONNECT, TRACE, TRACK)",
        -4 => "fetch: invalid HTTP method",
        -5 => "fetch: invalid header name or value",
        -6 => "fetch: headers are immutable",
        -7 => "fetch: body already used",
        -8 => "fetch: GET/HEAD requests cannot have a body",
        -9 => "fetch: too many redirects (>20)",
        -10 => "fetch: redirect rejected (redirect: 'error')",
        -11 => "fetch: subresource integrity (SRI) mismatch",
        -12 => "fetch: response body exceeded maxBodyBytes",
        -13 => "fetch: request aborted",
        -14 => "fetch: request timed out",
        -15 => "fetch: network error",
        -16 => "fetch: TLS handshake or certificate error",
        -17 => "fetch: decompression error",
        -18 => "fetch: invalid data: URL",
        -19 => "fetch: invalid argument",
        -20 => "fetch: out of memory",
        else => "fetch: unknown error",
    };
}

// --- Headers JS methods ---
fn headersGetFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const ptr = zrun_get_external(engine, this_val, TAG_HEADERS) orelse return throwType(engine, "Headers.get: invalid receiver");
    if (argc < 1) return zrun_val_null();
    const name = getStr(zrun_to_string(engine, args[0])) orelse return zrun_val_null();
    const name_z = allocZ(name) orelse return throwErr(engine, "Out of memory");
    defer freeZ(name_z);
    const val = zfetch_headers_get(@ptrCast(ptr), name_z.ptr) orelse return zrun_val_null();
    return newStr(engine, std.mem.span(val));
}

fn headersHasFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const ptr = zrun_get_external(engine, this_val, TAG_HEADERS) orelse return throwType(engine, "Headers.has: invalid receiver");
    if (argc < 1) return zrun_val_bool(false);
    const name = getStr(zrun_to_string(engine, args[0])) orelse return zrun_val_bool(false);
    const name_z = allocZ(name) orelse return throwErr(engine, "Out of memory");
    defer freeZ(name_z);
    return zrun_val_bool(zfetch_headers_has(@ptrCast(ptr), name_z.ptr) != 0);
}

fn headersSetFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const ptr = zrun_get_external(engine, this_val, TAG_HEADERS) orelse return throwType(engine, "Headers.set: invalid receiver");
    if (argc < 2) return throwType(engine, "Headers.set requires (name, value)");
    const name = getStr(zrun_to_string(engine, args[0])) orelse return throwType(engine, "Headers.set: invalid name");
    const val = getStr(zrun_to_string(engine, args[1])) orelse return throwType(engine, "Headers.set: invalid value");
    const name_z = allocZ(name) orelse return throwErr(engine, "Out of memory");
    defer freeZ(name_z);
    const val_z = allocZ(val) orelse return throwErr(engine, "Out of memory");
    defer freeZ(val_z);
    const rc = zfetch_headers_set(@ptrCast(ptr), name_z.ptr, val_z.ptr);
    if (rc != 0) return throwType(engine, errorCodeMessage(rc));
    return zrun_val_undefined();
}

fn headersAppendFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const ptr = zrun_get_external(engine, this_val, TAG_HEADERS) orelse return throwType(engine, "Headers.append: invalid receiver");
    if (argc < 2) return throwType(engine, "Headers.append requires (name, value)");
    const name = getStr(zrun_to_string(engine, args[0])) orelse return throwType(engine, "Headers.append: invalid name");
    const val = getStr(zrun_to_string(engine, args[1])) orelse return throwType(engine, "Headers.append: invalid value");
    const name_z = allocZ(name) orelse return throwErr(engine, "Out of memory");
    defer freeZ(name_z);
    const val_z = allocZ(val) orelse return throwErr(engine, "Out of memory");
    defer freeZ(val_z);
    const rc = zfetch_headers_append(@ptrCast(ptr), name_z.ptr, val_z.ptr);
    if (rc != 0) return throwType(engine, errorCodeMessage(rc));
    return zrun_val_undefined();
}

fn headersDeleteFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const ptr = zrun_get_external(engine, this_val, TAG_HEADERS) orelse return throwType(engine, "Headers.delete: invalid receiver");
    if (argc < 1) return zrun_val_undefined();
    const name = getStr(zrun_to_string(engine, args[0])) orelse return throwType(engine, "Headers.delete: invalid name");
    const name_z = allocZ(name) orelse return throwErr(engine, "Out of memory");
    defer freeZ(name_z);
    const rc = zfetch_headers_delete(@ptrCast(ptr), name_z.ptr);
    if (rc != 0) return throwType(engine, errorCodeMessage(rc));
    return zrun_val_undefined();
}

fn headersCtorFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const hdrs = zfetch_headers_new() orelse return throwErr(engine, "Out of memory");
    if (argc >= 1 and zrun_val_is_object(args[0])) {
        const keys = zrun_object_keys(engine, args[0]);
        const n = zrun_array_len(keys);
        for (0..n) |i| {
            const k_val = zrun_array_get(keys, i);
            const k = getStr(k_val) orelse continue;
            const v_raw = getProp(engine, args[0], k);
            const v = getStr(zrun_to_string(engine, v_raw)) orelse continue;
            const k_z = allocZ(k) orelse {
                zfetch_headers_free(hdrs);
                return throwErr(engine, "Out of memory");
            };
            defer freeZ(k_z);
            const v_z = allocZ(v) orelse {
                zfetch_headers_free(hdrs);
                return throwErr(engine, "Out of memory");
            };
            defer freeZ(v_z);
            const rc = zfetch_headers_append(hdrs, k_z.ptr, v_z.ptr);
            if (rc != 0) {
                zfetch_headers_free(hdrs);
                return throwType(engine, errorCodeMessage(rc));
            }
        }
    }
    const obj = zrun_new_external(engine, hdrs, TAG_HEADERS, headersFinalizer);
    setProp(engine, obj, "get", zrun_new_function(engine, "get", 3, 1, headersGetFn, null));
    setProp(engine, obj, "has", zrun_new_function(engine, "has", 3, 1, headersHasFn, null));
    setProp(engine, obj, "set", zrun_new_function(engine, "set", 3, 2, headersSetFn, null));
    setProp(engine, obj, "append", zrun_new_function(engine, "append", 6, 2, headersAppendFn, null));
    setProp(engine, obj, "delete", zrun_new_function(engine, "delete", 6, 1, headersDeleteFn, null));
    return obj;
}

// --- Response.headers methods ---
fn respHeadersGetFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const resp_val = getProp(engine, this_val, "\x00resp");
    const ptr = zrun_get_external(engine, resp_val, TAG_RESPONSE) orelse return zrun_val_null();
    if (argc < 1) return zrun_val_null();
    const name = getStr(zrun_to_string(engine, args[0])) orelse return zrun_val_null();
    const name_z = allocZ(name) orelse return throwErr(engine, "Out of memory");
    defer freeZ(name_z);
    const val = zfetch_response_header_get(@ptrCast(ptr), name_z.ptr) orelse return zrun_val_null();
    return newStr(engine, std.mem.span(val));
}

fn respHeadersHasFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const resp_val = getProp(engine, this_val, "\x00resp");
    const ptr = zrun_get_external(engine, resp_val, TAG_RESPONSE) orelse return zrun_val_bool(false);
    if (argc < 1) return zrun_val_bool(false);
    const name = getStr(zrun_to_string(engine, args[0])) orelse return zrun_val_bool(false);
    const name_z = allocZ(name) orelse return throwErr(engine, "Out of memory");
    defer freeZ(name_z);
    return zrun_val_bool(zfetch_response_header_get(@ptrCast(ptr), name_z.ptr) != null);
}

fn respHeadersGetSetCookieFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, _: [*]const ZRunValue, _: usize) callconv(.c) ZRunValue {
    const arr = zrun_new_array(engine);
    const resp_val = getProp(engine, this_val, "\x00resp");
    const ptr = zrun_get_external(engine, resp_val, TAG_RESPONSE) orelse return arr;
    const count = zfetch_response_set_cookie_count(@ptrCast(ptr));
    for (0..count) |i| {
        if (zfetch_response_set_cookie_at(@ptrCast(ptr), i)) |c_str| {
            _ = zrun_array_push(engine, arr, newStr(engine, std.mem.span(c_str)));
        }
    }
    return arr;
}

// --- Response body methods ---
fn checkAndMarkBodyUsed(engine: *ZRunEngine, this_val: ZRunValue) bool {
    const used = getProp(engine, this_val, "bodyUsed");
    if (!zrun_val_is_undefined(used) and !zrun_val_is_null(used)) {
        // Check if already true via zrun_val_is_number/bool: simple check
        if (used == zrun_val_bool(true)) return false;
    }
    setProp(engine, this_val, "bodyUsed", zrun_val_bool(true));
    return true;
}

fn respTextFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, _: [*]const ZRunValue, _: usize) callconv(.c) ZRunValue {
    const ptr = zrun_get_external(engine, this_val, TAG_RESPONSE) orelse return promiseReject(engine, "Response.text: invalid receiver");
    if (!checkAndMarkBodyUsed(engine, this_val)) return promiseReject(engine, "TypeError: Body has already been consumed");
    var len: usize = 0;
    const body = zfetch_response_body(@ptrCast(ptr), &len) orelse return promiseResolve(engine, newStr(engine, ""));
    return promiseResolve(engine, newStr(engine, body[0..len]));
}

fn respJsonFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, _: [*]const ZRunValue, _: usize) callconv(.c) ZRunValue {
    const ptr = zrun_get_external(engine, this_val, TAG_RESPONSE) orelse return promiseReject(engine, "Response.json: invalid receiver");
    if (!checkAndMarkBodyUsed(engine, this_val)) return promiseReject(engine, "TypeError: Body has already been consumed");
    var len: usize = 0;
    const body = zfetch_response_body(@ptrCast(ptr), &len) orelse return promiseReject(engine, "SyntaxError: Unexpected end of JSON input");
    const json_str = newStr(engine, body[0..len]);

    const json_obj = zrun_get_global(engine, "JSON", 4);
    const parse_fn = getProp(engine, json_obj, "parse");
    var a = [_]ZRunValue{json_str};
    const parsed = zrun_call(engine, parse_fn, json_obj, &a, 1);
    if (zrun_has_exception(engine)) return promiseReject(engine, "SyntaxError: Invalid JSON in response body");
    return promiseResolve(engine, parsed);
}

fn respBytesFn(engine: *ZRunEngine, _: ?*anyopaque, this_val: ZRunValue, _: [*]const ZRunValue, _: usize) callconv(.c) ZRunValue {
    const ptr = zrun_get_external(engine, this_val, TAG_RESPONSE) orelse return promiseReject(engine, "Response.bytes: invalid receiver");
    if (!checkAndMarkBodyUsed(engine, this_val)) return promiseReject(engine, "TypeError: Body has already been consumed");
    var len: usize = 0;
    const body = zfetch_response_body(@ptrCast(ptr), &len);
    var dst_ptr: ?[*]u8 = null;
    const u8arr = zrun_new_uint8array(engine, len, &dst_ptr);
    if (body != null and dst_ptr != null and len > 0) {
        @memcpy(dst_ptr.?[0..len], body.?[0..len]);
    }
    return promiseResolve(engine, u8arr);
}

// --- globalThis.fetch(url, init?) ---
fn fetchFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 1) return promiseReject(engine, "TypeError: fetch() requires a URL argument");
    const url_str = getStr(zrun_to_string(engine, args[0])) orelse return promiseReject(engine, "TypeError: fetch() URL must be a string");
    const url_z = allocZ(url_str) orelse return promiseReject(engine, "Out of memory");
    defer freeZ(url_z);

    const client = getClient() orelse return promiseReject(engine, "fetch: failed to initialize HTTP client");

    var c_init: ZFetchRequestInit = .{};
    var method_z: ?[:0]u8 = null;
    defer if (method_z) |m| freeZ(m);
    var integrity_z: ?[:0]u8 = null;
    defer if (integrity_z) |i| freeZ(i);
    var temp_headers: ?*ZFetchHeaders = null;
    defer if (temp_headers) |h| zfetch_headers_free(h);

    if (argc >= 2 and zrun_val_is_object(args[1])) {
        const opts = args[1];

        const m_val = getProp(engine, opts, "method");
        if (zrun_val_is_string(m_val)) {
            if (getStr(m_val)) |ms| {
                method_z = allocZ(ms) orelse return promiseReject(engine, "Out of memory");
                c_init.method = method_z.?.ptr;
            }
        }

        const r_val = getProp(engine, opts, "redirect");
        if (zrun_val_is_string(r_val)) {
            if (getStr(r_val)) |rs| {
                if (std.mem.eql(u8, rs, "follow")) {
                    c_init.redirect = 0;
                } else if (std.mem.eql(u8, rs, "manual")) {
                    c_init.redirect = 1;
                } else if (std.mem.eql(u8, rs, "error")) {
                    c_init.redirect = 2;
                } else {
                    return promiseReject(engine, "TypeError: invalid redirect mode (expected 'follow', 'manual', or 'error')");
                }
            }
        }

        const integ_val = getProp(engine, opts, "integrity");
        if (zrun_val_is_string(integ_val)) {
            if (getStr(integ_val)) |is| {
                integrity_z = allocZ(is) orelse return promiseReject(engine, "Out of memory");
                c_init.integrity = integrity_z.?.ptr;
            }
        }

        const to_val = getProp(engine, opts, "timeoutMs");
        if (zrun_val_is_number(to_val)) {
            const n = zrun_val_as_number(to_val);
            if (n > 0) c_init.timeout_ms = @intFromFloat(n);
        }

        const max_val = getProp(engine, opts, "maxBodyBytes");
        if (zrun_val_is_number(max_val)) {
            const n = zrun_val_as_number(max_val);
            if (n > 0) c_init.max_body_bytes = @intFromFloat(n);
        }

        const b_val = getProp(engine, opts, "body");
        if (!zrun_val_is_undefined(b_val) and !zrun_val_is_null(b_val)) {
            var u8_len: usize = 0;
            if (zrun_uint8array_slice(engine, b_val, &u8_len)) |u8_ptr| {
                c_init.body = u8_ptr;
                c_init.body_len = u8_len;
            } else if (getStr(zrun_to_string(engine, b_val))) |bs| {
                c_init.body = bs.ptr;
                c_init.body_len = bs.len;
            }
        }

        const h_val = getProp(engine, opts, "headers");
        if (zrun_val_is_object(h_val)) {
            if (zrun_get_external(engine, h_val, TAG_HEADERS)) |ext_h| {
                c_init.headers = @ptrCast(ext_h);
            } else {
                const th = zfetch_headers_new() orelse return promiseReject(engine, "Out of memory");
                temp_headers = th;
                const keys = zrun_object_keys(engine, h_val);
                const n = zrun_array_len(keys);
                for (0..n) |i| {
                    const k_val = zrun_array_get(keys, i);
                    const k = getStr(k_val) orelse continue;
                    const v_raw = getProp(engine, h_val, k);
                    const v = getStr(zrun_to_string(engine, v_raw)) orelse continue;
                    const k_z = allocZ(k) orelse return promiseReject(engine, "Out of memory");
                    defer freeZ(k_z);
                    const v_z = allocZ(v) orelse return promiseReject(engine, "Out of memory");
                    defer freeZ(v_z);
                    const rc = zfetch_headers_append(th, k_z.ptr, v_z.ptr);
                    if (rc != 0) return promiseReject(engine, errorCodeMessage(rc));
                }
                c_init.headers = th;
            }
        }
    }

    var resp_ptr: ?*ZFetchResponse = null;
    const rc = zfetch_fetch(client, url_z.ptr, &c_init, &resp_ptr);
    if (rc != 0 or resp_ptr == null) {
        return promiseReject(engine, errorCodeMessage(rc));
    }

    const resp = resp_ptr.?;
    const resp_obj = zrun_new_external(engine, resp, TAG_RESPONSE, responseFinalizer);
    setProp(engine, resp_obj, "status", zrun_val_number(@floatFromInt(zfetch_response_status(resp))));
    setProp(engine, resp_obj, "ok", zrun_val_bool(zfetch_response_ok(resp) != 0));
    setProp(engine, resp_obj, "redirected", zrun_val_bool(zfetch_response_redirected(resp) != 0));
    setProp(engine, resp_obj, "bodyUsed", zrun_val_bool(false));
    if (zfetch_response_url(resp)) |u_cstr| {
        setProp(engine, resp_obj, "url", newStr(engine, std.mem.span(u_cstr)));
    } else {
        setProp(engine, resp_obj, "url", newStr(engine, url_str));
    }

    // Response.headers wrapper
    const hdr_obj = zrun_new_object(engine);
    setProp(engine, hdr_obj, "\x00resp", resp_obj);
    setProp(engine, hdr_obj, "get", zrun_new_function(engine, "get", 3, 1, respHeadersGetFn, null));
    setProp(engine, hdr_obj, "has", zrun_new_function(engine, "has", 3, 1, respHeadersHasFn, null));
    setProp(engine, hdr_obj, "getSetCookie", zrun_new_function(engine, "getSetCookie", 12, 0, respHeadersGetSetCookieFn, null));
    setProp(engine, resp_obj, "headers", hdr_obj);

    // Response body methods
    setProp(engine, resp_obj, "text", zrun_new_function(engine, "text", 4, 0, respTextFn, null));
    setProp(engine, resp_obj, "json", zrun_new_function(engine, "json", 4, 0, respJsonFn, null));
    setProp(engine, resp_obj, "bytes", zrun_new_function(engine, "bytes", 5, 0, respBytesFn, null));
    setProp(engine, resp_obj, "arrayBuffer", zrun_new_function(engine, "arrayBuffer", 11, 0, respBytesFn, null));

    return promiseResolve(engine, resp_obj);
}

pub export fn zrun_plugin_fetch_init(engine: *ZRunEngine) callconv(.c) c_int {
    if (zrun_abi_version() != 1) return 1;
    if (zfetch_abi_version() != 1) return 1;

    const fetch_fn = zrun_new_function(engine, "fetch", 5, 1, fetchFn, null);
    if (zrun_define_global(engine, "fetch", 5, fetch_fn) != 0) return 1;

    const headers_ctor = zrun_new_constructor(engine, "Headers", 7, 0, headersCtorFn, null);
    if (zrun_define_global(engine, "Headers", 7, headers_ctor) != 0) return 1;

    return 0;
}
