//! Qelem: an Amharic keyboard. Picks what to run.
const std = @import("std");
const engine = @import("engine");
const desktop = @import("desktop");

const usage =
    \\qelem           runs the keyboard
    \\qelem toggle    switches between Amharic and English
    \\qelem on        switches to Amharic
    \\qelem off       switches to English
    \\qelem status    says "amharic" or "english"
    \\qelem quit      stops the keyboard
    \\qelem ibus      runs the keyboard for IBus, which starts this by itself
    \\qelem type      turns the keys on standard input into Amharic
    \\
;

pub const std_options: std.Options = .{ .logFn = log };

/// Zig's own printing reads the environment as it was at the start. Under KDE
/// that crashes: libwayland takes WAYLAND_SOCKET out of it. So nothing here
/// may print through `std.debug`.
fn log(comptime level: std.log.Level, comptime scope: @EnumLiteral(), comptime format: []const u8, args: anytype) void {
    var buf: [512]u8 = undefined;
    const line = std.fmt.bufPrint(&buf, "qelem: " ++ level.asText() ++ " (" ++ @tagName(scope) ++ "): " ++ format ++ "\n", args) catch return;
    say(line);
}

fn say(message: []const u8) void {
    _ = std.c.write(2, message.ptr, message.len);
}

/// A bug ends the program at once, and the desktop has the keyboard back. The
/// standard handler prints a long trace first, and when that hung, so did the
/// keyboard. `addr2line -e qelem ADDRESS` tells the place.
pub const panic = std.debug.FullPanic(crash);

fn crash(message: []const u8, address: ?usize) noreturn {
    var buf: [256]u8 = undefined;
    const line = std.fmt.bufPrint(&buf, "qelem: crashed at 0x{x}: {s}\n", .{ address orelse @returnAddress(), message }) catch "qelem: crashed\n";
    say(line);
    std.c._exit(134);
}

const Command = enum { toggle, on, off, status, quit, ibus, type };

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const word = args.next() orelse {
        return desktop.run() catch |err| fail(explain(err));
    };

    switch (std.meta.stringToEnum(Command, word) orelse fail(usage)) {
        inline .toggle, .on, .off, .status, .quit => |command| {
            const on = desktop.Control.ask(@field(desktop.Control.Command, @tagName(command))) catch |err| fail(explain(err));
            if (command == .status) try std.Io.File.stdout().writeStreamingAll(init.io, if (on) "amharic\n" else "english\n");
        },
        .ibus => desktop.runIBus() catch |err| fail(explain(err)),
        .type => try typeLines(init.io),
    }
}

fn explain(err: desktop.Error) []const u8 {
    return switch (err) {
        error.NoWayland => "qelem: no Wayland desktop here. On X11, pick Qelem in IBus.\n",
        error.NoInputMethod =>
        \\qelem: this desktop doesn't let keyboards in like this.
        \\  GNOME: Settings, Keyboard, Input Sources, Amharic
        \\  KDE: System Settings, Virtual Keyboard
        \\  Wayfire: turn on enable_input_method_v2 under workarounds
        \\
        ,
        error.Disconnected => "qelem: the desktop went away\n",
        error.NoIBus, error.BadAddress, error.ConnectFailed, error.Refused => "qelem: can't reach IBus\n",
        error.NoRuntimeDir => "qelem: XDG_RUNTIME_DIR isn't usable\n",
        error.AlreadyRunning => "qelem: already running\n",
        error.NotRunning => "qelem: not running\n",
        error.NoAnswer => "qelem: it runs, but doesn't answer\n",
        error.SocketFailed => "qelem: can't open its socket in XDG_RUNTIME_DIR\n",
    };
}

fn typeLines(io: std.Io) !void {
    var in_buf: [64 * 1024]u8 = undefined;
    var out_buf: [4096]u8 = undefined;
    var in = std.Io.File.stdin().readerStreaming(io, &in_buf);
    var out = std.Io.File.stdout().writerStreaming(io, &out_buf);

    while (try in.interface.takeDelimiter('\n')) |line| {
        try engine.typeAll(line, &out.interface);
        try out.interface.writeByte('\n');
        try out.interface.flush();
    }
}

fn fail(message: []const u8) noreturn {
    say(message);
    std.process.exit(1);
}
