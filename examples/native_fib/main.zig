//! Native Extension Benchmark & Demo (`zig build example-fib -Doptimize=ReleaseFast`)
//!
//! Demonstrates injecting native Zig functions (`fibZig`, `hello`, `nowMs`)
//! directly into `z-interpreter` via `interp.defineGlobal(...)`, proving:
//! 1. First-class JS return values (`hello("carlos").split(":")` works natively).
//! 2. Near-100% pure Zig speed when calling `fibZig(n)` from JS.
const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const zinterpreter = @import("zinterpreter");
const zvalue = @import("zvalue");
const zrun = @import("zrun");
const Interpreter = zinterpreter.Interpreter;
const JSValue = zvalue.JSValue;

fn fibImpl(n: u64) u64 {
    if (n <= 1) return n;
    return fibImpl(n - 1) + fibImpl(n - 2);
}

fn monotonicNowNs() i128 {
    switch (builtin.os.tag) {
        .linux => {
            var ts: std.os.linux.timespec = undefined;
            _ = std.os.linux.clock_gettime(.MONOTONIC, &ts);
            return @as(i128, ts.sec) * std.time.ns_per_s + @as(i128, ts.nsec);
        },
        else => {
            const posix_c = struct {
                extern "c" fn clock_gettime(clk_id: std.c.clockid_t, tp: *std.c.timespec) c_int;
            };
            var ts: std.c.timespec = undefined;
            _ = posix_c.clock_gettime(.MONOTONIC, &ts);
            return @as(i128, ts.sec) * std.time.ns_per_s + @as(i128, ts.nsec);
        },
    }
}

fn fibNative(ctx: *anyopaque, _: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const v = if (args.len > 0) args[0] else JSValue.UNDEFINED;
    if (!v.isNumber()) return interp.throwError(.type_error, "fibZig(n): n must be a number", .{});
    const f = v.asNumber();
    if (f < 0 or !std.math.isFinite(f)) return interp.throwError(.range_error, "fibZig(n): n must be non-negative", .{});
    const n: u64 = @intFromFloat(f);
    return JSValue.fromNumber(@floatFromInt(fibImpl(n)));
}

fn helloNative(ctx: *anyopaque, allocator: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const v = if (args.len > 0) args[0] else JSValue.UNDEFINED;
    if (!v.isString()) return interp.throwError(.type_error, "hello(name): name must be a string", .{});
    const out = try std.mem.concat(allocator, u8, &.{ "hola:", v.asString().value.data });
    defer allocator.free(out);
    return interp.gcNewString(out);
}

fn nowMsNative(_: *anyopaque, _: Allocator, _: JSValue, _: []const JSValue) anyerror!JSValue {
    const ns = monotonicNowNs();
    return JSValue.fromNumber(@as(f64, @floatFromInt(ns)) / 1_000_000.0);
}

fn medianF64(samples: []f64) f64 {
    std.mem.sort(f64, samples, {}, std.sort.asc(f64));
    return samples[samples.len / 2];
}

fn benchPureZig(stdout: *std.Io.Writer) !void {
    const runs = 7;
    var samples_5x30: [runs]f64 = undefined;
    var samples_35: [runs]f64 = undefined;

    // Warmup
    var w30: u64 = 30;
    std.mem.doNotOptimizeAway(&w30);
    std.mem.doNotOptimizeAway(fibImpl(w30));

    var sum_check: u64 = 0;
    for (0..runs) |r| {
        const t0 = monotonicNowNs();
        var acc: u64 = 0;
        for (0..5) |_| {
            var n: u64 = 30;
            std.mem.doNotOptimizeAway(&n);
            acc += fibImpl(n);
        }
        const t1 = monotonicNowNs();
        std.mem.doNotOptimizeAway(acc);
        sum_check = acc;
        samples_5x30[r] = @as(f64, @floatFromInt(t1 - t0)) / 1_000_000.0;
    }

    var res35: u64 = 0;
    for (0..runs) |r| {
        const t0 = monotonicNowNs();
        var n: u64 = 35;
        std.mem.doNotOptimizeAway(&n);
        const res = fibImpl(n);
        const t1 = monotonicNowNs();
        std.mem.doNotOptimizeAway(res);
        res35 = res;
        samples_35[r] = @as(f64, @floatFromInt(t1 - t0)) / 1_000_000.0;
    }

    try stdout.print("pure-zig           | 5x fib(30): {d:>7.3} ms | fib(35): {d:>7.3} ms | check=({d}, {d})\n", .{
        medianF64(&samples_5x30),
        medianF64(&samples_35),
        sum_check / 5,
        res35,
    });
}

const js_native_bench =
    \\const parts = hello("carlos").split(":");
    \\if (parts.length !== 2 || parts[0] !== "hola" || parts[1] !== "carlos") {
    \\  throw new Error("hello().split() failed");
    \\}
    \\
    \\function median(arr) {
    \\  arr.sort((a, b) => a - b);
    \\  return arr[Math.floor(arr.length / 2)];
    \\}
    \\
    \\// Warmup
    \\fibZig(30);
    \\
    \\const runs = 7;
    \\const s30 = [];
    \\let last30 = 0;
    \\for (let r = 0; r < runs; r++) {
    \\  const t0 = nowMs();
    \\  last30 = fibZig(30) + fibZig(30) + fibZig(30) + fibZig(30) + fibZig(30);
    \\  s30.push(nowMs() - t0);
    \\}
    \\
    \\const s35 = [];
    \\let last35 = 0;
    \\for (let r = 0; r < runs; r++) {
    \\  const t0 = nowMs();
    \\  last35 = fibZig(35);
    \\  s35.push(nowMs() - t0);
    \\}
    \\
    \\const m30 = median(s30).toFixed(3).padStart(7);
    \\const m35 = median(s35).toFixed(3).padStart(7);
    \\console.log(`z-run + fibZig()   | 5x fib(30): ${m30} ms | fib(35): ${m35} ms | check=(${last30 / 5}, ${last35}) | hello.split=${JSON.stringify(parts)}`);
;

pub fn main(init: std.process.Init) !u8 {
    const gpa = init.gpa;
    const io = init.io;

    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writer(io, &stdout_buf);
    const stdout = &stdout_writer.interface;

    // 1. Pure Zig baseline (same binary, same ReleaseFast LLVM codegen)
    try benchPureZig(stdout);
    try stdout.flush();

    // 2. z-interpreter + native Zig globals (`fibZig`, `hello`, `nowMs`)
    var interp = try Interpreter.init(gpa, stdout);
    defer interp.deinit();
    try zrun.install(&interp, io, &.{});

    const arena = interp.arena_state.allocator();
    try interp.defineGlobal("fibZig", try JSValue.newFunction(arena, .{ .ctx = &interp, .name = "fibZig", .arity = 1, .call = fibNative }));
    try interp.defineGlobal("hello", try JSValue.newFunction(arena, .{ .ctx = &interp, .name = "hello", .arity = 1, .call = helloNative }));
    try interp.defineGlobal("nowMs", try JSValue.newFunction(arena, .{ .ctx = &interp, .name = "nowMs", .arity = 0, .call = nowMsNative }));

    const res = try interp.run(js_native_bench);
    defer res.deinit();
    try stdout.flush();
    return 0;
}
