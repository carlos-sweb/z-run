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

    var loader_ctx = zrun.LoaderCtx{ .io = testing.io };
    interp.setModuleLoader(zrun.loader(&loader_ctx));

    const res = try interp.runModule(entry_path);
    defer res.deinit();
    try testing.expectEqualStrings("42\n", out.written());
}

test "non-erasable TypeScript syntax returns UnsupportedSyntax with diagnostic" {
    var diag: zrun.ts_strip.Diagnostic = .{};
    try testing.expectError(
        error.UnsupportedSyntax,
        zrun.ts_strip.maybeStrip(testing.allocator, "bad.ts", "enum E { A, B }\n", false, &diag),
    );
    try testing.expectEqual(@as(u32, 1), diag.line);
    try testing.expect(diag.message.len > 0);
}
