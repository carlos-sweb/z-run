//! z-run Plugin C-ABI v1 adapter for `z-crypto` (`libzcrypto_plugin`).
//!
//! Thin JS runtime bridge with ZERO Zig source dependency on `z-crypto`:
//! calls exclusively `extern fn zrun_*` (from `libzrun-core`) and
//! `extern fn zcrypto_*` (from standalone agnostic `libzcrypto` v0.3.0+).
//!
//! Exports `zrun_plugin_crypto_init(engine)` registering:
//!   - `globalThis.Crypto` (all 9 namespaces: `uuid`, `random`, `hash`, `hmac`,
//!     `aead`, `password`, `base32`, `totp`, `jws`)
//!   - `globalThis.os.crypto` alias
const std = @import("std");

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
extern fn zrun_define_global(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_get_global(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize) callconv(.c) ZRunValue;
extern fn zrun_val_undefined() callconv(.c) ZRunValue;
extern fn zrun_val_bool(b: bool) callconv(.c) ZRunValue;
extern fn zrun_val_number(n: f64) callconv(.c) ZRunValue;
extern fn zrun_val_is_undefined(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_number(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_as_number(v: ZRunValue) callconv(.c) f64;
extern fn zrun_val_is_string(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_is_object(v: ZRunValue) callconv(.c) bool;
extern fn zrun_string_slice(v: ZRunValue, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zrun_new_string(engine: *ZRunEngine, ptr: [*]const u8, len: usize) callconv(.c) ZRunValue;
extern fn zrun_uint8array_slice(engine: *ZRunEngine, v: ZRunValue, out_len: *usize) callconv(.c) ?[*]u8;
extern fn zrun_new_uint8array(engine: *ZRunEngine, len: usize, out_ptr: *?[*]u8) callconv(.c) ZRunValue;
extern fn zrun_new_object(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_set_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_throw_type_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_range_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;
extern fn zrun_throw_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;

// ============================================================================
// Agnostic libzcrypto C-ABI v1 externs
// ============================================================================

const ZCRYPTO_ERR_OK: u32 = 0;
const ZCRYPTO_ERR_INVALID_RANGE: u32 = 3;
const ZCRYPTO_ERR_INVALID_KEY_LENGTH: u32 = 4;

const ZCryptoBytes = extern struct {
    ptr: ?[*]const u8,
    len: usize,
};

const ZCryptoJwsVerified = extern struct {
    header: ZCryptoBytes,
    payload: ZCryptoBytes,
    err_code: u32,
};

extern fn zcrypto_abi_version() callconv(.c) u32;
extern fn zcrypto_bytes_free(b: ZCryptoBytes) callconv(.c) void;
extern fn zcrypto_jws_verified_free(v: ZCryptoJwsVerified) callconv(.c) void;

extern fn zcrypto_uuid_v4(out: *[36]u8) callconv(.c) void;
extern fn zcrypto_uuid_v7(out: *[36]u8) callconv(.c) void;

extern fn zcrypto_random_bytes(out: ?[*]u8, len: usize) callconv(.c) void;
extern fn zcrypto_random_int(min: i64, max: i64, out: *i64) callconv(.c) u32;
extern fn zcrypto_random_string(len: usize, alphabet: ?[*]const u8, alphabet_len: usize, out_err: ?*u32) callconv(.c) ZCryptoBytes;

extern fn zcrypto_hash_sha256(data: ?[*]const u8, len: usize, out: *[32]u8) callconv(.c) void;
extern fn zcrypto_hash_sha512(data: ?[*]const u8, len: usize, out: *[64]u8) callconv(.c) void;
extern fn zcrypto_hash_blake3(data: ?[*]const u8, len: usize, out: *[32]u8) callconv(.c) void;

extern fn zcrypto_hmac_sha256(key: ?[*]const u8, key_len: usize, data: ?[*]const u8, data_len: usize, out: *[32]u8) callconv(.c) void;
extern fn zcrypto_hmac_sha512(key: ?[*]const u8, key_len: usize, data: ?[*]const u8, data_len: usize, out: *[64]u8) callconv(.c) void;

extern fn zcrypto_aead_encrypt(key: ?[*]const u8, key_len: usize, plaintext: ?[*]const u8, plaintext_len: usize, aad: ?[*]const u8, aad_len: usize, out_err: ?*u32) callconv(.c) ZCryptoBytes;
extern fn zcrypto_aead_decrypt(key: ?[*]const u8, key_len: usize, blob: ?[*]const u8, blob_len: usize, aad: ?[*]const u8, aad_len: usize, out_err: ?*u32) callconv(.c) ZCryptoBytes;

extern fn zcrypto_password_hash(password: ?[*]const u8, password_len: usize, out_err: ?*u32) callconv(.c) ZCryptoBytes;
extern fn zcrypto_password_verify(phc: ?[*]const u8, phc_len: usize, password: ?[*]const u8, password_len: usize, out_ok: *bool) callconv(.c) u32;

extern fn zcrypto_base32_encode(data: ?[*]const u8, len: usize, out_err: ?*u32) callconv(.c) ZCryptoBytes;
extern fn zcrypto_base32_decode(encoded: ?[*]const u8, len: usize, out_err: ?*u32) callconv(.c) ZCryptoBytes;

extern fn zcrypto_hotp(secret: ?[*]const u8, secret_len: usize, counter: u64, digits: u8, out: *[9]u8, out_len: *usize) callconv(.c) u32;
extern fn zcrypto_totp(secret: ?[*]const u8, secret_len: usize, unix_time: i64, step: u64, digits: u8, out: *[9]u8, out_len: *usize) callconv(.c) u32;
extern fn zcrypto_totp_now(secret: ?[*]const u8, secret_len: usize, step: u64, digits: u8, out: *[9]u8, out_len: *usize) callconv(.c) u32;
extern fn zcrypto_verify_totp(secret: ?[*]const u8, secret_len: usize, code: ?[*]const u8, code_len: usize, unix_time: i64, step: u64, digits: u8, window: u32, out_ok: *bool) callconv(.c) u32;

extern fn zcrypto_jws_sign(header: ?[*]const u8, header_len: usize, payload: ?[*]const u8, payload_len: usize, key: ?[*]const u8, key_len: usize, out_err: ?*u32) callconv(.c) ZCryptoBytes;
extern fn zcrypto_jws_verify(token: ?[*]const u8, token_len: usize, key: ?[*]const u8, key_len: usize) callconv(.c) ZCryptoJwsVerified;

// ============================================================================
// Internal helpers
// ============================================================================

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

inline fn throwType(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    return zrun_throw_type_error(engine, msg.ptr, msg.len);
}

inline fn throwRange(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    return zrun_throw_range_error(engine, msg.ptr, msg.len);
}

inline fn throwErr(engine: *ZRunEngine, msg: []const u8) ZRunValue {
    return zrun_throw_error(engine, msg.ptr, msg.len);
}

fn coerceBytes(engine: *ZRunEngine, v: ZRunValue) ?[]const u8 {
    if (zrun_val_is_string(v)) {
        var len: usize = 0;
        const ptr = zrun_string_slice(v, &len) orelse return null;
        return ptr[0..len];
    }
    var len: usize = 0;
    const ptr = zrun_uint8array_slice(engine, v, &len) orelse return null;
    return ptr[0..len];
}

fn requireInteger(engine: *ZRunEngine, v: ZRunValue) ?i64 {
    if (!zrun_val_is_number(v)) {
        _ = throwType(engine, "expected a number");
        return null;
    }
    const n = zrun_val_as_number(v);
    if (!std.math.isFinite(n) or n != @trunc(n)) {
        _ = throwType(engine, "expected an integer");
        return null;
    }
    return @intFromFloat(n);
}

fn requireUnsignedInt(engine: *ZRunEngine, v: ZRunValue, comptime T: type) ?T {
    const n = requireInteger(engine, v) orelse return null;
    if (n < 0) {
        _ = throwRange(engine, "value must be >= 0");
        return null;
    }
    return @intCast(n);
}

fn requireDigits(engine: *ZRunEngine, v: ZRunValue) ?u8 {
    const n = requireInteger(engine, v) orelse return null;
    if (n < 1 or n > 9) {
        _ = throwRange(engine, "digits must be between 1 and 9");
        return null;
    }
    return @intCast(n);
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

fn zcryptoBytesToJSString(engine: *ZRunEngine, b: ZCryptoBytes) ZRunValue {
    const p = b.ptr orelse return zrun_val_undefined();
    return zrun_new_string(engine, p, b.len);
}

fn zcryptoBytesToUint8Array(engine: *ZRunEngine, b: ZCryptoBytes) ZRunValue {
    const p = b.ptr orelse return zrun_val_undefined();
    return bytesToUint8Array(engine, p[0..b.len]);
}

// ---------------------------------------------------------------------------
// Crypto.uuid (RFC 9562 v4 & v7)
// ---------------------------------------------------------------------------

fn uuidV4Fn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, _: [*]const ZRunValue, _: usize) callconv(.c) ZRunValue {
    var buf: [36]u8 = undefined;
    zcrypto_uuid_v4(&buf);
    return zrun_new_string(engine, &buf, buf.len);
}

fn uuidV7Fn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, _: [*]const ZRunValue, _: usize) callconv(.c) ZRunValue {
    var buf: [36]u8 = undefined;
    zcrypto_uuid_v7(&buf);
    return zrun_new_string(engine, &buf, buf.len);
}

// ---------------------------------------------------------------------------
// Crypto.random
// ---------------------------------------------------------------------------

fn randomBytesFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const len = requireUnsignedInt(engine, argAt(args, argc, 0), usize) orelse return zrun_val_undefined();
    var out_ptr: ?[*]u8 = null;
    const ta = zrun_new_uint8array(engine, len, &out_ptr);
    if (len > 0) {
        const dst = out_ptr orelse return zrun_val_undefined();
        zcrypto_random_bytes(dst, len);
    }
    return ta;
}

fn randomIntFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const min = requireInteger(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const max = requireInteger(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    var n: i64 = 0;
    const err = zcrypto_random_int(min, max, &n);
    if (err == ZCRYPTO_ERR_INVALID_RANGE) return throwRange(engine, "min must be <= max");
    if (err != ZCRYPTO_ERR_OK) return throwErr(engine, "randomInt failed");
    return zrun_val_number(@floatFromInt(n));
}

fn randomStringFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const len = requireUnsignedInt(engine, argAt(args, argc, 0), usize) orelse return zrun_val_undefined();
    const alpha_val = argAt(args, argc, 1);
    const alphabet: ?[]const u8 = if (zrun_val_is_undefined(alpha_val))
        null
    else
        coerceBytes(engine, alpha_val) orelse return zrun_val_undefined();

    var err: u32 = ZCRYPTO_ERR_OK;
    const out = zcrypto_random_string(len, optSlicePtr(alphabet), optSliceLen(alphabet), &err);
    defer zcrypto_bytes_free(out);
    if (err != ZCRYPTO_ERR_OK or out.ptr == null) return throwErr(engine, "randomString failed");
    return zcryptoBytesToJSString(engine, out);
}

// ---------------------------------------------------------------------------
// Crypto.hash
// ---------------------------------------------------------------------------

fn sha256Fn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const data = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    var digest: [32]u8 = undefined;
    zcrypto_hash_sha256(slicePtr(data), data.len, &digest);
    return bytesToUint8Array(engine, &digest);
}

fn sha512Fn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const data = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    var digest: [64]u8 = undefined;
    zcrypto_hash_sha512(slicePtr(data), data.len, &digest);
    return bytesToUint8Array(engine, &digest);
}

fn blake3Fn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const data = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    var digest: [32]u8 = undefined;
    zcrypto_hash_blake3(slicePtr(data), data.len, &digest);
    return bytesToUint8Array(engine, &digest);
}

// ---------------------------------------------------------------------------
// Crypto.hmac
// ---------------------------------------------------------------------------

fn hmacSha256Fn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const key = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const data = coerceBytes(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    var mac: [32]u8 = undefined;
    zcrypto_hmac_sha256(slicePtr(key), key.len, slicePtr(data), data.len, &mac);
    return bytesToUint8Array(engine, &mac);
}

fn hmacSha512Fn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const key = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const data = coerceBytes(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    var mac: [64]u8 = undefined;
    zcrypto_hmac_sha512(slicePtr(key), key.len, slicePtr(data), data.len, &mac);
    return bytesToUint8Array(engine, &mac);
}

// ---------------------------------------------------------------------------
// Crypto.aead
// ---------------------------------------------------------------------------

fn aeadEncryptFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const key = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const plaintext = coerceBytes(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const aad_val = argAt(args, argc, 2);
    const aad: ?[]const u8 = if (zrun_val_is_undefined(aad_val)) null else coerceBytes(engine, aad_val) orelse return zrun_val_undefined();

    var err: u32 = ZCRYPTO_ERR_OK;
    const blob = zcrypto_aead_encrypt(
        slicePtr(key),
        key.len,
        slicePtr(plaintext),
        plaintext.len,
        optSlicePtr(aad),
        optSliceLen(aad),
        &err,
    );
    defer zcrypto_bytes_free(blob);
    if (err == ZCRYPTO_ERR_INVALID_KEY_LENGTH) return throwRange(engine, "key must be 32 bytes");
    if (err != ZCRYPTO_ERR_OK or blob.ptr == null) return throwErr(engine, "AEAD encryption failed");
    return zcryptoBytesToUint8Array(engine, blob);
}

fn aeadDecryptFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const key = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const blob = coerceBytes(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const aad_val = argAt(args, argc, 2);
    const aad: ?[]const u8 = if (zrun_val_is_undefined(aad_val)) null else coerceBytes(engine, aad_val) orelse return zrun_val_undefined();

    var err: u32 = ZCRYPTO_ERR_OK;
    const pt = zcrypto_aead_decrypt(
        slicePtr(key),
        key.len,
        slicePtr(blob),
        blob.len,
        optSlicePtr(aad),
        optSliceLen(aad),
        &err,
    );
    defer zcrypto_bytes_free(pt);
    if (err == ZCRYPTO_ERR_INVALID_KEY_LENGTH) return throwRange(engine, "key must be 32 bytes");
    if (err != ZCRYPTO_ERR_OK or pt.ptr == null) return throwErr(engine, "AEAD decryption failed");
    return zcryptoBytesToUint8Array(engine, pt);
}

// ---------------------------------------------------------------------------
// Crypto.password
// ---------------------------------------------------------------------------

fn passwordHashFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const password = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    var err: u32 = ZCRYPTO_ERR_OK;
    const phc = zcrypto_password_hash(slicePtr(password), password.len, &err);
    defer zcrypto_bytes_free(phc);
    if (err != ZCRYPTO_ERR_OK or phc.ptr == null) return throwErr(engine, "password hashing failed");
    return zcryptoBytesToJSString(engine, phc);
}

fn passwordVerifyFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const phc_str = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const password = coerceBytes(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    var ok = false;
    const err = zcrypto_password_verify(slicePtr(phc_str), phc_str.len, slicePtr(password), password.len, &ok);
    if (err != ZCRYPTO_ERR_OK) return throwErr(engine, "password verification failed");
    return zrun_val_bool(ok);
}

// ---------------------------------------------------------------------------
// Crypto.base32
// ---------------------------------------------------------------------------

fn base32EncodeFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const data = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    var err: u32 = ZCRYPTO_ERR_OK;
    const out = zcrypto_base32_encode(slicePtr(data), data.len, &err);
    defer zcrypto_bytes_free(out);
    if (err != ZCRYPTO_ERR_OK or out.ptr == null) return throwErr(engine, "base32 encode failed");
    return zcryptoBytesToJSString(engine, out);
}

fn base32DecodeFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const encoded = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    var err: u32 = ZCRYPTO_ERR_OK;
    const out = zcrypto_base32_decode(slicePtr(encoded), encoded.len, &err);
    defer zcrypto_bytes_free(out);
    if (err != ZCRYPTO_ERR_OK or out.ptr == null) return throwErr(engine, "base32 decode failed");
    return zcryptoBytesToUint8Array(engine, out);
}

// ---------------------------------------------------------------------------
// Crypto.totp
// ---------------------------------------------------------------------------

fn totpHotpFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const secret = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const counter = requireUnsignedInt(engine, argAt(args, argc, 1), u64) orelse return zrun_val_undefined();
    const digits = requireDigits(engine, argAt(args, argc, 2)) orelse return zrun_val_undefined();
    var buf: [9]u8 = undefined;
    var out_len: usize = 0;
    const err = zcrypto_hotp(slicePtr(secret), secret.len, counter, digits, &buf, &out_len);
    if (err != ZCRYPTO_ERR_OK) return throwRange(engine, "HOTP generation failed");
    return zrun_new_string(engine, &buf, out_len);
}

fn totpTotpFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const secret = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const unix_time = requireInteger(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const step = requireUnsignedInt(engine, argAt(args, argc, 2), u64) orelse return zrun_val_undefined();
    const digits = requireDigits(engine, argAt(args, argc, 3)) orelse return zrun_val_undefined();
    var buf: [9]u8 = undefined;
    var out_len: usize = 0;
    const err = zcrypto_totp(slicePtr(secret), secret.len, unix_time, step, digits, &buf, &out_len);
    if (err != ZCRYPTO_ERR_OK) return throwRange(engine, "TOTP generation failed");
    return zrun_new_string(engine, &buf, out_len);
}

fn totpTotpNowFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const secret = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const step = requireUnsignedInt(engine, argAt(args, argc, 1), u64) orelse return zrun_val_undefined();
    const digits = requireDigits(engine, argAt(args, argc, 2)) orelse return zrun_val_undefined();
    var buf: [9]u8 = undefined;
    var out_len: usize = 0;
    const err = zcrypto_totp_now(slicePtr(secret), secret.len, step, digits, &buf, &out_len);
    if (err != ZCRYPTO_ERR_OK) return throwRange(engine, "TOTP generation failed");
    return zrun_new_string(engine, &buf, out_len);
}

fn totpVerifyFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const secret = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const code = coerceBytes(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const unix_time = requireInteger(engine, argAt(args, argc, 2)) orelse return zrun_val_undefined();
    const step = requireUnsignedInt(engine, argAt(args, argc, 3), u64) orelse return zrun_val_undefined();
    const digits = requireDigits(engine, argAt(args, argc, 4)) orelse return zrun_val_undefined();
    const window = requireUnsignedInt(engine, argAt(args, argc, 5), u32) orelse return zrun_val_undefined();
    var ok = false;
    const err = zcrypto_verify_totp(slicePtr(secret), secret.len, slicePtr(code), code.len, unix_time, step, digits, window, &ok);
    if (err != ZCRYPTO_ERR_OK) return throwRange(engine, "TOTP verification failed");
    return zrun_val_bool(ok);
}

// ---------------------------------------------------------------------------
// Crypto.jws
// ---------------------------------------------------------------------------

fn jwsSignFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const header_json = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const payload_json = coerceBytes(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const key = coerceBytes(engine, argAt(args, argc, 2)) orelse return zrun_val_undefined();
    var err: u32 = ZCRYPTO_ERR_OK;
    const tok = zcrypto_jws_sign(slicePtr(header_json), header_json.len, slicePtr(payload_json), payload_json.len, slicePtr(key), key.len, &err);
    defer zcrypto_bytes_free(tok);
    if (err != ZCRYPTO_ERR_OK or tok.ptr == null) return throwErr(engine, "JWS signing failed");
    return zcryptoBytesToJSString(engine, tok);
}

fn jwsVerifyFn(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const token = coerceBytes(engine, argAt(args, argc, 0)) orelse return zrun_val_undefined();
    const key = coerceBytes(engine, argAt(args, argc, 1)) orelse return zrun_val_undefined();
    const verified = zcrypto_jws_verify(slicePtr(token), token.len, slicePtr(key), key.len);
    defer zcrypto_jws_verified_free(verified);
    if (verified.err_code != ZCRYPTO_ERR_OK or verified.header.ptr == null or verified.payload.ptr == null) {
        return throwErr(engine, "JWS verification failed");
    }
    const res = zrun_new_object(engine);
    _ = zrun_set_prop(engine, res, "header", 6, zcryptoBytesToJSString(engine, verified.header));
    _ = zrun_set_prop(engine, res, "payload", 7, zcryptoBytesToJSString(engine, verified.payload));
    return res;
}

inline fn addFn(engine: *ZRunEngine, obj: ZRunValue, name: []const u8, arity: u16, func: ZRunNativeFn) void {
    const fn_val = zrun_new_function(engine, name.ptr, name.len, arity, func, null);
    _ = zrun_set_prop(engine, obj, name.ptr, name.len, fn_val);
}

/// Plugin entry point: registers `globalThis.Crypto` (and `os.crypto` if `os` exists).
pub export fn zrun_plugin_crypto_init(engine: *ZRunEngine) callconv(.c) c_int {
    if (zrun_abi_version() != 1 or zcrypto_abi_version() != 1) return -1;

    const crypto_obj = zrun_new_object(engine);

    const uuid_obj = zrun_new_object(engine);
    addFn(engine, uuid_obj, "v4", 0, uuidV4Fn);
    addFn(engine, uuid_obj, "v7", 0, uuidV7Fn);
    _ = zrun_set_prop(engine, crypto_obj, "uuid", 4, uuid_obj);

    const rand_obj = zrun_new_object(engine);
    addFn(engine, rand_obj, "bytes", 1, randomBytesFn);
    addFn(engine, rand_obj, "int", 2, randomIntFn);
    addFn(engine, rand_obj, "string", 2, randomStringFn);
    _ = zrun_set_prop(engine, crypto_obj, "random", 6, rand_obj);

    const hash_obj = zrun_new_object(engine);
    addFn(engine, hash_obj, "sha256", 1, sha256Fn);
    addFn(engine, hash_obj, "sha512", 1, sha512Fn);
    addFn(engine, hash_obj, "blake3", 1, blake3Fn);
    _ = zrun_set_prop(engine, crypto_obj, "hash", 4, hash_obj);

    const hmac_obj = zrun_new_object(engine);
    addFn(engine, hmac_obj, "sha256", 2, hmacSha256Fn);
    addFn(engine, hmac_obj, "sha512", 2, hmacSha512Fn);
    _ = zrun_set_prop(engine, crypto_obj, "hmac", 4, hmac_obj);

    const aead_obj = zrun_new_object(engine);
    addFn(engine, aead_obj, "encrypt", 3, aeadEncryptFn);
    addFn(engine, aead_obj, "decrypt", 3, aeadDecryptFn);
    _ = zrun_set_prop(engine, crypto_obj, "aead", 4, aead_obj);

    const pass_obj = zrun_new_object(engine);
    addFn(engine, pass_obj, "hash", 1, passwordHashFn);
    addFn(engine, pass_obj, "verify", 2, passwordVerifyFn);
    _ = zrun_set_prop(engine, crypto_obj, "password", 8, pass_obj);

    const b32_obj = zrun_new_object(engine);
    addFn(engine, b32_obj, "encode", 1, base32EncodeFn);
    addFn(engine, b32_obj, "decode", 1, base32DecodeFn);
    _ = zrun_set_prop(engine, crypto_obj, "base32", 6, b32_obj);

    const totp_obj = zrun_new_object(engine);
    addFn(engine, totp_obj, "hotp", 3, totpHotpFn);
    addFn(engine, totp_obj, "totp", 4, totpTotpFn);
    addFn(engine, totp_obj, "totpNow", 3, totpTotpNowFn);
    addFn(engine, totp_obj, "verifyTotp", 6, totpVerifyFn);
    _ = zrun_set_prop(engine, crypto_obj, "totp", 4, totp_obj);

    const jws_obj = zrun_new_object(engine);
    addFn(engine, jws_obj, "sign", 3, jwsSignFn);
    addFn(engine, jws_obj, "verify", 2, jwsVerifyFn);
    _ = zrun_set_prop(engine, crypto_obj, "jws", 3, jws_obj);

    if (zrun_define_global(engine, "Crypto", 6, crypto_obj) != 0) return -1;

    const os_val = zrun_get_global(engine, "os", 2);
    if (zrun_val_is_object(os_val)) {
        _ = zrun_set_prop(engine, os_val, "crypto", 6, crypto_obj);
    }
    return 0;
}
