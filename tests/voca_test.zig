//! `Voca` end-to-end through `z-run`: verifies the native `Voca` global
//! provided by `z-interpreter` (`-Dvoca=true`, default `true` in `z-run`).
const std = @import("std");
const testing = std.testing;
const zinterpreter = @import("zinterpreter");
const zrun = @import("zrun");

const Ctx = struct {
    interp: zinterpreter.Interpreter,
    allocating: std.Io.Writer.Allocating,

    fn init() !*Ctx {
        const self = try testing.allocator.create(Ctx);
        self.allocating = std.Io.Writer.Allocating.init(testing.allocator);
        self.interp = try zinterpreter.Interpreter.init(testing.allocator, &self.allocating.writer);
        try zrun.install(&self.interp, testing.io, &.{});
        return self;
    }

    fn deinit(self: *Ctx) void {
        self.interp.deinit();
        self.allocating.deinit();
        testing.allocator.destroy(self);
    }
};

test "Voca global exposes voca.js API and chaining inside z-run" {
    var ctx = try Ctx.init();
    defer ctx.deinit();
    _ = try ctx.interp.run(
        \\console.log(typeof Voca, Voca.version);
        \\console.log(Voca.camelCase('hello world'), Voca.slugify('Café del Mar!'));
        \\console.log(Voca.sprintf('%s: %d', 'items', 42));
        \\console.log(Voca.countWhere('hola!', (c) => Voca.isAlpha(c)));
        \\const out = Voca.chain('  Hello World!  ').trim().kebabCase().value();
        \\console.log(out);
    );
    try testing.expectEqualStrings(
        \\object 0.2.0
        \\helloWorld cafe-del-mar
        \\items: 42
        \\4
        \\hello-world
        \\
    , ctx.allocating.written());
}
