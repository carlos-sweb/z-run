//! Idiomatic Zig SDK for linking precompiled `libzrun.a`.
//!
//! Zero dependency on `z-interpreter` or `z-value` sources: only imports `std`
//! and links against `libzrun.a` so ReleaseFast builds finish in < 1 second.
const std = @import("std");

pub const abi_version: u32 = 1;
pub const RawValue = u64;
pub const Finalizer = *const fn (ptr: ?*anyopaque) callconv(.c) void;

pub const NativeFn = *const fn (
    engine: *Engine,
    user_ctx: ?*anyopaque,
    this_val: Value,
    args: [*]const Value,
    argc: usize,
) callconv(.c) Value;

pub const Features = struct {
    ts: bool = true,
    yaml: bool = true,
    toml: bool = true,
    crypto: bool = true,
    args: bool = true,
    voca: bool = true,
    os: bool = true,

    pub fn toMask(self: Features) u32 {
        var mask: u32 = 0;
        if (self.ts) mask |= 1 << 0;
        if (self.yaml) mask |= 1 << 1;
        if (self.toml) mask |= 1 << 2;
        if (self.crypto) mask |= 1 << 3;
        if (self.args) mask |= 1 << 4;
        if (self.voca) mask |= 1 << 5;
        if (self.os) mask |= 1 << 6;
        return mask;
    }
};

extern fn zrun_abi_version() callconv(.c) u32;
extern fn zrun_create() callconv(.c) ?*Engine;
extern fn zrun_create_ex(features: u32) callconv(.c) ?*Engine;
extern fn zrun_destroy(engine: *Engine) callconv(.c) void;
extern fn zrun_eval(engine: *Engine, code_ptr: [*]const u8, code_len: usize, is_ts: bool) callconv(.c) c_int;
extern fn zrun_eval_file(engine: *Engine, path_ptr: [*]const u8, path_len: usize) callconv(.c) c_int;
extern fn zrun_new_function(engine: *Engine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: NativeFn, user_ctx: ?*anyopaque) callconv(.c) RawValue;
extern fn zrun_define_global(engine: *Engine, name_ptr: [*]const u8, name_len: usize, val: RawValue) callconv(.c) c_int;
extern fn zrun_define_fn(engine: *Engine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: NativeFn, user_ctx: ?*anyopaque) callconv(.c) c_int;

extern fn zrun_val_undefined() callconv(.c) RawValue;
extern fn zrun_val_null() callconv(.c) RawValue;
extern fn zrun_val_bool(b: bool) callconv(.c) RawValue;
extern fn zrun_val_number(n: f64) callconv(.c) RawValue;
extern fn zrun_val_is_number(v: RawValue) callconv(.c) bool;
extern fn zrun_val_as_number(v: RawValue) callconv(.c) f64;
extern fn zrun_val_is_bool(v: RawValue) callconv(.c) bool;
extern fn zrun_val_as_bool(v: RawValue) callconv(.c) bool;
extern fn zrun_val_is_string(v: RawValue) callconv(.c) bool;
extern fn zrun_val_is_undefined(v: RawValue) callconv(.c) bool;
extern fn zrun_val_is_null(v: RawValue) callconv(.c) bool;
extern fn zrun_val_is_object(v: RawValue) callconv(.c) bool;
extern fn zrun_val_is_array(v: RawValue) callconv(.c) bool;

extern fn zrun_new_object(engine: *Engine) callconv(.c) RawValue;
extern fn zrun_set_prop(engine: *Engine, obj: RawValue, key_ptr: [*]const u8, key_len: usize, val: RawValue) callconv(.c) c_int;
extern fn zrun_get_prop(engine: *Engine, obj: RawValue, key_ptr: [*]const u8, key_len: usize) callconv(.c) RawValue;
extern fn zrun_object_keys(engine: *Engine, obj: RawValue) callconv(.c) RawValue;
extern fn zrun_new_array(engine: *Engine) callconv(.c) RawValue;
extern fn zrun_array_len(arr: RawValue) callconv(.c) usize;
extern fn zrun_array_get(arr: RawValue, index: usize) callconv(.c) RawValue;
extern fn zrun_array_push(engine: *Engine, arr: RawValue, val: RawValue) callconv(.c) c_int;

extern fn zrun_new_external(engine: *Engine, ptr: ?*anyopaque, type_tag: u32, finalizer: ?Finalizer) callconv(.c) RawValue;
extern fn zrun_get_external(engine: *Engine, val: RawValue, type_tag: u32) callconv(.c) ?*anyopaque;
extern fn zrun_free_external(engine: *Engine, val: RawValue, type_tag: u32) callconv(.c) void;

extern fn zrun_string_slice(v: RawValue, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zrun_new_string(engine: *Engine, ptr: [*]const u8, len: usize) callconv(.c) RawValue;
extern fn zrun_uint8array_slice(engine: *Engine, v: RawValue, out_len: *usize) callconv(.c) ?[*]u8;
extern fn zrun_new_uint8array(engine: *Engine, len: usize, out_ptr: *?[*]u8) callconv(.c) RawValue;

extern fn zrun_throw_type_error(engine: *Engine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) RawValue;
extern fn zrun_throw_range_error(engine: *Engine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) RawValue;
extern fn zrun_throw_error(engine: *Engine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) RawValue;

/// 8-byte NaN-boxed JS value passed directly by value across the C ABI.
pub const Value = extern struct {
    bits: RawValue,

    pub fn undefinedVal() Value {
        return .{ .bits = zrun_val_undefined() };
    }

    pub fn nullVal() Value {
        return .{ .bits = zrun_val_null() };
    }

    pub fn fromBool(b: bool) Value {
        return .{ .bits = zrun_val_bool(b) };
    }

    pub fn fromNumber(n: f64) Value {
        return .{ .bits = zrun_val_number(n) };
    }

    pub fn isNumber(self: Value) bool {
        return zrun_val_is_number(self.bits);
    }

    pub fn asNumber(self: Value) ?f64 {
        if (!self.isNumber()) return null;
        return zrun_val_as_number(self.bits);
    }

    pub fn isBool(self: Value) bool {
        return zrun_val_is_bool(self.bits);
    }

    pub fn asBool(self: Value) ?bool {
        if (!self.isBool()) return null;
        return zrun_val_as_bool(self.bits);
    }

    pub fn isString(self: Value) bool {
        return zrun_val_is_string(self.bits);
    }

    pub fn isUndefined(self: Value) bool {
        return zrun_val_is_undefined(self.bits);
    }

    pub fn isNull(self: Value) bool {
        return zrun_val_is_null(self.bits);
    }

    pub fn isObject(self: Value) bool {
        return zrun_val_is_object(self.bits);
    }

    pub fn isArray(self: Value) bool {
        return zrun_val_is_array(self.bits);
    }

    pub fn arrayLen(self: Value) usize {
        return zrun_array_len(self.bits);
    }

    pub fn arrayGet(self: Value, index: usize) Value {
        return .{ .bits = zrun_array_get(self.bits, index) };
    }

    pub fn asString(self: Value) ?[]const u8 {
        var len: usize = 0;
        const ptr = zrun_string_slice(self.bits, &len) orelse return null;
        return ptr[0..len];
    }
};

pub const OwnedUint8Array = struct {
    value: Value,
    bytes: []u8,
};

pub const Engine = opaque {
    pub fn init() error{InitFailed}!*Engine {
        return zrun_create() orelse error.InitFailed;
    }

    pub fn initWithFeatures(features: Features) error{InitFailed}!*Engine {
        return zrun_create_ex(features.toMask()) orelse error.InitFailed;
    }

    pub fn deinit(self: *Engine) void {
        zrun_destroy(self);
    }

    pub fn eval(self: *Engine, code: []const u8) error{EvalFailed}!void {
        if (zrun_eval(self, code.ptr, code.len, false) != 0) return error.EvalFailed;
    }

    pub fn evalTs(self: *Engine, code: []const u8) error{EvalFailed}!void {
        if (zrun_eval(self, code.ptr, code.len, true) != 0) return error.EvalFailed;
    }

    pub fn evalFile(self: *Engine, path: []const u8) error{EvalFailed}!void {
        if (zrun_eval_file(self, path.ptr, path.len) != 0) return error.EvalFailed;
    }

    pub fn defineFn(self: *Engine, name: []const u8, arity: u16, fn_ptr: NativeFn, user_ctx: ?*anyopaque) error{RegisterFailed}!void {
        if (zrun_define_fn(self, name.ptr, name.len, arity, fn_ptr, user_ctx) != 0) {
            return error.RegisterFailed;
        }
    }

    pub fn newFunction(self: *Engine, name: []const u8, arity: u16, fn_ptr: NativeFn, user_ctx: ?*anyopaque) Value {
        return .{ .bits = zrun_new_function(self, name.ptr, name.len, arity, fn_ptr, user_ctx) };
    }

    pub fn defineGlobal(self: *Engine, name: []const u8, val: Value) error{RegisterFailed}!void {
        if (zrun_define_global(self, name.ptr, name.len, val.bits) != 0) {
            return error.RegisterFailed;
        }
    }

    pub fn newObject(self: *Engine) Value {
        return .{ .bits = zrun_new_object(self) };
    }

    pub fn setProp(self: *Engine, obj: Value, key: []const u8, val: Value) error{PropFailed}!void {
        if (zrun_set_prop(self, obj.bits, key.ptr, key.len, val.bits) != 0) return error.PropFailed;
    }

    pub fn getProp(self: *Engine, obj: Value, key: []const u8) Value {
        return .{ .bits = zrun_get_prop(self, obj.bits, key.ptr, key.len) };
    }

    pub fn objectKeys(self: *Engine, obj: Value) Value {
        return .{ .bits = zrun_object_keys(self, obj.bits) };
    }

    pub fn newArray(self: *Engine) Value {
        return .{ .bits = zrun_new_array(self) };
    }

    pub fn arrayPush(self: *Engine, arr: Value, val: Value) error{PushFailed}!void {
        if (zrun_array_push(self, arr.bits, val.bits) != 0) return error.PushFailed;
    }

    pub fn newExternal(self: *Engine, ptr: ?*anyopaque, type_tag: u32, finalizer: ?Finalizer) Value {
        return .{ .bits = zrun_new_external(self, ptr, type_tag, finalizer) };
    }

    pub fn getExternal(self: *Engine, val: Value, type_tag: u32) ?*anyopaque {
        return zrun_get_external(self, val.bits, type_tag);
    }

    pub fn freeExternal(self: *Engine, val: Value, type_tag: u32) void {
        zrun_free_external(self, val.bits, type_tag);
    }

    pub fn newString(self: *Engine, s: []const u8) Value {
        return .{ .bits = zrun_new_string(self, s.ptr, s.len) };
    }

    /// Zero-copy mutable slice into a JS Uint8Array. Throws TypeError in JS and
    /// returns null if `v` is not a valid Uint8Array or is detached/out-of-bounds.
    pub fn uint8ArraySlice(self: *Engine, v: Value) ?[]u8 {
        var len: usize = 0;
        const ptr = zrun_uint8array_slice(self, v.bits, &len) orelse return null;
        return ptr[0..len];
    }

    /// Allocates a GC-tracked Uint8Array and returns both the JS `Value` and
    /// direct mutable `bytes` slice for zero-copy writes.
    pub fn allocUint8Array(self: *Engine, len: usize) ?OwnedUint8Array {
        var ptr: ?[*]u8 = null;
        const bits = zrun_new_uint8array(self, len, &ptr);
        const p = ptr orelse return null;
        return .{ .value = .{ .bits = bits }, .bytes = p[0..len] };
    }

    pub fn throwTypeError(self: *Engine, msg: []const u8) Value {
        return .{ .bits = zrun_throw_type_error(self, msg.ptr, msg.len) };
    }

    pub fn throwRangeError(self: *Engine, msg: []const u8) Value {
        return .{ .bits = zrun_throw_range_error(self, msg.ptr, msg.len) };
    }

    pub fn throwError(self: *Engine, msg: []const u8) Value {
        return .{ .bits = zrun_throw_error(self, msg.ptr, msg.len) };
    }
};
