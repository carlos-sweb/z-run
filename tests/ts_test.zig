//! End-to-end TypeScript execution tests through `z-ts` + `z-interpreter` + `z-run`.
const std = @import("std");
const testing = std.testing;
const zinterpreter = @import("zinterpreter");
const zrun = @import("zrun");

test "TypeScript script runs end-to-end after maybeStrip" {
    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();

    var interp = try zinterpreter.Interpreter.init(testing.allocator, &out.writer);
    defer interp.deinit();

    const ts_src =
        \\interface Point { readonly x: number; readonly y: number; }
        \\type Pair<T> = [T, T];
        \\function dist(a: Point, b: Point): number {
        \\  return Math.abs(a.x - b.x) + Math.abs(a.y - b.y);
        \\}
        \\class Box<T> {
        \\  private value: T;
        \\  constructor(v: T) { this.value = v; }
        \\  get(): T { return this.value; }
        \\}
        \\const p1: Point = { x: 1, y: 2 } satisfies Point;
        \\const p2 = { x: 4, y: 6 } as Point;
        \\const box = new Box<number>(dist(p1, p2));
        \\const id = <T>(v: T): T => v;
        \\console.log(id<number>(box.get()));
    ;

    const js_src = try zrun.ts_strip.maybeStrip(testing.allocator, "demo.ts", ts_src, false, null);
    defer testing.allocator.free(js_src);

    const res = try interp.run(js_src);
    defer res.deinit();
    try testing.expectEqualStrings("7\n", out.written());
}

test "TypeScript ES modules import .ts and .js->.ts fallback via module_loader" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(testing.io, .{
        .sub_path = "math.ts",
        .data =
        \\export interface Vec { x: number; y: number }
        \\export function add(a: number, b: number): number { return a + b; }
        ,
    });
    try tmp.dir.writeFile(testing.io, .{
        .sub_path = "entry.ts",
        .data =
        \\import { add, type Vec } from './math.js';
        \\const v: Vec = { x: 10, y: 32 };
        \\console.log(add(v.x, v.y));
        ,
    });

    const entry_path = try tmp.dir.realPathFileAlloc(testing.io, "entry.ts", testing.allocator);
    defer testing.allocator.free(entry_path);

    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();

    var interp = try zinterpreter.Interpreter.init(testing.allocator, &out.writer);
    defer interp.deinit();

    var loader_ctx = zrun.LoaderCtx{ .io = testing.io, .ts_strip_only = true };
    interp.setModuleLoader(zrun.loader(&loader_ctx));

    const res = try interp.runModule(entry_path);
    defer res.deinit();
    try testing.expectEqualStrings("42\n", out.written());
}

test "non-erasable TypeScript syntax returns UnsupportedSyntax in strip_only mode" {
    var diag: zrun.ts_strip.Diagnostic = .{};
    try testing.expectError(
        error.UnsupportedSyntax,
        zrun.ts_strip.maybeStripWithOptions(testing.allocator, "bad.ts", "enum E { A, B }\n", .{ .strip_only = true }, &diag),
    );
    try testing.expectEqual(@as(u32, 1), diag.line);
    try testing.expect(diag.message.len > 0);
}

test "Node parity end-to-end: object methods, <T>expr, instantiation exprs, async generic arrow" {
    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();

    var interp = try zinterpreter.Interpreter.init(testing.allocator, &out.writer);
    defer interp.deinit();

    const ts_src =
        \\const obj = {
        \\  base: 10,
        \\  add<T extends number>(a: T, b?: number): number {
        \\    return a + (b ?? this.base);
        \\  },
        \\  get val(): number { return this.base; },
        \\};
        \\function id<T>(x: T): T { return x; }
        \\const numId = id<number>;
        \\const n = <number>numId(obj.add<number>(5));
        \\console.log(n, obj.val);
    ;

    const js_src = try zrun.ts_strip.maybeStrip(testing.allocator, "parity.ts", ts_src, false, null);
    defer testing.allocator.free(js_src);

    const res = try interp.run(js_src);
    defer res.deinit();
    try testing.expectEqualStrings("15 10\n", out.written());
}

test "imported TypeScript module diagnostic propagates path and line on LoaderCtx" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(testing.io, .{
        .sub_path = "bad_dep.ts",
        .data = "const a = 1;\nenum Broken { X }\n",
    });
    try tmp.dir.writeFile(testing.io, .{
        .sub_path = "main.mts",
        .data = "import './bad_dep.ts';\n",
    });

    const entry_path = try tmp.dir.realPathFileAlloc(testing.io, "main.mts", testing.allocator);
    defer testing.allocator.free(entry_path);

    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();

    var interp = try zinterpreter.Interpreter.init(testing.allocator, &out.writer);
    defer interp.deinit();

    var loader_ctx = zrun.LoaderCtx{ .io = testing.io, .ts_strip_only = true };
    interp.setModuleLoader(zrun.loader(&loader_ctx));

    try testing.expectError(error.UnsupportedSyntax, interp.runModuleStrict(entry_path));
    try testing.expectEqual(@as(u32, 2), loader_ctx.last_ts_diag.line);
    try testing.expect(loader_ctx.last_ts_path != null);
    try testing.expect(std.mem.endsWith(u8, loader_ctx.last_ts_path.?, "bad_dep.ts"));
}

test "payload.writePayload strips TypeScript at compile time" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(testing.io, .{ .sub_path = "fake_exe", .data = "FAKEEXE" });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "app.ts", .data = "const x: number = 99;\nconsole.log(x);\n" });

    const exe_path = try tmp.dir.realPathFileAlloc(testing.io, "fake_exe", testing.allocator);
    defer testing.allocator.free(exe_path);
    const ts_path = try tmp.dir.realPathFileAlloc(testing.io, "app.ts", testing.allocator);
    defer testing.allocator.free(ts_path);
    const dir_path = std.fs.path.dirname(exe_path).?;
    const out_path = try std.fs.path.join(testing.allocator, &.{ dir_path, "app_bin" });
    defer testing.allocator.free(out_path);

    try zrun.payload.writePayload(testing.io, testing.allocator, exe_path, ts_path, out_path, true);
    const embedded = (try zrun.payload.tryReadPayloadFromFile(testing.io, testing.allocator, out_path)).?;
    defer testing.allocator.free(embedded);
    try testing.expect(std.mem.indexOf(u8, embedded, ": number") == null);
    try testing.expect(std.mem.indexOf(u8, embedded, "console.log(x);") != null);
}

test "Hito 2 end-to-end: enum, constructor parameter properties, and namespace run by default" {
    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();

    var interp = try zinterpreter.Interpreter.init(testing.allocator, &out.writer);
    defer interp.deinit();

    const ts_src =
        \\enum Status { Pending, Active = 5, Next, Done = "DONE" }
        \\class Point {
        \\  constructor(public x: number, private readonly y: number = 10) {}
        \\  sum(): number { return this.x + this.y; }
        \\}
        \\class Point3D extends Point {
        \\  constructor(x: number, y: number, public z: number) {
        \\    super(x, y);
        \\  }
        \\  total(): number { return this.sum() + this.z; }
        \\}
        \\namespace MathUtils.Geo {
        \\  export const SCALE: number = 2;
        \\  export function dbl(n: number): number { return n * SCALE; }
        \\}
        \\const p = new Point3D(1, 2, 3);
        \\console.log(Status.Pending, Status[5], Status.Next, Status.Done, p.total(), MathUtils.Geo.dbl(21));
    ;

    const js_src = try zrun.ts_strip.maybeStrip(testing.allocator, "hito2.ts", ts_src, false, null);
    defer testing.allocator.free(js_src);

    const res = try interp.run(js_src);
    defer res.deinit();
    try testing.expectEqualStrings("0 Active 6 DONE 6 42\n", out.written());
}

test "Bun-parity end-to-end: extensionless imports, auto type-only elision, enum const-eval, and namespace merge" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.writeFile(testing.io, .{
        .sub_path = "lib.ts",
        .data =
        \\export interface Cfg { factor: number }
        \\export enum Flags { A = 1 << 2, B = A | 1, C }
        \\export function compute(c: Cfg): number { return c.factor * Flags.C; }
        ,
    });
    try tmp.dir.createDirPath(testing.io, "pkg");
    try tmp.dir.writeFile(testing.io, .{
        .sub_path = "pkg/index.ts",
        .data =
        \\export function greet(name: string): string { return name; }
        \\export namespace greet {
        \\  export const version: number = 3;
        \\}
        ,
    });
    try tmp.dir.writeFile(testing.io, .{
        .sub_path = "entry.ts",
        .data =
        \\import { Cfg, compute } from './lib';
        \\import { greet } from './pkg';
        \\const c: Cfg = { factor: 7 };
        \\console.log(compute(c), greet('ok'), greet.version);
        ,
    });

    const entry_path = try tmp.dir.realPathFileAlloc(testing.io, "entry.ts", testing.allocator);
    defer testing.allocator.free(entry_path);

    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();

    var interp = try zinterpreter.Interpreter.init(testing.allocator, &out.writer);
    defer interp.deinit();

    var loader_ctx = zrun.LoaderCtx{ .io = testing.io };
    interp.setModuleLoader(zrun.loader(&loader_ctx));

    const res = try interp.runModule(entry_path);
    defer res.deinit();
    try testing.expectEqualStrings("42 ok 3\n", out.written());
}
