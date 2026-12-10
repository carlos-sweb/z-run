//! Advanced Native Extension Demo & Benchmark
//! Build: `zig build example-advanced -Doptimize=ReleaseFast`
//! Run:   `bash examples/native_advanced/run.sh`
//!
//! Demonstrates the exact patterns documented on the z-run site:
//! 1. `hello(name)`         -> GC-tracked JS string (`hello("john").split(":")`)
//! 2. `sumSquares(n)`       -> numeric hot path returning a stack NaN-box (0 allocs)
//! 3. `xorChecksum(u8)`     -> zero-copy Uint8Array scan (10 MB buffer)
//! 4. `reverseBytes(u8)`    -> direct read + GC-tracked Uint8Array return
const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const zinterpreter = @import("zinterpreter");
const zvalue = @import("zvalue");
const zrun = @import("zrun");
const Interpreter = zinterpreter.Interpreter;
const JSValue = zvalue.JSValue;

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

fn sumSquaresImpl(n: u64) u64 {
    var sum: u64 = 0;
    var i: u64 = 1;
    while (i <= n) : (i += 1) {
        sum +%= i * i;
    }
    return sum;
}

/// Extracts the byte slice of a Uint8Array after checking detached/bounds state.
fn bytesFromUint8Array(interp: *Interpreter, v: JSValue) anyerror![]const u8 {
    return switch (v.unpack()) {
        .typed_array => |box| blk: {
            const ta = &box.value;
            if (ta.kind != .u8 and ta.kind != .u8_clamped) {
                return interp.throwError(.type_error, "expected Uint8Array", .{});
            }
            const buf = &ta.owner.asArrayBuffer().value;
            if (buf.isDetached()) {
                return interp.throwError(.type_error, "TypedArray buffer is detached", .{});
            }
            if (ta.isOutOfBounds()) {
                return interp.throwError(.type_error, "TypedArray view is out of bounds", .{});
            }
            break :blk buf.bytes[ta.byte_offset..][0..ta.byteLength()];
        },
        else => interp.throwError(.type_error, "expected Uint8Array", .{}),
    };
}

fn helloNative(ctx: *anyopaque, allocator: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const v = if (args.len > 0) args[0] else JSValue.UNDEFINED;
    if (!v.isString()) return interp.throwError(.type_error, "hello(name): expected string", .{});
    const out = try std.fmt.allocPrint(allocator, "hello:{s}", .{v.asString().value.data});
    defer allocator.free(out);
    return interp.gcNewString(out);
}

fn sumSquaresNative(ctx: *anyopaque, _: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const v = if (args.len > 0) args[0] else JSValue.UNDEFINED;
    if (!v.isNumber()) return interp.throwError(.type_error, "sumSquares(n): expected number", .{});
    const f = v.asNumber();
    if (f < 0 or !std.math.isFinite(f) or f > 100_000_000) {
        return interp.throwError(.range_error, "sumSquares(n): n must be in [0, 1e8]", .{});
    }
    return JSValue.fromNumber(@floatFromInt(sumSquaresImpl(@intFromFloat(f))));
}

fn xorChecksumNative(ctx: *anyopaque, _: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const input = try bytesFromUint8Array(interp, if (args.len > 0) args[0] else JSValue.UNDEFINED);
    var acc: u8 = 0;
    for (input) |b| acc ^= b;
    return JSValue.fromNumber(@floatFromInt(acc));
}

/// Writes reversed bytes straight into a GC-tracked ArrayBuffer (zero intermediate copy).
fn reverseBytesNative(ctx: *anyopaque, _: Allocator, _: JSValue, args: []const JSValue) anyerror!JSValue {
    const interp: *Interpreter = @ptrCast(@alignCast(ctx));
    const input = try bytesFromUint8Array(interp, if (args.len > 0) args[0] else JSValue.UNDEFINED);
    const buf_val = try interp.gcNewArrayBuffer(input.len);
    errdefer buf_val.deinit();
    const out = buf_val.asArrayBuffer().value.bytes;
    for (input, 0..) |b, i| out[input.len - 1 - i] = b;
    return interp.gcNewTypedArray(buf_val, 0, input.len, .u8);
}

fn nowMsNative(_: *anyopaque, _: Allocator, _: JSValue, _: []const JSValue) anyerror!JSValue {
    return JSValue.fromNumber(@as(f64, @floatFromInt(monotonicNowNs())) / 1_000_000.0);
}

fn medianF64(samples: []f64) f64 {
    std.mem.sort(f64, samples, {}, std.sort.asc(f64));
    return samples[samples.len / 2];
}

fn benchPureZig(gpa: Allocator, stdout: *std.Io.Writer) !void {
    const runs = 7;
    const sum_n: u64 = 10_000_000;
    const xor_len: usize = 10_000_000;
    const rev_len: usize = 1_000_000;

    const xor_buf = try gpa.alloc(u8, xor_len);
    defer gpa.free(xor_buf);
    for (xor_buf, 0..) |*b, i| b.* = @intCast((i * 31 + 17) & 0xff);

    const rev_in = try gpa.alloc(u8, rev_len);
    defer gpa.free(rev_in);
    for (rev_in, 0..) |*b, i| b.* = @intCast(i & 0xff);

    const rev_out = try gpa.alloc(u8, rev_len);
    defer gpa.free(rev_out);

    var s_sum: [runs]f64 = undefined;
    var s_xor: [runs]f64 = undefined;
    var s_rev: [runs]f64 = undefined;

    for (0..runs) |r| {
        var n: u64 = sum_n;
        std.mem.doNotOptimizeAway(&n);
        const t0 = monotonicNowNs();
        const res = sumSquaresImpl(n);
        const t1 = monotonicNowNs();
        std.mem.doNotOptimizeAway(res);
        s_sum[r] = @as(f64, @floatFromInt(t1 - t0)) / 1_000_000.0;
    }

    var chk: u8 = 0;
    for (0..runs) |r| {
        const t0 = monotonicNowNs();
        var acc: u8 = 0;
        for (xor_buf) |b| acc ^= b;
        const t1 = monotonicNowNs();
        std.mem.doNotOptimizeAway(acc);
        chk = acc;
        s_xor[r] = @as(f64, @floatFromInt(t1 - t0)) / 1_000_000.0;
    }

    for (0..runs) |r| {
        const t0 = monotonicNowNs();
        for (rev_in, 0..) |b, i| rev_out[rev_len - 1 - i] = b;
        const t1 = monotonicNowNs();
        std.mem.doNotOptimizeAway(rev_out[0]);
        s_rev[r] = @as(f64, @floatFromInt(t1 - t0)) / 1_000_000.0;
    }

    try stdout.print("pure-zig           | sumSq(10M): {d:>7.3} ms | xor(10MB): {d:>7.3} ms | rev(1MB): {d:>7.3} ms | chk={d}\n", .{
        medianF64(&s_sum),
        medianF64(&s_xor),
        medianF64(&s_rev),
        chk,
    });
}

const js_script =
    \\// 1. Functional tests for all 4 documented extensions + error handling
    \\const parts = hello("john").split(":");
    \\if (parts.length !== 2 || parts[0] !== "hello" || parts[1] !== "john") {
    \\  throw new Error("hello().split() failed");
    \\}
    \\
    \\const sample = new Uint8Array([0xde, 0xad, 0xbe, 0xef]);
    \\const sampleChk = xorChecksum(sample);
    \\const sampleRev = reverseBytes(sample);
    \\if (sampleChk !== (0xde ^ 0xad ^ 0xbe ^ 0xef) || sampleRev.toHex() !== "efbeadde") {
    \\  throw new Error("Uint8Array checks failed");
    \\}
    \\
    \\let caughtType = false;
    \\try { xorChecksum("not a buffer"); } catch (e) { caughtType = (e instanceof TypeError); }
    \\if (!caughtType) throw new Error("expected TypeError for non-Uint8Array");
    \\
    \\let caughtRange = false;
    \\try { sumSquares(-1); } catch (e) { caughtRange = (e instanceof RangeError); }
    \\if (!caughtRange) throw new Error("expected RangeError for negative n");
    \\
    \\// 2. Benchmark (same 7-run median as pure-zig)
    \\function median(arr) {
    \\  arr.sort((a, b) => a - b);
    \\  return arr[Math.floor(arr.length / 2)];
    \\}
    \\
    \\const xorBuf = new Uint8Array(10_000_000);
    \\for (let i = 0; i < xorBuf.length; i++) xorBuf[i] = (i * 31 + 17) & 0xff;
    \\
    \\const revBuf = new Uint8Array(1_000_000);
    \\for (let i = 0; i < revBuf.length; i++) revBuf[i] = i & 0xff;
    \\
    \\// Warmup
    \\sumSquares(1000);
    \\xorChecksum(sample);
    \\reverseBytes(sample);
    \\
    \\const runs = 7;
    \\const sSum = [], sXor = [], sRev = [];
    \\let chk = 0;
    \\for (let r = 0; r < runs; r++) {
    \\  const t0 = nowMs();
    \\  sumSquares(10_000_000);
    \\  sSum.push(nowMs() - t0);
    \\}
    \\for (let r = 0; r < runs; r++) {
    \\  const t0 = nowMs();
    \\  chk = xorChecksum(xorBuf);
    \\  sXor.push(nowMs() - t0);
    \\}
    \\for (let r = 0; r < runs; r++) {
    \\  const t0 = nowMs();
    \\  const out = reverseBytes(revBuf);
    \\  sRev.push(nowMs() - t0);
    \\  if (out.length !== revBuf.length) throw new Error("bad rev len");
    \\}
    \\
    \\const mSum = median(sSum).toFixed(3).padStart(7);
    \\const mXor = median(sXor).toFixed(3).padStart(7);
    \\const mRev = median(sRev).toFixed(3).padStart(7);
    \\console.log(`z-run + native     | sumSq(10M): ${mSum} ms | xor(10MB): ${mXor} ms | rev(1MB): ${mRev} ms | chk=${chk}`);
;

pub fn main(init: std.process.Init) !u8 {
    const gpa = init.gpa;
    const io = init.io;

    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writer(io, &stdout_buf);
    const stdout = &stdout_writer.interface;

    try benchPureZig(gpa, stdout);
    try stdout.flush();

    var interp = try Interpreter.init(gpa, stdout);
    defer interp.deinit();
    try zrun.install(&interp, io, &.{});

    const arena = interp.arena_state.allocator();
    try interp.defineGlobal("hello", try JSValue.newFunction(arena, .{ .ctx = &interp, .name = "hello", .arity = 1, .call = helloNative }));
    try interp.defineGlobal("sumSquares", try JSValue.newFunction(arena, .{ .ctx = &interp, .name = "sumSquares", .arity = 1, .call = sumSquaresNative }));
    try interp.defineGlobal("xorChecksum", try JSValue.newFunction(arena, .{ .ctx = &interp, .name = "xorChecksum", .arity = 1, .call = xorChecksumNative }));
    try interp.defineGlobal("reverseBytes", try JSValue.newFunction(arena, .{ .ctx = &interp, .name = "reverseBytes", .arity = 1, .call = reverseBytesNative }));
    try interp.defineGlobal("nowMs", try JSValue.newFunction(arena, .{ .ctx = &interp, .name = "nowMs", .arity = 0, .call = nowMsNative }));

    _ = interp.run(js_script) catch |err| {
        try stdout.flush();
        var stderr_buf: [1024]u8 = undefined;
        var stderr_writer = std.Io.File.stderr().writer(io, &stderr_buf);
        try zrun.printFailure(arena, &stderr_writer.interface, err, interp.pending_exception);
        try stderr_writer.interface.flush();
        return 1;
    };

    try stdout.flush();
    return 0;
}
