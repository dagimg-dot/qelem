//! Shows which language is on: an icon in the tray, and a sign on the screen
//! for a moment when it changes. Runs on a thread and connections of its own,
//! so a stuck tray or a failed drawing never holds up a key.
const std = @import("std");
const Layout = @import("session").Layout;
const Osd = @import("Osd.zig");
const Tray = @import("Tray.zig");

const Sign = @This();

const log = std.log.scoped(.sign);

on: std.atomic.Value(bool) = .init(false),
layout: std.atomic.Value(Layout) = .init(.default),
/// Wakes the thread. Null when there is none.
wake: ?std.c.fd_t = null,

/// Without a tray or a way to draw, there is just less to see.
pub fn start(sign: *Sign, layout: Layout) void {
    sign.layout.store(layout, .release);
    const nonblock = 0o4000;
    const cloexec = 0o2000000;
    const wake = std.c.eventfd(0, nonblock | cloexec);
    if (wake < 0) return;

    const thread = std.Thread.spawn(.{ .stack_size = 512 * 1024 }, run, .{ sign, wake }) catch |err| {
        log.warn("no tray icon and no sign: {t}", .{err});
        _ = std.c.close(wake);
        return;
    };
    thread.detach();
    sign.wake = wake;
}

pub fn show(sign: *Sign, on: bool) void {
    sign.on.store(on, .release);
    sign.wakeUp();
}

pub fn setLayout(sign: *Sign, layout: Layout) void {
    sign.layout.store(layout, .release);
    sign.wakeUp();
}

fn wakeUp(sign: *Sign) void {
    const one: u64 = 1;
    if (sign.wake) |wake| _ = std.c.write(wake, @ptrCast(&one), @sizeOf(u64));
}

/// Too big for the stack: it holds the longest message that can come in.
var tray_memory: Tray = undefined;

fn run(sign: *Sign, wake: std.c.fd_t) void {
    var shown: Tray.State = .{ .on = sign.on.load(.acquire), .layout = sign.layout.load(.acquire) };

    var osd_memory: Osd = undefined;
    var osd: ?*Osd = if (osd_memory.open()) &osd_memory else null;
    var tray: ?*Tray = &tray_memory;
    tray_memory.open(shown) catch |err| {
        log.info("no tray icon: {t}", .{err});
        tray = null;
    };

    while (true) {
        if (osd) |o| if (!o.prepare()) {
            o.close();
            osd = null;
        };
        var fds = [_]std.c.pollfd{
            .{ .fd = wake, .events = std.c.POLL.IN, .revents = 0 },
            .{ .fd = if (tray) |t| t.connection.fd else -1, .events = std.c.POLL.IN, .revents = 0 },
            .{ .fd = if (osd) |o| o.fd() else -1, .events = std.c.POLL.IN, .revents = 0 },
        };
        _ = std.c.poll(&fds, fds.len, if (osd) |o| o.timeout() else -1);

        if (osd) |o| if (!o.finish(fds[2].revents != 0)) {
            o.close();
            osd = null;
        };
        if (fds[1].revents != 0) tray.?.handle() catch |err| {
            log.info("the tray icon is gone: {t}", .{err});
            tray.?.connection.close();
            tray = null;
        };

        var count: u64 = undefined;
        _ = std.c.read(wake, @ptrCast(&count), @sizeOf(u64));
        const now: Tray.State = .{ .on = sign.on.load(.acquire), .layout = sign.layout.load(.acquire) };
        if (std.meta.eql(now, shown)) continue;
        defer shown = now;

        if (now.on != shown.on) if (osd) |o| o.show(now.on);
        // If this fails, `handle` finds out.
        if (tray) |t| t.show(now) catch {};
    }
}

test {
    _ = Tray;
    _ = Osd;
    _ = @import("mark.zig");
}
