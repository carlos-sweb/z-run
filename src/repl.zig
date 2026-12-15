//! z-run's REPL: reads one line at a time from stdin and hands each to
//! `Interpreter.run`, which already reuses its `script_env` across calls
//! -- so bindings persist across lines for free, no interpreter-side
//! support needed. No multi-line continuation (an unterminated statement
//! is just a SyntaxError on that line, documented gap) and no line
//! editing/history (raw `takeDelimiterExclusive`).
const std = @import("std");
const zinterpreter = @import("zinterpreter");
const zvalue = @import("zvalue");
const Interpreter = zinterpreter.Interpreter;
const zrun = @import("zrun");

/// Runs the REPL loop until EOF (Ctrl+D) or `os.exit()`. Returns the
/// process exit code.
pub fn run(interp: *Interpreter, io: std.Io, stdout: *std.Io.Writer, stderr: *std.Io.Writer, force_ts: bool, ts_strip_only: bool) !u8 {
    var stdin_buf: [4096]u8 = undefined;
    var stdin_reader = std.Io.File.stdin().reader(io, &stdin_buf);
    const stdin = &stdin_reader.interface;

    while (true) {
        try stdout.writeAll("> ");
        try stdout.flush();

        // Inclusive, not exclusive: `takeDelimiterExclusive` leaves the
        // delimiter itself in the buffer for the caller to discard, so a
        // loop calling it repeatedly never advances past a line with no
        // trailing content after the newline -- inclusive + trim sidesteps
        // that entirely.
        const raw = stdin.takeDelimiterInclusive('\n') catch |err| switch (err) {
            error.EndOfStream => {
                try stdout.writeAll("\n");
                try stdout.flush();
                return 0;
            },
            else => return err,
        };
        const line = std.mem.trimEnd(u8, raw, "\r\n");
        if (line.len == 0) continue;

        var ts_diag: zrun.ts_strip.Diagnostic = .{};
        const eval_line = zrun.ts_strip.maybeStripWithOptions(interp.arena_state.allocator(), "<repl>", line, .{
            .force_ts = force_ts,
            .strip_only = ts_strip_only,
        }, &ts_diag) catch |err| {
            try stdout.flush();
            try zrun.ts_strip.printError(stderr, "<repl>", err, ts_diag);
            try stderr.flush();
            continue;
        };

        const result = zrun.evalSource(interp, eval_line) catch |err| {
            try stdout.flush();
            try zrun.printFailure(interp.arena_state.allocator(), stderr, err, interp.pending_exception);
            try stderr.flush();
            continue;
        };

        if (!result.isUndefined()) {
            var buf: std.ArrayList(u8) = .empty;
            defer buf.deinit(interp.arena_state.allocator());
            try zinterpreter.inspect.inspectWithOptions(interp.arena_state.allocator(), &buf, result, .{
                .colors = interp.console_color,
                .quote_top_strings = true,
            });
            try stdout.writeAll(buf.items);
            try stdout.writeAll("\n");
        }
        try stdout.flush();
    }
}
