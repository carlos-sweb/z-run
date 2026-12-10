//! `z-run update` and `z-run uninstall`: self-management subcommands
//! dispatched by `main.zig` when `argv[1]` is literally "update" or
//! "uninstall" (same reserved first-token convention as `z-run compile`).
const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const zargs = @import("zargs");
const Declarative = zargs.Declarative;

const installer_url = "https://carlos-sweb.github.io/z-run/install.sh";
const update_shell_cmd = "curl -fsSL " ++ installer_url ++ " | bash";

const UpdateCli = struct {
    version: Declarative.Flag([]const u8, .{
        .long = "version",
        .help = "Target release tag (e.g. v0.1.32); defaults to latest",
        .default = "",
    }),
    force: Declarative.Flag(bool, .{
        .short = 'f',
        .long = "force",
        .help = "Reinstall even if already at the target version",
        .default = false,
    }),
    help: Declarative.Flag(bool, .{
        .short = 'h',
        .long = "help",
        .help = "Print this help and exit",
        .default = false,
    }),
};

const UninstallCli = struct {
    yes: Declarative.Flag(bool, .{
        .short = 'y',
        .long = "yes",
        .help = "Skip interactive confirmation prompt",
        .default = false,
    }),
    keep_path: Declarative.Flag(bool, .{
        .long = "keep-path",
        .help = "Do not modify shell rc files (.bashrc/.zshrc/.profile/fish)",
        .default = false,
    }),
    help: Declarative.Flag(bool, .{
        .short = 'h',
        .long = "help",
        .help = "Print this help and exit",
        .default = false,
    }),
};

const update_banner = "Usage: z-run update [--version <tag>] [-f|--force]";
const uninstall_banner = "Usage: z-run uninstall [-y|--yes] [--keep-path]";

fn wantsHelp(args: []const [:0]const u8) bool {
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = std.mem.sliceTo(args[i], 0);
        if (std.mem.eql(u8, a, "--")) return false;
        if (std.mem.eql(u8, a, "-h") or std.mem.eql(u8, a, "--help")) return true;
        if (std.mem.eql(u8, a, "--version")) {
            i += 1;
            continue;
        }
    }
    return false;
}

/// Runs `z-run update [--version <tag>] [-f|--force]`.
/// Delegates to the official `install.sh` (inherits stdout/stderr) so target
/// detection, SHA256 verification, and version checks stay in one place with
/// zero extra binary bloat.
pub fn runUpdate(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    args: []const [:0]const u8,
) !u8 {
    if (wantsHelp(args)) {
        const usage = try Declarative.usageAlloc(UpdateCli, gpa, update_banner);
        defer gpa.free(usage);
        try stdout.writeAll(usage);
        try stdout.flush();
        return 0;
    }

    var diag: Declarative.Diagnostics = .{};
    const cli = Declarative.parseStruct(UpdateCli, gpa, args, &diag) catch |err| {
        try stderr.print("z-run update: {t}", .{err});
        if (diag.field) |f| try stderr.print(" ('{s}')", .{f});
        const usage = try Declarative.usageAlloc(UpdateCli, gpa, update_banner);
        defer gpa.free(usage);
        try stderr.print("\n\n{s}", .{usage});
        try stderr.flush();
        return 1;
    };

    var child_env = try env.clone(gpa);
    defer child_env.deinit();
    if (cli.version.value.len > 0) {
        try child_env.put("ZRUN_VERSION", cli.version.value);
    }
    if (cli.force.value) {
        try child_env.put("ZRUN_FORCE", "1");
    }

    try stdout.flush();
    try stderr.flush();

    var child = std.process.spawn(io, .{
        .argv = &.{ "bash", "-c", update_shell_cmd },
        .environ_map = &child_env,
    }) catch |err| {
        try stderr.print("z-run update: failed to launch updater (requires bash and curl): {t}\n", .{err});
        try stderr.flush();
        return 1;
    };

    const term = child.wait(io) catch |err| {
        try stderr.print("z-run update: updater failed: {t}\n", .{err});
        try stderr.flush();
        return 1;
    };
    return switch (term) {
        .exited => |code| code,
        else => 1,
    };
}

/// Runs `z-run uninstall [-y|--yes] [--keep-path]`.
pub fn runUninstall(
    gpa: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    args: []const [:0]const u8,
) !u8 {
    if (wantsHelp(args)) {
        const usage = try Declarative.usageAlloc(UninstallCli, gpa, uninstall_banner);
        defer gpa.free(usage);
        try stdout.writeAll(usage);
        try stdout.flush();
        return 0;
    }

    const home = env.get("HOME") orelse {
        try stderr.writeAll("z-run uninstall: HOME environment variable is not set\n");
        try stderr.flush();
        return 1;
    };

    const owned_default_dir: ?[]u8 = if (env.get("ZRUN_INSTALL_DIR") == null)
        try std.fs.path.join(gpa, &.{ home, ".z-run" })
    else
        null;
    defer if (owned_default_dir) |d| gpa.free(d);

    const install_dir = env.get("ZRUN_INSTALL_DIR") orelse owned_default_dir.?;
    return runUninstallWithPaths(gpa, io, stdout, stderr, install_dir, home, args);
}

/// Core uninstall logic against explicit `install_dir` and `home_dir` paths so
/// unit tests can exercise it inside `testing.tmpDir` without touching `$HOME`.
pub fn runUninstallWithPaths(
    gpa: Allocator,
    io: Io,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
    install_dir: []const u8,
    home_dir: []const u8,
    args: []const [:0]const u8,
) !u8 {
    if (wantsHelp(args)) {
        const usage = try Declarative.usageAlloc(UninstallCli, gpa, uninstall_banner);
        defer gpa.free(usage);
        try stdout.writeAll(usage);
        try stdout.flush();
        return 0;
    }

    var diag: Declarative.Diagnostics = .{};
    const cli = Declarative.parseStruct(UninstallCli, gpa, args, &diag) catch |err| {
        try stderr.print("z-run uninstall: {t}", .{err});
        if (diag.field) |f| try stderr.print(" ('{s}')", .{f});
        const usage = try Declarative.usageAlloc(UninstallCli, gpa, uninstall_banner);
        defer gpa.free(usage);
        try stderr.print("\n\n{s}", .{usage});
        try stderr.flush();
        return 1;
    };

    // Safety guard: refuse to delete anything that doesn't contain `bin/z-run`.
    const bin_path = try std.fs.path.join(gpa, &.{ install_dir, "bin", "z-run" });
    defer gpa.free(bin_path);
    std.Io.Dir.cwd().access(io, bin_path, .{}) catch {
        try stderr.print("z-run uninstall: no z-run installation found at '{s}'\n", .{install_dir});
        try stderr.flush();
        return 1;
    };

    if (!cli.yes.value) {
        try stdout.print("Remove '{s}'", .{install_dir});
        if (!cli.keep_path.value) try stdout.writeAll(" and clean shell PATH entries");
        try stdout.writeAll("? [y/N]: ");
        try stdout.flush();

        var stdin_buf: [256]u8 = undefined;
        var stdin_reader = std.Io.File.stdin().reader(io, &stdin_buf);
        const raw = stdin_reader.interface.takeDelimiterInclusive('\n') catch "";
        const answer = std.mem.trim(u8, raw, " \t\r\n");
        if (!(std.ascii.eqlIgnoreCase(answer, "y") or std.ascii.eqlIgnoreCase(answer, "yes"))) {
            try stdout.writeAll("Aborted.\n");
            try stdout.flush();
            return 0;
        }
    }

    std.Io.Dir.cwd().deleteTree(io, install_dir) catch |err| {
        try stderr.print("z-run uninstall: failed to remove '{s}': {t}\n", .{ install_dir, err });
        try stderr.flush();
        return 1;
    };
    try stdout.print("Removed {s}\n", .{install_dir});

    if (!cli.keep_path.value) {
        const rc_files = [_][]const u8{ ".bashrc", ".bash_profile", ".zshrc", ".profile" };
        for (rc_files) |rc_name| {
            const rc_path = try std.fs.path.join(gpa, &.{ home_dir, rc_name });
            defer gpa.free(rc_path);
            if (try stripZrunFromRcFile(gpa, io, rc_path, install_dir)) {
                try stdout.print("Cleaned PATH entry in {s}\n", .{rc_path});
            }
        }
        const fish_path = try std.fs.path.join(gpa, &.{ home_dir, ".config", "fish", "conf.d", "z-run.fish" });
        defer gpa.free(fish_path);
        if (std.Io.Dir.cwd().deleteFile(io, fish_path)) |_| {
            try stdout.print("Removed {s}\n", .{fish_path});
        } else |_| {}
    }

    try stdout.writeAll("z-run has been uninstalled.\n");
    try stdout.flush();
    return 0;
}

/// Removes the `# z-run` + `export PATH=...` lines added by `install.sh` from
/// `rc_path`, preserving all other lines verbatim. Returns true if modified.
fn stripZrunFromRcFile(gpa: Allocator, io: Io, rc_path: []const u8, install_dir: []const u8) !bool {
    const content = std.Io.Dir.cwd().readFileAlloc(io, rc_path, gpa, .limited(2 * 1024 * 1024)) catch return false;
    defer gpa.free(content);

    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(gpa);

    var modified = false;
    var lines = std.mem.splitScalar(u8, content, '\n');
    var first = true;
    var skip_next_export = false;

    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (std.mem.eql(u8, trimmed, "# z-run")) {
            skip_next_export = true;
            modified = true;
            continue;
        }
        const is_zrun_path = std.mem.indexOf(u8, line, ".z-run/bin") != null or
            (install_dir.len > 0 and std.mem.indexOf(u8, line, install_dir) != null and std.mem.indexOf(u8, line, "PATH") != null);
        if (skip_next_export and is_zrun_path) {
            skip_next_export = false;
            modified = true;
            continue;
        }
        skip_next_export = false;
        if (is_zrun_path) {
            modified = true;
            continue;
        }
        if (!first) try out.append(gpa, '\n');
        first = false;
        try out.appendSlice(gpa, line);
    }

    if (!modified) return false;

    // Trim trailing excess blank lines introduced by removing the `# z-run` block.
    while (out.items.len >= 2 and out.items[out.items.len - 1] == '\n' and out.items[out.items.len - 2] == '\n') {
        _ = out.pop();
    }
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = rc_path, .data = out.items });
    return true;
}
