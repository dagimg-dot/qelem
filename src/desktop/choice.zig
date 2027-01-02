//! The layout the user chose, kept in `~/.config/qelem/layout` as one word.
//! Without that file, or with anything else in it, it is the default one. On
//! GNOME and X11 IBus keeps the choice.
const std = @import("std");
const Layout = @import("session").Layout;

pub fn load() Layout {
    var buf: [1024]u8 = undefined;
    const fd = std.c.open(pathOf(&buf) orelse return .default, .{ .CLOEXEC = true });
    if (fd < 0) return .default;
    defer _ = std.c.close(fd);

    var word: [32]u8 = undefined;
    const len = std.c.read(fd, &word, word.len);
    return if (len <= 0) .default else parse(word[0..@intCast(len)]);
}

fn parse(text: []const u8) Layout {
    return Layout.named(std.mem.trim(u8, text, " \t\r\n")) orelse .default;
}

/// Returns whether that worked.
pub fn save(layout: Layout) bool {
    var buf: [1024]u8 = undefined;
    const path = pathOf(&buf) orelse return false;
    makeFolders(path);

    const fd = std.c.open(path, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, @as(std.c.mode_t, 0o644));
    if (fd < 0) return false;
    defer _ = std.c.close(fd);

    var line: [32]u8 = undefined;
    const text = std.fmt.bufPrint(&line, "{s}\n", .{layout.name()}) catch return false;
    return std.c.write(fd, text.ptr, text.len) == text.len;
}

/// Most are there already. If one can't be made, opening the file fails.
fn makeFolders(path: [:0]u8) void {
    for (path[1..], 1..) |char, i| if (char == '/') {
        path[i] = 0;
        _ = std.c.mkdir(path[0..i :0], 0o755);
        path[i] = '/';
    };
}

fn pathOf(buf: []u8) ?[:0]u8 {
    if (std.c.getenv("XDG_CONFIG_HOME")) |config| if (config[0] != 0) {
        return std.fmt.bufPrintSentinel(buf, "{s}/qelem/layout", .{config}, 0) catch null;
    };
    const home = std.c.getenv("HOME") orelse return null;
    return std.fmt.bufPrintSentinel(buf, "{s}/.config/qelem/layout", .{home}, 0) catch null;
}

test "anything else than a layout is the default one" {
    try std.testing.expectEqual(.power_geez, parse("power-geez\n"));
    try std.testing.expectEqual(.default, parse("default\n"));
    for ([_][]const u8{ "", "\n", "power", "\x00\xff" }) |text| try std.testing.expectEqual(.default, parse(text));
}
