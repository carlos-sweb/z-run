//! The `os` global end-to-end through the interpreter: real files on a
//! temp dir, real JS scripts using the whole engine.
const std = @import("std");
const testing = std.testing;
const zinterpreter = @import("zinterpreter");
const zrun = @import("zrun");

const Ctx = struct {
    interp: zinterpreter.Interpreter,
    allocating: std.Io.Writer.Allocating,

    fn init(args: []const []const u8) !*Ctx {
        const self = try testing.allocator.create(Ctx);
        self.allocating = std.Io.Writer.Allocating.init(testing.allocator);
        self.interp = try zinterpreter.Interpreter.init(testing.allocator, &self.allocating.writer);
        try zrun.install(&self.interp, testing.io, args);
        return self;
    }

    fn deinit(self: *Ctx) void {
        self.interp.deinit();
        self.allocating.deinit();
        testing.allocator.destroy(self);
    }
};

test "write -> read round-trip through real files, with the whole engine available" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    var ctx = try Ctx.init(&.{});
    defer ctx.deinit();

    var path_buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const dir_path_len = try tmp.dir.realPath(testing.io, &path_buf);
    const dir_path = path_buf[0..dir_path_len];
    const script = try std.fmt.allocPrint(testing.allocator,
        \\const path = '{s}/datos.json';
        \\const registros = [ {{ nombre: 'ana', edad: 30 }}, {{ nombre: 'luis', edad: 25 }} ];
        \\os.writeFile(path, JSON.stringify(registros));
        \\const [primero, ...resto] = JSON.parse(os.readFile(path));
        \\console.log(primero.nombre, resto.length);
    , .{dir_path});
    defer testing.allocator.free(script);

    _ = try ctx.interp.run(script);
    try testing.expectEqualStrings("ana 1\n", ctx.allocating.written());
}

test "os.args arrives as an array of strings" {
    var ctx = try Ctx.init(&.{ "uno", "dos" });
    defer ctx.deinit();
    _ = try ctx.interp.run("console.log(os.args.length, os.args[0], os.args[1]);");
    try testing.expectEqualStrings("2 uno dos\n", ctx.allocating.written());
}

test "readFile failure is a catchable JS Error naming the path" {
    var ctx = try Ctx.init(&.{});
    defer ctx.deinit();
    _ = try ctx.interp.run(
        \\try { os.readFile('/definitivamente/no/existe.txt'); }
        \\catch (e) { console.log(e.name, e.message.includes('/definitivamente/no/existe.txt')); }
    );
    try testing.expectEqualStrings("Error true\n", ctx.allocating.written());
}

test "non-string path is a catchable TypeError" {
    var ctx = try Ctx.init(&.{});
    defer ctx.deinit();
    _ = try ctx.interp.run("try { os.readFile(42); } catch (e) { console.log(e.name, e.message); }");
    try testing.expectEqualStrings("TypeError path must be a string\n", ctx.allocating.written());
}

test "os.which resolves existing binary and returns null for missing ones" {
    var ctx = try Ctx.init(&.{});
    defer ctx.deinit();
    _ = try ctx.interp.run(
        \\const found = os.which('ls');
        \\const missing = os.which('definitely_not_a_real_binary_xyz_999');
        \\const empty = os.which('');
        \\console.log(typeof found, found !== null && found.endsWith('/ls'), missing === null, empty === null);
    );
    try testing.expectEqualStrings("string true true true\n", ctx.allocating.written());
}

test "os.which non-string argument throws TypeError" {
    var ctx = try Ctx.init(&.{});
    defer ctx.deinit();
    _ = try ctx.interp.run("try { os.which(123); } catch (e) { console.log(e.name, e.message); }");
    try testing.expectEqualStrings("TypeError name must be a string\n", ctx.allocating.written());
}

test "top-level await works via zrun.evalSource" {
    var ctx = try Ctx.init(&.{});
    defer ctx.deinit();
    _ = try zrun.evalSource(&ctx.interp,
        \\const a = await Promise.resolve(21);
        \\const b = await Promise.resolve(a * 2);
        \\console.log('tla', b);
    );
    try testing.expectEqualStrings("tla 42\n", ctx.allocating.written());
}

test "top-level await rejection surfaces as UncaughtException" {
    var ctx = try Ctx.init(&.{});
    defer ctx.deinit();
    const res = zrun.evalSource(&ctx.interp, "await Promise.reject(new Error('boom'));");
    try testing.expectError(error.UncaughtException, res);
    try testing.expect(ctx.interp.pending_exception != null);
}

test "zrun.evalSource preserves completion value for classic scripts" {
    var ctx = try Ctx.init(&.{});
    defer ctx.deinit();
    const val = try zrun.evalSource(&ctx.interp, "20 + 22");
    try testing.expectEqual(@as(f64, 42), val.asNumber());
}
