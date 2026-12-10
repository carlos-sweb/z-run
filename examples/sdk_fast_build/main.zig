//! Fast-build Native Extension Demo linked against precompiled `libzrun.a`.
//!
//! Notice: ZERO imports of `zinterpreter`, `zvalue`, `zregex`, etc.
//! Compiles in < 1 second in ReleaseFast!
const std = @import("std");
const builtin = @import("builtin");
const zrun = @import("zrun_sdk");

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
    while (i <= n) : (i += 1) sum +%= i * i;
    return sum;
}

fn helloFn(engine: *zrun.Engine, _: ?*anyopaque, _: zrun.Value, args: [*]const zrun.Value, argc: usize) callconv(.c) zrun.Value {
    if (argc == 0) return engine.throwTypeError("hello(name): expected string");
    const name = args[0].asString() orelse return engine.throwTypeError("hello(name): expected string");
    var stack_buf: [256]u8 = undefined;
    const out = std.fmt.bufPrint(&stack_buf, "hello:{s}", .{name}) catch return engine.throwRangeError("hello(name): name too long");
    return engine.newString(out);
}

fn sumSquaresFn(engine: *zrun.Engine, _: ?*anyopaque, _: zrun.Value, args: [*]const zrun.Value, argc: usize) callconv(.c) zrun.Value {
    if (argc == 0) return engine.throwTypeError("sumSquares(n): expected number");
    const f = args[0].asNumber() orelse return engine.throwTypeError("sumSquares(n): expected number");
    if (f < 0 or !std.math.isFinite(f) or f > 100_000_000) {
        return engine.throwRangeError("sumSquares(n): n must be in [0, 1e8]");
    }
    return zrun.Value.fromNumber(@floatFromInt(sumSquaresImpl(@intFromFloat(f))));
}

fn xorChecksumFn(engine: *zrun.Engine, _: ?*anyopaque, _: zrun.Value, args: [*]const zrun.Value, argc: usize) callconv(.c) zrun.Value {
    if (argc == 0) return engine.throwTypeError("xorChecksum: expected Uint8Array");
    const input = engine.uint8ArraySlice(args[0]) orelse return zrun.Value.undefinedVal();
    var acc: u8 = 0;
    for (input) |b| acc ^= b;
    return zrun.Value.fromNumber(@floatFromInt(acc));
}

fn reverseBytesFn(engine: *zrun.Engine, _: ?*anyopaque, _: zrun.Value, args: [*]const zrun.Value, argc: usize) callconv(.c) zrun.Value {
    if (argc == 0) return engine.throwTypeError("reverseBytes: expected Uint8Array");
    const input = engine.uint8ArraySlice(args[0]) orelse return zrun.Value.undefinedVal();
    const out = engine.allocUint8Array(input.len) orelse return zrun.Value.undefinedVal();
    for (input, 0..) |b, i| out.bytes[input.len - 1 - i] = b;
    return out.value;
}

fn nowMsFn(_: *zrun.Engine, _: ?*anyopaque, _: zrun.Value, _: [*]const zrun.Value, _: usize) callconv(.c) zrun.Value {
    return zrun.Value.fromNumber(@as(f64, @floatFromInt(monotonicNowNs())) / 1_000_000.0);
}

const js_script =
    \\const parts = hello("john").split(":");
    \\if (parts.length !== 2 || parts[0] !== "hello" || parts[1] !== "john") {
    \\  throw new Error("hello().split() failed");
    \\}
    \\
    \\const sample = new Uint8Array([0xde, 0xad, 0xbe, 0xef]);
    \\if (xorChecksum(sample) !== (0xde ^ 0xad ^ 0xbe ^ 0xef) || reverseBytes(sample).toHex() !== "efbeadde") {
    \\  throw new Error("Uint8Array checks failed");
    \\}
    \\
    \\let caughtType = false;
    \\try { xorChecksum("not a buffer"); } catch (e) { caughtType = (e instanceof TypeError); }
    \\if (!caughtType) throw new Error("expected TypeError");
    \\
    \\let caughtRange = false;
    \\try { sumSquares(-1); } catch (e) { caughtRange = (e instanceof RangeError); }
    \\if (!caughtRange) throw new Error("expected RangeError");
    \\
    \\function median(arr) {
    \\  arr.sort((a, b) => a - b);
    \\  return arr[Math.floor(arr.length / 2)];
    \\}
    \\
    \\const xorBuf = new Uint8Array(10_000_000);
    \\for (let i = 0; i < xorBuf.length; i++) xorBuf[i] = (i * 31 + 17) & 0xff;
    \\const revBuf = new Uint8Array(1_000_000);
    \\for (let i = 0; i < revBuf.length; i++) revBuf[i] = i & 0xff;
    \\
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
    \\console.log(`sdk + libzrun.a    | sumSq(10M): ${mSum} ms | xor(10MB): ${mXor} ms | rev(1MB): ${mRev} ms | chk=${chk}`);
;

pub fn main() !u8 {
    const engine = try zrun.Engine.init();
    defer engine.deinit();

    try engine.defineFn("hello", 1, helloFn, null);
    try engine.defineFn("sumSquares", 1, sumSquaresFn, null);
    try engine.defineFn("xorChecksum", 1, xorChecksumFn, null);
    try engine.defineFn("reverseBytes", 1, reverseBytesFn, null);
    try engine.defineFn("nowMs", 0, nowMsFn, null);

    engine.eval(js_script) catch return 1;
    return 0;
}
