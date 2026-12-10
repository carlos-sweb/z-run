const std = @import("std");
const testing = std.testing;
const zrun = @import("zrun");

test "z-run update -h prints usage and exits 0" {
    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();
    var err = std.Io.Writer.Allocating.init(testing.allocator);
    defer err.deinit();
    var env = std.process.Environ.Map.init(testing.allocator);
    defer env.deinit();

    const code = try zrun.manage_cmd.runUpdate(
        testing.allocator,
        testing.io,
        &env,
        &out.writer,
        &err.writer,
        &.{"-h"},
    );
    try testing.expectEqual(@as(u8, 0), code);
    try testing.expect(std.mem.indexOf(u8, out.written(), "Usage: z-run update") != null);
}

test "z-run uninstall -h prints usage and exits 0" {
    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();
    var err = std.Io.Writer.Allocating.init(testing.allocator);
    defer err.deinit();

    const code = try zrun.manage_cmd.runUninstallWithPaths(
        testing.allocator,
        testing.io,
        &out.writer,
        &err.writer,
        "/nonexistent",
        "/nonexistent",
        &.{"--help"},
    );
    try testing.expectEqual(@as(u8, 0), code);
    try testing.expect(std.mem.indexOf(u8, out.written(), "Usage: z-run uninstall") != null);
}

test "z-run uninstall removes fake install dir and cleans .bashrc" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const tmp_len = try tmp.dir.realPath(testing.io, &path_buf);
    const home_dir = path_buf[0..tmp_len];

    // Create fake ~/.z-run/bin/z-run and ~/.bashrc with a # z-run PATH block.
    try tmp.dir.createDirPath(testing.io, ".z-run/bin");
    try tmp.dir.writeFile(testing.io, .{ .sub_path = ".z-run/bin/z-run", .data = "fake-bin" });
    try tmp.dir.writeFile(testing.io, .{
        .sub_path = ".bashrc",
        .data = "export EDITOR=vim\n\n# z-run\nexport PATH=\"$HOME/.z-run/bin:$PATH\"\n",
    });

    const install_dir = try std.fs.path.join(testing.allocator, &.{ home_dir, ".z-run" });
    defer testing.allocator.free(install_dir);

    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();
    var err = std.Io.Writer.Allocating.init(testing.allocator);
    defer err.deinit();

    const code = try zrun.manage_cmd.runUninstallWithPaths(
        testing.allocator,
        testing.io,
        &out.writer,
        &err.writer,
        install_dir,
        home_dir,
        &.{"-y"},
    );
    try testing.expectEqual(@as(u8, 0), code);

    // Install dir is gone.
    try testing.expectError(error.FileNotFound, tmp.dir.access(testing.io, ".z-run/bin/z-run", .{}));

    // .bashrc preserved user lines and removed # z-run block.
    const rc = try tmp.dir.readFileAlloc(testing.io, ".bashrc", testing.allocator, .limited(4096));
    defer testing.allocator.free(rc);
    try testing.expect(std.mem.indexOf(u8, rc, "export EDITOR=vim") != null);
    try testing.expect(std.mem.indexOf(u8, rc, ".z-run/bin") == null);
    try testing.expect(std.mem.indexOf(u8, rc, "# z-run") == null);
}

test "z-run uninstall --keep-path removes binary but leaves .bashrc untouched" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const tmp_len = try tmp.dir.realPath(testing.io, &path_buf);
    const home_dir = path_buf[0..tmp_len];

    try tmp.dir.createDirPath(testing.io, ".z-run/bin");
    try tmp.dir.writeFile(testing.io, .{ .sub_path = ".z-run/bin/z-run", .data = "fake-bin" });
    const orig_rc = "# z-run\nexport PATH=\"$HOME/.z-run/bin:$PATH\"\n";
    try tmp.dir.writeFile(testing.io, .{ .sub_path = ".bashrc", .data = orig_rc });

    const install_dir = try std.fs.path.join(testing.allocator, &.{ home_dir, ".z-run" });
    defer testing.allocator.free(install_dir);

    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();
    var err = std.Io.Writer.Allocating.init(testing.allocator);
    defer err.deinit();

    const code = try zrun.manage_cmd.runUninstallWithPaths(
        testing.allocator,
        testing.io,
        &out.writer,
        &err.writer,
        install_dir,
        home_dir,
        &.{ "-y", "--keep-path" },
    );
    try testing.expectEqual(@as(u8, 0), code);

    const rc = try tmp.dir.readFileAlloc(testing.io, ".bashrc", testing.allocator, .limited(4096));
    defer testing.allocator.free(rc);
    try testing.expectEqualStrings(orig_rc, rc);
}

test "z-run uninstall fails cleanly when no installation exists" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const tmp_len = try tmp.dir.realPath(testing.io, &path_buf);
    const home_dir = path_buf[0..tmp_len];
    const missing_dir = try std.fs.path.join(testing.allocator, &.{ home_dir, ".z-run" });
    defer testing.allocator.free(missing_dir);

    var out = std.Io.Writer.Allocating.init(testing.allocator);
    defer out.deinit();
    var err = std.Io.Writer.Allocating.init(testing.allocator);
    defer err.deinit();

    const code = try zrun.manage_cmd.runUninstallWithPaths(
        testing.allocator,
        testing.io,
        &out.writer,
        &err.writer,
        missing_dir,
        home_dir,
        &.{"-y"},
    );
    try testing.expectEqual(@as(u8, 1), code);
    try testing.expect(std.mem.indexOf(u8, err.written(), "no z-run installation found") != null);
}
