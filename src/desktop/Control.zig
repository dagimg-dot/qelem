//! How `qelem toggle` and the like reach the running keyboard: a socket in the
//! user's runtime folder that takes one byte at a time.
const std = @import("std");
const Layout = @import("session").Layout;

const Control = @This();

fd: std.c.fd_t,

pub const Command = enum(u8) {
    toggle = 't',
    on = '1',
    off = '0',
    status = '?',
    quit = 'q',
    default_layout = 'd',
    power_geez_layout = 'p',

    /// The one that switches to `layout`.
    pub fn choose(layout: Layout) Command {
        return switch (layout) {
            .default => .default_layout,
            .power_geez => .power_geez_layout,
        };
    }
};

pub const State = enum(u8) {
    off = '0',
    on = '1',
    /// The user wants Amharic, but another program has the keyboard.
    blocked = '!',
};

pub const Error = error{
    /// XDG_RUNTIME_DIR isn't set, or too long.
    NoRuntimeDir,
    AlreadyRunning,
    NotRunning,
    /// It runs, but is stuck.
    NoAnswer,
    SocketFailed,
};

/// Becomes the running keyboard.
pub fn listen() Error!Control {
    const address = try addressOf();
    const fd = try open();
    errdefer _ = std.c.close(fd);

    // A socket file outlives a crash, so see if anyone still answers.
    if (std.c.connect(fd, @ptrCast(&address), @sizeOf(std.c.sockaddr.un)) == 0) return error.AlreadyRunning;
    _ = std.c.unlink(@ptrCast(&address.path));
    if (std.c.bind(fd, @ptrCast(&address), @sizeOf(std.c.sockaddr.un)) != 0) return error.SocketFailed;
    return .{ .fd = fd };
}

/// What the user wants by now.
pub const Wish = struct { on: bool, quit: bool = false, layout: ?Layout = null };

/// Takes the commands that came in, and tells each sender the state after it.
/// `now` is the state before.
pub fn read(control: Control, now: State) Wish {
    var wish: Wish = .{ .on = now != .off };
    while (true) {
        var byte: [1]u8 = undefined;
        var from: std.c.sockaddr.un = undefined;
        var from_len: std.c.socklen_t = @sizeOf(std.c.sockaddr.un);
        if (std.c.recvfrom(control.fd, &byte, 1, 0, @ptrCast(&from), &from_len) != 1) return wish;

        switch (std.enums.fromInt(Command, byte[0]) orelse continue) {
            .toggle => wish.on = !wish.on,
            .on => wish.on = true,
            .off => wish.on = false,
            .status => {},
            .quit => wish.quit = true,
            .default_layout => wish.layout = .default,
            .power_geez_layout => wish.layout = .power_geez,
        }

        // The tray doesn't wait for an answer, so it has no address.
        const has_address = from_len > @sizeOf(std.c.sa_family_t);
        const state: State = if (!wish.on) .off else if (now == .blocked) .blocked else .on;
        const answer = [1]u8{@backingInt(state)};
        if (has_address) _ = std.c.sendto(control.fd, &answer, 1, std.c.MSG.NOSIGNAL, @ptrCast(&from), from_len);
    }
}

/// Sends a command to the running keyboard. Returns the state after it.
pub fn ask(command: Command) Error!State {
    const fd = try open();
    defer _ = std.c.close(fd);

    // Without a name in it, the system makes one up. The answer goes there.
    var own: std.c.sockaddr.un = .{ .path = @splat(0) };
    if (std.c.bind(fd, @ptrCast(&own), @sizeOf(std.c.sa_family_t)) != 0) return error.SocketFailed;
    try send(fd, command);

    var fds = [_]std.c.pollfd{.{ .fd = fd, .events = std.c.POLL.IN, .revents = 0 }};
    var answer: [1]u8 = undefined;
    if (std.c.poll(&fds, 1, 1000) != 1 or std.c.recv(fd, &answer, 1, 0) != 1) return error.NoAnswer;
    return std.enums.fromInt(State, answer[0]) orelse error.NoAnswer;
}

/// Sends a command and doesn't wait.
pub fn tell(command: Command) Error!void {
    const fd = try open();
    defer _ = std.c.close(fd);
    try send(fd, command);
}

fn send(fd: std.c.fd_t, command: Command) Error!void {
    const address = try addressOf();
    const byte = [1]u8{@backingInt(command)};
    if (std.c.sendto(fd, &byte, 1, 0, @ptrCast(&address), @sizeOf(std.c.sockaddr.un)) != 1) return error.NotRunning;
}

fn open() Error!std.c.fd_t {
    const fd = std.c.socket(std.c.AF.UNIX, std.c.SOCK.DGRAM | std.c.SOCK.CLOEXEC | std.c.SOCK.NONBLOCK, 0);
    return if (fd < 0) error.SocketFailed else fd;
}

fn addressOf() Error!std.c.sockaddr.un {
    const dir = std.c.getenv("XDG_RUNTIME_DIR") orelse return error.NoRuntimeDir;
    var address: std.c.sockaddr.un = .{ .path = @splat(0) };
    // Leaves the zero at the end.
    _ = std.fmt.bufPrint(address.path[0 .. address.path.len - 1], "{s}/qelem.sock", .{dir}) catch return error.NoRuntimeDir;
    return address;
}
