//! The same protocol, but not the same habits. There is no way to ask for these
//! over Wayland, so they go by who is at the other end of the socket.
const std = @import("std");
const wl = @import("../wl.zig");

pub const Family = enum {
    /// niri and COSMIC. All keyboards share one set of modifiers.
    smithay,
    /// Sway, labwc, Wayfire and many small ones. Throws a letter away if it
    /// comes with an old serial.
    wlroots,
    /// KDE Plasma, the only one with input-method-v1.
    kwin,
    /// Hyprland, and what we don't know. Doesn't look at serials.
    other,
};

/// Names as the kernel has them, cut off after 15 letters.
const families = std.StaticStringMap(Family).initComptime(.{
    .{ "niri", .smithay },
    .{ "cosmic-comp", .smithay },
    .{ "kwin_wayland", .kwin },
    .{ "kwin_wayland_wr", .kwin }, // The one that starts KWin opens its socket.
    .{ "sway", .wlroots },
    .{ "scroll", .wlroots },
    .{ "labwc", .wlroots },
    .{ "wayfire", .wlroots },
    .{ "river", .wlroots },
    .{ "dwl", .wlroots },
    .{ "mango", .wlroots },
    .{ "cage", .wlroots },
    .{ "phoc", .wlroots },
});

pub fn family(display: *wl.Display) Family {
    var buf: [16]u8 = undefined;
    return families.get(program(display, &buf) orelse return .other) orelse .other;
}

pub fn program(display: *wl.Display, buf: *[16]u8) ?[]const u8 {
    const Credentials = extern struct { pid: i32, uid: u32, gid: u32 };
    var peer: Credentials = undefined;
    var len: std.c.socklen_t = @sizeOf(Credentials);
    if (std.c.getsockopt(wl.wl_display_get_fd(display), std.c.SOL.SOCKET, std.c.SO.PEERCRED, &peer, &len) != 0) return null;

    var path_buf: [32]u8 = undefined;
    const path = std.fmt.bufPrintSentinel(&path_buf, "/proc/{d}/comm", .{peer.pid}, 0) catch return null;
    const file = std.c.open(path, .{ .CLOEXEC = true });
    if (file < 0) return null;
    defer _ = std.c.close(file);

    const got = std.c.read(file, buf, buf.len);
    return if (got <= 0) null else std.mem.trimEnd(u8, buf[0..@intCast(got)], "\n");
}
