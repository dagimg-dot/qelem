//! GNOME and X11. GNOME takes keyboards from nowhere else, and on X11 nothing
//! else reaches GTK, Qt and old apps alike. IBus starts Qelem when the user
//! picks it, hands over the keys and does the rest: switching, repeating, and
//! passing on what isn't Amharic.
const std = @import("std");
const Layout = @import("session").Layout;
const Session = @import("session").Session;
const Key = @import("session").Key;
const dbus = @import("../dbus.zig");

pub const Error = dbus.Error || error{
    /// IBus isn't running.
    NoIBus,
};

/// Also in packaging/qelem.xml.
const component = "org.freedesktop.IBus.Qelem";
const factory_interface = "org.freedesktop.IBus.Factory";
const engine_interface = "org.freedesktop.IBus.Engine";
/// An engine's path goes on with its layout and a number.
const engine_path = "/org/freedesktop/IBus/Engine/";

connection: *dbus.Connection,
session: Session = .{},
secret: bool = false,
/// IBus makes a new one for every program on some desktops. Only one of them
/// has the focus, and all share the session.
engines: u32 = 0,

const IBus = @This();

/// Runs until IBus goes away.
pub fn run() Error!noreturn {
    var address_buf: [4096]u8 = undefined;
    const address = findAddress(&address_buf) orelse return error.NoIBus;

    var connection: dbus.Connection = undefined;
    try connection.open(address);
    defer connection.close();

    try connection.hello();
    var name: dbus.Writer = .{};
    name.string(component);
    name.uint(0);
    try connection.callBus("RequestName", "su", &name);

    var ibus: IBus = .{ .connection = &connection };
    while (true) {
        const message = try connection.receive();
        if (message.kind == .call) try ibus.handle(message);
    }
}

const Method = enum {
    CreateEngine,
    ProcessKeyEvent,
    FocusIn,
    FocusInId,
    FocusOut,
    FocusOutId,
    Enable,
    Disable,
    Reset,
    Set,
    // Nothing to do for these.
    SetCapabilities,
    SetCursorLocation,
    SetSurroundingText,
    PropertyActivate,
    PropertyShow,
    PropertyHide,
    PageUp,
    PageDown,
    CursorUp,
    CursorDown,
    CandidateClicked,
    Destroy,
};

fn handle(ibus: *IBus, message: dbus.Message) dbus.Error!void {
    var call = message;
    var answer: dbus.Writer = .{};
    var signature: []const u8 = "";

    switch (std.meta.stringToEnum(Method, call.member) orelse return ibus.connection.unknown(call)) {
        .CreateEngine => {
            ibus.engines += 1;
            const layout = layoutNamed(call.body.string());
            var path: [64]u8 = undefined;
            answer.string(std.fmt.bufPrint(&path, engine_path ++ "{t}/{d}", .{ layout, ibus.engines }) catch unreachable);
            signature = "o";
        },
        .ProcessKeyEvent => {
            const sym = call.body.uint();
            const code = call.body.uint();
            const state = call.body.uint();
            answer.boolean(try ibus.key(call.path, sym, code, state));
            signature = "b";
        },
        .FocusIn, .FocusInId, .Enable => {
            ibus.session.focus(ibus.secret);
            ibus.useLayoutOf(call.path);
        },
        .FocusOut, .FocusOutId, .Disable, .Reset => ibus.session.blur(),
        .Set => ibus.setProperty(&call.body),
        else => {},
    }
    try ibus.connection.reply(call, signature, &answer);
}

/// Returns whether the key was used up. If not, the app gets it.
fn key(ibus: *IBus, engine: []const u8, sym: u32, code: u32, state: u32) dbus.Error!bool {
    const lock = 1 << 1;
    const shortcut = 1 << 2 | 1 << 3 | 1 << 6 | 1 << 26; // Ctrl, Alt, and both names of Super
    const release = 1 << 30;

    if (state & release != 0) return !ibus.session.release(code);
    ibus.useLayoutOf(engine);
    const reaction = ibus.session.press(code, .fromKeysym(sym, state & lock != 0), state & shortcut != 0);
    if (reaction.changed) try ibus.show(engine, reaction);
    return !reaction.forward;
}

/// Each layout is an engine of its own, so the user picks it where they pick
/// keyboards. These names are also in packaging/qelem.xml.
fn layoutNamed(engine: []const u8) Layout {
    const name = std.mem.cutPrefix(u8, engine, "qelem-") orelse return .default;
    return Layout.named(name) orelse .default;
}

fn layoutAt(path: []const u8) Layout {
    const rest = std.mem.cutPrefix(u8, path, engine_path) orelse return .default;
    return std.meta.stringToEnum(Layout, std.mem.sliceTo(rest, '/')) orelse .default;
}

/// IBus has typed the letter of the engine before, so that one is forgotten.
fn useLayoutOf(ibus: *IBus, engine: []const u8) void {
    _ = ibus.session.setLayout(layoutAt(engine));
}

fn show(ibus: *IBus, engine: []const u8, reaction: Session.Reaction) dbus.Error!void {
    if (reaction.commit.len > 0) {
        var body: dbus.Writer = .{};
        text(&body, reaction.commit.slice(), 0);
        try ibus.connection.send(.{ .kind = .signal, .path = engine, .interface = engine_interface, .member = "CommitText", .signature = "v" }, &body);
    }

    const letter = reaction.pending.slice();
    const length: u32 = @intCast(std.unicode.utf8CountCodepoints(letter) catch 0);
    // IBus types the letter by itself if the user clicks elsewhere.
    const commit_on_focus_loss = 1;
    var body: dbus.Writer = .{};
    text(&body, letter, length);
    body.uint(length);
    body.boolean(length > 0);
    body.uint(commit_on_focus_loss);
    try ibus.connection.send(.{ .kind = .signal, .path = engine, .interface = engine_interface, .member = "UpdatePreeditText", .signature = "vubu" }, &body);
}

/// An `IBusText`, with the first `underlined` letters underlined.
fn text(body: *dbus.Writer, string: []const u8, underlined: u32) void {
    body.signature("(sa{sv}sv)");
    object(body, "IBusText");
    body.string(string);

    body.signature("(sa{sv}av)");
    object(body, "IBusAttrList");
    const list = body.array(1);
    if (underlined > 0) {
        const underline = 1;
        const single = 1;
        body.signature("(sa{sv}uuuu)");
        object(body, "IBusAttribute");
        body.uint(underline);
        body.uint(single);
        body.uint(0);
        body.uint(underlined);
    }
    body.end(list);
}

/// How everything IBus sends begins: its type, and extras that nobody uses.
fn object(body: *dbus.Writer, kind: []const u8) void {
    body.structure();
    body.string(kind);
    body.end(body.array(8));
}

fn setProperty(ibus: *IBus, body: *dbus.Reader) void {
    _ = body.string();
    if (!std.mem.eql(u8, body.string(), "ContentType")) return;
    if (!std.mem.eql(u8, body.signature(), "(uu)")) return;
    body.structure();
    const purpose = body.uint();
    const hints = body.uint();

    const password = 8;
    const pin = 9;
    const private = 1 << 11;
    const hidden_text = 1 << 12;
    const secret = purpose == password or purpose == pin or hints & (private | hidden_text) != 0;
    if (secret == ibus.secret) return;
    ibus.secret = secret;
    ibus.session.focus(secret);
}

/// Whether there is an IBus to talk to.
pub fn isRunning() bool {
    var address_buf: [4096]u8 = undefined;
    var connection: dbus.Connection = undefined;
    connection.open(findAddress(&address_buf) orelse return false) catch return false;
    connection.close();
    return true;
}

/// IBus writes its address to a file named after the machine and the screen.
fn findAddress(buf: []u8) ?[]const u8 {
    if (std.c.getenv("IBUS_ADDRESS")) |address| return std.mem.span(address);

    var path_buf: [1024]u8 = undefined;
    const path = addressFile(&path_buf) orelse return null;
    const file = readFile(path, buf) orelse return null;
    var lines = std.mem.tokenizeScalar(u8, file, '\n');
    while (lines.next()) |line| {
        if (std.mem.cutPrefix(u8, line, "IBUS_ADDRESS=")) |address| return address;
    }
    return null;
}

fn addressFile(buf: []u8) ?[:0]const u8 {
    if (std.c.getenv("IBUS_ADDRESS_FILE")) |path| return std.mem.span(path);

    var id_buf: [64]u8 = undefined;
    const id = readFile("/etc/machine-id", &id_buf) orelse readFile("/var/lib/dbus/machine-id", &id_buf) orelse return null;
    const machine = std.mem.trim(u8, id, "\n");

    // Like `ibus_get_socket_path`: "unix" stands for this computer.
    var host: []const u8 = "unix";
    var screen: []const u8 = "0";
    if (std.c.getenv("WAYLAND_DISPLAY")) |display| {
        screen = std.mem.span(display);
    } else if (std.c.getenv("DISPLAY")) |display| {
        const name = std.mem.span(display);
        const colon = std.mem.findScalar(u8, name, ':') orelse return null;
        if (colon > 0) host = name[0..colon];
        screen = std.mem.sliceTo(name[colon + 1 ..], '.');
    }

    if (std.c.getenv("XDG_CONFIG_HOME")) |config| {
        return std.fmt.bufPrintSentinel(buf, "{s}/ibus/bus/{s}-{s}-{s}", .{ config, machine, host, screen }, 0) catch null;
    }
    const home = std.c.getenv("HOME") orelse return null;
    return std.fmt.bufPrintSentinel(buf, "{s}/.config/ibus/bus/{s}-{s}-{s}", .{ home, machine, host, screen }, 0) catch null;
}

fn readFile(path: [:0]const u8, buf: []u8) ?[]const u8 {
    const fd = std.c.open(path, .{ .CLOEXEC = true });
    if (fd < 0) return null;
    defer _ = std.c.close(fd);
    const len = std.c.read(fd, buf.ptr, buf.len);
    return if (len <= 0) null else buf[0..@intCast(len)];
}

test "an engine knows its layout" {
    try std.testing.expectEqual(.default, layoutNamed("qelem"));
    try std.testing.expectEqual(.power_geez, layoutNamed("qelem-power-geez"));
    try std.testing.expectEqual(.default, layoutNamed("qelem-other"));

    try std.testing.expectEqual(.default, layoutAt(engine_path ++ "default/1"));
    try std.testing.expectEqual(.power_geez, layoutAt(engine_path ++ "power_geez/12"));
    try std.testing.expectEqual(.default, layoutAt("/"));
}

test "IBus is told about every layout" {
    const xml = @embedFile("qelem.xml");
    for (std.enums.values(Layout)) |layout| {
        var buf: [256]u8 = undefined;
        const name = try std.fmt.bufPrint(&buf, "<name>qelem{s}{s}</name>", .{ if (layout == .default) "" else "-", if (layout == .default) "" else layout.name() });
        try std.testing.expect(std.mem.find(u8, xml, name) != null);
        const title = try std.fmt.bufPrint(&buf, "<longname>{s}</longname>", .{layout.title()});
        try std.testing.expect(std.mem.find(u8, xml, title) != null);
    }
}
