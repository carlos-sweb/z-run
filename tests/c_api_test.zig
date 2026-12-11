const std = @import("std");
const testing = std.testing;
const c_api = @import("c_api");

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
