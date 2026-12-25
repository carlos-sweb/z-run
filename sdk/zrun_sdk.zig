//! Idiomatic Zig SDK for linking precompiled `libzrun.a`.
//!
//! Zero dependency on `z-interpreter` or `z-value` sources: only imports `std`
//! and links against `libzrun.a` so ReleaseFast builds finish in < 1 second.
const std = @import("std");

pub const abi_version: u32 = 1;
pub const RawValue = u64;

pub const EVAL_TS: u32 = 1 << 0;
pub const EVAL_PRINT: u32 = 1 << 1;
pub const EVAL_TS_STRIP_ONLY: u32 = 1 << 2;

pub const FILE_FORCE_MODULE: u32 = 1 << 0;
pub const FILE_FORCE_SCRIPT: u32 = 1 << 1;
pub const FILE_FORCE_TS: u32 = 1 << 2;
pub const FILE_TS_STRIP_ONLY: u32 = 1 << 3;

pub const ERR_GENERIC: u32 = 0;
pub const ERR_TYPE: u32 = 1;
pub const ERR_RANGE: u32 = 2;
pub const ERR_SYNTAX: u32 = 3;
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

pub const WellKnownSymbol = enum(u8) {
    iterator = 0,
    async_iterator = 1,
    has_instance = 2,
    to_primitive = 3,
    to_string_tag = 4,
    species = 5,
    is_concat_spreadable = 6,
    match = 7,
    match_all = 8,
    replace = 9,
    search = 10,
    split = 11,
    unscopables = 12,
    dispose = 13,
    async_dispose = 14,
};

extern fn zrun_abi_version() callconv(.c) u32;
extern fn zrun_create() callconv(.c) ?*Engine;
extern fn zrun_create_ex(features: u32) callconv(.c) ?*Engine;
extern fn zrun_destroy(engine: *Engine) callconv(.c) void;
extern fn zrun_set_script_args(engine: *Engine, argv_ptrs: ?[*]const [*]const u8, argv_lens: ?[*]const usize, argc: usize) callconv(.c) c_int;
extern fn zrun_set_engine_mode(engine: *Engine, mode: u8) callconv(.c) void;
extern fn zrun_set_disasm(engine: *Engine, enabled: bool) callconv(.c) void;
extern fn zrun_set_console_colors(engine: *Engine, stdout_color: bool, stderr_color: bool) callconv(.c) void;
extern fn zrun_set_ts_options(engine: *Engine, force_ts: bool, strip_only: bool) callconv(.c) void;
extern fn zrun_register_embedded(
    engine: *Engine,
    key_ptr: ?[*]const u8,
    key_len: usize,
    data_ptr: ?[*]const u8,
    data_len: usize,
    final_url_ptr: ?[*]const u8,
    final_url_len: usize,
) callconv(.c) c_int;
extern fn zrun_eval_preload(engine: *Engine, path_ptr: [*]const u8, path_len: usize) callconv(.c) c_int;
extern fn zrun_eval_ex(engine: *Engine, code_ptr: [*]const u8, code_len: usize, flags: u32) callconv(.c) c_int;
extern fn zrun_eval(engine: *Engine, code_ptr: [*]const u8, code_len: usize, is_ts: bool) callconv(.c) c_int;
extern fn zrun_eval_file_ex(engine: *Engine, path_ptr: [*]const u8, path_len: usize, flags: u32) callconv(.c) c_int;
extern fn zrun_eval_file(engine: *Engine, path_ptr: [*]const u8, path_len: usize) callconv(.c) c_int;
extern fn zrun_new_function(engine: *Engine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: NativeFn, user_ctx: ?*anyopaque) callconv(.c) RawValue;
extern fn zrun_new_constructor(engine: *Engine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: NativeFn, user_ctx: ?*anyopaque) callconv(.c) RawValue;
extern fn zrun_function_prototype(engine: *Engine, fn_val: RawValue) callconv(.c) RawValue;
extern fn zrun_set_prototype(engine: *Engine, obj: RawValue, proto: RawValue) callconv(.c) c_int;
extern fn zrun_get_global(engine: *Engine, name_ptr: [*]const u8, name_len: usize) callconv(.c) RawValue;
extern fn zrun_call(engine: *Engine, fn_val: RawValue, this_val: RawValue, args: ?[*]const RawValue, argc: usize) callconv(.c) RawValue;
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
extern fn zrun_val_is_function(v: RawValue) callconv(.c) bool;
extern fn zrun_val_is_regex(v: RawValue) callconv(.c) bool;
extern fn zrun_val_is_bigint(v: RawValue) callconv(.c) bool;
extern fn zrun_new_bigint_i64(engine: *Engine, v: i64) callconv(.c) RawValue;
extern fn zrun_new_bigint_u64(engine: *Engine, v: u64) callconv(.c) RawValue;
extern fn zrun_bigint_as_i64(v: RawValue, out: ?*i64) callconv(.c) bool;
extern fn zrun_bigint_as_u64(v: RawValue, out: ?*u64) callconv(.c) bool;
extern fn zrun_regex_source(engine: *Engine, v: RawValue, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zrun_to_string(engine: *Engine, v: RawValue) callconv(.c) RawValue;
extern fn zrun_to_number(engine: *Engine, v: RawValue) callconv(.c) f64;
extern fn zrun_to_bool(v: RawValue) callconv(.c) bool;
extern fn zrun_has_exception(engine: *Engine) callconv(.c) bool;

extern fn zrun_new_object(engine: *Engine) callconv(.c) RawValue;
extern fn zrun_new_object_with_props(
    engine: *Engine,
    key_ptrs: ?[*]const [*]const u8,
    key_lens: ?[*]const usize,
    vals: ?[*]const RawValue,
    count: usize,
) callconv(.c) RawValue;
extern fn zrun_set_prop(engine: *Engine, obj: RawValue, key_ptr: [*]const u8, key_len: usize, val: RawValue) callconv(.c) c_int;
extern fn zrun_set_well_known_symbol(engine: *Engine, target: RawValue, sym_id: u8, val: RawValue) callconv(.c) bool;
extern fn zrun_get_prop(engine: *Engine, obj: RawValue, key_ptr: [*]const u8, key_len: usize) callconv(.c) RawValue;
extern fn zrun_object_keys(engine: *Engine, obj: RawValue) callconv(.c) RawValue;
extern fn zrun_new_array(engine: *Engine) callconv(.c) RawValue;
extern fn zrun_new_array_with_elems(engine: *Engine, vals: ?[*]const RawValue, count: usize) callconv(.c) RawValue;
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
extern fn zrun_new_error_object(engine: *Engine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) RawValue;
extern fn zrun_new_typed_error(engine: *Engine, kind: u32, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) RawValue;
extern fn zrun_throw_value(engine: *Engine, val: RawValue) callconv(.c) RawValue;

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

    pub fn isFunction(self: Value) bool {
        return zrun_val_is_function(self.bits);
    }

    pub fn isRegex(self: Value) bool {
        return zrun_val_is_regex(self.bits);
    }

    pub fn isBigInt(self: Value) bool {
        return zrun_val_is_bigint(self.bits);
    }

    pub fn asBigIntI64(self: Value) ?i64 {
        var out: i64 = 0;
        if (!zrun_bigint_as_i64(self.bits, &out)) return null;
        return out;
    }

    pub fn asBigIntU64(self: Value) ?u64 {
        var out: u64 = 0;
        if (!zrun_bigint_as_u64(self.bits, &out)) return null;
        return out;
    }

    pub fn toBool(self: Value) bool {
        return zrun_to_bool(self.bits);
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

    pub fn evalEx(self: *Engine, code: []const u8, flags: u32) error{EvalFailed}!void {
        if (zrun_eval_ex(self, code.ptr, code.len, flags) != 0) return error.EvalFailed;
    }

    pub fn evalTs(self: *Engine, code: []const u8) error{EvalFailed}!void {
        if (zrun_eval(self, code.ptr, code.len, true) != 0) return error.EvalFailed;
    }

    pub fn evalFile(self: *Engine, path: []const u8) error{EvalFailed}!void {
        if (zrun_eval_file(self, path.ptr, path.len) != 0) return error.EvalFailed;
    }

    pub fn evalFileEx(self: *Engine, path: []const u8, flags: u32) error{EvalFailed}!void {
        if (zrun_eval_file_ex(self, path.ptr, path.len, flags) != 0) return error.EvalFailed;
    }

    pub fn evalPreload(self: *Engine, path: []const u8) error{EvalFailed}!void {
        if (zrun_eval_preload(self, path.ptr, path.len) != 0) return error.EvalFailed;
    }

    pub fn setScriptArgs(self: *Engine, allocator: std.mem.Allocator, args: []const []const u8) error{ OutOfMemory, ArgsFailed }!void {
        if (args.len == 0) {
            if (zrun_set_script_args(self, null, null, 0) != 0) return error.ArgsFailed;
            return;
        }
        const ptrs = try allocator.alloc([*]const u8, args.len);
        defer allocator.free(ptrs);
        const lens = try allocator.alloc(usize, args.len);
        defer allocator.free(lens);
        for (args, 0..) |a, i| {
            ptrs[i] = a.ptr;
            lens[i] = a.len;
        }
        if (zrun_set_script_args(self, ptrs.ptr, lens.ptr, args.len) != 0) return error.ArgsFailed;
    }

    pub fn setEngineMode(self: *Engine, mode: u8) void {
        zrun_set_engine_mode(self, mode);
    }

    pub fn setDisasm(self: *Engine, enabled: bool) void {
        zrun_set_disasm(self, enabled);
    }

    pub fn setConsoleColors(self: *Engine, stdout_color: bool, stderr_color: bool) void {
        zrun_set_console_colors(self, stdout_color, stderr_color);
    }

    pub fn setTsOptions(self: *Engine, force_ts: bool, strip_only: bool) void {
        zrun_set_ts_options(self, force_ts, strip_only);
    }

    pub fn registerEmbedded(
        self: *Engine,
        key: []const u8,
        bytes: []const u8,
        final_url: ?[]const u8,
    ) error{EmbedFailed}!void {
        const fu_ptr: ?[*]const u8 = if (final_url) |fu| if (fu.len > 0) fu.ptr else null else null;
        const fu_len: usize = if (final_url) |fu| fu.len else 0;
        const data_ptr: ?[*]const u8 = if (bytes.len > 0) bytes.ptr else null;
        if (zrun_register_embedded(self, key.ptr, key.len, data_ptr, bytes.len, fu_ptr, fu_len) != 0) {
            return error.EmbedFailed;
        }
    }

    pub fn defineFn(self: *Engine, name: []const u8, arity: u16, fn_ptr: NativeFn, user_ctx: ?*anyopaque) error{RegisterFailed}!void {
        if (zrun_define_fn(self, name.ptr, name.len, arity, fn_ptr, user_ctx) != 0) {
            return error.RegisterFailed;
        }
    }

    pub fn newFunction(self: *Engine, name: []const u8, arity: u16, fn_ptr: NativeFn, user_ctx: ?*anyopaque) Value {
        return .{ .bits = zrun_new_function(self, name.ptr, name.len, arity, fn_ptr, user_ctx) };
    }

    pub fn newConstructor(self: *Engine, name: []const u8, arity: u16, fn_ptr: NativeFn, user_ctx: ?*anyopaque) Value {
        return .{ .bits = zrun_new_constructor(self, name.ptr, name.len, arity, fn_ptr, user_ctx) };
    }

    pub fn functionPrototype(self: *Engine, fn_val: Value) Value {
        return .{ .bits = zrun_function_prototype(self, fn_val.bits) };
    }

    pub fn setPrototype(self: *Engine, obj: Value, proto: Value) error{ProtoFailed}!void {
        if (zrun_set_prototype(self, obj.bits, proto.bits) != 0) return error.ProtoFailed;
    }

    pub fn getGlobal(self: *Engine, name: []const u8) Value {
        return .{ .bits = zrun_get_global(self, name.ptr, name.len) };
    }

    pub fn call(self: *Engine, fn_val: Value, this_val: Value, args: []const Value) Value {
        const ptr: ?[*]const RawValue = if (args.len == 0) null else @ptrCast(args.ptr);
        return .{ .bits = zrun_call(self, fn_val.bits, this_val.bits, ptr, args.len) };
    }

    pub fn regexSource(self: *Engine, v: Value) ?[]const u8 {
        var len: usize = 0;
        const ptr = zrun_regex_source(self, v.bits, &len) orelse return null;
        return ptr[0..len];
    }

    pub fn toString(self: *Engine, v: Value) Value {
        return .{ .bits = zrun_to_string(self, v.bits) };
    }

    pub fn toNumber(self: *Engine, v: Value) f64 {
        return zrun_to_number(self, v.bits);
    }

    pub fn hasException(self: *Engine) bool {
        return zrun_has_exception(self);
    }

    pub fn defineGlobal(self: *Engine, name: []const u8, val: Value) error{RegisterFailed}!void {
        if (zrun_define_global(self, name.ptr, name.len, val.bits) != 0) {
            return error.RegisterFailed;
        }
    }

    pub fn newObject(self: *Engine) Value {
        return .{ .bits = zrun_new_object(self) };
    }

    pub fn newObjectWithPropsRaw(
        self: *Engine,
        key_ptrs: []const [*]const u8,
        key_lens: []const usize,
        vals: []const Value,
    ) Value {
        std.debug.assert(key_ptrs.len == key_lens.len and key_lens.len == vals.len);
        if (vals.len == 0) return self.newObject();
        return .{ .bits = zrun_new_object_with_props(
            self,
            key_ptrs.ptr,
            key_lens.ptr,
            @ptrCast(vals.ptr),
            vals.len,
        ) };
    }

    pub fn newObjectWithProps(
        self: *Engine,
        allocator: std.mem.Allocator,
        keys: []const []const u8,
        vals: []const Value,
    ) error{OutOfMemory}!Value {
        std.debug.assert(keys.len == vals.len);
        if (keys.len == 0) return self.newObject();
        if (keys.len <= 32) {
            var ptrs: [32][*]const u8 = undefined;
            var lens: [32]usize = undefined;
            for (keys, 0..) |k, i| {
                ptrs[i] = k.ptr;
                lens[i] = k.len;
            }
            return .{ .bits = zrun_new_object_with_props(
                self,
                &ptrs,
                &lens,
                @ptrCast(vals.ptr),
                keys.len,
            ) };
        }
        const ptrs = try allocator.alloc([*]const u8, keys.len);
        defer allocator.free(ptrs);
        const lens = try allocator.alloc(usize, keys.len);
        defer allocator.free(lens);
        for (keys, 0..) |k, i| {
            ptrs[i] = k.ptr;
            lens[i] = k.len;
        }
        return .{ .bits = zrun_new_object_with_props(
            self,
            ptrs.ptr,
            lens.ptr,
            @ptrCast(vals.ptr),
            keys.len,
        ) };
    }

    pub fn setProp(self: *Engine, obj: Value, key: []const u8, val: Value) error{PropFailed}!void {
        if (zrun_set_prop(self, obj.bits, key.ptr, key.len, val.bits) != 0) return error.PropFailed;
    }

    pub fn setWellKnownSymbol(self: *Engine, target: Value, sym: WellKnownSymbol, val: Value) error{SymbolFailed}!void {
        if (!zrun_set_well_known_symbol(self, target.bits, @backingInt(sym), val.bits)) {
            return error.SymbolFailed;
        }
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

    pub fn newArrayWithElems(self: *Engine, vals: []const Value) Value {
        if (vals.len == 0) return self.newArray();
        return .{ .bits = zrun_new_array_with_elems(self, @ptrCast(vals.ptr), vals.len) };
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

    pub fn newBigIntI64(self: *Engine, v: i64) Value {
        return .{ .bits = zrun_new_bigint_i64(self, v) };
    }

    pub fn newBigIntU64(self: *Engine, v: u64) Value {
        return .{ .bits = zrun_new_bigint_u64(self, v) };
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

    pub fn newErrorObject(self: *Engine, msg: []const u8) Value {
        return .{ .bits = zrun_new_error_object(self, msg.ptr, msg.len) };
    }

    pub fn newTypedError(self: *Engine, kind: u32, msg: []const u8) Value {
        return .{ .bits = zrun_new_typed_error(self, kind, msg.ptr, msg.len) };
    }

    pub fn throwValue(self: *Engine, val: Value) Value {
        return .{ .bits = zrun_throw_value(self, val.bits) };
    }

    pub fn setProcessArgs(self: *Engine, proc_init: std.process.Init) !void {
        const arena = proc_init.arena.allocator();
        var it = try std.process.Args.Iterator.initAllocator(proc_init.minimal.args, arena);
        defer it.deinit();
        _ = it.skip(); // argv[0]
        var list: std.ArrayList([]const u8) = .empty;
        while (it.next()) |a| try list.append(arena, try arena.dupe(u8, a));
        try self.setScriptArgs(arena, list.items);
    }
};
