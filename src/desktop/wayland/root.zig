//! Desktops that speak Wayland: finds out what the compositor offers, and waits
//! for it.
const std = @import("std");
const nowMs = @import("../clock.zig").nowMs;
const wl = @import("../wl.zig");
const compositor = @import("compositor.zig");
const Control = @import("../Control.zig");
const choice = @import("../choice.zig");
const Sign = @import("../sign/root.zig");
const Keyboard = @import("Keyboard.zig");
const V1 = @import("v1.zig");
const V2 = @import("v2.zig");

const log = std.log.scoped(.wayland);

pub const Error = error{
    /// There is no Wayland compositor here.
    NoWayland,
    /// It has no input method protocol that Qelem speaks.
    NoInputMethod,
    /// It went away.
    Disconnected,
};

const Found = struct {
    seat: ?*wl.Proxy = null,
    input_methods: ?*wl.Proxy = null,
    virtual_keyboards: ?*wl.Proxy = null,
    /// KWin shows this only to the program it started.
    input_method_v1: ?*wl.Proxy = null,
};

/// Runs until the user or the system stops it.
pub fn run(control: Control) Error!void {
    const display = wl.wl_display_connect(null) orelse return error.NoWayland;
    defer wl.wl_display_disconnect(display);

    var found: Found = .{};
    wl.listen(wl.registry.get(display), &registry_listener, &found);
    if (wl.wl_display_roundtrip(display) < 0) return error.Disconnected;

    const seat = found.seat orelse return error.NoInputMethod;
    const family = compositor.family(display);

    if (found.input_methods != null and found.virtual_keyboards != null) {
        var input_method: V2 = undefined;
        input_method.init(.{
            .display = display,
            .seat = seat,
            .input_methods = found.input_methods.?,
            .virtual_keyboards = found.virtual_keyboards.?,
            .family = family,
        });
        return serve(display, control, &input_method);
    }

    if (family != .kwin) return error.NoInputMethod;
    var input_method: V1 = undefined;
    input_method.init(found.input_method_v1 orelse return error.NoInputMethod);
    return serve(display, control, &input_method);
}

/// What `qelem diagnose` wants to know about the compositor.
pub const Look = struct {
    /// Its program.
    program: []const u8,
    family: compositor.Family,
    /// Whether every program may be the keyboard.
    takes_keyboards: bool,
};

pub fn look(arena: std.mem.Allocator) Error!Look {
    const display = wl.wl_display_connect(null) orelse return error.NoWayland;
    defer wl.wl_display_disconnect(display);

    var found: Found = .{};
    wl.listen(wl.registry.get(display), &registry_listener, &found);
    if (wl.wl_display_roundtrip(display) < 0) return error.Disconnected;

    var buf: [16]u8 = undefined;
    return .{
        .program = arena.dupe(u8, compositor.program(display, &buf) orelse "") catch "",
        .family = compositor.family(display),
        .takes_keyboards = found.input_methods != null and found.virtual_keyboards != null,
    };
}

/// How long stopping may take. The user may be holding a key.
const patience_ms = 1000;

/// Its thread runs until the program ends, so it outlives every function.
var sign: Sign = .{};

fn serve(display: *wl.Display, control: Control, input_method: anytype) Error!void {
    const signals = stopSignals();
    const layout = choice.load();
    input_method.keyboard.setLayout(layout);
    // From here on the environment isn't changed any more, so another thread
    // may read it.
    sign.start(layout);

    var stop_by: ?i64 = null;
    while (true) {
        const wake_at = input_method.wakeAt();
        const stopping = try wait(display, control, signals, if (stop_by) |by| @min(by, wake_at orelse by) else wake_at);
        const now = nowMs();

        // First the keys that came before it.
        input_method.keyboard.flush();
        const wish = control.read(if (!input_method.on) .off else if (input_method.isBlocked()) .blocked else .on);
        if (stop_by == null and (wish.quit or stopping)) stop_by = now + patience_ms;

        if (wish.layout) |wanted| {
            input_method.keyboard.setLayout(wanted);
            sign.setLayout(wanted);
            if (!choice.save(wanted)) log.warn("can't save the layout, so it is for now only", .{});
        }

        // Switching off finishes the letter and gives the keyboard back.
        const on = wish.on and stop_by == null;
        if (on != input_method.on) {
            input_method.toggle();
            sign.show(on);
        }
        input_method.update(now);

        if (stop_by) |by| if (input_method.isAway() or now >= by) {
            _ = wl.wl_display_roundtrip(display);
            return;
        };
    }
}

/// Something to wait on for Ctrl+C and the service manager.
fn stopSignals() std.c.fd_t {
    const linux = std.os.linux;
    var set = linux.sigemptyset();
    linux.sigaddset(&set, .INT);
    linux.sigaddset(&set, .TERM);

    const fd = linux.signalfd(-1, &set, linux.SFD.CLOEXEC | linux.SFD.NONBLOCK);
    if (linux.errno(fd) != .SUCCESS) return -1;
    // Only now, or nothing could stop it.
    _ = linux.sigprocmask(linux.SIG.BLOCK, &set, null);
    return @intCast(fd);
}

/// Handles what the compositor has said, then sleeps until it says more, a
/// command or signal comes in or it is `wake_at`. Returns whether to stop.
fn wait(display: *wl.Display, control: Control, signals: std.c.fd_t, wake_at: ?i64) Error!bool {
    while (wl.wl_display_prepare_read(display) != 0) {
        if (wl.wl_display_dispatch_pending(display) < 0) return error.Disconnected;
    }
    // If the socket is full the rest goes out next time.
    _ = wl.wl_display_flush(display);

    const timeout: c_int = if (wake_at) |at| @intCast(std.math.clamp(at - nowMs(), 0, 60_000)) else -1;
    var fds = [_]std.c.pollfd{
        .{ .fd = wl.wl_display_get_fd(display), .events = std.c.POLL.IN, .revents = 0 },
        .{ .fd = control.fd, .events = std.c.POLL.IN, .revents = 0 },
        .{ .fd = signals, .events = std.c.POLL.IN, .revents = 0 },
    };
    if (std.c.poll(&fds, fds.len, timeout) > 0 and fds[0].revents != 0) {
        if (wl.wl_display_read_events(display) < 0) return error.Disconnected;
    } else {
        wl.wl_display_cancel_read(display);
    }

    if (wl.wl_display_dispatch_pending(display) < 0) return error.Disconnected;

    var signal: std.os.linux.signalfd_siginfo = undefined;
    return fds[2].revents != 0 and std.c.read(signals, @ptrCast(&signal), @sizeOf(@TypeOf(signal))) > 0;
}

const registry_listener: wl.registry.Listener = .{ .global = onGlobal, .global_remove = onGlobalRemove };

fn onGlobal(data: ?*anyopaque, registry: *wl.Proxy, name: u32, interface: [*:0]const u8, _: u32) callconv(.c) void {
    const found: *Found = @ptrCast(@alignCast(data));
    const wanted = .{
        .{ &found.seat, &wl.wl_seat_interface },
        .{ &found.input_methods, &wl.zwp_input_method_manager_v2_interface },
        .{ &found.virtual_keyboards, &wl.zwp_virtual_keyboard_manager_v1_interface },
        .{ &found.input_method_v1, &wl.zwp_input_method_v1_interface },
    };
    wl.registry.bindWanted(registry, name, interface, wanted);
}

fn onGlobalRemove(_: ?*anyopaque, _: *wl.Proxy, _: u32) callconv(.c) void {}

test {
    _ = Keyboard;
}
