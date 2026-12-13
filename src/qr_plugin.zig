//! z-run Plugin C-ABI adapter for `z-libqr` (all 3 tiers: t1, t2, t3).
//!
//! Links against precompiled `libzqr_t1`, `libzqr_t2`, `libzqr_t3` without
//! modifying or coupling `z-libqr` to `z-run`.
//!
//! Exports `zrun_plugin_qr_init(engine)` registering `globalThis.Qr`:
//!   - `Qr.encode(data, opts?)` -> `{ version, size, ecc, mask, mode, modules: Uint8Array }`
//!   - `Qr.encodeSequence(data, opts?)` -> `{ count, parity, symbols: [...] }`
//!   - `Qr.toSvg(dataOrMatrix, opts?)` -> `string`
//!   - `Qr.toPng(dataOrMatrix, opts?)` -> `Uint8Array`
//!   - `Qr.toAscii(dataOrMatrix, opts?)` -> `string`
//!   - `Qr.decode(modules, size)` -> `{ text, data, version, ecc, mask, modesUsed, ... }`
//!   - `Qr.decodeImage(pixels, width, height)` -> same DecodeResult
//!   - `Qr.t1`, `Qr.t2`, `Qr.t3` -> tier-bound namespaces (`maxVersion`: 6, 10, 40)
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
extern fn zrun_abi_version() callconv(.c) u32;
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
extern fn zrun_to_bool(v: ZRunValue) callconv(.c) bool;
extern fn zrun_string_slice(v: ZRunValue, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zrun_new_string(engine: *ZRunEngine, ptr: [*]const u8, len: usize) callconv(.c) ZRunValue;
extern fn zrun_uint8array_slice(engine: *ZRunEngine, v: ZRunValue, out_len: *usize) callconv(.c) ?[*]u8;
extern fn zrun_new_uint8array(engine: *ZRunEngine, len: usize, out_ptr: *?[*]u8) callconv(.c) ZRunValue;
extern fn zrun_new_object(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_set_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_get_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize) callconv(.c) ZRunValue;
extern fn zrun_new_array(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_array_push(engine: *ZRunEngine, arr: ZRunValue, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_throw_type_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_range_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;

// --- z-libqr C-ABI types (matching include/zqr.h 1:1) ---
const ZqrMatrix = extern struct {
    version: u8 = 0,
    size: u8 = 0,
    ecc: u8 = 0,
    mask: u8 = 0,
    mode: u8 = 0,
    reserved: [3]u8 = .{ 0, 0, 0 },
    modules: ?[*]const u8 = null,
};

const ZqrOptions = extern struct {
    min_version: c_int = 0,
    max_version: c_int = 0,
    ecc: c_int = 1, // medium
    mask: c_int = -1,
    kanji: c_int = 0,
    optimize: c_int = 1,
    fnc1: c_int = 0,
    fnc1_app_indicator: u8 = 0,
    reserved: [3]u8 = .{ 0, 0, 0 },
    has_eci: c_int = 0,
    eci: u32 = 0,
};

const ZqrSequenceOptions = extern struct {
    min_version: c_int = 0,
    max_version: c_int = 0,
    ecc: c_int = 1,
    mask: c_int = -1,
    kanji: c_int = 0,
    optimize: c_int = 1,
    fnc1: c_int = 0,
    fnc1_app_indicator: u8 = 0,
    reserved: [3]u8 = .{ 0, 0, 0 },
    has_eci: c_int = 0,
    eci: u32 = 0,
    symbol_count: c_int = 0,
};

const ZqrRenderOptions = extern struct {
    quiet_zone: u8 = 4,
    scale: u8 = 8,
    dot_shape: u8 = 0,
    eye_shape: u8 = 0,
    foreground: u32 = 0x000000FF,
    background: u32 = 0xFFFFFFFF,
};

const ZqrDecodeResult = extern struct {
    bytes_written: u32 = 0,
    version: u8 = 0,
    ecc: u8 = 0,
    mask: u8 = 0,
    modes_used: u8 = 0,
    errors_corrected_format: u8 = 0,
    errors_corrected_version: u8 = 0,
    errors_corrected_data: u16 = 0,
    has_sa: u8 = 0,
    sa_position: u8 = 0,
    sa_total: u8 = 0,
    sa_parity: u8 = 0,
    has_eci: u8 = 0,
    _pad1: [3]u8 = .{ 0, 0, 0 },
    eci: u32 = 0,
    has_fnc1: u8 = 0,
    fnc1_mode: u8 = 0,
    fnc1_app_indicator: u8 = 0,
    _pad2: [1]u8 = .{0},
};

// --- Tier 1 externs ---
extern fn zqr_t1_encode_advanced(data: [*]const u8, len: usize, opts: *const ZqrOptions, buf: [*]u8, buf_len: usize, out: *ZqrMatrix) callconv(.c) c_int;
extern fn zqr_t1_encode_sequence(data: [*]const u8, len: usize, opts: *const ZqrSequenceOptions, buf: ?[*]u8, buf_len: usize, out: ?[*]ZqrMatrix, out_cap: usize, out_count: *usize, out_parity: *u8) callconv(.c) c_int;
extern fn zqr_t1_render_svg_ex(matrix: *const ZqrMatrix, opts: *const ZqrRenderOptions, buf: ?[*]u8, buf_len: usize, out_len: *usize) callconv(.c) c_int;
extern fn zqr_t1_render_png_ex(matrix: *const ZqrMatrix, opts: *const ZqrRenderOptions, buf: ?[*]u8, buf_len: usize, out_len: *usize) callconv(.c) c_int;
extern fn zqr_t1_decode(matrix: [*]const u8, size: u8, out: [*]u8, out_len: usize, res: *ZqrDecodeResult) callconv(.c) c_int;
extern fn zqr_t1_decode_image(pixels: [*]const u8, w: usize, h: usize, scratch: [*]u8, scratch_len: usize, out: [*]u8, out_len: usize, res: *ZqrDecodeResult) callconv(.c) c_int;
extern fn zqr_t1_buffer_len(version: c_int) callconv(.c) usize;
extern fn zqr_t1_sequence_buffer_len(version: c_int, count: c_int) callconv(.c) usize;
extern fn zqr_t1_decode_buffer_len(version: c_int, ecc: c_int) callconv(.c) usize;
extern fn zqr_t1_image_buffer_len(w: usize, h: usize) callconv(.c) usize;
extern fn zqr_t1_max_version() callconv(.c) c_int;
extern fn zqr_t1_strerror(code: c_int) callconv(.c) [*:0]const u8;
extern fn zqr_t1_decode_image_strerror(code: c_int) callconv(.c) [*:0]const u8;

// --- Tier 2 externs ---
extern fn zqr_t2_encode_advanced(data: [*]const u8, len: usize, opts: *const ZqrOptions, buf: [*]u8, buf_len: usize, out: *ZqrMatrix) callconv(.c) c_int;
extern fn zqr_t2_encode_sequence(data: [*]const u8, len: usize, opts: *const ZqrSequenceOptions, buf: ?[*]u8, buf_len: usize, out: ?[*]ZqrMatrix, out_cap: usize, out_count: *usize, out_parity: *u8) callconv(.c) c_int;
extern fn zqr_t2_render_svg_ex(matrix: *const ZqrMatrix, opts: *const ZqrRenderOptions, buf: ?[*]u8, buf_len: usize, out_len: *usize) callconv(.c) c_int;
extern fn zqr_t2_render_png_ex(matrix: *const ZqrMatrix, opts: *const ZqrRenderOptions, buf: ?[*]u8, buf_len: usize, out_len: *usize) callconv(.c) c_int;
extern fn zqr_t2_decode(matrix: [*]const u8, size: u8, out: [*]u8, out_len: usize, res: *ZqrDecodeResult) callconv(.c) c_int;
extern fn zqr_t2_decode_image(pixels: [*]const u8, w: usize, h: usize, scratch: [*]u8, scratch_len: usize, out: [*]u8, out_len: usize, res: *ZqrDecodeResult) callconv(.c) c_int;
extern fn zqr_t2_buffer_len(version: c_int) callconv(.c) usize;
extern fn zqr_t2_sequence_buffer_len(version: c_int, count: c_int) callconv(.c) usize;
extern fn zqr_t2_decode_buffer_len(version: c_int, ecc: c_int) callconv(.c) usize;
extern fn zqr_t2_image_buffer_len(w: usize, h: usize) callconv(.c) usize;
extern fn zqr_t2_max_version() callconv(.c) c_int;
extern fn zqr_t2_strerror(code: c_int) callconv(.c) [*:0]const u8;
extern fn zqr_t2_decode_image_strerror(code: c_int) callconv(.c) [*:0]const u8;

// --- Tier 3 externs ---
extern fn zqr_t3_encode_advanced(data: [*]const u8, len: usize, opts: *const ZqrOptions, buf: [*]u8, buf_len: usize, out: *ZqrMatrix) callconv(.c) c_int;
extern fn zqr_t3_encode_sequence(data: [*]const u8, len: usize, opts: *const ZqrSequenceOptions, buf: ?[*]u8, buf_len: usize, out: ?[*]ZqrMatrix, out_cap: usize, out_count: *usize, out_parity: *u8) callconv(.c) c_int;
extern fn zqr_t3_render_svg_ex(matrix: *const ZqrMatrix, opts: *const ZqrRenderOptions, buf: ?[*]u8, buf_len: usize, out_len: *usize) callconv(.c) c_int;
extern fn zqr_t3_render_png_ex(matrix: *const ZqrMatrix, opts: *const ZqrRenderOptions, buf: ?[*]u8, buf_len: usize, out_len: *usize) callconv(.c) c_int;
extern fn zqr_t3_decode(matrix: [*]const u8, size: u8, out: [*]u8, out_len: usize, res: *ZqrDecodeResult) callconv(.c) c_int;
extern fn zqr_t3_decode_image(pixels: [*]const u8, w: usize, h: usize, scratch: [*]u8, scratch_len: usize, out: [*]u8, out_len: usize, res: *ZqrDecodeResult) callconv(.c) c_int;
extern fn zqr_t3_buffer_len(version: c_int) callconv(.c) usize;
extern fn zqr_t3_sequence_buffer_len(version: c_int, count: c_int) callconv(.c) usize;
extern fn zqr_t3_decode_buffer_len(version: c_int, ecc: c_int) callconv(.c) usize;
extern fn zqr_t3_image_buffer_len(w: usize, h: usize) callconv(.c) usize;
extern fn zqr_t3_max_version() callconv(.c) c_int;
extern fn zqr_t3_strerror(code: c_int) callconv(.c) [*:0]const u8;
extern fn zqr_t3_decode_image_strerror(code: c_int) callconv(.c) [*:0]const u8;

const TierVtable = struct {
    tier_num: u8,
    encode_advanced: *const fn ([*]const u8, usize, *const ZqrOptions, [*]u8, usize, *ZqrMatrix) callconv(.c) c_int,
    encode_sequence: *const fn ([*]const u8, usize, *const ZqrSequenceOptions, ?[*]u8, usize, ?[*]ZqrMatrix, usize, *usize, *u8) callconv(.c) c_int,
    render_svg_ex: *const fn (*const ZqrMatrix, *const ZqrRenderOptions, ?[*]u8, usize, *usize) callconv(.c) c_int,
    render_png_ex: *const fn (*const ZqrMatrix, *const ZqrRenderOptions, ?[*]u8, usize, *usize) callconv(.c) c_int,
    decode: *const fn ([*]const u8, u8, [*]u8, usize, *ZqrDecodeResult) callconv(.c) c_int,
    decode_image: *const fn ([*]const u8, usize, usize, [*]u8, usize, [*]u8, usize, *ZqrDecodeResult) callconv(.c) c_int,
    buffer_len: *const fn (c_int) callconv(.c) usize,
    sequence_buffer_len: *const fn (c_int, c_int) callconv(.c) usize,
    decode_buffer_len: *const fn (c_int, c_int) callconv(.c) usize,
    image_buffer_len: *const fn (usize, usize) callconv(.c) usize,
    max_version: *const fn () callconv(.c) c_int,
    strerror: *const fn (c_int) callconv(.c) [*:0]const u8,
    decode_strerror: *const fn (c_int) callconv(.c) [*:0]const u8,
};

const tier1_vt = TierVtable{
    .tier_num = 1,
    .encode_advanced = zqr_t1_encode_advanced,
    .encode_sequence = zqr_t1_encode_sequence,
    .render_svg_ex = zqr_t1_render_svg_ex,
    .render_png_ex = zqr_t1_render_png_ex,
    .decode = zqr_t1_decode,
    .decode_image = zqr_t1_decode_image,
    .buffer_len = zqr_t1_buffer_len,
    .sequence_buffer_len = zqr_t1_sequence_buffer_len,
    .decode_buffer_len = zqr_t1_decode_buffer_len,
    .image_buffer_len = zqr_t1_image_buffer_len,
    .max_version = zqr_t1_max_version,
    .strerror = zqr_t1_strerror,
    .decode_strerror = zqr_t1_decode_image_strerror,
};

const tier2_vt = TierVtable{
    .tier_num = 2,
    .encode_advanced = zqr_t2_encode_advanced,
    .encode_sequence = zqr_t2_encode_sequence,
    .render_svg_ex = zqr_t2_render_svg_ex,
    .render_png_ex = zqr_t2_render_png_ex,
    .decode = zqr_t2_decode,
    .decode_image = zqr_t2_decode_image,
    .buffer_len = zqr_t2_buffer_len,
    .sequence_buffer_len = zqr_t2_sequence_buffer_len,
    .decode_buffer_len = zqr_t2_decode_buffer_len,
    .image_buffer_len = zqr_t2_image_buffer_len,
    .max_version = zqr_t2_max_version,
    .strerror = zqr_t2_strerror,
    .decode_strerror = zqr_t2_decode_image_strerror,
};

const tier3_vt = TierVtable{
    .tier_num = 3,
    .encode_advanced = zqr_t3_encode_advanced,
    .encode_sequence = zqr_t3_encode_sequence,
    .render_svg_ex = zqr_t3_render_svg_ex,
    .render_png_ex = zqr_t3_render_png_ex,
    .decode = zqr_t3_decode,
    .decode_image = zqr_t3_decode_image,
    .buffer_len = zqr_t3_buffer_len,
    .sequence_buffer_len = zqr_t3_sequence_buffer_len,
    .decode_buffer_len = zqr_t3_decode_buffer_len,
    .image_buffer_len = zqr_t3_image_buffer_len,
    .max_version = zqr_t3_max_version,
    .strerror = zqr_t3_strerror,
    .decode_strerror = zqr_t3_decode_image_strerror,
};

inline fn argAt(args: [*]const ZRunValue, argc: usize, i: usize) ZRunValue {
    return if (i < argc) args[i] else zrun_val_undefined();
}

inline fn asString(v: ZRunValue) ?[]const u8 {
    var len: usize = 0;
    const ptr = zrun_string_slice(v, &len) orelse return null;
    return ptr[0..len];
}

inline fn newStr(engine: *ZRunEngine, s: []const u8) ZRunValue {
    return zrun_new_string(engine, s.ptr, s.len);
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

inline fn throwErr(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    return zrun_throw_error(engine, msg.ptr, msg.len);
}

fn throwQrErr(engine: *ZRunEngine, vt: *const TierVtable, code: c_int) ZRunValue {
    const cstr = vt.strerror(code);
    const slice = std.mem.span(cstr);
    return throwErr(engine, slice);
}

fn throwDecodeErr(engine: *ZRunEngine, vt: *const TierVtable, code: c_int) ZRunValue {
    const cstr = vt.decode_strerror(code);
    const slice = std.mem.span(cstr);
    return throwErr(engine, slice);
}

fn selectTier(engine: *ZRunEngine, user_ctx: ?*anyopaque, opts_val: ZRunValue) ?*const TierVtable {
    if (user_ctx) |p| return @ptrCast(@alignCast(p));
    if (zrun_val_is_object(opts_val)) {
        const tv = getProp(engine, opts_val, "tier");
        if (zrun_val_is_number(tv)) {
            const n: i64 = @intFromFloat(@trunc(zrun_val_as_number(tv)));
            return switch (n) {
                1 => &tier1_vt,
                2 => &tier2_vt,
                3 => &tier3_vt,
                else => {
                    _ = throwRange(engine, "Qr: tier must be 1, 2, or 3");
                    return null;
                },
            };
        }
    }
    return &tier3_vt;
}

fn coerceBytes(engine: *ZRunEngine, v: ZRunValue) ?[]const u8 {
    if (zrun_val_is_string(v)) return asString(v);
    var len: usize = 0;
    const ptr = zrun_uint8array_slice(engine, v, &len) orelse return null;
    return ptr[0..len];
}

fn bytesToUint8Array(engine: *ZRunEngine, bytes: []const u8) ZRunValue {
    var out_ptr: ?[*]u8 = null;
    const ta = zrun_new_uint8array(engine, bytes.len, &out_ptr);
    if (bytes.len > 0) {
        const dst = out_ptr orelse return zrun_val_undefined();
        @memcpy(dst[0..bytes.len], bytes);
    }
    return ta;
}

fn parseEcc(engine: *ZRunEngine, v: ZRunValue) ?c_int {
    if (zrun_val_is_undefined(v) or zrun_val_is_null(v)) return 1; // M
    if (zrun_val_is_number(v)) {
        const n: i64 = @intFromFloat(@trunc(zrun_val_as_number(v)));
        if (n < 0 or n > 3) {
            _ = throwRange(engine, "Qr: ecc must be 'L', 'M', 'Q', 'H' (or 0..3)");
            return null;
        }
        return @intCast(n);
    }
    if (asString(v)) |s| {
        if (std.ascii.eqlIgnoreCase(s, "L") or std.ascii.eqlIgnoreCase(s, "low")) return 0;
        if (std.ascii.eqlIgnoreCase(s, "M") or std.ascii.eqlIgnoreCase(s, "medium")) return 1;
        if (std.ascii.eqlIgnoreCase(s, "Q") or std.ascii.eqlIgnoreCase(s, "quartile")) return 2;
        if (std.ascii.eqlIgnoreCase(s, "H") or std.ascii.eqlIgnoreCase(s, "high")) return 3;
    }
    _ = throwRange(engine, "Qr: ecc must be 'L', 'M', 'Q', or 'H'");
    return null;
}

fn eccName(ecc: u8) []const u8 {
    return switch (ecc) {
        0 => "L",
        1 => "M",
        2 => "Q",
        3 => "H",
        else => "M",
    };
}

fn modeName(mode: u8) []const u8 {
    return switch (mode) {
        0x1 => "numeric",
        0x2 => "alphanumeric",
        0x4 => "byte",
        0x8 => "kanji",
        else => "byte",
    };
}

fn parseEncodeOptions(engine: *ZRunEngine, opts_val: ZRunValue) ?ZqrOptions {
    var o = ZqrOptions{};
    if (!zrun_val_is_object(opts_val)) return o;

    o.ecc = parseEcc(engine, getProp(engine, opts_val, "ecc")) orelse return null;

    const ver_v = getProp(engine, opts_val, "version");
    if (zrun_val_is_number(ver_v)) {
        const v: c_int = @intFromFloat(@trunc(zrun_val_as_number(ver_v)));
        if (v > 0) {
            o.min_version = v;
            o.max_version = v;
        }
    }
    const min_v = getProp(engine, opts_val, "minVersion");
    if (zrun_val_is_number(min_v)) o.min_version = @intFromFloat(@trunc(zrun_val_as_number(min_v)));
    const max_v = getProp(engine, opts_val, "maxVersion");
    if (zrun_val_is_number(max_v)) o.max_version = @intFromFloat(@trunc(zrun_val_as_number(max_v)));

    const mask_v = getProp(engine, opts_val, "mask");
    if (zrun_val_is_number(mask_v)) o.mask = @intFromFloat(@trunc(zrun_val_as_number(mask_v)));

    const kanji_v = getProp(engine, opts_val, "kanji");
    if (!zrun_val_is_undefined(kanji_v)) o.kanji = if (zrun_to_bool(kanji_v)) 1 else 0;

    const opt_v = getProp(engine, opts_val, "optimize");
    if (!zrun_val_is_undefined(opt_v)) o.optimize = if (zrun_to_bool(opt_v)) 1 else 0;

    const fnc1_v = getProp(engine, opts_val, "fnc1");
    if (asString(fnc1_v)) |fs| {
        if (std.ascii.eqlIgnoreCase(fs, "first")) o.fnc1 = 1 else if (std.ascii.eqlIgnoreCase(fs, "second")) o.fnc1 = 2 else o.fnc1 = 0;
    } else if (zrun_val_is_number(fnc1_v)) {
        o.fnc1 = @intFromFloat(@trunc(zrun_val_as_number(fnc1_v)));
    }

    const app_v = getProp(engine, opts_val, "fnc1AppIndicator");
    if (zrun_val_is_number(app_v)) {
        const n: i64 = @intFromFloat(@trunc(zrun_val_as_number(app_v)));
        if (n >= 0 and n <= 255) o.fnc1_app_indicator = @intCast(n);
    }

    const eci_v = getProp(engine, opts_val, "eci");
    if (zrun_val_is_number(eci_v)) {
        const n: i64 = @intFromFloat(@trunc(zrun_val_as_number(eci_v)));
        if (n >= 0 and n <= 999999) {
            o.has_eci = 1;
            o.eci = @intCast(n);
        }
    }
    return o;
}

fn parseColorRgba(v: ZRunValue, default_rgba: u32) u32 {
    if (zrun_val_is_number(v)) {
        const n = zrun_val_as_number(v);
        if (std.math.isFinite(n) and n >= 0) return @intFromFloat(@trunc(n));
    }
    if (asString(v)) |raw| {
        const hex = if (raw.len > 0 and raw[0] == '#') raw[1..] else raw;
        if (hex.len == 6) {
            const rgb = std.fmt.parseInt(u32, hex, 16) catch return default_rgba;
            return (rgb << 8) | 0xFF;
        }
        if (hex.len == 8) {
            return std.fmt.parseInt(u32, hex, 16) catch return default_rgba;
        }
    }
    return default_rgba;
}

fn parseShape(v: ZRunValue) u8 {
    if (asString(v)) |s| {
        if (std.ascii.eqlIgnoreCase(s, "rounded")) return 1;
    } else if (zrun_val_is_number(v)) {
        if (@as(i64, @intFromFloat(@trunc(zrun_val_as_number(v)))) == 1) return 1;
    }
    return 0;
}

fn parseRenderOptions(engine: *ZRunEngine, opts_val: ZRunValue) ZqrRenderOptions {
    var r = ZqrRenderOptions{};
    if (!zrun_val_is_object(opts_val)) return r;

    const qz = getProp(engine, opts_val, "quietZone");
    if (zrun_val_is_number(qz)) {
        const n: i64 = @intFromFloat(@trunc(zrun_val_as_number(qz)));
        if (n >= 0 and n <= 255) r.quiet_zone = @intCast(n);
    }
    const sc = getProp(engine, opts_val, "scale");
    if (zrun_val_is_number(sc)) {
        const n: i64 = @intFromFloat(@trunc(zrun_val_as_number(sc)));
        if (n >= 1 and n <= 255) r.scale = @intCast(n);
    }
    r.dot_shape = parseShape(getProp(engine, opts_val, "dotShape"));
    r.eye_shape = parseShape(getProp(engine, opts_val, "eyeShape"));
    r.foreground = parseColorRgba(getProp(engine, opts_val, "foreground"), r.foreground);
    r.background = parseColorRgba(getProp(engine, opts_val, "background"), r.background);
    return r;
}

fn matrixToJS(engine: *ZRunEngine, mat: ZqrMatrix) ZRunValue {
    const obj = zrun_new_object(engine);
    setProp(engine, obj, "version", zrun_val_number(@floatFromInt(mat.version)));
    setProp(engine, obj, "size", zrun_val_number(@floatFromInt(mat.size)));
    setProp(engine, obj, "ecc", newStr(engine, eccName(mat.ecc)));
    setProp(engine, obj, "mask", zrun_val_number(@floatFromInt(mat.mask)));
    setProp(engine, obj, "mode", newStr(engine, modeName(mat.mode)));
    const total: usize = @as(usize, mat.size) * @as(usize, mat.size);
    const slice = if (mat.modules) |p| p[0..total] else &[_]u8{};
    setProp(engine, obj, "modules", bytesToUint8Array(engine, slice));
    return obj;
}

fn decodeResultToJS(engine: *ZRunEngine, res: ZqrDecodeResult, payload: []const u8) ZRunValue {
    const obj = zrun_new_object(engine);
    setProp(engine, obj, "text", newStr(engine, payload));
    setProp(engine, obj, "data", bytesToUint8Array(engine, payload));
    setProp(engine, obj, "version", zrun_val_number(@floatFromInt(res.version)));
    setProp(engine, obj, "ecc", newStr(engine, eccName(res.ecc)));
    setProp(engine, obj, "mask", zrun_val_number(@floatFromInt(res.mask)));
    setProp(engine, obj, "modesUsed", zrun_val_number(@floatFromInt(res.modes_used)));
    setProp(engine, obj, "eci", if (res.has_eci != 0) zrun_val_number(@floatFromInt(res.eci)) else zrun_val_null());

    if (res.has_fnc1 != 0) {
        const fobj = zrun_new_object(engine);
        setProp(engine, fobj, "mode", newStr(engine, if (res.fnc1_mode == 1) "first" else "second"));
        setProp(engine, fobj, "appIndicator", zrun_val_number(@floatFromInt(res.fnc1_app_indicator)));
        setProp(engine, obj, "fnc1", fobj);
    } else {
        setProp(engine, obj, "fnc1", zrun_val_null());
    }

    if (res.has_sa != 0) {
        const sa = zrun_new_object(engine);
        setProp(engine, sa, "position", zrun_val_number(@floatFromInt(res.sa_position)));
        setProp(engine, sa, "total", zrun_val_number(@floatFromInt(@as(u16, res.sa_total) + 1)));
        setProp(engine, sa, "parity", zrun_val_number(@floatFromInt(res.sa_parity)));
        setProp(engine, obj, "structuredAppend", sa);
    } else {
        setProp(engine, obj, "structuredAppend", zrun_val_null());
    }

    const errs = zrun_new_object(engine);
    setProp(engine, errs, "format", zrun_val_number(@floatFromInt(res.errors_corrected_format)));
    setProp(engine, errs, "version", zrun_val_number(@floatFromInt(res.errors_corrected_version)));
    setProp(engine, errs, "data", zrun_val_number(@floatFromInt(res.errors_corrected_data)));
    setProp(engine, obj, "errorsCorrected", errs);
    return obj;
}

/// Extracts a ZqrMatrix either from an existing JS matrix object `{ size, version, modules }`
/// or by encoding a string / Uint8Array on the fly using `vt` + `opts_val`.
fn resolveMatrix(
    engine: *ZRunEngine,
    gpa: std.mem.Allocator,
    vt: *const TierVtable,
    input_val: ZRunValue,
    opts_val: ZRunValue,
    owned_buf: *?[]u8,
) ?ZqrMatrix {
    if (zrun_val_is_object(input_val)) {
        const mods_v = getProp(engine, input_val, "modules");
        const size_v = getProp(engine, input_val, "size");
        if (!zrun_val_is_undefined(mods_v) and zrun_val_is_number(size_v)) {
            var len: usize = 0;
            const ptr = zrun_uint8array_slice(engine, mods_v, &len) orelse return null;
            const size_i: i64 = @intFromFloat(@trunc(zrun_val_as_number(size_v)));
            if (size_i < 21 or size_i > 177) {
                _ = throwRange(engine, "Qr: invalid matrix size");
                return null;
            }
            const size_u8: u8 = @intCast(size_i);
            const expected: usize = @as(usize, size_u8) * @as(usize, size_u8);
            if (len < expected) {
                _ = throwRange(engine, "Qr: matrix modules buffer too small");
                return null;
            }
            const ver_v = getProp(engine, input_val, "version");
            const ver: u8 = if (zrun_val_is_number(ver_v))
                @intFromFloat(@trunc(zrun_val_as_number(ver_v)))
            else
                @intCast((size_i - 21) / 4 + 1);
            const ecc: u8 = @intCast(parseEcc(engine, getProp(engine, input_val, "ecc")) orelse 1);
            return ZqrMatrix{
                .version = ver,
                .size = size_u8,
                .ecc = ecc,
                .mask = 0,
                .mode = 0x4,
                .modules = ptr,
            };
        }
    }

    const data = coerceBytes(engine, input_val) orelse return null;
    const opts = parseEncodeOptions(engine, opts_val) orelse return null;
    const buf_len = vt.buffer_len(0);
    const buf = gpa.alloc(u8, buf_len) catch return null;
    owned_buf.* = buf;

    var mat = ZqrMatrix{};
    const rc = vt.encode_advanced(data.ptr, data.len, &opts, buf.ptr, buf.len, &mat);
    if (rc != 0) {
        _ = throwQrErr(engine, vt, rc);
        return null;
    }
    return mat;
}

// ============================================================================
// JS Methods
// ============================================================================

fn qrEncodeFn(engine: *ZRunEngine, user_ctx: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const opts_val = argAt(args, argc, 1);
    const vt = selectTier(engine, user_ctx, opts_val) orelse return zrun_val_undefined();
    const data = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const opts = parseEncodeOptions(engine, opts_val) orelse return zrun_val_undefined();

    const gpa = std.heap.smp_allocator;
    const buf = gpa.alloc(u8, vt.buffer_len(0)) catch return zrun_val_undefined();
    defer gpa.free(buf);

    var mat = ZqrMatrix{};
    const rc = vt.encode_advanced(data.ptr, data.len, &opts, buf.ptr, buf.len, &mat);
    if (rc != 0) return throwQrErr(engine, vt, rc);
    return matrixToJS(engine, mat);
}

fn qrEncodeSequenceFn(engine: *ZRunEngine, user_ctx: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const opts_val = argAt(args, argc, 1);
    const vt = selectTier(engine, user_ctx, opts_val) orelse return zrun_val_undefined();
    const data = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const base = parseEncodeOptions(engine, opts_val) orelse return zrun_val_undefined();

    var seq_opts = ZqrSequenceOptions{
        .min_version = base.min_version,
        .max_version = base.max_version,
        .ecc = base.ecc,
        .mask = base.mask,
        .kanji = base.kanji,
        .optimize = base.optimize,
        .fnc1 = base.fnc1,
        .fnc1_app_indicator = base.fnc1_app_indicator,
        .has_eci = base.has_eci,
        .eci = base.eci,
        .symbol_count = 0,
    };
    if (zrun_val_is_object(opts_val)) {
        const sc = getProp(engine, opts_val, "symbolCount");
        if (zrun_val_is_number(sc)) seq_opts.symbol_count = @intFromFloat(@trunc(zrun_val_as_number(sc)));
    }

    // Dry-run to get exact count.
    var count: usize = 0;
    var parity: u8 = 0;
    const rc1 = vt.encode_sequence(data.ptr, data.len, &seq_opts, null, 0, null, 0, &count, &parity);
    if (rc1 != 0) return throwQrErr(engine, vt, rc1);

    const gpa = std.heap.smp_allocator;
    const storage_len = vt.sequence_buffer_len(0, @intCast(count));
    const storage = gpa.alloc(u8, storage_len) catch return zrun_val_undefined();
    defer gpa.free(storage);
    const mats = gpa.alloc(ZqrMatrix, count) catch return zrun_val_undefined();
    defer gpa.free(mats);

    const rc2 = vt.encode_sequence(data.ptr, data.len, &seq_opts, storage.ptr, storage.len, mats.ptr, mats.len, &count, &parity);
    if (rc2 != 0) return throwQrErr(engine, vt, rc2);

    const out = zrun_new_object(engine);
    setProp(engine, out, "count", zrun_val_number(@floatFromInt(count)));
    setProp(engine, out, "parity", zrun_val_number(@floatFromInt(parity)));
    const arr = zrun_new_array(engine);
    for (mats[0..count]) |m| _ = zrun_array_push(engine, arr, matrixToJS(engine, m));
    setProp(engine, out, "symbols", arr);
    return out;
}

fn qrToSvgFn(engine: *ZRunEngine, user_ctx: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const opts_val = argAt(args, argc, 1);
    const vt = selectTier(engine, user_ctx, opts_val) orelse return zrun_val_undefined();
    const gpa = std.heap.smp_allocator;

    var owned_buf: ?[]u8 = null;
    defer if (owned_buf) |b| gpa.free(b);

    const mat = resolveMatrix(engine, gpa, vt, argAt(args, argc, 0), opts_val, &owned_buf) orelse return zrun_val_undefined();
    const ropts = parseRenderOptions(engine, opts_val);

    var req_len: usize = 0;
    const rc1 = vt.render_svg_ex(&mat, &ropts, null, 0, &req_len);
    if (rc1 != 0) return throwQrErr(engine, vt, rc1);

    const svg_buf = gpa.alloc(u8, req_len) catch return zrun_val_undefined();
    defer gpa.free(svg_buf);

    var written: usize = 0;
    const rc2 = vt.render_svg_ex(&mat, &ropts, svg_buf.ptr, svg_buf.len, &written);
    if (rc2 != 0) return throwQrErr(engine, vt, rc2);
    return newStr(engine, svg_buf[0..written]);
}

fn qrToPngFn(engine: *ZRunEngine, user_ctx: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const opts_val = argAt(args, argc, 1);
    const vt = selectTier(engine, user_ctx, opts_val) orelse return zrun_val_undefined();
    const gpa = std.heap.smp_allocator;

    var owned_buf: ?[]u8 = null;
    defer if (owned_buf) |b| gpa.free(b);

    const mat = resolveMatrix(engine, gpa, vt, argAt(args, argc, 0), opts_val, &owned_buf) orelse return zrun_val_undefined();
    const ropts = parseRenderOptions(engine, opts_val);

    var req_len: usize = 0;
    const rc1 = vt.render_png_ex(&mat, &ropts, null, 0, &req_len);
    if (rc1 != 0) return throwQrErr(engine, vt, rc1);

    const png_buf = gpa.alloc(u8, req_len) catch return zrun_val_undefined();
    defer gpa.free(png_buf);

    var written: usize = 0;
    const rc2 = vt.render_png_ex(&mat, &ropts, png_buf.ptr, png_buf.len, &written);
    if (rc2 != 0) return throwQrErr(engine, vt, rc2);
    return bytesToUint8Array(engine, png_buf[0..written]);
}

fn qrToAsciiFn(engine: *ZRunEngine, user_ctx: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const opts_val = argAt(args, argc, 1);
    const vt = selectTier(engine, user_ctx, opts_val) orelse return zrun_val_undefined();
    const gpa = std.heap.smp_allocator;

    var owned_buf: ?[]u8 = null;
    defer if (owned_buf) |b| gpa.free(b);

    const mat = resolveMatrix(engine, gpa, vt, argAt(args, argc, 0), opts_val, &owned_buf) orelse return zrun_val_undefined();
    const mods = mat.modules orelse return newStr(engine, "");
    const size: usize = mat.size;

    var qz: usize = 2;
    var invert = false;
    if (zrun_val_is_object(opts_val)) {
        const qv = getProp(engine, opts_val, "quietZone");
        if (zrun_val_is_number(qv)) {
            const n: i64 = @intFromFloat(@trunc(zrun_val_as_number(qv)));
            if (n >= 0 and n <= 16) qz = @intCast(n);
        }
        const iv = getProp(engine, opts_val, "invert");
        if (!zrun_val_is_undefined(iv)) invert = zrun_to_bool(iv);
    }

    const total = size + qz * 2;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(gpa);

    var y: usize = 0;
    while (y < total) : (y += 2) {
        var x: usize = 0;
        while (x < total) : (x += 1) {
            const top_dark = blk: {
                if (y < qz or y >= qz + size or x < qz or x >= qz + size) break :blk invert;
                const d = mods[(y - qz) * size + (x - qz)] != 0;
                break :blk if (invert) !d else d;
            };
            const bot_dark = blk: {
                if (y + 1 < qz or y + 1 >= qz + size or x < qz or x >= qz + size) break :blk invert;
                const d = mods[(y + 1 - qz) * size + (x - qz)] != 0;
                break :blk if (invert) !d else d;
            };
            const ch: []const u8 = if (top_dark and bot_dark)
                "█"
            else if (top_dark and !bot_dark)
                "▀"
            else if (!top_dark and bot_dark)
                "▄"
            else
                " ";
            out.appendSlice(gpa, ch) catch return zrun_val_undefined();
        }
        out.append(gpa, '\n') catch return zrun_val_undefined();
    }
    return newStr(engine, out.items);
}

fn qrDecodeFn(engine: *ZRunEngine, user_ctx: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const vt = selectTier(engine, user_ctx, zrun_val_undefined()) orelse return zrun_val_undefined();
    var len: usize = 0;
    const ptr = zrun_uint8array_slice(engine, argAt(args, argc, 0), &len) orelse return zrun_val_undefined();
    const size_v = argAt(args, argc, 1);
    if (!zrun_val_is_number(size_v)) return throwType(engine, "Qr.decode: size must be a number");
    const size_i: i64 = @intFromFloat(@trunc(zrun_val_as_number(size_v)));
    if (size_i < 21 or size_i > 177) return throwRange(engine, "Qr.decode: invalid QR matrix size");
    const size_u8: u8 = @intCast(size_i);
    if (len < @as(usize, size_u8) * @as(usize, size_u8)) return throwRange(engine, "Qr.decode: modules buffer shorter than size*size");

    const gpa = std.heap.smp_allocator;
    const out_len = vt.decode_buffer_len(vt.max_version(), 0);
    const out_buf = gpa.alloc(u8, out_len) catch return zrun_val_undefined();
    defer gpa.free(out_buf);

    var res = ZqrDecodeResult{};
    const rc = vt.decode(ptr, size_u8, out_buf.ptr, out_buf.len, &res);
    if (rc != 0) return throwDecodeErr(engine, vt, rc);
    return decodeResultToJS(engine, res, out_buf[0..res.bytes_written]);
}

fn qrDecodeImageFn(engine: *ZRunEngine, user_ctx: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const vt = selectTier(engine, user_ctx, zrun_val_undefined()) orelse return zrun_val_undefined();
    var len: usize = 0;
    const pixels = zrun_uint8array_slice(engine, argAt(args, argc, 0), &len) orelse return zrun_val_undefined();
    const w_v = argAt(args, argc, 1);
    const h_v = argAt(args, argc, 2);
    if (!zrun_val_is_number(w_v) or !zrun_val_is_number(h_v)) {
        return throwType(engine, "Qr.decodeImage: width and height must be numbers");
    }
    const w_i: i64 = @intFromFloat(@trunc(zrun_val_as_number(w_v)));
    const h_i: i64 = @intFromFloat(@trunc(zrun_val_as_number(h_v)));
    if (w_i <= 0 or h_i <= 0) return throwRange(engine, "Qr.decodeImage: width and height must be > 0");
    const w: usize = @intCast(w_i);
    const h: usize = @intCast(h_i);
    if (len < w * h) return throwRange(engine, "Qr.decodeImage: pixel buffer smaller than width * height");

    const scratch_len = vt.image_buffer_len(w, h);
    if (scratch_len == 0) return throwRange(engine, "Qr.decodeImage: image dimensions exceed maximum limit");

    const gpa = std.heap.smp_allocator;
    const scratch = gpa.alloc(u8, scratch_len) catch return zrun_val_undefined();
    defer gpa.free(scratch);
    const out_len = vt.decode_buffer_len(vt.max_version(), 0);
    const out_buf = gpa.alloc(u8, out_len) catch return zrun_val_undefined();
    defer gpa.free(out_buf);

    var res = ZqrDecodeResult{};
    const rc = vt.decode_image(pixels, w, h, scratch.ptr, scratch.len, out_buf.ptr, out_buf.len, &res);
    if (rc != 0) return throwDecodeErr(engine, vt, rc);
    return decodeResultToJS(engine, res, out_buf[0..res.bytes_written]);
}

fn populateQrNamespace(engine: *ZRunEngine, obj: ZRunValue, vt_ctx: ?*anyopaque, max_ver: c_int) void {
    setProp(engine, obj, "maxVersion", zrun_val_number(@floatFromInt(max_ver)));
    setProp(engine, obj, "encode", zrun_new_function(engine, "encode", 6, 2, qrEncodeFn, vt_ctx));
    setProp(engine, obj, "encodeSequence", zrun_new_function(engine, "encodeSequence", 14, 2, qrEncodeSequenceFn, vt_ctx));
    setProp(engine, obj, "toSvg", zrun_new_function(engine, "toSvg", 5, 2, qrToSvgFn, vt_ctx));
    setProp(engine, obj, "toPng", zrun_new_function(engine, "toPng", 5, 2, qrToPngFn, vt_ctx));
    setProp(engine, obj, "toAscii", zrun_new_function(engine, "toAscii", 7, 2, qrToAsciiFn, vt_ctx));
    setProp(engine, obj, "decode", zrun_new_function(engine, "decode", 6, 2, qrDecodeFn, vt_ctx));
    setProp(engine, obj, "decodeImage", zrun_new_function(engine, "decodeImage", 11, 3, qrDecodeImageFn, vt_ctx));
}

/// Plugin entry point: registers `globalThis.Qr` with full Tier 1, Tier 2, and Tier 3 support.
pub export fn zrun_plugin_qr_init(engine: *ZRunEngine) callconv(.c) c_int {
    if (zrun_abi_version() != 1) return -1;

    const qr_obj = zrun_new_object(engine);
    populateQrNamespace(engine, qr_obj, null, tier3_vt.max_version());

    const t1_obj = zrun_new_object(engine);
    populateQrNamespace(engine, t1_obj, @ptrCast(@constCast(&tier1_vt)), tier1_vt.max_version());
    setProp(engine, qr_obj, "t1", t1_obj);

    const t2_obj = zrun_new_object(engine);
    populateQrNamespace(engine, t2_obj, @ptrCast(@constCast(&tier2_vt)), tier2_vt.max_version());
    setProp(engine, qr_obj, "t2", t2_obj);

    const t3_obj = zrun_new_object(engine);
    populateQrNamespace(engine, t3_obj, @ptrCast(@constCast(&tier3_vt)), tier3_vt.max_version());
    setProp(engine, qr_obj, "t3", t3_obj);

    return zrun_define_global(engine, "Qr", 2, qr_obj);
}
