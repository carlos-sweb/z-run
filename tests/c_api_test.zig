const std = @import("std");
const testing = std.testing;
const c_api = @import("c_api");
const sdk = @import("zrun_sdk");

var finalized_count: usize = 0;

fn testFinalizer(ptr: ?*anyopaque) callconv(.c) void {
    if (ptr != null) finalized_count += 1;
}

fn makeSampleObjFn(
    engine: *c_api.ZRunEngine,
    _: ?*anyopaque,
    _: c_api.ZRunValue,
    _: [*]const c_api.ZRunValue,
    _: usize,
) callconv(.c) c_api.ZRunValue {
    const obj = c_api.zrun_new_object(engine);
    const name = c_api.zrun_new_string(engine, "z-run", 5);
    _ = c_api.zrun_set_prop(engine, obj, "name", 4, name);

    const arr = c_api.zrun_new_array(engine);
    _ = c_api.zrun_array_push(engine, arr, c_api.zrun_val_number(10));
    _ = c_api.zrun_array_push(engine, arr, c_api.zrun_val_number(20));
    _ = c_api.zrun_set_prop(engine, obj, "nums", 4, arr);
    return obj;
}

test "Plugin C-ABI v1: abi_version, objects, arrays, keys, and namespace global" {
    try testing.expectEqual(@as(u32, 1), c_api.zrun_abi_version());

    const engine = c_api.zrun_create() orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    // Build a plugin-style namespace object: `MyPlugin = { makeSample() }`
    const ns = c_api.zrun_new_object(engine);
    try testing.expect(c_api.zrun_val_is_object(ns));
    const fn_val = c_api.zrun_new_function(engine, "makeSample", 10, 0, makeSampleObjFn, null);
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_set_prop(engine, ns, "makeSample", 10, fn_val));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "MyPlugin", 8, ns));

    // Verify zrun_object_keys & zrun_get_prop from Zig side
    const keys = c_api.zrun_object_keys(engine, ns);
    try testing.expect(c_api.zrun_val_is_array(keys));
    try testing.expectEqual(@as(usize, 1), c_api.zrun_array_len(keys));

    // Verify JS can call MyPlugin.makeSample() and inspect nested object/array
    const js =
        \\const res = MyPlugin.makeSample();
        \\if (res.name !== "z-run") throw new Error("bad name");
        \\if (!Array.isArray(res.nums) || res.nums.length !== 2 || res.nums[0] + res.nums[1] !== 30) {
        \\  throw new Error("bad nums");
        \\}
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, js.ptr, js.len, false));
}

test "Plugin C-ABI v1: external native handles with type tag and finalizer" {
    finalized_count = 0;
    var dummy_a: u64 = 0x1111;
    var dummy_b: u64 = 0x2222;
    const tag_sqlite: u32 = 0x53514C33;
    const tag_other: u32 = 0x99999999;

    {
        const engine = c_api.zrun_create() orelse return error.InitFailed;
        defer c_api.zrun_destroy(engine);

        const ext_a = c_api.zrun_new_external(engine, &dummy_a, tag_sqlite, testFinalizer);
        const ext_b = c_api.zrun_new_external(engine, &dummy_b, tag_sqlite, testFinalizer);

        try testing.expectEqual(@as(?*anyopaque, &dummy_a), c_api.zrun_get_external(engine, ext_a, tag_sqlite));
        try testing.expectEqual(@as(?*anyopaque, null), c_api.zrun_get_external(engine, ext_a, tag_other));

        // Explicit free runs finalizer once and prevents double-free on destroy
        c_api.zrun_free_external(engine, ext_a, tag_sqlite);
        try testing.expectEqual(@as(usize, 1), finalized_count);
        try testing.expectEqual(@as(?*anyopaque, null), c_api.zrun_get_external(engine, ext_a, tag_sqlite));
        c_api.zrun_free_external(engine, ext_a, tag_sqlite);
        try testing.expectEqual(@as(usize, 1), finalized_count);

        // ext_b is still open; zrun_destroy must finalize it automatically
        _ = ext_b;
    }
    try testing.expectEqual(@as(usize, 2), finalized_count);
}

test "Plugin C-ABI v1: zrun_create_ex disables YAML when ZRUN_FEAT_YAML is cleared" {
    const engine = c_api.zrun_create_ex(c_api.ZRUN_FEAT_ALL & ~c_api.ZRUN_FEAT_YAML) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    const js =
        \\if (typeof YAML !== "undefined") throw new Error("YAML should be disabled");
        \\if (typeof TOML === "undefined") throw new Error("TOML should remain enabled");
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, js.ptr, js.len, false));
}

fn throwStructuredErrFn(
    engine: *c_api.ZRunEngine,
    _: ?*anyopaque,
    _: c_api.ZRunValue,
    args: [*]const c_api.ZRunValue,
    argc: usize,
) callconv(.c) c_api.ZRunValue {
    const kind: u32 = if (argc >= 1 and c_api.zrun_val_is_number(args[0]))
        @intFromFloat(c_api.zrun_val_as_number(args[0]))
    else
        c_api.ZRUN_ERR_SYNTAX;
    const msg = "XML [MISMATCHED_TAG] at 3:6: closing tag does not match opening tag";
    const err = c_api.zrun_new_typed_error(engine, kind, msg.ptr, msg.len);
    _ = c_api.zrun_set_prop(engine, err, "code", 4, c_api.zrun_new_string(engine, "MISMATCHED_TAG", 14));
    _ = c_api.zrun_set_prop(engine, err, "format", 6, c_api.zrun_new_string(engine, "xml", 3));
    _ = c_api.zrun_set_prop(engine, err, "line", 4, c_api.zrun_val_number(3));
    _ = c_api.zrun_set_prop(engine, err, "column", 6, c_api.zrun_val_number(6));
    _ = c_api.zrun_set_prop(engine, err, "offset", 6, c_api.zrun_val_number(18));
    return c_api.zrun_throw_value(engine, err);
}

test "Plugin C-ABI v1: zrun_new_typed_error creates SyntaxError/RangeError/TypeError with structured fields" {
    const engine = c_api.zrun_create() orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_fn(engine, "throwTyped", 10, 1, throwStructuredErrFn, null));

    const js =
        \\function check(kind, Ctor, name) {
        \\  try {
        \\    throwTyped(kind);
        \\    throw new Error("expected throw");
        \\  } catch (e) {
        \\    if (!(e instanceof Ctor)) throw new Error("wrong instanceof for " + name);
        \\    if (!(e instanceof Error)) throw new Error("not Error");
        \\    if (e.name !== name) throw new Error("wrong name: " + e.name);
        \\    if (e.code !== "MISMATCHED_TAG") throw new Error("wrong code");
        \\    if (e.format !== "xml") throw new Error("wrong format");
        \\    if (e.line !== 3 || e.column !== 6 || e.offset !== 18) throw new Error("wrong loc");
        \\    if (Object.getOwnPropertyDescriptor(e, "message").enumerable !== false) throw new Error("message enumerable");
        \\  }
        \\}
        \\check(0, Error, "Error");
        \\check(1, TypeError, "TypeError");
        \\check(2, RangeError, "RangeError");
        \\check(3, SyntaxError, "SyntaxError");
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, js.ptr, js.len, false));
}

fn echoBigIntPlusOneFn(
    engine: *c_api.ZRunEngine,
    _: ?*anyopaque,
    _: c_api.ZRunValue,
    args: [*]const c_api.ZRunValue,
    argc: usize,
) callconv(.c) c_api.ZRunValue {
    if (argc < 1 or !c_api.zrun_val_is_bigint(args[0])) {
        return c_api.zrun_throw_type_error(engine, "expected bigint", 15);
    }
    var n: i64 = 0;
    if (c_api.zrun_bigint_as_i64(args[0], &n)) {
        return c_api.zrun_new_bigint_i64(engine, n + 1);
    }
    var u: u64 = 0;
    if (c_api.zrun_bigint_as_u64(args[0], &u)) {
        return c_api.zrun_new_bigint_u64(engine, u);
    }
    return c_api.zrun_throw_range_error(engine, "bigint out of 64-bit range", 26);
}

test "Plugin C-ABI v1: BigInt 64-bit exact i64/u64 boundaries, non-BigInt, out == null, and SDK wrappers" {
    const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    const min_i64 = std.math.minInt(i64);
    const max_i64 = std.math.maxInt(i64);
    const max_u64 = std.math.maxInt(u64);
    const max_i64_plus_1: u64 = @as(u64, @intCast(max_i64)) + 1;

    // Exact i64 construction & extraction
    const i64_cases = [_]i64{ 0, -1, 1, min_i64, max_i64 };
    for (i64_cases) |expected| {
        const v = c_api.zrun_new_bigint_i64(engine, expected);
        try testing.expect(c_api.zrun_val_is_bigint(v));
        try testing.expect(!c_api.zrun_val_is_number(v));

        var got_i: i64 = 12345;
        try testing.expect(c_api.zrun_bigint_as_i64(v, &got_i));
        try testing.expectEqual(expected, got_i);

        // out == null must return false safely
        try testing.expect(!c_api.zrun_bigint_as_i64(v, null));
        try testing.expect(!c_api.zrun_bigint_as_u64(v, null));

        var got_u: u64 = 0xDEAD;
        if (expected < 0) {
            try testing.expect(!c_api.zrun_bigint_as_u64(v, &got_u));
            try testing.expectEqual(@as(u64, 0xDEAD), got_u);
        } else {
            try testing.expect(c_api.zrun_bigint_as_u64(v, &got_u));
            try testing.expectEqual(@as(u64, @intCast(expected)), got_u);
        }
    }

    // Exact u64 construction & extraction (including > i64.max and u64.max)
    const u64_cases = [_]u64{ 0, 1, @intCast(max_i64), max_i64_plus_1, max_u64 };
    for (u64_cases) |expected| {
        const v = c_api.zrun_new_bigint_u64(engine, expected);
        try testing.expect(c_api.zrun_val_is_bigint(v));

        var got_u: u64 = 0xBEEF;
        try testing.expect(c_api.zrun_bigint_as_u64(v, &got_u));
        try testing.expectEqual(expected, got_u);

        var got_i: i64 = -777;
        if (expected > @as(u64, @intCast(max_i64))) {
            try testing.expect(!c_api.zrun_bigint_as_i64(v, &got_i));
            try testing.expectEqual(@as(i64, -777), got_i);
        } else {
            try testing.expect(c_api.zrun_bigint_as_i64(v, &got_i));
            try testing.expectEqual(@as(i64, @intCast(expected)), got_i);
        }
    }

    // Non-BigInt values must all return false without touching `out`
    const non_bigints = [_]c_api.ZRunValue{
        c_api.zrun_val_undefined(),
        c_api.zrun_val_null(),
        c_api.zrun_val_bool(true),
        c_api.zrun_val_number(42.0),
        c_api.zrun_new_string(engine, "42", 2),
        c_api.zrun_new_object(engine),
        c_api.zrun_new_array(engine),
    };
    for (non_bigints) |v| {
        try testing.expect(!c_api.zrun_val_is_bigint(v));
        var out_i: i64 = -123;
        var out_u: u64 = 987;
        try testing.expect(!c_api.zrun_bigint_as_i64(v, &out_i));
        try testing.expect(!c_api.zrun_bigint_as_u64(v, &out_u));
        try testing.expectEqual(@as(i64, -123), out_i);
        try testing.expectEqual(@as(u64, 987), out_u);
    }

    // Idiomatic `sdk/zrun_sdk.zig` wrappers against the same exported ABI symbols
    const sdk_engine: *sdk.Engine = @ptrCast(engine);
    const sv_min = sdk_engine.newBigIntI64(min_i64);
    try testing.expect(sv_min.isBigInt());
    try testing.expectEqual(@as(?i64, min_i64), sv_min.asBigIntI64());
    try testing.expectEqual(@as(?u64, null), sv_min.asBigIntU64());

    const sv_umax = sdk_engine.newBigIntU64(max_u64);
    try testing.expect(sv_umax.isBigInt());
    try testing.expectEqual(@as(?u64, max_u64), sv_umax.asBigIntU64());
    try testing.expectEqual(@as(?i64, null), sv_umax.asBigIntI64());
    try testing.expect(!sdk.Value.fromNumber(1.0).isBigInt());
    try testing.expectEqual(@as(?i64, null), sdk.Value.fromNumber(1.0).asBigIntI64());
    try testing.expectEqual(@as(?u64, null), sdk.Value.fromNumber(1.0).asBigIntU64());
}

test "Plugin C-ABI v1: BigInt 64-bit JS eval round-trip and overflow rejection" {
    const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    const min_i64 = std.math.minInt(i64);
    const max_i64 = std.math.maxInt(i64);
    const max_u64 = std.math.maxInt(u64);

    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "biZero", 6, c_api.zrun_new_bigint_i64(engine, 0)));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "biNegOne", 8, c_api.zrun_new_bigint_i64(engine, -1)));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "biI64Min", 8, c_api.zrun_new_bigint_i64(engine, min_i64)));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "biI64Max", 8, c_api.zrun_new_bigint_i64(engine, max_i64)));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "biU64Max", 8, c_api.zrun_new_bigint_u64(engine, max_u64)));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_fn(engine, "echoBigInt", 10, 1, echoBigIntPlusOneFn, null));

    const js =
        \\if (typeof biZero !== "bigint" || biZero !== 0n) throw new Error("bad biZero");
        \\if (typeof biNegOne !== "bigint" || biNegOne !== -1n) throw new Error("bad biNegOne");
        \\if (typeof biI64Min !== "bigint" || biI64Min !== -9223372036854775808n) throw new Error("bad biI64Min");
        \\if (typeof biI64Max !== "bigint" || biI64Max !== 9223372036854775807n) throw new Error("bad biI64Max");
        \\if (typeof biU64Max !== "bigint" || biU64Max !== 18446744073709551615n) throw new Error("bad biU64Max");
        \\if (echoBigInt(41n) !== 42n) throw new Error("bad callback i64");
        \\if (echoBigInt(18446744073709551615n) !== 18446744073709551615n) throw new Error("bad callback u64");
        \\globalThis.jsGtI64Max = 9223372036854775808n;
        \\globalThis.jsLtI64Min = -9223372036854775809n;
        \\globalThis.jsGtU64Max = 18446744073709551616n;
        \\globalThis.jsNegOne = -1n;
        \\globalThis.jsExactMin = -9223372036854775808n;
        \\globalThis.jsExactU64Max = 18446744073709551615n;
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, js.ptr, js.len, false));

    var out_i: i64 = 0;
    var out_u: u64 = 0;

    // > i64.max (fits in u64, rejected by i64)
    const gt_i64_max = c_api.zrun_get_global(engine, "jsGtI64Max", 10);
    try testing.expect(c_api.zrun_val_is_bigint(gt_i64_max));
    try testing.expect(!c_api.zrun_bigint_as_i64(gt_i64_max, &out_i));
    try testing.expect(c_api.zrun_bigint_as_u64(gt_i64_max, &out_u));
    try testing.expectEqual(@as(u64, 9223372036854775808), out_u);

    // < i64.min (rejected by both i64 and u64)
    const lt_i64_min = c_api.zrun_get_global(engine, "jsLtI64Min", 10);
    try testing.expect(c_api.zrun_val_is_bigint(lt_i64_min));
    try testing.expect(!c_api.zrun_bigint_as_i64(lt_i64_min, &out_i));
    try testing.expect(!c_api.zrun_bigint_as_u64(lt_i64_min, &out_u));

    // > u64.max (rejected by both i64 and u64)
    const gt_u64_max = c_api.zrun_get_global(engine, "jsGtU64Max", 10);
    try testing.expect(c_api.zrun_val_is_bigint(gt_u64_max));
    try testing.expect(!c_api.zrun_bigint_as_i64(gt_u64_max, &out_i));
    try testing.expect(!c_api.zrun_bigint_as_u64(gt_u64_max, &out_u));

    // < 0 (accepted by i64, rejected by u64)
    const neg_one = c_api.zrun_get_global(engine, "jsNegOne", 8);
    try testing.expect(c_api.zrun_val_is_bigint(neg_one));
    try testing.expect(c_api.zrun_bigint_as_i64(neg_one, &out_i));
    try testing.expectEqual(@as(i64, -1), out_i);
    try testing.expect(!c_api.zrun_bigint_as_u64(neg_one, &out_u));

    // Exact i64.min & u64.max computed in JS
    const exact_min = c_api.zrun_get_global(engine, "jsExactMin", 10);
    try testing.expect(c_api.zrun_bigint_as_i64(exact_min, &out_i));
    try testing.expectEqual(min_i64, out_i);

    const exact_umax = c_api.zrun_get_global(engine, "jsExactU64Max", 13);
    try testing.expect(c_api.zrun_bigint_as_u64(exact_umax, &out_u));
    try testing.expectEqual(max_u64, out_u);
}

test "Plugin C-ABI v1: BigInt 64-bit OOM safety across all 3 alloc points (0, 1, 2)" {
    const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    const real_alloc = engine.interp.gc_allocator;
    const real_registry = engine.interp.gc_registry;
    defer {
        engine.interp.gc_allocator = real_alloc;
        engine.interp.gc_registry = real_registry;
        engine.pending_throw = false;
    }

    // fail_index 0: Managed limbs alloc
    // fail_index 1: Rc(ZBigInt).create inside JSValue.newBigIntFromValue
    // fail_index 2: gc_registry.put inside Interpreter.gcTrack (empty registry forces alloc)
    for ([_]usize{ 0, 1, 2 }) |fail_idx| {
        // Test zrun_new_bigint_i64 OOM
        {
            var failing = std.testing.FailingAllocator.init(real_alloc, .{ .fail_index = fail_idx });
            engine.interp.gc_allocator = failing.allocator();
            engine.interp.gc_registry = .empty;
            engine.pending_throw = false;

            const v = c_api.zrun_new_bigint_i64(engine, std.math.minInt(i64));
            engine.interp.gc_registry.deinit(failing.allocator());

            try testing.expect(failing.has_induced_failure);
            try testing.expect(c_api.zrun_val_is_undefined(v));
            try testing.expect(engine.pending_throw);
            try testing.expectEqual(failing.allocated_bytes, failing.freed_bytes);
        }

        // Test zrun_new_bigint_u64 OOM
        {
            var failing = std.testing.FailingAllocator.init(real_alloc, .{ .fail_index = fail_idx });
            engine.interp.gc_allocator = failing.allocator();
            engine.interp.gc_registry = .empty;
            engine.pending_throw = false;

            const v = c_api.zrun_new_bigint_u64(engine, std.math.maxInt(u64));
            engine.interp.gc_registry.deinit(failing.allocator());

            try testing.expect(failing.has_induced_failure);
            try testing.expect(c_api.zrun_val_is_undefined(v));
            try testing.expect(engine.pending_throw);
            try testing.expectEqual(failing.allocated_bytes, failing.freed_bytes);
        }
    }
}

const IterState = struct {
    idx: usize = 0,
    items: [3]f64 = .{ 10, 20, 30 },
};

fn iterNextFn(
    engine: *c_api.ZRunEngine,
    user_ctx: ?*anyopaque,
    _: c_api.ZRunValue,
    _: [*]const c_api.ZRunValue,
    _: usize,
) callconv(.c) c_api.ZRunValue {
    const st: *IterState = @ptrCast(@alignCast(user_ctx.?));
    const res = c_api.zrun_new_object(engine);
    if (st.idx < st.items.len) {
        const val = st.items[st.idx];
        st.idx += 1;
        _ = c_api.zrun_set_prop(engine, res, "value", 5, c_api.zrun_val_number(val));
        _ = c_api.zrun_set_prop(engine, res, "done", 4, c_api.zrun_val_bool(false));
    } else {
        _ = c_api.zrun_set_prop(engine, res, "value", 5, c_api.zrun_val_undefined());
        _ = c_api.zrun_set_prop(engine, res, "done", 4, c_api.zrun_val_bool(true));
    }
    return res;
}

fn makeIteratorFn(
    engine: *c_api.ZRunEngine,
    user_ctx: ?*anyopaque,
    _: c_api.ZRunValue,
    _: [*]const c_api.ZRunValue,
    _: usize,
) callconv(.c) c_api.ZRunValue {
    const st: *IterState = @ptrCast(@alignCast(user_ctx.?));
    st.idx = 0;
    const it = c_api.zrun_new_object(engine);
    const next_fn = c_api.zrun_new_function(engine, "next", 4, 0, iterNextFn, user_ctx);
    _ = c_api.zrun_set_prop(engine, it, "next", 4, next_fn);
    return it;
}

fn disposeFn(
    _: *c_api.ZRunEngine,
    user_ctx: ?*anyopaque,
    _: c_api.ZRunValue,
    _: [*]const c_api.ZRunValue,
    _: usize,
) callconv(.c) c_api.ZRunValue {
    const counter: *usize = @ptrCast(@alignCast(user_ctx.?));
    counter.* += 1;
    return c_api.zrun_val_undefined();
}

fn customCtorFn(
    _: *c_api.ZRunEngine,
    _: ?*anyopaque,
    this_val: c_api.ZRunValue,
    _: [*]const c_api.ZRunValue,
    _: usize,
) callconv(.c) c_api.ZRunValue {
    return this_val;
}

fn hasInstanceFn(
    engine: *c_api.ZRunEngine,
    _: ?*anyopaque,
    _: c_api.ZRunValue,
    args: [*]const c_api.ZRunValue,
    argc: usize,
) callconv(.c) c_api.ZRunValue {
    if (argc < 1 or !c_api.zrun_val_is_object(args[0])) return c_api.zrun_val_bool(false);
    const magic = c_api.zrun_get_prop(engine, args[0], "magic", 5);
    return c_api.zrun_val_bool(c_api.zrun_val_is_number(magic) and c_api.zrun_val_as_number(magic) == 42.0);
}

test "Plugin C-ABI v1: Well-Known Symbols iterator, dispose, toStringTag, and hasInstance" {
    const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    // 1. Symbol.iterator -> for..of
    var iter_state: IterState = .{};
    const iterable = c_api.zrun_new_object(engine);
    const iter_fn = c_api.zrun_new_function(engine, "[Symbol.iterator]", 17, 0, makeIteratorFn, &iter_state);
    try testing.expect(c_api.zrun_set_well_known_symbol(engine, iterable, c_api.ZRUN_SYM_ITERATOR, iter_fn));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "wkIterable", 10, iterable));

    // 2. Symbol.dispose -> using
    var disposed_count: usize = 0;
    const disposable = c_api.zrun_new_object(engine);
    const disp_fn = c_api.zrun_new_function(engine, "[Symbol.dispose]", 16, 0, disposeFn, &disposed_count);
    try testing.expect(c_api.zrun_set_well_known_symbol(engine, disposable, c_api.ZRUN_SYM_DISPOSE, disp_fn));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "wkDisposable", 12, disposable));

    // 3. Symbol.toStringTag -> Object.prototype.toString.call + descriptor check
    const tagged = c_api.zrun_new_object(engine);
    const tag_str = c_api.zrun_new_string(engine, "CustomPluginObj", 15);
    try testing.expect(c_api.zrun_set_well_known_symbol(engine, tagged, c_api.ZRUN_SYM_TO_STRING_TAG, tag_str));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "wkTagged", 8, tagged));

    // 4. Symbol.hasInstance on a .function / constructor -> instanceof
    const ctor = c_api.zrun_new_constructor(engine, "CustomCtor", 10, 0, customCtorFn, null);
    const hi_fn = c_api.zrun_new_function(engine, "[Symbol.hasInstance]", 20, 1, hasInstanceFn, null);
    try testing.expect(c_api.zrun_set_well_known_symbol(engine, ctor, c_api.ZRUN_SYM_HAS_INSTANCE, hi_fn));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "CustomCtor", 10, ctor));

    const js =
        \\let sum = 0;
        \\for (const x of wkIterable) sum += x;
        \\if (sum !== 60) throw new Error("bad iterator sum: " + sum);
        \\const idesc = Object.getOwnPropertyDescriptor(wkIterable, Symbol.iterator);
        \\if (!idesc || idesc.writable !== true || idesc.enumerable !== false || idesc.configurable !== true) {
        \\  throw new Error("bad iterator descriptor");
        \\}
        \\{
        \\  using r = wkDisposable;
        \\  if (r !== wkDisposable) throw new Error("bad using binding");
        \\}
        \\const tag = Object.prototype.toString.call(wkTagged);
        \\if (tag !== "[object CustomPluginObj]") throw new Error("bad toStringTag: " + tag);
        \\const tdesc = Object.getOwnPropertyDescriptor(wkTagged, Symbol.toStringTag);
        \\if (!tdesc || tdesc.writable !== false || tdesc.enumerable !== false || tdesc.configurable !== true) {
        \\  throw new Error("bad toStringTag descriptor");
        \\}
        \\if (!({ magic: 42 } instanceof CustomCtor)) throw new Error("expected instanceof true");
        \\if ({ magic: 0 } instanceof CustomCtor) throw new Error("expected instanceof false");
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, js.ptr, js.len, false));
    try testing.expectEqual(@as(usize, 1), disposed_count);
}

test "Plugin C-ABI v1: Well-Known Symbols overwrite (0 leaks), invalid inputs, Symbol = null immunity, and SDK wrappers" {
    const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    // Repeated overwrite with heap values (0 leaks) + self-overwrite
    const obj = c_api.zrun_new_object(engine);
    const s1 = c_api.zrun_new_string(engine, "FirstTag", 8);
    const s2 = c_api.zrun_new_string(engine, "SecondTag", 9);
    const s3 = c_api.zrun_new_string(engine, "FinalTag", 8);
    try testing.expect(c_api.zrun_set_well_known_symbol(engine, obj, c_api.ZRUN_SYM_TO_STRING_TAG, s1));
    try testing.expect(c_api.zrun_set_well_known_symbol(engine, obj, c_api.ZRUN_SYM_TO_STRING_TAG, s2));
    try testing.expect(c_api.zrun_set_well_known_symbol(engine, obj, c_api.ZRUN_SYM_TO_STRING_TAG, s3));
    try testing.expect(c_api.zrun_set_well_known_symbol(engine, obj, c_api.ZRUN_SYM_TO_STRING_TAG, s3));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "wkOverwritten", 13, obj));

    // Invalid sym_id and non-object/non-function targets -> false
    try testing.expect(!c_api.zrun_set_well_known_symbol(engine, obj, 15, s1));
    try testing.expect(!c_api.zrun_set_well_known_symbol(engine, obj, 255, s1));

    const invalid_targets = [_]c_api.ZRunValue{
        c_api.zrun_val_undefined(),
        c_api.zrun_val_null(),
        c_api.zrun_val_bool(true),
        c_api.zrun_val_number(7.0),
        c_api.zrun_new_string(engine, "str", 3),
        c_api.zrun_new_array(engine),
    };
    for (invalid_targets) |bad_target| {
        try testing.expect(!c_api.zrun_set_well_known_symbol(engine, bad_target, c_api.ZRUN_SYM_TO_STRING_TAG, s1));
    }

    // Null well-known symbol slot -> false
    {
        const saved = engine.interp.well_known_symbols[c_api.ZRUN_SYM_SPECIES];
        engine.interp.well_known_symbols[c_api.ZRUN_SYM_SPECIES] = null;
        defer engine.interp.well_known_symbols[c_api.ZRUN_SYM_SPECIES] = saved;
        try testing.expect(!c_api.zrun_set_well_known_symbol(engine, obj, c_api.ZRUN_SYM_SPECIES, s1));
    }

    // Non-configurable existing property -> false without pending_throw and without leaking new value
    const locked = c_api.zrun_new_object(engine);
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "wkLocked", 8, locked));
    const lock_js =
        \\if (Object.prototype.toString.call(wkOverwritten) !== "[object FinalTag]") {
        \\  throw new Error("wrong overwritten tag");
        \\}
        \\Object.defineProperty(wkLocked, Symbol.toStringTag, { value: "Locked", configurable: false });
        \\globalThis.Symbol = null;
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, lock_js.ptr, lock_js.len, false));

    engine.pending_throw = false;
    const rejected_str = c_api.zrun_new_string(engine, "ShouldNotLeak", 13);
    try testing.expect(!c_api.zrun_set_well_known_symbol(engine, locked, c_api.ZRUN_SYM_TO_STRING_TAG, rejected_str));
    try testing.expect(!engine.pending_throw);

    // Immunity after `globalThis.Symbol = null` + idiomatic `sdk/zrun_sdk.zig` wrapper
    const sdk_engine: *sdk.Engine = @ptrCast(engine);
    const immune_obj = sdk_engine.newObject();
    try sdk_engine.setWellKnownSymbol(immune_obj, .to_string_tag, sdk_engine.newString("ImmuneTag"));
    try testing.expectError(
        error.SymbolFailed,
        sdk_engine.setWellKnownSymbol(sdk.Value.fromNumber(1.0), .to_string_tag, sdk_engine.newString("Bad")),
    );

    var iter_state: IterState = .{};
    const immune_iter = c_api.zrun_new_object(engine);
    const iter_fn = c_api.zrun_new_function(engine, "[Symbol.iterator]", 17, 0, makeIteratorFn, &iter_state);
    try sdk_engine.setWellKnownSymbol(.{ .bits = immune_iter }, .iterator, .{ .bits = iter_fn });
    try sdk_engine.defineGlobal("wkImmune", immune_obj);
    try sdk_engine.defineGlobal("wkImmuneIter", .{ .bits = immune_iter });

    const verify_js =
        \\if (globalThis.Symbol !== null) throw new Error("Symbol was not nulled");
        \\if (Object.prototype.toString.call(wkImmune) !== "[object ImmuneTag]") {
        \\  throw new Error("toStringTag broken after Symbol = null");
        \\}
        \\let s = 0;
        \\for (const v of wkImmuneIter) s += v;
        \\if (s !== 60) throw new Error("iterator broken after Symbol = null");
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, verify_js.ptr, verify_js.len, false));
}

test "Plugin C-ABI v1: Well-Known Symbols OOM safety across functionStatics, encodeKey, and defineProperty" {
    // Pass 1: fresh .function (statics == null) with ZRUN_SYM_ITERATOR (already in symbol_keys)
    //   fail_index 0: functionStatics -> Rc(ZObject).create
    //   fail_index 1: encodeKey -> allocPrint
    //   fail_index 2: bag.defineProperty -> properties.getOrPut
    //   fail_index 3: bag.defineProperty -> allocator.dupe(u8, key)
    for ([_]usize{ 0, 1, 2, 3 }) |fail_idx| {
        var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = fail_idx });
        const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
        defer c_api.zrun_destroy(engine);
        try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, "", 0, false));

        const ctor = c_api.zrun_new_constructor(engine, "OomCtor", 7, 0, customCtorFn, null);
        const val = c_api.zrun_new_string(engine, "oom-payload", 11);

        const real_alloc = engine.interp.gc_allocator;
        engine.interp.gc_allocator = failing.allocator();
        defer engine.interp.gc_allocator = real_alloc;
        engine.pending_throw = false;

        const ok = c_api.zrun_set_well_known_symbol(engine, ctor, c_api.ZRUN_SYM_ITERATOR, val);
        try testing.expect(failing.has_induced_failure);
        try testing.expect(!ok);
        try testing.expect(engine.pending_throw);
    }

    // Pass 2: gcTrack OOM inside functionStatics (empty gc_registry forces allocation at fail_index 1)
    {
        const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
        defer c_api.zrun_destroy(engine);
        try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, "", 0, false));

        const ctor = c_api.zrun_new_constructor(engine, "OomTrackCtor", 12, 0, customCtorFn, null);
        const val = c_api.zrun_new_string(engine, "oom-track", 9);

        const real_alloc = engine.interp.gc_allocator;
        const real_registry = engine.interp.gc_registry;
        defer {
            engine.interp.gc_allocator = real_alloc;
            engine.interp.gc_registry = real_registry;
            engine.pending_throw = false;
        }

        var failing = std.testing.FailingAllocator.init(real_alloc, .{ .fail_index = 1 });
        engine.interp.gc_allocator = failing.allocator();
        engine.interp.gc_registry = .empty;
        engine.pending_throw = false;

        const ok = c_api.zrun_set_well_known_symbol(engine, ctor, c_api.ZRUN_SYM_ITERATOR, val);
        engine.interp.gc_registry.deinit(failing.allocator());

        try testing.expect(failing.has_induced_failure);
        try testing.expect(!ok);
        try testing.expect(engine.pending_throw);
        try testing.expectEqual(failing.allocated_bytes, failing.freed_bytes);
    }
}

test "Plugin C-ABI v1: External handles freelist recycling, anti-ABA, wraparound, Object.create, and Object.freeze" {
    const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    const tag: u32 = 0x53514C33;
    finalized_count = 0;

    // 1. Freelist recycling: 128 create/free cycles reuse slot 0 without linear growth
    var dummy: u64 = 1;
    for (0..128) |_| {
        const h = c_api.zrun_new_external(engine, &dummy, tag, testFinalizer);
        try testing.expectEqual(@as(?*anyopaque, &dummy), c_api.zrun_get_external(engine, h, tag));
        c_api.zrun_free_external(engine, h, tag);
    }
    try testing.expectEqual(@as(usize, 1), engine.externals.items.len);
    try testing.expectEqual(@as(usize, 1), engine.free_externals.items.len);
    try testing.expectEqual(@as(usize, 128), finalized_count);

    // 2. Anti-ABA: ext_old freed -> ext_new recycles same slot & tag -> ext_old cannot read or free ext_new
    var dummy_old: u64 = 0xAAAA;
    var dummy_new: u64 = 0xBBBB;
    const ext_old = c_api.zrun_new_external(engine, &dummy_old, tag, testFinalizer);
    c_api.zrun_free_external(engine, ext_old, tag);
    try testing.expectEqual(@as(usize, 129), finalized_count);

    const ext_new = c_api.zrun_new_external(engine, &dummy_new, tag, testFinalizer);
    try testing.expectEqual(@as(usize, 1), engine.externals.items.len);
    try testing.expectEqual(@as(?*anyopaque, null), c_api.zrun_get_external(engine, ext_old, tag));
    c_api.zrun_free_external(engine, ext_old, tag); // must be a no-op
    try testing.expectEqual(@as(usize, 129), finalized_count);
    try testing.expectEqual(@as(?*anyopaque, &dummy_new), c_api.zrun_get_external(engine, ext_new, tag));

    // 3. Verify SDK wrappers + Object.create spoofing + Object.freeze
    const sdk_engine: *sdk.Engine = @ptrCast(engine);
    var dummy_sdk: u64 = 0xCCCC;
    const real_h = sdk_engine.newExternal(&dummy_sdk, tag, testFinalizer);
    try testing.expectEqual(@as(?*anyopaque, &dummy_sdk), sdk_engine.getExternal(real_h, tag));
    try sdk_engine.defineGlobal("extReal", real_h);

    const js =
        \\globalThis.extSpoof = Object.create(extReal);
        \\Object.freeze(extReal);
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, js.ptr, js.len, false));

    const spoof = c_api.zrun_get_global(engine, "extSpoof", 8);
    try testing.expectEqual(@as(?*anyopaque, null), c_api.zrun_get_external(engine, spoof, tag));
    const count_before = finalized_count;
    c_api.zrun_free_external(engine, spoof, tag); // must NOT free extReal
    try testing.expectEqual(count_before, finalized_count);
    try testing.expectEqual(@as(?*anyopaque, &dummy_sdk), sdk_engine.getExternal(real_h, tag));

    // Frozen real_h must still free cleanly and invalidate ext_gen_slot
    sdk_engine.freeExternal(real_h, tag);
    try testing.expectEqual(count_before + 1, finalized_count);
    try testing.expectEqual(@as(?*anyopaque, null), sdk_engine.getExternal(real_h, tag));
    sdk_engine.freeExternal(real_h, tag); // idempotent
    try testing.expectEqual(count_before + 1, finalized_count);
}

const ReentrantCtx = struct {
    engine: *c_api.ZRunEngine,
    handle: c_api.ZRunValue,
    tag: u32,
    dummy_new: u64 = 0x5555,
    new_handle: c_api.ZRunValue = 0,
    calls: usize = 0,
    saw_null_get: bool = false,
};

fn reentrantFinalizer(ptr: ?*anyopaque) callconv(.c) void {
    const ctx: *ReentrantCtx = @ptrCast(@alignCast(ptr orelse return));
    ctx.calls += 1;
    // 1. Handle must already appear freed
    ctx.saw_null_get = c_api.zrun_get_external(ctx.engine, ctx.handle, ctx.tag) == null;
    // 2. Reentrant free of same handle must be a no-op (no recursion / double-free)
    c_api.zrun_free_external(ctx.engine, ctx.handle, ctx.tag);
    // 3. Creating a new handle inside the finalizer must recycle slot 0 safely
    ctx.new_handle = c_api.zrun_new_external(ctx.engine, &ctx.dummy_new, ctx.tag, null);
}

test "Plugin C-ABI v1: External handles reentrancy-safe finalizer and generation wraparound" {
    const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    const tag: u32 = 0x5245454E;
    var ctx: ReentrantCtx = .{
        .engine = engine,
        .handle = 0,
        .tag = tag,
    };
    ctx.handle = c_api.zrun_new_external(engine, &ctx, tag, reentrantFinalizer);
    try testing.expectEqual(@as(usize, 1), engine.externals.items.len);

    // Pre-seed generation wraparound on slot 0 to maxInt(u32) -> after free, gen must become 1 (never 0)
    // First test normal reentrancy:
    c_api.zrun_free_external(engine, ctx.handle, tag);
    try testing.expectEqual(@as(usize, 1), ctx.calls);
    try testing.expect(ctx.saw_null_get);
    try testing.expectEqual(@as(usize, 1), engine.externals.items.len); // recycled slot 0!
    try testing.expectEqual(@as(?*anyopaque, null), c_api.zrun_get_external(engine, ctx.handle, tag));
    try testing.expectEqual(@as(?*anyopaque, &ctx.dummy_new), c_api.zrun_get_external(engine, ctx.new_handle, tag));

    // Generation wraparound check: recycle slot 0 after bumping its gen to maxInt(u32)
    c_api.zrun_free_external(engine, ctx.new_handle, tag);
    try testing.expectEqual(@as(usize, 1), engine.free_externals.items.len);
    engine.externals.items[0].gen = std.math.maxInt(u32);
    var dummy_wrap: u64 = 0x7777;
    const h_wrap = c_api.zrun_new_external(engine, &dummy_wrap, tag, null);
    try testing.expectEqual(@as(?*anyopaque, &dummy_wrap), c_api.zrun_get_external(engine, h_wrap, tag));
    c_api.zrun_free_external(engine, h_wrap, tag);
    // maxInt(u32) +%= 1 wrapped to 0 -> must have skipped 0 to 1
    try testing.expectEqual(@as(u32, 1), engine.externals.items[0].gen);
}

test "Plugin C-ABI v1: External handles OOM atomicity in zrun_new_external (0 leaks, finalizer never runs)" {
    const tag: u32 = 0x4F4F4D31;

    // Case 1: OOM in engine.gpa (externals.ensureUnusedCapacity)
    {
        finalized_count = 0;
        var dummy: u64 = 1;
        const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
        defer c_api.zrun_destroy(engine);

        var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = 0 });
        const orig_gpa = engine.gpa;
        engine.gpa = failing.allocator();
        engine.pending_throw = false;

        const v = c_api.zrun_new_external(engine, &dummy, tag, testFinalizer);
        engine.gpa = orig_gpa;

        try testing.expect(failing.has_induced_failure);
        try testing.expect(c_api.zrun_val_is_undefined(v));
        try testing.expect(engine.pending_throw);
        try testing.expectEqual(@as(usize, 0), engine.externals.items.len);
    }
    try testing.expectEqual(@as(usize, 0), finalized_count);

    // Case 2: OOM in gcNewObject (fail_index 0) and setBorrowedKey (fail_index 1) on new slot
    for ([_]usize{ 0, 1 }) |fail_idx| {
        finalized_count = 0;
        var dummy: u64 = 2;
        {
            var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = fail_idx });
            const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
            defer c_api.zrun_destroy(engine);

            const real_alloc = engine.interp.gc_allocator;
            engine.interp.gc_allocator = failing.allocator();
            defer engine.interp.gc_allocator = real_alloc;
            engine.pending_throw = false;

            const v = c_api.zrun_new_external(engine, &dummy, tag, testFinalizer);
            try testing.expect(failing.has_induced_failure);
            try testing.expect(c_api.zrun_val_is_undefined(v));
            try testing.expect(engine.pending_throw);
            try testing.expectEqual(@as(usize, 0), engine.externals.items.len);
        }
        // Finalizer must NEVER run on zrun_destroy after OOM
        try testing.expectEqual(@as(usize, 0), finalized_count);
    }

    // Case 3: OOM in gcNewObject (fail_index 0) and setBorrowedKey (fail_index 1) on recycled slot
    for ([_]usize{ 0, 1 }) |fail_idx| {
        finalized_count = 0;
        var dummy_a: u64 = 3;
        var dummy_b: u64 = 4;
        {
            var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = fail_idx });
            const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
            defer c_api.zrun_destroy(engine);

            const first = c_api.zrun_new_external(engine, &dummy_a, tag, testFinalizer);
            c_api.zrun_free_external(engine, first, tag);
            try testing.expectEqual(@as(usize, 1), finalized_count);
            try testing.expectEqual(@as(usize, 1), engine.free_externals.items.len);

            const real_alloc = engine.interp.gc_allocator;
            engine.interp.gc_allocator = failing.allocator();
            defer engine.interp.gc_allocator = real_alloc;
            engine.pending_throw = false;

            const v = c_api.zrun_new_external(engine, &dummy_b, tag, testFinalizer);
            try testing.expect(failing.has_induced_failure);
            try testing.expect(c_api.zrun_val_is_undefined(v));
            try testing.expect(engine.pending_throw);
            // Recycled slot must NOT be lost on OOM, and entry remains empty
            try testing.expectEqual(@as(usize, 1), engine.free_externals.items.len);
            try testing.expectEqual(@as(?*anyopaque, null), engine.externals.items[0].ptr);
        }
        // Only `first` was finalized; failed `dummy_b` finalizer must NEVER run on zrun_destroy
        try testing.expectEqual(@as(usize, 1), finalized_count);
    }

    // Case 4: OOM in gcTrack inside gcNewObject (empty gc_registry forces alloc at fail_index 1)
    {
        finalized_count = 0;
        var dummy: u64 = 5;
        {
            const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
            defer c_api.zrun_destroy(engine);

            const real_alloc = engine.interp.gc_allocator;
            const real_registry = engine.interp.gc_registry;
            defer {
                engine.interp.gc_allocator = real_alloc;
                engine.interp.gc_registry = real_registry;
                engine.pending_throw = false;
            }

            var failing = std.testing.FailingAllocator.init(real_alloc, .{ .fail_index = 1 });
            engine.interp.gc_allocator = failing.allocator();
            engine.interp.gc_registry = .empty;
            engine.pending_throw = false;

            const v = c_api.zrun_new_external(engine, &dummy, tag, testFinalizer);
            engine.interp.gc_registry.deinit(failing.allocator());

            try testing.expect(failing.has_induced_failure);
            try testing.expect(c_api.zrun_val_is_undefined(v));
            try testing.expect(engine.pending_throw);
            try testing.expectEqual(@as(usize, 0), engine.externals.items.len);
            try testing.expectEqual(failing.allocated_bytes, failing.freed_bytes);
        }
        try testing.expectEqual(@as(usize, 0), finalized_count);
    }
}

test "Plugin C-ABI v1: zrun_set_prop overwrite (0 leaks) and zrun_to_string repeated calls (0 leaks)" {
    const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, "", 0, false));

    const obj = c_api.zrun_new_object(engine);
    const arena_before_set = engine.interp.arena_state.queryCapacity();

    // 500 repeated overwrites with fresh heap strings & sub-objects: 0 arena growth, 0 Rc leaks
    var last_str: c_api.ZRunValue = c_api.zrun_val_undefined();
    for (0..500) |i| {
        var buf: [32]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "val-{d}", .{i}) catch unreachable;
        const sv = c_api.zrun_new_string(engine, s.ptr, s.len);
        try testing.expectEqual(@as(c_int, 0), c_api.zrun_set_prop(engine, obj, "k", 1, sv));
        last_str = sv;

        const child = c_api.zrun_new_object(engine);
        try testing.expectEqual(@as(c_int, 0), c_api.zrun_set_prop(engine, child, "n", 1, c_api.zrun_val_number(@floatFromInt(i))));
        try testing.expectEqual(@as(c_int, 0), c_api.zrun_set_prop(engine, obj, "child", 5, child));
    }
    // Self-overwrite with exact same value must keep refcount balanced
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_set_prop(engine, obj, "k", 1, last_str));
    try testing.expectEqual(arena_before_set, engine.interp.arena_state.queryCapacity());

    // Frozen object error must release retained value without leaking
    const frozen = c_api.zrun_new_object(engine);
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "b4Obj", 5, obj));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "b4Frozen", 8, frozen));
    const check_js =
        \\if (b4Obj.k !== "val-499") throw new Error("bad k: " + b4Obj.k);
        \\if (b4Obj.child.n !== 499) throw new Error("bad child.n");
        \\Object.freeze(b4Frozen);
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, check_js.ptr, check_js.len, false));

    const rejected = c_api.zrun_new_string(engine, "cannot-set", 10);
    try testing.expectEqual(@as(c_int, 1), c_api.zrun_set_prop(engine, frozen, "x", 1, rejected));

    // Repeated zrun_to_string calls across all value kinds: 0 arena growth, 0 leaks
    const arena_before_str = engine.interp.arena_state.queryCapacity();
    const bi = c_api.zrun_new_bigint_i64(engine, -9876543210);
    for (0..200) |i| {
        const s_num = c_api.zrun_to_string(engine, c_api.zrun_val_number(@floatFromInt(i)));
        const s_bool = c_api.zrun_to_string(engine, c_api.zrun_val_bool(i % 2 == 0));
        const s_null = c_api.zrun_to_string(engine, c_api.zrun_val_null());
        const s_undef = c_api.zrun_to_string(engine, c_api.zrun_val_undefined());
        const s_bi = c_api.zrun_to_string(engine, bi);
        const s_obj = c_api.zrun_to_string(engine, obj);
        try testing.expect(c_api.zrun_val_is_string(s_num));
        try testing.expect(c_api.zrun_val_is_string(s_bool));
        try testing.expect(c_api.zrun_val_is_string(s_null));
        try testing.expect(c_api.zrun_val_is_string(s_undef));
        try testing.expect(c_api.zrun_val_is_string(s_bi));
        try testing.expect(c_api.zrun_val_is_string(s_obj));
        if (i == 0) {
            var len: usize = 0;
            const p_bi = c_api.zrun_string_slice(s_bi, &len).?;
            try testing.expectEqualStrings("-9876543210", p_bi[0..len]);
            const p_obj = c_api.zrun_string_slice(s_obj, &len).?;
            try testing.expectEqualStrings("[object Object]", p_obj[0..len]);
        }
    }
    try testing.expectEqual(arena_before_str, engine.interp.arena_state.queryCapacity());
}

test "Plugin C-ABI v1: zrun_new_object_with_props count==0, N props, duplicates, null ptrs, and SDK wrappers" {
    const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    // 1. count == 0 (even with null pointers) -> valid empty object
    const empty_obj = c_api.zrun_new_object_with_props(engine, null, null, null, 0);
    try testing.expect(c_api.zrun_val_is_object(empty_obj));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "b4Empty", 7, empty_obj));

    // 2. Null pointers with count > 0 -> pending_throw = true, UNDEFINED
    const k_one = [_][*]const u8{"a"};
    const l_one = [_]usize{1};
    const v_one = [_]c_api.ZRunValue{c_api.zrun_val_number(1)};

    engine.pending_throw = false;
    try testing.expect(c_api.zrun_val_is_undefined(c_api.zrun_new_object_with_props(engine, null, &l_one, &v_one, 1)));
    try testing.expect(engine.pending_throw);

    engine.pending_throw = false;
    try testing.expect(c_api.zrun_val_is_undefined(c_api.zrun_new_object_with_props(engine, &k_one, null, &v_one, 1)));
    try testing.expect(engine.pending_throw);

    engine.pending_throw = false;
    try testing.expect(c_api.zrun_val_is_undefined(c_api.zrun_new_object_with_props(engine, &k_one, &l_one, null, 1)));
    try testing.expect(engine.pending_throw);
    engine.pending_throw = false;

    // 3. Batch N props verified in JS
    const sub = c_api.zrun_new_object(engine);
    _ = c_api.zrun_set_prop(engine, sub, "ok", 2, c_api.zrun_val_bool(true));
    const keys_n = [_][*]const u8{ "id", "name", "active", "big", "meta" };
    const lens_n = [_]usize{ 2, 4, 6, 3, 4 };
    const vals_n = [_]c_api.ZRunValue{
        c_api.zrun_val_number(42),
        c_api.zrun_new_string(engine, "alice", 5),
        c_api.zrun_val_bool(true),
        c_api.zrun_new_bigint_i64(engine, 9007199254740993),
        sub,
    };
    const batch_obj = c_api.zrun_new_object_with_props(engine, &keys_n, &lens_n, &vals_n, keys_n.len);
    try testing.expect(c_api.zrun_val_is_object(batch_obj));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "b4Batch", 7, batch_obj));

    // 4. Duplicate keys with heap values (SELECT a, b, a, a FROM t): last value wins, 0 Rc leaks
    const dup_last = c_api.zrun_new_string(engine, "third", 5);
    const keys_dup = [_][*]const u8{ "a", "b", "a", "a" };
    const lens_dup = [_]usize{ 1, 1, 1, 1 };
    const vals_dup = [_]c_api.ZRunValue{
        c_api.zrun_new_string(engine, "first", 5),
        c_api.zrun_new_string(engine, "keep", 4),
        dup_last,
        dup_last, // self-overwrite on duplicate key
    };
    const dup_obj = c_api.zrun_new_object_with_props(engine, &keys_dup, &lens_dup, &vals_dup, keys_dup.len);
    try testing.expect(c_api.zrun_val_is_object(dup_obj));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_global(engine, "b4Dup", 5, dup_obj));

    // 5. SDK wrappers: stack fast-path (<= 32), heap fallback (> 32), and Raw
    const sdk_engine: *sdk.Engine = @ptrCast(engine);
    const sdk_small = try sdk_engine.newObjectWithProps(
        testing.allocator,
        &.{ "x", "y" },
        &.{ sdk.Value.fromNumber(7), sdk_engine.newString("hi") },
    );
    try sdk_engine.defineGlobal("b4SdkSmall", sdk_small);

    var big_keys: [40][]const u8 = undefined;
    var big_key_bufs: [40][8]u8 = undefined;
    var big_vals: [40]sdk.Value = undefined;
    for (0..40) |i| {
        big_keys[i] = std.fmt.bufPrint(&big_key_bufs[i], "k{d}", .{i}) catch unreachable;
        big_vals[i] = sdk.Value.fromNumber(@floatFromInt(i));
    }
    const sdk_large = try sdk_engine.newObjectWithProps(testing.allocator, &big_keys, &big_vals);
    try sdk_engine.defineGlobal("b4SdkLarge", sdk_large);

    const raw_ptrs = [_][*]const u8{ "r0", "r1" };
    const raw_lens = [_]usize{ 2, 2 };
    const raw_vals = [_]sdk.Value{ sdk.Value.fromNumber(100), sdk.Value.fromNumber(200) };
    const sdk_raw = sdk_engine.newObjectWithPropsRaw(&raw_ptrs, &raw_lens, &raw_vals);
    try sdk_engine.defineGlobal("b4SdkRaw", sdk_raw);

    const js =
        \\if (Object.keys(b4Empty).length !== 0) throw new Error("empty not empty");
        \\if (Object.keys(b4Batch).join(",") !== "id,name,active,big,meta") throw new Error("bad keys");
        \\if (b4Batch.id !== 42 || b4Batch.name !== "alice" || b4Batch.active !== true) throw new Error("bad vals");
        \\if (b4Batch.big !== 9007199254740993n || b4Batch.meta.ok !== true) throw new Error("bad big/meta");
        \\if (Object.keys(b4Dup).join(",") !== "a,b") throw new Error("bad dup keys");
        \\if (b4Dup.a !== "third" || b4Dup.b !== "keep") throw new Error("bad dup vals");
        \\if (b4SdkSmall.x !== 7 || b4SdkSmall.y !== "hi") throw new Error("bad sdk small");
        \\if (Object.keys(b4SdkLarge).length !== 40 || b4SdkLarge.k0 !== 0 || b4SdkLarge.k39 !== 39) throw new Error("bad sdk large");
        \\if (b4SdkRaw.r0 !== 100 || b4SdkRaw.r1 !== 200) throw new Error("bad sdk raw");
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, js.ptr, js.len, false));
}

test "Plugin C-ABI v1: zrun_new_object_with_props OOM safety (0 leaks, pending_throw set)" {
    // Pass 1: fail_index 0..1 on gc_allocator covers gcNewObject and ensureTotalCapacity
    // (key interning lives on engine.gpa with 0 per-row key dupes on gc_allocator).
    for ([_]usize{ 0, 1 }) |fail_idx| {
        var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = fail_idx });
        const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
        defer c_api.zrun_destroy(engine);

        const kptrs = [_][*]const u8{ "col0", "col1", "col2" };
        const klens = [_]usize{ 4, 4, 4 };
        const vals = [_]c_api.ZRunValue{
            c_api.zrun_new_string(engine, "v0", 2),
            c_api.zrun_new_string(engine, "v1", 2),
            c_api.zrun_new_string(engine, "v2", 2),
        };

        const real_alloc = engine.interp.gc_allocator;
        engine.interp.gc_allocator = failing.allocator();
        defer engine.interp.gc_allocator = real_alloc;
        engine.pending_throw = false;

        const res = c_api.zrun_new_object_with_props(engine, &kptrs, &klens, &vals, 3);
        try testing.expect(failing.has_induced_failure);
        try testing.expect(c_api.zrun_val_is_undefined(res));
        try testing.expect(engine.pending_throw);
    }

    // Pass 2: gcTrack OOM inside gcNewObject (empty gc_registry forces alloc at fail_index 1)
    {
        const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
        defer c_api.zrun_destroy(engine);

        const kptrs = [_][*]const u8{"col0"};
        const klens = [_]usize{4};
        const vals = [_]c_api.ZRunValue{c_api.zrun_new_string(engine, "v0", 2)};

        const real_alloc = engine.interp.gc_allocator;
        const real_registry = engine.interp.gc_registry;
        defer {
            engine.interp.gc_allocator = real_alloc;
            engine.interp.gc_registry = real_registry;
            engine.pending_throw = false;
        }

        var failing = std.testing.FailingAllocator.init(real_alloc, .{ .fail_index = 1 });
        engine.interp.gc_allocator = failing.allocator();
        engine.interp.gc_registry = .empty;
        engine.pending_throw = false;

        const res = c_api.zrun_new_object_with_props(engine, &kptrs, &klens, &vals, 1);
        engine.interp.gc_registry.deinit(failing.allocator());

        try testing.expect(failing.has_induced_failure);
        try testing.expect(c_api.zrun_val_is_undefined(res));
        try testing.expect(engine.pending_throw);
        try testing.expectEqual(failing.allocated_bytes, failing.freed_bytes);
    }

    // Pass 3: OOM in engine.gpa during internKey (`gpa.dupe` at 0 and `interned_keys.putNoClobber` at 1)
    for ([_]usize{ 0, 1 }) |fail_idx| {
        const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
        defer c_api.zrun_destroy(engine);

        const kptrs = [_][*]const u8{"intern_oom_key"};
        const klens = [_]usize{14};
        const vals = [_]c_api.ZRunValue{c_api.zrun_new_string(engine, "v0", 2)};

        var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = fail_idx });
        const orig_gpa = engine.gpa;
        engine.gpa = failing.allocator();
        engine.pending_throw = false;

        const res = c_api.zrun_new_object_with_props(engine, &kptrs, &klens, &vals, 1);
        engine.gpa = orig_gpa;

        try testing.expect(failing.has_induced_failure);
        try testing.expect(c_api.zrun_val_is_undefined(res));
        try testing.expect(engine.pending_throw);
        try testing.expectEqual(@as(usize, 0), engine.interned_keys.count());
        try testing.expectEqual(failing.allocated_bytes, failing.freed_bytes);
    }
}

const EphemeralCtx = struct {
    tag: u32 = 0x4550484D,
    dummy: u64 = 0x1234,
};

fn makeEphemeralExternalFn(
    engine: *c_api.ZRunEngine,
    user_ctx: ?*anyopaque,
    _: c_api.ZRunValue,
    _: [*]const c_api.ZRunValue,
    _: usize,
) callconv(.c) c_api.ZRunValue {
    const ctx: *EphemeralCtx = @ptrCast(@alignCast(user_ctx.?));
    const h = c_api.zrun_new_external(engine, &ctx.dummy, ctx.tag, testFinalizer);
    const use_fn = c_api.zrun_new_function(engine, "use", 3, 0, useExternalFn, user_ctx);
    _ = c_api.zrun_set_prop(engine, h, "use", 3, use_fn);
    return h;
}

fn useExternalFn(
    engine: *c_api.ZRunEngine,
    user_ctx: ?*anyopaque,
    this_val: c_api.ZRunValue,
    _: [*]const c_api.ZRunValue,
    _: usize,
) callconv(.c) c_api.ZRunValue {
    const ctx: *EphemeralCtx = @ptrCast(@alignCast(user_ctx.?));
    const p = c_api.zrun_get_external(engine, this_val, ctx.tag) orelse {
        return c_api.zrun_throw_type_error(engine, "closed handle", 13);
    };
    const val: *const u64 = @ptrCast(@alignCast(p));
    return c_api.zrun_val_number(@floatFromInt(val.*));
}

fn freeEphemeralExternalFn(
    engine: *c_api.ZRunEngine,
    user_ctx: ?*anyopaque,
    _: c_api.ZRunValue,
    args: [*]const c_api.ZRunValue,
    argc: usize,
) callconv(.c) c_api.ZRunValue {
    const ctx: *EphemeralCtx = @ptrCast(@alignCast(user_ctx.?));
    if (argc >= 1) {
        c_api.zrun_free_external(engine, args[0], ctx.tag);
    }
    return c_api.zrun_val_undefined();
}

test "Plugin C-ABI v1: External handles Nivel B ephemeral JS expression finalizes mid-run via refcount->0" {
    const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    finalized_count = 0;
    var ctx: EphemeralCtx = .{};
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_fn(engine, "makeEphemeral", 13, 0, makeEphemeralExternalFn, &ctx));

    // Simulates `db.prepare("SELECT ...").all()` in a loop without `.finalize()` or `using`.
    const js =
        \\let total = 0;
        \\for (let i = 0; i < 50; i++) {
        \\  total += makeEphemeral().use();
        \\}
        \\if (total !== 50 * 0x1234) throw new Error("bad total: " + total);
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, js.ptr, js.len, false));

    // BEFORE zrun_destroy: all 50 ephemeral handles must already be finalized and recycled!
    try testing.expectEqual(@as(usize, 50), finalized_count);
    try testing.expect(engine.externals.items.len <= 2);
    try testing.expect(engine.free_externals.items.len >= 1);
    try testing.expectEqual(@as(usize, 0), engine.external_by_box.count());
}

test "Plugin C-ABI v1: External handles Nivel B cyclic collectGarbage and explicit free without double-finalization" {
    const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
    defer c_api.zrun_destroy(engine);

    var ctx: EphemeralCtx = .{};
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_fn(engine, "makeEphemeral", 13, 0, makeEphemeralExternalFn, &ctx));
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_define_fn(engine, "freeEphemeral", 13, 1, freeEphemeralExternalFn, &ctx));

    // 1. Cyclic handle stays alive past block exit (refcount > 0), then collectGarbage() finalizes it once
    finalized_count = 0;
    const cyc_js =
        \\{
        \\  let h = makeEphemeral();
        \\  h.self = h;
        \\  h = null;
        \\}
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, cyc_js.ptr, cyc_js.len, false));
    try testing.expectEqual(@as(usize, 0), finalized_count);
    try testing.expectEqual(@as(usize, 1), engine.external_by_box.count());

    engine.interp.collectGarbage();
    try testing.expectEqual(@as(usize, 1), finalized_count);
    try testing.expectEqual(@as(usize, 0), engine.external_by_box.count());
    try testing.expect(engine.free_externals.items.len >= 1);

    // 2. Explicitly freed handle (both acyclic refcount->0 and cyclic collectGarbage) must NOT double-finalize
    finalized_count = 0;
    const explicit_js =
        \\{
        \\  let a = makeEphemeral();
        \\  freeEphemeral(a);
        \\  a = null;
        \\}
        \\{
        \\  let b = makeEphemeral();
        \\  b.self = b;
        \\  freeEphemeral(b);
        \\  b = null;
        \\}
    ;
    try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, explicit_js.ptr, explicit_js.len, false));
    try testing.expectEqual(@as(usize, 2), finalized_count);
    engine.interp.collectGarbage();
    try testing.expectEqual(@as(usize, 2), finalized_count);
    try testing.expectEqual(@as(usize, 0), engine.external_by_box.count());
}

test "Plugin C-ABI v1: External handles Nivel B OOM in external_by_box and callback_externals (0 leaks, finalizer never runs)" {
    const tag: u32 = 0x4E424F4D;

    // 1. OOM in external_by_box.ensureUnusedCapacity with a recycled slot in free_externals
    {
        finalized_count = 0;
        var dummy_a: u64 = 1;
        var dummy_b: u64 = 2;
        {
            const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
            defer c_api.zrun_destroy(engine);

            // Seed one recycled slot, then shrink external_by_box back to empty so next ensureUnusedCapacity MUST allocate
            const h1 = c_api.zrun_new_external(engine, &dummy_a, tag, testFinalizer);
            c_api.zrun_free_external(engine, h1, tag);
            try testing.expectEqual(@as(usize, 1), finalized_count);
            try testing.expectEqual(@as(usize, 1), engine.free_externals.items.len);
            engine.external_by_box.deinit(engine.gpa);
            engine.external_by_box = .empty;

            var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = 0 });
            const orig_gpa = engine.gpa;
            engine.gpa = failing.allocator();
            engine.pending_throw = false;

            const v = c_api.zrun_new_external(engine, &dummy_b, tag, testFinalizer);
            engine.gpa = orig_gpa;

            try testing.expect(failing.has_induced_failure);
            try testing.expect(c_api.zrun_val_is_undefined(v));
            try testing.expect(engine.pending_throw);
            try testing.expectEqual(@as(usize, 1), engine.free_externals.items.len);
            try testing.expectEqual(@as(usize, 0), engine.external_by_box.count());
            try testing.expectEqual(@as(?*anyopaque, null), engine.externals.items[0].ptr);
        }
        try testing.expectEqual(@as(usize, 1), finalized_count);
    }

    // 2. OOM in callback_externals.ensureUnusedCapacity when callback_depth > 0
    {
        finalized_count = 0;
        var dummy_a: u64 = 3;
        var dummy_b: u64 = 4;
        {
            const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
            defer c_api.zrun_destroy(engine);

            // Seed recycled slot & pre-warm external_by_box capacity so ONLY callback_externals needs to allocate
            const h1 = c_api.zrun_new_external(engine, &dummy_a, tag, testFinalizer);
            c_api.zrun_free_external(engine, h1, tag);
            try testing.expectEqual(@as(usize, 1), finalized_count);
            try testing.expectEqual(@as(usize, 1), engine.free_externals.items.len);

            var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = 0 });
            const orig_gpa = engine.gpa;
            engine.gpa = failing.allocator();
            engine.callback_depth = 1;
            engine.pending_throw = false;

            const v = c_api.zrun_new_external(engine, &dummy_b, tag, testFinalizer);
            engine.callback_depth = 0;
            engine.gpa = orig_gpa;

            try testing.expect(failing.has_induced_failure);
            try testing.expect(c_api.zrun_val_is_undefined(v));
            try testing.expect(engine.pending_throw);
            try testing.expectEqual(@as(usize, 1), engine.free_externals.items.len);
            try testing.expectEqual(@as(usize, 0), engine.external_by_box.count());
            try testing.expectEqual(@as(usize, 0), engine.callback_externals.items.len);
            try testing.expectEqual(@as(?*anyopaque, null), engine.externals.items[0].ptr);
        }
        try testing.expectEqual(@as(usize, 1), finalized_count);
    }
}

test "Plugin C-ABI v1: interned keys reuse and zrun_new_array_with_elems (0 leaks + OOM)" {
    // 1. Functional + key interning reuse across 100 rows + SDK wrapper
    {
        const engine = c_api.createWithAllocator(testing.allocator, c_api.ZRUN_FEAT_ALL) orelse return error.InitFailed;
        defer c_api.zrun_destroy(engine);

        const kptrs = [_][*]const u8{ "id", "name", "score" };
        const klens = [_]usize{ 2, 4, 5 };
        for (0..100) |i| {
            const vals = [_]c_api.ZRunValue{
                c_api.zrun_val_number(@floatFromInt(i)),
                c_api.zrun_new_string(engine, "alice", 5),
                c_api.zrun_val_number(9.5),
            };
            const row = c_api.zrun_new_object_with_props(engine, &kptrs, &klens, &vals, 3);
            try testing.expect(c_api.zrun_val_is_object(row));
        }
        // Only 3 keys interned across 100 objects (0 per-row key allocations)
        try testing.expectEqual(@as(usize, 3), engine.interned_keys.count());

        // zrun_new_array_with_elems: count == 0, null ptr with count > 0, batch elements, SDK wrapper
        const empty_arr = c_api.zrun_new_array_with_elems(engine, null, 0);
        try testing.expect(c_api.zrun_val_is_array(empty_arr));
        try testing.expectEqual(@as(usize, 0), c_api.zrun_array_len(empty_arr));

        engine.pending_throw = false;
        const bad_arr = c_api.zrun_new_array_with_elems(engine, null, 2);
        try testing.expect(c_api.zrun_val_is_undefined(bad_arr));
        try testing.expect(engine.pending_throw);
        engine.pending_throw = false;

        const sdk_engine: *sdk.Engine = @ptrCast(engine);
        const elems = [_]sdk.Value{
            sdk.Value.fromNumber(10),
            sdk_engine.newString("hello"),
            sdk.Value.fromBool(true),
            sdk_engine.newBigIntI64(9007199254740993),
        };
        const batch_arr = sdk_engine.newArrayWithElems(&elems);
        try testing.expect(batch_arr.isArray());
        try testing.expectEqual(@as(usize, 4), batch_arr.arrayLen());
        try sdk_engine.defineGlobal("b4Arr", batch_arr);

        const js =
            \\if (!Array.isArray(b4Arr) || b4Arr.length !== 4) throw new Error("bad arr len");
            \\if (b4Arr[0] !== 10 || b4Arr[1] !== "hello" || b4Arr[2] !== true || b4Arr[3] !== 9007199254740993n) {
            \\  throw new Error("bad arr elems");
            \\}
        ;
        try testing.expectEqual(@as(c_int, 0), c_api.zrun_eval(engine, js.ptr, js.len, false));
    }

    // 2. OOM in zrun_new_array_with_elems (gcNewArray at 0, ensureTotalCapacity at 1)
    for ([_]usize{ 0, 1 }) |fail_idx| {
        var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = fail_idx });
        const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
        defer c_api.zrun_destroy(engine);

        const vals = [_]c_api.ZRunValue{
            c_api.zrun_new_string(engine, "a", 1),
            c_api.zrun_new_string(engine, "b", 1),
        };

        const real_alloc = engine.interp.gc_allocator;
        engine.interp.gc_allocator = failing.allocator();
        defer engine.interp.gc_allocator = real_alloc;
        engine.pending_throw = false;

        const res = c_api.zrun_new_array_with_elems(engine, &vals, 2);
        try testing.expect(failing.has_induced_failure);
        try testing.expect(c_api.zrun_val_is_undefined(res));
        try testing.expect(engine.pending_throw);
    }

    // 3. gcTrack OOM inside zrun_new_array_with_elems (empty gc_registry forces alloc at fail_index 1)
    {
        const engine = c_api.createWithAllocator(testing.allocator, 0) orelse return error.InitFailed;
        defer c_api.zrun_destroy(engine);

        const vals = [_]c_api.ZRunValue{c_api.zrun_new_string(engine, "a", 1)};

        const real_alloc = engine.interp.gc_allocator;
        const real_registry = engine.interp.gc_registry;
        defer {
            engine.interp.gc_allocator = real_alloc;
            engine.interp.gc_registry = real_registry;
            engine.pending_throw = false;
        }

        var failing = std.testing.FailingAllocator.init(real_alloc, .{ .fail_index = 1 });
        engine.interp.gc_allocator = failing.allocator();
        engine.interp.gc_registry = .empty;
        engine.pending_throw = false;

        const res = c_api.zrun_new_array_with_elems(engine, &vals, 1);
        engine.interp.gc_registry.deinit(failing.allocator());

        try testing.expect(failing.has_induced_failure);
        try testing.expect(c_api.zrun_val_is_undefined(res));
        try testing.expect(engine.pending_throw);
        try testing.expectEqual(failing.allocated_bytes, failing.freed_bytes);
    }
}
