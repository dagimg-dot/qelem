//! Qelem: an Amharic keyboard. Picks what to run.
const std = @import("std");
const engine = @import("engine");
const desktop = @import("desktop");
const about = @import("about");

const usage =
    \\qelem             runs the keyboard
    \\qelem toggle      switches between Amharic and English
    \\qelem on          switches to Amharic
    \\qelem off         switches to English
    \\qelem status      says "amharic" or "english"
    \\qelem layout      says which layout you type with, and which there are
    \\qelem layout NAME switches to that layout: default or power-geez
    \\qelem quit        stops the keyboard
    \\qelem diagnose    finds out why Amharic doesn't work
    \\qelem type        turns the keys on standard input into Amharic. Takes a
    \\                  layout too. In power-geez | stands for Caps Lock
    \\qelem ibus        runs the keyboard for IBus, which starts this by itself
    \\qelem version     says which version this is
    \\qelem help        shows this
    \\
;

const no_such_layout = "qelem: no such layout. There are: " ++ names: {
    var list: []const u8 = "";
    for (std.enums.values(engine.Layout)) |layout| list = list ++ (if (list.len > 0) ", " else "") ++ layout.name();
    break :names list;
} ++ "\n";

/// The four dots of ።, as in the icon, and the name.
const banner = [_][2][]const u8{
    .{ "  ▄█▄   ▄█▄ ", "" },
    .{ " ▀███▀ ▀███▀", "                 ██" },
    .{ "   ▀     ▀  ", " ▄█▀▀▀█▄ ▄█▀▀▀█▄ ██ ▄█▀▀▀█▄ ██▀▀██▀▀█▄" },
    .{ "  ▄█▄   ▄█▄ ", " ██   ██ ██▀▀▀▀▀ ██ ██▀▀▀▀▀ ██  ██  ██" },
    .{ " ▀███▀ ▀███▀", " ▀█▄▄▄██ ▀█▄▄▄█▀ ██ ▀█▄▄▄█▀ ██  ██  ██" },
    .{ "   ▀     ▀  ", "      ██   " ++ about.version },
};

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

const Command = enum { toggle, on, off, status, layout, quit, diagnose, type, ibus, version, @"--version", help, @"--help", @"-h" };

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const word = args.next() orelse {
        return desktop.run() catch |err| fail(explain(err));
    };

    switch (std.meta.stringToEnum(Command, word) orelse fail(usage)) {
        inline .toggle, .on, .off, .status, .quit => |command| {
            const state = desktop.Control.ask(@field(desktop.Control.Command, @tagName(command))) catch |err| fail(explain(err));
            if (command == .status) try std.Io.File.stdout().writeStreamingAll(init.io, if (state == .off) "english\n" else "amharic\n");
        },
        .layout => if (args.next()) |name| try chooseLayout(init.io, name) else try showLayouts(init.io),
        .diagnose => try diagnose(init),
        .version, .@"--version" => try std.Io.File.stdout().writeStreamingAll(init.io, "qelem " ++ about.version ++ "\n"),
        .help, .@"--help", .@"-h" => try help(init),
        .ibus => desktop.runIBus() catch |err| fail(explain(err)),
        .type => try typeLines(init.io, if (args.next()) |name| engine.Layout.named(name) orelse fail(no_such_layout) else .default),
    }
}

fn showLayouts(io: std.Io) !void {
    var buf: [512]u8 = undefined;
    var out = std.Io.File.stdout().writerStreaming(io, &buf);
    const chosen = desktop.choice.load();
    for (std.enums.values(engine.Layout)) |layout| {
        try out.interface.print("{s} {s: <12}{s}\n", .{ if (layout == chosen) "*" else " ", layout.name(), layout.title() });
    }
    if (desktop.Control.ask(.status)) |_| {} else |_| try out.interface.writeAll("On GNOME and X11, your input sources decide instead.\n");
    try out.interface.flush();
}

/// Saves it here and not only in the running keyboard, which can't say if that
/// failed.
fn chooseLayout(io: std.Io, name: []const u8) !void {
    const layout = engine.Layout.named(name) orelse fail(no_such_layout);
    if (!desktop.choice.save(layout)) fail("qelem: can't save the layout in ~/.config/qelem\n");
    if (desktop.Control.ask(.choose(layout))) |_| return else |err| switch (err) {
        error.NotRunning, error.NoRuntimeDir => {},
        else => fail(explain(err)),
    }

    try std.Io.File.stdout().writeStreamingAll(io,
        \\Saved. Qelem isn't running, and will start with this layout.
        \\On GNOME and X11, choose it in your input sources instead.
        \\
    );
}

fn help(init: std.process.Init) !void {
    var buf: [4096]u8 = undefined;
    var out = std.Io.File.stdout().writerStreaming(init.io, &buf);
    try showBanner(&out.interface, hasColours(init));
    try out.interface.writeAll(usage);
    try out.interface.flush();
}

fn diagnose(init: std.process.Init) !void {
    var buf: [4096]u8 = undefined;
    var out = std.Io.File.stdout().writerStreaming(init.io, &buf);
    const colours = hasColours(init);
    try showBanner(&out.interface, colours);
    const problems = try desktop.diagnose.run(init, &out.interface, colours);
    try out.interface.flush();
    if (problems > 0) std.process.exit(1);
}

fn hasColours(init: std.process.Init) bool {
    if (init.environ_map.get("NO_COLOR")) |no| if (no.len > 0) return false;
    return std.Io.File.stdout().supportsAnsiEscapeCodes(init.io) catch false;
}

fn showBanner(out: *std.Io.Writer, colours: bool) std.Io.Writer.Error!void {
    try out.writeByte('\n');
    for (banner) |row| {
        const dots, const name = row;
        if (colours) try out.writeAll("\x1b[31m");
        try out.writeAll(dots);
        if (colours) try out.writeAll("\x1b[0m");
        try out.print("  {s}\n", .{name});
    }
    try out.writeByte('\n');
}

fn explain(err: desktop.Error) []const u8 {
    return switch (err) {
        error.NoWayland => "qelem: no Wayland desktop here. On X11 IBus starts Qelem, see: qelem diagnose\n",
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
        error.NotRunning => "qelem: not running. On GNOME and X11 Super+Space switches instead.\n",
        error.NoAnswer => "qelem: it runs, but doesn't answer\n",
        error.SocketFailed => "qelem: can't open its socket in XDG_RUNTIME_DIR\n",
    };
}

fn typeLines(io: std.Io, layout: engine.Layout) !void {
    var in_buf: [64 * 1024]u8 = undefined;
    var out_buf: [4096]u8 = undefined;
    var in = std.Io.File.stdin().readerStreaming(io, &in_buf);
    var out = std.Io.File.stdout().writerStreaming(io, &out_buf);

    while (try in.interface.takeDelimiter('\n')) |line| {
        try engine.typeAll(layout, line, &out.interface);
        try out.interface.writeByte('\n');
        try out.interface.flush();
    }
}

fn fail(message: []const u8) noreturn {
    say(message);
    std.process.exit(1);
}
